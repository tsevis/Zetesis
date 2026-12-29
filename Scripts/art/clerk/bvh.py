"""Reads a CMU recording: joint positions and turns in metres, y up."""

from dataclasses import dataclass

import numpy as np

INCH = 0.0254
CMU_UNIT = 0.45  # the recordings' own unit of length, in inches it is 1 / CMU_UNIT


@dataclass(frozen=True)
class Recording:
    names: tuple
    positions: np.ndarray  # frame, joint, xyz
    turns: np.ndarray  # frame, joint, 3x3, in the world
    step: float  # seconds from frame to frame

    def joint(self, name):
        return self.names.index(name)


@dataclass
class _Joint:
    name: str
    parent: int
    offset: list
    channels: list


def _read_skeleton(lines):
    """The joints of the hierarchy and the line where the motion starts."""
    joints, open_joints, at = [], [], 0
    while not lines[at].startswith("MOTION"):
        words = lines[at].split()
        at += 1
        if not words:
            continue
        key = words[0]
        if key in ("ROOT", "JOINT", "End"):
            parent = open_joints[-1] if open_joints else -1
            name = joints[parent].name + "_end" if key == "End" else words[1]
            open_joints.append(len(joints))
            joints.append(_Joint(name, parent, None, []))
        elif key == "OFFSET":
            joints[open_joints[-1]].offset = [float(x) for x in words[1:]]
        elif key == "CHANNELS":
            joints[open_joints[-1]].channels = words[2:]
        elif key == "}":
            open_joints.pop()
    return joints, at


def _axis_turns(degrees, axis):
    """One turn about x, y or z for every frame."""
    angle = np.radians(degrees)
    sin, cos = np.sin(angle), np.cos(angle)
    turns = np.zeros((len(degrees), 3, 3))
    j, k = [(1, 2), (2, 0), (0, 1)][axis]
    turns[:, axis, axis] = 1
    turns[:, j, j] = cos
    turns[:, k, k] = cos
    turns[:, j, k] = -sin
    turns[:, k, j] = sin
    return turns


def _local_motion(joint, columns):
    """A joint's own turn and place in its parent, frame by frame."""
    count = len(columns)
    turn = np.tile(np.eye(3), (count, 1, 1))
    place = np.tile(np.array(joint.offset), (count, 1))
    for channel, values in zip(joint.channels, columns.T):
        axis = "XYZ".index(channel[0])
        if channel.endswith("position"):
            base = 0 if joint.parent < 0 else joint.offset[axis]
            place[:, axis] = values + base
        else:
            turn = turn @ _axis_turns(values, axis)
    return turn, place


def _read_motion(lines, at, joints):
    """The frame time and the table of channel values that follow the MOTION line."""
    count = int(lines[at + 1].split()[1])
    step = float(lines[at + 2].split()[2])
    rows = lines[at + 3 : at + 3 + count]
    motion = np.array([[float(x) for x in row.split()] for row in rows])
    width = sum(len(joint.channels) for joint in joints)
    if motion.shape != (count, width):
        raise ValueError(f"expected {count} frames of {width} values")
    return step, motion


def read_recording(path):
    """A recording from its file; leaves with one message if the file cannot be read."""
    try:
        return _parse(path)
    except (OSError, IndexError, TypeError, ValueError) as error:
        raise SystemExit(f"Not a readable recording: {path} ({error})") from error


def _parse(path):
    lines = path.read_text().split("\n")
    joints, at = _read_skeleton(lines)
    step, motion = _read_motion(lines, at, joints)
    count = len(motion)
    turns = np.zeros((count, len(joints), 3, 3))
    places = np.zeros((count, len(joints), 3))
    column = 0
    for index, joint in enumerate(joints):
        width = len(joint.channels)
        turn, place = _local_motion(joint, motion[:, column : column + width])
        column += width
        parent = joint.parent
        if parent < 0:
            turns[:, index] = turn
            places[:, index] = place
        else:
            turns[:, index] = turns[:, parent] @ turn
            moved = np.einsum("nij,nj->ni", turns[:, parent], place)
            places[:, index] = places[:, parent] + moved
    names = tuple(joint.name for joint in joints)
    return Recording(names, places * INCH / CMU_UNIT, turns, step)
