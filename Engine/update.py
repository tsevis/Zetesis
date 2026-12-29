"""Bring the index up to date with the library folder. Safe to run any time, as often as you like.

Waits until nothing in the folder has changed for SETTLE_S seconds (so a copy in progress is not
indexed half-way), then: inventory → extract new/changed books → classify new books → rebuild the
index → topic folders, if kept → which items are papers
→ one vector per book, for topics → the report on
what the library lacks and has twice → text recognition of scanned books, a
slice at a time, then of pages whose own text is garbled → page vectors for search by meaning, if switched on. Does nothing when the folder is unchanged. Repeats if books were added
while it was working. Only one copy runs at a time.

Started by the app when it opens and when the folder changes, and by the LaunchAgent (install_watcher.py)
while the app is closed. --now skips the wait; --full rebuilds the index from scratch.
"""
import fcntl
import json
import logging
import os
import signal
import sys
import time

import book_vectors
import build_index
import classify_new
import embed
import extract
import inventory
import make_topic_folders
import mend
import ocr
import papers
import places
import report
import safewrite
from config import (
    APP_SUPPORT,
    DATA,
    INVENTORY,
    LOCK,
    LOG,
    ROOT,
    SEMANTIC,
    SKIP_DIRS,
    TOPIC_FOLDER,
    TOPIC_FOLDERS,
)
from places import LibraryUnreachable

SETTLE_S = 90
# More than this share of the books gone at once looks like a disk that is not mounted, not a clear-out.
MAX_LOSS_SHARE = 0.5
MAX_LOSS_UNCHECKED = 20  # a small library may lose a handful of books without being suspected
# Recognised books are indexed at most this often, and once more at the end.
OCR_INDEX_EVERY_S = 60
# The exit status that tells the app most of the library is missing (EX_TEMPFAIL): a line printed just
# before exiting can reach the app after it has seen the exit, an exit status cannot.
UNREACHABLE_EXIT = 75
POLL_S = 15
MAX_WAIT_S = 3 * 3600
MAX_ROUNDS = 5
RECENT_S = 24 * 3600
IGNORED = SKIP_DIRS | {".DS_Store"}

log = logging.getLogger("library-update")


def past(st: os.stat_result) -> list[float]:
    """The times of st that have come; 0 when none has. The clock is read after the file was: one written
    since the search of the library began has changed too."""
    now = time.time()
    return [0.0, *(t for t in (st.st_mtime, st.st_ctime) if t <= now)]


def last_change() -> float:
    """Newest change anywhere in the library: every folder's times, and the files of folders that
    changed within RECENT_S (a file being copied into an existing folder changes only itself).

    A time still to come (a camera's clock, an old archive) says nothing about when the change was made."""
    newest, stack, recent = 0.0, [str(ROOT), *map(str, places.FOLDERS.values())], time.time() - RECENT_S
    while stack:
        path = stack.pop()
        try:
            st = os.stat(path)
            with os.scandir(path) as it:
                entries = list(it)
        except OSError:
            continue
        newest = max(newest, *past(st))
        look_at_files = max(st.st_mtime, st.st_ctime) >= recent
        for e in entries:
            if e.name in IGNORED or e.name.startswith(".") or e.name.endswith("_jp2"):
                continue
            if e.is_dir(follow_symlinks=False):
                stack.append(e.path)
            elif look_at_files:
                try:
                    fst = e.stat(follow_symlinks=False)
                except OSError:
                    continue
                newest = max(newest, *past(fst))
    return newest


def wait_until_quiet(settle: float) -> bool:
    start = time.time()
    while time.time() - start < MAX_WAIT_S:
        idle = time.time() - last_change()
        if idle >= settle:
            return True
        phase("waiting")
        log.info("the folder is still changing, waiting (%ds)", int(settle - idle))
        time.sleep(min(POLL_S, settle - idle + 1))
    return False


def moved_on(since: float) -> bool:
    """The library changed after since, or is not there any more: long work on it stops."""
    return not ROOT.is_dir() or last_change() >= since


def refresh_inventory(full: bool = False) -> bool:
    """Rescan the folder; True when the set of books or their files changed.

    A library that suddenly looks empty or lost most of its books is taken at its word only by a full
    rebuild, which the person asks for after clearing books out; otherwise it is most likely a disk
    that is not mounted."""
    old = json.loads(INVENTORY.read_text()) if INVENTORY.exists() else []
    new = inventory.scan()
    # Books of a folder the person took out of the library are not lost.
    names = INVENTORY.with_name("folders.json")
    taken_out = set(json.loads(names.read_text()) if names.exists() else []) - places.FOLDERS.keys()
    expected = [b for b in old if b["key"].partition("/")[0] not in taken_out]
    lost = len(expected) - len(new)
    if expected and not full and (not new or (lost > MAX_LOSS_UNCHECKED and lost > len(expected) * MAX_LOSS_SHARE)):
        raise LibraryUnreachable(f"{len(new)} books found where there were {len(old)}; the index is left as it was")
    safewrite.write_text(INVENTORY, json.dumps(new, ensure_ascii=False, indent=1))
    if places.FOLDERS or names.exists():
        safewrite.write_text(names, json.dumps(sorted(places.FOLDERS), ensure_ascii=False))
    strip = [{k: v for k, v in b.items() if k != "id"} for b in old]
    return strip != [{k: v for k, v in b.items() if k != "id"} for b in new]


