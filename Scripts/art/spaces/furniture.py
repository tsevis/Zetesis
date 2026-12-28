import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import plants
from studio import *

out, W, H, spp, what = sys.argv[sys.argv.index("--") + 1 :][:5]
S = start(
    out, int(W), int(H), int(spp), (0.24 if what == "rack" else 0.42) if "dark" not in sys.argv else 0.1
)
R = random.Random(7)
ow3 = ("#cfae86", "#dcc09a", "#e7d0b0")
REAL = [
    COV / f"c{i}.jpg" for i in (1000, 1053, 1071, 1094, 1095, 1098, 1102, 1128, 940, 988, 990, 992, 995, 998)
]
SP = [COV / f"n{i}.jpg" for i in range(14)] + [COV / f"o{i}.jpg" for i in range(8)]
CL = [TEX / f"{k}.png" for k in ("m1", "m2", "m3", "m4", "w1", "w2", "w3", "w4", "f1", "f4", "g2")]
al = alu()
wh = mat("#f4f2ee", 0.45)
rub = mat("#2a2a2c", 0.6)


def floor(z=0, col="#dcd8d1"):
    box(-6, 6, -6, 0.62, z - 0.2, z, mat(col, 0.45), 0)


DARK = "dark" in sys.argv


def wall(y=0.4, col="#f1efeb" if "dark" not in sys.argv else "#5a5856"):
    box(-6, 6, y, y + 0.1, -2, 5, plaster(col), 0)


def row(x0, x1, z, hi, y=0.0, faces=0.3, seed=1, d=0.16):
    q = random.Random(seed)
    x = x0
    bag = []
    while True:
        if q.random() < faces:
            p = q.choice(REAL + CL)
            h = q.uniform(0.82, 0.98) * hi
            w = h * size(p)[0] / size(p)[1]
            if x + w > x1:
                break
            book(p, h, 0.026, loc=(x + w / 2, y + 0.02, z), lean=0.07)
            x += w + 0.012
        else:
            for _ in range(q.randint(4, 8)):
                if not bag:
                    bag = SP[:]
                    q.shuffle(bag)
                p = bag.pop()
                h = q.uniform(0.72, 0.96) * hi
                w = h * size(p)[0] / size(p)[1] * 1.12
                if x + w > x1:
                    return
                spine(p, h, d, (x + w / 2, y + q.uniform(0, 0.006), z))
                x += w + 0.0012
            x += 0.012


if what == "shelves":
    front(2.3, 0, 0.76, 1.0, 8)
    wall(0.2)
    for i, z in enumerate((0.16, 0.66, 1.16)):
        box(-1.6, 1.6, -0.03, 0.2, z - 0.018, z, oak("x", ("#cfae86", "#dcc09a", "#e7d0b0")), 0.0015)
        row(-1.05, (0.72, 1.05, 0.86)[i], z, 0.31, seed=(6, 3, 14)[i])
    vase(mat("#e7e3db", 0.6), (0.92, 0.08, 0.16))
elif what in ("splash", "guide"):
    w, m = (1.3, 0.24) if what == "splash" else (2.3, 0.215)
    front(w, 0, m, 0.5, 8)
    wall(0.2)
    box(-2, 2, -0.03, 0.2, -0.018, 0, oak("x", ow3), 0.0015)
    if what == "splash":
        row(-0.66, 0.42, 0, 0.36, seed=6)
        vx = 0.53
    else:
        row(-1.16, -0.12, 0, 0.34, seed=3)
        row(0.14, 1.2, 0, 0.34, seed=14)
        vx = 0.01
    vase(mat(ACCENT, 0.6), (vx, 0.08, 0))
