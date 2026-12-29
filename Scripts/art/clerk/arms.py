"""What her arms do: carry the pile, let it go, hang, wave and pull the cord."""

from dataclasses import dataclass, replace

import numpy as np
import stage
import timing as at
from body import SIDE
from geometry import D2R, X, about_z, ease, mix, rot, unit

SPREAD_HANGING = -0.32
ARC_HEIGHT = {"l": 0.055, "r": 0.07}
UNDER_ALONG = {"l": 0.100, "r": 0.070}  # one hand a little further under than the other


@dataclass(frozen=True)
class Hand:
    """Where a wrist goes and how the hand is held."""

    wrist: np.ndarray
    fingers: np.ndarray
    palm: np.ndarray
    pole: np.ndarray  # where the elbow points
    bend: np.ndarray  # of the finger joints
    thumb: np.ndarray
    spread: float


def _hanging(pose, side, turn, swing):
    """An empty arm: it swings from the shoulder, the elbow gives, the hand trails.

    Returns the wrist, the fingers and the palm."""
    k = SIDE[side]
    head = pose.body.head
    shoulder = pose.point("clavicle_" + side, head["upperarm_" + side])
    upper = np.linalg.norm(head["lowerarm_" + side] - head["upperarm_" + side])
    lower = np.linalg.norm(head["hand_" + side] - head["lowerarm_" + side])
    first = (1 + 29 * swing) * D2R
    second = first + (10 + 20 * max(0, swing + 0.12)) * D2R
    third = second + (5 - 22 * swing) * D2R

    def down(angle, out):
        return turn @ unit([k * out, -np.sin(angle), -np.cos(angle)])

    wrist = shoulder + down(first, 0.13) * upper + down(second, -0.02) * lower
    return wrist, down(third, -0.10), turn @ unit([-k, 0.42, -0.05])


def _on_the_pile(side, pile, grip, opened):
    """Carried from below, then held by the sides and let go: the wrist, fingers and palm."""
    k = SIDE[side]
    g, o = grip, opened
    turn = about_z(pile.turn) @ rot(X, pile.tip)
    under = (k * 0.108, UNDER_ALONG[side], -0.034)
    beside = (k * (0.150 + 0.030 * o), 0.098 + 0.045 * o, 0.078 + 0.012 * o)
    wrist = pile.at + turn @ mix(under, beside, g)
    fingers = turn @ mix(
        (-k * 0.16, -1, 0.06), (-k * (0.16 - 0.16 * o), -1, -0.24 - 0.1 * o), g
    )
    palm = turn @ mix((-k * 0.30, 0, 0.95), (-k, -0.12, 0.05), g)
    return wrist, fingers, palm


def _fingers_of(t, side, grip, opened, gone, swing):
    """The bend of the fingers, the thumb and their spread, between carrying and hanging."""
    start, end = at.AWAY[side]
    bend = mix(
        mix((0.14, 0.28, 0.22), (0.10, 0.22, 0.18), grip), (0.03, 0.06, 0.06), opened
    )
    relaxed = (0.46 + 0.10 * max(0, -swing), 0.62, 0.42)
    bend = mix(bend, relaxed, ease(t, start + 0.06, end + 0.12))
    thumb = mix(mix((0.5, 0.05), (0.35, 0.15), grip), (-0.55, 0.42), gone)
    return bend, thumb, -0.05 + SPREAD_HANGING * gone


