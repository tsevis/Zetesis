"""What else a paper's own pages tell: when it is from, what it is about, and whose it is.

The most common year on a first page is often the wrong one (a postcode, a work it speaks of), so the works a
paper cites set the earliest year it can have.
"""
import re
import time
from collections import Counter

import references
from citations import one_line
from references import squeeze

CITED_TWICE = 2  # the newest year of a list counts when that many of its works have it or a later one: scans misread
HEAD = 2500  # letters of the first page, squeezed, that hold its authors
TOP = 500  # and its title
MIN_ABSTRACT, MAX_ABSTRACT = 40, 900  # characters
MIN_SURNAME = 3  # letters

_YEAR = re.compile(r"(?<!\d)(?:19[5-9]\d|20[0-4]\d)(?!\d)")
_PAGES = re.compile(r"\d{3,4}\s?[-–—]\s?\d{3,4}")
_IN_NAME = re.compile(r"(?<=[^\W\d])(?:19[5-9]\d|20[0-4]\d)(?!\d)")
_ABSTRACT = re.compile(r"(?im)^[^\w\n]{0,9}(?:abstract|a b s t r a c t|summary|περίληψη|résumé|zusammenfassung|resumen)\b[^\w\n]{0,9}\s{0,9}")
_AFTER = re.compile(r"(?im)^[^\w\n]{0,9}(?:(?:\d|I)\.?[^\S\n]{1,9})?(?:introduction|keywords?|key words|index terms|categories and subject|ccs concepts|general terms"
                    r"|additional key|acm reference|εισαγωγή|λέξεις[- ]κλειδιά)\b|^#")
_INITIAL = re.compile(r"(?:[^\W\d_]\.[ \-]?)+")
_SURNAME_FIRST = re.compile(r"((?:(?i:van|von|der|den|ter|de|di|da|del|della|la|le|el|al) ){0,3}[^\W\d_][\w'’\-]+),? ((?:[^\W\d_]\.[ \-]?)+)(?=,|;| and | & |$)")


def newest_cited(lists: str) -> int:
    """The year before which a paper with this list cannot have been written; 0 when the list tells none."""
    this_year = time.localtime().tm_year
    newest = [max(years) for entry in references.entries(lists)
              if (years := [int(y) for y in _YEAR.findall(_PAGES.sub(" ", entry)) if int(y) <= this_year])]
    return sorted(newest, reverse=True)[CITED_TWICE - 1] if len(newest) >= CITED_TWICE else 0


def year_named(file: str, arxiv: str) -> str:
    """The year in the paper's number, or in its file's name: "Hausner2001_Mosaics"."""
    if re.match(r"\d{4}\.", arxiv):
        return f"20{arxiv[:2]}"
    named = _IN_NAME.search(file)
    return named[0] if named else ""


def year_printed(head: str, lists: str) -> str:
    """The year its first page repeats."""
    earliest = newest_cited(lists)
    years = [y for y in _YEAR.findall(head) if earliest <= int(y) <= time.localtime().tm_year]
    return Counter(years).most_common(1)[0][0] if years else ""


def top_of(page: str) -> str:
    """The letters among which its title is. An abstract may name other works."""
    ends = [m.start() for sign in (_ABSTRACT, _AFTER) if (m := sign.search(page)) and m.start()]
    return squeeze(page[:min(ends, default=len(page))])[:TOP]


def abstract_of(page: str) -> str:
    """The paper's own words on what it is about."""
    begins = _ABSTRACT.search(page)
    if not begins:
        return ""
    text = page[begins.end():begins.end() + 2 * MAX_ABSTRACT]
    ends = _AFTER.search(text)
    # What stands first may be the end of another column: the abstract is where a sentence begins.
    parts = re.split(r"\n\s*\n", re.sub(r"[*_`]+", "", text[:ends.start()] if ends else text).strip())
    start = next((n for n, part in enumerate(parts) if part and not part.lstrip()[:1].islower()), len(parts))
    whole = one_line("\n".join(parts[start:])).strip()
    if len(whole) > MAX_ABSTRACT:
        whole = _whole_sentences(whole[:MAX_ABSTRACT])
    return whole if len(whole) >= MIN_ABSTRACT else ""


def _whole_sentences(text: str) -> str:
    end = max(text.rfind(mark) for mark in (". ", "? ", "! "))
    return text[:end + 1] if end > MIN_ABSTRACT else text.rsplit(" ", 1)[0] + "…"


def is_named_on(author: str, page: str) -> bool:
    """An author of the paper stands on its first page; whoever saved the file does not."""
    first = re.split(r"[;&]| and ", author)[0]
    surname = squeeze(first.split(",")[0].split(" ")[-1])
    # "Li" is inside many words: a short surname is looked for with the name before it.
    known = surname if len(surname) >= MIN_SURNAME else squeeze(first)
    return len(known) >= MIN_SURNAME and known in squeeze(page)[:HEAD]


def fuller(own: str, listed: str) -> str:
    """The authors as the paper has them, or as others list them when it has only the first of them."""
    if not own:
        return listed
    is_one = not re.search(r"[,;&]| and ", own)
    return listed if is_one and re.search(r"[,;&]| and ", listed) and squeeze(own.split(" ")[-1]) in squeeze(listed) else own


def names_in_order(author: str) -> str:
    """"KIM J., PELLACINI F" as it stands in a list of works, and "Kim, J.", as "J. Kim, F. Pellacini"."""
    author = re.sub(r"\b([^\W\d_a-z]) ([^\W\d_a-z])(?=,)", r"\1\2", re.sub(r"\s+,", ",", author))
    text = re.sub(r"([^\W\d_])$", r"\1.", author) if re.search(r"\b[^\W\d_]$", author) else author
    found = _SURNAME_FIRST.findall(text)
    # What is left over would be somebody lost, or half a surname.
    if not found or _INITIAL.match(text) or squeeze(re.sub(r"(?i)\b(?:and|et al)\b", "", _SURNAME_FIRST.sub("", text))):
        return author
    return ", ".join(f"{initials.strip()} {name.title() if name.isupper() else name}" for name, initials in found)
