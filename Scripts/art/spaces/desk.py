import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import itertools

import plants
from studio import *

out, W, H, spp = sys.argv[sys.argv.index("--") + 1 :][:4]
S = start(out, int(W), int(H), int(spp), 0.1)
R = random.Random(5)
above(1.62, 0, 0, 4)
for i in range(6):
    y = -0.9 + i * 0.3
    box(-1.4, 1.4, y, y + 0.2996, -0.04, 0, oak("x", ("#c9a67c", "#d8b992", "#e4cba9")), 0.0006)


def sheet(n, x, y, a, h=0.297, pile=1, lift=0):
    w = h * 850 / 1100
    m = picture(TEX / f"{n}.png", 0.85)
    pl = mat("#f6f4ef", 0.9)
    for k in range(pile):
        N = 16
        v = []
        uv = []
        e = empty(
            (
                x + R.uniform(-0.002, 0.002) * (k < pile - 1),
                y + R.uniform(-0.002, 0.002) * (k < pile - 1),
                0.0006 + k * 0.0011,
            ),
            (0, 0, a + R.gauss(0, 0.012) * (k < pile - 1)),
        )
        for j in range(N + 1):
            for i in range(N + 1):
                u, t = i / N, j / N
                c = max(0, u - 0.72) * max(0, 0.3 - t) * 0.16 * (k == pile - 1)
                v.append(((u - 0.5) * w, (t - 0.5) * h, c + 0.0004))
                uv.append((u, t))
        o = mesh(
            v,
            [
                (j * (N + 1) + i, j * (N + 1) + i + 1, (j + 1) * (N + 1) + i + 1, (j + 1) * (N + 1) + i)
                for j in range(N)
                for i in range(N)
            ],
            m if k == pile - 1 else pl,
            uv,
            True,
        )
        o.parent = e
        q = o.modifiers.new("s", "SOLIDIFY")
        q.thickness = 0.0007


P = {
    "p1": (-0.62, 0.19, 0.05),
    "p2": (-0.6, -0.19, -0.04),
    "p0": (-0.21, 0.0, 0),
    "p3": (0.17, 0.25, -0.03),
    "p5": (0.44, 0.16, 0.03),
    "p4": (0.17, -0.24, 0.04),
    "p6": (0.44, -0.22, -0.05),
}
for n, (x, y, a) in P.items():
    sheet(n, x, y, a, 0.36 if n == "p0" else 0.25, 5 if n == "p0" else 3)
red = mat(ACCENT, 0.7, Sheen_Weight=0.4)
pin = mat(ACCENT, 0.25, Coat_Weight=0.6)


def head(n, s=1):
    x, y, _a = P[n]
    h = 0.36 if n == "p0" else 0.25
    w = h * 0.773
    return (x + s * (w / 2 - 0.011), y + (0.1 if n == "p0" else 0.035), 0.008)


def pinat(p):
    lathe(
        [(0, 0), (0.0055, 0), (0.0065, 0.002), (0.0065, 0.006), (0.005, 0.008), (0, 0.0085)],
        pin,
        (p[0], p[1], 0.004),
        48,
    )


C = {s: head("p0", s) for s in (-1, 1)}
[pinat(q) for q in C.values()]
for n in P:
    if n != "p0":
        s = -1 if P[n][0] < P["p0"][0] else 1
        c = C[s]
        b = head(n, -s)
        pinat(b)
        L = [c]
        L += (
            [(0.29, 0.045, 0.0075)]
            if n == "p5"
            else [(0.03, -0.08, 0.0075), (0.2, -0.09, 0.0075)]
            if n == "p6"
            else []
        )
        L.append(b)
        q = [((u[0] + v[0]) / 2, (u[1] + v[1]) / 2 - 0.006, 0.0075) for u, v in itertools.pairwise(L)]
        tube([c] + (q if len(L) == 2 else L[1:-1]) + [b], 0.0011, red)
al = alu()
fr = mat("#f3f2ef", 0.5)
for i, y in enumerate((0.32, 0.0, -0.32)):
    x0, x1, y0, y1 = 0.62, 0.79, y - 0.13, y + 0.13
    box(x0, x1, y0, y1, 0.0, 0.004, al, 0.002)
    for a in (
        (x0, x0 + 0.003, y0, y1),
        (x1 - 0.003, x1, y0, y1),
        (x0, x1, y0, y0 + 0.003),
        (x0, x1, y1 - 0.003, y1),
    ):
        box(*a, 0, 0.03, al, 0.001)
    for k in range((9, 3, 14)[i]):
        e = box(-0.07, 0.07, -0.1, 0.1, 0.004 + k * 0.0012, 0.005 + k * 0.0012, fr, 0)
        e.rotation_euler = (0, 0, R.gauss(0, 0.025))
        e.location = ((x0 + x1) / 2, y, 0.005 + k * 0.0012)


def rod(x, y, a, l):
    e = empty((x, y, 0.0042), (0, 0, a))
    for p, q, r0, r1, m in (
        (0, l - 0.02, 0.0038, 0.0038, mat("#2b2b2d", 0.4)),
        (l - 0.02, l - 0.004, 0.0038, 0.0012, mat("#e0c39a", 0.7)),
        (l - 0.004, l, 0.0012, 0.0002, mat("#222222", 0.4)),
        (-0.006, 0, 0.0038, 0.0038, al),
    ):
        o = lathe([(0, p), (r0, p), (r1, q), (0, q)], m, (0, 0, 0), 6 if r0 == r1 else 32)
        o.rotation_euler = (0, math.pi / 2, 0)
        o.parent = e


rod(-0.36, -0.33, 0.1, 0.175)
lathe([(0, 0), (0.028, 0), (0.03, 0.002), (0.03, 0.016), (0.028, 0.018), (0, 0.018)], al, (-0.1, -0.3, 0))
world("#f1f3f6", 0.42)
area((-2.2, 1.6, 2.2), (0, 0, 0), 55, 1.1, col=(1, 0.96, 0.9))
area((2, -1, 3), (0, 0, 0), 12, 3)
sun((0.62, -0.5, -0.62), 1.7, 1.6, (1, 0.93, 0.82))
plants.tree((-1.45, 1.05, 0.35), 1.1, "summer", 11, pot=False)
shoot()
