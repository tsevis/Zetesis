"""The title and the authors of a paper, whose file is often named "zhang2020" or "An_efficient_image_mosaicing_met".

They stand at the top of the first page, among the names of the journal and the university. The line to begin
from is the one the file is named after; without one, the first that reads like a title. Words the paper uses
in small letters tell a title ("Design Results, More Divergence") from names ("Melissa Schwarz").
"""
import re
import unicodedata

from citations import fold, one_line

LINES = 45  # of the first page, where a title may be
MAX_LINES = 4  # a title runs over
MIN_CHARS, MAX_CHARS = 12, 220
MAX_AUTHORS = 160  # characters
TELLING = 3  # long words in a file's name: better than a line of the page that has none of them
NAMED_AFTER = 2  # words of the file's name that a line must have
NAME = 2  # letters of a name; a line with fewer than two of them is no author
SMALL_WORDS = frozenset(("a", "an", "and", "as", "at", "by", "de", "der", "des", "di", "en", "et", "for", "from", "in", "la", "of", "on", "or",
                         "the", "to", "und", "une", "via", "with", "και"))
IS_WORDS = 0.6  # of a line's long words must be words of the paper's own sentences
LONG = 4  # letters

# A name made for a file: joined words, a scan's number, "surname2020".
FILE_NAME = re.compile(r"[_+]|^\S+$|\.(?:pdf|compressed)$", re.IGNORECASE)
NOT_A_TITLE = re.compile(
    r"(?i)https?:|www\.|doi\b|\b10\.\d{4}|@|issn|©|copyright|\bvol(?:ume)?\b|\bno\.|\bpp\.|\bp\. ?\d|see discussions|citations|^reads$"
    r"|see profile|publications|proceedings|journal|forum$|^pii|conference|symposium|transactions|appeared in|published in|science index"
    r"|academy of|research article|^article\b|preprint|\(editors?\)|university|department|institute|laborator|faculty|school of"
    r"|jstor|terms and conditions|citation for published|inserted by the editor|index terms|materials and methods|science online|sci-hub|instructions for"
    r"|working paper|bureau|avenue|to cite this|^invited|^\d{1,3}\. |recibido|aceptado|\(\d{4}\)\.|\bresearch\b.*\b(?:uk|usa)\W*$"
    r"|received|accepted|available online|elsevier|springer|arxiv|^\W*(?:19|20)\d\d\W*$"
    r"|(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)\w{0,8}\.? (?:19|20)\d\d")
MAX_LINE = 400  # characters; a longer one is no title, and is not read to its end
END = re.compile(r"(?i)^\W*(?:abstract|a b s t r a c t|summary|introduction|key ?words|note:|\d+ authors?:)"
                 r"|^(?:article|conference paper|preprint|chapter|thesis|technical report)\b.*(?:·|in\b)")
# What a program wrote where a title belongs.
NO_TITLE = re.compile(r"(?i)^(?:untitled|sci-hub|pii\b|microsoft word|instructions for|title\b)|conference paper$|\.(?:qxp|qxd|indd|docx?|tex|dvi|ps)$")
_ADDRESS = re.compile(r"\{[^}\n]{1,200}\}\s?@?\S+|(?<!\S)[^\s@]{1,80}@\S+|https?:\S+|www\.\S+")
_FOOTNOTE = re.compile(r"(?<=[a-zα-ω]{3})\d$|\s\|\s\w+$")
_NAMED_BY = re.compile(r"^(?:\d+\w? )?(?:[A-Z][a-zA-Z]+ ){0,2}?(?:[A-Z][a-zA-Z]+)? ?(?:19|20)\d\d[a-z]? ")  # "Hartmann2008 Juxtapose Design as Exploration"
_RANK = re.compile(r"(?i)[,(]*\s*(?:(?:senior|student|life)\s+)?(?:member|fellow),?\s*ieee\)?|\bID\b|(?<=[^\W\d_]{2}) [a-d](?=,|$)")
_NOT_NAMES = re.compile(r"(?:[^\w\s.,;&'’\-]|[\d_½¼¾¹²³])+")
_PROSE = re.compile(r"[a-zα-ω]{2}[.:] [A-ZΑ-Ω]")
_INVISIBLE = re.compile(r"[\x00-\x08\x0e-\x1f\u200b-\u200f\u202a-\u202e\ufeff]")
_WORD = re.compile(r"[^\W\d_]+")
_RUNS_ON = re.compile(r"(?i)(?:[,:\-–—&]|\b(?:a|an|the|of|for|and|with|by|from|in|on|to|using|via|through|into|between|as|der|die|und|de|la|et|για|και|της|του))$")
_MARKS = re.compile(r"[\d*∗†‡§¶]+(?=[\s,]|$)|(?<=,)\s*,")
_CAMEL = re.compile(r"(?<=[a-zα-ω])(?=[A-ZΑ-Ω])|[\W_\d]+")


