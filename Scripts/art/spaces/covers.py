"""Plain cloth covers with a small title and one quiet figure, for the photographs."""

import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

T = Path(__file__).parent / "tex"
T.mkdir(exist_ok=True)
F = "/Library/Fonts/ParachuteFonts/PF CENTRO SANS PRO/"
F2 = "/Library/Fonts/ParachuteFonts/PF CENTRO SERIF PRO/"
sans = F + "PFCentroSansPro-Medium.otf"
serif = F2 + "PFCentroSerifPro-Medium.otf"
W, H = 700, 1000


def cloth(c, seed=0, amt=9):
    r = np.random.default_rng(seed)
    a = np.array(Image.new("RGB", (W, H), c), np.float32)
    y, x = np.mgrid[0:H, 0:W]
    w = (np.sin(x * 2.1) * np.sin(y * 2.1)) * amt * 0.5 + r.normal(0, amt * 0.6, (H, W))
    return Image.fromarray(np.clip(a + w[..., None], 0, 255).astype("uint8"))


def wrap(d, s, f, w):
    o = []
    l = ""
    for q in s.split():
        if d.textlength((l + " " + q).strip(), font=f) <= w:
            l = (l + " " + q).strip()
        else:
            o.append(l)
            l = q
    return o + [l]


def cover(name, title, author, bg, ink, fig=None, seed=0, sz=74):
    im = cloth(bg, seed)
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(serif, sz)
    g = ImageFont.truetype(sans, 34)
    y = 70
    for l in wrap(d, title, f, W - 140):
        d.text((70, y), l, font=f, fill=ink)
        y += int(sz * 1.12)
    d.text((70, H - 104), author, font=g, fill=ink)
    if fig:
        fig(d, ink, seed)
    im.save(T / f"{name}.png")


def rings(d, k, s):
    for r in range(40, 190, 30):
        d.ellipse((350 - r, 660 - r, 350 + r, 660 + r), outline=k, width=5)


def grid(d, k, s):
    q = random.Random(s)
    for i in range(9):
        for j in range(5):
            if q.random() < 0.72:
                d.rectangle((90 + i * 58, 540 + j * 58, 134 + i * 58, 584 + j * 58), fill=k)


def arch(d, k, s):
    for r in range(60, 250, 38):
        d.arc((350 - r, 840 - r - 60, 350 + r, 840 + r - 60), 180, 360, fill=k, width=14)


def waves(d, k, s):
    for j in range(9):
        d.line(
            [(70 + x, 560 + j * 30 + math.sin(x / 38 + j * 0.5) * 13) for x in range(0, 561, 6)],
            fill=k,
            width=6,
        )


def disc(d, k, s):
    d.ellipse((210, 520, 490, 800), fill=k)


def weave(d, k, s):
    for i in range(12):
        for j in range(7):
            if (i + j) % 2:
                d.rectangle((70 + i * 47, 540 + j * 42, 111 + i * 47, 560 + j * 42), fill=k)
            else:
                d.rectangle((80 + i * 47, 532 + j * 42, 101 + i * 47, 568 + j * 42), fill=k)


def dia(d, k, s):
    for i in range(4):
        for r in (66, 40, 16):
            x = 140 + i * 140
            d.polygon([(x, 660 - r), (x + r, 660), (x, 660 + r), (x - r, 660)], outline=k, width=8)


