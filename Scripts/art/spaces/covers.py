"""The back of the book that leans on the letter in the icon, for emblem.py: python3 covers.py"""

from pathlib import Path

from PIL import Image, ImageDraw

T = Path(__file__).parent / "tex"
T.mkdir(exist_ok=True)

im = Image.new("RGB", (520, 2760), "#24405f")
d = ImageDraw.Draw(im)
for y, tall in ((180, 44), (262, 16), (2442, 16), (2500, 44)):
    d.rectangle((0, y, 520, y + tall), fill="#e9c27a")
for i, w in enumerate((250, 250, 170)):
    d.rectangle((260 - w / 2, 820 + i * 120, 260 + w / 2, 868 + i * 120), fill="#f6efe0")
im.save(T / "iconspine.png")
