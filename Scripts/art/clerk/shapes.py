"""Simple solids that are added to the body."""

import numpy as np
from geometry import unit

AROUND = 12  # corners of a tube's cross section


def tube(line, radii):
    """A tube along a line: its corners and its quads."""
    line = np.asarray(line)
    heading = np.gradient(line, axis=0)
    heading /= np.linalg.norm(heading, axis=1, keepdims=True)
    angle = np.linspace(0, 2 * np.pi, AROUND, endpoint=False)
    rings = []
    for point, along, radius in zip(line, heading, radii):
        u = unit(np.cross(along, [0.3, 1, 0.2]))
        v = np.cross(along, u)
        circle = np.cos(angle)[:, None] * u + np.sin(angle)[:, None] * v
        rings.append(point + radius * circle)
    quads = [
        [
            i * AROUND + j,
            i * AROUND + (j + 1) % AROUND,
            (i + 1) * AROUND + (j + 1) % AROUND,
            (i + 1) * AROUND + j,
        ]
        for i in range(len(line) - 1)
        for j in range(AROUND)
    ]
    return np.concatenate(rings), np.array(quads)
