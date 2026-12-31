"""Finds where the crews' things (stowage_kit.py) really fit on each vehicle and writes data/stowage.json.
The same rays find the clear pieces of plate for the turret number and the cross: data/vehicle_marks.json.

    blender -b --factory-startup -P tools/blender/stowage_fit.py [-- t34 kv1 ...]      (no names: all of them)

A piece on a deck needs a flat patch under all of it and must stay under the turret and the gun all the way round; a piece
on a plate needs the plate behind all of it. Hatches, doors, seats, riders' places, numbers and crosses stay clear.
Each vehicle gets several layouts and the game picks one, so two tanks of a kind differ. Rerun it when a model changes.
Entry: [piece, 0 hull / 1 turret, x, y, z, quaternion x, y, z, w], in the game's axes, relative to that part.
"""
import json
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
DIR = os.path.join(ROOT, "assets", "models", "vehicles")
G = 0.04
LAYOUTS = 6
SOVIET = {"t34", "t34_85", "kv1", "kv2", "is2", "t26", "bt7", "t40", "t60", "su76", "su85", "isu152", "zsu37", "ot34", "ba10", "ba64", "gaz67",
          "zis5", "gaz_aaa_4m", "bm13_katyusha", "bm13_zis6", "studebaker", "m3_scout", "m3_halftrack"}
NONE = {"kubelwagen", "horch70", "gaz67", "opel_blitz", "zis5", "studebaker", "gaz_aaa_4m", "bm13_katyusha", "bm13_zis6"}   # open cars and lorries: their men sit all over them
DECK = ["D_roll", "D_roll2", "D_tarp", "D_net", "D_box", "D_boxes", "D_cans", "D_packs", "D_kit", "D_links", "D_cable", "D_tools"]
HANG = ["H_helmet", "H_pack", "H_packs", "H_can", "H_roll", "H_mess", "H_links", "H_shovel", "H_cable"]


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    out = {}
    for o in bpy.data.objects:
        if o.type == "MESH":
            v = np.array([(o.matrix_world @ q.co)[:] for q in o.data.vertices], float)
            out[o.name.split(".")[0]] = (np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1), [tuple(p.vertices) for p in o.data.polygons])
    return out


def tree(parts, names):
    vs, fs, own = [], [], []
    for i, n in enumerate(names):
        k = len(vs)
        vs += [Vector(x) for x in parts[n][0]]
        fs += [tuple(a + k for a in f) for f in parts[n][1]]
        own += [i] * len(parts[n][1])
    return (BVHTree.FromPolygons(vs, fs), own) if fs else (None, own)


def cloud(parts, names):
    """Points over the surfaces, close enough together to stand for them."""
    pts = []
    for n in names:
        v, fs = parts[n]
        for f in fs:
            a = v[f[0]]
            for i in range(1, len(f) - 1):
                b, c = v[f[i]], v[f[i + 1]]
                k = max(1, min(40, int(max(np.linalg.norm(b - a), np.linalg.norm(c - a), np.linalg.norm(c - b)) / G) + 1))
                for s in range(k + 1):
                    for t in range(k + 1 - s):
                        pts.append(a + (b - a) * s / k + (c - a) * t / k)
    return np.array(pts) if pts else np.zeros((0, 3))


def by_radius(pts, at, low):
    """Lowest (or highest) point of something that turns, for each distance from the axis."""
    out = np.full(400, 9.0 if low else -9.0)
    if len(pts):
        r = (np.hypot(pts[:, 0] - at[0], pts[:, 2] - at[2]) / G).astype(int).clip(0, 397)
        for d in (-1, 0, 1):
            (np.minimum if low else np.maximum).at(out, (r + d).clip(0, 399), pts[:, 1])
    return out


