"""The printed camouflage of 1941, drawn by us after the description of the originals: python tools/camo_cloth.py

Writes assets/textures/soldiers/camo.png, one square of cloth that repeats:
  red    amoeba, the Soviet print of 1938: large lobed blots, dark brown on a green ground (0 ground, 1 blot)
  green  Splittermuster 31, the German shelter quarter: 0 tan, 0.5 brown, 1 green, in hard shards
  blue   the fine green strokes ("rain") printed over the splinter
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N, S = 1024, 2  # drawn twice as large, then reduced
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets/textures/soldiers/camo.png')
rng = np.random.default_rng(1938)


def tiled(shapes, draw):
    m = N * S
    im = Image.new('L', (m, m), 0)
    d = ImageDraw.Draw(im)
    for value, pts in shapes:
        for ox in (-m, 0, m):
            for oy in (-m, 0, m):
                draw(d, [(x * m + ox, y * m + oy) for x, y in pts], value)
    return im


def amoeba():
    shapes, at = [], []
    while len(at) < 9:  # blots keep their distance
        p = rng.random(2)
        if all(np.hypot(*((p - q + 0.5) % 1 - 0.5)) > 0.27 for q in at):
            at.append(p)
    for p in at:
        a = np.linspace(0, 2 * np.pi, 160, endpoint=False)
        r = 0.098 + 0.0 * a
        for k, w in ((2, 0.030), (3, 0.034), (5, 0.020), (7, 0.010)):
            r = r + w * np.sin(k * a + rng.random() * 6.28) * rng.uniform(0.7, 1.2)
        t = rng.random() * 3.14
        x, y = np.cos(a) * r * 1.35, np.sin(a) * r * 0.85
        shapes.append((255, list(zip(p[0] + x * np.cos(t) - y * np.sin(t), p[1] + x * np.sin(t) + y * np.cos(t)))))
    return tiled(shapes, lambda d, q, v: d.polygon(q, fill=v))


def splinter():
    shapes = []
    for value, count in ((128, 15), (255, 17)):  # brown first, green over it
        for _ in range(count):
            p, t = rng.random(2), rng.random() * 3.14
            n = rng.integers(5, 8)
            a = np.sort((np.arange(n) + rng.uniform(-0.32, 0.32, n)) * 2 * np.pi / n)
            r = rng.uniform(0.045, 0.125, n)
            x, y = np.cos(a) * r * 1.35, np.sin(a) * r * 0.8
            shapes.append((value, list(zip(p[0] + x * np.cos(t) - y * np.sin(t), p[1] + x * np.sin(t) + y * np.cos(t)))))
    return tiled(shapes, lambda d, q, v: d.polygon(q, fill=v))


def rain():
    shapes = []
    for _ in range(620):
        p, h = rng.random(2), rng.uniform(0.016, 0.045)
        shapes.append((255, [(p[0], p[1]), (p[0] + rng.uniform(-0.002, 0.002), p[1] + h)]))
    return tiled(shapes, lambda d, q, v: d.line(q, fill=v, width=4))


if __name__ == '__main__':
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    Image.merge('RGB', [f().resize((N, N), Image.LANCZOS) for f in (amoeba, splinter, rain)]).save(OUT)
