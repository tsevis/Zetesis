"""What a bookshop is fitted with: walls with openings, lit shelves, books by the hundred, lamps and tables."""

import math
import random

import bpy
import studio as st
from sheets import COLUMNS, ROWS, SPINES

WALNUT = ("#6d4629", "#87593a", "#a17049")
WARM = (1, 0.66, 0.34)
DAY = (1, 0.9, 0.76)  # the sun through a window
LEVELS = (0.5, 0.87, 1.22, 1.57, 1.92, 2.27, 2.6)  # the shelves of a wall of books


def metal():
    return st.mat("#b08645", 0.28, 1, name="brass", Anisotropic=0.3)


def glow(color, power):
    m = st.mat("#ffffff", 0.5, name="glow")
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Emission Color"].default_value = (*color, 1)
    b.inputs["Emission Strength"].default_value = power
    return m


def courses(m, block, joint, shift):
    """The blocks of a wall and the joints between them: their tones, and where the joints are."""
    n, l, _b = st.nodes(m)
    laid = st.coords(m)
    laid.node.inputs["Location"].default_value = (shift, 0, 0)
    brick = n.new("ShaderNodeTexBrick")
    brick.offset = 0.5
    sizes = {
        "Scale": 1,
        "Brick Width": block[0],
        "Row Height": block[1],
        "Mortar Size": joint,
        "Mortar Smooth": 0.2,
        "Bias": 0,
    }
    for key, value in sizes.items():
        brick.inputs[key].default_value = value
    for key, color in (("Color1", "#ffffff"), ("Color2", "#ddd5c9"), ("Mortar", "#6f675b")):
        brick.inputs[key].default_value = st.lin(color)
    l.new(laid, brick.inputs["Vector"])
    return brick.outputs["Color"], brick.outputs["Fac"]


def layered(m, base, layers):
    """Colours laid over each other like glazes, each as strong as its share."""
    n, l, b = st.nodes(m)
    for color, much in layers:
        mix = n.new("ShaderNodeMix")
        mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
        mix.inputs["Factor"].default_value = much
        l.new(base, mix.inputs[6])
        l.new(color, mix.inputs[7])
        base = mix.outputs[2]
    l.new(base, b.inputs["Base Color"])


def ashlar(
    block=(1.1, 0.55), joint=0.0022, tone=("#cbbfab", "#bfb29d", "#d6cbb9"), rough=0.68, wear=0.35, shift=0.0
):
    """Honed limestone in large blocks, each a little different, on the x and y of the object."""
    m = st.mat(tone[0], rough, name="ashlar")
    v = st.coords(m)
    blocks, joints = courses(m, block, joint, shift)
    clouds = st.ramp(m, st.noise(m, v, 1.7, 14, 0.66, 0.4), [(0.32, tone[1]), (0.5, tone[0]), (0.7, tone[2])])
    beds = st.ramp(
        m, st.noise(m, st.coords(m, (1, 2.6, 1)), 3.2, 14, 0.72, 0.9), [(0.36, "#e6ddcf"), (0.55, "#ffffff")]
    )
    fine = st.noise(m, v, 210, 8, 0.7)
    grain = st.ramp(m, fine, [(0.3, "#c5baa8"), (0.52, "#ffffff")])
    pits = st.ramp(m, st.noise(m, v, 34, 10, 0.8, 0.6), [(0.31, "#a3967f"), (0.36, "#ffffff")])
    layered(m, clouds, ((blocks, 1), (beds, 0.5), (grain, 0.6), (pits, wear)))
    st.bump(m, joints, -1, 0.004, st.bump(m, pits, 0.35, 0.001, st.bump(m, fine, 0.3, 0.0012)))
    return m


