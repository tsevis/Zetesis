import math
import os
import random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import plants
from studio import *

out, W, H, spp, what = sys.argv[sys.argv.index("--") + 1 :][:5]
S = start(out, int(W), int(H), int(spp), 0.2)
R = random.Random(7)


def cam(loc, to, lens=35, f=None, fd=3):
    c = bpy.data.cameras.new("c")
    o = link(bpy.data.objects.new("c", c))
    o.location = loc
    o.rotation_euler = (Vector(to) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    c.lens = lens
    c.clip_end = 20000
    S.camera = o
    if f:
        c.dof.use_dof = True
        c.dof.aperture_fstop = f
        c.dof.focus_distance = fd


def sky(el, rot, power=0.25, disc=True):
    w = bpy.data.worlds.new("w")
    S.world = w
    w.use_nodes = True
    n = w.node_tree.nodes
    t = n.new("ShaderNodeTexSky")
    t.sun_elevation = math.radians(el)
    t.sun_rotation = math.radians(rot)
    t.sun_disc = disc
    w.node_tree.links.new(t.outputs[0], n["Background"].inputs[0])
    n["Background"].inputs[1].default_value = power


ow = ("#cfae86", "#dcc09a", "#e7d0b0")


def shell(w, d, h, wallc="#f0ede8", floorm=None, back=True):
    p = plaster(wallc)
    box(-w, w, -6, d, -0.2, 0, floorm or mat("#d9d4cb", 0.35), 0)
    box(-w, w, -6, d, h, h + 0.2, p, 0)
    if back:
        box(-w, w, d, d + 0.2, 0, h, p, 0)
    return p


def chair(x, y, a):
    e = empty((x, y, 0), (0, 0, a))
    f = mat("#d8cdbb", 0.95, Sheen_Weight=0.5)
    bump(f, noise(f, coords(f), 700, 3), 0.4, 0.001)
    o = oak("z", ow)
    for bx, r in (
        ((-0.36, 0.36, -0.36, 0.36, 0.26, 0.42), 0),
        ((-0.36, 0.36, 0.26, 0.42, 0.36, 0.92), -0.18),
    ):
        q = box(*bx, f, 0.055, 6, e)
        q.rotation_euler = (r, 0, 0)
    for sx in (-0.4, 0.4):
        for sy in (-0.34, 0.36):
            box(sx - 0.018, sx + 0.018, sy - 0.018, sy + 0.018, 0, 0.6, o, 0.006, 3, e)
        box(sx - 0.022, sx + 0.022, -0.38, 0.4, 0.6, 0.63, o, 0.008, 3, e)


if what == "room":
    shell(3.4, 3.2, 2.9, floorm=oak("y", ow))
    p = plaster("#f0ede8")
    box(3.4, 3.6, -6, 3.2, 0, 2.9, p, 0)
    for a in (
        (-3.6, -3.4, -6, -0.2, 0, 2.9),
        (-3.6, -3.4, 2.4, 3.2, 0, 2.9),
        (-3.6, -3.4, -0.2, 2.4, 0, 0.4),
        (-3.6, -3.4, -0.2, 2.4, 2.5, 2.9),
    ):
        box(*a, p, 0)
    for y in (0.66, 1.52):
        box(-3.55, -3.5, y - 0.02, y + 0.02, 0.4, 2.5, mat("#f5f4f1", 0.5), 0.002)
    chair(2.05, 1.75, -0.6)
    plants.tree((-2.45, 2.55, 0), 2.0, "summer", 4, scale=1.0, leaf=2.1)
    box(0.95, 1.35, 1.5, 1.9, 0.42, 0.445, oak("x", ow), 0.006)
    box(1.13, 1.17, 1.68, 1.72, 0, 0.42, alu(), 0.002)
    box(1.0, 1.3, 1.55, 1.85, 0, 0.012, alu(), 0.003)
    rug = mat("#e6e0d5", 1, Sheen_Weight=0.5)
    bump(rug, noise(rug, coords(rug), 260, 4), 0.8, 0.004)
    box(0.2, 3.1, 0.6, 2.7, 0, 0.014, rug, 0.005)
    world("#dfeafa", 1.1)
    sun((0.8, 0.42, -0.46), 6.5, 0.8, (1, 0.9, 0.76))
    area((-3.35, 1.1, 1.45), (0, 1.3, 0.9), 120, 2.4, 2.0, (0.95, 0.98, 1))
    area((0, -3, 2.6), (0, 2, 0.8), 38, 3)
    cam((-0.1, -3.3, 1.35), (0.1, 2, 1.12), 30)
elif what == "library":
    fl = mat("#d5d0c7", 0.28)
    shell(2.7, 16, 3.1, floorm=fl)
    o = oak("y", ow)
    oz = oak("z", ow)
    SP = [COV / f"o{i}.jpg" for i in range(8)] + [COV / f"n{i}.jpg" for i in (1, 4, 5, 8, 13, 6)]
    cols = [
        "#6d2f2c",
        "#24405f",
        "#3c4b3c",
        "#b58a4a",
        "#d8cfba",
        "#7b5a3c",
        "#2f3a42",
        "#c9683f",
        "#8d9a86",
        "#ece6d8",
        "#4a2a30",
        "#a8a193",
    ]
    M = [mat(c, 0.6) for c in cols]
    for s in (-1, 1):
        box(min(s * 2.4, s * 2.43), max(s * 2.4, s * 2.43), -3, 14, 0, 2.68, oak("y", ow), 0)
        for z in [0.12 + i * 0.42 for i in range(7)]:
            box(min(s * 2.0, s * 2.4), max(s * 2.0, s * 2.4), -3, 14, z - 0.025, z, o, 0.002)
        for y in range(-3, 15, 2):
            box(min(s * 2.0, s * 2.42), max(s * 2.0, s * 2.42), y - 0.02, y + 0.02, 0, 2.68, oz, 0.002)
        V = {i: ([], []) for i in range(len(M))}
        for z in [0.12 + i * 0.42 for i in range(6)]:
            y = -2.95
            while y < 13.9:
                t = R.uniform(0.018, 0.055)
                h = R.uniform(0.22, 0.34)
                d = R.uniform(0.2, 0.26)
                if abs((y + t / 2 + 3) % 2) < 0.09 or R.random() < 0.012:
                    y += 0.12
                    continue
                v, f = V[R.randrange(len(M))]
                b = len(v)
                x0 = s * (2.4 - d)
                x1 = s * 2.4
                v += [(x, q, k) for x in (x0, x1) for q in (y + 0.001, y + t - 0.001) for k in (z, z + h)]
                f += [
                    tuple(b + i for i in q)
                    for q in (
                        (0, 1, 3, 2),
                        (4, 6, 7, 5),
                        (0, 4, 5, 1),
                        (2, 3, 7, 6),
                        (0, 2, 6, 4),
                        (1, 5, 7, 3),
                    )
                ]
                y += t
        for i, (v, f) in V.items():
            mesh(v, f, M[i])
    for y in range(-2, 16, 2):
        area((0, y, 3.08), (0, y, 0), 46, 0.5, 1.6, (1, 0.93, 0.84))
    e = mat("#ffffff")
    e.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (0.93, 0.97, 1, 1)
    e.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 2.2
    box(-1.3, 1.3, 15.9, 15.95, 0.0, 2.5, e, 0)
    area((0, 15.6, 1.4), (0, 0, 1.2), 260, 2.6, 2.5, (0.93, 0.97, 1))
    box(-0.55, 0.55, 3.2, 7.2, 0.71, 0.75, oak("y", ow), 0.006)
    [
        box(x - 0.03, x + 0.03, y - 0.03, y + 0.03, 0, 0.71, oz, 0.004)
        for x in (-0.48, 0.48)
        for y in (3.3, 7.1)
    ]
    world("#ffffff", 0.14)
    cam((0, -2.4, 1.55), (0, 8, 1.32), 30)
elif what == "beach":
    sky(24, -62, 0.16)
    S.view_settings.exposure = -0.55
    m = mat("#e8d9bd", 0.95)
    v = coords(m)
    n1 = noise(m, v, 1.6, 8)
    n2 = noise(m, v, 240, 5, 0.8)
    bump(m, n2, 0.35, 0.004, bump(m, n1, 0.35, 0.12))
    nx, ny = 170, 120
    from mathutils import noise as N

    vs = [
        (
            (i / nx - 0.5) * 60,
            -6 + j / ny * 20,
            0.42
            - 0.085 * max(0, (-6 + j / ny * 20) - 1.5)
            + 0.1 * N.noise(Vector((i / nx * 22, j / ny * 9, 0))),
        )
        for j in range(ny + 1)
        for i in range(nx + 1)
    ]
    mesh(
        vs,
        [
            (j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i)
            for j in range(ny)
            for i in range(nx)
        ],
        m,
        smooth=True,
    )
    w = mat("#1d6f86", 0.05, IOR=1.33)
    v = coords(w, (0.35, 1, 1))
    bump(w, noise(w, v, 3.2, 8, 0.6), 0.6, 0.12)
    g, l, b = nodes(w)
    sp = g.new("ShaderNodeSeparateXYZ")
    tc = g.new("ShaderNodeNewGeometry")
    l.new(tc.outputs["Position"], sp.inputs[0])
    mr = g.new("ShaderNodeMapRange")
    mr.inputs[1].default_value = 6
    mr.inputs[2].default_value = 60
    l.new(sp.outputs[1], mr.inputs[0])
    l.new(ramp(w, mr.outputs[0], [(0, "#9fd0c8"), (0.25, "#4fa3ab"), (1, "#1c5f7d")]), b.inputs["Base Color"])
    mesh([(-9000, 5, 0), (9000, 5, 0), (9000, 18000, 0), (-9000, 18000, 0)], [(0, 1, 2, 3)], w)
    cam((0, -4.5, 1.75), (0, 40, 1.0), 28)
elif what == "evening":
    d = mat("#4b3b30", 0.35)
    shell(3.4, 3.0, 2.9, "#8a8178", oak("y", ("#5d4632", "#6c523b", "#7c6046")), back=False)
    p = plaster("#8a8178")
    for a in (
        (-3.4, -2.9, 3.0, 3.2, 0, 2.9),
        (2.9, 3.4, 3.0, 3.2, 0, 2.9),
        (-2.9, 2.9, 3.0, 3.2, 0, 0.35),
        (-2.9, 2.9, 3.0, 3.2, 2.55, 2.9),
        (-3.6, -3.4, -6, 3.2, 0, 2.9),
        (3.4, 3.6, -6, 3.2, 0, 2.9),
    ):
        box(*a, p, 0)
    for x in (-0.97, 0.97):
        box(x - 0.015, x + 0.015, 3.05, 3.1, 0.35, 2.55, mat("#2c2b2b", 0.4, 0.6), 0.002)
    for _ in range(420):
        y = R.uniform(120, 900)
        c = R.choice(((1, 0.62, 0.28), (1, 0.75, 0.45), (1, 0.86, 0.66), (0.75, 0.86, 1)))
        q = mat("#000000")
        b = q.node_tree.nodes["Principled BSDF"]
        b.inputs["Emission Color"].default_value = (*c, 1)
        b.inputs["Emission Strength"].default_value = R.uniform(1.2, 7)
        r = y * 0.0007 * R.uniform(0.5, 1.5)
        X = R.uniform(-0.75, 0.75) * y
        Z = -14 + R.uniform(0, 0.06) * y * R.random()
        mesh([(X - r, y, Z - r), (X + r, y, Z - r), (X + r, y, Z + r), (X - r, y, Z + r)], [(0, 1, 2, 3)], q)
    sky(-3.2, 8, 1.0, False)
    chair(2.0, 1.7, -0.6)
    lx, ly = -1.95, 2.35
    lathe(
        [(0, 0), (0.13, 0), (0.13, 0.012), (0.008, 0.02), (0.008, 1.42), (0, 1.42)],
        mat("#2c2b2b", 0.35, 0.7),
        (lx, ly, 0),
    )
    sh = mat("#f7e8cf", 0.9)
    b = sh.node_tree.nodes["Principled BSDF"]
    b.inputs["Emission Color"].default_value = lin("#ffbe78")
    b.inputs["Emission Strength"].default_value = 3.6
    lathe([(0.15, 1.36), (0.19, 1.36), (0.15, 1.62), (0.0, 1.62)], sh, (lx, ly, 0))
    L = bpy.data.lights.new("p", "POINT")
    L.energy = 60
    L.color = (1, 0.7, 0.42)
    L.shadow_soft_size = 0.12
    q = link(bpy.data.objects.new("p", L))
    q.location = (lx, ly, 1.3)
    L = L.copy()
    L.energy = 22
    q = link(bpy.data.objects.new("p", L))
    q.location = (lx, ly, 1.75)
    area((-1, -2, 2.7), (0, 2, 0.8), 9, 3, col=(1, 0.8, 0.6))
    cam((-0.1, -3.0, 1.35), (0.1, 2, 1.15), 30, 1.2, 4.8)
elif what == "garden":
    sky(38, -120, 0.15)
    S.view_settings.exposure = -1.0
    box(-8, 8, -6, 6, -0.2, 0, stone("#dcd7cd", "#cfc9be", "#e6e1d8", 0.7), 0)
    wl = plaster("#f4f1ea")
    box(-8, 8, 4.6, 4.8, 0, 2.5, wl, 0.01)
    for i, (x, y, h, s) in enumerate(
        (
            (-2.0, 3.5, 1.9, 1.35),
            (-1.0, 4.0, 1.3, 1.0),
            (2.2, 3.6, 2.1, 1.35),
            (3.1, 2.6, 1.4, 1.1),
            (-3.2, 2.7, 1.5, 1.2),
        )
    ):
        plants.tree((x, y, 0), h, "summer", 21 + i, scale=s, leaf=1.7, levels=4)
    for i, (x, y, z, h) in enumerate(
        ((-3.4, 7, 1.2, 4), (-0.8, 7.4, 0.9, 3.6), (1.6, 7.2, 1.2, 4.2), (4, 7, 1, 4), (-5.4, 6.6, 1, 4))
    ):
        plants.tree((x, y, z), h, "summer", 40 + i, pot=False, scale=1.25, leaf=2.6, levels=4)
    box(-1.0, 1.35, 3.0, 3.45, 0.40, 0.45, oak("x", ow), 0.006)
    [box(x - 0.03, x + 0.03, 3.05, 3.4, 0, 0.4, stone(), 0.004) for x in (-0.8, 1.15)]
    cam((0, -3.2, 1.45), (0, 4, 1.25), 30)
elif what == "galaxy":
    S.view_settings.exposure = 0.3
    from mathutils import noise as N

    box(-9, 9, -9, 9, -0.6, -0.5, mat("#0b0c10", 0.32), 0)
    pal = ["#e2592b", "#e7b65c", "#5f93c8", "#6fae8e", "#d9d4ca", "#b46a8e"]
    ms = []
    for c in pal:
        m = mat(c, 0.12, Transmission_Weight=0.25, Coat_Weight=0.8)
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Emission Color"].default_value = lin(c)
        b.inputs["Emission Strength"].default_value = 0.06
        ms.append(m)
    base = []
    for m in ms:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=20, radius=1)
        o = bpy.context.object
        o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
        o.data.materials.append(m)
        base.append(o.data)
        bpy.data.objects.remove(o)
    P = []
    for k, (cx, cy, sg, n) in enumerate(
        (
            (-0.95, 0.35, 0.36, 120),
            (0.1, -0.15, 0.3, 95),
            (1.05, 0.4, 0.36, 110),
            (0.75, -0.55, 0.24, 60),
            (-0.55, -0.6, 0.26, 60),
            (0.15, 0.75, 0.26, 60),
        )
    ):
        for _ in range(n):
            p = Vector((R.gauss(cx, sg), R.gauss(cy, sg * 0.7), R.gauss(0, 0.12)))
            r = min(0.05, 0.011 * R.paretovariate(2.3))
            if all((p - q).length > r + s + 0.004 for q, s, _ in P):
                P.append((p, r, k))
                o = link(bpy.data.objects.new("b", base[k]))
                o.location = p
                o.scale = (r,) * 3
    th = mat("#8d8f98", 0.3, 0.6)
    for i, (p, r, k) in enumerate(P):
        if r > 0.019:
            for q, _, _ in sorted((x for x in P if x[2] == k and x[0] != p), key=lambda x: (x[0] - p).length)[
                :3
            ]:
                tube([p, q], 0.0008, th, smooth=False)
    world("#8fa3c8", 0.12)
    area((-1.6, 1.4, 2.2), (0, 0, 0), 95, 0.9)
    area((3, 2, 2.5), (0, 0, 0), 26, 2, col=(0.8, 0.88, 1))
    c = above(3.3, 0, 0.02, 5)
    c.dof.use_dof = True
    c.dof.aperture_fstop = 0.25
    c.dof.focus_distance = 5
