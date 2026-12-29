"""Wave 4 — 11 Soviet Eastern Front vehicles (HQ articulated meshes)."""
import math
import lib
import tank_lib as tl
from wave2_vehicles import tire_wheel, muzzle_brake
from wave4_de import engine_grille

SOVIET_LL = (0.14, 0.18, 0.10)  # Lend-Lease dark olive drab (linear)


def _studebaker_cab_chassis(h, m):
    """Shared Studebaker US6 6x6 chassis, hood, rounded American fenders & steel cab."""
    for s in (-1, 1):
        lib.box(h, (s * 0.44, 0.62, -0.10), (0.11, 0.18, 5.90), m.steel)
    lib.box(h, (0.0, 0.60, -3.12), (2.14, 0.18, 0.16), m.steel)
    # Iconic Studebaker US6 long hood + vertical brush-guard grille bars!
    lib.box(h, (0.0, 1.30, -2.20), (0.98, 0.72, 1.56), m.paint)
    lib.box(h, (0.0, 1.28, -3.00), (0.92, 0.64, 0.06), m.black)
    for k in range(9):
        lib.box(h, (-0.42 + k * 0.105, 1.28, -3.04), (0.024, 0.62, 0.04), m.paint)
    for s in (-1, 1):
        lib.prism(h, 0.28, [(0.64, -2.96), (1.08, -2.56), (1.08, -1.82), (0.68, -1.28), (0.60, -1.28),
                            (0.98, -1.86), (0.98, -2.52), (0.60, -2.86)], m.paint, s * 0.86)
        lib.box(h, (s * 0.90, 0.70, -0.82), (0.36, 0.06, 1.05), m.steel)
        tl.headlight(h, m, (s * 0.78, 1.18, -2.92), r=0.10)
    # Rounded American steel truck cab
    lib.box(h, (0.0, 1.34, -0.84), (1.76, 0.82, 1.18), m.paint)
    lib.box(h, (0.0, 1.94, -0.82), (1.66, 0.48, 1.10), m.paint)
    lib.box(h, (0.0, 1.94, -1.38), (1.46, 0.36, 0.04), m.glass)
    for s in (-1, 1):
        lib.box(h, (s * 0.84, 1.94, -0.82), (0.04, 0.34, 0.66), m.glass)
    lib.box(h, (0.0, 2.20, -0.82), (1.72, 0.08, 1.18), m.paint)


def _m3_front_nose(h, m):
    """Shared American M3A1 armored hood, iconic front ditch-roller bumper, louvred grille & cab."""
    # Iconic front ditch-crossing steel roller drum ahead of bumper!
    lib.tube(h, (-0.86, 0.56, -2.84), (0.86, 0.56, -2.84), 0.16, m.steel, seg=14)
    lib.box(h, (0.0, 0.56, -2.62), (1.92, 0.14, 0.14), m.paint)
    # Armored engine hood + horizontal radiator shutter slats
    lib.box(h, (0.0, 1.18, -1.86), (1.06, 0.68, 1.48), m.paint)
    lib.box(h, (0.0, 1.16, -2.62), (0.94, 0.58, 0.06), m.black)
    for k in range(6):
        lib.box(h, (0.0, 0.94 + k * 0.09, -2.65), (0.92, 0.032, 0.04), m.paint)
    for s in (-1, 1):
        tl.fender(h, m, s, 0.64, 1.02, 0.94, -2.55, -1.45, front=0.32, rear=0.22)
        tl.headlight(h, m, (s * 0.82, 1.08, -2.42), r=0.09)
    # Armored cab windshield plate with dual flip-up visor flaps
    lib.box(h, (0.0, 1.62, -1.04), (1.74, 0.52, 0.06), m.paint, 0.12)
    for s in (-1, 1):
        tl.visor(h, m, (s * 0.44, 1.64, -1.08), 0.52, 0.22)


def _m2hb_50_turret(m, TP):
    """M3A1 skate-rail pedestal + iconic heavy Browning .50 cal M2HB machine gun."""
    t = lib.Part("Turret")
    lib.tube(t, (TP[0], TP[1] - 0.18, TP[2]), (TP[0], TP[1] + 0.14, TP[2]), 0.045, m.steel, seg=10)
    lib.box(t, (TP[0], TP[1] + 0.20, TP[2] - 0.12), (0.48, 0.30, 0.03), m.paint, -0.15)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.22, TP[2] - 0.04)
    g = lib.Part("Gun_m2hb_50")
    # Heavy boxy M2HB receiver + spade grips + side ammo box + thick perforated cooling barrel!
    lib.box(g, (gp[0], gp[1], gp[2] - 0.14), (0.11, 0.14, 0.52), m.steel)
    lib.box(g, (gp[0] - 0.16, gp[1] - 0.04, gp[2] - 0.12), (0.16, 0.18, 0.24), m.paint)
    lib.tube(g, (gp[0], gp[1] + 0.01, gp[2] - 0.40), (gp[0], gp[1] + 0.01, gp[2] - 1.38), 0.036, m.steel, 0.024, seg=12)
    g.finish(30.0, origin=gp, box_uv=0.6)


