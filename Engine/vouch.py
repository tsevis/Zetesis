"""Which books the library's own pages name, for the app's shop window:

    python3 vouch.py < books.json

The input is a JSON list of {"id", "title", "author", "isbns"}: books a catalogue on the internet knows. The output
is a JSON list of {"id", "count", "books"} for those that the library's books name, title and author together, and
that the library does not have; "books" is as in the report's missing ones. A catalogue files *Dracula* under
photographic fiction, so its word alone is not enough to show a book to anyone. A book asked about with "taught" is on
the lists of many courses: it comes back with no books when none names it, as long as the library lacks it and a
person wrote it.
"""
import json
import sqlite3
import sys
from contextlib import closing
from pathlib import Path

import duplicates
import isbn
import ownership
import report
from citations import main_title, words
from config import current_db, read_only

MOST = 2500  # books of one question
# Words between an author and a title of a word or two: "Ruder, Emil. Typography", not "typography" on Ruder's page.
BESIDE = 10
# Bodies that catalogues name as authors. Their last word stands beside any title in any bibliography.
BODIES = {"academy", "association", "board", "college", "commission", "committee", "company", "council", "department", "gallery", "institute",
          "institution", "library", "ministry", "museum", "office", "press", "school", "service", "society", "staff", "university"}

AFTER_A_NAME = {"jr", "sr", "ii", "iii", "iv", "phd", "md", "et", "al", "ed", "eds"}


def last_report(path: Path) -> tuple[duplicates.Groups, frozenset]:
    """The groups of copies and the ISBNs the last report found; none before there is one."""
    groups = duplicates.Groups()
    known = json.loads(path.read_text()) if path.exists() else {}
    for group in known.get("duplicates", []):
        for book in group["books"][1:]:
            groups.join(group["books"][0], book)
    return groups, frozenset(known.get("isbns", []))


def surname_of(author: str) -> str:
    """"Albers, Anni" and "Anni Albers" are both of Albers."""
    name = [w for w in words(author.split(",")[0]) if w not in AFTER_A_NAME and not w.isdigit()]
    return name[-1] if name and BODIES.isdisjoint(name) else ""


def work_of(book: dict) -> tuple:
    """The same for every entry a catalogue has of one book."""
    return surname_of(book["author"]), frozenset(report.stems(report.bare_title(book["title"])))


def lacking(books: list, own: list, isbns: frozenset) -> list:
    """Without the books the library has, by title and author, by ISBN or by the number of the scan, in any entry of theirs."""
    indexed, library = report.by_word(own), ownership.Library(own)
    has = {work_of(b) for b in books
           if any(isbn.full(number) in isbns for number in b["isbns"])
           or report.owned(report.may_be(indexed, b["title"]), surname_of(b["author"]), b["title"])
           or library.has(b["title"], surname_of(b["author"]), b["id"])}
    return [b for b in books if work_of(b) not in has]


def vouched(con: sqlite3.Connection, asked: list, copies: duplicates.Groups, isbns: frozenset) -> list:
    """The asked books that the library names and lacks."""
    asked = [b for b in asked[:MOST] if surname_of(b["author"]) and words(main_title(b["title"]))]
    found = []
    for book in lacking(asked, report.load_books(con), isbns):
        phrase = report.phrase_of(report.whole_work(book["title"]), book["author"])
        if not phrase or not words(phrase):
            continue
        is_short = len(words(phrase)) <= report.SHORT_TITLE
        found_by = report.mentions(con, surname_of(book["author"]), phrase, BESIDE if is_short else report.NEAR, strict=is_short)
        named = report.once_per_copy(found_by, copies)
        if named or book.get("taught"):
            found.append({"id": book["id"], "count": len(named), "books": named})
    return found


def main() -> int:
    asked = [{"id": str(b["id"]), "title": str(b["title"]), "author": str(b["author"]), "isbns": [str(n) for n in b.get("isbns", [])],
              "taught": bool(b.get("taught"))}
             for b in json.load(sys.stdin)]
    db = current_db()
    if db is None or not db.exists():
        return 1
    with closing(sqlite3.connect(read_only(db), uri=True)) as con:
        json.dump(vouched(con, asked, *last_report(report.REPORT)), sys.stdout, ensure_ascii=False)
    return 0


if __name__ == "__main__":
    sys.exit(main())
