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


def leaf(d, x, y, a, L, w, g, hue=(1.0, 1.0, 0.9)):
    """A pointed leaf from (x, y) in direction a; one half lighter than the other."""
    ca, sa = math.cos(a), math.sin(a)
    prof = [(0, 0), (0.18, 0.72), (0.42, 1.0), (0.7, 0.66), (1, 0)]
    for s, k in ((1, 1.0), (-1, 0.82)):
        pts = [(x + ca * L * t - sa * w * s * h, y + sa * L * t + ca * w * s * h) for t, h in prof]
        c = int(max(0, min(255, g * k)))
        d.polygon(pts, fill=tuple(int(c * h) for h in hue) + (255,))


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


def pine(name, seed):
    """Pine: round tufts of long needles at the ends of short twigs, scattered, never one big fan."""
    r = random.Random(seed)
    S = N * SS
    im = Image.new("RGBA", (S, S), (150, 150, 135, 0))
    for layer in range(3):
        d = ImageDraw.Draw(im)
        for i in range(15):
            a, q = r.uniform(0, math.tau), math.sqrt(r.random()) * 0.38 * S
            x, y = S / 2 + math.cos(a) * q, S / 2 + math.sin(a) * q * 0.85
            back = r.uniform(0.2, 2.9)
            d.line([(x, y), (x + math.cos(back) * 150, y + math.sin(back) * 110)], fill=(82, 62, 44, 255), width=11)
            for k in range(74):
                na = r.uniform(0, math.tau)
                ln = SS * r.uniform(20, 38) * (1.0 if math.sin(na) < 0.3 else 0.62)
                g = int(max(40, min(250, 108 + layer * 36 + r.uniform(-24, 24) - math.sin(na) * 26)))
                d.line([(x, y), (x + math.cos(na) * ln, y + math.sin(na) * ln)], fill=(g, g, int(g * 0.9), 255), width=6)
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
    if name not in ("card_reeds", "card_grass", "card_wheat", "card_hay", "card_weeds_white", "card_weeds_mixed", "card_sunflower", "card_potato", "card_cabbage"):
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


def grass(name, seed):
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
    finish(im, name)


def wheat(name, seed):
    """A strip of standing wheat: stalks across the whole width, ears nearly level at the top."""
    r = random.Random(seed)
    S = N * SS
    im = Image.new("RGBA", (S, S), (150, 150, 135, 0))
    for layer in range(3):
        d = ImageDraw.Draw(im)
        for i in range(26):
            x = (i + r.uniform(0.1, 0.9)) / 26 * S
            L = S * (r.uniform(0.7, 0.86) + layer * 0.03)
            bend = r.uniform(-0.08, 0.08) * S
            g = (0.62 + layer * 0.15) * r.uniform(0.88, 1.08)
            pts = [(x + bend * (k / 12) ** 2, S - L * k / 12) for k in range(13)]
            for k, (a, b) in enumerate(zip(pts, pts[1:])):
                c = int(min(255, 255 * g * (0.55 + 0.35 * k / 12)))
                d.line([a, b], fill=(c, c, int(c * 0.84), 255), width=13)
            if i % 2 == 0:  # a dry leaf folded over
                q, s = pts[r.randrange(4, 9)], r.choice((-1, 1))
                c = int(200 * g)
                d.polygon([q, (q[0] + s * 50, q[1] - 70), (q[0] + s * 105, q[1] + 10), (q[0] + s * 48, q[1] - 45)], fill=(c, c, int(c * 0.82), 255))
            nod = r.uniform(-34, 34)
            top = pts[-1]
            for k in range(13):
                t = k / 12
                ex, ey = top[0] + nod * t * t, top[1] - 118 * t + abs(nod) * 0.8 * t * t
                c = int(min(255, 262 * g * r.uniform(0.9, 1.06)))
                w = 15 * (1 - 0.5 * t)
                for s in (-1, 1):
                    d.ellipse([ex + s * w * 0.7 - 11, ey - 15, ex + s * w * 0.7 + 11, ey + 15], fill=(c, int(c * 0.96), int(c * 0.8), 255))
                    if k % 2:
                        d.line([(ex, ey), (ex + s * 30 + nod * 0.5, ey - 78)], fill=(c, c, int(c * 0.82), 255), width=5)
    finish(im, name)


