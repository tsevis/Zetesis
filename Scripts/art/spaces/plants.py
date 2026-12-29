"""One small tree in one pot: it carries the season."""

import math
import random

import bpy
import studio as st
from mathutils import Euler, Vector

MAPLE = ("#b8432a", "#cb5a36", "#8f2f22")  # the leaves of autumn, red and never yellow


def leafmesh(l, w, m, curl=0.25):
    N = 6
    v = []
    f = []
    for i in range(N + 1):
        t = i / N
        a = w * math.sin(math.pi * t**0.85) * 0.5
        z = -curl * l * t * t
        v += [(-a, l * t, z + a * 0.35), (0, l * t, z), (a, l * t, z + a * 0.35)]
    for i in range(N):
        k = i * 3
        f += [(k, k + 1, k + 4, k + 3), (k + 1, k + 2, k + 5, k + 4)]
    o = st.mesh(v, f, m, smooth=True)
    d = o.data
    bpy.data.objects.remove(o)
    return d


def leafmat(col, back=None, rough=0.42, trans=0.25):
    m = st.mat(col, rough, name="leaf", Transmission_Weight=0, Subsurface_Weight=0.12)
    n, l, b = st.nodes(m)
    i = n.new("ShaderNodeObjectInfo")
    h = n.new("ShaderNodeHueSaturation")
    h.inputs["Color"].default_value = st.lin(col)
    r = n.new("ShaderNodeMapRange")
    r.inputs[3].default_value = 0.7
    r.inputs[4].default_value = 1.25
    l.new(i.outputs["Random"], r.inputs[0])
    l.new(r.outputs[0], h.inputs["Value"])
    l.new(h.outputs[0], b.inputs["Base Color"])
    t = n.new("ShaderNodeBsdfTranslucent")
    l.new(h.outputs[0], t.inputs[0])
    x = n.new("ShaderNodeMixShader")
    x.inputs[0].default_value = trans
    o = n["Material Output"]
    l.new(b.outputs[0], x.inputs[1])
    l.new(t.outputs[0], x.inputs[2])
    l.new(x.outputs[0], o.inputs[0])
    return m


def tree(loc, height=0.8, season="summer", seed=4, pot=True, scale=1, leaf=1, levels=3):
    R = random.Random(seed)
    root = st.empty(loc)
    root.scale = (scale,) * 3
    bark = st.mat("#7d6f60", 0.85)
    n = st.noise(bark, st.coords(bark), 60, 8)
    st.bump(bark, n, 0.6, 0.003)
    base = 0
    if pot:
        c = st.mat("#dcd8d0", 0.75)
        st.bump(c, st.noise(c, st.coords(c), 260, 4), 0.15, 0.0008)
        P = 0.115
        h = 0.2
        o = st.lathe(
            [
                (0, 0),
                (P * 0.86, 0),
                (P * 0.9, 0.004),
                (P, h - 0.004),
                (P - 0.002, h),
                (P - 0.012, h),
                (P - 0.014, h - 0.006),
                (P - 0.016, h - 0.02),
                (0, h - 0.02),
            ],
            c,
            (0, 0, 0),
        )
        o.parent = root
        s = st.mat("#3b2f27", 1)
        g = st.mesh(
            [(0, 0, h - 0.018)]
            + [
                (
                    (P - 0.015) * math.cos(a * math.pi / 24),
                    (P - 0.015) * math.sin(a * math.pi / 24),
                    h - 0.018,
                )
                for a in range(48)
            ],
            [(0, 1 + i, 1 + (i + 1) % 48) for i in range(48)],
            s,
        )
        g.parent = root
        base = h - 0.02
    tips = []

    def grow(p, d, l, r, k):
        pts = [p]
        q = p.copy()
        e = d.copy()
        for i in range(4):
            e = (e + Vector((R.gauss(0, 0.13), R.gauss(0, 0.13), 0.05))).normalized()
            q = q + e * l / 4
            pts.append(q.copy())
        c = st.tube([tuple(a) for a in pts], r, bark)
        c.data.splines[0].bezier_points[-1].radius = 0.6
        c.parent = root
        if k <= 1:
            tips.extend((pts[i], pts[i + 1]) for i in range(4))
        if k == 0:
            return
        for i in range(3):
            a = R.uniform(0, 6.28) + i * 2.1
            s = R.uniform(0.55, 0.95)
            nd = (e + Vector((math.cos(a) * s, math.sin(a) * s, R.uniform(0.0, 0.4)))).normalized()
            grow(pts[R.choice((2, 3, 4))] if i else q, nd, l * R.uniform(0.6, 0.78), r * 0.6, k - 1)

    grow(
        Vector((0, 0, base)),
        Vector((0.05, 0, 1)),
        height * 0.42 * (0.88 if levels > 3 else 1),
        0.0085 * (1.5 if levels > 3 else 1),
        levels,
    )
    if season == "winter":
        sn = st.mat("#f6f9fc", 0.7, Subsurface_Weight=0.5, Subsurface_Scale=0.01)
        for a, b in tips:
            if R.random() < 0.6:
                c = st.tube(
                    [
                        tuple(a + Vector((0, 0, 0.0018))),
                        tuple((a + b) / 2 + Vector((0, 0, 0.0024))),
                        tuple(b + Vector((0, 0, 0.0016))),
                    ],
                    0.0021,
                    sn,
                )
                c.parent = root
        return root
    look = {
        "summer": (0.036, 0.011, ["#6f7f58", "#8a9673", "#5c6d4c"], 7),
        "spring": (0.017, 0.015, ["#f7dfe3", "#fbeff0", "#f2c9d2"], 9),
        "autumn": (0.034, 0.02, MAPLE, 4),
    }[season]
    L = [leafmesh(look[0], look[1], leafmat(c, trans=0.35)) for c in look[2]]
    for a, b in tips:
        for _ in range(look[3]):
            o = st.link(bpy.data.objects.new("l", R.choice(L)))
            t = R.random()
            o.location = a.lerp(b, t)
            o.rotation_euler = Euler((R.uniform(-0.9, 0.9), R.uniform(-0.7, 0.7), R.uniform(0, 6.28)))
            k = R.uniform(0.7, 1.15) * leaf
            o.scale = (k, k, k)
            o.parent = root
    return root


def fallen(area_, n, cols=MAPLE, size=(0.034, 0.02), z=0.002, seed=1):
    R = random.Random(seed)
    L = [leafmesh(size[0], size[1], leafmat(c), 0.12) for c in cols]
    for _ in range(n):
        o = st.link(bpy.data.objects.new("l", R.choice(L)))
        o.location = (R.uniform(*area_[0]), R.uniform(*area_[1]), z + R.uniform(0, 0.004))
        o.rotation_euler = (R.uniform(-0.2, 0.2), R.uniform(-0.2, 0.2), R.uniform(0, 6.28))
