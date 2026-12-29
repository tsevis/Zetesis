"""What the library lacks and what it has twice, for the app's "My Library" (Zetesis/Model/LibraryReport).

Every book's text is read once for the books it cites (citations.py) and for a sketch of its phrases
(duplicates.py); both are kept in a small database beside the index, so later only new or changed books
are read. The report itself is a JSON file beside the index. Nothing is written into the library.

A cited title is counted again through the full-text index: the bibliographies of several books find
it, and every book that names it near its author counts. Copies of one book count once.
"""
import hashlib
import json
import logging
import math
import os
import re
import sqlite3
import time
import unicodedata
import zlib
from array import array
from collections import Counter, defaultdict
from concurrent.futures import ProcessPoolExecutor
from contextlib import closing
from dataclasses import astuple
from difflib import SequenceMatcher
from pathlib import Path

import citations
import duplicates
import isbn
from build_index import PAGE_BITS, page_range, unz
from citations import Citation, fold, main_title, words
from config import APP_SUPPORT, LIBRARY_ID, ROOT, current_db, read_only

REPORT = APP_SUPPORT / f"{LIBRARY_ID}.report.json"
# Its name must not match the index files' (LIBRARY_ID-*.db).
SCAN = APP_SUPPORT / f"{LIBRARY_ID}.citations.db"
VERSION = 2  # raise it when books must be read again, or the report made again
REPORT_VERSION = 6  # raise it when only the report must be made again, from what was read
WORKERS = 4
MIN_FOR_WORKERS = 100  # fewer books than this are read faster than processes start
CHUNK = 8
COMMIT_EVERY = 50  # books; an interrupted first reading goes on from there
# How many books must cite a title before it is reported: fewer in a small library.
MIN_BOOKS, MIN_BOOKS_SMALL, SMALL_LIBRARY = 5, 3, 500
FIRST_FOUND_BY = 2  # bibliographies that must agree on a title
MIN_PHRASES = 20  # a book's own files must give this many before its Markdown is left out of its sketch
NEAR = 25  # words between an author and a title that belong together
BY_AUTHOR = 60  # letters between an author and a title of theirs: other names, a year
QUOTE = r"[\"“”‘’'*_«»]*"
SHORT_TITLE = 2  # words; such a title is also an ordinary phrase, so its mentions must look like citations
CITED_WITHIN = 120  # characters after a short title in which its year must come
AROUND = 90  # characters of a passage on each side of the title
MAX_PHRASE = 8
MOST_WORDS = 0.75  # of a title's words, for a book to be that title
SAME_PAGES = 0.5  # one title under two authors is one book when they share this much of their pages

# Markdown's own signs, which a passage is read without: emphasis, headings, and the address of a link.
# What is left of a title cut at its number: "der Kunst des 12. Jahrhunderts".
CENTURY = re.compile(r"(?:jahrhunderts?|siecles?|century|centuries|secolo|siglo)$")
VOLUME = re.compile(r"[,.]?\s*(?:\b(?:vols?|volume|band|tome?)\b\.?\s*(?:\d+|[ivxl]+)\b|\b\d+(?:st|nd|rd|th) ed\b).*$", re.IGNORECASE)
NO_AUTHOR = re.compile(r"z-lib|1lib\.|unknown|^\d*$|^etc\.?$", re.IGNORECASE)  # what a file's name gives in place of one
SHORTEST_STEM = 4
MISSPELT = 0.8  # how alike two names are when one is the other with a wrong letter: Anthony, Anthiny
MARKDOWN = re.compile(r"\*+|(?<!\S)#+ |(?<=\])\([^()\s]*\)")

log = logging.getLogger("library-update")


def read_book(con: sqlite3.Connection, book: int) -> tuple:
    """(citations by page, sketch) of a book."""
    own, markdown, cited = set(), set(), []
    for rowid, src, z in con.execute("SELECT id, src, z FROM pages WHERE id BETWEEN ? AND ?", page_range(book)):
        text = unz(z) or ""
        (markdown if src == "md" else own).update(duplicates.sketch_page(citations.one_line(text)))
        cited += [(rowid, *astuple(c)) for c in citations.find(text)]
    return cited, duplicates.trim(own if len(own) >= MIN_PHRASES else own | markdown)


def _read_books(db: str, books: list) -> list:
    with closing(sqlite3.connect(db, uri=True)) as con:
        return [(b, *read_book(con, b)) for b in books]


