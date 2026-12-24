"""Draws the leaf cards the trees and bushes are made of (assets/textures/foliage/card_*.png).
Nearly white leaves on a clear ground: the game multiplies them by each tree's own colour.
Run with a Python that has Pillow and numpy."""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures", "foliage")
N, SS = 512, 3


def leaf(d, x, y, a, L, w, g, vein=True):
    """A pointed leaf from (x, y) in direction a; one half lighter than the other."""
    ca, sa = math.cos(a), math.sin(a)
    prof = [(0, 0), (0.18, 0.72), (0.42, 1.0), (0.7, 0.66), (1, 0)]
    for s, k in ((1, 1.0), (-1, 0.82)):
        pts = [(x + ca * L * t - sa * w * s * h, y + sa * L * t + ca * w * s * h) for t, h in prof]
        c = int(max(0, min(255, g * k)))
        d.polygon(pts, fill=(c, c, int(c * 0.9), 255))


def twig(d, x, y, a, L, w, bend, col=(74, 62, 48, 255)):
    pts = [(x, y)]
    n = 14
    for i in range(n):
        a += bend / n
        x += math.cos(a) * L / n
        y += math.sin(a) * L / n
        pts.append((x, y))
    for i in range(n):
        d.line([pts[i], pts[i + 1]], fill=col, width=max(1, int(w * (1 - i / n * 0.7))))
    return pts


def card(name, seed, leaf_l, leaf_w, twigs, per, droop=0.0, spread=1.25, upright=1.0):
    r = random.Random(seed)
    S = N * SS
    im = Image.new("RGBA", (S, S), (150, 150, 135, 0))
    # Three layers, back to front, each lighter.
    for layer in range(3):
        d = ImageDraw.Draw(im)
        for t in range(twigs):
            a = -math.pi / 2 + (t / max(1, twigs - 1) - 0.5) * 2 * spread * upright + r.uniform(-0.2, 0.2)
            L = S * r.uniform(0.3, 0.47)
            pts = twig(d, S * 0.5 + r.uniform(-0.09, 0.09) * S, S * r.uniform(0.5, 0.62) if upright else S * r.uniform(0.05, 0.3), a, L, 9, r.uniform(-0.5, 0.5) + droop * (1 if math.cos(a) > 0 else -1))
            for i in range(per):
                q = pts[r.randrange(2, len(pts))]
                la = r.uniform(0, math.tau) if not droop else math.pi / 2 + r.uniform(-0.55, 0.55)
                k = r.uniform(0.7, 1.2)
                off = S * 0.035
                g = 118 + layer * 38 + r.uniform(-24, 28) - (q[1] / S - 0.4) * 60
                leaf(d, q[0] + r.uniform(-off, off), q[1] + r.uniform(-off, off), la, leaf_l * SS * k, leaf_w * SS * k, g)
    finish(im, name)


def needles(name, seed):
    r = random.Random(seed)
    S = N * SS
    im = Image.new("RGBA", (S, S), (150, 150, 135, 0))
    for layer in range(3):
        d = ImageDraw.Draw(im)
        for t in range(11):
            a = -math.pi / 2 + (t / 10 - 0.5) * 2.5 + r.uniform(-0.1, 0.1)
            pts = twig(d, S * 0.5, S * 0.86, a, S * r.uniform(0.5, 0.74), 10, r.uniform(-0.3, 0.3))
            for i in range(1, len(pts)):
                p0, p1 = pts[i - 1], pts[i]
                ta = math.atan2(p1[1] - p0[1], p1[0] - p0[0])
                for k in range(26):
                    f = r.random()
                    x, y = p0[0] + (p1[0] - p0[0]) * f, p0[1] + (p1[1] - p0[1]) * f
                    na = ta + r.choice((-1, 1)) * r.uniform(0.45, 1.05)
                    ln = SS * r.uniform(15, 27)
                    g = int(max(40, min(250, 104 + layer * 40 + r.uniform(-24, 30))))
                    d.line([(x, y), (x + math.cos(na) * ln, y + math.sin(na) * ln)], fill=(g, g, int(g * 0.92), 255), width=5)
    finish(im, name)


