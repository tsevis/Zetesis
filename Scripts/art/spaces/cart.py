"""The librarian's cart in three dimensions, in the pieces the app puts together at any length.

blender -b --factory-startup --python-exit-code 1 -P cart.py -- FOLDER SAMPLES [PIECE...], then python3 cartsheet.py FOLDER RESOURCES
Pieces: deck, end, band, wheel (one turn of its spokes), handle and grip (every degree it goes down).
One unit is 100 points of the app. The front stays true, as the covers on the cart are, and what is behind
goes up and to the right, so that a deck of any length is one picture cut where it ends.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import shopfit as fit
from cartfit import *
from mathutils import Matrix, Vector
from studio import *

PIECES = ("deck", "end", "band", "wheel", "handle", "grip")
WOOD = ("#5f3b22", "#7a4e30", "#946540")


def brass(rough=0.2):
    m = mat("#c39a55", rough, 1, name="brass", Anisotropic=0.4)
    bump(m, noise(m, coords(m, (4, 260, 260)), 1, 3), 0.05, 0.0006)
    return m


def tyre():
    return mat("#262423", 0.55, name="tyre", Sheen_Weight=0.2)


def leathered():
    """Saddle leather for the hand; the app tints a pale copy of it under the pointer."""
    m = mat("#7a3f22", 0.42, name="saddle", Coat_Weight=0.25, Coat_Roughness=0.3)
    bump(m, noise(m, coords(m), 70, 6, 0.7), 0.35, 0.003)
    return m


def deck(x0, x1, open_end=True):
    """A walnut board in a brass tray, and a rail behind the books."""
    metal, wood = brass(), oak("x", WOOD, 0.3)
    box(x0, x1, FRONT, BACK, -PLATE, -0.012, metal, 0.008, 5)
    box(x0 + 0.012 * open_end, x1, FRONT + 0.022, BACK - 0.012, -0.02, 0.0, wood, 0.004, 3)
    box(x0, x1, FRONT, FRONT + 0.016, -0.02, 0.012, metal, 0.004, 4)
    fascia(x0, x1, metal)
    if open_end:
        box(x0, x0 + 0.016, FRONT, BACK, -0.02, 0.012, metal, 0.004, 4)
        post(x0 + 0.03, BACK - 0.03, 0, RAIL, 0.018, metal)
    tube(
        [(x0 + 0.03 * open_end, BACK - 0.03, RAIL - 0.02), (x1, BACK - 0.03, RAIL - 0.02)],
        0.014,
        metal,
        smooth=False,
    )


def fascia(x0, x1, metal):
    """The front edge of the tray: a drawn brass moulding, round enough to carry the light along it."""
    low, high, steps = -PLATE, 0.012, 24
    swell = [0.026 * math.sin(math.pi * k / steps) ** 0.6 for k in range(steps)]
    line = [(-out, low + (high - low) * k / steps) for k, out in enumerate(swell)] + [(0.0, high)]
    v = [(x, FRONT + 0.002 + y, z) for x in (x0, x1) for y, z in line]
    n = len(line)
    mesh(v, [(k, n + k, n + k + 1, k + 1) for k in range(n - 1)], metal, smooth=True)
    for x in (0, n):
        mesh(v[x : x + n], [tuple(range(n))], metal)


def post(x, y, z0, z1, r, m):
    crown = [(0, z1 + 0.002), (r * 0.7, z1), (r, z1 - r * 0.4), (r, z0), (0, z0)]
    lathe([*reversed(crown)], m, (x, y, 0), 48)


def end():
    """The closed end: a walnut panel between two brass posts, which the handle stands on."""
    metal = brass()
    deck(-JOIN, 0.07, False)
    band(-JOIN)
    box(
        0.012,
        0.05,
        FRONT + 0.03,
        BACK - 0.03,
        0,
        PANEL,
        oak("z", WOOD, 0.3),
        0.006,
        4,
    )
    box(0.006, 0.056, FRONT + 0.03, BACK - 0.03, PANEL, PANEL + 0.018, metal, 0.005, 4)
    for y in (FRONT + 0.03, BACK - 0.03):
        post(FOOT, y, -0.01, POST, 0.034, metal)
    rubber = tyre()
    for y in (FRONT - 0.03, BACK - 0.05):
        box(0.045, 0.085, y, y + 0.05, -PLATE - 0.004, 0.016, rubber, 0.012, 5)


def band(x=0.0):
    """The clamp that holds two sections of the cart where they meet."""
    metal = brass(0.14)
    box(x - 0.022, x + 0.022, FRONT - 0.032, BACK, -PLATE - 0.008, 0.006, metal, 0.005, 4)
    turn = lathe(
        [(0, 0), (0.016, 0), (0.016, 0.014), (0.012, 0.018), (0, 0.018)],
        metal,
        (x, FRONT - 0.03, -PLATE / 2),
        32,
    )
    turn.rotation_euler = (math.pi / 2, 0, 0)


def ring(outer, inner, half, m, soft=0.012):
    """A flat ring that stands upright, turned about the axle."""
    profile = [
        (inner, -half),
        (outer - soft, -half),
        (outer - soft * 0.3, -half + soft * 0.3),
        (outer, -half + soft),
    ]
    profile += [
        (outer, half - soft),
        (outer - soft * 0.3, half - soft * 0.3),
        (outer - soft, half),
        (inner, half),
        (inner, -half),
    ]
    o = lathe(profile, m, (0, 0, 0), 96)
    o.rotation_euler = (math.pi / 2, 0, 0)
    return o


def wheel(turn):
    """A caster: plate, fork and a wheel with orange spokes, `turn` radians on its way to the right."""
    metal, orange = brass(), mat(ACCENT, 0.34, Coat_Weight=0.5)
    hub = Vector((0, 0, AXLE))
    for part in (
        ring(WHEEL, WHEEL * 0.76, 0.034, tyre()),
        ring(WHEEL * 0.78, WHEEL * 0.66, 0.026, orange),
        ring(0.036, 0.0, 0.03, orange),
    ):
        part.location = hub
    for k in range(SPOKES):
        a = turn + 2 * math.pi * k / SPOKES
        reach = Vector((math.sin(a), 0, math.cos(a)))
        tube([hub + reach * 0.02, hub + reach * WHEEL * 0.7], 0.011, orange, smooth=False)
    box(-0.085, 0.085, -0.06, 0.06, -PLATE - 0.022, -PLATE + 0.01, metal, 0.005, 4)
    lathe([(0, 0), (0.045, 0), (0.045, 0.03), (0, 0.03)], metal, (0, 0, -PLATE - 0.05), 48)
    for y in (-0.05, 0.05):
        cheek = [
            (-0.05, -PLATE - 0.045),
            (0.05, -PLATE - 0.045),
            (0.024, AXLE - 0.012),
            (0, AXLE - 0.026),
            (-0.024, AXLE - 0.012),
        ]
        fit.slab([cheek], y - 0.006, y + 0.006, metal, 0.003)
    bolt = lathe([(0, -0.066), (0.014, -0.066), (0.018, -0.06), (0.018, 0.06), (0, 0.06)], metal, hub, 32)
    bolt.rotation_euler = (math.pi / 2, 0, 0)


def arm(degrees):
    """Where the handle's tube goes from its foot, pressed down by so many degrees."""
    a = math.radians(degrees)
    way = [
        (0, 0),
        (0, 0.13),
        *[
            (0.17 - 0.17 * math.cos(t), 0.13 + 0.17 * math.sin(t))
            for t in [math.pi / 2 * k / 12 for k in range(1, 13)]
        ],
        (0.34, 0.30),
    ]
    return [
        (FOOT + x * math.cos(a) + z * math.sin(a), POST + z * math.cos(a) - x * math.sin(a)) for x, z in way
    ]


