"""What she does, as a pose for every frame.

She walks in with a pile, sets it on the block, turns to the street and greets, and on her way out pulls the
cord that raises the blind.
"""

import numpy as np
import timing as at
from arms import carrying_hand, pulling_cord, waving
from body import SIDE
from geometry import D2R, X, Y, Z, about_z, ease, keys, nearest_turn, rot, unit
from pile import pile_at
from rig import Pose

# how the recorded skeleton stands, against hers, in degrees
BIAS = {
    "pelvis": -11,
    "spine_01": -6,
    "spine_02": -1,
    "spine_03": 1,
    "neck_01": 3,
    "head": 15,
}
# a little to the side that greets, in degrees
TILT = {"spine_01": 0, "spine_02": 1, "spine_03": 2.5, "neck_01": -1, "head": -5}
PELVIS_LEAN = 0.38
# each bone's share of the lean, of the chest's twist and of the head's turn
SHARES = {
    "spine_01": (0.53, 0.3, 0),
    "spine_02": (0.77, 0.65, 0),
    "spine_03": (1, 1, 0),
    "neck_01": (0.72, 0.7, 0.45),
    "head": (0.42, 0.4, 1),
}


def _head_angles(motion, i):
    """The chest's twist, the head's turn and nod, and the trunk's lean."""
    t = motion.work[i]
    now = motion.clock[i]
    heading = motion.heading[i]
    lean = motion.lean[i] + 7 * D2R * ease(t, at.STAND_UP_FROM, at.STAND_UP_TO)
    twist = keys(t, *at.TWIST_KEYS) * D2R
    later = np.interp(t + at.EYES_LEAD, motion.work, motion.heading)
    here = np.interp(t, motion.work, motion.heading)
    ahead = np.clip(later - here, -50 * D2R, 50 * D2R)  # eyes, then shoulders
    glance = ease(t, at.GLANCE_FROM, at.GLANCE_TO) - ease(
        t, at.GLANCE_BACK_FROM, at.GLANCE_BACK_TO
    )
    look = (
        keys(t, *at.LOOK_KEYS) * D2R
        + ahead * ease(t, at.EYES_LEAD_FROM, at.EYES_LEAD_TO) * 0.8
        + 20 * D2R * glance
    )
    nod = keys(t, *at.NOD_KEYS) * D2R
    face = motion.face[i]
    look = look * (1 - face) + face * (-heading * 0.92)
    hello = np.exp(-(((now - at.NOD_AT) / at.NOD_WIDTH) ** 2))
    nod = nod * (1 - face) + face * D2R * (-14 + 8 * hello)
    up = ease(now, at.LOOK_UP_FROM, at.LOOK_UP_TO) - ease(
        now, at.LOOK_DOWN_FROM, at.LOOK_DOWN_TO
    )
    nod -= 11 * D2R * up
    dip = ease(now, at.DIP_FROM, at.DIP_TO) - ease(
        now, at.DIP_BACK_FROM, at.DIP_BACK_TO
    )
    lean += D2R * (5 * dip - 4 * up)
    return twist, look, nod, lean


def _trunk_turns(motion, i):
    """The recorded trunk, set upright for her, with the greeting laid over it."""
    facing = about_z(motion.heading[i])
    recorded = motion.route.turns[i]
    turns = {bone: recorded[bone] @ rot(X, BIAS[bone] * D2R) for bone in BIAS}
    wave = motion.wave[i]
    for bone, track in motion.greeting.turns.items():
        greeted = motion.walk.at(track, motion.wave_time[i])
        blend = nearest_turn(np.eye(3) * (1 - wave) + greeted * wave)
        turns[bone] = facing @ blend @ facing.T @ turns[bone]
    return turns


def _pose_trunk(motion, pose, i):
    facing = about_z(motion.heading[i])
    across = facing @ X
    twist, look, nod, lean = _head_angles(motion, i)
    turns = _trunk_turns(motion, i)
    pelvis = rot(across, lean * PELVIS_LEAN) @ turns["pelvis"]
    hips = np.array([*motion.root[i], motion.height[i]])
    offset = motion.walk.hip_middle - pose.body.head["pelvis"]
    pose.put("pelvis", pelvis, hips - pelvis @ offset)
    face = motion.face[i]
    for bone, (leaning, twisting, looking) in SHARES.items():
        pose.put(
            bone,
            rot(Z, twist * twisting + look * looking)
            @ rot(across, lean * leaning + nod * looking)
            @ rot(facing @ Y, D2R * TILT[bone] * face)
            @ turns[bone],
        )


def _pose_shoulders(motion, pose, i):
    t = motion.work[i]
    reach = ease(t, at.REACH_FROM, at.REACH_TO) - ease(
        t, at.DRAW_BACK_FROM, at.DRAW_BACK_TO
    )
    holding = 1 - ease(t, *at.AWAY["l"])
    wave = motion.wave[i]
    for side in "lr":
        k = SIDE[side]
        swing = k * -motion.swing[i] * (1 - holding)
        if side == "l":
            drop = 9 * motion.take[i] * (motion.tassel[i] - 1.2) / 0.38
        else:
            drop = 5 * wave
        pose.bend(
            "clavicle_" + side,
            rot(Z, -k * (reach * 10 + 4 * holding + 7 * swing) * D2R)
            @ rot(Y, k * (3.5 - 2.5 * reach - drop) * D2R),
        )


def _pose_legs(motion, pose, i):
    facing = about_z(motion.heading[i])
    recorded = motion.route.turns[i]
    forward = np.array([0, -1, 0])
    for side in "lr":
        ankle = motion.ankles[side][i]
        knee = unit(
            recorded["thigh_" + side] @ forward
            + recorded["calf_" + side] @ forward
            + facing @ np.array([0, -0.6, 0])
        )
        foot = pose.body.head["foot_" + side]
        pose.reach("thigh_" + side, "calf_" + side, foot, ankle, knee, -X)
        pose.put("foot_" + side, recorded["foot_" + side], ankle)


def _pose_arms(motion, pose, i):
    pile = pile_at(motion, i)
    for side in "lr":
        hand = carrying_hand(motion, pose, i, side, pile)
        if side == "r" and motion.wave[i] > 0:
            hand = waving(motion, pose, i, hand)
        if side == "l" and motion.take[i] > 0:
            hand = pulling_cord(motion, i, hand)
        pose.place_hand(side, hand.wrist, hand.fingers, hand.palm, hand.pole)
        pose.curl(side, hand.bend, hand.thumb, hand.spread)


def pose_frame(body, motion, i):
    """Her pose at one frame."""
    pose = Pose(body)
    _pose_trunk(motion, pose, i)
    _pose_shoulders(motion, pose, i)
    _pose_legs(motion, pose, i)
    _pose_arms(motion, pose, i)
    return pose


def pose_all(body, motion):
    return [pose_frame(body, motion, i) for i in range(len(motion.clock))]
