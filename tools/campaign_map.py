"""Prints the staff map of the grand campaign: coast, rivers, woods, roads and the 64 cities.

    python tools/campaign_map.py [--draft | --ground]

The cities keep the places front_model.gd gives them (COORD). Coast and rivers are typed in here as
rough longitudes and latitudes and bent smoothly so that they meet those cities, so nothing is
downloaded. Writes assets/ui/menu/map_campaign.jpg and data/campaign_roads.json (the curves of the
roads) and data/campaign_ground.json, the same country in squares of 10 for the rules of movement.
--ground writes only the two data files.
Needs numpy, scipy and Pillow (the Python that comes with ComfyUI has them).
"""
import json, math, os, re, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy.interpolate import RBFInterpolator
from scipy.ndimage import gaussian_filter, gaussian_filter1d, zoom

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from menu_paper import font, paper

ROOT = os.path.join(HERE, "..")
LO, HI = -20.0, 1190.0  # the square of the campaign's coordinates that the sheet shows
PX = 2048 if "--draft" in sys.argv else 4096
K = PX / (HI - LO)
rng = np.random.default_rng(1941)

src = open(os.path.join(ROOT, "scripts/core/front_model.gd"), encoding="utf8").read()
NAMES = re.findall(r'"([^"]+)"', src.split("const NAMES=[")[1].split("]")[0])
COORD = np.array([[int(a), int(b)] for a, b in re.findall(r"\[(\d+),(\d+)\]", src.split("const COORD=[")[1].split("const")[0])], float)
SKIP = json.loads(re.search(r"n not in (\[[\d,]+\])", src).group(1))
EXTRA = json.loads(re.search(r"for e in (\[\[[\d,\[\]]+\]\]):", src).group(1))
ROADS = []
for n in range(64):
    if n % 8 < 7: ROADS.append((n, n + 1))
    if n < 56 and n not in SKIP: ROADS.append((n, n + 8))
ROADS += [tuple(e) for e in EXTRA]

LL = np.array([  # the same 64 cities, longitude and latitude
    (21.1, 55.7), (21.0, 56.5), (24.1, 56.95), (26.7, 58.4), (28.2, 59.4), (30.3, 59.95), (33.5, 59.65), (39.9, 59.2),
    (20.5, 54.7), (21.9, 55.1), (23.9, 54.9), (26.5, 55.9), (28.3, 57.8), (31.3, 58.5), (33.25, 57.95), (38.8, 58.05),
    (20.5, 53.8), (22.9, 54.1), (23.8, 53.7), (25.3, 54.7), (28.8, 55.5), (30.2, 55.2), (34.3, 56.26), (37.6, 55.75),
    (21.0, 52.2), (23.2, 53.1), (23.7, 52.1), (27.6, 53.9), (30.4, 54.5), (32.0, 54.8), (34.3, 55.2), (37.6, 54.2),
    (22.6, 51.25), (23.5, 51.1), (24.7, 51.2), (26.1, 52.1), (31.0, 52.4), (34.4, 53.25), (36.1, 53.0), (39.2, 51.7),
    (19.9, 50.05), (22.8, 49.8), (24.0, 49.85), (26.25, 50.6), (28.7, 50.25), (30.5, 50.45), (36.2, 51.7), (36.6, 50.6),
    (21.25, 48.7), (22.3, 48.6), (25.6, 49.55), (28.5, 49.2), (30.2, 48.75), (32.1, 49.45), (34.55, 49.6), (36.25, 50.0),
    (23.6, 46.8), (25.95, 48.3), (27.6, 47.15), (28.85, 47.0), (30.7, 46.5), (32.0, 46.97), (35.05, 48.47), (37.8, 48.0)])
flat = lambda ll: np.column_stack([(np.asarray(ll, float)[:, 0] - 29) * math.cos(math.radians(53)), np.asarray(ll, float)[:, 1] - 53])
bend = RBFInterpolator(flat(LL), COORD, kernel="thin_plate_spline", smoothing=0.35)


