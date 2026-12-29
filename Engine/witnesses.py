"""What speaks for each topic when a book is filed, and what they say together.

The text: the topics of the books nearest to it in meaning. The name: how near the topic's own name is. The librarians:
the topics of the books they gave the same or a near number (Dewey, Library of Congress), where Open Library was asked
(catalogue.py). Each gives every topic a share, and the shares are multiplied, each to the power of its weight. A
witness that knows nothing of a book is left out. How this was measured: documents/topics.md.

A guess does not vouch for the next guess. The topic of a book counts as known when a person chose it, or put the book
in a folder of that name. Only where a topic has too few such books do its guesses speak for it, at half the weight:
otherwise one book on type filed under interfaces brings the next, until the shelf is full of them.
"""
import math
import re
from array import array
from collections import Counter
from dataclasses import dataclass
from heapq import nlargest
from operator import mul

from config import LEGACY_UNSORTED, UNSORTED
from textfold import fold

# The number of the rule a guess was made by: when the rule gets better, older guesses are judged again.
RULE = 1
NEIGHBOURS = 15
CLOSENESS_POWER = 12
GUESS_WEIGHT = 0.5
# So many books placed by a person say what a topic is (BookCarts.fewestSeeds in the app).
FEWEST_PLACED = 3
TEXT_WEIGHT, NAME_WEIGHT, NUMBER_WEIGHT = 1.7, 0.55, 0.5
# How much more each further sign of a class that two books share says: 746.14 is weaving, 74 all of the decorative arts.
DIGIT_POWER = 3
MOST_DECIMALS = 4
NAME_SHARPNESS = 25
# No witness alone can rule a topic out.
DOUBT = 0.02
# "03ALGORITHMS" and "2. Type" are numbered for their order; "3D Printing" and "1984" are not.
_ORDER = re.compile(r"^[\s_]*(?:0\d+|\d+[._)-])[\s_.-]*(?=\D)")
_DEWEY = re.compile(r"(\d{3})(?:\.(\d+))?")
_CONGRESS = re.compile(r"([A-Z]{1,3})-*(\d{1,5})")
_NAME_PARTS = re.compile(r"[,&/·+;]|\s(?:and|und|et|και|y|e|en)\s")


def _product(one: array, other: array) -> int:
    return sum(map(mul, one, other))


# Python 3.12 has it built in, and faster. The app also runs with an older one (EngineInstall.swift).
product = getattr(math, "sumprod", _product)


def likeness(one: tuple, other: tuple) -> float:
    """Cosine of two stored vectors, each (scale, components)."""
    return one[0] * other[0] * product(one[1], other[1])


def is_sorted(entry: dict) -> bool:
    return entry.get("topic", UNSORTED) not in (UNSORTED, LEGACY_UNSORTED)


def _plain(name: str) -> str:
    return fold(name).casefold().strip()


def in_own_folder(key: str, topic: str) -> bool:
    """The book is in a folder with the topic's name: whoever put it there chose the topic."""
    return _plain(topic) in map(_plain, key.split("/")[:-1])


def is_placed(key: str, entry: dict) -> bool:
    return is_sorted(entry) and (not entry.get("auto") or in_own_folder(key, entry["topic"]))


def speakers(topics: dict, present: dict) -> dict:
    """{key: weight} of the books of `present` that say what their topics are about."""
    known = {key: is_placed(key, topics[key]) for key in present if is_sorted(topics.get(key, {}))}
    placed = Counter(topics[key]["topic"] for key, by_person in known.items() if by_person)
    return {key: 1 if by_person else GUESS_WEIGHT for key, by_person in known.items()
            if by_person or placed[topics[key]["topic"]] < FEWEST_PLACED}


@dataclass(frozen=True)
class Known:
    """What the witnesses speak from."""
    topics: dict
    vectors: dict
    names: dict
    numbers: dict
    speaking: dict
    shelved: dict  # {class: the books that speak and have it}


