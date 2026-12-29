"""Engine rules that decide what a library's books are called, where they belong and what gets OCR.

Run from the repository root:  python3 EngineTests/test_engine.py  (or with pytest)
"""
import json
import os
import signal
import sqlite3
import stat
import subprocess
import sys
import tempfile
import time
import zipfile
from collections import Counter
from pathlib import Path
from typing import ClassVar

os.environ["ZETESIS_LIBRARY"] = tempfile.mkdtemp()  # never the library the shell names: tests write in it
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "Engine"))

import classify_new
import config
import extract
import inventory
import metadata
import ocr


def test_cyrillic_and_greek_names_keep_their_letters():
    # An md folder is matched to its book by normalised name; a name reduced to nothing matches anything.
    assert inventory.norm("Кобзар (Тарас Шевченко)") == "кобзартарасшевченко"
    assert inventory.norm("Ιστορία της Τέχνης") == "ιστορίατηςτέχνης"


def test_calibre_opf_gives_title_author_and_subjects():
    opf = b"""<?xml version='1.0'?><package xmlns="http://www.idpf.org/2007/opf"
      xmlns:dc="http://purl.org/dc/elements/1.1/"><metadata>
      <dc:title>Le Rouge et le Noir</dc:title><dc:creator>Stendhal</dc:creator>
      <dc:subject>Fiction</dc:subject><dc:subject>France</dc:subject></metadata></package>"""
    assert metadata.from_opf(opf) == {"title": "Le Rouge et le Noir", "author": "Stendhal",
                                      "subjects": ["Fiction", "France"]}


def test_pdf_titles_left_by_the_authoring_program_are_ignored():
    for junk in ("Microsoft Word - draft3.docx", "untitled", "layout 1", "C:\\temp\\book.pdf", "0123"):
        assert metadata.from_pdfinfo(f"Title:          {junk}\nAuthor: X\n")["title"] == ""
    assert metadata.from_pdfinfo("Title: Die Traumdeutung\nAuthor: Sigmund Freud\n")["title"] == "Die Traumdeutung"


def test_folders_holding_several_books_become_topics():
    keys = ["Physics/Feynman Lectures", "Physics/QED", "Physics/Optics",
            "Kobzar (Shevchenko)", "Kobzar (Shevchenko)/Kobzar",  # a book's own md folder is not a topic
            "Art/One Book"]
    assert classify_new.folder_topics(keys) == {"Physics/Feynman Lectures": "Physics", "Physics/QED": "Physics",
                                                "Physics/Optics": "Physics"}


def test_ocr_is_wanted_only_when_many_pages_have_no_text():
    assert extract.needs_ocr(pages=300, with_text=0)
    assert extract.needs_ocr(pages=300, with_text=200)
    assert not extract.needs_ocr(pages=300, with_text=296)  # a few blank or plate pages
    assert not extract.needs_ocr(pages=2, with_text=1)



def test_recognised_pages_replace_only_the_empty_pdf_pages():
    rows = [{"src": "pdf", "page": 1, "text": "Title page", "images": []},
            {"src": "pdf", "page": 2, "text": "", "images": []},
            {"src": "md", "page": 2, "text": "marker text", "images": ["a.jpg"]}]
    out = ocr.merged(rows, {2: "recognised words", 3: "more words", 4: ""})
    assert [(r["src"], r["page"], r["text"]) for r in out] == [
        ("pdf", 1, "Title page"), ("md", 2, "marker text"), ("pdf", 2, "recognised words"), ("pdf", 3, "more words")]



def test_a_damaged_epub_does_not_stop_the_update():
    # Its metadata is read on every run until something is stored, so one bad file would fail them all.
    import zipfile
    path = Path(tempfile.mkdtemp()) / "broken.epub"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("content.opf", "<package>" + "x" * 5000 + "</package>")
    raw = bytearray(path.read_bytes())
    start = raw.index(b"content.opf") + len("content.opf")  # just past the local header's name
    raw[start + 10:start + 40] = b"\xff" * 30  # corrupt the deflate stream
    path.write_bytes(bytes(raw))
    assert metadata.read([path]) == {}


def test_embedded_titles_replace_only_uninformative_file_names():
    found = {"a": {"title": "BNCR Tecadigitale", "author": ""},
             "b": {"title": "Die Traumdeutung", "author": "Sigmund Freud"},
             "c": {"title": "Le Rouge et le Noir", "author": ""}}
    inv = [{"key": "a", "title": "Storia della stampa", "author": ""},
           {"key": "b", "title": "traumdeutung scan", "author": ""},
           {"key": "c", "title": "10787525", "author": ""}]
    assert [b["title"] for b in metadata.with_metadata(inv, found)] == [
        "Storia della stampa", "Die Traumdeutung", "Le Rouge et le Noir"]


def test_embedded_titles_written_for_the_web_read_as_text():
    # Library scans carry titles copied from web pages; metadata.json keeps them as they were read.
    found = {"a": {"title": "Lace, its history &amp; manufacture", "author": "Jourdain &amp; Son"}}
    book = metadata.with_metadata([{"key": "a", "title": "cu31924055000339", "author": ""}], found)[0]
    assert (book["title"], book["author"]) == ("Lace, its history & manufacture", "Jourdain & Son")


def test_titles_shared_by_several_books_or_shaped_like_codes_are_not_titles():
    # Digitisation projects stamp their own name into every file; some tools leave a code.
    found = {f"r{i}": {"title": "BNCR Tecadigitale", "author": ""} for i in range(3)}
    found["g"] = {"title": "g1_prnt", "author": "Ralph E. Griswold"}
    found["j"] = {"title": "RSGJ_A_549344 231..257 ++", "author": "Taylor & Francis"}
    inv = [{"key": k, "title": f"larivista-19{k}", "author": ""} for k in found]
    assert [b["title"] for b in metadata.with_metadata(inv, found)] == [b["title"] for b in inv]


def test_recognised_greek_mu_is_the_greek_letter():
    # Tesseract writes the micro sign for μ; left alone, no search for a word with μ would find it.
    out = ocr.merged([], {1: "σκονισ\u00b5ένα βιβλία"})
    assert out[0]["text"] == "σκονισμένα βιβλία"


