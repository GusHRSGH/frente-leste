"""The map of the grand campaign: four real sheets of 1944, stitched, read and overprinted.

    ComfyUI_windows_portable/python_embeded/python.exe tools/campaign_map.py [--read]

Needs, in raw/ (not in Git; docs/EASTERN_FRONT.md says where they come from):
  raw/maps44/{A2,A3,B2,B3}.zip   "Europe 1:2,000,000", G.S.G.S. 4464, War Office 1944. Public domain.
  raw/landuse_1960_5E-60E_40N-68N.png   cut out of HILDA+ v1.0, the year 1960 (Winkler et al., CC BY 4.0).
Writes assets/ui/menu/map_campaign.jpg, data/campaign_roads.json (the railways between the cities, followed
along the printed lines) and data/campaign_ground.json: the same country in squares for the rules. --read
writes only the two data files. The stitched sheet and what was read off it are kept in raw/ as a cache;
delete raw/campaign_sheet.png or raw/campaign_read.npz to have them made again.
"""
import io, json, math, os, re, sys, zipfile
import numpy as np
from PIL import Image, ImageDraw
from scipy.interpolate import LinearNDInterpolator
from scipy.ndimage import distance_transform_edt, find_objects, gaussian_filter, gaussian_filter1d, label, map_coordinates, uniform_filter
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

Image.MAX_IMAGE_PIXELS = None
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from menu_paper import font, paper
ROOT = os.path.join(HERE, "..")
RAW = os.path.join(ROOT, "raw")
LO, HI = -20.0, 1190.0  # the square of the campaign's coordinates that the sheet shows
FULL, PX, N = 8192, 6144, 121  # pixels while reading, pixels as printed, squares of the rules
CELL = (HI - LO) / N
rng = np.random.default_rng(1941)

src = open(os.path.join(ROOT, "scripts/core/front_model.gd"), encoding="utf8").read()
NAMES = re.findall(r'"([^"]+)"', src.split("const NAMES=[")[1].split("]")[0])

LL = np.array([  # the same 64 cities, longitude and latitude
    (21.1, 55.7), (21.0, 56.5), (24.1, 56.95), (26.7, 58.4), (28.2, 59.4), (30.3, 59.95), (33.5, 59.65), (39.9, 59.2),
    (20.5, 54.7), (21.9, 55.1), (23.9, 54.9), (26.5, 55.9), (28.3, 57.8), (31.3, 58.5), (33.25, 57.95), (38.8, 58.05),
    (20.5, 53.8), (22.9, 54.1), (23.8, 53.7), (25.3, 54.7), (28.8, 55.5), (30.2, 55.2), (34.3, 56.26), (37.6, 55.75),
    (21.0, 52.2), (23.2, 53.1), (23.7, 52.1), (27.6, 53.9), (30.4, 54.5), (32.0, 54.8), (34.3, 55.2), (37.6, 54.2),
    (22.6, 51.25), (23.5, 51.1), (24.7, 51.2), (26.1, 52.1), (31.0, 52.4), (34.4, 53.25), (36.1, 53.0), (39.2, 51.7),
    (19.9, 50.05), (22.8, 49.8), (24.0, 49.85), (26.25, 50.6), (28.7, 50.25), (30.5, 50.45), (36.2, 51.7), (36.6, 50.6),
    (21.25, 48.7), (22.3, 48.6), (25.6, 49.55), (28.5, 49.2), (30.2, 48.75), (32.1, 49.45), (34.55, 49.6), (36.25, 50.0),
    (23.6, 46.8), (25.95, 48.3), (27.6, 47.15), (28.85, 47.0), (30.7, 46.5), (32.0, 46.97), (35.05, 48.47), (37.8, 48.0)])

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