class Face:
    """The vehicle seen from one side, as a grid of depths. u, v: axes of the picture; w: towards the viewer."""

    def __init__(k, bvh, own, free, u, v, w, box, g=G):
        k.g = g
        k.u, k.v, k.w = np.array(u, float), np.array(v, float), np.array(w, float)
        c = np.array([[x, y, z] for x in box[0] for y in box[1] for z in box[2]])
        k.u0, k.v0 = (c @ k.u).min() - k.g, (c @ k.v).min() - k.g
        k.nu, k.nv = int(((c @ k.u).max() - k.u0) / k.g) + 2, int(((c @ k.v).max() - k.v0) / k.g) + 2
        k.d = np.full((k.nu, k.nv), np.nan)
        for i in range(k.nu):
            for j in range(k.nv):
                o = k.u * (k.u0 + i * k.g) + k.v * (k.v0 + j * k.g) + k.w * 12
                hit, _n, f, _d = bvh.ray_cast(Vector(o), Vector(-k.w))
                if hit is not None and own[f] < free:
                    k.d[i, j] = np.dot(np.array(hit), k.w)

    def bar(k, c, ru, rv):
        """Keeps a patch round the point c clear."""
        c = np.array(c, float)
        i, j = (c @ k.u - k.u0) / k.g, (c @ k.v - k.v0) / k.g
        k.d[max(0, int(i - ru / k.g)):max(0, int(i + ru / k.g) + 1), max(0, int(j - rv / k.g)):max(0, int(j + rv / k.g) + 1)] = np.nan

    def fit(k, cu, cv, a, lo, hi, slope):
        """A plane under the footprint lo..hi (2D, metres, turned by a) round (cu, cv), or None."""
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + k.g / 2, k.g), np.arange(lo[1], hi[1] + k.g / 2, k.g), indexing="ij")
        ca, sa = math.cos(a), math.sin(a)
        pu, pv = (cu + x * ca - y * sa).ravel(), (cv + x * sa + y * ca).ravel()
        i, j = np.rint((pu - k.u0) / k.g).astype(int), np.rint((pv - k.v0) / k.g).astype(int)
        if i.min() < 0 or j.min() < 0 or i.max() >= k.nu or j.max() >= k.nv:
            return None
        d = k.d[i, j]
        if np.isnan(d).mean() > 0.0:
            return None
        A = np.stack([pu - cu, pv - cv, np.ones_like(pu)], 1)
        s = np.linalg.lstsq(A, d, rcond=None)[0]
        e = d - A @ s
        if e.max() > 0.045 or (e < -0.06).mean() > 0.14 or math.hypot(s[0], s[1]) > math.tan(slope):
            return None
        s[2] += max(0.0, np.percentile(e, 92))
        n = k.w - k.u * s[0] - k.v * s[1]
        return k.u * cu + k.v * cv + k.w * s[2], n / np.linalg.norm(n), (i, j)

    def take(k, ij, more=1):
        for a in range(-more, more + 1):
            for b in range(-more, more + 1):
                k.d[(ij[0] + a).clip(0, k.nu - 1), (ij[1] + b).clip(0, k.nv - 1)] = np.nan


def paint(face, at, w, h):
    """Where a marking w x h really fits near the point at: a smooth piece of plate with nothing on it. Returns
    (scale, 10 x 5 grid of points, top left to bottom right as read from outside), or None."""
    flip = np.dot(np.cross(face.u, face.v), face.w) < 0
    u0, v0 = np.dot(at, face.u), np.dot(at, face.v)
    best = None
    for tol in (0.010, 0.020, 0.045):
        for sc in (1.0, 0.86, 0.74, 0.62):
            a, b = np.meshgrid(np.arange(-w * sc / 2, w * sc / 2 + face.g / 2, face.g), np.arange(-h * sc / 2, h * sc / 2 + face.g / 2, face.g), indexing="ij")
            a, b = a.ravel(), b.ravel()
            A = np.stack([np.ones_like(a), a, b, a * a, a * b, b * b], 1)
            inv = np.linalg.pinv(A)
            for cu in np.arange(u0 - 0.72, u0 + 0.73, 0.04):
                for cv in np.arange(v0 - 0.36, v0 + 0.37, 0.04):
                    q = sc - 0.55 * abs(cu - u0) - 0.9 * abs(cv - v0)
                    if best is not None and q <= best[0]:
                        continue
                    i, j = np.rint((cu + a - face.u0) / face.g).astype(int), np.rint((cv + b - face.v0) / face.g).astype(int)
                    if i.min() < 0 or j.min() < 0 or i.max() >= face.nu or j.max() >= face.nv:
                        continue
                    d = face.d[i, j]
                    if np.isnan(d).any():
                        continue
                    k = inv @ d
                    e = d - A @ k
                    if np.abs(e).max() > tol or abs(k[1]) > 0.9 or abs(k[2]) > 1.3:
                        continue
                    best = (q, sc, cu, cv, k + np.array([max(0.0, e.max()), 0, 0, 0, 0, 0]))
        if best is not None:
            break
    if best is None:
        return None
    _q, sc, cu, cv, k = best
    out = []
    for r in range(5):
        for c in range(10):
            x, y = (c / 9 - 0.5) * w * sc * (-1 if flip else 1), (0.5 - r / 4) * h * sc
            z = k @ np.array([1, x, y, x * x, x * y, y * y])
            out.append(face.u * (cu + x) + face.v * (cv + y) + face.w * z)
    return sc, np.array(out)


