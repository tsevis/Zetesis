"""Pages whose own text cannot be read are found, read again from their picture, and kept only when better.

Run from the repository root:  python3 EngineTests/test_mend.py  (or with pytest)
"""
import json
import os
import sqlite3
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path

os.environ.setdefault("ZETESIS_LIBRARY", tempfile.mkdtemp())
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "Engine"))

import extract
import mend
import ocr

SENTENCE = "The culture spread along rivers where people built houses with straight walls and curved roofs"
REAL = set(SENTENCE.lower().split())
GOOD = " ".join([SENTENCE] * 5)
APART = " ".join(GOOD.replace(" ", ""))
SHIFTED = " ".join("".join(chr(ord(c) + 3) if c.isalpha() else c for c in w) for w in GOOD.split())


def is_real(word: str) -> bool:
    return word in REAL


def measured(text: str) -> mend.Reading:
    return mend.measure(text, is_real)


def test_letters_set_apart_and_wrong_letters_are_garbled_and_good_text_is_not():
    assert mend.is_garbled(measured(APART))
    assert mend.is_garbled(measured(SHIFTED))
    assert not mend.is_garbled(measured(GOOD))
    assert not mend.is_garbled(measured("Fig. 12 xqz"))  # a caption is too little to judge by


def test_a_new_reading_is_kept_only_when_it_has_more_real_words():
    assert mend.is_better(measured(GOOD), measured(APART))
    assert not mend.is_better(measured(SHIFTED), measured(APART))  # one garble for another
    assert not mend.is_better(measured(GOOD), measured(GOOD + " roofs"))


def test_a_cleaner_reading_that_lost_most_of_the_page_is_not_kept():
    # A newspaper page: a third of it read cleanly has a better share of real words, and fewer words to find.
    page = GOOD + " " + " ".join([SHIFTED] * 4)
    assert mend.is_garbled(measured(page))
    assert not mend.is_better(measured(" ".join([GOOD] * 2)), measured(page))


def test_a_word_only_its_own_book_has_is_not_real():
    # The same garble stands on every page of its book, so the index holds it many times over.
    con = sqlite3.connect(":memory:")
    con.execute("CREATE VIRTUAL TABLE pages_fts USING fts5(text)")
    con.executemany("INSERT INTO pages_fts(text) VALUES(?)", [("wkhuh houses",)] * 50 + [("houses",)] * 50)
    rows = [{"src": "pdf", "page": n, "text": "Wkhuh houses"} for n in range(50)]
    known = mend.word_judge(mend.vocabulary(con), rows)
    assert known("houses")
    assert not known("wkhuh")


@contextmanager
def _book(pages: dict, readings: dict, fail: str | None = None):
    """A book in the text cache whose helper answers with readings; yields (book, the pages asked for)."""
    root = Path(tempfile.mkdtemp())
    asked: list = []
    book = {"key": "Book", "title": "Book", "files": ["Book.pdf"], "md": []}
    inventory = root / "inventory.json"
    inventory.write_text(json.dumps([book]))

    def recognise(pdf: Path, args: list) -> dict:
        wanted = [int(p) for p in args[args.index("--pages") + 1].split(",")]
        asked.append(wanted)
        if fail:
            raise ocr.CutShort({}, fail)
        return {p: readings[p] for p in wanted}

    @contextmanager
    def library_words():
        yield lambda rows: is_real

    new = {"INVENTORY": inventory, "OCR_TOOL": sys.executable, "library_words": library_words,
           "gone": lambda f: False, "in_library": lambda f: True}
    saved = {name: getattr(mend, name) for name in new}, extract.CACHE, ocr.recognise, ocr.tesseract
    for name, value in new.items():
        setattr(mend, name, value)
    extract.CACHE, ocr.recognise, ocr.tesseract = root, recognise, lambda: None
    try:
        ocr.write_rows(book, [{"src": "pdf", "page": p, "text": t, "images": []} for p, t in pages.items()])
        extract.write_ocr_status(extract.cache_path(book), {"state": "none"})
        yield book, asked
    finally:
        for name, value in saved[0].items():
            setattr(mend, name, value)
        extract.CACHE, ocr.recognise, ocr.tesseract = saved[1:]


