"""The shop window: a front of limestone with one great pane, and behind it a bookshop with its lights on.

blender -b --factory-startup -P bookshop.py -- OUT.png WIDTH HEIGHT SAMPLES winter|spring|summer|autumn [night] [sides] [twigs]
With "sides" it takes only the front to the left and to the right of that picture, for windows wider than it is, into
OUT-left.png and OUT-right.png; sides.py joins the three. With "twigs" it takes only the trees, on nothing: twigs.py cuts
with them what grows in front of the glass out of the picture.
Draw the books first: python3 spines.py. The ledge, the cart and the wall over the glass stay empty: the app
stands the books there and writes the sign.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import plants
import shopfit as fit
from sheets import OVERLAP, WIDER
from snow import drift, snow
from studio import *

out, W, H, spp, season, *more = sys.argv[sys.argv.index("--") + 1 :]
NIGHT, SIDES, TWIGS = "night" in more, "sides" in more, "twigs" in more
if season not in ("winter", "spring", "summer", "autumn"):
    raise SystemExit(f"No such season: {season}")
S = start(
    out,
    int(W),
    int(H),
    int(spp),
    0.25 if NIGHT else {"winter": 0.3, "spring": 0.1}.get(season, 0.0),
)
S.cycles.sample_clamp_indirect = 4
EYE, AWAY, WIDE, MIDDLE = 1.1, 4.0, 3.3, 0.95
wider = WIDER if SIDES else 1
S.render.resolution_x = round(int(W) * wider)
front(WIDE * wider, 0, MIDDLE, EYE, AWAY, 1.3 / wider, 0.35)  # a shorter lens blurs less, so it opens more
OPEN, ROUND = (-1.3, 1.3, 0.56, 1.72), 0.2  # the opening in the stone and its corners
LINTEL = 2.64  # one stone spans the window, so no joint runs through the sign
GLASS, INSIDE, BACK, SIDE, CEILING = 0.13, 0.26, 5.4, 2.5, 2.75
QUARTER = math.pi / 2
LEVELS = (0.5, 0.87, 1.22, 1.57, 1.92, 2.27, 2.6)  # the shelves
POT = -0.4  # how far from the wall the trees stand
brass = mat("#b08645", 0.28, 1, name="brass", Anisotropic=0.3)
bronze = mat("#2c2621", 0.36, 0.85, name="bronze")
walnut = oak("z", fit.WALNUT, 0.42)


def facade():
    x0, x1, z0, z1 = OPEN
    fit.slab(
        [fit.rectangle(-4, 4, 0, 4), fit.rounded(*OPEN, ROUND)],
        0,
        INSIDE,
        fit.ashlar((LINTEL, 0.5735), shift=LINTEL / 2),
        0.006,
    )
    e = 0.014
    fit.slab(
        [
            fit.rounded(*OPEN, ROUND),
            fit.rounded(x0 + e, x1 - e, z0 + e, z1 - e, ROUND - e),
        ],
        GLASS - 0.03,
        GLASS + 0.03,
        bronze,
        0.0015,
    )
    fit.slab(
        [fit.rounded(x0 + 0.004, x1 - 0.004, z0 + 0.004, z1 - 0.004, ROUND)],
        GLASS,
        GLASS + 0.008,
        glass(refl=0.5),
        0.0005,
    )
    paving = fit.ashlar((0.9, 0.6), 0.0035, ("#a39c90", "#968f83", "#b1aa9e"), 0.5, 0.2)
    box(-5, 5, -5, 0, -0.3, 0, paving, 0)


def display():
    """Where the app's books stand: a long oak ledge, and a block of stone in its middle for the first of them."""
    box(-1.5, 1.5, 0.27, 0.72, 0.53, 0.66, oak("x", rough=0.34), 0.008, 5)
    box(-1.5, 1.5, 0.3, 0.7, 0, 0.53, oak("x", fit.WALNUT, 0.5), 0)
    box(
        -0.25,
        0.25,
        0.31,
        0.66,
        0.66,
        0.775,
        stone("#e4ddd0", "#d6cdbd", "#efe9de", 0.42),
        0.006,
        4,
    )