# =========================================================================
# 12. GAZ-67B SOVIET RECON JEEP (SU)
# =========================================================================
def build_gaz67():
    D = tl.vdef("gaz67")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=501)
    h = lib.Part("Hull")
    # Rugged stubby Soviet jeep tub + flat hood + vertical radiator grille
    lib.box(h, (0.0, 0.50, 0.0), (1.36, 0.24, 2.90), m.paint)
    lib.box(h, (0.0, 0.94, -1.02), (0.86, 0.54, 1.06), m.paint)
    lib.box(h, (0.0, 0.94, -1.56), (0.78, 0.48, 0.05), m.black)
    for k in range(7):
        lib.box(h, (-0.30 + k * 0.10, 0.94, -1.59), (0.022, 0.44, 0.03), m.paint)
    for s in (-1, 1):
        lib.box(h, (s * 0.68, 0.86, 0.42), (0.08, 0.52, 1.88), m.paint)
        tl.fender(h, m, s, 0.58, 0.84, 0.76, -1.56, -0.56, front=0.22, rear=0.16)
        tl.fender(h, m, s, 0.58, 0.84, 0.76, 0.56, 1.54, front=0.16, rear=0.22)
        tl.headlight(h, m, (s * 0.60, 0.92, -1.48), r=0.08)
    lib.box(h, (0.0, 0.86, 1.38), (1.36, 0.52, 0.08), m.paint)
    # Spare wheel on back + upright split windshield + 2 bench seats
    lib.tube(h, (0.0, 0.92, 1.42), (0.0, 0.92, 1.58), 0.34, m.rubber, 0.34, seg=20)
    lib.box(h, (0.0, 1.36, -0.48), (1.28, 0.48, 0.05), m.paint, 0.08)
    lib.box(h, (0.0, 1.36, -0.50), (1.16, 0.36, 0.04), m.glass, 0.08)
    lib.box(h, (0.0, 0.76, 0.02), (1.18, 0.12, 0.44), m.strap)
    lib.box(h, (0.0, 0.78, 0.82), (1.18, 0.12, 0.44), m.strap)
    lib.box(h, (0.0, 0.46, -1.64), (1.52, 0.12, 0.10), m.steel)
    h.finish(30.0, box_uv=0.6)

    # Pedestal DP-28 pan-mag LMG behind front seats
    t = lib.Part("Turret")
    lib.tube(t, (TP[0], TP[1] - 0.32, TP[2]), (TP[0], TP[1] + 0.16, TP[2]), 0.036, m.steel, seg=10)
    t.finish(30.0, origin=TP, box_uv=0.6)
    gp = (TP[0], TP[1] + 0.18, TP[2] - 0.05)
    g = lib.Part("Gun_dp28_mount")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.10), (0.08, 0.09, 0.42), m.steel)
    lib.lathe_y(g, [(0.0, -0.025), (0.14, -0.025), (0.14, 0.025), (0.0, 0.025)], (gp[0], gp[1] + 0.07, gp[2] - 0.10), m.paint, seg=18)  # DP-28 pan mag!
    lib.tube(g, (gp[0], gp[1], gp[2] - 0.30), (gp[0], gp[1], gp[2] - 0.94), 0.024, m.steel, 0.018, seg=10)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.18, hub_r=0.15, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.18, hub_r=0.15, name="Wheel", dual=False)


