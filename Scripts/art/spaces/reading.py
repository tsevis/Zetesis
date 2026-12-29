"""The places round an open book: five rooms of the same house as the shop, in limestone, walnut and brass.

blender -b --factory-startup -P reading.py -- OUT.png WIDTH HEIGHT SAMPLES library|room|evening|garden|beach
The page covers the middle, so what is worth seeing stands at the sides and above.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import plants
import shopfit as fit
from mathutils import Vector
from mathutils import noise as N
from studio import *

QUARTER = math.pi / 2
FAR = 60


def boards(tone, rough=0.34, across=0.16):
    """A floor of long boards that run away from the viewer, no two of one tone."""
    m = oak("y", tone, rough)
    n, l, b = nodes(m)
    laid = coords(m, rot=(0, 0, QUARTER))
    brick = n.new("ShaderNodeTexBrick")
    for key, value in (
        ("Scale", 1),
        ("Brick Width", 2.1),
        ("Row Height", across),
        ("Mortar Size", 0.0012),
        ("Mortar Smooth", 0.1),
    ):
        brick.inputs[key].default_value = value
    brick.offset = 0.37
    for key, color in (("Color1", "#ffffff"), ("Color2", "#c9b9a6"), ("Mortar", "#4a3a2c")):
        brick.inputs[key].default_value = lin(color)
    l.new(laid, brick.inputs["Vector"])
    mix = n.new("ShaderNodeMix")
    mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
    mix.inputs["Factor"].default_value = 1
    l.new(b.inputs["Base Color"].links[0].from_socket, mix.inputs[6])
    l.new(brick.outputs["Color"], mix.inputs[7])
    l.new(mix.outputs[2], b.inputs["Base Color"])
    return m


def pierced(x0, x1, z1, y, thick, openings, m):
    """An upright wall with openings in it, each a list of points."""
    return fit.slab([fit.rectangle(x0, x1, 0, z1), *openings], y, y + thick, m, 0.006)


def arch(cx, half, spring, foot=0.0):
    curve = [
        (cx + half * math.cos(math.pi * i / 48), spring + half * math.sin(math.pi * i / 48))
        for i in range(49)
    ]
    return [(cx - half, foot), (cx + half, foot), *curve]


def pane(opening, y, bar=0.03):
    """A thin bronze frame in a rounded opening, without mullions."""
    bronze = mat("#2c2621", 0.36, 0.85, name="bronze")
    x0, x1, z0, z1, r = opening
    fit.slab(
        [fit.rounded(x0, x1, z0, z1, r), fit.rounded(x0 + bar, x1 - bar, z0 + bar, z1 - bar, r - bar)],
        y,
        y + 0.06,
        bronze,
        0.002,
    )
    fit.slab(
        [fit.rounded(x0 + 0.005, x1 - 0.005, z0 + 0.005, z1 - 0.005, r)],
        y + 0.02,
        y + 0.03,
        glass(refl=0.12),
        0.0005,
    )


def sky(height, turn, power, disc=False):
    w = bpy.data.worlds.new("w")
    bpy.context.scene.world = w
    w.use_nodes = True
    t = w.node_tree.nodes.new("ShaderNodeTexSky")
    t.sun_elevation, t.sun_rotation, t.sun_disc = math.radians(height), math.radians(turn), disc
    back = w.node_tree.nodes["Background"]
    w.node_tree.links.new(t.outputs[0], back.inputs[0])
    back.inputs[1].default_value = power


def potted(x, y, height, seed, leaf=1.4):
    pot = [
        (0, 0),
        (0.17, 0),
        (0.18, 0.008),
        (0.2, 0.36),
        (0.198, 0.366),
        (0.176, 0.366),
        (0.172, 0.33),
        (0, 0.33),
    ]
    lathe(pot, stone("#d8d0c2", "#c9c0b0", "#e6dfd2", 0.6), (x, y, 0))
    lathe([(0, 0.331), (0.172, 0.331)], mat("#33281f", 1), (x, y, 0))
    for k in range(2):
        plants.tree(
            (x + 0.03 * k, y, 0.32), height + 0.1 * k, "summer", seed + 20 * k, pot=False, leaf=leaf, levels=4
        )


def armchair(x, y, turn, cloth="#cdbfa8"):
    e = empty((x, y, 0), (0, 0, turn))
    f = mat(cloth, 0.95, Sheen_Weight=0.5)
    bump(f, noise(f, coords(f), 700, 3), 0.4, 0.001)
    wood = oak("z", fit.WALNUT, 0.4)
    for size_, lean in (
        ((-0.36, 0.36, -0.36, 0.36, 0.27, 0.43), 0),
        ((-0.36, 0.36, 0.26, 0.42, 0.36, 0.94), -0.2),
    ):
        box(*size_, f, 0.06, 6, e).rotation_euler = (lean, 0, 0)
    for sx in (-0.4, 0.4):
        for sy in (-0.34, 0.36):
            box(sx - 0.017, sx + 0.017, sy - 0.017, sy + 0.017, 0, 0.6, wood, 0.008, 4, e)
        box(sx - 0.026, sx + 0.026, -0.39, 0.41, 0.6, 0.626, oak("y", fit.WALNUT, 0.4), 0.01, 4, e)


def rug(x0, x1, y0, y1, color="#e2d9c9"):
    m = mat(color, 1, Sheen_Weight=0.5)
    bump(m, noise(m, coords(m), 260, 4), 0.8, 0.004)
    box(x0, x1, y0, y1, 0, 0.014, m, 0.005)


def side_table(x, y):
    brass = fit.metal()
    lathe(
        [(0, 0.46), (0.2, 0.46), (0.204, 0.464), (0.204, 0.476), (0.2, 0.48), (0, 0.48)],
        oak("x", fit.WALNUT, 0.36),
        (x, y, 0),
    )
    lathe([(0, 0), (0.13, 0), (0.13, 0.008), (0.011, 0.014), (0.011, 0.46), (0, 0.46)], brass, (x, y, 0))
    books = fit.Books(31)
    books.pile(x - 0.11, y - 0.12, 0.481, 3, 0.17, 0.23)
    books.build()


def standing_lamp(x, y, power=5):
    brass = fit.metal()
    lathe([(0, 0), (0.14, 0), (0.14, 0.012), (0.009, 0.02), (0.009, 1.5), (0, 1.5)], brass, (x, y, 0))
    fit.globe((x, y, 1.62), 0.13, power, brass, 1.76)
    area((x, y - 0.02, 1.6), (x, y - 1, 0.4), 16, 0.2, col=(1, 0.72, 0.42))


def vault(half, spring, y0, y1, ribs):
    """A barrel vault in white plaster on ribs of stone, lit from the cornice."""
    steps = 48
    arc = [
        (half * math.cos(math.pi * i / steps), spring + half * math.sin(math.pi * i / steps))
        for i in range(steps + 1)
    ]
    v = [(x, y, z) for y in (y0, y1) for x, z in arc]
    mesh(v, [(i, i + 1, steps + 2 + i, steps + 1 + i) for i in range(steps)], plaster("#efe8dc"), smooth=True)
    inner = [(x * 0.95, spring + (z - spring) * 0.95) for x, z in arc]
    rib = plaster("#e2d8c8")
    for y in ribs:
        fit.slab([[*arc, *reversed(inner)]], y - 0.1, y + 0.1, rib, 0.006)
    for s in (-1, 1):
        x = s * half
        box(
            min(x, x - s * 0.14),
            max(x, x - s * 0.14),
            y0,
            y1,
            spring - 0.1,
            spring,
            oak("y", fit.WALNUT, 0.42),
            0.006,
        )
        box(
            min(x - s * 0.04, x - s * 0.09),
            max(x - s * 0.04, x - s * 0.09),
            y0,
            y1,
            spring + 0.001,
            spring + 0.008,
            fit.glow((1, 0.7, 0.4), 9),
            0,
        )


def library():
    half, end = 2.5, 11.4
    front(4.3, 0, 1.75, 1.6, 3.1, 1.6, 6)
    box(-4, 4, -4, 14, -0.1, 0, boards(("#7e5c3e", "#94704e", "#a98260"), 0.26), 0)
    fit.shelving((-half, -2.2, 0), QUARTER, end + 2.2, 11, fit.LEVELS, seed=3, faces=0.16)
    fit.shelving((half, end, 0), -QUARTER, end + 2.2, 11, fit.LEVELS, seed=4, faces=0.16)
    vault(half, 2.76, -3, end, [-1.0 + 2.4 * k for k in range(6)])
    window = arch(0, 1.35, 2.2, 0.5)
    pierced(-4, 4, 6, end, 0.4, [window], fit.ashlar((1.2, 0.6), shift=0.6))
    garden_beyond(end + 0.5, ((-1.9, end + 5, 4.6), (1.5, end + 6, 4.9), (0.2, end + 9, 4.4)))
    oak_ = oak("y", rough=0.36)
    box(-0.55, 0.55, 2.0, 8.6, 0.7, 0.75, oak_, 0.008, 4)
    for y in (2.2, 5.3, 8.4):
        box(-0.46, 0.46, y - 0.05, y + 0.05, 0, 0.7, oak("z", fit.WALNUT, 0.4), 0.006)
    brass = fit.metal()
    for y in (0.6, 3.0, 5.4, 7.8, 10.2):
        for x in (-1.25, 1.25):
            fit.globe((x, y, 2.75), 0.13, 2.4, brass, 2.76 + math.sqrt(half**2 - x**2))
            area((x, y, 2.55), (x, y, 0), 12, 0.3, col=(1, 0.82, 0.6))
    world("#dbe8f6", 1.2)
    sun((0.5, 0.5, -0.7), 4, 0.8, fit.DAY)
    area((0, end + 0.6, 2.4), (0, 2, 0.6), 240, 2.4, 2.8, (0.96, 0.98, 1))


def window_wall(opening, y, width=4.2, height=3.1, wall=None):
    pierced(-width, width, height, y, 0.32, [fit.rounded(*opening)], wall or plaster("#ece4d8"))
    pane(opening, y + 0.12)


def closed(half, back, high, wall, front_=-5):
    """Two side walls and a ceiling."""
    for s in (-1, 1):
        box(min(s * half, s * (half + 0.2)), max(s * half, s * (half + 0.2)), front_, back, 0, high, wall, 0)
    box(-half - 0.2, half + 0.2, front_, back + 0.3, high, high + 0.2, plaster("#f1ebe1"), 0)


def crown(leaves=9000, seed=3):
    """The leaves of one full tree as a single mesh in a ball of radius 1, to be placed many times."""
    R = random.Random(seed)
    clumps = [
        (
            Vector((R.gauss(0, 1), R.gauss(0, 1), R.gauss(0, 1))).normalized() * R.uniform(0.35, 0.8),
            R.uniform(0.2, 0.42),
        )
        for _ in range(34)
    ]
    v, f = [], []
    for _ in range(leaves):
        middle, spread = R.choice(clumps)
        out_ = Vector((R.gauss(0, 1), R.gauss(0, 1), R.gauss(0, 1))).normalized()
        at = middle + out_ * spread * R.uniform(0.75, 1.05)
        along = Vector((R.gauss(0, 1), R.gauss(0, 1), R.gauss(-0.3, 0.6))).normalized() * R.uniform(
            0.028, 0.05
        )
        side = along.cross(out_ + Vector((0, 0, 0.6))).normalized() * along.length * 0.42
        k = len(v)
        v += [tuple(at - along), tuple(at + side), tuple(at + along), tuple(at - side)]
        f.append((k, k + 1, k + 2, k + 3))
    return v, f


def wood(trees, tones=("#8fa04f", "#7b9048", "#a3ae62", "#6f8445")):
    """Full trees at (x, y, height), each with a trunk and a crown of leaves."""
    bark = mat("#6d5f50", 0.9)
    crowns = []
    for k, tone in enumerate(tones):
        first = mesh(*crown(seed=3 + k), plants.leafmat(tone, trans=0.45))
        first.location = (0, -500, 0)
        crowns.append(first.data)
    R = random.Random(8)
    for x, y, tall in trees:
        r = tall * 0.36
        o = link(bpy.data.objects.new("crown", R.choice(crowns)))
        o.location, o.rotation_euler = (x, y, tall - r * 0.9), (R.uniform(-0.3, 0.3), 0, R.uniform(0, 6.28))
        o.scale = (r * R.uniform(0.9, 1.2), r * R.uniform(0.9, 1.2), r * R.uniform(0.85, 1.1))
        tube([(x, y, -0.1), (x + 0.05, y, tall * 0.3), (x, y, tall * 0.62)], tall * 0.014, bark)


def garden_beyond(y, near=()):
    """A lawn in the sun, a few trees near the house and a wood behind them."""
    lawn = mat("#a3a357", 0.95, Sheen_Weight=0.2)
    bump(lawn, noise(lawn, coords(lawn), 90, 8, 0.8), 0.6, 0.02)
    box(-30, 30, y, FAR, -0.12, -0.02, lawn, 0)
    R = random.Random(5)
    far = [
        (-19 + 1.6 * k + R.uniform(-0.6, 0.6), y + R.uniform(12, 20), R.uniform(3.6, 6.2)) for k in range(25)
    ]
    wood([*near, *far])


def room():
    front(4.9, 0, 1.45, 1.35, 3.4, 1.8, 5.5)
    half, back, high = 4.5, 3.2, 3.05
    box(-7, 7, -5, back, -0.1, 0, boards(("#a78159", "#bb9670", "#cfae89")), 0)
    lime = fit.ashlar((1.3, 0.61), tone=("#d9cfbf", "#cdc2b0", "#e4dbcd"))
    window_wall((-4.2, 1.3, 0.32, 2.66, 0.34), back, width=5.2, wall=lime)
    closed(half, back, high, plaster("#eee7dc"))
    fit.shelving((2.0, back - 0.31, 0), 0, half - 2.0, 2, fit.LEVELS, seed=9, faces=0.26)
    box(1.95, half, back - 0.33, back, 2.6, high, oak("x", fit.WALNUT, 0.42), 0.002)
    garden_beyond(back + 0.6, ((-5.6, back + 3.6, 3.5), (-3.4, back + 6.5, 3.6), (-0.4, back + 6.5, 3.4)))
    rug(1.3, 4.2, 0.2, 2.4)
    armchair(2.85, 1.6, -0.5)
    side_table(2.1, 2.0)
    potted(-3.75, 2.35, 1.7, 4)
    standing_lamp(3.75, 2.35, 3)
    box(-3.4, -1.3, 1.5, 1.95, 0.36, 0.42, oak("x", rough=0.36), 0.008, 4)  # a low bench under the window
    for x in (-3.2, -1.5):
        box(x - 0.03, x + 0.03, 1.54, 1.91, 0, 0.36, oak("z", rough=0.36), 0.006)
    sky(42, 60, 0.09)
    sun((0.72, -0.62, -0.6), 11, 0.7, fit.DAY)
    area((-1.5, back - 0.1, 1.5), (0, 0, 0.8), 150, 4.6, 2.0, (0.97, 0.98, 1))
    area((0, -3, 2.9), (0, 2, 0.8), 90, 3, col=(1, 0.95, 0.88))


def city(y0, count=1500):
    """Lights of a town by the sea, far below the window."""
    R = random.Random(7)
    for color, share in (
        ((1, 0.62, 0.28), 0.4),
        ((1, 0.76, 0.46), 0.35),
        ((1, 0.88, 0.7), 0.17),
        ((0.75, 0.86, 1), 0.08),
    ):
        for power in (1.5, 5):
            v, f = [], []
            for _ in range(int(count * share / 2)):
                y = y0 * math.exp(R.uniform(0, 3.4))
                r, x, z = (
                    y * 0.0005 * R.uniform(0.5, 1.4),
                    R.uniform(-0.8, 0.8) * y,
                    -14 + R.uniform(0, 0.012) * y,
                )
                k = len(v)
                v += [
                    (x + r * math.cos(a * math.pi / 4), y, z + r * math.sin(a * math.pi / 4))
                    for a in range(8)
                ]
                f.append(tuple(range(k, k + 8)))
            mesh(v, f, fit.glow(color, power))


def evening():
    front(4.9, 0, 1.45, 1.35, 3.4, 1.3, 5.2)
    half, back, high = 4.4, 3.4, 3.0
    box(-7, 7, -5, back, -0.1, 0, boards(("#5a3f2a", "#6d4e36", "#7e5d43"), 0.24), 0)
    window_wall((-4.1, 1.5, 0.4, 2.55, 0.34), back, width=5.2, wall=oak("y", fit.WALNUT, 0.42), height=high)
    closed(half, back, high, plaster("#8f8272"))
    fit.shelving((2.0, back - 0.31, 0), 0, half - 2.31, 2, fit.LEVELS, seed=13, faces=0.2)
    fit.shelving((half - 0.3, back, 0), -QUARTER, back + 1.4, 4, fit.LEVELS, seed=14, faces=0.2)
    rug(0.6, 3.6, 0.2, 2.5, "#a48f76")
    armchair(2.85, 1.7, -0.5, "#b86a42")
    side_table(2.1, 2.1)
    standing_lamp(3.6, 2.45, 6)
    potted(-3.75, 2.6, 1.6, 11)
    area((2.2, 1.6, 2.7), (2.2, 1.4, 0), 14, 0.3, col=(1, 0.74, 0.44)).visible_glossy = False
    brass = fit.metal()
    for x in (-3.45, -2.75):  # two lamps by the window, and what they light
        fit.globe((x, 2.7, 2.02 if x < -3 else 2.24), 0.12, 4.5, brass, high)
        wash = area((x, 2.6, 1.95), (x, 3.4, 0.9), 13, 0.25, col=(1, 0.72, 0.42))
        wash.visible_glossy = False  # the pane mirrors the lamps, not what stands in for their light
    area((-3.2, 1.8, 2.7), (-3.2, 2.2, 0), 14, 0.4, col=(1, 0.74, 0.44)).visible_glossy = False
    city(120)
    sky(-3.4, 8, 1.0)


def pool(x0, x1, y0, y1):
    water = mat("#46686a", 0.03, IOR=1.33, Coat_Weight=0.5)
    bump(water, noise(water, coords(water), 7, 4, 0.5), 0.12, 0.02)
    box(x0, x1, y0, y1, -0.05, -0.03, water, 0)


def garden():
    front(5.4, 0, 1.5, 1.45, 3.6, 2.4, 7)
    paving = fit.ashlar((0.9, 0.9), 0.004, ("#c9bfae", "#bcb1a0", "#d6cdbe"), 0.6, 0.25)
    for a in ((-9, -1.25, -5, 5), (1.25, 9, -5, 5), (-1.25, 1.25, -5, -1.2), (-1.25, 1.25, 3.4, 5)):
        box(*a, -0.2, 0, paving, 0.004)
    pool(-1.25, 1.25, -1.2, 3.4)
    lime = fit.ashlar((1.35, 0.62), tone=("#d6cbb8", "#c9bda8", "#e2d8c8"))
    pierced(-9, 9, 3.2, 4.6, 0.5, [arch(x, 0.78, 1.5) for x in (-3.0, 0, 3.0)], lime)
    box(-9, 9, 4.52, 5.18, 3.2, 3.29, stone("#d2c7b5", "#c4b8a5", "#dfd6c7"), 0.01)
    garden_beyond(
        5.0,
        (
            (-5.6, 7.4, 5.4),
            (-3.1, 8.2, 5.0),
            (-0.9, 9.5, 5.2),
            (1.7, 7.9, 5.6),
            (4.2, 8.4, 5.1),
            (6.4, 7.3, 5.3),
        ),
    )
    for x, y, tall, seed in (
        (-2.55, 2.6, 2.2, 4),
        (2.65, 2.8, 2.3, 11),
        (-3.3, 0.9, 1.9, 21),
        (3.25, 1.2, 1.9, 23),
    ):
        potted(x, y, tall, seed, leaf=1.7)
    seat = stone("#ddd3c3", "#cfc4b2", "#e8e0d3", 0.5)
    for s in (-1, 1):
        box(min(s * 1.6, s * 2.05), max(s * 1.6, s * 2.05), 0.3, 2.2, 0.36, 0.45, seat, 0.012, 4)
        for y in (0.55, 1.95):
            box(min(s * 1.68, s * 1.97), max(s * 1.68, s * 1.97), y - 0.07, y + 0.07, 0, 0.36, seat, 0.006)
    plants.tree(
        (-3.6, -1.7, 1.6), 2.6, "summer", 9, pot=False, scale=1.2, leaf=2.2, levels=4
    )  # only its shade is seen
    sky(42, 215, 0.085)
    sun((0.62, 0.42, -0.66), 8, 0.8, fit.DAY)


def sea(shore):
    water = mat("#1d6f86", 0.12, IOR=1.33, Specular_IOR_Level=0.18)
    bump(water, noise(water, coords(water, (0.35, 1, 1)), 3.2, 8, 0.6), 0.6, 0.12)
    n, l, b = nodes(water)
    where, apart, far = (
        n.new("ShaderNodeNewGeometry"),
        n.new("ShaderNodeSeparateXYZ"),
        n.new("ShaderNodeMapRange"),
    )
    l.new(where.outputs["Position"], apart.inputs[0])
    l.new(apart.outputs[1], far.inputs[0])
    far.inputs[1].default_value, far.inputs[2].default_value = shore, shore + 70
    l.new(
        ramp(water, far.outputs[0], [(0, "#a4e0d2"), (0.2, "#4fb3b8"), (1, "#1f6f96")]),
        b.inputs["Base Color"],
    )
    mesh(
        [(-9000, shore, -0.6), (9000, shore, -0.6), (9000, 18000, -0.6), (-9000, 18000, -0.6)],
        [(0, 1, 2, 3)],
        water,
    )


def sand(y0, y1):
    m = mat("#ead2a4", 0.95)
    v = coords(m)
    bump(m, noise(m, v, 240, 5, 0.8), 0.35, 0.004, bump(m, noise(m, v, 1.6, 8), 0.35, 0.12))
    nx, ny = 170, 90
    points = []
    for j in range(ny + 1):
        for i in range(nx + 1):
            x, y = (i / nx - 0.5) * 60, y0 + (y1 - y0) * j / ny
            points.append(
                (x, y, -0.12 - 0.07 * max(0, y - y0 - 3) + 0.07 * N.noise(Vector((x * 0.37, y * 0.45, 0))))
            )
    row = nx + 1
    mesh(
        points,
        [
            (j * row + i, j * row + i + 1, (j + 1) * row + i + 1, (j + 1) * row + i)
            for j in range(ny)
            for i in range(nx)
        ],
        m,
        smooth=True,
    )


def curtain(x0, x1, y, high):
    linen = mat("#f4eee2", 0.95, Subsurface_Weight=0.4, Subsurface_Scale=0.05)
    nx, nz = 160, 24
    v = [
        (
            x0 + (x1 - x0) * i / nx * (0.86 + 0.14 * j / nz),
            y + 0.05 * math.sin(i * 0.3 + 0.25 * math.sin(j * 0.2)) * (1.1 - 0.4 * j / nz),
            high * j / nz,
        )
        for j in range(nz + 1)
        for i in range(nx + 1)
    ]
    row = nx + 1
    mesh(
        v,
        [
            (j * row + i, j * row + i + 1, (j + 1) * row + i + 1, (j + 1) * row + i)
            for j in range(nz)
            for i in range(nx)
        ],
        linen,
        smooth=True,
    )


def beach():
    """A portico on the sand: three wide bays, and the sea in all of them."""
    front(4.9, 0, 1.42, 1.35, 3.4, 2.2, 6)
    back, high = 3.2, 3.0
    paving = fit.ashlar((1.0, 1.0), 0.003, ("#d3c8b6", "#c7bba8", "#dfd6c7"), 0.42, 0.2)
    box(-8, 8, -5, back + 0.9, -0.1, 0, paving, 0)
    lime = fit.ashlar((1.3, 0.6), tone=("#ddd3c3", "#d2c7b5", "#e8e0d2"))
    bays = [fit.rounded(x0, x1, 0.0005, 2.6, 0.42) for x0, x1 in ((-5.4, -1.9), (-1.45, 1.45), (1.9, 5.4))]
    pierced(-7, 7, high, back, 0.45, bays, lime)
    closed(6, back, high, plaster("#f1ebe0"))
    sand(back + 0.9, back + 16)
    sea(back + 5)
    curtain(-2.55, -1.85, back - 0.14, 2.75)
    curtain(1.85, 2.55, back - 0.14, 2.75)
    tube([(-6, back - 0.14, 2.77), (6, back - 0.14, 2.77)], 0.012, fit.metal(), smooth=False)
    armchair(2.9, 1.5, -0.55, "#e4d9c6")
    side_table(2.15, 1.95)
    potted(-3.7, 2.2, 1.7, 4)
    sky(46, 60, 0.1)
    sun((0.66, -0.6, -0.55), 10, 0.7, fit.DAY)
    area((0, -3, 2.8), (0, 2, 0.8), 110, 3, col=(1, 0.96, 0.9))


EXPOSURE = {"library": 0.1, "room": 0.0, "evening": 0.3, "garden": -0.5, "beach": -0.2}

if __name__ == "__main__":
    asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(asked) != 5 or asked[4] not in EXPOSURE:
        raise SystemExit(__doc__)
    out, W, H, spp, what = asked
    start(out, int(W), int(H), int(spp), EXPOSURE[what]).cycles.sample_clamp_indirect = 4
    {"library": library, "room": room, "evening": evening, "garden": garden, "beach": beach}[what]()
    shoot()
