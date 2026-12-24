"""KV-1, summer 1941: welded turret with the L-11 (obr. 1940) or F-32 (obr. 1941), and the KV-1E
with bolted screens ("s ekranami"). Reference: docs/modelos/kv1.md. Conventions as t34.py / tank_lib.py.

blender -b --factory-startup -P tools/blender/kv1.py -- assets/models/vehicles/kv1.glb
"""
import math
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
import tank_lib as tl  # noqa: E402
from tank_lib import add  # noqa: E402

D = tl.vdef("kv1")
G = D["gear"]
TP = D["turret"]["pos"]
GUN = (0.0, 0.42, -0.88)
UP = 1.08            # upper hull half width
LOW = 0.95
SHELF = 1.26         # track shelves
ROOF = D["hull_height"]
TSL = math.tan(math.radians(15))
TB = 1.0
TH = 0.82


def T(x, y, z):
    return (TP[0] + x, TP[1] + y, TP[2] + z)


def tside(s, y, z, off=0.0):
    return T(s * (TB - y * TSL + off), y, z)


# Hull side profile (y, z); the step at the driver's plate is concave, so two solids share it: lower nose, glacis, the driver's plate, roof, the sloped rear.
PROF = [(0.44, -2.78), (1.0, -3.22), (1.06, -3.22), (1.3, -2.55), (ROOF, -2.3), (ROOF, 2.35), (1.3, 3.05),
        (0.95, 3.1), (0.44, 2.8)]
DRV_A = math.atan2(-2.3 - -2.55, ROOF - 1.3)   # the driver's plate leans back by this