def handle(degrees, only_grip=False):
    line, tilt = arm(degrees), math.radians(degrees)
    collar = [(FOOT + k * math.sin(tilt), POST + k * math.cos(tilt)) for k in (-0.02, 0.03)]
    x, z = line[-1]
    y0, y1 = FRONT + 0.03, BACK - 0.03
    metal = mat("#000000") if only_grip else brass()
    for y in (y0, y1):
        parts = [tube([(px, y, pz) for px, pz in line], 0.032, metal, smooth=False)]
        parts.append(
            tube(
                [(px, y, pz) for px, pz in collar],
                0.042,
                metal,
                smooth=False,
            )
        )
        for part in parts:
            part.is_holdout = only_grip
    ends = tube([(x, y0 - 0.04, z), (x, y1 + 0.04, z)], 0.03, metal, smooth=False)
    ends.is_holdout = only_grip
    skin = mat("#f2f2f2", 0.4, Coat_Weight=0.3) if only_grip else leathered()
    grip = [
        (0, y0 + 0.03),
        (0.046, y0 + 0.032),
        (0.054, y0 + 0.05),
        (0.054, y1 - 0.05),
        (0.046, y1 - 0.032),
        (0, y1 - 0.03),
    ]
    o = lathe(grip, skin, (x, 0, z), 64)
    o.rotation_euler = (-math.pi / 2, 0, 0)