def markings(vid, d, parts, names, tp):
    """Number on the turret (one set per turret the model carries) and cross on the hull, laid on the plates."""
    g = d.get("gear", {})
    out = {"num": {}}
    got = []
    if "num" in g:
        n = g["num"]
        tur = [q for q in parts if q.startswith("Turret")]
        for t in tur or ["Hull"]:
            own_parts = [t] if not d.get("casemate") else ["Hull"] + tur
            tt, to = tree(parts, own_parts + [q for q in parts if q.startswith(("Hatch", "TVar_"))])
            v = np.vstack([parts[q][0] for q in own_parts])
            hh = float(np.clip((parts[t][0][:, 1].max() - parts[t][0][:, 1].min()) * 0.34, 0.16, 0.27))
            two = []
            for s in (-1, 1):
                f = Face(tt, to, len(own_parts), (0, 0, 1), (0, 1, 0), (s, 0, 0), [(v[:, i].min(), v[:, i].max()) for i in range(3)], 0.02)
                r = paint(f, np.array([0, tp[1] + n[1], tp[2] + n[2]]), hh * 2.0, hh * 1.12)
                two.append(None if r is None else [round(float(x), 3) for x in (r[1] - tp).ravel()])
                if r is not None:
                    got.append(("t", s, r[1].mean(0), np.ptp(r[1][:, 2]) / 2, np.ptp(r[1][:, 1]) / 2))
                print("  num", vid, t, s, None if r is None else (r[0], r[1].mean(0).round(2).tolist()), flush=True)
            out["num"][t] = two
    if "cross" in g:
        c = g["cross"]
        top = ["Hull"] + [q for q in parts if q.startswith("Skirt_")]
        tt, to = tree(parts, top + [q for q in parts if q.startswith(("Leaf", "Var_", "Beds"))])
        v = np.vstack([parts[q][0] for q in top])
        two = []
        z = c[3] if len(c) > 3 else 0.34
        for s in (-1, 1):
            f = Face(tt, to, len(top), (0, 0, 1), (0, 1, 0), (s, 0, 0), [(v[:, i].min(), v[:, i].max()) for i in range(3)], 0.02)
            r = paint(f, np.array([0, c[1], c[2]]), z, z)
            if r is not None and vid == "opel_blitz":   # the lips of the planks slip between the rays
                r[1][:, 0] = s * 1.124
            two.append(None if r is None else [round(float(x), 3) for x in r[1].ravel()])
            if r is not None:
                got.append(("h", s, r[1].mean(0), np.ptp(r[1][:, 2]) / 2, np.ptp(r[1][:, 1]) / 2))
            print("  cross", vid, s, None if r is None else (r[0], r[1].mean(0).round(2).tolist()), flush=True)
        out["cross"] = two
    return out, got


def quat(x, y, z):
    q = Matrix((x, y, z)).transposed().to_quaternion()
    return [round(q.x, 4), round(q.y, 4), round(q.z, 4), round(q.w, 4)]


def boxes(kit):
    return {n: (v.min(0), v.max(0)) for n, (v, _f) in kit.items()}


