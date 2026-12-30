"""Fits data/vehicles.json to the vehicles converted from real models (tools/blender/real_vehicles).

The converter measures each model (axles, turret ring, muzzle, flat plates for the markings) into
tools/blender/real_vehicles/measures.json. This copies those measurements into every vehicle that uses the
model and leaves armour, guns, crew and speeds alone. Run it last, after tank_data.py and wave2_vehicles_data.py:

    python tools/real_vehicles.py
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from tank_data import links_for  # noqa: E402

DATA = os.path.join(HERE, "..", "data", "vehicles.json")
MEASURES = os.path.join(HERE, "blender", "real_vehicles", "measures.json")
GERMAN = ("pz", "stug", "panther", "tiger", "wirbel", "brumm", "marder", "opel",
          "sdkfz", "puma", "panzerwerfer", "kubel", "horch")


def main():
    data = json.load(open(DATA, encoding="utf-8"))
    m = json.load(open(MEASURES, encoding="utf-8"))
    for vid, v in data.items():
        if not isinstance(v, dict) or v.get("model") not in m:
            continue
        model = v["model"]
        q = m[model]
        g = v["gear"]
        for k in ("front_x", "front_y", "front_z", "front_r", "cross", "cross_lean", "num"):
            g.pop(k, None)
        g.update(q["gear"])
        if model.startswith(GERMAN) and "cross" in q:
            g["cross"] = q["cross"]
            g["cross_lean"] = q.get("cross_lean", 0.0)
        if "num" in q:
            g["num"] = q["num"]
        if "cmd" in q:
            g["cmd"] = q["cmd"]
            g["hatch_open"] = 1.9
        v["turret"]["pos"] = [round(x, 3) for x in q["turret"]]
        if q.get("muzzle"):
            v["muzzle"] = round(q["muzzles"].get(v.get("gun_model"), q["muzzle"]), 2)
        v.update(q.get("def", {}))
        lo, hi = q["hull"]
        v["length"] = round(hi[2] - lo[2], 2)
        v["width"] = round(max(hi[0], -lo[0], g["track_x"] + g["track_w"] / 2) * 2, 2)
        if g.get("wheeled"):
            g["links"] = 0
        else:
            g["links"] = links_for(g)
            v["track_top"] = round(max([g["sprocket"][1] + g["sprocket"][2], g["idler"][1] + g["idler"][2]]
                                       + [r[1] + r[2] for r in g["rollers"]]) + g["link_t"], 2)
    json.dump(data, open(DATA, "w", encoding="utf-8", newline="\n"), indent=2, ensure_ascii=False)
    print("fitted", sum(1 for v in data.values() if isinstance(v, dict) and v.get("model") in m), "vehicles to", len(m), "models")


if __name__ == "__main__":
    main()