def _read_all(db: str, books: list):
    if len(books) < MIN_FOR_WORKERS:
        for book in books:
            yield from _read_books(db, [book])
        return
    with ProcessPoolExecutor(min(WORKERS, os.cpu_count() or 1)) as pool:
        try:
            yield from (row for rows in pool.map(_read_books, *zip(*((db, books[i:i + CHUNK])
                        for i in range(0, len(books), CHUNK)))) for row in rows)
        except BaseException:
            pool.shutdown(wait=False, cancel_futures=True)
            raise


def _open_scan(path: Path) -> sqlite3.Connection:
    """What was read before; a damaged or older file is replaced by an empty one."""
    for _ in range(2):
        con = sqlite3.connect(path)
        try:
            if con.execute("PRAGMA user_version").fetchone()[0] != VERSION:
                con.execute("DROP TABLE IF EXISTS books")
                con.execute(f"PRAGMA user_version = {VERSION}")
            con.execute("CREATE TABLE IF NOT EXISTS books(id INTEGER PRIMARY KEY, stamp TEXT, found BLOB)")
            return con
        except sqlite3.OperationalError:
            con.close()
            raise  # busy or unreadable, not damaged
        except sqlite3.DatabaseError:
            con.close()
            path.unlink(missing_ok=True)
    raise sqlite3.DatabaseError(f"{path} could not be made")


def scan(db: str, books: list, path: Path) -> tuple[dict, dict]:
    """({book: [(page rowid, Citation)]}, {book: sketch}), reading only what changed."""
    with closing(_open_scan(path)) as kept:
        known = dict(kept.execute("SELECT id, stamp FROM books"))
        kept.executemany("DELETE FROM books WHERE id = ?", [(i,) for i in known.keys() - {b["id"] for b in books}])
        stamps = {b["id"]: b["stamp"] for b in books}
        todo = [i for i, stamp in stamps.items() if known.get(i) != stamp]
        for n, (book, cited, sketch) in enumerate(_read_all(db, todo), 1):
            found = zlib.compress(json.dumps([cited, sketch], ensure_ascii=False).encode())
            kept.execute("INSERT OR REPLACE INTO books VALUES(?, ?, ?)", (book, stamps[book], found))
            if n % COMMIT_EVERY == 0:
                kept.commit()
        kept.commit()
        cited, sketches = {}, {}
        for book, blob in kept.execute("SELECT id, found FROM books"):
            rows, sketch = json.loads(zlib.decompress(blob))
            sketches[book] = array("I", sketch)  # a list of numbers takes many times the memory
            cited[book] = [(row[0], Citation(*row[1:])) for row in rows]
    return cited, sketches


def cited_titles(books: list, cited: dict, copies: duplicates.Groups) -> list:
    """Every title the library's books cite, each as its citations: [(citing book, Citation)]."""
    cities = citations.known_cities(cited)
    title_words = Counter(w for b in books for w in set(b["title_words"]))
    names = {w for b in books for w in words(b["author"])}
    printers = defaultdict(set)
    for book, rows in cited.items():
        for _, c in rows:
            printers[fold(c.publisher)].add(book)
    groups = defaultdict(list)
    for book, rows in cited.items():
        for _, c in rows:
            is_publisher = len(printers.get(fold(c.title), ())) >= FIRST_FOUND_BY
            if citations.city(c.place) in cities and not is_publisher and is_person(c, title_words, names):
                groups[c.surname, " ".join(words(main_title(c.title))[:2])].append((copies.of(book), c))
    return list(groups.values())


def candidates(titles: list) -> list:
    """The titles that the bibliographies of FIRST_FOUND_BY books or more agree on."""
    return [group for group in titles if len({book for book, _ in group}) >= FIRST_FOUND_BY]


def most_common(values) -> str:
    return next((v for v, _ in Counter(v for v in values if v).most_common(1)), "")


def is_person(c: Citation, title_words: Counter, names: set) -> bool:
    """Not the end of a title taken for a name: "Painter, Designer" is made of the words of titles."""
    if re.search(r"(?<!\w)[^\W\d_]\.|\s[^\W\d_]$", c.author):  # an initial
        return True
    given = re.sub(r"^[^,]*, ?", "", c.author) if "," in c.author else c.author
    first = fold(next(iter(re.findall(r"[^\W\d_]+", given)), ""))
    if not first or first in citations.STOP_WORDS:
        return False
    return first in names or (title_words[c.surname] < 2 and not title_words[first])


