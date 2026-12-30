"""What the voice helper works out by itself; Piper is not needed here.

Run from the repository root:  python3 EngineTests/test_speak.py  (or with pytest)
"""
import sys
import unicodedata
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "Piper"))

import speak


def timed(text):
    return [(sound, float(at)) for at, sound in enumerate(text)]


def test_words_run_together_and_numbers_said_in_several_keep_their_places():
    # "1455" sounds otherwise alone than here, and "to" and "apo" have run together.
    sounds = timed("^sto çiʎa tetrakosa toapˈo ðo.$")
    words = ["sto", "ena çiʎa tetrakoʂa", "to", "apo", "ðo"]
    assert speak.word_starts(words, sounds) == [1.0, 5.0, 20.0, 22.0, 27.0]


def test_a_word_with_no_sound_of_its_own_takes_the_next_ones_time():
    assert speak.word_starts(["", "na"], timed("^na.$")) == [1.0, 1.0]
    assert speak.word_starts(["na"], timed("^.$")) == []


def test_a_word_is_whole_with_accents_apart_or_a_soft_hyphen():
    text = unicodedata.normalize("NFD", "Καλημέρα κόσμε, l’art βιβλιο\u00adθήκη")
    assert [m.group() for m in speak.WORD.finditer(text)] == text.replace(",", "").split()


if __name__ == "__main__":
    failed = 0
    for name, test in [(n, f) for n, f in globals().items() if n.startswith("test_")]:
        try:
            test()
            print("ok  ", name)
        except Exception as e:  # noqa: BLE001 — report every failing test, not only the first
            failed += 1
            print("FAIL", name, type(e).__name__, e)
    sys.exit(1 if failed else 0)
