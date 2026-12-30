"""The studio every space of Zetesis is photographed in: one set of materials, one light, one way to look.

First the drawn covers and spines, once: python3 covers.py; python3 spines.py (in tex/, which git ignores). Then blender -b --factory-startup -P SCENE -- OUT.png WIDTH HEIGHT SAMPLES and:
bookshop.py   winter|spring|summer|autumn [night] [sides] [twigs]    the shop window, 3840x2580; sides: what is beside it, for sides.py to join;
              twigs: the trees alone, for twigs.py
shade.py      SAMPLES blind|hook|bell                                the shop's blind and its bell: see there
roundtable.py the round table from above: see there
reading.py    library|room|evening|garden|beach                      the places round an open book, 3200x2000
household.py  desk [night]                                           the study's desk, 3840x2580
household.py  tray 960x1280, drawer 4200x428, splash 3040x1240, guide 4800x960
household.py  file 1440x480                                           a drawer of the cabinet of topics
household.py  topic COVER COVER COVER                                the guide's three shelves, 1120x560
walls.py      PIECE [night]                                          the walls, the floor, the long table, also at rest, the cabinet and the sky,
              for develop.py to finish: see there
greenhouse.py  WIDTH HEIGHT SAMPLES bench|bed day|night               the greenhouse of the papers: see there
classroom.py  WIDTH HEIGHT SAMPLES board|ledge day|night              the board of the papers and its ledge: see there
shelf.py      SAMPLES day|night                                      the bookcase of the shelves, one shelf of it: see there
emblem.py     the icon, for ../icon.py; cart.py  the cart in pieces, for cartsheet.py: see there
The letters are of PF Centro, which has to be installed.
"""

import math
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).parent
TEX = HERE / "tex"
COV = HERE.parent / "textures"
WORLD = Path(bpy.utils.resource_path("LOCAL")) / "datafiles/studiolights/world"
S = None
ACCENT = "#e2592b"
# The two woods of the house, from their dark to their light grain: ash limed almost white, and oak smoked almost black.
ASH = ("#bfb09b", "#cdc0ad", "#dacfbf")
SMOKED = ("#282523", "#35312e", "#433e3a")


def start(out, W, H, spp, exposure=0.0, look="AgX - Medium High Contrast"):
    global S
    bpy.ops.wm.read_factory_settings(use_empty=True)
    S = bpy.context.scene
    S.render.engine = "CYCLES"
    c = S.cycles
    c.samples = spp
    c.use_denoising = True
    c.use_adaptive_sampling = True
    c.max_bounces = 10
    c.transparent_max_bounces = 12
    c.sample_clamp_indirect = 6
    c.blur_glossy = 0.5
    S.render.resolution_x, S.render.resolution_y = W, H
    S.render.filepath = str(out)
    p = bpy.context.preferences.addons["cycles"].preferences
    p.compute_device_type = "METAL"
    p.get_devices()
    for d in p.devices:
        d.use = d.type == "METAL"
    c.device = "GPU"
    S.view_settings.view_transform = "AgX"
    S.view_settings.look = look
    S.view_settings.exposure = exposure
    return S


def shoot():
    bpy.ops.render.render(write_still=True)


def shoot_sides(middle, overlap):
    """What is left and right of the middle part of the view, each in a picture of its own."""
    r, out = S.render, Path(S.render.filepath)
    r.use_border = r.use_crop_to_border = True
    edge = (1 - middle) / 2 + overlap
    for name, x0, x1 in (("left", 0, edge), ("right", 1 - edge, 1)):
        r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = x0, x1, 0, 1
        r.filepath = str(out.with_name(f"{out.stem}-{name}.png"))
        shoot()


def lin(h):
    c = [int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1]


def mat(col="#ffffff", rough=0.5, metal=0, name="m", **k):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = lin(col)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    for a, v in k.items():
        b.inputs[a.replace("_", " ")].default_value = v
    return m


def nodes(m):
    t = m.node_tree
    return t.nodes, t.links, t.nodes["Principled BSDF"]


def coords(m, scale=(1, 1, 1), rot=(0, 0, 0), kind="Object"):
    n, l, _b = nodes(m)
    c = n.new("ShaderNodeTexCoord")
    p = n.new("ShaderNodeMapping")
    p.inputs["Scale"].default_value = scale
    p.inputs["Rotation"].default_value = rot
    l.new(c.outputs[kind], p.inputs[0])
    return p.outputs[0]


def noise(m, vec, scale, detail=6, rough=0.55, dist=0):
    n, l, _b = nodes(m)
    t = n.new("ShaderNodeTexNoise")
    t.inputs["Scale"].default_value = scale
    t.inputs["Detail"].default_value = detail
    t.inputs["Roughness"].default_value = rough
    t.inputs["Distortion"].default_value = dist
    l.new(vec, t.inputs["Vector"])
    return t.outputs[0]


