"""Wave 4 — 11 German Eastern Front vehicles (HQ articulated meshes)."""
import math
import lib
import tank_lib as tl
from wave2_vehicles import tire_wheel, muzzle_brake, DUNKELGELB


def _hanomag_hull(m, seed_extra=0, closed_front_top=False):
    """Shared detailed Sd.Kfz. 251 faceted boat hull for variants (/9, /2, /16)."""
    h = lib.Part("Hull")
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.48, 0.52, -2.85), (0.48, 1.24, -2.72), (0.72, 0.52, -1.15), (0.62, 1.46, -1.15))], m.paint)
    lib.box(h, (0.0, 0.92, -2.79), (0.76, 0.42, 0.05), m.black)
    lib.box(h, (0.0, 0.72, 0.72), (1.68, 0.34, 3.76), m.paint)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.76, 1.12, -1.25), (0.98, 1.22, -0.95), (0.82, 1.72, -0.58), (0.68, 1.72, -0.68))], m.paint)
    if closed_front_top:
        lib.box(h, (0.0, 1.72, -0.25), (1.58, 0.06, 0.85), m.paint)
    for s in (-1, 1):
        tl.visor(h, m, (s * 0.42, 1.44, -0.92), 0.34, 0.14)
        lib.hull(h, [(s * x, y, z) for z in (-1.05, 2.52) for x, y in (
            (0.76, 0.82), (1.06, 1.18), (0.82, 1.72), (0.74, 1.72), (0.96, 1.18), (0.68, 0.82))], m.paint)
        tl.fender(h, m, s, 0.55, 1.04, 0.92, -2.62, -1.55, front=0.35, rear=0.25)
        lib.box(h, (s * 0.96, 0.98, 0.65), (0.18, 0.26, 2.35), m.paint)
        tl.headlight(h, m, (s * 0.88, 1.08, -2.35), r=0.085)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.84, 0.82, 2.52), (0.78, 1.72, 2.28), (0.72, 1.72, 2.20), (0.78, 0.82, 2.44))], m.paint)
    lib.box(h, (0.0, 1.26, 2.42), (0.86, 0.78, 0.06), m.steel, -0.25)
    tl.notek(h, m, (-0.75, 1.04, -2.55))
    tl.antenna(h, m, (0.84, 1.72, -0.25), 1.85)
    return h


def engine_grille(h, m, c, w, d, bars=12):
    x, y, z = c
    lib.box(h, (x, y, z), (w, 0.03, d), m.black)
    for k in range(bars):
        oz = -d * 0.45 + (d * 0.90) * k / max(1, bars - 1)
        lib.box(h, (x, y + 0.015, z + oz), (w * 0.96, 0.02, 0.025), m.steel)


def _pz4_lower_hull(h, m, skirts=True):
    """Shared Pz IV lower hull + fenders + engine deck for Wirbelwind / Brummbar."""
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.95, 0.44, -2.62), (0.95, 1.04, -2.84), (1.02, 1.28, -2.25), (1.02, 1.28, 2.45),
        (0.95, 0.44, 2.55), (0.95, 1.06, 2.75))], m.paint)
    for s in (-1, 1):
        tl.fender(h, m, s, 0.96, 1.44, 1.08, -2.82, 2.72, front=0.32, rear=0.28)
        tl.headlight(h, m, (s * 1.12, 1.22, -2.60), r=0.09)
        if skirts:
            for k in range(5):
                z0 = -1.95 + k * 0.96
                lib.box(h, (s * 1.46, 0.94, z0), (0.035, 0.62, 0.88), m.paint)
    tl.notek(h, m, (-1.18, 1.22, -2.66))
    lib.tube(h, (-0.68, 1.02, 2.86), (0.68, 1.02, 2.86), 0.14, m.steel, seg=14)


def _flakvierling_quad(m, TP, shield=True):
    """Iconic 4x 20mm Flakvierling 38 AA gun assembly (Turret + Gun_flakvierling)."""
    t = lib.Part("Turret")
    lib.lathe_y(t, [(0.0, -0.05), (0.58, -0.05), (0.52, 0.14), (0.42, 0.22), (0.0, 0.22)], TP, m.steel, seg=20)
    for s in (-1, 1):
        lib.box(t, (TP[0] + s * 0.44, TP[1] + 0.36, TP[2] + 0.05), (0.09, 0.56, 0.42), m.paint)
        # Side saddle ammo drum racks + gunner seat behind
        lib.box(t, (TP[0] + s * 0.64, TP[1] + 0.42, TP[2] + 0.08), (0.28, 0.24, 0.32), m.paint)
    lib.box(t, (TP[0], TP[1] + 0.32, TP[2] + 0.56), (0.42, 0.08, 0.36), m.steel)
    if shield:
        # Angled split Flakvierling gun shield with cutout for quad barrels
        for s in (-1, 1):
            lib.box(t, (TP[0] + s * 0.56, TP[1] + 0.62, TP[2] - 0.38), (0.46, 0.86, 0.035), m.paint, -0.18)
        lib.box(t, (TP[0], TP[1] + 0.24, TP[2] - 0.42), (0.72, 0.34, 0.035), m.paint, -0.18)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.52, TP[2] - 0.05)
    g = lib.Part("Gun_flakvierling")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.10), (0.68, 0.44, 0.58), m.steel)
    for sx in (-0.24, 0.24):
        for sy in (-0.14, 0.14):
            lib.box(g, (gp[0] + sx, gp[1] + sy, gp[2] - 0.42), (0.11, 0.11, 0.52), m.steel)
            lib.tube(g, (gp[0] + sx, gp[1] + sy, gp[2] - 0.66), (gp[0] + sx, gp[1] + sy, gp[2] - 1.92), 0.028, m.steel, 0.019, seg=10)
            # Flared flash hider cone on each of the 4 barrels!
            lib.tube(g, (gp[0] + sx, gp[1] + sy, gp[2] - 1.92), (gp[0] + sx, gp[1] + sy, gp[2] - 2.08), 0.019, m.black, 0.044, seg=10)
            # Horizontal side box magazines
            lib.box(g, (gp[0] + sx * 1.85, gp[1] + sy, gp[2] - 0.36), (0.28, 0.07, 0.18), m.paint)
    g.finish(30.0, origin=gp, box_uv=0.6)