def work(vid, d, kit, rnd):
    parts = load(os.path.join(DIR, vid + ".glb"))
    W = d.get("width", 2.5)
    tp = np.array(d.get("turret", {}).get("pos", [0, 9, 0]), float)
    hull = ["Hull"]
    block = [n for n in parts if n.startswith(("Skirt_", "Leaf", "Var_", "Opt_", "FlameGun", "Beds"))]
    tur = [n for n in parts if n.startswith("Turret")]
    if d.get("casemate"):
        hull, tur = hull + tur, []
        block += [n for n in parts if n.startswith("Hatch")]
    turning = [n for n in parts if n.startswith(("Turret", "Hatch", "Gun_", "TVar_", "TOpt_"))]
    tb, own = tree(parts, hull + block)
    a = cloud(parts, [n for n in turning if not n.startswith("Gun_") or not d.get("casemate")])
    gun = cloud(parts, [n for n in parts if n.startswith("Gun_")])
    if len(gun):   # the barrel dips
        p = gun.copy()
        gz = parts[next(n for n in parts if n.startswith("Gun_"))][0][:, 2].max()
        p[:, 1] -= np.maximum(0, gz - p[:, 2]) * math.tan(math.radians(5))
        a = np.vstack([a, p]) if not d.get("casemate") else a
    roof = by_radius(a, tp, True)
    deck_top = by_radius(cloud(parts, hull + block), tp, False)
    hv = parts["Hull"][0]
    box = [(hv[:, i].min(), hv[:, i].max()) for i in range(3)]
    seats = [s[:3] for s in d.get("seats", [])] + [[m.get("at", [0, 0, 0])[i] for i in range(3)] for m in d.get("men", []) if isinstance(m, dict) and "at" in m]
    marks, keep = markings(vid, d, parts, None, tp)
    if vid in NONE:
        return [], marks
    cap = d.get("transport_cap", 4 if d.get("open_riders") else 0)

    def faces():
        out = {"top": Face(tb, own, len(hull), (1, 0, 0), (0, 0, 1), (0, 1, 0), box)}
        t = out["top"]
        if d.get("seats") or d.get("men"):
            z = [s[2] for s in seats] or [box[2][0], box[2][1]]
            t.bar((0, 0, (min(z) + max(z)) / 2), max([abs(s[0]) for s in seats] or [1.0]) + 0.42, (max(z) - min(z)) / 2 + 0.6)
        elif cap:
            sb = d.get("seat_box", [0.78, 0, 0.65, 0.62])
            rows = math.ceil(cap / 2)
            for s in (-1, 1):
                t.bar((s * sb[0], 0, sb[2] + (rows - 1) * sb[3] / 2), 0.30, (rows - 1) * sb[3] / 2 + 0.36)
        for n in parts:   # nothing on a hatch, and nothing where its lid swings
            if n.startswith("Hatch") and d.get("casemate"):
                v = parts[n][0]
                t.bar(v.mean(0), 0.5, 0.5)
        zz = t.v0 + np.arange(t.nv) * G
        xx = t.u0 + np.arange(t.nu) * G
        t.d[np.ix_(np.abs(xx) < W * 0.31, zz < tp[2] - 0.2 if tur else zz < box[2][0] + (box[2][1] - box[2][0]) * 0.45)] = np.nan
        for s in (-1, 1):
            f = Face(tb, own, len(hull), (0, 0, 1), (0, 1, 0), (s, 0, 0), box)
            f.d[:, (f.v0 + np.arange(f.nv) * G) < d.get("track_top", 0.9) + 0.06] = np.nan
            for q in keep:
                if q[0] == "h" and q[1] == s:
                    f.bar(q[2], q[3] + 0.06, q[4] + 0.06)
            out["side%d" % s] = f
        f = Face(tb, own, len(hull), (-1, 0, 0), (0, 1, 0), (0, 0, 1), box)
        f.d[:, (f.v0 + np.arange(f.nv) * G) < d.get("track_top", 0.9)] = np.nan
        out["rear"] = f
        if tur:
            tt, to = tree(parts, tur + [n for n in turning if n not in tur])
            v = np.vstack([parts[n][0] for n in tur])
            bx = [(v[:, i].min(), v[:, i].max()) for i in range(3)]
            for s in (-1, 1):
                f = Face(tt, to, len(tur), (0, 0, 1), (0, 1, 0), (s, 0, 0), bx)
                for q in keep:
                    if q[0] == "t" and q[1] == s:
                        f.bar(q[2], q[3] + 0.05, q[4] + 0.05)
                out["tside%d" % s] = f
            out["trear"] = Face(tt, to, len(tur), (-1, 0, 0), (0, 1, 0), (0, 0, 1), bx)
        return out

    clean = faces()
    layouts = []
    for lay in range(LAYOUTS):
        fc = {n: (lambda q: (setattr(q, "d", f.d.copy()), q)[1])(object.__new__(Face)) for n, f in clean.items()}
        for n, f in clean.items():
            for k in ("u", "v", "w", "u0", "v0", "nu", "nv", "g"):
                setattr(fc[n], k, getattr(f, k))
        got = []
        big = W > 2.6
        su = vid in SOVIET
        deck = DECK + (["D_log"] * 2 if su and big else [])
        rnd.shuffle(deck)
        deck.sort(key=lambda p: p not in ("D_roll", "D_roll2", "D_tarp", "D_net", "D_boxes", "D_log"))   # the big things first
        hang = HANG * 1
        rnd.shuffle(hang)
        thang = [h for h in HANG if h not in ("H_shovel", "H_cable")] + ["H_helmet", "H_packs", "H_links"]
        rnd.shuffle(thang)
        thang.sort(key=lambda p: p not in ("H_roll", "H_packs"))
        open_ = bool(d.get("seats") or d.get("men"))
        wish = [("top", p) for p in deck] + [("H", p) for p in hang] + [("T", p) for p in thang]
        most = {"top": 2 if open_ else 5 if big else 4, "H": 5 if open_ else 3, "T": 4 if big else 3}
        used = {"top": 0, "H": 0, "T": 0}
        for kind, p in wish:
            if used[kind] >= most[kind] or p not in kit or any(g[0] == p for g in got if p != "H_helmet"):
                continue
            lo, hi = kit[p]
            best = None
            for _try in range(260):
                fn = "top" if kind == "top" else rnd.choice([n for n in fc if n != "top" and n.startswith("t") == (kind == "T")] or [None])
                if fn is None:
                    break
                f = fc[fn]
                ok = np.argwhere(~np.isnan(f.d))
                if not len(ok):
                    continue
                i, j = ok[rnd.randrange(len(ok))]
                cu, cv = f.u0 + i * G, f.v0 + j * G
                if kind == "top":
                    a = rnd.choice((0.0, 0.0, math.pi / 2, math.pi)) + rnd.gauss(0, 0.05)
                    r = f.fit(cu, cv, a, (lo[0], lo[2]), (hi[0], hi[2]), math.radians(13))
                    if r is None:
                        continue
                    at, n, ij = r
                    pu, pv = f.u0 + ij[0] * G, f.v0 + ij[1] * G
                    top = np.hypot(pu - tp[0], pv - tp[2]) / G
                    y = at[1] - (n[0] * (pu - at[0]) + n[2] * (pv - at[2])) / n[1] + hi[1]
                    if (y + 0.03 > roof[top.astype(int).clip(0, 399)]).any():
                        continue
                    x = np.array([math.cos(a), 0.0, math.sin(a)])
                    x -= n * np.dot(x, n)
                    x /= np.linalg.norm(x)
                    q = quat(x, n, np.cross(x, n))
                    score = at[2] * 0.35 + abs(at[0]) * 0.25 + rnd.random() * 0.8
                else:
                    r = f.fit(cu, cv, 0.0, (-hi[0], lo[1]), (-lo[0], hi[1]), math.radians(38))
                    if r is None:
                        continue
                    at, n, ij = r
                    up = np.array([0.0, 1.0, 0.0])
                    up -= n * np.dot(up, n)
                    up /= np.linalg.norm(up)
                    q = quat(np.cross(up, -n), up, -n)
                    if kind == "T":
                        r_ = int(np.hypot(at[0] - tp[0] + n[0] * -lo[2], at[2] - tp[2] + n[2] * -lo[2]) / G)
                        if at[1] + lo[1] * up[1] - 0.03 < deck_top[max(0, r_ - 12):r_ + 4].max():
                            continue
                    else:   # under the turret's bustle and the gun
                        c = at + n * -lo[2]
                        r_ = int(np.hypot(c[0] - tp[0], c[2] - tp[2]) / G)
                        if tur and at[1] + hi[1] + 0.03 > roof[max(0, r_ - 8):r_ + 8].min():
                            continue
                    score = rnd.random() + (0.6 if fn.endswith("rear") else 0.0)
                if best is None or score > best[0]:
                    best = (score, fn, at, q, ij)
            if best is None:
                continue
            _s, fn, at, q, ij = best
            fc[fn].take(ij, 1 if kind != "top" else 2)
            used[kind] += 1
            t = kind == "T"
            at = at - tp if t else at
            got.append([p, int(t)] + [round(float(x), 3) for x in at] + q)
        # Branches go on last, over whatever is there; not every crew bothered.
        if lay % 2 == 0:
            f = fc["top"]
            for p in ("D_leaves", "D_leaves2"):
                lo, hi = kit[p]
                for _try in range(200):
                    ok = np.argwhere(~np.isnan(f.d))
                    if not len(ok):
                        break
                    i, j = ok[rnd.randrange(len(ok))]
                    a = rnd.uniform(0, math.tau)
                    r = f.fit(f.u0 + i * G, f.v0 + j * G, a, (lo[0] * 0.55, lo[2] * 0.5), (hi[0] * 0.55, hi[2] * 0.5), math.radians(24))
                    if r is None:
                        continue
                    at, n, ij = r
                    rad = int(np.hypot(at[0] - tp[0], at[2] - tp[2]) / G)
                    if at[1] + hi[1] + 0.02 > roof[max(0, rad - 12):rad + 12].min():
                        continue
                    x = np.array([math.cos(a), 0.0, math.sin(a)])
                    x -= n * np.dot(x, n)
                    x /= np.linalg.norm(x)
                    got.append([p, 0] + [round(float(v), 3) for v in at] + quat(x, n, np.cross(x, n)))
                    f.take(ij, 1)
                    break
        layouts.append(got)
    print("FIT %-14s %s" % (vid, [len(x) for x in layouts]), " ".join(g[0] + ("*" if g[1] else "") for g in layouts[0]), flush=True)
    return layouts, marks


