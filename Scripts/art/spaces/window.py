import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import math
import random

import plants
from studio import *

out, W, H, spp, season, topic = sys.argv[sys.argv.index("--") + 1 :]
W, H, spp = int(W), int(H), int(spp)
S = start(out, W, H, spp, {"winter": 0.5, "spring": -0.1, "summer": -0.2, "autumn": 0.1}[season])
R = random.Random(3)
VW = 2.6
CZ = 0.755
front(VW, 0, CZ, 1.3, 9)
wall = stone("#dfdbd3", "#d2cdc3", "#e9e6df")
X0, X1, Z0, Z1 = -1.03, 1.03, 0.34, 1.33
D = 0.3
for a in ((-3, X0, 0, D, -0.2, 3), (X1, 3, 0, D, -0.2, 3), (X0, X1, 0, D, Z1, 3), (X0, X1, 0, D, -0.2, Z0)):
    box(*a, wall, 0.0025)
al = alu("#c9c7c3", 0.32)
e = 0.012
for a in (
    (X0, X0 + e, 0.1, 0.13, Z0, Z1),
    (X1 - e, X1, 0.1, 0.13, Z0, Z1),
    (X0 + e, X1 - e, 0.1, 0.13, Z1 - e, Z1),
    (X0 + e, X1 - e, 0.1, 0.13, Z0, Z0 + e),
):
    box(*a, al, 0.001)
box(X0 + e, X1 - e, 0.112, 0.118, Z0 + e, Z1 - e, glass(refl=0.3), 0)
inn = plaster("#efebe4")
B = 0.92
box(X0 - 0.6, X1 + 0.6, B, B + 0.05, Z0 - 0.1, Z1 + 0.5, inn, 0)
box(X0 - 0.6, X1 + 0.6, D, B, Z0 - 0.06, Z0, inn, 0)
box(X0 - 0.6, X0 - 0.55, D, B, Z0 - 0.1, Z1 + 0.5, inn, 0)
box(X1 + 0.55, X1 + 0.6, D, B, Z0 - 0.1, Z1 + 0.5, inn, 0)
box(X0 - 0.6, X1 + 0.6, D, B, Z1 + 0.45, Z1 + 0.5, inn, 0)
pl = stone("#eeebe5", "#e6e2db", "#f5f3ee", 0.5)
box(-0.95, 0.36, 0.33, 0.62, Z0, Z0 + 0.1, pl, 0.003)
box(0.5, 0.9, 0.33, 0.62, Z0, Z0 + 0.17, pl, 0.003)
k = "m" if topic == "mosaic" else "w"
hs = (0.262, 0.285, 0.25, 0.292, 0.27)
x = -0.925
for i, h in enumerate(hs):
    p = TEX / f"{k}{i + 1}.png"
    w = h * 0.7
    book(p, h, 0.024, loc=(x + w / 2, 0.43, Z0 + 0.1), lean=0.09)
    x += w + 0.063
book(TEX / f"{k}0.png", 0.385, 0.034, loc=(0.7, 0.43, Z0 + 0.17), lean=0.09)
if topic == "mosaic":
    pal = {
        "g": mat("#e2b45a", 0.22, 1),
        "w": mat("#f1ece1", 0.38),
        "b": mat("#2f4d74", 0.2, Coat_Weight=0.5),
        "s": mat("#8fb2b4", 0.25, Coat_Weight=0.4),
        "c": mat("#c9b591", 0.5),
    }
    V = {q: [] for q in pal}
    F = {q: [] for q in pal}
    t = 0.0148
    cx, cz = -0.295, 0.865
    ro = 0.37
    for n in range(1, int(ro / t) + 1):
        r = n * t
        c = max(4, int(2 * math.pi * r / t))
        for j in range(c):
            a = 2 * math.pi * (j + (n % 2) * 0.5) / c
            wv = 17.5 + 2.6 * math.sin(a * 12)
            q = (
                "b"
                if n >= 24
                else "w"
                if n == 23
                else "g"
                if abs(n - wv) < 1.1
                else "s"
                if abs(n - wv) < 2.1
                else ("w" if R.random() < 0.85 else "c")
                if n > wv or n > 7
                else "g"
                if n in (7, 1, 2, 3)
                else "b"
                if n == 6
                else "w"
            )
            hw = math.pi * r / c - 0.0009
            hh = t / 2 - 0.0009
            d = 0.006 + R.uniform(0, 0.0014)
            tx, tz = R.gauss(0, 0.045), R.gauss(0, 0.045)
            b0 = len(V[q])
            ra = R.gauss(0, 0.03)
            for s, dep in ((1, 0), (1, d - 0.0012), (0.84, d)):
                for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    lx, lz = u * hw * s, v * hh * s
                    y = -(dep + (lx * tx + lz * tz if dep else 0))
                    aa = a + ra
                    px = cx + r * math.cos(a) + lx * -math.sin(aa) + lz * math.cos(aa)
                    pz = cz + r * math.sin(a) + lx * math.cos(aa) + lz * math.sin(aa)
                    V[q].append((px, B - 0.012 + y, pz))
            for o in (0, 4):
                for i in range(4):
                    F[q].append((b0 + o + i, b0 + o + (i + 1) % 4, b0 + o + 4 + (i + 1) % 4, b0 + o + 4 + i))
            F[q].append((b0 + 8, b0 + 9, b0 + 10, b0 + 11))
    for q, m in pal.items():
        mesh(V[q], F[q], m)
    g = lathe(
        [(0, 0), (ro + 0.012, 0), (ro + 0.012, 0.013), (0, 0.013)], mat("#d9d3c7", 0.95), (cx, B - 0.0005, cz)
    )
    g.rotation_euler = (math.pi / 2, 0, 0)
    rim = lathe(
        [(ro + 0.012, 0), (ro + 0.016, 0), (ro + 0.016, 0.022), (ro + 0.012, 0.022), (ro + 0.012, 0)],
        al,
        (cx, B - 0.0005, cz),
    )
    rim.rotation_euler = (math.pi / 2, 0, 0)
