"""Adds or refreshes the tank entries of data/vehicles.json (run: python tools/tank_data.py).

Sources: published 1941 data (Jentz/Doyle Panzer Tracts, Zaloga, Baryatinsky);
armour is [mm, degrees from vertical], penetration against a vertical plate.
The "gear" block is shared with the Blender scripts (tools/blender/<model>.py):
road wheel z positions, return rollers [z, y, r], sprocket and idler [z, y, r],
track centre x and width, link pitch and thickness; links is worked out here from
the length of the track run. "cross" [x, y, z, size] puts the Balkenkreuz on the hull
sides, "num" [x, y, z, tilt] the turret number, "cmd" the commander in the hatch.
"""
import copy
import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(HERE, "..", "data", "vehicles.json")


def links_for(g):
    """Number of links (even) that wrap the wheels, sprocket, idler and rollers."""
    lt = g["link_t"]
    circles = [(z, g["wheel_y"], g["wheel_r"] + lt * 0.5) for z in g["wheels_z"]]
    circles += [(r[0], r[1], r[2] + lt * 0.5) for r in g.get("rollers", [])]
    for key in ("sprocket", "idler"):
        z, y, r = g[key]
        circles.append((z, y, r - 0.02 + lt * 0.5))
    pts = []
    for z, y, r in circles:
        for k in range(48):
            a = math.tau * k / 48
            pts.append((z + math.cos(a) * r, y + math.sin(a) * r))
    pts = sorted(set(pts))

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    hull = lower[:-1] + upper[:-1]
    per = sum(math.dist(hull[i], hull[(i + 1) % len(hull)]) for i in range(len(hull)))
    n = int(round(per / g["pitch"]))
    return n + (n % 2)


def ammo_ap(name, count, vel, p100, p500, filler):
    return {"name": name, "count": count, "velocity": vel, "pen100": p100, "pen500": p500, "filler": filler}


def ammo_he(name, count, vel, dmg, radius, sup, pen=8):
    return {"name": name, "count": count, "velocity": vel, "pen100": pen, "pen500": pen,
            "he": {"damage": dmg, "radius": radius, "suppress_radius": sup}}


def armor(hf, hs, hr, ht, hb, tf, ts, tr, tt):
    return {"hull": {"front": hf, "side": hs, "rear": hr, "top": [ht, 90], "bottom": [hb, 90]},
            "turret": {"front": tf, "side": ts, "rear": tr, "top": [tt, 90], "bottom": [tt, 90]}}


def crew(*rows):
    return [{"station": s, "title": t, "pos": list(p)} for s, t, p in rows]


def mods(*rows):
    return [{"id": i, "pos": list(p), "size": list(s)} for i, p, s in rows]


def vision(drv, cmd, sight):
    return [{"id": "driver", "pos": list(drv)}, {"id": "commander", "pos": list(cmd)}, {"id": "gunsight", "pos": list(sight)}]


GREY = [0.27, 0.29, 0.3]
GREEN = [0.27, 0.31, 0.17]
T = {}

