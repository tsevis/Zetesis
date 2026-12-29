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

import safewrite
from config import APP_SUPPORT, TOPICS, TOPICS_LOCK
from witnesses import RULE


def moved(topics: dict, moves: list[dict]) -> dict:
    """topics with every move made, keeping each book's tags. An automatic one is the person's wish too and is not judged
    again; only in a topic that is renamed is a guess what it was."""
    def judged(move: dict) -> dict:
        if not move["auto"]:
            return {}
        entry = topics.get(move["key"], {}) if move.get("isRename") else {"rule": RULE, "numbered": True}
        return {"auto": True, **{field: entry[field] for field in ("rule", "numbered") if field in entry}}

    entries = {m["key"]: {"topic": m["topic"].strip(), "tags": topics.get(m["key"], {}).get("tags", []),
                          **judged(m)} for m in moves}
    return {**topics, **entries}


def main() -> int:
    moves = json.load(sys.stdin)
    if not moves:
        return 0
    APP_SUPPORT.mkdir(parents=True, exist_ok=True)
    with open(TOPICS_LOCK, "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        topics = json.loads(TOPICS.read_text()) if TOPICS.exists() else {}
        safewrite.write_text(TOPICS, json.dumps(moved(topics, moves), ensure_ascii=False, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