def ramp(m, fac, stops):
    n, l, _b = nodes(m)
    r = n.new("ShaderNodeValToRGB")
    e = r.color_ramp.elements
    while len(e) < len(stops):
        e.new(0.5)
    for x, (p, c) in zip(e, stops):
        x.position = p
        x.color = lin(c)
    l.new(fac, r.inputs[0])
    return r.outputs[0]


def bump(m, height, strength=0.1, dist=0.002, prev=None):
    n, l, b = nodes(m)
    u = n.new("ShaderNodeBump")
    u.inputs["Strength"].default_value = strength
    u.inputs["Distance"].default_value = dist
    l.new(height, u.inputs["Height"])
    if prev:
        l.new(prev, u.inputs["Normal"])
    l.new(u.outputs[0], b.inputs["Normal"])
    return u.outputs[0]


def steel(rough=0.27, col="#b4b7ba"):
    """The one metal of the house, drawn. There is nothing golden in it."""
    return mat(col, rough, 1, name="steel", Anisotropic=0.3)


def plaster(col="#ebeae8"):
    m = mat(col, 0.92, name="plaster")
    v = coords(m)
    _n, _l, _b = nodes(m)
    a = bump(m, noise(m, v, 9, 5), 0.25, 0.004)
    bump(m, noise(m, v, 420, 3), 0.18, 0.0006, a)
    return m


def stone(col="#d9d7d3", dark="#c6c3bf", light="#e6e4e1", rough=0.62):
    m = mat(col, rough, name="stone")
    v = coords(m)
    n, l, b = nodes(m)
    big = noise(m, v, 2.2, 10, 0.62, 0.8)
    fine = noise(m, v, 260, 6, 0.6)
    mx = n.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    mx.blend_type = "MULTIPLY"
    mx.inputs["Factor"].default_value = 0.55
    l.new(ramp(m, big, [(0.3, dark), (0.5, col), (0.72, light)]), mx.inputs[6])
    l.new(ramp(m, fine, [(0.25, "#d8d6d3"), (0.6, "#ffffff")]), mx.inputs[7])
    l.new(mx.outputs[2], b.inputs["Base Color"])
    bump(m, fine, 0.16, 0.001)
    return m


def oak(axis="x", tone=ASH, rough=0.48):
    m = mat("#d3cabd", rough, name="oak")
    n, l, b = nodes(m)
    s = {"x": (0.55, 9, 9), "y": (9, 0.55, 9), "z": (9, 9, 0.55)}[axis]
    f = {"x": (2.2, 150, 150), "y": (150, 2.2, 150), "z": (150, 150, 2.2)}[axis]
    a = noise(m, coords(m, s), 1.5, 8, 0.6, 1.5)
    g = noise(m, coords(m, f), 1.1, 5, 0.7)
    mx = n.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    mx.blend_type = "MULTIPLY"
    mx.inputs["Factor"].default_value = 0.5
    l.new(ramp(m, a, [(0.28, tone[0]), (0.5, tone[1]), (0.72, tone[2])]), mx.inputs[6])
    l.new(ramp(m, g, [(0.3, "#b4ada3"), (0.52, "#ffffff")]), mx.inputs[7])
    l.new(mx.outputs[2], b.inputs["Base Color"])
    bump(m, g, 0.16, 0.0008)
    return m


def glass(tint="#f5f9fa", refl=0.55):
    m = bpy.data.materials.new("glass")
    m.use_nodes = True
    t = m.node_tree
    n = t.nodes
    n.clear()
    o = n.new("ShaderNodeOutputMaterial")
    x = n.new("ShaderNodeMixShader")
    a = n.new("ShaderNodeBsdfTransparent")
    a.inputs[0].default_value = lin(tint)
    g = n.new("ShaderNodeBsdfGlossy")
    g.inputs["Roughness"].default_value = 0
    f = n.new("ShaderNodeFresnel")
    f.inputs[0].default_value = 1.45
    k = n.new("ShaderNodeMath")
    k.operation = "MULTIPLY"
    k.inputs[1].default_value = refl
    t.links.new(f.outputs[0], k.inputs[0])
    t.links.new(k.outputs[0], x.inputs[0])
    t.links.new(a.outputs[0], x.inputs[1])
    t.links.new(g.outputs[0], x.inputs[2])
    t.links.new(x.outputs[0], o.inputs[0])
    return m


