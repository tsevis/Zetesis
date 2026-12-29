"""Lays the cart's pictures on the sheets the app reads: python3 cartsheet.py FOLDER RESOURCES"""

import sys
from pathlib import Path

from cartfit import DOTS, FRAMES, LEAST, MOST, TURNS
from PIL import Image


def picture(path, piece):
    """One picture, of the size its frame has now: the app cuts the sheets by it."""
    x0, x1, z0, z1 = FRAMES["handle" if piece == "grip" else piece]
    image = Image.open(path).convert("RGBA")
    if image.size != ((x1 - x0) * DOTS, (z1 - z0) * DOTS):
        raise SystemExit(f"{path} is from another size of the cart: run cart.py again")
    return image


def strip(folder, piece, count):
    frames = [picture(folder / f"{piece}{k:02}.png", piece) for k in range(count)]
    sheet = Image.new("RGBA", (frames[0].width * count, frames[0].height))
    for k, frame in enumerate(frames):
        sheet.paste(frame, (k * frame.width, 0))
    return sheet


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    folder, resources = map(Path, sys.argv[1:])
    degrees = MOST - LEAST + 1
    sheets = {name: picture(folder / f"{name}.png", name) for name in ("deck", "end", "band")}
    sheets |= {
        name: strip(folder, name, count)
        for name, count in (("wheel", TURNS), ("handle", degrees), ("grip", degrees))
    }
    for name, sheet in sheets.items():
        sheet.save(resources / f"Cart{name.capitalize()}.png", optimize=True)


if __name__ == "__main__":
    main()
