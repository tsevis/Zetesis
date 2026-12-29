"""A library of more than one folder, and PDFs read without poppler.

Run from the repository root:  python3 EngineTests/test_folders.py  (or with pytest)
"""
import os
import plistlib
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path

os.environ["ZETESIS_LIBRARY"] = tempfile.mkdtemp()  # never the library the shell names: tests write in it
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "Engine"))

import classify_new
import extract
import install_watcher
import inventory
import ocr
import pdftools
import places
import update

# Many times what it takes, and a fraction of what going through every book for every folder did.
MATCHING_LIMIT_S = 4


@contextmanager
def _library(main: dict, other: dict):
    """A library of two folders, {relative path: text} each; the second is called "Papers"."""
    root, extra = Path(tempfile.mkdtemp()).resolve(), Path(tempfile.mkdtemp()).resolve()
    for folder, files in ((root, main), (extra, other)):
        for rel, text in files.items():
            (folder / rel).parent.mkdir(parents=True, exist_ok=True)
            (folder / rel).write_text(text)
    was = (inventory.ROOT, inventory.DIR_CACHE, inventory.DATA, places.ROOT, places.FOLDERS, update.ROOT, extract.CACHE)
    data = Path(tempfile.mkdtemp())
    inventory.ROOT = places.ROOT = update.ROOT = root
    inventory.DIR_CACHE, inventory.DATA, places.FOLDERS = data / "dirs.json", data, {"Papers": extra}
    extract.CACHE = data / "text"  # not the person's own folder, where the app keeps its libraries
    try:
        yield root, extra
    finally:
        (inventory.ROOT, inventory.DIR_CACHE, inventory.DATA, places.ROOT, places.FOLDERS, update.ROOT, extract.CACHE) = was


def _files() -> dict:
    return {b["key"]: b["files"] for b in inventory.scan()}


def test_a_second_folder_adds_books_and_leaves_the_first_folders_keys_alone():
    # Topics are kept by key: a key that changed would lose every topic set by hand.
    with _library({"Art/One.pdf": "x"}, {"Two.pdf": "x", "Deep/Three.epub": "x"}) as (_, extra):
        assert _files() == {"Art/One": ["Art/One.pdf"], "Papers/Two": ["Papers/Two.pdf"],
                            "Papers/Deep/Three": ["Papers/Deep/Three.epub"]}
        assert places.place("Papers/Deep/Three.epub") == extra / "Deep/Three.epub"
        assert places.relative(extra / "Deep/Three.epub") == "Papers/Deep/Three.epub"


def test_copies_that_were_not_kept_are_not_books_of_the_library():
    # The app moves them to _Duplicates at the top of their folder: read again, they would be duplicates again.
    with _library({"Art/One.pdf": "x", "_Duplicates/Art/One copy.pdf": "x"}, {"Two.pdf": "x", "_Duplicates/Two.pdf": "x"}):
        assert _files() == {"Art/One": ["Art/One.pdf"], "Papers/Two": ["Papers/Two.pdf"]}


def test_books_of_a_folder_whose_disk_is_away_stay_in_the_library():
    with _library({"One.pdf": "x"}, {"Two.txt": "words that were read"}) as (_, extra):
        before = _files()
        book = next(b for b in inventory.scan() if b["key"] == "Papers/Two")
        extract.CACHE.mkdir(parents=True, exist_ok=True)
        extract.extract_book(book)
        read = extract.cached(extract.cache_path(book))
        extra.rename(extra.with_name(extra.name + "-away"))
        assert _files() == before
        assert extract.extract_book(book)[1] == "cached"
        assert extract.cached(extract.cache_path(book)) == read != []


def test_many_folders_find_their_books_without_going_through_all_of_them():
    # Every update does it, for every folder of Markdown: a large library must not wait for minutes.
    books = {f"Shelf/A title of its own {n} (Author {n})": {"files": ["x"], "md": [], "folder": None} for n in range(12_000)}
    folders = {f"Read/{name}": {"files": [], "md": [name], "folder": name} for name in
               (f"nothing here is called this {n}" for n in range(4_000))}
    cut = {"Read/A title of its own 11": {"files": [], "md": ["cut"], "folder": "cut"},
           "Read/A TITLE of its own 77 (Author 77)": {"files": [], "md": ["whole"], "folder": "whole"}}
    started = time.monotonic()
    merged = inventory.merge_orphans({**books, **folders, **cut})
    assert time.monotonic() - started < MATCHING_LIMIT_S
    assert {key: b["md"] for key, b in merged.items() if b["md"] and b["files"]} == {
        "Shelf/A title of its own 11 (Author 11)": ["cut"], "Shelf/A title of its own 77 (Author 77)": ["whole"]}


def test_a_folder_whose_name_was_cut_short_goes_to_the_first_book_that_begins_so():
    books = {key: {"files": ["x"], "md": [], "folder": None} for key in ("The history of lace in Italy", "The history of lace")}
    merged = inventory.merge_orphans({**books, "Read/The history of lac": {"files": [], "md": ["m"], "folder": "f"}})
    assert merged["The history of lace in Italy"]["md"] == ["m"]


def test_loose_files_at_the_top_of_an_added_folder_are_read_as_in_the_first():
    # A stray note there made the whole folder one book of Markdown, and its text books vanished.
    with _library({}, {"notes.md": "x", **{f"{n}.txt": "x" for n in range(9)}}):
        assert _files() == {f"Papers/{n}": [f"Papers/{n}.txt"] for n in range(9)}


