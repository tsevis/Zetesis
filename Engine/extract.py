"""Extract text per page from every book in the inventory into the text cache, text/<sha1(key)>.jsonl.

Each line: {"src": "pdf"|"md"|"epub"|"txt", "page": int, "text": str, "images": [rel paths]}
Re-runnable: a book is skipped while its sources are the files, at the sizes, its cache was built from.
DjVu needs djvutxt (brew install djvulibre); Word, RTF and OpenDocument files go through macOS's textutil.
A PDF whose pages are mostly images is marked for text recognition (ocr.py), in <cache>.ocr.

Books whose file name does not name the author also get their embedded title and author, in
metadata.json (see metadata.py).
"""
import codecs
import hashlib
import html
import json
import os
import re
import subprocess
import zipfile
from concurrent.futures import ThreadPoolExecutor, as_completed
from itertools import accumulate
from pathlib import Path

import bounded
import metadata
import pdftools
import places
import safewrite
from config import CACHE, DATA, INVENTORY, METADATA
from places import gone, in_library, place, relative

PDF_TIMEOUT_S = 600
WORKERS = 4
# A book whose files could not be read for a reason that may pass is read this many times in all.
MAX_ATTEMPTS = 3
MD_CHUNK_CHARS = 3000
MIN_PAGE_CHARS = 3
TOOL_TIMEOUT_S = 300
# A page with less text than this counts as an image for text recognition.
OCR_MIN_CHARS = 20
# An EPUB entry inflating past this is a zip bomb, not a chapter (the largest in a 36-EPUB library: 0.4 MB).
MAX_ENTRY_BYTES = 20_000_000
# All the chapters of one EPUB together, and one text or Markdown file: what is past this is not read.
MAX_EPUB_BYTES = 100_000_000
MAX_TEXT_BYTES = bounded.MAX_OUTPUT_BYTES
OCR_MIN_MISSING = 3
OCR_MISSING_SHARE = 0.1

# No book has a page of seven digits, and a number past 63 bits cannot be stored.
PAGE_MARK = re.compile(r'_page_(\d{1,6})_|<span id="page-(\d{1,6})-')
# None of these looks past the next sign that could start the same thing again: a file of nothing but
# such signs is read once, not once for each of them.
IMG_REF = re.compile(r"!\[[^\[\]]*\]\(([^()]+)\)")
TAG = re.compile(r"<[^<>]+>")
UNSHOWN = ("script", "style")
UNSHOWN_OPENS = re.compile(r"(?i)<(script|style)\b")
UNSHOWN_CLOSES = {kind: re.compile(f"(?i)</{kind}>") for kind in UNSHOWN}


def needs_ocr(pages: int, with_text: int) -> bool:
    """Worth recognising: more than a few pages, and a tenth of the book, are images without text."""
    missing = pages - with_text
    return missing >= max(OCR_MIN_MISSING, pages * OCR_MISSING_SHARE)


def paged(src, text):
    """Rows of a text whose pages are separated by form feeds (pdftotext, djvutxt)."""
    return [{"src": src, "page": i + 1, "text": t.strip(), "images": []}
            for i, t in enumerate(text.split("\f")) if len(t.strip()) >= MIN_PAGE_CHARS]


def pdf_text(path):
    return pdftools.text(path, PDF_TIMEOUT_S)


def pdf_pages(path):
    return paged("pdf", pdf_text(path))


def djvu_pages(path):
    return paged("djvu", decode(bounded.output(["djvutxt", str(path)], PDF_TIMEOUT_S, check=True)))


def textutil_pages(path):
    """Word, RTF and OpenDocument text, through macOS's textutil."""
    said = bounded.output(["textutil", "-convert", "txt", "-stdout", str(path)], TOOL_TIMEOUT_S, check=True)
    return chunked("txt", said.decode("utf-8", errors="replace"))