def rounded(x0, x1, z0, z1, radius, steps=28, below=0.0):
    """The outline of an opening with round upper corners, and lower ones of `below`."""
    points = []
    for cx, cz, r, start in (
        (x1 - radius, z1 - radius, radius, 0),
        (x0 + radius, z1 - radius, radius, 90),
        (x0 + below, z0 + below, below, 180),
        (x1 - below, z0 + below, below, 270),
    ):
        turns = steps if r else 0
        points += [
            (
                cx + r * math.cos(math.radians(start + 90 * i / max(turns, 1))),
                cz + r * math.sin(math.radians(start + 90 * i / max(turns, 1))),
            )
            for i in range(turns + 1)
        ]
    return points


def slab(outlines, y0, y1, m, bevel=0.002):
    """An upright slab between y0 and y1: the first outline is its edge, the others are holes in it."""
    c = bpy.data.curves.new("slab", "CURVE")
    c.dimensions, c.fill_mode = "2D", "BOTH"
    c.extrude, c.bevel_depth, c.bevel_resolution = (y1 - y0) / 2 - bevel, bevel, 2
    c.offset = -bevel
    for points in outlines:
        s = c.splines.new("POLY")
        s.points.add(len(points) - 1)
        for p, (x, z) in zip(s.points, points):
            p.co = (x, z, 0, 1)
        s.use_cyclic_u = True
    c.materials.append(m)
    o = st.link(bpy.data.objects.new("slab", c))
    o.location = (0, (y0 + y1) / 2, 0)
    o.rotation_euler = (math.pi / 2, 0, 0)
    return o


def rectangle(x0, x1, z0, z1):
    return [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]