def smooth(p, n=14, s=5.0, closed=False):
    """A polyline drawn by a hand that knows the country: rounded, with small wriggles."""
    p = np.asarray(p, float)
    if closed: p = np.vstack([p, p[:1]])
    t = np.linspace(0, len(p) - 1, (len(p) - 1) * n + 1)
    q = np.column_stack([np.interp(t, range(len(p)), p[:, k]) for k in (0, 1)])
    mode = "wrap" if closed else "nearest"
    return np.column_stack([gaussian_filter1d(q[:, k], s, mode=mode) for k in (0, 1)])


def on_map(ll, wriggle=2.2, closed=False, s=4.0):
    q = bend(flat(smooth(ll, s=s, closed=closed)))
    mode = "wrap" if closed else "nearest"
    for k in (0, 1):
        w = gaussian_filter1d(rng.normal(size=len(q)), 1.6, mode=mode) + 1.5 * gaussian_filter1d(rng.normal(size=len(q)), 4, mode=mode)
        q[:, k] += w / max(w.std(), 1e-6) * wriggle
    return q


BALTIC = [(18.4, 54.8), (18.7, 54.4), (19.3, 54.35), (19.8, 54.55), (19.95, 54.93), (20.5, 54.98), (21.0, 55.25), (21.05, 55.7), (21.05, 56.1), (20.95, 56.5), (21.1, 56.85),
          (21.45, 57.2), (21.7, 57.57), (22.6, 57.75), (23.1, 57.35), (23.3, 57.05), (23.95, 57.02), (24.35, 57.25), (24.4, 57.85), (24.5, 58.3), (23.8, 58.35), (23.6, 58.7), (23.45, 59.1),
          (24.0, 59.35), (24.8, 59.5), (25.8, 59.62), (27.0, 59.47), (28.0, 59.48), (28.2, 59.75), (29.1, 59.98), (29.9, 59.93), (30.2, 60.0), (29.6, 60.2), (28.7, 60.35), (28.4, 60.7), (27.2, 60.55),
          (25.5, 60.3), (24.0, 60.05), (22.9, 59.95), (21.5, 60.6), (21.0, 62.5), (12.0, 62.5), (10.0, 54.8)]
ISLES = [[(22.0, 58.4), (22.2, 58.0), (22.9, 58.3), (23.3, 58.5), (22.7, 58.65)], [(22.2, 58.95), (22.6, 58.75), (23.0, 58.85), (22.7, 59.05)]]
LAKES = [[(30.9, 59.95), (32.3, 60.15), (32.9, 60.6), (32.6, 61.1), (31.2, 61.5), (30.1, 61.1), (30.6, 60.4)],
         [(27.4, 58.95), (27.9, 58.95), (27.75, 58.5), (28.1, 58.05), (27.75, 57.95), (27.45, 58.4), (27.1, 58.7)],
         [(31.05, 58.4), (31.5, 58.35), (31.6, 58.15), (31.2, 58.12)],
         [(37.6, 58.6), (38.4, 58.9), (38.9, 58.5), (38.4, 58.2), (37.8, 58.35)]]
BLACK = [(27.6, 42.0), (27.9, 43.2), (28.6, 43.9), (28.8, 44.7), (29.65, 45.0), (29.75, 45.5), (30.2, 45.95), (30.65, 46.25), (30.75, 46.5), (31.1, 46.62), (31.7, 46.62), (31.95, 46.85), (32.05, 46.6), (32.5, 46.55),
         (31.75, 46.3), (32.4, 46.1), (33.2, 46.1), (33.7, 45.95), (33.3, 45.75), (32.6, 45.45), (32.6, 45.3), (33.4, 45.15), (33.55, 44.6), (34.2, 44.4), (35.2, 44.85), (36.4, 45.05), (37.4, 44.7), (39.0, 43.8), (39.0, 41.0), (28.0, 40.5)]
