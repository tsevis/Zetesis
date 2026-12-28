"""Writing the engine's working files so that a link left in their folder is never written through.

The folder may be one that an earlier version kept inside the library (_SEARCH), on a disk other people
write to: a link under a name the engine is about to write would otherwise choose the file it changes.
"""
import fcntl
import os
from pathlib import Path
from typing import TextIO

OWNER_ONLY = 0o600
# <sys/fcntl.h>; Python's fcntl has no name for it.
F_BARRIERFSYNC = 85
_NEW_FILE = os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW
_ADD_TO_FILE = os.O_WRONLY | os.O_CREAT | os.O_APPEND | os.O_NOFOLLOW


def write_text(path: Path, text: str) -> None:
    """Put text in path in one step: a reader sees the old file or the new one, never half of it.

    The text goes to a file beside path that is created here. Whatever waited under that name (a link, a
    file left by a crash) is removed first, never opened, and path itself is replaced, not followed."""
    tmp = path.with_name(path.name + ".tmp")
    tmp.unlink(missing_ok=True)
    with os.fdopen(os.open(tmp, _NEW_FILE, OWNER_ONLY), "w", encoding="utf-8") as f:
        f.write(text)
        f.flush()
        _settle(f.fileno())
    tmp.replace(path)


def _settle(fd: int) -> None:
    """What was written is on the disk before anything that follows, or a power cut could leave an empty file
    under the new name. macOS's fsync alone does not promise that order."""
    try:
        fcntl.fcntl(fd, F_BARRIERFSYNC)
    except OSError:  # a disk that does not know it
        os.fsync(fd)


def append(path: Path) -> TextIO:
    """path open for adding lines to it. OSError when a link stands under its name."""
    return os.fdopen(os.open(path, _ADD_TO_FILE, OWNER_ONLY), "a", encoding="utf-8")


def own_folder(path: Path) -> Path:
    """path as a folder, made when missing. NotADirectoryError when a link stands in its place."""
    path.mkdir(parents=True, exist_ok=True)
    if path.is_symlink():
        raise NotADirectoryError(f"{path} is a link: the engine writes only into folders of its own")
    return path
