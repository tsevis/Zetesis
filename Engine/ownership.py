"""Whether the library has a book that a catalogue or a bibliography names, however each of the two writes it.

A catalogue gives the whole title page, a file only the first words of it; a scan is often named by a number, and has no
author; old scans are catalogued with wrong letters. report.owned compares the words of two titles. This compares titles
from their beginning up to where they part, then the numbers, then the letters.
"""
import re
from collections import defaultdict
from pathlib import PurePath

from citations import STOP_WORDS, main_title, words
from textfold import fold

SHORTEST_STEM = 4
# Where a title may end and its subtitle begin; names of files keep only the double space. A comma ends a title only before
# the words title pages go on with: "Arts and Crafts" is not "Arts and crafts, the Swedish movement".
GOES_ON = r"(?:exhibit|compris|contain|consist|show|illustrat|includ|translat|together|with|being|from|in which|in two|for the use)"
JOINT = re.compile(rf"[:;.(\[]|\s{{2,}}|\s[-–—]\s|,\s*(?={GOES_ON})|\s(?=translated from\b)", re.IGNORECASE)
# What follows is one part of the work, or one year of it.
PART = re.compile(r"\W*(?:\d|(?:vols?|volume|band|tome?|part|book|no|[ivxl]+)\b)", re.IGNORECASE)
SERIES = re.compile(r"\b(?:classics|library|collections?|series|editions?|books|press)\b", re.IGNORECASE)
WITH_AUTHOR, WITHOUT_AUTHOR = 2, 3  # words that say something, for a title to be the same where the author is, or is not, known
# "solidgeometry00bema": the Internet Archive names a scan by its title, its volume (00 where it has none) and its author.
SCAN = re.compile(r"([a-z]{6,16})(\d\d)([a-z]{3,4})(?:_.*)?")
SCAN_TITLE = 16  # letters
NO_VOLUME = "00"
KIND_OF_SCAN = re.compile(r"_(?:bw|text|djvu|\d)$")
SHORTEST_CODE = 10  # letters of a title in the name of a file that is one word
SHORTEST_NUMBER = 8
# What a letter becomes when its encoding is misread: "medi©Œval".
DAMAGE = re.compile(r"(?<=\w)[^\x00-\x7f]*[©®§¶¤¦¨¬±¿\ufffd][^\x00-\x7f]*(?=\w)")
LOST_LETTERS = r"\w{0,3}"


def stem(word: str) -> str:
    """One form for "design", "designs", "designer's" as files write it, and "designing"."""
    for ending in ("ing", "s"):
        if word.endswith(ending) and not word.endswith("ss") and len(word) - len(ending) >= SHORTEST_STEM:
            return word[:-len(ending)]
    return word


def stems(text: str) -> list:
    return [stem(w) for w in words(text)]


def _folded(text: str) -> str:
    return fold(text).lower()


def _letters(text: str) -> str:
    return re.sub(r"[\W_]+", "", _folded(text))


def _weight(title: tuple) -> int:
    """The words of a title that say something."""
    return len({w for w in title if w not in STOP_WORDS and len(w) > 1})


def _beginnings(title: str, surname: str) -> set:
    """The title, and what stands before each of its joints; also without "Goethe's" in front."""
    parts = [title, *(title[:joint.start()] for joint in JOINT.finditer(title) if not PART.match(title, joint.end()))]
    found = {tuple(stems(part)) for part in parts}
    return found | {t[1:] for t in found if t and surname and t[0].startswith(surname)}


def _named(book: dict) -> set:
    """How a file may have the title of its book after something else: its author, or its series."""
    title, names = book["title"], set(words(book["author"]))
    after = [title[joint.end():] for joint in re.finditer(r"[,:]", title)
             if not book["author"] and "," in joint[0] or names & set(words(title[:joint.start()])) or SERIES.search(title, 0, joint.start())]
    return {tuple(stems(part)) for part in after} - {()}


class Library:
    """The library's books, ready to be asked about many titles."""

    def __init__(self, books: list):
        self._whole, self._after, self._by_name = defaultdict(list), defaultdict(list), defaultdict(list)
        self._codes, self._scans, self._numbers = [], defaultdict(set), set()
        for book in books:
            self._whole[tuple(stems(book["title"]))].append(book)
            for title in _named(book):
                self._after[title].append(book)
            for name in book["names"]:
                self._by_name[name].append(book)
            for name in {PurePath(f).stem for f in book["files"]} | {book["title"]}:
                self._keep_name(name)

    def _keep_name(self, name: str):
        for word in _folded(name).split():
            self._numbers |= {word, KIND_OF_SCAN.sub("", word)}
        if len(name.split()) != 1:
            return
        if scan := SCAN.fullmatch(_folded(name)):
            self._scans[scan[1]].add((scan[2], scan[3]))
        else:
            self._codes.append(_letters(name))

    def has(self, title: str, surname: str, number: str = "") -> bool:
        """A book of this title and author, or the very scan of this number."""
        return (self._has_number(number) or self._has_title(title, surname) or self._has_scan(title, surname, number)
                or self._has_code(title, surname) or self._has_damaged(title, surname))

    def _has_number(self, number: str) -> bool:
        return len(number) >= SHORTEST_NUMBER and any(c.isdigit() for c in number) and _folded(number) in self._numbers

    def _has_title(self, title: str, surname: str) -> bool:
        name = set(words(surname))
        for beginning in _beginnings(title, surname):
            weight = _weight(beginning)
            if weight < WITH_AUTHOR:
                continue
            whole = self._whole.get(beginning, [])
            if name and any(name <= b["names"] for b in whole + self._after.get(beginning, [])):
                return True
            if weight >= WITHOUT_AUTHOR and any(not b["author"] for b in whole):
                return True
        return False

    def _has_scan(self, title: str, surname: str, number: str) -> bool:
        author, asked = _letters(surname), SCAN.fullmatch(_folded(number))
        volume = asked[2] if asked else NO_VOLUME
        return bool(author) and any(author.startswith(by) and (volume == own or NO_VOLUME in (volume, own))
                                    for own, by in self._scans.get(_first_letters(title)[:SCAN_TITLE], ()))

    def _has_code(self, title: str, surname: str) -> bool:
        author, letters = _letters(surname), _first_letters(main_title(title))
        return bool(author) and len(letters) >= SHORTEST_CODE and any(author in code and letters in code for code in self._codes)

    def _has_damaged(self, title: str, surname: str) -> bool:
        """The title but for the letters a catalogue lost."""
        parts = [_letters(part) for part in DAMAGE.split(main_title(title))]
        if len(parts) < 2 or not surname:
            return False
        whole = re.compile(LOST_LETTERS.join(map(re.escape, parts)))
        return any(whole.fullmatch(_letters(main_title(b["title"]))) for b in self._by_name.get(words(surname)[-1], []))


def _first_letters(title: str) -> str:
    """The letters of a title as codes begin with them: without an article."""
    return _letters(re.sub(r"^(?:the|an?)\s", "", title.strip(), flags=re.IGNORECASE))