elif what == "cart":
    front(2.0, 0, 0.52, 0.8, 8)
    wall(0.9)
    box(-6, 6, -6, 1, -0.2, 0, mat("#dedad3", 0.4), 0)
    x0, x1 = -0.72, 0.6
    for z in (0.2, 0.62):
        box(x0, x1, 0, 0.3, z - 0.014, z, al, 0.004)
        box(x0 + 0.004, x1 - 0.004, 0.004, 0.296, z, z + 0.004, oak("x"), 0.001)
    for y in (0.012, 0.288):
        tube([(x1, y, 0.1), (x1, y, 0.96), (x1 + 0.03, y, 0.99), (x1 + 0.1, y, 1.0)], 0.009, al, smooth=False)
        tube([(x0, y, 0.1), (x0, y, 0.68)], 0.009, al, smooth=False)
    tube([(x1 + 0.1, 0.012, 1.0), (x1 + 0.1, 0.288, 1.0)], 0.0125, mat(ACCENT, 0.5), smooth=False)
    for x in (x0 + 0.07, x1 - 0.07):
        for y in (0.03, 0.27):
            t = lathe(
                [
                    (0.026, -0.013),
                    (0.05, -0.013),
                    (0.054, -0.009),
                    (0.054, 0.009),
                    (0.05, 0.013),
                    (0.026, 0.013),
                ],
                rub,
                (x, y, 0.054),
            )
            t.rotation_euler = (math.pi / 2, 0, 0)
            h = lathe(
                [(0, -0.014), (0.024, -0.014), (0.027, -0.01), (0.027, 0.01), (0, 0.012)],
                mat(ACCENT, 0.4),
                (x, y, 0.054),
            )
            h.rotation_euler = (-math.pi / 2, 0, 0)
            box(x - 0.012, x + 0.012, y - 0.02, y + 0.02, 0.108, 0.19, al, 0.003)
    row(x0 + 0.03, x1 - 0.05, 0.624, 0.29, y=0.03, faces=0.45, seed=5)
    row(x0 + 0.03, x1 - 0.25, 0.204, 0.3, y=0.03, faces=0.15, seed=12)
elif what == "rack":
    front(2.3, 0, 0.72, 1.0, 8)
    wall(0.42)
    box(-6, 6, -6, 1, -0.2, 0, mat("#dedad3", 0.4), 0)
    g = mat("#2f9e5f", 0.7, Sheen_Weight=0.3)
    for x in (-1.0, 1.0):
        for y in (0.0, 0.3):
            box(x - 0.009, x + 0.009, y - 0.009, y + 0.009, 0, 1.42, al, 0.002)
    sets = (
        ((REAL[0], 3), (REAL[8], 2)),
        ((REAL[1], 2), (REAL[11], 2), (CL[0], 2)),
        ((REAL[4], 2), (REAL[9], 3)),
    )
    for z, gs in zip((0.12, 0.56, 1.0), sets):
        box(-1.0, 1.0, 0, 0.3, z - 0.016, z, al, 0.003)
        hi = 0.29
        tot = sum(n * (hi * size(p)[0] / size(p)[1] + 0.012) + 0.05 for p, n in gs)
        gap = (1.86 - tot) / (len(gs) + 1)
        x = -0.93 + gap
        for p, n in gs:
            w = hi * size(p)[0] / size(p)[1]
            box(x, x + 0.004, 0.04, 0.2, z, z + 0.2, al, 0.0015)
            x += 0.016
            for k in range(n):
                b, _ = book(p, hi * (1, 0.985, 0.99)[k], 0.026, loc=(x + w / 2, 0.06, z), lean=0.07)
                if k == 0:
                    rx = w * 0.24
                    r = mesh(
                        [
                            (rx, 0.012, hi - 0.02),
                            (rx + 0.024, 0.012, hi - 0.02),
                            (rx + 0.024, 0.012, hi + 0.05),
                            (rx + 0.012, 0.012, hi + 0.04),
                            (rx, 0.012, hi + 0.05),
                        ],
                        [(0, 1, 2, 3, 4)],
                        g,
                    )
                    r.modifiers.new("s", "SOLIDIFY").thickness = 0.001
                    r.parent = b
                x += w + 0.012
            box(x + 0.002, x + 0.006, 0.04, 0.2, z, z + 0.2, al, 0.0015)
            x += 0.034 + gap