def lean():
    """Every thing built so far, baked and leant back, so that its front stays true and its depth is seen."""
    leant = Matrix(((1, RIGHT, 0, 0), (0, 1, 0, 0), (0, UP, 1, 0), (0, 0, 0, 1)))
    seen = bpy.context.evaluated_depsgraph_get()
    seen.update()
    for o in [o for o in bpy.context.scene.objects if o.type in {"MESH", "CURVE"}]:
        shape = bpy.data.meshes.new_from_object(o.evaluated_get(seen), depsgraph=seen)
        shape.transform(leant @ o.matrix_world)
        link(bpy.data.objects.new("leant", shape)).is_holdout = o.is_holdout
        bpy.data.objects.remove(o)


def light():
    world(power=0.75, hdr="interior.exr", turn=2.2)
    area((-3, -4, 4.5), (0, 0, 0), 330, 2.6, col=(1, 0.95, 0.87))
    area((3.5, -3, 1.2), (0, 0, 0), 60, 1.6, col=(1, 0.86, 0.68))


def picture_of(out, frame, build):
    """One piece in its own frame of points: left, right, bottom, top."""
    for o in list(bpy.context.scene.objects):
        if o.type in {"MESH", "CURVE", "CAMERA", "EMPTY"}:
            bpy.data.objects.remove(o)
    build()
    lean()
    x0, x1, z0, z1 = frame
    c = bpy.data.cameras.new("c")
    c.type, c.ortho_scale = "ORTHO", max(x1 - x0, z1 - z0) / 100
    o = link(bpy.data.objects.new("c", c))
    o.location, o.rotation_euler = ((x0 + x1) / 200, -6, (z0 + z1) / 200), (math.pi / 2, 0, 0)
    s = bpy.context.scene
    s.camera = o
    s.render.resolution_x, s.render.resolution_y = (x1 - x0) * DOTS, (z1 - z0) * DOTS
    s.render.filepath = out
    shoot()


if __name__ == "__main__":
    given = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    folder, spp, *asked = given if len(given) > 1 else ("", "")
    if not spp.isdigit() or not set(asked) <= set(PIECES):
        raise SystemExit(__doc__)
    s = start(folder, 100, 100, int(spp), 0.15)
    s.render.film_transparent = True
    s.render.image_settings.color_mode = "RGBA"
    light()
    single = {"deck": lambda: deck(0, LONG / 100), "end": end, "band": band}
    for piece in asked or PIECES:
        if piece in single:
            picture_of(f"{folder}/{piece}.png", FRAMES[piece], single[piece])
        elif piece == "wheel":
            for k in range(TURNS):
                picture_of(
                    f"{folder}/wheel{k:02}.png",
                    FRAMES[piece],
                    lambda k=k: wheel(2 * math.pi / SPOKES * k / TURNS),
                )
        else:
            for k, degrees in enumerate(range(LEAST, MOST + 1)):
                picture_of(
                    f"{folder}/{piece}{k:02}.png",
                    FRAMES["handle"],
                    lambda d=degrees, g=piece == "grip": handle(d, g),
                )
