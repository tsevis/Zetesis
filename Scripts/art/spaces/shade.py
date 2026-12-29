"""What the shop window needs when its books are changed: a blind of linen, and a bell on the wall to ring for it.

blender -b --factory-startup --python-exit-code 1 -P shade.py -- OUT SAMPLES blind|hook|bell
The shop's picture has 547 points of the app to a metre. The blind has 2 pixels for each; the hook and the bell have 4,
for the app shows them larger than they would be (WindowPlace.swift).
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import shopfit as fit
from studio import *

GLASS = (2.67, 1.175)  # metres of the blind that can be seen
WALL = 0.2  # metres of wall about the bell


def linen():
    """Coarse cloth with the shop's lamps behind it: thin and thick threads, and a glow that falls off to the sides."""
    m = mat("#e9dcc2", 0.95, name="linen")
    n, l, b = nodes(m)
    warp = noise(m, coords(m, (420, 1, 5)), 1, 4, 0.65)
    weft = noise(m, coords(m, (5, 1, 420)), 1, 4, 0.65)
    both = n.new("ShaderNodeMath")
    both.operation = "ADD"
    l.new(warp, both.inputs[0])
    l.new(weft, both.inputs[1])
    half = n.new("ShaderNodeMath")
    half.operation = "MULTIPLY"
    half.inputs[1].default_value = 0.5
    l.new(both.outputs[0], half.inputs[0])
    l.new(
        ramp(m, half.outputs[0], [(0.36, "#d9b47a"), (0.5, "#efd09a"), (0.64, "#fbe6bd")]),
        b.inputs["Base Color"],
    )
    bump(m, half.outputs[0], 0.35, 0.0008)
    return m


def blind():
    wide, high = GLASS
    start(
        sys.argv[-3],
        round(wide * 547 * 2),
        round(high * 547 * 2),
        int(sys.argv[-2]),
        0.15,
        "AgX - Base Contrast",
    )
    front(wide, 0, high / 2, high / 2, 6)
    box(-1.5, 1.5, 0, 0.001, 0.03, 1.4, linen(), 0)
    box(-1.5, 1.5, -0.009, 0.007, 0.0, 0.034, oak("x", ("#8a5a38", "#a06c45", "#b48057"), 0.4), 0.005, 5)
    brass = fit.metal()
    ring = [
        (0.019 * math.cos(a), -0.014, 0.068 + 0.019 * math.sin(a))
        for a in (2 * math.pi * i / 40 for i in range(40))
    ]
    tube(ring, 0.0028, brass, cyclic=True)
    world("#ffe9c4", 0.72)
    # The lamps of the shop, as the cloth shows them.
    for x in (-0.78, 0, 0.78):
        area((x, -0.7, 0.95), (x, 0, 0.8), 6, 0.3, col=(1, 0.8, 0.52))


def on_the_wall():
    start(sys.argv[-3], round(WALL * 547 * 4), round(WALL * 547 * 4), int(sys.argv[-2]))
    bpy.context.scene.render.film_transparent = True
    bpy.context.scene.render.image_settings.color_mode = "RGBA"
    front(WALL, 0, 0, 0.05, 4)
    world("#f4eee4", 0.75)
    area((-0.6, -1.1, 0.9), (0, 0, 0), 9, 0.5, col=(1, 0.95, 0.86))
    area((0.9, -0.8, 0.3), (0, 0, 0), 2.5, 0.2)


def hook():
    """A plate on the stone and an arm that bends out of it; the bell hangs from its end, at (0, 0.06)."""
    on_the_wall()
    box(-0.5, 0.5, 0.03, 0.04, -0.5, 0.5, mat("#b5aca0", 0.9), 0).is_shadow_catcher = True
    brass = fit.metal()
    box(-0.079, -0.061, 0.022, 0.03, 0.022, 0.088, brass, 0.004, 4)
    arm = [(-0.07, 0.02, 0.055), (-0.068, 0.004, 0.064)]
    arm += [
        (-0.034 + 0.034 * math.cos(a), 0, 0.06 + 0.026 * math.sin(a))
        for a in (math.pi * (1 - i / 24) for i in range(25))
    ]
    tube(arm, 0.0032, brass)
    for z in (0.031, 0.079):
        ball((-0.07, 0.02, z), 0.0028, brass)


def ball(at, r, m):
    lathe(
        [(max(1e-5, r * math.sin(math.pi * i / 16)), -r * math.cos(math.pi * i / 16)) for i in range(17)],
        m,
        at,
        32,
    )


def bell():
    on_the_wall()
    brass = fit.metal()
    outer = [
        (0.0, 0.040),
        (0.010, 0.039),
        (0.017, 0.034),
        (0.021, 0.024),
        (0.0235, 0.008),
        (0.027, -0.010),
        (0.034, -0.026),
        (0.040, -0.034),
        (0.0405, -0.037),
    ]
    inner = [(0.037, -0.036), (0.030, -0.024), (0.022, -0.006), (0.018, 0.02), (0, 0.034)]
    lathe(outer + inner, brass, (0, 0, 0), 128)
    for r, z in ((0.0245, 0.004), (0.0358, -0.0285)):
        tube(
            [(r * math.cos(a), r * math.sin(a), z) for a in (2 * math.pi * i / 96 for i in range(96))],
            0.0009,
            brass,
            cyclic=True,
        )
    loop = [
        (0.006 * math.cos(a), 0, 0.0505 + 0.0085 * math.sin(a))
        for a in (2 * math.pi * i / 32 for i in range(32))
    ]
    tube(loop, 0.0016, brass, cyclic=True)
    ball((0, 0, -0.040), 0.0075, mat("#3a2c20", 0.4, 0.6))
    # A cord to pull.
    tube([(0, 0, -0.045), (0, 0, -0.078)], 0.0012, mat("#8d2f1d", 0.8))
    ball((0, 0, -0.082), 0.0055, mat("#8d2f1d", 0.7))


if __name__ == "__main__":
    {"blind": blind, "hook": hook, "bell": bell}[sys.argv[-1]]()
    shoot()
