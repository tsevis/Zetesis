"""Give newly added books a topic, from the way the library is already organised.

For each book in the inventory that has no entry in topics.json, in this order:
1. the topic most of the other books in its folder have;
2. the folder's name, when the folder holds several books (a category, not one book's own folder);
3. the topic of the books it resembles. With llama-server and bge-m3 (book_vectors.py), its nearest books and the
   topics' names speak (witnesses.py), and it is filed only when they are sure: otherwise it stays unsorted and the
   app offers the likeliest topics. Without them, the most distinctive words of its title and first pages (tf-idf
   against the current index) become an OR query, and the best matches vote, weighted by rank;
4. without the model, the first subject in its metadata (Calibre's tags, an EPUB's subjects), so a library
   that is already sorted is not given new topics by whoever catalogued the files.
Otherwise it stays unsorted. Results are stored with "auto": true so they can be told apart from
hand-checked ones. Those are never overwritten; a guess is judged once more when the rule gets better,
or when the librarians' number of the book comes (reconsider). A Calibre library's folders are authors, so
steps 1 and 2 are skipped there.
"""
import fcntl
import json
import logging
import math
import re
import sqlite3
import sys
from collections import Counter

import book_vectors
import catalogue
import places
import safewrite
import witnesses
from config import (
    APP_SUPPORT,
    INVENTORY,
    LEGACY_UNSORTED,
    METADATA,
    ROOT,
    TOPICS,
    TOPICS_LOCK,
    UNSORTED,
    current_db,
    read_only,
)
from embed import ServerError
from extract import cache_path
from ranking import books_by_size, ranked_books
from textfold import fold
from witnesses import RULE, is_sorted

SAMPLE_PAGES = 40
QUERY_WORDS = 14
NEIGHBOURS = 15  # pages' books, in the vote by words
TITLE_WEIGHT = 3
MIN_WORD = 4
MIN_FOLDER_BOOKS = 3
# The witnesses together must be so sure of a topic, and the nearest book so close, or the book is about something the
# library has no topic for. How these were chosen: documents/topics.md.
SURE_ENOUGH = 0.7
CLOSE_ENOUGH = 0.65
# A guess that they are no surer of than this does not stay where it is.
LOST = 0.1
# Each is compared with every sorted book; in a larger batch the rest wait for the app's suggestions.
MAX_COMPARED = 500
log = logging.getLogger("library-update")
WORD = re.compile(rf"[^\W\d_]{{{MIN_WORD},}}")


def index_form(text: str) -> str:
    """Words as the index stores them: folded, lower case, final sigma as σ (fts5vocab terms)."""
    return fold(text).lower().replace("ς", "σ")


def book_words(book: dict) -> Counter:
    words = Counter()
    for w in WORD.findall(index_form(book["title"])):
        words[w] += TITLE_WEIGHT
    cache = cache_path(book)
    if cache.exists():
        with cache.open(encoding="utf-8") as f:
            for i, line in enumerate(f):
                if i >= SAMPLE_PAGES:
                    break
                words.update(WORD.findall(index_form(json.loads(line)["text"])))
    return words


def pages_with(con: sqlite3.Connection, words: list, known: dict) -> dict:
    """{word: the number of pages it is on}, 0 for one the index does not have.

    The index reads every page number of a word to count them, and most books share their common words:
    `known` keeps the counts from one book to the next, and gains those of `words`."""
    new = [w for w in words if w not in known]
    if new:
        counted = con.execute(f"SELECT term, doc FROM temp.vocab WHERE term IN ({','.join('?' * len(new))})", new)
        known.update({**dict.fromkeys(new, 0), **dict(counted.fetchall())})
    return {w: known[w] for w in words}


def distinctive(con: sqlite3.Connection, words: Counter, total_pages: int, known: dict) -> list:
    """Top words by tf-idf; words unknown to the index or present on most pages are dropped."""
    candidates = [w for w, _ in words.most_common(300)]
    df = pages_with(con, candidates, known)
    scored = [(words[w] * math.log(total_pages / df[w]), w) for w in candidates
              if 0 < df[w] < total_pages * 0.2]
    return [w for _, w in sorted(scored, reverse=True)[:QUERY_WORDS]]


def vote(con: sqlite3.Connection, terms: list, exclude: int | None = None, sizes: tuple | None = None) -> dict:
    query = " OR ".join(f'"{t}"' for t in terms)
    ranked = [r for r in ranked_books(con, query, sizes) if r[0] != exclude][:NEIGHBOURS]
    ids = [r[0] for r in ranked]
    info = {r[0]: (r[1], r[2]) for r in con.execute(
        f"SELECT id, topic, tags FROM books WHERE id IN ({','.join('?' * len(ids))})", ids)}
    topics, tags = Counter(), Counter()
    for rank, bid in enumerate(ids):
        topic, tag_str = info[bid]
        if topic in (UNSORTED, LEGACY_UNSORTED):
            continue
        topics[topic] += 1 / (rank + 1)
        tags.update(t.strip() for t in tag_str.split(",") if t.strip())
    if not topics:
        return unsorted()
    return {"topic": topics.most_common(1)[0][0], "tags": [t for t, _ in tags.most_common(3)], "auto": True}