# =========================================================================
# 13. BA-64B LIGHT ARMORED CAR (SU)
# =========================================================================
def build_ba64():
    D = tl.vdef("ba64")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=64)
    h = lib.Part("Hull")
    # Iconic sharp diamond-faceted Soviet BA-64B hull (looks like a miniature sloped wedge!)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.42, 0.56, -1.78), (0.40, 0.92, -1.72), (0.78, 0.96, -0.78), (0.78, 0.96, 1.05),
        (0.56, 0.92, 1.76), (0.48, 0.58, 1.68), (0.56, 1.48, -0.35), (0.56, 1.48, 0.98),
        (0.46, 1.18, 1.68))], m.paint)
    for s in (-1, 1):
        tl.fender(h, m, s, 0.58, 0.88, 0.82, -1.55, -0.62, front=0.22, rear=0.18)
        tl.fender(h, m, s, 0.58, 0.88, 0.82, 0.58, 1.52, front=0.18, rear=0.22)
    tl.headlight(h, m, (-0.54, 1.02, -1.48), r=0.085)
    tl.visor(h, m, (0.0, 1.24, -0.62), 0.34, 0.12)
    tl.antenna(h, m, (0.52, 1.48, 0.85), 1.65)
    h.finish(30.0, box_uv=0.6)

    # Open-top hexagonal sloped BA-64 turret + DT-29 MG
    t = lib.Part("Turret")
    lib.hull(t, [(TP[0] + s * x, TP[1] + y, TP[2] + z) for s in (-1, 1) for x, y, z in (
        (0.32, 0.0, -0.44), (0.42, 0.0, 0.12), (0.34, 0.0, 0.48),
        (0.24, 0.46, -0.36), (0.32, 0.46, 0.10), (0.26, 0.46, 0.40))], m.paint)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.28, TP[2] - 0.38)
    g = lib.Part("Gun_dt29_turret")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.06), (0.18, 0.16, 0.20), m.paint)
    lib.tube(g, (gp[0], gp[1], gp[2] - 0.14), (gp[0], gp[1], gp[2] - 0.84), 0.028, m.steel, 0.020, seg=10)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.20, hub_r=0.16, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.20, hub_r=0.16, name="Wheel", dual=False)


# =========================================================================
# 14. M3A1 SCOUT CAR (LEND-LEASE SU)
# =========================================================================
def build_m3_scout():
    D = tl.vdef("m3_scout")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(SOVIET_LL, seed=503)
    h = lib.Part("Hull")
    _m3_front_nose(h, m)
    # Open-top boxy armored body + perimeter MG skate rail + troop benches
    lib.box(h, (0.0, 0.82, 0.72), (1.76, 0.28, 3.55), m.paint)
    for s in (-1, 1):
        lib.box(h, (s * 0.86, 1.24, 0.72), (0.08, 0.78, 3.52), m.paint)
        lib.box(h, (s * 0.64, 1.04, 1.05), (0.34, 0.08, 2.55), m.wood)
        tl.fender(h, m, s, 0.64, 1.02, 0.94, 1.02, 2.22, front=0.24, rear=0.28)
        # Perimeter skate rail tube along top inside edge!
        lib.tube(h, (s * 0.78, 1.62, -0.82), (s * 0.78, 1.62, 2.38), 0.025, m.steel, seg=8)
    lib.box(h, (0.0, 1.24, 2.48), (1.76, 0.78, 0.08), m.paint)
    tl.antenna(h, m, (-0.84, 1.62, 2.25), 1.85)
    h.finish(30.0, box_uv=0.6)

    _m2hb_50_turret(m, TP)

    tire_wheel(m, G["wheel_r"], 0.24, hub_r=0.19, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.24, hub_r=0.19, name="Wheel", dual=False)


# =========================================================================
# 15. M3A1 HALFTRACK (LEND-LEASE SU)
# =========================================================================
def build_m3_halftrack():
    D = tl.vdef("m3_halftrack")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(SOVIET_LL, seed=504)
    h = lib.Part("Hull")
    _m3_front_nose(h, m)
    # Longer armored open-top troop compartment + side mine racks + rear door + M49 pulpit ring!
    lib.box(h, (0.0, 0.84, 0.88), (1.78, 0.28, 3.88), m.paint)
    for s in (-1, 1):
        lib.box(h, (s * 0.88, 1.26, 0.88), (0.08, 0.82, 3.86), m.paint)
        lib.box(h, (s * 0.64, 1.06, 1.15), (0.34, 0.08, 2.85), m.wood)
        # Side track mudguards & external luggage rack
        lib.box(h, (s * 0.94, 0.92, 1.12), (0.28, 0.05, 2.68), m.paint)
        lib.box(h, (s * 0.94, 1.28, 1.12), (0.14, 0.34, 1.85), m.paint)
    lib.box(h, (0.0, 1.26, 2.82), (1.78, 0.82, 0.08), m.paint)
    # M49 circular pulpit ring mount above co-driver seat
    lib.lathe_y(h, [(0.34, 0.0), (0.42, 0.0), (0.42, 0.24), (0.34, 0.24)], (TP[0], 1.66, TP[2]), m.paint, seg=20)
    tl.antenna(h, m, (-0.86, 1.68, 2.55), 1.95)
    h.finish(30.0, box_uv=0.6)

    _m2hb_50_turret(m, TP)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.07, "gap": 0.04, "hub": 0.24, "dish": 0.08},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.11}, idler_kw={"spokes": 6, "open_": True}, horn="centre")
    tire_wheel(m, G["front_r"], 0.24, name="FrontWheel", dual=False)


