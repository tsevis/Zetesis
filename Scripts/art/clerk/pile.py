"""The pile of books she carries in and sets on the block."""

from dataclasses import dataclass

import numpy as np
import stage
import timing as at
from geometry import D2R, X, about_z, ease, keys, rot

# across, along, thick, off the middle, turned; in her arms they lie as they were taken
BOOKS = (
    (0.235, 0.262, 0.040, 0, 0),
    (0.225, 0.250, 0.026, 0.008, 0.07),
    (0.215, 0.255, 0.046, -0.007, -0.05),
    (0.200, 0.232, 0.022, 0.006, 0.11),
    (0.205, 0.240, 0.036, -0.008, -0.08),
)
BOARD = 0.004  # a cover's thickness
SQUARES = 0.006  # how far a cover stands out over the pages
CORNERS = ((-1, -1), (1, -1), (1, 1), (-1, 1))
QUADS = (
    (0, 1, 2, 3),
    (4, 5, 6, 7),
    (0, 1, 5, 4),
    (1, 2, 6, 5),
    (2, 3, 7, 6),
    (3, 0, 4, 7),
)


@dataclass(frozen=True)
class Pile:
    """Where the pile stands, how it is turned, how it tips and how squared it is."""

    at: np.ndarray
    turn: float
    tip: float
    square: float


def pile_at(motion, i):
    """Until she reaches out, the pile goes as her hands went."""
    t = motion.work[i]
    heading = motion.heading[i]
    along = ease(t, at.CARRY_UNTIL, at.PILE_ARRIVES)
    down = ease(t, at.LOWER_FROM, at.LOWER_TO)
    square = ease(t, at.SQUARE_FROM, at.SQUARE_TO)
    hips = np.array([*motion.root[i], motion.height[i]])
    offset = about_z(heading) @ np.array([0, -0.030, 0.125])
    carried = hips + motion.route.hands[i] + offset
    loose = 1 - square
    set_down = np.array([-0.02 + 0.010 * loose, 0.215 - 0.012 * loose, stage.BLOCK])
    place = carried + (set_down - carried) * along
    place[2] = carried[2] + (set_down[2] - carried[2]) * down
    tip = D2R * keys(t, *at.TIP_KEYS)
    # tipped, it stands on an edge: its middle is higher
    place[2] += abs(np.sin(tip)) * 0.12 * down
    turn = heading + (D2R * (-14 - 4 * (1 - square)) - heading) * along
    return Pile(place, turn, tip, square)


def _block(width, depth, inset, low, high):
    return np.array(
        [
            [sx * (width / 2 - inset), sy * (depth / 2 - inset), z]
            for z in (low, high)
            for sx, sy in CORNERS
        ]
    )


def book_blocks(pile):
    """Every book as two boards with the pages between them, each a block of eight corners.

    The books lie on one another, with no light between."""
    z, blocks = 0, []
    keep = 1 - 0.75 * pile.square
    tipped = (about_z(pile.turn) @ rot(X, pile.tip) @ about_z(pile.turn).T).T
    for width, depth, thick, off, twist in BOOKS:
        off, twist = off * keep, twist * keep
        parts = (
            (0, BOARD, 0),
            (BOARD, thick - BOARD, SQUARES),
            (thick - BOARD, thick, 0),
        )
        for low, high, inset in parts:
            block = _block(width, depth, inset, low, high)
            block[:, 0] += off
            corners = block @ about_z(pile.turn + twist).T
            blocks.append((corners + [0, 0, z]) @ tipped + pile.at)
        z += thick
    return blocks
