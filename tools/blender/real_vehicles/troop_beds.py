"""Abre a caçamba dos caminhões de tropa: tira a lona e a carga presas ao casco, põe bancos dos dois lados e os arcos da lona.

    python tools/blender/real_vehicles/troop_beds.py [nome ...]      (Python comum, só numpy)

Rode depois de exportar o modelo de novo e de `leaves.py`, antes do `--import`. Um modelo já aberto (nó `Beds`) é pulado.
Os homens sentam nos bancos: os lugares (`seats`) são escritos em `measures.json` por aqui mesmo.
Peça que sai = ilha solta da malha que cabe inteira num dos blocos de `DROP` [x0,x1, y0,y1, z0,z1] (metros do modelo, -Z frente).
"""
import json, struct, sys, os
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
DIR = os.path.join(HERE, "..", "..", "..", "assets", "models", "vehicles")
BEDS = {  # floor = altura do assoalho; wall = até onde vai a parede por dentro; z = da frente ao fundo; bows = topo dos arcos
    "opel_blitz": dict(drop=[(-1.08, 1.08, 1.45, 2.85, -0.45, 3.28)], floor=1.12, wall=0.98, z=(-0.15, 3.15), bows=2.72, rim=1.78, cab=(-0.75, -0.30, 1.0)),
    "zis5": dict(drop=[(-0.72, 0.72, 1.10, 2.05, 0.38, 3.3)], floor=1.03, wall=1.02, z=(0.45, 3.35), bows=0, rim=1.75),
    "studebaker": dict(drop=[(-1.05, 1.08, 1.60, 2.80, 0.33, 3.5), (-0.72, 0.72, 0.99, 1.90, 0.45, 3.3)], floor=0.96, wall=0.97, z=(0.50, 3.30), bows=2.66, rim=1.62),
}
SEAT = 0.44   # do assoalho ao banco
DEEP = 0.36


def islands(pos, tri):
    _, same = np.unique(np.round(pos, 3), axis=0, return_inverse=True); same = same.reshape(-1)
    t = same[tri]; par = np.arange(same.max() + 1)
    while True:  # each point takes the smallest number among its neighbours until nothing changes
        low = par[t].min(1); new = par.copy()
        for k in range(3): np.minimum.at(new, t[:, k], low)
        new = new[new]
        if (new == par).all(): return par[t[:, 0]]
        par = new


def solid(a, b, uv):
    """Caixa de a até b; cada face usa um pedaço da madeira do assoalho."""
    a, b = np.array(a, float), np.array(b, float); out = []
    for ax in range(3):
        for s in (0, 1):
            n = np.zeros(3); n[ax] = 1 if s else -1; u, w = [(1, 2), (2, 0), (0, 1)][ax]
            q = []
            for cu, cw in ((0, 0), (1, 0), (1, 1), (0, 1)):
                p = np.zeros(3); p[ax] = (b if s else a)[ax]; p[u] = (b if cu else a)[u]; p[w] = (b if cw else a)[w]; q.append(np.concatenate([p, n, uv(p, ax)]))
            if not s: q = q[::-1]
            out += [np.array([q[0], q[1], q[2]]), np.array([q[0], q[2], q[3]])]
    return out


def bow(x, y0, y1, z, uv, r=0.022):
    pts = [(-x, y0), (-x, y1 - 0.32), (-x * 0.88, y1 - 0.10), (-x * 0.62, y1), (x * 0.62, y1), (x * 0.88, y1 - 0.10), (x, y1 - 0.32), (x, y0)]
    ring = []
    for i, p in enumerate(pts):
        a, b = np.array(pts[max(0, i - 1)]), np.array(pts[min(len(pts) - 1, i + 1)]); d = (b - a) / np.linalg.norm(b - a); side = np.array([-d[1], d[0], 0])
        ring.append([(np.array([p[0], p[1], z]) + r * (np.cos(k * np.pi / 3) * side + np.sin(k * np.pi / 3) * np.array([0, 0, 1])), np.cos(k * np.pi / 3) * side + np.sin(k * np.pi / 3) * np.array([0, 0, 1])) for k in range(6)])
    out = []
    v = lambda e: np.concatenate([e[0], e[1], uv(e[0], 0)])
    for i in range(len(ring) - 1):
        for k in range(6):
            a, b, c, d = ring[i][k], ring[i][(k + 1) % 6], ring[i + 1][(k + 1) % 6], ring[i + 1][k]
            for t in ([a, b, c], [a, c, d]):
                t = np.array([v(e) for e in t])
                if np.dot(np.cross(t[1, :3] - t[0, :3], t[2, :3] - t[0, :3]), t[0, 3:6]) < 0: t = t[::-1]
                out.append(t)
    return out