# =========================================================================
# 16. STUDEBAKER US6 6x6 HEAVY SUPPLY & TROOP TRUCK (SU)
# =========================================================================
def build_studebaker():
    D = tl.vdef("studebaker")
    G = D["gear"]
    m = tl.Mats(SOVIET_LL, seed=505)
    h = lib.Part("Hull")
    _studebaker_cab_chassis(h, m)
    # Long 6x6 heavy wooden cargo bed + high arched Lend-Lease canvas canopy + supply crates inside
    lib.box(h, (0.0, 1.04, 1.44), (2.22, 0.16, 3.35), m.wood)
    for s in (-1, 1):
        lib.box(h, (s * 1.08, 1.42, 1.44), (0.08, 0.64, 3.32), m.wood)
        for z in (-0.05, 0.85, 1.75, 2.65):
            lib.box(h, (s * 1.12, 1.42, z), (0.04, 0.66, 0.06), m.steel)
    lib.box(h, (0.0, 1.42, 3.10), (2.18, 0.64, 0.08), m.wood)
    pts_c = []
    for z in (-0.18, 3.06):
        for s in (-1, 1):
            pts_c += [(s * 1.08, 1.70, z), (s * 1.04, 2.34, z), (s * 0.68, 2.64, z), (0.0, 2.74, z)]
    lib.hull(h, pts_c, m.canvas)
    tl.crate(h, m, (-0.44, 1.32, 2.76), (0.72, 0.42, 0.56))
    tl.crate(h, m, (0.42, 1.32, 2.76), (0.68, 0.40, 0.54))
    h.finish(30.0, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.25, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.22, name="Wheel", dual=True)


# =========================================================================
# 17. GAZ-AAA 4M QUAD-MAXIM AA TRUCK (SU)
# =========================================================================
def build_gaz_aaa_4m():
    D = tl.vdef("gaz_aaa_4m")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=506)
    h = lib.Part("Hull")
    # Compact 6x4 GAZ-AAA chassis + classic Ford-AA/GAZ boxy cab + open AA cargo bed with folded sideboards!
    for s in (-1, 1):
        lib.box(h, (s * 0.40, 0.56, 0.0), (0.09, 0.16, 4.95), m.steel)
    lib.box(h, (0.0, 0.54, -2.56), (1.88, 0.14, 0.12), m.steel)
    lib.box(h, (0.0, 1.14, -1.86), (0.82, 0.62, 1.24), m.paint)
    lib.box(h, (0.0, 1.14, -2.49), (0.74, 0.56, 0.05), m.black)
    for s in (-1, 1):
        lib.prism(h, 0.24, [(0.56, -2.46), (0.96, -2.10), (0.96, -1.56), (0.60, -1.06), (0.54, -1.06),
                            (0.88, -1.60), (0.88, -2.06), (0.52, -2.38)], m.paint, s * 0.76)
        tl.headlight(h, m, (s * 0.60, 1.02, -2.38), r=0.09)
    # Boxy GAZ-AA cab
    lib.box(h, (0.0, 1.22, -0.78), (1.56, 0.76, 1.04), m.paint)
    lib.box(h, (0.0, 1.78, -0.78), (1.48, 0.44, 0.98), m.paint)
    lib.box(h, (0.0, 1.78, -1.28), (1.30, 0.32, 0.04), m.glass)
    lib.box(h, (0.0, 2.02, -0.78), (1.56, 0.06, 1.08), m.paint)
    # Open rear flatbed + low wooden rails + ammo crates for quad Maxim!
    lib.box(h, (0.0, 0.98, 1.16), (2.02, 0.14, 2.74), m.wood)
    for s in (-1, 1):
        lib.box(h, (s * 0.98, 1.22, 1.16), (0.07, 0.38, 2.72), m.paint)
    lib.box(h, (0.0, 1.22, 2.52), (1.98, 0.38, 0.07), m.paint)
    tl.crate(h, m, (-0.58, 1.18, 0.25), (0.48, 0.28, 0.42))
    tl.crate(h, m, (0.58, 1.18, 0.25), (0.48, 0.28, 0.42))
    h.finish(30.0, box_uv=0.6)

    # Rotating Soviet M4 pedestal + 4 water-cooled Maxim M1910 barrels side-by-side + giant cooling condenser!
    t = lib.Part("Turret")
    lib.lathe_y(t, [(0.0, -0.38), (0.42, -0.38), (0.18, 0.02), (0.22, 0.24), (0.0, 0.24)], TP, m.steel, seg=16)
    lib.box(t, (TP[0], TP[1] + 0.14, TP[2] + 0.18), (0.86, 0.28, 0.28), m.paint)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.36, TP[2] - 0.05)
    g = lib.Part("Gun_maxim_quad")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.06), (0.92, 0.22, 0.42), m.steel)
    for col in (-0.33, -0.11, 0.11, 0.33):
        # Iconic thick water-cooling jacket on each Maxim barrel!
        lib.tube(g, (gp[0] + col, gp[1] + 0.02, gp[2] - 0.22), (gp[0] + col, gp[1] + 0.02, gp[2] - 1.02), 0.054, m.paint, 0.052, seg=12)
        lib.tube(g, (gp[0] + col, gp[1] + 0.02, gp[2] - 1.02), (gp[0] + col, gp[1] + 0.02, gp[2] - 1.18), 0.018, m.steel, seg=8)
    # Iconic large ring AA sight above the quad Maxim!
    lib.tube(g, (gp[0], gp[1] + 0.32, gp[2] - 0.36), (gp[0], gp[1] + 0.32, gp[2] - 0.40), 0.13, m.steel, 0.13, seg=16)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.22, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.20, name="Wheel", dual=True)