def test_greek_books_wait_for_tesseract_instead_of_getting_vision_junk():
    greek = {"key": "g", "title": "Η τέχνη της τυπογραφίας", "author": ""}
    latin = {"key": "l", "title": "The art of printing", "author": ""}
    symbol = {"key": "s", "title": "The λ-calculus and α-synuclein", "author": "Ιωάννης Π."}
    runs, waiting = ocr.runnable([(symbol, ["s.pdf"])], tesseract=None)
    assert [b["key"] for b, _, _ in runs] == ["s"] and waiting == 0
    todo = [(greek, ["g.pdf"]), (latin, ["l.pdf"])]
    runs, waiting = ocr.runnable(todo, tesseract=None)
    assert [(b["key"], args) for b, _, args in runs] == [("l", [])] and waiting == 1
    runs, waiting = ocr.runnable(todo, tesseract="/bin/tesseract")
    assert [(b["key"], args) for b, _, args in runs] == [
        ("g", ["--tesseract", "/bin/tesseract", "--greek"]), ("l", ["--tesseract", "/bin/tesseract"])]
    assert waiting == 0


def test_stopping_the_engine_also_stops_the_program_it_is_waiting_for():
    # The app stops the engine with SIGTERM when it quits; the OCR helper must not run on, orphaned.
    engine = Path(__file__).resolve().parent.parent / "Engine"
    script = f"import sys; sys.path.insert(0, {str(engine)!r}); import update, subprocess; " \
             "update.stop_on_sigterm(); subprocess.run(['sleep', '30'])"
    parent = subprocess.Popen([sys.executable, "-c", script])
    child = None
    for _ in range(100):
        found = subprocess.run(["pgrep", "-P", str(parent.pid), "sleep"], capture_output=True, text=True,
                               check=False).stdout.split()
        if found:
            child = int(found[0])
            break
        time.sleep(0.05)
    assert child, "the engine did not start its program"
    parent.send_signal(signal.SIGTERM)
    parent.wait(timeout=5)
    time.sleep(0.2)
    alive = subprocess.run(["kill", "-0", str(child)], capture_output=True, check=False).returncode == 0
    if alive:
        os.kill(child, signal.SIGKILL)
    assert not alive, "the program outlived the engine"


def test_a_huge_entry_in_an_epub_is_not_inflated_into_memory():
    # 30 MB of one letter compresses to a few KB: a hostile EPUB could hold gigabytes like this.
    path = Path(tempfile.mkdtemp()) / "bomb.epub"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("META-INF/container.xml", "<container/>")
        z.writestr("a.opf", "<package>" + " " * 30_000_000 + "</package>")
        z.writestr("ch1.xhtml", "<p>a real chapter of the book</p>")
        z.writestr("ch2.xhtml", "<p>" + "a" * 30_000_000 + "</p>")
    assert [p["text"] for p in extract.epub_pages(path)] == ["a real chapter of the book"]
    assert metadata.epub_opf(path) is None


def test_a_topic_named_dot_dot_stays_inside_the_topic_folder():
    import make_topic_folders
    book = {"key": "k", "files": ["Some Book.pdf"], "folder": ""}
    for name in ("..", ".", "../../etc"):
        links = make_topic_folders.wanted_links([book], {"k": {"topic": name}})
        out = os.path.normpath(make_topic_folders.OUT)
        assert all(os.path.normpath(link).startswith(out + os.sep) for link in links), (name, links)


def test_the_index_folder_is_readable_by_its_owner_only():
    # It holds the full text of every book in the library.
    import update
    folder = Path(tempfile.mkdtemp()) / "Zetesis"
    update.make_private(folder)
    assert stat.S_IMODE(folder.stat().st_mode) == 0o700


def test_a_stopped_engine_says_so_in_the_log():
    # A run of text recognition that ends without a line in the log looks like a crash.
    engine = Path(__file__).resolve().parent.parent / "Engine"
    logfile = Path(tempfile.mkdtemp()) / "engine.log"
    script = f"import sys; sys.path.insert(0, {str(engine)!r}); import logging, time, update; " \
             f"logging.basicConfig(filename={str(logfile)!r}, level=logging.INFO); " \
             "update.stop_on_sigterm(); print('ready', flush=True); time.sleep(30)"
    parent = subprocess.Popen([sys.executable, "-c", script], stdout=subprocess.PIPE)
    parent.stdout.readline()
    parent.send_signal(signal.SIGTERM)
    parent.wait(timeout=5)
    parent.stdout.close()
    assert "stopped" in logfile.read_text()


def test_pages_read_before_the_helper_ran_out_of_time_are_kept():
    # A book that hits the time limit after hours of reading must not lose the pages already read.
    tool = Path(tempfile.mkdtemp()) / "helper"
    tool.write_text('#!/bin/sh\necho \'{"page": 1, "text": "read before the limit"}\'\n'
                    'printf \'{"page": 2, "te\'\nexec sleep 30\n')
    tool.chmod(0o755)
    saved = ocr.OCR_TOOL, ocr.BOOK_TIMEOUT_S, ocr.page_count
    ocr.OCR_TOOL, ocr.BOOK_TIMEOUT_S, ocr.page_count = str(tool), 1, lambda pdf: 0
    try:
        ocr.recognise(Path("book.pdf"), [])
        raise AssertionError("the helper was not stopped at the limit")
    except ocr.CutShort as e:
        assert e.pages == {1: "read before the limit"}
    finally:
        ocr.OCR_TOOL, ocr.BOOK_TIMEOUT_S, ocr.page_count = saved


def test_pages_read_before_the_helper_gave_up_are_kept():
    # The helper ends itself when a page gets no answer from the system; what it read stays.
    tool = Path(tempfile.mkdtemp()) / "helper"
    tool.write_text('#!/bin/sh\necho \'{"page": 1, "text": "read before it gave up"}\'\n'
                    'echo "page 2: no answer" >&2\nexit 3\n')
    tool.chmod(0o755)
    saved = ocr.OCR_TOOL, ocr.page_count
    ocr.OCR_TOOL, ocr.page_count = str(tool), lambda pdf: 0
    try:
        ocr.recognise(Path("book.pdf"), [])
        raise AssertionError("a helper that gave up was taken for one that finished")
    except ocr.CutShort as e:
        assert e.pages == {1: "read before it gave up"}
        assert "page 2: no answer" in str(e)
    finally:
        ocr.OCR_TOOL, ocr.page_count = saved


