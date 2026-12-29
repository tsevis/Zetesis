"""What stands behind and under the rooms of Zetesis: the wall, the floor, the long table of the sorting
room, the study's cabinet above and below its drawers, and the night sky of the galaxy; and that table
when nothing waits on it (rest), a whole picture.

blender -b --factory-startup --python-exit-code 1 -P walls.py -- OUT WIDTH HEIGHT SAMPLES wall|floor|table|top|foot|sky|rest [night]
The app draws a metre as 360 points (RoomWall.swift), so every piece fits the others.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import plants
import reading
import shopfit as fit
from studio import *

DARK = ("#543420", "#6b452c", "#83583a")
WIDE = 4.0  # metres of wall in the picture
CABINET = 2.722  # metres: 980 points
EYE = 1.5


def limewash(night):
    """Lime brushed on by hand: broad clouds of two tones, and the marks of the brush."""
    low, mid, high = ("#5a4335", "#634b3b", "#6c5342") if night else ("#dfd4c1", "#e8decd", "#efe7d8")
    m = mat(mid, 0.95, name="limewash")
    _n, l, b = nodes(m)
    v = coords(m)
    clouds = noise(m, v, 1.7, 9, 0.62, 1.1)
    l.new(ramp(m, clouds, [(0.32, low), (0.5, mid), (0.7, high)]), b.inputs["Base Color"])
    brushed = noise(m, coords(m, (3, 1, 11), (0, 0.5, 0)), 3, 7, 0.7, 0.6)
    bump(m, noise(m, v, 260, 4), 0.12, 0.0008, bump(m, brushed, 0.22, 0.004))
    return m


def through_a_window():
    """The sun, by a tall window at the left and the tree before it. The window stands askew to the wall."""
    root = empty((-3.1, -2.6, 0), (0, 0, math.radians(-32)))
    panes = [
        fit.rounded(x, x + 0.56, low, low + 0.86, 0.01, below=0.01)
        for x in (-0.9, -0.28, 0.34, 0.96)
        for low in (0.9, 1.82, 2.74, 3.66)
    ]
    shade = fit.slab([fit.rectangle(-14, 14, -4, 9), *panes], 0, 0.04, mat("#d8d0c4", 0.9), 0)
    shade.parent, shade.visible_camera = root, False
    for at, tall, seed in (((-3.9, -3.5, 1.0), 2.3, 11), ((-3.0, -4.1, 0.6), 2.6, 15)):
        plants.tree(at, tall, "summer", seed, pot=False, leaf=1.6, levels=4)
    sun((0.66, 0.72, -0.27), 2.0, 2.4, fit.DAY)


def light(night):
    if night:
        world("#c9b7a4", 0.13)
        area((-1.5, -1.7, 3.9), (-0.9, 0, 0.9), 34, 0.5, col=(1, 0.78, 0.55))
        area((2.8, -4.5, 3.0), (1.0, 0, 1.0), 44, 2, col=(1, 0.78, 0.58))
        return
    world("#f7f2ea", 0.95)
    area((-3, -4, 4), (0, 0, 1), 90, 3, col=(1, 0.97, 0.92))


def wall(night):
    front(WIDE, 0, 1.45, 1.45, 9)
    box(-9, 9, 0, 0.1, -3, 8, limewash(night), 0)
    light(night)
    if not night:
        through_a_window()


def floor(night):
    front(WIDE, 0, -0.12, EYE, 9)
    box(-9, 9, 0, 0.1, -1, 5, limewash(night), 0)
    box(-9, 9, -0.018, 0, 0, 0.1, mat("#4d382b" if night else "#e9e0d1", 0.6), 0.004)
    box(-9, 9, -8, 0, -0.1, 0, reading.boards(("#a8825c", "#bb966d", "#cba981"), 0.36, 0.15), 0)
    light(night)


def clear():
    """Only what is built is seen, and its shade on what is behind and under it."""
    r = bpy.context.scene.render
    r.film_transparent = True
    r.image_settings.color_mode = "RGBA"


def catcher(*sides):
    box(*sides, mat("#cdbfa8", 0.95), 0).is_shadow_catcher = True


def studio_light():
    world("#f4f0e8", 0.95)
    area((-2.6, -3.4, 3.2), (0, 0, 0), 150, 1.7, col=(1, 0.94, 0.85))


def table():
    front(5.4, 0, -0.045, EYE, 9)
    catcher(-9, 9, 0.62, 0.7, -3, 4)
    box(-9, 9, 0, 0.62, -0.05, 0, oak("x", DARK, 0.34), 0.005, 5)
    studio_light()


def lamp(x, y, is_lit=False):
    """Lit by a light of its own, which stands in the globe: then the globe throws no shade."""
    brass = fit.metal()
    lathe(
        [(0, 0), (0.075, 0), (0.078, 0.006), (0.07, 0.014), (0.007, 0.02), (0.006, 0.33), (0, 0.33)],
        brass,
        (x, y, 0),
    )
    before = set(bpy.context.scene.objects)
    fit.globe((x, y, 0.415), 0.085, 1.15, brass, 0.5)
    # What catches the shade takes light for darkness: the globe is seen lit, and lights nothing.
    for o in set(bpy.context.scene.objects) - before:
        o.visible_diffuse = False
        o.visible_shadow = not is_lit
    if is_lit:
        glow = bpy.data.lights.new("lamp", "POINT")
        glow.energy, glow.color, glow.shadow_soft_size = 15, (1, 0.76, 0.50), 0.085
        link(bpy.data.objects.new("lamp", glow)).location = (x, y, 0.415)


def papers(x, y, count, seed):
    R = random.Random(seed)
    for k in range(count):
        sheet = box(
            -0.105,
            0.105,
            -0.1485,
            0.1485,
            0,
            0.0022,
            mat(R.choice(("#f3ede0", "#f8f4ea", "#ebe3d3")), 0.95),
            0.0002,
            1,
        )
        sheet.location = (x + R.uniform(-0.006, 0.006), y + R.uniform(-0.005, 0.005), 0.0011 + k * 0.0024)
        sheet.rotation_euler = (0, 0, R.uniform(-0.05, 0.05))


def top():
    """The cabinet's top, with a lamp, a branch in a pot, a pile of books and the papers of the day."""
    front(3.2, 0, 0.352, 0.95, 9)
    half, back = CABINET / 2 + 0.022, 0.46
    catcher(-9, 9, back + 0.01, back + 0.1, -3, 4)
    box(-half, half, -0.018, back, -0.032, 0, oak("x", DARK, 0.34), 0.005, 5)
    lamp(-1.02, 0.2)
    papers(-0.62, 0.2, 16, 3)
    books = fit.Books(17)
    books.pile(0.42, 0.08, 0, 5, 0.19, 0.25)
    books.build()
    plants.tree((1.02, 0.22, 0), 0.4, "summer", 8, leaf=1.0, levels=3)
    studio_light()