class Page:
    """The top of a paper's first page, and the words the paper uses in its sentences."""

    def __init__(self, page: str, text: str):
        page, text = _INVISIBLE.sub("", unicodedata.normalize("NFC", page)), unicodedata.normalize("NFC", text)
        self.lines = [re.sub(r"[*#_]{1,}", "", line[:MAX_LINE]).strip() for line in page.splitlines()[:LINES]]
        # Without its lines in capitals, where every word is like an acronym.
        self.spoken = {w for line in text.splitlines() if not line.isupper() for w in _WORD.findall(line[:MAX_LINE])}
        self.used = {w for w in _WORD.findall(_ADDRESS.sub(" ", text)) if w.islower()}

    def is_names(self, line: str) -> bool:
        """People, or places: hardly any of its words is one the paper uses in a sentence."""
        long = [w for w in _WORD.findall(line) if len(w) >= LONG]
        return not long or sum(w.lower() in self.used for w in long) < IS_WORDS * len(long)

    def ends_title(self, line: str, taken: list) -> bool:
        if not line or END.match(line) or NOT_A_TITLE.search(line):
            return True
        if _RUNS_ON.search(taken[-1]):
            return False
        is_over = taken[-1].endswith((".", "!", "?")) or re.search(r"[a-z]\. |\.$", line)
        return bool(is_over) or self.is_names(line) or _is_capitalised(taken[0]) != _is_capitalised(line)

    def title_at(self, first: int) -> tuple[str, int]:
        """(the title that begins at a line, the line after it)."""
        taken = [self.lines[first]]
        for line in self.lines[first + 1:first + MAX_LINES]:
            if self.ends_title(line, taken):
                break
            taken.append(line)
        title = one_line("\n".join(taken)).strip(" .,:;*∗†‡\"“”")
        return self.small(_FOOTNOTE.sub("", title)), first + len(taken)

    def small(self, title: str) -> str:
        """A title in capitals, set in small letters. What the paper writes only in capitals is an acronym."""
        if not title.isupper():
            return title

        def set_word(m: re.Match) -> str:
            word, low = m[0], m[0].lower()
            if low in SMALL_WORDS and m.start() and title[m.start() - 2] not in ":.–—":
                return low
            is_acronym = word in self.spoken and low not in self.used and word.capitalize() not in self.spoken
            return word if is_acronym else word.capitalize()
        return _WORD.sub(set_word, title)

    def authors_at(self, first: int) -> str:
        """The names under the title, when they are there."""
        for line in self.lines[first:first + 3]:
            if not line:
                continue
            is_wrong = END.match(line) or NOT_A_TITLE.search(line) or not self.is_names(line) or len(line) > MAX_AUTHORS
            return "" if is_wrong else _people(line)
        return ""


def _people(line: str) -> str:
    """The names of a line without their footnotes; nothing when they cannot be names."""
    line = _RANK.sub("", line)
    if re.search(r"\d{2}", _MARKS.sub("", line)):
        return ""
    names = re.sub(r"\s+,", ",", _NOT_NAMES.sub(" ", re.sub(r"\s[·•|]\s", ", ", _MARKS.sub("", line))))
    names = re.sub(r"\s+", " ", re.sub(r"(?:,\s*){2,}", ", ", names)).strip(" ,;")
    if sum(len(w) >= NAME for w in _WORD.findall(names)) < 2:
        return ""
    return re.sub(r"[^\W\d_]{2,}", lambda m: m[0] if not m[0].isupper() else "and" if m[0] == "AND" else m[0].capitalize(), names)


def _is_capitalised(line: str) -> bool:
    long = [w for w in _WORD.findall(line) if len(w) >= LONG]
    return sum(w[0].isupper() for w in long) > len(long) / 2


def _long_words(name: str) -> list:
    return [fold(w) for w in _CAMEL.split(name) if len(w) >= LONG]


def _named_after(name: str, page: Page) -> int | None:
    """The line with most of the words of the file's name; the first of them when they are equal."""
    wanted = _long_words(name)
    best, most = None, NAMED_AFTER - 1
    used = {fold(w) for w in page.used}
    for n, line in enumerate(page.lines):
        if not line or NOT_A_TITLE.search(line) or END.match(line) or len(line) > MAX_CHARS or line[0].islower():
            continue
        have = {fold(w) for w in _WORD.findall(page.title_at(n)[0])}
        # The name may have been cut in the middle of its last word.
        shared = [w for w in wanted if w in have or (w == wanted[-1] and any(h.startswith(w) for h in have))]
        # A file named after its authors has the words of their line, which the paper uses in no sentence.
        if len(shared) > most and any(w in used for w in shared):
            best, most = n, len(shared)
    return best


def _reads_like_one(page: Page) -> int | None:
    for n, line in enumerate(page.lines):
        if END.match(line):
            return None
        letters = sum(c.isalpha() for c in line)
        if len(line) >= MIN_CHARS and not line[0].islower() and letters >= 0.7 * len(line) and len(line.split()) > 1 \
                and not NOT_A_TITLE.search(line) and not page.is_names(line):
            return _over_prose(page, n)
    return None


def _over_prose(page: Page, first: int) -> int:
    """The line itself, or the one over it when it begins the paper's first paragraph."""
    text = " ".join(page.lines[first:first + MAX_LINES])
    if not _PROSE.search(text) or _is_capitalised(page.lines[first]):
        return first
    over = next((n for n in range(first - 1, -1, -1) if page.lines[n]), None)
    is_title = over is not None and len(page.lines[over]) >= MIN_CHARS and not NOT_A_TITLE.search(page.lines[over])
    return over if is_title else first


def head_of(name: str, first_page: str, text: str, is_file: bool = True) -> tuple[str, str]:
    """(title, authors): the title as the library has it when it is one, or as the first page gives it.

    `name` is a file's, or a title that somebody gave."""
    page, name = Page(first_page, text), _INVISIBLE.sub("", name)
    is_title = not (is_file and FILE_NAME.search(name)) and not NO_TITLE.search(name)
    at = _named_after(name, page)
    if at is None and not is_title and sum(w in page.used for w in _long_words(name)) < TELLING:
        at = _reads_like_one(page)
    title, after = page.title_at(at) if at is not None else ("", 0)
    authors = page.authors_at(after) if title else ""
    if is_title:
        return page.small(name), authors
    tidy = re.sub(r"[_+]+", " ", re.sub(r"(?i)\.(?:pdf|compressed)$", "", name)).strip()
    return (title if MIN_CHARS <= len(title) <= MAX_CHARS else _NAMED_BY.sub("", tidy)), authors
