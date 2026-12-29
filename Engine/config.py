"""Where the library, its working data and its index live. Every engine script reads its paths here.

The library folder comes from ZETESIS_LIBRARY (the app sets it). Nothing is written into the library:
its working data (inventory, topics, text cache) and its index live on the internal disk, one folder
and one index file per library, so read-only folders and network shares work too. A library whose data
an earlier version on this Mac kept in a _SEARCH folder inside it goes on using that folder (data_folder).

Optional, from the app: ZETESIS_FOLDERS names more folders of the same library (places.py),
ZETESIS_TOPIC_FOLDERS=1 keeps a folder of topic symlinks inside the library,
ZETESIS_OCR names the text-recognition helper for scanned books. ZETESIS_LLAMA_SERVER (llama.cpp) and
ZETESIS_EMBED_MODEL (bge-m3, GGUF) sort books by what they are about; with ZETESIS_SEMANTIC=1 they also
describe every page, for search by meaning.
"""
import hashlib
import json
import os
import sqlite3
import sys
import time
from contextlib import closing
from pathlib import Path

LEGACY_DATA_DIRNAME = "_SEARCH"
LEGACY_TOPICS_DIRNAME = "_ΘΕΜΑΤΑ"
TOPICS_DIRNAME = "_Topics"
# Where the app puts the copies of a book that were not kept (Model/AsideFolder.swift); never read.
DUPLICATES_DIRNAME = "_Duplicates"
APP_SUPPORT = Path.home() / "Library" / "Application Support" / "Zetesis"
LOG = Path.home() / "Library" / "Logs" / "Zetesis.log"


def _library() -> Path:
    raw = os.environ.get("ZETESIS_LIBRARY")
    if not raw:
        sys.exit("ZETESIS_LIBRARY is not set: the path of the library folder is needed.")
    return Path(raw).expanduser().resolve()


def data_folder(root: Path, support: Path, library_id: str) -> Path:
    """Where a library's working data lives: in the person's own folder, unless an earlier version on
    this Mac kept it in the library (_SEARCH) and still does.

    A _SEARCH folder is used only when this Mac has indexed the library and holds no data folder for it.
    One that arrives with a library was made by somebody else, and what is in it would decide which files
    the engine reads and writes: it is left alone, like a link standing in its place."""
    own, legacy = support / library_id, root / LEGACY_DATA_DIRNAME
    indexed_here = (support / f"{library_id}.json").exists() or any(support.glob(f"{library_id}-*.db"))
    made_here = indexed_here and not own.exists() and legacy.is_dir() and not legacy.is_symlink()
    return legacy if made_here else own


ROOT = _library()
LIBRARY_ID = hashlib.sha1(str(ROOT).encode()).hexdigest()[:12]
DATA = data_folder(ROOT, APP_SUPPORT, LIBRARY_ID)
CACHE = DATA / "text"
INVENTORY = DATA / "inventory.json"
TOPICS = DATA / "topics.json"
METADATA = DATA / "metadata.json"
_legacy_topics = ROOT / LEGACY_TOPICS_DIRNAME
TOPIC_FOLDER = _legacy_topics if _legacy_topics.is_dir() else ROOT / TOPICS_DIRNAME
# Unset: kept only where the folder already exists.
TOPIC_FOLDERS = os.environ.get("ZETESIS_TOPIC_FOLDERS", "1" if TOPIC_FOLDER.is_dir() else "0") == "1"
OCR_TOOL = os.environ.get("ZETESIS_OCR") or None
SEMANTIC = os.environ.get("ZETESIS_SEMANTIC") == "1"
LLAMA_SERVER = os.environ.get("ZETESIS_LLAMA_SERVER") or None
EMBED_MODEL = os.environ.get("ZETESIS_EMBED_MODEL") or None
LOCK = APP_SUPPORT / f"{LIBRARY_ID}.lock"
# Held only while topics.json is read and rewritten, so setting a topic never waits for an update.
TOPICS_LOCK = APP_SUPPORT / f"{LIBRARY_ID}.topics.lock"
# The pointer names the index file in use. A full rebuild writes a new file and moves the pointer,
# so a reader holding the old file open never shares its WAL with the new one.
POINTER = APP_SUPPORT / f"{LIBRARY_ID}.json"
# One vector per book (book_vectors.py); its name must not match the index files' (LIBRARY_ID-*.db).
BOOK_VECTORS = APP_SUPPORT / f"{LIBRARY_ID}.vectors.db"
# The numbers librarians gave the books, as Open Library told the app (catalogue.py).
CATALOGUE = APP_SUPPORT / f"{LIBRARY_ID}.catalogue.json"
# Books without a topic; the app shows them under its own word for "unsorted".
UNSORTED = ""
# What earlier versions called unsorted books; still read as unsorted.
LEGACY_UNSORTED = "Άλλα"
SKIP_DIRS = {LEGACY_DATA_DIRNAME, LEGACY_TOPICS_DIRNAME, TOPICS_DIRNAME, DUPLICATES_DIRNAME}


def current_db() -> Path | None:
    if os.environ.get("ZETESIS_DB"):
        return Path(os.environ["ZETESIS_DB"])
    try:
        return APP_SUPPORT / json.loads(POINTER.read_text())["db"]
    except (OSError, ValueError, KeyError):
        # A lost pointer must not cost a rebuild from scratch: the newest finished index file is the one
        # in use (a rebuild stopped half-way leaves a newer file whose version is still 0).
        found = sorted(APP_SUPPORT.glob(f"{LIBRARY_ID}-*.db"), reverse=True)
        return next((db for db in found if _schema_version(db) > 0), None)


def _schema_version(db: Path) -> int:
    try:
        with closing(sqlite3.connect(read_only(db), uri=True)) as con:
            return con.execute("PRAGMA user_version").fetchone()[0]
    except sqlite3.Error:
        return 0


def new_db_path() -> Path:
    if os.environ.get("ZETESIS_DB"):
        # Built beside the fixed path, then moved over it: the old file is where vectors are copied from.
        return Path(os.environ["ZETESIS_DB"] + ".new")
    return APP_SUPPORT / f"{LIBRARY_ID}-{time.strftime('%Y%m%d-%H%M%S')}.db"


def read_only(db: Path) -> str:
    """An SQLite URI that opens db read-only, whatever characters its path holds (#, ?, %)."""
    return db.resolve().as_uri() + "?mode=ro"


def point_to(db: Path) -> None:
    """Make db the index in use and delete older ones (open readers keep their file until they close)."""
    if os.environ.get("ZETESIS_DB"):
        target = Path(os.environ["ZETESIS_DB"])
        if db != target:
            for stale in (Path(f"{target}-wal"), Path(f"{target}-shm")):
                stale.unlink(missing_ok=True)
            db.replace(target)
        return
    tmp = POINTER.with_suffix(".tmp")
    tmp.write_text(json.dumps({"db": db.name, "library": str(ROOT)}, ensure_ascii=False))
    tmp.replace(POINTER)
    for old in APP_SUPPORT.glob(f"{LIBRARY_ID}-*.db*"):
        if not old.name.startswith(db.name):
            old.unlink(missing_ok=True)
