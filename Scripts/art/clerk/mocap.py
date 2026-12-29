"""The three CMU recordings, put on her skeleton.

113_26: a woman who walks with something in her arms, stops, turns and goes. 113_27: the same woman waves.
69_74: a person who leans over and sets a thing down.
"""

from dataclasses import dataclass

import numpy as np
from geometry import Z, rot, unit
from scipy.ndimage import gaussian_filter1d

# their y is up and they face +z
TO_HERS = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)
SIDES = (("l", "Left"), ("r", "Right"))
TRUNK = {
    "pelvis": "Hips",
    "spine_01": "LowerBack",
    "spine_02": "Spine",
    "spine_03": "Spine1",
    "neck_01": "Neck1",
    "head": "Head",
}
LEGS = {
    f"{bone}_{side}": their_side + theirs
    for side, their_side in SIDES
    for bone, theirs in (("thigh", "UpLeg"), ("calf", "Leg"), ("foot", "Foot"))
}
SOURCE = {**TRUNK, **LEGS}
UPPER_BODY = ("spine_01", "spine_02", "spine_03", "neck_01", "head")
STANDING_SPEED = 0.30  # metres a second under which a foot bears weight
BEND_FROM, BEND_TO = 5.2, 7.95  # the seconds of 69_74 that hold the leaning over


@dataclass(frozen=True)
class Walk:
    """The walking recording in her measures."""

    step: float  # seconds from sample to sample
    scale: float  # her leg against the recorded one
    hip_middle: np.ndarray  # between her hip joints at rest
    hips: np.ndarray
    feet: dict
    wrists: dict
    turns: dict
    down: dict  # by side: whether the foot bears weight
    yaw: np.ndarray  # which way she faces, 0 towards -y

    def at(self, track, seconds):
        """A track sampled at the recording's pace, between its samples."""
        x = np.clip(seconds / self.step, 0, len(track) - 1.001)
        i = int(x)
        part = x - i
        return track[i] * (1 - part) + track[i + 1] * part

    def smooth(self, track, seconds=0.02):
        return gaussian_filter1d(track, seconds / self.step, axis=0, mode="nearest")


@dataclass(frozen=True)
class Greeting:
    """How her trunk and head go with the wave, and the way of her hand from the shoulder."""

    turns: dict
    hand: np.ndarray


def _turn_between(a, b):
    a, b = unit(a), unit(b)
    cross = np.cross(a, b)
    length = np.linalg.norm(cross)
    if length < 1e-6:
        return np.eye(3)
    return rot(cross, np.arctan2(length, np.dot(a, b)))


def _leg_fit(body, rest, recording):
    """The turns that take the recorded legs' rest directions to hers."""
    fit = {bone: np.eye(3) for bone in SOURCE}
    pairs = (("thigh_", "calf_", "UpLeg", "Leg"), ("calf_", "foot_", "Leg", "Foot"))
    for side, their_side in SIDES:
        for bone, end, theirs, their_end in pairs:
            hers = body.head[end + side] - body.head[bone + side]
            recorded = (
                rest[recording.joint(their_side + their_end)]
                - rest[recording.joint(their_side + theirs)]
            )
            fit[bone + side] = _turn_between(hers, recorded)
    return fit


def _leg_length(hip, knee, ankle):
    return np.linalg.norm(hip - knee) + np.linalg.norm(knee - ankle)


def _speed(track, step):
    return np.linalg.norm(np.gradient(track[:, :2], step, axis=0), axis=1)


def _yaw_of(turn):
    facing = turn @ np.array([0, -1, 0])
    return np.arctan2(facing[0], -facing[1])


def retarget_walk(body, recording):
    rest = (TO_HERS @ recording.positions[0].T).T
    places = np.einsum("ij,nbj->nbi", TO_HERS, recording.positions)
    turns = np.einsum("ij,nbjk,lk->nbil", TO_HERS, recording.turns, TO_HERS)
    fit = _leg_fit(body, rest, recording)
    step = recording.step
    head = body.head
    hers = _leg_length(head["thigh_l"], head["calf_l"], head["foot_l"])
    theirs = [rest[recording.joint("Left" + k)] for k in ("UpLeg", "Leg", "Foot")]
    scale = hers / _leg_length(*theirs)

    def smooth(track, seconds=0.02):
        return gaussian_filter1d(track, seconds / step, axis=0, mode="nearest")

    def scaled(name):
        return smooth(places[1:, recording.joint(name)]) * scale

    bone_turns = {
        bone: smooth(
            np.einsum("nij,jk->nik", turns[1:, recording.joint(name)], fit[bone])
        )
        for bone, name in SOURCE.items()
    }
    left = places[..., recording.joint("LeftUpLeg"), :]
    right = places[..., recording.joint("RightUpLeg"), :]
    feet = {side: scaled(their + "Foot") for side, their in SIDES}
    toes = {side: scaled(their + "ToeBase") for side, their in SIDES}
    down = {}
    for side in "lr":
        foot = _speed(smooth(feet[side], 0.03), step)
        toe = _speed(smooth(toes[side], 0.03), step)
        down[side] = np.minimum(foot, toe) < STANDING_SPEED
    return Walk(
        step=step,
        scale=scale,
        hip_middle=(head["thigh_l"] + head["thigh_r"]) / 2,
        hips=smooth(((left + right) / 2)[1:]) * scale,
        feet=feet,
        wrists={side: scaled(their + "Hand") for side, their in SIDES},
        turns=bone_turns,
        down=down,
        yaw=np.unwrap([_yaw_of(turn) for turn in bone_turns["pelvis"]]),
    )


def read_greeting(walk, recording):
    places = np.einsum("ij,nbj->nbi", TO_HERS, recording.positions[1:])
    turns = np.einsum("ij,nbjk,lk->nbil", TO_HERS, recording.turns[1:], TO_HERS)
    shoulders = (
        places[60, recording.joint("LeftArm")] - places[60, recording.joint("RightArm")]
    )
    facing = rot(Z, -np.arctan2(shoulders[1], shoulders[0]))
    upper = {}
    for bone in UPPER_BODY:
        joint = recording.joint(SOURCE[bone])
        from_start = turns[30, joint].T
        moved = [facing @ turn @ from_start @ facing.T for turn in turns[:, joint]]
        upper[bone] = walk.smooth(np.array(moved), 0.05)
    reach = (
        places[:, recording.joint("RightHand")] - places[:, recording.joint("RightArm")]
    )
    hand = walk.smooth(np.einsum("ij,nj->ni", facing, reach), 0.03) * walk.scale
    return Greeting(upper, hand)


def read_bend(recording):
    """How far a person who sets something down is bent, 0 to 1 and back, by the seconds from the lowest point."""
    places = recording.positions
    spine = places[:, recording.joint("Neck")] - places[:, 0]
    lean = np.degrees(np.arctan2(np.hypot(spine[:, 0], spine[:, 2]), spine[:, 1]))
    lean = gaussian_filter1d(lean, 10)
    times = np.arange(len(lean)) * recording.step
    kept = (times > BEND_FROM) & (times < BEND_TO)
    upright = np.interp(times[kept], [BEND_FROM, BEND_TO], lean[kept][[0, -1]])
    bend = np.maximum(lean[kept] - upright, 0)
    bend /= bend.max()
    return times[kept] - times[kept][bend.argmax()], bend
