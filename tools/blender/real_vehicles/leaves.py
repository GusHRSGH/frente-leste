"""Corta as portas e tampas do casco de um .glb pronto e as deixa como peças `Leaf0`, `Leaf1`... com a origem na dobradiça.

    python tools/blender/real_vehicles/leaves.py [nome ...]      (Python comum, só numpy)

Rode depois de exportar o modelo de novo (um modelo já cortado é pulado) e antes do `--import`.
Cada folha é uma lista de blocos convexos [(nx, ny, nz, d)...], com n·p <= d para dentro, em metros do modelo (+X direita, +Y cima, -Z frente).
O jogo abre as folhas por `leaves` em `measures.json` (`def`): [peça, eixo, graus, portas de `doors` que ela serve].
"""
import json, struct, sys, os
import numpy as np

DIR = os.path.join(os.path.dirname(__file__), "..", "..", "..", "assets", "models", "vehicles")


def box(x0, x1, y0, y1, z0, z1):
    return [(-1, 0, 0, -x0), (1, 0, 0, x1), (0, -1, 0, -y0), (0, 1, 0, y1), (0, 0, -1, -z0), (0, 0, 1, z1)]


def kinked(x0, x1, y0, ym, y1, zt, zm, zb, t=0.075):
    """Traseira em dois planos inclinados: z no alto (y1), na quina (ym) e embaixo (y0)."""
    up, lo = (zm - zt) / (y1 - ym), (zm - zb) / (ym - y0)
    # z >= zt + (y1 - y) * up - t      ->  -z - up*y <= -(zt + y1*up - t)
    a = box(x0, x1, ym, y1, -9, 9)[:4] + [(0, -up, -1, -(zt + y1 * up - t)), (0, 0, 1, 9)]
    b = box(x0, x1, y0, ym, -9, 9)[:4] + [(0, lo, -1, -(zb - y0 * lo - t)), (0, 0, 1, 9)]
    return [a, b]


H251 = [(kinked(-0.49, 0.0, 0.62, 1.18, 1.735, 2.47, 2.76, 2.61), (-0.49, 1.18, 2.70)),
        (kinked(0.0, 0.49, 0.62, 1.18, 1.735, 2.47, 2.76, 2.61), (0.49, 1.18, 2.70))]
LEAVES = {
    "sdkfz251": H251, "sdkfz251_2": H251, "sdkfz251_9": H251,
    "sdkfz250": [(kinked(-0.28, 0.28, 0.62, 1.08, 1.60, 1.65, 1.98, 1.90), (0.28, 1.08, 1.94))],
    "m3_halftrack": [([box(-0.385, 0.365, 0.59, 1.815, 2.96, 9)], (0.365, 1.2, 3.03))],
    "m3_scout": [([box(-0.385, 0.355, 0.58, 1.735, 2.84, 9)], (0.355, 1.15, 2.92))],
    "opel_blitz": [([box(-1.02, 1.0, 1.17, 1.79, 3.24, 9)], (0, 1.17, 3.29))],
    "zis5": [([box(-1.10, 1.10, 0.97, 1.76, 3.44, 9)], (0, 0.97, 3.50))],
    "studebaker": [([box(-0.99, 1.01, 1.09, 1.63, 3.36, 9)], (0, 1.09, 3.42))],
    "kubelwagen": [([box(-9, -0.50, 0.52, 1.085, 0.06, 0.68)], (-0.62, 0.8, 0.06)), ([box(0.50, 9, 0.52, 1.085, 0.06, 0.68)], (0.62, 0.8, 0.06))],
    "horch70": [([box(-0.80, -0.60, 0.50, 1.215, 0.80, 1.36)], (-0.70, 0.9, 0.80)), ([box(0.60, 0.80, 0.50, 1.215, 0.80, 1.36)], (0.70, 0.9, 0.80))],
}


def clip(poly, n, d):
    """(dentro, fora) de um polígono; cada vértice é [posição 3, normal 3, uv 2]."""
    s = poly[:, :3] @ n - d
    if (s <= 1e-6).all(): return poly, None
    if (s >= -1e-6).all(): return None, poly
    i_, o_ = [], []
    for k in range(len(poly)):
        a, b, sa, sb = poly[k], poly[(k + 1) % len(poly)], s[k], s[(k + 1) % len(poly)]
        (i_ if sa <= 0 else o_).append(a)
        if (sa < 0 < sb) or (sb < 0 < sa):
            m = a + (b - a) * (sa / (sa - sb)); i_.append(m); o_.append(m)
    return (np.array(i_) if len(i_) > 2 else None), (np.array(o_) if len(o_) > 2 else None)


