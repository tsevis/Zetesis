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
from collections.abc import Callable
from itertools import combinations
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
MOST_COMPARED = 12  # files of one work held against one another; of more, as of a series under one title, a person decides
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
    """Two files of one "work", in whatever edition, or one "contained" in the other."""
    like = same_title(a["title"], b["title"])
    shorter, longer = sorted((a["pages"], b["pages"]))
    if (share >= SAME_TEXT and shorter >= SAME_LENGTH * longer) or (share >= SAME_WORK and like):
        return "work"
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


ORDER = ("file", "copy", "text", "edition", "contained")


def _gathered(books: list, pairs: list) -> list:
    """The books that the pairs join, as sorted lists."""
    groups, members = Groups(), defaultdict(list)
    for a, b in pairs:
        groups.join(a, b)
    for book in sorted(books):
        members[groups.of(book)].append(book)
    return list(members.values())


def _without(apart: list, near: list) -> list:
    """The pairs of `near` joined into groups, none of which holds a pair of `apart`: a file that may be either of
    two editions does not make them one."""
    groups = []
    for a, b in near:
        if any({a, b} <= group for group in groups):
            continue
        home = next((g for g in groups if (a in g or b in g) and not any(set(pair) <= g | {a, b} for pair in apart)), None)
        if home is None:
            groups.append({a, b})
        else:
            home |= {a, b}
    return groups


def _sorted_out(files: list, judge: Callable) -> list:
    """What the files of one work are to one another; `files` are lists of books with the same file.

    Copies of one edition stand together, each a copy of every other. Two such sets that may be one edition or
    two are a group for the person to look at, and the whole work is a group of editions where it has several."""
    if len(files) > MOST_COMPARED:
        return [("file", sorted(same)) for same in files if len(same) > 1] + [("text", sorted(b for same in files for b in same))]
    sets = []
    for same in files:
        home = next((s for s in sets if all(judge(same[0], other[0]) == "copy" for other in s)), None)
        if home is None:
            sets.append([same])
        else:
            home.append(same)
    found = [("copy" if len(s) > 1 else "file", sorted(b for same in s for b in same)) for s in sets]
    pairs = list(combinations(range(len(sets)), 2))
    told = {pair: {judge(x[0], y[0]) for x in sets[pair[0]] for y in sets[pair[1]]} for pair in pairs}
    two = [pair for pair in pairs if "edition" in told[pair]]
    doubtful = [pair for pair in pairs if pair not in two]
    groups = [(kind, books) for kind, books in found if len(books) > 1]
    for near in _without(two, doubtful):
        groups.append(("text", sorted(b for n in near for b in found[n][1])))
    if two:
        groups.append(("edition", sorted(b for _, books in found for b in books)))
    return groups


def find(books: list, sketches: dict, root: Path, judge: Callable[[int, int], str]) -> tuple[list, Groups]:
    """([{"kind", "books"}], the groups of copies and editions).

    The kinds: the same "file"; a "copy" of one edition; "text" that is much the same, in what may be one edition
    or two; another "edition"; and a book "contained" in another. `judge` (editions.py) tells the middle three."""
    by_id = {b["id"]: b for b in books}
    same_file = identical_files(books, root)
    alike, inside = [], []
    for (a, b), (share, count) in sorted(shared_phrases(sketches).items()):
        kind = kind_of(by_id[a], by_id[b], share, count)
        if kind == "contained" and judge(a, b) != "copy":
            inside.append((a, b))
        elif kind:
            alike.append((a, b))
    groups = Groups()
    for a, b in same_file + alike:
        groups.join(a, b)
    works = defaultdict(list)
    joined = sorted({b for pair in same_file + alike for b in pair})
    for same in _gathered(joined, same_file):
        works[groups.of(same[0])].append(same)
    found = [{"kind": kind, "books": its} for work in works.values() for kind, its in _sorted_out(work, judge)]
    holding = {}
    for a, b in inside:
        if groups.of(a) != groups.of(b):
            small, large = sorted((a, b), key=lambda i: by_id[i]["pages"])
            holding.setdefault((groups.of(small), groups.of(large)), [small, large])
    found += [{"kind": "contained", "books": pair} for pair in holding.values()]
    return sorted(found, key=lambda d: (ORDER.index(d["kind"]), -len(d["books"]), fold(by_id[d["books"][0]]["title"]))), groups