class Books:
    """Many books in one mesh, their spines and covers cut from the two drawn sheets."""

    def __init__(self, seed):
        self.random = random.Random(seed)
        self.v, self.f, self.uv, self.of = [], [], [], []

    def quad(self, points, uvs, material):
        k = len(self.v)
        self.v += points
        self.uv += uvs
        self.f.append(tuple(range(k, k + len(points))))
        self.of.append(material)

    def upright(self, x, y, z, w, h, d):
        """A book seen from its spine, which stands at y and is a little round."""
        n = self.random.randrange(SPINES)
        u0, u1 = (n + 0.03) / SPINES, (n + 0.97) / SPINES
        steps = 5
        front = [(x + w * i / steps, y - 0.09 * w * math.sin(math.pi * i / steps)) for i in range(steps + 1)]
        for i in range(steps):
            (xa, ya), (xb, yb) = front[i], front[i + 1]
            ua, ub = u0 + (u1 - u0) * i / steps, u0 + (u1 - u0) * (i + 1) / steps
            self.quad(
                [(xa, ya, z), (xb, yb, z), (xb, yb, z + h), (xa, ya, z + h)],
                [(ua, 0), (ub, 0), (ub, 1), (ua, 1)],
                0,
            )
        cloth = [((u0 + u1) / 2, 0.03)] * 4
        for side in (x, x + w):
            self.quad(
                [
                    (side, y, z),
                    (side, y + d, z),
                    (side, y + d, z + h),
                    (side, y, z + h),
                ],
                cloth,
                0,
            )
        self.quad(
            [
                (x, y, z + h - 0.003),
                (x + w, y, z + h - 0.003),
                (x + w, y + d, z + h - 0.003),
                (x, y + d, z + h - 0.003),
            ],
            [(0, 0)] * 4,
            1,
        )

    def facing(self, x, y, z, h, thick=0.022, lean=0.14):
        """A book that shows its cover, leaning back."""
        n = self.random.randrange(COLUMNS * ROWS)
        w = h * 0.71
        u, v = n % COLUMNS / COLUMNS, 1 - (n // COLUMNS + 1) / ROWS
        back = h * lean
        a, b, c, d = (
            (x, y, z),
            (x + w, y, z),
            (x + w, y + back, z + h),
            (x, y + back, z + h),
        )
        self.quad(
            [a, b, c, d],
            [
                (u + 0.001, v + 0.001),
                (u + 1 / COLUMNS - 0.001, v + 0.001),
                (u + 1 / COLUMNS - 0.001, v + 1 / ROWS - 0.001),
                (u + 0.001, v + 1 / ROWS - 0.001),
            ],
            2,
        )
        behind = [(p[0], p[1] + thick, p[2]) for p in (a, b, c, d)]
        self.quad([d, c, behind[2], behind[3]], [(0, 0)] * 4, 1)
        self.quad([b, behind[1], behind[2], c], [(0, 0)] * 4, 1)
        self.quad([a, d, behind[3], behind[0]], [(u + 0.01, v + 0.01)] * 4, 2)
        return w

    def pile(self, x, y, z, count, w=0.2, d=0.27):
        """Books lying on each other, spines to the front, the top one showing its cover."""
        for k in range(count):
            t, n = self.random.uniform(0.018, 0.036), self.random.randrange(SPINES)
            dx, dy = (
                self.random.uniform(-0.006, 0.006),
                self.random.uniform(-0.006, 0.006),
            )
            x0, x1, y0, y1 = x + dx, x + w + dx, y + dy, y + d + dy
            u0, u1 = (n + 0.05) / SPINES, (n + 0.95) / SPINES
            self.quad(
                [(x0, y0, z), (x1, y0, z), (x1, y0, z + t), (x0, y0, z + t)],
                [(u0, 1), (u0, 0), (u1, 0), (u1, 1)],
                0,
            )
            for side in (x0, x1):
                self.quad(
                    [
                        (side, y0, z),
                        (side, y1, z),
                        (side, y1, z + t),
                        (side, y0, z + t),
                    ],
                    [(0, 0)] * 4,
                    1,
                )
            z += t
        n = self.random.randrange(COLUMNS * ROWS)
        u, v = n % COLUMNS / COLUMNS, 1 - (n // COLUMNS + 1) / ROWS
        self.quad(
            [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)],
            [
                (u, v),
                (u + 1 / COLUMNS, v),
                (u + 1 / COLUMNS, v + 1 / ROWS),
                (u, v + 1 / ROWS),
            ],
            2,
        )

    def row(self, x0, x1, y, z, tallest, faces=0.12):
        """Fills a shelf the way people do: runs of spines, a cover turned to the room, a small pile, a gap."""
        r, x = self.random, x0
        while x < x1 - 0.05:
            kind = r.random()
            if kind < faces and x + 0.2 < x1:
                x += self.facing(x + 0.008, y + 0.01, z, tallest * r.uniform(0.86, 0.98)) + 0.02
            elif kind < faces + 0.07 and x + 0.25 < x1:
                self.pile(x + 0.01, y, z, r.randint(3, 6), 0.21, 0.16)
                x += 0.235
            else:
                height = tallest * r.uniform(0.76, 0.96)
                for _ in range(r.randint(6, 17)):
                    w = r.uniform(0.016, 0.042)
                    if x + w > x1:
                        return
                    self.upright(
                        x,
                        y + r.uniform(0, 0.012),
                        z,
                        w,
                        min(tallest, height * r.uniform(0.94, 1.05)),
                        0.15,
                    )
                    x += w + 0.0008
                x += r.choice((0, 0, 0.012, 0.05))

    def build(self, parent=None):
        pages = st.mat("#eae1ce", 0.95, name="pages")
        o = st.mesh(
            self.v,
            self.f,
            [
                st.picture(st.TEX / "spines.png", 0.5, 0.12),
                pages,
                st.picture(st.TEX / "covers.png", 0.35, 0.25),
            ],
            self.uv,
        )
        o.data.polygons.foreach_set("material_index", self.of)
        o.parent = parent
        return o


BOARD, LIP, POST = 0.026, 0.05, 0.016  # a shelf, its front edge, and half an upright


def shelf(root, width, depth, top, wood):
    st.box(0, width, -0.004, depth, top - BOARD, top, wood, 0.002, parent=root)


def shelving(at, turn, width, bays, levels, first=0.12, seed=1, depth=0.3, faces=0.12):
    """A wall of lit shelves that faces -y before it is turned about its left end."""
    root = st.empty(at, (0, 0, turn))
    wood, upright, light = st.oak("x", WALNUT, 0.42), st.oak("z", WALNUT, 0.42), glow(WARM, 17)
    top, side = levels[-1], width / bays
    st.box(0, width, depth, depth + 0.02, 0, top, st.oak("x", WALNUT, 0.6), 0, parent=root)
    st.box(0, width, 0.02, depth, 0, first - BOARD, wood, 0.001, parent=root)
    for k in range(bays + 1):
        st.box(k * side - POST, k * side + POST, -0.012, depth, 0, top, upright, 0.002, parent=root)
    books = Books(seed)
    shelf(root, width, depth, first, wood)
    for low, high in zip((first, *levels), levels, strict=False):
        shelf(root, width, depth, high, wood)
        # The light sits behind the shelf's lip and falls on the books below it.
        st.box(0, width, -0.006, 0.012, high - LIP, high, wood, 0.002, parent=root)
        st.box(
            0.02,
            width - 0.02,
            0.016,
            0.034,
            high - BOARD - 0.008,
            high - BOARD - 0.0005,
            light,
            0,
            parent=root,
        )
        for k in range(bays):
            books.row(
                k * side + POST + 0.006, (k + 1) * side - POST - 0.006, 0.07, low, high - low - 0.06, faces
            )
    books.build(root)
    return root


def table(x0, x1, y0, y1, height, seed, wood=None):
    """A plain oak table with piles of new books on it."""
    wood = wood or st.oak("x", rough=0.4)
    st.box(x0, x1, y0, y1, height - 0.05, height, wood, 0.006, 4)
    for x in (x0 + 0.05, x1 - 0.05):
        for y in (y0 + 0.05, y1 - 0.05):
            st.box(
                x - 0.045,
                x + 0.045,
                y - 0.045,
                y + 0.045,
                0,
                height - 0.05,
                st.oak("z", rough=0.4),
                0.005,
            )
    books = Books(seed)
    x = x0 + 0.06
    while x + 0.24 < x1:
        y = y0 + 0.05
        while y + 0.3 < y1:
            books.pile(x, y, height, books.random.randint(2, 9))
            y += 0.33
        x += 0.255
    books.build()


def opal():
    """Lit opal glass: bright in the middle, deeper and warmer towards its edge."""
    m = glow((1, 0.8, 0.55), 1)
    n, l, b = st.nodes(m)
    facing = n.new("ShaderNodeLayerWeight")
    facing.inputs["Blend"].default_value = 0.45
    shade = st.ramp(
        m,
        facing.outputs["Facing"],
        [(0.0, "#fff1d6"), (0.55, "#ffd596"), (1.0, "#d98a3c")],
    )
    l.new(shade, b.inputs["Emission Color"])
    return m


def globe(at, radius, power, brass, hang):
    """A lamp of opal glass under a brass cap, on a rod from `hang`."""
    x, y, z = at
    glass = opal()
    glass.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = power
    ball = [
        (
            max(1e-4, radius * math.sin(math.pi * i / 40)),
            -radius * math.cos(math.pi * i / 40),
        )
        for i in range(41)
    ]
    st.lathe(ball, glass, at)
    cap = [
        (0, radius * 1.32),
        (radius * 0.12, radius * 1.32),
        (radius * 0.2, radius * 1.12),
        (radius * 0.5, radius * 1.0),
        (radius * 0.54, radius * 0.8),
        (radius * 0.5, radius * 0.8),
    ]
    st.lathe(cap, brass, at)
    st.tube([(x, y, z + radius), (x, y, hang)], 0.006, brass, smooth=False)