C = [
    ("m1", "Sacred Fortress", "von Simson", "#7b2d33", "#ead9c0", arch),
    ("m2", "Ancient Mosaic Pavements", "Hachlili", "#e9e4d8", "#3c3a36", grid),
    ("m3", "La Villa imperiale di Piazza Armerina", "Gentili", "#cf6b47", "#fbeee0", waves),
    ("m4", "Ravenna Mosaics", "Bovini", "#24405f", "#dcc38a", rings),
    ("m5", "Οι βοτσαλωτές αυλές του Αιγαίου", "Λουκιανός", "#f3f2ee", "#2d4a66", waves),
    ("m0", "Byzantine Mosaic Decoration", "Otto Demus", "#1f2f2e", "#d8b46a", arch),
    ("w1", "The Art of the Loom", "Hecht", "#2b3f5c", "#eadcc2", weave),
    ("w2", "The Shuttle-Craft Book", "Atwater", "#d9a24a", "#3a2a1c", dia),
    ("w3", "Υφαντά Θεσσαλίας", "Μακρής", "#b9b39f", "#7a2620", dia),
    ("w4", "The Technique of Weaving", "Tovey", "#5f7263", "#f0ead9", weave),
    ("w5", "Ο αργαλειός", "Αγγελοπούλου", "#8c3a35", "#f2e3cb", waves),
    ("w0", "Prehistoric Textiles", "E. J. W. Barber", "#6b2a26", "#ecd9b4", weave),
    ("f1", "Die Mosaiken von Ravenna", "Richter", "#59624f", "#e9dfc4", None),
    ("f2", "Romano-British Mosaic Pavements", "Morgan", "#8a4438", "#f0e0c4", None),
    ("f3", "Lost Mosaics and Frescoes of Rome", "Morey", "#cfc2a5", "#3f3427", None),
    ("f4", "Roman Church Mosaics", "Bishop", "#3f566d", "#e8dcc0", None),
    ("f5", "The Master Mosaic-Workers", "George Sand", "#a8784a", "#fff3dd", None),
    ("g1", "Studies in Primitive Looms", "Roth", "#5c4a3a", "#eadcbc", None),
    ("g2", "Hand-Loom Weaving", "Hooper", "#38536b", "#ece0c0", None),
    ("g3", "Weaving by Hand and by Power", "Barlow", "#7d3b34", "#f0dfbf", None),
    ("g4", "The Navajo and his Blanket", "Hollister", "#c9683f", "#fff0dc", None),
    ("g5", "Hand-Woven Coverlets", "Hall", "#8c8f6a", "#f4ecd6", None),
]
for i, (n, t, a, b, k, f) in enumerate(C):
    cover(n, t, a, b, k, f, i + 1)
# the textile: bands of a quiet Greek geometric pattern, weft by weft
A = np.zeros((900, 1200, 3), np.float32)
pal = {0: (233, 226, 211), 1: (160, 58, 48), 2: (44, 62, 88), 3: (205, 152, 72)}
y, x = np.mgrid[0:900, 0:1200]
u = x // 10
v = y // 10
c = np.zeros_like(u)
b = v % 90


def band(a, z, k):
    c[(b >= a) & (b < z)] = k


band(12, 14, 1)
band(76, 78, 1)
band(24, 66, 1)
q = np.abs((u % 24) - 11.5) + np.abs(b - 44.5)
c[(b >= 24) & (b < 66) & (q < 19)] = 0
c[(b >= 24) & (b < 66) & (q < 14)] = 2
c[(b >= 24) & (b < 66) & (q < 9)] = 0
c[(b >= 24) & (b < 66) & (q < 5)] = 3
for k, p in pal.items():
    A[c == k] = p
r = np.random.default_rng(2)
A *= (1 + r.normal(0, 0.035, (180, 1200 // 20))[np.minimum(y // 5, 179), np.minimum(x // 20, 59)])[..., None]
A *= (0.93 + 0.07 * np.abs(np.sin(y * math.pi / 5)))[..., None]
Image.fromarray(np.clip(A, 0, 255).astype("uint8")).save(T / "textile.png")

# the book of the icon
im = Image.new("RGB", (520, 2760), "#24405f")
d = ImageDraw.Draw(im)
for y, tall in ((180, 44), (262, 16), (2442, 16), (2500, 44)):
    d.rectangle((0, y, 520, y + tall), fill="#e9c27a")
for i, w in enumerate((250, 250, 170)):
    d.rectangle((260 - w / 2, 820 + i * 120, 260 + w / 2, 868 + i * 120), fill="#f6efe0")
im.save(T / "iconspine.png")
