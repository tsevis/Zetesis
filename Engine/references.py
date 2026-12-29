"""The works a paper lists at its end: where the list begins, its entries, and the title of each.

An entry's title is only a guess, since every journal sets its list in its own way. papers.py believes one
when several papers agree on it, and counts it by looking for its letters in the lists themselves.
"""
import re
import unicodedata
from dataclasses import dataclass

from citations import YEAR, one_line

HEADING = re.compile(r"(?im)^[^\w\n]*(?:[\dIVX]+\.?\s+)?(?:references(?: and notes)?|bibliography|literature cited|works cited"
                     r"|βιβλιογραφία|bibliographie|literatur|literaturverzeichnis|bibliografia|bibliografía)[^\w\n]*$")
TAIL = 0.35  # of a text whose list has no heading: where it may be
MAX_ENTRIES = 400
MAX_PAGE = 15000  # characters: a heading that comes again within them, over a list, is at the top of the next page
MIN_ENTRY, MAX_ENTRY = 30, 700  # characters
MIN_LETTERS = 18  # of a title squeezed to its letters; a shorter one is found inside others
MIN_WORDS, MAX_WORDS = 3, 30

_NUMBERED = re.compile(r"(?m)^[^\S\n]*(?:-[^\S\n]+)?(?:\[[^\S\n]*[\w+\-]{1,12}[^\S\n]*\]|\d{1,3}\.)\s{1,9}(?=\S)")
_NAMED = re.compile(rf"(?m)^(?=[^\W\d_][^\n]{{4,200}}?(?:\n[^\n]{{0,120}})?\(?{YEAR}[a-z]?\)?[.,:])")
_QUOTED = re.compile(r"[“\"„«]([^“”\"«»]{12,260}?)[,.?!]?[”\"»]")
_AFTER_YEAR = re.compile(rf"\(?{YEAR}[a-z]?\)?[.:,]\s+(.{{12,260}}?)[.?!](?:\s|$)")
# After a word, after "Haeberli P.:" and after "(1990)"; not after a colon, which begins a subtitle.
_SENTENCE = re.compile(r"(?<=[^\W\d_]{2}[.?!])\s+|(?<=[^\W\d_]\.:)\s+|(?<=\))[.:]\s+")
# "Hausner, A. " or "Saito, T., and Takahashi, T. " straight before the title, where the last initial ends no sentence.
_NAMES_FIRST = re.compile(r"^(?:[^\W\d_][\w'’\-]{1,24}, (?:[^\W\d_]\.[ \-]?){1,4}(?:, and |, |and |& )?){1,12}(?=[^\W\d_]{2,} )")
_INITIAL = re.compile(r"(?<![\w])[^\W\d_]\.")
_VENUE = re.compile(r"(?i)^(?:in\b|proc|journal|trans|ieee|acm|vol|pp|pages|university|press|springer|http|doi|arxiv"
                    r"|computer graphics|lecture notes|international|available|retrieved|technical report|phd|master"
                    r"|association for|curran|elsevier|routledge|advances in|\w+ (?:conference|symposium|workshop) on)")
_PUBLISHER = re.compile(r"(?i)\b(?:press|publish\w*|verlag|machinery|inc|co)\b\.?(?:[,)]|\s*$)|, new york$|\bpp\b")
_ISSUE = re.compile(r"\d, \d|\(\d{4}\)|https?:")
_YEAR = re.compile(r"(?<![\d.])(?:1[89]\d\d|20[0-2]\d)(?![\d.]*\d)")
_SMALL_CAPITALS = re.compile(r"\b([^\W\d_a-z]) ([^\W\d_a-z]{2,})\b")


@dataclass(frozen=True)
class Reference:
    title: str
    author: str
    year: str


def squeeze(text: str) -> str:
    """Only the letters and digits, without accents or case: a title broken over lines is still whole."""
    plain = unicodedata.normalize("NFKD", text.lower())
    return "".join(c for c in plain if c.isalnum())


def listed(text: str) -> str:
    """The part of a paper's text that holds its list of works."""
    found = list(HEADING.finditer(text))
    if not found:
        return text[int(len(text) * (1 - TAIL)):]
    first = len(found) - 1
    while first and _is_list(text[found[first - 1].end():found[first].start()]):
        first -= 1
    return HEADING.sub("", text[found[first].end():])


def _is_list(text: str) -> bool:
    """Whether what stands between two headings is one page of works, most of them with their years."""
    if len(text) > MAX_PAGE:
        return False
    works = entries(text)
    return len(works) >= MIN_WORDS and 2 * sum(bool(_YEAR.search(w)) for w in works) > len(works)


def entries(text: str) -> list:
    """The list cut into its works, numbered or by name."""
    numbered = [m.start() for m in _NUMBERED.finditer(text)]
    starts = numbered if len(numbered) >= MIN_WORDS else [m.start() for m in _NAMED.finditer(text)]
    cut = [one_line(text[a:b]).strip() for a, b in zip(starts, [*starts[1:], len(text)])]
    return [e for e in cut[:MAX_ENTRIES] if MIN_ENTRY <= len(e) <= MAX_ENTRY]


def _is_title(text: str) -> bool:
    words = text.split()
    return (MIN_WORDS <= len(words) <= MAX_WORDS and not _VENUE.match(text) and not _INITIAL.search(text)
            and not _PUBLISHER.search(text) and not text[0].islower() and not _ISSUE.search(text)
            and len(squeeze(text)) >= MIN_LETTERS and sum(w.isalpha() and len(w) > 2 for w in words) >= 2)


def _title(entry: str) -> tuple[str, int] | None:
    """(the title, where it begins): between quotation marks, after the year, or the first sentence like one."""
    for sign in (_QUOTED, _AFTER_YEAR):
        m = sign.search(entry)
        if m and _is_title(m[1].strip()):
            return m[1].strip(), m.start(1)
    names = _NAMES_FIRST.match(entry)
    at = names.end() if names else 0
    for sentence in _SENTENCE.split(entry[at:]):
        at = entry.find(sentence, at)
        # Names come first, apart by commas; a title seldom has more commas than a list of three.
        if at > 0 and _is_title(sentence) and sentence.count(",") <= 3:
            return sentence.strip(" .,"), at
    return None


def read(entry: str) -> Reference | None:
    """The work an entry is about."""
    entry = _NUMBERED.sub("", entry, count=1)
    found = _title(entry)
    if not found:
        return None
    title, at = found
    author = _SMALL_CAPITALS.sub(r"\1\2", _YEAR.sub("", entry[:at]).replace("()", "")).strip(" .,:;()“\"„«[]")
    years = _YEAR.findall(entry[:at]) or _YEAR.findall(entry[at + len(title):])
    # "Fiorentini Roncuzzi I.: Mosaic. Materials, Techniques and History": the title began before the full stop.
    names, colon, start = author.partition(".: ")
    title = f"{start}. {title}" if colon else title
    return Reference(title, "" if "http" in names else names, years[-1] if years else "")
