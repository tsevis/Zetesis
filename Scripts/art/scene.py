"""The shelf of the splash screen and the guide, and the letter and book of the icon, made in Blender.

blender -b --factory-startup -P Scripts/art/scene.py -- splash|guide|icon OUT.png WIDTH HEIGHT SAMPLES
The textures are covers of books out of copyright, and spines drawn for Zetesis. The letter is the ζ of
PF Centro Slab Pro, which has to be installed. Scripts/art/icon.py puts the icon's render on its tile.
"""

import math
import random
import sys
from pathlib import Path

import bpy

B = Path(__file__).parent
T = B / "textures"
what, out, W, H, spp = sys.argv[sys.argv.index("--") + 1 :]
W, H, spp = (int(W), int(H), int(spp))
bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
S.render.engine = "CYCLES"
S.cycles.samples = spp
S.cycles.use_denoising = True
S.render.resolution_x = W
S.render.resolution_y = H
p = bpy.context.preferences.addons["cycles"].preferences
p.compute_device_type = "METAL"
p.get_devices()
for d in p.devices:
    d.use = d.type == "METAL"
S.cycles.device = "GPU"
S.view_settings.view_transform = "AgX"
S.view_settings.look = "AgX - Medium High Contrast"


def hexc(h):
    c = [int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1]