def test_a_line_separator_inside_a_page_does_not_lose_the_page():
    # The helper leaves U+2028 unescaped in its JSON; only a newline ends one of its lines.
    out = '{"page": 1, "text": "first\u2028second"}\n{"page": 2, "text": "next"}\n'.encode()
    assert ocr.helper_pages(out) == {1: "first\u2028second", 2: "next"}


def _book_in_temp_cache(name: str) -> dict:
    """A one-file .txt book in the library, its cache in a fresh folder (restore extract.CACHE after)."""
    extract.CACHE = Path(tempfile.mkdtemp())
    (config.ROOT / f"{name}.txt").write_text("words on a page", encoding="utf-8")
    return {"id": 1, "key": name, "files": [f"{name}.txt"], "md": []}


def test_a_cached_page_with_a_line_separator_is_read_back_whole():
    # json.dumps leaves U+2028 unescaped; splitting the cache on it made json.loads fail and stopped every update.
    import build_index
    saved = extract.CACHE
    try:
        book = _book_in_temp_cache("separator")
        extract.cache_path(book).write_text('{"src": "pdf", "page": 1, "text": "a b"}\n', encoding="utf-8")
        assert [r["text"] for r in build_index.load_pages(book)] == ["a b"]
        assert [r["text"] for r in ocr.cached_rows(book)] == ["a b"]
    finally:
        extract.CACHE = saved


def test_a_book_that_failed_to_extract_is_tried_again():
    # A timeout or a missing tool must not leave the book cached as empty for ever.
    saved = extract.CACHE, dict(extract.HANDLERS)
    try:
        book = _book_in_temp_cache("flaky")
        extract.HANDLERS[".txt"] = lambda s: (_ for _ in ()).throw(TimeoutError("pdftotext"))
        assert extract.extract_book(book)[2]
        extract.HANDLERS[".txt"] = saved[1][".txt"]
        assert extract.extract_book(book)[1] != "cached"
    finally:
        extract.CACHE = saved[0]
        extract.HANDLERS.clear()
        extract.HANDLERS.update(saved[1])


def test_a_damaged_signature_makes_the_book_be_read_again():
    # A .sig cut short by a crash raised in every later update.
    saved = extract.CACHE
    try:
        book = _book_in_temp_cache("damaged")
        extract.extract_book(book)
        extract.cache_path(book).with_suffix(".sig").write_text('[["damaged.txt", 1', encoding="utf-8")
        assert extract.extract_book(book)[1] == "1 pages"
    finally:
        extract.CACHE = saved


def test_a_book_the_server_times_out_on_does_not_stop_the_others():
    # Books are described newest first: one that times out on every run would block every book after it.
    import embed

    class Alive:
        def __enter__(self):
            return self

        def __exit__(self, *exc):
            return False

        def alive(self):
            return True

    def describe(con, server, book, stamp):
        if book == 1:
            raise TimeoutError("timed out")
        described.append(book)

    model = Path(tempfile.mkdtemp()) / "model.gguf"
    model.write_bytes(b"")
    names = ("stop_orphans", "current_db", "connect", "finish", "waiting", "describe_book", "Server",
             "LLAMA_SERVER", "EMBED_MODEL")
    saved = {n: getattr(embed, n) for n in names}
    described = []
    fakes = {"stop_orphans": lambda: None, "current_db": lambda: model, "connect": lambda db: None,
             "finish": lambda con: None, "waiting": lambda con: [(1, "a"), (2, "b")], "describe_book": describe,
             "Server": lambda *a: Alive(), "LLAMA_SERVER": "llama-server", "EMBED_MODEL": str(model)}
    try:
        for n, v in fakes.items():
            setattr(embed, n, v)
        embed.main(lambda: False)
        assert described == [2]
    finally:
        for n, v in saved.items():
            setattr(embed, n, v)


def test_a_library_that_suddenly_looks_empty_keeps_its_inventory():
    # An unmounted disk leaves an empty mount point; taking it at its word would drop every book's text and vectors.
    import update
    saved = update.INVENTORY, update.inventory.scan
    update.INVENTORY = Path(tempfile.mkdtemp()) / "inventory.json"
    update.INVENTORY.write_text('[{"id": 1, "key": "A Book", "files": ["A Book.pdf"], "md": []}]')
    update.inventory.scan = list
    try:
        update.refresh_inventory()
        raise AssertionError("an empty scan replaced a full inventory")
    except update.LibraryUnreachable:
        assert "A Book" in update.INVENTORY.read_text()
    finally:
        update.INVENTORY, update.inventory.scan = saved


def test_a_library_that_loses_most_of_its_books_at_once_keeps_its_inventory():
    # A sub-folder on a disk that is not mounted takes its books with it; a full rebuild accepts the loss.
    import update
    saved = update.INVENTORY, update.inventory.scan
    books = [{"id": n, "key": f"Book {n}", "files": [f"Book {n}.pdf"], "md": []} for n in range(40)]
    update.INVENTORY = Path(tempfile.mkdtemp()) / "inventory.json"
    update.INVENTORY.write_text(json.dumps(books))
    update.inventory.scan = lambda: books[:10]
    try:
        try:
            update.refresh_inventory(full=False)
            raise AssertionError("losing three books in four was taken at its word")
        except update.LibraryUnreachable:
            assert len(json.loads(update.INVENTORY.read_text())) == 40
        update.refresh_inventory(full=True)
        assert len(json.loads(update.INVENTORY.read_text())) == 10
    finally:
        update.INVENTORY, update.inventory.scan = saved


def test_a_damaged_index_file_is_rebuilt_instead_of_stopping_every_update():
    import build_index
    path = Path(tempfile.mkdtemp()) / "index.db"
    path.write_bytes(b"not a database" * 100)
    assert build_index.current_version(path) != build_index.SCHEMA_VERSION


def _finished_index(path: Path, version: int) -> None:
    con = sqlite3.connect(path)
    con.execute(f"PRAGMA user_version = {version}")
    con.close()


def test_an_index_whose_pointer_was_lost_is_still_used():
    # Without it, a full rebuild would describe every page again: hours of work. A rebuild that was
    # stopped half-way leaves a newer file that is not an index yet.
    import build_index
    import config
    saved = config.APP_SUPPORT, config.POINTER
    config.APP_SUPPORT = Path(tempfile.mkdtemp())
    config.POINTER = config.APP_SUPPORT / "pointer.json"
    try:
        for stamp, version in (("20260101-000000", build_index.SCHEMA_VERSION),
                               ("20260301-000000", build_index.SCHEMA_VERSION), ("20260401-000000", 0)):
            _finished_index(config.APP_SUPPORT / f"{config.LIBRARY_ID}-{stamp}.db", version)
        assert config.current_db().name == f"{config.LIBRARY_ID}-20260301-000000.db"
    finally:
        config.APP_SUPPORT, config.POINTER = saved