def foot():
    """The rail under the last drawer and the four feet, with the shade between them."""
    front(3.2, 0, -0.12, 1.2, 9)
    half, walnut = CABINET / 2, oak("x", DARK, 0.38)
    catcher(-9, 9, -5, 0.46, -0.21, -0.15)
    box(-half, half, 0, 0.44, -0.028, 0.0, walnut, 0.003, 4)
    for x in (-half + 0.07, half - 0.07):
        for y in (0.05, 0.39):
            lathe([(0, 0), (0.011, 0), (0.021, 0.122), (0, 0.122)], oak("z", DARK, 0.38), (x, y, -0.15))
    studio_light()


def tray(x, y):
    """Where the books wait that have no topic yet: empty."""
    wide, deep, side, high = 0.27, 0.13, 0.012, 0.055
    walnut = oak("x", ("#7a5234", "#946746", "#ad7d57"), 0.36)
    felt = mat("#d9c6a3", 1, Sheen_Weight=0.4)
    box(x - wide, x + wide, y - deep, y + deep, 0.001, 0.010, walnut, 0.002)
    box(x - wide + side, x + wide - side, y - deep + side, y + deep - side, 0.010, 0.012, felt, 0)
    for low, sign in ((0.62, -1), (1, 1)):
        edge = y + sign * (deep - side / 2)
        box(x - wide, x + wide, edge - side / 2, edge + side / 2, 0.001, high * low, walnut, 0.003, 4)
        end = x + sign * (wide - side / 2)
        box(
            end - side / 2, end + side / 2, y - deep + side, y + deep - side, 0.001, high * 0.8, walnut, 0.002
        )


def rest(night):
    """The long table when every book is in its place. The app writes on the wall, over the tray."""
    front(3.0, 0, 0.64, 0.86, 9)
    box(-9, 9, 0.62, 0.72, -3, 8, limewash(night), 0)
    box(-9, 9, 0, 0.62, -0.05, 0, oak("x", DARK, 0.34), 0.005, 5)
    lamp(-1.06, 0.3, night)
    papers(-0.66, 0.24, 9, 3)
    books = fit.Books(23)
    books.pile(0.74, 0.12, 0, 4, 0.19, 0.25)
    books.build()
    plants.tree((1.14, 0.26, 0), 0.5, "summer", 8, leaf=1.0, levels=3)
    tray(0.06, 0.28)
    if night:
        world("#c9b7a4", 0.2)
        area((0.6, -3.4, 3.0), (0.3, 0.6, 0.5), 95, 1.8, col=(1, 0.80, 0.60))
        return
    light(False)
    through_a_window()


def math_(m, kind, *values):
    n, l, _b = nodes(m)
    k = n.new("ShaderNodeMath")
    k.operation = kind
    for socket, value in zip(k.inputs, values, strict=False):
        if isinstance(value, (int, float)):
            socket.default_value = value
        else:
            l.new(value, socket)
    return k.outputs[0]


