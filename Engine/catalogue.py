"""The numbers librarians gave the library's books, learnt from Open Library:  python3 catalogue.py < answers.json

The engine never uses the internet. This says what to ask, the app asks it, if the person lets it (OpenWeb.swift), and
brings the answers back here with the next call. A book is asked about by the ISBNs it prints of itself, and if those
are not known, by its title and author. What was learnt is kept, "not found" too, so no book is asked about twice
unless its title or author changes. Papers are in no such catalogue and are left out.

The input is a JSON list of {"by", "keys", "query", "answer"}: the questions of the last call, each with the text that
came back; an empty list at first. A question whose answer could not be read is put again. The output is {"questions",
"left", "learnt", "ready"}: what to ask next, how many books are not done, for how many a number came, and whether
nearly all are done. From then on the numbers are used for topics (witnesses.py): sooner, a guess would be judged by the
numbers of some of its neighbours only.
"""
import json
import re
import sqlite3
import sys
import unicodedata
from contextlib import closing

import isbn
import safewrite
import witnesses
from config import CATALOGUE, current_db, read_only
from papers import PAPERS
from textfold import fold
from vouch import surname_of

# Books looked at in one call, and asked about in one question: the address of a question must stay short.
MOST_BOOKS = 240
BOOKS_BY_ISBN, BOOKS_BY_TITLE = 20, 12
MOST_ISBNS = 3
MOST_WORDS = 7
MIN_SURNAME = 3
# Unesco counts as a book what has at least 49 pages. Without an ISBN, anything shorter is a letter or a contract as often.
MIN_PAGES = 49
# So many of the books must be done before their numbers are used: one question that is never answered must not stop it.
ENOUGH = 0.95
# Of the numbers of one book, and the signs of one; anybody can write in the catalogue.
MOST_NUMBERS, MOST_SIGNS = 40, 40
NO_AUTHOR = {"unknown", "various", "anonymous"}
OPERATORS = {"and", "or", "not", "to"}
_WORD = re.compile(r"[^\W_]+")
_IN_BRACKETS = re.compile(r"\(([^()]+)\)")
_SITE = re.compile(r"\blib(?:rary)?\b|\d?lib\.\w+", re.IGNORECASE)
_SUBTITLE = re.compile(r"[:(\[]|  | - ")
_NEXT_AUTHOR = re.compile(r"[;&]| and |, (?=\w+ \w)")


def written(text: str) -> list:
    """The words as they are written, for a question."""
    return [word for word in _WORD.findall(unicodedata.normalize("NFC", text).lower()) if word not in OPERATORS]


def words(text: str) -> list:
    """The words without their accents, to compare."""
    return written(fold(text) or "")


def _name_of(author: str) -> str:
    name = "" if _SITE.search(author) else surname_of(_NEXT_AUTHOR.split(author)[0])
    return name if len(name) >= MIN_SURNAME and name not in NO_AUTHOR else ""


def surname(book: dict) -> str:
    """Of its first author; where the file gives none, of the one in its name: "Title (Author)"."""
    named = _IN_BRACKETS.findall(book["title"])
    return _name_of(book["author"]) or (_name_of(named[-1]) if named else "")


def main_title(title: str) -> str:
    return _SUBTITLE.split(title)[0]


def title_words(title: str) -> list:
    return words(main_title(title))[:MOST_WORDS]


def is_nameable(book: dict) -> bool:
    """A library may know it by its title and author."""
    return bool((book.get("pages", MIN_PAGES) or 0) >= MIN_PAGES and title_words(book["title"]) and surname(book))


def stamp(book: dict) -> str:
    return f"{book['title']}|{book['author']}"


def _tried(book: dict, known: dict) -> dict:
    """What is known of a book under the title it has now."""
    entry = known.get(book["key"], {})
    return entry if entry.get("stamp") == stamp(book) else {}


