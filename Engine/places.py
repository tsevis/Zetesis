"""Where a book's files are, in a library of one folder or of several.

The library is a folder (config.ROOT); every path in the inventory is relative to it. Folders added to it
later have a name each, and their files are "<name>/<path in that folder>". So the paths, and with them the
books' keys and topics, of the first folder stay as they were when another is added or taken away.
"""
import json
import os
from pathlib import Path

from config import ROOT


def _folders() -> dict:
    """{name: folder} from ZETESIS_FOLDERS (JSON), which the app sets."""
    return {name: Path(path) for name, path in json.loads(os.environ.get("ZETESIS_FOLDERS") or "{}").items()}


FOLDERS = _folders()


class LibraryUnreachable(RuntimeError):
    """The library, or most of it, is not where it was: most likely a disk that is not mounted."""


def place(rel: str | Path, root: Path | None = None) -> Path:
    """The file or folder that a path of the inventory names."""
    name, _, rest = str(rel).partition("/")
    if name in FOLDERS:
        return FOLDERS[name] / rest
    return (root or ROOT) / rel


def relative(path: Path) -> str:
    """The inventory's path of a file: the reverse of place()."""
    for name, folder in FOLDERS.items():
        if path.is_relative_to(folder):
            return str(Path(name) / path.relative_to(folder))
    return str(path.relative_to(ROOT))


def in_library(path: Path) -> bool:
    """False for a link that leads out of the library's folders, or nowhere: it could name any file the
    person can read, whose text would then be indexed, shown and quoted as a book's."""
    if not path.is_symlink():
        return True
    try:
        target = path.resolve()
    except (OSError, RuntimeError):  # a link to itself: RuntimeError before Python 3.13
        return False
    if target.is_symlink():  # a link to itself, from Python 3.13 on
        return False
    return any(target.is_relative_to(folder.resolve()) for folder in (ROOT, *FOLDERS.values()))


def gone(rel: str | Path) -> bool:
    """The path cannot be reached now, though the library listed it: its disk went away, its folder was
    closed to us, or it was deleted since. So with a link when what it leads to cannot be reached. What was
    read from it before still holds."""
    return not os.path.exists(place(rel))


def away(rel: str | Path) -> bool:
    """The path is in an added folder that cannot be reached now (its disk is not connected)."""
    folder = FOLDERS.get(str(rel).partition("/")[0])
    return folder is not None and not folder.is_dir()
