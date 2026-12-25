"""Draws the flags the game flies: python tools/flags.py  (needs Pillow and numpy)

german        national flag of 1935-45, shown as period fact and nothing else
german_cross  the Balkenkreuz of the Wehrmacht, for players who switch the first one off
soviet        flag of the USSR, constitution of 1936: 1:2, gold emblem in the upper hoist
neutral       plain canvas for a point nobody holds

Every flag has a _back: the hoist stays on the pole and the emblem still reads the right way.
"""
import math, os
import numpy as np
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "flags")
H, SS = 384, 4
RED_DE, RED_SU = (176, 24, 26), (184, 24, 22)
WHITE, BLACK, GOLD = (226, 221, 208), (22, 21, 22), (232, 184, 62)


def turned(pts, c, a):
    ca, sa = math.cos(a), math.sin(a)
    return [(c[0] + x * ca - y * sa, c[1] + x * sa + y * ca) for x, y in pts]


def german(d, w, h, back):
    d.rectangle((0, 0, w, h), fill=RED_DE)
    c, r = (w / 2, h / 2), h * 0.375
    d.ellipse((c[0] - r, c[1] - r, c[0] + r, c[1] + r), fill=WHITE)
    s = h / 10
    for y, row in enumerate(("10111", "10100", "11111", "00101", "11101")):
        for x, on in enumerate(row):
            if on == "1":
                e = s * 0.02  # closes the seams between the squares
                q = [(x - 2.5) * s - e, (y - 2.5) * s - e, (x - 1.5) * s + e, (y - 1.5) * s + e]
                d.polygon(turned([(q[0], q[1]), (q[2], q[1]), (q[2], q[3]), (q[0], q[3])], c, math.pi / 4), fill=BLACK)


def german_cross(d, w, h, back):
    d.rectangle((0, 0, w, h), fill=(74, 80, 70))
    x, y, a = w / 2, h / 2, h * 0.36
    for half, reach, col in ((0.155, 1.0, WHITE), (0.095, 1.0, BLACK)):
        t = h * half
        d.rectangle((x - a * reach, y - t, x + a * reach, y + t), fill=col)
        d.rectangle((x - t, y - a * reach, x + t, y + a * reach), fill=col)
    d.rectangle((x - h * 0.095, y - h * 0.095, x + h * 0.095, y + h * 0.095), fill=BLACK)


def soviet(d, w, h, back):
    d.rectangle((0, 0, w, h), fill=RED_SU)
    side = h * 0.29
    ox, oy = h / 3 - side / 2, h * 0.245
    P = lambda x, y: (ox + x * side, oy + y * side)
    # The sickle: between two circles, from the point at the top round to the handle
    co, ro, ci, ri = (0.47, 0.46), 0.45, (0.385, 0.40), 0.40
    outer, inner = [], []
    for k in range(121):
        a = math.radians(-90 + 225 * k / 120)  # clockwise on the page
        u = (math.cos(a), math.sin(a))
        o = (co[0] + ro * u[0], co[1] + ro * u[1])
        m = (co[0] - ci[0], co[1] - ci[1])  # the same ray meets the inner circle here
        b = m[0] * u[0] + m[1] * u[1]
        t = -b + math.sqrt(max(0.0, b * b - (m[0] ** 2 + m[1] ** 2 - ri ** 2)))
        t = min(t, ro)
        outer.append(P(*o)); inner.append(P(co[0] + t * u[0], co[1] + t * u[1]))
    d.polygon(outer + inner[::-1], fill=GOLD)
    d.polygon([P(*p) for p in turned([(-0.05, -0.045), (0.09, -0.032), (0.09, 0.032), (-0.05, 0.045)], (0.13, 0.80), math.radians(135))], fill=GOLD)
    d.polygon([P(*p) for p in turned([(0.0, -0.062), (0.17, -0.072), (0.17, 0.072), (0.0, 0.062)], (0.105, 0.835), math.radians(135))], fill=GOLD)
    # The hammer
    d.polygon([P(*p) for p in turned([(0.0, -0.052), (0.93, -0.052), (0.93, 0.052), (0.0, 0.052)], (0.30, 0.30), math.radians(45))], fill=GOLD)
    d.polygon([P(*p) for p in turned([(-0.09, -0.235), (0.09, -0.235), (0.09, 0.15), (0.0, 0.235), (-0.09, 0.15)], (0.30, 0.30), math.radians(45))], fill=GOLD)
    # The star: red, edged in gold
    c, r = (h / 3, h * 0.155), h * 0.073
    for k, col in ((1.0, GOLD), (0.62, RED_SU)):
        d.polygon([(c[0] + math.sin(i * math.pi / 5) * r * k * (1 if i % 2 == 0 else 0.382),
                    c[1] - math.cos(i * math.pi / 5) * r * k * (1 if i % 2 == 0 else 0.382)) for i in range(10)], fill=col)


def neutral(d, w, h, back):
    d.rectangle((0, 0, w, h), fill=(181, 176, 163))


def cloth(im, seed):
    """Bunting that has been out in the weather: weave, worn patches, seams, dirt low on the fly."""
    a = np.asarray(im).astype(np.float32) / 255
    h, w = a.shape[:2]
    rng = np.random.default_rng(seed)
    blot = np.zeros((h, w), np.float32)
    for cells, amp in ((5, 0.55), (13, 0.45)):
        n = Image.fromarray((rng.random((cells, cells * 2)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        blot += (np.asarray(n) / 255 - 0.5) * amp
    y, x = np.mgrid[0:h, 0:w]
    k = 1 + blot * 0.16 + ((x + y) % 2) * 0.03 + rng.normal(0, 0.018, (h, w))
    k -= np.clip(y / h - 0.55, 0, 1) * 0.35 * (0.3 + 0.7 * x / w)
    edge = (x < 14) | (x > w - 8) | (y < 6) | (y > h - 7)
    k[edge] *= 0.86
    a *= k[..., None]
    a = a * 0.94 + a.mean(2, keepdims=True) * 0.06
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))


def main():
    os.makedirs(OUT, exist_ok=True)
    for i, (draw, ratio) in enumerate(((german, 5 / 3), (german_cross, 5 / 3), (soviet, 2.0), (neutral, 5 / 3))):
        w = round(H * ratio)
        im = Image.new("RGB", (w * SS, H * SS))
        draw(ImageDraw.Draw(im), w * SS, H * SS, False)
        flat = im.resize((w, H), Image.LANCZOS)
        cloth(flat, 40 + i).save(os.path.join(OUT, draw.__name__ + ".png"))
        # The back, drawn in the same hoist-first coordinates: only the emblem is mirrored in place
        back = im
        if draw is soviet:
            box = (0, 0, round(H * SS * 2 / 3), H * SS)
            back = im.copy(); back.paste(im.crop(box).transpose(Image.FLIP_LEFT_RIGHT), box)
        else:
            back = im.transpose(Image.FLIP_LEFT_RIGHT)
        cloth(back.resize((w, H), Image.LANCZOS), 40 + i).save(os.path.join(OUT, draw.__name__ + "_back.png"))


if __name__ == "__main__":
    main()
