"""The furniture of the house: the study's desk, its tray and drawer, a drawer of the card
catalogue, the splash and the guide.

blender -b --factory-startup -P household.py -- OUT.png WIDTH HEIGHT SAMPLES desk|tray|drawer|file|splash|guide|topic [night|COVER...]
The app lays its own papers, titles and books on these, so nothing here carries a word but the books.
"""

import math
import os
import random
import sys
from itertools import pairwise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import plants
import shopfit as fit
from studio import *

TABLE = ("#7a5234", "#946746", "#ad7d57")


def leather(color="#33443b"):
    """Vegetable-tanned leather: a pebbled grain and a few clouds where hands have polished it."""
    m = mat(color, 0.5, name="leather", Coat_Weight=0.12, Coat_Roughness=0.4)
    n, l, b = nodes(m)
    v = coords(m)
    l.new(
        ramp(m, noise(m, v, 3.2, 8, 0.6, 0.6), [(0.3, "#2b3a32"), (0.55, color), (0.75, "#3f5247")]),
        b.inputs["Base Color"],
    )
    cells = n.new("ShaderNodeTexVoronoi")
    cells.inputs["Scale"].default_value = 420
    l.new(v, cells.inputs["Vector"])
    bump(m, cells.outputs["Distance"], 0.32, 0.0007, bump(m, noise(m, v, 900, 4), 0.2, 0.0004))
    return m


def flat(outline, z0, z1, m, bevel):
    """A shape cut from a sheet and laid on the table."""
    return laid(fit.slab([outline], z0, z1, m, bevel), (z0 + z1) / 2)


def laid(o, z):
    """Turns an upright slab to lie on the table, its middle at the height z."""
    o.rotation_euler, o.location = (0, 0, 0), (0, 0, z)
    return o


def stitches(x0, x1, y0, y1, radius, z, thread):
    line = fit.rounded(x0, x1, y0, y1, radius, 12, radius)
    line = [*line, line[0]]
    step, gap, carry = 0.0052, 0.0026, 0.0
    for (ax, ay), (bx, by) in pairwise(line):
        long = math.hypot(bx - ax, by - ay)
        if not long:
            continue
        ux, uy, at = (bx - ax) / long, (by - ay) / long, carry
        while at + step < long:
            tube(
                [(ax + ux * at, ay + uy * at, z), (ax + ux * (at + step), ay + uy * (at + step), z)],
                0.00055,
                thread,
                smooth=False,
            )
            at += step + gap
        carry = max(0.0, at - long)


def table_top(width=1.5, depth=1.0, planks=4):
    """Wide boards glued edge to edge, each cut from another part of the tree."""
    R, tall = random.Random(4), 2 * depth / planks
    boards = []
    for k in range(planks):
        y = -depth + k * tall
        board = box(-width, width, y, y + tall - 0.0004, -0.04, 0, oak("x", TABLE, 0.36), 0.0005)
        for piece in board.data.materials[0].node_tree.nodes:
            if piece.type == "MAPPING":
                piece.inputs["Scale"].default_value = [2.4 * k for k in piece.inputs["Scale"].default_value]
                piece.inputs["Location"].default_value = (
                    R.uniform(-9, 9),
                    R.uniform(-9, 9),
                    R.uniform(-9, 9),
                )
        boards.append(board)
    return boards


def window_shade(y=1.35):
    """The wall and the panes the sun comes through; only their shade is seen."""
    panes = [fit.rounded(x, x + 0.86, 0.35, 2.1, 0.18, below=0.18) for x in (-2.0, -1.02, -0.04)]
    fit.slab(
        [fit.rectangle(-6, 6, -1, 5), *panes], y, y + 0.05, mat("#d8d0c4", 0.9), 0
    ).visible_camera = False
    for at, tall, seed in (((-1.7, y + 0.5, 0.3), 1.7, 11), ((-0.5, y + 0.7, 0.5), 1.6, 15)):
        plants.tree(at, tall, "summer", seed, pot=False, leaf=1.5, levels=4)


def desk(night):
    above(1.62, 0, 0, 4)
    table_top()
    # The pad ends before the trays, which stand on the wood at the right.
    x0, x1, y0, y1 = -0.772, 0.588, -0.5, 0.5
    flat(fit.rounded(x0, x1, y0, y1, 0.035, 20, 0.035), 0, 0.0035, leather(), 0.0012)
    stitches(x0 + 0.009, x1 - 0.009, y0 + 0.009, y1 - 0.009, 0.026, 0.0037, mat("#c9b48a", 0.8))
    if night:
        world("#4c5f8c", 0.3)
        area((-0.75, 0.75, 0.95), (-0.12, 0.02, 0), 13, 0.16, col=(1, 0.8, 0.56), spread=math.radians(130))
        area((0.95, 0.3, 1.3), (0.6, 0, 0), 4, 0.3, col=(1, 0.75, 0.47))
        return
    window_shade()
    world("#eef2f8", 0.62)
    area((-0.6, 1.2, 1.3), (0, 0, 0), 14, 1.6, 0.8, (0.96, 0.98, 1))
    sun((0.34, -0.72, -0.6), 4.2, 1.4, fit.DAY)