def reeds(name, seed, head):
    r = random.Random(seed)
    S = N * SS
    im = Image.new("RGBA", (S, S), (150, 140, 100, 0))
    d = ImageDraw.Draw(im)
    for i in range(46):
        x = r.uniform(0.08, 0.92) * S
        top = r.uniform(0.04, 0.45) * S
        lean = r.uniform(-0.09, 0.09) * S
        g = r.uniform(0.62, 1.0)
        c = (int(196 * g), int(200 * g), int(140 * g), 255)
        w = r.uniform(4, 8) * SS / 3
        pts = [(x + lean * t * t, S - (S - top) * t) for t in [k / 10 for k in range(11)]]
        for a, b in zip(pts, pts[1:]):
            d.line([a, b], fill=c, width=int(w * 2))
        if head and i % 2 == 0:
            e = pts[-1]
            for k in range(40):
                q = (e[0] + r.gauss(0, 9 * SS / 3) + lean * 0.05, e[1] + r.uniform(-4, 70) * SS / 3)
                hg = int(r.uniform(110, 165))
                d.ellipse([q[0] - 7, q[1] - 12, q[0] + 7, q[1] + 12], fill=(hg, int(hg * 0.8), int(hg * 0.6), 255))
    finish(im, name)


def finish(im, name):
    if name not in ("card_reeds", "card_grass", "card_wheat"):
        im = im.crop(im.getchannel("A").getbbox()).resize((N * SS - 24, N * SS - 24), Image.LANCZOS)
        full = Image.new("RGBA", (N * SS, N * SS), (150, 150, 135, 0))
        full.paste(im, (12, 12))
        im = full
    im = im.resize((N, N), Image.LANCZOS)
    a = np.asarray(im).astype(float)
    al = a[..., 3]
    # Spread the leaf colour into the clear pixels so far mip levels do not go dark at the rims.
    rgb = a[..., :3] * (al[..., None] > 40)
    w = (al > 40).astype(float)
    for s in (2, 4, 8, 16, 32, 64):
        bl = [np.asarray(Image.fromarray(np.uint8(rgb[..., i] * (al > 40))).filter(ImageFilter.GaussianBlur(s))).astype(float) for i in range(3)]
        bw = np.asarray(Image.fromarray(np.uint8((al > 40) * 255)).filter(ImageFilter.GaussianBlur(s))).astype(float) / 255
        m = (w == 0) & (bw > 0.02)
        for i in range(3):
            rgb[..., i][m] = np.clip(bl[i][m] / bw[m], 0, 255)
        w[m] = 1
    rgb[w == 0] = 130
    Image.fromarray(np.uint8(np.dstack([rgb, al]))).save(os.path.join(OUT, name + ".png"))


def grass(name, seed, ears=False):
    r = random.Random(seed)
    S = N * SS
    im = Image.new("RGBA", (S, S), (150, 150, 135, 0))
    d = ImageDraw.Draw(im)
    for i in range(95):
        x = r.uniform(0.1, 0.9) * S
        L = S * r.uniform(0.35, 0.97) * (1 - 0.35 * abs(x / S - 0.5) * 2)
        bend = r.uniform(-0.3, 0.3) * L + (x - S / 2) * 0.25
        w = r.uniform(5, 10)
        g = r.uniform(0.72, 1.0)
        prev = None
        for k in range(13):
            t = k / 12
            q = (x + bend * t * t, S - L * t, w * (1 - t ** 1.6) + 1)
            if prev:
                c = int(255 * g * (0.62 + 0.38 * t))
                d.polygon([(prev[0] - prev[2], prev[1]), (prev[0] + prev[2], prev[1]), (q[0] + q[2], q[1]), (q[0] - q[2], q[1])], fill=(c, c, int(c * 0.88), 255))
            prev = q
        if ears:
            for k in range(16):
                t = 1 - k * 0.011
                ex, ey = x + bend * t * t, S - L * t
                c = int(255 * g)
                for s in (-1, 1):
                    d.ellipse([ex + s * 9 - 9, ey - 13, ex + s * 9 + 9, ey + 13], fill=(c, int(c * 0.95), int(c * 0.8), 255))
                    d.line([(ex, ey), (ex + s * 34, ey - 62)], fill=(c, c, int(c * 0.8), 255), width=4)
    finish(im, name)


grass("card_wheat", 7, True)
grass("card_grass", 6)
card("card_broadleaf", 1, 27, 9, 9, 60)
card("card_birch", 2, 17, 7, 8, 62)
card("card_willow", 3, 40, 4, 9, 60, droop=0.9)
needles("card_needles", 4)
reeds("card_reeds", 5, True)
