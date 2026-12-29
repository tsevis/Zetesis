"""Clothes over the body: a loose blouse with rolled sleeves and a skirt."""

from dataclasses import dataclass

import numpy as np
import timing as at
from body import FINGERS
from geometry import unit
from rig import skin
from scipy.ndimage import gaussian_filter1d
from shapes import tube

CUFF = 0.045  # how far below the elbow the sleeve is rolled
BELT = 1.055
BLOUSE_TOP = 1.45
HEM = 0.40
LEVELS = np.linspace(0, 1, 14)  # of the skirt, from the belt to the hem
RINGS = 48  # points around the blouse
SLICE = 0.01  # height between the slices of the blouse


@dataclass(frozen=True)
class Cuff:
    """The rolled edge of one sleeve, at rest."""

    bone: str
    middle: np.ndarray
    along: np.ndarray
    radius: float

    def tube(self, pose):
        move = pose.of(self.bone)
        offsets = (-0.028, -0.022, None, 0.022, 0.026)
        line = []
        for offset in offsets:
            rest = self.middle if offset is None else self.middle + self.along * offset
            line.append(move[:3, :3] @ rest + move[:3, 3])
        radius = self.radius
        widths = [radius * s for s in (0.9, 1.05, 1.06, 1.0, 0.9)]
        return tube(line, widths)


@dataclass(frozen=True)
class Outfit:
    """The body as she is seen: the clothed skin at rest, its faces and what of them is bare."""

    co: np.ndarray
    weights: np.ndarray
    faces: np.ndarray
    bare: np.ndarray  # by face: an arm or a hand
    cuffs: tuple


def _past_elbow(body, side):
    """How far each point is past the elbow, along the forearm at rest."""
    elbow = body.head["lowerarm_" + side]
    return (body.co - elbow) @ unit(body.head["hand_" + side] - elbow)


def _arm_weight(body, side):
    fingers = [
        f"{finger}_0{joint}_{side}"
        for finger in (*FINGERS, "thumb")
        for joint in (1, 2, 3)
    ]
    return body.weight("lowerarm_" + side, "upperarm_" + side, "hand_" + side, *fingers)


def _bare_points(body):
    """The forearms below the cuffs, and the hands."""
    return (
        sum(
            (_arm_weight(body, side) > 0.5) & (_past_elbow(body, side) > CUFF)
            for side in "lr"
        )
        > 0
    )


def _hand_points(body):
    names = ("hand", *FINGERS, "thumb")
    return body.weight(*[b for b in body.bones if b.startswith(names)]) > 0.5


class _Mesh:
    """The faces of the skin with what smoothing needs of them."""

    def __init__(self, faces, count):
        self.faces = faces
        sides = [faces[:, [a, b]] for a, b in ((0, 1), (1, 2), (2, 3), (3, 0))]
        edges = np.unique(np.sort(np.concatenate(sides), 1), axis=0)
        self.edges = edges[edges[:, 0] != edges[:, 1]]
        degree = np.zeros(count)
        np.add.at(degree, self.edges.ravel(), 1)
        self.degree = np.maximum(degree, 1)

    def neighbours(self, values):
        """The mean of each point's neighbours."""
        total = np.zeros_like(values)
        a, b = self.edges[:, 0], self.edges[:, 1]
        np.add.at(total, a, values[b])
        np.add.at(total, b, values[a])
        return total / self.degree.reshape(-1, *[1] * (values.ndim - 1))

    def normals(self, co):
        faces = self.faces
        first = co[faces[:, 1]] - co[faces[:, 0]]
        second = co[faces[:, 2]] - co[faces[:, 0]]
        by_face = np.cross(first, second)
        by_point = np.zeros_like(co)
        for corner in range(4):
            np.add.at(by_point, faces[:, corner], by_face)
        length = np.linalg.norm(by_point, axis=1, keepdims=True)
        return by_point / np.maximum(length, 1e-9)


def _axis_depth(z):
    """Where the trunk's upright axis stands, front to back, at a height."""
    return np.interp(z, [0.98, 1.1, 1.3, 1.5], [-0.02, -0.02, -0.03, -0.02])


def _radii(co, points, angle, radius, heights, around):
    """The trunk's radius in every direction at every height."""
    table = np.zeros((len(heights), RINGS))
    for i, z in enumerate(heights):
        near = points[np.abs(co[points, 2] - z) < 0.016]
        order = np.argsort(angle[near])
        if len(near):
            table[i] = np.interp(
                around, angle[near][order], radius[near][order], period=2 * np.pi
            )
        else:
            table[i] = np.nan
    return table


