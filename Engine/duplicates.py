"""The same book in more than one file, told by the text the files share, whatever they are called.

Each book is reduced to a sketch: the hashes of the five-word phrases that begin with one of a fixed
sample of words. Two files with the same text share most of their sketches, through different scans
and different text recognition; two books that only share a title share none.
"""
import os
import re
import zlib
from bisect import bisect_left
from collections import Counter, defaultdict
from pathlib import Path

from citations import fold, words
from places import place

PHRASE = 5
SAMPLE_ONE_IN = 23
MIN_WORD = 5  # shorter words begin too many phrases that every book has
MAX_SKETCH = 4000
MAX_BOOKS_PER_PHRASE = 8  # a phrase in more books than this is a formula, not a copy
MIN_SHARED = 5
SAME_TEXT = 0.6
SAME_WORK = 0.3
CONTAINED, MIN_CONTAINED = 0.4, 20
SAME_LENGTH = 0.8
TITLE_LIKE = 0.7
TITLE_BEGINS = 3  # words
FILE_PROBE = 1 << 20
HASH_SLICE = 1 << 28
NOT_DOWNLOADED = 0x40000000  # SF_DATALESS: reading such a file would fetch it from iCloud
_WORD = re.compile(r"[^\W\d_]+")
_NUMBER = re.compile(r"(?i)\b(?:vol(?:ume)?|part|book|tome?|band|teil|no|issue|τόμος|том|книга)\b\.?\s*(\w+)")


def sketch_page(text: str) -> set:
    found = _WORD.findall(text.lower())
    return {zlib.crc32(" ".join(found[i:i + PHRASE]).encode()) for i in range(len(found) - PHRASE + 1)
            if len(found[i]) >= MIN_WORD and zlib.crc32(found[i].encode()) % SAMPLE_ONE_IN == 0}


def trim(sketch: set) -> list:
    """The smallest hashes: the same ones are kept in every copy."""
    return sorted(sketch)[:MAX_SKETCH]


def numbers(title: str) -> set:
    return {fold(n) for n in _NUMBER.findall(title)}


def same_title(a: str, b: str) -> bool:
    """They begin alike, one holds the other's words, and they are not different volumes of one work."""
    x, y = words(a), words(b)
    begin = min(len(x), len(y), TITLE_BEGINS)
    if not begin or x[:begin] != y[:begin] or numbers(a) != numbers(b):
        return False
    return len(set(x) & set(y)) >= TITLE_LIKE * min(len(set(x)), len(set(y)))


def shared_phrases(sketches: dict) -> dict:
    """{(book, book): share of the shorter sketch, count} for the pairs that have phrases in common."""
    pairs = Counter()
    # A slice of the hashes at a time, so that a large library fits in memory. Sketches are sorted.
    for start in range(0, 1 << 32, HASH_SLICE):
        holders = defaultdict(list)
        for book, sketch in sketches.items():
            for phrase in sketch[bisect_left(sketch, start):bisect_left(sketch, start + HASH_SLICE)]:
                holders[phrase].append(book)
        for books in holders.values():
            if 1 < len(books) <= MAX_BOOKS_PER_PHRASE:
                books = sorted(books)
                pairs.update((a, b) for i, a in enumerate(books) for b in books[i + 1:])
    return {(a, b): (n / min(len(sketches[a]), len(sketches[b])), n) for (a, b), n in pairs.items() if n >= MIN_SHARED}


def kind_of(a: dict, b: dict, share: float, count: int) -> str | None:
    like = same_title(a["title"], b["title"])
    shorter, longer = sorted((a["pages"], b["pages"]))
    if share >= SAME_TEXT and shorter >= SAME_LENGTH * longer:
        return "text"
    if share >= SAME_WORK and like:
        return "edition"
    if share >= CONTAINED and count >= MIN_CONTAINED:
        return "contained"
    return None


def _probe(path: Path, size: int) -> tuple:
    with open(path, "rb") as f:
        parts = []
        for at in (0, size // 2, max(0, size - FILE_PROBE)):
            f.seek(at)
            parts.append(zlib.crc32(f.read(FILE_PROBE)))
    return tuple(parts)


def identical_files(books: list, root: Path) -> list:
    """Pairs of books whose files have the same size and the same bytes at the start, middle and end."""
    by_size = defaultdict(list)
    for book in books:
        for rel in book["files"]:
            try:
                st = os.stat(place(rel, root))
            except OSError:
                continue
            if st.st_size and not getattr(st, "st_flags", 0) & NOT_DOWNLOADED:
                by_size[st.st_size].append((book["id"], place(rel, root)))
    pairs = set()
    for size, files in by_size.items():
        if len({book for book, _ in files}) < 2:
            continue
        by_content = defaultdict(set)
        for book, path in files:
            try:
                by_content[_probe(path, size)].add(book)
            except OSError:
                continue
        for same in by_content.values():
            first, *rest = sorted(same)
            pairs.update((first, other) for other in rest)
    return sorted(pairs)


class Groups:
    """Books joined into groups; `of` names the group a book is in."""

    def __init__(self) -> None:
        self._parent = {}

    def of(self, book: int) -> int:
        while self._parent.get(book, book) != book:
            book = self._parent[book]
        return book

    def join(self, a: int, b: int) -> None:
        a, b = self.of(a), self.of(b)
        if a != b:
            self._parent[max(a, b)] = min(a, b)


RANK = {"file": 0, "text": 1, "edition": 2}


def find(books: list, sketches: dict, root: Path) -> tuple[list, Groups]:
    """([{"kind", "books"}], the groups of copies). A group is as sure as its least sure pair."""
    by_id = {b["id"]: b for b in books}
    pairs = [("file", a, b) for a, b in identical_files(books, root)]
    known = {(a, b) for _, a, b in pairs}
    for (a, b), (share, count) in sorted(shared_phrases(sketches).items()):
        kind = kind_of(by_id[a], by_id[b], share, count)
        if kind and (a, b) not in known:
            pairs.append((kind, a, b))
    groups, worst, members = Groups(), {}, defaultdict(set)
    # The surest pairs first: a pair already joined through surer ones adds no doubt to its group.
    for kind, a, b in sorted((p for p in pairs if p[0] in RANK), key=lambda p: RANK[p[0]]):
        if groups.of(a) == groups.of(b):
            continue
        rank = max(RANK[kind], worst.get(groups.of(a), 0), worst.get(groups.of(b), 0))
        groups.join(a, b)
        worst[groups.of(a)] = rank
    for _, a, b in (p for p in pairs if p[0] in RANK):
        members[groups.of(a)] |= {a, b}
    names = {rank: kind for kind, rank in RANK.items()}
    found = [{"kind": names[worst[g]], "books": sorted(m)} for g, m in members.items()]
    inside = {}
    for kind, a, b in pairs:
        if kind == "contained" and groups.of(a) != groups.of(b):
            small, large = sorted((a, b), key=lambda i: by_id[i]["pages"])
            inside.setdefault((groups.of(small), groups.of(large)), [small, large])
    found += [{"kind": "contained", "books": pair} for pair in inside.values()]
    order = [*RANK, "contained"]
    return sorted(found, key=lambda d: (order.index(d["kind"]), -len(d["books"]),
                                        fold(by_id[d["books"][0]]["title"]))), groups
