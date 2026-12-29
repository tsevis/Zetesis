"""How the two drawn sheets of the shop's books are divided. Blender's Python reads this too, and it has no Pillow."""

SPINES, SW, SH = 80, 100, 1000  # the spines on their sheet, and the points of each
COLUMNS, ROWS, CW, CH = 8, 4, 512, 720  # the covers on theirs

WIDER = 1.6  # the shop window's front with its sides, against the picture of its middle
OVERLAP = 0.03  # of the wide picture: where a side and the middle melt into one another