def next_way(book: dict, known: dict, isbns: dict) -> str | None:
    """How to ask about a book: by "isbn", then by "title", "alone" if others filled the answer; None when it is done, or has nothing to ask with."""
    entry = _tried(book, known)
    if entry.get("dewey") or entry.get("congress") or entry.get("tried") == "title":
        return None
    if isbns.get(book["key"]) and not entry.get("tried"):
        return "isbn"
    if not is_nameable(book):
        return None
    return "alone" if entry.get("tried") == "crowd" else "title"


def _portions(books: list, size: int) -> list:
    return [books[at:at + size] for at in range(0, len(books), size)]


def _by_title(book: dict) -> str:
    return f"(title:({' AND '.join(written(main_title(book['title']))[:MOST_WORDS])}) AND author:{surname(book)})"


def questions(books: list, known: dict, isbns: dict) -> list:
    ways = {book["key"]: next_way(book, known, isbns) for book in books}
    by_isbn, by_title, alone = ([b for b in books if ways[b["key"]] == way] for way in ("isbn", "title", "alone"))
    return [{"by": "isbn", "keys": [b["key"] for b in part],
             "query": f"isbn:({' OR '.join(number for b in part for number in isbns[b['key']][:MOST_ISBNS])})"}
            for part in _portions(by_isbn, BOOKS_BY_ISBN)] + [
            {"by": "title", "keys": [b["key"] for b in part], "query": " OR ".join(map(_by_title, part))}
            for part in _portions(by_title, BOOKS_BY_TITLE) + _portions(alone, 1)]


def _texts(value: object) -> list:
    return [text for text in value if isinstance(text, str)] if isinstance(value, list) else []


def _numbers(value: object) -> list:
    return [text for text in _texts(value) if text.isascii() and len(text) <= MOST_SIGNS][:MOST_NUMBERS]


def read(answer: str) -> tuple[list, bool] | None:
    """The books of an answer, and whether there were more than it holds; None when it is not one."""
    try:
        found = json.loads(answer)
        docs, count = found["docs"], found.get("numFound")
    except (ValueError, KeyError, TypeError, AttributeError, RecursionError):
        return None
    if not isinstance(docs, list):
        return None
    return [{"title": doc["title"] if isinstance(doc.get("title"), str) else "", "author_name": _texts(doc.get("author_name")),
             "isbn": {isbn.full(number) for number in _texts(doc.get("isbn"))}, "ddc": _numbers(doc.get("ddc")), "lcc": _numbers(doc.get("lcc"))}
            for doc in docs if isinstance(doc, dict)], isinstance(count, int) and count > len(docs)


def is_it(doc: dict, by: str, book: dict, isbns: dict) -> bool:
    if by == "isbn":
        return not doc["isbn"].isdisjoint(isbns.get(book["key"], []))
    return set(title_words(book["title"])) <= set(words(doc["title"])) and surname(book) in words(" ".join(doc["author_name"]))


def _worth(doc: dict, book: dict) -> tuple:
    """Of the entries that may be the book: one with a title like its own (a book prints the ISBNs of others by its
    author too), with numbers, and with its very title."""
    shelves, own, its = witnesses.classes(doc["ddc"], doc["lcc"]), title_words(book["title"]), title_words(doc["title"])
    return not set(own).isdisjoint(its), bool(shelves), its == own, len(shelves)


def kept(known: dict, books: list, isbns: dict, answers: list) -> dict:
    """known, with what the answers say."""
    by_key, learnt = {book["key"]: book for book in books}, {}
    for question in answers:
        answer = read(question["answer"])
        if answer is None:
            continue  # asked again another time
        docs, is_cut = answer
        for book in (by_key[key] for key in question["keys"] if key in by_key):
            its = [doc for doc in docs if is_it(doc, question["by"], book, isbns)]
            best = max(its, key=lambda doc: _worth(doc, book), default={})
            is_crowded = is_cut and not its and question["by"] == "title" and len(question["keys"]) > 1
            learnt[book["key"]] = {"stamp": stamp(book), "tried": "crowd" if is_crowded else question["by"], "dewey": best.get("ddc", []), "congress": best.get("lcc", [])}
    return {**known, **learnt}