def picture(path, rough=0.5, coat=0, bumpy=0):
    m = mat("#ffffff", rough, name="pic", Coat_Weight=coat)
    n, l, b = nodes(m)
    i = n.new("ShaderNodeTexImage")
    i.image = bpy.data.images.load(str(path), check_existing=True)
    l.new(i.outputs[0], b.inputs["Base Color"])
    if bumpy:
        bump(m, noise(m, coords(m), 1500, 2), bumpy, 0.0003)
    return m


def link(o):
    S.collection.objects.link(o)
    return o


def mesh(v, f, m, uv=None, smooth=False):
    me = bpy.data.meshes.new("x")
    me.from_pydata(v, [], f)
    me.update()
    if uv:
        L = me.uv_layers.new()
        for p in me.polygons:
            for li, vi in zip(p.loop_indices, p.vertices):
                L.data[li].uv = uv[vi]
    if smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    o = bpy.data.objects.new("x", me)
    for q in m if isinstance(m, (list, tuple)) else [m]:
        me.materials.append(q)
    return link(o)


def box(x0, x1, y0, y1, z0, z1, m, bev=0.002, seg=3, parent=None):
    """Its origin is its own middle, so grain and bevels follow it when it turns."""
    c = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
    v = [(x - c[0], y - c[1], z - c[2]) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    o = mesh(v, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], m)
    o.location = c
    o.parent = parent
    if bev:
        b = o.modifiers.new("b", "BEVEL")
        b.width = bev
        b.segments = seg
        o.modifiers.new("n", "WEIGHTED_NORMAL")
        o.data.polygons.foreach_set("use_smooth", [True] * 6)
    return o


def empty(loc=(0, 0, 0), rot=(0, 0, 0)):
    e = link(bpy.data.objects.new("e", None))
    e.location = loc
    e.rotation_euler = rot
    return e


def tube(pts, r, m, cyclic=False, smooth=True):
    c = bpy.data.curves.new("t", "CURVE")
    c.dimensions = "3D"
    c.bevel_depth = r
    c.bevel_resolution = 6
    c.use_fill_caps = True
    s = c.splines.new("BEZIER" if smooth else "POLY")
    if smooth:
        s.bezier_points.add(len(pts) - 1)
        for b, p in zip(s.bezier_points, pts):
            b.co = p
            b.handle_left_type = b.handle_right_type = "AUTO"
    else:
        s.points.add(len(pts) - 1)
        for b, p in zip(s.points, pts):
            b.co = (*p, 1)
    s.use_cyclic_u = cyclic
    o = link(bpy.data.objects.new("t", c))
    c.materials.append(m)
    return o


def lathe(prof, m, loc, n=96):
    v = [
        (r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n), z)
        for r, z in prof
        for i in range(n)
    ]
    o = mesh(
        v,
        [
            (j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i)
            for j in range(len(prof) - 1)
            for i in range(n)
        ],
        m,
        smooth=True,
    )
    o.location = loc
    return o


_avg = {}


