"""Everything that is worked out once for all frames, before any pose."""

from dataclasses import dataclass

import numpy as np
import stage
import timing as at
from bvh import read_recording
from feet import hip_height, plant
from geometry import D2R, ease, ramp
from mocap import read_bend, read_greeting, retarget_walk
from route import Route, lay_route, smooth

LEAN_MOST = 25 * D2R  # how far she leans over the block
STEP_BACK = 0.06  # and how far her hips go back with it


@dataclass(frozen=True)
class Motion:
    """The tracks her poses are told by; arrays run over the frames."""

    walk: object  # mocap.Walk
    greeting: object  # mocap.Greeting
    route: Route
    root: np.ndarray  # the hips over the floor
    height: np.ndarray  # and their height
    rise: np.ndarray  # that height against the body at rest
    ankles: dict
    held: dict  # by side: whether the foot is planted
    lean: np.ndarray
    swing: np.ndarray  # how far one foot is ahead of the other, a little late
    wave: np.ndarray  # how much of the greeting is on
    wave_time: np.ndarray  # where in the waving recording
    face: np.ndarray  # how much she faces the street
    take: np.ndarray  # how much her left hand is on its way to the cord
    tassel: np.ndarray  # the height of the cord's tassel

    @property
    def clock(self):
        return self.route.clock

    @property
    def work(self):
        return self.route.work

    @property
    def heading(self):
        return self.route.heading


def _greeting_tracks(clock):
    wave = ease(clock, at.WAVE_FROM, at.WAVE_TO) - ease(
        clock, at.WAVE_DOWN_FROM, at.WAVE_DOWN_TO
    )
    face = ease(clock, at.FACE_FROM, at.FACE_TO) - ease(
        clock, at.FACE_BACK_FROM, at.FACE_BACK_TO
    )
    return {
        "wave": wave,
        "wave_time": np.interp(clock, at.WAVE_CLOCK, at.WAVE_RECORDED),
        "face": face,
    }


def _cord_tracks(clock):
    take = ease(clock, at.TAKE_FROM, at.GRAB) - ease(clock, at.FREE, at.FREE + 0.42)
    tassel = (
        stage.TASSEL_REST
        - 0.36 * ramp(clock, at.PULL - 0.03, at.FREE)
        + 0.30 * ease(clock, at.FREE + 0.02, at.FREE + 0.55)
    )
    return {"take": take, "tassel": tassel}


def _body_tracks(body, walk, route, bend):
    """The hips, the planted feet and the lean."""
    heading = route.heading
    forward = np.stack([np.sin(heading), -np.cos(heading)], 1)
    left = np.stack([np.cos(heading), np.sin(heading)], 1)
    planted = {side: plant(route, side) for side in "lr"}
    ankles = {side: planted[side][0] for side in "lr"}
    held = {side: planted[side][1] for side in "lr"}
    apart = ((ankles["l"] - ankles["r"])[:, :2] * forward).sum(1)
    stride = smooth(apart, 0.03)
    leaning = (route.work - at.BEND_AT) / at.BEND_PACE
    bent = smooth(np.interp(leaning, *bend, left=0, right=0), 0.03)
    back = STEP_BACK * bent
    sway = smooth(np.interp(route.clock, at.SWAY_CLOCK, at.SWAY_METRES), at.SWAY_SOFTEN)
    root = route.hips[:, :2] - forward * back[:, None] + np.stack([sway, 0 * sway], 1)
    near = np.minimum(route.hips[:, 1] - stage.NEAREST_Y, 0)
    drift = smooth(near * (route.work > at.DRIFT_FROM), 0.08)
    height = hip_height(body, route.hips, root, left, ankles, held)
    shift = np.stack([0 * drift, drift], 1)
    return {
        "root": root - shift,
        "height": height,
        "rise": height - walk.hip_middle[2],
        "ankles": {
            side: ankle - np.pad(drift[:, None], ((0, 0), (1, 1)))
            for side, ankle in ankles.items()
        },
        "held": held,
        "lean": LEAN_MOST * bent,
        "swing": np.interp(route.work - 0.05, route.work, stride),
    }


def plan_motion(body, data):
    walk = retarget_walk(body, read_recording(data.walking))
    route = lay_route(walk)
    greeting = read_greeting(walk, read_recording(data.waving))
    bend = read_bend(read_recording(data.bending))
    return Motion(
        walk=walk,
        greeting=greeting,
        route=route,
        **_body_tracks(body, walk, route, bend),
        **_greeting_tracks(route.clock),
        **_cord_tracks(route.clock),
    )
