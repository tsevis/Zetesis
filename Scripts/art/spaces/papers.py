"""The first pages of the papers on the desk: real titles, grey lines for the text."""

import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

T = Path(__file__).parent / "tex"
T.mkdir(exist_ok=True)
F = "/Library/Fonts/ParachuteFonts/PF CENTRO SERIF PRO/PFCentroSerifPro-"
G = "/Library/Fonts/ParachuteFonts/PF CENTRO SANS PRO/PFCentroSansPro-"
P = [
    ("p0", "Simulating Decorative Mosaics", "Alejo Hausner", "SIGGRAPH 2001"),
    ("p1", "Paint by Numbers", "Paul Haeberli", "SIGGRAPH 1990"),
    ("p2", "Fast Computation of Generalized Voronoi Diagrams", "Kenneth Hoff et al.", "SIGGRAPH 1999"),
    ("p3", "Jigsaw Image Mosaics", "Kim & Pellacini", "SIGGRAPH 2002"),
    ("p4", "Rendering Traditional Mosaics", "Elber & Wolberg", "The Visual Computer 2003"),
    ("p5", "A Survey of Digital Mosaic Techniques", "Battiato et al.", "2006"),
    ("p6", "Classic Mosaics with Graph Cuts", "Liu, Veksler et al.", "2007"),
]
for n, t, a, v in P:
    W, H = 850, 1100
    r = random.Random(n)
    im = Image.new("RGB", (W, H), "#fbfaf7")
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(F + "Bold.otf", 60)
    g = ImageFont.truetype(G + "Reg.otf", 30)
    y = 80
    l = ""
    L = []
    for w in t.split():
        if d.textlength((l + " " + w).strip(), font=f) < W - 160:
            l = (l + " " + w).strip()
        else:
            L.append(l)
            l = w
    for line in [*L, l]:
        d.text((80, y), line, font=f, fill="#1d1d1f")
        y += 68
    d.text((80, y + 14), a + "  ·  " + v, font=g, fill="#77757a")
    y += 100
    fig = r.randint(0, 1)
    x2 = 440
    for c, x in ((0, 80), (1, x2)):
        z = y
        if c == fig:
            for i in range(11):
                for j in range(8):
                    q = r.choice(("#c9b48a", "#8fa5ad", "#d9d4c8", "#5d7386", "#c47a55"))
                    d.rectangle((x + i * 30, z + j * 30, x + i * 30 + 26, z + j * 30 + 26), fill=q)
            z += 270
        while z < H - 90:
            e = 330 if r.random() < 0.86 else r.randint(120, 280)
            d.rectangle((x, z, x + e, z + 6), fill="#c3c2c4")
            z += 17
    im.save(T / f"{n}.png")
