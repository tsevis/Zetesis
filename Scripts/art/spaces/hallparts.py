"""What the three libraries of halls.py are built of: one bay of each, a metre wide and one storey tall.

A bay stands between x = 0 and x = 1, its floor at z = 0. Its uprights stand on its left edge only: the next bay
brings those of the right. Books stand on boards at SHELF + k * STEP, their faces at y = 0.
"""

import math

import shopfit as fit
from studio import box, bump, coords, lathe, lin, mat, nodes, noise, ramp, stone, tube

STOREY, SHELF, STEP, SHELVES = 2.70, 0.50, 0.36, 5
TOP = SHELF + STEP * SHELVES  # under the last board
POST = 0.04
BOARD, DEEP = 0.025, 0.28

WALNUT = ("#3a2013", "#5b351f", "#7a4b2d")
OAK = ("#a97c4e", "#c1956a", "#d3ad82")


def wood(axis, tones, rough=0.38, shift=0.0):
    """Grain along `axis`; `shift` takes it from elsewhere in the tree, so two boards are not one."""
    m = mat(tones[1], rough, name="wood", Coat_Weight=0.18, Coat_Roughness=0.3)
    n, l, b = nodes(m)
    at = "xyz".index(axis)

    def along(slow, fast):
        v = coords(m, tuple(slow if i == at else fast for i in range(3)))
        v.node.inputs["Location"].default_value = (shift * 7.3, shift * 3.1, shift * 5.7)
        return v

    figure = noise(m, along(0.5, 8), 1.6, 9, 0.62, 1.6)
    grain = noise(m, along(2.0, 160), 1.1, 5, 0.7)
    mix = n.new("ShaderNodeMix")
    mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
    mix.inputs["Factor"].default_value = 0.55
    l.new(ramp(m, figure, [(0.28, tones[0]), (0.5, tones[1]), (0.74, tones[2])]), mix.inputs[6])
    l.new(ramp(m, grain, [(0.3, "#8f7355"), (0.54, "#ffffff")]), mix.inputs[7])
    l.new(mix.outputs[2], b.inputs["Base Color"])
    bump(m, grain, 0.2, 0.0008)
    return m


def painted(color, rough=0.42, worn=0.12):
    """Enamel on steel, not quite even."""
    m = mat(color, rough, name="enamel")
    v = coords(m)
    n, l, b = nodes(m)
    mix = n.new("ShaderNodeMix")
    mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
    mix.inputs["Factor"].default_value = worn * 3
    mix.inputs[6].default_value = lin(color)
    l.new(ramp(m, noise(m, v, 5, 9, 0.7, 0.8), [(0.3, "#b9b4a8"), (0.6, "#ffffff")]), mix.inputs[7])
    l.new(mix.outputs[2], b.inputs["Base Color"])
    bump(m, noise(m, v, 300, 3), 0.06, 0.0005)
    return m


def boards(m, y0=0.0, bevel=0.004):
    for k in range(SHELVES + 1):
        z = SHELF + STEP * k
        box(POST, 1 - POST, y0, DEEP, z - BOARD, z, m[k % len(m)], bevel, 4)


def steps(profile, m, x0=0.0, x1=1.0):
    """A moulding out of square steps: how far each stands out, and from where to where it goes up."""
    for out, low, high in profile:
        box(x0, x1, -out, DEEP + 0.02, low, high, m, 0.004, 4)


def railing(m, rail, top=0.44, every=16, knops=None):
    """Along the edge of the gallery, before the cupboards: it hides no book."""
    y = -0.46
    tube([(0, y, top), (1, y, top)], 0.017, rail, smooth=False)
    tube([(0, y, 0.045), (1, y, 0.045)], 0.009, m, smooth=False)
    tube([(0, y, top - 0.075), (1, y, top - 0.075)], 0.006, m, smooth=False)
    for i in range(every):
        x = (i + 0.5) / every
        tube([(x, y, 0), (x, y, top)], 0.0055, m, smooth=False)
        if knops:
            lathe(
                [(0.0055, -0.02), (0.011, -0.008), (0.013, 0), (0.011, 0.008), (0.0055, 0.02)],
                knops,
                (x, y, 0.2),
                24,
            )
            ring = [
                (x + 0.5 / every + 0.021 * math.cos(a), y, top - 0.041 + 0.021 * math.sin(a))
                for a in (math.pi * k / 4 for k in range(8))
            ]
            tube(ring, 0.0035, m, cyclic=True)


