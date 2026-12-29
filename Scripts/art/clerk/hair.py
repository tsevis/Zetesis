"""Her hair tied at the back: a bun, and two locks that came loose and swing after her head."""

import numpy as np
import timing as at
from geometry import Z

BUN_LINE = np.array(
    [
        [0, 0.034, 1.715],
        [0, 0.054, 1.728],
        [0, 0.080, 1.742],
        [0, 0.103, 1.753],
        [0, 0.115, 1.758],
    ]
)
BUN_RADII = (0.030, 0.044, 0.049, 0.039, 0.014)
LOCK_ROOTS = np.array([[0.066, -0.075, 1.675], [-0.066, -0.075, 1.675]])
LOCK_OUT = np.array([[0.35, -0.3, -0.9], [-0.35, -0.3, -0.9]])
LOCK_RADII = (0.004, 0.006, 0.007, 0.006, 0.004, 0.002)
LOCK_LINK = 0.022  # the length of one link of a lock
STIFFNESS = 0.02
DAMPING = 0.955
SUBSTEPS = 4
PASSES = 8  # how often the links are pulled to length in a substep
SETTLING = 40  # frames before she comes in


def _keep_shape(x, root, out):
    """Pulls the chains to their root, their links to length and their run to straight."""
    links = len(x)
    for _ in range(PASSES):
        x[0] = root
        x[1] = root + out * LOCK_LINK
        for j in range(1, links - 1):
            d = x[j + 1] - x[j]
            length = np.linalg.norm(d, axis=1, keepdims=True)
            excess = d * (1 - LOCK_LINK / length)
            x[j + 1] -= excess * (1 if j == 1 else 0.5)
            x[j] += excess * (0 if j == 1 else 0.5)
        for j in range(2, links):
            x[j] += (2 * x[j - 1] - x[j - 2] - x[j]) * STIFFNESS


def _swing(poses, roots, out):
    """By frame: chains of links hung from points of her head, settled before she comes in."""
    heads = [pose.of("head") for pose in poses]
    speed = poses[1].point("head", roots[0]) - poses[0].point("head", roots[0])
    places = [(head[:3, :3] @ roots.T).T + head[:3, 3] for head in heads]
    ways = [(head[:3, :3] @ out.T).T for head in heads]
    links = len(LOCK_RADII)
    x = np.stack(
        [places[0] - SETTLING * speed - Z * LOCK_LINK * j for j in range(links)]
    )
    previous = x - speed / SUBSTEPS
    fall = Z * 9.8 / (at.FPS * SUBSTEPS) ** 2
    frames = []
    for i in range(-SETTLING, len(poses)):
        now = places[max(i, 0)] + speed * min(i, 0)
        if i <= 0:
            before = places[max(i - 1, 0)] + speed * min(i - 1, 0)
        else:
            before = places[i - 1]
        for substep in range(SUBSTEPS):
            root = before + (now - before) * (substep + 1) / SUBSTEPS
            velocity = (x - previous) * DAMPING
            previous = x.copy()
            x = x + velocity - fall
            _keep_shape(x, root, ways[max(i, 0)])
        if i >= 0:
            frames.append(x.copy())
    return frames


def hair_lines(poses):
    """By frame: the bun and the locks, each as a line and its radii."""
    locks = _swing(poses, LOCK_ROOTS, LOCK_OUT)
    out = []
    for i, pose in enumerate(poses):
        head = pose.of("head")
        bun = (head[:3, :3] @ BUN_LINE.T).T + head[:3, 3]
        out.append([(bun, BUN_RADII)] + [(locks[i][:, j], LOCK_RADII) for j in (0, 1)])
    return out