def phase(name: str) -> None:
    """A line the app reads to show what the update is doing."""
    print(f"@phase {name}", flush=True)


def one_round(full: bool) -> bool:
    """One pass; True if anything was re-indexed."""
    phase("inventory")
    changed = refresh_inventory(full)
    phase("text")
    extracted = extract.main()
    if changed or extracted:
        phase("classify")
        classify_new.main()
    # Always run: it is cheap when nothing changed, and it is what picks up topics set by hand.
    phase("index")
    written = build_index.main(full)
    if TOPIC_FOLDERS and (written or not TOPIC_FOLDER.exists()):
        phase("topics")
        make_topic_folders.main()
    return bool(written)


def recognise_scans(since: float) -> bool:
    """Text recognition of scanned books, until done or the library changes; True if it was interrupted."""
    changed = lambda: moved_on(since)
    indexed_at, waiting = 0.0, False

    def index() -> None:
        nonlocal indexed_at, waiting
        waiting = False  # a failed pass is reported once, not run again
        build_index.main(False)
        indexed_at = time.time()
        print("@indexed", flush=True)

    def book_done() -> None:
        # The first book is searchable at once; after it, an index pass at most every OCR_INDEX_EVERY_S.
        nonlocal waiting
        waiting = True
        if time.time() - indexed_at >= OCR_INDEX_EVERY_S:
            index()

    phase("ocr")
    # Not in a finally: a stop must not wait for an index pass. The next run's index pass picks them up.
    ocr.main(changed, book_done)
    if waiting:
        index()
    if not changed():
        mend.main(changed, book_done)
        if waiting:
            index()
    return changed()


def describe_pages(since: float) -> bool:
    """Page vectors for search by meaning, until done or the library changes; True if it was interrupted."""
    changed = lambda: moved_on(since)
    phase("meaning")
    embed.main(changed)
    return changed()


def describe_books(since: float) -> None:
    """One vector per book, for topics. Its failure is logged and costs only the suggestions."""
    if not book_vectors.available():
        return
    phase("books")
    try:
        described = book_vectors.main(lambda: moved_on(since))
        # Judged by half of the books, a guess would not be judged again by all of them.
        moved = 0 if moved_on(since) else classify_new.reconsider()
        if moved:
            build_index.main(False)
            if TOPIC_FOLDERS:
                make_topic_folders.main()
        if described or moved:
            print("@indexed", flush=True)
    except Exception:
        log.exception("describing books for topics failed")


def report_library() -> None:
    """What the library lacks and has twice, for the app. Its failure is logged and costs only the report."""
    phase("report")
    try:
        if report.main():
            print("@indexed", flush=True)
    except Exception:
        log.exception("the report on the library failed")


def find_papers() -> None:
    """Which items are papers, for the app's Study. Its failure is logged and costs only the Study."""
    phase("papers")
    try:
        if papers.main():
            print("@indexed", flush=True)
    except Exception:
        log.exception("finding the papers failed")


def make_private(folder) -> None:
    """The index, text caches and topics hold what the library contains: readable by its owner only."""
    folder.mkdir(parents=True, exist_ok=True)
    folder.chmod(0o700)


def stop_on_sigterm() -> None:
    """Make SIGTERM (the app quitting, launchd unloading the agent) an ordinary exit: subprocess.run
    then kills the program it is waiting for (the OCR helper), and the lock is released."""
    def stop(signum: int, frame: object) -> None:
        log.info("stopped: the app quit or background updates were switched off")
        sys.exit(128 + signum)

    signal.signal(signal.SIGTERM, stop)


def main() -> int:
    stop_on_sigterm()
    make_private(APP_SUPPORT)
    safewrite.own_folder(DATA)
    full = "--full" in sys.argv
    settle = 0 if "--now" in sys.argv else SETTLE_S
    LOG.parent.mkdir(parents=True, exist_ok=True)
    logging.basicConfig(filename=LOG, level=logging.INFO, format="%(asctime)s %(message)s")
    log.addHandler(logging.StreamHandler(sys.stderr))
    if not ROOT.exists():
        log.info("the library is not reachable (disk not connected?)")
        return 0
    with open(LOCK, "w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            log.info("another update is already running")
            print("@busy", flush=True)
            return 0
        for _ in range(MAX_ROUNDS):
            if not wait_until_quiet(settle):
                log.info("the folder did not settle within %d hours, stopping", MAX_WAIT_S // 3600)
                return 1
            started = time.time()
            try:
                did = one_round(full)
                full = False
            except LibraryUnreachable as e:
                log.info("the library is not reachable (disk not connected?): %s", e)
                return UNREACHABLE_EXIT
            except Exception:
                log.exception("the update failed")
                return 1
            log.info("index updated" if did else "no change")
            print(f"@done {int(did)}", flush=True)
            if not moved_on(started):
                find_papers()
                describe_books(started)
                report_library()
                try:
                    interrupted = recognise_scans(started)
                except Exception:
                    log.exception("text recognition failed")
                    return 1
                if not interrupted and SEMANTIC:
                    try:
                        interrupted = describe_pages(started)
                    except Exception:
                        log.exception("search by meaning failed")
                        return 1
                if not interrupted:
                    return 0
            log.info("files were added during the update, once more")
    return 0


if __name__ == "__main__":
    sys.exit(main())