AZOV = [(35.1, 45.35), (34.9, 45.75), (34.8, 46.15), (35.3, 46.35), (36.0, 46.65), (36.8, 46.78), (37.6, 47.05), (38.4, 47.15), (39.2, 47.2), (38.5, 46.7), (37.8, 46.55), (38.1, 46.0), (37.5, 45.6), (36.7, 45.4), (36.0, 45.4)]
RIVERS = {
    "Dnieper": (3.0, [(33.7, 55.6), (33.0, 55.0), (32.0, 54.78), (30.4, 54.45), (30.3, 53.9), (30.0, 53.0), (30.7, 52.2), (30.6, 51.3), (30.55, 50.45), (31.4, 49.8), (32.1, 49.5), (33.4, 49.05), (34.4, 48.65), (35.1, 48.5), (35.2, 47.85), (34.5, 47.5), (33.5, 46.85), (32.7, 46.6), (32.1, 46.55)]),
    "Dvina": (2.4, [(32.2, 56.6), (31.4, 55.9), (30.2, 55.25), (28.8, 55.52), (27.6, 55.75), (26.5, 55.9), (25.4, 56.5), (24.1, 56.93), (24.0, 57.05)]),
    "Niemen": (2.0, [(26.8, 53.5), (25.4, 53.8), (24.2, 53.55), (23.8, 53.7), (24.0, 54.3), (23.9, 54.88), (22.9, 55.08), (21.9, 55.1), (21.25, 55.3)]),
    "Vistula": (2.6, [(18.9, 49.8), (19.9, 50.03), (21.3, 50.35), (21.85, 51.0), (21.3, 51.75), (21.0, 52.2), (20.2, 52.5), (19.0, 52.7), (18.4, 53.2), (18.8, 53.9), (18.95, 54.35)]),
    "Bug": (1.6, [(24.7, 50.0), (24.1, 50.7), (23.65, 51.4), (23.65, 52.05), (22.8, 52.45), (21.7, 52.6), (20.9, 52.45)]),
    "Pripet": (1.8, [(24.6, 51.8), (26.1, 52.08), (27.8, 52.1), (29.2, 52.0), (30.1, 51.4), (30.55, 51.1)]),
    "Berezina": (1.5, [(28.3, 54.7), (28.5, 54.1), (29.1, 53.2), (29.8, 52.6), (30.2, 52.4)]),
    "Dniester": (2.0, [(23.1, 49.4), (24.5, 49.1), (25.6, 48.75), (26.8, 48.5), (28.3, 48.15), (28.9, 47.5), (29.5, 46.9), (30.2, 46.3)]),
    "Bug ": (1.8, [(26.6, 49.7), (28.0, 49.45), (28.6, 49.15), (29.8, 48.4), (30.9, 47.9), (31.8, 47.2), (32.0, 46.9)]),
    "Prut": (1.5, [(24.6, 48.3), (25.95, 48.25), (27.0, 47.85), (27.8, 47.0), (28.15, 46.1), (28.2, 45.5)]),
    "Danube": (2.6, [(26.0, 44.0), (27.5, 44.2), (28.0, 45.2), (28.8, 45.3), (29.6, 45.2)]),
    "Don": (2.2, [(38.8, 53.8), (39.0, 52.9), (38.9, 52.2), (39.2, 51.4), (39.5, 50.8), (40.4, 50.0), (41.6, 49.6)]),
    "Donets": (1.7, [(36.8, 51.0), (36.9, 50.3), (36.8, 49.6), (37.4, 49.1), (38.3, 48.95), (39.6, 48.6)]),
    "Desna": (1.6, [(33.4, 54.4), (34.0, 53.7), (34.2, 53.2), (33.4, 52.4), (32.4, 51.7), (31.2, 51.3), (30.65, 50.7)]),
    "Volga": (2.2, [(32.6, 56.95), (33.6, 56.5), (34.3, 56.25), (35.2, 56.5), (35.9, 56.87), (37.2, 56.85), (38.0, 57.5), (38.8, 58.0), (39.9, 57.65), (41.0, 57.7)]),
    "Oka": (1.6, [(36.2, 52.4), (36.0, 53.1), (36.1, 53.9), (36.2, 54.5), (37.4, 54.85), (38.6, 54.9), (39.8, 54.6)]),
    "Volkhov": (1.5, [(31.3, 58.4), (31.7, 59.0), (32.1, 59.6), (32.35, 60.1)]),
    "Lovat": (1.3, [(30.8, 56.3), (30.9, 57.0), (31.2, 57.8), (31.3, 58.15)]),
    "Narva": (1.4, [(27.75, 59.0), (28.15, 59.2), (28.1, 59.45)]),
    "Velikaya": (1.2, [(28.8, 56.4), (28.5, 57.1), (28.35, 57.75), (28.0, 58.0)]),
}
# middle, spread (degrees), how many trees
WOODS = [(31.5, 59.0, 2.2, .7, 150), (33.0, 57.4, 1.8, .6, 150), (36.0, 58.9, 2.4, .7, 170), (26.5, 53.6, .9, .35, 70), (23.9, 52.7, .5, .3, 40), (23.3, 53.95, .6, .25, 36),
         (33.8, 53.9, .9, .6, 80), (28.7, 53.2, 1.1, .5, 90), (30.0, 56.4, 1.3, .5, 100), (26.0, 57.1, 1.1, .45, 70), (35.4, 55.4, 1.0, .35, 60), (24.4, 55.6, .8, .3, 40),
         (27.6, 51.1, 1.6, .3, 80), (38.6, 55.6, 1.0, .5, 60), (22.2, 50.6, .7, .25, 34), (25.2, 58.6, .9, .35, 50), (32.2, 53.4, .8, .5, 50), (39.2, 57.0, 1.1, .6, 60)]