def stem(word: str) -> str:
    """One form for "design", "designs", "designer's" as files write it, and "designing"."""
    for ending in ("ing", "s"):
        if word.endswith(ending) and not word.endswith("ss") and len(word) - len(ending) >= SHORTEST_STEM:
            return word[:-len(ending)]
    return word


def stems(text: str) -> list:
    return [stem(w) for w in words(text)]


def name_words(text: str) -> set:
    """Also the name in "Prusinkiewicz1990_Algorithmic_Beauty"."""
    found = words(text)
    return {*found, *(re.sub(r"\d+$", "", w) for w in found)} - {""}


def by_word(books: list) -> dict:
    """{word: the books with it in their title or file name}."""
    holders = defaultdict(list)
    for book in books:
        for word in book["stems"]:
            holders[word].append(book)
    return holders


def whole_work(title: str) -> str:
    """The title without its volume or edition."""
    return VOLUME.sub("", title)


def bare_title(title: str) -> str:
    """The main title without its volume or edition."""
    return main_title(whole_work(title))


def may_be(holders: dict, title: str) -> list:
    """The books worth comparing with a title: a book with MOST_WORDS of its words has one of its rarest."""
    rarest = sorted(set(stems(bare_title(title))), key=lambda w: len(holders.get(w, ())))
    enough = len(rarest) - math.ceil(MOST_WORDS * len(rarest)) + 1
    return list({b["id"]: b for w in rarest[:enough] for b in holders.get(w, ())}.values())


def owned(books: list, surname: str, title: str) -> bool:
    """The library has it, by title and author, or by title where either has no author."""
    return next(holders(books, surname, title), None) is not None


def holders(books: list, surname: str, title: str):
    """The books that may be it: a title's first words and its author are enough to say the library has it."""
    wanted = stems(bare_title(title))
    full = set(stems(title))
    name = set(words(surname)) or {surname}
    for book in books:
        shared = len(set(wanted) & book["stems"])
        most = shared == len(set(wanted)) or (len(full & book["stems"]) >= 3 and shared >= MOST_WORDS * len(set(wanted)))
        if not most:
            continue
        starts = [stem(w) for w in book["title_words"][:len(wanted)]] == wanted
        nameless = not book["author"] and (len(wanted) >= 4 or (len(wanted) >= 2 and shared >= 0.8 * len(book["title_words"])))
        whole = len(wanted) >= 2 and {stem(w) for w in book["title_words"]} == set(wanted)
        if name <= book["names"] or (len(wanted) >= 3 and starts) or nameless or (whole and is_misspelt(name, book["names"])):
            yield book


def is_misspelt(name: set, names: set) -> bool:
    return all(any(SequenceMatcher(None, one, other).ratio() >= MISSPELT for other in names) for one in name)


def the_one(books: list, surname: str, title: str, copies: duplicates.Groups) -> int | None:
    """The one book a citation names, as the first of its copies; None where the library cannot tell which.

    To say which book is cited takes more than to say the library has it. Its author must be the one cited,
    where it has one; one of the two whole titles must hold all the words of the other, since each having
    a word of its own makes two works ("Modern Industrial Design", "Modern Graphic Design"); they must be
    the same volume; and a title of a word or two is not a longer one that begins with it."""
    full = set(words(title))
    name = set(words(surname)) or {surname}
    volume = duplicates.numbers(title)

    def own(book: dict) -> set:
        return set(book["title_words"]) or book["words"]

    def is_it(book: dict) -> bool:
        theirs = own(book)
        by_author = name <= book["names"] or not book["author"]
        one_title = full <= theirs or theirs <= full
        too_short = len(theirs) <= SHORT_TITLE < len(full)
        return by_author and one_title and not too_short and duplicates.numbers(book["title"]) == volume

    sure = [book for book in holders(books, surname, title) if is_it(book)]
    best = max((len(full & own(book)) for book in sure), default=0)
    works = {copies.of(book["id"]) for book in sure if len(full & own(book)) == best}
    return works.pop() if len(works) == 1 else None


def phrase_of(title: str, author: str) -> str | None:
    """What to look for in the texts: the title without its subtitle.

    The name of its own author says too little: every book on Picasso has "Picasso" near Picasso, and once they
    all "cited" *Picasso: art can only be erotic*, by a Picasso. Such a title is looked for whole; without a
    subtitle it cannot be told from the name, and None says so."""
    main = main_title(title)
    if not set(words(main)) <= set(words(author)):
        return main
    return title if len(words(title)) > len(words(main)) else None