# =========================================================================
# 1. VW TYP 82 KUBELWAGEN (DE)
# =========================================================================
def build_kubelwagen():
    D = tl.vdef("kubelwagen")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.GERMAN_GREY, seed=401)
    h = lib.Part("Hull")
    # Corrugated boxy light German jeep tub + sloped front hood + spare tire on nose
    lib.box(h, (0.0, 0.48, 0.05), (1.32, 0.24, 3.10), m.paint)
    # Sloped front hood
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.56, 0.56, -1.78), (0.52, 0.84, -1.72), (0.64, 0.56, -0.78), (0.62, 1.06, -0.78))], m.paint)
    # Recessed spare tire resting on front hood!
    lib.lathe_y(h, [(0.16, -0.08), (0.31, -0.08), (0.31, 0.08), (0.16, 0.08)], (0.0, 0.96, -1.32), m.rubber, seg=20)
    # Open cabin side walls + doors + rear engine deck with louvers + folded canvas soft-top at rear
    for s in (-1, 1):
        lib.box(h, (s * 0.64, 0.84, 0.12), (0.08, 0.54, 1.88), m.paint)
        # Flared curved fenders over front & rear wheels
        tl.fender(h, m, s, 0.58, 0.82, 0.72, -1.68, -0.72, front=0.22, rear=0.18)
        tl.fender(h, m, s, 0.58, 0.82, 0.72, 0.72, 1.68, front=0.18, rear=0.22)
        lib.box(h, (s * 0.72, 0.42, 0.0), (0.16, 0.04, 1.48), m.steel)
        tl.headlight(h, m, (s * 0.66, 0.86, -1.60), r=0.075)
    # Rear engine deck + bumper
    lib.box(h, (0.0, 0.82, 1.38), (1.28, 0.52, 0.82), m.paint)
    lib.box(h, (0.0, 1.16, 1.32), (1.24, 0.24, 0.38), m.canvas)  # folded canvas roof!
    lib.box(h, (0.0, 0.44, -1.84), (1.48, 0.10, 0.10), m.steel)
    lib.box(h, (0.0, 0.44, 1.84), (1.48, 0.10, 0.10), m.steel)
    # Front split folding windshield frame + glass
    lib.box(h, (0.0, 1.30, -0.76), (1.26, 0.46, 0.04), m.paint, 0.14)
    lib.box(h, (0.0, 1.30, -0.77), (1.14, 0.34, 0.03), m.glass, 0.14)
    # Interior front & rear bench seats + steering wheel
    lib.box(h, (0.0, 0.74, -0.18), (1.16, 0.12, 0.44), m.strap)
    lib.box(h, (0.0, 0.76, 0.58), (1.16, 0.12, 0.46), m.strap)
    tl.notek(h, m, (-0.70, 0.84, -1.52))
    tl.jerrycan(h, m, (0.72, 0.68, -0.35))
    h.finish(30.0, box_uv=0.6)

    # Pintle MG 34 on passenger dash
    t = lib.Part("Turret")
    lib.tube(t, (TP[0], TP[1] - 0.16, TP[2]), (TP[0], TP[1] + 0.10, TP[2]), 0.032, m.steel, seg=10)
    t.finish(30.0, origin=TP, box_uv=0.6)
    gp = (TP[0], TP[1] + 0.12, TP[2] - 0.05)
    g = lib.Part("Gun_mg34_mount")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.10), (0.07, 0.08, 0.40), m.steel)
    lib.tube(g, (gp[0], gp[1], gp[2] - 0.30), (gp[0], gp[1], gp[2] - 0.92), 0.022, m.steel, 0.017, seg=10)
    lib.tube(g, (gp[0] - 0.10, gp[1] + 0.02, gp[2] - 0.08), (gp[0] - 0.10, gp[1] + 0.02, gp[2] + 0.04), 0.068, m.paint, seg=12)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.16, hub_r=0.14, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.16, hub_r=0.14, name="Wheel", dual=False)


