"""A library folder may come from somebody else: what it holds must not decide where the engine writes.

Run from the repository root:  python3 EngineTests/test_untrusted_library.py  (or with pytest)
"""
import hashlib
import os
import subprocess
import sys
import tempfile
import time
import warnings
import zipfile
from pathlib import Path

os.environ["ZETESIS_LIBRARY"] = tempfile.mkdtemp()  # never the library the shell names: tests write in it
ENGINE = Path(__file__).resolve().parent.parent / "Engine"
sys.path.insert(0, str(ENGINE))

import bounded
import extract
import inventory
import metadata
import ocr
import places
import safewrite

UNTOUCHED = "untouched"
# Far longer than a hostile file needs to stall a pattern that looks back; read in a moment by one that does not.
STALL_CHARS = 400_000
STALL_LIMIT_S = 20


def _engine(home: Path, library: Path, script: str) -> str:
    """What an engine script prints when it runs for library with home as the person's folder."""
    env = {"HOME": str(home), "ZETESIS_LIBRARY": str(library), "PATH": os.environ.get("PATH", ""),
           "PYTHONDONTWRITEBYTECODE": "1"}
    done = subprocess.run([sys.executable, "-B", "-c", script], cwd=ENGINE, env=env, capture_output=True, text=True,
                          check=True)
    return done.stdout.strip()


def _places(folder: Path) -> tuple[Path, Path, Path]:
    """A home, a library with one book, and the folder the engine keeps for that library in the home."""
    home, library = folder / "home", (folder / "library").resolve()
    library.mkdir(parents=True)
    (library / "One (Someone).txt").write_text("a page of text")
    support = home / "Library" / "Application Support" / "Zetesis"
    support.mkdir(parents=True)
    return home, library, support / hashlib.sha1(str(library).encode()).hexdigest()[:12]


def test_a_search_folder_is_used_only_when_this_mac_made_it():
    where = "import config; print(config.DATA)"
    with tempfile.TemporaryDirectory() as tmp:
        home, library, own = _places(Path(tmp))
        legacy = library / "_SEARCH"
        legacy.mkdir()
        # It arrived with the library: nothing here says this Mac ever indexed it.
        assert _engine(home, library, where) == str(own)
        # Indexed here by an earlier version, which kept its data in the library.
        own.with_suffix(".json").write_text("{}")
        assert _engine(home, library, where) == str(legacy)
        # A link in its place leads somewhere the library chose.
        legacy.rmdir()
        elsewhere = Path(tmp) / "elsewhere"
        elsewhere.mkdir()
        legacy.symlink_to(elsewhere)
        assert _engine(home, library, where) == str(own)
        # The data is already in the home: a _SEARCH folder that turns up later is not this library's.
        legacy.unlink()
        legacy.mkdir()
        own.mkdir()
        assert _engine(home, library, where) == str(own)


def test_the_inventory_is_never_written_through_a_link():
    with tempfile.TemporaryDirectory() as tmp:
        home, library, own = _places(Path(tmp))
        victim = Path(tmp) / "victim.txt"
        victim.write_text(UNTOUCHED)
        own.mkdir()
        (own / "inventory.json.tmp").symlink_to(victim)
        _engine(home, library, "import update; update.refresh_inventory()")
        assert victim.read_text() == UNTOUCHED
        assert "One" in (own / "inventory.json").read_text()
        assert not (own / "inventory.json").is_symlink()


def test_a_link_in_the_text_cache_is_never_written_through():
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        victim = folder / "victim.txt"
        victim.write_text(UNTOUCHED)
        out = folder / "7.txt"
        out.with_suffix(".ocr").symlink_to(victim)
        ocr.write_ocr_status(out, {"state": "pending"})
        assert victim.read_text() == UNTOUCHED
        assert ocr.ocr_status(out) == {"state": "pending"}
        # The log is added to, not replaced: a link under its name is refused.
        (folder / "extract.log").symlink_to(victim)
        try:
            safewrite.append(folder / "extract.log").close()
            raise AssertionError("a link was opened for writing")
        except OSError:
            pass
        assert victim.read_text() == UNTOUCHED