def passage(text: str, phrase: str, author: str = "") -> str | None:
    """The words around the phrase, with it marked as the index marks matches; None when it is only a phrase.

    With an author, the phrase must stand as a title of theirs: "London, Barbara. Photography." and not
    "A Philosophy of Photography. London"."""
    line = citations.one_line(text)
    parts = re.findall(r"[^\W_]+", phrase)[:MAX_PHRASE]
    # Without accents where that keeps every letter in its place, which is nearly always.
    line = unicodedata.normalize("NFC", line)
    plain = fold(line)
    searched, parts = (plain, [fold(p) for p in parts]) if len(plain) == len(line) else (line, parts)
    between = r"[\W_]+"
    named = rf"(?P<title>{between.join(map(re.escape, parts))})"
    whole = rf"\b{re.escape(author)}\b.{{0,{BY_AUTHOR}}}?[.,:;)]\s*{QUOTE}{named}{QUOTE}\s*[.,:;(]" if author else named
    m = re.search(whole, searched, re.IGNORECASE)
    if not m:
        return None
    start, end = m.span("title")
    named = line[start:end]
    is_cited = named[0].isupper() and re.search(citations.YEAR, line[end:end + CITED_WITHIN])
    if len(words(phrase)) <= SHORT_TITLE and not is_cited:
        return None
    before, after = line[max(0, start - AROUND):start], line[end:end + AROUND]
    return f"…{before}\x02{named}\x03{after}…"


def mentions(con: sqlite3.Connection, surname: str, phrase: str, near: int = NEAR, strict: bool = False) -> dict:
    """{book: [(page rowid, page, passage)]}: the pages that name the title near its author, or right after (`strict`)."""
    searched = " ".join(re.findall(r"[^\W_]+", fold(phrase))[:MAX_PHRASE])
    found = defaultdict(list)
    query = f'NEAR("{surname}" "{searched}", {near})'
    hits = con.execute("SELECT rowid FROM pages_fts WHERE pages_fts MATCH ?", (query,)).fetchall()
    rows = [(src == "md", rowid) for rowid, in hits
            for src, in con.execute("SELECT src FROM pages WHERE id = ?", (rowid,))]
    # Markdown last: it numbers its pages in its own way, and the page is opened in the PDF.
    for is_markdown, rowid in sorted(rows):
        book = rowid >> PAGE_BITS
        if found.get(book):
            found[book].append((rowid, None, None))
            continue
        page, z = con.execute("SELECT page, z FROM pages WHERE id = ?", (rowid,)).fetchone()
        text = unz(z) or ""
        around = passage(MARKDOWN.sub("", text) if is_markdown else text, phrase, surname if strict else "")
        if around:
            found[book].append((rowid, page, around))
    return {book: pages for book, pages in found.items() if pages}


def once_per_copy(found: dict, copies: duplicates.Groups) -> list:
    """What `mentions` found, as the report tells it, with copies of one book counted once."""
    by_copy = {}
    for book, pages in sorted(found.items(), key=lambda item: -len(item[1])):
        by_copy.setdefault(copies.of(book), (book, pages))
    return [{"book": book, "rowid": pages[0][0], "page": pages[0][1], "passage": pages[0][2]} for book, pages in by_copy.values()]


def is_same_work(a: dict, b: dict) -> bool:
    """One author, and every word of one title in the other: "Meggs' History of Graphic Design"."""
    surname = a["id"].split("|")[0]
    if surname != b["id"].split("|")[0]:
        return False
    names = {surname, stem(surname)}
    one, other = set(stems(a["title"])) - names, set(stems(b["title"])) - names
    return min(len(one), len(other)) >= 2 and (one <= other or other <= one)


def one_entry_per_book(titles: list) -> list:
    """Drops a title that a surer entry already has, also under another author ("The End of Print")."""
    kept = []
    for title in sorted(titles, key=lambda t: (-t["count"], -t["cited"])):
        name = words(main_title(title["title"]))
        twin = any(words(main_title(k["title"])) == name
                   and len(k["pages"] & title["pages"]) >= SAME_PAGES * min(len(k["pages"]), len(title["pages"]))
                   for k in kept)
        if not twin and not any(is_same_work(k, title) for k in kept):
            kept.append(title)
    return kept