def test_an_update_writes_back_a_lost_pointer():
    # The app finds the index only through the pointer.
    import build_index
    import config
    folder = Path(tempfile.mkdtemp())
    names = ("METADATA", "INVENTORY", "TOPICS", "APP_SUPPORT")
    saved = {n: getattr(build_index, n) for n in names}, config.APP_SUPPORT, config.POINTER
    for n in names:
        setattr(build_index, n, folder / n.lower())
    build_index.INVENTORY.write_text("[]")
    config.APP_SUPPORT, config.POINTER = folder, folder / "pointer.json"
    try:
        _index_with_vectors(folder / f"{config.LIBRARY_ID}-20260101-000000.db", {}).close()
        build_index.main(False)
        assert json.loads(config.POINTER.read_text())["db"] == f"{config.LIBRARY_ID}-20260101-000000.db"
    finally:
        for n, v in saved[0].items():
            setattr(build_index, n, v)
        config.APP_SUPPORT, config.POINTER = saved[1], saved[2]


def test_an_index_in_a_folder_named_with_url_characters_opens():
    import build_index
    path = Path(tempfile.mkdtemp()) / "Books #1 ?50% off" / "index.db"
    path.parent.mkdir()
    con = sqlite3.connect(path)
    con.execute("PRAGMA user_version = 7")
    con.close()
    assert build_index.current_version(path) == 7


def test_a_rebuild_into_a_fixed_index_path_does_not_delete_the_index_it_copies_from():
    import config
    saved = os.environ.get("ZETESIS_DB")
    os.environ["ZETESIS_DB"] = str(Path(tempfile.mkdtemp()) / "index.db")
    try:
        assert config.new_db_path() != config.current_db()
        config.new_db_path().write_text("new")
        config.point_to(config.new_db_path())
        assert config.current_db().read_text() == "new"
    finally:
        if saved is None:
            os.environ.pop("ZETESIS_DB")
        else:
            os.environ["ZETESIS_DB"] = saved


def test_a_djvu_copy_of_a_book_is_not_indexed_twice():
    import build_index
    words = "words " * 200
    both = build_index.dedupe([{"src": "pdf", "page": 1, "text": words}, {"src": "djvu", "page": 1, "text": words}])
    assert [r["src"] for r in both] == ["pdf"]
    djvu_and_epub = build_index.dedupe([{"src": "djvu", "page": 1, "text": words},
                                        {"src": "epub", "page": 1, "text": words}])
    assert [r["src"] for r in djvu_and_epub] == ["djvu"]


def test_a_stopped_extraction_does_not_wait_for_every_queued_book():
    # SIGTERM becomes SystemExit; the pool used to finish the whole library before letting go.
    saved = extract.CACHE, extract.INVENTORY, extract.DATA, extract.extract_book
    folder = Path(tempfile.mkdtemp())
    extract.CACHE, extract.INVENTORY, extract.DATA = folder / "text", folder / "inventory.json", folder
    extract.INVENTORY.write_text(json.dumps([{"id": n, "key": f"b{n}", "files": [], "md": []} for n in range(200)]))
    started = []

    def slow(book):
        started.append(book["id"])
        if book["id"] == 0:
            raise SystemExit(143)
        time.sleep(0.02)
        return book["id"], "cached", None

    extract.extract_book = slow
    try:
        extract.main()
        raise AssertionError("the stop was lost")
    except SystemExit:
        time.sleep(0.2)
        assert len(started) < 50
    finally:
        extract.CACHE, extract.INVENTORY, extract.DATA, extract.extract_book = saved


def test_scanned_books_read_in_quick_succession_are_indexed_together():
    # Each index pass reads every book's cache: one per recognised book made OCR of thousands quadratic.
    import update
    builds = []
    saved = update.ocr.main, update.build_index.main
    update.ocr.main = lambda should_stop, on_book: [on_book() for _ in range(10)] and 10
    update.build_index.main = lambda full=False: builds.append(full) or 0
    try:
        update.recognise_scans(time.time())
    finally:
        update.ocr.main, update.build_index.main = saved
    assert len(builds) == 2  # the first book at once, the rest at the end


def test_a_failed_recognition_is_tried_again_later_but_not_for_ever():
    # A helper killed by sleep or a timeout used to abandon the book's OCR for good.
    saved = extract.CACHE
    try:
        book = _book_in_temp_cache("scan")
        out = extract.cache_path(book)
        out.write_text("", encoding="utf-8")
        failed = {"state": "failed", "error": "timeout", "files": ["scan.pdf"], "share": 0.1}
        cases = [(1, time.time() - 2 * ocr.RETRY_AFTER_S, True), (1, time.time(), False),
                 (ocr.MAX_ATTEMPTS, time.time() - 2 * ocr.RETRY_AFTER_S, False)]
        for attempts, at, retried in cases:
            extract.write_ocr_status(out, dict(failed, attempts=attempts, at=at))
            assert bool(ocr.pending([book], lambda: False)) == retried, (attempts, at)
    finally:
        extract.CACHE = saved


def test_llama_server_is_stopped_when_its_start_is_interrupted():
    import embed
    server = embed.Server("llama-server", "model.gguf")
    saved = embed.subprocess.Popen
    embed.subprocess.Popen = lambda *a, **k: saved(["/bin/sleep", "30"])
    saved_open = embed.DIRECT.open
    embed.DIRECT.open = lambda *a, **k: (_ for _ in ()).throw(SystemExit(143))
    try:
        server.__enter__()
        raise AssertionError("the stop was lost")
    except SystemExit:
        assert server.process.poll() is not None
    finally:
        embed.subprocess.Popen, embed.DIRECT.open = saved, saved_open
        if server.process and server.process.poll() is None:
            server.process.kill()


