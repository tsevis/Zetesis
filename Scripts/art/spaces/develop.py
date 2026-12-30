"""Makes the pictures of walls.py ready for the app: python3 develop.py FOLDER RESOURCES

The day's wall is brought to the white of the app's own colours, the night's to its graphite, and the
shade that a piece throws fades out before the edge of its picture. FOLDER holds them all as wall-day.png,
wall-night.png, rest-day.png, rest-night.png, floor-day.png, floor-night.png, shelf-day.png
and shelf-night.png of shelf.py, globeroom-day.png, globeroom-night.png, globestand-day.png and
globestand-night.png of globeroom.py, sky.png, table.png,
top.png and foot.png. With names after RESOURCES, only those.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

QUALITY = 86
# The middle colour each of these is brought to, as shares of 255.
MIDDLE = {
    "wall-day": (0.905, 0.902, 0.892),
    "wall-night": (0.128, 0.130, 0.136),
    "rest-day": (0.885, 0.882, 0.872),
    "globeroom-day": (0.885, 0.882, 0.872),
}
# How much of its colour a picture keeps, where the lamp makes the wood yellow.
COLOUR = {"floor-night": 0.3}
SAME_LIGHT = {"floor-day": "wall-day", "floor-night": "wall-night", "globestand-day": "globeroom-day"}
NAMES = {
    "wall-day": "RoomWallDay.jpg",
    "wall-night": "RoomWallNight.jpg",
    "floor-day": "RoomFloorDay.jpg",
    "floor-night": "RoomFloorNight.jpg",
    "shelf-day": "ShelfDay.jpg",
    "shelf-night": "ShelfNight.jpg",
    "rest-day": "RoomRestDay.jpg",
    "rest-night": "RoomRestNight.jpg",
    "globeroom-day": "GlobeRoomDay.jpg",
    "globeroom-night": "GlobeRoomNight.jpg",
    "globestand-day": "GlobeStandDay.png",
    "globestand-night": "GlobeStandNight.png",
    "sky": "GalaxySky.jpg",
    "table": "SortingTable.png",
    "top": "CabinetTop.png",
    "foot": "CabinetFoot.png",
}
FADE = 0.07
# These stand over another picture, point on point, and are only brought to its light.
LAID_OVER = ("globestand-day", "globestand-night")


def gains(folder: Path, name: str) -> np.ndarray:
    picture = np.asarray(Image.open(folder / f"{name}.png").convert("RGB"), np.float32) / 255
    return np.array(MIDDLE[name], np.float32) / np.median(picture.reshape(-1, 3), axis=0)


def developed(folder: Path, name: str) -> Image.Image:
    source = Image.open(folder / f"{name}.png")
    light = SAME_LIGHT.get(name, name)
    if light not in MIDDLE:
        return source.convert("RGB")
    picture = np.asarray(source.convert("RGB"), np.float32) / 255 * gains(folder, light)
    grey = picture.mean(axis=2, keepdims=True)
    picture = grey + (picture - grey) * COLOUR.get(name, 1.0)
    return Image.fromarray((np.clip(picture, 0, 1) * 255).round().astype(np.uint8))


def cut_out(folder: Path, name: str) -> Image.Image:
    """Its shade ends inside the picture; the table's runs on, from side to side."""
    picture = np.asarray(Image.open(folder / f"{name}.png").convert("RGBA"), np.float32)
    tall, wide = picture.shape[:2]
    across = np.clip(np.minimum(np.arange(wide), np.arange(wide)[::-1]) / (wide * FADE), 0, 1)
    down = np.ones(tall) if name == "foot" else np.clip(np.arange(tall) / (tall * FADE * 3), 0, 1)
    up = np.ones(tall) if name == "top" else np.clip(np.arange(tall)[::-1] / (tall * 0.45), 0, 1)
    if name == "table":
        across, down = np.ones(wide), np.ones(tall)
    fade = (across[None, :] * (down * up)[:, None])[..., None]
    # Only the shade fades: what is solid stays as it is.
    solid = picture[..., 3:] >= 250
    alpha = np.where(solid, picture[..., 3:], picture[..., 3:] * fade)
    return Image.fromarray(np.concatenate([picture[..., :3], alpha], 2).round().astype(np.uint8), "RGBA")


def laid_over(folder: Path, name: str) -> Image.Image:
    """As it was photographed, in the light of the picture it lies on."""
    picture = np.asarray(Image.open(folder / f"{name}.png").convert("RGBA"), np.float32)
    light = SAME_LIGHT.get(name)
    colours = picture[..., :3] * (gains(folder, light) if light else 1)
    return Image.fromarray(np.concatenate([np.clip(colours, 0, 255), picture[..., 3:]], 2).round().astype(np.uint8), "RGBA")


def main(folder: Path, resources: Path, only: tuple[str, ...] = ()) -> None:
    names = {name: file for name, file in NAMES.items() if not only or name in only}
    # Before the first is written: half of them new and half old would not fit each other.
    missing = [
        f"{name}.png"
        for name in {*names, *(SAME_LIGHT[n] for n in names if n in SAME_LIGHT)}
        if not (folder / f"{name}.png").is_file()
    ]
    if missing:
        raise SystemExit(f"missing in {folder}: {', '.join(missing)}")
    for name, file in names.items():
        if file.endswith(".png"):
            (laid_over if name in LAID_OVER else cut_out)(folder, name).save(resources / file, optimize=True)
        else:
            developed(folder, name).save(resources / file, quality=QUALITY, optimize=True)


if __name__ == "__main__":
    if len(sys.argv) < 3 or not set(sys.argv[3:]) <= NAMES.keys():
        raise SystemExit(__doc__)
    main(Path(sys.argv[1]), Path(sys.argv[2]), tuple(sys.argv[3:]))