def _run() -> list:
    written: list = []
    mend.main(lambda: False, lambda: written.append(1))
    return written


def test_a_garbled_book_is_read_again_once_and_its_good_pages_are_left_alone():
    pages = {p: APART for p in range(1, 21)} | {21: GOOD + " as printed"}
    with _book(pages, {p: GOOD for p in pages}) as (book, asked):
        assert _run() == [1]
        text = {r["page"]: r["text"] for r in ocr.cached_rows(book)}
        assert text == {p: GOOD for p in range(1, 21)} | {21: GOOD + " as printed"}
        assert sorted(p for wanted in asked for p in wanted) == list(range(1, 21))
        asked.clear()
        assert (_run(), asked) == ([], [])


def test_a_book_that_reads_no_better_costs_a_few_pages_and_stays_as_it_was():
    pages = {p: SHIFTED for p in range(1, 101)}
    with _book(pages, pages) as (book, asked):
        assert _run() == []
        assert sum(map(len, asked)) == mend.PROBE_PAGES
        assert {r["text"] for r in ocr.cached_rows(book)} == {SHIFTED}
        asked.clear()
        assert (_run(), asked) == ([], [])


def test_books_just_recognised_are_in_the_index_before_garble_is_looked_for():
    # Garble is judged by the index: a book missing from it has its own words taken for unknown ones.
    import update
    done: list = []
    new = [(update.ocr, "main", lambda stop, on_book: [on_book() for _ in range(3)]),
           (update.mend, "main", lambda stop, on_book: done.append("mend")),
           (update.build_index, "main", lambda full=False: done.append("index")),
           (update, "moved_on", lambda since: False)]
    saved = [(module, name, getattr(module, name)) for module, name, _ in new]
    for module, name, value in new:
        setattr(module, name, value)
    try:
        update.recognise_scans(0)
    finally:
        for module, name, value in saved:
            setattr(module, name, value)
    assert done == ["index", "index", "mend"]


def test_a_book_whose_reading_was_cut_short_near_its_end_gets_its_last_pages_too():
    # Most of its pages are mended by then, and a sample of them shows hardly any garble.
    pages = {p: GOOD for p in range(1, 100)} | {100: APART}
    with _book(pages, {p: GOOD for p in pages}) as (book, asked):
        out = extract.cache_path(book)
        cut = {"attempts": 1, "at": 0, "rule": mend.RULE}
        extract.write_ocr_status(out, {"state": "none", "mend_failed": cut})
        assert _run() == [1]
        assert asked == [[100]]


def test_books_of_a_disk_that_went_away_do_not_stop_the_others():
    pages = {p: APART for p in range(1, 21)}
    with _book(pages, {}, fail="the helper ended with status 1") as (book, _):
        mend.gone = lambda f: True
        assert mend.mend_safely(book, [], lambda rows: 1 / 0) == (0, None)


def test_a_books_own_words_are_counted_once_a_page():
    # The Markdown copy of a page is not in the index beside the PDF's: counted twice, its words seemed unknown.
    rows = [{"src": src, "page": n, "text": "houses"} for n in range(30) for src in ("pdf", "md")]
    assert mend.word_judge(lambda word: 30 + mend.KNOWN_PAGES, rows)("houses")


def test_a_reading_that_failed_is_tried_again_later_and_not_at_once():
    pages = {p: APART for p in range(1, 21)}
    with _book(pages, {}, fail="page 1: no answer") as (book, asked):
        _run()
        _run()
        assert len(asked) == 1
        out = extract.cache_path(book)
        status = extract.ocr_status(out)
        late = {**status["mend_failed"], "at": status["mend_failed"]["at"] - 2 * ocr.RETRY_AFTER_S}
        extract.write_ocr_status(out, {**status, "mend_failed": late})
        _run()
        assert len(asked) == 2


if __name__ == "__main__":
    failed = 0
    for name, test in [(n, f) for n, f in globals().items() if n.startswith("test_")]:
        try:
            test()
            print("ok  ", name)
        except Exception as e:  # noqa: BLE001 — report every failing test, not only the first
            failed += 1
            print("FAIL", name, type(e).__name__, e)
    sys.exit(1 if failed else 0)