def test_a_stranger_that_answers_on_the_port_of_llama_server_is_not_llama_server():
    # The port is chosen free and then given to llama-server: another program of the Mac can take it in
    # between and say that it is ready. The key and the pages must not go to it.
    import threading
    from http.server import BaseHTTPRequestHandler, HTTPServer

    import embed

    class Ready(BaseHTTPRequestHandler):
        def do_GET(self) -> None:
            self.send_response(200)
            self.send_header("Content-Length", "0")
            self.end_headers()

        def log_message(self, *_: object) -> None:
            pass

    server = embed.Server("llama-server", "model.gguf")
    stranger = HTTPServer(("127.0.0.1", server.port), Ready)
    threading.Thread(target=stranger.serve_forever, daemon=True).start()
    saved = embed.subprocess.Popen
    embed.subprocess.Popen = lambda command, **k: saved(["/bin/sleep", "30"] if command[0] == "llama-server" else command, **k)
    try:
        server.__enter__()
        raise AssertionError("a stranger was taken for llama-server")
    except embed.ServerError:
        assert server.process.poll() is not None
    finally:
        embed.subprocess.Popen = saved
        stranger.shutdown()
        stranger.server_close()
        if server.process and server.process.poll() is None:
            server.process.kill()


def test_the_key_and_the_pages_do_not_go_through_a_proxy():
    # A Mac can be set to send its web traffic through a proxy. What goes to llama-server is for this Mac only.
    import threading
    from http.server import BaseHTTPRequestHandler, HTTPServer

    import embed

    seen = []

    class Proxy(BaseHTTPRequestHandler):
        def do_POST(self) -> None:
            seen.append(self.headers.get("Authorization"))
            self.send_response(502)
            self.send_header("Content-Length", "0")
            self.end_headers()

        def log_message(self, *_: object) -> None:
            pass

    proxy = HTTPServer(("127.0.0.1", 0), Proxy)
    threading.Thread(target=proxy.serve_forever, daemon=True).start()
    saved = {name: os.environ.get(name) for name in ("http_proxy", "no_proxy")}
    os.environ["http_proxy"] = f"http://127.0.0.1:{proxy.server_address[1]}"
    os.environ.pop("no_proxy", None)
    saved_opener, embed.urllib.request._opener = embed.urllib.request._opener, None  # as in an engine just started
    server = embed.Server("llama-server", "model.gguf")
    server.process = subprocess.Popen(["/bin/sleep", "30"])
    try:
        server.embed(["a page"])
    except (OSError, embed.ServerError):
        pass
    finally:
        server.process.kill()
        proxy.shutdown()
        proxy.server_close()
        embed.urllib.request._opener = saved_opener
        for name, value in saved.items():
            os.environ.pop(name, None) if value is None else os.environ.__setitem__(name, value)
    assert not seen, "the key went to the proxy"


def test_a_book_that_keeps_failing_is_tried_only_a_few_times():
    # A .djvu beside a book while djvutxt is missing fails the same way on every run.
    saved = extract.CACHE, dict(extract.HANDLERS)
    try:
        book = _book_in_temp_cache("stubborn")
        extract.HANDLERS[".txt"] = lambda s: (_ for _ in ()).throw(FileNotFoundError("djvutxt"))
        statuses = [extract.extract_book(book)[1] for _ in range(extract.MAX_ATTEMPTS + 2)]
        assert statuses.count("cached") == 2, statuses
    finally:
        extract.CACHE = saved[0]
        extract.HANDLERS.clear()
        extract.HANDLERS.update(saved[1])


def test_trying_a_book_again_keeps_its_recognised_pages():
    # Hours of OCR must not be thrown away because another file of the book could not be read.
    saved = extract.CACHE, dict(extract.HANDLERS)
    try:
        book = _book_in_temp_cache("scanned")
        (config.ROOT / "scanned.djvu").write_text("")
        book = dict(book, files=["scanned.txt", "scanned.djvu"])
        extract.HANDLERS[".txt"] = lambda s: [{"src": "pdf", "page": 1, "text": ""}]
        extract.HANDLERS[".djvu"] = lambda s: (_ for _ in ()).throw(FileNotFoundError("djvutxt"))
        extract.extract_book(book)
        out = extract.cache_path(book)
        out.write_text(json.dumps({"src": "pdf", "page": 1, "text": "recognised " * 20}) + "\n", encoding="utf-8")
        extract.write_ocr_status(out, {"state": "done"})
        extract.extract_book(book)
        assert "recognised" in out.read_text(encoding="utf-8")
        assert extract.ocr_status(out) == {"state": "done"}
    finally:
        extract.CACHE = saved[0]
        extract.HANDLERS.clear()
        extract.HANDLERS.update(saved[1])


def test_a_pdf_with_text_only_on_its_cover_does_not_hide_the_djvu():
    import build_index
    words = "words " * 200
    rows = build_index.dedupe([{"src": "pdf", "page": 1, "text": "Copyright 2001"}]
                              + [{"src": "djvu", "page": p, "text": words} for p in (1, 2, 3)])
    assert [r["src"] for r in rows] == ["djvu", "djvu", "djvu"]


def test_an_index_pass_that_fails_during_recognition_is_not_run_again():
    import update
    builds = []

    def broken(full=False):
        builds.append(full)
        raise RuntimeError("disk full")

    saved = update.ocr.main, update.build_index.main
    update.ocr.main = lambda should_stop, on_book: on_book()
    update.build_index.main = broken
    try:
        update.recognise_scans(time.time())
        raise AssertionError("the failure was hidden")
    except RuntimeError as e:
        assert str(e) == "disk full"
    finally:
        update.ocr.main, update.build_index.main = saved
    assert len(builds) == 1


def _index_with_vectors(path: Path, stamps: dict) -> "sqlite3.Connection":
    """An index with one page per book, each page described by a vector."""
    import build_index
    con = build_index.connect(path)
    con.executescript(build_index.SCHEMA)
    con.execute(f"PRAGMA user_version = {build_index.SCHEMA_VERSION}")
    for book, stamp in stamps.items():
        con.execute("INSERT INTO books(id, key, text_stamp) VALUES(?, ?, ?)", (book, f"book{book}", stamp))
        build_index.insert_pages(con, book, [{"src": "pdf", "page": 1, "text": f"text of book {book}"}])
        con.execute("INSERT INTO vectors VALUES(?, ?)", (book << build_index.PAGE_BITS, b"v"))
        con.execute("INSERT INTO embedded VALUES(?, ?, 'bge-m3')", (book, stamp))
    con.commit()
    return con


