"""Where the globe of Zetesis stands: on the long bench, in a ring of ash on four legs of black steel.

blender -b --factory-startup --python-exit-code 1 -P globeroom.py -- OUT WIDTH SAMPLES room|stand day|night
room is the whole picture; stand is only what is seen of the stand before the globe, for the app to lay over it. develop.py makes both ready. The app
draws the globe itself (Views/Globe), over a plain ball of the same size, from the same eye: see GlobePhotograph.swift.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import plants
import shopfit as fit
import walls
from studio import *

BALL = 0.26  # metres, from the middle of the globe to its sea
AWAY = 5.2  # from the eye to the middle, in the globe's own measure: GlobeCamera.farthest
OPENING = math.radians(30)  # what the app sees from top to foot: GlobeCamera.opening
TALL, WIDE = 1.25, 2.5  # of the picture, for the height of that view
RING = 0.165  # from the middle of the ring to where the ball rests on it
FOOT = 0.085  # from there to the bench

MIDDLE = FOOT + math.sqrt(BALL**2 - RING**2)  # of the globe, over the bench


def eye():
    c = bpy.data.cameras.new("c")
    o = link(bpy.data.objects.new("c", c))
    o.location, o.rotation_euler = (0, -AWAY * BALL, MIDDLE), (math.pi / 2, 0, 0)
    c.sensor_fit, c.sensor_height = "VERTICAL", 24
    c.lens = 12 / (math.tan(OPENING / 2) * TALL)
    c.clip_start = 0.01
    bpy.context.scene.camera = o


def stand():
    """What it is made of: a turned ring under the ball, a second on the bench, and four rods between them."""
    ash, black = oak("x", ("#c6b8a4", "#cdc0ad", "#d3c7b5"), 0.34), mat("#1d1e20", 0.42, 0.6, name="black")
    top = FOOT + 0.004
    ring = [(RING - 0.006, top - 0.004), (RING + 0.004, top + 0.004), (RING + 0.022, top + 0.002), (RING + 0.027, top - 0.004),
            (RING + 0.027, top - 0.02), (RING + 0.022, top - 0.026), (RING - 0.002, top - 0.026), (RING - 0.007, top - 0.02), (RING - 0.006, top - 0.004)]
    low = [(RING - 0.012, 0.0), (RING - 0.012, 0.012), (RING - 0.008, 0.016), (RING + 0.032, 0.016), (RING + 0.037, 0.011), (RING + 0.037, 0.0)]
    for turned in (ring, low):
        lathe(turned, ash, (0, 0, 0), 192)
    for turn in (45, 135, 225, 315):
        x, y = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        tube([((RING + 0.014) * x, (RING + 0.014) * y, 0.014), ((RING + 0.01) * x, (RING + 0.01) * y, top - 0.02)], 0.0055, black)


def ball(night):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=192, ring_count=96, radius=BALL, location=(0, 0, MIDDLE))
    o = bpy.context.object
    bpy.ops.object.shade_smooth()
    o.data.materials.append(mat("#5c564f" if night else "#c3c2b9", 0.5))
    return o


def around(night):
    back = 0.52
    box(-9, 9, back, back + 0.1, -3, 8, walls.limewash(night), 0)
    box(-9, 9, -3, back, -0.05, 0, oak("x", ASH, 0.34), 0.005, 5)
    walls.lamp(0.70, 0.24, night)
    walls.papers(0.50, -0.02, 7, 5)
    books = fit.Books(23)
    books.pile(-0.60, 0.12, 0, 5, 0.19, 0.25)
    books.build()
    plants.tree((-0.86, 0.26, 0), 0.5, "summer", 8, leaf=1.0, levels=3)


def light(night):
    if night:
        world("#c9c1b9", 0.16)
        area((1.5, -2.4, 2.6), (0, 0, 0.3), 52, 1.4, col=(1, 0.91, 0.82))
        return
    walls.light(False)
    walls.through_a_window()


def main(out, width, samples, what, hour):
    night = hour == "night"
    s = start(out, width, round(width * TALL / WIDE), samples, 0.2)
    s.cycles.sample_clamp_indirect = 4
    around(night)
    others = set(s.objects)
    globe = ball(night)
    stand()
    light(night)
    eye()
    if what == "stand":
        walls.clear()
        for o in others:
            o.visible_camera = False
        globe.is_holdout = True
    else:
        # Only its shade is in the picture: from near, the app's globe does not cover all of this one.
        globe.visible_camera = False
    shoot()


if __name__ == "__main__":
    asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(asked) != 5 or asked[3] not in ("room", "stand") or asked[4] not in ("day", "night"):
        raise SystemExit(__doc__)
    main(asked[0], int(asked[1]), int(asked[2]), *asked[3:])
