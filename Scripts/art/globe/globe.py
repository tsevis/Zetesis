"""The globe's map by day and by night, which country is where on it, and where in each country books can stand.

    python3 globe.py <ne_10m_admin_0_countries.shp> <Zetesis/Resources>

The borders are Natural Earth's, which are in the public domain. It needs geopandas, scipy and Pillow.
"""
import json
import math
import sys
from pathlib import Path

import geopandas
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter
from shapely.geometry import Point
from shapely.prepared import prep

WIDTH, FINE = 8192, 2  # of the pictures, and how much larger they are drawn
KEYS = 1440  # of the picture that says which country is where
STEP, WIDER = 1.6, 1.12  # degrees between two piles of books, and how much more in a country that is larger
MOST_SPOTS = 44
# How each picture looks: the sea, the lines of the water along the coasts, the land, its borders and the net of degrees.
DAY = {"sea": (204, 211, 215), "deep": (186, 195, 201), "water": (150, 163, 172), "land": (247, 245, 240), "border": (150, 148, 144),
       "coast": (92, 98, 104), "net": (176, 186, 192)}
NIGHT = {"sea": (24, 28, 33), "deep": (17, 20, 24), "water": (62, 74, 84), "land": (66, 70, 76), "border": (112, 117, 124),
         "coast": (150, 158, 166), "net": (40, 47, 54)}
WATER_LINES = (7, 15, 25, 38)  # from the coast, in points of the picture


def rings(shape):
    for part in getattr(shape, "geoms", [shape]):
        yield part.exterior.coords, [hole.coords for hole in part.interiors]


def on_map(points, width):
    return [((x + 180) / 360 * width, (90 - y) / 180 * width / 2) for x, y, *_ in points]


def fill(countries, width, mode, ink):
    """The countries, each filled with its own ink; a lake or an enclave stays empty."""
    picture = Image.new(mode, (width, width // 2), 0)
    draw = ImageDraw.Draw(picture)
    for n, shape in enumerate(countries.geometry):
        for outside, holes in rings(shape):
            draw.polygon(on_map(outside, width), fill=ink(n))
    return picture


def lines(countries, width, thick):
    picture = Image.new("L", (width, width // 2), 0)
    draw = ImageDraw.Draw(picture)
    for shape in countries.geometry:
        for outside, holes in rings(shape):
            for ring in (outside, *holes):
                draw.line(on_map(ring, width), fill=255, width=thick, joint="curve")
    return picture


def net(width, thick):
    picture = Image.new("L", (width, width // 2), 0)
    draw = ImageDraw.Draw(picture)
    for degree in range(-180, 180, 15):
        x = (degree + 180) / 360 * width
        draw.line([(x, width / 2 * 10 / 180), (x, width / 2 * 170 / 180)], fill=255, width=thick)
    for degree in range(-75, 90, 15):
        y = (90 - degree) / 180 * width / 2
        draw.line([(0, y), (width, y)], fill=255, width=thick)
    return picture


def small(picture):
    return np.asarray(picture.resize((WIDTH, WIDTH // 2), Image.LANCZOS), dtype=np.float32) / 255


def paint(look, land, borders, degrees, away):
    def over(base, colour, much):
        much = much[..., None]
        return base * (1 - much) + np.array(colour, dtype=np.float32) * much
    coast = np.clip(1.6 - np.abs(away), 0, 1)
    picture = over(np.full((*land.shape, 3), look["sea"], dtype=np.float32), look["deep"], np.clip(away / 260, 0, 1) * 0.3)
    picture = over(picture, look["net"], degrees * 0.8)
    for n, far in enumerate(WATER_LINES):
        picture = over(picture, look["water"], np.clip(1.1 - np.abs(away - far), 0, 1) * (0.62 - 0.13 * n))
    picture = over(picture, look["land"], land)
    picture = over(picture, look["border"], borders * land * 0.85)
    return over(picture, look["coast"], coast * 0.9)


def spots(shape, middle):
    """Where piles can stand, all over the country; the farther apart the larger it is."""
    step = STEP
    while len(found := grid(shape, middle, step)) > MOST_SPOTS:
        step *= WIDER
    return found


def grid(shape, middle, step):
    """The points of a grid that are in the country, from its middle outwards; at least the middle."""
    inside = prep(shape)
    x0, y0, x1, y1 = shape.bounds
    found = []
    for row in range(math.floor((y0 - middle[1]) / step), math.ceil((y1 - middle[1]) / step) + 1):
        y = middle[1] + row * step
        if abs(y) > 72:
            continue
        across = step / math.cos(math.radians(y))
        for column in range(math.floor((x0 - middle[0]) / across) - 1, math.ceil((x1 - middle[0]) / across) + 2):
            x = middle[0] + (column + (row % 2) / 2) * across
            if inside.contains(Point(x, y)):
                found.append((x, y))

    def far(spot):
        turn = math.radians((spot[0] - middle[0] + 180) % 360 - 180) * math.cos(math.radians(middle[1]))
        return math.hypot(turn, math.radians(spot[1] - middle[1]))
    return [middle] + [spot for spot in sorted(found, key=far) if far(spot) > math.radians(step * 0.6)]


def main():
    countries, to = geopandas.read_file(sys.argv[1]), Path(sys.argv[2])
    codes = [eh if len(eh) == 2 else {"Kosovo": "XK"}.get(name, "") for eh, name in zip(countries.ISO_A2_EH, countries.NAME)]
    wide = WIDTH * FINE
    land = small(fill(countries, wide, "L", lambda n: 255))
    borders, degrees = small(lines(countries, wide, 3)), small(net(wide, 3))
    outside, within = distance_transform_edt(land < 0.5), distance_transform_edt(land >= 0.5)
    away = gaussian_filter(np.where(land < 0.5, outside, -within).astype(np.float32), 0.7)
    for name, look in (("GlobeDay", DAY), ("GlobeNight", NIGHT)):
        Image.fromarray(paint(look, land, borders, degrees, away).clip(0, 255).astype(np.uint8)).save(to / f"{name}.jpg", quality=86, optimize=True)

    known = sorted({code for code in codes if code})
    keys = fill(countries, KEYS, "L", lambda n: known.index(codes[n]) + 1 if codes[n] else 0)
    keys.save(to / "GlobeCountries.png", optimize=True)
    places = {}
    for code, shape, x, y, area in sorted(zip(codes, countries.geometry, countries.LABEL_X, countries.LABEL_Y, countries.geometry.area),
                                          key=lambda one: one[4]):
        if code:
            places[code] = [[round(x, 2), round(y, 2)] for x, y in spots(shape, (x, y))]
    (to / "GlobeCountries.json").write_text(json.dumps({"codes": known, "spots": dict(sorted(places.items()))}, separators=(",", ":")))
    print(len(known), "countries;", {code: len(places[code]) for code in ("US", "GB", "DE", "CH", "GR", "HK", "TW", "FR", "NO", "SG")})


if __name__ == "__main__":
    main()
