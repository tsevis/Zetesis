"""Which of the library's items are papers and not books, what each one is, and which cites which.

For the app's Study (Zetesis/Model/Papers). A paper is known by the marks papers carry on their first pages
(an abstract, a DOI, a journal's or a conference's name) and by the list of works at its end. Where the marks
are few it is only "perhaps" one, and the app asks. The answer is a JSON file beside the index; nothing is
written into the library, and nothing is asked of the internet.
"""
import hashlib
import json
import logging
import re
import sqlite3
import time
from collections import Counter, defaultdict
from contextlib import closing
from dataclasses import dataclass, replace
from pathlib import Path

import references
from build_index import page_range, unz
from config import APP_SUPPORT, LIBRARY_ID, current_db, read_only
from paper_facts import (
    abstract_of,
    fuller,
    is_named_on,
    names_in_order,
    top_of,
    year_named,
    year_printed,
)
from paper_title import NO_TITLE, head_of
from references import Reference, squeeze

PAPERS = APP_SUPPORT / f"{LIBRARY_ID}.papers.json"
VERSION = 3  # raise it when the papers must be read again
MAX_PAGES = 120  # a longer item is a book, or a thesis, which is read like one
HEAD_PAGES, TAIL_PAGES = 3, 6  # rows of the index that hold the marks of a paper
SURE, PERHAPS = 3, 1  # marks
SHORT = 40  # pages; a longer item without an abstract or a number may be a magazine or a catalogue
TABLE = "|---|"  # of a list of files or works that somebody wrote
MIN_CITING = 3  # papers that must cite a work before it is reported as missing
MIN_SHORT, MIN_SURNAME = 12, 3  # letters of a short title, and of the author who must stand before it
AUTHORS_WITHIN = 120  # letters
START = MIN_SHORT  # letters a title is first looked for by
SAME = 0.6  # of the longer of two titles, one inside the other, that are one work with and without its subtitle
FIRST_FOUND_BY = 2  # papers whose lists must give a title before it is counted

DOI = re.compile(r"\b10\.\d{4,9}/[^\s\"<>)\]]+")
ARXIV = re.compile(r"(?i)arxiv:\s*(\d{4}\.\d{4,5}|[a-z-]+/\d{7})")
ARXIV_NAME = re.compile(r"^(\d{4}\.\d{4,5})(?:v\d+)?$")
ABSTRACT = re.compile(r"(?im)^[^\w\n]*(?:abstract|a\s?b\s?s\s?t\s?r\s?a\s?c\s?t|résumé|zusammenfassung|περίληψη|resumen)\b")
COVER = re.compile(r"(?i)jstor|researchgate|citation for published|sci-hub")  # what an archive puts before the first page
PROFILE = re.compile(r"(?i)see profile|see discussions, stats")  # only on such a page
FILE_TITLE = re.compile(r"_|^\S*\d\S*$")  # the library has no better title than a file's name, or a number
PERIODICAL = re.compile(r"(?i)\b(?:proceedings|journal of|transactions on|vol\.\s*\d+|issn|conference|siggraph"
                        r"|university|department of|eurographics)\b")
ISBN = re.compile(r"(?i)\bISBN")

log = logging.getLogger("library-update")


@dataclass(frozen=True)
class Paper:
    book: int
    sure: bool
    title: str
    author: str
    year: str
    doi: str
    arxiv: str
    lists: str  # the text of its list of works
    letters: str  # the same, squeezed
    about: str = ""  # its abstract
    top: str = ""  # the letters among which its title is
    is_dated: bool = False  # its number or its file tells its year
    front: int = 1  # its first page, after what an archive put before it

    @property
    def name(self) -> str:
        return squeeze(self.title)


def marks(head: str, tail: str, is_named_as_one: bool, pages: int) -> int:
    """How much an item looks like a paper."""
    has_id = is_named_as_one or bool(DOI.search(head) or ARXIV.search(head))
    has_abstract = bool(ABSTRACT.search(head))
    found = (2 * has_abstract + 2 * has_id + bool(PERIODICAL.search(head))
             + 2 * bool(references.HEADING.search(tail)) - 3 * bool(ISBN.search(head)))
    return found if has_id or has_abstract or pages <= SHORT else min(found, PERHAPS)


