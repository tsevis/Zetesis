"""Move books to topics, for the app:  python3 set_topic.py < moves.json

The input is a JSON list of {"key", "topic", "auto"}. It comes on standard input because renaming a
topic can move more books than a command line holds. "auto": false marks a topic a person chose or
confirmed; an automatic topic that is only renamed stays automatic. An empty topic means unsorted.

topics.json is rewritten once, atomically, under the topics lock, which the classifier holds only while
it writes; the next update re-indexes the books.
"""
import fcntl
import json
import sys

from config import APP_SUPPORT, TOPICS, TOPICS_LOCK


def moved(topics: dict, moves: list[dict]) -> dict:
    """topics with every move made, keeping each book's tags."""
    entries = {m["key"]: {"topic": m["topic"].strip(), "tags": topics.get(m["key"], {}).get("tags", []),
                          **({"auto": True} if m["auto"] else {})} for m in moves}
    return {**topics, **entries}


def main() -> int:
    moves = json.load(sys.stdin)
    if not moves:
        return 0
    APP_SUPPORT.mkdir(parents=True, exist_ok=True)
    with open(TOPICS_LOCK, "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        topics = json.loads(TOPICS.read_text()) if TOPICS.exists() else {}
        tmp = TOPICS.with_suffix(".tmp")
        tmp.write_text(json.dumps(moved(topics, moves), ensure_ascii=False, indent=1))
        tmp.replace(TOPICS)
    return 0


if __name__ == "__main__":
    sys.exit(main())