def test_a_full_rebuild_keeps_the_vectors_of_books_whose_text_did_not_change():
    # Describing a large library takes hours: a rebuild must not throw that away, nor keep a changed book's.
    import build_index
    folder = Path(tempfile.mkdtemp())
    _index_with_vectors(folder / "old.db", {1: "same", 2: "before"}).close()
    new = build_index.connect(folder / "new.db")
    new.executescript(build_index.SCHEMA)
    new.execute(f"PRAGMA user_version = {build_index.SCHEMA_VERSION}")
    new.executemany("INSERT INTO books(id, key, text_stamp) VALUES(?, ?, ?)", [(1, "book1", "same"), (2, "book2", "after")])
    build_index.carry_vectors(new, folder / "old.db")
    assert [r[0] for r in new.execute("SELECT book FROM embedded")] == [1]
    assert [r[0] >> build_index.PAGE_BITS for r in new.execute("SELECT id FROM vectors")] == [1]


def test_reindexing_a_book_drops_the_vectors_of_its_old_pages():
    # Page ids are reused when a book's text changes: an old vector would describe the wrong page.
    import build_index
    con = _index_with_vectors(Path(tempfile.mkdtemp()) / "index.db", {1: "a", 2: "b"})
    build_index.delete_pages(con, 1)
    assert [r[0] >> build_index.PAGE_BITS for r in con.execute("SELECT id FROM vectors")] == [2]
    # The app trusts a book's embedded row: while it stays, the app keeps searching the old vectors.
    assert [r[0] for r in con.execute("SELECT book FROM embedded")] == [2]


def test_moving_books_keeps_their_tags_and_marks_only_what_a_person_checked():
    # Renaming a topic moves its automatic books too: they must stay automatic, or they would never be suggested
    # a better topic again. Tags must survive every move.
    import set_topic
    topics = {"a": {"topic": "Old", "tags": ["x"], "auto": True}, "b": {"topic": "Old", "tags": ["z"], "auto": True},
              "c": {"topic": "Other", "tags": ["y"]}}
    moved = set_topic.moved(topics, [{"key": "a", "topic": "New", "auto": False}, {"key": "b", "topic": "New", "auto": True},
                                     {"key": "d", "topic": "New", "auto": False}])
    assert moved == {"a": {"topic": "New", "tags": ["x"]}, "b": {"topic": "New", "tags": ["z"], "auto": True, "rule": 1, "numbered": True},
                     "c": {"topic": "Other", "tags": ["y"]}, "d": {"topic": "New", "tags": []}}
    assert topics["a"]["topic"] == "Old"


def _axis(*weights: float) -> list:
    """A vector along the first axes, long enough for the model's size."""
    return list(weights) + [0.0] * (1024 - len(weights))


def _described(vectors: dict) -> dict:
    import book_vectors
    import embed
    return {key: book_vectors.decode(embed.quantize(v)) for key, v in vectors.items()}


def test_a_new_book_takes_the_topic_of_the_books_it_resembles():
    vectors = _described({"t1": _axis(1, 0.1), "t2": _axis(1, 0.2), "m1": _axis(0.1, 1), "new": _axis(1, 0.15)})
    topics = {"t1": {"topic": "Textiles"}, "t2": {"topic": "Textiles"}, "m1": {"topic": "Maths"}}
    assert classify_new.resembling("new", vectors, topics) == "Textiles"


def test_a_book_between_two_topics_is_left_for_the_person_to_decide():
    vectors = _described({"t1": _axis(1, 0), "m1": _axis(0, 1), "new": _axis(1, 1)})
    topics = {"t1": {"topic": "Textiles"}, "m1": {"topic": "Maths"}}
    assert classify_new.resembling("new", vectors, topics) == ""


def test_topics_a_person_checked_count_more_than_guesses():
    # Two equally close books, one filed by hand: alone it has 2/3 of the vote, which is enough to decide.
    vectors = _described({"hand": _axis(1, 0.1), "auto": _axis(1, 0, 0.1), "new": _axis(1)})
    topics = {"hand": {"topic": "Textiles"}, "auto": {"topic": "Maths", "auto": True}}
    assert classify_new.resembling("new", vectors, topics) == "Textiles"


def _shelf(topic: str, books: dict, auto: bool = False) -> dict:
    return {key: {"topic": topic, **({"auto": True} if auto else {})} for key in books}


def test_guesses_do_not_keep_a_shelf_of_the_wrong_books_together():
    # 181 books on type stood under Human Machine Interface, each voted there by the ones before it.
    right, wrong = {f"HCI/{n}": _axis(0, 1, 0.01 * n) for n in range(3)}, {f"g{n}": _axis(1, 0, 0.01 * n) for n in range(9)}
    type_books = {f"t{n}": _axis(1, 0.3, 0.01 * n) for n in range(3)}
    vectors = _described({**right, **wrong, **type_books, "new": _axis(1, 0.05)})
    topics = {**_shelf("HCI", right, auto=True), **_shelf("HCI", wrong, auto=True), **_shelf("Type", type_books)}
    assert classify_new.resembling("new", vectors, topics) == "Type"


def test_a_shelf_that_nobody_sorted_still_takes_books():
    # With fewer than three books placed by a person, the guesses speak for the topic: a new library has no others.
    vectors = _described({"a": _axis(1), "b": _axis(1, 0.1), "c": _axis(0, 1), "new": _axis(1, 0.05)})
    topics = {**_shelf("Textiles", ["a", "b"], auto=True), **_shelf("Maths", ["c"], auto=True)}
    assert classify_new.resembling("new", vectors, topics) == "Textiles"


def test_the_name_of_a_topic_decides_between_two_that_the_text_does_not():
    vectors = _described({"t1": _axis(1, 0, 0.5), "m1": _axis(0, 1, 0.5), "new": _axis(1, 1, 0.5)})
    topics = {"t1": {"topic": "Textiles"}, "m1": {"topic": "Maths"}}
    names = _described({"Textiles": _axis(1, 0.4), "Maths": _axis(0, 0, 1)})
    assert classify_new.resembling("new", vectors, topics) == ""
    assert classify_new.resembling("new", vectors, topics, {t: [v] for t, v in names.items()}) == "Textiles"