def mat(col=None, img=None, rough=0.6, metal=0, wood=False, coat=0, uvs=(1, 1)):
    m = bpy.data.materials.new("m")
    m.use_nodes = True
    n = m.node_tree.nodes
    l = m.node_tree.links
    b = n["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    if col:
        b.inputs["Base Color"].default_value = hexc(col)
    if img:
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(str(img), check_existing=True)
        l.new(t.outputs[0], b.inputs["Base Color"])
    if wood:
        c = n.new("ShaderNodeTexCoord")
        mp = n.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (9, 3, 0.35) if wood == "v" else (0.35, 3, 9)
        no = n.new("ShaderNodeTexNoise")
        no.inputs["Scale"].default_value = 3
        no.inputs["Detail"].default_value = 9
        no.inputs["Distortion"].default_value = 0.6
        r = n.new("ShaderNodeValToRGB")
        r.color_ramp.elements[0].position = 0.32
        r.color_ramp.elements[0].color = hexc("#a8794c")
        r.color_ramp.elements[1].position = 0.72
        r.color_ramp.elements[1].color = hexc("#d9b283")
        l.new(c.outputs["Object"], mp.inputs[0])
        l.new(mp.outputs[0], no.inputs[0])
        l.new(no.outputs[0], r.inputs[0])
        l.new(r.outputs[0], b.inputs["Base Color"])
    return m


def mesh(v, f, m, uv=None, parent=None, smooth=False):
    me = bpy.data.meshes.new("x")
    me.from_pydata(v, [], f)
    me.update()
    if uv:
        L = me.uv_layers.new()
        for poly in me.polygons:
            for li, vi in zip(poly.loop_indices, poly.vertices):
                L.data[li].uv = uv[vi]
    if smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    o = bpy.data.objects.new("x", me)
    o.data.materials.append(m)
    S.collection.objects.link(o)
    o.parent = parent
    return o


def box(x0, x1, y0, y1, z0, z1, m, parent=None, bev=0.008):
    v = [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    o = mesh(
        v,
        [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)],
        m,
        parent=parent,
    )
    if bev:
        b = o.modifiers.new("b", "BEVEL")
        b.width = bev
        b.segments = 3
    return o


PAGES = mat("#efe6d2", rough=0.9)


def avg(img):
    i = bpy.data.images.load(str(img), check_existing=True)
    px = i.pixels
    w, h = i.size
    k = 4 * (w * (h // 2) + w // 10)
    return [px[k], px[k + 1], px[k + 2]]


def side(img, rough):
    m = mat("#ffffff", rough=rough)
    c = avg(img)
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = [
        x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c
    ] + [1]
    return m


def book(w, h, img, depth=1.5, rough=0.5, round_=0.22, ribs=False):
    """Standing on z=0, spine to the viewer (-y), centred on x=0."""
    e = bpy.data.objects.new("book", None)
    S.collection.objects.link(e)
    s = side(img, rough)
    t = 0.022
    N = 20
    v = []
    uv = []
    f = []
    R = 30 if ribs else 1
    for j in range(R + 1):
        z = h * j / R
        for i in range(N + 1):
            a = i / N
            x = -w / 2 + w * a
            y = -round_ * w * (1 - (2 * a - 1) ** 2) ** 0.5 * 1.0
            if ribs and any(abs(j / R - c) < 0.012 for c in (0.2, 0.366, 0.633, 0.8)):
                y -= 0.02
            v.append((x, y, z))
            uv.append((a, j / R))
    for j in range(R):
        for i in range(N):
            k = j * (N + 1) + i
            f.append((k, k + 1, k + N + 2, k + N + 1))
    o = mesh(v, f, mat(img=img, rough=rough, coat=0.15), uv, e, True)
    sm = o.modifiers.new("s", "SOLIDIFY")
    sm.thickness = t
    sm.offset = -1
    box(-w / 2, -w / 2 + t, 0, depth, 0, h, s, e, 0.006)
    box(w / 2 - t, w / 2, 0, depth, 0, h, s, e, 0.006)
    box(-w / 2 + t, w / 2 - t, 0.01, depth - 0.03, 0.03, h - 0.03, PAGES, e, 0)
    return e


def facing(i, h):
    im = bpy.data.images.load(str(T / f"c{i}.jpg"))
    w = h * im.size[0] / im.size[1]
    e = bpy.data.objects.new("f", None)
    S.collection.objects.link(e)
    s = side(T / f"c{i}.jpg", 0.6)
    box(0, w, 0, 0.03, 0, h, s, e)
    mesh(
        [
            (0.004, -0.004, 0.004),
            (w - 0.004, -0.004, 0.004),
            (w - 0.004, -0.004, h - 0.004),
            (0.004, -0.004, h - 0.004),
        ],
        [(0, 1, 2, 3)],
        mat(img=T / f"c{i}.jpg", rough=0.45, coat=0.1),
        [(0, 0), (1, 0), (1, 1), (0, 1)],
        e,
    )
    box(0.02, w - 0.03, 0.03, 0.22, 0.03, h - 0.03, PAGES, e, 0)
    box(0, w, 0.22, 0.25, 0, h, s, e)
    return (e, w)


def light(kind, loc, rot, e, size, col=(1, 1, 1), sy=None):
    d = bpy.data.lights.new("l", "AREA")
    d.energy = e
    d.size = size
    d.color = col
    if sy:
        d.shape = "RECTANGLE"
        d.size_y = sy
    o = bpy.data.objects.new("l", d)
    o.location = loc
    o.rotation_euler = rot
    S.collection.objects.link(o)
    return o


def world(c, s):
    w = bpy.data.worlds.new("w")
    S.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = hexc(c)
    w.node_tree.nodes["Background"].inputs[1].default_value = s


def camera(loc, target, lens):
    from mathutils import Vector

    c = bpy.data.cameras.new("c")
    c.lens = lens
    o = bpy.data.objects.new("c", c)
    o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    S.collection.objects.link(o)
    S.camera = o
    return c


def lathe(profile, m, x, y):
    N = 64
    v = []
    f = []
    for r, z in profile:
        v += [
            (x + r * math.cos(2 * math.pi * k / N), y + r * math.sin(2 * math.pi * k / N), z)
            for k in range(N)
        ]
    for j in range(len(profile) - 1):
        for k in range(N):
            f.append((j * N + k, j * N + (k + 1) % N, (j + 1) * N + (k + 1) % N, (j + 1) * N + k))
    o = mesh(v, f, m, smooth=True)
    s = o.modifiers.new("s", "SUBSURF")
    s.levels = s.render_levels = 2
    return o


def shelf():
    random.seed(7)
    oak = mat(wood=True, rough=0.45)
    global oakv
    oakv = mat(wood="v", rough=0.45)
    wall = mat("#efe9df", rough=0.9)
    XL = 9.5
    box(-XL, XL, -0.35, 1.9, -0.16, 0, oak)
    box(-XL, XL, -0.2, 1.9, 2.86, 3.0, oak)
    box(-XL, XL, 1.8, 1.9, -1.5, 4, wall, bev=0)
    box(-XL, XL, 0.6, 1.9, -1.6, -1.5, oak)
    n = lambda i, h: ("n", i, h)
    o = lambda i, h: ("o", i, h)
    c = lambda i, h: ("c", i, h)
    seq = [
        n(6, 2.3),
        n(3, 2.0),
        o(2, 2.2),
        o(1, 2.05),
        n(1, 2.15),
        c(940, 2.05),
        n(12, 2.1),
        o(5, 1.9),
        n(9, 2.2),
        n(4, 2.35),
        ("div",),
        o(6, 2.35),
        o(0, 2.15),
        n(7, 2.0),
        n(8, 2.25),
        c(1095, 2.1),
        n(10, 1.95),
        o(3, 2.1),
        n(2, 2.3),
        n(11, 2.15),
        o(4, 2.2),
        n(5, 2.3),
        ("vase",),
        ("div",),
        o(7, 2.0),
        n(0, 2.35),
        n(13, 2.1),
        c(1071, 2.32),
        n(3, 2.05),
        o(2, 2.25),
        n(12, 2.2),
        n(9, 2.0),
        ("stack",),
        n(6, 2.3),
        o(1, 2.1),
        ("div",),
        c(992, 2.15),
        n(4, 2.3),
        o(6, 2.2),
        n(8, 2.05),
        n(10, 2.3),
        o(0, 2.2),
        n(13, 2.1),
        c(998, 2.1),
        o(5, 2.0),
        n(2, 2.35),
        n(10, 2.0),
        o(3, 2.2),
        n(5, 2.1),
        c(1000, 2.1),
        n(11, 2.3),
        o(4, 2.2),
    ]
    return seq


def widths(it):
    k = it[0]
    if k in "no":
        i = bpy.data.images.load(str(T / f"{k}{it[1]}.jpg"), check_existing=True)
        return i.size[0] / i.size[1] * 2.2 * 1.15
    if k == "c":
        i = bpy.data.images.load(str(T / f"c{it[1]}.jpg"), check_existing=True)
        return it[2] * i.size[0] / i.size[1] + 0.05
    return {"div": 0.12, "gap": it[1] if k == "gap" else 0, "vase": 1.0, "stack": 2.15, "lean": 0.62}[k]


def build():
    global seq
    seq = shelf()
    total = sum(widths(i) + 0.012 for i in seq)
    x = -total / 2
    print("TOTAL", total)
    for it in seq:
        w = widths(it)
        k = it[0]
        if k in "no":
            b = book(
                w,
                it[2],
                T / f"{k}{it[1]}.jpg",
                rough=0.38 if k == "n" else 0.55,
                round_=0.1 if k == "n" else 0.3,
                ribs=k == "o",
            )
            b.location = (x + w / 2, random.uniform(0.0, 0.12), 0)
        elif k == "c":
            b, _ = facing(it[1], it[2])
            b.location = (x + 0.02, 0.12, 0)
            b.rotation_euler = (-0.05, 0, 0)
        elif k == "div":
            box(x + 0.02, x + 0.1, -0.2, 1.9, 0, 2.86, oakv)
        elif k == "lean":
            i = bpy.data.images.load(str(T / f"n{it[1]}.jpg"), check_existing=True)
            bw = i.size[0] / i.size[1] * 2.2 * 1.15
            a = -0.16
            b = book(bw, it[2], T / f"n{it[1]}.jpg", rough=0.38, round_=0.1)
            b.rotation_euler = (0, a, 0)
            b.location = (
                x + bw / 2 * math.cos(a) + it[2] * math.sin(-a) + 0.01,
                0.05,
                bw / 2 * math.sin(-a) + 0.0,
            )
        elif k == "vase":
            lathe(
                [
                    (0, 0),
                    (0.27, 0),
                    (0.3, 0.04),
                    (0.43, 0.35),
                    (0.4, 0.65),
                    (0.2, 0.9),
                    (0.13, 1.05),
                    (0.15, 1.2),
                    (0.19, 1.26),
                    (0.16, 1.25),
                    (0.1, 1.05),
                    (0, 1.0),
                ],
                mat("#c8643a", rough=0.75),
                x + w / 2,
                0.45,
            )
        elif k == "stack":
            z = 0
            for kk, i, l in (("o", 5, 2.0), ("n", 1, 1.9), ("n", 5, 1.8), ("o", 0, 1.65)):
                im = bpy.data.images.load(str(T / f"{kk}{i}.jpg"), check_existing=True)
                bw = im.size[0] / im.size[1] * 2.2 * 1.0
                b = book(bw, l, T / f"{kk}{i}.jpg", rough=0.45, round_=0.12 if kk == "n" else 0.28)
                b.rotation_euler = (0, -math.pi / 2, 0)
                b.location = (x + l + 0.05, random.uniform(0, 0.08), z + bw / 2)
                z += bw + 0.004
            lathe(
                [
                    (0, z),
                    (0.2, z),
                    (0.33, z + 0.12),
                    (0.36, z + 0.27),
                    (0.345, z + 0.28),
                    (0.3, z + 0.13),
                    (0, z + 0.06),
                ],
                mat("#f4f1ea", rough=0.3, coat=0.4),
                x + 1.0,
                0.5,
            )
        x += w + 0.012


def icon():
    from mathutils import Vector

    cu = bpy.data.curves.new("z", "FONT")
    cu.body = "ζ"
    cu.font = bpy.data.fonts.load(
        "/Library/Fonts/ParachuteFonts/PF CENTRO SLAB PRO/PFCentroSlabPro-Black.otf"
    )
    cu.size = 3
    cu.extrude = 0.26
    cu.bevel_depth = 0.035
    cu.bevel_resolution = 5
    cu.resolution_u = 32
    z = bpy.data.objects.new("z", cu)
    S.collection.objects.link(z)
    z.data.materials.append(mat("#fbf3e6", rough=0.38, coat=0.25))
    z.rotation_euler = (math.pi / 2, 0, 0)
    bpy.context.view_layer.update()
    k = 3.05 / z.dimensions.y
    z.scale = (k, k, 1)
    bpy.context.view_layer.update()
    bb = [z.matrix_world @ Vector(c) for c in z.bound_box]
    z.location.x -= (min(b.x for b in bb) + max(b.x for b in bb)) / 2
    z.location.z -= min(b.z for b in bb)
    hw = (max(b.x for b in bb) - min(b.x for b in bb)) / 2
    a = math.radians(15)
    bw, bh = (0.62, 2.78)
    corner = (hw, 2.72)
    bx = corner[0] + corner[1] * math.tan(a)
    b = book(bw, bh, T / "icon.jpg", depth=0.62, rough=0.42, round_=0.24)
    b.rotation_euler = (0, -a, 0)
    b.location = (bx + bw / 2 * math.cos(a) + 0.015, -0.2, bw / 2 * math.sin(a) * 1.0)
    low = b.location.z - bw / 2 * math.sin(a)
    b.location.z -= min(low, 0)
    wall = box(-20, 20, 0.42, 0.5, -20, 20, mat("#ffffff"), bev=0)
    wall.is_shadow_catcher = True
    S.render.film_transparent = True
    world("#ffffff", 0.75)
    cx = (-hw + bx + bw) / 2
    light("k", (-4.5, -6, 7), (math.radians(45), 0, math.radians(-36)), 900, 2.2, (1, 0.96, 0.9))
    light("f", (6, -6, 2), (math.radians(75), 0, math.radians(45)), 160, 5, (0.9, 0.95, 1))
    c = camera((cx + 0.9, -14, 3.0), (cx, 0, 1.5), 50)
    c.angle = 2 * math.atan(2.02 / 14)
    S.view_settings.exposure = 0.35


if what == "icon":
    icon()
else:
    build()
    world("#fff4e6", 0.55)
    light("a", (-5, -6, 5), (math.radians(52), 0, math.radians(-38)), 900, 4, (1, 0.96, 0.9))
    light("b", (0, 0.1, 2.83), (0, 0, 0), 60 if what != "x" else 0, 16, (1, 0.82, 0.6), 0.12)
    light("c", (6, -7, 2), (math.radians(80), 0, math.radians(38)), 220, 5, (0.85, 0.92, 1))
    if what == "splash":
        c = camera((1.5, -12, 1.9), (1.5, 0, 1.42), 50)
        c.angle = 2 * math.atan(4.35 / 12)
    else:
        c = camera((-0.3, -15, 1.75), (-0.3, 0, 1.33), 50)
        c.angle = 2 * math.atan(7.55 / 15)
S.render.filepath = out
bpy.ops.render.render(write_still=True)
