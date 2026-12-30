"""Whether two files are one edition of a book, told by reading both, page against page.

A book in two editions is two books; one edition in two files is there once too often. The files are called
copies only when every sign agrees: as many pages, the same words on each, the pages in step from cover to
cover, and nothing in the imprint against it. They are two editions when the imprint says so or the pages
differ. Of anything between the two it is not certain, and the person decides.
"""
import re
import sqlite3
from collections import Counter, defaultdict
from collections.abc import Callable
from functools import lru_cache
from itertools import pairwise
from statistics import median, quantiles
from typing import NamedTuple

import isbn
from build_index import page_range, unz
from citations import fold

COPY, EDITION, UNSURE = "copy", "edition", "text"

MIN_LETTERS = 3  # shorter words are where text recognition errs most
MIN_WORDS = 40  # a page with fewer words tells nothing: a plate, a caption
RUN = 3  # words that follow one another, by which a page is found in the other file
MOST_PLACES = 3  # a run on more pages than this is a running head
MIN_RUNS = 4  # shared by two pages before they are one page
FRONT, BACK = 12, 4  # the pages where an edition says which it is
KEPT = 16  # texts in memory: more than the copies of nearly any book
NEAR = 3  # pages; matched pages further apart than this say nothing of the paging between them

# All of these are needed for a copy.
FEWEST_PAGES = 5  # with words, in each file
SPARE_PAGES, SPARE_SHARE = 2, 0.05  # covers and blank leaves that one of the files may lack
WHOLE = 0.97  # of the pages of either file are in the other
SAME_WORDS, WORST_WORDS = 0.9, 0.8  # shared by the pages: by half of them, and by all but the worst fifth
IN_STEP = 0.9  # of the pages follow one another in both files alike

# Any of these is enough for two editions, where both files have enough text to tell.
ENOUGH_PAGES = 20
FEW_IN_COMMON = 0.4
OTHER_WORDS, OUT_OF_STEP = 0.6, 0.7
REFLOWED = 0.8  # of the shorter page's words are in the longer one: one text on larger pages, or two pages in one scan

_WORD = re.compile(r"[^\W\d_]+")
_ORDINALS = {name: n for n, name in enumerate(
    ("first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth"), 1)}
# On folded text: "Second revised edition", "3rd ed.", "2. Auflage", "2e edition", "2η εκδοση".
_EDITION = re.compile(rf"\b({'|'.join(_ORDINALS)}|revised|enlarged|expanded|new|\d{{1,2}})(?:st|nd|rd|th|e|eme|a|η)?\b\.?"
                      r"(?:\s+[^\W\d_]+,?){0,2}?\s+(?:(?:edition|edn|auflage|edizione|edicion|edicao|εκδοση)\b|ed\.)")
_COPYRIGHT = re.compile(r"(?i)(?:©|\(c\)|copyright)[^\n]{0,40}?\b(1[89]\d\d|20\d\d)\b")
_ARXIV = re.compile(r"(?i)arxiv:\s*\d{4}\.\d{4,5}v(\d+)")


class Text(NamedTuple):
    """What a file says, as far as it tells one edition from another."""
    source: str  # pdf, djvu, epub: a chapter is not held against a page
    pages: int  # the last with text
    words: dict  # {page: its words}, of the pages with enough of them
    isbns: frozenset
    numbered: frozenset  # the editions it names by number
    renewed: frozenset  # and by word: revised, enlarged
    copyright: int  # the latest year; 0 for none
    version: str  # of a paper on arXiv


class Likeness(NamedTuple):
    """How the pages of two files answer to one another, each from 0 to 1."""
    shorter: float  # the pages of the file with fewer that are in the other
    longer: float
    words: float  # shared by half of the matched pages or more
    worst: float  # shared by all but the worst fifth
    step: float
    held: float  # of the words of the shorter page, by half of the matched pages or more


def read(con: sqlite3.Connection, book: int) -> Text:
    rows = [(src, page, unz(z) or "") for src, page, z in con.execute(
        "SELECT src, page, z FROM pages WHERE id BETWEEN ? AND ? AND src != 'md' ORDER BY id", page_range(book))]
    source = Counter(src for src, _, _ in rows).most_common(1)[0][0] if rows else ""
    texts = {page: text for src, page, text in rows if src == source}
    found = {page: [w for w in _WORD.findall(text.lower()) if len(w) >= MIN_LETTERS] for page, text in texts.items()}
    order = list(texts.values())
    return Text(source, max(texts, default=0), {page: words for page, words in found.items() if len(words) >= MIN_WORDS},
                frozenset(isbn.of_book(con, book)), *_imprint("\n".join(order[:FRONT] + order[FRONT:][-BACK:])))