def fan(p): return [np.array([p[0], p[i], p[i + 1]]) for i in range(1, len(p) - 1)]


def cut(tris, blocks):
    leaf, rest = [], []
    for t in tris:
        todo = [t]
        for b in blocks:
            nxt = []
            for p in todo:
                outs, cur = [], p
                for x, y, z, d in b:
                    cur, o = clip(cur, np.array([x, y, z], float), d)
                    if o is not None: outs.append(o)
                    if cur is None: break
                if cur is None: nxt.append(p)          # nothing of it inside: keep it whole
                else: leaf += fan(cur); nxt += outs
            todo = nxt
        for p in todo: rest += fan(p) if len(p) > 3 else [p]
    return leaf, rest


def run(name):
    path = os.path.join(DIR, name + ".glb"); raw = open(path, "rb").read()
    n = struct.unpack("<I", raw[12:16])[0]; j = json.loads(raw[20:20 + n]); bin_ = bytearray(raw[28 + n:])
    if any(x.get("name") == "Leaf0" for x in j["nodes"]): print(name, "already cut"); return
    def read(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        t = {5126: "<f4", 5123: "<u2", 5125: "<u4"}[a["componentType"]]; o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        assert "byteStride" not in v or v["byteStride"] == w * np.dtype(t).itemsize
        return np.frombuffer(bytes(bin_), t, a["count"] * w, o).reshape(-1, w)
    def put(arr, target, kind, ctype, mm=False):
        while len(bin_) % 4: bin_.append(0)
        o = len(bin_); b = arr.tobytes(); bin_.extend(b)
        j["bufferViews"].append({"buffer": 0, "byteOffset": o, "byteLength": len(b), "target": target})
        a = {"bufferView": len(j["bufferViews"]) - 1, "componentType": ctype, "count": len(arr) if arr.ndim > 1 else arr.size, "type": kind}
        if mm: a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
        j["accessors"].append(a); return len(j["accessors"]) - 1
    def prim(tris, mat, at=(0, 0, 0)):
        v = np.concatenate(tris).astype("f4"); v[:, :3] -= np.array(at, "f4")
        u, idx = np.unique(np.round(v, 5), axis=0, return_inverse=True); u = u.astype("<f4")
        p = {"attributes": {"POSITION": put(u[:, :3].copy(), 34962, "VEC3", 5126, True), "NORMAL": put(u[:, 3:6].copy(), 34962, "VEC3", 5126), "TEXCOORD_0": put(u[:, 6:8].copy(), 34962, "VEC2", 5126)},
             "indices": put(idx.reshape(-1).astype("<u4"), 34963, "SCALAR", 5125)}
        if mat is not None: p["material"] = mat
        return p
    hull = next(i for i, x in enumerate(j["nodes"]) if x.get("name") == "Hull"); mesh = j["meshes"][j["nodes"][hull]["mesh"]]; assert len(mesh["primitives"]) == 1
    p = mesh["primitives"][0]; at = p["attributes"]
    v = np.hstack([read(at["POSITION"]), read(at["NORMAL"]), read(at["TEXCOORD_0"])]).astype(float); tris = list(v[read(p["indices"]).reshape(-1, 3).astype(int)])
    msg = []
    for i, (blocks, hinge) in enumerate(LEAVES[name]):
        leaf, tris = cut(tris, blocks); msg.append(len(leaf))
        q = np.concatenate(leaf); msg.append([q[:, :3].min(0).round(2).tolist(), q[:, :3].max(0).round(2).tolist()])
        j["meshes"].append({"name": f"Leaf{i}", "primitives": [prim(leaf, p.get("material"), hinge)]})
        j["nodes"].append({"name": f"Leaf{i}", "mesh": len(j["meshes"]) - 1, "translation": list(map(float, hinge))}); j["scenes"][0]["nodes"].append(len(j["nodes"]) - 1)
    mesh["primitives"] = [prim(tris, p.get("material"))]
    while len(bin_) % 4: bin_.append(0)
    j["buffers"][0]["byteLength"] = len(bin_); js = json.dumps(j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(bin_)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(bin_), 0x004E4942) + bin_)
    print(name, msg)


for k in sys.argv[1:] or LEAVES: run(k)