def test_only_guesses_are_reconsidered_and_only_once():
    near, far = {f"t{n}": _axis(1, 0.01 * n) for n in range(9)}, {f"m{n}": _axis(0, 1, 0.01 * n) for n in range(3)}
    guessed = {"wrong": _axis(1, 0.02), "Maths/kept": _axis(1, 0.03), "hand": _axis(1, 0.04), "right": _axis(0.02, 1)}
    vectors = _described({**near, **far, **guessed})
    topics = {**_shelf("Textiles", near), **_shelf("Maths", far), **_shelf("Maths", ["wrong", "Maths/kept", "right"], auto=True),
              "hand": {"topic": "Maths"}, "gone": {"topic": "Maths", "auto": True}}
    judged = classify_new.reconsidered(topics, vectors, {})
    assert {k: (e["topic"], e.get("was")) for k, e in judged.items()} == {"wrong": ("Textiles", "Maths"), "right": ("Maths", None)}
    assert classify_new.reconsidered({**topics, **judged}, vectors, {}) == {}


def test_a_guess_that_nothing_speaks_for_leaves_its_shelf_for_the_likeliest():
    # The annuals of the Type Directors Club stayed among the interfaces: they are as much of type as of graphics.
    shelves = {"Type": _axis(1, 0.9), "Graphics": _axis(0.9, 1), "HCI": _axis(0, 0, 1)}
    books = {f"{topic}{n}": [*axis[:3], 0.01 * n, *axis[4:]] for topic, axis in shelves.items() for n in range(3)}
    vectors = _described({**books, "annual": _axis(1, 0.97)})
    topics = {**{key: {"topic": key[:-1]} for key in books}, "annual": {"topic": "HCI", "auto": True}}
    assert classify_new.resembling("annual", vectors, topics) == ""
    assert classify_new.reconsidered(topics, vectors, {})["annual"]["topic"] == "Type"
    # An unsorted book stays so until something is sure.
    topics["annual"]["topic"] = ""
    assert classify_new.reconsidered(topics, vectors, {})["annual"]["topic"] == ""


def test_the_only_book_of_a_topic_is_not_taken_from_it():
    # Nothing else speaks for its topic, which is not the same as speaking against it: subjects of one book vanished.
    others = {f"{topic}{n}": _axis(*axis, 0.01 * n) for topic, axis in {"Type": (1, 0.9), "Maths": (0.9, 1)}.items() for n in range(3)}
    vectors = _described({**others, "alone": _axis(1, 0.97)})
    topics = {**{key: {"topic": key[:-1]} for key in others}, "alone": {"topic": "Gardening", "auto": True}}
    assert classify_new.reconsidered(topics, vectors, {})["alone"]["topic"] == "Gardening"


def test_what_a_person_accepted_in_bulk_is_not_judged_again():
    import set_topic
    near = {f"t{n}": _axis(1, 0.01 * n) for n in range(9)}
    vectors = _described({**near, "far": _axis(0, 1), "far2": _axis(0, 1, 0.1), "book": _axis(1, 0.02)})
    topics = {**_shelf("Textiles", near), **_shelf("Maths", ["far", "far2"]), "book": {"topic": "Textiles", "auto": True}}
    accepted = set_topic.moved(topics, [{"key": "book", "topic": "Maths", "auto": True}])
    assert classify_new.reconsidered(accepted, vectors, {}) == {}


def test_a_number_that_is_part_of_a_topics_name_stays():
    import witnesses
    names = ["3D Printing", "20th Century Art", "1984", "03ALGORITHMS", "2. Type & Letters"]
    assert [witnesses.parts_of_name(n) for n in names] == [
        ["3d printing"], ["20th century art"], ["1984"], ["algorithms"], ["type", "letters", "type & letters"]]


def test_guesses_are_not_judged_while_the_books_are_half_described():
    # The library changed and describing stopped: judged now, they would never be judged by all their neighbours.
    import update
    judged, saved = [], (update.book_vectors.available, update.book_vectors.main, update.classify_new.reconsider, update.moved_on)
    update.book_vectors.available, update.book_vectors.main = lambda: True, lambda _: 1
    update.classify_new.reconsider = lambda: judged.append(1) or 0
    try:
        for has_moved in (True, False):
            update.moved_on = lambda _, moved=has_moved: moved
            update.describe_books(0)
            assert len(judged) == (0 if has_moved else 1)
    finally:
        update.book_vectors.available, update.book_vectors.main, update.classify_new.reconsider, update.moved_on = saved


def test_the_pages_of_a_word_are_counted_once_for_all_the_new_books():
    # Common words are on most pages of the library: counted anew for each book, sorting took minutes.
    con, asked = sqlite3.connect(":memory:"), []
    con.execute("CREATE TABLE temp.vocab(term TEXT, doc INTEGER)")
    con.executemany("INSERT INTO temp.vocab VALUES(?, ?)", [("temple", 5), ("column", 2), ("with", 90)])
    con.set_trace_callback(asked.append)
    known = {}
    first = classify_new.distinctive(con, Counter({"temple": 1, "with": 9, "unheard": 3}), 100, known)
    second = classify_new.distinctive(con, Counter({"temple": 1, "column": 1, "unheard": 3}), 100, known)
    assert (first, second) == (["temple"], ["column", "temple"])
    assert ["'temple'" in question for question in asked] == [True, False]


def test_a_book_unlike_every_other_is_not_filed_under_the_only_topic():
    # With one topic in the library the vote is always unanimous; only closeness tells a stranger apart.
    vectors = _described({"t1": _axis(1), "t2": _axis(1, 0.1), "new": _axis(0.55, 0, 0.84)})
    topics = {"t1": {"topic": "Textiles"}, "t2": {"topic": "Textiles"}}
    assert classify_new.resembling("new", vectors, topics) == ""


class _FakeServer:
    """Answers with one vector per text; a text with "bad" in it fails its whole request."""
    asked: ClassVar[list] = []

    def __init__(self, *_: object) -> None:
        pass

    def __enter__(self):
        return self

    def __exit__(self, *exc: object) -> bool:
        return False

    def alive(self) -> bool:
        return True

    def embed(self, texts: list) -> list:
        if any("bad" in t for t in texts):
            raise TimeoutError("timed out")
        _FakeServer.asked += texts
        return [_axis(1) for _ in texts]


