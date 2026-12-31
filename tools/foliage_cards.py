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


def finish(im, name, n=N):
    if name not in ("card_reeds", "card_grass", "card_wheat", "card_hay", "card_weeds_white", "card_weeds_mixed", "card_sunflower", "card_potato", "card_cabbage"):
        im = im.crop(im.getchannel("A").getbbox()).resize((N * SS - 24, N * SS - 24), Image.LANCZOS)
        full = Image.new("RGBA", (N * SS, N * SS), (150, 150, 135, 0))
        full.paste(im, (12, 12))
        im = full
    im = im.resize((n, n), Image.LANCZOS)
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
    """A strip of standing wheat, a metre wide: thin stalks, and ears of single grains in two rows with
    hair-thin beards. An ear drawn as one blob looked like a paper hand from close by."""
    r = random.Random(seed)
    n = 1024
    S = n * SS
    im = Image.new("RGBA", (S, S), (150, 150, 135, 0))
    for layer in range(4):
        d = ImageDraw.Draw(im)
        for i in range(34):
            x = (i + r.uniform(0.05, 0.95)) / 34 * S
            L = S * (r.uniform(0.70, 0.87) + layer * 0.018)
            bend = r.uniform(-0.07, 0.07) * S
            g = (0.50 + layer * 0.145) * r.uniform(0.86, 1.08)
            warm = r.uniform(0.70, 0.84)
            pts = [(x + bend * (k / 16) ** 2, S - L * k / 16) for k in range(17)]
            for k, (p, q) in enumerate(zip(pts, pts[1:])):
                c = 240 * g * (0.50 + 0.40 * k / 16)
                w = 13 - 0.35 * k
                d.line([p, q], fill=(int(c), int(c * 0.97), int(c * warm), 255), width=int(w))
                d.line([(p[0] - w * 0.25, p[1]), (q[0] - w * 0.25, q[1])], fill=(int(c * 1.13), int(c * 1.1), int(c * warm * 1.1), 255), width=4)
            if i % 3 == 0:  # a dry leaf, curling down
                q, side = pts[r.randrange(5, 11)], r.choice((-1, 1))
                ln, c = S * r.uniform(0.05, 0.085), 205 * g
                arc = [(q[0] + side * ln * t, q[1] - ln * (1.5 * t - 2.1 * t * t), 9 * (1 - t) + 1) for t in [k / 9 for k in range(10)]]
                for p, e in zip(arc, arc[1:]):
                    d.line([p[:2], e[:2]], fill=(int(c), int(c * 0.95), int(c * 0.72), 255), width=int(p[2] * 2))
            top, long = pts[-1], S * r.uniform(0.075, 0.105)
            nod = r.uniform(-0.55, 0.55)
            spine = [(top[0] + math.sin(nod * t) * long * t, top[1] - math.cos(nod * t) * long * t, nod * t * 1.6) for t in [k / 10 for k in range(11)]]
            for k in range(11):  # beards first, behind the grains
                x0, y0, a = spine[k]
                for side in (-1, 1):
                    b = a + side * r.uniform(0.10, 0.34)
                    ln = long * r.uniform(0.55, 0.95)
                    c = 235 * g * r.uniform(0.9, 1.1)
                    d.line([(x0, y0), (x0 + math.sin(b) * ln, y0 - math.cos(b) * ln)], fill=(int(min(c, 255)), int(min(c, 255) * 0.95), int(min(c, 255) * 0.74), 255), width=4)
            for k in range(11):
                x0, y0, a = spine[k]
                fat = (15 if 1 < k < 8 else 11) * (S / 3072)
                for side in (-1, 1):
                    b = a + side * 0.42
                    gx, gy = x0 + side * fat * 0.75, y0
                    ln = long * 0.135
                    c = min(250, 252 * g * r.uniform(0.86, 1.08) * (1.0 if side < 0 else 0.84))
                    tip = (gx + math.sin(b) * ln, gy - math.cos(b) * ln)
                    foot = (gx - math.sin(b) * ln * 0.45, gy + math.cos(b) * ln * 0.45)
                    nx, ny = math.cos(b) * fat * 0.62, math.sin(b) * fat * 0.62
                    d.polygon([foot, (gx - nx * 1.15, gy - ny * 1.15), tip, (gx + nx * 1.15, gy + ny * 1.15)], fill=(int(c * 0.62), int(c * 0.56), int(c * 0.40), 255))
                    d.polygon([foot, (gx - nx, gy - ny), tip, (gx + nx * 0.7, gy + ny * 0.7)], fill=(int(c), int(c * 0.92), int(c * 0.69), 255))
    finish(im, name, n)