def knowing(topics: dict, vectors: dict, names: dict | None = None, numbers: dict | None = None) -> Known:
    speaking, numbers = speakers(topics, vectors), numbers or {}
    pairs = sorted((shelf, key) for key in speaking for shelf in numbers.get(key, ()))
    shelved: dict = {}
    for shelf, key in pairs:
        shelved.setdefault(shelf, []).append(key)
    return Known(topics, vectors, names or {}, numbers, speaking, shelved)


def hear(key: str, known: Known) -> tuple[dict, float]:
    """How sure the witnesses are together of each topic for a book, and how near the nearest book is."""
    shares, closeness = by_text(key, known.vectors, known.topics, known.speaking)
    return together([(TEXT_WEIGHT, shares), (NAME_WEIGHT, by_name(known.vectors[key], known.names)),
                     (NUMBER_WEIGHT, by_numbers(key, known))]), closeness


def classes(dewey: list, congress: list) -> frozenset:
    """Every class that a book's numbers put it in, the wide and the narrow: 746.14 is in 74, 746, 746.1 and 746.14."""
    found = set()
    for number in filter(None, map(_DEWEY.match, dewey)):
        whole, decimals = number[1], (number[2] or "")[:MOST_DECIMALS]
        found |= {whole[:2], whole, *(f"{whole}.{decimals[:n]}" for n in range(1, len(decimals) + 1))}
    for number in filter(None, map(_CONGRESS.match, congress)):
        letters, digits = number[1], int(number[2])
        found |= {letters, f"{letters}{digits // 10}x", f"{letters}{digits}"}
    return frozenset(found)


def by_numbers(key: str, known: Known) -> dict:
    """The share of each topic among the books with the same classes; a narrow class, or one of few books, says more."""
    votes = Counter()
    for shelf in sorted(known.numbers.get(key, ())):
        beside = [other for other in known.shelved.get(shelf, ()) if other != key]
        for other in beside:
            votes[known.topics[other]["topic"]] += DIGIT_POWER ** len(shelf) / len(beside) * known.speaking[other]
    total = votes.total()
    return {topic: share / total for topic, share in votes.items()} if total else {}


def by_text(key: str, vectors: dict, topics: dict, speaking: dict) -> tuple[dict, float]:
    """The share of each topic among the nearest books, and how near the nearest is."""
    near = nlargest(NEIGHBOURS, ((likeness(vectors[key], vectors[other]), other) for other in speaking if other != key))
    votes = Counter()
    for similarity, other in near:
        votes[topics[other]["topic"]] += max(similarity, 0) ** CLOSENESS_POWER * speaking[other]
    total = votes.total()
    return ({topic: share / total for topic, share in votes.items()} if total else {}), near[0][0] if near else 0.0


def by_name(vector: tuple, names: dict) -> dict:
    """The share of each topic by how near its name is, or the nearest part of it."""
    near = {topic: max(likeness(vector, part) for part in parts) for topic, parts in names.items() if parts}
    if not near:
        return {}
    best = max(near.values())
    weights = {topic: math.exp((score - best) * NAME_SHARPNESS) for topic, score in near.items()}
    total = sum(weights.values())
    return {topic: weight / total for topic, weight in weights.items()}


def together(heard: list) -> dict:
    """How sure the witnesses, each (weight, shares), are together of each topic; the sum is 1."""
    heard = [(weight, shares) for weight, shares in heard if shares]
    topics = sorted({topic for _, shares in heard for topic in shares})
    scores = {t: math.prod((shares.get(t, 0) + DOUBT) ** weight for weight, shares in heard) for t in topics}
    total = sum(scores.values())
    return {topic: score / total for topic, score in scores.items()}


def parts_of_name(topic: str) -> list:
    """Each of the things a topic's name says, and all of it: "Type, Letters & Calligraphy" is of three."""
    name = _ORDER.sub("", topic.lower()).strip(" _-.,")
    parts = [part.strip() for part in _NAME_PARTS.split(name) if part.strip()]
    return list(dict.fromkeys([*parts, name] if name else []))
