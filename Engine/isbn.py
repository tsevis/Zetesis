"""The ISBNs a book prints of itself, which name it in every edition and however its file is called."""
import re
import sqlite3

from build_index import page_range, unz

FRONT, BACK = 14, 3  # pages read at each end of a book
MOST = 6  # a page with more of them lists other books
MOST_AT_BACK = 3  # and so does one at the end, sooner
_NUMBER = re.compile(r"(?<![\d-])(?:97[89][\s\-–‐]?)?(?:\d[\s\-–‐]?){9}[\dXx](?!\d)")


def full(number: str) -> str | None:
    """Thirteen digits, from either length; None when the check digit is wrong."""
    digits = re.sub(r"[^\dXx]", "", number).upper()
    if len(digits) == 13 and digits.isdigit() and digits[:3] in ("978", "979"):
        return digits if _check(digits[:12]) == digits[12] else None
    if len(digits) == 10 and digits[:9].isdigit():
        total = sum((10 if d == "X" else int(d)) * (10 - n) for n, d in enumerate(digits))
        return "978" + digits[:9] + _check("978" + digits[:9]) if total % 11 == 0 else None
    return None


def _check(twelve: str) -> str:
    return str(-sum(int(d) * (3 if n % 2 else 1) for n, d in enumerate(twelve)) % 10)


def on_page(text: str, most: int = MOST) -> set:
    if "ISBN" not in text.upper():
        return set()
    found = {full(number) for number in _NUMBER.findall(text)} - {None}
    return found if len(found) <= most else set()


def of_book(con: sqlite3.Connection, book: int) -> set:
    first, last = page_range(book)
    found = set()
    for order, limit, most in (("ASC", FRONT, MOST), ("DESC", BACK, MOST_AT_BACK)):
        rows = con.execute(f"SELECT z FROM pages WHERE id BETWEEN ? AND ? ORDER BY id {order} LIMIT ?", (first, last, limit))
        found.update(*(on_page(unz(z) or "", most) for z, in rows))
    return found


def of_library(con: sqlite3.Connection, books: list) -> list:
    """The ISBNs of all the library's books, in order."""
    return sorted(set().union(*(of_book(con, book["id"]) for book in books)))