# =========================================================================
# 2. HORCH 108 KFZ. 70 HEAVY TROOP CARRIER (DE)
# =========================================================================
def build_horch70():
    D = tl.vdef("horch70")
    G = D["gear"]
    m = tl.Mats(tl.GERMAN_GREY, seed=402)
    h = lib.Part("Hull")
    # Heavy 4x4 Einheits-PKW frame + long flat German engine hood + upright radiator grille
    for s in (-1, 1):
        lib.box(h, (s * 0.40, 0.50, -0.05), (0.09, 0.14, 4.45), m.steel)
    lib.box(h, (0.0, 0.50, -2.38), (1.90, 0.14, 0.12), m.steel)
    lib.box(h, (0.0, 1.04, -1.58), (0.98, 0.62, 1.48), m.paint)
    lib.box(h, (0.0, 1.04, -2.33), (0.86, 0.56, 0.05), m.black)
    for k in range(8):
        lib.box(h, (-0.35 + k * 0.10, 1.04, -2.36), (0.02, 0.52, 0.03), m.steel)
    # Open 3-row troop body with side doors, spare wheel mounted cleanly on side, wooden benches & folded canvas top
    lib.box(h, (0.0, 0.72, 0.68), (1.76, 0.24, 3.04), m.paint)
    for s in (-1, 1):
        lib.box(h, (s * 0.86, 1.08, 0.68), (0.08, 0.60, 3.00), m.paint)
        tl.fender(h, m, s, 0.66, 0.98, 0.88, -2.25, -0.82, front=0.28, rear=0.22)
        tl.fender(h, m, s, 0.66, 0.98, 0.88, 0.82, 2.25, front=0.22, rear=0.28)
        lib.box(h, (s * 0.88, 0.58, 0.0), (0.22, 0.05, 1.65), m.steel)
        tl.headlight(h, m, (s * 0.72, 0.98, -2.18), r=0.09)
    lib.box(h, (0.0, 1.08, 2.18), (1.74, 0.60, 0.08), m.paint)
    # Windshield + 3 rows of troop benches + folded rear tarp
    lib.box(h, (0.0, 1.60, -0.82), (1.64, 0.48, 0.05), m.paint, 0.12)
    lib.box(h, (0.0, 1.60, -0.84), (1.48, 0.36, 0.04), m.glass, 0.12)
    for z in (-0.28, 0.55, 1.38):
        lib.box(h, (0.0, 0.98, z), (1.56, 0.12, 0.46), m.strap)
        lib.box(h, (0.0, 1.20, z + 0.18), (1.56, 0.34, 0.08), m.strap)
    lib.box(h, (0.0, 1.52, 2.04), (1.66, 0.30, 0.44), m.canvas)
    # Spare wheel mounted on right side step
    lib.lathe(h, [(0.20, -0.10), (0.38, -0.10), (0.38, 0.10), (0.20, 0.10)], (0.98, 0.96, -0.45), m.rubber, seg=22)
    tl.notek(h, m, (-0.82, 0.98, -2.10))
    tl.jerrycan(h, m, (-0.94, 0.84, -0.30))
    h.finish(30.0, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.22, hub_r=0.18, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.22, hub_r=0.18, name="Wheel", dual=False)