def decode(raw: bytes) -> str:
    """UTF-8 (or UTF-16 with its byte-order mark); anything else is read as Windows-1252."""
    if raw.startswith((b"\xff\xfe", b"\xfe\xff")):
        return raw.decode("utf-16", errors="replace")
    text = raw.removeprefix(codecs.BOM_UTF8)
    try:
        return text.decode("utf-8")
    except UnicodeDecodeError as e:
        if len(raw) >= MAX_TEXT_BYTES and e.reason == "unexpected end of data":
            return text[:e.start].decode("utf-8")  # cut at the limit, in the middle of a letter
        return raw.decode("cp1252", errors="replace")


def chunked(src, text):
    return [{"src": src, "page": i + 1, "text": text[j:j + MD_CHUNK_CHARS], "images": []}
            for i, j in enumerate(range(0, len(text), MD_CHUNK_CHARS)) if text[j:j + MD_CHUNK_CHARS].strip()]


def read_capped(path) -> bytes:
    """The file, or its first MAX_TEXT_BYTES: no book is that long, and a file that is must not fill memory."""
    with open(path, "rb") as f:
        return f.read(MAX_TEXT_BYTES)


def without_unshown(body: str) -> str:
    """body without its script and style elements, which hold no text of the book.

    One that is never closed stays as it is, and no later one of its kind is looked for: what did not
    close the first cannot close the next."""
    return "".join(shown_parts(body))


def shown_parts(body: str):
    at, closable = 0, frozenset(UNSHOWN)
    for opening in UNSHOWN_OPENS.finditer(body):
        kind = opening.group(1).lower()
        if opening.start() < at or kind not in closable:
            continue
        closing = UNSHOWN_CLOSES[kind].search(body, opening.end())
        if closing is None:
            closable = closable - {kind}
            continue
        yield body[at:opening.start()]
        yield " "
        at = closing.end()
    yield body[at:]


def leads_inside(rel: Path) -> bool:
    """False for a path that climbs out of its folder of the library, or starts at the top of the disk."""
    first = Path(os.path.normpath(rel)).parts[:1]
    return not rel.is_absolute() and first != ("..",) and (rel.parts[0] not in places.FOLDERS or first == rel.parts[:1])


def md_pages(path):
    """Split marker output into chunks, inferring the page from image refs and page spans."""
    raw = read_capped(path).decode("utf-8", errors="replace")
    folder = Path(relative(path.parent))
    chunks, buf, imgs, page, size = [], [], [], 1, 0

    def flush():
        text = TAG.sub(" ", IMG_REF.sub(" ", "".join(buf))).strip()
        if len(text) >= MIN_PAGE_CHARS or imgs:
            chunks.append({"src": "md", "page": page, "text": text, "images": list(imgs)})

    for line in raw.splitlines(keepends=True):
        m = PAGE_MARK.search(line)
        new_page = int(m.group(1) or m.group(2)) + 1 if m else page
        if (new_page != page and buf) or size > MD_CHUNK_CHARS:
            flush()
            buf, imgs, size = [], [], 0
        page = new_page
        buf.append(line)
        size += len(line)
        imgs.extend(str(folder / ref) for ref in IMG_REF.findall(line) if "://" not in ref and leads_inside(folder / ref))
    if buf:
        flush()
    return chunks


def epub_pages(path):
    pages = []
    with zipfile.ZipFile(path) as z:
        for i, chapter in enumerate(chapters(z.infolist())):
            body = metadata.read_entry(z, chapter, MAX_ENTRY_BYTES).decode("utf-8", errors="replace")
            text = html.unescape(TAG.sub(" ", without_unshown(body)))
            text = re.sub(r"\s+", " ", text).strip()
            if len(text) >= MIN_PAGE_CHARS:
                pages.append({"src": "epub", "page": i + 1, "text": text, "images": []})
    return pages


def chapters(entries) -> list:
    """An EPUB's chapters in reading order, as far as MAX_EPUB_BYTES of them go.

    The entries themselves, not their names: two of one name are read each as itself, at its own size."""
    found = sorted((e for e in entries if e.filename.lower().endswith((".xhtml", ".html", ".htm"))
                    and e.file_size <= MAX_ENTRY_BYTES), key=lambda e: e.filename)
    totals = accumulate(e.file_size for e in found)
    return [e for e, total in zip(found, totals) if total <= MAX_EPUB_BYTES]