else:
    x0, x1, z0, z1 = -0.8, 0.21, 0.5, 1.2
    nx, nz = 160, 60
    v = []
    uv = []
    for j in range(nz + 1):
        for i in range(nx + 1):
            a, b = i / nx, j / nz
            v.append(
                (
                    x0 + (x1 - x0) * a,
                    B - 0.03 + 0.006 * math.sin(a * 17 + b * 1.2) * (1.15 - b) + 0.003 * math.sin(a * 41),
                    z0 + (z1 - z0) * b,
                )
            )
            uv.append((a, b * 0.93 + 0.03))
    m = picture(TEX / "textile.png", 0.95)
    n, l, b = nodes(m)
    b.inputs["Sheen Weight"].default_value = 0.4
    tc = coords(m, (1, 1, 1), (0, 0, 0))
    wv = n.new("ShaderNodeTexWave")
    wv.bands_direction = "Z"
    wv.inputs["Scale"].default_value = 62
    l.new(tc, wv.inputs["Vector"])
    w2 = n.new("ShaderNodeTexWave")
    w2.bands_direction = "X"
    w2.inputs["Scale"].default_value = 45
    l.new(tc, w2.inputs["Vector"])
    bump(m, w2.outputs[1], 0.5, 0.0012, bump(m, wv.outputs[1], 0.8, 0.0016))
    mesh(
        v,
        [
            (j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i)
            for j in range(nz)
            for i in range(nx)
        ],
        m,
        uv,
        True,
    )
    tube([(x0 - 0.04, B - 0.03, z1 + 0.004), (x1 + 0.04, B - 0.03, z1 + 0.004)], 0.006, al, smooth=False)
    for sx in (x0 + 0.05, x1 - 0.05):
        tube([(sx, B - 0.03, z1 + 0.004), (sx, B - 0.03, Z1 + 0.5)], 0.0008, al, smooth=False)
    for i, (c, xx) in enumerate((("#a03a30", 0.405), ("#2c3e58", 0.45))):
        th = mat(c, 0.9, Sheen_Weight=0.4)
        hh = coords(th)
        nn, ll, bb = nodes(th)
        ww = nn.new("ShaderNodeTexWave")
        ww.bands_direction = "Z"
        ww.inputs["Scale"].default_value = 190
        ll.new(hh, ww.inputs["Vector"])
        bump(th, ww.outputs[1], 0.7, 0.001)
box(-1.3, 1.3, -0.0, 0.0, 0, 0, wall, 0)
ground = stone("#cfcac1", "#c2bcb1", "#dad6ce", 0.7)
box(-4, 4, -4, 0, -0.3, 0, ground, 0)
# the free ones: a low oak tray in front of the window
ok = oak("x")
tx0, tx1, ty0, ty1 = -0.95, 0.3, -0.42, -0.2
box(tx0, tx1, ty0, ty1, 0.02, 0.034, ok, 0.002)
box(tx0, tx1, ty0, ty0 + 0.014, 0.034, 0.1, ok, 0.002)
box(tx0, tx1, ty1 - 0.014, ty1, 0.034, 0.1, ok, 0.002)
box(tx0, tx0 + 0.014, ty0 + 0.014, ty1 - 0.014, 0.034, 0.1, oak("y"), 0.002)
box(tx1 - 0.014, tx1, ty0 + 0.014, ty1 - 0.014, 0.034, 0.1, oak("y"), 0.002)
for q in (tx0 + 0.1, tx1 - 0.1):
    box(q - 0.02, q + 0.02, ty0 + 0.02, ty1 - 0.02, 0, 0.02, al, 0.002)
kk = "f" if topic == "mosaic" else "g"
x = tx0 + 0.06
for i, h in enumerate((0.23, 0.215, 0.238, 0.222, 0.23)):
    w = h * 0.7
    book(TEX / f"{kk}{i + 1}.png", h, 0.02, loc=(x + w / 2, ty0 + 0.075, 0.036), lean=0.2)
    x += w + 0.066
