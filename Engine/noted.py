"""Tell the engine that books changed only by the notes written in them, for the app:

    python3 noted.py < noted.json

The input is a JSON list of {"key", "before"}: a book, and the size its file had before the notes went
in. A note written in a PDF changes the file's size, and a file of another size is read again at the
next update: its text extracted, a scan recognised once more and the book described anew. The text of
a book that only gained notes is what it was, so its cache is kept.
"""
import json
import sys

import extract
from config import INVENTORY


def accept(book: dict, before: int) -> bool:
    """Records the book's files, at the sizes they have now, as the ones its text was read from.

    Only when the notes are the whole of the change: the text was read whole from these same files, one
    file alone has another size now, and that file had, before the notes, the size the text was read at.
    A book never read, one whose reading was cut short, one that gained or lost a file, or one that had
    already changed when the notes went in is left for the update to read."""
    out = extract.cache_path(book)
    sig = out.with_suffix(".sig")
    old, now = extract.read_signature(sig), extract.signature(extract.sources(book))
    if not out.exists() or not isinstance(old, list) or [f for f, _ in old] != [f for f, _ in now]:
        return False
    changed = [was for (_, was), (_, size) in zip(old, now) if was != size]
    if changed != [before]:
        return False
    extract.write_signature(sig, now)
    return True


def main() -> int:
    noted = {n["key"]: int(n["before"]) for n in json.load(sys.stdin)}
    if not noted or not INVENTORY.exists():
        return 0
    for book in json.loads(INVENTORY.read_text()):
        if book["key"] in noted:
            accept(book, noted[book["key"]])
    return 0


if __name__ == "__main__":
    sys.exit(main())
