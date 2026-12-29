"""The greenhouse of the papers: young plants in a long bed, whose glass front shows their roots.

blender -b --factory-startup -P greenhouse.py -- OUT.png WIDTH HEIGHT SAMPLES bench|bed day|night
bench  the panes over the bed, for the list of the papers; its foot is the picture's foot
bed    the earth under the plants, for the roots that are missing; GROUND of the picture's height is over the earth.
       Greenhouse.ground of the app is where the wood over it ends, measured on the picture
Both are 2880x1800; the app has them as jpg, quality 86: GreenhouseDay, GreenhouseNight, BedDay, BedNight.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import plants
from mathutils import Vector
from studio import *

WIDE = 3.2  # metres of the picture
SIDE = 3.4  # the bed goes on beyond it on each side
TOP = 1.0  # the height of the earth
DEEP = -1.4  # and how far down it goes
GROUND = 0.26  # of the picture `bed`, from its top to the earth
BENCH = 0.93  # of the picture `bench`, the same
FRESH = ("#93b565", "#accb7e", "#76a457")
SEED = 11

# Where a plant stands, how far back, how tall, and what makes it differ from the others.
TALL = ((-1.60, 0.30, 0.95, 5), (1.62, 0.28, 1.05, 8))
YOUNG = (
    (-1.02, 0.36, 0.34, 3),
    (-0.34, 0.36, 0.30, 9),
    (0.34, 0.36, 0.34, 12),
    (1.02, 0.36, 0.31, 21),
)


def garden(is_night):
    """What is behind the whitened glass: light, and some green."""
    m = mat("#000000", 1, name="garden")
    _, l, b = nodes(m)
    greens = ("#18221c", "#1f2b24", "#28342d", "#303a35") if is_night else ("#b4cc98", "#d6e4c2", "#f0f3e4", "#fffdf6")
    far = noise(m, coords(m, (0.55, 1, 0.8)), 1.5, 2, 0.45, 0.4)
    l.new(ramp(m, far, list(zip((0.3, 0.45, 0.6, 0.8), greens))), b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 0.8 if is_night else 1.75
    o = mesh([(-6, 1.5, -1), (6, 1.5, -1), (6, 1.5, 5), (-6, 1.5, 5)], [(0, 1, 2, 3)], m)
    o.visible_shadow = False


def panes():
    steel = mat("#e9e8e3", 0.45)
    for i in range(-5, 6):
        x = i * 0.62 + 0.31
        box(x - 0.011, x + 0.011, 0.9, 0.95, 0.9, 5, steel)
    for z in (1.78, 2.62):
        box(-SIDE, SIDE, 0.895, 0.955, z - 0.013, z + 0.013, steel)


def earth():
    m = mat("#3a2c22", 1, name="earth")
    v = coords(m)
    _n, l, b = nodes(m)
    l.new(
        ramp(m, noise(m, v, 14, 10, 0.7), [(0.3, "#2a1f18"), (0.55, "#43332a"), (0.75, "#5a4637")]),
        b.inputs["Base Color"],
    )
    bump(m, noise(m, v, 60, 8, 0.7), 0.7, 0.01)
    return m


def bed(R):
    m = earth()
    box(-SIDE, SIDE, 0.0, 0.75, DEEP, TOP - 0.03, m, 0)
    across, back = 220, 26
    top = [
        (
            -SIDE + 2 * SIDE * i / across,
            0.75 * j / back,
            TOP - 0.032 + R.uniform(0, 0.012) + 0.008 * math.sin(i * 0.4 + j),
        )
        for j in range(back + 1)
        for i in range(across + 1)
    ]
    row = across + 1
    mesh(
        top,
        [
            (j * row + i, j * row + i + 1, (j + 1) * row + i + 1, (j + 1) * row + i)
            for j in range(back)
            for i in range(across)
        ],
        m,
        smooth=True,
    )
    stones = [mat(c, 0.9) for c in ("#6b5d50", "#7d6e5f", "#584b40")]
    for _ in range(130):
        r = R.uniform(0.003, 0.010)
        bpy.ops.mesh.primitive_ico_sphere_add(
            subdivisions=2, radius=r, location=(R.uniform(-2, 2), 0, R.uniform(-0.6, 0.9))
        )
        o = bpy.context.object
        o.scale = (R.uniform(0.8, 1.5), 0.35, R.uniform(0.7, 1))
        o.data.materials.append(R.choice(stones))
    wood = oak("x", ("#b08a60", "#c6a47c", "#d8ba94"))
    box(-SIDE, SIDE, -0.035, -0.012, TOP - 0.035, TOP + 0.012, wood, 0.003)


def root(R, m, at, way, long, thick, more):
    pts, q, e = [at], at.copy(), way.copy()
    for _ in range(5):
        e = (e + Vector((R.gauss(0, 0.28), 0, R.gauss(-0.08, 0.10)))).normalized()
        q = q + e * long / 5
        pts.append(q.copy())
    # Flat against the glass, thinner to its end.
    o = tube([(p.x, -0.002, p.z) for p in pts], thick, m)
    for i, b in enumerate(o.data.splines[0].bezier_points):
        b.radius = 1 - 0.55 * i / len(pts)
    if not more:
        return
    for _ in range(3):
        aside = R.choice((-1, 1)) * R.uniform(0.4, 1.1)
        root(
            R,
            m,
            R.choice(pts[1:]),
            (e + Vector((aside, 0, -0.2))).normalized(),
            long * R.uniform(0.5, 0.75),
            thick * 0.52,
            more - 1,
        )


def grow(R):
    # The tree of the shop's street has the colours of its season; these are young.
    leaf, colours = plants.leafmat, iter(FRESH * (len(TALL) + len(YOUNG)))
    plants.leafmat = lambda _col, trans=0.45: leaf(next(colours), trans=trans)
    for x, y, h, seed in TALL:
        plants.tree((x, y, TOP - 0.03), h, "summer", seed, pot=False, leaf=1.35)
    for x, y, h, seed in YOUNG:
        plants.tree((x, y, TOP - 0.03), h, "summer", seed, pot=False, leaf=0.95, levels=2, scale=0.95)
    plants.leafmat = leaf
    pale = mat("#cdb994", 0.8)
    for x, *_ in TALL + YOUNG:
        for a in (-1.5, -0.5, 0.3, 1.4):
            way = Vector((a, 0, -1)).normalized()
            root(R, pale, Vector((x + a * 0.05, 0, TOP - 0.04)), way, R.uniform(0.20, 0.30), 0.0046, 3)


def light(is_night):
    if is_night:
        area((-1.1, -1.6, 2.7), (-0.3, 0.3, 1.0), 42, 0.9, 0.9, (1, 0.74, 0.48))
        area((0, -3.0, 3.0), (0, 0, 0.2), 80, 5, 3, (1, 0.80, 0.60))
        world("#2a3038", 0.6)
    else:
        sun((0.55, 0.75, -0.95), 2.6, 1.2)
        area((0, -3.0, 3.6), (0, 0, 0.8), 120, 5, 2, (1, 0.97, 0.92))
        area((0, 1.3, 3.2), (0, 0.2, 1), 60, 5, 1, (0.97, 1, 0.95))
        world("#f3f4ee", 0.55)


def main(out, width, height, samples, view, hour):
    is_night = hour == "night"
    start(out, width, height, samples, exposure=0.15)
    R = random.Random(SEED)
    garden(is_night)
    panes()
    bed(R)
    grow(R)
    light(is_night)
    tall = WIDE * height / width
    over = {"bench": BENCH, "bed": GROUND}[view] * tall
    front(WIDE, 0, TOP + over - tall / 2, 1.35)
    shoot()


if __name__ == "__main__":
    out, width, height, samples, view, hour = sys.argv[sys.argv.index("--") + 1 :]
    main(out, int(width), int(height), int(samples), view, hour)
