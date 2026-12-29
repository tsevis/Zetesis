"""The three libraries of the first room, each a piece that joins itself on every side: two bays wide, a storey tall.

blender -b --factory-startup --python-exit-code 1 -P halls.py -- OUT HEIGHT SAMPLES national|university|dexion wall|books [night]
wall   the library without its books
books  the light on their backs, for develop_halls.py to make a shade of

A metre is 100 units of the app's HallPlan, which has the same measures as hallparts.py.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import hallparts as part
from studio import area, box, link, mat, shoot, start, sun, world

BAYS = 2
#: Of the bays and storeys beside those in the picture, for their shade and light.
ROUND, OVER = 2, 1
LIGHTS = {
    # The sky and its colour, the sun, the light from the room, the lamps' own brightness, what each throws on its books.
    ("national", False): (0.8, "#fffaf2", 2.3, 0.6, 6, 7),
    ("national", True): (0.1, "#c4c0bc", 0, 0.75, 14, 13),
    ("university", False): (0.8, "#fbf9f5", 1.7, 0.3, 1.5, 1.6),
    ("university", True): (0.08, "#c4c2c0", 0, 0.42, 3.2, 8),
    ("dexion", False): (0.66, "#eef3f1", 1.0, 0.4, 6, 5),
    ("dexion", True): (0.05, "#9db2b8", 0, 0.3, 9, 8),
}
WARM, TUBE = (1, 0.93, 0.86), (0.9, 1, 0.93)


def seen(width, height, cx, cz):
    """Straight on and from very far: what is near is no larger, so the piece joins the next."""
    c = bpy.data.cameras.new("c")
    c.type, c.ortho_scale = "ORTHO", max(width, height)
    o = link(bpy.data.objects.new("c", c))
    o.location, o.rotation_euler = (cx, -8, cz), (math.pi / 2, 0, 0)
    bpy.context.scene.camera = o


def again(first, dx, dz):
    for o in first:
        copy = o.copy()
        copy.location = (o.location.x + dx, o.location.y, o.location.z + dz)
        link(copy)


def lamp(style, power):
    if style == "dexion":
        return area((0.5, -0.27, 2.41), (0.5, -0.02, 1.2), power, 0.8, 0.03, TUBE)
    if style == "university":
        return area((0.5, -0.2, 2.42), (0.5, 0.05, 1.2), power, 0.12, col=WARM)
    return area((0.5, -0.27, 2.39), (0.5, 0.0, 1.0), power, 0.3, 0.05, WARM)


def white_books():
    for k in range(part.SHELVES):
        z = part.SHELF + part.STEP * k
        box(part.POST, 1 - part.POST, 0, 0.2, z, z + 0.27, mat("#d8d8d8", 0.8, name="books"), 0)


def hall(style, night, books):
    sky, tint, day, room, glow, thrown = LIGHTS[style, night]
    every = set()
    for bay in range(BAYS):
        part.STYLES[style](bay + 1.0, glow)
        if books:
            white_books()
        lamp(style, thrown)
        new = [o for o in bpy.context.scene.objects if o not in every]
        for o in new:
            o.location.x += bay
        every.update(new)
    first = list(every)
    for storey in range(-OVER, OVER + 1):
        for pair in range(-ROUND, ROUND + 1):
            if storey or pair:
                again(first, pair * BAYS, storey * part.STOREY)
    world(tint, sky)
    sun((0.12, 1, -0.16), room, 40, WARM if night and style != "dexion" else (1, 0.982, 0.955))
    if day:
        sun((0.42, 0.8, -0.52), day, 9, (1, 0.973, 0.928) if style != "dexion" else (0.94, 0.98, 1))


if __name__ == "__main__":
    asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if (
        len(asked) < 5
        or asked[3] not in part.STYLES
        or asked[4] not in ("wall", "books")
        or asked[5:] not in ([], ["night"])
    ):
        raise SystemExit(__doc__)
    out, tall, spp, style, what, *night = asked
    s = start(out, round(int(tall) * BAYS / part.STOREY), int(tall), int(spp), 0.15)
    s.cycles.sample_clamp_indirect = 3
    seen(BAYS, part.STOREY, BAYS / 2, part.STOREY / 2)
    hall(style, bool(night), what == "books")
    shoot()
