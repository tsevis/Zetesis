"""Small sums used everywhere: directions, turns and eased changes. Metres and radians."""

from itertools import pairwise

import numpy as np

D2R = np.pi / 180
X, Y, Z = np.eye(3)


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def rot(axis, angle):
    """The turn by an angle about an axis."""
    x, y, z = unit(axis)
    c, s = np.cos(angle), np.sin(angle)
    d = 1 - c
    return np.array(
        [
            [c + x * x * d, x * y * d - z * s, x * z * d + y * s],
            [y * x * d + z * s, c + y * y * d, y * z * d - x * s],
            [z * x * d - y * s, z * y * d + x * s, c + z * z * d],
        ]
    )


def about_z(angle):
    return rot(Z, angle)


def frame(along, side):
    """Three axes as columns: along the first direction, then towards the second."""
    along = unit(along)
    side = unit(side - np.dot(side, along) * along)
    return np.stack([along, side, np.cross(along, side)], 1)


def nearest_turn(matrix):
    """The pure turn closest to a matrix, such as a blend of two turns."""
    u, _, v = np.linalg.svd(matrix)
    return u @ v


def ease(t, start, end):
    """0 to 1 between two times, with neither speed nor pull at either end."""
    u = np.clip((t - start) / (end - start), 0, 1)
    return u * u * u * (10 + u * (6 * u - 15))


def ramp(t, start, end):
    """A simpler 0 to 1 between two times."""
    u = np.clip((t - start) / (end - start), 0, 1)
    return u * u * (3 - 2 * u)


def keys(t, *marks):
    """Eased from one (time, value) mark to the next."""
    value = np.full_like(np.asarray(t, float), marks[0][1])
    for (start, before), (end, after) in pairwise(marks):
        value = value + (after - before) * ease(t, start, end)
    return value


def mix(a, b, share):
    """From a to b by a share of the way."""
    a = np.asarray(a, float)
    return a + (np.asarray(b, float) - a) * share