def build():
    m = tl.Mats(tl.SOVIET_4BO, seed=11)

    h = lib.Part("Hull")
    lib.prism(h, LOW, [p for p in PROF if p[0] < 1.31], m.paint)
    lib.prism(h, UP, [(SHELF, -2.62), (1.3, -2.55), (ROOF, -2.3), (ROOF, 2.35), (1.3, 3.05), (SHELF, 3.05)], m.paint)
    # Track shelves (with the mud guards bent down at both ends).
    for s in (-1, 1):
        tl.fender(h, m, s, 1.06, 1.68, SHELF, -2.78, 2.8, front=0.5, rear=0.45, step=0.95)
        # Stowage boxes on the shelves, with hinged lids, hasps and handles.
        for z, ln in ((-1.05, 0.95), (0.15, 0.8), (1.75, 0.95)):
            lib.box(h, (s * 1.38, SHELF + 0.16, z), (0.48, 0.3, ln), m.paint)
            lib.hull(h, [(s * x, SHELF + y, z + sz * (ln / 2 + 0.012)) for sz in (-1, 1) for x, y in ((1.125, 0.3), (1.635, 0.3), (1.635, 0.32), (1.38, 0.35), (1.125, 0.35))], m.paint)
            for d in (-0.28, 0.28):
                lib.box(h, (s * 1.628, SHELF + 0.26, z + d), (0.02, 0.1, 0.05), m.steel)
            lib.path_tube(h, [(s * 1.62, SHELF + 0.15, z - 0.08), (s * 1.65, SHELF + 0.13, z - 0.06), (s * 1.65, SHELF + 0.13, z + 0.06), (s * 1.62, SHELF + 0.15, z + 0.08)], 0.009, m.steel, seg=6)
        tl.seam(h, m, (s * UP, 1.3, -2.55), (s * UP, ROOF, -2.3), 0.013)
        tl.seam(h, m, (s * UP, ROOF, -2.3), (s * UP, ROOF, 2.35), 0.013)
        tl.seam(h, m, (s * UP, ROOF, 2.35), (s * UP, 1.3, 3.05), 0.013)
        for z in G["wheels_z"]:   # swing arms and bump stops
            lib.hull(h, [(s * x, y, z + dz) for x in (LOW - 0.02, LOW + 0.07) for y, dz in ((0.62, 0.3), (0.5, 0.36), (0.44, -0.07), (0.32, 0.02))], m.cast)
            lib.box(h, (s * (LOW + 0.05), 0.84, z), (0.12, 0.1, 0.16), m.cast)
    # Driver's plate: visor in the middle-left, the DT ball mount on the right.
    dc = (-0.15, 1.6, -2.43)
    lib.hull(h, [add(dc, (sx * a, y, z)) for sx in (-1, 1) for a, y, z in ((0.23, 0.13, 0.06), (0.21, 0.11, -0.06), (0.21, -0.11, -0.12), (0.23, -0.13, -0.04))], m.cast)
    lib.hull(h, [add(dc, (sx * 0.13, 0.03 + y, -0.083 + z)) for sx in (-1, 1) for y in (-0.014, 0.014) for z in (-0.012, 0.02)], m.black)
    for x in (-0.33, 0.03):
        lib.tube(h, (x, dc[1] + 0.17, dc[2] + 0.06), (x, dc[1] + 0.17, dc[2] - 0.01), 0.035, m.cast, seg=14)
    tl.ball_mg(h, m, (0.6, 1.55, -2.47), r=0.13, length=0.4, dirv=(0, -0.1, -1.0))
    tl.seam(h, m, (-UP, 1.3, -2.55), (UP, 1.3, -2.55), 0.013)
    # Glacis: two headlights in guards, spare-track hooks; the nose weld and tow hooks.
    for s in (-1, 1):
        tl.headlight(h, m, (s * 0.72, 1.36, -2.8), r=0.09)
        tl.shackle(h, m, (s * 0.62, 0.78, -3.14))
        tl.shackle(h, m, (s * 0.62, 0.66, 3.05))
    lib.tube(h, (-LOW, 1.03, -3.19), (LOW, 1.03, -3.19), 0.055, m.cast, seg=14)
    # Engine deck: centre grille and access hatch, louvres either side; the turret ring guard.
    dk = ROOF + 0.01
    lib.box(h, (0.0, dk, 1.35), (0.9, 0.03, 0.9), m.paint)
    lib.lathe_y(h, [(0.0, 0.0), (0.3, 0.0), (0.27, 0.06), (0.12, 0.09), (0.0, 0.092)], (0.0, dk + 0.012, 1.35), m.cast, seg=30)
    for k in range(16):
        a = math.tau * k / 16
        lib.tube(h, (math.cos(a) * 0.38, dk, 1.35 + math.sin(a) * 0.38), (math.cos(a) * 0.38, dk + 0.03, 1.35 + math.sin(a) * 0.38), 0.018, m.paint, 0.011, seg=8)
    lib.lathe_y(h, [(1.02, 0.0), (1.02, 0.045), (1.06, 0.045), (1.06, 0.0), (1.02, 0.0)], (TP[0], ROOF - 0.005, TP[2]), m.cast, seg=56)
    for s in (-1, 1):
        lib.box(h, (s * 0.75, dk - 0.012, 1.55), (0.5, 0.02, 1.3), m.black)
        for k in range(9):
            lib.box(h, (s * 0.75, dk, 1.0 + k * 0.14), (0.5, 0.03, 0.03), m.paint, 0.5)
    lib.box(h, (0.0, dk, 2.15), (1.7, 0.03, 0.25), m.paint)
    # Rear: exhausts through the sloped plate, the transmission hatch, tail light.
    ra = math.atan2(3.05 - 2.35, ROOF - 1.3)
    for s in (-1, 1):
        ex = (s * 0.55, 1.55, 2.62)
        lib.tube(h, ex, add(ex, (0, -0.2, 0.32)), 0.08, m.steel, seg=12)
        lib.tube(h, add(ex, (0, -0.2, 0.32)), add(ex, (0, -0.21, 0.335)), 0.055, m.black, seg=12)
    lib.tube(h, (0.0, 0.95, 3.1), (0.0, 0.95, 3.13), 0.32, m.cast, 0.3, seg=32)
    lib.box(h, (-0.8, 1.15, 3.07), (0.1, 0.06, 0.04), m.black)
    tl.antenna(h, m, (1.2, SHELF + 0.34, -1.7), 2.2)
    for s in (-1, 1):
        tl.tow_cable(h, m, (s * (UP + 0.02), 1.72, -1.8), (s * (UP + 0.02), 1.72, 2.1), r=0.018)
    h.finish(30.0, box_uv=0.6)

    # KV-1E: 25-35 mm screens bolted on the hull front and sides.
    sc = lib.Part("Var_screens")
    for s in (-1, 1):
        lib.box(sc, (s * (UP + 0.02), 1.58, 0.0), (0.035, 0.5, 4.3), m.paint)
        tl.bolts(sc, m, (s * (UP + 0.04), 1.56, 0.0), (0.38, 4.1), (s, 0, 0), 2, 9)
    lib.box(sc, (0.0, 1.58, -2.47), (2.1, 0.5, 0.035), m.paint, -DRV_A)
    sc.finish(30.0, box_uv=0.6)

    # ---------------------------------------------------------------- turret
    t = lib.Part("Turret")
    top = TB - TH * TSL
    tl.shell(t, TP, [(0.0, tl.outline([(0.72, -1.05), (TB - 0.04, -0.74), (TB, 0.75), (0.74, 1.2), (0.4, 1.26)], 0.2, 6)),
                     (TH, tl.outline([(0.62, -0.95), (top - 0.03, -0.66), (top, 0.66), (0.58, 1.1), (0.34, 1.15)], 0.17, 6))], m.paint, 0.022)
    for s in (-1, 1):
        tl.seam(t, m, T(s * (TB - 0.012), 0.02, -0.62), T(s * (top - 0.012), TH - 0.02, -0.56), 0.013)
        tl.seam(t, m, T(s * (TB - 0.004), 0.02, 0.66), T(s * (top - 0.004), TH - 0.02, 0.58), 0.013)
    # The ball-mounted DT in the rear plate, pistol ports, vision slots.
    tl.ball_mg(t, m, T(0.0, 0.42, 1.24), r=0.1, length=0.36, dirv=(0, 0, 1))
    for s in (-1, 1):
        lib.lathe(t, [(0.0, 0.0), (0.06, 0.0), (0.06, s * 0.035), (0.0, s * 0.035)],
                  tside(s, 0.35, 0.55, 0.0), m.paint, seg=12)
        lib.hull(t, [tside(s, y, z, o) for y in (0.49, 0.61) for z in (-0.48, -0.22) for o in (0.0, 0.05)], m.cast)
        lib.hull(t, [tside(s, y, z, o) for y in (0.542, 0.56) for z in (-0.44, -0.26) for o in (0.02, 0.056)], m.black)
    # Roof: periscopes (PT-K and two MK-4 style), the ventilator, lifting eyes.
    lib.tube(t, T(-0.42, TH, -0.35), T(-0.42, TH + 0.05, -0.35), 0.13, m.cast, 0.115, seg=22)
    lib.tube(t, T(-0.42, TH + 0.05, -0.35), T(-0.42, TH + 0.19, -0.35), 0.075, m.paint, 0.068, seg=18)
    lib.box(t, T(-0.42, TH + 0.14, -0.415), (0.085, 0.06, 0.02), m.glass)
    for x in (0.45, -0.45):
        lib.hull(t, [T(x + sx * a, TH + y, 0.2 + z) for sx in (-1, 1) for a, y, z in ((0.075, 0.0, -0.1), (0.075, 0.0, 0.12), (0.055, 0.1, -0.075), (0.05, 0.09, 0.05))], m.cast)
        lib.box(t, T(x, TH + 0.055, 0.113), (0.085, 0.04, 0.012), m.glass)
    lib.tube(t, T(0.3, TH, -0.45), T(0.3, TH + 0.06, -0.45), 0.14, m.cast, 0.09, seg=22)
    for s in (-1, 1):
        lib.path_tube(t, [T(s * 0.7, TH, -0.1), T(s * 0.7, TH + 0.07, -0.05), T(s * 0.7, TH, 0.0)], 0.015, m.steel, seg=6)
    lib.box(t, T(0.0, TH + 0.005, 0.62), (0.76, 0.012, 0.66), m.black)
    t.finish(30.0, origin=T(0, 0, 0), box_uv=0.6)

    ts = lib.Part("TVar_screens")
    for s in (-1, 1):
        q = [tside(s, y, z, off) for y in (0.08, 0.72) for z in (-0.6, 0.85) for off in (0.0, 0.035)]
        lib.hull(ts, q, m.paint)
        for k in range(5):
            for y in (0.18, 0.62):
                p = tside(s, y, -0.5 + k * 0.32, 0.04)
                lib.tube(ts, p, add(p, (s, 0, 0), 0.015), 0.016, m.paint, seg=6)
    ts.finish(30.0, box_uv=0.6)

    hatch = lib.Part("Hatch")
    hinge = T(0.0, TH + 0.01, 0.3)
    lib.box(hatch, T(0.0, TH + 0.03, 0.62), (0.74, 0.04, 0.64), m.paint)
    lib.box(hatch, T(0.2, TH + 0.08, 0.7), (0.1, 0.08, 0.12), m.paint)
    for s in (-1, 1):
        lib.tube(hatch, T(s * 0.32, TH + 0.02, 0.3), T(s * 0.18, TH + 0.02, 0.3), 0.03, m.steel, seg=8)
    hatch.finish(30.0, origin=hinge, box_uv=0.6)

    gp = T(*GUN)

    def gl(x, y, z):
        return (gp[0] + x, gp[1] + y, gp[2] + z)

    # The big welded mantlet both guns share, then each gun's own front.
    def mantlet(p):
        lib.lathe(p, [(0.0, -0.5), (0.3, -0.5), (0.33, -0.46), (0.33, 0.46), (0.3, 0.5), (0.0, 0.5)], gp, m.paint, seg=20)
        lib.loft(p, [(gp[2] + z, lib.section(gp[0], gp[1] + b, gp[1] - b, w, n=32, sq=0.75)) for z, b, w in
                     ((-0.06, 0.35, 0.56), (-0.2, 0.345, 0.555), (-0.29, 0.31, 0.52), (-0.33, 0.26, 0.46))], m.cast)
        lib.tube(p, gl(0.3, 0.0, -0.3), gl(0.3, 0.0, -0.42), 0.03, m.steel, seg=8)     # coaxial DT
        lib.tube(p, gl(0.3, 0.0, -0.41), gl(0.3, 0.0, -0.425), 0.012, m.black, seg=8)
        lib.box(p, gl(-0.3, 0.08, -0.325), (0.07, 0.07, 0.02), m.black)                # sight port

    l11 = lib.Part("Gun_l11")
    mantlet(l11)
    lib.tube(l11, gl(0, 0.16, -0.32), gl(0, 0.16, -0.92), 0.11, m.cast, 0.105, seg=24)
    lib.tube(l11, gl(0, 0.16, -0.92), gl(0, 0.16, -0.98), 0.105, m.cast, 0.05, seg=24)
    lib.tube(l11, gl(0, 0, -0.32), gl(0, 0, -0.7), 0.09, m.paint, 0.08, seg=14)
    lib.tube(l11, gl(0, 0, -0.7), gl(0, 0, -2.3), 0.058, m.paint, 0.052, seg=14, caps=False)
    lib.tube(l11, gl(0, 0, -2.29), gl(0, 0, -2.305), 0.038, m.black, seg=12)
    l11.finish(30.0, origin=gp, box_uv=0.6)

    f32 = lib.Part("Gun_f32")
    mantlet(f32)
    lib.tube(f32, gl(0, 0, -0.32), gl(0, 0, -0.9), 0.15, m.cast, 0.125, seg=26)
    lib.tube(f32, gl(0, 0, -0.9), gl(0, 0, -0.95), 0.125, m.cast, 0.07, seg=26)
    lib.tube(f32, gl(0, 0, -0.95), gl(0, 0, -2.36), 0.058, m.paint, 0.052, seg=14, caps=False)
    lib.tube(f32, gl(0, 0, -2.35), gl(0, 0, -2.365), 0.038, m.black, seg=12)
    f32.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 8, "hole_r": 0.1, "hole_at": 0.63, "rubber": False, "tyre_w": 0.15, "gap": 0.14, "hub": 0.36, "hub_out": 1.15, "nuts": 8, "dish": 0.3},
            sprocket_kw={"teeth": 16, "holes": 8, "hole_r": 0.11, "hub": 0.4, "hub_out": 0.12}, idler_kw={"spokes": 8, "rim_w": 0.045}, horn="alt")
    tl.stowage(m, ROOF, 1.5, 0.9, False)
    lk = lib.Part("Opt_links")
    for k in range(3):
        lib.box(lk, (-0.6 + k * 0.6, 1.185, -2.9), (0.56, 0.04, 0.15), m.track, -0.34)
        for d in (-0.05, 0.0, 0.05):
            lib.box(lk, (-0.6 + k * 0.6, 1.21 + d * 0.35, -2.9 + d), (0.54, 0.025, 0.018), m.track, -0.34)
    lk.finish(30.0)


if __name__ == "__main__":
    tl.run(build, "kv1")
