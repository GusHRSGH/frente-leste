"""Repairs the paint of finished soldier bodies.

    ..\\ComfyUI_windows_portable\\python_embeded\\python.exe tools/soldier_paint.py SOURCES [body ...]

SOURCES is the folder with the textured .glb files the bodies were made from (see BODIES). Needs torch.
Run it once on a fresh body, then --import.

1. Some triangles came out of the unwrap with almost no room in the picture: one point of colour was
   stretched over a whole back or boot. Others shared their spot with another part of him. They get charts of their own in the empty parts of the picture,
   coloured from the source model, or from the same place on the other detail level.
2. BACKS: the image-to-3D step painted the front on some men's backs. The back view of his reference sheet,
   laid over the source model (raw/views/<body>_<side>.jpg), is painted on what faces backwards.
3. HELMETS, HOODS: smeared helmets and napes, painted from the same sheets; medics get clean armbands.
4. White blots inside the sleeves and behind the bags take the cloth beside them.
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np
import torch
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from soldier_weights import TYPES, WIDTH, Glb, ramp  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
MODELS, PAINT = ROOT / "assets/models/soldiers", ROOT / "assets/textures/soldiers"
VIEWS = MODELS / "raw/views"
DEV = "cuda" if torch.cuda.is_available() else "cpu"
BODIES = {"de_rifleman": "Unnamed project", "de_officer": "de_officer_v2", "de_officer_b": "de_officer_v1"}
BACKS = ["de_crew", "su_crew", "su_crew_b", "su_medic"]
HELMETS = ["de_medic", "de_medic_b", "su_medic", "su_medic_b"]  # and new armbands
# the aid bag at his left hip: its corners on the sheet, and the box it fills on the model (view pixels of 1024)
SATCHELS = {"su_medic": ([(490, 438), (618, 427), (622, 570), (480, 562)], (406, 425, 596, 584)),
            "su_medic_b": ([(487, 438), (602, 432), (608, 570), (480, 580)], (398, 417, 588, 584))}
HOODS = ["su_crew", "su_crew_b"]
MAPS = ["col", "mask", "nrm", "aux"]
SPAN = 1.76 * 1.06  # what a view shows, in metres, round the middle of the man
GAP = 3


def source_of(name):
    if name in BODIES:
        return BODIES[name]
    return name[:-2] + "_v2" if name.endswith("_b") else name + "_v1"


class Body:
    def __init__(self, name):
        self.name, self.g = name, Glb(MODELS / (name + ".glb"))
        prims = [p for m in self.g.doc["meshes"] for p in m["primitives"]]
        assert len(prims) == 1, name
        self.at = {k: np.array(self.g.view(i)) for k, i in prims[0]["attributes"].items()}
        self.tri = np.array(self.g.view(prims[0]["indices"])).reshape(-1, 3).astype(np.int64)
        self.prim = prims[0]
        names = [self.g.doc["nodes"][i]["name"] for i in self.g.doc["skins"][0]["joints"]]
        arm = np.array([n.startswith(("upperarm", "forearm", "hand", "f0_", "f1_")) for n in names])
        head = np.array([n == "head" for n in names])
        j, w = self.at["JOINTS_0"].astype(int), self.at["WEIGHTS_0"]
        self.extra = np.stack([(arm[j] * w).sum(1), (head[j] * w).sum(1)], 1)
        self.maps = {m: np.asarray(Image.open(PAINT / f"{name}_{m}.webp").convert("RGB")).copy() for m in MAPS}
        self.size = self.maps["col"].shape[0]
        for m in MAPS:
            if self.maps[m].shape[0] != self.size:
                self.maps[m] = np.asarray(Image.fromarray(self.maps[m]).resize((self.size, self.size), Image.BICUBIC)).copy()

    def save(self):
        """The file again, with as many vertices as there are now."""
        doc, chunks, views = self.g.doc, [], []

        def put(raw):
            views.append({"buffer": 0, "byteOffset": sum(map(len, chunks)), "byteLength": len(raw)})
            chunks.append(raw + b"\0" * (-len(raw) % 4))
            return len(views) - 1
        mine = {i: k for k, i in self.prim["attributes"].items()}
        for i, a in enumerate(doc["accessors"]):
            t = np.dtype(TYPES[a["componentType"]])
            if i in mine:
                data = self.at[mine[i]].astype(t)
                if mine[i] == "POSITION":
                    a["min"], a["max"] = data.min(0).tolist(), data.max(0).tolist()
            elif i == self.prim["indices"]:
                assert len(self.at["POSITION"]) < 65536 or t == np.uint32
                data = self.tri.reshape(-1, 1).astype(t)
            else:
                data = np.array(self.g.view(i))
            a["count"], a["byteOffset"] = len(data), 0
            old = doc["bufferViews"][a["bufferView"]].get("target")
            a["bufferView"] = put(data.tobytes())
            if old:
                views[-1]["target"] = old
        assert not doc.get("images")
        doc["bufferViews"], body = views, b"".join(chunks)
        doc["buffers"] = [{"byteLength": len(body)}]
        head = json.dumps(doc, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        (MODELS / (self.name + ".glb")).write_bytes(
            b"glTF" + struct.pack("<II", 2, 28 + len(head) + len(body)) + struct.pack("<I", len(head)) + b"JSON" + head
            + struct.pack("<I", len(body)) + b"BIN\0" + body)
        for m, q in (("col", 92), ("mask", 90), ("nrm", 92), ("aux", 90)):
            Image.fromarray(self.maps[m]).save(PAINT / f"{self.name}_{m}.webp", quality=q, method=6)


def raster(uv, tri, vals, size, owner=False):
    """vals carried to every texel; hit says which texels belong to a triangle (its number + 1)."""
    out, hit = np.zeros((size, size, vals.shape[1]), np.float32), np.zeros((size, size), np.int32)
    px = uv * size - 0.5
    for n, f in enumerate(tri):
        a, b, c = px[f]
        lo = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int), 0)
        hi = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1, size)
        d = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if (hi <= lo).any() or abs(d) < 1e-9:
            continue
        X, Y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        w1 = ((X - a[0]) * (c[1] - a[1]) - (Y - a[1]) * (c[0] - a[0])) / d
        w2 = ((b[0] - a[0]) * (Y - a[1]) - (b[1] - a[1]) * (X - a[0])) / d
        w0 = 1 - w1 - w2
        k = (w0 >= -0.01) & (w1 >= -0.01) & (w2 >= -0.01)
        out[Y[k], X[k]] = np.stack([w0[k], w1[k], w2[k]], 1) @ vals[f]
        hit[Y[k], X[k]] = n + 1
    return out, hit


def area(q):
    e, f = q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]
    return np.linalg.norm(np.cross(e, f), axis=1) / 2 if q.shape[2] == 3 else np.abs(e[:, 0] * f[:, 1] - e[:, 1] * f[:, 0]) / 2


def shared(b):
    """Triangles that lie on the same spot of the picture as others: one of them always wears the wrong paint."""
    px = b.at["TEXCOORD_0"][b.tri] * b.size - 0.5
    count, spots = np.zeros((b.size, b.size), np.uint8), []
    for a, c, d in px:
        lo = np.maximum(np.floor(np.minimum(np.minimum(a, c), d)).astype(int), 0)
        hi = np.minimum(np.ceil(np.maximum(np.maximum(a, c), d)).astype(int) + 1, b.size)
        s = (c[0] - a[0]) * (d[1] - a[1]) - (c[1] - a[1]) * (d[0] - a[0])
        if (hi <= lo).any() or abs(s) < 1e-9:
            spots.append(None)
            continue
        X, Y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        w1 = ((X - a[0]) * (d[1] - a[1]) - (Y - a[1]) * (d[0] - a[0])) / s
        w2 = ((c[0] - a[0]) * (Y - a[1]) - (c[1] - a[1]) * (X - a[0])) / s
        k = (w1 > 0.02) & (w2 > 0.02) & (w1 + w2 < 0.98)
        spots.append((Y[k], X[k]))
        count[Y[k], X[k]] += 1
    return np.array([s is not None and len(s[0]) > 0 and (count[s] > 1).mean() > 0.2 for s in spots])


def starved(b):
    """Triangles without room in the picture, and the usual room: uv per metre."""
    big, small = area(b.at["POSITION"][b.tri]), area(b.at["TEXCOORD_0"][b.tri])
    d = np.sqrt(small / np.maximum(big, 1e-12))
    usual = np.median(d)
    hand = (b.extra[b.tri][:, :, 0].mean(1) > 0.5) & (b.at["POSITION"][b.tri][:, :, 1].mean(1) < 0.90)  # fingers share one skin on purpose
    return ((d < usual * 0.3) | shared(b)) & ~hand, usual, big


def charts(b, bad, big):
    """Starved triangles in patches that are flat enough to lie in the picture as seen from one side."""
    p = b.at["POSITION"]
    _, same = np.unique(np.round(p / 0.0002).astype(int), axis=0, return_inverse=True)
    same = same.ravel()
    ids = np.nonzero(bad)[0]
    q = p[b.tri[ids]]
    n = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
    side = np.abs(n).argmax(1) * 2 + (np.take_along_axis(n, np.abs(n).argmax(1)[:, None], 1)[:, 0] > 0)
    up = np.arange(len(ids))

    def root(i):
        while up[i] != i:
            up[i] = up[up[i]]
            i = up[i]
        return i
    edge = {}
    for k, t in enumerate(ids):
        v = same[b.tri[t]]
        for x, y in ((0, 1), (1, 2), (2, 0)):
            key = (min(v[x], v[y]), max(v[x], v[y]), side[k])
            if key in edge:
                up[root(k)] = root(edge[key])
            else:
                edge[key] = k
    r = np.array([root(k) for k in range(len(ids))])
    res = []
    for c in np.unique(r):
        m = r == c
        axis = side[m][0] // 2
        res.append((ids[m], [i for i in range(3) if i != axis], big[ids[m]].sum()))
    return [c for c in sorted(res, key=lambda c: -c[2]) if c[2] > 2e-5]


def make_room(b):
    """Gives the starved triangles their own charts. Returns how much of him they were."""
    bad, usual, big = starved(b)
    if not bad.any():
        return 0.0
    list_ = charts(b, bad, big)
    _, hit = raster(b.at["TEXCOORD_0"], b.tri[~bad], np.zeros((len(b.extra), 1), np.float32), b.size)
    cell = 4 if b.size > 1024 else 2
    n = b.size // cell
    used0 = torch.from_numpy(hit > 0).float()[None, None]
    used0 = torch.nn.functional.max_pool2d(used0, 2 * GAP + 1, 1, GAP)
    used0 = torch.nn.functional.max_pool2d(used0, cell, cell)[0, 0].numpy() > 0
    for scale in (0.9, 0.75, 0.62, 0.5, 0.4, 0.3, 0.22):
        used, places, k = used0.copy(), [], usual * scale
        for tris, ax, _ in list_:
            uv = b.at["POSITION"][b.tri[tris]][:, :, ax] * k
            turn = np.ptp(uv[..., 1]) > np.ptp(uv[..., 0])
            if turn:
                uv = uv[..., ::-1]
            uv = uv - uv.reshape(-1, 2).min(0)
            wh = np.ceil((uv.reshape(-1, 2).max(0) * b.size + 2 * GAP + 1) / cell).astype(int)
            if (wh >= n).any():
                break
            s = np.zeros((n + 1, n + 1), np.int64)
            s[1:, 1:] = used.cumsum(0).cumsum(1)
            w, h = wh
            free = s[h:, w:] - s[:-h, w:] - s[h:, :-w] + s[:-h, :-w] == 0
            if not free.any():
                break
            y, x = np.unravel_index(free.argmax(), free.shape)
            used[y:y + h, x:x + w] = True
            places.append(uv + (np.array([x, y]) * cell + GAP + 0.5) / b.size)
        if len(places) == len(list_):
            break
    else:
        raise SystemExit(f"{b.name}: no room for {len(list_)} charts")
    fresh = []
    for (tris, _, _), uv in zip(list_, places):
        keys = np.unique(b.tri[tris], return_inverse=True)
        old, back = keys[0], keys[1].reshape(-1, 3)
        start = len(b.at["POSITION"])
        for name in b.at:
            b.at[name] = np.concatenate([b.at[name], b.at[name][old]])
        b.extra = np.concatenate([b.extra, b.extra[old]])
        b.at["TEXCOORD_0"][start + back.ravel()] = uv.reshape(-1, 2)
        b.tri[tris] = start + back
        fresh.append(tris)
    b.fresh = np.concatenate(fresh)
    b.scale = scale
    return big[bad].sum() / big.sum()


def places(b):
    v = np.concatenate([b.at["POSITION"], b.at["NORMAL"], b.extra], 1).astype(np.float32)
    b.tx, b.hit = raster(b.at["TEXCOORD_0"], b.tri, v, b.size)
    b.tx[..., 3:6] /= np.maximum(np.linalg.norm(b.tx[..., 3:6], axis=2, keepdims=True), 1e-6)
    is_new = np.zeros(len(b.tri) + 1, bool)
    is_new[getattr(b, "fresh", np.zeros(0, int)) + 1] = True
    b.new = is_new[b.hit]


def nearest(q, qn, p, pn, cell=0.05, margin=0.04):
    """Index of the closest point that also faces the same way. Looks square by square of his height and width."""
    a, b = (np.concatenate([s, n * 0.035], 1).astype(np.float32) for s, n in ((q, qn), (p, pn)))
    at, dis = np.zeros(len(a), np.int64), np.full(len(a), 9.0, np.float32)
    tile = np.floor(a[:, :2] / cell).astype(np.int64)
    order = np.lexsort((tile[:, 0], tile[:, 1]))
    cuts = np.nonzero(np.diff(tile[order], axis=0).any(1))[0] + 1
    rows = np.argsort(b[:, 1])
    ys = b[rows, 1]
    for g in np.split(order, cuts):
        if not len(g):
            continue
        lo = tile[g[0]] * cell - margin
        hi = lo + cell + 2 * margin
        near = rows[np.searchsorted(ys, lo[1]):np.searchsorted(ys, hi[1])]
        near = near[(b[near, 0] > lo[0]) & (b[near, 0] < hi[0])]
        if not len(near):
            near = np.arange(0, len(b), max(1, len(b) // 100000))
        pool = torch.from_numpy(b[near]).to(DEV)
        for h in np.array_split(g, len(g) // 1500 + 1):
            part = torch.from_numpy(a[h]).to(DEV)
            best, idx = torch.full((len(h),), 9.0, device=DEV), torch.zeros(len(h), dtype=torch.long, device=DEV)
            for s in range(0, len(pool), 100000):
                d, i = torch.cdist(part, pool[s:s + 100000]).min(1)
                m = d < best
                best[m], idx[m] = d[m], i[m] + s
            at[h], dis[h] = near[idx.cpu().numpy()], best.cpu().numpy()
        del pool, part, d, i
    if DEV == "cuda":
        torch.cuda.empty_cache()
    return at, dis


def source_cloud(path, size=1024):
    """The source model as coloured points, standing where the game body stands."""
    import io
    g = Glb(path)
    pr = [p for m in g.doc["meshes"] for p in m["primitives"]][0]
    P, N, U = (np.array(g.view(pr["attributes"][k])) for k in ("POSITION", "NORMAL", "TEXCOORD_0"))
    v = g.doc["bufferViews"][g.doc["images"][0]["bufferView"]]
    im = Image.open(io.BytesIO(bytes(g.bin[v.get("byteOffset", 0):][:v["byteLength"]]))).convert("RGB")
    s = 1.76 / np.ptp(P[:, 1])
    P = np.stack([-P[:, 0] * s, (P[:, 1] - P[:, 1].min()) * s, -P[:, 2] * s], 1)
    N = N * [-1, 1, -1]
    out, hit = raster(U % 1.0, np.array(g.view(pr["indices"])).reshape(-1, 3).astype(int), np.concatenate([P, N], 1).astype(np.float32), size)
    c = np.asarray(im.resize((size, size), Image.LANCZOS))[hit > 0]
    q = out[hit > 0]
    q[:, 3:6] /= np.maximum(np.linalg.norm(q[:, 3:6], axis=1, keepdims=True), 1e-6)
    return q, c


def settle(b, cloud, colour):
    """Sets the source on the body front to back (the depth was moved when he was rigged)."""
    m = (b.hit > 0) & ~b.new & (b.tx[..., 6] < 0.1)
    q = b.tx[m][::97]
    trunk = np.abs(cloud[:, 0]) < 0.21
    for _ in range(12):
        i, d = nearest(q[:, :3], q[:, 3:6], cloud[trunk][::5, :3], cloud[trunk][::5, 3:6])
        cloud[:, :3] += np.median((q[:, :3] - cloud[trunk][::5][i, :3])[d < 0.12], 0)
    return float(np.median(d))


def fill(b, other, cloud, colour):
    """Paints the new charts."""
    q = b.tx[b.new]
    if not len(q):
        return
    clouds = [(o.tx[k], {m: o.maps[m][k] for m in MAPS}) for o in (b, other) for k in [(o.hit > 0) & ~o.new]]
    p = np.concatenate([c[0] for c in clouds])
    i, d = np.zeros(len(q), np.int64), np.full(len(q), 9.0, np.float32)
    for arm in (False, True):  # a hand hangs right beside the trousers
        m, pool = (q[:, 6] > 0.5) == arm, np.nonzero((p[:, 6] > 0.5) == arm)[0]
        if m.any():
            j, d[m] = nearest(q[m][:, :3], q[m][:, 3:6], p[pool][:, :3], p[pool][:, 3:6])
            i[m] = pool[j]
    for m in ("col", "mask", "aux"):
        b.maps[m][b.new] = np.concatenate([c[1][m] for c in clouds])[i]
    b.maps["nrm"][b.new] = (128, 128, 255)
    near = np.abs(cloud[:, 0]) < 0.24
    j, e = nearest(q[:, :3], q[:, 3:6], cloud[near][:, :3], cloud[near][:, 3:6])
    # trunk, head and legs stand as they did in the source; the arms were let down
    take = (q[:, 6] < 0.05) & (e < 0.03) & (d > 0.004)
    now = b.maps["col"][b.new]
    take &= colour[near][j].mean(1) > now.mean(1) * 0.6  # the source is black where nobody could see
    now[take] = colour[near][j][take]
    # patches the source left dark are lifted to the cloth around them
    m = (b.hit > 0) & ~b.new
    near_by, me = (np.unique(np.concatenate([np.round(s[:, :3] / 0.06), np.sign(s[:, 5:6])], 1).astype(int) + 100, axis=0, return_inverse=True) for s in (b.tx[m], q))
    light = np.bincount(near_by[1].ravel(), b.maps["col"][m].mean(1)) / np.bincount(near_by[1].ravel())
    table = {tuple(c): v for c, v in zip(near_by[0].tolist(), light)}
    around = np.array([table.get(tuple(c), 0.0) for c in me[0].tolist()])[me[1].ravel()]
    own = now.mean(1) + 1.0
    lift = np.where((own < around * 0.72) & (q[:, 7] < 0.3), around / own, 1.0).clip(1, 4)
    b.maps["col"][b.new] = (now * lift[:, None]).clip(0, 255).astype(np.uint8)


def lin(c):
    c = c / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055) * 255.0


def view_of(name, side):
    return np.asarray(Image.open(VIEWS / f"{name}_{side}.jpg").convert("RGB")).astype(np.float32)


def sample(view, q, side, mid):
    """What the picture taken from that side shows at every point."""
    a = {"back": q[:, 0] - mid[0], "front": mid[0] - q[:, 0], "left": q[:, 2] - mid[2], "right": mid[2] - q[:, 2]}[side]
    pic = torch.from_numpy(view).permute(2, 0, 1)[None]
    at = torch.from_numpy(np.stack([a / SPAN * 2, -(q[:, 1] - mid[1]) / SPAN * 2], 1).astype(np.float32))[None, None]
    return torch.nn.functional.grid_sample(pic, at, mode="bicubic", align_corners=False)[0, :, 0].T.clamp(0, 255).numpy()


def seen_from(q, side):
    """Only what the eye on that side reaches (arms do not count: they stood elsewhere in the picture)."""
    a, dep = {"back": (q[:, 0], q[:, 2]), "front": (q[:, 0], -q[:, 2]), "left": (q[:, 2], -q[:, 0]), "right": (q[:, 2], q[:, 0])}[side]
    n = 260
    u, v = ((a / SPAN + 0.5) * n).astype(int).clip(0, n - 1), ((0.5 - (q[:, 1] - 0.88) / SPAN) * n).astype(int).clip(0, n - 1)
    far = np.full((n, n), -9.0)
    body = q[:, 6] < 0.5
    np.maximum.at(far, (v[body], u[body]), dep[body])
    return 1.0 - ramp(0.03, 0.06, far[v, u] - dep)


def paint_views(b, mid):
    """Backs, helmets and napes from the reference sheet."""
    k = b.hit > 0
    q = b.tx[k]
    x, y, z, nx, nz, arm, head = q[:, 0], q[:, 1], q[:, 2], q[:, 3], q[:, 5], q[:, 6], q[:, 7]
    old = b.maps["col"][k].astype(np.float32)
    mask, aux = b.maps["mask"][k], b.maps["aux"][k]
    hat_old = (y > 1.64) & (mask.sum(1) < 60) & (old.max(1) < 170)
    is_head = head > 0.5
    zone = np.zeros(len(q))
    if b.name.split("_lod1")[0] in HELMETS:  # the whole helmet, and the nape under it
        rim = 1.603 - 0.1 * z
        low = np.where(nz < -0.35, 0.012, 0.0)  # over the brow the skin starts right at the brim
        shell = ramp(-0.016, -0.008, y - rim - low) * ~((mask[:, 0] > 100) & (y < rim + 0.006))
        zone = np.maximum(shell, ramp(0.02, 0.05, z))
    elif b.name.split("_lod1")[0] in HOODS:  # the face and the goggles stay
        edge = np.where(y > 1.60, -0.055, 0.0)
        zone = ramp(-0.012, 0.012, z - edge)
    zone = zone * is_head
    whole = b.name.split("_lod1")[0] in HELMETS
    turn = {"back": nz, "front": -nz if whole else nz * 0, "left": -nx, "right": nx}
    total, new = np.zeros(len(q)), np.zeros((len(q), 3))
    for side, n in turn.items():
        s = (ramp(0.05, 0.9, n) ** 3) * zone
        if side == "back" and b.back:
            s = np.where(is_head, s, ramp(0.10, 0.45, nz) * seen_from(q, "back") * (1.0 - ramp(0.15, 0.6, arm)))
        if s.max() > 0:
            new += sample(view_of(b.name.split("_lod1")[0], side), q, side, mid) * s[:, None]
            total += s
    new /= np.maximum(total, 1e-6)[:, None]
    w = np.where(is_head, zone * (total > 1e-4), total)
    if b.name.startswith("de_crew"):  # his belt is brown in front
        belt = ramp(30, 48, new.mean(1)) * (y > 1.02) * (y < 1.12)
        new = new * (1 + belt[:, None] * (np.array([1.5, 1.02, 0.78]) - 1))
    skin_new = (new[:, 0] - new[:, 2] > 28) & (new.mean(1) > 62) & (y < 1.60) & is_head
    for lo, hi in ((0.0, 0.33), (0.33, 0.88), (0.88, 1.50)):  # boots, legs, tunic
        m = (w > 0.8) & (y >= lo) & (y < hi) & ~is_head
        if m.sum() > 50:
            r = (y >= lo) & (y < hi) & ~is_head
            new[r] = srgb(lin(new[r]) * np.clip(np.median(lin(old[m]), 0) / np.maximum(np.median(lin(new[m]), 0), 1e-3), 0.5, 1.8))
    m = (w > 0.8) & is_head & ~skin_new & (y > 1.62) & (new.max(1) < 170)
    if m.sum() > 50 and hat_old.any():
        r = is_head & ~skin_new
        new[r] = srgb(lin(new[r]) * np.clip(np.median(lin(old[hat_old]), 0).mean() / np.median(lin(new[m]), 0).mean(), 0.6, 1.5))
    b.maps["col"][k] = (old + (new - old) * w[:, None]).clip(0, 255).astype(np.uint8)
    # skin, cloth and leather by the new picture: nothing of the front stays in the other maps
    strong = w > 0.5
    skin = strong & skin_new
    leather = strong & ~is_head & (y > 0.9) & (y < 1.12) & (new[:, 0] - new[:, 1] > np.maximum(9, new[:, 0] * 0.27))
    cloth = strong & ~leather & ~is_head & (y > 0.38)
    good = {}
    for tag, sel in (("cloth", (mask[:, 1] > 200) & ~strong), ("hat", hat_old), ("skin", (mask[:, 0] > 200) & ~strong)):
        good[tag] = np.median(aux[sel], 0) if sel.any() else None
    mask[strong & is_head] = 0
    mask[skin] = (255, 0, 0)
    mask[leather] = 0
    mask[cloth & (y >= 0.84)] = (0, 255, 0)
    mask[cloth & (y < 0.84)] = (0, 0, 255)
    for tag, sel in (("cloth", cloth), ("skin", skin), ("hat", strong & ~skin & is_head), ("hat", leather)):
        if good[tag] is not None:
            aux[sel, 1:] = good[tag][1:]
    b.maps["mask"][k], b.maps["aux"][k] = mask, aux


def armbands(b):
    """The red cross came out bent and smeared: a clean one round each arm, and cloth where it had run."""
    k = b.hit > 0
    q = b.tx[k]
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    c = b.maps["col"][k].astype(np.float32)
    mask, aux = b.maps["mask"][k], b.maps["aux"][k]
    sleeve = (q[:, 6] > 0.5) & (y > 0.98) & (y < 1.42)
    r, g, bl = c.T
    bad = sleeve & (((c.min(1) > 128) & (r - bl < 60)) | ((r - g > 14) & (r - g > 0.32 * r)) | ((r - g > 9) & b.name.startswith("de")))
    # what the smear touched, a finger wide
    i, d = nearest(q[sleeve][:, :3], q[sleeve][:, 3:6] * 0, q[bad][:, :3], q[bad][:, 3:6] * 0)
    bad[np.nonzero(sleeve)[0][d < 0.012]] = True
    good = sleeve & ~bad & (mask[:, 1] > 200)
    rng = np.random.default_rng(7)
    for s in (-1, 1):
        mine = sleeve & (np.sign(x) == s)
        core = mine & (q[:, 6] > 0.9) & (np.abs(y - 1.26) < 0.07)
        cx, cz = (np.percentile(x[core], 2) + np.percentile(x[core], 98)) / 2, (np.percentile(z[core], 2) + np.percentile(z[core], 98)) / 2
        m = mine & bad
        if m.any():  # the same sleeve on its other side
            p = q[m][:, :3] * [1, 1, -1] + [0, 0, 2 * cz]
            n = q[m][:, 3:6] * [1, 1, -1]
            pool = good & (np.sign(x) == s)
            j, _ = nearest(p, n, q[pool][:, :3], q[pool][:, 3:6])
            c[m], mask[m], aux[m, 1:] = c[pool][j], mask[pool][j], aux[pool][j][:, 1:]
        ang = np.arctan2(z - cz, (x - cx) * s)
        rad = np.median(np.hypot(x[core] - cx, z[core] - cz))
        u, v = ang * rad, y - 1.262
        px = 0.0012
        on = mine * (1 - ramp(0.052 - px, 0.052 + px, np.abs(v)))
        au, av = np.abs(u), np.abs(v)
        cross = np.maximum((1 - ramp(0.0105 - px, 0.0105 + px, au)) * (1 - ramp(0.0335 - px, 0.0335 + px, av)),
                           (1 - ramp(0.0105 - px, 0.0105 + px, av)) * (1 - ramp(0.0335 - px, 0.0335 + px, au)))
        weave = 1 + 0.03 * np.sin(u * 2 * np.pi / 0.0021) * np.sin(v * 2 * np.pi / 0.0021) + rng.normal(0, 0.012, len(u))
        dirt = 0.93 + 0.05 * np.sin(u * 61 + 1.3) * np.sin(v * 83 + s) + 0.03 * np.sin(u * 23 - v * 47)
        hem = 1 - 0.16 * (1 - ramp(0.0, 0.0016, np.abs(av - 0.046)))
        linen = np.array([206, 199, 184.0])[None] * (weave * dirt * hem)[:, None]
        red = np.array([150, 30, 30.0])[None] * (weave * dirt)[:, None]
        band = linen + (red - linen) * cross[:, None]
        c = c + (band - c) * on[:, None]
        mask[on > 0.5] = 0
    b.maps["col"][k], b.maps["mask"][k], b.maps["aux"][k] = c.clip(0, 255).astype(np.uint8), mask, aux


def satchel(b, name):
    """His hand had been painted on the bag."""
    corners, (x0, y0, x1, y1) = SATCHELS[name]
    k = b.hit > 0
    q = b.tx[k]
    px, py = (q[:, 2] / SPAN + 0.5) * 1024, (0.5 - (q[:, 1] - 0.88) / SPAN) * 1024
    on = (px > x0) & (px < x1) & (py > y0) & (py < y1) & (q[:, 6] < 0.3) & (q[:, 0] < -0.19)
    w = on * ramp(0.15, 0.45, -q[:, 3]) * seen_from(q, "left")
    s, t = (px - x0) / (x1 - x0), (py - y0) / (y1 - y0)
    c = np.array(corners, float)
    at = c[0] * ((1 - s) * (1 - t))[:, None] + c[1] * (s * (1 - t))[:, None] + c[2] * (s * t)[:, None] + c[3] * ((1 - s) * t)[:, None]
    pic = torch.from_numpy(view_of(name, "left")).permute(2, 0, 1)[None]
    new = torch.nn.functional.grid_sample(pic, torch.from_numpy((at / 512 - 1).astype(np.float32))[None, None], mode="bicubic", align_corners=False)[0, :, 0].T.numpy()
    old = b.maps["col"][k].astype(np.float32)
    b.maps["col"][k] = (old + (new - old) * w[:, None]).clip(0, 255).astype(np.uint8)
    mask, aux = b.maps["mask"][k], b.maps["aux"][k]
    aux[w > 0.5, 1:] = np.median(aux[mask[:, 1] > 200], 0)[1:]
    mask[w > 0.5] = 0
    b.maps["mask"][k], b.maps["aux"][k] = mask, aux


def blots(b):
    """White left inside the sleeves and behind the bags, where the source model could not be seen."""
    k = b.hit > 0
    q = b.tx[k]
    c = b.maps["col"][k].astype(int)
    white = (c.min(1) > 138) & (np.ptp(c, 1) < 50) & (q[:, 7] < 0.3) & (q[:, 1] < 1.38)
    white &= (np.abs(q[:, 0]) > 0.17) if b.name.startswith("de") else (np.abs(q[:, 0]) > 0.05)
    hand = ((q[:, 6] > 0.5) & (q[:, 1] < 0.93)) | (b.maps["mask"][k][:, 0] > 90)  # pale, but his own
    white &= ~hand
    if white.sum() < 40:
        return
    body = q[:, 7] < 0.3
    _, d = nearest(q[body][:, :3], q[body][:, 3:6] * 0, q[white][:, :3], q[white][:, 3:6] * 0)
    bad = np.zeros(len(q), bool)
    bad[np.nonzero(body)[0][d < 0.012]] = True
    bad &= ~hand
    body &= ~hand
    for arm in (False, True):
        m, pool = bad & ((q[:, 6] > 0.5) == arm), ~bad & body & ((q[:, 6] > 0.5) == arm)
        if m.any():
            j, _ = nearest(q[m][:, :3], q[m][:, 3:6], q[pool][:, :3], q[pool][:, 3:6])
            for t in ("col", "mask", "aux"):
                now = b.maps[t][k]
                now[m] = now[pool][j]
                b.maps[t][k] = now
    spot = np.zeros(k.shape, bool)
    spot[k] = bad
    b.new = b.new | spot


def bleed(b):
    """Colour carried past the charts' edges, so that no seam shows when the picture shrinks."""
    have = torch.from_numpy(b.hit > 0).float()[None, None].to(DEV)
    touched = torch.nn.functional.max_pool2d(torch.from_numpy(b.new).float()[None, None].to(DEV), 2 * GAP + 1, 1, GAP) > 0
    for m in MAPS:
        c = torch.from_numpy(b.maps[m].astype(np.float32)).permute(2, 0, 1)[None].to(DEV)
        a, keep = have.clone(), c.clone()
        c = c * a
        for _ in range(GAP + 1):
            s, w = (torch.nn.functional.avg_pool2d(t, 3, 1, 1) for t in (c, a))
            n = (a == 0) & (w > 0)
            c, a = torch.where(n, s / w.clamp_min(1e-6), c), torch.where(n, torch.ones_like(a), a)
        edge = (a > 0) & (have == 0) & (touched | torch.tensor(b.name.split("_lod1")[0] in BACKS + HELMETS + HOODS, device=DEV))
        b.maps[m] = torch.where(edge, c, keep)[0].permute(1, 2, 0).cpu().numpy().round().clip(0, 255).astype(np.uint8)