def _hung(table, heights):
    """The radii of cloth that falls from the widest and is gathered at the belt."""
    hang = table.copy()
    for i in range(len(heights) - 2, -1, -1):
        hang[i] = np.maximum(table[i], hang[i + 1] - 0.0024)
    hang = gaussian_filter1d(hang, 2.8, axis=1, mode="wrap")
    hang = gaussian_filter1d(hang, 3.0, axis=0, mode="nearest")
    above = np.clip((heights - BELT + 0.012) / 0.05, 0, 1)[:, None]
    above = above * above * (3 - 2 * above)
    hang = (table + 0.001) * (1 - above) + (hang + 0.012) * above
    gather = 1 - 0.10 * np.exp(-(((heights - 1.075) / 0.055) ** 2))
    return hang * gather[:, None]


def _sample(table, height, turn):
    """The table read between its slices and its directions."""
    row = np.clip(height, 0, len(table) - 1.001)
    i = row.astype(int)
    f = row - i
    j = turn.astype(int) % RINGS
    after = (j + 1) % RINGS
    h = turn - turn.astype(int)
    low = table[i, j] * (1 - h) + table[i, after] * h
    high = table[i + 1, j] * (1 - h) + table[i + 1, after] * h
    return low * (1 - f) + high * f


def _drape(co, mask):
    """A blouse hangs straight from where the body is widest, and is gathered at the belt."""
    heights = np.arange(0.98, 1.50, SLICE)
    around = np.linspace(-np.pi, np.pi, RINGS + 1)[:-1]
    depth = co[:, 1] - _axis_depth(co[:, 2])
    angle = np.arctan2(co[:, 0], -depth)
    radius = np.hypot(co[:, 0], depth)
    points = np.where(mask)[0]
    hang = _hung(_radii(co, points, angle, radius, heights, around), heights)
    z = co[points, 2]
    height = (z - heights[0]) / SLICE
    turn = (angle[points] + np.pi) / (2 * np.pi) * RINGS
    grow = _sample(hang, height, turn) / np.maximum(radius[points], 1e-3)
    fade = np.clip((BLOUSE_TOP - z) / 0.06, 0, 1) * np.clip((z - 0.99) / 0.03, 0, 1)
    grow = 1 + (grow - 1) * fade
    out = co.copy()
    out[points, 0] = co[points, 0] * grow
    axis = _axis_depth(z)
    out[points, 1] = axis + (co[points, 1] - axis) * grow
    return out


def _blouse(body, mesh, bare):
    """The skin smoothed and let out into a blouse with its collar."""
    w = body.weight
    x, y, z = body.co.T
    torso = w("spine_01", "spine_02", "spine_03", "pelvis")
    arms = w("upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r") * (~bare)
    shoulders = w("clavicle_l", "clavicle_r")
    legs = w("thigh_l", "thigh_r")
    neck = w("neck_01", "head")
    cloth = np.clip((torso + shoulders) * (z < 1.46) + arms + legs, 0, 1)
    cloth = cloth * (neck < 0.4)
    firm = np.where((legs > 0.5) | (arms > 0.6), 0.3, 1)[:, None]
    co = body.co.copy()
    for _ in range(34):
        co = co + (mesh.neighbours(co) - co) * (0.6 * cloth)[:, None] * firm
    swell = (
        0.006 * shoulders * (z < 1.46) + 0.010 * arms + 0.008 * torso * (z < 1.44)
    ) * cloth
    co = co + mesh.normals(co) * swell[:, None]
    co = _drape(co, body.skin & (torso > 0.45) & (neck < 0.3))
    # a small collar standing round the neck
    neckline = 1.462 - 0.25 * np.clip(-y - 0.01, -0.05, 0.08)
    collar = (
        np.exp(-(((z - neckline) / 0.013) ** 2))
        * (np.abs(x) < 0.09)
        * (w("lowerarm_l", "upperarm_l", "upperarm_r") < 0.2)
    )
    return co + mesh.normals(body.co) * (0.013 * collar)[:, None]