def tray():
    above(0.34, 0, 0, 4)
    box(-1, 1, -1, 1, -0.04, 0, mat("#946746"), 0).is_shadow_catcher = True
    bpy.context.scene.render.film_transparent = True
    bpy.context.scene.render.image_settings.color_mode = "RGBA"
    x, y, side, high = 0.088, 0.118, 0.007, 0.03
    outer = fit.rounded(-x, x, -y, y, 0.016, 16, 0.016)
    inner = fit.rounded(-x + side, x - side, -y + side, y - side, 0.010, 16, 0.010)
    laid(fit.slab([outer, inner], 0, high, oak("y", TABLE, 0.36), 0.0012), high / 2)
    flat(outer, 0.0003, 0.004, oak("y", TABLE, 0.4), 0.0008)
    felt = mat("#d9c6a3", 1, Sheen_Weight=0.4)
    bump(felt, noise(felt, coords(felt), 900, 4), 0.4, 0.0005)
    flat(inner, 0.004, 0.0052, felt, 0)
    world("#eef2f8", 0.55)
    area((-0.9, 1.1, 1.4), (0, 0, 0), 26, 0.7, col=(1, 0.95, 0.87))


def pull(x, brass):
    """A brass bar on two feet."""
    tube([(x - 0.05, -0.019, 0), (x + 0.05, -0.019, 0)], 0.0036, brass, smooth=False)
    for foot in (x - 0.038, x + 0.038):
        tube([(foot, -0.019, 0), (foot, 0, 0)], 0.0026, brass, smooth=False)


def drawer():
    front(1.196, 0, 0, 0.3, 8)
    box(-0.6, 0.6, 0, 0.018, -0.061, 0.061, oak("x", fit.WALNUT, 0.36), 0.0022, 4)
    for x in (-0.36, 0.36):
        pull(x, fit.metal())
    world("#f3efe8", 0.55)
    area((-1.4, -2.2, 2.2), (0, 0, 0), 62, 1.0, col=(1, 0.94, 0.84))


def file():
    """A drawer of the card catalogue: a brass frame that holds a card, and a knob under it."""
    wide, tall, brass = 0.18, 0.06, fit.metal()
    front(wide - 0.0012, 0, 0, 0.05, 2)
    box(
        -wide / 2,
        wide / 2,
        0,
        0.012,
        -tall / 2,
        tall / 2,
        oak("x", fit.WALNUT, 0.36),
        0.0014,
        4,
    )
    # FileDrawer.swift writes on the card: its rectangle goes with these.
    x, low, high, rim = 0.076, -0.0115, 0.0235, 0.0013
    outer = fit.rounded(-x, x, low, high, 0.003, 10, 0.003)
    inner = fit.rounded(-x + rim, x - rim, low + rim, high - rim, 0.0014, 8, 0.0014)
    fit.slab([outer, inner], -0.0021, 0.0004, brass, 0.0006)
    fit.slab([inner], -0.0006, 0.0002, mat("#fdf3df", 0.9, name="card"), 0)
    profile = [
        (0, 0.0125),
        (0.0022, 0.0122),
        (0.0038, 0.0106),
        (0.0041, 0.0088),
        (0.0033, 0.0068),
        (0.0019, 0.0055),
    ]
    knob = lathe(
        [*profile, (0.0019, 0.0014), (0.0034, 0.0009), (0.0036, 0)][::-1],
        brass,
        (0, 0, -0.0205),
    )
    knob.rotation_euler = (math.pi / 2, 0, 0)
    world("#f3efe8", 0.42)
    # A long lamp above gives the brass its bright line; the room behind the camera stays dim.
    area((-0.12, -0.34, 0.42), (0, 0, 0), 3.4, 0.5, 0.12, (1, 0.94, 0.84))


def wall_of_shelves(width, bays, seed, faces=0.22):
    fit.shelving((-width / 2, 0, 0), 0, width, bays, fit.LEVELS, seed=seed, faces=faces)