# ------------------------------------------------------------------ Panzer III
pz3_gear = {
    "wheels_z": [-1.4, -0.84, -0.28, 0.28, 0.84, 1.4], "wheel_r": 0.26, "wheel_y": 0.31,
    "rollers": [[-0.95, 0.9, 0.1], [0.05, 0.9, 0.1], [1.05, 0.9, 0.1]],
    "track_x": 1.275, "track_w": 0.4, "sprocket": [-2.33, 0.72, 0.31], "idler": [2.3, 0.62, 0.28],
    "pitch": 0.12, "link_t": 0.05, "horn": "twin",
    "cross": [1.105, 1.36, 0.55, 0.32], "num": [0.735, 0.3, 0.33, 0.436, 0.0028], "cmd": [0.0, 0.96, 0.62], "hatch_open": 1.9,
}
T["pz3"] = {
    "name": "Pz.Kpfw. III Ausf. H", "short": "Pz III", "model": "pz3", "gun_model": "kwk38", "color": GREY,
    "length": 5.41, "width": 2.95, "hull_bottom": 0.385, "hull_height": 1.65, "track_top": 1.05,
    "turret": {"pos": [0.0, 1.65, -0.5], "size": [1.7, 0.66, 1.8], "ring": 1.52},
    "muzzle": 2.95, "speed_road": 11.1, "speed_field": 0, "reverse": 3.0, "turn_rate": 34.0, "traverse": 20.0,
    "armor": armor([60, 10], [30, 0], [50, 15], 16, 16, [37, 10], [30, 25], [30, 15], 12),
    "gun": {"name": "5 cm KwK 38 L/42", "caliber": 50, "reload": 4.0, "dispersion": 0.4, "ammo": {
        "AP": ammo_ap("PzGr 39", 50, 685, 66, 57, 0.8),
        "HE": ammo_he("SprGr 38", 49, 450, 150, 5.5, 14)}},
    "coax": "mg34", "hull_mg": "mg34", "radio": True,
    "crew": crew(("commander", "Commander", (0.0, 1.9, 0.15)), ("gunner", "Gunner", (-0.4, 1.75, -0.55)),
                 ("loader", "Loader", (0.4, 1.7, -0.45)), ("driver", "Driver", (-0.5, 1.0, -1.5)),
                 ("radio", "Radio op / MG", (0.5, 1.0, -1.5))),
    "modules": mods(("engine", (0, 1.0, 1.6), (1.4, 0.8, 1.3)), ("fuel", (0, 0.8, 0.8), (1.6, 0.5, 0.4)),
                    ("ammo", (-0.85, 0.85, -0.2), (0.35, 0.6, 1.2)), ("ammo", (0.85, 0.85, -0.2), (0.35, 0.6, 1.0)),
                    ("transmission", (0, 0.75, -2.2), (1.5, 0.6, 0.5)), ("radio_set", (0.7, 1.3, -1.2), (0.35, 0.3, 0.4))),
    "vision": vision((-0.5, 1.5, -1.9), (0.0, 2.5, 0.12), (-0.2, 1.95, -1.25)),
    "gear": pz3_gear, "show": ["h"],
    "variants": [["pz3", 0.7], ["pz3_f", 0.3]],
}
T["pz3_f"] = dict(copy.deepcopy(T["pz3"]), **{
    "name": "Pz.Kpfw. III Ausf. F", "gun_model": "kwk36", "muzzle": 2.45, "show": [],
    "armor": armor([30, 10], [30, 0], [30, 15], 16, 16, [30, 15], [30, 25], [30, 15], 12),
    "gun": {"name": "3.7 cm KwK 36 L/46.5", "caliber": 37, "reload": 3.0, "dispersion": 0.45, "ammo": {
        "AP": ammo_ap("PzGr", 90, 745, 48, 40, 0.5),
        "HE": ammo_he("SprGr 18", 30, 745, 100, 4.5, 11, 5)}},
})
del T["pz3_f"]["variants"]

