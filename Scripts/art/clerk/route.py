"""Her way over the floor: two passages of the walking recording, one blended into the other."""

from dataclasses import dataclass

import numpy as np
import stage
import timing as at
from geometry import D2R, about_z, ease, keys, nearest_turn
from scipy.ndimage import gaussian_filter1d

BASE_TURN = -86 * D2R  # the recording's heading against the window
ANKLE_LIFT = 0.074 - 0.047  # her ankles stand higher than the recorded ones
ANKLE_LOWEST = 0.070


@dataclass(frozen=True)
class Step:
    """One moment of one passage."""

    hips: np.ndarray
    feet: dict
    turns: dict
    hands: np.ndarray  # the middle of the two wrists, from the hips
    down: dict
    yaw: float


@dataclass(frozen=True)
class Route:
    """The blended way, frame by frame."""

    clock: np.ndarray
    work: np.ndarray
    hips: np.ndarray
    feet: dict  # as recorded, before they are held still
    turns: list  # by frame: bone to turn
    hands: np.ndarray
    heading: np.ndarray
    arriving_down: list
    leaving_down: list


def smooth(track, seconds):
    """A track of frames, softened."""
    return gaussian_filter1d(track, seconds * at.FPS, axis=0, mode="nearest")


def _work_clock(clock):
    """The work time of every frame, softened past the end as well."""
    beyond = np.r_[clock, at.LAST + np.arange(30) / at.FPS]
    work = np.interp(beyond, at.CLOCK_MARKS, at.WORK_MARKS)
    soft = gaussian_filter1d(work, at.WORK_SOFTEN * at.FPS, mode="nearest")
    return soft[: len(clock)]


def _playback(marks, recorded):
    """Which moment of the recording is played when; softened, so that no change of pace is felt as a jolt."""
    times = np.arange(-1, at.LEAVING_END + 1, 1 / at.FPS)
    pace = np.diff(recorded) / np.diff(marks)
    played = (
        np.interp(times, marks, recorded)
        + np.minimum(times - marks[0], 0) * pace[0]
        + np.maximum(times - marks[-1], 0) * pace[-1]
    )
    played = gaussian_filter1d(played, at.PACE_SOFTEN * at.FPS, mode="nearest")
    return lambda t: np.interp(t, times, played)


def _step(walk, moment, extra, origin):
    """A recorded moment, turned by `extra` and laid so that `origin` falls where she stops."""
    base = about_z(BASE_TURN)
    recorded_hips = walk.at(walk.hips, moment)
    moved = base @ (recorded_hips - origin)
    where = stage.STANDS_AT
    hips = np.array(
        [moved[0] + where[0], moved[1] + where[1], recorded_hips[2] + ANKLE_LIFT]
    )
    turn = about_z(extra)
    feet = {}
    for side in "lr":
        foot = walk.at(walk.feet[side], moment)
        from_hips = turn @ (base @ (foot - recorded_hips))
        height = max(foot[2] + ANKLE_LIFT, ANKLE_LOWEST)
        feet[side] = np.array([hips[0] + from_hips[0], hips[1] + from_hips[1], height])
    turns = {
        bone: turn @ base @ nearest_turn(walk.at(track, moment))
        for bone, track in walk.turns.items()
    }
    wrists = walk.at(walk.wrists["l"], moment) + walk.at(walk.wrists["r"], moment)
    hands = turn @ (base @ (wrists / 2 - recorded_hips))
    down = {side: bool(walk.down[side][int(moment / walk.step)]) for side in "lr"}
    times = np.arange(len(walk.yaw)) * walk.step
    yaw = extra + BASE_TURN + np.interp(moment, times, walk.yaw)
    return Step(hips, feet, turns, hands, down, yaw)


def _passages(walk, work):
    """The arriving and the leaving passage, frame by frame."""
    arriving_clock = _playback(*at.ARRIVING)
    last = at.LEAVING_RECORDED[-1]
    end = last + at.LEAVING_PACE * (at.LEAVING_END - at.LEAVING_AT[-1])
    leaving_clock = _playback(
        [*at.LEAVING_AT, at.LEAVING_END], [*at.LEAVING_RECORDED, end]
    )
    arrived = walk.at(walk.hips, at.ARRIVED_FRAME)
    leaving = walk.at(walk.hips, at.LEAVING_FRAME)
    first = [
        _step(walk, arriving_clock(t), D2R * keys(t, *at.TURN_KEYS), arrived)
        for t in work
    ]
    second = [
        _step(walk, leaving_clock(t), D2R * keys(t, *at.BACKTURN_KEYS), leaving)
        for t in work
    ]
    return first, second


def _wrap(angle):
    return (angle + np.pi) % (2 * np.pi) - np.pi


def lay_route(walk):
    clock = np.arange(0, at.LAST, 1 / at.FPS)
    work = _work_clock(clock)
    first, second = _passages(walk, work)
    change = ease(work, at.CHANGE_FROM, at.CHANGE_TO)
    pairs = list(zip(first, second, change))
    first_yaw = np.array([_wrap(step.yaw) for step in first])
    second_yaw = np.array([_wrap(step.yaw) for step in second])
    heading = smooth(first_yaw + _wrap(second_yaw - first_yaw) * change, 0.02)
    return Route(
        clock=clock,
        work=work,
        hips=np.array([a.hips * (1 - k) + b.hips * k for a, b, k in pairs]),
        feet={
            side: np.array(
                [a.feet[side] * (1 - k) + b.feet[side] * k for a, b, k in pairs]
            )
            for side in "lr"
        },
        turns=[
            {
                bone: nearest_turn(a.turns[bone] * (1 - k) + b.turns[bone] * k)
                for bone in walk.turns
            }
            for a, b, k in pairs
        ],
        hands=smooth(np.array([step.hands for step in first]), 0.03),
        heading=heading,
        arriving_down=[step.down for step in first],
        leaving_down=[step.down for step in second],
    )
