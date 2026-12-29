"""What passes by on the way from one room to the next, and the card catalogue that holds the settings.

blender -b --factory-startup --python-exit-code 1 -P passages.py -- OUT WIDTH HEIGHT SAMPLES PIECE
door       the wall between two rooms with the casings of its two doors, 0.832 x 3.2 m
roof       the parapet over the rooms, against the night, 4 x 0.8 m, transparent above
storey     the floor of one storey and the ceiling of the one under it, 4 x 0.5 m
catalogue  an ash cabinet, two drawers across and three down, 1.0 x 1.2 m, transparent
drawer     one of its drawers pulled out, 0.5 x 0.42 m, transparent
The app draws a metre of the last two as 360 points (CatalogueSize).
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import hallparts as part
import shopfit as fit
import walls
from studio import (
    ASH,
    SMOKED,
    area,
    box,
    front,
    lathe,
    mat,
    shoot,
    start,
    steel,
    stone,
    tube,
    world,
)

WIDE, TALL = 0.36, 0.27  # a drawer of the catalogue
ACROSS, DOWN, FOOT = 2, 3, 0.17


def soft_light(power=120):
    world("#f6f3ee", 0.8)
    area((-2.4, -3.6, 3.4), (0, 0, 1), power, 1.6, col=(1, 0.969, 0.923))


def casing(x, side, wood):
    """The moulded frame round a door, its opening on the `side` of x."""
    for near, far, out in ((0, 0.03, 0.05), (0.03, 0.085, 0.035), (0.085, 0.12, 0.06), (0.12, 0.135, 0.03)):
        a, b = sorted((x + side * -near, x + side * -far))
        box(a, b, -out, 0.02, -0.3, 4, wood, 0.005, 4)
    a, b = sorted((x, x + side * 0.04))
    box(a, b, -0.02, 0.4, -0.3, 4, wood, 0.002)


def door():
    front(0.832, 0, 1.6, 1.6, 9).sensor_fit = "HORIZONTAL"
    wood = part.wood("z", SMOKED)
    box(-0.4, 0.4, 0, 0.1, -1, 5, walls.limewash(False), 0)
    for side in (-1, 1):
        casing(side * 0.376, side, wood)
    box(-0.25, 0.25, -0.016, 0, -0.3, 0.16, wood, 0.004)
    metal = steel()
    lathe(
        [(0, 0), (0.045, 0), (0.045, 0.008), (0.03, 0.014), (0, 0.016)], metal, (0, 0, 1.98)
    ).rotation_euler = (math.pi / 2, 0, 0)
    tube([(0, 0, 1.98), (0, -0.09, 1.97), (0, -0.13, 2.02)], 0.007, metal)
    fit.globe((0, -0.13, 2.13), 0.075, 1.6, metal, 2.2)
    area((0, -0.4, 2.13), (0, 0, 2.0), 3, 0.15, col=(1, 0.892, 0.775))
    soft_light(150)


def baluster(m, x):
    outline = (
        (0.034, 0),
        (0.034, 0.03),
        (0.02, 0.045),
        (0.036, 0.11),
        (0.03, 0.17),
        (0.017, 0.27),
        (0.017, 0.3),
        (0.034, 0.315),
        (0.034, 0.34),
    )
    lathe(list(outline), m, (x, -0.1, 0.36), 40)


def roof():
    walls.clear()
    front(4, 0, 0.4, 0.4, 9)
    pale = stone("#cfcbc4", "#b8b4ac", "#e0ddd7")
    for out, low, high in (
        (0, -0.2, 0.1),
        (0.05, 0.1, 0.13),
        (0.09, 0.13, 0.2),
        (0.16, 0.2, 0.23),
        (0.2, 0.23, 0.29),
        (0.17, 0.29, 0.36),
    ):
        box(-3, 3, -out, 0.3, low, high, pale, 0.006, 4)
    for i in range(-24, 25):
        box(i / 10 - 0.03, i / 10 + 0.03, -0.12, 0, 0.14, 0.2, pale, 0.004)
    box(-3, 3, -0.16, -0.03, 0.7, 0.76, pale, 0.008, 4)
    for i in range(-2, 3):
        box(i - 0.07, i + 0.07, -0.17, -0.02, 0.36, 0.7, pale, 0.008, 4)
        for k in range(1, 8):
            baluster(pale, i + 0.07 + k * 0.86 / 8)
    world("#aebbd6", 0.55)
    area((-2.4, -3.6, 3.4), (0, 0, 0.4), 130, 1.6, col=(1, 0.955, 0.901))


def storey():
    front(4, 0, 0.25, 0.25, 9)
    wood, pale = part.wood("x", ASH), mat("#e9e6e0", 0.85, name="ceiling")
    box(-3, 3, -0.06, 0.3, 0.38, 0.5, wood, 0.004)
    box(-3, 3, -0.075, 0.3, 0.35, 0.38, wood, 0.006, 4)
    box(-3, 3, 0, 0.3, 0.16, 0.35, stone(), 0.002)
    for out, low, high in ((0.1, 0, 0.05), (0.07, 0.05, 0.08), (0.04, 0.08, 0.13), (0.06, 0.13, 0.16)):
        box(-3, 3, -out, 0.3, low, high, pale, 0.006, 4)
    soft_light(130)


def drawer_front(x, z, y, wood, metal, card):
    """Its middle at x, z; a steel holder with an empty card, and the pull under it."""
    box(
        x - WIDE / 2 + 0.004,
        x + WIDE / 2 - 0.004,
        y,
        y + 0.03,
        z - TALL / 2 + 0.004,
        z + TALL / 2 - 0.004,
        wood,
        0.006,
        5,
    )
    up = z + 0.035
    box(x - 0.145, x + 0.145, y - 0.006, y, up - 0.055, up + 0.055, metal, 0.004, 4)
    box(x - 0.134, x + 0.134, y - 0.0085, y, up - 0.044, up + 0.044, card, 0.001)
    for side in (-1, 1):
        o = lathe(
            [(0, 0), (0.005, 0), (0.004, 0.003), (0, 0.0035)],
            steel(),
            (x + side * 0.1395, y - 0.006, up),
            20,
        )
        o.rotation_euler = (math.pi / 2, 0, 0)
    low = z - 0.075
    tube(
        [
            (x - 0.045, y, low),
            (x - 0.034, y - 0.032, low - 0.012),
            (x + 0.034, y - 0.032, low - 0.012),
            (x + 0.045, y, low),
        ],
        0.0065,
        metal,
    )


def ash_and_steel():
    return part.wood("x", ASH, 0.42), steel(), mat("#f1ede5", 0.92, name="card")


def catalogue():
    walls.clear()
    front(1.0, 0, 0.56, 0.8, 9).sensor_fit = "HORIZONTAL"
    wood, metal, card = ash_and_steel()
    upright, half = part.wood("z", ASH, 0.42, 2), WIDE * ACROSS / 2
    top = FOOT + TALL * DOWN
    walls.catcher(-9, 9, 0.47, 0.5, -3, 4)
    walls.catcher(-9, 9, -5, 0.5, -0.05, 0)
    box(-half, half, 0.012, 0.44, FOOT, top, part.wood("z", ("#8d8985", "#9b9793", "#a9a5a1"), 0.6), 0)
    for side in (-1, 1):
        a, b = sorted((side * half, side * (half + 0.028)))
        box(a, b, -0.012, 0.44, FOOT, top, upright, 0.004)
        for y in (0.02, 0.39):
            a, b = sorted((side * (half - 0.03), side * (half + 0.02)))
            box(a, b, y, y + 0.045, 0, FOOT - 0.04, upright, 0.004)
    box(-half - 0.028, half + 0.028, -0.012, 0.44, FOOT - 0.04, FOOT, wood, 0.004)
    box(-half - 0.05, half + 0.05, -0.04, 0.45, top, top + 0.03, wood, 0.007, 5)
    for i in range(ACROSS):
        for j in range(DOWN):
            each = part.wood("x", ASH, 0.42, 3 + i + 2 * j)
            drawer_front(-half + (i + 0.5) * WIDE, top - (j + 0.5) * TALL, -0.004, each, metal, card)
    soft_light()


def drawer():
    walls.clear()
    front(0.5, 0, 0, 0.12, 9)
    wood, metal, card = ash_and_steel()
    walls.catcher(-3, 3, 0, 0.02, -3, 3)
    box(-WIDE / 2 + 0.02, WIDE / 2 - 0.02, -0.16, 0, -TALL / 2 + 0.03, TALL / 2 - 0.03, wood, 0.002)
    drawer_front(0, 0, -0.19, wood, metal, card)
    world("#f6f3ee", 0.8)
    area((-0.7, -2.6, 2.4), (0, 0, 0), 60, 1.6, col=(1, 0.969, 0.923))


PIECES = {"door": door, "roof": roof, "storey": storey, "catalogue": catalogue, "drawer": drawer}

if __name__ == "__main__":
    asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(asked) != 5 or asked[4] not in PIECES:
        raise SystemExit(__doc__)
    out, W, H, spp, what = asked
    start(out, int(W), int(H), int(spp), 0.2)
    PIECES[what]()
    shoot()
