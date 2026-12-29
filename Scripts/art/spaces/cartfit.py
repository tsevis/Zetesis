"""The measures of the cart, for the scene that makes it and for the sheet its pictures are laid on.

In units of 100 points unless it says points. The books stand on z = 0, their covers on y = 0.
"""

RIGHT, UP = 0.28, 0.34  # how far right and up a thing goes for every unit it is farther back
FRONT, BACK = -0.26, 0.54
PLATE, RAIL = 0.1, 0.3
WHEEL, AXLE = 0.13, -0.29
PANEL, POST, FOOT = 0.4, 0.56, 0.031
JOIN = 0.34  # the closed end is one piece with this much of the deck
SPOKES, TURNS = 5, 8
LEAST, MOST = -4, 16  # degrees of the handle
DOTS = 3  # of a picture for every point
LONG = 1700  # points
FRAMES = {  # of each piece in points, around its own zero: left, right, bottom, top
    "deck": (-14, LONG, -24, 56),
    "end": (-50, 40, -26, 84),
    "band": (-14, 22, -24, 24),
    "wheel": (-20, 20, -46, 0),
    "handle": (-12, 78, 36, 120),
}
