"""The books that a page of text cites, read from its notes and bibliography.

A citation is found by its cheapest sure sign, "City: Publisher, year" (or "City year"), and only the
text just before it is searched for a title and an author. Searching whole pages for whole citations
took minutes for a few books; this reads a large library in well under one.
"""
import re
import unicodedata
from collections import defaultdict
from dataclasses import dataclass

UPPER = "A-ZÀ-ÖØ-ÞΑ-ΩΆΈΉΊΌΎΏА-Я"
YEAR = r"(?:1[5-9]\d\d|20[0-2]\d)"
WINDOW = 260  # characters before the place that can hold the author and the title
MAX_PAGE_CHARS = 20_000
MIN_YEARS = 2  # a page with fewer years on it is not a list of citations
MIN_TITLE, MAX_TITLE = 6, 180
MIN_NAME = 3  # letters
# Where most books are published. A place not listed here counts once PLACE_BOOKS books print it.
PLACES = frozenset(
    ["London", "New York", "Oxford", "Cambridge", "Paris", "Berlin", "Munich", "München", "Leipzig", "Vienna", "Wien", "Rome", "Roma", "Milan", "Milano", "Florence", "Firenze", "Princeton", "Chicago", "Venice", "Venezia", "Torino", "Stuttgart", "Leiden", "Amsterdam", "Athens", "Αθήνα", "Αθήναι", "Θεσσαλονίκη", "Boston", "Mainz", "Darmstadt", "Köln", "Cologne", "Frankfurt", "Basel", "Zürich", "Zurich", "Washington", "Philadelphia", "Berkeley", "New Haven", "Edinburgh", "Bologna", "Napoli", "Madrid", "Barcelona", "Brussels", "Bruxelles", "Istanbul", "Tübingen", "Göttingen", "Hamburg", "Cambridge, MA", "Cambridge, Mass.", "New Haven, CT", "Cheshire, CT", "Harmondsworth", "Toronto", "Princeton, NJ", "Minneapolis", "Los Angeles", "San Francisco", "London and New York", "New York and London", "Москва", "Київ"])
PLACE_BOOKS = 4

_WORD = rf"[{UPPER}][\w.'’\-]{{1,14}}"
_PLACE = rf"{_WORD}(?:(?:,| and| &|/)? {_WORD}){{0,3}}"
_CITY = "|".join(sorted((re.escape(p) for p in PLACES if "," not in p), key=len, reverse=True))
ANCHORS = (
    re.compile(rf"(?<![\w.'’\-])({_PLACE}): ([{UPPER}][^():;.\d]{{1,45}}),? \(?({YEAR})"),
    re.compile(rf"(?<=[.)\]] )({_PLACE}): ([{UPPER}][^():;.\d]{{2,45}})\.()"),
    re.compile(rf"(?<=[,(.] )({_CITY})(),? ({YEAR})"),
)
_NAME = rf"[{UPPER}][\w'’\-]+"
_INITIALS = rf"(?:[{UPPER}]\.[ \-]?){{1,4}}"
# "Tufte, Edward R. " and "Tufte, E. R. (1983) "
INVERTED = re.compile(rf"(?<!\w)((?:(?:van|von|de|du) )?{_NAME}), ((?:{_NAME}|{_INITIALS})[^:()\d“\"‘]{{0,60}}?)"
                      rf"(?:\.|, eds?\.|\(eds?\.\))?,? ?(?:[.,] ?|\()(?:(\d{{4}})[a-z]?\)?[.,:]? )?(?=[{UPPER}\d])")
# "Edward R. Tufte, ". A name is a whole word: a run of capitals can be cut into names in more ways than can be tried.
_WHOLE_NAME = rf"{_NAME}(?![\w'’\-])"
DIRECT = re.compile(rf"(?<!\w)((?:{_WHOLE_NAME}|{_INITIALS})(?: ?(?:{_WHOLE_NAME}|{_INITIALS}|van|von|de|and|&)){{1,5}}), "
                    rf"(?=[{UPPER}\d])")
NOT_A_PERSON = re.compile(r"Press|University|Museum|Books|Publish|Sons\b|York|London|\bIn\b|\bSee\b")
# The end of another citation inside what should be one title.
ANOTHER = re.compile(r"\d{4}\)|\d{4}\. |[a-z]{3,}\. [A-Z]")
# What follows is a chapter, an article or a leftover, not a book.
NOT_A_BOOK = re.compile(r"(?:In|Ibid|See|Trans|Vol|eds?|Unpub|Journal|Proceedings|Proc|Transactions)\b"
                        r"|\d+(?:st|nd|rd|th) ed|\d+ vols|\w+;"
                        rf"|[{UPPER}]\.|.*(?:Press|Publish\w*)$|\W")
