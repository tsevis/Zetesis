"""When everything happens, in seconds.

There are two clocks. CLOCK is time as it passes on the blind. WORK is the same walk without the greeting: her
steps and the books are told by it, and it all but stands still while she greets. Names ending in _AT, _FROM or
_TO are on the work clock unless their comment says "clock".
"""

FPS = 60
LAST = 5.70  # clock: the last moment that is posed
# how the work clock follows the clock: matching moments of the two, then how much it is softened
CLOCK_MARKS = (0, 1.55, 2.55, 3.03, 3.38, 3.80, 4.20, 4.50, 6.25)
WORK_MARKS = (0, 1.42, 2.28, 2.66, 2.86, 3.00, 3.25, 3.47, 5.30)
WORK_SOFTEN = 0.09

# the trace: the blind goes down, she is shown, the blind goes up
BLIND_DOWN = 0.55  # how long the blind takes to come down
SHOW_AT = 0.30  # clock: when she starts to move, after the bell
# clock: when the blind starts to go up, as she lets go of the cord; sooner, and it would show the shop with her
# shadow still on the way out
BLIND_RISE = 4.78
BLIND_UP = 0.95  # how long it takes

# which moment of the walking recording is played when (work time, recorded time)
ARRIVING = (
    (0, 1.40, 2.6),
    (7.62, 9.03, 9.30),
)  # she comes with her arms full and stops
LEAVING_AT = (0, 2.20, 2.45)  # she stands, turns to her left and goes
LEAVING_RECORDED = (0.80, 0.90, 1.13)
LEAVING_PACE = 1.27  # recorded seconds a second, once she is going
LEAVING_END = 5.0
PACE_SOFTEN = 0.11
ARRIVED_FRAME = 9.05  # recorded: where she stands on arriving
LEAVING_FRAME = 0.9  # recorded: where she stands before leaving
TURN_KEYS = ((0.62, 0), (1.52, 38))  # degrees she turns on the way in
BACKTURN_KEYS = ((2.2, 7), (3.2, 0))  # degrees taken back on the way out
CHANGE_FROM, CHANGE_TO = (
    1.75,
    2.40,
)  # the one passage of the recording gives way to the other

# feet
FIRST_PASSAGE_UNTIL = 1.55  # until then the arriving steps say which foot bears weight
BOTH_DOWN_UNTIL = 2.62  # then both do, until then
STANDING_UNTIL = 2.8  # a footfall that ends before this is held where it mostly was
DRIFT_FROM = 2.3  # from then she is kept from coming nearer to the street

# the setting down of the pile
BEND_AT = 2.19  # the lowest point of the leaning over
BEND_PACE = 0.66  # work seconds for one recorded second of leaning
GRIP_FROM, GRIP_TO = 1.56, 2.01  # the hands move from under the books to their sides
CARRY_UNTIL, PILE_ARRIVES = (
    1.42,
    2.07,
)  # the pile leaves her arms for the block, along the floor
LOWER_FROM, LOWER_TO = 1.48, 2.13  # and in height
TIP_KEYS = ((1.40, -3.5), (1.90, 4.5), (2.15, 0))  # degrees the pile tips
SQUARE_FROM, SQUARE_TO = 2.12, 2.30  # she squares the books
OPEN_FROM, OPEN_TO = 2.26, 2.44  # the hands open
RIGHT_LATER = 0.05  # the right hand lets go after the left
AWAY = {"l": (2.33, 2.95), "r": (2.42, 3.10)}  # each hand goes to hang by her side
REACH_FROM, REACH_TO = 1.5, 2.04  # the shoulders reach forward
DRAW_BACK_FROM, DRAW_BACK_TO = 2.3, 2.8  # and come back

# trunk and head
STAND_UP_FROM, STAND_UP_TO = 2.5, 3.2  # a small lean that stays
TWIST_KEYS = ((1.45, 0), (2.05, 16), (2.3, 16), (2.7, 0))  # degrees of the chest
LOOK_KEYS = (
    (1.05, 0),
    (1.5, 16),
    (2.05, 8),
    (2.34, 2),
    (2.62, 0),
)  # degrees of the head
NOD_KEYS = ((0.1, 4), (0.7, 3), (1.3, 20), (2.26, 20), (2.75, -9))
EYES_LEAD = 0.20  # how far ahead her head turns where she will go
EYES_LEAD_FROM, EYES_LEAD_TO = 2.2, 2.5
GLANCE_FROM, GLANCE_TO = 2.7, 3.2  # a look to the side
GLANCE_BACK_FROM, GLANCE_BACK_TO = 3.5, 4.1

# the greeting, all on the clock
WAVE_FROM, WAVE_TO = 2.94, 3.34  # the hand goes up
WAVE_DOWN_FROM, WAVE_DOWN_TO = 3.78, 4.28
WAVE_CLOCK = (2.88, 3.34, 3.78, 4.32)  # the clock against
WAVE_RECORDED = (0.30, 0.92, 1.42, 2.0)  # the waving recording
FACE_FROM, FACE_TO = 2.90, 3.28  # her face turns to the street
FACE_BACK_FROM, FACE_BACK_TO = 3.72, 4.14
SWAY_CLOCK = (2.7, 3.3, 3.7, 4.1)  # her weight goes from one leg to the other
SWAY_METRES = (0, 0.018, -0.006, 0)
SWAY_SOFTEN = 0.18
NOD_AT = 3.50  # the nod of hello
NOD_WIDTH = 0.14
HAND_OUT_FROM, HAND_OUT_TO = 2.98, 3.34  # the waving hand is held a little higher
ROCK_HZ = 3.1  # the forearm rocks
ROCK_ZERO = 3.24
ROCK_FROM, ROCK_TO = 3.18, 3.36
ROCK_END_FROM, ROCK_END_TO = 3.76, 4.0
HAND_LAG = 0.055  # the hand comes after the forearm

# the cord, all on the clock
TAKE_FROM = 3.87  # her left hand starts for the cord
GRAB = 4.37  # it has it
PULL = 4.42  # it pulls
FREE = 4.78  # it lets go
LOOK_UP_FROM, LOOK_UP_TO = 3.9, 4.35  # she looks up at the cord
LOOK_DOWN_FROM, LOOK_DOWN_TO = 4.43, 4.82
DIP_FROM, DIP_TO = 4.5, 4.85  # she leans into the pull
DIP_BACK_FROM, DIP_BACK_TO = 4.9, 5.3
