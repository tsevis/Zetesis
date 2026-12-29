"""Read again, from their picture, the pages whose own text cannot be read.

ocr.py reads the pages that have no text. A page can also carry text that finds nothing: its letters stand
apart ("r e p r o d u c t i o n"), its font names the wrong letters ("Wfi \\eh j^["), or an old program read
its scan badly. Such a page looks fine on the screen and is lost to search.

A page is judged by its words: which of them do other books of this library have? A book with enough
unreadable pages has a few read again, and the rest only if those came out better, so a book of patterns or in a
language the library hardly has costs a few pages, once. A new reading takes a page's place in the text cache
only when it has clearly more real words and has not lost the page's text; the PDF is never touched.

What was judged is marked in <cache>.ocr ("mended": RULE). New files for a book write that mark anew.
"""
import json
import logging
import math
import re
import sqlite3
import time
from collections import Counter
from collections.abc import Callable, Iterator
from contextlib import closing, contextmanager
from functools import lru_cache
from pathlib import Path
from typing import NamedTuple

import extract
import ocr
from config import INVENTORY, OCR_TOOL, current_db, read_only
from places import gone, in_library, place
from textfold import fold

# Raise it when the rules below change: every book is then judged again.
RULE = 1
WORD = re.compile(r"[^\W\d_]+")
LONG_WORD = 4  # shorter "words" turn up in any garble
# The limits were set on 46 pages of 16 books read again and compared with their pictures.
MIN_WORDS = 40
MAX_ALONE_SHARE = 0.4  # words of one letter
MIN_REAL_SHARE = 0.7
MIN_GAIN = 1.25
MIN_GAIN_WORDS = 10
MIN_LETTERS_KEPT = 0.7
# A word is real when this many pages of other books have it.
KNOWN_PAGES = 20
KNOWN_CACHE = 200_000
# Counting every page that has "with" takes longer than judging a book.
COMMON_PAGES = 2000
# With fewer pages than this the library knows too few words to judge by.
MIN_LIBRARY_PAGES = 20_000
SAMPLE_PAGES = 40
MIN_GARBLED_SHARE = 0.1
MIN_GARBLED_PAGES = 3
PROBE_PAGES = 6
MIN_PROBE_BETTER = 2
# Asking whether the library changed walks the whole tree.
STOP_CHECK_EVERY_S = 60
# Several books failing one after the other: the system's text recognition is not answering.
MAX_FAILURES_IN_A_ROW = 3
SETTLED = ("none", "done")

IsReal = Callable[[str], bool]
log = logging.getLogger("library-update")


class Reading(NamedTuple):
    words: int
    alone: int
    long: int
    real: int
    letters: int


def words(text: str) -> list[str]:
    """The words of text as the index holds them."""
    return WORD.findall(fold(text).lower())


def measure(text: str, is_real: IsReal) -> Reading:
    found = words(text)
    long = [w for w in found if len(w) >= LONG_WORD]
    return Reading(len(found), sum(len(w) == 1 for w in found), len(long), sum(map(is_real, long)),
                   sum(map(len, found)))


def is_garbled(page: Reading) -> bool:
    if page.words < MIN_WORDS:
        return False
    return page.alone > page.words * MAX_ALONE_SHARE or page.real < page.long * MIN_REAL_SHARE


def is_better(new: Reading, old: Reading) -> bool:
    """Clearly more real words, most of its words real, and no large part of the page's text missing."""
    return (new.real >= old.real * MIN_GAIN and new.real - old.real >= MIN_GAIN_WORDS
            and new.real >= new.long * MIN_REAL_SHARE and new.letters >= old.letters * MIN_LETTERS_KEPT)