# The national library: carved walnut, galleries behind iron and brass, a brass lamp over every bay.


def pilaster(m, brass):
    box(-POST, POST, -0.02, DEEP, 0, 2.34, m, 0.002)
    box(-0.052, 0.052, -0.055, -0.02, 0.1, 2.3, m, 0.004, 4)
    for x in (-0.03, -0.01, 0.01, 0.03):
        tube([(x, -0.055, 0.2), (x, -0.055, 2.2)], 0.0065, m, smooth=False)
    for out, wide, low, high in (
        (0.07, 0.062, 0, 0.1),
        (0.064, 0.058, 0.1, 0.13),
        (0.064, 0.056, 2.25, 2.275),
        (0.075, 0.062, 2.29, 2.34),
    ):
        box(-wide, wide, -out, 0, low, high, m, 0.005, 4)
    box(-0.05, 0.05, -0.066, 0, 2.275, 2.29, brass, 0.003)


def cupboard(m, dark, brass, doors=2, top=SHELF - BOARD):
    """Closed doors with raised panels under the lowest shelf."""
    box(POST, 1 - POST, 0.03, DEEP, 0, top, dark, 0)
    wide = (1 - 2 * POST) / doors
    for d in range(doors):
        x0, x1 = POST + d * wide + 0.004, POST + (d + 1) * wide - 0.004
        box(x0, x1, 0.008, 0.03, 0.035, top - 0.006, m, 0.003)
        for a0, a1, z0, z1 in (
            (x0, x1, 0.035, 0.09),
            (x0, x1, top - 0.06, top - 0.006),
            (x0, x0 + 0.055, 0.09, top - 0.06),
            (x1 - 0.055, x1, 0.09, top - 0.06),
        ):
            box(a0, a1, -0.008, 0.012, z0, z1, m, 0.004, 4)
        box(x0 + 0.075, x1 - 0.075, -0.004, 0.012, 0.11, top - 0.08, m, 0.012, 5)
        knob = x1 - 0.028 if d % 2 == 0 else x0 + 0.028
        o = lathe(
            [(0, 0), (0.006, 0), (0.006, 0.012), (0.013, 0.018), (0.011, 0.028), (0, 0.031)],
            brass,
            (knob, -0.008, 0.27),
            32,
        )
        o.rotation_euler = (math.pi / 2, 0, 0)


def picture_lamp(brass, power):
    y, z = -0.27, 2.43
    tube([(0.5, -0.1, 2.5), (0.5, -0.2, 2.53), (0.5, y, 2.5), (0.5, y, z + 0.02)], 0.006, brass)
    o = lathe(
        [(0.0, -0.17), (0.026, -0.17), (0.028, -0.165), (0.028, 0.165), (0.026, 0.17), (0, 0.17)],
        brass,
        (0.5, y, z),
        48,
    )
    o.rotation_euler = (0, math.pi / 2, 0)
    box(0.345, 0.655, y - 0.012, y + 0.02, z - 0.03, z - 0.026, fit.glow((1, 0.78, 0.5), power), 0)


def national(shift, lit):
    upright, dark = wood("z", WALNUT, shift=shift), wood("z", ("#24130b", "#351f12", "#472b1a"), 0.55, shift)
    along = [wood("x", WALNUT, shift=shift + k) for k in range(3)]
    brass, iron = fit.metal(), mat("#17130f", 0.38, 0.85, name="iron")
    box(0, 1, DEEP, DEEP + 0.02, 0, STOREY, dark, 0)
    pilaster(upright, brass)
    boards(along)
    cupboard(upright, dark, brass)
    steps(
        [(0.03, 2.335, 2.43), (0.05, 2.43, 2.44), (0.1, 2.475, 2.5), (0.13, 2.5, 2.52), (0.17, 2.52, 2.58)],
        along[0],
    )
    for i in range(20):
        box(i / 20 + 0.01, i / 20 + 0.036, -0.082, 0, 2.442, 2.475, along[1], 0.002)
    steps([(0.5, 2.58, 2.6), (0.485, 2.6, 2.68), (0.51, 2.68, 2.7)], along[2])
    box(0, 1, -0.4875, -0.48, 2.636, 2.644, brass, 0.001)
    railing(iron, brass, knops=brass)
    picture_lamp(brass, lit)