def numbers(known: dict) -> dict:
    """{key: the classes of the book}, of those that have any."""
    found = {key: witnesses.classes(entry.get("dewey", []), entry.get("congress", [])) for key, entry in known.items()}
    return {key: shelves for key, shelves in found.items() if shelves}


def _read() -> dict:
    try:
        kept_file = json.loads(CATALOGUE.read_text())
    except (OSError, ValueError):
        return {}
    return kept_file if isinstance(kept_file, dict) else {}


def load() -> dict:
    return _read().get("books", {})


def numbers_in_use() -> dict:
    """The classes of the books, once nearly all of them have been asked about."""
    kept_file = _read()
    return numbers(kept_file.get("books", {})) if kept_file.get("ready") else {}


def _papers() -> set:
    try:
        return {paper["book"] for paper in json.loads(PAPERS.read_text())["papers"] if paper.get("sure")}
    except (OSError, ValueError, KeyError, TypeError):
        return set()


def is_done(book: dict, known: dict) -> bool:
    entry = _tried(book, known)
    return bool(entry.get("dewey") or entry.get("congress")) or entry.get("tried") == "title"


def nothing_to_ask_with(books: list, known: dict, isbns: dict) -> dict:
    """The books that no question can be made of, as done."""
    return {b["key"]: {"stamp": stamp(b), "tried": "title"} for b in books if not is_done(b, known) and next_way(b, known, isbns) is None}


def books_of_index(con: sqlite3.Connection) -> list:
    papers = _papers()
    rows = con.execute("SELECT id, key, title, author, pages FROM books ORDER BY id")
    return [{"id": i, "key": key, "title": title or "", "author": author or "", "pages": pages or 0}
            for i, key, title, author, pages in rows if i not in papers]


def isbns_of(con: sqlite3.Connection, books: list) -> dict:
    return {book["key"]: isbn.of_library(con, [book])[:MOST_ISBNS] for book in books}


def step(answers: list) -> dict:
    """Keeps what the answers say, and tells what to ask next."""
    db, before = current_db(), load()
    if db is None or not db.exists():
        return {"questions": [], "left": 0, "learnt": 0, "ready": False}
    with closing(sqlite3.connect(read_only(db), uri=True)) as con:
        books = books_of_index(con)
        answered = {key for question in answers for key in question["keys"]}
        about = [book for book in books if book["key"] in answered]
        known = kept(before, about, isbns_of(con, about), answers)
        learnt = len(numbers(known).keys() - numbers(before).keys())
        while True:
            ahead = [book for book in books if not is_done(book, known)]
            batch = ahead[:MOST_BOOKS]
            isbns = isbns_of(con, batch)
            asked = questions(batch, known, isbns)
            if asked or not ahead:
                break
            known = {**known, **nothing_to_ask_with(batch, known, isbns)}
    is_ready = len(ahead) <= (1 - ENOUGH) * len(books) or bool(_read().get("ready"))
    _write(known, is_ready)
    return {"questions": asked, "left": len(ahead), "learnt": learnt, "ready": is_ready}


def _write(known: dict, is_ready: bool) -> None:
    CATALOGUE.parent.mkdir(parents=True, exist_ok=True)
    safewrite.write_text(CATALOGUE, json.dumps({"ready": is_ready, "books": known}, ensure_ascii=False))


def main() -> int:
    answers = [{"by": str(a["by"]), "keys": [str(key) for key in a["keys"]], "answer": str(a["answer"])} for a in json.load(sys.stdin)]
    json.dump(step(answers), sys.stdout, ensure_ascii=False)
    return 0


if __name__ == "__main__":
    sys.exit(main())