def run(name):
    B = BEDS[name]; path = os.path.join(DIR, name + ".glb"); raw = open(path, "rb").read()
    n = struct.unpack("<I", raw[12:16])[0]; j = json.loads(raw[20:20 + n]); bin_ = bytearray(raw[28 + n:])
    if any(x.get("name") == "Beds" for x in j["nodes"]): print(name, "already open"); return
    def read(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        t = {5126: "<f4", 5123: "<u2", 5125: "<u4"}[a["componentType"]]
        return np.frombuffer(bytes(bin_), t, a["count"] * w, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, w)
    def put(arr, target, kind, ctype, mm=False):
        while len(bin_) % 4: bin_.append(0)
        o = len(bin_); b = arr.tobytes(); bin_.extend(b); j["bufferViews"].append({"buffer": 0, "byteOffset": o, "byteLength": len(b), "target": target})
        a = {"bufferView": len(j["bufferViews"]) - 1, "componentType": ctype, "count": len(arr) if kind != "SCALAR" else arr.size, "type": kind}
        if mm: a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
        j["accessors"].append(a); return len(j["accessors"]) - 1
    hull = next(i for i, x in enumerate(j["nodes"]) if x.get("name") == "Hull"); mesh = j["meshes"][j["nodes"][hull]["mesh"]]; p = mesh["primitives"][0]; at = p["attributes"]
    v = np.hstack([read(at["POSITION"]), read(at["NORMAL"]), read(at["TEXCOORD_0"])]).astype(float); tri = read(p["indices"]).reshape(-1, 3).astype(int)
    isl = islands(v[:, :3], tri); keep = np.ones(len(tri), bool); gone = 0
    for g in np.unique(isl):
        q = v[tri[isl == g]].reshape(-1, 8)[:, :3]; lo, hi = q.min(0), q.max(0)
        if any(lo[0] >= x0 and hi[0] <= x1 and lo[1] >= y0 and hi[1] <= y1 and lo[2] >= z0 and hi[2] <= z1 for x0, x1, y0, y1, z0, z1 in B["drop"]): keep[isl == g] = False; gone += 1
    T = v[tri[keep]]
    # wood for the new parts: the largest triangle of the floor or, failing that, of a side board
    e1, e2 = T[:, 1, :3] - T[:, 0, :3], T[:, 2, :3] - T[:, 0, :3]; nn = np.cross(e1, e2); area = np.linalg.norm(nn, axis=1); c = T[:, :, :3].mean(1); up = nn[:, 1] / np.maximum(area, 1e-9)
    inbed = (np.abs(c[:, 0]) < B["wall"] + .15) & (c[:, 2] > B["z"][0]) & (c[:, 2] < B["z"][1])
    floor = inbed & (up > .9) & (np.abs(c[:, 1] - B["floor"]) < .09)
    print(name, "pieces out", gone, "| floor triangles", int(floor.sum()), "area", round(float(area[floor].sum() / 2), 2), "at", np.round(np.unique(np.round(c[floor][:, 1], 2)), 2)[:6])
    pick = np.where(floor if floor.any() else inbed & (c[:, 1] > 1.1))[0]; k = pick[np.argmax(area[pick])]; w = T[k]
    mid = w[:, 6:8].mean(0); du, dv = (w[1, 6:8] - mid) * .5, (w[2, 6:8] - mid) * .5
    def uv(q, ax):
        s = np.array([[q[2], q[1]], [q[0], q[2]], [q[0], q[1]]][ax]); s = np.sin(s * 2.1)
        return mid + du * s[0] * .5 + dv * s[1] * .5
    new = []; z0, z1 = B["z"]; y = B["floor"] + SEAT; W = B["wall"]
    if floor.sum() == 0 or area[floor].sum() / 2 < 3.0: new += solid((-W, B["floor"] - .04, z0 - .1), (W, B["floor"], z1 + .1), uv)
    for s in (-1, 1):
        for i in range(2):  # two boards a side
            x0, x1 = W - DEEP * (i + 1) / 2 + .01, W - DEEP * i / 2 - .01
            new += solid((min(s * x0, s * x1), y - .04, z0), (max(s * x0, s * x1), y, z1), uv)
        for z in np.linspace(z0 + .15, z1 - .15, 4):
            x0, x1 = W - DEEP + .05, W - DEEP + .10
            new += solid((min(s * x0, s * x1), B["floor"], z - .03), (max(s * x0, s * x1), y - .04, z + .03), uv)
    if B["bows"]:
        for z in np.linspace(z0 + .05, z1 - .02, 4): new += bow(W + .01, B["rim"] - .25, B["bows"], z, uv)
    if "cab" in B:  # the canvas hid that the cab has no back: a plate in the outline of the cab's rear edge
        a, b, y = B["cab"]; q = T.reshape(-1, 8); q = q[(q[:, 2] > a) & (q[:, 2] < b) & (q[:, 1] > y) & (np.abs(q[:, 0]) < 1.0)]; zz = q[:, 2].max() - .02
        kc = np.where((c[:, 2] < b) & (c[:, 1] > y) & (c[:, 1] < 2.0))[0]; w = T[kc[np.argmax(area[kc])]]; mid = w[:, 6:8].mean(0); du, dv = (w[1, 6:8] - mid) * .5, (w[2, 6:8] - mid) * .5
        ring = []; P2 = q[:, :2] - [0, 1.6]; an = np.arctan2(P2[:, 1], P2[:, 0]); far = np.hypot(P2[:, 0], P2[:, 1])
        for g in np.arange(-np.pi, np.pi, np.pi / 16):
            near = np.abs(an - g - np.pi / 32) < np.pi / 16
            if near.any(): i = np.where(near)[0][np.argmax(far[near])]; ring.append(q[i, :2])
        print("   cab outline", np.round(np.array(ring), 2).tolist(), "z", round(float(zz), 2))
        for i in range(len(ring)):
            tr = [np.array([0, 1.6]), ring[i], ring[(i + 1) % len(ring)]]
            for s in (1, -1):
                r = np.array([np.concatenate([[e[0], e[1], zz + .012 * s], [0, 0, s], uv(np.array([e[0], e[1], 0]), 2)]) for e in tr]); new.append(r if s > 0 else r[::-1])
    V = np.concatenate([T.reshape(-1, 8), np.concatenate(new)]).astype("f4"); u, idx = np.unique(np.round(V, 5), axis=0, return_inverse=True); u = u.astype("<f4")
    q = {"attributes": {"POSITION": put(u[:, :3].copy(), 34962, "VEC3", 5126, True), "NORMAL": put(u[:, 3:6].copy(), 34962, "VEC3", 5126), "TEXCOORD_0": put(u[:, 6:8].copy(), 34962, "VEC2", 5126)}, "indices": put(idx.reshape(-1).astype("<u4"), 34963, "SCALAR", 5125)}
    if "material" in p: q["material"] = p["material"]
    mesh["primitives"] = [q]; j["nodes"].append({"name": "Beds"}); j["scenes"][0]["nodes"].append(len(j["nodes"]) - 1)
    while len(bin_) % 4: bin_.append(0)
    j["buffers"][0]["byteLength"] = len(bin_); js = json.dumps(j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
    with open(path, "wb") as f: f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(bin_)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(bin_), 0x004E4942) + bin_)


for k in sys.argv[1:] or BEDS: run(k)


# where the men sit: along both benches, looking across; the tailboard is their door
path = os.path.join(HERE, "measures.json"); text = open(path, encoding="utf-8").read(); m = json.loads(text)
CAP = {"opel_blitz": 10, "zis5": 10, "studebaker": 12}
for k, B in BEDS.items():
    row = CAP[k] // 2; x = round(B["wall"] - DEEP / 2 - .02, 2); z0, z1 = B["z"]; hip = round(B["floor"] + SEAT, 2)
    zs = [round(float(z), 2) for z in np.linspace(z0 + .28, z1 - .28, row)]
    m[k]["def"].update(seats=[[s * x, B["floor"], z, hip, 90 * s] for z in zs for s in (-1, 1)], doors=[[-0.4, round(z1 + .1, 2), B["floor"]], [0.4, round(z1 + .1, 2), B["floor"]]],
                       open_riders=True, side_h=B["rim"])
json.dump(m, open(path, "w", encoding="utf-8", newline="\n"), indent=1)
