"""Numbers that show a fault in the motion: python3 check.py DATA_FOLDER."""

import sys

import numpy as np
import timing as at
from act import pose_all
from body import load_body
from inputs import open_data
from motion import plan_motion
from pile import pile_at

CARRYING_UNTIL = 1.35  # work seconds


def _way(poses, bone):
    return np.array([p.point(bone, p.body.head[bone]) for p in poses])


def _peak_acceleration(way, clock):
    acceleration = np.linalg.norm(np.diff(way, 2, axis=0), axis=1) * at.FPS**2
    return f"{acceleration.max():.1f} m/s2 at {clock[acceleration.argmax() + 1]:.2f} s"


def main():
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python3 check.py DATA_FOLDER")
    data = open_data(sys.argv[1])
    body = load_body(data.body)
    motion = plan_motion(body, data)
    poses = pose_all(body, motion)
    piles = np.array([pile_at(motion, i).at for i in range(len(poses))])
    carrying = motion.work < CARRYING_UNTIL
    for side in "lr":
        foot = _way(poses, "foot_" + side)
        held = motion.held[side]
        slid = np.abs(np.diff(foot[:, 0]))[held[1:] & held[:-1]]
        hand = _way(poses, "hand_" + side)
        apart = np.linalg.norm((hand - piles)[carrying], axis=1)
        print(f"{side} foot slip in x: {slid.max() * 1000:.2f} mm a frame")
        print(f"{side} hand to pile while carrying: {np.ptp(apart) * 1000:.1f} mm")
        print(f"{side} hand peak: {_peak_acceleration(hand, motion.clock)}")
    print(f"pile peak: {_peak_acceleration(piles, motion.clock)}")
    for bone in ("head", "pelvis"):
        print(f"{bone} peak: {_peak_acceleration(_way(poses, bone), motion.clock)}")


if __name__ == "__main__":
    main()