elif what == "drawers":
    front(2.0, 0, 0.5, 0.8, 8)
    wall(0.9)
    box(-6, 6, -6, 1, -0.2, 0, mat("#dedad3", 0.4), 0)
    ow = oak("x", ("#cfae86", "#dcc09a", "#e7d0b0"))
    ov = oak("z", ("#cfae86", "#dcc09a", "#e7d0b0"))
    x0, x1 = -0.62, 0.62
    box(x0, x1, 0, 0.6, 0.14, 0.158, ow, 0.002)
    box(x0, x1, -0.004, 0.6, 0.79, 0.812, ow, 0.003)
    box(x0, x0 + 0.018, 0, 0.6, 0.158, 0.79, ov, 0.002)
    box(x1 - 0.018, x1, 0, 0.6, 0.158, 0.79, ov, 0.002)
    for x in (x0 + 0.05, x1 - 0.05):
        for y in (0.05, 0.55):
            box(x - 0.009, x + 0.009, y - 0.009, y + 0.009, 0, 0.14, al, 0.002)
    names = (
        ("Κλασικά ψηφιδωτά", "51"),
        ("Φωτομωσαϊκά", "40"),
        ("Διεπαφές", "35"),
        ("Συρραφή εικόνων", "29"),
        ("Υφάσματα", "13"),
    )
    h = 0.632 / 5
    f = "/Library/Fonts/ParachuteFonts/PF CENTRO SANS PRO/PFCentroSansPro-Reg.otf"
    ink = mat("#55534f", 0.6)
    for i, (a, b) in enumerate(names):
        z = 0.79 - h * (i + 1)
        dy = -0.05 if i == 1 else 0
        box(x0 + 0.021, x1 - 0.021, dy - 0.001, dy + 0.018, z + 0.0025, z + h - 0.0025, ow, 0.0015)
        box(
            -0.21,
            0.21,
            dy - 0.004,
            dy - 0.0005,
            z + h / 2 - 0.024,
            z + h / 2 + 0.024,
            mat("#fbfaf7", 0.8),
            0.0006,
        )
        text(a, 0.032, 0.0001, ink, (-0.19, dy - 0.0045, z + h / 2), f, "LEFT", bev=0)
        text(b, 0.032, 0.0001, mat(ACCENT, 0.6), (0.19, dy - 0.0045, z + h / 2), f, "RIGHT", bev=0)
        box(x0 + 0.2, x0 + 0.32, dy - 0.014, dy, z + h / 2 - 0.003, z + h / 2 + 0.003, al, 0.002)
        box(x1 - 0.32, x1 - 0.2, dy - 0.014, dy, z + h / 2 - 0.003, z + h / 2 + 0.003, al, 0.002)
    for k in range(9):
        e = box(-0.105, 0.105, -0.145, 0.145, 0, 0.0012, mat("#f7f5f0", 0.9), 0)
        e.location = (-0.36, 0.25, 0.8126 + k * 0.0013)
        e.rotation_euler = (0, 0, R.gauss(0, 0.03))
    plants.tree((0.42, 0.28, 0.812), 0.42, "summer", 4, scale=0.62)
world("#eef1f5", 0.62 if not DARK else 0.09)
area((-3.6, -3.6, 3.4), (0, 0, 0.6), 190 if not DARK else 46, 2.2, col=(1, 0.965, 0.91))
area((3.5, -5, 2), (0, 0, 0.6), 45, 3.5, col=(0.92, 0.96, 1))
if what in ("shelves", "rack"):
    area((0, -1.1, 3.2), (0, 0.1, 0.8), 40 if not DARK else 75, 2.4, 0.6, (1, 0.94, 0.86))
shoot()
