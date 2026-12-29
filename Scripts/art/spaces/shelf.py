"""The bookcase of the shelves: one shelf of it, as wide as it likes.

blender -b --factory-startup -P shelf.py -- OUT.png SAMPLES day|night
A back of upright boards, a line of light hidden under the shelf above, and a thick board the books stand on, seen a
little from over it. The shelves above and below are there too, for their light and shade, so the picture repeats
downwards; the app lays it side by side, every other time mirrored, and stretches the back, whose grain is upright,
to the height of its books (ShelfCase.swift, which knows the measures below). 2 pixels are a point, 1000 points a metre.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from studio import *

WIDE, HIGH = 1.6, 0.340  # metres of the picture
TILT = math.radians(9)  # the viewer looks down a little, and sees what the books stand on
PITCH = HIGH / math.cos(TILT)
DEPTH, THICK = 0.128, 0.0203  # metres: 20 points of the picture each
SIDE = 2.6  # beyond the picture on each side, so that the light is even across
PLANK = 0.142  # metres: an upright board of the back


def planks(tone, pores):
    """The back: narrow boards side by side, each from another part of the tree."""
    R = random.Random(12)
    count = math.ceil(2 * SIDE / PLANK)
    for n in range(count):
        x = -SIDE + n * PLANK
        wood = oak("z", tone, 0.62)
        for node in wood.node_tree.nodes:
            if node.type == "MAPPING":
                node.inputs["Location"].default_value = [R.uniform(-9, 9) for _ in range(3)]
            elif node.type == "MIX":  # the pores, which would come through between the books
                node.inputs["Factor"].default_value = pores
        box(x, x + PLANK, 0, 0.012, -2 * PITCH, 3 * PITCH, wood, 0.0008)


def shelf(foot, wood, glow, warmth):
    """One shelf; `foot` is where its front ends, over the books of the next."""
    box(-SIDE, SIDE, -DEPTH, 0.004, foot, foot + THICK, wood, 0.0018, 4)
    lamp = bpy.data.lights.new("strip", "AREA")
    lamp.shape, lamp.size, lamp.size_y = "RECTANGLE", 2 * SIDE, 0.01
    lamp.energy, lamp.color = glow, warmth
    o = link(bpy.data.objects.new("strip", lamp))
    o.location, o.rotation_euler = (0, -DEPTH + 0.03, foot - 0.002), (math.radians(28), 0, 0)


def main(out, samples, is_night):
    start(out, int(WIDE * 2000), int(HIGH * 2000), samples)
    if is_night:
        planks(("#46311f", "#503a29", "#5a4330"), 0.4)
        board = oak("x", ("#4f311f", "#633f29", "#775036"), 0.36)
    else:
        planks(("#d8bd92", "#ddc49b", "#e3cca6"), 0.16)
        board = oak("x", ("#5d3b26", "#744a30", "#8a5b3c"), 0.34)
    for n in range(-1, 3):
        shelf(
            (n - 0.5) * PITCH, board, 11 if is_night else 9, (1, 0.76, 0.52) if is_night else (1, 0.90, 0.70)
        )
    if is_night:
        area((0, -1.8, 1.6), (0, 0, 0), 40, 7, 0.8, (1, 0.80, 0.60))
        area((0, -3.4, -0.2), (0, 0, 0), 26, 7, 2.0, (1, 0.82, 0.64))
    else:
        area((0, -1.5, 2.6), (0, 0, 0), 185, 7, 0.9, (1, 0.96, 0.86))
        area((0, -3.4, -0.2), (0, 0, 0), 74, 7, 2.5, (1, 0.985, 0.95))
    camera = bpy.data.cameras.new("c")
    camera.type, camera.ortho_scale = "ORTHO", WIDE
    eye = link(bpy.data.objects.new("c", camera))
    # The picture begins a hair inside the front of the shelf above: the dark line under it hides the seam.
    top = Vector((0, -DEPTH, PITCH / 2 + 0.001))
    ahead = Vector((0, math.cos(TILT), -math.sin(TILT)))
    up = Vector((0, math.sin(TILT), math.cos(TILT)))
    eye.location = top - up * HIGH / 2 - ahead * 3
    eye.rotation_euler = (math.pi / 2 - TILT, 0, 0)
    bpy.context.scene.camera = eye
    shoot()


if __name__ == "__main__":
    asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(asked) != 3 or asked[2] not in ("day", "night"):
        raise SystemExit(__doc__)
    main(asked[0], int(asked[1]), asked[2] == "night")