def carrying_hand(motion, pose, i, side, pile):
    """A hand on the pile, on its way from it, or hanging."""
    k = SIDE[side]
    t = motion.work[i]
    facing = about_z(motion.heading[i])
    start, end = at.AWAY[side]
    delay = at.RIGHT_LATER * (side == "r")
    grip = ease(t, at.GRIP_FROM, at.GRIP_TO)
    opened = ease(t, at.OPEN_FROM + delay, at.OPEN_TO + delay)
    gone = ease(t, start, end)
    held_wrist, held_fingers, held_palm = _on_the_pile(side, pile, grip, opened)
    swing = -k * motion.swing[i] * (1 - motion.face[i])
    wrist, fingers, palm = _hanging(pose, side, facing, swing)
    # the elbow draws the hand back before it falls
    drawn = np.sin(np.pi * np.clip(gone * 1.15, 0, 1)) ** 1.3
    arc = facing @ np.array([k * 0.015, 0.05, ARC_HEIGHT[side]]) * drawn
    turned = ease(t, start + 0.05, end + 0.08)
    bend, thumb, spread = _fingers_of(t, side, grip, opened, gone, swing)
    return Hand(
        wrist=mix(held_wrist, wrist, gone) + arc,
        fingers=unit(mix(unit(held_fingers), fingers, turned)),
        palm=unit(mix(unit(held_palm), palm, gone)),
        pole=facing @ mix((k * 0.34, 0.85, -0.62), (k * 0.10, 1, -0.1), gone),
        bend=bend,
        thumb=thumb,
        spread=spread,
    )


def _rocking(seconds):
    """The forearm's rocking while she waves, -1 to 1."""
    on = ease(seconds, at.ROCK_FROM, at.ROCK_TO) - ease(
        seconds, at.ROCK_END_FROM, at.ROCK_END_TO
    )
    return np.sin(2 * np.pi * at.ROCK_HZ * (seconds - at.ROCK_ZERO)) * on


def waving(motion, pose, i, hand):
    """The right hand up as the recording did it, a little higher; the hand comes after the forearm."""
    share = motion.wave[i]
    now = motion.clock[i]
    shoulder = pose.point("clavicle_r", pose.body.head["upperarm_r"])
    facing = about_z(motion.heading[i] * 0.45)
    recorded = motion.walk.at(motion.greeting.hand, motion.wave_time[i])
    higher = np.array([0.035, -0.03, 0.105]) * ease(
        now, at.HAND_OUT_FROM, at.HAND_OUT_TO
    )
    rock = np.array([0.062 * _rocking(now), 0, -0.012 * abs(_rocking(now))])
    top = shoulder + facing @ (recorded + higher + rock)
    late = _rocking(now - at.HAND_LAG)
    up = facing @ unit([-0.10 + 0.30 * late, -0.12, 1])
    out = facing @ np.array([0.12, -1, -0.05])
    return replace(
        hand,
        wrist=mix(hand.wrist, top, share),
        fingers=unit(mix(hand.fingers, up, ease(share, 0.12, 0.85))),
        palm=unit(mix(hand.palm, out, ease(share, 0.05, 0.7))),
        pole=mix(hand.pole, facing @ np.array([-0.55, 0.25, -1]), share),
        bend=mix(hand.bend, (0.06, 0.12, 0.10), share),
        thumb=mix(hand.thumb, (0.10, 0.10), share),
        spread=hand.spread * (1 - share) + 0.02 * share,
    )


def pulling_cord(motion, i, hand):
    """The left hand closes round the cord and takes it down as she walks by."""
    share = motion.take[i]
    now = motion.clock[i]
    facing = about_z(motion.heading[i])
    closed = ease(now, at.GRAB - 0.14, at.GRAB + 0.02) * (
        1 - ease(now, at.FREE - 0.02, at.FREE + 0.12)
    )
    tassel = np.array([*stage.CORD, motion.tassel[i] + 0.02])
    down = ease(now, at.PULL, at.FREE)
    way = unit(np.array([0.70 - 0.50 * down, -0.08, 0.80 + 0.2 * down]))
    bend = mix(mix(hand.bend, (0.18, 0.25, 0.2), share), (1.45, 1.60, 1.0), closed)
    thumb = mix(mix(hand.thumb, (0.1, 0.1), share), (-0.35, 0.85), closed)
    return replace(
        hand,
        wrist=mix(hand.wrist, tassel - way * 0.085, share),
        fingers=unit(mix(hand.fingers, way, share)),
        palm=unit(mix(hand.palm, (0.05, -1, 0.1), share)),
        pole=mix(hand.pole, facing @ np.array([0.5, 0.3, -1]), share),
        bend=bend,
        thumb=thumb,
        spread=hand.spread * (1 - share) - 0.1 * share,
    )
