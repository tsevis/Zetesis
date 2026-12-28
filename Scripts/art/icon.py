"""Puts the icon's render on its tile, in every size: python3 Scripts/art/icon.py RENDER.png"""

import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent.parent
S = 1024
M = 100
T = 824
K = 4


def squircle(n):
    m = Image.new("L", (n * K, n * K))
    r = n * K / 2
    e = 5
    m_pts = [
        (
            r + r * abs(math.cos(t)) ** (2 / e) * (1 if math.cos(t) >= 0 else -1),
            r + r * abs(math.sin(t)) ** (2 / e) * (1 if math.sin(t) >= 0 else -1),
        )
        for t in [2 * math.pi * i / 1440 for i in range(1440)]
    ]
    ImageDraw.Draw(m).polygon(m_pts, fill=255)
    return m.resize((n, n), Image.LANCZOS)


def tile(top, bot):
    g = Image.new("RGB", (1, T))
    for y in range(T):
        t = y / (T - 1)
        g.putpixel((0, y), tuple((round(a + (b - a) * t) for a, b in zip(top, bot))))
    return g.resize((T, T))


def icon(top, bot):
    art = tile(top, bot).convert("RGBA")
    r = Image.open(sys.argv[1]).convert("RGBA").resize((T, T), Image.LANCZOS)
    art.alpha_composite(r)
    m = squircle(T)
    edge = Image.new("L", (T, T))
    edge.paste(m)
    inner = Image.new("L", (T, T))
    inner.paste(m.resize((T - 6, T - 6)), (3, 4))
    rim = ImageChops.subtract(edge, inner).point(lambda v: v * 0.28)
    art.paste((255, 255, 255), (0, 0), rim)
    c = Image.new("RGBA", (S, S))
    sh = Image.new("RGBA", (S, S))
    sh.paste((0, 0, 0, 95), (M, M + 12), m)
    c.alpha_composite(sh.filter(ImageFilter.GaussianBlur(13)))
    c.paste(art, (M, M), m)
    return c


i = icon((252, 251, 249), (226, 223, 217))
i.save(ROOT / "documents" / "icon.png")
for f in (ROOT / "Zetesis/Resources/Assets.xcassets/AppIcon.appiconset").glob("*.png"):
    n = Image.open(f).size[0]
    i.resize((n, n), Image.LANCZOS).save(f)