MARSH = [(26.6, 52.3, 1.1, .28, 90), (28.6, 52.0, .9, .25, 60), (31.4, 57.7, .5, .3, 26), (32.2, 59.4, .6, .2, 26)]
HILLS = [[(18.8, 49.4), (20.1, 49.25), (21.8, 49.25), (23.2, 48.8), (24.4, 48.25), (25.2, 47.6), (25.8, 46.8), (26.3, 45.9)], [(24.0, 45.5), (26.0, 45.5)]]

ink = Image.new("RGBA", (PX, PX), (0, 0, 0, 0))
g = ImageDraw.Draw(ink)
u = K  # one campaign unit in pixels
P = lambda q: [((x - LO) * K, (y - LO) * K) for x, y in q]
W_ = lambda w: max(1, int(round(w * u)))

land = Image.new("L", (PX, PX), 255)
ld = ImageDraw.Draw(land)
coast = [on_map(c, 1.6, closed=True, s=3.0) for c in (BALTIC, BLACK, AZOV)]
isles = [on_map(c, 1.2, closed=True, s=3.0) for c in ISLES]
lakes = [on_map(c, 1.2, closed=True, s=3.0) for c in LAKES]
for c in coast + lakes: ld.polygon(P(c), fill=0)
for c in isles: ld.polygon(P(c), fill=255)
sea = 1 - np.asarray(land, float) / 255

# Water: a flat wash with the engraver's lines along the shore.
from scipy.ndimage import distance_transform_edt
small = sea[::2, ::2] > .5
d = distance_transform_edt(small) / u * 2
lines = np.zeros_like(d)
for i, at in enumerate([4, 8.5, 14, 21, 30, 41]):
    lines = np.maximum(lines, np.clip(1.3 - np.abs(d - at) * u / 2 * .9, 0, 1) * (.75 - i * .11))
