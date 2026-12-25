"""Emblems pressed into the glass of the speech bubbles: python tools/chat_emblems.py  (Pillow and numpy)

iron_cross     the plain cross of 1813, without the badge of any year
hammer_sickle  the one on our flag (tools/flags.py), without the star
White with alpha; the shader in scripts/ui/soldier_chat.gd colours them.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import flags  # noqa: E402

OUT = Path(__file__).resolve().parent.parent / "assets/ui/chat"
N, BIG = 256, 1024


def iron_cross():
    im = Image.new("L", (BIG, BIG))
    d = ImageDraw.Draw(im)
    c, reach = BIG / 2, BIG * 0.47
    r = np.linspace(0, 1, 60)
    half = (0.13 + 0.50 * r ** 1.9) * reach  # narrow at the heart, curving out to the ends
    for a in range(4):
        side = [(t * reach, h) for t, h in zip(r, half)]
        pts = side + [(x, -h) for x, h in side[::-1]]
        for _ in range(a):
            pts = [(-y, x) for x, y in pts]
        d.polygon([(c + x, c + y) for x, y in pts], fill=255)
    shrink = lambda k: np.asarray(im.filter(ImageFilter.MinFilter(k))).astype(float)
    whole = np.asarray(im).astype(float)
    return whole - shrink(37) + shrink(57) * 0.6  # silver edge, black iron


def hammer_sickle():
    h = BIG * 2
    im = Image.new("RGB", (h * 2, h))
    flags.soviet(ImageDraw.Draw(im), h * 2, h, False)
    a = np.asarray(im).astype(int)
    gold = (np.abs(a - np.array(flags.GOLD)).sum(2) < 60)
    gold[:int(h * 0.232)] = False  # the star
    y, x = np.nonzero(gold)
    side = max(np.ptp(x), np.ptp(y)) + 40
    x0, y0 = (x.min() + x.max() - side) // 2, (y.min() + y.max() - side) // 2
    return gold[y0:y0 + side, x0:x0 + side] * 255.0


OUT.mkdir(parents=True, exist_ok=True)
for f in (iron_cross, hammer_sickle):
    a = Image.fromarray(f().clip(0, 255).astype(np.uint8)).resize((N, N), Image.LANCZOS)
    im = Image.new("RGBA", (N, N), (255, 255, 255, 0))
    im.putalpha(a)
    im.save(OUT / (f.__name__ + ".png"))