# ------------------------------------------------------------------ Panzer IV
pz4_gear = {
    "wheels_z": [-1.815, -1.335, -0.765, -0.285, 0.285, 0.765, 1.335, 1.815], "wheel_r": 0.235, "wheel_y": 0.285,
    "rollers": [[-1.75, 0.96, 0.1], [-0.6, 0.96, 0.1], [0.55, 0.96, 0.1], [1.65, 0.96, 0.1]],
    "track_x": 1.23, "track_w": 0.38, "sprocket": [-2.55, 0.76, 0.33], "idler": [2.6, 0.62, 0.27],
    "pitch": 0.12, "link_t": 0.05, "horn": "twin",
    "cross": [1.165, 1.43, 0.55, 0.34], "num": [0.79, 0.3, 0.35, 0.436, 0.003], "cmd": [0.0, 0.98, 0.66], "hatch_open": 1.9,
}
T["pz4"] = {
    "name": "Pz.Kpfw. IV Ausf. E", "short": "Pz IV", "model": "pz4", "gun_model": "kwk37", "color": GREY,
    "length": 5.92, "width": 2.84, "hull_bottom": 0.4, "hull_height": 1.75, "track_top": 1.1,
    "turret": {"pos": [-0.07, 1.75, -0.1], "size": [1.85, 0.68, 1.9], "ring": 1.68},
    "muzzle": 2.45, "speed_road": 11.0, "speed_field": 0, "reverse": 3.0, "turn_rate": 32.0, "traverse": 14.0,
    "armor": armor([60, 10], [30, 0], [20, 10], 12, 10, [35, 10], [20, 25], [20, 15], 10),
    "gun": {"name": "7.5 cm KwK 37 L/24", "caliber": 75, "reload": 4.5, "dispersion": 0.6, "ammo": {
        "AP": ammo_ap("K.Gr.rot.Pz.", 24, 385, 46, 40, 0.8),
        "HE": ammo_he("SprGr 34", 56, 420, 230, 8.0, 20, 10)}},
    "coax": "mg34", "hull_mg": "mg34", "radio": True,
    "crew": crew(("commander", "Commander", (0.0, 1.95, 0.55)), ("gunner", "Gunner", (-0.45, 1.8, -0.2)),
                 ("loader", "Loader", (0.4, 1.75, 0.0)), ("driver", "Driver", (-0.5, 1.0, -1.6)),
                 ("radio", "Radio op / MG", (0.5, 1.0, -1.6))),
    "modules": mods(("engine", (0, 1.0, 1.9), (1.4, 0.8, 1.3)), ("fuel", (0, 0.6, 0.7), (1.6, 0.3, 0.6)),
                    ("ammo", (-0.9, 0.85, 0.0), (0.35, 0.6, 1.2)), ("ammo", (0.9, 0.85, -0.1), (0.35, 0.6, 1.0)),
                    ("transmission", (0, 0.75, -2.4), (1.5, 0.6, 0.5)), ("radio_set", (0.75, 1.3, -1.3), (0.35, 0.3, 0.4))),
    "vision": vision((-0.5, 1.6, -2.0), (0.0, 2.6, 0.5), (-0.3, 2.05, -0.9)),
    "gear": pz4_gear, "show": ["e"],
    "variants": [["pz4", 0.7], ["pz4_f", 0.3]],
}
T["pz4_f"] = dict(copy.deepcopy(T["pz4"]), **{
    "name": "Pz.Kpfw. IV Ausf. F", "show": ["f"], "width": 2.88,
    "armor": armor([50, 12], [30, 0], [20, 10], 12, 10, [50, 10], [30, 25], [30, 15], 12),
})
del T["pz4_f"]["variants"]