font = "/Library/Fonts/ParachuteFonts/PF CENTRO SANS PRO/"
import glob

f = (glob.glob(font + "*Medium.*") + glob.glob(font + "*Regular*"))[0]
text(
    "Ψηφιδωτά" if topic == "mosaic" else "Υφαντική", 0.125, 0.006, alu("#8f8d89", 0.3), (0, -0.018, 1.475), f
)
t = plants.tree((1.14, -0.27, 0), 0.82, season, 4, leaf={"spring": 1.7, "summer": 1.35}.get(season, 1.15))
# light: the same soft window of sky from the left for every space, and a warm line of light over the books
line = {
    "winter": (1, 0.78, 0.55),
    "summer": (1, 0.9, 0.78),
    "spring": (1, 0.88, 0.74),
    "autumn": (1, 0.82, 0.62),
}[season]
area((0, 0.36, Z1 + 0.4), (0, 0.56, Z0), 30 if season != "winter" else 26, 1.9, 0.05, line, math.radians(150))
area((0, 0.3, Z1 + 0.42), (0, 0.9, 0.9), 11, 1.9, 0.1, line)
sky = {
    "winter": ("#b9cbe4", 0.62),
    "spring": ("#e2eaf2", 0.5),
    "summer": ("#cfe0f6", 0.42),
    "autumn": ("#efe3d2", 0.62),
}[season]
world(sky[0], sky[1])
area(
    (-4, -5, 5),
    (0, 0, 0.7),
    {"winter": 150, "spring": 170, "summer": 60, "autumn": 200}[season],
    3.4,
    col={"winter": (0.8, 0.89, 1), "autumn": (1, 0.9, 0.76)}.get(season, (1, 0.98, 0.95)),
)
if season in ("summer", "spring", "autumn"):
    sun(
        (0.62, 0.75, -0.62),
        {"summer": 7.5, "spring": 2.6, "autumn": 2.9}[season],
        1.1,
        {"autumn": (1, 0.8, 0.56)}.get(season, (1, 0.94, 0.84)),
    )
    plants.tree(
        (-1.75, -1.7, 0.75), 1.6, "summer" if season == "summer" else season, 9, pot=False, leaf=1.8, levels=4
    )
if season == "autumn":
    plants.fallen(((-1.4, 1.4), (-0.7, -0.03)), 34)
if season == "spring":
    plants.fallen(((-1.4, 1.4), (-0.7, -0.03)), 46, ("#f7dfe3", "#fbeff0"), (0.016, 0.014))
if season == "winter":
    from mathutils import Vector as V3
    from mathutils import noise as N

    sn = mat("#f4f7fb", 0.65, Subsurface_Weight=0.6, Subsurface_Scale=0.012)
    fine = noise(sn, coords(sn), 340, 5, 0.7)
    bump(sn, fine, 0.5, 0.002)

    def drift(x0, x1, y0, y1, z, h, step=0.012, edge=0.05, seed=0):
        nx, ny = int((x1 - x0) / step), max(3, int((y1 - y0) / step))
        v = []
        for j in range(ny + 1):
            for i in range(nx + 1):
                a, b = x0 + (x1 - x0) * i / nx, y0 + (y1 - y0) * j / ny
                d = min(a - x0, x1 - a, b - y0, y1 - b)
                k = min(1, max(0, d) / edge)
                k = math.sqrt(1 - (1 - k) ** 2)
                v.append(
                    (
                        a,
                        b,
                        z
                        + h
                        * k
                        * (
                            1
                            + 0.45 * N.noise(V3((a * 3.5 + seed, b * 3.5, 0)))
                            + 0.12 * N.noise(V3((a * 22, b * 22, seed)))
                        ),
                    )
                )
        mesh(
            v,
            [
                (j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i)
                for j in range(ny)
                for i in range(nx)
            ],
            sn,
            smooth=True,
        )

    drift(-2, 2, -1.6, 0.02, -0.004, 0.034, 0.014, 0.02)
    drift(X0 + 0.002, X1 - 0.002, -0.004, 0.1, Z0 - 0.001, 0.017, 0.006, 0.022, 5)
    drift(tx0 - 0.002, tx1 + 0.002, ty0 - 0.003, ty0 + 0.017, 0.099, 0.008, 0.004, 0.009, 8)
    for _ in range(230):
        q = lathe(
            [(0, -0.5), (0.35, -0.35), (0.5, 0), (0.35, 0.35), (0, 0.5)],
            sn,
            (R.uniform(-1.5, 1.5), R.uniform(-5.5, -0.35), R.uniform(-0.1, 2)),
            10,
        )
        r = R.uniform(0.003, 0.0075)
        q.scale = (r, r, r)
    S.camera.data.dof.use_dof = True
    S.camera.data.dof.aperture_fstop = 5.6
    S.camera.data.dof.focus_distance = 9.3
S.render.filepath = out
shoot()