def product(m, first, *others):
    for other in others:
        first = math_(m, "MULTIPLY", first, other)
    return first


def times(m, color, amount):
    n, l, _b = nodes(m)
    k = n.new("ShaderNodeVectorMath")
    k.operation = "SCALE"
    l.new(color, k.inputs[0])
    l.new(amount, k.inputs["Scale"])
    return k.outputs[0]


def plus(m, one, other):
    n, l, _b = nodes(m)
    k = n.new("ShaderNodeVectorMath")
    l.new(one, k.inputs[0])
    l.new(other, k.inputs[1])
    return k.outputs[0]


def straight_down():
    c = bpy.data.cameras.new("c")
    c.type, c.ortho_scale = "ORTHO", 1.6
    o = link(bpy.data.objects.new("c", c))
    o.location = (0, 0, 2)
    bpy.context.scene.camera = o


def milky_way(m, turned):
    """The light of the band behind its dust, over the dark of the rest; and how near the band is."""
    n, l, _b = nodes(m)
    apart = n.new("ShaderNodeSeparateXYZ")
    l.new(turned, apart.inputs[0])
    sway = product(m, math_(m, "SUBTRACT", noise(m, turned, 2.1, 3), 0.5), 0.34)
    off = math_(m, "ADD", apart.outputs["Y"], sway)
    band = math_(m, "EXPONENT", product(m, off, off, -22))
    clouds = noise(m, turned, 4.6, 14, 0.62, 0.15)
    lanes = math_(m, "POWER", math_(m, "SUBTRACT", noise(m, turned, 3.4, 13, 0.66, 0.35), 0.52), 2)
    dust = math_(m, "SUBTRACT", 1, product(m, math_(m, "EXPONENT", product(m, lanes, -190)), 0.85))
    glowing = product(m, band, dust, math_(m, "POWER", clouds, 1.7), 0.62)
    light = times(m, ramp(m, clouds, [(0.3, "#5a76b8"), (0.52, "#a9a4c4"), (0.72, "#ffd9b0")]), glowing)
    dark = ramp(m, noise(m, turned, 1.3, 4), [(0.2, "#05070d"), (0.8, "#0c111d")])
    return plus(m, light, times(m, dark, math_(m, "ADD", 0.75, 0.0))), band


def stars(m, turned, band, scale, reach, bright, share):
    """One size of stars, a few of the cells of a net, more light where the band is."""
    n, l, _b = nodes(m)
    cell = n.new("ShaderNodeTexVoronoi")
    cell.inputs["Scale"].default_value = scale
    l.new(turned, cell.inputs["Vector"])
    dice = n.new("ShaderNodeSeparateColor")
    l.new(cell.outputs["Color"], dice.inputs[0])
    away = math_(m, "SUBTRACT", 1, math_(m, "DIVIDE", cell.outputs["Distance"], reach))
    spot = math_(m, "POWER", math_(m, "MAXIMUM", away, 0), 2)
    lit = product(m, math_(m, "GREATER_THAN", dice.outputs[0], share), math_(m, "POWER", dice.outputs[1], 3))
    amount = product(m, spot, lit, bright, math_(m, "ADD", 0.45, band))
    return times(m, ramp(m, dice.outputs[2], [(0, "#ffd2a0"), (0.5, "#ffffff"), (1, "#b8ccff")]), amount)


def sky():
    """The Milky Way over a dark country: a band of far suns, the dust before it, and the near stars."""
    straight_down()
    m = mat("#000000", 1)
    _n, l, b = nodes(m)
    b.inputs["Specular IOR Level"].default_value = 0
    turned = coords(m, rot=(0, 0, math.radians(24)))
    color, band = milky_way(m, turned)
    for size in ((190, 0.2, 1.6, 0.45), (70, 0.12, 2.6, 0.6), (22, 0.055, 5.0, 0.6)):
        color = plus(m, color, stars(m, turned, band, *size))
    l.new(color, b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 1
    box(-3, 3, -3, 3, -0.1, 0, m, 0)


PIECES = {"wall": wall, "floor": floor, "table": table, "top": top, "foot": foot, "sky": sky, "rest": rest}

# These have a picture of their own by night.
LIT = ("wall", "floor", "rest")

if __name__ == "__main__":
    asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(asked) < 5 or asked[4] not in PIECES or asked[5:] not in ([], ["night"]):
        raise SystemExit(__doc__)
    out, W, H, spp, what, *night = asked
    if night and what not in LIT:
        raise SystemExit(__doc__)
    s = start(out, int(W), int(H), int(spp), 0.2)
    s.cycles.sample_clamp_indirect = 4
    if what == "sky":
        s.view_settings.view_transform, s.view_settings.look, s.view_settings.exposure = "Standard", "None", 0
        s.cycles.use_denoising = False
    if what in ("table", "top", "foot"):
        clear()
    PIECES[what](bool(night)) if what in LIT else PIECES[what]()
    shoot()