def _drawn_back_hair(body, mesh, co):
    """Hair close to the head, from the brow over the top of the ear to the nape."""
    w = body.weight
    x, y, z = body.co.T
    neck = w("neck_01", "head")
    on_head = w("head") + 0.6 * neck * (w("head") < 0.1)
    line = 1.715 - 1.05 * np.clip(y + 0.098, -0.03, 0.135)
    up = np.clip((z - line) / 0.075, 0, 1)
    up = up * up * (3 - 2 * up)
    thick = (
        0.017
        + 0.012 * np.clip((z - 1.71) / 0.05, 0, 1)
        + 0.010 * np.clip((y - 0.0) / 0.06, 0, 1)
        + 0.009 * np.clip((np.abs(x) - 0.03) / 0.04, 0, 1) * (z > 1.6)
    )
    return co + mesh.normals(body.co) * (on_head * up * thick)[:, None]


def _cuff(body, side):
    elbow = body.head["lowerarm_" + side]
    along = unit(body.head["hand_" + side] - elbow)
    at_edge = np.abs(_past_elbow(body, side) - CUFF + 0.012) < 0.012
    ring = np.where((_arm_weight(body, side) > 0.5) & at_edge)[0]
    middle = body.co[ring].mean(0)
    radius = np.linalg.norm(body.co[ring] - middle, axis=1).mean() + 0.013
    return Cuff("lowerarm_" + side, middle, along, radius)


def dress(body):
    faces = body.faces[body.skin[body.faces].all(1)]
    mesh = _Mesh(faces, len(body.co))
    bare = _bare_points(body)
    co = _drawn_back_hair(body, mesh, _blouse(body, mesh, bare))
    bare_faces = (bare[faces].mean(1) > 0.5) | (_hand_points(body)[faces].mean(1) > 0.5)
    return Outfit(
        co=co,
        weights=body.weights,
        faces=faces,
        bare=bare_faces,
        cuffs=tuple(_cuff(body, side) for side in "lr"),
    )


def _skirt_points(body):
    """The points of the legs and hips that the skirt has to go round."""
    legs = [
        np.where((body.weight("thigh_" + s, "calf_" + s, "pelvis") > 0.8) & body.skin)[
            0
        ][::3]
        for s in "lr"
    ]
    hips = body.weight("pelvis", "spine_01", "thigh_l", "thigh_r") > 0.7
    return np.concatenate(
        [np.unique(np.concatenate(legs)), np.where(hips & body.skin)[0]]
    )


def _skirt_around(points, levels):
    """How far left and right the cloth reaches at each height."""
    out = np.zeros((2, len(levels)))
    for j, height in enumerate(levels):
        near = points[np.abs(points[:, 2] - height) < 0.03]
        if len(near):
            room = 0.012 * min(1, j / 4)
            out[:, j] = (near[:, 0].min() - room, near[:, 0].max() + room)
        else:
            out[:, j] = out[:, j - 1]
    for j in range(1, len(levels)):
        flare = 0.012 * min(1, (j - 1) / 3)
        out[0, j] = min(out[0, j], out[0, j - 1] - flare + 0.004)
        out[1, j] = max(out[1, j], out[1, j - 1] + flare - 0.004)
    return out


def _lagging(relative):
    """The cloth comes after the legs, with a heavier delay towards the hem."""
    lag = relative.copy()
    for j in range(len(LEVELS)):
        delay = 0.012 + 0.075 * LEVELS[j]
        share = 1 - np.exp(-1 / (at.FPS * delay))
        y = relative[0, :, j].copy()
        for i in range(len(relative)):
            y = y + (relative[i, :, j] - y) * share
            lag[i, :, j] = y
    return lag


def skirt_edges(body, poses, motion):
    """By frame: the skirt's left and right edge at each level, and the levels' heights."""
    chosen = _skirt_points(body)
    co, weights = body.co[chosen], body.weights[chosen]
    edges = np.zeros((len(poses), 2, len(LEVELS)))
    heights = np.zeros((len(poses), len(LEVELS)))
    for i, pose in enumerate(poses):
        points = skin(pose.matrices(), co, weights)
        top = pose.point("pelvis", np.array([0, 0, BELT]))[2]
        heights[i] = top + (HEM + motion.rise[i] - top) * LEVELS
        edges[i] = _skirt_around(points, heights[i])
    middle = edges.mean(1, keepdims=True)
    waist = 1 - 0.24 * np.clip(1 - LEVELS * 14 / 4, 0, 1)
    edges = middle + (edges - middle) * waist
    edges = gaussian_filter1d(edges, 0.8, axis=2, mode="nearest")
    carried = motion.root[:, 0]
    relative = edges - carried[:, None, None]
    lag = _lagging(relative)
    left = np.minimum(lag[:, 0], relative[:, 0] + 0.02)
    right = np.maximum(lag[:, 1], relative[:, 1] - 0.02)
    return np.stack([left, right], 1) + carried[:, None, None], heights