def interior():
    floor = oak("y", ("#9d7a55", "#b28d66", "#c6a27a"), 0.3)
    box(-4, 4, INSIDE, 9, -0.1, 0, floor, 0)
    box(-4, 4, INSIDE, 9, CEILING, CEILING + 0.1, plaster("#e9e2d6"), 0)
    for x in (-1.5, -0.5, 0.5, 1.5):  # long panels of light, let into the ceiling
        box(
            x - 0.09,
            x + 0.09,
            1.0,
            BACK - 0.5,
            CEILING - 0.006,
            CEILING + 0.01,
            fit.glow((1, 0.86, 0.68), 8 if NIGHT else 20),
            0,
        )
    fit.shelving((-SIDE, 0.9, 0), QUARTER, BACK - 0.9, 4, LEVELS, seed=3)
    fit.shelving((SIDE, BACK, 0), -QUARTER, BACK - 0.9, 4, LEVELS, seed=4)
    arch, spring, post = 0.95, 1.35, 1.2
    curve = [
        (arch * math.cos(math.pi * i / 64), spring + arch * math.sin(math.pi * i / 64)) for i in range(65)
    ]
    upright = oak("y", fit.WALNUT, 0.42)
    fit.slab(
        [
            [
                (post, 0),
                (post, CEILING),
                (-post, CEILING),
                (-post, 0),
                (-arch, 0),
                *reversed(curve),
                (arch, 0),
            ]
        ],
        BACK - 0.03,
        BACK + 0.34,
        upright,
        0.004,
    )
    fit.shelving((-SIDE, BACK, 0), 0, SIDE - post, 1, LEVELS, seed=5, faces=0.3)
    fit.shelving((post, BACK, 0), 0, SIDE - post, 1, LEVELS, seed=6, faces=0.3)
    lamps_and_tables()


def lamps_and_tables():
    # The room behind the arch
    fit.shelving((-1.7, BACK + 2.3, 0), 0, 3.4, 3, LEVELS, seed=8, faces=0.34)
    box(
        -1.5,
        1.5,
        BACK + 0.6,
        BACK + 2,
        CEILING - 0.012,
        CEILING - 0.002,
        fit.glow((1, 0.8, 0.56), 5),
        0,
    )
    fit.table(-1.9, -0.8, 2.2, 3.4, 0.86, 21)
    fit.table(0.8, 1.9, 2.2, 3.4, 0.86, 22)
    for x in (-1.0, 0, 1.0):
        fit.globe((x, 2.3, 1.82), 0.085, 2.2, brass, CEILING)


def wheel(x, y, radius):
    rubber = mat("#1d1d1e", 0.75)
    tyre = [
        (radius * 0.84, -0.011),
        (radius * 0.97, -0.011),
        (radius, -0.006),
        (radius, 0.006),
        (radius * 0.97, 0.011),
        (radius * 0.84, 0.011),
        (radius * 0.84, -0.011),
    ]
    hub = [
        (0, -0.016),
        (radius * 0.2, -0.016),
        (radius * 0.24, -0.01),
        (radius * 0.24, 0.01),
        (0, 0.012),
    ]
    for profile, m in ((tyre, rubber), (hub, brass)):
        lathe(profile, m, (x, y, radius)).rotation_euler = (QUARTER, 0, 0)
    for k in range(8):
        a = math.pi * k / 4 + 0.2
        tube(
            [
                (x, y, radius),
                (
                    x + radius * 0.88 * math.cos(a),
                    y,
                    radius + radius * 0.88 * math.sin(a),
                ),
            ],
            0.0028,
            brass,
            smooth=False,
        )


def cart():
    """The oak cart on the pavement, for the books that cost nothing."""
    x0, x1, y0, y1, low = -0.86, 0.86, -0.4, -0.16, 0.13
    along, up = oak("x", rough=0.4), oak("z", rough=0.4)
    box(x0, x1, y0, y1, low - 0.02, low, along, 0.002)
    box(x0, x1, y0 - 0.018, y0, low - 0.03, low + 0.06, along, 0.004, 4)
    box(x0, x1, y1, y1 + 0.018, low - 0.03, low + 0.15, along, 0.004, 4)
    for x in (x0 - 0.02, x1):
        box(x, x + 0.02, y0 - 0.018, y1 + 0.018, low - 0.03, low + 0.15, up, 0.004, 4)
    for x in (x0 + 0.16, x1 - 0.16):
        tube([(x, y0 - 0.03, 0.075), (x, y1 + 0.03, 0.075)], 0.007, bronze, smooth=False)
        wheel(x, y0 - 0.034, 0.075)
        wheel(x, y1 + 0.034, 0.075)