def test_markup_made_to_stall_the_reader_is_read_in_time():
    # Each of these makes a pattern that rescans the rest of the text at every sign take minutes.
    hostile = {"tags": "<" * STALL_CHARS, "scripts": "<script" * (STALL_CHARS // 7),
               "images": "![" * (STALL_CHARS // 2), "addresses": "![a](" * (STALL_CHARS // 5),
               "lines": "\n" * (4 * STALL_CHARS)}
    with tempfile.TemporaryDirectory() as tmp:
        book = Path(tmp) / "book.epub"
        with zipfile.ZipFile(book, "w") as z:
            for name, text in hostile.items():
                z.writestr(f"{name}.xhtml", text)
        for name, text in hostile.items():
            (Path(tmp) / f"{name}.md").write_text(text)
        read = ("import sys, pathlib, extract, places; places.ROOT = pathlib.Path(sys.argv[1]);"
                "extract.epub_pages(places.ROOT / 'book.epub');"
                "[extract.md_pages(f) for f in places.ROOT.glob('*.md')]")
        subprocess.run([sys.executable, "-B", "-c", read, tmp], cwd=ENGINE, timeout=STALL_LIMIT_S, check=True,
                       env={**os.environ, "ZETESIS_LIBRARY": tmp})


def test_a_book_holding_more_text_than_any_book_is_cut_short():
    was = getattr(extract, "MAX_EPUB_BYTES", None), getattr(extract, "MAX_TEXT_BYTES", None)
    extract.MAX_EPUB_BYTES, extract.MAX_TEXT_BYTES = 1000, 10
    try:
        with tempfile.TemporaryDirectory() as tmp:
            book = Path(tmp) / "book.epub"
            with zipfile.ZipFile(book, "w") as z:
                for n in range(10):
                    z.writestr(f"{n}.xhtml", f"<p>{'chapter ' * 40}</p>")
            assert [p["page"] for p in extract.epub_pages(book)] == [1, 2, 3]
            # Entries of one name: each is read as itself, not as the last and largest of them.
            with zipfile.ZipFile(book, "w") as z, warnings.catch_warnings():
                warnings.simplefilter("ignore")
                for words in (1, 1, 1, 1, 150):
                    z.writestr("a.xhtml", "word " * words)
            assert sum(len(p["text"]) for p in extract.epub_pages(book)) <= extract.MAX_EPUB_BYTES
            notes = Path(tmp) / "notes.txt"
            notes.write_text("0123456789 and far more than that")
            assert "".join(p["text"] for p in extract.txt_pages(notes)) == "0123456789"
    finally:
        extract.MAX_EPUB_BYTES, extract.MAX_TEXT_BYTES = was


def test_a_link_to_a_file_outside_the_library_is_not_a_book():
    with tempfile.TemporaryDirectory() as tmp:
        library, private = (Path(tmp) / "library").resolve(), (Path(tmp) / "private.txt").resolve()
        library.mkdir()
        private.write_text("not a book")
        (library / "Real.txt").write_text("a book")
        (library / "Alias.txt").symlink_to(library / "Real.txt")
        (library / "Notes.txt").symlink_to(private)
        (library / "Loop.txt").symlink_to(library / "Loop.txt")
        was = places.ROOT, places.FOLDERS
        places.ROOT, places.FOLDERS = library, {}
        try:
            assert sorted(inventory.list_dir(str(library))["f"]) == ["Alias.txt", "Real.txt"]
            # A link listed before it led outside (or before links were looked at) is not read either.
            listed = {"files": ["Real.txt", "Alias.txt", "Notes.txt"], "md": []}
            assert [f.name for f in extract.sources(listed)] == ["Real.txt", "Alias.txt"]
        finally:
            places.ROOT, places.FOLDERS = was


def test_a_link_in_the_place_of_the_topic_folders_is_left_alone():
    # Followed, it had every link of the folder it leads to deleted, and the library's topics put there.
    with tempfile.TemporaryDirectory() as tmp:
        home, library, _ = _places(Path(tmp))
        elsewhere = Path(tmp) / "elsewhere"
        elsewhere.mkdir()
        (elsewhere / "tool").symlink_to("/usr/bin/true")
        for name in ("_Topics", "_ΘΕΜΑΤΑ"):
            (library / name).symlink_to(elsewhere)
            _engine(home, library, "import inventory, json, config, safewrite, make_topic_folders;"
                                   "safewrite.own_folder(config.DATA);"
                                   "config.INVENTORY.write_text(json.dumps(inventory.scan()));"
                                   "make_topic_folders.main()")
            assert [p.name for p in elsewhere.iterdir()] == ["tool"], name
            (library / name).unlink()


def test_an_epub_that_understates_its_size_is_not_unpacked_whole():
    # The size in a zip's directory is the maker's word: 300 KB that said "1000 bytes" took 600 MB of memory.
    # The readers of bzip2 and LZMA give all of it whatever they are asked for.
    for packing in (zipfile.ZIP_DEFLATED, zipfile.ZIP_BZIP2):
        with tempfile.TemporaryDirectory() as tmp:
            book = Path(tmp) / "book.epub"
            with zipfile.ZipFile(book, "w", packing) as z:
                z.writestr("a.opf", b"a" * 200_000_000)
                z.writestr("a.xhtml", b"a" * 200_000_000)
            raw = bytearray(book.read_bytes())
            at = raw.find(b"PK\x01\x02")
            while at >= 0:
                raw[at + 24:at + 28] = (1000).to_bytes(4, "little")
                at = raw.find(b"PK\x01\x02", at + 4)
            book.write_bytes(raw)
            read = ("import sys, resource, extract, metadata\n"
                    "before = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss\n"
                    "for read in (extract.epub_pages, metadata.epub_opf):\n"
                    "    try: read(sys.argv[1])\n"
                    "    except Exception: pass\n"
                    "print((resource.getrusage(resource.RUSAGE_SELF).ru_maxrss - before) // 2**20)")
            used = subprocess.run([sys.executable, "-B", "-c", read, str(book)], cwd=ENGINE, check=True, text=True,
                                  capture_output=True, env={**os.environ, "ZETESIS_LIBRARY": tmp}).stdout
            assert int(used) < 100, f"{used.strip()} MB, packing {packing}"


def test_a_calibre_file_that_leads_out_of_the_library_is_not_read():
    with tempfile.TemporaryDirectory() as tmp:
        library, private = (Path(tmp) / "library").resolve(), Path(tmp) / "private.opf"
        library.mkdir()
        private.write_text('<package xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Private Title</dc:title></package>')
        (library / "metadata.opf").symlink_to(private)
        was = places.ROOT, places.FOLDERS
        places.ROOT, places.FOLDERS = library, {}
        try:
            assert metadata.read([library / "x.txt"]) == {}
        finally:
            places.ROOT, places.FOLDERS = was


def test_a_picture_named_outside_an_added_folder_is_not_the_books():
    with tempfile.TemporaryDirectory() as tmp:
        library, disk = (Path(tmp) / "library").resolve(), (Path(tmp) / "Disk").resolve()
        library.mkdir()
        (disk / "Book").mkdir(parents=True)
        page = disk / "Book" / "Book.md"
        page.write_text("Words enough.\n![a](in.png)\n![b](../on.png)\n![c](../../out.png)\n")
        was = places.ROOT, places.FOLDERS
        places.ROOT, places.FOLDERS = library, {"More": disk}
        try:
            assert extract.md_pages(page)[0]["images"] == ["More/Book/in.png", "More/Book/../on.png"]
        finally:
            places.ROOT, places.FOLDERS = was


def test_a_picture_named_outside_the_library_is_not_the_books():
    with tempfile.TemporaryDirectory() as tmp:
        library = (Path(tmp) / "library").resolve()
        (library / "Book").mkdir(parents=True)
        page = library / "Book" / "Book.md"
        page.write_text("Words enough.\n![a](in.png)\n![b](../art/on.png)\n![c](../../out.png)\n![d](/etc/out.png)\n")
        was = places.ROOT, places.FOLDERS
        places.ROOT, places.FOLDERS = library, {}
        try:
            assert extract.md_pages(page)[0]["images"] == ["Book/in.png", "Book/../art/on.png"]
        finally:
            places.ROOT, places.FOLDERS = was



def test_a_book_that_unfolds_without_end_is_read_as_far_as_the_limit():
    # A small PDF or Word file can hold text that fills the memory; its reader never stops printing it.
    with tempfile.TemporaryDirectory() as tmp:
        for tool in ("pdftotext", "textutil", "djvutxt"):
            endless = Path(tmp) / tool
            endless.write_text("#!/bin/sh\nexec yes 'words without end'\n")
            endless.chmod(0o755)
        read = ("import subprocess, sys; import bounded, extract; bounded.MAX_OUTPUT_BYTES = 100_000; "
                "print([sum(len(p['text']) for p in read('book')) <= 100_000 "
                "for read in (extract.pdf_pages, extract.textutil_pages, extract.djvu_pages)])")
        env = {**os.environ, "ZETESIS_LIBRARY": tmp, "PATH": f"{tmp}:/usr/bin:/bin"}
        # Its memory is capped by the time: what is not stopped is killed by the test before it fills this Mac.
        done = subprocess.run([sys.executable, "-B", "-c", read], cwd=ENGINE, env=env, capture_output=True, text=True,
                              timeout=5, check=True)
        assert done.stdout.strip() == "[True, True, True]"


def test_a_reader_that_never_ends_is_stopped_in_time_and_one_that_fails_says_so():
    started = time.monotonic()
    try:
        bounded.output(["/bin/sleep", "30"], 0.2, check=True)
    except subprocess.TimeoutExpired:
        assert time.monotonic() - started < 10
    else:
        raise AssertionError("a book that was not read was taken for one without text")
    try:
        bounded.output(["/usr/bin/false"], 10, check=True)
    except subprocess.CalledProcessError:
        return
    raise AssertionError("a book that could not be read was taken for one without text")


def test_a_reader_started_by_a_script_is_stopped_in_time_too():
    # Killed alone, the script left the program it had started, which held the engine as long as it liked.
    started = time.monotonic()
    try:
        bounded.output(["/bin/sh", "-c", "sleep 20; true"], 0.2, check=True)
    except subprocess.TimeoutExpired:
        pass
    assert time.monotonic() - started < 10


def test_an_engine_that_is_stopped_does_not_wait_for_the_book_it_reads_nor_keep_half_of_it():
    with tempfile.TemporaryDirectory() as tmp:
        home, library, data = _places(Path(tmp))
        (library / "One (Someone).txt").unlink()
        (library / "Stuck.pdf").write_text("x")
        tool = Path(tmp) / "pdftotext"
        tool.write_text(f"#!/bin/sh\nprintf 'half a page of words'\ntouch '{tmp}/reading'\nsleep 20\n")
        tool.chmod(0o755)
        env = {"HOME": str(home), "ZETESIS_LIBRARY": str(library), "PATH": f"{tmp}:/usr/bin:/bin"}
        engine = subprocess.Popen([sys.executable, "-B", "update.py", "--now"], cwd=ENGINE, env=env,
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            while not (Path(tmp) / "reading").exists():
                assert engine.poll() is None
                time.sleep(0.05)
            engine.terminate()
            engine.wait(timeout=10)
        finally:
            engine.kill()
        assert list((data / "text").glob("*.jsonl")) == []


def test_a_text_cut_at_the_limit_inside_a_letter_keeps_its_letters():
    # Its last letter is half there: the whole of it was then read as another alphabet.
    was, extract.MAX_TEXT_BYTES = extract.MAX_TEXT_BYTES, 7
    try:
        assert extract.decode("λόγος".encode()[:7]) == "λόγ"
        assert extract.decode("café".encode("cp1252")) == "café"
        extract.MAX_TEXT_BYTES = 10
        assert extract.decode("\ufeffλόγος".encode()[:10]) == "λόγ"
    finally:
        extract.MAX_TEXT_BYTES = was


if __name__ == "__main__":
    for name, test in list(globals().items()):
        if name.startswith("test_"):
            test()
            print("ok  ", name)