def save(path, rows):
    with open(path, "w", newline="\n") as f:
        f.write("{\n" + ",\n".join('"%s": %s' % (k, json.dumps(v, separators=(",", ":"))) for k, v in sorted(rows.items())) + "\n}\n")


if __name__ == "__main__":
    # Several at once: part=0/4 .. part=3/4 write to a file of their own, then "join" puts them together.
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    part = next((w[5:] for w in want if w.startswith("part=")), "")
    want = [w for w in want if "=" not in w]
    DATA = os.path.join(ROOT, "data")
    F = [os.path.join(DATA, "stowage.json"), os.path.join(DATA, "vehicle_marks.json")]
    now = [json.load(open(f)) if os.path.exists(f) else {} for f in F]
    if want == ["join"]:
        for q in sorted(os.listdir(DATA)):
            if q.startswith("fit_part"):
                for a, b in zip(now, json.load(open(os.path.join(DATA, q)))):
                    a.update(b)
                os.remove(os.path.join(DATA, q))
    else:
        defs = json.load(open(os.path.join(DATA, "vehicles.json"), encoding="utf8"))
        kits = {a: boxes(load(os.path.join(DIR, "kit_%s.glb" % a))) for a in ("de", "su")}
        todo = sorted({d.get("model", k): d for k, d in reversed(list(defs.items())) if isinstance(d, dict)}.items())
        todo = [(k, d) for k, d in todo if os.path.exists(os.path.join(DIR, k + ".glb")) and (not want or k in want)]
        if part:
            i, n = map(int, part.split("/"))
            todo = todo[i::n]
        new = [{}, {}]
        for vid, d in todo:
            new[0][vid], new[1][vid] = work(vid, d, kits["su" if vid in SOVIET else "de"], random.Random(vid))
        if part:
            json.dump(new, open(os.path.join(DATA, "fit_part%d.json" % i), "w"))
            sys.exit()
        for a, b in zip(now, new):
            a.update(b)
    now[0]["opel_blitz"] = [[["X_opel_blitz", 0, 0, 0, 0, 0, 0, 0, 1]]]
    save(F[0], {k: v for k, v in now[0].items() if v})
    save(F[1], now[1])