# The university's reading room: limestone and light oak, an opal globe under every arch.


def drawers(m, dark, brass, across=4, down=3, top=SHELF - BOARD):
    """The card catalogue under the lowest shelf."""
    box(POST, 1 - POST, 0.03, DEEP, 0, top, dark, 0)
    box(POST, 1 - POST, -0.004, 0.03, 0, 0.05, m, 0.002)
    wide, tall = (1 - 2 * POST) / across, (top - 0.05) / down
    card = mat("#efe5cf", 0.9, name="card")
    for i in range(across):
        for j in range(down):
            x0, z0 = POST + i * wide, 0.05 + j * tall
            box(x0 + 0.004, x0 + wide - 0.004, -0.006, 0.03, z0 + 0.004, z0 + tall - 0.004, m, 0.004, 4)
            cx, cz = x0 + wide / 2, z0 + tall * 0.62
            box(cx - 0.04, cx + 0.04, -0.009, 0, cz - 0.017, cz + 0.017, brass, 0.002)
            box(cx - 0.035, cx + 0.035, -0.0105, 0, cz - 0.012, cz + 0.012, card, 0)
            tube(
                [
                    (cx - 0.02, -0.008, cz - 0.04),
                    (cx - 0.012, -0.022, cz - 0.047),
                    (cx + 0.012, -0.022, cz - 0.047),
                    (cx + 0.02, -0.008, cz - 0.04),
                ],
                0.0035,
                brass,
            )


def university(shift, lit):
    pale = stone("#d8cfbf", "#c5bba9", "#e6dfd2")
    upright, along = wood("z", OAK, 0.46, shift), [wood("x", OAK, 0.46, shift + k) for k in range(3)]
    back = wood("z", ("#8a6540", "#a07850", "#b18a60"), 0.6, shift)
    brass, iron = fit.metal(), mat("#24382f", 0.36, 0.2, name="green iron")
    box(0, 1, DEEP, DEEP + 0.02, 0, STOREY, back, 0)
    box(-POST, POST, 0, DEEP, 0, 2.32, upright, 0.002)
    box(-0.05, 0.05, -0.09, 0, 0, 2.34, pale, 0.008, 5)
    box(-0.06, 0.06, -0.105, 0, 0, 0.12, pale, 0.006, 4)
    box(-0.062, 0.062, -0.108, 0, 2.27, 2.31, pale, 0.006, 4)
    boards(along)
    drawers(upright, back, brass)
    box(0, 1, 0.05, 0.07, 2.3, 2.6, mat("#e9dfcc", 0.9, name="lunette"), 0)
    low, high, half = TOP, 2.53, 0.44
    radius = (half**2 + (high - low) ** 2) / (2 * (high - low))
    middle, turn = high - radius, math.asin(half / radius)
    curve = [
        (0.5 + radius * math.sin(a), middle + radius * math.cos(a))
        for a in (turn - 2 * turn * i / 40 for i in range(41))
    ]
    fit.slab([fit.rectangle(0, 1, low - 0.02, 2.6), curve], -0.075, 0.05, pale, 0.004)
    steps([(0.5, 2.58, 2.61), (0.47, 2.61, 2.67), (0.51, 2.67, 2.7)], pale)
    railing(iron, along[1], every=10)
    fit.globe((0.5, -0.03, 2.415), 0.058, lit, brass, 2.52)


# The stacks: slotted angle, steel shelves, concrete and tubes of light.


def slotted(m):
    """Two angles back to back, their slots cut through."""

    def slot(x, z, wide, tall):
        return fit.rounded(
            x - wide / 2,
            x + wide / 2,
            z - tall / 2,
            z + tall / 2,
            min(wide, tall) / 2 - 0.0002,
            6,
            min(wide, tall) / 2 - 0.0002,
        )

    holes = []
    for i in range(54):
        z = 0.025 + i * 0.05
        holes += [slot(-0.019, z, 0.0085, 0.026), slot(0.019, z, 0.0085, 0.026)]
        holes += [slot(-0.019, z + 0.025, 0.02, 0.008), slot(0.019, z + 0.025, 0.02, 0.008)]
    fit.slab([fit.rectangle(-0.038, 0.038, 0, STOREY), *holes], -0.012, -0.0085, m, 0.0004)
    for y in (-0.0085, DEEP - 0.04):
        box(-0.002, 0.002, y, y + 0.04, 0, STOREY, m, 0)