def _head(title: str, file: str, front: str, whole: str) -> tuple[str, str]:
    """The title the library has, unless a program wrote it: then it is not on the page and the file's own is."""
    is_one = bool(title) and not NO_TITLE.search(title)
    is_file = not is_one or squeeze(title) == squeeze(file) or bool(FILE_TITLE.search(title))
    own = head_of(title if is_one else file, front, whole, is_file)
    if not is_one or squeeze(title) in squeeze(front):
        return own
    other = head_of(file, front, whole)
    return other if squeeze(other[0]) in squeeze(front) else own


def is_cover(page: str, following: str) -> bool:
    """The page is an archive's, and the paper begins after it."""
    return bool(COVER.search(page) and (PROFILE.search(page) or ABSTRACT.search(following)))


def read_paper(con: sqlite3.Connection, row: tuple) -> Paper | None:
    """The item as a paper; None when it is a book, or has no text to tell by."""
    book, key, title, author, pages = row
    texts = [unz(z) or "" for z, in con.execute("SELECT z FROM pages WHERE id BETWEEN ? AND ? ORDER BY id", page_range(book))]
    head, tail = "\n".join(texts[:HEAD_PAGES]), "\n".join(texts[-TAIL_PAGES:])
    named = ARXIV_NAME.match(key.rsplit("/", 1)[-1])
    score = marks(head, tail, bool(named), pages or 0)
    if not head.strip() or score < PERHAPS or TABLE in texts[0].replace(" ", ""):
        return None
    doi, arxiv = DOI.search(head), named or ARXIV.search(head)
    number = arxiv[1] if arxiv else ""
    whole = "\n".join(texts)
    lists = references.listed(whole)
    file = key.rsplit("/", 1)[-1]
    first = 2 if len(texts) > 1 and is_cover(texts[0], texts[1]) else 1
    # The title and the authors are clearer on the page of an archive that names them.
    page = texts[first - 1]
    front = texts[0] if PROFILE.search(texts[0]) and not ABSTRACT.search(page) else page
    own_title, own_author = _head(title or "", file, front, whole)
    dated = year_named(file, number)
    known = author if author and is_named_on(author, head) else own_author
    return Paper(book, score >= SURE, own_title, known, dated or year_printed(front, lists),
                 doi[0].rstrip(".,;") if doi else "", number, lists, squeeze(lists),
                 abstract_of(page), top_of(front), bool(dated), first)


def read_all(con: sqlite3.Connection) -> list:
    rows = con.execute("SELECT id, key, title, author, pages FROM books WHERE pages <= ? ORDER BY id", (MAX_PAGES,)).fetchall()
    return [paper for row in rows if (paper := read_paper(con, row))]


def names_it(letters: str, paper: Paper) -> bool:
    """A list of works names the paper. A short title may be part of another, so its author must stand before it."""
    name = paper.name
    if len(name) >= references.MIN_LETTERS:
        return name in letters
    surname = squeeze(re.split(r"[,;&]| and ", paper.author)[0].split(" ")[-1])
    if len(name) < MIN_SHORT or len(surname) < MIN_SURNAME:
        return False
    at = letters.find(name)
    return at >= 0 and surname in letters[max(0, at - AUTHORS_WITHIN):at]


def by_start(names) -> dict:
    """{the first letters: the titles that begin with them}, so that a list is read once for all of them."""
    starts: dict[str, set] = defaultdict(set)
    for name in names:
        if len(name) >= START:
            starts[name[:START]].add(name)
    return starts


def names_in(letters: str, starts: dict) -> set:
    """The titles that stand in a list of works."""
    here = {letters[i:i + START] for i in range(len(letters) - START + 1)}
    return {name for start in here & starts.keys() for name in starts[start] if name in letters}


def cited_by_each(papers: list) -> dict:
    """{paper: the library's papers its list names}. Copies of one paper do not cite each other."""
    copies = defaultdict(list)
    for paper in papers:
        copies[paper.name].append(paper)
    starts = by_start(copies)
    return {p.book: sorted(other.book for name in names_in(p.letters, starts) - {p.name} for other in copies[name]
                           if names_it(p.letters, other)) for p in papers}


