"""Cuts out of the shop window's trees what grows in front of the glass: python3 twigs.py TREES.png OUT.png

The trees come from bookshop.py with "twigs", in the size of the picture's middle. The app lays the photograph once more
over the blind through what is written here, so that the twigs stay in front of it.
"""

import sys

from PIL import Image

SIZE = (3840, 2580)  # of the picture's middle, in pixels
POINT = 2  # pixels of the picture for a point of the app
GLASS = (229, 213, 1691, 856)  # points: WindowPlace.glass


def main(trees: str, out: str) -> None:
    with Image.open(trees) as picture:
        if picture.size != SIZE:
            raise SystemExit(f"{trees} is not {SIZE[0]}x{SIZE[1]}")
        cut = picture.getchannel("A").crop(tuple(side * POINT for side in GLASS))
    Image.merge("LA", (Image.new("L", cut.size), cut)).save(out, optimize=True)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(*sys.argv[1:])