wash = np.zeros((PX // 2, PX // 2, 4), np.uint8)
wash[..., :3] = np.where(lines[..., None] > .05, (52, 84, 104), (128, 156, 160))
wash[..., 3] = np.where(small, np.where(lines > .05, 90 + lines * 150, 120 + 40 * np.exp(-d / 12)), 0)
ink.alpha_composite(Image.fromarray(wash).resize((PX, PX), Image.BILINEAR))
g = ImageDraw.Draw(ink)
dry = lambda x, y: 0 <= int((x - LO) * K) < PX and 0 <= int((y - LO) * K) < PX and land.getpixel((int((x - LO) * K), int((y - LO) * K))) > 128
clear = lambda x, y, r: np.min(np.hypot(COORD[:, 0] - x, COORD[:, 1] - y + 8)) > r

trees, bogs, ridges, streams = [], [], [], []  # what the ground of the rules is made from

# Woods, marsh and hills, kept off the cities and their names.
for lon, lat, a, b, n in WOODS:
    q = bend(flat(np.column_stack([rng.normal(lon, a * .55, n), rng.normal(lat, b * .55, n)])))
    for x, y in q[np.argsort(q[:, 1])]:
        if not dry(x, y) or not clear(x, y, 34): continue
        trees.append((x, y))
        r = rng.uniform(3.0, 4.6)
        X, Y = P([(x, y)])[0]
        g.ellipse([X - r * u, Y - r * u, X + r * u, Y + r * u * .8], fill=(104, 126, 78, 190), outline=(56, 74, 44, 220), width=W_(.55))
        g.line([(X, Y + r * u * .8), (X, Y + r * u * 1.35)], fill=(66, 60, 40, 220), width=W_(.7))
for lon, lat, a, b, n in MARSH:
    for x, y in bend(flat(np.column_stack([rng.normal(lon, a * .6, n), rng.normal(lat, b * .6, n)]))):
        if not dry(x, y) or not clear(x, y, 32): continue
        bogs.append((x, y))
        X, Y = P([(x, y)])[0]
        for k, w in ((0, 6), (2.4, 4)):
            g.line([(X - w * u, Y + k * u), (X + w * u, Y + k * u)], fill=(66, 104, 116, 190), width=W_(.7))
        for k in (-2.4, 0, 2.4):
            g.line([(X + k * u * .6, Y), (X + k * u, Y - 4 * u)], fill=(74, 92, 56, 200), width=W_(.6))
for ridge in HILLS:
    r = on_map(ridge, 3.0)
    ridges.extend(r)
    for i in range(1, len(r) - 1):
        t = (r[i + 1] - r[i - 1]) / (np.linalg.norm(r[i + 1] - r[i - 1]) + 1e-6)
        for sgn in (-1, 1):
            for off in (0, 7):
                L = rng.uniform(9, 17) - off * .6
                p0 = r[i] + np.array([-t[1], t[0]]) * sgn * (1.5 + off) + t * rng.uniform(-2, 2)
                p1 = p0 + np.array([-t[1], t[0]]) * sgn * L * .55 + t * rng.uniform(-2, 2)
                if clear(*p1, 28): g.line(P([p0, p1]), fill=(126, 84, 52, 190), width=W_(1.0))

for name, (w, ll) in RIVERS.items():
    r = on_map(ll, 2.0)
    streams.append(r)
    n = len(r)
    for i in range(n - 1):  # wider towards the mouth
        wd = w * (.45 + .75 * i / n)
        g.line(P(r[i:i + 2]), fill=(50, 84, 106, 255), width=W_(wd + 1.1))
    for i in range(n - 1):
        g.line(P(r[i:i + 2]), fill=(134, 166, 174, 255), width=W_(max(.3, w * (.45 + .75 * i / n) - .5)))
for c in coast + isles + lakes:
    g.line(P(np.vstack([c, c[:1]])), fill=(38, 58, 70, 255), width=W_(1.3), joint="curve")

# Roads: the curves the pieces will march along.
shapes = []
for a, b in ROADS:
    A, B = COORD[a], COORD[b]
    side = np.array([-(B - A)[1], (B - A)[0]]) / np.linalg.norm(B - A)
    o1, o2 = rng.uniform(-9, 9), rng.uniform(-6, 6)
    line = [A + (B - A) * t + side * (o1 * math.sin(math.pi * t) + o2 * math.sin(2 * math.pi * t)) for t in np.linspace(0, 1, 17)]
    shapes.append({"a": a, "b": b, "p": [[round(float(x), 1), round(float(y), 1)] for x, y in line]})
for wd, col in ((3.6, (84, 56, 38, 255)), (1.9, (232, 210, 164, 255))):
    for s in shapes: g.line(P(s["p"]), fill=col, width=W_(wd), joint="curve")
json.dump(shapes, open(os.path.join(ROOT, "data/campaign_roads.json"), "w"), separators=(",", ":"))

# The ground of the rules: . open, w wood, m marsh, h hills, s water, r river, + road.
N = 121
CELL = (HI - LO) / N
idx = lambda q: (int((q[0] - LO) // CELL), int((q[1] - LO) // CELL))
inside = lambda c: 0 <= c[0] < N and 0 <= c[1] < N
def dense(points, spread, least):
    a = np.zeros((N, N))
    for q in points:
        if inside(idx(q)): a[idx(q)[1], idx(q)[0]] += 1
    return gaussian_filter(a, spread) > least
cells = np.full((N, N), ".")
cells[dense(trees, 1.0, .09)] = "w"
cells[dense(bogs, 1.2, .07)] = "m"
cells[dense(ridges, 1.3, .12)] = "h"
def trace(q, ch):
    q = np.asarray(q, float)
    for a, b in zip(q[:-1], q[1:]):
        last = None
        for t in np.linspace(0, 1, max(2, int(np.linalg.norm(b - a) / 2) + 1)):
            c = idx(a + (b - a) * t)
            if inside(c):
                cells[c[1], c[0]] = ch
                if last and c[0] != last[0] and c[1] != last[1]: cells[c[1], last[0]] = ch  # no diagonal gaps
                last = c
for q in streams: trace(q, "r")
wet = np.asarray(Image.fromarray((sea * 255).astype(np.uint8)).resize((N, N), Image.BOX)) > 128
cells[wet] = "s"
for q in shapes: trace(q["p"], "+")
for q in COORD: cells[idx(q)[1], idx(q)[0]] = "+"
json.dump({"n": N, "cells": "".join("".join(row) for row in cells)}, open(os.path.join(ROOT, "data/campaign_ground.json"), "w"))
if "--ground" in sys.argv: sys.exit(print({c: int((cells == c).sum()) for c in ".wmhsr+"}))

# Grid.
f = font("cour.ttf", W_(9))
for i in range(1, 11):
    at = LO + i * (HI - LO) / 11
    g.line(P([(at, LO + 12), (at, HI - 12)]), fill=(60, 60, 62, 62), width=W_(.5))
    g.line(P([(LO + 12, at), (HI - 12, at)]), fill=(60, 60, 62, 62), width=W_(.5))
for i in range(11):
    at = LO + (i + .5) * (HI - LO) / 11
    g.text(P([(at, LO + 17)])[0], "ABCDEFGHIJK"[i], font=f, fill=(56, 48, 40, 210), anchor="mm")
    g.text(P([(LO + 17, at)])[0], str(i + 1), font=f, fill=(56, 48, 40, 210), anchor="mm")
for o, w in ((10, 1.6), (6.5, .6)):
    g.rectangle(P([(LO + o, LO + o)]) + P([(HI - o, HI - o)]), outline=(56, 46, 36, 255), width=W_(w))

def spaced(text, x, y, size, col, turn=0, name="timesi.ttf", gap=1.7):
    fo = font(name, W_(size))
    for i, ch in enumerate(text):
        an = math.radians(turn)
        X, Y = P([(x + i * size * gap * math.cos(an), y + i * size * gap * math.sin(an))])[0]
        g.text((X, Y), ch, font=fo, fill=col, anchor="mm")
spaced("BALTIC SEA", 24, 60, 15, (44, 74, 94, 255), 0)
spaced("BLACK SEA", 640, 1158, 15, (44, 74, 94, 255))
spaced("PRIPET MARSHES", 392, 566, 9, (64, 78, 52, 235), 5, gap=1.35)
spaced("CARPATHIANS", 150, 985, 11, (112, 72, 44, 235), 22, gap=1.5)

# Cities: a ring and a printed name with the paper left bare around it.
fo = font("georgiab.ttf", W_(14.5))
for n, (x, y) in enumerate(COORD):
    X, Y = P([(x, y)])[0]
    for r, c in ((6.4, (40, 30, 24, 255)), (4.6, (236, 220, 180, 255)), (2.4, (40, 30, 24, 255))):
        g.ellipse([X - r * u, Y - r * u, X + r * u, Y + r * u], fill=c)
    g.text((X, Y + 27 * u), NAMES[n], font=fo, fill=(30, 23, 18, 255), anchor="mm", stroke_width=W_(2.4), stroke_fill=(222, 206, 168, 235))

im = np.asarray(ink).astype(float) / 255
base = paper(PX, PX, (218, 202, 163), 6, [(False, 1 / 3), (False, 2 / 3), (True, .5)], 1.0)[:PX, :PX]
al = im[..., 3:4] * .93
out = base * (1 - al) + base * im[..., :3] * al * .42 + im[..., :3] * al * .58
Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(os.path.join(ROOT, "assets/ui/menu/map_campaign.jpg"), quality=90)
print("printed", PX, len(shapes), "roads")
