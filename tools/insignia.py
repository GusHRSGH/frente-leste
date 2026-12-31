"""Draws assets/textures/soldiers/insignia.png: the badges no formula can give (breast eagle, Panzer skull,
commissar's star), as masks. R light part, G second colour, B dark lines, A how much of it is there.
Drawn by hand from the plates listed in docs/sistemas/UNIFORMES.md; the eagle stands on a plain wreath.

python tools/insignia.py
"""
import math
import os

from PIL import Image, ImageDraw

K = 8                      # drawn this much larger
W, H = 512, 128            # eagle 256x128, skull 128x128, star 128x128
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "soldiers", "insignia.png")

im = Image.new("RGBA", (W * K, H * K), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
LIGHT, SECOND, DARK, CLOTH = (255, 0, 0, 255), (0, 255, 0, 255), (0, 0, 255, 255), (0, 0, 0, 255)


def P(pts, col, ox=0.0):
    d.polygon([((x + ox) * K, y * K) for x, y in pts], fill=col)


def C(x, y, r, col, ry=None):
    ry = ry or r
    d.ellipse(((x - r) * K, (y - ry) * K, (x + r) * K, (y + ry) * K), fill=col)


# --- eagle: wings spread flat, feathers in steps, head to his right, a wreath in the claws
P([(6, 22), (250, 22), (244, 66), (166, 92), (158, 122), (98, 122), (90, 92), (12, 66)], CLOTH)
for s in (-1, 1):
    X = lambda x: 128 + s * x
    for k in range(4):     # rows of feathers, each shorter than the one above
        y = 30 + k * 9.5
        P([(X(9), y), (X(112 - k * 17), y), (X(107 - k * 17), y + 7), (X(9), y + 7)], LIGHT)
P([(116, 32), (140, 32), (142, 62), (135, 82), (121, 82), (114, 62)], LIGHT)
C(128, 28, 8, LIGHT)
P([(120, 24), (110, 29), (121, 31)], LIGHT)
for y in range(40, 78, 7):
    P([(121, y), (135, y), (128, y + 3)], DARK)
P([(119, 80), (124, 80), (120, 94), (114, 94)], LIGHT)
P([(132, 80), (137, 80), (142, 94), (136, 94)], LIGHT)
C(128, 102, 16, LIGHT)
C(128, 102, 10.5, CLOTH)
C(128, 102, 4.0, LIGHT)
# --- skull on crossed bones
ox = 256
for s in (-1, 1):
    a = math.radians(28) * s
    ca, sa = math.cos(a), math.sin(a)
    R = lambda x, y: (64 + x * ca - y * sa, 74 + x * sa + y * ca)
    P([R(-52, -5), R(52, -5), R(52, 5), R(-52, 5)], LIGHT, ox)
    for e in (-52, 52):
        for t in (-6, 6):
            x, y = R(e, t)
            C(x + ox, y, 7, LIGHT)
C(ox + 64, 52, 33, LIGHT, 32)
P([(43, 70), (85, 70), (80, 101), (48, 101)], LIGHT, ox)
for s in (-1, 1):
    C(ox + 64 + s * 14, 56, 10, DARK, 9)
P([(64, 64), (69, 76), (59, 76)], DARK, ox)
for x in (52, 58, 64, 70, 76):
    P([(x - .9, 86), (x + .9, 86), (x + .9, 100), (x - .9, 100)], DARK, ox)
# --- commissar's star: red with a gold edge, hammer and sickle in gold
ox = 384


def star(r, col):
    P([(64 + (r if k % 2 == 0 else r * .40) * math.sin(k * math.pi / 5), 68 - (r if k % 2 == 0 else r * .40) * math.cos(k * math.pi / 5)) for k in range(10)], col, ox)


star(60, SECOND)
star(51, LIGHT)
d.arc(((ox + 50) * K, 54 * K, (ox + 78) * K, 82 * K), -100, 130, fill=SECOND, width=int(4.5 * K))
P([(52, 78), (56, 82), (49, 89), (45, 85)], SECOND, ox)
P([(52, 58), (57, 54), (80, 80), (76, 84)], SECOND, ox)
P([(47, 60), (57, 50), (62, 55), (52, 65)], SECOND, ox)

im = im.resize((W, H), Image.LANCZOS)
im.save(OUT)
print("insignia", im.size)