# =========================================================================
# 3. SD.KFZ. 250/1 LIGHT ARMORED HALFTRACK (DE)
# =========================================================================
def build_sdkfz250():
    D = tl.vdef("sdkfz250")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.GERMAN_GREY, seed=250)
    h = lib.Part("Hull")
    # Compact sharp-angled Sd.Kfz. 250 boat hull
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.45, 0.50, -2.28), (0.45, 1.16, -2.18), (0.68, 0.50, -0.88), (0.58, 1.38, -0.88))], m.paint)
    lib.box(h, (0.0, 0.86, -2.24), (0.72, 0.38, 0.05), m.black)
    lib.box(h, (0.0, 0.68, 0.56), (1.52, 0.32, 2.86), m.paint)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.70, 1.06, -0.96), (0.90, 1.14, -0.68), (0.76, 1.56, -0.38), (0.64, 1.56, -0.48))], m.paint)
    for s in (-1, 1):
        tl.visor(h, m, (s * 0.36, 1.34, -0.68), 0.30, 0.13)
        lib.hull(h, [(s * x, y, z) for z in (-0.82, 1.98) for x, y in (
            (0.70, 0.78), (0.98, 1.12), (0.76, 1.56), (0.68, 1.56), (0.88, 1.12), (0.62, 0.78))], m.paint)
        lib.box(h, (s * 0.54, 0.98, 0.85), (0.30, 0.08, 1.95), m.wood)
        tl.fender(h, m, s, 0.52, 0.96, 0.86, -2.14, -1.24, front=0.30, rear=0.22)
        lib.box(h, (s * 0.88, 0.94, 0.52), (0.16, 0.24, 1.85), m.paint)
        tl.headlight(h, m, (s * 0.80, 1.02, -1.92), r=0.08)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.78, 0.78, 1.98), (0.72, 1.56, 1.78), (0.66, 1.56, 1.70), (0.72, 0.78, 1.90))], m.paint)
    tl.notek(h, m, (-0.68, 1.00, -2.02))
    tl.antenna(h, m, (0.76, 1.56, -0.15), 1.75)
    h.finish(30.0, box_uv=0.6)

    t = lib.Part("Turret")
    lib.tube(t, (TP[0], TP[1] - 0.10, TP[2]), (TP[0], TP[1] + 0.14, TP[2]), 0.042, m.steel, seg=10)
    lib.box(t, (TP[0], TP[1] + 0.24, TP[2] - 0.14), (0.54, 0.34, 0.03), m.paint, -0.24)
    for s in (-1, 1):
        lib.box(t, (TP[0] + s * 0.28, TP[1] + 0.24, TP[2] - 0.02), (0.03, 0.32, 0.22), m.paint)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.24, TP[2] - 0.06)
    g = lib.Part("Gun_mg34_mount")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.12), (0.08, 0.09, 0.42), m.steel)
    lib.tube(g, (gp[0], gp[1], gp[2] - 0.32), (gp[0], gp[1], gp[2] - 0.98), 0.024, m.steel, 0.018, seg=10)
    lib.tube(g, (gp[0] - 0.10, gp[1] + 0.02, gp[2] - 0.09), (gp[0] - 0.10, gp[1] + 0.02, gp[2] + 0.04), 0.072, m.paint, seg=12)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.08, "gap": 0.04, "hub": 0.28, "dish": 0.1},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.11}, idler_kw={"spokes": 6, "open_": True}, horn="centre")
    tire_wheel(m, G["front_r"], 0.20, name="FrontWheel", dual=False)


# =========================================================================
# 4. SD.KFZ. 234/2 PUMA 8x8 ARMORED CAR (DE)
# =========================================================================
def build_puma():
    D = tl.vdef("puma")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(DUNKELGELB, seed=234)
    h = lib.Part("Hull")
    # Iconic sleek faceted 8x8 diamond monocoque Puma hull (pointed front & rear!)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.54, 0.58, -2.92), (0.56, 1.04, -2.86), (1.12, 1.12, -1.72), (1.12, 1.12, 1.85),
        (0.68, 1.02, 2.94), (0.58, 0.62, 2.86), (0.86, 1.62, -1.35), (0.86, 1.62, 1.48),
        (0.64, 1.38, 2.75))], m.paint)
    for s in (-1, 1):
        # Continuous 8x8 angled fender skirts + side stowage lockers + jerrycans
        lib.box(h, (s * 1.10, 1.08, 0.0), (0.34, 0.07, 5.10), m.paint)
        lib.box(h, (s * 1.08, 1.24, 0.0), (0.24, 0.24, 1.12), m.paint)
        tl.headlight(h, m, (s * 0.96, 1.20, -2.42), r=0.085)
        tl.jerrycan(h, m, (s * 1.08, 1.36, 1.95))
    # Rear spare tire mounted on sloped stern + engine deck louvers + star antenna
    lib.tube(h, (0.0, 1.12, 2.86), (0.0, 1.12, 3.06), 0.43, m.rubber, 0.43, seg=22)
    engine_grille(h, m, (0.0, 1.63, 1.98), 1.15, 0.72, 12)
    tl.visor(h, m, (-0.36, 1.38, -2.05), 0.34, 0.12)
    tl.notek(h, m, (-0.98, 1.20, -2.50))
    tl.antenna(h, m, (0.76, 1.62, 1.45), 2.15)
    h.finish(30.0, box_uv=0.6)

    # Sloped enclosed Puma 234/2 turret + smoke dischargers + commander hatch
    t = lib.Part("Turret")
    lib.hull(t, [(TP[0] + s * x, TP[1] + y, TP[2] + z) for s in (-1, 1) for x, y, z in (
        (0.46, 0.0, -0.82), (0.74, 0.0, -0.25), (0.68, 0.0, 0.88),
        (0.36, 0.66, -0.68), (0.56, 0.68, -0.15), (0.52, 0.64, 0.82))], m.paint)
    for s in (-1, 1):
        for k in range(3):
            lib.tube(t, (TP[0] + s * 0.66, TP[1] + 0.32 + k * 0.06, TP[2] - 0.38 + k * 0.10),
                     (TP[0] + s * 0.76, TP[1] + 0.44 + k * 0.06, TP[2] - 0.50 + k * 0.10), 0.036, m.steel, seg=8)
    t.finish(30.0, origin=TP, box_uv=0.6)

    ht = lib.Part("Hatch")
    lib.lathe_y(ht, [(0.0, 0.0), (0.28, 0.0), (0.26, 0.08), (0.0, 0.08)], (TP[0] - 0.24, TP[1] + 0.68, TP[2] + 0.20), m.paint, seg=18)
    ht.finish(30.0, origin=(TP[0] - 0.24, TP[1] + 0.68, TP[2] + 0.20), box_uv=0.6)

    # 5cm KwK 39 L/60 with sculpted Saukopf mantlet & muzzle brake!
    gp = (TP[0], TP[1] + 0.36, TP[2] - 0.82)
    g = lib.Part("Gun_kwk39_50")
    lib.hull(g, [(gp[0] + s * x, gp[1] + y, gp[2] + z) for s in (-1, 1) for x, y, z in (
        (0.32, -0.16, 0.10), (0.32, 0.16, 0.10), (0.22, -0.12, -0.24), (0.22, 0.12, -0.24))], m.paint)
    lib.tube(g, (gp[0], gp[1], gp[2] - 0.20), (gp[0], gp[1], gp[2] - 2.38), 0.062, m.paint, 0.044, seg=16)
    muzzle_brake(g, m, (gp[0], gp[1], gp[2] - 2.38), 0.085, 0.24)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tire_wheel(m, G["wheel_r"], 0.28, hub_r=0.20, name="FrontWheel", dual=False)
    tire_wheel(m, G["wheel_r"], 0.28, hub_r=0.20, name="Wheel", dual=False)


