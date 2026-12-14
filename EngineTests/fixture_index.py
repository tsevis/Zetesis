"""Write a small index with the engine's own code, for the app's tests (ZetesisTests/EngineIndexTests).

    python3 EngineTests/fixture_index.py <path.db>

Book 1 has the word "acanthus" on its pages 2 and 3; book 2 is Greek, with accents the index folds away.
"""
import os
import sys
import tempfile
from pathlib import Path

os.environ.setdefault("ZETESIS_LIBRARY", tempfile.mkdtemp())
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "Engine"))

import build_index  # after the path above

BOOKS = {
    1: ("Architecture/Orders", "The Orders", "Vitruvius", "Architecture", [
        "Of temples and their columns.",
        "The Corinthian capital is dressed with acanthus leaves.",
        "Callimachus saw acanthus growing around a basket on a tomb.",
    ]),
    2: ("Ιστορία/Τέχνη", "Ιστορία της Τέχνης", "Γομπρίχ", "Ιστορία", [
        "Η αρχιτεκτονική του Παρθενώνα.",
    ]),
}


def main(path: Path) -> None:
    for leftover in (path, Path(f"{path}-wal"), Path(f"{path}-shm")):
        leftover.unlink(missing_ok=True)
    con = build_index.connect(path)
    con.executescript(build_index.SCHEMA)
    con.execute(f"PRAGMA user_version = {build_index.SCHEMA_VERSION}")
    for book, (key, title, author, topic, pages) in BOOKS.items():
        con.execute("INSERT INTO books(id, key, title, author, topic, tags, auto_topic, files, md, folder, images, "
                    "pages, added, text_stamp) VALUES(?, ?, ?, ?, ?, '', 0, '[]', '[]', NULL, 0, ?, 0, 's')",
                    (book, key, title, author, topic, len(pages)))
        build_index.insert_pages(con, book, [{"src": "pdf", "page": n, "text": t} for n, t in enumerate(pages, 1)])
    con.execute("INSERT INTO info VALUES('updated', 1)")
    con.commit()
    build_index.finish(con)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