# ------------------------------------------------------------------ Panzer II
pz2_gear = {
    "wheels_z": [-1.2, -0.6, 0.0, 0.6, 1.2], "wheel_r": 0.275, "wheel_y": 0.315,
    "rollers": [[-1.35, 0.77, 0.075], [-0.45, 0.77, 0.075], [0.45, 0.77, 0.075], [1.35, 0.77, 0.075]],
    "track_x": 0.96, "track_w": 0.3, "sprocket": [-1.95, 0.62, 0.27], "idler": [1.95, 0.55, 0.24],
    "pitch": 0.09, "link_t": 0.04, "horn": "centre",
    "cross": [0.925, 1.2, 0.5, 0.26], "num": [0.545, 0.22, 0.1, 0.35, 0.0026], "cmd": [0.0, 0.8, 0.22], "hatch_open": 1.9,
}
T["pz2"] = {
    "name": "Pz.Kpfw. II Ausf. C", "short": "Pz II", "model": "pz2", "gun_model": "kwk30", "color": GREY,
    "length": 4.81, "width": 2.22, "hull_bottom": 0.34, "hull_height": 1.45, "track_top": 0.86,
    "turret": {"pos": [0.0, 1.45, -0.35], "size": [1.3, 0.55, 1.45], "ring": 1.0},
    "muzzle": 1.75, "speed_road": 11.1, "speed_field": 0, "reverse": 3.0, "turn_rate": 40.0, "traverse": 25.0,
    "armor": armor([35, 10], [15, 0], [15, 10], 10, 5, [30, 10], [15, 20], [15, 20], 10),
    "gun": {"name": "2 cm KwK 30", "caliber": 20, "reload": 0.25, "clip": 10, "clip_reload": 6.0, "dispersion": 0.5, "ammo": {
        "AP": ammo_ap("PzGr 40", 120, 1050, 40, 20, 0.0),
        "HE": ammo_he("SprGr", 60, 900, 45, 2.0, 6, 2)}},
    "coax": "mg34", "hull_mg": "", "radio": True,
    "crew": crew(("commander", "Commander-gunner", (-0.1, 1.6, -0.35)), ("loader", "Loader", (0.3, 1.0, -0.4)),
                 ("driver", "Driver", (-0.35, 0.95, -1.3))),
    "modules": mods(("engine", (0, 0.95, 1.3), (1.2, 0.7, 1.1)), ("fuel", (0, 0.8, 0.55), (1.3, 0.5, 0.4)),
                    ("ammo", (0.6, 0.85, -0.3), (0.35, 0.5, 0.8)), ("transmission", (0, 0.7, -1.95), (1.3, 0.5, 0.45)),
                    ("radio_set", (0.6, 1.25, 0.1), (0.3, 0.3, 0.35))),
    "vision": vision((-0.35, 1.35, -1.7), (0.0, 2.1, -0.3), (-0.15, 1.8, -0.85)),
    "gear": pz2_gear, "show": ["c"],
    "variants": [["pz2", 0.8], ["pz2_f", 0.2]],
}
T["pz2_f"] = dict(copy.deepcopy(T["pz2"]), **{
    "name": "Pz.Kpfw. II Ausf. F", "show": ["f"], "width": 2.28,
    "armor": armor([35, 5], [20, 0], [15, 10], 10, 5, [30, 10], [15, 20], [15, 20], 10),
})
del T["pz2_f"]["variants"]