# =========================================================================
# 5. SD.KFZ. 251/9 "STUMMEL" 75mm HALFTRACK (DE)
# =========================================================================
def build_sdkfz251_9():
    D = tl.vdef("sdkfz251_9")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(DUNKELGELB, seed=2519)
    h = _hanomag_hull(m, closed_front_top=False)
    for s in (-1, 1):
        lib.box(h, (s * 0.60, 1.05, 1.48), (0.34, 0.08, 1.75), m.wood)  # rear troop benches
    # Right-side open casemate gun-cutout deck plate
    lib.box(h, (-0.36, 1.72, -0.45), (0.86, 0.06, 0.95), m.paint)
    h.finish(30.0, box_uv=0.6)

    t = lib.Part("Turret")
    # Sloped boxy Stummel mantlet mount sitting right-of-center behind driver visor
    lib.box(t, (TP[0], TP[1] + 0.14, TP[2] - 0.16), (0.72, 0.44, 0.48), m.paint)
    lib.box(t, (TP[0], TP[1] + 0.34, TP[2] - 0.32), (0.74, 0.28, 0.04), m.paint, -0.32)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.22, TP[2] - 0.36)
    g = lib.Part("Gun_kwk37_stummel")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.08), (0.38, 0.28, 0.24), m.paint)
    # Chunky short 7.5 cm L/24 "Stummel" barrel
    lib.tube(g, (gp[0], gp[1], gp[2] - 0.18), (gp[0], gp[1], gp[2] - 1.52), 0.095, m.paint, 0.072, seg=16)
    lib.tube(g, (gp[0], gp[1], gp[2] - 1.52), (gp[0], gp[1], gp[2] - 1.54), 0.048, m.black, seg=12)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.08, "gap": 0.04, "hub": 0.3, "dish": 0.1},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.12}, idler_kw={"spokes": 6, "open_": True}, horn="centre")
    tire_wheel(m, G["front_r"], 0.22, name="FrontWheel", dual=False)


# =========================================================================
# 6. SD.KFZ. 251/2 GRANATWERFER 81mm MORTAR HALFTRACK (DE)
# =========================================================================
def build_sdkfz251_2():
    D = tl.vdef("sdkfz251_2")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.GERMAN_GREY, seed=2512)
    h = _hanomag_hull(m, closed_front_top=False)
    # Interior mortar bomb racks along left & right walls + reinforced floor firing baseplate!
    for s in (-1, 1):
        lib.box(h, (s * 0.62, 1.18, 0.65), (0.28, 0.42, 1.65), m.wood)
        for k in range(5):
            lib.tube(h, (s * 0.62, 1.40, 0.0 + k * 0.32), (s * 0.62, 1.58, 0.0 + k * 0.32), 0.045, m.steel, seg=10)
    lib.box(h, (0.0, 0.94, 0.58), (0.76, 0.10, 0.76), m.steel)  # mortar floor baseplate
    h.finish(30.0, box_uv=0.6)

    t = lib.Part("Turret")
    lib.box(t, (TP[0], TP[1] - 0.12, TP[2]), (0.48, 0.12, 0.48), m.steel)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.04, TP[2])
    g = lib.Part("Gun_grw34_tube")
    # Classic 8cm GrW 34 mortar barrel angled skyward (~50°) + bipod legs!
    lib.tube(g, (gp[0], gp[1] - 0.25, gp[2] + 0.28), (gp[0], gp[1] + 0.88, gp[2] - 0.66), 0.068, m.steel, 0.062, seg=14)
    lib.tube(g, (gp[0], gp[1] + 0.88, gp[2] - 0.66), (gp[0], gp[1] + 0.90, gp[2] - 0.68), 0.048, m.black, seg=12)
    for s in (-1, 1):
        lib.tube(g, (gp[0], gp[1] + 0.48, gp[2] - 0.32), (gp[0] + s * 0.34, gp[1] - 0.26, gp[2] - 0.42), 0.025, m.steel, seg=8)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.08, "gap": 0.04, "hub": 0.3, "dish": 0.1},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.12}, idler_kw={"spokes": 6, "open_": True}, horn="centre")
    tire_wheel(m, G["front_r"], 0.22, name="FrontWheel", dual=False)