def works_listed(papers: list) -> dict:
    """{a work's title, squeezed: [(the paper that lists it, the entry)]}."""
    found: dict[str, list[tuple[str, Reference]]] = defaultdict(list)
    for paper in papers:
        for reference in filter(None, map(references.read, references.entries(paper.lists))):
            found[squeeze(reference.title)].append((paper.name, reference))
    return found


def as_others_name_it(paper: Paper, listed: dict, starts: dict) -> Paper:
    """The paper with the title, the year and the authors that other papers give it, where its own pages are unclear.

    A title others list and that stands at the top of the paper's own pages is the paper's.
    """
    tops = [name for name in names_in(paper.top, starts) if len({by for by, _ in listed[name]} - {paper.name}) >= FIRST_FOUND_BY]
    name = max(tops, key=lambda n: (n in paper.name, len(n)), default=paper.name)
    given = [r for by, r in listed.get(name, []) if by != paper.name]
    if not given:
        return paper
    title = paper.title if name in paper.name else _most_common(r.title for r in given)
    year = "" if paper.is_dated else _most_common(r.year for r in given)
    return replace(paper, title=title, year=year or paper.year,
                   author=fuller(paper.author, names_in_order(_most_common(r.author for r in given))))


def _most_common(values) -> str:
    return next((v for v, _ in Counter(v for v in values if v).most_common(1)), "")


def missing(papers: list, owned: set) -> list:
    """The works several papers list and the library does not have, most listed first."""
    found = {name: group for name, group in works_listed(papers).items() if len({by for by, _ in group}) >= FIRST_FOUND_BY
             and not any(name in own or is_same(name, own) for own in owned)}
    starts, citing_by = by_start(found), defaultdict(dict)
    for paper in papers:
        for name in names_in(paper.letters, starts):
            citing_by[name][paper.name] = paper.book
    works = []
    for name, group in found.items():
        citing = citing_by[name]
        if len(citing) >= MIN_CITING:
            works.append({"id": name, "title": _most_common(r.title for _, r in group),
                          "author": _most_common(r.author for _, r in group),
                          "year": _most_common(r.year for _, r in group), "by": sorted(citing.values())})
    return one_entry_per_work(sorted(works, key=lambda w: (-len(w["by"]), w["id"])))


def is_same(one: str, other: str) -> bool:
    """One title is most of the other: it was written without its subtitle, or cut."""
    short, long = sorted((one, other), key=len)
    return len(short) >= SAME * len(long) and short in long


def one_entry_per_work(works: list) -> list:
    """Without a title that is most of one already listed, or the other way round."""
    kept: list = []
    for work in works:
        if not any(is_same(work["id"], k["id"]) for k in kept):
            kept.append(work)
    return kept


def stamp_of(con: sqlite3.Connection) -> str:
    """Changes when an item is added, removed, renamed or read again."""
    rows = con.execute("SELECT id, text_stamp, title, author, pages FROM books ORDER BY id").fetchall()
    return hashlib.sha1(json.dumps([VERSION, rows]).encode()).hexdigest()


def make(db: Path, out: Path) -> bool:
    """Writes the papers when the library changed since the last time; True if it did."""
    uri = read_only(db)
    with closing(sqlite3.connect(uri, uri=True)) as con:
        stamp = stamp_of(con)
        try:
            if json.loads(out.read_text()).get("stamp") == stamp:
                return False
        except (OSError, ValueError):
            pass
        papers = read_all(con)
        listed = works_listed(papers)
        starts = by_start(listed)
        papers = [as_others_name_it(p, listed, starts) for p in papers]
        titles = {squeeze(t or "") for t, in con.execute("SELECT title FROM books")} | {p.name for p in papers}
    cites = cited_by_each(papers)
    owned = {t for t in titles if len(t) >= references.MIN_LETTERS}
    result = {"version": VERSION, "stamp": stamp, "made": time.time(),
              "papers": [{"book": p.book, "sure": p.sure, "title": p.title, "author": p.author, "year": p.year,
                          "doi": p.doi, "arxiv": p.arxiv, "about": p.about, "front": p.front,
                          "cites": cites[p.book]} for p in papers],
              "missing": missing([p for p in papers if p.sure], owned)}
    tmp = out.with_suffix(".tmp")
    tmp.write_text(json.dumps(result, ensure_ascii=False))
    tmp.replace(out)
    return True


def main() -> bool:
    db = current_db()
    return bool(db and db.exists()) and make(db, PAPERS)
