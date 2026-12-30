"""The classroom of the papers: its board, and the ledge the papers stand on.

blender -b --factory-startup -P classroom.py -- OUT.png WIDTH HEIGHT SAMPLES board|ledge day|night
The board fills the room and has a sill with chalk at its foot (CourseBoard.swift knows how high). The ledge is a strip
as wide as it likes, 2400x32; the app draws its shade on the board.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from studio import *

WIDE = 3.2  # metres of the board in the picture
SILL = 0.10  # metres from the picture's foot to the top of the sill
SIDE = 4.0  # beyond the picture on each side, so that the light is even across
# The ledge, and how much from above it is seen.
LEDGE_WIDE, DEPTH, THICK, TILT = 2.4, 0.06, 0.0195, math.radians(12)
# The board, from wiped clean to dusty.
SLATE = ("#2b3031", "#343a3b", "#454c4d")
PALE = ("#b3c3b7", "#bfccc1", "#cfd9d0")


def written_on(tones):
    """A board that was wiped many times: the dust lies in long strokes."""
    m = mat(tones[1], 0.85, name="board")
    _n, l, b = nodes(m)
    dust = noise(m, coords(m, (0.7, 1, 1.6), (0, 0.5, 0)), 2.4, 9, 0.62, 1.6)
    l.new(ramp(m, dust, [(0.30, tones[0]), (0.52, tones[1]), (0.80, tones[2])]), b.inputs["Base Color"])
    bump(m, noise(m, coords(m), 340, 4), 0.12, 0.0006)
    return m


def stick(x, turn, m, long=0.07):
    """A piece of chalk that was put down in passing."""
    y, z, r = -0.05, 0.0055, 0.0055
    dx, dy = math.cos(turn) * long / 2, math.sin(turn) * long / 2
    tube([(x - dx, y - dy, z), (x + dx, y + dy, z)], r, m, smooth=False)


def sill(wood):
    box(-SIDE, SIDE, -0.10, 0, -0.03, 0, wood, 0.002, 4)
    white, red = mat("#f2f0ea", 0.95), mat("#cc3b21", 0.95)
    for x, turn, m in ((-1.36, 0.1, white), (-1.23, -0.2, white), (-1.05, 0.05, red), (1.30, -0.1, white)):
        stick(x, turn, m)
    box(0.98, 1.13, -0.075, -0.03, 0, 0.034, mat("#8b8781", 1), 0.006, 4)
    box(0.98, 1.13, -0.075, -0.03, 0.034, 0.05, wood, 0.004, 4)


def light(is_night, middle):
    if is_night:
        area((-2.6, -3.0, 3.4), (0, 0, middle), 210, 2.2, 1.6, (1, 0.975, 0.93))
        area((2.2, -4, 1.2), (0, 0, middle), 45, 4, 3, (0.93, 0.97, 1))
        world("#ffffff", 0.22)
    else:
        area((-2.8, -3.6, 3.4), (0, 0, middle), 260, 3.4, 2.4, (1, 0.985, 0.955))
        area((2.4, -4, 1.4), (0, 0, middle), 120, 4, 3, (0.97, 0.99, 1))
        world("#ffffff", 0.62)


def board(is_night, tall):
    box(-SIDE, SIDE, 0, 0.03, -1.5, 5, written_on(SLATE if is_night else PALE), 0)
    sill(oak("x", ASH, 0.36))
    middle = tall / 2 - SILL
    light(is_night, middle)
    front(WIDE, 0, middle, middle + 0.2)


def ledge(is_night, tall):
    box(-SIDE, SIDE, -DEPTH, 0, -THICK, 0, oak("x", ASH, 0.36), 0.0016, 4)
    light(is_night, 0)
    camera = bpy.data.cameras.new("c")
    camera.type, camera.ortho_scale = "ORTHO", LEDGE_WIDE
    eye = link(bpy.data.objects.new("c", camera))
    ahead, up = Vector((0, math.cos(TILT), -math.sin(TILT))), Vector((0, math.sin(TILT), math.cos(TILT)))
    # The strip ends at the front's lower edge; behind, it ends at the board.
    eye.location = Vector((0, -DEPTH, -THICK)) + up * tall / 2 - ahead * 3
    eye.rotation_euler = (math.pi / 2 - TILT, 0, 0)
    bpy.context.scene.camera = eye


def main(out, width, height, samples, piece, hour):
    start(out, width, height, samples)
    make, wide = {"board": (board, WIDE), "ledge": (ledge, LEDGE_WIDE)}[piece]
    make(hour == "night", wide * height / width)
    shoot()


if __name__ == "__main__":
    asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(asked) != 6 or asked[4] not in ("board", "ledge") or asked[5] not in ("day", "night"):
        raise SystemExit(__doc__)
    main(asked[0], int(asked[1]), int(asked[2]), int(asked[3]), asked[4], asked[5])