# =========================================================================
# 18. ZSU-37 ARMORED SPAA ON SU-76M HULL (SU)
# =========================================================================
def build_zsu37():
    D = tl.vdef("zsu37")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=37)
    h = lib.Part("Hull")
    # Sloped SU-76M light tank lower & upper hull (front engine + driver hood, rear fighting platform)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.92, 0.40, -2.35), (0.94, 0.92, -2.52), (1.02, 1.34, -1.72), (1.02, 1.34, 2.38),
        (0.94, 0.42, 2.35), (0.96, 1.02, 2.52))], m.paint)
    for s in (-1, 1):
        tl.fender(h, m, s, 0.96, 1.36, 0.92, -2.48, 2.48, front=0.28, rear=0.24)
    tl.headlight(h, m, (-0.82, 1.24, -2.18), r=0.09)
    tl.visor(h, m, (0.0, 1.22, -2.02), 0.34, 0.14)
    engine_grille(h, m, (0.42, 1.35, -0.78), 0.85, 1.02, 10)
    tl.antenna(h, m, (-0.98, 1.34, 1.85), 1.95)
    h.finish(30.0, box_uv=0.6)

    # Tall open-top sloped rectangular ZSU-37 turret sitting at rear!
    t = lib.Part("Turret")
    for s in (-1, 1):
        # Left & right open-top sloped turret walls
        lib.hull(t, [(TP[0] + s * x, TP[1] + y, TP[2] + z) for z in (-0.82, 0.86) for x, y in (
            (0.78, 0.02), (0.64, 0.88), (0.58, 0.88), (0.72, 0.02))], m.paint)
    # Rear wall & front split shield
    lib.hull(t, [(TP[0] + s * x, TP[1] + y, TP[2] + z) for s in (-1, 1) for x, y, z in (
        (0.78, 0.02, 0.86), (0.64, 0.88, 0.72), (0.64, 0.88, 0.66), (0.78, 0.02, 0.80))], m.paint)
    lib.box(t, (TP[0], TP[1] + 0.32, TP[2] - 0.78), (1.34, 0.56, 0.06), m.paint, -0.22)
    t.finish(30.0, origin=TP, box_uv=0.6)

    # Long slender 37mm 61-K autocannon barrel with conical flash hider!
    gp = (TP[0], TP[1] + 0.52, TP[2] - 0.32)
    g = lib.Part("Gun_aa37_61k")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.14), (0.34, 0.30, 0.62), m.steel)
    lib.tube(g, (gp[0], gp[1] + 0.04, gp[2] - 0.42), (gp[0], gp[1] + 0.04, gp[2] - 2.68), 0.054, m.paint, 0.036, seg=14)
    lib.tube(g, (gp[0], gp[1] + 0.04, gp[2] - 2.68), (gp[0], gp[1] + 0.04, gp[2] - 2.86), 0.036, m.black, 0.068, seg=12)
    lib.box(g, (gp[0], gp[1] + 0.30, gp[2] - 0.18), (0.14, 0.28, 0.24), m.paint)  # top 5-rd clip hopper
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.07, "gap": 0.04, "hub": 0.26, "dish": 0.08},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.11}, idler_kw={"spokes": 6, "open_": True}, horn="centre")