# Where the two sides stood on the first day: the frontier of June 1941 and the front of June 1944.
FRONTS = [
    [(18.0, 57.5), (21.05, 55.85), (21.6, 55.6), (22.1, 55.05), (22.75, 54.9), (22.8, 54.4), (23.35, 54.2), (23.45, 53.95), (22.9, 53.8), (22.4, 53.6), (21.6, 53.15), (21.9, 52.75), (22.6, 52.4), (23.6, 52.1), (23.6, 51.5), (24.0, 50.85),
     (24.0, 50.5), (23.3, 50.2), (22.75, 49.95), (22.85, 49.7), (22.4, 49.4), (22.8, 49.0), (24.2, 48.5), (24.95, 47.85), (25.9, 47.95), (26.6, 48.25), (27.2, 47.8), (27.75, 47.2), (28.1, 46.8), (28.2, 45.5), (29.7, 45.3), (30.5, 44.0)],
    [(27.5, 61.0), (28.1, 59.5), (27.6, 58.9), (27.7, 58.1), (28.6, 57.8), (28.9, 57.0), (29.0, 56.3), (29.4, 55.8), (30.0, 55.6), (30.6, 55.3), (30.7, 54.9), (31.1, 54.4), (30.9, 53.9), (30.5, 53.5), (30.2, 53.0), (29.8, 52.6), (29.0, 52.3),
     (28.3, 52.1), (27.0, 51.85), (25.7, 51.8), (24.8, 51.4), (24.7, 51.0), (25.0, 50.5), (25.2, 50.1), (25.2, 49.6), (24.9, 49.1), (24.9, 48.5), (25.3, 48.0), (26.0, 47.6), (26.9, 47.5), (27.9, 47.4), (28.9, 47.2), (29.5, 46.85), (29.8, 46.5), (30.3, 46.1), (31.0, 45.0)]]

# ---------------------------------------------------------------- the four sheets as one
def lcc(ll, lon0=30.0, lat0=53.0):
    """The sheets' own projection, conical orthomorphic on 27 and 63 north: kilometres, y down."""
    lo, la = np.radians(np.asarray(ll, float)).T
    a, b, f = np.radians([27.0, 63.0, lat0])
    t = lambda x: np.tan(np.pi / 4 + x / 2)
    n = np.log(np.cos(a) / np.cos(b)) / np.log(t(b) / t(a))
    F = np.cos(a) * t(a) ** n / n
    q, th = F / t(la) ** n, n * (lo - np.radians(lon0))
    return np.column_stack([q * np.sin(th), q * np.cos(th) - F / t(f) ** n]) * 6371.0


# [west, east, north, south] and the scan's pixels at those corners: NW, NE, SE, SW
SHEETS = {"B2": ((8, 30, 58, 44), [(1565, 440), (9006, 450), (10212, 9158), (367, 9164)]),
          "B3": ((30, 52, 58, 44), [(1806, 377), (9255, 450), (10376, 9168), (539, 9074)]),
          "A2": ((8, 30, 72, 58), [(1792, 1087), (6647, 1095), (7883, 10399), (456, 10369)]),
          "A3": ((30, 52, 72, 58), [(1807, 779), (6651, 788), (7936, 10080), (488, 10063)])}
at = lcc(LL)
MID, SIDE = (at.min(0) + at.max(0)) / 2, float((at.max(0) - at.min(0)).max() * 1210 / 1040)
KM = SIDE / (HI - LO)  # one unit of the campaign in kilometres
place = lambda ll: (lcc(ll) - MID) / SIDE * (HI - LO) + (HI + LO) / 2
COORD = place(LL)


def lonlat(size):
    lon, lat = np.meshgrid(np.linspace(0, 60, 241), np.linspace(40, 70, 241))
    ll = np.column_stack([lon.ravel(), lat.ravel()])
    g = ((np.arange(300) + .5) / 300 - .5) * SIDE
    L = LinearNDInterpolator(lcc(ll), ll)(*np.meshgrid(g + MID[0], g + MID[1]))
    e = (np.arange(size) + .5) / size * 300 - .5
    e = np.meshgrid(e, e, indexing="ij")
    return [map_coordinates(L[..., k], e, order=1, mode="nearest").astype(np.float32) for k in (0, 1)]