def broad_leaf(d, r, x, y, a, L, W, col, dark=0.55, ruffle=0.05, veins=6):
    """A round leaf with a wavy rim, darker towards the stalk and the rim, with pale veins."""
    ca, sa = math.cos(a), math.sin(a)
    n, ph = 26, r.uniform(0, 6.28)
    rim = []
    for i in range(n * 2):
        t = i / (n * 2 - 1) * 2
        s = 1 if t <= 1 else -1
        u = t if t <= 1 else 2 - t
        w = W * math.sin(math.pi * min(1, u ** 0.72)) ** 0.75 * (1 + ruffle * math.sin(i * 1.9 + ph) + ruffle * 0.6 * math.sin(i * 0.8 + ph))
        rim.append((L * u * (1 + ruffle * 0.3 * math.sin(i * 1.3 + ph)), s * w))
    put = lambda u, v: (x + ca * u - sa * v, y + sa * u + ca * v)  # noqa: E731
    cu = L * 0.55
    for k in range(9):
        f = 1 - k / 9 * 0.92
        lit = dark + (1 - dark) * min(1.0, k / 3.5) if k < 5 else 1.0 + 0.02 * (k - 4)
        for half, m in ((1, 1.05), (-1, 0.86)):
            pts = [(cu + (u - cu) * f, v * f) for u, v in rim if v * half > 0]
            pts = [put(cu - cu * f, 0)] + [put(*q) for q in (pts if half > 0 else pts[::-1])] + [put(cu + (L * 0.99 - cu) * f, 0)]
            if len(pts) > 2:
                d.polygon(pts, fill=tuple(int(min(255, c * lit * m)) for c in col) + (255,))
    pale = tuple(int(min(255, c * 1.32 + 14)) for c in col) + (255,)
    d.line([put(0, 0), put(L * 0.93, 0)], fill=pale, width=max(3, int(W * 0.045)))
    for i in range(veins):
        u = L * (0.12 + 0.70 * i / veins)
        for side in (-1, 1):
            v = W * 0.80 * math.sin(math.pi * min(1, (u / L + 0.12) ** 0.72)) ** 0.75
            d.line([put(u, 0), put(u + L * 0.09, side * v * 0.55), put(u + L * 0.13, side * v * 0.92)], fill=tuple(int(min(255, c * 1.14 + 6)) for c in col) + (255,), width=max(2, int(W * 0.018)))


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
        # All of it grows out of the middle and leans outwards: a clump, not a strip cut off along the ground.
        root = S * 0.5 + (x - S * 0.5) * 0.42
        pts = [(root + (x - root) * math.sin(k / 10 * math.pi / 2) + bend * (k / 10) ** 2, S - L * k / 10) for k in range(11)]
        for k, (a, b) in enumerate(zip(pts, pts[1:])):
            c = tuple(int(v * (0.5 + 0.6 * k / 10)) for v in base) + (255,)
            d.line([a, b], fill=c, width=int(19 - 1.4 * k))
        if i % 4 == 0:
            for k in range(3, 9):
                leaf(d, pts[k][0], pts[k][1], r.uniform(-2.8, -0.3), 95, 24, r.uniform(84, 118), (0.78, 1.0, 0.42))
    # Leaves close to the ground: without them the clump stands on a row of spikes.
    for i in range(150):
        u = max(-1.0, min(1.0, r.gauss(0, 0.42)))
        x = S * (0.5 + 0.42 * u)
        y = S * (1 - r.uniform(0.0, 0.10) - 0.17 * abs(u) ** 1.5)
        leaf(d, x, y, r.uniform(-2.7, -0.45), r.uniform(80, 170), r.uniform(16, 34), r.uniform(58, 100), (0.80, 1.0, 0.44))
    for col, count, size, flat in flowers:
        for i in range(count):
            x = r.uniform(0.12, 0.88) * S
            y = S * r.uniform(0.06, 0.42)
            d.line([(S * 0.5 + (x - S * 0.5) * 0.5, S * 0.93), (x, y)], fill=(78, 94, 44, 255), width=8)
            if flat:  # an umbel: rays from one point, a small domed head of florets at the end of each
                foot = (x, y + size * 0.75)
                for k in range(13):
                    u = (k / 12 - 0.5) * 2
                    q = (x + u * size * 1.15 + r.gauss(0, 4), y + u * u * size * 0.34 + r.gauss(0, 5))
                    d.line([foot, q], fill=(92, 106, 56, 255), width=5)
                    for _ in range(9):
                        w = size * 0.075
                        e = (q[0] + r.gauss(0, size * 0.10), q[1] + r.gauss(0, size * 0.05))
                        j = r.uniform(0.52, 0.80)
                        d.ellipse([e[0] - w, e[1] - w, e[0] + w, e[1] + w], fill=tuple(int(v * j) for v in col) + (255,))
                continue
            for k in range(7):
                q = (x + r.gauss(0, size * 0.4), y + r.gauss(0, size * 0.35))
                w = size * 0.5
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
        if big:  # outer leaves lying open, the inner ones closed round the head
            for i in range(9):
                t = i / 8 * 2 - 1
                t = t * (1 if i % 2 else -1)
                broad_leaf(d, r, S * 0.5 + t * 60, S * 0.97, -math.pi / 2 + t * 1.32, S * r.uniform(0.40, 0.47), S * r.uniform(0.15, 0.18), [c * r.uniform(0.80, 0.98) for c in (86, 112, 78)], 0.5, 0.07)
            for i in range(6):
                t = (i / 5 * 2 - 1) * (1 if i % 2 else -1)
                broad_leaf(d, r, S * 0.5 + t * 110, S * 0.95, -math.pi / 2 + t * 0.62, S * r.uniform(0.34, 0.40), S * 0.145, [c * r.uniform(0.92, 1.08) for c in (106, 134, 92)], 0.52, 0.05)
            for i in range(4):
                t = (-0.6, 0.6, -0.15, 0.2)[i]
                broad_leaf(d, r, S * 0.5 + t * 120, S * 0.93, -math.pi / 2 + t * 0.35, S * (0.33 - 0.02 * i), S * 0.15, (132 + i * 5, 158 + i * 5, 110 + i * 4), 0.55, 0.025)
        for layer in range(0 if big else 5):
            for i in range(24):
                a = -math.pi / 2 + r.uniform(-1.45, 1.45)
                L = S * r.uniform(0.28, 0.47) * (1.0 - layer * 0.08)
                x, y = S * 0.5 + r.uniform(-60, 60), S * 0.97
                g = r.uniform(0.60, 0.82) + layer * 0.12
                ex, ey = x + math.cos(a) * L, y + math.sin(a) * L * 1.35
                d.line([(x, y), (ex, ey)], fill=(70, 84, 40, 255), width=9)
                for k in range(7):
                    t = 0.35 + k * 0.1
                    broad_leaf(d, r, x + (ex - x) * t, y + (ey - y) * t, a + (1.0 if k % 2 else -1.0) * 0.95, r.uniform(105, 140), 40, [c * g * r.uniform(0.9, 1.1) for c in (74, 100, 46)], 0.6, 0.03, 3)
                broad_leaf(d, r, ex, ey, a, 135, 48, [c * g * 1.06 for c in (74, 100, 46)], 0.6, 0.03, 3)
            if kind == "potato" and layer == 3:
                for i in range(7):
                    x, y = S * r.uniform(0.32, 0.68), S * r.uniform(0.36, 0.52)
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
