"""The wall the papers stand on: a shelf of a reading room's rack for journals, one row of it.

blender -b --factory-startup -P rack.py -- OUT.png SAMPLES day|night
A sloping board with a lip of walnut that holds the papers, and under it a rail for their names. The rows
above and below it are there too, for their light and shade, so the picture repeats downwards; develop.py finishes
it, and the app lays it side
by side, every other time mirrored. 2 pixels are a point of the app, 1000 points a metre.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from studio import *

WIDE, HIGH = 1.6, 0.336  # metres of the picture
TILT = math.radians(16)  # the viewer looks down a little, and sees the ledge
PITCH = HIGH / math.cos(TILT)
RAIL, LIP, LEDGE = (
    0.080,
    0.013,
    0.052,
)  # metres: the rail's height, the lip's over the ledge, the ledge's depth
LEAN = 0.05  # how far back the board goes to its top
SIDE = 3.0  # beyond the picture on each side, so that the light is even across


def row(z, board, edge, rail, glow):
    """One shelf; z is the foot of its rail."""
    ledge = z + RAIL
    box(-SIDE, SIDE, -LEDGE, 0.02, z, ledge - 0.012, rail, 0.0015)
    box(-SIDE, SIDE, -LEDGE - 0.004, 0.02, ledge - 0.012, ledge, edge, 0.0015)
    box(-SIDE, SIDE, -LEDGE - 0.004, -LEDGE + 0.006, ledge, ledge + LIP, edge, 0.0025)
    top = z + PITCH
    mesh(
        [
            (-SIDE, -0.012, ledge),
            (SIDE, -0.012, ledge),
            (SIDE, LEAN - 0.012, top),
            (-SIDE, LEAN - 0.012, top),
        ],
        [(0, 1, 2, 3)],
        board,
    )
    # A line of light hidden under the rail, for the papers of the shelf below.
    lamp = bpy.data.lights.new("strip", "AREA")
    lamp.shape, lamp.size, lamp.size_y = "RECTANGLE", 2 * SIDE, 0.008
    lamp.energy, lamp.color = glow, (1, 0.83, 0.62)
    o = link(bpy.data.objects.new("strip", lamp))
    o.location, o.rotation_euler = (0, -LEDGE + 0.018, z - 0.002), (math.radians(24), 0, 0)


def main(out, samples, is_night):
    start(out, int(WIDE * 2000), int(HIGH * 2000), samples)
    # Papers are white: the wall behind them is quiet, and only the ledge is of the house's walnut.
    board = plaster("#4b382b" if is_night else "#e9e1d3")
    rail = plaster("#3f2f24" if is_night else "#eee7da")
    edge = oak("x", ("#5d3b26", "#744a30", "#8a5b3c"), 0.34)
    for n in range(-2, 4):
        row((n - 0.5) * PITCH, board, edge, rail, 7 if is_night else 5)
    # From high in front, so that every ledge throws its shade on what is under it.
    if is_night:
        area((0, -1.7, 2.3), (0, 0, 0), 70, 7, 0.7, (1, 0.80, 0.58))
    else:
        area((0, -1.9, 2.5), (0, 0, 0), 330, 7, 0.9, (1, 0.955, 0.89))
        area((0, -3.4, 0.2), (0, 0, 0), 90, 7, 2.5, (0.93, 0.96, 1))
    camera = bpy.data.cameras.new("c")
    camera.type, camera.ortho_scale = "ORTHO", WIDE
    eye = link(bpy.data.objects.new("c", camera))
    # The picture begins under the rail of the shelf above, where a seam does not show.
    top = Vector((0, -LEDGE, PITCH / 2))
    ahead = Vector((0, math.cos(TILT), -math.sin(TILT)))
    up = Vector((0, math.sin(TILT), math.cos(TILT)))
    eye.location = top - up * HIGH / 2 - ahead * 3
    eye.rotation_euler = (math.pi / 2 - TILT, 0, 0)
    bpy.context.scene.camera = eye
    shoot()


if __name__ == "__main__":
    out, samples, hour = sys.argv[sys.argv.index("--") + 1 :]
    main(out, int(samples), hour == "night")