def test_the_folders_inside_an_added_folder_become_topics_as_in_the_first():
    # Otherwise a folder with a whole library in it is one topic.
    books = [f"Papers/Lace/{n}" for n in range(3)] + [f"Papers/{n}" for n in range(3)] + [f"Art/{n}" for n in range(3)]
    with _library({}, {}):
        topics = classify_new.folder_topics(books)
        assert [topics[k] for k in ("Papers/Lace/0", "Papers/0", "Art/0")] == ["Lace", "Papers", "Art"]


def test_scans_of_a_disk_that_is_away_do_not_use_up_their_attempts():
    with _library({}, {"Scan.pdf": "x"}) as (_, extra):
        book = inventory.scan()[0]
        out = extract.cache_path(book)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text("")
        ocr.write_ocr_status(out, {"state": "pending", "share": 0, "files": book["files"]})
        assert len(ocr.pending([book], lambda: False)) == 1
        extra.rename(extra.with_name(extra.name + "-away"))
        assert ocr.pending([book], lambda: False) == []


def test_a_folder_taken_out_is_not_mistaken_for_a_missing_disk():
    # It may hold most of the books: that much gone at once otherwise stops the update.
    with _library({"One.pdf": "x"}, {f"{n}.pdf": "x" for n in range(60)}):
        was, update.INVENTORY = update.INVENTORY, inventory.DATA / "inventory.json"
        try:
            update.refresh_inventory()
            places.FOLDERS = {}
            assert update.refresh_inventory()
            assert [b["key"] for b in update.json.loads(update.INVENTORY.read_text())] == ["One"]
        finally:
            update.INVENTORY = was


def test_a_copy_into_the_second_folder_is_waited_for():
    with _library({"One.pdf": "x"}, {"Two.pdf": "x"}) as (_, extra):
        before = update.last_change()
        time.sleep(0.05)
        (extra / "Two.pdf").write_text("more of it")  # changes the file alone, not its folder
        assert update.last_change() > before


def test_a_pdf_is_read_by_the_apps_helper_when_poppler_is_missing():
    helper = Path(tempfile.mkdtemp()) / "zetesis-ocr"
    helper.write_text("#!/bin/sh\nif [ \"$1\" = --info ]; then printf 'Title: T\\nPages: 2\\n'; "
                      "else printf 'first page\\fsecond page\\f'; fi\n")
    helper.chmod(0o755)
    was, path = pdftools.OCR_TOOL, os.environ["PATH"]
    pdftools.OCR_TOOL, os.environ["PATH"] = str(helper), "/usr/bin:/bin"
    try:
        assert [r["text"] for r in extract.pdf_pages("book.pdf")] == ["first page", "second page"]
        assert ocr.page_count(Path("book.pdf")) == 2
        pdftools.OCR_TOOL = None
        try:
            pdftools.text("book.pdf", 10)
        except FileNotFoundError:
            pass  # reported and tried again, not kept as a book without text
        else:
            raise AssertionError("a PDF nothing can read passed for an empty one")
    finally:
        pdftools.OCR_TOOL, os.environ["PATH"] = was, path


def test_the_helper_separates_pages_the_way_the_engine_expects():
    # Runs the real helper, built here from its source, on a PDF of two pages.
    folder = Path(tempfile.mkdtemp())
    source = Path(__file__).resolve().parent.parent / "OCRTool" / "main.swift"
    subprocess.run(["swiftc", "-swift-version", "6", "-o", str(folder / "helper"), str(source)], check=True)
    pages = [b"BT /F1 24 Tf 72 700 Td (%s) Tj ET" % t for t in (b"Alpha one", b"Beta two")]
    objects = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Kids[3 0 R 5 0 R]/Count 2>>"]
    for n, stream in enumerate(pages):
        objects += [b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 612 792]/Contents %d 0 R/Resources<</Font<</F1 7 0 R>>>>>>"
                    % (4 + 2 * n), b"<</Length %d>>stream\n%s\nendstream" % (len(stream), stream)]
    objects += [b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>", b"<</Title(A Title)/Author(Ann Lee)>>"]
    out, at = b"%PDF-1.4\n", []
    for n, body in enumerate(objects, 1):
        at.append(len(out))
        out += b"%d 0 obj%s endobj\n" % (n, body)
    table = b"".join(b"%010d 00000 n \n" % a for a in at)
    out += b"xref\n0 %d\n0000000000 65535 f \n%strailer<</Size %d/Root 1 0 R/Info 8 0 R>>\nstartxref\n%d\n%%%%EOF" % (
        len(at) + 1, table, len(at) + 1, len(out))
    (folder / "two.pdf").write_bytes(out)
    run = lambda flag: subprocess.run([folder / "helper", flag, folder / "two.pdf"], capture_output=True, check=True)
    assert [t.strip() for t in run("--text").stdout.decode().split("\f")] == ["Alpha one", "Beta two", ""]
    assert run("--info").stdout.decode().splitlines() == ["Title: A Title", "Author: Ann Lee", "Pages: 2"]


def test_background_updates_leave_the_app_as_it_was_signed():
    """The agent runs the Python inside the app: a cache file written next to it breaks the app's signature."""
    was = (install_watcher.PLIST, install_watcher.launchctl)
    install_watcher.PLIST = Path(tempfile.mkdtemp()) / "agent.plist"
    install_watcher.launchctl = lambda *args: subprocess.CompletedProcess(args, 0, "", "")
    try:
        assert install_watcher.install() == 0
        env = plistlib.loads(install_watcher.PLIST.read_bytes())["EnvironmentVariables"]
    finally:
        install_watcher.PLIST, install_watcher.launchctl = was
    out = subprocess.run([sys.executable, "-c", "import sys; print(sys.dont_write_bytecode)"], env=env,
                         capture_output=True, text=True, check=True)
    assert out.stdout.strip() == "True"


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