# ------------------------------------------------------------------ KV-1
kv_gear = {
    "wheels_z": [-2.0, -1.2, -0.4, 0.4, 1.2, 2.0], "wheel_r": 0.3, "wheel_y": 0.37,
    "rollers": [[-1.6, 1.04, 0.12], [0.0, 1.04, 0.12], [1.6, 1.04, 0.12]],
    "track_x": 1.31, "track_w": 0.7, "idler": [-2.95, 0.65, 0.36], "sprocket": [2.95, 0.65, 0.34],
    "pitch": 0.16, "link_t": 0.07, "horn": "centre",
    "num": [0.9, 0.45, 0.12, 0.26, 0.0042], "cmd": [0.0, 1.0, 0.62], "hatch_open": -1.9,
}
T["kv1"] = {
    "name": "KV-1 obr. 1941", "short": "KV-1", "model": "kv1", "gun_model": "f32", "color": GREEN,
    "length": 6.75, "width": 3.32, "hull_bottom": 0.44, "hull_height": 1.86, "track_top": 1.25,
    "turret": {"pos": [0.0, 1.86, -0.3], "size": [2.05, 0.82, 2.4], "ring": 1.535},
    "muzzle": 3.2, "speed_road": 9.5, "speed_field": 0, "reverse": 2.2, "turn_rate": 20.0, "traverse": 16.0,
    "armor": armor([75, 30], [75, 0], [60, 45], 30, 30, [90, 10], [75, 15], [75, 15], 30),
    "gun": {"name": "76.2 mm F-32", "caliber": 76, "reload": 6.0, "dispersion": 0.45, "ammo": {
        "AP": ammo_ap("BR-350A", 30, 613, 62, 56, 1.0),
        "HE": ammo_he("OF-350", 81, 630, 200, 7.0, 18, 10)}},
    "coax": "dt", "hull_mg": "dt", "radio": True,
    "crew": crew(("commander", "Commander", (-0.45, 1.95, 0.25)), ("gunner", "Gunner", (-0.4, 1.9, -0.35)),
                 ("loader", "Loader", (0.45, 1.85, 0.0)), ("driver", "Driver", (-0.1, 1.0, -2.1)),
                 ("radio", "Radio op / MG", (0.65, 1.0, -2.0))),
    "modules": mods(("engine", (0, 1.1, 1.6), (1.5, 0.9, 1.4)), ("fuel", (-1.1, 1.0, 0.6), (0.5, 0.6, 1.0)),
                    ("fuel", (1.1, 1.0, 0.6), (0.5, 0.6, 1.0)), ("ammo", (0, 0.7, -0.6), (1.5, 0.3, 1.2)),
                    ("ammo", (0.9, 1.3, -0.2), (0.3, 0.5, 0.8)), ("transmission", (0, 0.9, 2.85), (1.8, 0.7, 0.6))),
    "vision": vision((-0.1, 1.65, -2.6), (-0.4, 2.85, 0.3), (-0.3, 2.4, -1.1)),
    "gear": kv_gear, "show": [],
    "variants": [["kv1_40", 0.55], ["kv1", 0.3], ["kv1e", 0.15]],
}
T["kv1_40"] = dict(copy.deepcopy(T["kv1"]), **{
    "name": "KV-1 obr. 1940", "gun_model": "l11", "muzzle": 3.15,
})
T["kv1_40"]["gun"].update({"name": "76.2 mm L-11"})
T["kv1_40"]["gun"]["ammo"]["AP"]["velocity"] = 612
T["kv1e"] = dict(copy.deepcopy(T["kv1_40"]), **{
    "name": "KV-1E (s ekranami)", "show": ["screens"], "speed_road": 8.5, "speed_field": 0,
    "armor": armor([105, 30], [100, 0], [60, 45], 30, 30, [110, 10], [100, 15], [100, 15], 30),
})
for k in ("kv1_40", "kv1e"):
    del T[k]["variants"]

