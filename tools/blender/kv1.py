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


# Hull side profile (y, z): lower nose, glacis, the driver's plate, roof, the sloped rear.
PROF = [(0.44, -2.78), (1.0, -3.22), (1.06, -3.22), (1.3, -2.55), (ROOF, -2.3), (ROOF, 2.35), (1.3, 3.05),
        (0.95, 3.1), (0.44, 2.8)]
DRV_A = math.atan2(-2.3 - -2.55, ROOF - 1.3)   # the driver's plate leans back by this


def build():
    m = tl.Mats(tl.SOVIET_4BO, seed=11)

    h = lib.Part("Hull")
    lib.prism(h, LOW, [p for p in PROF if p[0] <= 1.06 or p[0] >= ROOF - 0.01 or True], m.paint)
    lib.prism(h, UP, [(SHELF, -2.62), (1.3, -2.55), (ROOF, -2.3), (ROOF, 2.35), (1.3, 3.05), (SHELF, 3.05)], m.paint)
    # Track shelves (with the mud guards bent down at both ends).
    for s in (-1, 1):
        lib.box(h, (s * 1.37, SHELF, 0.0), (0.62, 0.025, 5.7), m.paint)
        lib.box(h, (s * 1.37, SHELF - 0.12, -3.0), (0.62, 0.02, 0.4), m.paint, -0.6)
        lib.box(h, (s * 1.37, SHELF - 0.1, 3.0), (0.62, 0.02, 0.35), m.paint, 0.55)
        lib.box(h, (s * 1.675, SHELF - 0.02, 0.0), (0.015, 0.06, 5.7), m.paint)
        # Stowage boxes on the shelves.
        for z in (-0.9, 0.3, 1.6):
            lib.box(h, (s * 1.38, SHELF + 0.17, z), (0.5, 0.32, 0.85), m.paint)
            lib.box(h, (s * 1.38, SHELF + 0.335, z), (0.52, 0.02, 0.87), m.paint)
            lib.box(h, (s * 1.635, SHELF + 0.24, z), (0.02, 0.06, 0.1), m.steel)
    # Driver's plate: visor in the middle-left, the DT ball mount on the right.
    dc = (-0.15, 1.6, -2.43)
    lib.box(h, add(dc, (0, 0, -0.03)), (0.42, 0.22, 0.08), m.paint, -DRV_A)
    lib.box(h, add(dc, (0, 0.02, -0.08)), (0.24, 0.03, 0.01), m.black, -DRV_A)
    tl.ball_mg(h, m, (0.6, 1.55, -2.47), r=0.13, length=0.32, dirv=(0, -0.1, -1.0))
    # Glacis: two headlights in guards, spare-track hooks; the nose weld and tow hooks.
    for s in (-1, 1):
        tl.headlight(h, m, (s * 0.72, 1.32, -2.75), r=0.08)
        lib.box(h, (s * 0.62, 0.72, -3.12), (0.1, 0.14, 0.24), m.steel, -0.7)
        lib.box(h, (s * 0.62, 0.62, 3.1), (0.1, 0.14, 0.2), m.steel)
    lib.tube(h, (-LOW, 1.03, -3.225), (LOW, 1.03, -3.225), 0.02, m.paint, seg=6)
    # Engine deck: centre grille and access hatch, louvres either side; the turret ring guard.
    dk = ROOF + 0.01
    lib.box(h, (0.0, dk, 1.35), (0.9, 0.025, 0.9), m.paint)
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
    lib.tube(h, (0.0, 0.95, 3.1), (0.0, 0.95, 3.13), 0.32, m.paint, seg=24)
    lib.box(h, (-0.8, 1.15, 3.07), (0.1, 0.06, 0.04), m.black)
    tl.antenna(h, m, (1.2, SHELF + 0.34, -1.7), 2.2)
    for s in (-1, 1):
        tl.tow_cable(h, m, (s * (UP + 0.02), 1.6, -1.8), (s * (UP + 0.02), 1.6, 2.1), r=0.018)
    h.finish(30.0, box_uv=0.6)

    # KV-1E: 25-35 mm screens bolted on the hull front and sides.
    sc = lib.Part("Var_screens")
    for s in (-1, 1):
        lib.box(sc, (s * (UP + 0.02), 1.56, 0.0), (0.035, 0.52, 4.3), m.paint)
        tl.bolts(sc, m, (s * (UP + 0.04), 1.56, 0.0), (0.38, 4.1), (s, 0, 0), 2, 9)
    lib.box(sc, (0.0, 1.58, -2.47), (2.1, 0.5, 0.035), m.paint, -DRV_A)
    sc.finish(30.0, box_uv=0.6)

    # ---------------------------------------------------------------- turret
    t = lib.Part("Turret")
    pts = []
    for s in (-1, 1):
        top = TB - TH * TSL
        pts += [T(s * 0.85, 0.0, -0.98), T(s * TB, 0.0, -0.7), T(s * TB, 0.0, 0.9), T(s * 0.78, 0.0, 1.2),
                T(s * 0.8, TH, -0.9), T(s * top, TH, -0.62), T(s * top, TH, 0.82), T(s * 0.62, TH, 1.1)]
    lib.hull(t, pts, m.paint)
    # The ball-mounted DT in the rear plate, pistol ports, vision slots.
    tl.ball_mg(t, m, T(0.0, 0.42, 1.2), r=0.1, length=0.25, dirv=(0, 0, 1))
    for s in (-1, 1):
        lib.lathe(t, [(0.0, 0.0), (0.06, 0.0), (0.06, s * 0.035), (0.0, s * 0.035)],
                  tside(s, 0.35, 0.55, 0.0), m.paint, seg=12)
        lib.box(t, tside(s, 0.55, -0.35, 0.02), (0.04, 0.09, 0.24), m.paint)
        lib.box(t, tside(s, 0.55, -0.35, 0.042), (0.01, 0.02, 0.17), m.black)
    # Roof: periscopes (PT-K and two MK-4 style), the ventilator, lifting eyes.
    lib.box(t, T(-0.42, TH + 0.08, -0.35), (0.16, 0.18, 0.22), m.paint)
    lib.box(t, T(-0.42, TH + 0.12, -0.47), (0.12, 0.06, 0.012), m.glass)
    for x in (0.45, -0.45):
        lib.box(t, T(x, TH + 0.05, 0.2), (0.12, 0.1, 0.14), m.paint)
        lib.box(t, T(x, TH + 0.07, 0.125), (0.09, 0.04, 0.01), m.glass)
    lib.tube(t, T(0.3, TH, -0.45), T(0.3, TH + 0.07, -0.45), 0.12, m.paint, 0.09, seg=14)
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
        lib.hull(p, [gl(sx * 0.55, sy * 0.34, z) for sx in (-1, 1) for sy in (-1, 1) for z in (-0.08, -0.26)]
                 + [gl(sx * 0.48, sy * 0.28, -0.32) for sx in (-1, 1) for sy in (-1, 1)], m.paint)
        lib.tube(p, gl(0.3, 0.0, -0.3), gl(0.3, 0.0, -0.42), 0.03, m.steel, seg=8)     # coaxial DT
        lib.tube(p, gl(0.3, 0.0, -0.41), gl(0.3, 0.0, -0.425), 0.012, m.black, seg=8)
        lib.box(p, gl(-0.3, 0.08, -0.325), (0.07, 0.07, 0.02), m.black)                # sight port

    l11 = lib.Part("Gun_l11")
    mantlet(l11)
    lib.tube(l11, gl(0, 0.16, -0.32), gl(0, 0.16, -0.92), 0.11, m.paint, 0.105, seg=16)
    lib.tube(l11, gl(0, 0.16, -0.92), gl(0, 0.16, -0.98), 0.105, m.paint, 0.05, seg=16)
    lib.tube(l11, gl(0, 0, -0.32), gl(0, 0, -0.7), 0.09, m.paint, 0.08, seg=14)
    lib.tube(l11, gl(0, 0, -0.7), gl(0, 0, -2.3), 0.058, m.paint, 0.052, seg=14, caps=False)
    lib.tube(l11, gl(0, 0, -2.29), gl(0, 0, -2.305), 0.038, m.black, seg=12)
    l11.finish(30.0, origin=gp, box_uv=0.6)

    f32 = lib.Part("Gun_f32")
    mantlet(f32)
    lib.tube(f32, gl(0, 0, -0.32), gl(0, 0, -0.9), 0.13, m.paint, 0.12, seg=16)
    lib.tube(f32, gl(0, 0, -0.9), gl(0, 0, -0.95), 0.12, m.paint, 0.07, seg=16)
    lib.tube(f32, gl(0, 0, -0.95), gl(0, 0, -2.36), 0.058, m.paint, 0.052, seg=14, caps=False)
    lib.tube(f32, gl(0, 0, -2.35), gl(0, 0, -2.365), 0.038, m.black, seg=12)
    f32.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.17, "gap": 0.1}, sprocket_kw={"teeth": 16},
            idler_kw={"spokes": 6}, horn="alt")
    tl.stowage(m, ROOF, 1.5, 0.9, False)
    lk = lib.Part("Opt_links")
    for k in range(3):
        lib.box(lk, (-0.6 + k * 0.6, 1.17, -2.9), (0.56, 0.04, 0.15), m.track, -0.34)
    lk.finish(30.0)


if __name__ == "__main__":
    tl.run(build, "kv1")