def trees():
    for x, seed in ((-1.62, 4), (1.62, 11)):
        pot = [
            (0, 0),
            (0.15, 0),
            (0.156, 0.006),
            (0.17, 0.3),
            (0.168, 0.306),
            (0.15, 0.306),
            (0.146, 0.28),
            (0, 0.28),
        ]
        lathe(pot, stone("#d8d0c2", "#c9c0b0", "#e6dfd2", 0.6), (x, POT, 0))
        lathe([(0, 0.281), (0.146, 0.281)], mat("#33281f", 1), (x, POT, 0))
        for k in range(2):
            plants.tree(
                (x + 0.03 * k, POT, 0.27),
                1.5 + 0.12 * k,
                season,
                seed + 20 * k,
                pot=False,
                leaf=1.25,
                levels=4,
            )


def street():
    trees()
    pavement = ((-1.7, 1.7), (-0.75, -0.03))
    if season == "autumn":
        plants.fallen(pavement, 60)
    elif season == "spring":
        plants.fallen(pavement, 80, ("#f7dfe3", "#fbeff0"), (0.016, 0.014))
    elif season == "winter":
        white = snow()
        drift(white, -2.9, 2.9, -1.6, 0.01, -0.004, 0.034, 0.014, 0.02)
        drift(
            white,
            OPEN[0] + ROUND,
            OPEN[1] - ROUND,
            0.004,
            GLASS - 0.03,
            OPEN[2] - 0.001,
            0.016,
            0.005,
            0.03,
            5,
        )
        drift(white, -0.88, 0.88, -0.417, -0.401, 0.189, 0.009, 0.004, 0.008, 8)
        drift(white, -0.88, 0.88, -0.159, -0.143, 0.279, 0.011, 0.004, 0.008, 9)


def daylight():
    power = {"winter": 0.62, "spring": 0.5, "summer": 0.42, "autumn": 0.45}[season]
    world(power=power, hdr="courtyard.exr", turn=0.4)
    if season == "winter":
        return
    autumn = season == "autumn"
    warmth = (1, 0.74, 0.5) if autumn else (1, 0.89, 0.74)
    sun((0.62, 0.72, -0.6), {"summer": 5, "spring": 3.6, "autumn": 3.8}[season], 1.0, warmth)
    # Two trees that are not seen, for their shade on the stone.
    for at, tall, seed in (((-2.1, -1.9, 1.1), 2.1, 9), ((-1.2, -2.2, 1.9), 2.0, 15)):
        plants.tree(at, tall, "autumn" if autumn else "summer", seed, pot=False, leaf=2, levels=4)


def light():
    if NIGHT:
        world("#2b3c66", 0.5)
        area((-4, -6, 6), (0, 0, 1), 90, 4, col=(0.5, 0.64, 1))
    else:
        daylight()
    for x in (-1.0, 0, 1.0):  # small lamps in the soffit wash the display
        area(
            (x, 0.3, 2.3),
            (x, 0.5, 0.66),
            11,
            0.1,
            col=(1, 0.84, 0.62),
            spread=math.radians(80),
        )
    if NIGHT or season == "winter":  # lamps under the cornice graze the stone, where the sign hangs
        for x in (-1.32, -0.44, 0.44, 1.32):
            area(
                (x, -0.13, 2.5),
                (x, -0.02, 1.2),
                5 if NIGHT else 2.5,
                0.05,
                col=(1, 0.74, 0.46),
                spread=math.radians(95),
            )


if TWIGS:
    trees()
    world(power=1)
    S.render.film_transparent = True
    S.render.image_settings.color_mode = "RGBA"
else:
    facade()
    display()
    interior()
    cart()
    street()
    light()
if SIDES:
    shoot_sides(1 / WIDER, OVERLAP)
else:
    shoot()
