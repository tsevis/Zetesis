"""Her body at rest, as export_body.py wrote it. Metres; she faces -y, her left is +x, z is up."""

import zipfile
from dataclasses import dataclass

import numpy as np
from geometry import unit

SIDE = {"l": 1, "r": -1}
FINGERS = ("index", "middle", "ring", "pinky")


@dataclass(frozen=True)
class Body:
    co: np.ndarray  # the points of the skin
    weights: np.ndarray  # how much each bone holds each point
    faces: np.ndarray  # quads over all of the mesh
    skin: np.ndarray  # which points belong to the body itself, not to helpers
    bones: tuple
    index: dict
    parents: np.ndarray
    head: dict  # where each bone starts
    tail: dict  # where each bone ends

    def parent_of(self, bone):
        """The parent's name, or None for the root."""
        parent = self.parents[self.index[bone]]
        return self.bones[parent] if parent >= 0 else None

    def weight(self, *bones):
        """How much these bones together hold each point."""
        return sum(self.weights[:, self.index[bone]] for bone in bones)

    def palm(self, side):
        """Along the fingers and out of the palm, at rest."""
        hand = self.head["hand_" + side]
        knuckle = self.head["middle_01_" + side]
        along = unit(knuckle - hand)
        across = self.head["index_01_" + side] - self.head["pinky_01_" + side]
        out = unit(np.cross(along, across)) * (-SIDE[side])
        tip = self.tail["middle_03_" + side] - knuckle
        if np.dot(out, tip - np.dot(tip, along) * along) < 0:
            out = -out
        return along, out


def load_body(path):
    """The body from its file; leaves with one message if the file is not such a body."""
    try:
        return _read_body(path)
    except (
        OSError,
        EOFError,
        LookupError,
        TypeError,
        ValueError,
        AttributeError,
        zipfile.BadZipFile,
    ) as error:
        raise SystemExit(f"Not a body file: {path} ({error})") from error


def _read_body(path):
    with np.load(path, allow_pickle=False) as stored:
        bones = tuple(str(bone) for bone in stored["bones"])
        index = {bone: i for i, bone in enumerate(bones)}
        rest, tail = stored["rest"], stored["tail"]
        return Body(
            co=stored["co"],
            weights=stored["W"],
            faces=stored["F"],
            skin=stored["body"],
            bones=bones,
            index=index,
            parents=stored["parent"],
            head={bone: rest[i][:3, 3].copy() for bone, i in index.items()},
            tail={bone: tail[i].copy() for bone, i in index.items()},
        )
