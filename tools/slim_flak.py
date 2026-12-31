"""Thins the four 2 cm barrels of the Wirbelwind: the source model has them three times too thick.

python tools/slim_flak.py        # once, on a freshly baked assets/models/vehicles/wirbelwind.glb
confs.py uses slim() when the vehicle is baked anew.
"""
import json
import struct
import sys

# axes of the barrels as (x, y), from the pivot of Gun_flakvierling
AXES = ((-0.4012, 0.2490), (0.2933, 0.2560), (-0.4065, -0.0755), (0.2880, -0.0685))
FRONT, REACH, KEEP = -0.20, 0.108, 0.36


def slim(x, y, z):
    if z < FRONT:
        for ax, ay in AXES:
            dx, dy = x - ax, y - ay
            r = (dx * dx + dy * dy) ** 0.5
            if r < REACH:
                return ax + dx * KEEP, ay + dy * KEEP, z
    return x, y, z


def main(path):
    b = bytearray(open(path, "rb").read())
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    node = [k for k in j["nodes"] if k.get("name") == "Gun_flakvierling"][0]
    for p in j["meshes"][node["mesh"]]["primitives"]:
        a = j["accessors"][p["attributes"]["POSITION"]]
        v = j["bufferViews"][a["bufferView"]]
        at = 28 + n + v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", 12)
        pts = [struct.unpack_from("<3f", b, at + i * step) for i in range(a["count"])]
        tip = [q for q in pts if q[2] < -1.4]
        if max(min(((q[0] - x) ** 2 + (q[1] - y) ** 2) ** 0.5 for x, y in AXES) for q in tip) < 0.06:
            sys.exit("already slim")
        for i, q in enumerate(pts):
            struct.pack_into("<3f", b, at + i * step, *slim(*q))
    open(path, "wb").write(b)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "assets/models/vehicles/wirbelwind.glb")
