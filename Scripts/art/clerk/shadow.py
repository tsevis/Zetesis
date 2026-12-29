"""The shadow of one frame, painted as it is seen from the street and drawn round as outlines."""

from dataclasses import dataclass

import cv2
import numpy as np
import stage
from rig import skin

POINTS_PER_METRE = 547
WIDE, HIGH = 1462, 643  # the glass in points
FINE = 4  # pixels painted for each point of the glass
UNIT = 8  # units of the file to a point
SMALLEST_RING = 1.5  # points across
TOLERANCE = 0.45  # points an outline may stray
BODY, CARRIED = 1, 2  # the two layers: all of her, and the books with her bare arms
SHIFT = 4  # bits of a pixel the corners are given in


@dataclass(frozen=True)
class Piece:
    """A flat four-cornered piece of something she wears or holds."""

    depth: float  # towards the street is smaller
    corners: np.ndarray  # four points in the world
    layer: int


@dataclass(frozen=True)
class Scene:
    """What one frame shows besides the fixed outfit."""

    matrices: np.ndarray  # the pose's bones
    pieces: tuple


class _Canvas:
    """The glass in fine pixels."""

    def __init__(self):
        self.scale = POINTS_PER_METRE * FINE
        self.left = -WIDE / POINTS_PER_METRE / 2
        self.wide = round(WIDE / POINTS_PER_METRE * self.scale)
        self.high = round(HIGH / POINTS_PER_METRE * self.scale)

    def project(self, points):
        """World points as pixels, in sixteenths."""
        x = (points[:, 0] - self.left) * self.scale
        y = self.high - (points[:, 2] - stage.SILL) * self.scale
        return np.round(np.stack([x, y], 1) * 2**SHIFT).astype(np.int32)

    def row(self, z):
        return round(self.high - (z - stage.SILL) * POINTS_PER_METRE * FINE)

    def column(self, x):
        return round((x - self.left) * POINTS_PER_METRE * FINE)


def _paint(canvas, outfit, scene):
    """Every face and piece from the back to the front, each in its layer's number."""
    points = skin(scene.matrices, outfit.co, outfit.weights)
    pixels = canvas.project(points)
    depth = points[:, 1]
    faces = outfit.faces
    layers = np.where(outfit.bare, CARRIED, BODY)
    items = list(zip(depth[faces].mean(1), pixels[faces], layers))
    items += [
        (piece.depth, canvas.project(piece.corners), piece.layer)
        for piece in scene.pieces
    ]
    image = np.zeros((canvas.high, canvas.wide), np.uint8)
    for _, corners, layer in sorted(items, key=lambda item: -item[0]):
        cv2.fillConvexPoly(image, corners, int(layer), 8, SHIFT)
    return image


def _add_ledge(canvas, silhouette):
    """The ledge and the block in its middle, which are always there."""
    top = canvas.row(stage.LEDGE_TOP)
    silhouette[top:] = True
    half = stage.BLOCK_HALF_WIDTH
    across = slice(canvas.column(-half), canvas.column(half))
    silhouette[canvas.row(stage.BLOCK) : top, across] = True


def _rings(mask):
    """The outlines of a mask, holes too, in units of the file."""
    found = cv2.findContours(
        mask.astype(np.uint8), cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE
    )[0]
    rings = []
    for contour in found:
        if cv2.contourArea(contour) < (SMALLEST_RING * FINE) ** 2:
            continue
        outline = cv2.approxPolyDP(contour, TOLERANCE * FINE, True)[:, 0]
        if len(outline) <= 2:
            continue
        units = np.round((outline + 0.5) / FINE * UNIT)
        rings.append(np.clip(units, -32768, 32767).astype("<i2"))
    return rings


def trace_scene(outfit, scene):
    """The rings of the two layers of one frame."""
    canvas = _Canvas()
    image = _paint(canvas, outfit, scene)
    silhouette = image > 0
    _add_ledge(canvas, silhouette)
    return _rings(silhouette), _rings(image == CARRIED)
