"""Bone weights of head, neck and shoulders, corrected in the finished soldier .glb files.

    python tools/soldier_weights.py [body ...]      every body in assets/models/soldiers by default

Only the weights change; shape, UVs and textures stay. Run it once on a fresh .glb: every further run
softens the shoulders a little more.

The rig used to share head, neck and chest by height alone. A chin hangs lower than the nape, so it
fell into the neck's band and stretched when the man turned his head or aimed, and the tops of the
shoulders turned with the neck. Here the line between head and neck runs under this man's own chin
and rises towards the nape, the neck is only the column in the middle (the collar stays on the
chest), and the shoulder passes from chest to arm without steps.
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np

DIR = Path(__file__).resolve().parent.parent / "assets/models/soldiers"
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
SHOULDER = np.array([0.185, 1.425, 0.0])


class Glb:
    def __init__(self, path):
        raw = Path(path).read_bytes()
        size = struct.unpack("<I", raw[12:16])[0]
        self.head = raw[:28 + size]
        self.doc = json.loads(raw[20:20 + size])
        self.bin = bytearray(raw[28 + size:])

    def view(self, index):
        """The accessor as a writable array on the file's own bytes."""
        a = self.doc["accessors"][index]
        v = self.doc["bufferViews"][a["bufferView"]]
        t = np.dtype(TYPES[a["componentType"]])
        n = WIDTH[a["type"]]
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.ndarray((a["count"], n), t, self.bin, start, (v.get("byteStride") or t.itemsize * n, t.itemsize))

    def save(self, path):
        Path(path).write_bytes(self.head + bytes(self.bin))


def ramp(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def chin_height(p):
    """Underside of the chin: going down the front of the face, where it falls back to the throat."""
    def front(y):
        m = (np.abs(p[:, 0]) < 0.022) & (np.abs(p[:, 1] - y) < 0.009) & (p[:, 2] < 0.0)
        return p[m, 2].min() if m.any() else 0.0
    face = front(1.519)
    y = 1.519
    while y > 1.462 and front(y - 0.005) < face + 0.030:
        y -= 0.005
    return y


def smooth(value, edges, count, where, rounds):
    """Average with the neighbours on the surface, only where asked."""
    n = np.bincount(edges.ravel(), minlength=count).astype(float)
    for _ in range(rounds):
        s = np.bincount(edges[:, 0], value[edges[:, 1]], count) + np.bincount(edges[:, 1], value[edges[:, 0]], count)
        value = np.where(where & (n > 0), 0.5 * value + 0.5 * s / np.maximum(n, 1), value)
    return value


def fix(path):
    g = Glb(path)
    names = [g.doc["nodes"][i]["name"] for i in g.doc["skins"][0]["joints"]]
    bone = {n: i for i, n in enumerate(names)}
    prims = [p for m in g.doc["meshes"] for p in m["primitives"]]
    pos, joints, weights, faces, base = [], [], [], [], 0
    for pr in prims:
        a = pr["attributes"]
        pos.append(np.array(g.view(a["POSITION"])))
        joints.append(g.view(a["JOINTS_0"]))
        weights.append(g.view(a["WEIGHTS_0"]))
        faces.append(np.array(g.view(pr["indices"])).reshape(-1, 3).astype(int) + base)
        base += len(pos[-1])
    p = np.concatenate(pos)
    # one point per place: the file splits them along texture seams
    _, first, same = np.unique(np.round(p / 0.0002).astype(int), axis=0, return_index=True, return_inverse=True)
    same = same.ravel()
    q = p[first]
    n = len(q)
    share = np.zeros((len(p), len(names)))
    j_all, w_all = np.concatenate(joints).astype(int), np.concatenate(weights).astype(float)
    for k in range(4):
        np.add.at(share, (np.arange(len(p)), j_all[:, k]), w_all[:, k])
    share = share[first]
    share /= share.sum(1, keepdims=True)
    f = same[np.concatenate(faces)]
    edges = np.unique(np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), axis=1), axis=0)
    edges = edges[edges[:, 0] != edges[:, 1]]

    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    top = y > 1.24
    # --- arms: the same measured share, without steps from one point to the next
    for side, sx in (("l", -1.0), ("r", 1.0)):
        up, fore = bone["upperarm_" + side], bone["forearm_" + side]
        near = np.linalg.norm(q - SHOULDER * [sx, 1, 1], axis=1) < 0.19
        share[:, up] = smooth(share[:, up], edges, n, near & (share[:, fore] < 0.02), 6)
    arms = share[:, [i for i, b in enumerate(names) if b.startswith(("upperarm", "forearm", "hand", "f0_", "f1_"))]].sum(1)

    # --- head: above a line that starts under the chin and climbs to the nape
    chin = chin_height(p)
    line = chin + 0.050 * ramp(-0.09, 0.03, z)
    side_way = np.hypot(x, z + 0.02)
    head = ramp(line - 0.030, line, y)
    face = (z < -0.05) & (y > chin - 0.004) & (np.abs(x) < 0.085)
    head[face] = 1.0
    # a rolled coat or a shoulder strap can reach the height of the chin: it belongs to the chest
    head *= np.where(y < 1.54, 1.0 - ramp(0.105, 0.135, np.abs(x)), 1.0)
    head = smooth(head, edges, n, top & ~face & (y < line + 0.02) & (y > 1.40), 5)
    # --- neck: the column between collar and head, never the shoulders
    neck = ramp(1.450, 1.515, y) * (1.0 - ramp(0.060, 0.105, side_way))
    neck = smooth(neck, edges, n, top & (y < 1.56) & (y > 1.40), 3)

    band = y > 1.40
    free = 1.0 - arms
    share[band, bone["head"]] = (free * head)[band]
    share[band, bone["neck"]] = (free * (1.0 - head) * neck)[band]
    share[band, bone["chest"]] = (free * (1.0 - head) * (1.0 - neck))[band]
    share[band, bone["jaw"]] = 0.0
    share = np.maximum(share, 0.0)

    order = np.argsort(-share, axis=1)[:, :4]
    keep = np.take_along_axis(share, order, 1)
    keep[keep < 0.004] = 0.0
    keep /= keep.sum(1, keepdims=True)
    start = 0
    for jv, wv in zip(joints, weights):
        part = same[start:start + len(jv)]
        jv[:] = np.where(keep[part] > 0, order[part], 0)
        wv[:] = keep[part]
        start += len(jv)
    g.save(path)
    return chin


if __name__ == "__main__":
    which = sys.argv[1:] or sorted(f.stem for f in DIR.glob("*.glb"))
    for name in which:
        print("%-28s chin %.3f" % (name, fix(DIR / (name + ".glb"))))
