"""Populates data/vehicles.json with all 14 Wave 2 Eastern Front vehicles (1941-1944)
and adds infantry tank-rider capacity to existing medium/heavy tanks.
Run: python tools/wave2_vehicles_data.py
"""
import copy
import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(HERE, "..", "data", "vehicles.json")


def links_for(g):
    if g.get("wheeled"):
        return 0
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
    return {
        "name": name, "count": count, "velocity": vel, "pen100": pen, "pen500": pen,
        "he": {"damage": dmg, "radius": radius, "suppress_radius": sup},
    }


def armor(hf, hs, hr, ht, hb, tf, ts, tr, tt):
    return {
        "hull": {"front": hf, "side": hs, "rear": hr, "top": [ht, 90], "bottom": [hb, 90]},
        "turret": {"front": tf, "side": ts, "rear": tr, "top": [tt, 90], "bottom": [tt, 90]},
    }


def crew(*rows):
    return [{"station": s, "title": t, "pos": list(p)} for s, t, p in rows]


def mods(*rows):
    return [{"id": i, "pos": list(p), "size": list(s)} for i, p, s in rows]


def vision(drv, cmd, sight):
    return [{"id": "driver", "pos": list(drv)}, {"id": "commander", "pos": list(cmd)}, {"id": "gunsight", "pos": list(sight)}]


GREY = [0.27, 0.29, 0.30]
OCHRE = [0.46, 0.42, 0.30]   # RAL 7028 Dunkelgelb (1943-44 German vehicles)
GREEN = [0.27, 0.31, 0.17]   # Soviet 4BO


