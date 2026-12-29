"""The books behind the shop's glass: one sheet of drawn spines and one of drawn covers (python3 spines.py)."""

import glob
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from sheets import CH, COLUMNS, CW, ROWS, SH, SPINES, SW

T = Path(__file__).parent / "tex"
T.mkdir(exist_ok=True)
F = "/Library/Fonts/ParachuteFonts/"
FACES = [
    p
    for folder, weight in (
        ("PF CENTRO SANS PRO", "Medium"),
        ("PF CENTRO SERIF PRO", "Medium"),
        ("PF CENTRO SLAB PRO", "Medium"),
        ("PF CENTRO SANS PRO", "Black"),
        ("PF CENTRO SERIF PRO", "Bold"),
    )
    for p in sorted(glob.glob(f"{F}{folder}/*{weight}.otf"))[:1]
]
if len(FACES) < 5:
    raise SystemExit(f"The letters need PF Centro Sans, Serif and Slab Pro in {F}")
# Cloth and paper as bookshops have them: many whites and blacks, warm reds, a few loud ones.
GROUNDS = [
    "#f3efe6",
    "#ece5d6",
    "#faf8f3",
    "#e4ddcd",
    "#1d1d1f",
    "#26282c",
    "#2b3a4a",
    "#1f3b57",
    "#b8322a",
    "#8f2620",
    "#d9542b",
    "#e08a2e",
    "#e7b93c",
    "#f0d9a0",
    "#2f5d50",
    "#44705d",
    "#7c9a86",
    "#5b3a29",
    "#8a5a3b",
    "#c79a6b",
    "#3d6f8f",
    "#8fb3c4",
    "#6d3b54",
    "#c98a94",
    "#e9c9c2",
    "#55595f",
    "#a5a49e",
    "#d5cfc4",
]
NAMES = (
    "The Odyssey|Homer;Walden|Thoreau;Emma|Austen;Middlemarch|Eliot;Moby Dick|Melville;Dubliners|Joyce;Persuasion|Austen;"
    "On Colours|Goethe;The Stones of Venice|Ruskin;Meditations|Aurelius;Essays|Montaigne;The Prince|Machiavelli;Faust|Goethe;"
    "Metamorphoses|Ovid;The Waves|Woolf;Orlando|Woolf;Leaves of Grass|Whitman;Germinal|Zola;Candide|Voltaire;Poems|Cavafy;"
    "Elements|Euclid;Republic|Plato;Poetics|Aristotle;Histories|Herodotus;Iliad|Homer;Kokoro|Soseki;Ethics|Spinoza;Opticks|Newton;"
    "Micrographia|Hooke;Lives of the Artists|Vasari;Hard Times|Dickens;Bleak House|Dickens;Ulysses|Joyce;Swann’s Way|Proust;"
    "The Trial|Kafka;Amerika|Kafka;Dead Souls|Gogol;The Idiot|Dostoevsky;Fathers and Sons|Turgenev;Three Sisters|Chekhov"
)
TITLES = [tuple(t.split("|")) for t in NAMES.split(";")]
R = random.Random(11)


def font(path, size):
    return ImageFont.truetype(path, size)


def bright(c):
    r, g, b = (int(c[i : i + 2], 16) for i in (1, 3, 5))
    return 0.3 * r + 0.59 * g + 0.11 * b


def ink_on(c):
    return (
        R.choice(("#1c1b1a", "#7d201b", "#1f3b57"))
        if bright(c) > 140
        else R.choice(("#f5efe2", "#e6c57c", "#ffffff"))
    )


def worn(im, seed):
    """The grain of cloth and paper, and a little wear."""
    a = np.array(im, np.float32)
    r = np.random.default_rng(seed)
    fine = r.normal(0, 3.2, a.shape[:2])
    soft = np.array(
        Image.fromarray(r.normal(128, 40, a.shape[:2]).clip(0, 255).astype(np.uint8)).filter(
            ImageFilter.GaussianBlur(9)
        ),
        np.float32,
    )
    return Image.fromarray((a + (fine + (soft - 128) * 0.8)[..., None]).clip(0, 255).astype(np.uint8))


def fitted(d, text, face, most, size):
    while size > 14 and d.textlength(text, font=font(face, size)) > most:
        size -= 2
    return font(face, size)