def _imprint(text: str) -> tuple:
    named = _EDITION.findall(fold(re.sub(r"\s+", " ", text)))
    numbered = {_ORDINALS.get(n) or int(n) for n in named if n in _ORDINALS or n.isdigit()}
    renewed = {n for n in named if n not in _ORDINALS and not n.isdigit()}
    versions = _ARXIV.findall(text)
    return (frozenset(numbered), frozenset(renewed), max(map(int, _COPYRIGHT.findall(text)), default=0),
            versions[0] if versions else "")


def _runs(words: list) -> set:
    return {tuple(words[i:i + RUN]) for i in range(len(words) - RUN + 1)}


def _answering(a: dict, b: dict) -> dict:
    """{page of a: the page of b that shares most with it}."""
    places = defaultdict(set)
    for page, words in b.items():
        for run in _runs(words):
            places[run].add(page)
    found = {}
    for page, words in a.items():
        shared = Counter(p for run in _runs(words) if len(places.get(run, ())) <= MOST_PLACES for p in places.get(run, ()))
        best, count = shared.most_common(1)[0] if shared else (0, 0)
        if count >= MIN_RUNS:
            found[page] = best
    return found


def _shared(a: list, b: list) -> int:
    return sum((Counter(a) & Counter(b)).values())


def likeness(a: dict, b: dict) -> Likeness:
    if len(a) > len(b):
        a, b = b, a
    pairs = sorted(_answering(a, b).items())
    if len(pairs) < 2:
        return Likeness(0, 0, 0, 0, 0, 0)
    shared = [(_shared(a[p], b[q]), *sorted((len(a[p]), len(b[q])))) for p, q in pairs]
    words = [n / longer for n, _, longer in shared]
    steps = [p2 - p1 == q2 - q1 for (p1, q1), (p2, q2) in pairwise(pairs) if p2 - p1 <= NEAR]
    return Likeness(len(pairs) / len(a), len({q for _, q in pairs}) / len(b), median(words),
                    quantiles(words, n=5)[0], sum(steps) / max(1, len(steps)), median(n / shorter for n, shorter, _ in shared))


def _numbers_differ(a: Text, b: Text) -> bool:
    """Each names an edition by number, and none that the other names."""
    return bool((a.numbered and b.numbered and not a.numbered & b.numbered)
                or (a.version and b.version and a.version != b.version))


def _imprints_agree(a: Text, b: Text) -> bool:
    """What one imprint has and the other lacks is a doubt too: a reprint names the edition it was made from."""
    return (a.isbns, a.numbered, a.renewed, a.copyright, a.version) == (b.isbns, b.numbered, b.renewed, b.copyright, b.version)


def _pages_agree(a: Text, b: Text, like: Likeness) -> bool:
    spare = max(SPARE_PAGES, SPARE_SHARE * max(a.pages, b.pages))
    return (min(len(a.words), len(b.words)) >= FEWEST_PAGES and abs(a.pages - b.pages) <= spare
            and min(like.shorter, like.longer) >= WHOLE and like.words >= SAME_WORDS and like.worst >= WORST_WORDS
            and like.step >= IN_STEP)


def _pages_differ(a: Text, b: Text, like: Likeness) -> bool:
    if min(len(a.words), len(b.words)) < ENOUGH_PAGES:
        return False
    is_rewritten = like.words < OTHER_WORDS and like.step < OUT_OF_STEP and like.held < REFLOWED
    return like.shorter < FEW_IN_COMMON or is_rewritten


def compare(a: Text, b: Text) -> str:
    """COPY, EDITION or UNSURE."""
    if _numbers_differ(a, b):
        return EDITION
    if a.source != b.source:
        return UNSURE
    like = likeness(a.words, b.words)
    if _pages_agree(a, b, like):
        # One edition has one ISBN in print and another as an e-book: with the same pages it proves nothing.
        return COPY if _imprints_agree(a, b) else UNSURE
    has_other_isbn = a.isbns and b.isbns and not a.isbns & b.isbns
    return EDITION if has_other_isbn or _pages_differ(a, b, like) else UNSURE


def judge(con: sqlite3.Connection) -> Callable[[int, int], str]:
    """A function that says of two books, by their ids, what `compare` says of their texts."""
    text = lru_cache(maxsize=KEPT)(lambda book: read(con, book))
    ordered = lru_cache(maxsize=None)(lambda a, b: compare(text(a), text(b)))
    return lambda a, b: ordered(min(a, b), max(a, b))