# =========================================================================
# 7. SD.KFZ. 251/16 FLAMMPANZERWAGEN (DE)
# =========================================================================
def build_sdkfz251_16():
    D = tl.vdef("sdkfz251_16")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(DUNKELGELB, seed=25116)
    h = _hanomag_hull(m, closed_front_top=False)
    # Twin cylindrical pressurized Flammoel fuel drums mounted inside rear compartment + side armored projector shields!
    for s in (-1, 1):
        lib.tube(h, (s * 0.46, 1.24, 0.45), (s * 0.46, 1.24, 1.98), 0.26, m.steel, seg=16)
        lib.box(h, (s * 0.92, 1.82, 0.45), (0.04, 0.46, 0.58), m.paint)  # side flame gunner shields
        # Side flame-projector nozzles poking out both flanks
        lib.tube(h, (s * 0.86, 1.82, 0.45), (s * 1.42, 1.82, 0.12), 0.042, m.steel, 0.032, seg=10)
    h.finish(30.0, box_uv=0.6)

    t = lib.Part("Turret")
    lib.tube(t, (TP[0], TP[1] - 0.12, TP[2]), (TP[0], TP[1] + 0.16, TP[2]), 0.05, m.steel, seg=10)
    lib.box(t, (TP[0], TP[1] + 0.26, TP[2] - 0.16), (0.72, 0.42, 0.04), m.paint, -0.22)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.26, TP[2] - 0.08)
    g = lib.Part("Gun_flamm_mount")
    # Twin 14mm flame-thrower projector tubes + heavy brass ignition shroud
    for s in (-0.16, 0.16):
        lib.tube(g, (gp[0] + s, gp[1], gp[2] + 0.10), (gp[0] + s, gp[1], gp[2] - 1.38), 0.046, m.steel, 0.036, seg=12)
        lib.tube(g, (gp[0] + s, gp[1], gp[2] - 1.38), (gp[0] + s, gp[1], gp[2] - 1.54), 0.055, m.black, 0.044, seg=12)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.08, "gap": 0.04, "hub": 0.3, "dish": 0.1},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.12}, idler_kw={"spokes": 6, "open_": True}, horn="centre")
    tire_wheel(m, G["front_r"], 0.22, name="FrontWheel", dual=False)


# =========================================================================
# 8. SD.KFZ. 7/1 FLAKVIERLING HALFTRACK SPAA (DE)
# =========================================================================
def build_sdkfz7_1():
    D = tl.vdef("sdkfz7_1")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(tl.GERMAN_GREY, seed=71)
    h = lib.Part("Hull")
    # Heavy 8t Krauss-Maffei halftrack chassis + long armored engine hood + armored cab + wide flat rear gun deck!
    for s in (-1, 1):
        lib.box(h, (s * 0.48, 0.62, -0.10), (0.12, 0.18, 6.20), m.steel)
    lib.box(h, (0.0, 0.62, -3.32), (2.22, 0.18, 0.16), m.steel)
    # Armored engine hood & louvers (-3.22 to -1.55)
    lib.box(h, (0.0, 1.24, -2.38), (1.16, 0.82, 1.66), m.paint)
    lib.box(h, (0.0, 1.24, -3.22), (1.02, 0.72, 0.06), m.black)
    # Open-top armored driver & crew cab (-1.55 to 0.18) with drop-down armored visors + 2 crew benches
    lib.box(h, (0.0, 1.18, -0.68), (2.06, 0.78, 1.72), m.paint)
    lib.box(h, (0.0, 1.72, -1.50), (1.96, 0.48, 0.06), m.paint, 0.10)
    for s in (-1, 1):
        tl.visor(h, m, (s * 0.50, 1.72, -1.54), 0.46, 0.16)
        tl.fender(h, m, s, 0.68, 1.15, 0.96, -3.12, -2.02, front=0.35, rear=0.25)
        tl.headlight(h, m, (s * 0.92, 1.12, -3.02), r=0.095)
    # Wide rear wooden/steel AA flatbed platform with fold-down mesh side rails!
    lib.box(h, (0.0, 1.42, 1.65), (2.30, 0.16, 3.05), m.wood)
    for s in (-1, 1):
        lib.box(h, (s * 1.14, 1.66, 1.65), (0.06, 0.36, 3.00), m.steel)
    lib.box(h, (0.0, 1.66, 3.16), (2.28, 0.36, 0.06), m.steel)
    tl.notek(h, m, (-0.98, 1.10, -3.06))
    h.finish(30.0, box_uv=0.6)

    _flakvierling_quad(m, TP, shield=True)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.09, "gap": 0.04, "hub": 0.32, "dish": 0.1},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.12}, idler_kw={"spokes": 6, "open_": True}, horn="centre")
    tire_wheel(m, G["front_r"], 0.25, name="FrontWheel", dual=False)