def splash():
    """The library's own arch, with lit shelves on either side and one table in front."""
    front(3.9, 0, 1.4, 1.4, 5.0, 2.0, 5)
    walnut = oak("y", fit.WALNUT, 0.42)  # a slab stands on its own y
    box(-6, 6, -6, 8, -0.1, 0, oak("x", ("#8c6748", "#a27b58", "#b8916b"), 0.28), 0)
    half = 0.82
    curve = [(half * math.cos(math.pi * i / 64), 1.24 + half * math.sin(math.pi * i / 64)) for i in range(65)]
    edge = [(1.02, 0), (1.02, 2.9), (-1.02, 2.9), (-1.02, 0), (-half, 0), *reversed(curve), (half, 0)]
    fit.slab([edge], -0.03, 0.34, walnut, 0.004)
    for x, seed in ((-4.02, 5), (1.02, 6)):
        fit.shelving((x, 0, 0), 0, 3.0, 3, fit.LEVELS, seed=seed, faces=0.24)
    fit.shelving((-1.6, 2.5, 0), 0, 3.2, 3, fit.LEVELS, seed=8, faces=0.34)
    brass = fit.metal()
    for x in (-1.5, 0, 1.5):
        fit.globe((x, -0.55 if x else 1.2, 1.98), 0.105, 2.4, brass, 4)
        area(
            (x, -0.55 if x else 1.2, 1.8),
            (x, 0 if x else 2.4, 0),
            9,
            0.25,
            col=(1, 0.8, 0.56),
            spread=math.radians(110),
        )
    fit.table(-0.62, 0.62, -0.75, -0.1, 0.84, 23)
    world("#f0e7da", 0.28)
    area((-2.5, -4, 3.4), (0, 0, 1.2), 120, 2.4, col=(1, 0.93, 0.83))


def guide():
    """One long lit wall, wide enough for any window: books, and lamps that hang before them."""
    front(5.4, 0, 1.4, 1.4, 6.0, 1.6, 6)
    wall_of_shelves(8.0, 9, 14, 0.26)
    brass = fit.metal()
    for x in (-2.0, -1.0, 0, 1.0, 2.0):
        fit.globe((x, -0.9, 1.72), 0.09, 2.3, brass, 4)
    world("#f0e7da", 0.3)
    area((-2.5, -4, 3.2), (0, 0, 1.4), 150, 3, col=(1, 0.93, 0.83))


def topic(covers):
    """Three books on one subject, their faces to the reader, on one lit shelf."""
    front(1.0, 0, 0.195, 0.32, 5)
    walnut = oak("x", fit.WALNUT, 0.42)
    box(-1, 1, 0.24, 0.26, -0.4, 0.6, walnut, 0)
    # The upper board ends behind its lip: two faces in one plane come out black.
    for z, edge in ((0, -0.05), (0.42, -0.03)):
        box(-1, 1, edge, 0.24, z - 0.026, z, walnut, 0.002)
    box(-1, 1, -0.05, -0.03, 0.36, 0.7, walnut, 0.002)  # the lip that hides the light
    box(-1, 1, 0.0, 0.02, 0.386, 0.393, fit.glow(fit.WARM, 30), 0)
    tall = (0.31, 0.275, 0.295)
    wide = [
        h * size(COV / f"{name}.jpg")[0] / size(COV / f"{name}.jpg")[1]
        for name, h in zip(covers, tall, strict=True)
    ]
    gap = 0.045
    x = -(sum(wide) + gap * (len(wide) - 1)) / 2
    for name, h, w in zip(covers, tall, wide, strict=True):
        book(COV / f"{name}.jpg", h, 0.028, loc=(x + w / 2, 0.05, 0.001), lean=0.07)
        x += w + gap
    world("#f0e7da", 0.45)
    area((-1.2, -2.4, 1.4), (0, 0, 0.15), 52, 0.8, col=(1, 0.94, 0.85))


EXPOSURE = {
    "desk": 0.0,
    "tray": 0.1,
    "drawer": 0.35,
    "file": 0.35,
    "splash": 0.35,
    "guide": 0.25,
    "topic": 0.2,
}

if __name__ == "__main__":
    asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(asked) < 5 or asked[4] not in EXPOSURE:
        raise SystemExit(__doc__)
    out, W, H, spp, what, *more = asked
    if (more not in ([], ["night"])) if what == "desk" else len(more) != (3 if what == "topic" else 0):
        raise SystemExit(__doc__)
    start(out, int(W), int(H), int(spp), EXPOSURE[what]).cycles.sample_clamp_indirect = 4
    if what == "desk":
        desk("night" in more)
    elif what == "topic":
        topic(more)
    else:
        {"tray": tray, "drawer": drawer, "file": file, "splash": splash, "guide": guide}[what]()
    shoot()
