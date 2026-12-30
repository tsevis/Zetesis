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
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates
from shapely.geometry import Point
from shapely.prepared import prep

WIDTH, FINE = 8192, 2  # of the pictures, and how much larger they are drawn
KEYS = 1440  # of the picture that says which country is where
STEP, WIDER = 1.6, 1.12  # degrees between two piles of books, and how much more in a country that is larger
MOST_SPOTS = 44
# How each picture looks. The globe is of wood, as the round table is: the sea of stained staves from pole to pole, the
# countries laid on it in ash, each cut with its own grain. Every wood goes from its dark to its light.
DAY = {"sea": ((147, 152, 145), (167, 172, 164), (184, 189, 180)), "land": ((205, 190, 168), (222, 209, 189), (236, 226, 210)),
       "seam": (134, 115, 92), "stave": (119, 125, 119), "shade": (62, 66, 64), "edge": (252, 247, 238)}
NIGHT = {"sea": ((30, 31, 33), (41, 42, 44), (53, 54, 56)), "land": ((112, 100, 86), (136, 123, 107), (158, 145, 128)),
         "seam": (62, 53, 44), "stave": (18, 19, 21), "shade": (6, 6, 7), "edge": (192, 178, 158)}
ROUND = 128  # points beyond a side of the map, farther than any shade reaches
CUT = 4  # points at each side of the map without borders
STAVE = 30  # degrees from one joint of the sea to the next
GRAIN = 2048  # of the square of grain that all the wood is cut from
FIBRE = 1100  # points of grain to a radian of the globe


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


def small(picture):
    return np.asarray(picture.resize((WIDTH, WIDTH // 2), Image.LANCZOS), dtype=np.float32) / 255


def grain():
    """A square of wood that joins itself on every side, its fibres upright: broad figure and fine pores."""
    rng = np.random.default_rng(7)

    def streaks(across, along):
        rough = gaussian_filter(rng.standard_normal((GRAIN, GRAIN)).astype(np.float32), (along, across), mode="wrap")
        return rough / rough.std()
    figure = 0.6 * streaks(26, 330) + 0.4 * streaks(7, 190)
    pores = 0.6 * streaks(1.1, 46) + 0.4 * streaks(0.7, 14)
    return np.clip(0.5 + 0.17 * figure + 0.1 * pores, 0, 1)


def cut(wood, across, along):
    return map_coordinates(wood, [along * FIBRE, across * FIBRE], order=1, mode="grid-wrap").astype(np.float32)


def laid(countries, wood, longitude, latitude):
    """How light the wood is at each point of the sea and of the land, and which country is there."""
    level = np.cos(latitude)
    stave = np.floor(np.degrees(longitude) / STAVE)
    middle = np.radians((stave + 0.5) * STAVE)
    sea = cut(wood, (longitude - middle) * level + stave * 0.37, latitude + stave * 0.61) + (stave % 2) * 0.1 - 0.05
    number = np.asarray(fill(countries, WIDTH, "I", lambda n: n + 1), dtype=np.int32)
    chance = np.random.default_rng(3).random((len(countries) + 1, 4)).astype(np.float32)
    x0 = np.radians(np.array([0, *countries.LABEL_X], dtype=np.float32))[number]
    turn = (chance[:, 0] * math.pi)[number]
    # The shorter way round, or the grain of a country on both sides of 180 degrees would break there.
    x, y = ((longitude - x0 + np.pi) % (2 * np.pi) - np.pi) * level, latitude
    land = cut(wood, x * np.cos(turn) + y * np.sin(turn) + chance[number, 1], y * np.cos(turn) - x * np.sin(turn) + chance[number, 2])
    return sea, land + (chance[number, 3] - 0.5) * 0.42


def stained(tones, light):
    return np.stack([np.interp(light, (0.1, 0.5, 0.9), [tone[n] for tone in tones]).astype(np.float32) for n in range(3)], axis=-1)


def relief(away, scale):
    """The land stands a little over the sea, in the light of the upper left: how much each point is lit and how much shaded."""
    height = gaussian_filter(np.clip(-away / 5, -1, 1), scale, mode=("nearest", "wrap"))
    across = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / 2
    slope = np.gradient(height, axis=0) + across
    return np.clip(slope * 3.2 * scale, 0, 1), np.clip(-slope * 3.2 * scale, 0, 1)


def off_the_coast(land):
    """How far each point is from the coast, on the land less than nothing. The map goes on past its two sides."""
    round_it = np.pad(land, ((0, 0), (ROUND, ROUND)), mode="wrap")
    return (distance_transform_edt(round_it < 0.5) - distance_transform_edt(round_it >= 0.5))[:, ROUND:-ROUND]


def paint(look, sea, wood, land, seams, staves, away):
    def over(base, colour, much):
        much = much[..., None]
        return base * (1 - much) + np.array(colour, dtype=np.float32) * much
    picture = over(stained(look["sea"], sea), look["stave"], staves * 0.7)
    # What the land throws on the sea: a soft shade all round, and a longer one away from the light.
    picture = over(picture, look["shade"], np.exp(-np.clip(away, 0, None) / 7) * 0.34)
    down = np.pad(land, ((9, 0), (0, 0)))[:-9]
    thrown = gaussian_filter(np.roll(down, 7, 1), 6, mode=("nearest", "wrap"))
    picture = over(picture, look["shade"], thrown * 0.42 * (1 - land))
    picture = picture * (1 - land[..., None]) + stained(look["land"], wood) * land[..., None]
    picture = over(picture, look["seam"], seams * land * 0.75)
    lit, shaded = relief(away, 1.6)
    return over(over(picture, look["edge"], lit * land * 0.7), look["shade"], shaded * land * 0.3)


def joints():
    picture = Image.new("L", (WIDTH * FINE, WIDTH * FINE // 2), 0)
    draw = ImageDraw.Draw(picture)
    for degree in range(0, 360, STAVE):
        x = degree / 360 * WIDTH * FINE
        draw.line([(x, 0), (x, WIDTH * FINE / 2)], fill=255, width=4)
    draw.line([(0, WIDTH * FINE / 4), (WIDTH * FINE, WIDTH * FINE / 4)], fill=255, width=4)
    return small(picture)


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
    seams, staves = small(lines(countries, wide, 5)), joints()
    # The shapes are cut where the map ends, and no country ends there.
    seams = np.pad(seams[:, CUT:-CUT], ((0, 0), (CUT, CUT)))
    away = gaussian_filter(off_the_coast(land).astype(np.float32), 0.7, mode=("nearest", "wrap"))
    longitude, latitude = np.meshgrid(((np.arange(WIDTH) + 0.5) / WIDTH - 0.5) * 2 * np.pi, (0.5 - (np.arange(WIDTH // 2) + 0.5) / (WIDTH // 2)) * np.pi)
    sea, wood = laid(countries, grain(), longitude.astype(np.float32), latitude.astype(np.float32))
    for name, look in (("GlobeDay", DAY), ("GlobeNight", NIGHT)):
        Image.fromarray(paint(look, sea, wood, land, seams, staves, away).clip(0, 255).astype(np.uint8)).save(to / f"{name}.jpg", quality=86, optimize=True)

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