def run(name, sources):
    pair = [Body(name), Body(name + "_lod1")]
    lost = [make_room(b) for b in pair]
    for b in pair:
        places(b)
    cloud, colour = source_cloud(sources / (source_of(name) + ".glb"))
    off = settle(pair[0], cloud, colour)
    for b, o in (pair, pair[::-1]):
        fill(b, o, cloud, colour)
    mid = (cloud[:, :3].max(0) + cloud[:, :3].min(0)) / 2
    for b in pair:
        b.back = name in BACKS
        if name in BACKS + HELMETS + HOODS:
            paint_views(b, mid)
        if name in HELMETS:
            armbands(b)
        if name in SATCHELS:
            satchel(b, name)
        if name not in HELMETS:  # medics wear white
            blots(b)
        bleed(b)
        b.save()
    print("%-24s starved %.1f%% / %.1f%%, new charts at %.2f / %.2f, source off by %.1f mm%s" % (
        name, 100 * lost[0], 100 * lost[1], getattr(pair[0], "scale", 1), getattr(pair[1], "scale", 1), off * 1000, ", back painted" if pair[0].back else ""), flush=True)


if __name__ == "__main__":
    names = sys.argv[2:] or sorted(f.stem for f in MODELS.glob("*.glb") if not f.stem.endswith("_lod1"))
    if DEV == "cuda":
        torch.cuda.set_per_process_memory_fraction(0.4)  # two at a time fit in 6 GB
    for n in names:
        run(n, Path(sys.argv[1]))
