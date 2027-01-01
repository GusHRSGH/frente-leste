"""The country of the grand campaign in relief: heights, rivers, woods, towns, roads and provinces.

    ComfyUI_windows_portable/python_embeded/python.exe tools/campaign_relief.py [--preview=FILE]

Needs, in raw/ (not in Git; docs/CREDITS.md says where they come from):
  raw/terrain_tiles/8_X_Y.png   AWS Terrain Tiles, zoom 8, 14-45.5 E, 43-62.5 N (heights from SRTM, GMTED2010,
                                ETOPO1 and EU-DEM).
  raw/landuse_1960_5E-60E_40N-68N.png   cut out of HILDA+ v1.0, the year 1960 (Winkler et al., CC BY 4.0).
Writes, over the same square and in the same projection as tools/campaign_map.py (-20 to 1190 both ways):
  data/campaign_relief.bin      2048 x 2048 heights, zlib, 16 bits: (metres + 200) * 10
  assets/campaign/slopes.webp    the fall of the land east and south, and how deep each place lies
  assets/campaign/cover.webp     woods, fields, marsh
  assets/campaign/woods.png     the woods once more, small, for whoever plants the trees
  assets/campaign/lines.png     how far to the nearest water's edge, to the nearest province border
  assets/campaign/provinces.png whose province a place is, its number in two bytes (0 none)
  data/campaign_country.json    towns, rivers, roads, provinces
"""
import heapq, json, math, os, re, sys, zlib
import numpy as np
from PIL import Image, ImageDraw
from scipy.interpolate import LinearNDInterpolator
from scipy.ndimage import distance_transform_edt, gaussian_filter, gaussian_filter1d, label, map_coordinates
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import Delaunay

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
RAW = os.path.join(ROOT, "raw")
LO, HI = -20.0, 1190.0
BIG, MID_, SMALL = 4096, 2048, 1024
rng = np.random.default_rng(1941)

# The projection, the cities and the fronts are those of campaign_map.py: read from it, never copied.
src = open(os.path.join(HERE, "campaign_map.py"), encoding="utf8").read()
ns = {"np": np, "math": math, "LO": LO, "HI": HI, "LinearNDInterpolator": LinearNDInterpolator, "map_coordinates": map_coordinates}
exec(src[src.index("LL = np.array"):src.index("RIVERS = {")], ns)
exec(src[src.index("RIVERS = {"):src.index("def stitch")], ns)
LL, RIVERS, FRONTS, place, lonlat, KM = (ns[k] for k in ("LL", "RIVERS", "FRONTS", "place", "lonlat", "KM"))
NAMES = re.findall(r'"([^"]+)"', open(os.path.join(ROOT, "scripts/core/front_model.gd"), encoding="utf8").read().split("const NAMES=[")[1].split("]")[0])

# ---------------------------------------------------------------- heights
X0, X1, Y0, Y1 = 137, 160, 70, 94
dem = np.zeros(((Y1 - Y0 + 1) * 256, (X1 - X0 + 1) * 256), np.float32)
for x in range(X0, X1 + 1):
    for y in range(Y0, Y1 + 1):
        a = np.asarray(Image.open(os.path.join(RAW, "terrain_tiles", f"8_{x}_{y}.png")).convert("RGB"), np.float32)
        dem[(y - Y0) * 256:(y - Y0 + 1) * 256, (x - X0) * 256:(x - X0 + 1) * 256] = a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768