# =========================================================================
# 19. KV-2 M1940 DREADNOUGHT 152mm HEAVY TANK (SU)
# =========================================================================
def build_kv2():
    D = tl.vdef("kv2")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=152)
    h = lib.Part("Hull")
    # Heavy boxy KV hull (wide tracks, bold sloped glacis, long rear engine deck with external stowage boxes)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.95, 0.48, -2.98), (0.95, 1.08, -3.22), (1.02, 1.62, -2.28), (1.02, 1.62, 2.75),
        (0.95, 0.50, 2.95), (0.96, 1.24, 3.18))], m.paint)
    for s in (-1, 1):
        tl.fender(h, m, s, 0.96, 1.64, 1.12, -3.22, 3.12, front=0.36, rear=0.32)
        lib.box(h, (s * 1.32, 1.32, 0.85), (0.36, 0.34, 1.65), m.paint)  # iconic KV fender stowage boxes
    tl.headlight(h, m, (-0.75, 1.48, -2.62), r=0.11)
    tl.visor(h, m, (0.0, 1.52, -2.35), 0.38, 0.16)
    tl.ball_mg(h, m, (-0.62, 1.48, -2.32))
    engine_grille(h, m, (0.0, 1.64, 1.88), 1.55, 1.35, 16)
    h.finish(30.0, box_uv=0.6)

    # THE MOST ICONIC SILHOUETTE OF BARBAROSSA: Giant towering boxy KV-2 slab-sided turret!!
    t = lib.Part("Turret")
    lib.hull(t, [(TP[0] + s * x, TP[1] + y, TP[2] + z) for s in (-1, 1) for x, y, z in (
        (0.76, 0.0, -1.35), (0.94, 0.0, -0.45), (0.94, 0.0, 1.48),
        (0.70, 1.58, -1.28), (0.86, 1.58, -0.40), (0.86, 1.58, 1.42))], m.paint)
    # Rear turret pistol port & hatch + twin periscope hoods on roof
    lib.box(t, (TP[0], TP[1] + 0.72, TP[2] + 1.48), (0.64, 0.86, 0.06), m.steel)
    for s in (-0.36, 0.36):
        lib.box(t, (TP[0] + s, TP[1] + 1.65, TP[2] - 0.55), (0.20, 0.14, 0.24), m.paint)
    t.finish(30.0, origin=TP, box_uv=0.6)

    ht = lib.Part("Hatch")
    lib.lathe_y(ht, [(0.0, 0.0), (0.32, 0.0), (0.30, 0.09), (0.0, 0.09)], (TP[0] - 0.38, TP[1] + 1.58, TP[2] + 0.32), m.paint, seg=18)
    ht.finish(30.0, origin=(TP[0] - 0.38, TP[1] + 1.58, TP[2] + 0.32), box_uv=0.6)

    # Massive boxy armored mantlet + fat 152mm M-10T howitzer barrel!
    gp = (TP[0], TP[1] + 0.82, TP[2] - 1.32)
    g = lib.Part("Gun_m10t_152")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.12), (0.78, 0.68, 0.42), m.paint)
    lib.tube(g, (gp[0], gp[1] + 0.04, gp[2] - 0.30), (gp[0], gp[1] + 0.04, gp[2] - 1.25), 0.24, m.paint, 0.22, seg=18)
    lib.tube(g, (gp[0], gp[1] + 0.04, gp[2] - 1.25), (gp[0], gp[1] + 0.04, gp[2] - 2.62), 0.165, m.paint, 0.155, seg=18)
    lib.tube(g, (gp[0], gp[1] + 0.04, gp[2] - 2.62), (gp[0], gp[1] + 0.04, gp[2] - 2.65), 0.11, m.black, seg=14)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.07, "gap": 0.05, "hub": 0.30, "dish": 0.10},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.13}, idler_kw={"spokes": 6, "open_": True}, horn="centre")


