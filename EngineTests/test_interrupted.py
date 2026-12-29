"""What an update leaves behind when the disk goes away under it, and what must not stop it.

Run from the repository root:  python3 EngineTests/test_interrupted.py  (or with pytest)
"""
import json
import os
import sys
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path

os.environ["ZETESIS_LIBRARY"] = tempfile.mkdtemp()  # never the library the shell names: tests write in it
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "Engine"))

import build_index
import extract
import inventory
import ocr
import places
import safewrite
import update
from test_folders import _library

RECOGNISED = json.dumps({"src": "pdf", "page": 1, "text": "words that took an hour to recognise", "images": []}) + "\n"


def _unplug(folder: Path) -> Path:
    return folder.rename(folder.with_name(folder.name + "-away"))


@contextmanager
def _set(module: object, **values: object):
    was = {name: getattr(module, name) for name in values}
    for name, value in values.items():
        setattr(module, name, value)
    try:
        yield
    finally:
        for name, value in was.items():
            setattr(module, name, value)


def _recognised(book: dict) -> Path:
    """The cache of a scan that was read and recognised."""
    out = extract.cache_path(book)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(RECOGNISED)
    extract.write_signature(out.with_suffix(".sig"), extract.signature(extract.sources(book)))
    extract.write_ocr_status(out, {"state": "done"})
    return out


def test_recognised_text_survives_a_disk_that_goes_away_before_the_book_is_read():
    with _library({"Scan.pdf": "x"}, {}) as (root, _):
        book = inventory.scan()[0]
        out = _recognised(book)
        _unplug(root)
        extract.extract_book(book)
        assert (out.read_text(), extract.ocr_status(out)) == (RECOGNISED, {"state": "done"})


def test_recognised_text_survives_a_disk_that_goes_away_while_the_book_is_read():
    with _library({"Scan.pdf": "x"}, {}) as (root, _):
        book = inventory.scan()[0]
        out = _recognised(book)
        (root / "Scan.pdf").write_text("another size")

        def unplugged(path: Path) -> str:
            _unplug(root)
            return ""  # what pdftotext leaves of a file it lost

        with _set(extract, pdf_text=unplugged):
            extract.extract_book(book)
        assert (out.read_text(), extract.ocr_status(out)) == (RECOGNISED, {"state": "done"})


def test_a_library_that_goes_away_during_the_scan_is_not_a_library_that_lost_books():
    # What was not reached yet looked deleted, and its text and recognised pages were thrown away.
    with _library({f"{n}/Book {n}.pdf": "x" for n in range(9)}, {}) as (root, _):
        real, seen = inventory.list_dir, []

        def unplugged(path: str) -> dict:
            seen.append(path)
            entry = real(path)
            if len(seen) == 7:
                _unplug(root)
            return entry

        with _set(inventory, list_dir=unplugged):
            try:
                found = inventory.scan()
            except places.LibraryUnreachable:
                return
        raise AssertionError(f"{len(found)} of 9 books taken for the whole library")


def test_a_scan_cut_off_by_the_disk_waits_and_uses_up_no_attempt():
    with _library({"One.pdf": "x", "Two.pdf": "x"}, {}) as (root, _):
        books = inventory.scan()
        for book in books:
            out = _recognised(book)
            ocr.write_ocr_status(out, {"state": "pending", "share": 0, "files": book["files"]})
        listed = root.with_name(root.name + ".json")
        listed.write_text(json.dumps(books))

        def unplugged(files: list, args: list) -> tuple:
            if root.exists():
                _unplug(root)
            return {}, "the helper ended with status 1"

        with _set(ocr, INVENTORY=listed, OCR_TOOL=sys.executable, read_book=unplugged, tesseract=lambda: None):
            ocr.main(lambda: False, lambda: None)
        assert [ocr.ocr_status(extract.cache_path(b))["state"] for b in books] == ["pending", "pending"]


def test_a_book_out_of_reach_is_not_judged_to_need_no_recognition():
    with _library({"Scan.pdf": "x"}, {}) as (root, _):
        book = inventory.scan()[0]
        out = _recognised(book)
        out.with_suffix(".ocr").unlink()
        _unplug(root)
        ocr.pending([book], lambda: False)
        assert ocr.ocr_status(out) == {}


def test_recognition_stops_when_the_library_goes_away():
    # A library that is not there has no newest change, which read as "nothing changed: go on".
    with _library({"One.pdf": "x"}, {}) as (root, _):
        asked = []

        def recognise(should_stop: object, on_book: object) -> int:
            _unplug(root)
            asked.append(should_stop())
            return 0

        with _set(update.ocr, main=recognise):
            assert update.recognise_scans(time.time())
        assert asked == [True]