elif what == "icon":
    S.view_settings.exposure = 0.12
    S.render.film_transparent = True
    box(-20, 20, 0.42, 0.6, -20, 20, mat("#ffffff", 0.6), 0).is_shadow_catcher = True
    cu = bpy.data.curves.new("z", "FONT")
    cu.body = "ζ"
    cu.font = bpy.data.fonts.load(
        "/Library/Fonts/ParachuteFonts/PF CENTRO SLAB PRO/PFCentroSlabPro-Black.otf"
    )
    cu.size = 3
    cu.extrude = 0.2
    cu.bevel_depth = 0.045
    cu.bevel_resolution = 8
    cu.resolution_u = 48
    z = link(bpy.data.objects.new("z", cu))
    cu.materials.append(mat("#dd3c0a", 0.34, Coat_Weight=0.35))
    z.rotation_euler = (math.pi / 2, 0, 0)
    bpy.context.view_layer.update()
    k = 3.05 / z.dimensions.y
    z.scale = (k, k, 1)
    bpy.context.view_layer.update()
    bb = [z.matrix_world @ Vector(c) for c in z.bound_box]
    z.location.x -= (min(b.x for b in bb) + max(b.x for b in bb)) / 2
    z.location.z -= min(b.z for b in bb)
    z.location.y = 0.17
    hw = (max(b.x for b in bb) - min(b.x for b in bb)) / 2
    a = math.radians(15)
    bx = hw + 2.72 * math.tan(a)
    e = empty((bx + 0.29 * math.cos(a) + 0.03, -0.1, 0.29 * math.sin(a) * 0.2), (0, -a, 0))
    b, _ = spine(TEX / "iconspine.png", 2.76, 0.4, (0, 0, 0), 0, 0.42, 0.55)
    b.parent = e
    world("#ffffff", 0.75)
    area((-4.5, -6, 7), (0, 0, 1.5), 620, 2.6, col=(1, 0.97, 0.92))
    area((6, -6, 2), (0, 0, 1.5), 110, 5, col=(0.92, 0.96, 1))
    cx = (-hw + bx + 0.55) / 2
    front(4.6, cx, 1.5, 2.4, 14)
shoot()