# =========================================================================
# 9. FLAKPANZER IV WIRBELWIND (DE)
# =========================================================================
def build_wirbelwind():
    D = tl.vdef("wirbelwind")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(DUNKELGELB, seed=409)
    h = lib.Part("Hull")
    _pz4_lower_hull(h, m, skirts=False)
    # Pz IV superstructure front vertical armor plate + driver visor + bow MG + rear engine deck
    lib.box(h, (0.0, 1.38, -0.15), (2.56, 0.48, 3.95), m.paint)
    lib.box(h, (0.0, 1.36, -2.14), (2.54, 0.44, 0.08), m.paint)
    tl.visor(h, m, (-0.56, 1.44, -2.19), 0.38, 0.16)
    tl.ball_mg(h, m, (0.56, 1.40, -2.19))
    engine_grille(h, m, (0.0, 1.63, 1.45), 1.65, 1.05, 14)
    tl.antenna(h, m, (1.18, 1.62, 1.85), 2.0)
    h.finish(30.0, box_uv=0.6)

    # Iconic open-top 9-sided faceted Wirbelwind ("Whirlwind") armored AA turret!
    t = lib.Part("Turret")
    N = 9
    r_bot, r_mid, r_top = 0.92, 1.12, 0.88
    for i in range(N):
        a0 = math.tau * i / N + math.pi / N
        a1 = math.tau * (i + 1) / N + math.pi / N
        # Leave front gun cutout slightly lower on the front-most panel
        is_front = abs(math.cos((a0 + a1) * 0.5) + 1.0) < 0.22
        y_top = 0.52 if is_front else 0.96
        p = []
        for a in (a0, a1):
            sx, sz = math.sin(a), math.cos(a)
            p += [
                (TP[0] + sx * r_bot, TP[1] + 0.02, TP[2] + sz * r_bot),
                (TP[0] + sx * r_mid, TP[1] + 0.42, TP[2] + sz * r_mid),
                (TP[0] + sx * r_top, TP[1] + y_top, TP[2] + sz * r_top),
                (TP[0] + sx * (r_top - 0.06), TP[1] + y_top, TP[2] + sz * (r_top - 0.06)),
                (TP[0] + sx * (r_mid - 0.06), TP[1] + 0.42, TP[2] + sz * (r_mid - 0.06)),
                (TP[0] + sx * (r_bot - 0.06), TP[1] + 0.02, TP[2] + sz * (r_bot - 0.06)),
            ]
        lib.hull(t, p, m.paint)
    lib.lathe_y(t, [(0.0, 0.0), (0.62, 0.0), (0.56, 0.22), (0.0, 0.22)], TP, m.steel, seg=18)
    t.finish(30.0, origin=TP, box_uv=0.6)

    # Quad 20mm barrels poking out front of Wirbelwind turret
    gp = (TP[0], TP[1] + 0.54, TP[2] - 0.12)
    g = lib.Part("Gun_flakvierling")
    lib.box(g, (gp[0], gp[1], gp[2] - 0.12), (0.66, 0.42, 0.56), m.steel)
    for sx in (-0.23, 0.23):
        for sy in (-0.14, 0.14):
            lib.box(g, (gp[0] + sx, gp[1] + sy, gp[2] - 0.44), (0.11, 0.11, 0.54), m.steel)
            lib.tube(g, (gp[0] + sx, gp[1] + sy, gp[2] - 0.68), (gp[0] + sx, gp[1] + sy, gp[2] - 1.98), 0.028, m.steel, 0.019, seg=10)
            lib.tube(g, (gp[0] + sx, gp[1] + sy, gp[2] - 1.98), (gp[0] + sx, gp[1] + sy, gp[2] - 2.14), 0.019, m.black, 0.045, seg=10)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.07, "gap": 0.04, "hub": 0.26, "dish": 0.08},
            sprocket_kw={"teeth": 19, "holes": 6, "hole_r": 0.12}, idler_kw={"spokes": 6, "open_": True}, horn="centre")


