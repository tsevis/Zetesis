"""Reads sentences aloud with Piper's voices, for the app: a question a line on stdin, sound on stdout.

A question is JSON: {"voice": path of the .onnx, "text": ..., "speed": 1.0}. The answer is a line of JSON, {"rate",
"bytes", "words": [[start, length, seconds], ...]} or {"error": ...}, and then that many bytes of 16-bit mono sound.
The words are counted as the app counts them, in UTF-16 units. It ends when stdin does, that is with the app.
"""
import json
import os
import re
import sys
from bisect import bisect_right
from difflib import SequenceMatcher
from pathlib import Path

# A letter may have its accent apart, or a soft hyphen after it.
WORD = re.compile(r"\w[\w\u0300-\u036f\u00ad]*(?:['’]\w[\w\u0300-\u036f\u00ad]*)*")
# What Piper writes beside the sounds themselves: spaces, stress and punctuation.
NOT_SOUND = set(" ˈˌː.,;:!?^$_")
PAUSE_S = 0.2  # after a sentence, at the usual speed
MOST_THREADS = 4
KEPT_VOICES = 2
# The width of each sound inside the model, and where an ONNX file keeps its outputs.
WIDTHS = re.compile(rb"/[\w/.]*Ceil_output_0")
GRAPH, OUTPUT, NAME = b"\x3a", b"\x62", b"\x0a"


def _field(tag: bytes, body: bytes) -> bytes:
    """A field of a protocol buffer: its tag, its length and itself."""
    size, length = len(body), b""
    while size > 127:
        length, size = length + bytes([size & 127 | 128]), size >> 7
    return tag + length + bytes([size]) + body


def with_widths(model: bytes) -> bytes:
    """The model, also telling how long each sound lasts. A part that stands twice in such a file is read as one."""
    names = set(WIDTHS.findall(model))
    if len(names) != 1:
        return model
    return model + _field(GRAPH, _field(OUTPUT, _field(NAME, names.pop())))


def word_starts(words: list[str], sounds: list[tuple[str, float]]) -> list[float]:
    """When each word begins, from how it sounds alone and the sounds of the whole sentence with their times.

    The two differ where words run together or a number is said in several, so they are laid side by side.
    """
    said = [(sound, at) for sound, at in sounds if sound not in NOT_SOUND]
    if not said:
        return []
    alone, begins = [], []
    for word in words:
        begins.append(len(alone))
        alone += [sound for sound in word if sound not in NOT_SOUND]
    blocks = SequenceMatcher(None, alone, [sound for sound, _ in said], autojunk=False).get_matching_blocks()
    # The last block is empty and stands at both ends.
    marks = sorted({(0, 0)} | {(b.a, b.b) for b in blocks} | {(b.a + b.size, b.b + b.size) for b in blocks})
    return [said[min(_across(begin, marks), len(said) - 1)][1] for begin in begins]


def _across(place: int, marks: list[tuple[int, int]]) -> int:
    after = bisect_right(marks, (place, float("inf")))
    a, b = marks[after - 1]
    if after == len(marks) or a == place:
        return b
    next_a, next_b = marks[after]
    return b + (place - a) * (next_b - b) // (next_a - a)


def _load(path: str):
    import onnxruntime
    from piper_tts.config import PiperConfig
    from piper_tts.voice import PiperVoice

    options = onnxruntime.SessionOptions()
    options.intra_op_num_threads = min(MOST_THREADS, os.cpu_count() or 1)
    session = onnxruntime.InferenceSession(with_widths(Path(path).read_bytes()), sess_options=options, providers=["CPUExecutionProvider"])
    return PiperVoice(session=session, config=PiperConfig.from_dict(json.loads(Path(path + ".json").read_text("utf-8"))))


def _speak(voice, text: str, speed: float) -> tuple[dict, bytes]:
    from piper_tts.config import SynthesisConfig

    # Two brackets would be read as phonetic writing.
    text = text.replace("[[", "[ ").replace("]]", " ]")
    rate, sound, sounds, samples = voice.config.sample_rate, [], [], 0
    setup = SynthesisConfig(length_scale=voice.config.length_scale / speed)
    for chunk in voice.synthesize(text, setup, include_alignments=True):
        at = samples
        for part in chunk.phoneme_alignments or []:
            sounds.append((part.phoneme, at / rate))
            at += int(part.num_samples)
        sound.append(chunk.audio_int16_bytes)
        samples += len(chunk.audio_float_array)
    sound.append(bytes(2 * int(rate * PAUSE_S / speed)))
    found = list(WORD.finditer(text)) if sounds else []
    alone = [[s for part in voice.phonemize(m.group()) for s in part] for m in found]
    words = [[_units(text[: m.start()]), _units(m.group()), round(at, 3)] for m, at in zip(found, word_starts(alone, sounds))]
    body = b"".join(sound)
    return {"rate": rate, "bytes": len(body), "words": words}, body


def _units(text: str) -> int:
    return len(text.encode("utf-16-le")) // 2


def main() -> None:
    # Whatever a library prints must not fall among the answers.
    out = os.fdopen(os.dup(1), "wb")
    os.dup2(2, 1)
    sys.path.insert(0, str(Path(__file__).resolve().parent / "site"))
    voices: dict = {}
    for line in sys.stdin.buffer:
        try:
            asked = json.loads(line)
            path = asked["voice"]
            voice = voices.pop(path, None) or _load(path)
            voices = dict([*voices.items(), (path, voice)][-KEPT_VOICES:])
            head, body = _speak(voice, asked["text"], float(asked["speed"]))
        except Exception as error:  # noqa: BLE001 — the app reads that sentence with the Mac's voice, and asks on
            head, body = {"error": f"{type(error).__name__}: {error}"}, b""
        out.write(json.dumps(head).encode() + b"\n" + body)
        out.flush()


if __name__ == "__main__":
    main()