# ------------------------------------------------------------------ T-40 / T-60
t40_gear = {
    "wheels_z": [-1.05, -0.35, 0.35, 1.05], "wheel_r": 0.26, "wheel_y": 0.3,
    "rollers": [[-0.7, 0.67, 0.07], [0.0, 0.67, 0.07], [0.7, 0.67, 0.07]],
    "track_x": 1.0, "track_w": 0.26, "sprocket": [-1.6, 0.53, 0.24], "idler": [1.6, 0.5, 0.22],
    "pitch": 0.11, "link_t": 0.04, "horn": "centre",
    "num": [0.545, 0.2, 0.12, 0.2, 0.0024], "cmd": [0.0, 0.62, 0.12], "hatch_open": -1.9,
}
T["t40"] = {
    "name": "T-40", "short": "T-40", "model": "t40", "gun_model": "dshk", "color": GREEN,
    "length": 4.11, "width": 2.33, "hull_bottom": 0.3, "hull_height": 1.4, "track_top": 0.75,
    "turret": {"pos": [-0.25, 1.4, -0.3], "size": [1.15, 0.48, 1.25], "ring": 0.95},
    "muzzle": 1.95, "speed_road": 12.2, "speed_field": 0, "reverse": 3.0, "turn_rate": 44.0, "traverse": 30.0,
    "armor": armor([13, 40], [10, 0], [10, 10], 7, 4, [13, 10], [10, 20], [10, 20], 7),
    "gun": {"name": "12.7 mm DShK", "caliber": 12.7, "reload": 0.12, "clip": 10, "clip_reload": 1.2, "dispersion": 0.45, "ammo": {
        "AP": ammo_ap("B-32", 500, 860, 20, 16, 0.0)}},
    "coax": "dt", "hull_mg": "", "radio": False,
    "crew": crew(("commander", "Commander-gunner", (-0.25, 1.5, -0.3)), ("driver", "Driver", (0.0, 0.9, -1.25))),
    "modules": mods(("engine", (0.45, 0.8, 0.4), (0.7, 0.6, 1.0)), ("fuel", (0, 0.8, 1.4), (1.2, 0.4, 0.5)),
                    ("ammo", (-0.5, 0.8, 0.2), (0.3, 0.4, 0.5)), ("transmission", (0, 0.6, -1.7), (1.2, 0.5, 0.4))),
    "vision": vision((0.0, 1.2, -1.6), (-0.25, 1.95, -0.2), (-0.2, 1.7, -0.7)),
    "gear": t40_gear, "show": [],
    "variants": [["t40", 0.7], ["t60", 0.3]],
}
t60_gear = dict(copy.deepcopy(t40_gear), **{
    "wheels_z": [-1.1, -0.37, 0.37, 1.1], "rollers": [[-0.75, 0.66, 0.07], [0.0, 0.66, 0.07], [0.75, 0.66, 0.07]],
    "track_x": 0.93, "sprocket": [-1.62, 0.54, 0.24], "idler": [1.6, 0.48, 0.22], "num": [0.53, 0.2, 0.0, 0.16, 0.0024],
    "cmd": [0.0, 0.6, 0.12],
})
T["t60"] = dict(copy.deepcopy(T["t40"]), **{
    "name": "T-60", "short": "T-60", "model": "t60", "gun_model": "tnsh", "width": 2.3, "hull_height": 1.32,
    "turret": {"pos": [-0.22, 1.32, -0.25], "size": [1.1, 0.45, 1.25], "ring": 0.95}, "muzzle": 2.15,
    "speed_road": 12.0, "speed_field": 0,
    "armor": armor([35, 25], [15, 0], [13, 10], 10, 7, [25, 20], [25, 20], [25, 20], 10),
    "gun": {"name": "20 mm TNSh", "caliber": 20, "reload": 0.12, "clip": 10, "clip_reload": 1.5, "dispersion": 0.45, "ammo": {
        "AP": ammo_ap("BZT", 300, 815, 35, 20, 0.0),
        "HE": ammo_he("OZT", 450, 815, 40, 1.8, 5, 2)}},
    "gear": t60_gear,
})
del T["t60"]["variants"]

# ------------------------------------------------------------------ remodelled 1941 tanks
EXTRA = {
    "pz38t": {"gear": {
        "wheels_z": [-1.255, -0.465, 0.465, 1.255], "wheel_r": 0.3875, "wheel_y": 0.4325,
        "rollers": [[-0.5, 0.84, 0.065], [0.55, 0.84, 0.065]],
        "track_x": 0.92, "track_w": 0.293, "sprocket": [-1.98, 0.66, 0.3], "idler": [1.98, 0.52, 0.27],
        "pitch": 0.104, "link_t": 0.045, "horn": "centre",
        "cross": [0.925, 1.3, 0.45, 0.28], "num": [0.66, 0.34, 0.21, 0.17, 0.003], "cmd": [-0.22, 1.0, 0.05], "hatch_open": 1.9},
        "show": ["e"], "variants": [["pz38t", 0.6], ["pz38t_c", 0.4]]},
    "pz38t_c": {"show": []},
    "t26": {"gear": {
        "wheels_z": [-1.45, -1.11, -0.69, -0.35, 0.35, 0.69, 1.11, 1.45], "wheel_r": 0.15, "wheel_y": 0.19,
        "rollers": [[-1.3, 0.72, 0.07], [-0.45, 0.72, 0.07], [0.45, 0.72, 0.07], [1.3, 0.72, 0.07]],
        "track_x": 1.09, "track_w": 0.26, "sprocket": [-1.95, 0.59, 0.27], "idler": [2.0, 0.52, 0.25],
        "pitch": 0.0907, "link_t": 0.04, "horn": "centre",
        "num": [0.6, 0.32, 0.05, 0.314, 0.0034], "cmd": [0.0, 0.8, 0.1], "hatch_open": -1.9},
        "turret_model": "Turret_39", "hatch_model": "Hatch_39", "variants": [["t26_33", 0.6], ["t26", 0.4]]},
    "bt7": {"gear": {
        "wheels_z": [-1.8, -0.6, 0.6, 1.8], "wheel_r": 0.415, "wheel_y": 0.46,
        "track_x": 1.01, "track_w": 0.263, "idler": [-2.42, 0.55, 0.3], "sprocket": [2.42, 0.55, 0.32],
        "pitch": 0.167, "link_t": 0.045, "horn": "alt",
        "num": [0.6, 0.32, 0.05, 0.314, 0.0034], "cmd": [0.0, 0.8, 0.1], "hatch_open": -1.9},
        "turret_model": "Turret_37", "hatch_model": "Hatch_37", "variants": [["bt7", 0.6], ["bt7_35", 0.4]]},
}