def hay(name, seed):
    """Grass gone to seed: fewer, taller stems with loose feathery heads over a low green base."""
    r = random.Random(seed)
    S = N * SS
    im = Image.new("RGBA", (S, S), (150, 150, 135, 0))
    d = ImageDraw.Draw(im)
    for i in range(70):
        tall = i > 34
        x = r.uniform(0.1, 0.9) * S
        L = S * (r.uniform(0.6, 0.93) if tall else r.uniform(0.25, 0.5))
        bend = r.uniform(-0.2, 0.2) * L + (x - S / 2) * 0.2
        g = r.uniform(0.75, 1.0)
        pts = [(x + bend * (k / 12) ** 2, S - L * k / 12) for k in range(13)]
        for k, (a, b) in enumerate(zip(pts, pts[1:])):
            c = int(255 * g * (0.55 + 0.4 * k / 12))
            d.line([a, b], fill=(c, c, int(c * 0.86), 255), width=9 if tall else int(15 - k))
        if tall:
            e = pts[-1]
            for k in range(26):
                t = r.random()
                q = (e[0] - bend * 0.12 * t + r.gauss(0, 13), e[1] + 130 * t)
                c = int(235 * g * r.uniform(0.85, 1.08))
                d.ellipse([q[0] - 8, q[1] - 14, q[0] + 8, q[1] + 14], fill=(min(255, c), int(c * 0.92), int(c * 0.76), 255))
    finish(im, name)


def weeds(name, seed, flowers):
    """The unmown strip beside a road or a field, in its own colours. flowers: [colour, how many, size, flat head]."""
    r = random.Random(seed)
    S = N * SS
    im = Image.new("RGBA", (S, S), (86, 96, 48, 0))
    d = ImageDraw.Draw(im)
    for i in range(120):
        x = r.uniform(0.06, 0.94) * S
        L = S * r.uniform(0.25, 0.8) * (1 - 0.3 * abs(x / S - 0.5) * 2)
        bend = r.uniform(-0.25, 0.25) * L
        dry = r.random() < 0.3
        base = (150, 134, 78) if dry else (84 + r.randrange(30), 104 + r.randrange(26), 46)
        pts = [(x + bend * (k / 10) ** 2, S - L * k / 10) for k in range(11)]
        for k, (a, b) in enumerate(zip(pts, pts[1:])):
            c = tuple(int(v * (0.5 + 0.6 * k / 10)) for v in base) + (255,)
            d.line([a, b], fill=c, width=int(19 - 1.4 * k))
        if i % 4 == 0:
            for k in range(3, 9):
                leaf(d, pts[k][0], pts[k][1], r.uniform(-2.8, -0.3), 95, 24, r.uniform(84, 118), (0.78, 1.0, 0.42))
    for col, count, size, flat in flowers:
        for i in range(count):
            x = r.uniform(0.12, 0.88) * S
            y = S * r.uniform(0.06, 0.42)
            d.line([(x + r.uniform(-60, 60), S * 0.9), (x, y)], fill=(78, 94, 44, 255), width=8)
            for k in range(26 if flat else 7):
                q = (x + r.gauss(0, size * (1.0 if flat else 0.4)), y + r.gauss(0, size * (0.2 if flat else 0.35)))
                w = size * (0.17 if flat else 0.5)
                j = r.uniform(0.82, 1.05)
                d.ellipse([q[0] - w, q[1] - w, q[0] + w, q[1] + w], fill=tuple(min(255, int(v * j)) for v in col) + (255,))
    finish(im, name)