def stitch():
    path = os.path.join(RAW, "campaign_sheet.png")
    if os.path.exists(path): return np.asarray(Image.open(path))
    out = np.zeros((FULL, FULL, 3), np.uint8)
    lon, lat = lonlat(FULL)
    g = ((np.arange(FULL) + .5) / FULL - .5) * SIDE
    X, Y = np.meshgrid(g + MID[0], g + MID[1])
    for k, (b, px) in SHEETS.items():
        q = lcc([(b[0], b[2]), (b[1], b[2]), (b[1], b[3]), (b[0], b[3])])
        fit = np.linalg.lstsq(np.column_stack([q, np.ones(4)]), np.array(px, float), rcond=None)[0]
        m = (lon >= b[0]) & (lon < b[1]) & (lat < b[2]) & (lat >= b[3])
        z = zipfile.ZipFile(os.path.join(RAW, "maps44", k + ".zip"))
        scan = np.asarray(Image.open(io.BytesIO(z.read([n for n in z.namelist() if n.endswith(".jp2")][0]))).convert("RGB"), np.float32)
        p = np.column_stack([X[m], Y[m], np.ones(m.sum())]) @ fit
        for ch in range(3): out[..., ch][m] = map_coordinates(scan[..., ch], [p[:, 1], p[:, 0]], order=1, mode="nearest").clip(0, 255)
    Image.fromarray(out).save(path, compress_level=1)
    return out


# ---------------------------------------------------------------- reading it
def squares(m):
    e = (np.arange(N + 1) * m.shape[0] / N).round().astype(int)
    return np.add.reduceat(np.add.reduceat(m.astype(np.float32), e[:-1], 0), e[:-1], 1) / np.outer(np.diff(e), np.diff(e))


