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


def away(rel: str | Path) -> bool:
    """The path is in an added folder that cannot be reached now (its disk is not connected)."""
    folder = FOLDERS.get(str(rel).partition("/")[0])
    return folder is not None and not folder.is_dir()