def txt_pages(path):
    return chunked("txt", decode(read_capped(path)))


HANDLERS = {".pdf": pdf_pages, ".md": md_pages, ".epub": epub_pages, ".txt": txt_pages, ".djvu": djvu_pages,
            ".docx": textutil_pages, ".doc": textutil_pages, ".rtf": textutil_pages, ".odt": textutil_pages}


def sources(book):
    """The book's files, as far as they are the library's: a link listed earlier may lead elsewhere now."""
    return [f for f in (place(rel) for rel in book["files"] + book["md"]) if in_library(f)]


def cache_path(book):
    return CACHE / (hashlib.sha1(book["key"].encode()).hexdigest()[:16] + ".jsonl")


def signature(srcs):
    """Which files, at which size, a cache was built from. Finder keeps old mtimes on copy, so
    a newly added md folder can be older than the cache; the file list catches that."""
    return [[relative(s), s.stat().st_size] for s in srcs if s.exists()]


def is_fresh(out, srcs):
    sig = out.with_suffix(".sig")
    if not out.exists():
        return False
    if not sig.exists():  # caches from before signatures existed: trust them once and record
        write_signature(sig, signature(srcs))
        return True
    return read_signature(sig) == signature(srcs)  # None when cut short by a crash: read the book again


def write_signature(sig, value) -> None:
    safewrite.write_text(sig, json.dumps(value, ensure_ascii=False))


def ocr_status(out) -> dict:
    try:
        return json.loads(out.with_suffix(".ocr").read_text())
    except (OSError, ValueError):
        return {}


def write_ocr_status(out, status: dict) -> None:
    safewrite.write_text(out.with_suffix(".ocr"), json.dumps(status, ensure_ascii=False))


def ocr_plan(srcs, page_counts: dict) -> dict:
    """The OCR state for a book; page_counts: {path: (pages, pages with text)} of its PDFs.

    "share" is the part of the pages that have text, so books that are scans through and through
    are recognised before picture books with a few captions to find."""
    scanned = [s for s in srcs if str(s) in page_counts and needs_ocr(*page_counts[str(s)])]
    if not scanned:
        return {"state": "none"}
    pages = sum(page_counts[str(s)][0] for s in scanned)
    share = sum(page_counts[str(s)][1] for s in scanned) / max(pages, 1)
    return {"state": "pending", "files": [relative(s) for s in scanned], "share": round(share, 3)}


def out_of_reach(book) -> bool:
    return any(gone(rel) for rel in book["files"] + book["md"])


def must_wait(book, out) -> bool:
    """The book is not read now: a part of it is out of reach, and what was read of it before is worth more
    than the rest. A new book is read from what is there, and again when the rest is back."""
    missing = [gone(rel) for rel in book["files"] + book["md"]]
    return all(missing) or (any(missing) and out.exists())


def extract_book(book):
    out = cache_path(book)
    srcs = sources(book)
    if must_wait(book, out) or is_fresh(out, srcs):
        return book["id"], "cached", None
    rows, errors, counts = [], [], {}
    transient = False
    for s in srcs:
        handler = HANDLERS.get(s.suffix.lower())
        if handler is None:
            continue
        try:
            if handler is pdf_pages:
                text = pdf_text(s)
                counts[str(s)] = (text.count("\f"), sum(len(p.strip()) >= OCR_MIN_CHARS for p in text.split("\f")))
                rows.extend(paged("pdf", text))
            else:
                rows.extend(handler(s))
        except Exception as e:  # noqa: BLE001 — keep going; record which file failed and why
            transient |= isinstance(e, (OSError, subprocess.TimeoutExpired))
            errors.append(f"{relative(s)}: {type(e).__name__}: {e}")
    if must_wait(book, out):
        # The disk went away meanwhile: what came out is no reading of the book, and what was read before,
        # recognised pages with it, stays. The next update that finds the book reads it.
        return book["id"], "cached", errors
    # A timeout, a missing tool or a read error may pass: a signature that matches nothing retries the book,
    # MAX_ATTEMPTS times in all. A damaged file fails the same way every time, so it stays cached.
    previous = read_signature(out.with_suffix(".sig"))
    retrying = isinstance(previous, dict) and previous.get("of") == signature(srcs)
    attempts = previous.get("attempts", 1) + 1 if retrying else 1
    # Books with a Markdown folder already carry recognised text (marker's); Vision would only compete with it.
    status = ocr_plan(srcs, counts) if not book["md"] else {"state": "none"}
    if retrying and ocr_status(out).get("state") == "done":
        # The same files as last time: the pages recognised since then still hold.
        rows, status = with_recognised_pages(rows, cached(out)), {"state": "done"}
    safewrite.write_text(out, "".join(json.dumps(r, ensure_ascii=False) + "\n" for r in rows))
    again = transient and attempts < MAX_ATTEMPTS
    write_signature(out.with_suffix(".sig"),
                    {"retry": errors, "attempts": attempts, "of": signature(srcs)} if again else signature(srcs))
    write_ocr_status(out, status)
    return book["id"], f"{len(rows)} pages", errors


