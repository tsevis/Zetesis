"""Snow that has settled: soft drifts with a round edge."""

import math

import studio as st
from mathutils import Vector
from mathutils import noise as N


def snow():
    m = st.mat("#f4f7fb", 0.65, Subsurface_Weight=0.6, Subsurface_Scale=0.012)
    st.bump(m, st.noise(m, st.coords(m), 340, 5, 0.7), 0.5, 0.002)
    return m


def drift(m, x0, x1, y0, y1, z, height, step=0.012, edge=0.05, seed=0):
    nx, ny = int((x1 - x0) / step), max(3, int((y1 - y0) / step))
    points = []
    for j in range(ny + 1):
        for i in range(nx + 1):
            x, y = x0 + (x1 - x0) * i / nx, y0 + (y1 - y0) * j / ny
            near = min(1, max(0, min(x - x0, x1 - x, y - y0, y1 - y)) / edge)
            swell = (
                1
                + 0.45 * N.noise(Vector((x * 3.5 + seed, y * 3.5, 0)))
                + 0.12 * N.noise(Vector((x * 22, y * 22, seed)))
            )
            points.append((x, y, z + height * math.sqrt(1 - (1 - near) ** 2) * swell))
    row = nx + 1
    faces = [
        (j * row + i, j * row + i + 1, (j + 1) * row + i + 1, (j + 1) * row + i)
        for j in range(ny)
        for i in range(nx)
    ]
    return st.mesh(points, faces, m, smooth=True)