def bed_plant(name, seed, kind):
    """One plant of a kitchen garden, in its own colours: potato, cabbage or sunflower."""
    r = random.Random(seed)
    S = N * SS
    im = Image.new("RGBA", (S, S), (70, 88, 40, 0))
    d = ImageDraw.Draw(im)
    if kind == "sunflower":
        for i in range(3):
            x = S * (0.26 + i * 0.24) + r.uniform(-40, 40)
            top = S * r.uniform(0.12, 0.26)
            d.line([(x, S), (x + 18, top)], fill=(92, 104, 48, 255), width=24)
            for k in range(7):
                y = S - (S - top) * (0.16 + k * 0.11)
                a = -0.25 + r.uniform(-0.3, 0.2)
                leaf(d, x, y, a if k % 2 else math.pi - a, 300 * (1.1 - k * 0.07), 92, r.uniform(84, 122), (0.76, 1.0, 0.42))
            for q in range(26):
                leaf(d, x + 20, top, q / 26 * math.tau, 128, 24, r.uniform(200, 232), (1.0, 0.76, 0.12))
            d.ellipse([x - 42, top - 62, x + 82, top + 62], fill=(66, 42, 24, 255))
    else:
        big = kind == "cabbage"
        for layer in range(4):
            for i in range(12 if big else 26):
                a = -math.pi / 2 + r.uniform(-1.45, 1.45)
                L = S * r.uniform(0.3, 0.47) * (1.0 - layer * (0.17 if big else 0.08))
                x, y = S * 0.5 + r.uniform(-60, 60), S * 0.97
                g = r.uniform(74, 100) + layer * 17
                if big:
                    for w, k in ((230, 0.8), (190, 1.0)):
                        leaf(d, x, y, a, L * (1.0 if w == 230 else 0.94), w, g * k, (0.78, 1.0, 0.66))
                    d.line([(x, y), (x + math.cos(a) * L * 0.8, y + math.sin(a) * L * 0.8)], fill=(150, 168, 118, 255), width=12)
                else:
                    ex, ey = x + math.cos(a) * L, y + math.sin(a) * L * 1.35
                    d.line([(x, y), (ex, ey)], fill=(84, 100, 46, 255), width=13)
                    for k in range(7):
                        t = 0.35 + k * 0.1
                        leaf(d, x + (ex - x) * t, y + (ey - y) * t, a + (1.0 if k % 2 else -1.0) * 0.95, 185, 62, g + r.uniform(-10, 14), (0.72, 1.0, 0.44))
                    leaf(d, ex, ey, a, 170, 60, g + 14, (0.72, 1.0, 0.44))
            if kind == "potato" and layer == 3:
                for i in range(7):
                    x, y = S * r.uniform(0.25, 0.75), S * r.uniform(0.2, 0.45)
                    for q in range(5):
                        leaf(d, x, y, q / 5 * math.tau, 38, 18, 225, (1.0, 0.96, 1.0))
    finish(im, name)


wheat("card_wheat", 7)
hay("card_hay", 8)
weeds("card_weeds_white", 9, [((226, 226, 206), 7, 62, True)])
weeds("card_weeds_mixed", 10, [((176, 40, 26), 4, 40, False), ((74, 92, 168), 6, 28, False), ((206, 172, 52), 5, 34, True)])
grass("card_grass", 6)
card("card_broadleaf", 1, 27, 9, 9, 60)
card("card_birch", 2, 17, 7, 8, 62)
card("card_willow", 3, 40, 4, 9, 60, droop=0.9)
needles("card_needles", 4)
pine("card_pine", 11)
reeds("card_reeds", 5, True)
bed_plant("card_potato", 12, "potato")
bed_plant("card_cabbage", 13, "cabbage")
bed_plant("card_sunflower", 14, "sunflower")