lon, lat = lonlat(BIG)
col = (lon + 180) / 360 * 65536 - X0 * 256 - .5
row = (1 - np.arcsinh(np.tan(np.radians(lat))) / np.pi) / 2 * 65536 - Y0 * 256 - .5
H = map_coordinates(dem, [row, col], order=1, mode="nearest").astype(np.float32)
del dem, row, col
use = np.asarray(Image.open(os.path.join(RAW, "landuse_1960_5E-60E_40N-68N.png")))
# the survey's squares are a kilometre wide: their edges are frayed
fray = lambda s, k: gaussian_filter(rng.standard_normal((BIG, BIG)).astype(np.float32), s) * k
wx, wy = fray(3, .05) + fray(9, .17), fray(3, .03) + fray(9, .10)
use = use[((68 - lat + wy) * 100).astype(int).clip(0, 2799), ((lon + wx - 5) * 100).astype(int).clip(0, 5499)]
del wx, wy
print("heights", H.min(), H.max(), flush=True)
shrink = lambda a, n: a.reshape(n, a.shape[0] // n, n, a.shape[1] // n).mean((1, 3))

# ---------------------------------------------------------------- water
low = H < .6
tag = label(low)[0]
size = np.bincount(tag.ravel())
size[0] = 0
sea = (size > 60000)[tag]
lake = use == 77
for w, e, s_, n_ in ((32.9, 35.0, 46.6, 47.85), (31.3, 33.6, 48.95, 49.85), (30.2, 30.9, 50.5, 51.4), (33.3, 35.0, 48.4, 49.1), (30.4, 31.7, 49.7, 50.3)):
    lake &= ~((lon > w) & (lon < e) & (lat > s_) & (lat < n_))  # the dams on the Dnieper are younger than the war
tag = label(gaussian_filter(lake.astype(np.float32), 1.5) > .5)[0]
size = np.bincount(tag.ravel())
size[0] = 0
lake = (size > 260)[tag]
deep = sea | lake
del tag, low

# Where the rain goes: the land is filled up from the sea, and every square runs to the one it was reached from.
h = shrink(H, SMALL).astype(np.float64)
for w, ll in RIVERS.values():  # the great ones may cut through what the satellites saw as dams and woods
    p = (place(ll) - LO) / (HI - LO) * SMALL
    m = Image.new("L", (SMALL, SMALL), 0)
    ImageDraw.Draw(m).line([tuple(q) for q in p], fill=255, width=9)
    near = np.asarray(m) > 0
    h[near] -= 3.0
s_ = shrink(sea.astype(np.float32), SMALL) > .5
n = SMALL
flat, done, to = h.ravel().tolist(), bytearray(n * n), np.full(n * n, -1, np.int64)
heap = []
for k in np.flatnonzero(s_.ravel()): done[k] = 1
ring = gaussian_filter(s_.astype(np.float32), 1) > .05
for k in np.flatnonzero((ring & ~s_).ravel()):
    heap.append((flat[k], int(k))); done[k] = 1
for k in range(n):
    for c in (k, (n - 1) * n + k, k * n, k * n + n - 1):
        if not done[c]: heap.append((flat[c] + 4.0, c)); done[c] = 1
heapq.heapify(heap)
order = []
while heap:
    v, c = heapq.heappop(heap)
    order.append(c)
    y, x = divmod(c, n)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if (dy or dx) and 0 <= y + dy < n and 0 <= x + dx < n:
                d = c + dy * n + dx
                if not done[d]:
                    done[d] = 1
                    to[d] = c
                    heapq.heappush(heap, (max(flat[d], v + 1e-4 * (1.4 if dy and dx else 1)), d))
acc = np.ones(n * n)
for c in reversed(order):
    if to[c] >= 0: acc[to[c]] += acc[c]
print("rain", int(acc.max()), flush=True)
LEAST = 1500  # squares of 2.7 km2
up = {}
for c in np.flatnonzero((acc > LEAST) & (to >= 0)): up.setdefault(int(to[c]), []).append(int(c))
mouths = [c for c in np.flatnonzero(acc > LEAST) if to[c] < 0]
rivers, todo = [], [(int(c), None) for c in mouths]
while todo:
    c, start = todo.pop()
    line = [start] if start is not None else []
    while True:
        line.append(c)
        more = sorted(up.get(c, []), key=lambda q: -acc[q])
        for q in more[1:]: todo.append((q, c))
        if not more: break
        c = more[0]
    if len(line) < 14: continue
    a = np.array(line)
    p = np.column_stack([a % n + .5, a // n + .5]) / n * (HI - LO) + LO
    w = np.sqrt(acc[a]) * .0125
    wob = gaussian_filter1d(rng.standard_normal(p.shape), 2.2, axis=0) * 1.5
    wob[:2] = wob[-2:] = 0
    q = p + wob
    for k in (0, 1): q[:, k] = gaussian_filter1d(q[:, k], 1.7, mode="nearest")
    q[0], q[-1] = p[0], p[-1]
    rivers.append({"p": q, "w": gaussian_filter1d(w, 6, mode="nearest").clip(.35, 4.2) * (np.arange(len(q))[::-1] / 22 + .12).clip(0, 1)})
print("rivers", len(rivers), flush=True)
K = BIG / (HI - LO)
ss = Image.new("L", (BIG, BIG), 0)
g = ImageDraw.Draw(ss)
for r in rivers:
    t = np.arange(len(r["p"]))
    e = np.linspace(0, t[-1], t[-1] * 4 + 1)
    x, y, w = (np.interp(e, t, v) for v in (*((r["p"] - LO) * K).T, r["w"] * K / 2))
    for a, b, c in zip(x, y, w): g.ellipse([a - c, b - c, a + c, b + c], fill=255)
river = gaussian_filter(np.asarray(ss, np.float32), 1.1) > 127
water = deep | river

def shore(m, reach):
    """128 at the edge, more inside, one step for each part of `reach` pixels."""
    d = distance_transform_edt(m) - distance_transform_edt(~m)
    return (128 + gaussian_filter(d.astype(np.float32), .7) / reach * 127).clip(0, 255).astype(np.uint8)

edge = shore(water, 24.0)
# ---------------------------------------------------------------- what stands on it
COAST = distance_transform_edt(~water) / K
forest = gaussian_filter(((use >= 40) & (use < 50)).astype(np.float32), 1.1)
crop = gaussian_filter((use == 22).astype(np.float32), 1.6)
slope = np.hypot(*np.gradient(gaussian_filter(H, 2)))
gz = np.load(os.path.join(RAW, "campaign_read.npz"), allow_pickle=True)
m_ = Image.fromarray(gaussian_filter(gz["marsh"], .9).astype(np.float32)).resize((BIG, BIG), Image.BICUBIC)
marsh = ((np.asarray(m_) - .9) / 1.6).clip(0, 1) * (1 - (slope / 6).clip(0, 1))
marsh = np.maximum(marsh, (1 - COAST / 2.2).clip(0, 1) * .45 * (slope < 2))
towns = []
for k, (name, q) in enumerate(zip(NAMES, place(LL))): towns.append([name, float(q[0]), float(q[1]), 4 if name in ("Moscow", "Leningrad", "Kyiv", "Warsaw") else 3, k])
for line in open(os.path.join(HERE, "campaign_places.txt"), encoding="utf8"):
    if line.startswith("#") or not line.strip(): continue
    name, x, y, r = line.rsplit(None, 3)
    q = place([(float(x), float(y))])[0]
    if LO + 6 < q[0] < HI - 6 and LO + 6 < q[1] < HI - 6 and min(math.hypot(q[0] - t[1], q[1] - t[2]) for t in towns) > 7.0: towns.append([name, float(q[0]), float(q[1]), int(r), -1])
pix = lambda q, k: (int(np.clip((q[1] - LO) / (HI - LO) * k, 0, k - 1)), int(np.clip((q[0] - LO) / (HI - LO) * k, 0, k - 1)))
yy, xx = np.mgrid[-60:61, -60:61]
for t in towns:  # no town stands in the water or in the wood
    near = np.hypot(yy, xx)
    y, x = pix(t[1:3], BIG)
    y, x = np.clip(y, 60, BIG - 61), np.clip(x, 60, BIG - 61)
    a = (slice(y - 60, y + 61), slice(x - 60, x + 61))
    if t[4] < 0:
        good = np.where(COAST[a] > .9 + .25 * t[3], near, 1e9)
        b = np.unravel_index(good.argmin(), good.shape)
        if good[b] < 1e8: t[1], t[2] = (x + b[1] - 60 + .5) / K + LO, (y + b[0] - 60 + .5) / K + LO
    forest[a] *= ((near / K - 1.3 * t[3]) / 3.0).clip(0, 1)
    marsh[a] *= ((near / K - 1.3 * t[3]) / 3.0).clip(0, 1)
print("towns", len(towns), flush=True)

# ---------------------------------------------------------------- roads
n = 605
k_ = n / (HI - LO)
pick = lambda a: a[(np.arange(n) * BIG / n).astype(int)][:, (np.arange(n) * BIG / n).astype(int)]
w605, f605, s605, m605 = pick(deep), pick(forest), pick(slope), pick(marsh)
r605 = np.asarray(Image.fromarray(river).resize((n, n), Image.BOX)) > 0

def graph(cost):
    I = np.arange(n * n).reshape(n, n)
    r, q, v = [], [], []
    for dy, dx, f in ((0, 1, 1.0), (1, 0, 1.0), (1, 1, 2 ** .5), (1, -1, 2 ** .5)):
        a = (slice(0, n - dy), slice(max(0, -dx), n - max(0, dx)))
        b = (slice(dy, n), slice(max(0, dx), n - max(0, -dx)))
        r.append(I[a].ravel()); q.append(I[b].ravel()); v.append(((cost[a] + cost[b]) * f / 2).ravel())
    return coo_matrix((np.concatenate(v), (np.concatenate(r), np.concatenate(q))), shape=(n * n, n * n)).tocsr()

P = np.array([t[1:3] for t in towns])
pairs = set()
for tri in Delaunay(P).simplices:
    for a, b in ((0, 1), (1, 2), (0, 2)): pairs.add(tuple(sorted((int(tri[a]), int(tri[b])))))
keep = []
for a, b in pairs:  # Gabriel's rule: nobody else lies between the two
    d = np.hypot(*(P[a] - P[b]))
    near = np.hypot(*(P - (P[a] + P[b]) / 2).T) < d / 2 * .93
    near[[a, b]] = False
    if d < 130 and not near.any(): keep.append((a, b))
cost = 1 + f605 * .5 + (s605 * .10).clip(0, 5) + m605 * 1.6 + w605 * 60 + r605 * 3 + gaussian_filter(rng.standard_normal((n, n)), 3) * 2.2
cost = cost.clip(.35)
G = graph(cost)
roads = []
node = lambda q: pix(q, n)[0] * n + pix(q, n)[1]
by = {}
for a, b in keep: by.setdefault(a, []).append(b)
starts = sorted(by)
for part in range(0, len(starts), 40):
    some = starts[part:part + 40]
    D, pre = dijkstra(G, directed=False, indices=[node(P[a]) for a in some], return_predecessors=True, limit=900)
    for i, a in enumerate(some):
        for b in by[a]:
            c, line = node(P[b]), []
            if not np.isfinite(D[i, c]): continue
            while c >= 0: line.append(c); c = pre[i, c]
            line = np.array(line[::-1])
            if w605.ravel()[line].mean() > .12: continue
            q = np.column_stack([line % n + .5, line // n + .5]) / k_ + LO
            for z in (0, 1): q[:, z] = gaussian_filter1d(q[:, z], 1.6, mode="nearest")
            q = np.vstack([P[a], q[2:-2:2], P[b]])
            roads.append({"p": q, "main": min(towns[a][3], towns[b][3]) >= 2 or max(towns[a][3], towns[b][3]) >= 3})
print("roads", len(roads), flush=True)

# ---------------------------------------------------------------- provinces
nobody = w605.copy()
im = Image.new("L", (n, n), 0)
for q in ([(5, 72), (24.2, 72), (24.2, 65), (19.6, 60.8), (20.2, 58.8), (20.0, 56.7), (17.0, 55.4), (5, 55.0)], [(19.4, 65), (19.4, 59.9), (21.5, 59.6), (24.5, 59.85), (27.4, 60.05), (28.9, 60.15), (30.6, 61.0), (31.4, 62.5), (31, 65)]):
    ImageDraw.Draw(im).polygon([tuple((v - LO) * k_) for v in place(q)], fill=255)
nobody |= np.asarray(im) > 127
side = np.zeros((n, n), int)
for k, f in enumerate(FRONTS):
    p = place(f)
    im = Image.new("L", (n, n), 0)
    ImageDraw.Draw(im).polygon([(-9e3, -9e3)] + [(p[0][0], -9e3)] + [tuple((q - LO) * k_) for q in p] + [(p[-1][0], 9e3), (-9e3, 9e3)], fill=255)
    side += (np.asarray(im) > 127) * (k + 1)
line = np.zeros((n, n), bool)
line[1:] |= side[1:] != side[:-1]
line[:, 1:] |= side[:, 1:] != side[:, :-1]
big = np.zeros((n, n), bool)
im = Image.new("L", (n, n), 0)
for r in rivers:
    for a, b, w in zip(r["p"][:-1], r["p"][1:], r["w"]):
        if w > 1.1: ImageDraw.Draw(im).line([tuple((a - LO) * k_), tuple((b - LO) * k_)], fill=255, width=2)
big = np.asarray(im) > 0
cost = 1 + line * 16.0 + big * 9.0 + (s605 * .06).clip(0, 2) + (gaussian_filter(rng.standard_normal((n, n)), 5) * 6).clip(-.5, 1.4)
cost[nobody] = 1e4
seeds = []
for t in towns:
    y, x = pix(t[1:3], n)
    if nobody[y, x]: continue
    if all(math.hypot(t[1] - s[1], t[2] - s[2]) > (15 if t[4] < 0 else 0) for s in seeds): seeds.append([t[0], t[1], t[2], t[3], t[4]])
free = np.column_stack(np.nonzero(~nobody))
D = np.full((n, n), 1e9)
gy, gx = np.mgrid[0:n, 0:n]
for s in seeds: D = np.minimum(D, np.hypot(gx / k_ + LO - s[1], gy / k_ + LO - s[2]))
while True:  # the empty country between them, filled up evenly
    E = np.where(nobody, 0, D)
    b = np.unravel_index(E.argmax(), E.shape)
    if E[b] < 31: break
    q = (b[1] / k_ + LO, b[0] / k_ + LO)
    seeds.append(["", q[0], q[1], 0, -1])
    D = np.minimum(D, np.hypot(gx / k_ + LO - q[0], gy / k_ + LO - q[1]))
G = graph(cost)
for _ in range(3):  # whoever got next to nothing gives it to the others
    _, _, own = dijkstra(G, directed=False, indices=[node(s[1:3]) for s in seeds], min_only=True, return_predecessors=True)
    num = np.zeros(n * n, np.int32)
    for k, s in enumerate(seeds): num[node(s[1:3])] = k + 1
    ids = num[own.clip(0)].reshape(n, n)
    ids[nobody] = 0
    size = np.bincount(ids.ravel(), minlength=len(seeds) + 1)[1:] / k_ ** 2
    if size.min() >= 260: break
    seeds = [s for s, a in zip(seeds, size) if a >= 260 or s[4] >= 0]
solid = ids.copy()
for v in range(1, len(seeds) + 1):  # one piece each: scraps go to the sea or to a neighbour
    part, c = label(ids == v)
    if c > 1:
        z = np.bincount(part.ravel()); z[0] = 0
        solid[(part > 0) & (part != z.argmax()) & (z[part] < 30)] = 0
ids = solid
# and the same at full size, its steps rounded off
near = distance_transform_edt(ids == 0, return_indices=True)[1]
full = ids[near[0], near[1]]  # also under the water, so that no border needs a shore
yy, xx = np.mgrid[0:BIG, 0:BIG].astype(np.float32)
j = lambda a: np.clip(np.round(a), 0, n - 1).astype(int)
wob = gaussian_filter(rng.standard_normal((2, 1024, 1024)).astype(np.float32), (0, 3, 3)) * 7.0
wob = [np.asarray(Image.fromarray(w).resize((BIG, BIG), Image.BICUBIC)) for w in wob]
ID = full[j((yy + .5) * n / BIG - .5 + wob[0]), j((xx + .5) * n / BIG - .5 + wob[1])]
for _ in range(2):  # a place goes with most of those around it
    best, who = np.zeros((BIG, BIG), np.int8), ID.copy()
    sh = [np.roll(ID, (dy * 3, dx * 3), (0, 1)) for dy in (-1, 0, 1) for dx in (-1, 0, 1)]
    for a in sh:
        c = sum((a == b).astype(np.int8) for b in sh)
        m = c > best
        best[m], who[m] = c[m], a[m]
    ID = who
del sh, wob
cut = np.zeros((BIG, BIG), bool)
cut[1:] |= ID[1:] != ID[:-1]
cut[:, 1:] |= ID[:, 1:] != ID[:, :-1]
border = (gaussian_filter(distance_transform_edt(~cut).astype(np.float32), .8) * 255 / 24).clip(0, 255).astype(np.uint8)
none = np.asarray(Image.fromarray(nobody & ~w605).resize((BIG, BIG), Image.BILINEAR).convert("L")) > 127
ID = np.where(none, 0, ID)
provs = []
touch = {}
for a, b in ((full[1:], full[:-1]), (full[:, 1:], full[:, :-1])):
    m = (a != b) & ~(nobody[1:] | nobody[:-1] if a.shape[0] < n else nobody[:, 1:] | nobody[:, :-1])
    for u, v in zip(a[m], b[m]): touch.setdefault(int(u), set()).add(int(v)); touch.setdefault(int(v), set()).add(int(u))
WAY = ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
taken = {}
for v, s in enumerate(seeds, 1):
    m = ids == v
    y, x = np.nonzero(m)
    if s[0]: c = (s[1], s[2])
    else: c = ((x.mean() + .5) / k_ + LO, (y.mean() + .5) / k_ + LO) if len(x) else (s[1], s[2])
    name = s[0]
    if not name:
        t = min((t for t in towns), key=lambda t: math.hypot(t[1] - c[0], t[2] - c[1]))
        way = WAY[int(round(math.atan2(c[1] - t[2], c[0] - t[1]) / (math.pi / 4))) % 8]
        name = f"{t[0]}, {way}"
        taken[name] = taken.get(name, 0) + 1
        if taken[name] > 1: name += f" {taken[name]}"
    provs.append({"name": name, "p": [round(c[0], 1), round(c[1], 1)], "city": s[4], "size": s[3], "area": int(round(m.sum() / k_ ** 2)), "next": sorted(touch.get(v, [])),
                  "wood": round(float(f605[m].mean()), 2) if len(x) else 0, "marsh": round(float(m605[m].mean()), 2) if len(x) else 0, "high": round(float(H[::BIG // 512, ::BIG // 512].mean()) * 0 + float(pick(H)[m].mean())) if len(x) else 0})
print("provinces", len(provs), "areas", np.percentile([p["area"] for p in provs], [0, 10, 50, 90, 100]), flush=True)

# ---------------------------------------------------------------- written down
os.makedirs(os.path.join(ROOT, "assets/campaign"), exist_ok=True)
out = lambda n: os.path.join(ROOT, "assets/campaign", n)
bed = H.copy()
bed[sea] = np.minimum(bed[sea], -2)
small = shrink(bed, MID_)
TALL, DEEP = .0125, -.55  # metres of the 3D world for a metre of height (seventeen times too much, or nobody would see a hill), and where the sea bed ends
open(os.path.join(ROOT, "data/campaign_relief.bin"), "wb").write(zlib.compress(np.maximum(small * TALL, DEEP).astype("<f2").tobytes(), 9))
dry = np.where(water, 0, 1)
gy, gx = np.gradient(gaussian_filter(np.maximum(H, 0), .8))
sq = lambda a: (127.5 + 127.5 * np.sign(a) * np.sqrt(np.abs(a * dry) / 60).clip(0, 1)).round().astype(np.uint8)  # metres in a pixel, small ones told apart best
wide = gaussian_filter(np.maximum(H, 0), 14) - np.maximum(H, 0)
hollow = (127.5 + 127.5 * np.sign(wide) * np.sqrt(np.abs(wide) / 250).clip(0, 1)).astype(np.uint8)
Image.fromarray(np.dstack([sq(gx), sq(gy), hollow])).save(out("slopes.webp"), quality=93, method=4)
u8 = lambda a: (a.clip(0, 1) * 255).astype(np.uint8)
Image.fromarray(np.dstack([u8(forest * (1 - water)), u8(crop * (1 - water)), u8(marsh)])).save(out("cover.webp"), quality=90, method=4)
Image.fromarray(u8(shrink(forest * (1 - water), SMALL))).save(out("woods.png"))
Image.fromarray(np.dstack([edge, border, shore(deep, 90.0)])).save(out("lines.png"))
two = ID[::2, ::2]
Image.fromarray(np.dstack([two & 255, two >> 8, two * 0]).astype(np.uint8)).save(out("provinces.png"))
N = 121
cell = [int(full[int((c // N + .5) * n / N), int((c % N + .5) * n / N)]) for c in range(N * N)]
r1 = lambda a: np.asarray(a).round(1).tolist()
json.dump({"towns": [{"name": t[0], "p": [round(t[1], 1), round(t[2], 1)], "size": t[3], "city": t[4]} for t in towns],
           "rivers": [{"p": r1(r["p"][::2]), "w": r["w"][::2].round(2).tolist()} for r in rivers],
           "roads": [{"p": r1(r["p"]), "main": bool(r["main"])} for r in roads], "provinces": provs, "cells": cell},
          open(os.path.join(ROOT, "data/campaign_country.json"), "w", encoding="utf8"), separators=(",", ":"), ensure_ascii=False)
for f in ("data/campaign_relief.bin", "data/campaign_country.json", "assets/campaign/slopes.webp", "assets/campaign/cover.webp", "assets/campaign/lines.png", "assets/campaign/provinces.png"):
    print(f, os.path.getsize(os.path.join(ROOT, f)) // 1024, "KB")
for a in sys.argv:
    if a.startswith("--preview="):
        t = (shrink(H, MID_) / 350).clip(0, 1)[..., None]
        c = (1 - t) * np.array([.52, .58, .36]) + t * np.array([.55, .45, .32])
        f = shrink(forest, MID_)[..., None]; c = c * (1 - f * .7) + np.array([.12, .22, .10]) * f * .7
        c *= (1 - (shrink((gx + gy).astype(np.float32), MID_) / 30).clip(-.5, .5))[..., None]
        w = shrink(water.astype(np.float32), MID_)[..., None]; c = c * (1 - w) + np.array([.12, .25, .38]) * w
        b = (shrink((border < 9).astype(np.float32), MID_) * .6)[..., None]; c = c * (1 - b)
        im = Image.fromarray((c.clip(0, 1) * 255).astype(np.uint8)); g = ImageDraw.Draw(im); q = MID_ / (HI - LO)
        for r in roads: g.line([tuple((p - LO) * q) for p in r["p"]], fill=(150, 90, 50), width=1)
        for s in FRONTS: g.line([tuple((p - LO) * q) for p in place(s)], fill=(230, 40, 30), width=2)
        for t in towns: g.ellipse([(t[1] - LO) * q - t[3], (t[2] - LO) * q - t[3], (t[1] - LO) * q + t[3], (t[2] - LO) * q + t[3]], fill=(250, 240, 200)); t[3] > 1 and g.text(((t[1] - LO) * q + 5, (t[2] - LO) * q - 5), t[0], fill=(255, 255, 255))
        im.save(a[10:])
# The rules once took the bays of Danzig, Riga and Azov for dry land: what is mostly water here is water there too.
path = os.path.join(ROOT, "data/campaign_ground.json")
old = open(path, encoding="utf8").read()
ground = json.loads(old)
k_ = BIG / N
wet_ = ["s" if deep[int(c // N * k_):int((c // N + 1) * k_), int(c % N * k_):int((c % N + 1) * k_)].mean() > .6 else ch for c, ch in enumerate(ground["cells"])]
for t in towns:
    c = int((t[2] - LO) / 10) * N + int((t[1] - LO) / 10)
    if 0 <= c < N * N: wet_[c] = ground["cells"][c]
print("bays", sum(a != b for a, b in zip(wet_, ground["cells"])))
open(path, "w", encoding="utf8", newline="").write(old.replace(ground["cells"], "".join(wet_)))