def build_wave2():
    V = {}

    # 1. Opel Blitz 3t Supply & Troop Truck (DE, 1941)
    V["opel_blitz"] = {
        "name": "Opel Blitz 3.6-36S", "short": "Opel Blitz", "model": "opel_blitz",
        "color": GREY, "length": 5.8, "width": 2.22, "hull_bottom": 0.48, "hull_height": 2.35, "track_top": 0.90,
        "turret": {"pos": [0.0, 2.2, 0.0], "size": [0.4, 0.2, 0.4], "ring": 0.2}, "muzzle": 1.0,
        "unarmed": True, "transport_cap": 10, "open_riders": False, "supply_truck": True, "supply_charges": 40,
        "supply_radius": 14.0, "can_tow": True,
        "speed_road": 16.5, "speed_field": 7.4, "reverse": 4.2, "turn_rate": 46.0, "traverse": 0.0,
        "armor": armor([4, 15], [3, 0], [3, 0], 3, 3, [3, 0], [3, 0], [3, 0], 3),
        "gun": {"name": "None", "caliber": 0, "reload": 1.0, "dispersion": 1.0, "ammo": {}},
        "crew": crew(("driver", "driver", (-0.42, 1.38, -0.68)), ("commander", "co-driver", (0.42, 1.38, -0.68))),
        "modules": mods(("engine", (0.0, 1.0, -2.05), (0.85, 0.72, 1.1)), ("fuel", (0.6, 0.72, -0.15), (0.35, 0.32, 0.65)),
                        ("transmission", (0.0, 0.62, -1.1), (0.6, 0.35, 0.65))),
        "vision": vision((-0.42, 1.68, -0.62), (0.42, 1.68, -0.62), (0.0, 1.68, -0.62)),
        "gear": {"wheeled": True, "wheels_z": [-2.05, 1.55], "wheel_r": 0.45, "wheel_y": 0.45, "track_x": 0.92,
                 "track_w": 0.28, "pitch": 0.1, "link_t": 0.0, "cross": [1.04, 1.35, -0.65, 0.26]},
        "show": [],
    }

    # 2. Sd.Kfz. 251/1 Hanomag Armored Halftrack (DE, 1941)
    V["sdkfz251"] = {
        "name": "Sd.Kfz. 251/1 Hanomag", "short": "Sd.Kfz. 251", "model": "sdkfz251", "gun_model": "mg34_mount",
        "color": GREY, "length": 5.8, "width": 2.10, "hull_bottom": 0.38, "hull_height": 1.72, "track_top": 0.85,
        "turret": {"pos": [0.0, 1.68, -0.35], "size": [0.55, 0.42, 0.65], "ring": 0.42}, "muzzle": 1.25,
        "transport_cap": 10, "open_riders": True, "halftrack_seats": True, "can_tow": True,
        "speed_road": 14.5, "speed_field": 7.0, "reverse": 3.8, "turn_rate": 42.0, "traverse": 48.0,
        "armor": armor([14.5, 22], [8, 35], [8, 30], 6, 6, [10, 20], [8, 0], [8, 0], 6),
        "gun": {"name": "7.92 mm MG 34 (Shielded)", "caliber": 8, "reload": 0.11, "clip": 14, "clip_reload": 2.2,
                "dispersion": 0.55, "ammo": {
                    "AP": ammo_ap("SmK", 600, 760, 13, 8, 0.0),
                    "HE": ammo_he("sS Ball", 900, 760, 24, 1.2, 5.5, 5),
                }},
        "coax": "mg34",
        "crew": crew(("driver", "driver", (-0.4, 1.15, -0.9)), ("commander", "gunner", (0.0, 1.55, -0.15))),
        "modules": mods(("engine", (0.0, 0.95, -2.05), (0.85, 0.7, 1.25)), ("fuel", (0.55, 0.85, 0.4), (0.35, 0.4, 0.65)),
                        ("ammo", (-0.55, 0.95, 0.2), (0.35, 0.35, 0.6)), ("transmission", (0.0, 0.65, -1.25), (0.7, 0.4, 0.5))),
        "vision": vision((-0.4, 1.42, -0.95), (0.0, 1.92, -0.15), (0.0, 1.78, -0.35)),
        "gear": {"halftrack": True, "wheels_z": [-0.35, 0.22, 0.78, 1.35, 1.92], "wheel_r": 0.32, "wheel_y": 0.36,
                 "rollers": [], "track_x": 0.86, "track_w": 0.28, "sprocket": [-0.88, 0.48, 0.28], "idler": [2.42, 0.46, 0.26],
                 "front_x": 0.82, "front_y": 0.40, "front_z": -2.18, "front_r": 0.40,
                 "pitch": 0.125, "link_t": 0.04, "horn": "centre", "cross": [0.98, 1.22, 0.65, 0.28], "cmd": [0.0, 0.45, 0.1]},
        "show": [],
    }

    # 3. Sd.Kfz. 222 Scout Armored Car (DE, 1941)
    V["sdkfz222"] = {
        "name": "Sd.Kfz. 222 Panzerspähwagen", "short": "Sd.Kfz. 222", "model": "sdkfz222", "gun_model": "kwk30",
        "color": GREY, "length": 4.8, "width": 1.95, "hull_bottom": 0.42, "hull_height": 1.48, "track_top": 0.82,
        "turret": {"pos": [0.0, 1.48, -0.12], "size": [1.18, 0.56, 1.28], "ring": 1.02}, "muzzle": 2.05,
        "recon_mult": 1.55,
        "speed_road": 19.5, "speed_field": 8.4, "reverse": 5.5, "turn_rate": 52.0, "traverse": 36.0,
        "armor": armor([30, 35], [8, 30], [8, 30], 5, 5, [14.5, 35], [8, 30], [8, 30], 4),
        "gun": {"name": "2 cm KwK 30 L/55", "caliber": 20, "reload": 0.16, "clip": 10, "clip_reload": 2.0,
                "dispersion": 0.42, "ammo": {
                    "AP": ammo_ap("PzGr 39", 100, 780, 36, 22, 0.0),
                    "HE": ammo_he("SprGr 39", 80, 800, 48, 2.2, 6.5, 3),
                }},
        "coax": "mg34",
        "crew": crew(("driver", "driver", (0.0, 1.02, -1.2)), ("commander", "commander-gunner", (0.0, 1.58, -0.05)),
                     ("radio", "radio op", (0.0, 1.05, 0.55))),
        "modules": mods(("engine", (0.0, 0.92, 1.45), (0.95, 0.65, 1.1)), ("fuel", (0.55, 0.85, 0.9), (0.35, 0.35, 0.55)),
                        ("ammo", (-0.52, 0.95, -0.15), (0.35, 0.4, 0.6)), ("transmission", (0.0, 0.68, 0.75), (0.65, 0.35, 0.55))),
        "vision": vision((0.0, 1.32, -1.3), (0.0, 2.05, -0.1), (0.0, 1.78, -0.65)),
        "gear": {"wheeled": True, "wheels_z": [-1.42, 1.38], "wheel_r": 0.44, "wheel_y": 0.44, "track_x": 0.88,
                 "track_w": 0.24, "pitch": 0.1, "link_t": 0.0, "cross": [0.92, 1.15, 0.45, 0.24],
                 "num": [0.58, 0.28, 0.05, 0.32, 0.0028], "cmd": [0.0, 0.52, 0.05]},
        "show": [],
    }

    # 4. StuG III Ausf. G Assault Gun (DE, 1941-44)
    V["stug3"] = {
        "name": "StuG III Ausf. G", "short": "StuG III", "model": "stug3", "gun_model": "stuk40",
        "color": OCHRE, "length": 5.45, "width": 2.95, "hull_bottom": 0.38, "hull_height": 1.98, "track_top": 0.86,
        "turret": {"pos": [0.0, 1.48, -0.95], "size": [0.75, 0.55, 0.85], "ring": 0.55}, "muzzle": 3.55,
        "casemate": True, "gun_arc_deg": 12.0, "transport_cap": 4, "open_riders": True,
        "speed_road": 11.2, "speed_field": 5.8, "reverse": 3.0, "turn_rate": 38.0, "traverse": 16.0,
        "armor": armor([80, 12], [30, 0], [50, 10], 16, 16, [80, 15], [30, 15], [30, 10], 12),
        "gun": {"name": "7.5 cm StuK 40 L/48", "caliber": 75, "reload": 5.4, "dispersion": 0.28, "ammo": {
            "AP": ammo_ap("PzGr 39", 34, 790, 135, 115, 0.18),
            "HE": ammo_he("SprGr 34", 20, 550, 220, 7.6, 20.0, 12),
        }},
        "coax": "mg34",
        "crew": crew(("driver", "driver", (-0.52, 1.12, -1.55)), ("gunner", "gunner", (-0.42, 1.42, -0.45)),
                     ("commander", "commander", (-0.38, 1.62, 0.35)), ("loader", "loader", (0.48, 1.42, -0.15))),
        "modules": mods(("engine", (0.0, 0.92, 1.68), (1.35, 0.72, 1.45)), ("fuel", (-0.65, 0.82, 1.35), (0.4, 0.45, 0.9)),
                        ("ammo", (0.65, 1.05, -0.15), (0.45, 0.52, 1.1)), ("transmission", (0.0, 0.72, -1.95), (1.45, 0.55, 0.65))),
        "vision": vision((-0.52, 1.42, -1.7), (-0.38, 2.08, 0.35), (-0.42, 1.72, -0.95)),
        "gear": {"wheels_z": [-1.52, -0.91, -0.30, 0.30, 0.91, 1.52], "wheel_r": 0.26, "wheel_y": 0.31,
                 "rollers": [[-1.05, 0.82, 0.08], [0.0, 0.82, 0.08], [1.05, 0.82, 0.08]],
                 "track_x": 1.24, "track_w": 0.40, "sprocket": [-2.28, 0.64, 0.34], "idler": [2.25, 0.58, 0.32],
                 "pitch": 0.12, "link_t": 0.048, "horn": "centre", "cross": [1.14, 1.45, 0.15, 0.32],
                 "num": [0.95, 0.35, 0.35, 0.15, 0.003], "cmd": [-0.38, 0.52, 0.35], "hatch_open": 1.85},
        "show": [],
    }

    # 5. Marder II Tank Destroyer (DE, 1942)
    V["marder2"] = {
        "name": "Marder II (Sd.Kfz. 131)", "short": "Marder II", "model": "marder2", "gun_model": "pak40_m",
        "color": GREY, "length": 4.82, "width": 2.28, "hull_bottom": 0.36, "hull_height": 2.15, "track_top": 0.84,
        "turret": {"pos": [0.0, 1.58, -0.45], "size": [0.75, 0.62, 0.85], "ring": 0.55}, "muzzle": 3.45,
        "casemate": True, "gun_arc_deg": 16.0,
        "speed_road": 11.4, "speed_field": 5.6, "reverse": 3.0, "turn_rate": 42.0, "traverse": 18.0,
        "armor": armor([35, 18], [15, 0], [15, 10], 10, 10, [15, 22], [10, 15], [0, 0], 0),
        "gun": {"name": "7.5 cm PaK 40/2 L/46", "caliber": 75, "reload": 5.2, "dispersion": 0.27, "ammo": {
            "AP": ammo_ap("PzGr 39", 25, 792, 132, 112, 0.18),
            "HE": ammo_he("SprGr 34", 12, 550, 215, 7.5, 19.0, 12),
        }},
        "crew": crew(("driver", "driver", (-0.38, 1.02, -1.35)), ("gunner", "gunner", (-0.35, 1.55, 0.3)),
                     ("commander", "commander-loader", (0.35, 1.58, 0.45))),
        "modules": mods(("engine", (0.25, 0.88, 1.38), (0.85, 0.68, 1.25)), ("fuel", (-0.52, 0.82, 1.2), (0.35, 0.42, 0.8)),
                        ("ammo", (0.55, 1.05, 0.1), (0.4, 0.45, 0.85)), ("transmission", (0.0, 0.65, -1.68), (1.15, 0.48, 0.55))),
        "vision": vision((-0.38, 1.28, -1.45), (0.35, 2.08, 0.45), (-0.35, 1.72, -0.45)),
        "gear": {"wheels_z": [-1.36, -0.68, 0.0, 0.68, 1.36], "wheel_r": 0.275, "wheel_y": 0.32,
                 "rollers": [[-0.95, 0.78, 0.07], [0.0, 0.78, 0.07], [0.95, 0.78, 0.07]],
                 "track_x": 0.96, "track_w": 0.30, "sprocket": [-1.98, 0.58, 0.31], "idler": [1.96, 0.54, 0.29],
                 "pitch": 0.11, "link_t": 0.042, "horn": "centre", "cross": [0.94, 1.58, 0.25, 0.28], "cmd": [0.35, 0.5, 0.45]},
        "show": [],
    }

    # 6. Pz.Kpfw. IV Ausf. H with Schürzen & long 7.5 cm KwK 40 L/48 (DE, 1943)
    V["pz4_h"] = {
        "name": "Pz.Kpfw. IV Ausf. H", "short": "Pz IV H", "model": "pz4_h", "gun_model": "kwk40",
        "color": OCHRE, "length": 5.92, "width": 3.24, "hull_bottom": 0.40, "hull_height": 1.72, "track_top": 0.92,
        "turret": {"pos": [0.0, 1.72, -0.10], "size": [1.85, 0.76, 2.05], "ring": 1.65}, "muzzle": 3.72,
        "transport_cap": 6, "open_riders": True,
        "speed_road": 10.6, "speed_field": 5.0, "reverse": 2.6, "turn_rate": 32.0, "traverse": 16.0,
        "armor": armor([80, 10], [40, 0], [20, 12], 12, 10, [50, 11], [38, 22], [35, 16], 12),
        "gun": {"name": "7.5 cm KwK 40 L/48", "caliber": 75, "reload": 5.6, "dispersion": 0.28, "ammo": {
            "AP": ammo_ap("PzGr 39", 44, 790, 135, 115, 0.18),
            "HE": ammo_he("SprGr 34", 43, 550, 220, 7.6, 20.0, 12),
        }},
        "coax": "mg34", "hull_mg": "mg34",
        "crew": crew(("driver", "driver", (-0.52, 1.18, -1.55)), ("radio", "radio op", (0.52, 1.18, -1.55)),
                     ("commander", "commander", (0.0, 2.02, 0.45)), ("gunner", "gunner", (-0.42, 1.82, -0.15)),
                     ("loader", "loader", (0.45, 1.82, 0.0))),
        "modules": mods(("engine", (0.0, 0.95, 1.78), (1.35, 0.78, 1.5)), ("fuel", (-0.65, 0.85, 1.45), (0.42, 0.45, 0.95)),
                        ("ammo", (0.72, 1.05, 0.1), (0.45, 0.55, 1.2)), ("transmission", (0.0, 0.72, -2.1), (1.5, 0.55, 0.7))),
        "vision": vision((-0.52, 1.48, -1.9), (0.0, 2.52, 0.5), (-0.42, 2.02, -0.9)),
        "gear": {"wheels_z": [-1.72, -1.24, -0.74, -0.26, 0.26, 0.74, 1.24, 1.72], "wheel_r": 0.235, "wheel_y": 0.28,
                 "rollers": [[-1.35, 0.88, 0.075], [-0.45, 0.88, 0.075], [0.45, 0.88, 0.075], [1.35, 0.88, 0.075]],
                 "track_x": 1.24, "track_w": 0.40, "sprocket": [-2.48, 0.68, 0.35], "idler": [2.42, 0.62, 0.33],
                 "pitch": 0.12, "link_t": 0.048, "horn": "centre", "cross": [1.56, 1.15, 0.2, 0.32],
                 "num": [0.95, 0.36, 0.1, 0.12, 0.0034], "cmd": [0.0, 0.95, 0.56], "hatch_open": 1.9},
        "show": [],
    }

    # 7. Pz.Kpfw. V Panther Ausf. A (DE, 1943)
    V["panther"] = {
        "name": "Pz.Kpfw. V Panther Ausf. A", "short": "Panther", "model": "panther", "gun_model": "kwk42",
        "color": OCHRE, "length": 6.87, "width": 3.27, "hull_bottom": 0.52, "hull_height": 1.92, "track_top": 1.18,
        "turret": {"pos": [0.0, 1.92, -0.25], "size": [1.96, 0.90, 2.48], "ring": 1.65}, "muzzle": 5.15,
        "transport_cap": 6, "open_riders": True,
        "speed_road": 13.5, "speed_field": 6.8, "reverse": 2.4, "turn_rate": 32.0, "traverse": 17.0,
        "armor": armor([80, 55], [45, 38], [40, 30], 17, 16, [110, 14], [45, 25], [45, 25], 16),
        "gun": {"name": "7.5 cm KwK 42 L/70", "caliber": 75, "reload": 6.2, "dispersion": 0.22, "ammo": {
            "AP": ammo_ap("PzGr 39/42", 42, 935, 185, 158, 0.18),
            "HE": ammo_he("SprGr 42", 37, 700, 230, 7.8, 21.0, 14),
        }},
        "coax": "mg34", "hull_mg": "mg34",
        "crew": crew(("driver", "driver", (-0.58, 1.32, -1.95)), ("radio", "radio op", (0.58, 1.32, -1.95)),
                     ("commander", "commander", (-0.42, 2.38, 0.35)), ("gunner", "gunner", (-0.42, 2.15, -0.35)),
                     ("loader", "loader", (0.50, 2.15, 0.0))),
        "modules": mods(("engine", (0.0, 1.15, 2.05), (1.5, 0.85, 1.75)), ("fuel", (-0.75, 1.05, 1.65), (0.45, 0.55, 1.1)),
                        ("ammo", (0.78, 1.25, 0.0), (0.5, 0.6, 1.45)), ("transmission", (0.0, 0.88, -2.35), (1.55, 0.62, 0.8))),
        "vision": vision((-0.58, 1.68, -2.05), (-0.42, 2.92, 0.35), (-0.42, 2.32, -1.15)),
        "gear": {"wheels_z": [-1.85, -1.11, -0.37, 0.37, 1.11, 1.85], "wheel_r": 0.43, "wheel_y": 0.48,
                 "rollers": [], "track_x": 1.30, "track_w": 0.66, "sprocket": [-2.68, 0.82, 0.42], "idler": [2.62, 0.72, 0.38],
                 "pitch": 0.15, "link_t": 0.055, "horn": "centre", "cross": [1.38, 1.52, 0.45, 0.36],
                 "num": [0.92, 0.42, 0.25, 0.36, 0.0038], "cmd": [-0.42, 1.02, 0.35], "hatch_open": 1.9},
        "show": [],
    }

    # 8. Pz.Kpfw. VI Tiger I Ausf. E (DE, 1943)
    V["tiger1"] = {
        "name": "Pz.Kpfw. VI Tiger I Ausf. E", "short": "Tiger I", "model": "tiger1", "gun_model": "kwk36",
        "color": OCHRE, "length": 6.32, "width": 3.56, "hull_bottom": 0.47, "hull_height": 1.88, "track_top": 1.14,
        "turret": {"pos": [0.0, 1.88, -0.18], "size": [2.26, 0.92, 2.48], "ring": 1.85}, "muzzle": 4.92,
        "transport_cap": 6, "open_riders": True,
        "speed_road": 10.2, "speed_field": 4.8, "reverse": 2.4, "turn_rate": 26.0, "traverse": 12.0,
        "armor": armor([100, 10], [80, 0], [80, 8], 26, 26, [120, 10], [80, 0], [80, 0], 26),
        "gun": {"name": "8.8 cm KwK 36 L/56", "caliber": 88, "reload": 7.0, "dispersion": 0.24, "ammo": {
            "AP": ammo_ap("PzGr 39", 46, 773, 156, 138, 0.42),
            "HE": ammo_he("SprGr L/4.5", 46, 600, 310, 9.8, 25.0, 16),
        }},
        "coax": "mg34", "hull_mg": "mg34",
        "crew": crew(("driver", "driver", (-0.65, 1.28, -1.95)), ("radio", "radio op", (0.65, 1.28, -1.95)),
                     ("commander", "commander", (-0.52, 2.38, 0.35)), ("gunner", "gunner", (-0.52, 2.12, -0.35)),
                     ("loader", "loader", (0.55, 2.12, 0.0))),
        "modules": mods(("engine", (0.0, 1.10, 1.95), (1.65, 0.85, 1.65)), ("fuel", (-0.95, 1.05, 1.55), (0.48, 0.55, 1.1)),
                        ("ammo", (0.95, 1.22, -0.1), (0.55, 0.62, 1.45)), ("transmission", (0.0, 0.85, -2.15), (1.65, 0.65, 0.8))),
        "vision": vision((-0.65, 1.58, -2.35), (-0.52, 2.92, 0.35), (-0.52, 2.28, -1.25)),
        "gear": {"wheels_z": [-1.72, -1.03, -0.34, 0.34, 1.03, 1.72], "wheel_r": 0.40, "wheel_y": 0.45,
                 "rollers": [], "track_x": 1.42, "track_w": 0.72, "sprocket": [-2.48, 0.78, 0.42], "idler": [2.42, 0.68, 0.38],
                 "pitch": 0.14, "link_t": 0.055, "horn": "centre", "cross": [1.72, 1.48, 0.15, 0.36],
                 "num": [1.14, 0.44, 0.15, 0.05, 0.0040], "cmd": [-0.52, 1.02, 0.35], "hatch_open": 1.9},
        "show": [],
    }

    # 9. ZiS-5 3t Supply & Troop Truck (SU, 1941)
    V["zis5"] = {
        "name": "ZiS-5 3t Truck", "short": "ZiS-5", "model": "zis5",
        "color": GREEN, "length": 5.85, "width": 2.24, "hull_bottom": 0.48, "hull_height": 2.38, "track_top": 0.90,
        "turret": {"pos": [0.0, 2.2, 0.0], "size": [0.4, 0.2, 0.4], "ring": 0.2}, "muzzle": 1.0,
        "unarmed": True, "transport_cap": 10, "open_riders": False, "supply_truck": True, "supply_charges": 40,
        "supply_radius": 14.0, "can_tow": True,
        "speed_road": 15.5, "speed_field": 7.0, "reverse": 4.0, "turn_rate": 45.0, "traverse": 0.0,
        "armor": armor([4, 10], [3, 0], [3, 0], 3, 3, [3, 0], [3, 0], [3, 0], 3),
        "gun": {"name": "None", "caliber": 0, "reload": 1.0, "dispersion": 1.0, "ammo": {}},
        "crew": crew(("driver", "driver", (-0.42, 1.38, -0.68)), ("commander", "co-driver", (0.42, 1.38, -0.68))),
        "modules": mods(("engine", (0.0, 1.0, -2.05), (0.85, 0.72, 1.1)), ("fuel", (-0.6, 0.72, -0.15), (0.35, 0.32, 0.65)),
                        ("transmission", (0.0, 0.62, -1.1), (0.6, 0.35, 0.65))),
        "vision": vision((-0.42, 1.68, -0.62), (0.42, 1.68, -0.62), (0.0, 1.68, -0.62)),
        "gear": {"wheeled": True, "wheels_z": [-2.02, 1.58], "wheel_r": 0.45, "wheel_y": 0.45, "track_x": 0.92,
                 "track_w": 0.28, "pitch": 0.1, "link_t": 0.0},
        "show": [],
    }

    # 10. BA-10 Armored Car (SU, 1941)
    V["ba10"] = {
        "name": "BA-10M Armored Car", "short": "BA-10", "model": "ba10", "gun_model": "20k",
        "color": GREEN, "length": 4.65, "width": 2.08, "hull_bottom": 0.44, "hull_height": 1.68, "track_top": 0.88,
        "turret": {"pos": [0.0, 1.68, 0.52], "size": [1.24, 0.62, 1.45], "ring": 1.08}, "muzzle": 2.12,
        "recon_mult": 1.55,
        "speed_road": 15.2, "speed_field": 6.6, "reverse": 4.2, "turn_rate": 46.0, "traverse": 22.0,
        "armor": armor([15, 22], [10, 15], [10, 10], 6, 6, [10, 20], [10, 20], [10, 15], 6),
        "gun": {"name": "45 mm 20-K", "caliber": 45, "reload": 3.8, "dispersion": 0.42, "ammo": {
            "AP": ammo_ap("BR-240", 30, 760, 48, 38, 0.12),
            "HE": ammo_he("O-240", 19, 343, 125, 4.8, 13.0, 6),
        }},
        "coax": "dt", "hull_mg": "dt",
        "crew": crew(("driver", "driver", (-0.38, 1.18, -0.55)), ("radio", "hull gunner", (0.38, 1.18, -0.55)),
                     ("commander", "commander-gunner", (-0.25, 1.78, 0.55)), ("loader", "loader", (0.28, 1.78, 0.55))),
        "modules": mods(("engine", (0.0, 0.98, -1.55), (0.85, 0.65, 1.15)), ("fuel", (0.0, 0.88, 1.45), (0.8, 0.35, 0.5)),
                        ("ammo", (0.0, 1.05, 0.55), (0.55, 0.45, 0.8)), ("transmission", (0.0, 0.68, -0.8), (0.6, 0.35, 0.55))),
        "vision": vision((-0.38, 1.45, -0.75), (-0.25, 2.32, 0.55), (-0.25, 1.98, 0.0)),
        "gear": {"wheeled": True, "wheels_z": [-1.52, 0.68, 1.62], "wheel_r": 0.44, "wheel_y": 0.44, "track_x": 0.90,
                 "track_w": 0.26, "pitch": 0.1, "link_t": 0.0, "num": [0.62, 0.3, 0.1, 0.25, 0.003], "cmd": [0.0, 0.72, 0.12], "hatch_open": -1.85},
        "show": [],
    }

    # 11. SU-76M Self-Propelled Assault Gun (SU, 1942)
    V["su76"] = {
        "name": "SU-76M", "short": "SU-76", "model": "su76", "gun_model": "zis3_spg",
        "color": GREEN, "length": 4.88, "width": 2.74, "hull_bottom": 0.35, "hull_height": 2.02, "track_top": 0.82,
        "turret": {"pos": [0.0, 1.48, 0.05], "size": [0.85, 0.62, 0.95], "ring": 0.6}, "muzzle": 3.42,
        "casemate": True, "gun_arc_deg": 15.0, "transport_cap": 4, "open_riders": True,
        "speed_road": 12.2, "speed_field": 6.2, "reverse": 3.2, "turn_rate": 42.0, "traverse": 18.0,
        "armor": armor([35, 32], [15, 0], [15, 10], 10, 7, [25, 25], [15, 18], [0, 0], 0),
        "gun": {"name": "76.2 mm ZiS-3Sh", "caliber": 76, "reload": 5.2, "dispersion": 0.32, "ammo": {
            "AP": ammo_ap("BR-350B", 30, 662, 88, 74, 0.28),
            "HE": ammo_he("OF-350", 30, 680, 245, 8.2, 22.0, 14),
        }},
        "crew": crew(("driver", "driver", (0.0, 1.02, -1.55)), ("gunner", "gunner", (-0.42, 1.48, 0.75)),
                     ("commander", "commander", (0.42, 1.55, 0.85)), ("loader", "loader", (0.38, 1.42, 1.35))),
        "modules": mods(("engine", (0.48, 0.88, -0.75), (0.68, 0.62, 1.65)), ("fuel", (-0.58, 0.82, -0.75), (0.42, 0.45, 1.1)),
                        ("ammo", (-0.65, 1.05, 0.95), (0.4, 0.48, 0.9)), ("transmission", (0.0, 0.62, -1.85), (1.15, 0.45, 0.55))),
        "vision": vision((0.0, 1.32, -1.75), (0.42, 2.02, 0.85), (-0.42, 1.68, 0.1)),
        "gear": {"wheels_z": [-1.52, -0.91, -0.30, 0.30, 0.91, 1.52], "wheel_r": 0.275, "wheel_y": 0.32,
                 "rollers": [[-1.02, 0.78, 0.07], [0.0, 0.78, 0.07], [1.02, 0.78, 0.07]],
                 "track_x": 1.12, "track_w": 0.30, "sprocket": [-2.08, 0.58, 0.30], "idler": [2.05, 0.52, 0.28],
                 "pitch": 0.11, "link_t": 0.04, "horn": "centre", "num": [0.98, 0.42, 0.75, 0.22, 0.0032], "cmd": [0.42, 0.5, 0.85]},
        "show": [],
    }

    # 12. SU-85 Tank Destroyer (SU, 1943)
    V["su85"] = {
        "name": "SU-85", "short": "SU-85", "model": "su85", "gun_model": "d5s",
        "color": GREEN, "length": 5.92, "width": 3.00, "hull_bottom": 0.40, "hull_height": 2.15, "track_top": 0.98,
        "turret": {"pos": [0.22, 1.55, -1.25], "size": [0.85, 0.58, 0.95], "ring": 0.62}, "muzzle": 4.25,
        "casemate": True, "gun_arc_deg": 12.0, "transport_cap": 6, "open_riders": True,
        "speed_road": 14.5, "speed_field": 7.0, "reverse": 2.6, "turn_rate": 38.0, "traverse": 15.0,
        "armor": armor([45, 50], [45, 40], [45, 45], 20, 15, [65, 35], [45, 40], [45, 45], 20),
        "gun": {"name": "85 mm D-5S", "caliber": 85, "reload": 6.4, "dispersion": 0.30, "ammo": {
            "AP": ammo_ap("BR-365A", 30, 792, 138, 118, 0.38),
            "HE": ammo_he("O-365K", 18, 785, 290, 9.2, 24.0, 15),
        }},
        "crew": crew(("driver", "driver", (-0.52, 1.25, -1.55)), ("gunner", "gunner", (-0.42, 1.55, -0.65)),
                     ("commander", "commander", (0.52, 1.72, -0.35)), ("loader", "loader", (0.48, 1.52, 0.15))),
        "modules": mods(("engine", (0.0, 1.02, 1.35), (1.3, 0.85, 1.65)), ("fuel", (-0.85, 1.05, 0.45), (0.35, 0.55, 1.2)),
                        ("ammo", (0.75, 1.15, -0.15), (0.48, 0.52, 1.1)), ("transmission", (0.0, 0.85, 2.35), (1.4, 0.58, 0.65))),
        "vision": vision((-0.52, 1.55, -1.65), (0.52, 2.22, -0.35), (-0.42, 1.78, -1.25)),
        "gear": {"wheels_z": [-1.92, -0.96, 0.0, 0.96, 1.92], "wheel_r": 0.415, "wheel_y": 0.46,
                 "rollers": [], "track_x": 1.22, "track_w": 0.50, "idler": [-2.68, 0.62, 0.35], "sprocket": [2.62, 0.64, 0.36],
                 "pitch": 0.172, "link_t": 0.048, "horn": "alt", "num": [1.15, 0.45, -0.25, 0.32, 0.0036], "cmd": [0.52, 0.6, -0.35], "hatch_open": -1.85},
        "show": [],
    }

    # 13. T-34-85 Medium Tank (SU, 1944)
    V["t34_85"] = {
        "name": "T-34-85 obr. 1944", "short": "T-34-85", "model": "t34_85", "gun_model": "ziss53",
        "color": GREEN, "length": 6.10, "width": 3.00, "hull_bottom": 0.40, "hull_height": 1.50, "track_top": 0.98,
        "turret": {"pos": [0.0, 1.50, -0.45], "size": [1.85, 0.88, 2.28], "ring": 1.60}, "muzzle": 4.45,
        "transport_cap": 6, "open_riders": True,
        "speed_road": 14.8, "speed_field": 7.2, "reverse": 2.6, "turn_rate": 38.0, "traverse": 20.0,
        "armor": armor([45, 60], [45, 40], [45, 47], 20, 15, [90, 22], [75, 22], [52, 15], 20),
        "gun": {"name": "85 mm ZiS-S-53", "caliber": 85, "reload": 6.2, "dispersion": 0.30, "ammo": {
            "AP": ammo_ap("BR-365A", 32, 792, 138, 118, 0.38),
            "HE": ammo_he("O-365K", 24, 785, 290, 9.2, 24.0, 15),
        }},
        "coax": "dt", "hull_mg": "dt",
        "crew": crew(("driver", "driver", (-0.52, 1.05, -1.65)), ("radio", "hull gunner", (0.52, 1.05, -1.65)),
                     ("commander", "commander", (-0.42, 2.02, -0.05)), ("gunner", "gunner", (-0.42, 1.85, -0.75)),
                     ("loader", "loader", (0.48, 1.85, -0.45))),
        "modules": mods(("engine", (0.0, 0.98, 1.35), (1.3, 0.82, 1.65)), ("fuel", (-0.85, 1.02, 0.45), (0.35, 0.55, 1.2)),
                        ("ammo", (0.65, 1.05, -0.25), (0.48, 0.52, 1.1)), ("transmission", (0.0, 0.82, 2.35), (1.4, 0.58, 0.65))),
        "vision": vision((-0.52, 1.38, -1.85), (-0.42, 2.58, -0.05), (-0.42, 2.02, -1.25)),
        "gear": {"wheels_z": [-1.92, -0.96, 0.0, 0.96, 1.92], "wheel_r": 0.415, "wheel_y": 0.46,
                 "rollers": [], "track_x": 1.22, "track_w": 0.50, "idler": [-2.68, 0.62, 0.35], "sprocket": [2.62, 0.64, 0.36],
                 "pitch": 0.172, "link_t": 0.048, "horn": "alt", "num": [0.92, 0.42, 0.15, 0.25, 0.0038], "cmd": [-0.42, 0.98, 0.32], "hatch_open": -1.9},
        "show": [],
    }

    # 14. IS-2 Heavy Breakthrough Tank (SU, 1944)
    V["is2"] = {
        "name": "IS-2 obr. 1944", "short": "IS-2", "model": "is2", "gun_model": "d25t",
        "color": GREEN, "length": 6.77, "width": 3.09, "hull_bottom": 0.46, "hull_height": 1.68, "track_top": 1.08,
        "turret": {"pos": [0.0, 1.68, -0.62], "size": [1.96, 0.92, 2.45], "ring": 1.80}, "muzzle": 5.55,
        "transport_cap": 6, "open_riders": True,
        "speed_road": 10.2, "speed_field": 5.0, "reverse": 2.6, "turn_rate": 28.0, "traverse": 14.0,
        "armor": armor([120, 60], [90, 15], [60, 40], 30, 20, [110, 20], [90, 18], [90, 20], 30),
        "gun": {"name": "122 mm D-25T", "caliber": 122, "reload": 12.5, "dispersion": 0.32, "ammo": {
            "AP": ammo_ap("BR-471", 12, 795, 182, 155, 0.65),
            "HE": ammo_he("OF-471", 16, 795, 420, 12.5, 32.0, 26),
        }},
        "coax": "dt",
        "crew": crew(("driver", "driver", (0.0, 1.15, -2.15)), ("commander", "commander", (-0.42, 2.18, -0.15)),
                     ("gunner", "gunner", (-0.42, 1.98, -0.95)), ("loader", "loader", (0.48, 1.98, -0.55))),
        "modules": mods(("engine", (0.0, 1.05, 1.85), (1.45, 0.85, 1.75)), ("fuel", (-0.85, 1.05, 1.25), (0.42, 0.55, 1.1)),
                        ("ammo", (0.75, 1.22, -0.25), (0.52, 0.6, 1.3)), ("transmission", (0.0, 0.88, 2.65), (1.45, 0.58, 0.7))),
        "vision": vision((0.0, 1.48, -2.35), (-0.42, 2.75, -0.15), (-0.42, 2.15, -1.45)),
        "gear": {"wheels_z": [-1.85, -1.11, -0.37, 0.37, 1.11, 1.85], "wheel_r": 0.28, "wheel_y": 0.33,
                 "rollers": [[-1.35, 0.92, 0.09], [0.0, 0.92, 0.09], [1.35, 0.92, 0.09]],
                 "track_x": 1.22, "track_w": 0.65, "idler": [-2.72, 0.72, 0.38], "sprocket": [2.65, 0.74, 0.40],
                 "pitch": 0.16, "link_t": 0.055, "horn": "centre", "num": [0.98, 0.44, 0.15, 0.20, 0.0040], "cmd": [-0.42, 1.02, 0.35], "hatch_open": -1.9},
        "show": [],
    }
    return V


def main():
    with open(PATH, "r", encoding="utf-8") as f:
        data = json.load(f)

    # Enable tank desant riders on existing medium & heavy tanks too!
    for existing_rider_tank in ("t34", "t34_40", "kv1", "kv1_40", "kv1e", "pz4", "pz4_f", "pz3", "pz3_f"):
        if existing_rider_tank in data:
            data[existing_rider_tank]["transport_cap"] = 6
            data[existing_rider_tank]["open_riders"] = True

    wave2 = build_wave2()
    for vid, vdef in wave2.items():
        if "gear" in vdef:
            vdef["gear"]["links"] = links_for(vdef["gear"])
        data[vid] = vdef

    with open(PATH, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)

    print("UPDATED vehicles.json with %d Wave 2 vehicles:" % len(wave2))
    for vid, vdef in wave2.items():
        print("  %-12s %-28s links=%d" % (vid, vdef["name"], vdef["gear"]["links"]))


if __name__ == "__main__":
    main()