def spine(n):
    ground, (title, author), face = (
        R.choice(GROUNDS),
        TITLES[n % len(TITLES)],
        R.choice(FACES),
    )
    ink = ink_on(ground)
    im = Image.new("RGB", (SH, SW), ground)  # lying down, read from left to right
    d = ImageDraw.Draw(im)
    style = R.random()
    if style < 0.28:
        for x in (60, 74, SH - 74, SH - 60):
            d.rectangle((x, 0, x + 5, SW), fill=ink)
    elif style < 0.5:
        d.rectangle((0, 0, R.randint(130, 260), SW), fill=R.choice(GROUNDS))
    elif style < 0.62:
        d.rectangle((250, 0, 760, SW), fill="#f3ead6" if bright(ground) < 140 else "#23211f")
        ink = "#23211f" if bright(ground) < 140 else "#f3ead6"
    title = title.upper() if R.random() < 0.4 else title
    f = fitted(d, title, face, 460, R.randint(48, 74))
    d.text((280, SW / 2), title, font=f, fill=ink, anchor="lm")
    d.text(
        (SH - 100, SW / 2),
        author,
        font=fitted(d, author, FACES[0], 150, 34),
        fill=ink if style >= 0.62 or style < 0.5 else ink_on(ground),
        anchor="rm",
    )
    return worn(im.rotate(-90, expand=True), n)


def figure(d, ink, second):
    kind = R.randrange(7)
    cx, cy = CW / 2, CH * 0.62
    if kind == 0:
        for r in range(170, 20, -30):
            d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=ink if r // 30 % 2 else second)
    elif kind == 1:
        for i in range(6):
            for j in range(6):
                x, y = 80 + i * 60, CH * 0.4 + j * 60
                turn = 90 * R.randrange(4)
                d.pieslice((x, y, x + 58, y + 58), turn, turn + 180, fill=R.choice((ink, second)))
    elif kind == 2:
        for k in range(5):
            r = 180 - k * 34
            d.pieslice(
                (cx - r, CH * 0.8 - r, cx + r, CH * 0.8 + r),
                180,
                360,
                fill=ink if k % 2 else second,
            )
    elif kind == 3:
        for j in range(12):
            y = CH * 0.42 + j * 26
            d.line(
                [(x, y + 14 * math.sin(x / 34 + j * 0.6)) for x in range(60, CW - 55, 6)],
                fill=ink if j % 3 else second,
                width=9,
            )
    elif kind == 4:
        d.ellipse((cx - 150, cy - 150, cx + 150, cy + 150), fill=second)
        d.rectangle((cx - 40, cy - 60, cx + 40, CH), fill=ink)
    elif kind == 5:
        for _ in range(9):
            x, y, s = R.randint(70, 400), R.randint(300, 600), R.randint(40, 120)
            d.polygon(
                [(x, y), (x + s, y + s * 0.2), (x + s * 0.4, y + s)],
                fill=R.choice((ink, second)),
            )


def broken(d, title, face):
    """A title in the fewest lines that hold it, and the size that leaves room for the figure under them."""
    for size, most in ((84, 1), (76, 2), (58, 3), (46, 4)):
        lines = [""]
        for word in title.split(" "):
            longer = f"{lines[-1]} {word}".strip()
            if lines[-1] and d.textlength(longer, font=font(face, size)) > CW - 100:
                lines = [*lines, word]
            else:
                lines = [*lines[:-1], longer]
        if len(lines) <= most:
            break
    return lines, size


def cover(n):
    ground, (title, author), face = (
        R.choice(GROUNDS),
        TITLES[(n * 7 + 3) % len(TITLES)],
        R.choice(FACES),
    )
    ink, second = ink_on(ground), R.choice(GROUNDS)
    im = Image.new("RGB", (CW, CH), ground)
    d = ImageDraw.Draw(im)
    figure(d, ink, second)
    lines, size = broken(d, title, face)
    f = font(face, min([size, *(fitted(d, line, face, CW - 100, size).size for line in lines)]))
    y = 50
    for line in lines:
        d.text((50, y), line, font=f, fill=ink)
        y += f.size * 1.02
    d.text((50, y + 14), author, font=font(FACES[0], 32), fill=ink)
    return worn(im, 500 + n)


if __name__ == "__main__":
    sheet = Image.new("RGB", (SPINES * SW, SH))
    for n in range(SPINES):
        sheet.paste(spine(n), (n * SW, 0))
    sheet.save(T / "spines.png")
    covers = Image.new("RGB", (COLUMNS * CW, ROWS * CH))
    for n in range(COLUMNS * ROWS):
        covers.paste(cover(n), (n % COLUMNS * CW, n // COLUMNS * CH))
    covers.save(T / "covers.png")
