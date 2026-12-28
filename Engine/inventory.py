"""Build inventory.json: one entry per book, linking its files (PDF, EPUB, DjVu, Word, text…) and
its md/json/image folder."""
import json
import logging
import os
import re
import sys
import time
import unicodedata
from bisect import bisect_left
from collections.abc import Iterable
from itertools import islice, takewhile
from pathlib import Path

import places
import safewrite
from config import DATA, INVENTORY, ROOT, SKIP_DIRS
from textfold import fold

log = logging.getLogger("library-update")

DIR_CACHE = DATA / "dirs.json"
BOOK_EXT = {".pdf", ".epub", ".djvu", ".txt", ".docx", ".doc", ".rtf", ".odt"}
# A folder with more text files than this holds page dumps (scans' OCR output), not books.
MAX_TXT_BOOKS_PER_FOLDER = 5
# Text files that come with downloads and are not books.
NOT_BOOKS = re.compile(r"(manifest|readme|licen[cs]e|copying|changelog|checksums?)$", re.IGNORECASE)
IMG_EXT = {".jpg", ".jpeg", ".png", ".gif", ".webp"}
FRESH_S = 3
# A shorter title says too little to match a folder to a book by.
MIN_TITLE_MATCH = 6
# A folder's name that is only the beginning of a title must be this long to say which.
MIN_CUT_TITLE = 15


def parse_title_author(stem):
    s = re.sub(r"\s*\(\)\s*$", "", stem).strip()
    m = re.match(r"^(.*?)\s*\(([^()]*)\)\s*$", s)
    if m and m.group(1):
        return m.group(1).strip(), m.group(2).strip()
    return s, ""


def norm(s):
    """Letters and digits only, of any script, so names match however they are punctuated."""
    return re.sub(r"[\W_]", "", unicodedata.normalize("NFC", s).lower())


def is_main_md(rel_dir, name):
    return "machine" not in rel_dir.parts and name.lower() != "readme.md"


def author_words(author: str) -> set:
    return set(re.findall(r"[^\W\d_]{3,}", fold(author).lower()))


def same_author(a: str, b: str) -> bool:
    """False only when both names are known and share no word: "Yee, Chiang" is "Chiang Yee"."""
    a, b = author_words(a), author_words(b)
    return not (a and b) or bool(a & b)


def names_of(key: str) -> tuple:
    """(normalised name, normalised title, author) of a book file, for matching folders to it."""
    name = Path(key).name
    title, author = parse_title_author(name)
    return norm(name), norm(title), author


class Names:
    """Book files by what they are called, so that a folder's own is found without going through all of them.

    Where several would do, it is the one that comes first in `keys`."""

    def __init__(self, keys: Iterable[str]) -> None:
        self.by_name: dict[str, str] = {}
        self.by_title: dict[str, list] = {}
        for order, key in enumerate(keys):
            name, title, author = names_of(key)
            self.by_name.setdefault(name, key)
            self.by_title.setdefault(title, []).append((order, key, author))
        self.titles = sorted(self.by_title)

    def book(self, name: str) -> str | None:
        """The book a folder called `name` belongs to: one of that very name before one of the same title.

        Different books share titles ("African Textiles"), so a title counts only when the authors agree."""
        exact = self.by_name.get(norm(name))
        title, author = parse_title_author(name)
        title = norm(title)
        if exact or len(title) < MIN_TITLE_MATCH:
            return exact
        return next((key for _, key, other in self.by_title.get(title, []) if same_author(other, author)), None)

    def book_that_begins(self, beginning: str) -> str | None:
        """The book whose title begins with `beginning`, a normalised name that was cut short."""
        start = bisect_left(self.titles, beginning)
        longer = takewhile(lambda title: title.startswith(beginning), islice(self.titles, start, None))
        return min((self.by_title[title][0][:2] for title in longer), default=(0, None))[1]


def find_owner(md_dir: Path, shelves: dict) -> str | None:
    """Return key of the book file this md folder belongs to (deepest match first), or None."""
    parts = md_dir.parts
    for i in range(len(parts), 0, -1):
        anc = Path(*parts[:i])
        shelf = shelves.get(str(anc.parent))
        found = shelf.book(anc.name) if shelf else None
        if found:
            return found
    return None


def merge_orphans(books):
    """Attach md-only folders to a book file with the same title anywhere in the tree."""
    with_files = Names(k for k, b in books.items() if b["files"])
    merged = {k: dict(v, md=list(v["md"])) for k, v in books.items()}
    for key, b in books.items():
        if b["files"]:
            continue
        name = re.sub(r"-[0-9a-f]{12}-(verified|balanced)$", "", Path(key).name)
        full = norm(name)
        target = with_files.book(name)
        if target is None and len(full) >= MIN_CUT_TITLE:
            target = with_files.book_that_begins(full)
        if target:
            merged[target]["md"].extend(b["md"])
            merged[target]["folder"] = merged[target]["folder"] or b["folder"]
            merged[target].setdefault("extra_folders", []).append(b["folder"])
            del merged[key]
    return merged


def wanted(name: str) -> bool:
    ext = os.path.splitext(name)[1].lower()
    return ext in BOOK_EXT or ext == ".md"


