"""One bge-m3 vector per book, for sorting new books and for the app's topic suggestions.

A book is described by its title and author, and by short passages from six places in its text; the two
vectors are added. This takes a fraction of what describing every page does (embed.py), so it
runs whenever llama-server and the model are found, whether or not search by meaning is switched on.

The vectors live in a small database of their own beside the index, by book key, so a rebuild of the
index keeps them. A book is described again only when its text, title or author changes. Each vector is
stored like a page's (embed.quantize). The app reads the same file (Zetesis/Services/BookVectorStore).
"""
import json
import logging
import sqlite3
import struct
import time
from array import array
from collections.abc import Callable, Iterable
from contextlib import closing
from pathlib import Path

import witnesses
from build_index import load_pages, text_stamp
from config import BOOK_VECTORS, EMBED_MODEL, INVENTORY, LLAMA_SERVER, METADATA
from embed import (
    BATCH,
    MODEL_NAME,
    STOP_CHECK_S,
    Server,
    ServerError,
    quantize,
    stop_orphans,
)
from metadata import with_metadata

# Where in the book the passages come from, as shares of its pages, past the cover and into the body.
PASSAGES_AT = (0.02, 0.08, 0.2, 0.4, 0.6, 0.8)
PASSAGE_CHARS = 330
MIN_PASSAGE = 80
RECIPE = 1  # part of every stamp: raise it when the text a book is described by changes
SCHEMA = "CREATE TABLE IF NOT EXISTS book_vectors(key TEXT PRIMARY KEY, stamp TEXT NOT NULL, v BLOB NOT NULL)"
NAMES_SCHEMA = "CREATE TABLE IF NOT EXISTS names(name TEXT PRIMARY KEY, model TEXT NOT NULL, v BLOB NOT NULL)"

log = logging.getLogger("library-update")


def available() -> bool:
    return bool(LLAMA_SERVER and EMBED_MODEL and Path(EMBED_MODEL).is_file())


def connect() -> sqlite3.Connection:
    """Opens the vectors; a damaged file is replaced by an empty one, and its books described again."""
    BOOK_VECTORS.parent.mkdir(parents=True, exist_ok=True)
    try:
        return _opened()
    except sqlite3.OperationalError:
        raise  # busy or unreadable, not damaged
    except sqlite3.DatabaseError as error:
        log.warning("the book vectors are damaged and are made again: %s", error)
        for part in (BOOK_VECTORS, Path(f"{BOOK_VECTORS}-journal")):
            part.unlink(missing_ok=True)
        return _opened()


def _opened() -> sqlite3.Connection:
    con = sqlite3.connect(BOOK_VECTORS)
    try:
        con.execute(SCHEMA)
    except sqlite3.Error:
        con.close()
        raise
    return con


def books_of_library() -> list:
    """The inventory, with the titles and authors the index shows."""
    found = json.loads(METADATA.read_text()) if METADATA.exists() else {}
    return with_metadata(json.loads(INVENTORY.read_text()), found)


def stamp(book: dict) -> str:
    return f"{MODEL_NAME}:{RECIPE}:{text_stamp(book)}:{book['title']}|{book['author']}"


def heading(book: dict) -> str:
    return f"{book['title']}. {book['author']}"


def digest(book: dict) -> str:
    """The book's heading and passages from several places in its text."""
    rows = load_pages(book)
    places = dict.fromkeys(int(len(rows) * share) for share in PASSAGES_AT) if rows else {}
    passages = (" ".join(rows[at]["text"].split()) for at in places)
    return "\n".join([heading(book), *(p[:PASSAGE_CHARS] for p in passages if len(p) > MIN_PASSAGE)])


def unit(vector: list[float]) -> list[float]:
    norm = sum(x * x for x in vector) ** 0.5 or 1.0
    return [x / norm for x in vector]


def decode(blob: bytes) -> tuple[float, array]:
    """(scale, int8 components) of a stored vector."""
    return struct.unpack("<f", blob[:4])[0], array("b", blob[4:])


