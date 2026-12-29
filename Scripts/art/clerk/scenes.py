"""All frames of the performance, ready to be painted."""

import numpy as np
import stage
from act import pose_all
from dress import LEVELS, dress, skirt_edges
from hair import hair_lines
from pile import QUADS, book_blocks, pile_at
from shadow import BODY, CARRIED, Piece, Scene
from shapes import tube

# half width and lower and upper end, against the tassel's height or the cord's top
CORD_PARTS = (
    (0.0032, 0, None),
    (0.010, -0.055, -0.008),
    (0.007, -0.012, 0.004),
)
SKIRT_FORWARD = 0.07  # the skirt is painted as if this far in front of the hips


def _tube_pieces(corners, quads, nearer=0):
    return [
        Piece(corners[quad][:, 1].mean() - nearer, corners[quad], BODY)
        for quad in quads
    ]


def _skirt_pieces(pose, edges, heights):
    depth = pose.point("pelvis", pose.body.head["pelvis"])[1] - SKIRT_FORWARD
    left, right = (np.stack([x, 0 * x, heights], 1) for x in edges)
    return [
        Piece(depth, np.array([left[j], right[j], right[j + 1], left[j + 1]]), BODY)
        for j in range(len(LEVELS) - 1)
    ]


def _book_pieces(motion, i):
    return [
        Piece(block[list(quad)][:, 1].mean(), block[list(quad)], CARRIED)
        for block in book_blocks(pile_at(motion, i))
        for quad in QUADS
    ]


def _cord_pieces(tassel):
    """The cord of the blind, with its tassel."""
    x, y = stage.CORD
    pieces = []
    for half, low, high in CORD_PARTS:
        bottom = tassel + low
        top = stage.CORD_TOP if high is None else tassel + high
        corners = np.array(
            [
                [x - half, y, bottom],
                [x + half, y, bottom],
                [x + half * 0.8, y, top],
                [x - half * 0.8, y, top],
            ]
        )
        pieces.append(Piece(y, corners, BODY))
    return pieces


def stage_scenes(body, motion):
    """The outfit, and what every frame shows."""
    poses = pose_all(body, motion)
    outfit = dress(body)
    hair = hair_lines(poses)
    edges, heights = skirt_edges(body, poses, motion)
    scenes = []
    for i, pose in enumerate(poses):
        pieces = []
        for line, radii in hair[i]:
            pieces += _tube_pieces(*tube(line, radii))
        for cuff in outfit.cuffs:
            pieces += _tube_pieces(*cuff.tube(pose), nearer=0.01)
        pieces += _skirt_pieces(pose, edges[i], heights[i])
        pieces += _book_pieces(motion, i)
        pieces += _cord_pieces(motion.tassel[i])
        scenes.append(Scene(pose.matrices(), tuple(pieces)))
    return outfit, scenes
