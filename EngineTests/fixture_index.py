"""Write a small index with the engine's own code, for the app's tests (ZetesisTests/EngineIndexTests).

    python3 EngineTests/fixture_index.py <path.db>

Beside it, books.vectors.db holds one vector per book and books.report.json the report on the library. Book 1 has the word "acanthus" on its pages 2 and 3; book 2 is Greek, with accents the index folds away.
"""
import os
import sys
import tempfile
from pathlib import Path

os.environ.setdefault("ZETESIS_LIBRARY", tempfile.mkdtemp())
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "Engine"))

import book_vectors  # after the path above
import build_index
import embed
import report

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


VECTORS = {1: [1.0, 0.0, 0.0], 2: [0.0, 0.6, 0.8]}  # the rest of each vector is zeros


def write_vectors(path: Path) -> None:
    book_vectors.BOOK_VECTORS = path
    rows = [(BOOKS[book][0], "s", embed.quantize(v + [0.0] * (embed.DIMS - len(v)))) for book, v in VECTORS.items()]
    con = book_vectors.connect()
    with con:
        con.executemany("INSERT OR REPLACE INTO book_vectors VALUES(?, ?, ?)",
                        [*rows, ("A book that left", "s", rows[0][2])])
    con.close()


def write_report(path: Path) -> None:
    """The report on a small library of its own: four books that cite one, two of them the same book."""
    cite = "Bibliography 1999. Tufte, Edward R. Envisioning Information. Cheshire, CT: Graphics Press, 1990. 2001"
    db = path.with_name("cited.db")
    con = build_index.connect(db)
    con.executescript(build_index.SCHEMA)
    for book, name in enumerate(("alpha", "alpha", "beta", "gamma", "delta"), 1):
        text = " ".join(f"{name}{chr(97 + n % 26)}{chr(97 + n // 26)}" for n in range(600))
        con.execute("INSERT INTO books(id, key, title, author, files, pages, text_stamp) VALUES(?, ?, ?, '', '[]', 2, 's')",
                    (book, f"{name}{book}", name))
        build_index.insert_pages(con, book, [{"src": "pdf", "page": n, "text": t} for n, t in enumerate((text, cite), 1)])
    con.commit()
    build_index.finish(con)
    report.make(db, path.with_name("cited.scan.db"), path.with_name("books.report.json"))


def main(path: Path) -> None:
    write_report(path)
    write_vectors(path.with_name("books.vectors.db"))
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