def unsorted() -> dict:
    return {"topic": UNSORTED, "tags": [], "auto": True}


def top_folder(key: str) -> str | None:
    """The first folder a book is in; in a folder added to the library, the first one inside that."""
    parts = key.split("/")
    if parts[0] in places.FOLDERS and len(parts) > 2:
        return parts[1]
    return parts[0] if len(parts) > 1 else None


def folder_topics(keys: list) -> dict:
    """{key: folder name} for books inside a top-level folder that holds MIN_FOLDER_BOOKS or more."""
    sizes = Counter(f for f in map(top_folder, keys) if f)
    return {k: top_folder(k) for k in keys if top_folder(k) and sizes[top_folder(k)] >= MIN_FOLDER_BOOKS}


def sibling_topics(inventory: list, topics: dict) -> dict:
    """{folder: the topic most of its books already have}."""
    votes: dict = {}
    for book in inventory:
        folder, topic = top_folder(book["key"]), topics.get(book["key"], {}).get("topic", UNSORTED)
        if folder and topic not in (UNSORTED, LEGACY_UNSORTED):
            votes.setdefault(folder, Counter())[topic] += 1
    return {f: c.most_common(1)[0][0] for f, c in votes.items()}


def from_folders(inventory: list, topics: dict) -> dict:
    """Topics for new books from their folders (steps 1 and 2 above)."""
    new = [b for b in inventory if b["key"] not in topics]
    calibre = (ROOT / "metadata.db").exists()
    siblings = {} if calibre else sibling_topics(inventory, topics)
    named = {} if calibre else folder_topics([b["key"] for b in inventory])
    result = {}
    for book in new:
        topic = siblings.get(top_folder(book["key"])) or named.get(book["key"])
        if topic:
            result[book["key"]] = {"topic": topic, "tags": [], "auto": True}
    return result


def sureness(key: str, known: witnesses.Known) -> dict:
    """How sure the witnesses (witnesses.py) are of each topic; {} when no book of the library is near enough."""
    sure, closeness = witnesses.hear(key, known)
    return sure if closeness >= CLOSE_ENOUGH else {}


def surest(key: str, known: witnesses.Known) -> str:
    """The topic that the witnesses are sure of, or UNSORTED."""
    sure = sureness(key, known)
    best = max(sure, key=sure.__getitem__, default=UNSORTED)
    return best if sure.get(best, 0) >= SURE_ENOUGH else UNSORTED


def resembling(key: str, vectors: dict, topics: dict, names: dict | None = None, numbers: dict | None = None) -> str:
    return surest(key, witnesses.knowing(topics, vectors, names, numbers))


def is_alone(key: str, known: witnesses.Known) -> bool:
    """No other book speaks for the topic of this one, so the witnesses' silence about it says nothing."""
    entry = known.topics[key]
    return is_sorted(entry) and not any(known.topics[other]["topic"] == entry["topic"] for other in known.speaking if other != key)


def better_topic(entry: dict, sure: dict) -> str:
    """Where a guess belongs: where the witnesses are sure of, or the likeliest when nothing speaks for where it is."""
    before = entry.get("topic", UNSORTED)
    if not sure:
        return before
    best = max(sure, key=sure.__getitem__)
    is_lost = is_sorted(entry) and sure.get(before, 0) <= LOST
    return best if sure[best] >= SURE_ENOUGH or is_lost else before


def named_topics(topics: dict) -> list:
    return sorted({entry["topic"] for entry in topics.values() if is_sorted(entry)})


def is_judged(key: str, entry: dict, numbers: dict) -> bool:
    """By this rule, and with the number of the book if it has one."""
    return entry.get("rule") == RULE and (entry.get("numbered", False) or key not in numbers)


def judged_entry(entry: dict, better: str, numbered: bool) -> dict:
    """The guess, judged. The topic it had before it was first moved stays under "was", until it is back there."""
    first = entry.get("was", entry.get("topic", UNSORTED))
    kept = {field: value for field, value in entry.items() if field not in ("was", "numbered")}
    return {**kept, "topic": better, "rule": RULE, **({"numbered": True} if numbered else {}),
            **({"was": first} if first != better else {})}


def reconsidered(topics: dict, vectors: dict, names: dict, numbers: dict | None = None) -> dict:
    """The guesses that no rule as good as this one has judged, judged by it: {key: entry}.

    One is judged once more when the librarians' number of the book comes. What a person chose, or put in a folder of
    the topic's name, is not touched."""
    known, judged = witnesses.knowing(topics, vectors, names, numbers), {}
    for key, entry in topics.items():
        if key not in vectors or not entry.get("auto") or is_judged(key, entry, known.numbers) or witnesses.is_placed(key, entry):
            continue
        if len(judged) >= MAX_COMPARED:
            break  # the rest at the next update
        better = entry.get("topic", UNSORTED) if is_alone(key, known) else better_topic(entry, sureness(key, known))
        judged[key] = judged_entry(entry, better, key in known.numbers)
    return judged


