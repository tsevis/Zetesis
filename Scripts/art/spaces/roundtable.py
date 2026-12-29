"""The round table from above, where a book meets its company: with nothing on it, for the app lays the books.

blender -b --factory-startup --python-exit-code 1 -P roundtable.py -- OUT WIDTH SAMPLES day|night
The table stands in the middle of the picture. TABLE, WIDE and HIGH are also in RoundTable.swift, which lays books
by them.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import reading
from studio import *

TABLE = 1.8  # metres across
WIDE, HIGH = 4.68, 3.12  # metres of the floor in the picture
TOP = 0.74
WEDGES, RIM = 16, 0.028
SEATS = 8
WALNUT = ("#5d3b26", "#744a30", "#8a5b3c")


def veneer(tone, seed):
    """Oak whose grain runs along its own x, no two leaves cut from one place."""
    m = oak("x", tone, 0.36)
    for node in m.node_tree.nodes:
        if node.type == "MAPPING":
            node.inputs["Location"].default_value = (seed * 1.7, seed * 2.3, seed * 0.9)
    return m


def table():
    """Leaves of oak that meet in the middle, held by a rim of walnut, on one foot."""
    inner, step = TABLE / 2 - RIM, 2 * math.pi / WEDGES
    tones = ("#b9946c", "#c6a27a", "#d1b088"), ("#b58f67", "#c29d75", "#cdab83")
    for k in range(WEDGES):
        rim = [
            (inner * math.cos(a), inner * math.sin(a), 0) for a in (step * (i / 12 - 0.5) for i in range(13))
        ]
        leaf = mesh([(0, 0, 0), *rim], [tuple(range(14))], veneer(tones[k % 2], k + 1))
        leaf.location, leaf.rotation_euler = (0, 0, TOP), (0, 0, k * step)
    r = TABLE / 2
    edge = [(inner, 0.0), (r - 0.006, 0.0), (r, -0.006), (r, -0.03), (r - 0.02, -0.036), (0, -0.036)]
    lathe(edge, oak("x", WALNUT, 0.32), (0, 0, TOP), 256)
    lathe([(0.09, 0), (0.09, TOP - 0.04)], oak("z", WALNUT), (0, 0, 0), 48)


def chair(turn, leather):
    """A round seat with a bent back, drawn up to the table."""
    away = TABLE / 2 + 0.17
    root = empty((away * math.cos(turn), away * math.sin(turn), 0), (0, 0, turn))
    seat = [(0, 0.475), (0.15, 0.473), (0.195, 0.462), (0.21, 0.44), (0.205, 0.42), (0, 0.42)]
    parts = [lathe(seat, leather, (0, 0, 0), 96)]
    wood = oak("z", WALNUT, 0.34)
    bend = [math.radians(-82 + 164 * i / 40) for i in range(41)]
    for high in (0.60, 0.635, 0.67):
        parts.append(tube([(0.225 * math.cos(a), 0.235 * math.sin(a), high) for a in bend], 0.017, wood))
    for a in (-1.35, -0.5, 0.5, 1.35):
        x, y = 0.225 * math.cos(a), 0.235 * math.sin(a)
        parts.append(tube([(x, y, 0.0), (x, y, 0.67)], 0.012, wood))
    for part in parts:
        part.parent = root


def rug(night):
    wool = mat("#8f8a78" if night else "#a7a593", 1, name="wool")
    _n, l, b = nodes(wool)
    v = coords(wool)
    tones = [(0.3, "#8d8b78"), (0.5, "#9d9b88"), (0.7, "#aba996")]
    l.new(ramp(wool, noise(wool, v, 3.2, 8, 0.6), tones), b.inputs["Base Color"])
    bump(wool, noise(wool, v, 240, 4, 0.8), 0.6, 0.004)
    lathe([(0, 0.012), (1.63, 0.012), (1.642, 0.008), (1.645, 0)], wool, (0, 0, 0), 256)
    lathe([(1.545, 0.0125), (1.572, 0.0125)], mat("#6b5a45", 1, name="hem"), (0, 0, 0), 256)


def light(night):
    if night:
        world("#c9b7a4", 0.10)
        # The shaded lamp that hangs over the table is out of the picture; its light is not.
        lamp = area((0, 0, 3.1), (0, 0, 0), 34, 0.55, col=(1, 0.80, 0.58), spread=math.radians(100))
        lamp.data.shape = "DISK"
        lamp.visible_glossy = False
        area((-3.2, 2.2, 2.6), (0, 0, 0.5), 16, 1.2, col=(1, 0.76, 0.52))
        return
    world("#f7f2ea", 0.62)
    area((-3.4, 2.6, 3.4), (0, 0, TOP), 150, 1.6, 1.2, col=(1, 0.95, 0.87))
    area((3.6, -2.4, 3.6), (0, 0, TOP), 28, 3, col=(0.92, 0.96, 1))


def main(out, width, samples, is_night):
    start(out, width, round(width * HIGH / WIDE), samples, 0.1 if is_night else 0.5, "AgX - Base Contrast")
    box(-4, 4, -4, 4, -0.04, 0, reading.boards(("#8d6a4b", "#9c7855", "#ac8762"), 0.4, 0.17), 0)
    rug(is_night)
    table()
    leather = mat("#7a4a2c", 0.46, name="leather")
    bump(leather, noise(leather, coords(leather), 130, 4), 0.25, 0.0008)
    for k in range(SEATS):
        chair((k + 0.5) * 2 * math.pi / SEATS, leather)
    light(is_night)
    above(WIDE, 0, 0, 9)
    shoot()


if __name__ == "__main__":
    out, width, samples, hour = sys.argv[sys.argv.index("--") + 1 :]
    main(out, int(width), int(samples), hour == "night")
