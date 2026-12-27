"""Paints the signpost of the main menu: one weathered board per direction, lettered by hand.

The letters are no font: each is a few strokes of a flat brush (STROKES), a little different every
time. The paint lies on the wood: the grain shows through it, it has gone from the raised grain, the
cracks and the edges, and the same picture gives the relief.

    python tools/sign_paint.py   ->  assets/textures/signs/<id>_col.png, <id>_nrm.png   then --import
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "signs")
W, H = 1536, 320  # a board of 1.25 x 0.26 m, point included
TIP = 190  # px of the point
SIGNS = [("smolensk", "СМОЛЕНСК", "119", 1, 7), ("minsk", "МИНСК", "212", -1, 23)]

# x 0..1, y 0 (top) .. 1 (foot of the letter)
STROKES = {
    "С": (0.78, [[(.95, .16), (.70, .01), (.32, .05), (.07, .32), (.06, .68), (.30, .95), (.68, .99), (.95, .84)]]),
    "М": (1.00, [[(.05, 1), (.10, 0)], [(.10, .02), (.50, .72)], [(.50, .72), (.90, .02)], [(.90, 0), (.95, 1)]]),
    "О": (0.86, [[(.50, .01), (.16, .16), (.04, .50), (.16, .85), (.50, .99), (.84, .85), (.96, .50), (.84, .16), (.50, .01)]]),
    "Л": (0.86, [[(.00, .97), (.18, .80), (.30, .02)], [(.28, .02), (.92, .02)], [(.90, .02), (.92, 1)]]),
    "Е": (0.68, [[(.10, 0), (.10, 1)], [(.10, .02), (.95, .02)], [(.10, .49), (.78, .47)], [(.10, .98), (.98, .98)]]),
    "Н": (0.80, [[(.08, 0), (.08, 1)], [(.92, 0), (.92, 1)], [(.08, .50), (.92, .48)]]),
    "К": (0.80, [[(.10, 0), (.10, 1)], [(.92, .01), (.14, .54)], [(.36, .42), (.98, 1)]]),
    "И": (0.84, [[(.08, 0), (.08, 1)], [(.10, .95), (.90, .05)], [(.92, 0), (.92, 1)]]),
    "1": (0.42, [[(.05, .24), (.60, .01), (.60, 1)]]),
    "2": (0.70, [[(.06, .24), (.26, .03), (.66, .02), (.90, .24), (.76, .52), (.06, .97)], [(.06, .98), (.97, .97)]]),
    "9": (0.70, [[(.92, .34), (.72, .56), (.32, .56), (.08, .32), (.28, .04), (.70, .03), (.92, .30), (.86, .66), (.60, .92), (.22, .99)]]),
}


def noise(rng, h, w, fy, fx, octaves=4):
    out, amp = np.zeros((h, w)), 1.0
    for o in range(octaves):
        gy, gx = max(2, int(fy * 2 ** o)), max(2, int(fx * 2 ** o))
        im = Image.fromarray(rng.random((gy, gx)).astype(np.float32), "F").resize((w, h), Image.BICUBIC)
        out += np.asarray(im) * amp
        amp *= 0.55
    out -= out.min()
    return out / out.max()


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bend(pts):
    """The brush rounds the corners of a long stroke (Catmull-Rom)."""
    if len(pts) < 4:
        return pts
    p = [pts[0]] + list(pts) + [pts[-1]]
    if pts[0] == pts[-1]:
        p[0], p[-1] = pts[-2], pts[1]
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = (np.array(q) for q in p[i - 1:i + 3])
        for t in np.linspace(0, 1, 12, endpoint=False):
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3)))
    return out + [pts[-1]]


def letters(rng, text, x, y, h, brush):
    """Returns how thick the paint lies, 0..1, and where the last letter ends."""
    im = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(im)
    for ch in text:
        wide, strokes = STROKES[ch]
        w = wide * h * rng.uniform(0.70, 0.76)
        dy, tall, slant = rng.uniform(-4, 4), rng.uniform(0.96, 1.04), rng.uniform(-0.03, 0.05)
        for s in strokes:
            q = [(x + px * w + (1 - py) * slant * h + rng.uniform(-1.6, 1.6), y + dy + py * h * tall + rng.uniform(-1.6, 1.6)) for px, py in s]
            q = bend(q)
            n = 0
            far = sum(np.hypot(q[i + 1][0] - q[i][0], q[i + 1][1] - q[i][1]) for i in range(len(q) - 1))
            for i in range(len(q) - 1):
                (ax, ay), (bx, by) = q[i], q[i + 1]
                k = max(1, int(np.hypot(bx - ax, by - ay) / 1.5))
                for j in range(k):
                    px, py = ax + (bx - ax) * j / k, ay + (by - ay) * j / k
                    u = n / max(1.0, far)
                    r = brush * (0.54 - 0.10 * u + 0.04 * np.sin(u * 9 + px * 0.05))
                    # a flat brush held aslant: thin one way, thick the other
                    d.polygon([(px - r, py - r * .75), (px + r * .8, py - r), (px + r, py + r * .75), (px - r * .8, py + r)], fill=int(255 - 75 * u))
                    n += 1.5
        x += w + h * rng.uniform(0.15, 0.20)
    return np.asarray(im.filter(ImageFilter.GaussianBlur(1.3)), dtype=np.float64) / 255, x


def board(name, place, km, way, seed):
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:H, 0:W]
    # --- the wood: long fibres that bend round two knots
    warp = (noise(rng, H, W, 3, 4) - .5) * 60
    for kx, ky, kr in [(rng.uniform(.2, .45) * W, rng.uniform(.6, .85) * H, 34), (rng.uniform(.6, .8) * W, rng.uniform(.12, .3) * H, 24)]:
        r2 = ((xx - kx) / 2.6) ** 2 + (yy - ky) ** 2
        warp += np.sign(yy - ky) * kr * np.exp(-r2 / (2 * kr ** 2))
    fibre = noise(rng, H * 2, W, 170, 5, 3)
    fine = noise(rng, H * 2, W, 420, 16, 2)
    row = np.clip(yy + warp + H // 2, 0, H * 2 - 1).astype(int)
    grain = 0.6 * fibre[row, xx] + 0.4 * fine[row, xx]
    grain = (grain - grain.mean()) / grain.std()
    crack = np.zeros((H, W))
    for _ in range(5):  # splits run in from the ends
        cy, left, long = rng.uniform(20, H - 20), rng.random() < .5, rng.uniform(.10, .42) * W
        line = np.abs(yy + warp * .5 - cy - 3 * np.sin(xx * .012 + cy))
        along = (xx if left else W - xx) / long
        crack = np.maximum(crack, (along < 1) * smooth(3.4 * np.clip(1.1 - along, 0, 1) + .25, 0.2, line))
    stain = noise(rng, H, W, 3, 7)
    wood = np.array([.250, .205, .158]) * (1 + .20 * np.clip(grain, -2, 2))[..., None] * (.72 + .50 * stain)[..., None]

    # --- the board's own outline (the mesh has the same), to wear its edges
    edge = np.minimum(np.minimum(yy, H - 1 - yy), xx if way > 0 else W - 1 - xx).astype(float)
    tip = (W - 1 - xx) if way > 0 else xx
    edge = np.minimum(edge, (tip - np.abs(yy - H / 2) / (H / 2) * TIP) * .64)
    rub = smooth(26, 0, edge + (noise(rng, H, W, 10, 50) - .5) * 34)

    # --- whitewash, thin; then the letters over it
    chips = noise(rng, H, W, 14, 26, 5)
    fine_chips = noise(rng, H, W, 90, 60, 3)
    dry = .5 * chips + .28 * fine_chips - .085 * grain
    white = smooth(.60, .44, dry) * (1 - rub) * (1 - crack)
    big, x1 = letters(np.random.default_rng(seed + 1), place, 0, 0, 142, 25)
    rng_l = np.random.default_rng(seed + 1)
    num_w = sum(STROKES[c][0] * 142 * .73 + 25 for c in km)
    free = W - TIP * 1.0 - 70
    gap = 84
    start = (135 if way > 0 else TIP + 30) + max(0, (free - x1 - gap - num_w) / 2)
    ink, x2 = letters(rng_l, place, start, 88, 142, 25)
    ink2, _ = letters(rng_l, km, x2 + gap - 25, 90, 138, 25)
    ink = np.maximum(ink, ink2)
    streak = noise(rng, H, W, 150, 20, 2)  # hairs of the brush
    hold = smooth(.70, .50, dry * .92 + .10 * streak) * (1 - crack) * (1 - rub * .8)
    black = smooth(.30, .62, ink * (.86 + .26 * streak)) * hold

    chalk = np.array([.560, .530, .455]) * (.80 + .26 * stain + .035 * grain)[..., None]
    col = wood * (1 - white[..., None] * .88) + chalk * white[..., None] * .88
    soot = np.array([.050, .044, .040]) * (1 + .5 * streak + .12 * grain)[..., None]
    col = col * (1 - black[..., None] * .93) + soot * black[..., None] * .93
    col *= (1 - .80 * crack)[..., None]
    run = noise(rng, H, W, 2, 70, 2) * smooth(.15, 1, yy / H)  # rain has drawn dirt downwards
    col *= (1 - .28 * smooth(.45, .8, run))[..., None]
    height = .16 * grain + .55 * white + .38 * black - 2.6 * crack - .8 * rub
    for sx in ([.028, .072] if way > 0 else [.928, .972]):  # nails and their rust
        for sy in (.24, .76):
            r = np.hypot(xx - sx * W, yy - sy * H)
            rust = smooth(26, 5, r) * .6 + .35 * smooth(9, 0, np.abs(xx - sx * W)) * smooth(0, 6, yy - sy * H) * smooth(62, 6, yy - sy * H)
            col = col * (1 - rust[..., None]) + col * np.array([1.0, .52, .28]) * rust[..., None]
            head = smooth(9, 7, r)
            col = col * (1 - head[..., None]) + np.array([.085, .065, .055]) * head[..., None]
            height += head * 1.6
    gy, gx = np.gradient(height)
    nrm = np.dstack([-gx * .55, gy * .55, np.ones_like(gx)])
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    os.makedirs(OUT, exist_ok=True)
    srgb = np.clip(col, 0, 1) ** (1 / 2.2)
    Image.fromarray((srgb * 255).astype(np.uint8)).save(os.path.join(OUT, name + "_col.png"))
    Image.fromarray(((nrm * .5 + .5) * 255).astype(np.uint8)).save(os.path.join(OUT, name + "_nrm.png"))


for s in SIGNS:
    board(*s)