class Trail:
    """The cheapest way over a picture of costs, from one point to any other."""
    def __init__(s, c, start):
        s.w = c.shape[1]
        h, w = c.shape
        I = np.arange(h * w).reshape(h, w)
        r, q, v = [], [], []
        for dy, dx, f in ((0, 1, 1.0), (1, 0, 1.0), (1, 1, 2 ** .5), (1, -1, 2 ** .5)):
            a = (slice(0, h - dy), slice(max(0, -dx), w - max(0, dx)))
            b = (slice(dy, h), slice(max(0, dx), w - max(0, -dx)))
            r.append(I[a].ravel()); q.append(I[b].ravel()); v.append(((c[a] + c[b]) * f / 2).ravel())
        g = coo_matrix((np.concatenate(v), (np.concatenate(r), np.concatenate(q))), shape=(h * w, h * w)).tocsr()
        s.p = dijkstra(g, directed=False, indices=start[1] * w + start[0], return_predecessors=True)[1]

    def to(s, e):
        k, out = e[1] * s.w + e[0], []
        while k >= 0:
            out.append((k % s.w, k // s.w))
            k = s.p[k]
        return np.array(out[::-1])


def follow(cost, k, a, others, reach):
    """The ways from a to each of the others over a picture with k pixels to a unit."""
    m = cost.shape[0]
    lo = np.maximum(0, np.round((a - LO - reach) * k)).astype(int)
    hi = np.minimum(m, np.round((a - LO + reach) * k)).astype(int)
    pix = lambda q: tuple(np.clip(np.round((q - LO) * k).astype(int), lo, hi - 1) - lo)
    t = Trail(cost[lo[1]:hi[1], lo[0]:hi[0]], pix(a))
    return [t.to(pix(b)) + lo for b in others]


def read(img):
    path = os.path.join(RAW, "campaign_read.npz")
    if os.path.exists(path):
        z = np.load(path, allow_pickle=True)
        return {k: z[k] for k in z.files}
    a = img.astype(np.int16)
    R, G, B = a[..., 0], a[..., 1], a[..., 2]
    big = lambda m, least: m & (np.bincount(label(m)[0].ravel())[label(m)[0]] > least)
    dark = (a.max(-1) < 118) & (B >= R - 6)
    red = (R - B > 70) & (R - G > 95) & (R > 150)
    size = np.bincount(label(red)[0].ravel())[label(red)[0]]
    blue = B - R > 28
    sea = big(uniform_filter((B - R > 8).astype(np.float32), 25) > .62, 9000)
    marsh = np.zeros((N, N))
    for o in find_objects(label(blue & ~sea)[0]):  # the engraver's little blue dashes
        if o[0].stop - o[0].start <= 6 and 9 <= o[1].stop - o[1].start <= 46:
            marsh[min(N - 1, int(o[0].start / FULL * N)), min(N - 1, int(o[1].start / FULL * N))] += 1
    bare = (~(dark | red | blue)).astype(np.float32)
    tint = gaussian_filter((R - B) * bare, 14) / np.maximum(gaussian_filter(bare, 14), .05)
    q = 4  # the lines are followed at a quarter of the size
    small = lambda m: m.reshape(FULL // q, q, FULL // q, q).any((1, 3))
    k = FULL / q / (HI - LO)
    line, wet = small(dark), sea[::q, ::q]
    cost = np.where(line, 1.0, np.where(wet, 60.0, 9.0))
    ways = []
    for i in range(64):
        near = [j for j in range(i + 1, 64) if np.abs(COORD[i] - COORD[j]).max() < 325]
        for j, p in zip(near, follow(cost, k, COORD[i], [COORD[j] for j in near], 330) if near else []):
            on = line[p[:, 1], p[:, 0]].mean()
            u = p / k + LO
            far = np.hypot(*np.diff(u, axis=0).T).sum()
            past = min(np.hypot(*(u - COORD[z]).T).min() for z in range(64) if z not in (i, j))
            if on > .93 and far < 1.55 * np.hypot(*(COORD[i] - COORD[j])) and past > 13: ways.append((far, i, j, u))
    ways.sort(key=lambda w: w[0])
    dist = np.full((64, 64), np.inf)
    np.fill_diagonal(dist, 0)
    rails = []
    for far, i, j, u in ways:  # a line that others already make up is left out
        if dist[i, j] < far * 1.14: continue
        rails.append((i, j, u))
        dist = np.minimum(dist, np.minimum(dist[:, [i]] + far + dist[[j], :], dist[:, [j]] + far + dist[[i], :]))
    cost = np.where(small(B - R > 45), 1.0, np.where(wet, 4.0, 12.0))
    streams = []
    for name, (_, ll) in RIVERS.items():  # the rivers that hold up an army, from point to point along the blue
        p = place(ll).clip(LO + 1, HI - 1)
        for a_, b_ in zip(p[:-1], p[1:]): streams.append(follow(cost, k, a_, [b_], np.abs(a_ - b_).max() + 25)[0] / k + LO)
    out = {"road": squares(red & (size > 700)), "track": squares(red & (size <= 260) & (size > 25)), "sea": squares(sea), "marsh": marsh, "tint": squares(tint),
           "wet": wet, "rails": np.array(rails, object), "streams": np.array(streams + [None], object)[:-1]}
    np.savez_compressed(path, **out)
    return out


img = stitch()
got = read(img)
lon, lat = lonlat(PX)
use = np.asarray(Image.open(os.path.join(RAW, "landuse_1960_5E-60E_40N-68N.png")))
use = use[((68 - lat) * 100).astype(int).clip(0, 2799), ((lon - 5) * 100).astype(int).clip(0, 5499)]
del lon, lat
forest = (use >= 40) & (use < 50)
land = (use != 77) & (use != 0)
share = lambda m: gaussian_filter(squares(m), .6) / np.maximum(gaussian_filter(squares(land), .6), .05)
wood, crop = share(forest).clip(0, 1), share(use == 22).clip(0, 1)

# The ground of the rules. cells: . open, w wood, m marsh, h hills, s water, r river.
# ways: 0 none, 1 track, 2 road. rail: 1 along a railway. wood, field: tenths of the square.
idx = lambda q: (int((q[0] - LO) // CELL), int((q[1] - LO) // CELL))
inside = lambda c: 0 <= c[0] < N and 0 <= c[1] < N
def trace(grid, q, ch):
    last = None
    for a, b in zip(q[:-1], q[1:]):
        for t in np.linspace(0, 1, max(2, int(np.hypot(*(b - a)) / 2) + 1)):
            c = idx(a + (b - a) * t)
            if inside(c):
                grid[c[1], c[0]] = ch
                if last and c[0] != last[0] and c[1] != last[1]: grid[c[1], last[0]] = ch  # no diagonal gaps
                last = c
cells = np.full((N, N), ".")
cells[wood > .5] = "w"
cells[gaussian_filter(got["marsh"], .9) > 1.7] = "m"
cells[got["tint"] > 62] = "h"
for q in got["streams"]: trace(cells, np.asarray(q, float), "r")
# Sweden and Finland take no part: nobody marches there
neutral = Image.new("L", (N * 4, N * 4), 0)
for q in ([(5, 72), (24.2, 72), (24.2, 65), (19.6, 60.8), (20.2, 58.8), (20.0, 56.7), (17.0, 55.4), (5, 55.0)], [(19.4, 65), (19.4, 59.9), (21.5, 59.6), (24.5, 59.85), (27.4, 60.05), (28.9, 60.15), (30.6, 61.0), (31.4, 62.5), (31, 65)]):
    ImageDraw.Draw(neutral).polygon([tuple((v - LO) / CELL * 4) for v in place(q)], fill=255)
sea = (got["sea"] > .5) | (np.asarray(neutral.resize((N, N), Image.BOX)) > 127)
cells[sea] = "s"
ways = np.where(got["road"] > .035, 2, np.where(got["track"] > .012, 1, 0))
rail = np.zeros((N, N), int)
shapes = []
for i, j, u in got["rails"]:
    u = np.asarray(u, float)
    u = np.column_stack([gaussian_filter1d(u[:, k], 4, mode="nearest") for k in (0, 1)])
    u = np.vstack([COORD[i], u[6:-6:6], COORD[j]])
    trace(rail, u, 1)
    shapes.append({"a": int(i), "b": int(j), "p": u.round(1).tolist()})
json.dump(shapes, open(os.path.join(ROOT, "data/campaign_roads.json"), "w"), separators=(",", ":"))
for q in COORD:
    cells[idx(q)[1], idx(q)[0]] = "."
    ways[idx(q)[1], idx(q)[0]] = 2
mid = np.stack(np.meshgrid(*[LO + (np.arange(N) + .5) * CELL] * 2), -1).reshape(-1, 2)
fronts = []
for f in FRONTS:  # the squares to the west of the line
    p = place(f)
    m = Image.new("L", (N * 4, N * 4), 0)
    ImageDraw.Draw(m).polygon([(-9e3, -9e3)] + [(p[0][0], -9e3)] + [tuple((q - LO) / CELL * 4) for q in p] + [(p[-1][0], 9e3), (-9e3, 9e3)], fill=255)
    fronts.append("".join("0" if v > 127 else "1" for v in np.asarray(m.resize((N, N), Image.BOX)).ravel()))
row = lambda g: "".join(str(v) for v in np.asarray(g).ravel())
json.dump({"n": N, "km": round(KM, 4), "cities": COORD.round(1).tolist(), "cells": row(cells), "ways": row(ways), "rail": row(rail), "wood": row((wood * 9.99).astype(int)),
           "field": row((crop * 9.99).astype(int)), "fronts": fronts, "lines": [place(f).round(1).tolist() for f in FRONTS]}, open(os.path.join(ROOT, "data/campaign_ground.json"), "w"))
print({c: int((cells == c).sum()) for c in ".wmhsr"}, "road", int((ways == 2).sum()), "track", int((ways == 1).sum()), "railways", len(shapes), "km/unit", round(KM, 3))
for s in range(2): print([NAMES[n] for n in range(64) if fronts[s][idx(COORD[n])[1] * N + idx(COORD[n])[0]] == "0"])
if "--read" in sys.argv: sys.exit()

# ---------------------------------------------------------------- printing
K = PX / (HI - LO)
P = lambda q: [((x - LO) * K, (y - LO) * K) for x, y in q]
W_ = lambda w: max(1, int(round(w * K)))
base = np.asarray(Image.fromarray(img).resize((PX, PX), Image.LANCZOS), np.float32) / 255
grey = base.mean(-1, keepdims=True)
base = grey + (base - grey) * .74  # sun and damp have been at the inks
# The woods: a green plate of the printer's, in the same dots as the sea, under all the lines.
wet = np.asarray(Image.fromarray((got["wet"] * 255).astype(np.uint8)).resize((PX, PX), Image.BILINEAR), np.float32) / 255
dense = gaussian_filter(forest.astype(np.float32), 3.2) * (1 - wet)
y, x = np.mgrid[0:PX, 0:PX].astype(np.float32)
dots = .5 + .25 * (np.cos((x + y) * 1.02) + np.cos((x - y) * 1.02))
del x, y
tone = np.clip((dense - .30) / .28, 0, 1)
rim = np.clip(1 - np.abs(dense - .42) / .07, 0, 1) * .16
g = (tone * (.38 + .44 * dots) + rim)[..., None]
base *= 1 - g * (1 - np.array([.44, .70, .36], np.float32))
del dots, dense, tone, rim, g, wet
sheet = Image.fromarray((base.clip(0, 1) * 255).astype(np.uint8)).convert("RGBA")
ink = Image.new("RGBA", (PX, PX), (0, 0, 0, 0))
g = ImageDraw.Draw(ink)
f = font("cour.ttf", W_(8))  # the staff's grid
for i in range(1, 11):
    q = LO + i * (HI - LO) / 11
    g.line(P([(q, LO + 12), (q, HI - 12)]), fill=(50, 44, 60, 70), width=W_(.4))
    g.line(P([(LO + 12, q), (HI - 12, q)]), fill=(50, 44, 60, 70), width=W_(.4))
g.rectangle(P([(LO, LO)]) + P([(HI, LO + 11)]), fill=(232, 220, 190, 255))
g.rectangle(P([(LO, HI - 11)]) + P([(HI, HI)]), fill=(232, 220, 190, 255))
g.rectangle(P([(LO, LO)]) + P([(LO + 11, HI)]), fill=(232, 220, 190, 255))
g.rectangle(P([(HI - 11, LO)]) + P([(HI, HI)]), fill=(232, 220, 190, 255))
for i in range(11):
    q = LO + (i + .5) * (HI - LO) / 11
    g.text(P([(q, LO + 5.6)])[0], "ABCDEFGHIJK"[i], font=f, fill=(40, 32, 60, 255), anchor="mm")
    g.text(P([(LO + 5.6, q)])[0], str(i + 1), font=f, fill=(40, 32, 60, 255), anchor="mm")
g.rectangle(P([(LO + 11, LO + 11)]) + P([(HI - 11, HI - 11)]), outline=(38, 30, 62, 255), width=W_(1.6))
fo = font("georgiab.ttf", W_(12.5))  # the staff has overprinted the cities it cares about
for n, (x, y) in enumerate(COORD):
    X, Y = P([(x, y)])[0]
    for r, c in ((6.0, (34, 26, 44, 255)), (4.4, (240, 228, 196, 255)), (2.4, (34, 26, 44, 255))): g.ellipse([X - r * K, Y - r * K, X + r * K, Y + r * K], fill=c)
    g.text((X, Y + 17 * K), NAMES[n], font=fo, fill=(26, 20, 34, 255), anchor="mm", stroke_width=W_(2.0), stroke_fill=(238, 226, 196, 238))
sheet.alpha_composite(ink)
base = np.asarray(sheet.convert("RGB"), np.float32) / 255
old = paper(PX, PX, (200, 200, 200), 6, [(False, 1 / 3), (False, 2 / 3), (True, .5)], 1.0)[:PX, :PX].astype(np.float32) / (200 / 255)
base = base * old * np.array([.875, .90, .845], np.float32)
Image.fromarray((base.clip(0, 1) * 255).astype(np.uint8)).save(os.path.join(ROOT, "assets/ui/menu/map_campaign.jpg"), quality=86)
print("printed", PX)