# =========================================================================
# 20. ISU-152 "ZVEROBOY" HEAVY ASSAULT GUN (SU)
# =========================================================================
def build_isu152():
    D = tl.vdef("isu152")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=1522)
    h = lib.Part("Hull")
    # IS-2 heavy lower hull + massive high-shouldered ISU-152 sloped fighting casemate!
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.96, 0.48, -2.88), (0.96, 1.12, -3.12), (1.05, 1.48, -2.28), (1.05, 1.48, 2.75),
        (0.96, 0.50, 2.88), (0.96, 1.24, 3.08))], m.paint)
    # Giant ISU casemate superstructure extending over the tracks
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (1.42, 1.18, -2.02), (1.42, 1.18, 0.92),
        (1.22, 2.48, -1.22), (1.22, 2.48, 0.86))], m.paint)
    for s in (-1, 1):
        tl.fender(h, m, s, 0.96, 1.52, 1.08, -3.05, 2.98, front=0.35, rear=0.30)
        # Iconic Soviet cylindrical external diesel fuel drums on rear fenders!
        lib.tube(h, (s * 1.32, 1.38, 1.25), (s * 1.32, 1.38, 2.58), 0.24, m.paint, seg=14)
    tl.headlight(h, m, (-0.88, 1.66, -1.84), r=0.10)
    tl.visor(h, m, (-0.64, 1.88, -1.62), 0.36, 0.16)
    engine_grille(h, m, (0.0, 1.50, 1.92), 1.62, 1.35, 16)
    tl.antenna(h, m, (1.12, 2.48, 0.65), 2.15)
    h.finish(30.0, box_uv=0.6)

    # Rounded cast armored gun mantlet (offset slightly right) + huge 152mm ML-20S barrel & slotted muzzle brake!
    t = lib.Part("Turret")
    lib.tube(t, (TP[0], TP[1], TP[2] + 0.26), (TP[0], TP[1], TP[2] - 0.26), 0.50, m.paint, 0.45, seg=20)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1], TP[2] - 0.22)
    g = lib.Part("Gun_ml20s_152")
    lib.tube(g, (gp[0], gp[1], gp[2] + 0.05), (gp[0], gp[1], gp[2] - 0.92), 0.22, m.paint, 0.19, seg=18)
    lib.tube(g, (gp[0], gp[1], gp[2] - 0.92), (gp[0], gp[1], gp[2] - 3.35), 0.145, m.paint, 0.125, seg=18)
    muzzle_brake(g, m, (gp[0], gp[1], gp[2] - 3.35), 0.22, 0.42)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.07, "gap": 0.05, "hub": 0.28, "dish": 0.10},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.13}, idler_kw={"spokes": 6, "open_": True}, horn="centre")


# =========================================================================
# 21. BM-13N KATYUSHA 6x6 ROCKET LAUNCHER (SU)
# =========================================================================
def build_bm13_katyusha():
    D = tl.vdef("bm13_katyusha")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=13)
    h = lib.Part("Hull")
    _studebaker_cab_chassis(h, m)
    # Armored flip-down blast shutters over the windshield (classic Katyusha firing prep!)
    lib.box(h, (0.0, 1.94, -1.40), (1.50, 0.34, 0.04), m.steel)
    # Rear steel stabilizer frame, spare tire rack behind cab & elevating jack base
    lib.box(h, (0.0, 1.06, 1.38), (1.96, 0.18, 3.25), m.steel)
    lib.tube(h, (-0.72, 1.46, -0.08), (-0.72, 1.46, 0.12), 0.42, m.rubber, 0.42, seg=20)
    for s in (-1, 1):
        lib.box(h, (s * 0.88, 0.72, 2.92), (0.14, 0.56, 0.14), m.steel)  # rear stabilizer jacks
    h.finish(30.0, box_uv=0.6)

    # Elevating pivot frame + 8 Iconic Steel I-Beam Launch Rails loaded with 16 M-13 Rockets!!
    t = lib.Part("Turret")
    lib.box(t, (TP[0], TP[1] - 0.12, TP[2]), (1.42, 0.24, 0.92), m.steel)
    for s in (-0.64, 0.64):
        lib.box(t, (TP[0] + s, TP[1] + 0.16, TP[2] - 0.08), (0.10, 0.52, 0.44), m.steel)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.44, TP[2])
    g = lib.Part("Gun_m13_rails")
    # Default elevated silhouette (~22° upward launch angle!) + crossbeams + 8 rails + 16 visible rockets!
    pitch = 0.36  # angled skyward at rest so it reads instantly as a Katyusha!
    cp, sp = math.cos(pitch), math.sin(pitch)
    def rpt(x, y_local, z_local):
        return (gp[0] + x, gp[1] + y_local * cp - z_local * sp, gp[2] + y_local * sp + z_local * cp)
    # 3 transverse structural cross-beams
    for zl in (-1.65, 0.0, 1.65):
        p0 = rpt(-0.88, 0.0, zl)
        p1 = rpt(0.88, 0.0, zl)
        lib.tube(g, p0, p1, 0.055, m.steel, seg=8)
    # 8 long parallel I-beam launch rails + 16 M-13 rockets (8 top + 8 bottom!)
    for idx in range(8):
        rx = -0.77 + idx * 0.22
        lib.tube(g, rpt(rx, 0.0, 2.05), rpt(rx, 0.0, -2.15), 0.036, m.steel, seg=8)
        for row_y in (-0.095, 0.095):
            # M-13 132mm rocket body + pointed nosecone + tail fins!
            lib.tube(g, rpt(rx, row_y, 1.35), rpt(rx, row_y, -1.15), 0.062, m.paint, 0.062, seg=10)
            lib.tube(g, rpt(rx, row_y, -1.15), rpt(rx, row_y, -1.52), 0.062, m.steel, 0.008, seg=10)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.25, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.22, name="Wheel", dual=True)