def vocabulary(con: sqlite3.Connection) -> Callable[[str], float]:
    """How many pages of the index have a word, counted as far as COMMON_PAGES; past it the word is common."""
    @lru_cache(KNOWN_CACHE)
    def pages_with(word: str) -> float:
        found = con.execute("SELECT count(*) FROM (SELECT rowid FROM pages_fts WHERE pages_fts MATCH ? LIMIT ?)",
                            (f'"{word}"', COMMON_PAGES)).fetchall()[0][0]
        return math.inf if found == COMMON_PAGES else found

    return pages_with


def word_judge(pages_with: Callable[[str], float], rows: list) -> IsReal:
    """Whether other books have a word; rows are the book's own pages, whose garble the index holds too."""
    # Each page once, though the cache can hold it twice (the PDF's text and Markdown): the index holds one.
    own = Counter(word for word, _ in {(w, r["page"]) for r in rows for w in words(r["text"])})
    return lambda word: pages_with(word) - own[word] >= KNOWN_PAGES


@contextmanager
def library_words() -> Iterator[Callable[[list], IsReal] | None]:
    """Makes the judge of a book from its rows; None when the library is too small to have one."""
    db = current_db()
    if db is None or not db.exists():
        yield None
        return
    with closing(sqlite3.connect(read_only(db), uri=True)) as con:
        if con.execute("SELECT count(*) FROM pages").fetchone()[0] < MIN_LIBRARY_PAGES:
            yield None
            return
        pages_with = vocabulary(con)
        yield lambda rows: word_judge(pages_with, rows)


def evenly(items: list, count: int) -> list:
    """count of the items, spread over all of them."""
    if len(items) <= count:
        return items
    return [items[int((i + 0.5) * len(items) / count)] for i in range(count)]


def garbled_pages(rows: list, is_real: IsReal, begun: bool = False) -> dict:
    """{page: its Reading} for the pages worth reading again; {} when a sample shows hardly any.

    begun: an earlier reading of the book was cut short, so what is left of its garble counts, however little."""
    pdf = [r for r in rows if r["src"] == "pdf"]
    sample = evenly(pdf, SAMPLE_PAGES)
    if not begun and sum(is_garbled(measure(r["text"], is_real)) for r in sample) <= len(sample) * MIN_GARBLED_SHARE:
        return {}
    found = {r["page"]: measure(r["text"], is_real) for r in pdf}
    garbled = {page: reading for page, reading in found.items() if is_garbled(reading)}
    return garbled if begun or len(garbled) >= MIN_GARBLED_PAGES else {}


def read_again(pdf: Path, pages: list, args: list) -> tuple[dict, str | None]:
    """({page: text}, what cut the reading short if anything did)."""
    try:
        return ocr.recognise(pdf, ["--pages", ",".join(map(str, pages)), *args]), None
    except ocr.CutShort as e:
        return e.pages, str(e)


def better_pages(pdf: Path, garbled: dict, args: list, is_real: IsReal) -> tuple[dict, str | None]:
    """({page: text} of the readings to keep, what cut the reading short if anything did)."""
    def kept(found: dict) -> dict:
        return {p: t for p, t in found.items() if p in garbled and is_better(measure(t, is_real), garbled[p])}

    probe = evenly(list(garbled), PROBE_PAGES)
    found, cut_short = read_again(pdf, probe, args)
    better, rest = kept(found), [p for p in garbled if p not in probe]
    if cut_short or not rest or len(better) < MIN_PROBE_BETTER:
        return better, cut_short
    found, cut_short = read_again(pdf, rest, args)
    return {**better, **kept(found)}, cut_short


def last_failure(status: dict) -> dict:
    """The failure of the last reading under these rules; {} if there was none."""
    failed = status.get("mend_failed", {})
    return failed if failed.get("rule") == RULE else {}


def is_due(book: dict, status: dict) -> bool:
    if status.get("state") not in SETTLED or status.get("mended") == RULE:
        return False
    failed = last_failure(status)
    return not failed or (failed["attempts"] < ocr.MAX_ATTEMPTS and time.time() - failed["at"] >= ocr.RETRY_AFTER_S)


