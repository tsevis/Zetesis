"""Joins the shop window's picture with its two sides: python3 sides.py MIDDLE.png LEFT.png RIGHT.png OUT.jpg

The sides come from bookshop.py with "sides". Over a small strip each melts into the middle, so no line shows.
"""

import sys

import numpy as np
from PIL import Image
from sheets import OVERLAP, WIDER

QUALITY = 88


def read(path: str) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGB"), dtype=np.float32)


def join(middle: np.ndarray, left: np.ndarray, right: np.ndarray) -> np.ndarray:
    """The three as one picture, WIDER than the middle."""
    height, width, _ = middle.shape
    whole = round(width * WIDER)
    start = (whole - width) // 2
    strip = min(round(whole * OVERLAP), left.shape[1] - start, right.shape[1] - (whole - width - start))
    fade = np.linspace(0, 1, strip, dtype=np.float32)[None, :, None]
    ramp = np.ones((1, width, 1), np.float32)
    ramp[:, :strip], ramp[:, width - strip :] = fade, fade[:, ::-1]
    beneath = np.zeros((height, whole, 3), np.float32)
    beneath[:, : left.shape[1]], beneath[:, whole - right.shape[1] :] = left, right
    under = beneath[:, start : start + width]
    centre = middle * ramp + under * (1 - ramp)
    return np.concatenate([beneath[:, :start], centre, beneath[:, start + width :]], axis=1)


def main(middle: str, left: str, right: str, out: str) -> None:
    picture = join(read(middle), read(left), read(right))
    Image.fromarray(picture.round().clip(0, 255).astype(np.uint8)).save(
        out, quality=QUALITY, optimize=True, progressive=True
    )


if __name__ == "__main__":
    if len(sys.argv) != 5:
        raise SystemExit(__doc__)
    main(*sys.argv[1:])
