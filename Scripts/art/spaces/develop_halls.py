"""Makes the pictures of halls.py and passages.py ready for the app: python3 develop_halls.py FOLDER RESOURCES

FOLDER holds STYLE-day.png, STYLE-night.png, STYLE-books-day.png and STYLE-books-night.png of
each style, and door.png, roof.png, storey.png, catalogue.png and drawer.png. The white books become the shade
that the app lays on the real ones: a small black veil over the shelves of one bay, two points to the unit.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

STYLES = ("national", "university", "dexion")
TIMES = ("day", "night")
CUT_OUT = {"roof": "PassageRoof.png", "catalogue": "Catalogue.png", "drawer": "CatalogueDrawer.png"}
SOLID = {"door": "PassageDoor.jpg", "storey": "PassageStorey.jpg"}
QUALITY = 84
# In the units of hallparts.py, a hundredth of a metre each.
STOREY, SHELF, STEP, SHELVES, POST, BAY, BAYS = 270, 50, 36, 5, 4, 100, 2
WHITE = 27  # so tall are the white books
TALLEST = 33  # and so tall the room for a real one, up to the next board
PER_UNIT = 2
FADE = 0.06


def lightness(path: Path) -> np.ndarray:
    size = (BAY * BAYS * PER_UNIT, STOREY * PER_UNIT)
    picture = Image.open(path)
    if abs(picture.width * size[1] / size[0] - picture.height) > 1:
        raise SystemExit(f"{path}: {picture.width} x {picture.height} is not the shape of a storey")
    grey = picture.convert("L").resize(size, Image.Resampling.LANCZOS)
    return np.asarray(grey, np.float32) / 255


def shade(path: Path) -> Image.Image:
    """The light on the books of the first bay; above the white ones it goes on as at their upper edge."""
    seen = lightness(path)
    columns = np.arange(POST * PER_UNIT, (BAY - POST) * PER_UNIT)
    out = np.ones((STEP * SHELVES * PER_UNIT, len(columns)), np.float32)
    for shelf in range(SHELVES):
        board = (STOREY - SHELF - STEP * shelf) * PER_UNIT
        last = (SHELVES - shelf) * STEP * PER_UNIT
        for up in range(1, TALLEST * PER_UNIT + 1):
            row = board - min(max(up, 2), WHITE * PER_UNIT - 3)
            out[last - up] = seen[row, columns]
    brightest = out[out < 1].max(initial=0)
    if brightest <= 0:
        raise SystemExit(f"{path}: no light to read on the white books")
    dark = 1 - np.clip(out / brightest, 0, 1)
    alpha = (dark * 255).round().astype(np.uint8)
    return Image.merge("LA", (Image.new("L", alpha.shape[::-1]), Image.fromarray(alpha, "L")))


def faded(path: Path, sides: bool) -> Image.Image:
    """What is not solid, the shade on the wall, ends inside the picture."""
    picture = np.asarray(Image.open(path).convert("RGBA"), np.float32)
    tall, wide = picture.shape[:2]
    across = np.clip(np.minimum(np.arange(wide), np.arange(wide)[::-1]) / (wide * FADE), 0, 1)
    down = np.clip(np.minimum(np.arange(tall), np.arange(tall)[::-1]) / (tall * FADE), 0, 1)
    fade = (across[None, :] * down[:, None])[..., None] if sides else np.ones((tall, wide, 1), np.float32)
    alpha = np.where(picture[..., 3:] >= 250, picture[..., 3:], picture[..., 3:] * fade)
    return Image.fromarray(np.concatenate([picture[..., :3], alpha], 2).round().astype(np.uint8), "RGBA")


def wanted() -> list[str]:
    halls = [f"{style}-{part}{time}" for style in STYLES for part in ("", "books-") for time in TIMES]
    return [*halls, *CUT_OUT, *SOLID]


def main(folder: Path, resources: Path) -> None:
    missing = [f"{name}.png" for name in wanted() if not (folder / f"{name}.png").is_file()]
    if missing:
        raise SystemExit(f"missing in {folder}: {', '.join(missing)}")
    for style in STYLES:
        name = f"Hall{style.capitalize()}"
        for time in TIMES:
            hall = Image.open(folder / f"{style}-{time}.png").convert("RGB")
            hall.save(resources / f"{name}{time.capitalize()}.jpg", quality=QUALITY, optimize=True)
            shade(folder / f"{style}-books-{time}.png").save(
                resources / f"{name}Shade{time.capitalize()}.png", optimize=True
            )
    for name, file in CUT_OUT.items():
        faded(folder / f"{name}.png", name != "roof").save(resources / file, optimize=True)
    for name, file in SOLID.items():
        Image.open(folder / f"{name}.png").convert("RGB").save(
            resources / file, quality=QUALITY, optimize=True
        )


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(Path(sys.argv[1]), Path(sys.argv[2]))