def read_signature(sig):
    try:
        return json.loads(sig.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def cached(out) -> list:
    try:
        return [json.loads(line) for line in out.read_text(encoding="utf-8").split("\n") if line]
    except (OSError, ValueError):
        return []


def with_recognised_pages(rows: list, old: list) -> list:
    """rows with the PDF pages that are empty in them taken from old, where text recognition filled them."""
    recognised = {r["page"]: r for r in old if r["src"] == "pdf" and len(r["text"].strip()) >= OCR_MIN_CHARS}
    return [recognised.get(r["page"], r) if r["src"] == "pdf" and len(r["text"].strip()) < OCR_MIN_CHARS else r
            for r in rows]


def prune(inv):
    """Remove cache files of books that are no longer in the library."""
    keep = {cache_path(b).stem for b in inv}
    for f in CACHE.iterdir():
        if f.suffix in (".jsonl", ".sig", ".ocr") and f.stem not in keep:
            f.unlink()


def refresh_metadata(inv, pool) -> None:
    """Embedded titles for the books whose file name names no author, read once per set of files."""
    try:
        known = json.loads(METADATA.read_text())
    except (OSError, ValueError):
        known = {}
    wanted = [b for b in inv if not b["author"] and b["files"]]
    stale = [b for b in wanted if known.get(b["key"], {}).get("files") != b["files"]]
    read = list(pool.map(lambda b: dict(metadata.read([f for f in map(place, b["files"]) if in_library(f)]),
                                        files=b["files"]), stale))
    # A book whose disk went away has shown no title: it is asked again.
    found = {b["key"]: meta for b, meta in zip(stale, read) if not out_of_reach(b)}
    keep = {b["key"] for b in wanted}
    current = {k: v for k, v in {**known, **found}.items() if k in keep}
    if current != known:
        safewrite.write_text(METADATA, json.dumps(current, ensure_ascii=False, indent=1))


def main():
    """Extract every stale book; returns how many were (re)extracted."""
    safewrite.own_folder(CACHE)
    inv = json.loads(INVENTORY.read_text())
    prune(inv)
    with safewrite.append(DATA / "extract.log") as log, ThreadPoolExecutor(WORKERS) as pool:
        futures = [pool.submit(extract_book, b) for b in inv]
        try:
            changed = collect(futures, inv, log)
            refresh_metadata(inv, pool)
        except BaseException:
            # A stop (SIGTERM is SystemExit) must not wait for the rest of the library to be read.
            pool.shutdown(wait=False, cancel_futures=True)
            bounded.stop()
            raise
    return changed


def collect(futures: list, inv: list, log) -> int:
    """Waits for the extraction of every book, logging its errors; returns how many were (re)extracted."""
    changed = 0
    for n, f in enumerate(as_completed(futures), 1):
        bid, status, errors = f.result()
        log.writelines(f"ERROR book {bid}: {e}\n" for e in errors or [])
        if status != "cached":
            changed += 1
            print(f"text: book {bid} ({status})", flush=True)
        if n == len(inv):
            print(f"{n}/{len(inv)} done", flush=True)
    return changed


if __name__ == "__main__":
    main()
