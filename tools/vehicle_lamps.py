"""Where the driving lamps of the vehicles are -> data/vehicle_lamps.json (read by scripts/world/living_light.gd).

    python tools/vehicle_lamps.py

AT holds the middle of each lamp as seen from the front, in the metres of the model (x to the right of the vehicle,
y up). How far forward the glass is comes from the mesh, so a lamp never burns in the air: a lamp with no mesh
behind it stops the script. Vehicles whose model has no lamp (KV, StuG, Pz II, Marder, ISU-152) are left out.
"""
import json
import os
import struct

import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
HALFTRACK = [(.86, 1.11), (-.86, 1.08)]
PZ4 = [(-1.14, 1.59)]
AT = {
    "bt7": [(1.02, 1.145), (-1.02, 1.145)], "t26": [(-.72, 1.12), (.72, 1.12)], "t40": [(-.759, 1.129), (.759, 1.129)],
    "t60": [(-.6, 1.07), (.6, 1.07)], "t34": [(-1.19, 1.43)], "t34_85": [(-1.17, 1.40)], "ot34": [(-1.17, 1.41)],
    "su85": [(-1.28, 1.43)], "su76": [(-1.02, 1.12)], "zsu37": [(-1.06, 1.17)], "is2": [(.98, 1.361)],
    "pz38t": [(-.8, 1.136)], "pz3": [(.86, 1.35), (-.86, 1.35)], "pz4": PZ4, "pz4_h": PZ4, "brummbar": PZ4, "wirbelwind": PZ4,
    "panther": [(-1.24, 1.63)], "tiger1": [(.03, 1.83)], "puma": [(.98, 1.24), (-.98, 1.206)],
    "sdkfz251": HALFTRACK, "sdkfz251_2": HALFTRACK, "sdkfz251_9": HALFTRACK, "sdkfz251_16": HALFTRACK,
    "sdkfz250": [(.77, 1.06), (-.77, 1.06)], "sdkfz222": [(.55, .97), (-.55, .97)], "sdkfz7_1": [(.66, 1.27), (-.66, 1.226)],
    "horch70": [(-.717, .984)], "kubelwagen": [(.59, .84), (-.59, .84)], "opel_blitz": [(-.655, 1.057), (.655, 1.057)],
    "panzerwerfer": [(-.72, 1.24), (.72, 1.206)], "ba10": [(-.62, 1.12), (.62, 1.12)], "ba64": [(-.62, 1.09)],
    "gaz67": [(.42, .95), (-.42, .95)], "gaz_aaa_4m": [(.40, 1.09), (-.40, 1.09)], "zis5": [(-.385, 1.115), (.385, 1.115)],
    "bm13_zis6": [(.40, 1.10), (-.40, 1.10)], "studebaker": [(-.62, 1.281), (.62, 1.281)], "bm13_katyusha": [(-.62, 1.281), (.62, 1.281)],
    "m3_scout": [(.55, 1.21), (-.55, 1.21)], "m3_halftrack": [(.57, 1.27), (-.57, 1.27)],
}


def hull(kind):
    data = open(os.path.join(ROOT, "assets/models/vehicles", kind + ".glb"), "rb").read()
    n = struct.unpack("<I", data[12:16])[0]
    doc, body = json.loads(data[20:20 + n]), data[28 + n:]
    node = next(x for x in doc["nodes"] if x.get("name") == "Hull")
    out = []
    for prim in doc["meshes"][node["mesh"]]["primitives"]:
        acc = doc["accessors"][prim["attributes"]["POSITION"]]
        view = doc["bufferViews"][acc["bufferView"]]
        out.append(np.ndarray((acc["count"], 3), "<f4", body, view.get("byteOffset", 0) + acc.get("byteOffset", 0), (view.get("byteStride", 12), 4)))
    return np.concatenate(out) * np.array(node.get("scale", [1, 1, 1])) + np.array(node.get("translation", [0, 0, 0]))


def main():
    out = {}
    for kind, lamps in sorted(AT.items()):
        pts = hull(kind)
        out[kind] = []
        for x, y in lamps:
            near = pts[(np.hypot(pts[:, 0] - x, pts[:, 1] - y) < 0.075) & (pts[:, 2] < 0.5)]
            if len(near) < 6:
                raise SystemExit("%s: no lamp at %.2f %.2f" % (kind, x, y))
            z = float(near[:, 2].min())
            out[kind].append([x, y, round(z, 3)])
            print("%-14s %6.2f %5.2f  z %.3f  (nose %.2f, %d points)" % (kind, x, y, z, pts[:, 2].min(), len(near)))
    with open(os.path.join(ROOT, "data/vehicle_lamps.json"), "w", newline="\n") as f:
        f.write("{\n" + ",\n".join('"%s": %s' % (k, json.dumps(v)) for k, v in out.items()) + "\n}\n")


main()