def mean(path):
    if path not in _avg:
        i = bpy.data.images.load(str(path), check_existing=True)
        w, h = i.size
        import numpy as np

        a = np.empty(w * h * 4, np.float32)
        i.pixels.foreach_get(a)
        e = a.reshape(h, w, 4)[:, : max(2, w // 40), :3].reshape(-1, 3).mean(0)
        _avg[path] = "#{:02x}{:02x}{:02x}".format(*tuple(int(max(0, min(1, q)) * 255) for q in e))
    return _avg[path]


def size(path):
    return bpy.data.images.load(str(path), check_existing=True).size[:]


def book(path, h, t=0.022, rough=0.45, coat=0.15, loc=(0, 0, 0), lean=0, yaw=0):
    """A hardback standing on z=0, its cover to the viewer (-y), centred on x. Returns its empty and its width."""
    w = h * size(path)[0] / size(path)[1]
    e = empty(loc, (-lean, 0, yaw))
    pg = mat("#ece9e2", 0.95, name="pages")
    bump(pg, noise(pg, coords(pg, (1, 900, 1)), 1, 1), 0.5, 0.0006)
    cl = mat(mean(path), rough, name="cloth")
    bt = 0.0024
    box(-w / 2 + 0.003, w / 2 - 0.004, bt, t - bt, 0.003, h - 0.003, pg, 0.0004, 1, e)
    for y in (0, t - bt):
        box(-w / 2, w / 2, y, y + bt, 0, h, cl, 0.0008, 2, e)
    box(-w / 2 - 0.0012, -w / 2 + 0.0022, 0, t, 0, h, cl, 0.001, 3, e)
    i = 0.0005
    f = mesh(
        [
            (-w / 2 + i, -0.0001, i),
            (w / 2 - i, -0.0001, i),
            (w / 2 - i, -0.0001, h - i),
            (-w / 2 + i, -0.0001, h - i),
        ],
        [(0, 1, 2, 3)],
        picture(path, rough, coat),
        [(0, 0), (1, 0), (1, 1), (0, 1)],
    )
    f.parent = e
    return e, w


def spine(path, h, d=0.17, loc=(0, 0, 0), roll=0, rough=0.5, r=0.35):
    """A book seen from its spine, which is a little round."""
    w = h * size(path)[0] / size(path)[1] * 1.12
    e = empty(loc, (0, roll, 0))
    cl = mat(mean(path), rough)
    pg = mat("#ece9e2", 0.95)
    N = 14
    v = []
    uv = []
    f = []
    for j, z in enumerate((0, h)):
        for i in range(N + 1):
            a = i / N
            v.append(((a - 0.5) * w, -math.sin(a * math.pi) * w * r * 0.5, z))
            uv.append((a, j))
    f = [(i, i + 1, N + 2 + i, N + 1 + i) for i in range(N)]
    mesh(v, f, picture(path, rough, 0.1), uv, True).parent = e
    mesh([(p[0], p[1], h) for p in v[: N + 1]], [tuple(range(N + 1))], cl).parent = e
    for x in (-w / 2, w / 2 - 0.0024):
        box(x, x + 0.0024, 0, d, 0, h, cl, 0.0006, 2, e)
    box(-w / 2 + 0.0024, w / 2 - 0.0024, 0.001, d - 0.004, 0.003, h - 0.004, pg, 0, 1, e)
    return e, w


def text(s, h, depth, m, loc, font, align="CENTER", rot=(math.pi / 2, 0, 0), bev=0.0006):
    c = bpy.data.curves.new("s", "FONT")
    c.body = s
    c.font = bpy.data.fonts.load(font)
    c.size = h
    c.extrude = depth
    c.bevel_depth = bev
    c.bevel_resolution = 3
    c.align_x = align
    c.align_y = "CENTER"
    c.space_character = 1.02
    o = link(bpy.data.objects.new("s", c))
    c.materials.append(m)
    o.location = loc
    o.rotation_euler = rot
    return o


def area(loc, target, power, sx, sy=None, col=(1, 1, 1), spread=math.pi, cam=False):
    L = bpy.data.lights.new("a", "AREA")
    L.energy = power
    L.shape = "RECTANGLE"
    L.size = sx
    L.size_y = sy or sx
    L.color = col
    L.spread = spread
    o = link(bpy.data.objects.new("a", L))
    o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    o.visible_camera = cam
    return o


def sun(direction, power, angle=0.6, col=(1, 0.978, 0.946)):
    L = bpy.data.lights.new("s", "SUN")
    L.energy = power
    L.angle = math.radians(angle)
    L.color = col
    o = link(bpy.data.objects.new("s", L))
    o.rotation_euler = Vector(direction).to_track_quat("-Z", "Y").to_euler()
    return o


def world(col="#ffffff", power=0.5, hdr=None, turn=0):
    w = bpy.data.worlds.new("w")
    S.world = w
    w.use_nodes = True
    n = w.node_tree.nodes
    l = w.node_tree.links
    b = n["Background"]
    b.inputs[1].default_value = power
    b.inputs[0].default_value = lin(col)
    if hdr:
        t = n.new("ShaderNodeTexEnvironment")
        t.image = bpy.data.images.load(str(WORLD / hdr))
        c = n.new("ShaderNodeTexCoord")
        p = n.new("ShaderNodeMapping")
        p.inputs["Rotation"].default_value = (0, 0, turn)
        l.new(c.outputs["Generated"], p.inputs[0])
        l.new(p.outputs[0], t.inputs[0])
        l.new(t.outputs[0], b.inputs[0])


def front(width, cx, cz, eye, dist=9.0, fstop=None, focus=0):
    """A camera that looks straight ahead from the height `eye` and is shifted down to (cx, cz): uprights stay upright and covers stay rectangles."""
    c = bpy.data.cameras.new("c")
    o = link(bpy.data.objects.new("c", c))
    o.location = (cx, -dist, eye)
    o.rotation_euler = (math.pi / 2, 0, 0)
    c.sensor_width = 36
    c.lens = 36 * dist / width
    c.shift_y = (cz - eye) / width
    c.clip_end = 500
    if fstop:
        c.dof.use_dof = True
        c.dof.aperture_fstop = fstop
        c.dof.focus_distance = dist + focus
    S.camera = o
    return c


def above(width, cx, cy, height=6.0):
    c = bpy.data.cameras.new("c")
    o = link(bpy.data.objects.new("c", c))
    o.location = (cx, cy, height)
    c.sensor_width = 36
    c.lens = 36 * height / width
    S.camera = o
    return c