def cited_books(books: list, cited_titles: list, copies: duplicates.Groups) -> list:
    """The library's own books that other books of it cite, with the publisher and year those give.

    One citation is enough: that the library holds that very title confirms it. Copies are one book,
    named by the first of them."""
    indexed, found = by_word(books), {}
    for group in cited_titles:
        # Titles are gathered by author and first words, so one group can hold several works.
        works = defaultdict(list)
        for citing, c in group:
            works[tuple(words(c.title))].append((citing, c))
        for same in works.values():
            c = same[0][1]
            book = the_one(may_be(indexed, c.title), c.surname, c.title, copies)
            by = {citing for citing, _ in same} - {book} if book is not None else set()
            if by:
                entry = found.setdefault(book, (set(), []))
                entry[0].update(by)
                entry[1].extend(c for _, c in same)
    return [{"book": book, "by": sorted(by), "publisher": most_common(c.publisher for c in group),
             "year": most_common(c.year for c in group)} for book, (by, group) in sorted(found.items())]


def missing(con: sqlite3.Connection, books: list, cited_titles: list, copies: duplicates.Groups) -> list:
    """The titles most of the library's books cite and the library does not have, most cited first."""
    enough = MIN_BOOKS if len(books) >= SMALL_LIBRARY else MIN_BOOKS_SMALL
    titles, indexed = [], by_word(books)
    for group in candidates(cited_titles):
        surname = group[0][1].surname
        title = most_common(c.title for _, c in group)
        author = most_common(c.author for _, c in group)
        if owned(may_be(indexed, title), surname, title):
            continue
        phrase = phrase_of(title, author)
        if phrase is None or CENTURY.match(fold(phrase)):
            continue
        found = mentions(con, surname, phrase)
        by_copy = once_per_copy(found, copies)
        if len(by_copy) < enough:
            continue
        titles.append({
            "id": f"{surname}|{' '.join(words(main_title(title)))}", "title": title, "author": author,
            "place": most_common(c.place for _, c in group), "publisher": most_common(c.publisher for _, c in group),
            "year": most_common(c.year for _, c in group), "count": len(by_copy),
            "cited": len({book for book, _ in group}), "pages": {row[0] for pages in found.values() for row in pages},
            "books": by_copy,
        })
    return [{k: v for k, v in t.items() if k not in ("pages", "cited")} for t in one_entry_per_book(titles)]


def load_books(con: sqlite3.Connection) -> list:
    rows = [(i, key, title, "" if NO_AUTHOR.search(author or "") else author, *rest) for i, key, title, author, *rest in
            con.execute("SELECT id, key, title, author, files, pages, text_stamp FROM books ORDER BY id")]
    return [{"id": i, "title": title or "", "author": author or "", "files": json.loads(files or "[]"),
             "pages": pages or 0, "stamp": stamp or "", "title_words": words(title), "words": set(words(f"{title} {key}")),
             "stems": set(stems(f"{title} {key}")), "names": name_words(f"{author} {key}")} for i, key, title, author, files, pages, stamp in rows]


def stamp_of(books: list) -> str:
    """Changes when a book is added, removed, renamed or read again."""
    named = [VERSION, REPORT_VERSION, *((b["id"], b["stamp"], b["title"], b["author"], b["files"]) for b in books)]
    return hashlib.sha1(json.dumps(named).encode()).hexdigest()


def make(db: Path, scan_path: Path, out: Path) -> bool:
    """Writes the report when the library changed since the last one; True if it did."""
    uri = read_only(db)
    with closing(sqlite3.connect(uri, uri=True)) as con:
        books = load_books(con)
        stamp = stamp_of(books)
        try:
            if json.loads(out.read_text()).get("stamp") == stamp:
                return False
        except (OSError, ValueError):
            pass
        cited, sketches = scan(uri, books, scan_path)
        copies, groups = duplicates.find(books, sketches, ROOT)
        titles = cited_titles(books, cited, groups)
        result = {"version": VERSION, "stamp": stamp, "made": time.time(),
                  "missing": missing(con, books, titles, groups), "cited": cited_books(books, titles, groups),
                  "duplicates": copies, "isbns": isbn.of_library(con, books)}
    tmp = out.with_suffix(".tmp")
    tmp.write_text(json.dumps(result, ensure_ascii=False))
    tmp.replace(out)
    return True


def main() -> bool:
    db = current_db()
    return bool(db and db.exists()) and make(db, SCAN, REPORT)