# =========================================================================
# 22. OT-34 FLAMETHROWER MEDIUM TANK (SU)
# =========================================================================
def build_ot34():
    D = tl.vdef("ot34")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.SOVIET_4BO, seed=341)
    h = lib.Part("Hull")
    # Classic steeply sloped T-34/76 chassis with external cylindrical flame-oil & fuel drums + ATO-41 armored flamethrower nozzle on right glacis!
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.95, 0.44, -2.55), (0.95, 0.94, -2.92), (1.02, 1.54, -1.85), (1.02, 1.54, 2.52),
        (0.95, 0.46, 2.68), (0.95, 1.18, 2.94))], m.paint)
    for s in (-1, 1):
        tl.fender(h, m, s, 0.96, 1.48, 1.04, -2.85, 2.86, front=0.32, rear=0.28)
        # Dual cylindrical flame-oil / diesel external tanks along both flanks (distinct OT-34 visual cue!)
        lib.tube(h, (s * 1.24, 1.34, 0.25), (s * 1.24, 1.34, 1.22), 0.22, m.paint, seg=14)
        lib.tube(h, (s * 1.24, 1.34, 1.48), (s * 1.24, 1.34, 2.45), 0.22, m.paint, seg=14)
    # Armored ATO-41 flamethrower projector housing protruding prominently from right front glacis!
    lib.tube(h, (0.52, 1.26, -2.18), (0.52, 1.26, -2.86), 0.082, m.steel, 0.068, seg=12)
    lib.tube(h, (0.52, 1.26, -2.86), (0.52, 1.26, -2.98), 0.095, m.black, 0.075, seg=12)
    tl.headlight(h, m, (-0.76, 1.36, -2.28), r=0.10)
    tl.visor(h, m, (-0.48, 1.38, -2.22), 0.38, 0.18)
    engine_grille(h, m, (0.0, 1.56, 1.58), 1.45, 1.25, 14)
    h.finish(30.0, box_uv=0.6)

    # Classic T-34/76 Mod. 1942 hexagonal cast "Nut" turret (distinct from T-34-85!)
    t = lib.Part("Turret")
    lib.hull(t, [(TP[0] + s * x, TP[1] + y, TP[2] + z) for s in (-1, 1) for x, y, z in (
        (0.46, 0.0, -0.92), (0.82, 0.0, -0.18), (0.72, 0.0, 0.94),
        (0.38, 0.78, -0.76), (0.64, 0.80, -0.12), (0.58, 0.76, 0.84))], m.paint)
    for s in (-0.30, 0.30):
        lib.lathe_y(t, [(0.0, 0.0), (0.26, 0.0), (0.24, 0.07), (0.0, 0.07)], (TP[0] + s, TP[1] + 0.80, TP[2] + 0.12), m.paint, seg=16)
    t.finish(30.0, origin=TP, box_uv=0.6)

    ht = lib.Part("Hatch")
    lib.lathe_y(ht, [(0.0, 0.0), (0.26, 0.0), (0.24, 0.08), (0.0, 0.08)], (TP[0] - 0.30, TP[1] + 0.82, TP[2] + 0.12), m.paint, seg=16)
    ht.finish(30.0, origin=(TP[0] - 0.30, TP[1] + 0.82, TP[2] + 0.12), box_uv=0.6)

    gp = (TP[0], TP[1] + 0.42, TP[2] - 0.88)
    g = lib.Part("Gun_f34")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.06), (0.52, 0.34, 0.36), m.paint)
    lib.tube(g, (gp[0], gp[1], gp[2] - 0.22), (gp[0], gp[1], gp[2] - 2.68), 0.082, m.paint, 0.058, seg=16)
    lib.tube(g, (gp[0], gp[1], gp[2] - 2.68), (gp[0], gp[1], gp[2] - 2.71), 0.042, m.black, seg=12)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 5, "tyre_w": 0.09, "gap": 0.04, "hub": 0.24, "dish": 0.12},
            sprocket_kw={"teeth": 14, "holes": 5, "hole_r": 0.11}, idler_kw={"spokes": 5, "open_": True}, horn="alt")
