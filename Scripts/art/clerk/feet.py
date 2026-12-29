"""Feet that stay where they are put, and hips no higher than the legs allow."""

from itertools import pairwise

import numpy as np
import timing as at
from body import SIDE
from route import smooth

SHORTEST_FOOTFALL = 6  # frames after the first
NEARLY_STRAIGHT = 0.995


def _runs(flags):
    """The first and last frame of every long enough stretch that is true."""
    runs, i = [], 0
    while i < len(flags):
        if not flags[i]:
            i += 1
            continue
        j = i
        while j + 1 < len(flags) and flags[j + 1]:
            j += 1
        if j - i >= SHORTEST_FOOTFALL:
            runs.append((i, j))
        i = j + 1
    return runs


def _bearing(route, side):
    """Whether a foot bears weight, frame by frame."""
    moments = zip(route.work, route.arriving_down, route.leaving_down)
    return np.array(
        [
            first[side]
            if t < at.FIRST_PASSAGE_UNTIL
            else True
            if t < at.BOTH_DOWN_UNTIL
            else second[side]
            for t, first, second in moments
        ]
    )


def plant(route, side):
    """The recorded foot, held still for as long as it bears weight; the difference is worked off while it swings.

    Returns the ankle's way and which frames are held."""
    runs = _runs(_bearing(route, side))
    raw = route.feet[side]
    count = len(raw)
    offset = np.full((count, 2), np.nan)
    held = np.zeros(count)
    for a, b in runs:
        stretch = raw[a : b + 1, :2]
        if route.work[b] < at.STANDING_UNTIL:
            anchor = np.median(stretch[: max(6, (b - a) // 2)], axis=0)
        else:
            anchor = stretch.mean(0)
        offset[a : b + 1] = anchor - stretch
        held[a : b + 1] = 1
    known = np.where(held > 0)[0]
    frames = np.arange(count)
    filled = np.stack([np.interp(frames, known, offset[known, c]) for c in (0, 1)], 1)
    for (_, b), (c, _) in pairwise(runs):  # eased from one correction to the next
        u = np.linspace(0, 1, c - b + 1)
        eased = (u * u * (3 - 2 * u))[:, None]
        filled[b : c + 1] = offset[b] * (1 - eased) + offset[c] * eased
    ankle = raw.copy()
    ankle[:, :2] += filled
    return ankle, held > 0


def hip_height(body, hips, root, left, ankles, held):
    """The recorded height of the hips, lowered where a planted leg would be too short."""
    head = body.head
    leg = np.linalg.norm(head["calf_l"] - head["thigh_l"]) + np.linalg.norm(
        head["foot_l"] - head["calf_l"]
    )
    height = hips[:, 2].copy()
    for side in "lr":
        hip = root + left * SIDE[side] * 0.1
        away = np.linalg.norm(ankles[side][:, :2] - hip, axis=1)
        planted = held[side]
        square = np.maximum((leg * NEARLY_STRAIGHT) ** 2 - away * away, 0.3)
        reach = ankles[side][:, 2] + np.sqrt(square)
        height[planted] = np.minimum(height, reach)[planted]
    return smooth(height, 0.03)