def list_dir(path: str) -> dict:
    subdirs, files, images = [], [], 0
    with os.scandir(path) as it:
        for e in it:
            if e.name.startswith("."):
                continue
            if e.is_dir(follow_symlinks=False):
                subdirs.append(e.name)
            elif wanted(e.name) and (not e.is_symlink() or places.in_library(Path(e.path))):
                files.append(e.name)
            elif os.path.splitext(e.name)[1].lower() in IMG_EXT:
                images += 1
    return {"d": subdirs, "f": files, "i": images}


def walk(cache: dict) -> dict:
    """{rel dir: {"d": subdirs, "f": book/md files, "i": image count}} for the whole library.

    A folder is listed again only when its modification time changed (that happens whenever an
    entry inside it is added, removed or renamed); otherwise the cached listing is reused. At tens
    of thousands of books this turns a scan of every file name into a stat of every folder.
    """
    found, stack, closed = {}, [*places.FOLDERS, ""], set()
    while stack:
        rel = stack.pop()
        path = str(places.place(rel, ROOT)) if rel else str(ROOT)
        entry = cache.get(rel)
        try:
            mtime = os.stat(path).st_mtime_ns
            if entry is None or entry["m"] != mtime:
                entry = dict(list_dir(path), m=mtime)
        except OSError as e:
            if not rel or not ROOT.is_dir():
                raise places.LibraryUnreachable(f"the library cannot be read: {e}") from e
            away = places.away(rel)
            deleted = isinstance(e, FileNotFoundError | NotADirectoryError) and not away
            if not deleted and not away:
                if os.path.dirname(rel) not in closed:  # said once, not for every folder inside it
                    log.info("a folder cannot be read, its books stay as they were: %s: %s", rel, e.strerror)
                closed.add(rel)
            # A folder that is there but cannot be read, or whose disk is away, keeps the books it had.
            if deleted or entry is None:
                continue
        found[rel] = entry
        # Reverse-sorted onto the stack, so folders are visited in sorted pre-order like os.walk.
        stack.extend(os.path.join(rel, d) if rel else d for d in sorted(entry["d"], reverse=True)
                     if d not in SKIP_DIRS and not d.endswith("_jp2")
                     and (rel or d not in places.FOLDERS))
    return found


def is_top(rel: str) -> bool:
    """The library's folder itself, or one added to it."""
    return not rel or rel in places.FOLDERS


def txt_books_here(rel: str, names: list) -> bool:
    """Text files are books at the top of the library's folders, and in folders that hold a few of them and no Markdown."""
    if is_top(rel):
        return True
    exts = [os.path.splitext(n)[1].lower() for n in names]
    return ".md" not in exts and exts.count(".txt") <= MAX_TXT_BOOKS_PER_FOLDER


def load_dir_cache() -> dict:
    try:
        return json.loads(DIR_CACHE.read_text())
    except (OSError, ValueError):
        return {}


def scan():
    books = {}
    md_files = []
    dirs = walk(load_dir_cache())
    for rel, entry in dirs.items():
        rel_dir = Path(rel)
        txt_are_books = txt_books_here(rel, entry["f"])
        for name in sorted(entry["f"]):
            ext = os.path.splitext(name)[1].lower()
            path = os.path.join(rel, name) if rel else name
            stem = os.path.splitext(name)[0]
            if ext in BOOK_EXT and (ext != ".txt" or (txt_are_books and not NOT_BOOKS.search(stem))):
                key = str(rel_dir / os.path.splitext(name)[0])
                books.setdefault(key, {"files": [], "md": [], "folder": None})
                books[key]["files"].append(path)
            elif ext == ".md" and not is_top(rel) and is_main_md(rel_dir, name):
                md_files.append((rel_dir, path))
    beside: dict[str, list] = {}
    for key in books:
        beside.setdefault(str(Path(key).parent), []).append(key)
    shelves = {folder: Names(keys) for folder, keys in beside.items()}
    for rel_dir, rel in md_files:
        owner = find_owner(rel_dir, shelves) or str(rel_dir)
        b = books.setdefault(owner, {"files": [], "md": [], "folder": None})
        b["md"].append(rel)
        if b["folder"] is None or len(str(rel_dir)) < len(b["folder"]):
            b["folder"] = str(rel_dir)
    books = merge_orphans(books)
    result = []
    for key in sorted(books):
        b = books[key]
        title, author = parse_title_author(Path(key).name)
        folder = b["folder"]
        result.append({
            "id": len(result), "key": key, "title": title, "author": author,
            "files": sorted(b["files"]), "md": sorted(b["md"]),
            "folder": folder, "extra_folders": b.get("extra_folders", []),
            "images": dirs[folder]["i"] if folder in dirs else 0,
        })
    save_dir_cache(dirs)
    return result


def save_dir_cache(dirs: dict) -> None:
    """Folders changed in the last FRESH_S are stored without their time, so they are listed again:
    HFS+ keeps whole seconds, so a file added later in the same second would leave the time as is."""
    safewrite.own_folder(DATA)
    fresh = time.time_ns() - FRESH_S * 1_000_000_000
    stored = {rel: e if e["m"] < fresh else dict(e, m=-1) for rel, e in dirs.items()}
    safewrite.write_text(DIR_CACHE, json.dumps(stored, ensure_ascii=False))


if __name__ == "__main__":
    inv = scan()
    safewrite.write_text(INVENTORY, json.dumps(inv, ensure_ascii=False, indent=1))
    print(len(inv), "books;", sum(1 for b in inv if b["md"]), "with md;",
          sum(1 for b in inv if not b["files"]), "md-only", file=sys.stderr)
