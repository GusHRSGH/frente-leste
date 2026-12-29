"""Builds all 14 Wave 2 Eastern Front vehicles as articulated HQ GLBs + Cycles-baked
PBR textures (_col/_nrm/_orm.webp) + dark WWII chiaroscuro 2D portraits (.jpg).

Usage (single vehicle or all):
  blender -b --factory-startup -P tools/blender/wave2_vehicles.py -- all
  blender -b --factory-startup -P tools/blender/wave2_vehicles.py -- tiger1 panther
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(HERE)
import lib  # noqa: E402
import tank_lib as tl  # noqa: E402
import tank_finish  # noqa: E402
from tank_lib import add  # noqa: E402

OUT_VEH = os.path.abspath(os.path.join(HERE, "..", "..", "assets", "models", "vehicles"))
OUT_PORT = os.path.abspath(os.path.join(HERE, "..", "..", "assets", "ui", "unit_portraits"))

DUNKELGELB = (0.28, 0.23, 0.12)   # RAL 7028 Dunkelgelb (linear)


def tire_wheel(m, r, width, hub_r=0.22, name="Wheel", dual=False):
    """Chunky WWII military rubber tire with steel rim, lug bolts & optional dual rear tires."""
    p = lib.Part(name)
    offsets = (-width * 0.54, width * 0.54) if dual else (0.0,)
    hw = width * 0.48
    for ox in offsets:
        prof = [
            (r * 0.56, ox - hw * 0.85), (r * 0.82, ox - hw), (r * 0.98, ox - hw * 0.88),
            (r, ox - hw * 0.55), (r, ox + hw * 0.55), (r * 0.98, ox + hw * 0.88),
            (r * 0.82, ox + hw), (r * 0.56, ox + hw * 0.85),
        ]
        lib.lathe(p, prof, (0, 0, 0), m.rubber, seg=28)
        # Heavy tire tread blocks around circumference
        for k in range(18):
            a = math.tau * k / 18
            lib.box(p, (ox, math.cos(a) * (r - 0.01), math.sin(a) * (r - 0.01)),
                    (hw * 1.75, 0.032, 0.055), m.rubber, -a)
        # Steel wheel disc & recessed hub
        lib.lathe(p, [(0.0, ox - hw * 0.6), (r * 0.58, ox - hw * 0.6), (r * 0.58, ox + hw * 0.55),
                      (hub_r, ox + hw * 0.72), (0.0, ox + hw * 0.72)], (0, 0, 0), m.paint, seg=24)
        for k in range(6):
            a = math.tau * k / 6
            lib.tube(p, (ox + hw * 0.45, math.cos(a) * r * 0.34, math.sin(a) * r * 0.34),
                     (ox + hw * 0.68, math.cos(a) * r * 0.34, math.sin(a) * r * 0.34), 0.022, m.steel, seg=8)
    return p.finish(36.0)


def muzzle_brake(part, m, tip, r_outer, length=0.28):
    """Iconic WWII German/Soviet double-baffle cylindrical muzzle brake extending forward (-Z) from tip."""
    x, y, z = tip
    lib.tube(part, (x, y, z), (x, y, z - length * 0.36), r_outer, m.paint, r_outer, seg=16)
    lib.tube(part, (x, y, z - length * 0.36), (x, y, z - length * 0.64), r_outer * 0.72, m.black, seg=14)
    lib.tube(part, (x, y, z - length * 0.64), (x, y, z - length), r_outer, m.paint, r_outer, seg=16)
    lib.tube(part, (x, y, z - length), (x, y, z - length - 0.01), r_outer * 0.55, m.black, seg=12)


# =========================================================================
# 1. OPEL BLITZ 3t SUPPLY & TROOP TRUCK (DE)
# =========================================================================
def build_opel_blitz():
    D = tl.vdef("opel_blitz")
    G = D["gear"]
    m = tl.Mats(tl.GERMAN_GREY, seed=21)
    h = lib.Part("Hull")
    # Heavy chassis frame rails + axles + front bumper
    for s in (-1, 1):
        lib.box(h, (s * 0.42, 0.58, -0.15), (0.10, 0.16, 5.25), m.steel)
    lib.box(h, (0.0, 0.56, -2.76), (2.05, 0.16, 0.14), m.paint)
    lib.tube(h, (-0.9, 0.45, -2.05), (0.9, 0.45, -2.05), 0.06, m.steel, seg=10)
    lib.tube(h, (-0.9, 0.45, 1.55), (0.9, 0.45, 1.55), 0.09, m.steel, seg=10)
    # Tapered Opel Blitz engine hood & vertical radiator grille
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.46, 0.85, -2.62), (0.44, 1.48, -2.58), (0.56, 0.85, -1.25), (0.55, 1.56, -1.25))], m.paint)
    lib.box(h, (0.0, 1.18, -2.63), (0.76, 0.54, 0.05), m.black)
    for k in range(7):
        lib.box(h, (-0.30 + k * 0.10, 1.18, -2.65), (0.022, 0.52, 0.03), m.steel)
    # Curved front fenders + headlights + Notek blackout light
    for s in (-1, 1):
        lib.prism(h, 0.24, [(0.62, -2.62), (1.02, -2.28), (1.04, -1.68), (0.64, -1.15), (0.58, -1.15),
                            (0.95, -1.70), (0.94, -2.25), (0.58, -2.55)], m.paint, s * 0.82)
        lib.box(h, (s * 0.86, 0.64, -0.68), (0.34, 0.05, 0.92), m.steel)  # running boards
        tl.headlight(h, m, (s * 0.72, 1.06, -2.50), r=0.095)
    tl.notek(h, m, (-0.88, 1.06, -2.42))
    # Cab: lower doors, recessed split windshield, gently domed steel roof
    lib.box(h, (0.0, 1.24, -0.68), (1.72, 0.78, 1.18), m.paint)
    lib.box(h, (0.0, 1.84, -0.64), (1.62, 0.46, 1.08), m.paint)
    lib.box(h, (0.0, 1.84, -1.19), (1.42, 0.34, 0.04), m.glass)
    lib.box(h, (0.0, 1.84, -1.20), (0.04, 0.36, 0.05), m.paint)
    for s in (-1, 1):
        lib.box(h, (s * 0.82, 1.84, -0.68), (0.04, 0.34, 0.66), m.glass)
    lib.box(h, (0.0, 2.09, -0.64), (1.68, 0.07, 1.16), m.paint)
    # Cargo bed platform + wooden sideboards + arched canvas canopy + stacked supply crates inside rear
    lib.box(h, (0.0, 0.98, 1.32), (2.14, 0.14, 2.86), m.wood)
    for s in (-1, 1):
        lib.box(h, (s * 1.04, 1.32, 1.32), (0.07, 0.56, 2.84), m.wood)
        for z in (0.15, 0.92, 1.72, 2.52):
            lib.box(h, (s * 1.08, 1.32, z), (0.04, 0.58, 0.06), m.steel)
    lib.box(h, (0.0, 1.32, 2.74), (2.10, 0.56, 0.07), m.wood)  # tailgate
    # Canvas tarp roof & sides (arched silhouette)
    pts_c = []
    for z in (-0.08, 2.72):
        for s in (-1, 1):
            pts_c += [(s * 1.04, 1.56, z), (s * 1.00, 2.18, z), (s * 0.65, 2.46, z), (0.0, 2.54, z)]
    lib.hull(h, pts_c, m.canvas)
    # Vertical canvas side tie-down straps along the wooden sideboards
    for s in (-1, 1):
        for z in (0.15, 0.92, 1.72, 2.52):
            lib.box(h, (s * 1.055, 1.72, z), (0.025, 0.34, 0.045), m.strap)
    # Rear supply crates peeking out the open back + jerrycans on running board
    tl.crate(h, m, (-0.42, 1.24, 2.38), (0.68, 0.38, 0.52))
    tl.crate(h, m, (0.38, 1.24, 2.38), (0.64, 0.36, 0.50))
    tl.jerrycan(h, m, (-0.90, 0.86, -0.35))
    h.finish(30.0, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.24, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.22, name="Wheel", dual=True)


# =========================================================================
# 2. ZIS-5 3t SUPPLY & TROOP TRUCK (SU)
# =========================================================================
def build_zis5():
    D = tl.vdef("zis5")
    G = D["gear"]
    m = tl.Mats(tl.SOVIET_4BO, seed=22)
    h = lib.Part("Hull")
    for s in (-1, 1):
        lib.box(h, (s * 0.42, 0.58, -0.10), (0.10, 0.16, 5.25), m.steel)
    lib.box(h, (0.0, 0.56, -2.74), (2.02, 0.16, 0.14), m.steel)
    lib.tube(h, (-0.9, 0.45, -2.02), (0.9, 0.45, -2.02), 0.06, m.steel, seg=10)
    lib.tube(h, (-0.9, 0.45, 1.58), (0.9, 0.45, 1.58), 0.09, m.steel, seg=10)
    # Boxy ZiS-5 hood + tall flat Soviet radiator + angled fenders
    lib.box(h, (0.0, 1.22, -1.94), (0.86, 0.66, 1.32), m.paint)
    lib.box(h, (0.0, 1.22, -2.62), (0.78, 0.62, 0.06), m.black)
    for k in range(8):
        lib.box(h, (-0.32 + k * 0.09, 1.22, -2.65), (0.02, 0.56, 0.03), m.steel)
    for s in (-1, 1):
        lib.prism(h, 0.24, [(0.62, -2.58), (1.02, -2.22), (1.02, -1.65), (0.64, -1.12), (0.58, -1.12),
                            (0.94, -1.68), (0.94, -2.18), (0.58, -2.50)], m.paint, s * 0.80)
        lib.box(h, (s * 0.84, 0.64, -0.68), (0.34, 0.05, 0.92), m.wood)
        tl.headlight(h, m, (s * 0.64, 1.06, -2.52), r=0.10)
    # Square-shouldered ZiS-5 cab with wooden door framing & flat visor roof
    lib.box(h, (0.0, 1.26, -0.72), (1.68, 0.80, 1.12), m.paint)
    lib.box(h, (0.0, 1.86, -0.72), (1.60, 0.48, 1.06), m.paint)
    lib.box(h, (0.0, 1.86, -1.26), (1.40, 0.36, 0.04), m.glass)
    for s in (-1, 1):
        lib.box(h, (s * 0.81, 1.86, -0.72), (0.04, 0.34, 0.64), m.glass)
    lib.box(h, (0.0, 2.13, -0.76), (1.68, 0.07, 1.24), m.paint)
    # Cargo bed + wooden slats + heavy Soviet canvas tarp canopy
    lib.box(h, (0.0, 0.98, 1.34), (2.16, 0.14, 2.90), m.wood)
    for s in (-1, 1):
        lib.box(h, (s * 1.05, 1.34, 1.34), (0.08, 0.58, 2.88), m.paint)
    lib.box(h, (0.0, 1.34, 2.78), (2.12, 0.58, 0.08), m.paint)
    pts_c = []
    for z in (-0.08, 2.74):
        for s in (-1, 1):
            pts_c += [(s * 1.05, 1.60, z), (s * 1.00, 2.22, z), (s * 0.66, 2.48, z), (0.0, 2.56, z)]
    lib.hull(h, pts_c, m.canvas)
    tl.crate(h, m, (-0.42, 1.24, 2.42), (0.68, 0.38, 0.52))
    tl.crate(h, m, (0.40, 1.24, 2.42), (0.64, 0.36, 0.50))
    h.finish(30.0, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.24, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.22, name="Wheel", dual=True)


# =========================================================================
# 3. SD.KFZ. 251/1 HANOMAG HALFTRACK (DE)
# =========================================================================
def build_sdkfz251():
    D = tl.vdef("sdkfz251")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.GERMAN_GREY, seed=251)
    h = lib.Part("Hull")
    # Faceted angular Hanomag lower & upper armored boat-hull
    # Engine nose (-2.85 to -1.15)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.48, 0.52, -2.85), (0.48, 1.24, -2.72), (0.72, 0.52, -1.15), (0.62, 1.46, -1.15))], m.paint)
    lib.box(h, (0.0, 0.92, -2.79), (0.76, 0.42, 0.05), m.black)  # armored radiator shutter
    # Open-top armored crew & troop compartment walls (faceted boat sides)
    lib.box(h, (0.0, 0.72, 0.72), (1.68, 0.34, 3.76), m.paint)  # floor tub
    # Sloped front driver glacis plate with dual visors
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.76, 1.12, -1.25), (0.98, 1.22, -0.95), (0.82, 1.72, -0.58), (0.68, 1.72, -0.68))], m.paint)
    for s in (-1, 1):
        tl.visor(h, m, (s * 0.42, 1.44, -0.92), 0.34, 0.14)
        # Faceted lower-out / upper-in armored side walls (open top!)
        lib.hull(h, [(s * x, y, z) for z in (-1.05, 2.52) for x, y in (
            (0.76, 0.82), (1.06, 1.18), (0.82, 1.72), (0.74, 1.72), (0.96, 1.18), (0.68, 0.82))], m.paint)
        # Interior wooden troop benches
        lib.box(h, (s * 0.60, 1.06, 1.05), (0.34, 0.08, 2.65), m.wood)
        # Front wheel mudguards & side stowage bins
        tl.fender(h, m, s, 0.55, 1.04, 0.92, -2.62, -1.55, front=0.35, rear=0.25)
        lib.box(h, (s * 0.96, 0.98, 0.65), (0.18, 0.26, 2.35), m.paint)
        tl.headlight(h, m, (s * 0.88, 1.08, -2.35), r=0.085)
    # Sloped rear armor & twin troop doors
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.84, 0.82, 2.52), (0.78, 1.72, 2.28), (0.72, 1.72, 2.20), (0.78, 0.82, 2.44))], m.paint)
    lib.box(h, (0.0, 1.26, 2.42), (0.86, 0.78, 0.06), m.steel, -0.25)
    tl.notek(h, m, (-0.75, 1.04, -2.55))
    tl.antenna(h, m, (0.84, 1.72, -0.25), 1.8)
    h.finish(30.0, box_uv=0.6)

    # Shielded roof MG 34 mount (Turret + Gun_mg34_mount)
    t = lib.Part("Turret")
    lib.tube(t, (TP[0], TP[1] - 0.12, TP[2]), (TP[0], TP[1] + 0.14, TP[2]), 0.045, m.steel, seg=10)
    # Angled armored MG gun shield
    lib.box(t, (TP[0], TP[1] + 0.24, TP[2] - 0.14), (0.58, 0.36, 0.03), m.paint, -0.24)
    for s in (-1, 1):
        lib.box(t, (TP[0] + s * 0.32, TP[1] + 0.24, TP[2] - 0.02), (0.03, 0.34, 0.24), m.paint, 0.0)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.24, TP[2] - 0.06)
    g = lib.Part("Gun_mg34_mount")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.12), (0.08, 0.09, 0.44), m.steel)
    lib.tube(g, (gp[0], gp[1], gp[2] - 0.34), (gp[0], gp[1], gp[2] - 1.02), 0.024, m.steel, 0.018, seg=10)
    lib.tube(g, (gp[0] - 0.11, gp[1] + 0.02, gp[2] - 0.10), (gp[0] - 0.11, gp[1] + 0.02, gp[2] + 0.04), 0.075, m.paint, seg=12)  # saddle drum
    g.finish(30.0, origin=gp, box_uv=0.6)

    # Rear halftrack running gear + front steerable tires
    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.08, "gap": 0.04, "hub": 0.3, "dish": 0.1},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.12}, idler_kw={"spokes": 6, "open_": True}, horn="centre")
    tire_wheel(m, G["front_r"], 0.22, name="FrontWheel", dual=False)


# =========================================================================
# 4. SD.KFZ. 222 ARMORED SCOUT CAR (DE)
# =========================================================================
def build_sdkfz222():
    D = tl.vdef("sdkfz222")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.GERMAN_GREY, seed=222)
    h = lib.Part("Hull")
    # Faceted diamond-section octagonal hull (iconic Sd.Kfz. 222 wedge silhouette!)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.55, 0.56, -2.35), (0.52, 0.96, -2.38), (0.98, 1.04, -1.25), (0.98, 1.04, 1.25),
        (0.68, 0.96, 2.28), (0.62, 0.58, 2.20), (0.66, 1.48, -0.95), (0.66, 1.48, 0.98),
        (0.54, 1.25, 2.15))], m.paint)
    for s in (-1, 1):
        tl.fender(h, m, s, 0.72, 1.06, 0.95, -1.92, -0.88, front=0.28, rear=0.24)
        tl.fender(h, m, s, 0.72, 1.06, 0.95, 0.88, 1.92, front=0.24, rear=0.28)
        tl.headlight(h, m, (s * 0.78, 1.12, -2.02), r=0.08)
        tl.side_visor(h, m, (s * 0.82, 1.26, -0.95), s, 0.22, 0.10)
    tl.visor(h, m, (0.0, 1.24, -1.78), 0.36, 0.14)
    tl.antenna(h, m, (0.62, 1.48, 0.85), 1.95)
    # Rear engine louvers
    for k in range(5):
        lib.box(h, (0.0, 1.36 - k * 0.02, 1.22 + k * 0.16), (0.86, 0.025, 0.06), m.black)
    h.finish(30.0, box_uv=0.6)

    # Faceted open-top 10-sided turret with mesh anti-grenade frame
    t = lib.Part("Turret")
    def octo(r):
        return [(math.sin(math.tau * k / 8 + math.pi / 8) * r, -math.cos(math.tau * k / 8 + math.pi / 8) * r * 1.06) for k in range(8)]
    tl.shell(t, TP, [(0.0, octo(0.62)), (0.56, octo(0.46))], m.paint)
    # Mesh cage frame bars over top
    for s in (-1, 1):
        lib.tube(t, (TP[0] + s * 0.42, TP[1] + 0.56, TP[2] - 0.35), (TP[0] + s * 0.42, TP[1] + 0.56, TP[2] + 0.35), 0.018, m.steel, seg=8)
    lib.tube(t, (TP[0] - 0.42, TP[1] + 0.56, TP[2]), (TP[0] + 0.42, TP[1] + 0.56, TP[2]), 0.018, m.steel, seg=8)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.32, TP[2] - 0.48)
    g = lib.Part("Gun_kwk30")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.08), (0.34, 0.22, 0.24), m.paint)
    lib.tube(g, (gp[0] - 0.05, gp[1], gp[2] - 0.18), (gp[0] - 0.05, gp[1], gp[2] - 1.38), 0.036, m.steel, 0.026, seg=12)
    lib.tube(g, (gp[0] - 0.05, gp[1], gp[2] - 1.36), (gp[0] - 0.05, gp[1], gp[2] - 1.46), 0.042, m.steel, seg=12)  # flash hider
    lib.tube(g, (gp[0] + 0.11, gp[1], gp[2] - 0.18), (gp[0] + 0.11, gp[1], gp[2] - 0.72), 0.020, m.steel, seg=8)  # coax MG 34
    g.finish(30.0, origin=gp, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.24, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.24, name="Wheel", dual=False)


# =========================================================================
# 5. BA-10M 6x4 ARMORED CAR (SU)
# =========================================================================
def build_ba10():
    D = tl.vdef("ba10")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=10)
    h = lib.Part("Hull")
    # Sloped armored engine nose + driver cab + rear fighting box
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.48, 0.62, -2.25), (0.44, 1.24, -2.18), (0.58, 0.62, -1.02), (0.54, 1.36, -1.02))], m.paint)
    lib.box(h, (0.0, 0.94, -2.24), (0.76, 0.46, 0.06), m.black)
    # Crew compartment + rear armored body over tandem rear axles
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.76, 0.64, -1.02), (0.86, 1.15, -1.02), (0.72, 1.66, -0.45), (0.72, 1.66, 2.02),
        (0.86, 1.15, 2.25), (0.76, 0.68, 2.18))], m.paint)
    tl.visor(h, m, (-0.32, 1.36, -0.82), 0.32, 0.14)
    tl.ball_mg(h, m, (0.34, 1.34, -0.82), r=0.09, length=0.28)
    for s in (-1, 1):
        tl.fender(h, m, s, 0.62, 1.06, 0.92, -2.02, -0.95, front=0.25, rear=0.2)
        tl.fender(h, m, s, 0.72, 1.06, 0.94, 0.12, 2.15, front=0.22, rear=0.25)
        tl.headlight(h, m, (s * 0.68, 1.12, -2.05), r=0.085)
        # Signature flank-mounted spare tires between front and rear axles!
        lib.lathe(h, [(0.16, -0.09), (0.36, -0.09), (0.38, 0.0), (0.36, 0.09), (0.16, 0.09)],
                  (s * 0.92, 0.88, -0.32), m.rubber, seg=20)
    h.finish(30.0, box_uv=0.6)

    # Conical Soviet 45mm BA-10 turret + hatch + 45mm 20-K gun
    t = lib.Part("Turret")
    tl.shell(t, TP, [(0.0, tl.outline([(0.44, -0.62), (0.62, -0.15), (0.60, 0.45), (0.38, 0.82)], 0.14, 5)),
                     (0.62, tl.outline([(0.34, -0.52), (0.50, -0.10), (0.48, 0.38), (0.30, 0.72)], 0.12, 5))], m.paint)
    t.finish(30.0, origin=TP, box_uv=0.6)

    hatch = lib.Part("Hatch")
    lib.box(hatch, add(TP, (0.0, 0.64, 0.12)), (0.52, 0.04, 0.46), m.paint)
    hatch.finish(30.0, origin=add(TP, (0.0, 0.64, -0.10)), box_uv=0.6)

    gp = add(TP, (0.0, 0.30, -0.56))
    g = lib.Part("Gun_20k")
    lib.box(g, add(gp, (0, 0, -0.08)), (0.38, 0.24, 0.26), m.paint)
    lib.tube(g, add(gp, (0, 0, -0.18)), add(gp, (0, 0, -1.56)), 0.052, m.paint, 0.042, seg=14)
    lib.tube(g, add(gp, (0, 0, -1.56)), add(gp, (0, 0, -1.57)), 0.025, m.black, seg=10)
    lib.tube(g, add(gp, (0.14, 0, -0.16)), add(gp, (0.14, 0, -0.44)), 0.022, m.steel, seg=8)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.22, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.20, name="Wheel", dual=True)


# =========================================================================
# 6. STUG III AUSF. G CASEMATE ASSAULT GUN (DE)
# =========================================================================
def build_stug3():
    D = tl.vdef("stug3")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(DUNKELGELB, seed=33)
    h = lib.Part("Hull")
    # Low Pz III hull tub + glacis + long engine deck
    lib.prism(h, 0.98, [(0.38, -2.28), (0.82, -2.72), (1.16, -2.65), (1.16, 2.52), (0.68, 2.66), (0.38, 2.38)], m.paint)
    lib.prism(h, 1.18, [(1.06, -2.66), (1.28, -1.78), (1.28, 2.48), (1.06, 2.58)], m.paint)
    # Iconic low faceted StuG III G armored fighting casemate (-1.78 to +0.85)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (1.22, 1.24, -1.76), (1.12, 1.92, -1.32), (1.22, 1.24, 0.85), (1.06, 1.92, 0.78))], m.paint)
    # Commander cupola on left casemate roof + driver visor + rear air intakes + Schürzen brackets
    tl.cupola(h, m, (0, 0, 0), (-0.42, 1.92, 0.35), 0.28, 0.20)
    tl.visor(h, m, (-0.54, 1.56, -1.62), 0.36, 0.16)
    for s in (-1, 1):
        tl.fender(h, m, s, 1.06, 1.46, 1.08, -2.42, 2.48, front=0.42, rear=0.25)
        # Sloped Schürzen side armor plates (signature Ausf. G look!)
        lib.box(h, (s * 1.48, 1.02, 0.05), (0.035, 0.68, 4.15), m.paint)
        tl.headlight(h, m, (s * 1.26, 1.24, -2.28), r=0.08)
    tl.notek(h, m, (-1.12, 1.20, -2.35))
    tl.antenna(h, m, (1.02, 1.92, 0.62), 1.9)
    h.finish(30.0, box_uv=0.6)
    tl.stowage(m, 1.32, 1.72, 1.0, True)

    # Saukopf ("pig's head") rounded cast casemate mantlet (pivots ±12°)
    t = lib.Part("Turret")
    lib.hull(t, [(TP[0] + sx * x, TP[1] + sy * y, TP[2] + z) for sx in (-1, 1) for sy in (-1, 1)
                 for x, y, z in ((0.44, 0.26, 0.05), (0.34, 0.22, -0.32), (0.22, 0.16, -0.52))], m.cast)
    t.finish(30.0, origin=TP, box_uv=0.6)

    hatch = lib.Part("Hatch")
    lib.lathe_y(hatch, [(0, 2.12), (0.22, 2.12), (0.22, 2.16), (0, 2.16)], (-0.42, 0.0, 0.35), m.paint, seg=18)
    hatch.finish(30.0, origin=(-0.42, 2.14, 0.58), box_uv=0.6)

    gp = add(TP, (0.0, 0.04, -0.22))
    g = lib.Part("Gun_stuk40")
    lib.tube(g, add(gp, (0, 0, -0.15)), add(gp, (0, 0, -0.78)), 0.12, m.paint, 0.10, seg=16)
    lib.tube(g, add(gp, (0, 0, -0.78)), add(gp, (0, 0, -2.55)), 0.078, m.paint, 0.064, seg=16, caps=False)
    muzzle_brake(g, m, add(gp, (0, 0, -2.55)), 0.11, 0.30)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.1, "gap": 0.07, "hub": 0.38, "dish": 0.08},
            sprocket_kw={"teeth": 20, "holes": 6, "hole_r": 0.14}, idler_kw={"spokes": 6, "open_": True}, horn="centre")


# =========================================================================
# 7. MARDER II TANK DESTROYER (DE)
# =========================================================================
def build_marder2():
    D = tl.vdef("marder2")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.GERMAN_GREY, seed=131)
    h = lib.Part("Hull")
    # Compact Pz II lower hull
    lib.prism(h, 0.86, [(0.36, -1.96), (0.72, -2.35), (1.06, -2.28), (1.06, 2.22), (0.64, 2.34), (0.36, 2.08)], m.paint)
    lib.prism(h, 0.96, [(0.98, -2.28), (1.22, -1.45), (1.22, 2.15), (0.98, 2.25)], m.paint)
    # High, open-top, angular thin-armored fighting superstructure (iconic Marder II silhouette!)
    # Front sloped shield + flared left/right armored side shields (open top & rear!)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.98, 1.22, -1.12), (0.94, 2.12, -0.62), (0.90, 2.12, -0.56), (0.94, 1.22, -1.04))], m.paint)
    for s in (-1, 1):
        lib.hull(h, [(s * x, y, z) for z in (-0.98, 1.38) for x, y in (
            (0.98, 1.22), (1.08, 1.72), (0.96, 2.12), (0.91, 2.12), (1.02, 1.72), (0.92, 1.22))], m.paint)
        tl.fender(h, m, s, 0.86, 1.14, 0.96, -2.18, 2.18, front=0.34, rear=0.22)
        tl.headlight(h, m, (s * 0.98, 1.12, -2.02), r=0.075)
    tl.visor(h, m, (-0.38, 1.16, -1.85), 0.30, 0.13)
    tl.antenna(h, m, (0.95, 2.10, 0.85), 1.8)
    h.finish(30.0, box_uv=0.6)

    t = lib.Part("Turret")
    lib.box(t, (TP[0], TP[1] + 0.12, TP[2] - 0.18), (0.68, 0.56, 0.04), m.paint, -0.22)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = add(TP, (0.0, 0.14, -0.08))
    g = lib.Part("Gun_pak40_m")
    lib.box(g, add(gp, (0, 0, 0.25)), (0.24, 0.24, 0.72), m.steel)  # heavy PaK 40 breech block
    lib.tube(g, add(gp, (0, 0, -0.15)), add(gp, (0, 0, -2.65)), 0.074, m.paint, 0.058, seg=16, caps=False)
    muzzle_brake(g, m, add(gp, (0, 0, -2.65)), 0.108, 0.30)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.09, "gap": 0.06, "hub": 0.36, "dish": 0.1},
            sprocket_kw={"teeth": 18, "holes": 6, "hole_r": 0.13}, idler_kw={"spokes": 6, "open_": True}, horn="centre")


# =========================================================================
# 8. PANZER IV AUSF. H (DUNKELGELB + SCHÜRZEN + LONG 7.5cm L/48) (DE)
# =========================================================================
def build_pz4_h():
    D = tl.vdef("pz4_h")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(DUNKELGELB, seed=48)
    ROOF = D["hull_height"]
    h = lib.Part("Hull")
    lib.prism(h, 0.98, [(0.4, -2.32), (0.80, -2.88), (1.14, -2.86), (1.14, 2.66), (0.72, 2.78), (0.4, 2.48)], m.paint)
    lib.prism(h, 1.18, [(1.12, -2.88), (1.30, -1.92), (ROOF, -1.88), (ROOF, 0.98), (ROOF - 0.08, 1.08),
                        (ROOF - 0.08, 2.54), (1.12, 2.66)], m.paint)
    tl.visor(h, m, (-0.52, 1.50, -1.91), 0.42, 0.18)
    tl.ball_mg(h, m, (0.50, 1.46, -1.92), r=0.13, length=0.32)
    for s in (-1, 1):
        tl.fender(h, m, s, 1.14, 1.44, 1.14, -2.48, 2.60, front=0.48, rear=0.28)
        # Signature Panzer IV Ausf. H hanging Schürzen hull skirts (5 segmented plates per side!)
        for k in range(5):
            lib.box(h, (s * 1.56, 1.02, -1.85 + k * 0.92), (0.035, 0.78, 0.87), m.paint)
            lib.tube(h, (s * 1.40, 1.38, -1.85 + k * 0.92), (s * 1.56, 1.38, -1.85 + k * 0.92), 0.022, m.steel, seg=8)
        tl.headlight(h, m, (s * 1.24, 1.30, -2.38), r=0.08)
    tl.notek(h, m, (-1.10, 1.25, -2.45))
    tl.antenna(h, m, (1.24, 1.54, 0.78), 1.9)
    h.finish(30.0, box_uv=0.6)
    tl.stowage(m, ROOF - 0.10, 1.75, 1.02, True)

    # Pz IV H Turret + wrap-around armored Turret Schürzen skirts + rear stowage bin
    t = lib.Part("Turret")
    tl.shell(t, TP, [(0.0, tl.outline([(0.60, -0.88), (0.92, -0.54), (0.92, 0.56), (0.66, 0.98), (0.30, 1.04)], 0.15, 5)),
                     (0.70, tl.outline([(0.48, -0.76), (0.68, -0.44), (0.68, 0.44), (0.44, 0.84), (0.25, 0.88)], 0.12, 5))], m.paint)
    # Iconic spaced turret Schürzen armor horse-shoe wrap around left, rear, right!
    for s in (-1, 1):
        lib.box(t, add(TP, (s * 1.04, 0.36, -0.05)), (0.03, 0.68, 1.48), m.paint)
        lib.box(t, add(TP, (s * 0.88, 0.36, 0.84)), (0.03, 0.68, 0.54), m.paint, 0.0)
    lib.box(t, add(TP, (0.0, 0.36, 1.22)), (1.42, 0.66, 0.035), m.paint)
    tl.cupola(t, m, TP, (0.0, 0.70, 0.62), 0.31, 0.22)
    t.finish(30.0, origin=TP, box_uv=0.6)

    hatch = lib.Part("Hatch")
    lib.lathe_y(hatch, [(0, 0.92), (0.24, 0.92), (0.24, 0.96), (0, 0.96)], add(TP, (0, 0, 0.62)), m.paint, seg=18)
    hatch.finish(30.0, origin=add(TP, (0, 0.94, 0.86)), box_uv=0.6)

    gp = add(TP, (0.0, 0.36, -0.74))
    g = lib.Part("Gun_kwk40")
    lib.hull(g, [add(gp, (sx * 0.38, sy * 0.24, z)) for sx in (-1, 1) for sy in (-1, 1) for z in (-0.06, -0.24)], m.paint)
    lib.tube(g, add(gp, (0, 0, -0.22)), add(gp, (0, 0, -0.82)), 0.12, m.paint, 0.10, seg=16)
    lib.tube(g, add(gp, (0, 0, -0.82)), add(gp, (0, 0, -2.92)), 0.078, m.paint, 0.064, seg=16, caps=False)
    muzzle_brake(g, m, add(gp, (0, 0, -2.92)), 0.112, 0.32)
    lib.tube(g, add(gp, (0.22, 0, -0.20)), add(gp, (0.22, 0, -0.45)), 0.028, m.steel, seg=8)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.10, "gap": 0.07, "hub": 0.40, "dish": 0.05},
            sprocket_kw={"teeth": 20, "holes": 6, "hole_r": 0.15}, idler_kw={"spokes": 7, "open_": True}, horn="centre")


# =========================================================================
# 9. PANZERKAMPFWAGEN V PANTHER AUSF. A (DE, 1943)
# =========================================================================
def build_panther():
    D = tl.vdef("panther")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(DUNKELGELB, seed=55)
    h = lib.Part("Hull")
    # Iconic steeply sloped 55° Panther glacis + angled hull sides + wide engine deck
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (1.06, 0.54, -2.75), (1.06, 1.05, -3.38), (1.62, 1.24, -2.95), (1.62, 1.24, 3.12),
        (1.24, 1.92, -1.62), (1.24, 1.92, 2.75), (1.06, 0.56, 2.78), (1.06, 1.22, 3.24))], m.paint)
    # Armored driver visor + hull MG ball mount on glacis
    tl.visor(h, m, (-0.58, 1.56, -2.26), 0.38, 0.14)
    tl.ball_mg(h, m, (0.58, 1.54, -2.28), r=0.14, length=0.34)
    # Twin rear stowage boxes + twin angled Panther exhaust pipes + engine deck cooling fans
    for s in (-1, 1):
        lib.box(h, (s * 1.15, 1.52, 3.25), (0.68, 0.52, 0.34), m.paint)
        lib.tube(h, (s * 0.36, 1.25, 3.24), (s * 0.36, 1.88, 3.40), 0.085, m.steel, seg=12)
        lib.lathe_y(h, [(0.0, 1.92), (0.36, 1.92), (0.36, 1.97), (0.0, 1.97)], (s * 0.58, 0.0, 1.75), m.steel, seg=20)
        # Side Schürzen skirt strips
        lib.box(h, (s * 1.65, 1.08, -0.05), (0.035, 0.56, 5.15), m.paint)
        tl.headlight(h, m, (s * 1.38, 1.38, -2.85), r=0.08)
    tl.tow_cable(h, m, (-1.45, 1.62, -1.2), (-1.45, 1.62, 1.8), r=0.022)
    tl.antenna(h, m, (1.18, 1.92, 2.55), 2.0)
    h.finish(30.0, box_uv=0.6)

    # Faceted sloped Panther turret + large cast commander cupola
    t = lib.Part("Turret")
    tl.shell(t, TP, [(0.0, tl.outline([(0.68, -1.08), (1.02, -0.58), (0.98, 0.92), (0.64, 1.38)], 0.12, 5)),
                     (0.88, tl.outline([(0.54, -0.92), (0.76, -0.45), (0.72, 0.78), (0.48, 1.18)], 0.10, 5))], m.paint)
    tl.cupola(t, m, TP, (-0.42, 0.88, 0.35), 0.34, 0.25)
    t.finish(30.0, origin=TP, box_uv=0.6)

    hatch = lib.Part("Hatch")
    lib.lathe_y(hatch, [(0, 1.13), (0.26, 1.13), (0.26, 1.18), (0, 1.18)], add(TP, (-0.42, 0, 0.35)), m.paint, seg=18)
    hatch.finish(30.0, origin=add(TP, (-0.42, 1.15, 0.60)), box_uv=0.6)

    # Rounded cylindrical Panther gun mantlet + extra-long 7.5 cm KwK 42 L/70 cannon
    gp = add(TP, (0.0, 0.44, -0.98))
    g = lib.Part("Gun_kwk42")
    lib.lathe(g, [(0.0, -0.62), (0.36, -0.60), (0.38, 0.0), (0.36, 0.60), (0.0, 0.62)], gp, m.cast, seg=20)
    lib.tube(g, add(gp, (0, 0, -0.28)), add(gp, (0, 0, -1.15)), 0.135, m.paint, 0.11, seg=16)
    lib.tube(g, add(gp, (0, 0, -1.15)), add(gp, (0, 0, -4.18)), 0.086, m.paint, 0.068, seg=16, caps=False)
    muzzle_brake(g, m, add(gp, (0, 0, -4.18)), 0.122, 0.34)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.14, "gap": 0.06, "hub": 0.35, "nuts": 12, "dish": 0.08},
            sprocket_kw={"teeth": 17, "holes": 6, "hole_r": 0.16}, idler_kw={"spokes": 6, "open_": True}, horn="centre")


# =========================================================================
# 10. PANZERKAMPFWAGEN VI TIGER I AUSF. E (DE, 1943)
# =========================================================================
def build_tiger1():
    D = tl.vdef("tiger1")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(DUNKELGELB, seed=88)
    h = lib.Part("Hull")
    # Iconic wide, flat-walled, boxy Tiger I hull (3.56m wide!)
    lib.prism(h, 1.08, [(0.47, -2.55), (0.98, -3.12), (1.28, -3.05), (1.28, 2.95), (0.78, 3.08), (0.47, 2.75)], m.paint)
    # Massive overhanging boxy upper hull superstructure covering the wide tracks
    lib.box(h, (0.0, 1.54, 0.08), (3.42, 0.68, 5.45), m.paint)
    # Sloped front glacis deck + vertical 100mm driver/bow-MG plate
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (1.68, 1.18, -3.08), (1.68, 1.24, -2.62), (1.68, 1.88, -2.52), (1.68, 1.88, -2.25))], m.paint)
    tl.visor(h, m, (-0.68, 1.58, -2.65), 0.44, 0.18)
    tl.ball_mg(h, m, (0.68, 1.54, -2.65), r=0.14, length=0.35)
    # Twin signature vertical armored rear exhaust shrouds + cooling grates + spare track links on front
    for s in (-1, 1):
        lib.box(h, (s * 0.56, 1.48, 2.96), (0.34, 0.88, 0.30), m.paint)
        lib.tube(h, (s * 0.56, 1.85, 2.96), (s * 0.56, 2.08, 3.04), 0.085, m.steel, seg=12)
        lib.box(h, (s * 0.92, 1.89, 1.82), (0.76, 0.03, 1.32), m.black)
        tl.headlight(h, m, (s * 1.44, 1.98, -2.42), r=0.09)
        tl.shackle(h, m, (s * 0.95, 0.98, -3.12))
    tl.tow_cable(h, m, (-1.68, 1.91, -1.6), (-1.68, 1.91, 1.6), r=0.025)
    tl.antenna(h, m, (1.58, 1.90, 2.45), 2.0)
    h.finish(30.0, box_uv=0.6)

    # Massive horseshoe-shaped cylindrical Tiger I turret + Rommelkiste rear stowage bin
    t = lib.Part("Turret")
    pts_t = [(math.sin(a) * 1.12, -math.cos(a) * 1.18) for a in [math.pi * (-0.95 + 1.9 * k / 14) for k in range(15)]]
    tl.shell(t, TP, [(0.0, pts_t), (0.90, pts_t)], m.paint)
    lib.box(t, add(TP, (0.0, 0.46, 1.36)), (1.38, 0.56, 0.46), m.paint)  # turret rear bin
    tl.cupola(t, m, TP, (-0.52, 0.90, 0.35), 0.35, 0.24)
    t.finish(30.0, origin=TP, box_uv=0.6)

    hatch = lib.Part("Hatch")
    lib.lathe_y(hatch, [(0, 1.14), (0.28, 1.14), (0.28, 1.19), (0, 1.19)], add(TP, (-0.52, 0, 0.35)), m.paint, seg=18)
    hatch.finish(30.0, origin=add(TP, (-0.52, 1.16, 0.62)), box_uv=0.6)

    # Thick full-width Tiger I armored gun mantlet + 8.8 cm KwK 36 L/56 + huge muzzle brake
    gp = add(TP, (0.0, 0.46, -1.06))
    g = lib.Part("Gun_kwk36")
    lib.box(g, add(gp, (0, 0, -0.10)), (1.58, 0.56, 0.28), m.cast)
    lib.tube(g, add(gp, (0, 0, -0.22)), add(gp, (0, 0, -1.10)), 0.165, m.paint, 0.13, seg=18)
    lib.tube(g, add(gp, (0, 0, -1.10)), add(gp, (0, 0, -3.95)), 0.105, m.paint, 0.084, seg=18, caps=False)
    muzzle_brake(g, m, add(gp, (0, 0, -3.95)), 0.165, 0.42)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.16, "gap": 0.06, "hub": 0.36, "nuts": 12, "dish": 0.04},
            sprocket_kw={"teeth": 20, "holes": 6, "hole_r": 0.16}, idler_kw={"spokes": 6, "open_": True}, horn="centre")


# =========================================================================
# 11. SU-76M SELF-PROPELLED ASSAULT GUN (SU, 1942)
# =========================================================================
def build_su76():
    D = tl.vdef("su76")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=76)
    h = lib.Part("Hull")
    # Sloped front hull + driver bulge + rear open-top casemate superstructure
    lib.prism(h, 0.96, [(0.35, -2.05), (0.82, -2.42), (1.28, -1.72), (1.28, 2.28), (0.72, 2.38), (0.35, 2.08)], m.paint)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.96, 1.24, -1.72), (1.18, 1.24, -1.12), (1.18, 1.24, 2.22), (0.96, 1.24, 2.28),
        (0.68, 1.48, -1.42), (0.68, 1.48, -0.35))], m.paint)
    # Rear open-backed sloped armored fighting compartment (0.05 to 2.22)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (1.16, 1.24, -0.05), (0.94, 2.02, 0.32), (0.88, 2.02, 0.38), (1.10, 1.24, 0.02))], m.paint)
    for s in (-1, 1):
        lib.hull(h, [(s * x, y, z) for z in (0.12, 2.18) for x, y in (
            (1.18, 1.24), (1.02, 2.02), (0.96, 2.02), (1.12, 1.24))], m.paint)
        tl.fender(h, m, s, 0.96, 1.36, 0.94, -2.25, 2.28, front=0.35, rear=0.25)
        tl.headlight(h, m, (s * 0.95, 1.28, -2.08), r=0.08)
    tl.visor(h, m, (0.0, 1.38, -1.68), 0.32, 0.14)
    h.finish(30.0, box_uv=0.6)

    t = lib.Part("Turret")
    lib.box(t, add(TP, (0, 0.14, -0.18)), (0.72, 0.56, 0.05), m.paint, -0.22)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = add(TP, (0.0, 0.14, -0.12))
    g = lib.Part("Gun_zis3_spg")
    lib.box(g, add(gp, (0, 0, 0.30)), (0.24, 0.24, 0.72), m.steel)
    lib.tube(g, add(gp, (0, 0, -0.14)), add(gp, (0, 0, -2.68)), 0.076, m.paint, 0.060, seg=16, caps=False)
    muzzle_brake(g, m, add(gp, (0, 0, -2.68)), 0.105, 0.28)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.09, "gap": 0.06, "hub": 0.34, "dish": 0.1},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.12}, idler_kw={"spokes": 6, "open_": True}, horn="centre")


# =========================================================================
# 12. SU-85 SLOPED CASEMATE TANK DESTROYER (SU, 1943)
# =========================================================================
def build_su85():
    D = tl.vdef("su85")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=85)
    h = lib.Part("Hull")
    # T-34 lower hull + continuous sleek wedge-shaped 50°-sloped SU-85 casemate!
    lib.prism(h, 0.94, [(0.40, -2.46), (0.82, -2.95), (1.02, -2.88), (1.02, 2.75), (0.40, 2.45)], m.paint)
    # Continuous sloped front glacis rising smoothly into the casemate roof + sloped engine deck
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.95, 0.78, -2.96), (1.44, 0.98, -2.62), (1.44, 0.98, 2.78), (0.98, 0.98, 2.86),
        (1.02, 2.15, -1.05), (1.02, 2.15, 0.55), (1.06, 1.52, 0.72), (1.06, 1.52, 2.30))], m.paint)
    # Commander cupola on right roof + external cylindrical Soviet fuel drums on rear flanks
    tl.cupola(h, m, (0, 0, 0), (0.52, 2.15, -0.35), 0.30, 0.20)
    tl.visor(h, m, (-0.52, 1.58, -1.82), 0.38, 0.16)
    for s in (-1, 1):
        lib.lathe(h, [(0, -0.52), (0.18, -0.50), (0.19, 0.0), (0.18, 0.50), (0, 0.52)],
                  (s * 1.40, 1.24, 1.52), m.paint, seg=18)
        tl.headlight(h, m, (-1.18, 1.22, -2.35), r=0.085)
    lib.box(h, (0.0, 1.54, 1.55), (1.35, 0.03, 0.95), m.black)  # rear engine grille
    h.finish(30.0, box_uv=0.6)

    # Rounded cast ball mantlet on right-of-center glacis
    t = lib.Part("Turret")
    lib.hull(t, [(TP[0] + sx * x, TP[1] + sy * y, TP[2] + z) for sx in (-1, 1) for sy in (-1, 1)
                 for x, y, z in ((0.42, 0.32, 0.05), (0.34, 0.26, -0.35), (0.20, 0.18, -0.52))], m.cast)
    t.finish(30.0, origin=TP, box_uv=0.6)

    hatch = lib.Part("Hatch")
    lib.lathe_y(hatch, [(0, 2.35), (0.22, 2.35), (0.22, 2.40), (0, 2.40)], (0.52, 0.0, -0.35), m.paint, seg=18)
    hatch.finish(30.0, origin=(0.52, 2.37, -0.12), box_uv=0.6)

    gp = add(TP, (0.0, 0.04, -0.22))
    g = lib.Part("Gun_d5s")
    lib.tube(g, add(gp, (0, 0, -0.18)), add(gp, (0, 0, -0.95)), 0.135, m.paint, 0.115, seg=16)
    lib.tube(g, add(gp, (0, 0, -0.95)), add(gp, (0, 0, -3.55)), 0.092, m.paint, 0.072, seg=16)
    lib.tube(g, add(gp, (0, 0, -3.55)), add(gp, (0, 0, -3.57)), 0.046, m.black, seg=12)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 5, "tyre_w": 0.12, "gap": 0.06, "hub": 0.32, "dish": 0.14},
            sprocket_kw={"teeth": 0, "rollers": 6, "holes": 0}, idler_kw={"spokes": 0, "rubber": True}, horn="alt")


# =========================================================================
# 13. T-34-85 OBR. 1944 (SU, 1944)
# =========================================================================
def build_t34_85():
    D = tl.vdef("t34_85")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=8544)
    h = lib.Part("Hull")
    # Classic T-34 sloped glacis & sponsons
    lib.prism(h, 0.93, [(0.40, -2.46), (0.78, -2.96), (0.98, -2.86), (0.98, 2.86), (0.40, 2.48)], m.paint)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.95, 0.78, -2.96), (1.44, 0.98, -2.62), (1.06, 1.50, -1.72), (1.06, 1.50, 2.30),
        (1.44, 0.98, 2.86))], m.paint)
    tl.visor(h, m, (-0.42, 1.18, -2.30), 0.42, 0.20)
    tl.ball_mg(h, m, (0.50, 1.14, -2.35), r=0.13, length=0.34)
    for s in (-1, 1):
        lib.lathe(h, [(0, -0.52), (0.18, -0.50), (0.19, 0.0), (0.18, 0.50), (0, 0.52)],
                  (s * 1.40, 1.24, 1.52), m.paint, seg=18)
    tl.headlight(h, m, (-1.18, 1.22, -2.35), r=0.09)
    lib.box(h, (0.0, 1.52, 1.38), (1.36, 0.03, 1.15), m.black)
    tl.antenna(h, m, (1.08, 1.50, -1.15), 1.95)
    h.finish(30.0, box_uv=0.6)

    # Enlarged rounded cast T-34-85 3-man turret + commander cupola + twin roof ventilators
    t = lib.Part("Turret")
    tl.shell(t, TP, [
        (0.0, tl.outline([(0.58, -1.02), (0.94, -0.45), (0.94, 0.48), (0.72, 1.18), (0.36, 1.28)], 0.24, 6)),
        (0.55, tl.outline([(0.52, -0.94), (0.86, -0.40), (0.86, 0.44), (0.64, 1.08), (0.32, 1.18)], 0.22, 6)),
        (0.88, tl.outline([(0.40, -0.78), (0.68, -0.32), (0.68, 0.36), (0.50, 0.92), (0.24, 1.00)], 0.18, 6)),
    ], m.cast)
    tl.cupola(t, m, TP, (-0.36, 0.88, 0.26), 0.32, 0.22)
    for z in (0.68, 0.92):
        lib.tube(t, add(TP, (0.22, 0.88, z)), add(TP, (0.22, 0.96, z)), 0.10, m.cast, seg=12)
    t.finish(30.0, origin=TP, box_uv=0.6)

    hatch = lib.Part("Hatch")
    lib.lathe_y(hatch, [(0, 1.10), (0.25, 1.10), (0.25, 1.15), (0, 1.15)], add(TP, (-0.36, 0, 0.26)), m.cast, seg=18)
    hatch.finish(30.0, origin=add(TP, (-0.36, 1.12, 0.50)), box_uv=0.6)

    gp = add(TP, (0.0, 0.42, -0.96))
    g = lib.Part("Gun_ziss53")
    lib.hull(g, [add(gp, (sx * 0.40, sy * 0.28, z)) for sx in (-1, 1) for sy in (-1, 1) for z in (0.04, -0.28)], m.cast)
    lib.tube(g, add(gp, (0, 0, -0.24)), add(gp, (0, 0, -1.05)), 0.135, m.paint, 0.11, seg=16)
    lib.tube(g, add(gp, (0, 0, -1.05)), add(gp, (0, 0, -3.55)), 0.092, m.paint, 0.072, seg=16)
    lib.tube(g, add(gp, (0, 0, -3.55)), add(gp, (0, 0, -3.57)), 0.046, m.black, seg=12)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 5, "tyre_w": 0.12, "gap": 0.06, "hub": 0.32, "dish": 0.14},
            sprocket_kw={"teeth": 0, "rollers": 6, "holes": 0}, idler_kw={"spokes": 0, "rubber": True}, horn="alt")


# =========================================================================
# 14. IS-2 HEAVY BREAKTHROUGH TANK (SU, 1944)
# =========================================================================
def build_is2():
    D = tl.vdef("is2")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=122)
    h = lib.Part("Hull")
    # Heavy cast IS-2 obr. 1944 stepped/sloped 120mm hull nose + wide fenders + twin rear external fuel drums
    lib.prism(h, 0.96, [(0.46, -2.55), (0.88, -3.28), (1.12, -3.18), (1.12, 3.05), (0.46, 2.75)], m.cast)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.86, 0.88, -3.28), (1.28, 1.08, -2.55), (1.28, 1.08, 2.85), (1.02, 1.68, -1.95),
        (1.06, 1.68, 2.38), (0.98, 1.12, 3.12))], m.cast)
    tl.visor(h, m, (0.0, 1.44, -2.42), 0.36, 0.15)
    for s in (-1, 1):
        tl.fender(h, m, s, 0.96, 1.54, 1.08, -2.85, 2.95, front=0.42, rear=0.30)
        # Signature pair of heavy external fuel drums on each rear flank
        for z in (1.15, 2.18):
            lib.lathe(h, [(0, -0.44), (0.19, -0.42), (0.20, 0.0), (0.19, 0.42), (0, 0.44)],
                      (s * 1.42, 1.32, z), m.paint, seg=18)
        tl.headlight(h, m, (-1.18, 1.32, -2.52), r=0.09)
    lib.box(h, (0.0, 1.70, 1.52), (1.38, 0.03, 1.38), m.black)
    tl.tow_cable(h, m, (-1.38, 1.32, -1.8), (-1.38, 1.32, 0.6), r=0.026)
    h.finish(30.0, box_uv=0.6)

    # Thick rounded cast IS-2 turret + commander cupola + heavy rear bustle
    t = lib.Part("Turret")
    tl.shell(t, TP, [
        (0.0, tl.outline([(0.64, -1.12), (1.02, -0.48), (0.96, 0.65), (0.68, 1.28), (0.36, 1.38)], 0.26, 6)),
        (0.58, tl.outline([(0.56, -1.00), (0.90, -0.42), (0.86, 0.56), (0.60, 1.15), (0.32, 1.25)], 0.24, 6)),
        (0.92, tl.outline([(0.44, -0.82), (0.72, -0.32), (0.68, 0.44), (0.48, 0.98), (0.24, 1.06)], 0.20, 6)),
    ], m.cast)
    tl.cupola(t, m, TP, (-0.42, 0.92, 0.32), 0.33, 0.24)
    lib.tube(t, add(TP, (0.0, 0.46, 1.32)), add(TP, (0.0, 0.46, 1.68)), 0.025, m.steel, seg=8)  # rear turret DT MG!
    t.finish(30.0, origin=TP, box_uv=0.6)

    hatch = lib.Part("Hatch")
    lib.lathe_y(hatch, [(0, 1.16), (0.26, 1.16), (0.26, 1.21), (0, 1.21)], add(TP, (-0.42, 0, 0.32)), m.cast, seg=18)
    hatch.finish(30.0, origin=add(TP, (-0.42, 1.18, 0.56)), box_uv=0.6)

    # Massive 122 mm D-25T cannon + unmistakable heavy double-baffle Soviet muzzle brake
    gp = add(TP, (0.0, 0.46, -1.08))
    g = lib.Part("Gun_d25t")
    lib.hull(g, [add(gp, (sx * 0.46, sy * 0.34, z)) for sx in (-1, 1) for sy in (-1, 1) for z in (0.06, -0.34)], m.cast)
    lib.tube(g, add(gp, (0, 0, -0.28)), add(gp, (0, 0, -1.25)), 0.185, m.paint, 0.145, seg=18)
    lib.tube(g, add(gp, (0, 0, -1.25)), add(gp, (0, 0, -4.45)), 0.122, m.paint, 0.098, seg=18, caps=False)
    muzzle_brake(g, m, add(gp, (0, 0, -4.45)), 0.185, 0.48)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.14, "gap": 0.06, "hub": 0.34, "dish": 0.12},
            sprocket_kw={"teeth": 14, "holes": 6, "hole_r": 0.15}, idler_kw={"spokes": 6, "open_": True}, horn="centre")


# =========================================================================
# DARK WWII CHIAROSCURO 2D PORTRAIT RENDERER (CYCLES OPTIX GPU)
# =========================================================================
def render_portrait(vid, side, stem_path):
    """Renders a dramatic dark WWII chiaroscuro 512x512 portrait directly from the finished
    vehicle + Cycles-baked _col/_nrm/_orm.webp maps, matching our unit card art direction."""
    os.makedirs(OUT_PORT, exist_ok=True)
    out_jpg = os.path.join(OUT_PORT, "%s_%s.jpg" % (side, vid))
    # Assemble full textured vehicle with running gear placed for portrait showcase
    D = tl.vdef(vid)
    G = D["gear"]
    # Load baked PBR textures onto the "Tank" material
    tank_mat = bpy.data.materials.get("Tank")
    if tank_mat is None:
        return
    tank_mat.use_nodes = True
    nt = tank_mat.node_tree
    nt.nodes.clear()
    out_n = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])

    col_p = stem_path + "_col.webp"
    nrm_p = stem_path + "_nrm.webp"
    orm_p = stem_path + "_orm.webp"
    if os.path.exists(col_p):
        tc = nt.nodes.new("ShaderNodeTexImage")
        tc.image = bpy.data.images.load(col_p, check_existing=True)
        # Boost slight contrast/warmth for dramatic portrait punch
        nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
    if os.path.exists(orm_p):
        to = nt.nodes.new("ShaderNodeTexImage")
        to.image = bpy.data.images.load(orm_p, check_existing=True)
        to.image.colorspace_settings.name = "Non-Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(to.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    if os.path.exists(nrm_p):
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = bpy.data.images.load(nrm_p, check_existing=True)
        tn.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])

    # Place wheel/sprocket/idler/frontwheel instances around the hull for the portrait render
    tx = float(G["track_x"])
    wy = float(G["wheel_y"])
    w_src = bpy.data.objects.get("Wheel")
    fw_src = bpy.data.objects.get("FrontWheel")
    sp_src = bpy.data.objects.get("Sprocket")
    id_src = bpy.data.objects.get("Idler")
    for name in ("LinkA", "LinkB", "Roller"):
        o = bpy.data.objects.get(name)
        if o:
            o.hide_render = True
    copies = []

    def place_copy(src, loc, mirror=False):
        if src is None:
            return
        c = src.copy()
        c.data = src.data
        c.location = lib.P(*loc)
        if mirror:
            c.rotation_euler = (0.0, 0.0, math.pi)
        bpy.context.collection.objects.link(c)
        copies.append(c)

    wzs = G["wheels_z"]
    wheeled = bool(G.get("wheeled", False))
    for s in (-1, 1):
        for i, z in enumerate(wzs):
            src = fw_src if (wheeled and i == 0 and fw_src is not None) else w_src
            place_copy(src, (s * tx, wy, float(z)), mirror=(s < 0))
        if not wheeled:
            if sp_src and "sprocket" in G:
                place_copy(sp_src, (s * tx, G["sprocket"][1], G["sprocket"][0]), mirror=(s < 0))
            if id_src and "idler" in G:
                place_copy(id_src, (s * tx, G["idler"][1], G["idler"][0]), mirror=(s < 0))
            if G.get("halftrack") and fw_src:
                place_copy(fw_src, (s * G["front_x"], G["front_y"], G["front_z"]), mirror=(s < 0))
    for src in (w_src, fw_src, sp_src, id_src):
        if src:
            src.hide_render = True

    # Dark moody ground plane for grounded contact shadows
    bpy.ops.mesh.primitive_plane_add(size=40.0, location=(0, 0, -0.01))
    gplane = bpy.context.active_object
    gm = bpy.data.materials.new("GroundDark")
    gm.use_nodes = True
    gb = gm.node_tree.nodes["Principled BSDF"]
    gb.inputs["Base Color"].default_value = (0.016, 0.018, 0.022, 1.0)
    gb.inputs["Roughness"].default_value = 0.94
    gplane.data.materials.append(gm)

    # Dark chiaroscuro world background (#0B0D11)
    sc = bpy.context.scene
    w = bpy.data.worlds.new("ChiaroscuroWorld")
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.012, 0.015, 0.019, 1.0)
    bg.inputs["Strength"].default_value = 0.85
    sc.world = w

    # Dramatic WWII Chiaroscuro 3-point lighting (warm dramatic key, cool slate rim, subtle back-edge)
    def add_light(name, ltype, loc, rot_target, energy, col, size=2.5):
        ld = bpy.data.lights.new(name, ltype)
        ld.energy = energy
        ld.color = col
        if ltype == "AREA":
            ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = lib.P(*loc)
        direction = Vector(lib.P(*rot_target)) - lo.location
        lo.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        bpy.context.collection.objects.link(lo)

    L = float(D["length"])
    W = float(D["width"])
    H = float(D["hull_height"]) + float(D.get("turret", {}).get("size", [0, 0.5, 0])[1]) * 0.75
    center = (0.0, H * 0.44, -L * 0.08)
    add_light("Key", "AREA", (-5.2, 5.8, -5.0), center, 780.0, (1.0, 0.90, 0.74), size=2.6)
    add_light("Rim", "AREA", (5.5, 4.2, 4.0), center, 340.0, (0.58, 0.70, 0.88), size=3.2)
    add_light("Fill", "AREA", (4.2, 2.2, -5.2), center, 110.0, (0.65, 0.72, 0.80), size=4.0)

    # Tight 3/4 heroic front-angle camera (gun pointing front-left toward viewer with muzzle-brake clearance!)
    cam_d = bpy.data.cameras.new("PortCam")
    cam_d.lens = 54.0
    cam_o = bpy.data.objects.new("PortCam", cam_d)
    dist = max(L, W * 1.5, H * 1.8) * 1.64
    cam_o.location = lib.P(-dist * 0.60, H * 0.68 + dist * 0.16, -dist * 0.78)
    cam_dir = Vector(lib.P(0.0, H * 0.40, -L * 0.16)) - cam_o.location
    cam_o.rotation_euler = cam_dir.to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(cam_o)
    sc.camera = cam_o

    sc.render.engine = "CYCLES"
    sc.cycles.device = "GPU"
    sc.cycles.samples = 32
    sc.cycles.use_denoising = True
    sc.render.resolution_x = 512
    sc.render.resolution_y = 512
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.render.image_settings.file_format = "JPEG"
    sc.render.image_settings.quality = 92
    sc.render.filepath = out_jpg
    bpy.ops.render.render(write_still=True)
    print("[PORTRAIT] Rendered %s" % out_jpg)


VEHICLES = [
    ("opel_blitz", "de", build_opel_blitz),
    ("sdkfz251",   "de", build_sdkfz251),
    ("sdkfz222",   "de", build_sdkfz222),
    ("stug3",      "de", build_stug3),
    ("marder2",    "de", build_marder2),
    ("pz4_h",      "de", build_pz4_h),
    ("panther",    "de", build_panther),
    ("tiger1",     "de", build_tiger1),
    ("zis5",       "su", build_zis5),
    ("ba10",       "su", build_ba10),
    ("su76",       "su", build_su76),
    ("su85",       "su", build_su85),
    ("t34_85",     "su", build_t34_85),
    ("is2",        "su", build_is2),
]


def main():
    argv = sys.argv
    wanted = argv[argv.index("--") + 1:] if "--" in argv else ["all"]
    if not wanted or wanted == ["all"]:
        targets = VEHICLES
    else:
        targets = [v for v in VEHICLES if v[0] in wanted]

    os.makedirs(OUT_VEH, exist_ok=True)
    for vid, side, fn in targets:
        out_glb = os.path.join(OUT_VEH, vid + ".glb")
        stem = os.path.splitext(out_glb)[0]
        print("================ BUILDING %s (%s) ================" % (vid, side))
        lib.reset()
        fn()
        tank_finish.finish(out_glb, size=1024, seed=float(sum(map(ord, vid)) % 40))
        lib.export(out_glb)
        render_portrait(vid, side, stem)


if __name__ == "__main__":
    main()