# Across country in 1941, km/h, as crews drove and not as the works promised: 15 to 20 for the Panzer III and IV,
# 15 to 25 for a T-34 with four gears. T-26, BT-7, T-40 and T-60 are our estimates in proportion to their road speed.
FIELD_KMH = {"pz38t": 15, "pz38t_c": 15, "pz2": 19, "pz2_f": 19, "pz3": 18, "pz3_f": 18, "pz4": 16, "pz4_f": 16,
             "t26": 16, "t26_33": 16, "bt7": 25, "bt7_35": 25, "t34": 25, "t34_40": 22, "kv1": 15, "kv1_40": 15,
             "kv1e": 13, "t40": 20, "t60": 20}


def main():
    data = json.load(open(PATH, encoding="utf-8"))
    for k, extra in EXTRA.items():
        data[k].update(copy.deepcopy(extra))
    # The 1941 sub-variants of the remodelled tanks.
    data["pz38t_c"]["gear"] = copy.deepcopy(data["pz38t"]["gear"])
    data["t26"]["turret"]["pos"] = [-0.2, 1.45, -0.15]  # over to the left, the driver sits on the right
    t26_33 = copy.deepcopy(data["t26"])
    t26_33.update({"name": "T-26 obr. 1933", "turret_model": "Turret_33", "hatch_model": "Hatch_33"})
    t26_33["armor"]["turret"].update({"front": [15, 0], "side": [15, 0], "rear": [15, 0]})
    t26_33["gear"]["num"] = [0.655, 0.32, 0.0, 0.0, 0.0026]
    t26_33["gear"]["cmd"] = [0.12, 0.8, 0.12]
    del t26_33["variants"]
    data["t26_33"] = t26_33
    bt7_35 = copy.deepcopy(data["bt7"])
    bt7_35.update({"name": "BT-7 obr. 1935", "turret_model": "Turret_35", "hatch_model": "Hatch_35"})
    bt7_35["armor"]["turret"].update({"front": [15, 0], "side": [15, 0], "rear": [15, 0]})
    bt7_35["gear"]["num"] = [0.655, 0.32, 0.0, 0.0, 0.0026]
    bt7_35["gear"]["cmd"] = [0.12, 0.8, 0.12]
    del bt7_35["variants"]
    data["bt7_35"] = bt7_35
    for k, v in T.items():
        data[k] = v
    for k, kmh in FIELD_KMH.items():
        data[k]["speed_field"] = round(kmh / 3.6, 2)
    for k, v in data.items():
        if isinstance(v, dict) and "gear" in v:
            v["gear"]["links"] = links_for(v["gear"])
    if "t34" in data:
        for k in ("t34", "t34_40"):
            data[k]["gear"].update({"horn": "alt", "num": [0.77, 0.3, 0.33, 0.368, 0.0036], "cmd": [-0.2, 0.85, 0.25]})
    json.dump(data, open(PATH, "w", encoding="utf-8", newline="\n"), indent=2, ensure_ascii=False)
    for k, v in data.items():
        if isinstance(v, dict) and "gear" in v:
            print(k, v["name"], "links", v["gear"]["links"])


if __name__ == "__main__":
    main()