# =========================================================================
# 10. STURMPANZER IV BRUMMBAR 150mm ASSAULT GUN (DE)
# =========================================================================
def build_brummbar():
    D = tl.vdef("brummbar")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(DUNKELGELB, seed=410)
    h = lib.Part("Hull")
    _pz4_lower_hull(h, m, skirts=True)
    # Massive heavily sloped boxy Brummbar fighting casemate (100mm front!)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (1.30, 1.12, -2.05), (1.30, 1.12, 1.05),
        (1.18, 1.72, -1.55), (1.18, 1.72, 0.98),
        (0.96, 2.48, -0.92), (0.96, 2.48, 0.88))], m.paint)
    # Rear engine deck behind the tall casemate
    lib.box(h, (0.0, 1.38, 1.82), (2.52, 0.50, 1.56), m.paint)
    engine_grille(h, m, (0.0, 1.64, 1.82), 1.65, 1.08, 14)
    tl.visor(h, m, (-0.58, 1.84, -1.48), 0.36, 0.16)
    tl.ball_mg(h, m, (0.62, 1.82, -1.46))
    tl.cupola(h, m, (0.0, 0.0, 0.0), (-0.38, 2.48, 0.28), 0.34, 0.22)
    tl.antenna(h, m, (1.02, 2.46, 0.72), 2.0)
    h.finish(30.0, box_uv=0.6)

    # Massive spherical ball-mantlet + stubby thick 15cm StuH 43 L/12 howitzer barrel!
    t = lib.Part("Turret")
    lib.tube(t, (TP[0], TP[1], TP[2] + 0.24), (TP[0], TP[1], TP[2] - 0.24), 0.46, m.paint, 0.42, seg=20)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1], TP[2] - 0.18)
    g = lib.Part("Gun_stuh43_150")
    # Heavy armored recuperator sleeve + huge 150mm stubby tube!
    lib.tube(g, (gp[0], gp[1], gp[2] + 0.05), (gp[0], gp[1], gp[2] - 0.85), 0.24, m.paint, 0.20, seg=18)
    lib.tube(g, (gp[0], gp[1], gp[2] - 0.85), (gp[0], gp[1], gp[2] - 1.72), 0.16, m.paint, 0.145, seg=18)
    lib.tube(g, (gp[0], gp[1], gp[2] - 1.72), (gp[0], gp[1], gp[2] - 1.75), 0.10, m.black, seg=14)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.07, "gap": 0.04, "hub": 0.26, "dish": 0.08},
            sprocket_kw={"teeth": 19, "holes": 6, "hole_r": 0.12}, idler_kw={"spokes": 6, "open_": True}, horn="centre")


# =========================================================================
# 11. PANZERWERFER 42 AUF MAULTIER (DE)
# =========================================================================
def build_panzerwerfer():
    D = tl.vdef("panzerwerfer")
    G = D["gear"]
    TP = D["turret"]["pos"]
    m = tl.Mats(DUNKELGELB, seed=42)
    h = lib.Part("Hull")
    # Faceted armored Opel Maultier halftrack hull (sloped engine nose + enclosed armored crew cabin!)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.48, 0.56, -2.92), (0.48, 1.32, -2.76), (0.76, 0.56, -1.22), (0.68, 1.52, -1.22))], m.paint)
    lib.box(h, (0.0, 0.98, -2.84), (0.78, 0.42, 0.06), m.black)
    # Armored sloped crew & rocket-storage body (-1.22 to 2.78)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (1.06, 0.88, -1.22), (1.06, 0.88, 2.76),
        (1.08, 1.48, -1.02), (1.08, 1.48, 2.66),
        (0.84, 2.04, -0.68), (0.84, 2.04, 2.48))], m.paint)
    for s in (-1, 1):
        tl.visor(h, m, (s * 0.44, 1.66, -0.96), 0.36, 0.14)
        tl.fender(h, m, s, 0.58, 1.12, 0.96, -2.72, -1.58, front=0.34, rear=0.26)
        tl.headlight(h, m, (s * 0.86, 1.14, -2.55), r=0.09)
    tl.notek(h, m, (-0.82, 1.14, -2.62))
    tl.antenna(h, m, (0.78, 2.04, -0.35), 2.0)
    h.finish(30.0, box_uv=0.6)

    # Rotating roof pedestal + 10-barrel (2 rows of 5) 15cm Nebelwerfer 42 rocket launcher!
    t = lib.Part("Turret")
    lib.lathe_y(t, [(0.0, 0.0), (0.42, 0.0), (0.36, 0.34), (0.0, 0.34)], TP, m.steel, seg=18)
    t.finish(30.0, origin=TP, box_uv=0.6)

    gp = (TP[0], TP[1] + 0.42, TP[2])
    g = lib.Part("Gun_nebel_rack")
    # Heavy central mounting cradle + 2x5 = 10 ribbed 15cm rocket launch tubes!
    lib.box(g, (gp[0], gp[1], gp[2]), (1.16, 0.44, 0.62), m.paint)
    for row in (-0.14, 0.14):
        for col in range(-2, 3):
            ox = col * 0.215
            lib.tube(g, (gp[0] + ox, gp[1] + row, gp[2] + 0.72), (gp[0] + ox, gp[1] + row, gp[2] - 0.82), 0.092, m.paint, 0.092, seg=12)
            lib.tube(g, (gp[0] + ox, gp[1] + row, gp[2] - 0.82), (gp[0] + ox, gp[1] + row, gp[2] - 0.84), 0.072, m.black, seg=10)
            lib.tube(g, (gp[0] + ox, gp[1] + row, gp[2] + 0.72), (gp[0] + ox, gp[1] + row, gp[2] + 0.74), 0.072, m.black, seg=10)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.07, "gap": 0.04, "hub": 0.26, "dish": 0.08},
            sprocket_kw={"teeth": 16, "holes": 6, "hole_r": 0.11}, idler_kw={"spokes": 6, "open_": True}, horn="centre")
    tire_wheel(m, G["front_r"], 0.24, name="FrontWheel", dual=False)
