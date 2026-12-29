"""A pose of the body: turns of its bones, two-bone reaching, hands and linear skinning."""

import numpy as np
from body import FINGERS, SIDE
from geometry import frame, rot, unit

FULL_REACH = 0.9985  # a limb stops just short of straight


def skin(matrices, co, weights):
    """The points where the posed bones take them."""
    blend = np.einsum("vb,bij->vij", weights, matrices)
    return np.einsum("vij,vj->vi", blend[:, :3, :3], co) + blend[:, :3, 3]


class Pose:
    """Each bone's motion from rest as a 4x4 matrix; a bone without its own follows its parent."""

    def __init__(self, body):
        self.body = body
        self.moves = {"Root": np.eye(4)}

    def of(self, bone):
        while bone not in self.moves:
            bone = self.body.parent_of(bone)
        return self.moves[bone]

    def _of_parent(self, bone):
        parent = self.body.parent_of(bone)
        return np.eye(4) if parent is None else self.of(parent)

    def put(self, bone, turn, at=None):
        """Turns a bone (in the world, from rest) with its head at `at`, or where its parent takes it."""
        above = self._of_parent(bone)
        head = self.body.head[bone]
        at = above[:3, :3] @ head + above[:3, 3] if at is None else at
        move = np.eye(4)
        move[:3, :3] = turn
        move[:3, 3] = at - turn @ head
        self.moves[bone] = move

    def bend(self, bone, turn):
        """Turns a bone against its parent."""
        above = self.of(self.body.parent_of(bone))
        self.put(bone, above[:3, :3] @ turn)

    def point(self, bone, rest_point):
        move = self.of(bone)
        return move[:3, :3] @ rest_point + move[:3, 3]

    def matrices(self):
        return np.array([self.of(bone) for bone in self.body.bones])

    def reach(self, upper, lower, end_rest, target, pole, rest_hinge):
        """Brings the rest point at the lower bone's end to the target, the joint bending towards the pole.

        Returns where that point got to, which is short of a target out of reach."""
        start_rest, joint_rest = self.body.head[upper], self.body.head[lower]
        start = self.point(self.body.parent_of(upper), start_rest)
        first = np.linalg.norm(joint_rest - start_rest)
        second = np.linalg.norm(end_rest - joint_rest)
        way = target - start
        far = np.linalg.norm(way)
        held = min(far, (first + second) * FULL_REACH)
        along = way / far
        cos = (first * first + held * held - second * second) / (2 * first * held)
        out = unit(pole - np.dot(pole, along) * along)
        sin = np.sqrt(max(0, 1 - cos * cos))
        joint = start + along * first * cos + out * first * sin
        end = start + along * held
        hinge = np.cross(joint - start, end - joint)
        if np.linalg.norm(hinge) < 1e-6:
            hinge = np.cross(along, out) * -1
        rest_first = frame(joint_rest - start_rest, rest_hinge)
        rest_second = frame(end_rest - joint_rest, rest_hinge)
        self.put(upper, frame(joint - start, hinge) @ rest_first.T)
        self.put(lower, frame(end - joint, hinge) @ rest_second.T, joint)
        return end

    def place_hand(self, side, wrist, fingers, palm, pole, twist=0.55):
        """Takes a wrist to a place, its fingers and palm facing given ways.

        `twist` is the forearm's part of the hand's twist."""
        head = self.body.head
        elbow, shoulder = head["lowerarm_" + side], head["upperarm_" + side]
        hand = head["hand_" + side]
        lower = "lowerarm_" + side
        hinge = np.cross(elbow - shoulder, hand - elbow)
        end = self.reach("upperarm_" + side, lower, hand, wrist, pole, hinge)
        along, out = self.body.palm(side)
        turn = frame(fingers, palm) @ frame(along, out).T
        move = self.moves[lower]
        axis = unit(move[:3, :3] @ (hand - elbow))
        rest = turn @ move[:3, :3].T
        skew = np.array(
            [
                rest[2, 1] - rest[1, 2],
                rest[0, 2] - rest[2, 0],
                rest[1, 0] - rest[0, 1],
            ]
        )
        angle = 2 * np.arctan2(np.dot(skew, axis), 1 + np.trace(rest))
        twisted = rot(axis, angle * twist) @ move[:3, :3]
        self.put(lower, twisted, move[:3, :3] @ elbow + move[:3, 3])
        self.put("hand_" + side, turn, end)

    def curl(self, side, bend, thumb=(0, 0), spread=0):
        """Bends the fingers at their three joints (radians); thumb: (across, bend)."""
        along, out = self.body.palm(side)
        axis = np.cross(along, out)
        for k, finger in enumerate(FINGERS):
            for joint in range(3):
                turn = rot(axis, bend[joint] * (1 + 0.12 * (k - 1)))
                if joint == 0:
                    turn = rot(out, spread * (1.5 - k) * SIDE[side]) @ turn
                self.bend(f"{finger}_0{joint + 1}_{side}", turn)
        self.bend("thumb_01_" + side, rot(along, -thumb[0] * SIDE[side]))
        for joint in (2, 3):
            self.bend(f"thumb_0{joint}_{side}", rot(axis, thumb[1]))
