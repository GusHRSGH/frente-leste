"""Draws the paper things on the main menu's table: the sector as a period field map, blank paper and
two photographs taken in the game.

    python tools/menu_paper.py SECTOR.json [PHOTO.png name crop ...]

SECTOR.json comes from tools/dump_map.gd: rivers, roads, fields, houses and flags are the game's own.
Needs numpy, scipy and Pillow (the Python that comes with ComfyUI has them).
"""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy.ndimage import gaussian_filter, zoom

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "ui", "menu")
W, H = 2048, 1280
SS = 2
FONTS = r"C:\Windows\Fonts"
rng = np.random.default_rng(1941)


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, name), size)


def paper(w, h, base=(214, 198, 160), stains=5, folds=(), wear=1.0):
    n = lambda s: gaussian_filter(rng.normal(size=(h // 2 + 1, w // 2 + 1)), s)
    f = np.zeros((h // 2 + 1, w // 2 + 1))
    for s, k in [(1, .010), (4, .012), (24, .018), (90, .028)]:
        x = n(s)
        f += x / x.std() * k
    y, x = np.mgrid[0:h // 2 + 1, 0:w // 2 + 1] * 2.0
    edge = np.minimum(np.minimum(x, w - x), np.minimum(y, h - y))
    f -= .17 * wear * np.exp(-np.maximum(0, edge + 14 * gaussian_filter(rng.normal(size=f.shape), 8) * 14) / 42)
    for _ in range(stains):
        cx, cy, r = rng.uniform(0, w), rng.uniform(0, h), rng.uniform(.03, .10) * w
        an = np.arctan2(y - cy, x - cx)
        d = np.hypot(x - cx, y - cy) * (1 + .025 * np.sin(an * 3 + r) + .018 * np.sin(an * 7 + cx))
        f -= .02 * (d < r) + .045 * np.exp(-((d - r) / 4) ** 2)
    for horizontal, at in folds:
        d = (y - at * h) if horizontal else (x - at * w)
        f -= .10 * np.exp(-(d / 2.2) ** 2) - .06 * np.exp(-((d - 7) / 5) ** 2) + .03 * np.exp(-(d / 30) ** 2)
    f = zoom(f, 2, order=1)[:h, :w]
    f = f + rng.normal(size=f.shape) * .008
    c = np.array(base) / 255.0
    warm = np.stack([1 + f, 1 + f * 1.12, 1 + f * 1.35], -1)
    return np.clip(c * warm, 0, 1)


def sector(path):
    d = json.load(open(path))
    half, n = d["half"], d["n"]
    span = 2 * half
    zspan = span * H / W
    w, h = W * SS, H * SS
    k = w / span
    P = lambda p: ((p[0] + half) * k, (p[1] + zspan / 2) * k)
    ink = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    g = ImageDraw.Draw(ink)

    def layer(fill_poly, draw_fn):
        m = Image.new("L", (w, h), 0)
        ImageDraw.Draw(m).polygon([P(p) for p in fill_poly], fill=255)
        t = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        draw_fn(ImageDraw.Draw(t), [P(p) for p in fill_poly])
        ink.alpha_composite(Image.composite(t, Image.new("RGBA", (w, h), (0, 0, 0, 0)), m))

    # Fields: a wash each, furrows on the ploughed ones, little trees in the woods.
    def furrows(ang, gap, col):
        def f(q, pts):
            cx, cy = np.mean(pts, axis=0)
            ux, uy = math.cos(ang), math.sin(ang)
            for i in range(-200, 200):
                ox, oy = cx - uy * i * gap, cy + ux * i * gap
                q.line([(ox - ux * 2000, oy - uy * 2000), (ox + ux * 2000, oy + uy * 2000)], fill=col, width=2)
        return f

    def trees(q, pts):
        x0, y0 = np.min(pts, axis=0)
        x1, y1 = np.max(pts, axis=0)
        q.rectangle([x0, y0, x1, y1], fill=(96, 122, 74, 85))
        r = 13
        for i, yy in enumerate(np.arange(y0, y1, 34)):
            for xx in np.arange(x0 + (i % 2) * 22, x1, 44):
                a, b = xx + rng.uniform(-8, 8), yy + rng.uniform(-6, 6)
                q.ellipse([a - r, b - r, a + r, b + r], outline=(50, 72, 40, 210), width=3)
                q.line([(a, b + r), (a, b + r + 9)], fill=(50, 72, 40, 210), width=3)
    for p in d["parcels"]:
        kind = p["kind"]
        if kind in ("woodlot", "forest", "woods"):
            layer(p["poly"], trees)
        elif kind in ("ploughed", "plowed", "fallow", "bare"):
            layer(p["poly"], furrows(p["angle"], 15, (120, 88, 58, 110)))
        elif kind in ("pasture", "meadow"):
            layer(p["poly"], lambda q, pts: q.polygon(pts, fill=(128, 146, 88, 46)))
        else:
            layer(p["poly"], furrows(p["angle"] + 1.57, 26, (164, 128, 62, 70)))
        g.line([P(q) for q in p["poly"]] + [P(p["poly"][0])], fill=(96, 82, 58, 120), width=2)

    # Contours every 1.5 m from the real heights.
    hm = np.array(d["h"], dtype=float).reshape(n, n)
    hm = gaussian_filter(hm, 2.2)
    rows = int(n * H / W)
    top = (n - rows) // 2
    big = zoom(hm[top:top + rows], (h / 2 / rows, w / 2 / n), order=1)[:h // 2, :w // 2]
    q = big / 1.5
    gy, gx = np.gradient(q)
    dist = np.abs(q - np.round(q)) / np.maximum(np.hypot(gx, gy), 1e-4)
    a = np.clip(1.5 - dist, 0, 1) * (np.hypot(gx, gy) > 6e-4)
    major = np.round(q) % 4 == 0
    con = np.zeros((h // 2, w // 2, 4), np.uint8)
    con[..., :3] = (142, 92, 52)
    con[..., 3] = (a * np.where(major, 190, 105)).astype(np.uint8)
    ink.alpha_composite(Image.fromarray(con).resize((w, h), Image.BILINEAR))
    g = ImageDraw.Draw(ink)

    # The river, the roads over it, the houses.
    riv = [P(p) for p in d["river_spline"]]
    rw = d["river_half_width"] * 2 * k
    for wd, col in [(rw * 1.25, (58, 92, 116, 255)), (rw * 1.25 - 7, (140, 172, 184, 255))]:
        g.line(riv, fill=col, width=int(wd), joint="curve")
    for i in range(3):
        g.line([(x + (i - 1) * rw * .28, y) for x, y in riv], fill=(88, 124, 144, 150), width=2, joint="curve")
    lv = lambda s: s[3]
    for s in sorted(d["road"], key=lambda s: -lv(s)):
        if s[3] >= 3:
            g.line([P(s[0]), P(s[1])], fill=(92, 70, 48, 200), width=4)
    main = [s for s in d["road"] if s[3] < 3]
    for wd, col in [(17, (70, 48, 34, 255)), (10, (226, 206, 160, 255))]:
        for s in main:
            a, b = P(s[0]), P(s[1])
            g.line([a, b], fill=col, width=wd)
            for c in (a, b):
                g.ellipse([c[0] - wd / 2, c[1] - wd / 2, c[0] + wd / 2, c[1] + wd / 2], fill=col)
    for c in d["river_crossings"]:
        x, y = P(c["pos"])
        dx, dy = c["dir"]
        L = rw * .95
        for sgn in (-1, 1):
            ox, oy = -dy * 13 * sgn, dx * 13 * sgn
            g.line([(x - dx * L + ox, y - dy * L + oy), (x + dx * L + ox, y + dy * L + oy)], fill=(40, 30, 24, 255), width=6)
    for b in d["plan"]:
        if not any(t in b["t"] for t in ("house", "khata", "shed", "barn", "church", "school", "hut", "modular", "farm", "store")):
            continue
        x, y = P(b["c"])
        ca, sa = math.cos(-b["yaw"]), math.sin(-b["yaw"])
        a0, b0 = (19, 13) if "shed" not in b["t"] else (24, 12)
        g.polygon([(x + ca * i * a0 - sa * j * b0, y + sa * i * a0 + ca * j * b0) for i, j in [(-1, -1), (1, -1), (1, 1), (-1, 1)]], fill=(112, 36, 28, 255), outline=(50, 18, 14, 255))

    # Grid and its numbers.
    f = font("cour.ttf", 34)
    for i in range(1, 12):
        x = i * w / 12
        g.line([(x, 60), (x, h - 60)], fill=(60, 60, 62, 75), width=2)
        g.text((x + 6, 66), str(40 + i), font=f, fill=(50, 46, 40, 200))
    for i in range(1, 8):
        y = i * h / 8 + 10
        g.line([(60, y), (w - 60, y)], fill=(60, 60, 62, 75), width=2)
        g.text((68, y + 4), str(17 + i), font=f, fill=(50, 46, 40, 200))
    g.rectangle([50, 50, w - 50, h - 50], outline=(56, 46, 36, 255), width=7)
    g.rectangle([36, 36, w - 36, h - 36], outline=(56, 46, 36, 255), width=2)

    # Names, as a printed map has them.
    for s in d["settlements"]:
        size = {"town": 74, "village": 58}.get(s["tier"], 46)
        fo = font("timesi.ttf" if s["tier"] != "town" else "timesbd.ttf", size)
        x, y = P(s["center"])
        t = s["name"].upper() if s["tier"] == "town" else s["name"]
        bb = g.textbbox((0, 0), t, font=fo)
        x, y = x - (bb[2] - bb[0]) / 2, y - 150 - size / 2
        g.text((x, y), t, font=fo, fill=(38, 30, 24, 255), stroke_width=6, stroke_fill=(218, 202, 164, 215))

    # The staff's own hand, in crayon: two lines facing each other over the river, arrows, the objectives.
    cray = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    c = ImageDraw.Draw(cray)
    RED, BLUE = (170, 34, 28, 225), (34, 62, 128, 225)

    def stroke(pts, col, wd):
        pts = np.array(pts, float)
        t = np.linspace(0, len(pts) - 1, len(pts) * 26)
        xs = gaussian_filter(np.interp(t, range(len(pts)), pts[:, 0]), 11, mode="nearest") + gaussian_filter(rng.normal(size=len(t)), 4) * 7
        ys = gaussian_filter(np.interp(t, range(len(pts)), pts[:, 1]), 11, mode="nearest") + gaussian_filter(rng.normal(size=len(t)), 4) * 7
        l = list(zip(xs, ys))
        c.line(l, fill=col, width=wd, joint="curve")
        return l

    def arrow(pts, col, wd=20):
        l = stroke([P(p) for p in pts], col, wd)
        (x0, y0), (x1, y1) = l[-24], l[-1]
        an = math.atan2(y1 - y0, x1 - x0)
        for s in (2.55, -2.55):
            c.line([(x1, y1), (x1 + math.cos(an + s) * 95, y1 + math.sin(an + s) * 95)], fill=col, width=wd)

    zs = np.linspace(-330, 330, 8)
    for off, col, tick in [(-265, BLUE, 1), (300, RED, -1)]:
        l = stroke([P((off + 38 * math.sin(z * .013 + off), z)) for z in zs], col, 15)
        for i in range(8, len(l) - 4, 11):
            c.line([l[i], (l[i][0] + tick * 34, l[i][1])], fill=col, width=9)
    arrow([(-470, -40), (-330, -20), (-170, -45), (-75, -30)], BLUE, 24)
    arrow([(-430, 200), (-290, 245), (-140, 285)], BLUE)
    arrow([(-420, -255), (-330, -300), (-190, -312)], BLUE)
    arrow([(500, 120), (390, 95), (240, 70)], RED, 24)
    arrow([(470, -210), (370, -190), (230, -110)], RED)
    fb = font("courbd.ttf", 62)
    for nm, p in d["flags"]:
        x, y = P(p)
        x += 6
        r = 62
        c.arc([x - r, y - r, x + r, y + r + 8], 12, 382, fill=(150, 30, 26, 235), width=11)
        c.text((x + r + 8, y - 20), nm, font=fb, fill=(150, 30, 26, 245))
    noise = zoom(np.clip(.78 + .42 * rng.normal(size=(h // 4, w // 4)), .25, 1), 4, order=1)
    ca = np.array(cray).astype(float)
    ca[..., 3] *= noise
    ink.alpha_composite(Image.fromarray(ca.astype(np.uint8)))

    # Title box.
    g = ImageDraw.Draw(ink)
    x0, y0 = w - 960, h - 330
    g.rectangle([x0, y0, w - 90, h - 90], fill=(220, 205, 168, 240), outline=(56, 46, 36, 255), width=5)
    g.text((x0 + 36, y0 + 26), "EASTERN SECTOR", font=font("timesbd.ttf", 84), fill=(40, 32, 26, 255))
    g.text((x0 + 38, y0 + 128), "SHEET 41   1:5000   SUMMER 1941", font=font("cour.ttf", 38), fill=(60, 48, 38, 255))
    m = 100 * k
    for i in range(4):
        g.rectangle([x0 + 40 + i * m / 2, y0 + 190, x0 + 40 + (i + 1) * m / 2, y0 + 204], fill=(40, 32, 26, 255) if i % 2 == 0 else (236, 222, 186, 255), outline=(40, 32, 26, 255))
    g.text((x0 + 60 + 2 * m, y0 + 176), "200 m", font=font("cour.ttf", 34), fill=(40, 32, 26, 255))

    ink = np.array(ink.resize((W, H), Image.LANCZOS)).astype(float) / 255
    base = paper(W, H, (216, 200, 160), 4, [(False, 1 / 3), (False, 2 / 3), (True, .5)])
    al = ink[..., 3:4] * .93
    out = base * (1 - al) + base * ink[..., :3] * al * .35 + ink[..., :3] * al * .65
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "map_sector.jpg"), quality=90)


def photo(src, name, box):
    """A print from a field camera: grey, a little soft, faded, with its white border."""
    im = Image.open(src).convert("RGB").crop(box)
    im = im.resize((680, 460), Image.LANCZOS).filter(ImageFilter.GaussianBlur(.8))
    a = np.array(im).astype(float) / 255
    y = a @ np.array([.45, .42, .13])
    lo, hi = np.percentile(y, [1, 99.3])
    y = np.clip((y - lo) / (hi - lo), 0, 1) ** .72
    y = gaussian_filter(y, .6) * .85 + gaussian_filter(y, 12) * .15
    yy, xx = np.mgrid[0:460, 0:680]
    y *= 1 - .38 * (np.hypot((xx - 340) / 420, (yy - 230) / 300) ** 2.4)
    y = .10 + .80 * np.clip(y, 0, 1) + gaussian_filter(rng.normal(size=y.shape), .8) * .055
    for _ in range(5):  # scratches
        x, s = rng.uniform(0, 680), rng.uniform(-.1, .1)
        d = np.abs(xx - x - yy * s)
        y += .16 * np.exp(-(d / .8) ** 2) * (np.sin(yy / 40 + x) > .2)
    rgb = np.stack([y * 1.03, y * .965, y * .84], -1)
    full = paper(760, 540, (232, 224, 204), 1, (), .5)
    full[40:500, 40:720] = np.clip(rgb, 0, 1)
    Image.fromarray((np.clip(full, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, name + ".jpg"), quality=90)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    sector(sys.argv[1])
    for name, base, folds in [("sheet", (226, 214, 182), [(True, .5)]), ("card", (205, 180, 134), []), ("telegram", (222, 204, 150), [(False, .5)])]:
        Image.fromarray((paper(768, 1024, base, 2, folds) * 255).astype(np.uint8)).save(os.path.join(OUT, name + ".jpg"), quality=88)
    a = sys.argv[2:]
    for i in range(0, len(a), 3):
        photo(a[i], a[i + 1], tuple(int(v) for v in a[i + 2].split(",")))