def load() -> dict:
    """{book key: (scale, components)} of every described book."""
    if not BOOK_VECTORS.exists():
        return {}
    with closing(connect()) as con:
        return {key: decode(v) for key, v in con.execute("SELECT key, v FROM book_vectors")}


def forget_all_but(keys: Iterable[str]) -> None:
    """Drops the vectors of books no longer in the library."""
    if not BOOK_VECTORS.exists():
        return
    present = set(keys)
    with closing(connect()) as con, con:
        gone = [(k,) for (k,) in con.execute("SELECT key FROM book_vectors") if k not in present]
        con.executemany("DELETE FROM book_vectors WHERE key = ?", gone)


def waiting(con: sqlite3.Connection, books: list) -> list:
    known = dict(con.execute("SELECT key, stamp FROM book_vectors"))
    return [b for b in books if known.get(b["key"]) != stamp(b)]


def describe(con: sqlite3.Connection, server: Server, books: list) -> None:
    """Describes a batch; when it fails, each of its books alone, so one bad book costs only itself."""
    try:
        stamps = [stamp(b) for b in books]  # before reading: a text that changes meanwhile is read again
        headings = server.embed([heading(b) for b in books])
        digests = server.embed([digest(b) for b in books])
    except (OSError, ServerError, ValueError, KeyError) as error:
        if not server.alive():
            raise ServerError("llama-server stopped while describing books") from error
        if len(books) == 1:
            log.warning("sorting by meaning: %s skipped: %s", books[0]["key"], error)
            return
        for book in books:
            describe(con, server, [book])
        return
    rows = [(b["key"], s, quantize([x + y for x, y in zip(unit(h), unit(d))]))
            for b, s, h, d in zip(books, stamps, headings, digests)]
    with con:
        con.executemany("INSERT OR REPLACE INTO book_vectors VALUES(?, ?, ?)", rows)


def refresh(books: list, should_stop: Callable[[], bool] = lambda: False) -> int:
    """Describes those of `books` that are new or changed; how many were waiting."""
    if not available():
        return 0
    with closing(connect()) as con:
        todo = waiting(con, books)
        if not todo:
            return 0
        stop_orphans()
        with Server(LLAMA_SERVER, EMBED_MODEL) as server:
            checked = time.time()
            for start in range(0, len(todo), BATCH):
                print(f"@books {start} {len(todo)}", flush=True)
                describe(con, server, todo[start:start + BATCH])
                if time.time() - checked >= STOP_CHECK_S:
                    checked = time.time()
                    if should_stop():
                        break
        return len(todo)


def names(topics: list) -> dict:
    """{topic: the vectors of the parts of its name}, worked out once for each name; {} without a model."""
    wanted = {topic: witnesses.parts_of_name(topic) for topic in topics}
    parts = sorted({part for some in wanted.values() for part in some})
    if not available() or not parts:
        return {}
    with closing(connect()) as con:
        con.execute(NAMES_SCHEMA)
        known = dict(con.execute("SELECT name, v FROM names WHERE model = ?", (MODEL_NAME,)))
        new = [part for part in parts if part not in known]
        if new:
            stop_orphans()
            with Server(LLAMA_SERVER, EMBED_MODEL) as server:
                made = [quantize(v) for start in range(0, len(new), BATCH) for v in server.embed(new[start:start + BATCH])]
            with con:
                con.executemany("INSERT OR REPLACE INTO names VALUES(?, ?, ?)", [(n, MODEL_NAME, v) for n, v in zip(new, made)])
            known.update(zip(new, made))
    return {topic: [decode(known[part]) for part in some] for topic, some in wanted.items()}


def main(should_stop: Callable[[], bool]) -> int:
    """Brings the vectors of the whole library up to date."""
    books = books_of_library()
    forget_all_but(b["key"] for b in books)
    return refresh(books, should_stop)