def steel_shelves(m, bolt):
    for k in range(SHELVES + 1):
        z = SHELF + STEP * k
        box(POST - 0.004, 1 - POST + 0.004, 0, DEEP, z - 0.003, z, m, 0.001)
        box(POST - 0.004, 1 - POST + 0.004, -0.004, 0.0, z - 0.034, z, m, 0.0018, 4)
        for x in (0.019, 0.981):
            for up in (-0.026, -0.01):
                o = lathe(
                    [(0, 0), (0.0068, 0), (0.0068, 0.004), (0.003, 0.0042), (0.003, 0.008), (0, 0.008)],
                    bolt,
                    (x, -0.012, z + up),
                    6,
                )
                o.rotation_euler = (math.pi / 2, 0, 0)


def archive_boxes(shift):
    """Grey board, a label and a cloth pull, five to a bay."""
    for i in range(5):
        tone = ("#8d8a80", "#7f7a6d", "#96805f", "#87857d", "#7a7f80")[(i * 2 + int(shift)) % 5]
        x0, tall = 0.055 + i * 0.178, 0.315 + 0.012 * ((i * 3 + int(shift)) % 3)
        box(
            x0,
            x0 + 0.17,
            0.012 + 0.006 * (i % 2),
            0.27,
            0.106,
            0.106 + tall,
            mat(tone, 0.9, name="box"),
            0.003,
        )
        box(
            x0,
            x0 + 0.17,
            0.008 + 0.006 * (i % 2),
            0.02,
            0.106 + tall - 0.07,
            0.106 + tall,
            mat(tone, 0.86, name="lid"),
            0.002,
        )
        box(x0 + 0.045, x0 + 0.125, 0.004, 0.02, 0.22, 0.29, mat("#ece4d2", 0.9, name="label"), 0.0005)
        o = lathe(
            [(0.009, 0), (0.013, 0), (0.013, 0.003), (0.009, 0.003)],
            fit.metal(),
            (x0 + 0.085, 0.012, 0.175),
            32,
        )
        o.rotation_euler = (math.pi / 2, 0, 0)


def dexion(shift, lit):
    steel, shelf = painted("#6f7d84", 0.36), painted("#aab1af", 0.4, 0.08)
    bolt = mat("#b9bcbb", 0.3, 1, name="zinc")
    raw = stone("#a19d94", "#89857c", "#b6b2a8", 0.85)
    box(0, 1, 0.62, 0.7, 0, STOREY, painted("#b3bbaa", 0.75, 0.2), 0)
    slotted(steel)
    steel_shelves(shelf, bolt)
    for one, other in (((POST, SHELF), (1 - POST, TOP)), ((1 - POST, SHELF), (POST, TOP))):
        tube([(one[0], DEEP, one[1]), (other[0], DEEP, other[1])], 0.004, steel, smooth=False)
    box(POST, 1 - POST, 0, DEEP, 0.1, 0.103, shelf, 0.001)
    box(POST, 1 - POST, -0.004, 0, 0.07, 0.103, shelf, 0.001)
    archive_boxes(shift)
    box(0.06, 0.94, -0.3, -0.24, 2.45, 2.49, painted("#e6e6df", 0.4, 0.05), 0.006, 4)
    tube([(0.1, -0.27, 2.432), (0.9, -0.27, 2.432)], 0.013, fit.glow((0.93, 1, 0.94), lit), smooth=False)
    for x in (0.085, 0.915):
        box(x - 0.015, x + 0.015, -0.287, -0.253, 2.41, 2.45, painted("#e6e6df", 0.4, 0.05), 0.003)
    for z, r in ((2.545, 0.011), (2.515, 0.007)):
        tube([(0, -0.14, z), (1, -0.14, z)], r, bolt, smooth=False)
    box(0, 1, -0.5, 0.7, 2.585, 2.7, raw, 0.003)
    box(0, 1, -0.506, -0.5, 2.64, 2.702, steel, 0.001)
    yellow = painted("#c79a3a", 0.42, 0.14)
    for z in (0.44, 0.24):
        tube([(0, -0.46, z), (1, -0.46, z)], 0.0125, yellow, smooth=False)
    tube([(0.0, -0.46, 0), (0.0, -0.46, 0.44)], 0.0125, yellow, smooth=False)


STYLES = {"national": national, "university": university, "dexion": dexion}
