"""The shadow of the shop assistant on the window blind, as outlines: python3 trace.py DATA_FOLDER OUT_FILE.

The steps: the walking recording is put on her skeleton and laid across the window (mocap.py, route.py,
feet.py, motion.py); each frame is posed with what her arms do (act.py, arms.py, rig.py, pile.py); she is
dressed and given hair (dress.py, hair.py); each frame is painted as seen from the street and drawn round
(scenes.py, shadow.py), in parallel; the outlines are written here. When things happen is in timing.py, where
they are in stage.py. check.py prints numbers that show a fault in the motion.

The file, little endian: a header "<4sHHfffffH" with the magic CLRK, the version, the number of frames, the
frames a second, how long the blind takes to come down, when she starts, when the blind starts to rise, how
long it takes to go up, and the units to a point. Then for every frame two layers (all of her with the ledge,
then the books and bare arms), each: the number of rings, and for every ring the number of its points and
int16 x, y pairs, in units of a point of the glass from its upper left corner.

The data folder holds body.npz, 113_26.bvh, 113_27.bvh and 69_74.bvh. The body is a MakeHuman body made with
MPFB (its assets are CC0), written by export_body.py. The recordings are of the CMU Graphics Lab Motion
Capture Database, mocap.cs.cmu.edu: 113_26 (a woman walks and carries), 113_27 (she waves) and 69_74 (someone
leans over and sets a thing down), in the BVH conversion by Bruce Hahne as copied at
github.com/una-dinosauria/cmu-mocap. The data used in this project was obtained from mocap.cs.cmu.edu. The
database was created with funding from NSF EIA-0196217.
"""

import multiprocessing
import struct
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import cv2
import numpy as np
import timing as at
from body import load_body
from inputs import open_data
from motion import plan_motion
from scenes import stage_scenes
from shadow import UNIT, trace_scene

MAGIC, VERSION = b"CLRK", 1
_outfit = None  # given to each worker process once, as it starts


def _start_worker(outfit):
    global _outfit
    cv2.setNumThreads(1)
    _outfit = outfit


def _trace_in_worker(scene):
    return trace_scene(_outfit, scene)


def trace_frames(outfit, scenes):
    """The two layers of rings of every scene, in order."""
    spawn = multiprocessing.get_context("spawn")
    with ProcessPoolExecutor(
        mp_context=spawn, initializer=_start_worker, initargs=(outfit,)
    ) as pool:
        return list(pool.map(_trace_in_worker, scenes, chunksize=4))


def encode(frames):
    """The file's bytes."""
    parts = [
        struct.pack(
            "<4sHHfffff",
            MAGIC,
            VERSION,
            len(frames),
            at.FPS,
            at.BLIND_DOWN,
            at.SHOW_AT,
            at.SHOW_AT + at.BLIND_RISE,
            at.BLIND_UP,
        )
        + struct.pack("<H", UNIT)
    ]
    for layers in frames:
        for rings in layers:
            parts.append(struct.pack("<H", len(rings)))
            parts += [struct.pack("<H", len(r)) + r.tobytes() for r in rings]
    return b"".join(parts)


def main():
    if len(sys.argv) != 3:
        raise SystemExit("Usage: python3 trace.py DATA_FOLDER OUT_FILE")
    data = open_data(sys.argv[1])
    out = Path(sys.argv[2])
    if not out.parent.is_dir():
        raise SystemExit(f"No such folder for the output: {out.parent}")
    if out.is_dir():
        raise SystemExit(f"The output is a folder, not a file: {out}")
    body = load_body(data.body)
    outfit, scenes = stage_scenes(body, plan_motion(body, data))
    # nothing is shown after the blind has gone up
    shown = int(np.ceil((at.BLIND_RISE + at.BLIND_UP) * at.FPS)) + 1
    frames = trace_frames(outfit, scenes[:shown])
    written = encode(frames)
    out.write_bytes(written)
    points = sum(len(r) for layers in frames for rings in layers for r in rings)
    mean = points / len(frames)
    print(f"{len(frames)} frames, {mean:.0f} points a frame, {len(written)} bytes")


if __name__ == "__main__":
    main()