def _with_fake_server(run) -> None:
    import book_vectors
    folder = Path(tempfile.mkdtemp())
    model = folder / "model.gguf"
    model.write_bytes(b"")
    fakes = {"Server": _FakeServer, "LLAMA_SERVER": "llama-server", "EMBED_MODEL": str(model),
             "BOOK_VECTORS": folder / "lib.vectors.db", "stop_orphans": lambda: None}
    saved = {n: getattr(book_vectors, n) for n in fakes}
    _FakeServer.asked = []
    try:
        for n, v in fakes.items():
            setattr(book_vectors, n, v)
        run(book_vectors)
    finally:
        for n, v in saved.items():
            setattr(book_vectors, n, v)


def _book(title: str) -> dict:
    return {"key": title, "id": title, "title": title, "author": "", "files": [], "md": [], "folder": None, "images": 0}


def test_only_new_or_changed_books_are_described_again():
    def run(book_vectors):
        book_vectors.refresh([_book("one"), _book("two")])
        _FakeServer.asked = []
        book_vectors.refresh([_book("one"), _book("two"), _book("three")])
        assert {t.split(".")[0] for t in _FakeServer.asked} == {"three"}
        assert set(book_vectors.load()) == {"one", "two", "three"}
    _with_fake_server(run)


def test_a_book_the_model_fails_on_does_not_cost_its_batch():
    def run(book_vectors):
        book_vectors.refresh([_book("one"), _book("bad"), _book("two")])
        assert set(book_vectors.load()) == {"one", "two"}
    _with_fake_server(run)


def test_sorting_by_meaning_never_stops_an_update():
    # Classifying comes before indexing: a damaged vector file or a vanished server must cost only the vote.
    def run(book_vectors):
        book_vectors.BOOK_VECTORS.write_bytes(b"not a database" * 100)
        assert classify_new.from_vectors([_book("new")], {"old": {"topic": "Maths"}}, "") == {}
        book_vectors.refresh([_book("old")])  # the damaged file was replaced
        assert set(book_vectors.load()) == {"old"}

        def vanished(*_: object) -> None:
            raise FileNotFoundError("llama-server")
        book_vectors.Server, book_vectors.books_of_library = vanished, lambda: [_book("new")]
        assert classify_new.from_vectors([_book("new")], {"old": {"topic": "Maths"}}, "") == {}
    import book_vectors
    library = book_vectors.books_of_library
    try:
        _with_fake_server(run)
    finally:
        book_vectors.books_of_library = library


def test_books_that_left_the_library_lose_their_vectors():
    # A topic entry outlives its book (a disk may come back), so a vector left behind would go on voting.
    def run(book_vectors):
        book_vectors.refresh([_book("one"), _book("two")])
        book_vectors.forget_all_but(["one"])
        assert set(book_vectors.load()) == {"one"}
    _with_fake_server(run)


def test_an_update_hands_back_the_wal_while_the_app_has_the_index_open():
    # The app keeps the index open, so closing the engine's connection leaves the WAL at its peak
    # size: 266 MB stayed beside a 1.3 GB index. finish() must shrink it to nothing.
    import build_index
    path = Path(tempfile.mkdtemp()) / "index.db"
    _index_with_vectors(path, {1: "a"}).close()
    app = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    app.execute("SELECT count(*) FROM books").fetchone()
    con = build_index.connect(path)
    for book in range(2, 40):
        con.execute("INSERT INTO books(id, key) VALUES(?, ?)", (book, f"book{book}"))
        build_index.insert_pages(con, book, [{"src": "pdf", "page": n, "text": "words " * 400} for n in range(20)])
    con.commit()
    build_index.finish(con)
    assert Path(f"{path}-wal").stat().st_size == 0
    app.close()


def test_books_that_share_a_title_keep_their_own_markdown():
    # One book's text under another's name sends a search to the wrong book.
    def books_of(entries: list) -> dict:
        root = Path(tempfile.mkdtemp())
        for rel in entries:
            (root / rel).parent.mkdir(parents=True, exist_ok=True)
            (root / rel).write_text("x")
        root_was, cache_was = inventory.ROOT, inventory.DIR_CACHE
        inventory.ROOT, inventory.DIR_CACHE = root, root / ".dirs.json"
        inventory.DATA = root
        try:
            return {b["key"]: b["md"] for b in inventory.scan()}
        finally:
            inventory.ROOT, inventory.DIR_CACHE = root_was, cache_was

    chen, chiang = "Chinese Calligraphy (Chen Tingyou)", "Chinese Calligraphy (Chiang Yee)"
    md = f"{chiang}/{chiang}.md"
    assert books_of([f"{chen}.pdf", f"{chiang}.pdf", md]) == {chen: [], chiang: [md]}
    assert books_of([f"{chen}.pdf", md])[chen] == []
    assert books_of([f"{chen}.pdf", f"md/{md}"])[chen] == []
    # The same author, written the other way round, is still the same book.
    turned = "Chinese Calligraphy (Yee, Chiang)/book.md"
    assert books_of([f"{chiang}.pdf", turned]) == {chiang: [turned]}
    # So is one whose name lost its accents.
    plain = "Raster Systems (Josef Muller)/book.md"
    assert books_of(["Raster Systems (Müller).pdf", plain]) == {"Raster Systems (Müller)": [plain]}


def test_a_book_that_only_gained_notes_is_not_read_again():
    # A note written in a PDF changes its size; the next update used to extract, recognise and describe it anew.
    import noted
    saved = extract.CACHE
    try:
        book = _book_in_temp_cache("noted")
        out, file = extract.cache_path(book), config.ROOT / "noted.txt"
        out.write_text("", encoding="utf-8")
        before = file.stat().st_size
        extract.write_signature(out.with_suffix(".sig"), extract.signature(extract.sources(book)))
        file.write_text("words on a page, and a note in the margin", encoding="utf-8")
        assert not extract.is_fresh(out, extract.sources(book))
        # The file was not the one the text was read from when the note went in: its text may be another.
        assert not noted.accept(book, before + 1)
        assert not extract.is_fresh(out, extract.sources(book))
        assert noted.accept(book, before)
        assert extract.is_fresh(out, extract.sources(book))
        # Another file is another text: that book is read again.
        (config.ROOT / "noted.pdf").write_bytes(b"%PDF-1.4")
        more = dict(book, files=["noted.txt", "noted.pdf"])
        assert not noted.accept(more, file.stat().st_size)
        assert not extract.is_fresh(out, extract.sources(more))
    finally:
        extract.CACHE = saved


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