def test_a_title_is_not_recorded_as_missing_while_the_book_is_out_of_reach():
    with _library({"Untitled.epub": "x"}, {}) as (root, _):
        book = dict(inventory.scan()[0], author="")
        _unplug(root)
        kept = inventory.DATA / "metadata.json"

        class Pool:
            map = staticmethod(map)

        with _set(extract, METADATA=kept):
            extract.refresh_metadata([book], Pool)
        assert not kept.exists() or json.loads(kept.read_text()) == {}


def test_a_folder_that_cannot_be_read_stops_neither_the_others_nor_its_own_books():
    with _library({"Open/One.pdf": "x", "Locked/Deep/Two.pdf": "x"}, {}) as (root, _):
        inventory.scan()
        (root / "Locked").chmod(0)
        try:
            assert [b["key"] for b in inventory.scan()] == ["Locked/Deep/Two", "Open/One"]
            inventory.DIR_CACHE.unlink()
            assert [b["key"] for b in inventory.scan()] == ["Open/One"]
        finally:
            (root / "Locked").chmod(0o755)


def test_a_date_in_the_future_does_not_hold_up_updates():
    with _library({"Art/One.pdf": "x"}, {}) as (root, _):
        later = time.time() + 10 * 365 * 24 * 3600
        for path in (root / "Art/One.pdf", root / "Art"):
            os.utime(path, (later, later))
        assert update.last_change() <= time.time()


def test_a_file_written_while_the_library_is_looked_through_is_a_change():
    # A large book still being copied would be taken for settled, and read half.
    with _library({"Art/One.pdf": "x"}, {}) as (root, _):
        began, scandir = time.time(), os.scandir

        def copying(path: str):
            time.sleep(0.02)
            (root / "Art/One.pdf").write_text("more of it")
            return scandir(path)

        with _set(os, scandir=copying):
            assert update.last_change() > began + 0.01


def test_recognised_text_survives_when_the_disk_a_link_leads_to_goes_away():
    with _library({}, {"Scan.pdf": "x"}) as (root, extra):
        (root / "Linked.pdf").symlink_to(extra / "Scan.pdf")
        book = next(b for b in inventory.scan() if b["key"] == "Linked")
        out = _recognised(book)
        _unplug(extra)
        extract.extract_book(book)
        assert (out.read_text(), extract.ocr_status(out)) == (RECOGNISED, {"state": "done"})


def test_a_new_book_is_read_from_the_part_of_it_that_is_there():
    words = "Words of a book that are long enough to be a page of it.\n"
    with _library({"Book/one.md": words, "Book/two.md": words}, {}) as (root, _):
        book = inventory.scan()[0]
        (root / book["md"][1]).unlink()
        extract.CACHE.mkdir(parents=True, exist_ok=True)
        extract.extract_book(book)
        assert len(extract.cached(extract.cache_path(book))) == 1


def test_a_failure_as_the_disk_goes_away_uses_up_no_attempt():
    with _library({"One.pdf": "x"}, {}) as (root, _):
        book = inventory.scan()[0]
        ocr.write_ocr_status(_recognised(book), {"state": "pending", "share": 0, "files": book["files"]})
        listed = root.with_name(root.name + ".json")
        listed.write_text(json.dumps([book]))

        def unplugged(files: list, args: list) -> tuple:
            _unplug(root)
            raise OSError("no such file")

        with _set(ocr, INVENTORY=listed, OCR_TOOL=sys.executable, read_book=unplugged, tesseract=lambda: None):
            ocr.main(lambda: False, lambda: None)
        assert ocr.ocr_status(extract.cache_path(book))["state"] == "pending"


def test_a_page_number_past_any_book_does_not_stop_the_index():
    # One such file made every later update fail. The cache an earlier version left of it is there still.
    line = '<span id="page-99999999999999999999-0"></span> Words of a book that are long enough.\n'
    with _library({"Bad/Bad.md": line}, {}):
        book = inventory.scan()[0]
        assert [r["page"] for r in extract.md_pages(places.place(book["md"][0]))] == [1]
        out = extract.cache_path(book)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps({"src": "md", "page": 10**20, "text": "words", "images": []}) + "\n")
        con = build_index.connect(inventory.DATA / "index.db")
        con.executescript(build_index.SCHEMA)
        build_index.insert_pages(con, 1, build_index.load_pages(book))
        assert con.execute("SELECT count(*) FROM pages").fetchone() == (1,)
        con.close()



def test_a_file_is_on_the_disk_before_it_takes_the_place_of_the_old_one():
    # When the power goes, the new name could otherwise stand for an empty file: every topic set by hand gone.
    done, settle, replace = [], safewrite._settle, Path.replace
    safewrite._settle = lambda fd: (done.append(("settled", os.fstat(fd).st_size)), settle(fd))
    Path.replace = lambda self, target: (done.append(("replaced", 0)), replace(self, target))[1]
    try:
        with tempfile.TemporaryDirectory() as tmp:
            safewrite.write_text(Path(tmp) / "topics.json", "words")
    finally:
        safewrite._settle, Path.replace = settle, replace
    assert done == [("settled", 5), ("replaced", 0)]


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