IN_A_BOOK = re.compile(r"[”\"’],? [iI]n |\bin [A-Z][\w. ]+ \(?eds?\b|\bIn:? ")
STOP_WORDS = frozenset(["the", "a", "an", "of", "and", "in", "on", "for", "to", "with", "from", "by", "de", "la", "le", "les", "der", "die", "das", "und", "des", "et", "il", "i", "e", "di", "del", "l", "d", "s", "its"])
_JOIN = re.compile(r"(\w)[-\u00ad]\s*\n\s*(\w)")
_SPACE = re.compile(r"\s+")
_YEARS = re.compile(YEAR)


@dataclass(frozen=True)
class Citation:
    surname: str  # folded, its words as the index holds them: "o brien"
    author: str
    title: str
    place: str
    publisher: str
    year: str


def fold(text: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", (text or "").lower()) if not unicodedata.combining(c))


def words(text: str) -> list:
    """The words that tell one title from another, folded."""
    return [w for w in re.findall(r"[^\W_]+", fold(re.sub(r"['’]s\b", "s", text or ""))) if w not in STOP_WORDS]


_ABBREVIATED = "".join(rf"(?<!\b{short})" for short in ("Mr", "Mrs", "Ms", "Dr", "St", "Ste", "Prof", "Vol", "No"))
_SUBTITLE = re.compile(rf"[:;(]|{_ABBREVIATED}\. |—| – ")


def main_title(title: str) -> str:
    """The title without its subtitle."""
    return _SUBTITLE.split(title)[0].strip(" ,.")


def one_line(text: str) -> str:
    return _SPACE.sub(" ", _JOIN.sub(r"\1\2", text))


_HERE = "|".join(sorted(map(re.escape, PLACES), key=len, reverse=True))
_NEXT_PUBLISHER = re.compile(rf",? \(?(?:{_HERE})(?::|,? {YEAR}).*$|, {YEAR}\b.*$")
_PLACE_WORDS = frozenset(w for p in PLACES for w in words(p))


def clean_title(title: str) -> str:
    """Up to where another edition's place or year begins."""
    return _NEXT_PUBLISHER.sub("", title).strip(" .,;*“”\"‘’'")


def _direct(before: str) -> tuple | None:
    for m in reversed(list(DIRECT.finditer(before))):
        title = before[m.end():]
        if not NOT_A_PERSON.search(m[1]) and MIN_TITLE <= len(title) <= MAX_TITLE and not ANOTHER.search(title):
            return re.split(r" and | & ", m[1])[0].split()[-1], m[1], title, ""
    return None


def _inverted(before: str) -> tuple | None:
    for m in INVERTED.finditer(before):
        title = before[m.end():].strip()
        if not NOT_A_PERSON.search(m[1] + m[2]) and MIN_TITLE <= len(title) <= MAX_TITLE and not ANOTHER.search(title):
            return m[1], f"{m[1]}, {m[2]}", title, m[3] or ""
    return None


def _parse(before: str, place: str, publisher: str, year: str) -> Citation | None:
    # The place may have swallowed the end of the title: "Computing. Cambridge" is "Cambridge".
    swallowed = list(re.finditer(r"\w{3,}\.\s", place))
    if swallowed:
        before, place = before + place[:swallowed[-1].end()], place[swallowed[-1].end():]
    before = before.rstrip()
    in_brackets = before.endswith("(")
    before = before.rstrip(" (,")
    if before.rstrip(" .,").endswith(('"', "”", "’")) or IN_A_BOOK.search(before[-MAX_TITLE:]):
        return None
    found = (_direct(before) if in_brackets else None) or _inverted(before)
    if not found:
        return None
    surname, author, title, year_before = found
    title = clean_title(title)
    if NOT_A_BOOK.match(title) or title in PLACES or "*" in title + author or len("".join(words(main_title(title)))) < MIN_NAME:
        return None
    parts = re.findall(r"[^\W_]+", fold(surname))
    if len("".join(parts)) < MIN_NAME or _PLACE_WORDS.issuperset(parts):
        return None
    return Citation(" ".join(parts), author.strip(" ,"), title, place.strip(), publisher.strip(" ,"), year or year_before)


def find(text: str) -> list:
    """The books cited on a page, in the order of the signs they were found by."""
    if len(_YEARS.findall(text)) < MIN_YEARS:
        return []
    line = one_line(text)[:MAX_PAGE_CHARS]
    found, seen = [], set()
    for anchor in ANCHORS:
        for m in anchor.finditer(line):
            citation = _parse(line[max(0, m.start() - WINDOW):m.start()], m[1], m[2], m[3])
            key = citation and (citation.surname, citation.title)
            if citation and key not in seen:
                seen.add(key)
                found.append(citation)
    return found


def city(place: str) -> str:
    """"Vancouver" of "Vancouver, BC"."""
    return place.split(",")[0].strip()


def known_cities(by_book: dict) -> set:
    """The cities of PLACES, and those that several books name."""
    books = defaultdict(set)
    for book, cited in by_book.items():
        for _, c in cited:
            books[city(c.place)].add(book)
    learned = {p for p, b in books.items() if len(b) >= PLACE_BOOKS and not re.search(r"\d|Vol|Press|University", p)}
    return learned | {city(p) for p in PLACES}