def reconsider() -> int:
    """Judges the older guesses again; how many went to another topic."""
    if not book_vectors.available() or not TOPICS.exists():
        return 0
    topics, vectors = json.loads(TOPICS.read_text()), book_vectors.load()
    judged = reconsidered(topics, vectors, book_vectors.names(named_topics(topics)), catalogue.numbers_in_use())
    if not judged:
        return 0
    with open(TOPICS_LOCK, "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        # Re-read: a topic may have been set by hand meanwhile, and that one stays.
        current = json.loads(TOPICS.read_text())
        fresh = {key: entry for key, entry in judged.items() if current.get(key) == topics[key]}
        safewrite.write_text(TOPICS, json.dumps({**current, **fresh}, ensure_ascii=False, indent=1))
    moved = {key: entry for key, entry in fresh.items() if entry["topic"] != topics[key].get("topic", UNSORTED)}
    for key, entry in moved.items():
        print(f"moved: {key}: {topics[key].get('topic') or 'unsorted'} → {entry['topic']}", file=sys.stderr)
    return len(moved)


def from_vectors(new: list, topics: dict, unsorted_name: str) -> dict:
    """Topics for the new books that could be described; {} when the sorted books have no vectors yet."""
    wanted = {b["key"] for b in new[:MAX_COMPARED]}
    try:
        if not any(is_sorted(topics.get(key, {})) for key in book_vectors.load()):
            return {}
        book_vectors.refresh([b for b in book_vectors.books_of_library() if b["key"] in wanted])
        vectors, names = book_vectors.load(), book_vectors.names(named_topics(topics))
    except (ServerError, OSError, sqlite3.Error) as error:
        log.warning("sorting by meaning failed, sorting by words: %s", error)
        return {}
    # Its number is asked for after it is in the index; then it is judged once more (reconsider).
    known = witnesses.knowing(topics, vectors, names)
    found = {key: surest(key, known) for key in wanted if key in vectors}
    left = {b["key"]: UNSORTED for b in new[MAX_COMPARED:]}
    # Those that wait are judged once their turn comes (reconsider).
    return {**{key: {"topic": topic or unsorted_name, "tags": [], "auto": True, "rule": RULE} for key, topic in found.items()},
            **{key: {"topic": unsorted_name, "tags": [], "auto": True} for key in left}}


def from_subjects(book: dict, found: dict, unsorted_name: str) -> dict:
    subjects = (found.get(book["key"]) or {}).get("subjects") or []
    if not subjects:
        return {"topic": unsorted_name, "tags": [], "auto": True}
    return {"topic": subjects[0], "tags": subjects[1:4], "auto": True}


def classify(inventory: list, topics: dict, found: dict) -> dict:
    result = from_folders(inventory, topics)
    new = [b for b in inventory if b["key"] not in topics and b["key"] not in result]
    # A library sorted by an earlier version keeps its word for unsorted books.
    unsorted_name = LEGACY_UNSORTED if any(t.get("topic") == LEGACY_UNSORTED for t in topics.values()) else UNSORTED
    if new and book_vectors.available():
        result.update(from_vectors(new, {**topics, **result}, unsorted_name))
        new = [b for b in new if b["key"] not in result]
    db = current_db()
    if not new or db is None or not db.exists():
        return {**result, **{b["key"]: from_subjects(b, found, unsorted_name) for b in new}}
    con = sqlite3.connect(read_only(db), uri=True)
    con.execute("CREATE VIRTUAL TABLE temp.vocab USING fts5vocab(main, pages_fts, row)")
    total = con.execute("SELECT count(*) FROM pages").fetchone()[0] or 1
    # Read once: thousands of new books used to read the whole book table once each.
    sizes, known = books_by_size(con), {}
    for book in new:
        terms = distinctive(con, book_words(book), total, known)
        voted = vote(con, terms, sizes=sizes) if terms else unsorted()
        result[book["key"]] = voted if voted["topic"] != UNSORTED else from_subjects(book, found, unsorted_name)
    con.close()
    return result


def main() -> int:
    inventory = json.loads(INVENTORY.read_text())
    topics = json.loads(TOPICS.read_text()) if TOPICS.exists() else {}
    found = json.loads(METADATA.read_text()) if METADATA.exists() else {}
    added = classify(inventory, topics, found)
    if added:
        APP_SUPPORT.mkdir(parents=True, exist_ok=True)
        with open(TOPICS_LOCK, "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            # Re-read: a topic may have been set by hand while the classifier was working.
            current = json.loads(TOPICS.read_text()) if TOPICS.exists() else {}
            merged = {**{k: v for k, v in added.items() if k not in current}, **current}
            safewrite.write_text(TOPICS, json.dumps(merged, ensure_ascii=False, indent=1))
    for key, t in added.items():
        print(f"new: {key} → {t['topic'] or 'unsorted'}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