def the_pdf(book: dict) -> str | None:
    """The book's PDF; None when there are several, since the cache does not say which one a page came from."""
    pdfs = [f for f in book["files"] if f.lower().endswith(".pdf") and in_library(place(f))]
    return pdfs[0] if len(pdfs) == 1 else None


def marked(status: dict, cut_short: str | None) -> dict:
    """The book's status after it was judged, or after a reading that was cut short."""
    before = last_failure(status).get("attempts", 0)
    kept = {k: v for k, v in status.items() if k != "mend_failed"}
    if cut_short:
        return {**kept, "mend_failed": {"rule": RULE, "attempts": before + 1, "at": time.time(),
                                        "error": cut_short}}
    return {**kept, "mended": RULE}


def mend(book: dict, args: list, judge_for: Callable[[list], IsReal]) -> tuple[int, str | None]:
    """(how many pages of the book were replaced, what cut the reading short if anything did)."""
    out, pdf = extract.cache_path(book), the_pdf(book)
    status = extract.ocr_status(out)
    better, cut_short = {}, None
    if pdf:
        rows = ocr.cached_rows(book)
        is_real = judge_for(rows)
        garbled = garbled_pages(rows, is_real, begun=bool(last_failure(status)))
        if garbled:
            better, cut_short = better_pages(place(pdf), garbled, args, is_real)
    if any(gone(f) for f in book["files"]):
        return 0, None  # What was read of a disk that went away says nothing about the book.
    if better:
        ocr.write_rows(book, ocr.merged(rows, better))
    extract.write_ocr_status(out, marked(status, cut_short))
    return len(better), cut_short


def mend_safely(book: dict, args: list, judge_for: Callable[[list], IsReal]) -> tuple[int, str | None]:
    try:
        return mend(book, args, judge_for)
    except Exception as e:  # noqa: BLE001 — record it and go on with the next book
        if any(gone(f) for f in book["files"]):
            return 0, None  # The disk failed, not the recognition: the books of other disks go on.
        why, out = f"{type(e).__name__}: {e}", extract.cache_path(book)
        extract.write_ocr_status(out, marked(extract.ocr_status(out), why))
        return 0, why


def due(inventory: list) -> list:
    """[(book, helper arguments)] still to be judged. Greek books wait for Tesseract, as in ocr.py."""
    books = [b for b in inventory if not any(gone(f) for f in b["files"])
             and extract.cache_path(b).exists() and is_due(b, extract.ocr_status(extract.cache_path(b)))]
    runs, _ = ocr.runnable([(b, b["files"]) for b in books], ocr.tesseract())
    return [(book, args) for book, _, args in runs]


def main(should_stop: Callable[[], bool], on_book: Callable[[], None]) -> int:
    """Judge the books not judged yet, until done or should_stop(); on_book() runs after each one that changed.
    Returns how many changed."""
    if not OCR_TOOL or not Path(OCR_TOOL).exists():
        return 0
    todo = due(json.loads(INVENTORY.read_text()))
    if not todo:
        return 0
    changed = failures = 0
    asked_at = 0.0
    with library_words() as judge_for:
        if judge_for is None:
            return 0
        for n, (book, args) in enumerate(todo):
            if time.time() - asked_at >= STOP_CHECK_EVERY_S:
                if should_stop():
                    break
                asked_at = time.time()
            print(f"@books {n} {len(todo)}", flush=True)
            pages, cut_short = mend_safely(book, args, judge_for)
            failures = failures + 1 if cut_short else 0
            if cut_short:
                log.info("reading garbled pages again failed: %s: %s", book["key"], cut_short)
            if pages:
                changed += 1
                log.info("garbled text read again: %s (%d pages)", book["key"], pages)
                on_book()
            if failures == MAX_FAILURES_IN_A_ROW:
                log.info("text recognition is not answering; the other books wait for the next update")
                break
    return changed
