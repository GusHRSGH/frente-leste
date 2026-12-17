"""Panzer III Ausf. H (5 cm KwK 38, bolted 30 mm plates) and Ausf. F (3.7 cm KwK 36), 1941.
Reference: docs/modelos/pz3.md. Conventions as t34.py / tank_lib.py.

blender -b --factory-startup -P tools/blender/pz3.py -- assets/models/vehicles/pz3.glb
"""
import math
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
import tank_lib as tl  # noqa: E402
from tank_lib import add  # noqa: E402

D = tl.vdef("pz3")
G = D["gear"]
TP = D["turret"]["pos"]
GUN = (0.0, 0.33, -0.72)        # trunnions, turret-local
SUP = 1.3                        # superstructure half width (over the tracks)
LOW = 1.0                        # lower hull half width (between the tracks)
FEN_Y = 1.035                    # fender / sponson floor
ROOF = D["hull_height"]
FRONT_Z = -1.95                  # superstructure front plate
TSL = math.tan(math.radians(25))  # turret side slope
TB = 0.85                        # turret half width at the ring
TH = 0.66                        # turret roof


def T(x, y, z):
    return (TP[0] + x, TP[1] + y, TP[2] + z)


def tside(s, y, z, off=0.0):
    """A point on the turret's sloped side s (-1 left, +1 right)."""
    return T(s * (TB - y * TSL + off), y, z)


def build():
    m = tl.Mats(tl.GERMAN_GREY, seed=3)

    # ---------------------------------------------------------------- hull
    h = lib.Part("Hull")
    # Lower hull between the tracks: the bow (two plates) and the rear.
    lib.prism(h, LOW, [(0.385, -2.12), (0.8, -2.62), (0.9, -2.62), (FEN_Y, -2.36), (FEN_Y, 2.42),
                       (0.62, 2.5), (0.385, 2.26)], m.paint)
    # Short sloped plate from the bow to the superstructure front.
    lib.prism(h, LOW, [(FEN_Y - 0.02, -2.38), (FEN_Y + 0.12, FRONT_Z - 0.02), (FEN_Y - 0.02, FRONT_Z)], m.paint)
    # Superstructure over the tracks: front plate, roof, engine deck falling to the rear.
    lib.prism(h, SUP, [(FEN_Y, FRONT_Z), (ROOF, FRONT_Z + 0.06), (ROOF, 0.55), (ROOF - 0.1, 2.28), (FEN_Y, 2.3)], m.paint)
    # Fenders along the tracks, the front ones bent down over the sprockets.
    for s in (-1, 1):
        lib.box(h, (s * 1.24, FEN_Y + 0.005, 0.2), (0.5, 0.012, 4.3), m.paint)
        lib.box(h, (s * 1.24, FEN_Y - 0.08, -2.25), (0.5, 0.012, 0.38), m.paint, -0.42)
        lib.box(h, (s * 1.475, FEN_Y - 0.01, 0.2), (0.012, 0.05, 4.3), m.paint)
    # Driver's visor (Fahrersehklappe 50) left, hull MG ball mount (Kugelblende 50) right.
    fz = FRONT_Z - 0.01
    lib.box(h, (-0.5, 1.45, fz - 0.02), (0.42, 0.2, 0.06), m.paint)
    lib.box(h, (-0.5, 1.45, fz - 0.055), (0.24, 0.025, 0.01), m.black)
    for dx in (-0.08, 0.08):
        lib.tube(h, (-0.5 + dx, 1.6, fz), (-0.5 + dx, 1.6, fz - 0.02), 0.025, m.black, seg=8)
    tl.ball_mg(h, m, (0.5, 1.42, fz - 0.04), r=0.13, length=0.3)
    # Side visors of driver and radio operator on the superstructure sides.
    for s in (-1, 1):
        lib.box(h, (s * (SUP + 0.02), 1.45, -1.65), (0.05, 0.15, 0.3), m.paint)
        lib.box(h, (s * (SUP + 0.045), 1.45, -1.65), (0.01, 0.025, 0.18), m.black)
    # Escape hatches in the hull sides (two-piece), between the 2nd and 3rd wheels.
    for s in (-1, 1):
        for z in (-0.62, -0.28):
            lib.box(h, (s * (SUP + 0.012), 1.33, z), (0.025, 0.42, 0.32), m.paint)
            lib.tube(h, (s * (SUP + 0.025), 1.33, z + 0.08), (s * (SUP + 0.045), 1.33, z + 0.08), 0.02, m.steel, seg=6)
    # Engine deck: two big access hatches, side intake grilles, the cooling louvres at the rear.
    dk = ROOF + 0.005
    for s in (-1, 1):
        lib.box(h, (s * 0.42, dk - 0.012 - 0.05, 1.25), (0.74, 0.03, 0.9), m.paint)
        lib.box(h, (s * 0.42, dk - 0.04, 0.84), (0.12, 0.03, 0.05), m.steel)
        lib.box(h, (s * 1.05, dk - 0.035, 1.4), (0.36, 0.02, 1.1), m.black)
        for k in range(7):
            lib.box(h, (s * 1.05, dk - 0.03, 0.92 + k * 0.155), (0.36, 0.03, 0.03), m.paint, 0.5)
    # Rear: transverse silencer, smoke candle rack, tow shackles, tail light.
    lib.tube(h, (-0.78, 0.92, 2.58), (0.78, 0.92, 2.58), 0.14, m.paint, seg=16)
    for s in (-1, 1):
        lib.tube(h, (s * 0.6, 0.92, 2.5), (s * 0.6, 1.2, 2.42), 0.05, m.steel, seg=8)
        lib.tube(h, (s * 0.85, 0.92, 2.58), (s * 0.95, 0.92, 2.58), 0.05, m.steel, seg=8)
    lib.box(h, (0.0, 1.15, 2.52), (0.6, 0.12, 0.14), m.paint)
    for k in range(5):
        lib.tube(h, (-0.24 + k * 0.12, 1.2, 2.52), (-0.24 + k * 0.12, 1.28, 2.52), 0.04, m.paint, seg=8)
    for s in (-1, 1):
        tl.shackle(h, m, (s * 0.6, 0.55, 2.47))
        tl.shackle(h, m, (s * 0.6, 0.62, -2.62))
    lib.box(h, (-0.85, 1.3, 2.31), (0.1, 0.06, 0.04), m.black)
    # Front fenders: headlights, Notek, width indicators.
    for s in (-1, 1):
        tl.headlight(h, m, (s * 1.22, 1.17, -2.05), r=0.08)
    tl.notek(h, m, (-1.36, 1.09, -2.15))
    # Antenna on the right, beside the turret.
    tl.antenna(h, m, (1.2, ROOF, -0.55), 2.0)
    lib.box(h, (1.39, FEN_Y + 0.06, 0.4), (0.08, 0.08, 1.9), m.wood)
    # Tools along the fenders: shovel, pick, crowbar; jack and extinguisher; tow cables.
    tl.tools_on_fender(h, m, -1.39, FEN_Y + 0.01, 0.9, -1)
    lib.box(h, (1.42, FEN_Y + 0.04, -0.7), (0.05, 0.05, 1.3), m.steel)
    tl.jack(h, m, (1.4, FEN_Y + 0.2, 1.85))
    tl.extinguisher(h, m, (-1.42, FEN_Y + 0.07, -0.65))
    for s in (-1, 1):
        tl.tow_cable(h, m, (s * (SUP + 0.03), 1.62, -1.6), (s * (SUP + 0.03), 1.62, 1.9))
    h.finish(30.0, box_uv=0.6)

    # Ausf. H: 30 mm plates bolted on the superstructure front and the bow.
    v = lib.Part("Var_h")
    lib.box(v, (0.0, 1.38, FRONT_Z - 0.035), (2.5, 0.62, 0.03), m.paint)
    lib.box(v, (-0.5, 1.45, FRONT_Z - 0.06), (0.4, 0.18, 0.04), m.paint)
    tl.bolts(v, m, (0.0, 1.38, FRONT_Z - 0.05), (2.3, 0.5), (0, 0, -1), 7, 3)
    bow = (0.0, 0.86, -2.66)
    lib.box(v, bow, (1.95, 0.2, 0.03), m.paint)
    tl.bolts(v, m, add(bow, (0, 0, -0.02)), (1.8, 0.12), (0, 0, -1), 6, 2)
    v.finish(30.0, box_uv=0.6)

    # ---------------------------------------------------------------- turret
    t = lib.Part("Turret")
    pts = []
    for s in (-1, 1):
        pts += [T(s * 0.62, 0.0, -0.84), T(s * TB, 0.0, -0.5), T(s * TB, 0.0, 0.78), T(s * 0.66, 0.0, 0.95),
                T(s * 0.46, TH, -0.7), T(s * (TB - TH * TSL), TH, -0.42),
                T(s * (TB - TH * TSL), TH, 0.64), T(s * 0.48, TH, 0.8)]
    lib.hull(t, pts, m.paint)
    # Side hatches (two halves) with vision blocks, pistol ports at the rear corners.
    for s in (-1, 1):
        for z0, z1 in ((-0.38, -0.12), (-0.11, 0.15)):
            q = [tside(s, y, z, off) for y in (0.12, 0.52) for z in (z0, z1) for off in (0.0, 0.025)]
            lib.hull(t, q, m.paint)
            c = tside(s, 0.38, (z0 + z1) / 2, 0.035)
            lib.box(t, c, (0.03, 0.1, 0.14), m.paint)
            lib.box(t, tside(s, 0.38, (z0 + z1) / 2, 0.055), (0.01, 0.02, 0.1), m.black)
        lib.tube(t, tside(s, 0.22, 0.7, -0.01), tside(s, 0.22, 0.7, 0.035), 0.045, m.paint, seg=10)
        # Visors either side of the mantlet.
        lib.box(t, T(s * 0.5, 0.42, -0.75), (0.16, 0.1, 0.05), m.paint)
        lib.box(t, T(s * 0.5, 0.42, -0.78), (0.1, 0.018, 0.01), m.black)
    # Commander's cupola at the rear, cut into the rear plate.
    cz = 0.62
    lib.lathe_y(t, [(0.0, 0.3), (0.27, 0.3), (0.27, TH + 0.2), (0.24, TH + 0.215), (0.0, TH + 0.215)], T(0, 0, cz), m.paint, seg=24)
    for k in range(5):
        a = -math.pi / 2 + (k - 2) * 0.9
        p = T(math.cos(a) * 0.27, TH + 0.1, cz + math.sin(a) * 0.27)
        lib.box(t, add(p, (math.cos(a) * 0.01, 0, math.sin(a) * 0.01)), (0.1, 0.035, 0.1), m.black)
    lib.box(t, T(0.0, TH + 0.215, cz), (0.44, 0.01, 0.44), m.black)
    # Roof: signal port, ventilator, lifting eyes; the rear stowage rail.
    lib.tube(t, T(0.28, TH, -0.2), T(0.28, TH + 0.06, -0.2), 0.07, m.paint, seg=12)
    lib.box(t, T(-0.25, TH + 0.02, -0.3), (0.22, 0.04, 0.22), m.paint)
    for s in (-1, 1):
        lib.path_tube(t, [T(s * 0.4, TH, 0.05), T(s * 0.4, TH + 0.06, 0.1), T(s * 0.4, TH, 0.15)], 0.013, m.steel, seg=6)
    t.finish(30.0, origin=T(0, 0, 0), box_uv=0.6)

    # The turret stowage bin many crews fitted in 1941 (shown at random).
    bin_ = lib.Part("TOpt_bin")
    lib.box(bin_, T(0.0, 0.3, 1.15), (1.1, 0.4, 0.38), m.paint)
    lib.box(bin_, T(0.0, 0.51, 1.15), (1.12, 0.03, 0.4), m.paint)
    for s in (-1, 1):
        lib.box(bin_, T(s * 0.4, 0.25, 0.94), (0.05, 0.05, 0.12), m.steel)
    bin_.finish(30.0, box_uv=0.6)

    hatch = lib.Part("Hatch")
    hinge = T(0.0, TH + 0.22, cz + 0.24)
    lib.lathe_y(hatch, [(0.0, TH + 0.22), (0.23, TH + 0.22), (0.23, TH + 0.25), (0.2, TH + 0.265), (0.0, TH + 0.265)], T(0, 0, cz), m.paint, seg=20)
    lib.box(hatch, T(0.0, TH + 0.27, cz), (0.02, 0.012, 0.4), m.steel)
    hatch.finish(30.0, origin=hinge, box_uv=0.6)

    # ---------------------------------------------------------------- guns
    gp = T(*GUN)

    def gl(x, y, z):
        return (gp[0] + x, gp[1] + y, gp[2] + z)

    g5 = lib.Part("Gun_kwk38")
    lib.lathe(g5, [(0.0, -0.32), (0.22, -0.32), (0.24, -0.29), (0.24, 0.29), (0.22, 0.32), (0.0, 0.32)], gp, m.paint, seg=18)
    lib.hull(g5, [gl(sx * 0.39, sy * 0.25, z) for sx in (-1, 1) for sy in (-1, 1) for z in (-0.05, -0.2)]
             + [gl(sx * 0.34, sy * 0.21, -0.24) for sx in (-1, 1) for sy in (-1, 1)], m.paint)
    lib.tube(g5, gl(0, 0, -0.24), gl(0, 0, -0.55), 0.075, m.paint, 0.07, seg=14)
    lib.tube(g5, gl(0, 0, -0.55), gl(0, 0, -2.2), 0.047, m.paint, 0.043, seg=14, caps=False)
    lib.tube(g5, gl(0, 0, -2.12), gl(0, 0, -2.21), 0.052, m.paint, seg=14)
    lib.tube(g5, gl(0, 0, -2.2), gl(0, 0, -2.215), 0.025, m.black, seg=10)
    lib.tube(g5, gl(0.2, 0.0, -0.2), gl(0.2, 0.0, -0.34), 0.03, m.steel, seg=8)   # coax MG34
    lib.tube(g5, gl(0.2, 0.0, -0.33), gl(0.2, 0.0, -0.345), 0.012, m.black, seg=8)
    lib.box(g5, gl(-0.2, 0.05, -0.245), (0.06, 0.06, 0.02), m.black)               # gunner's sight port
    g5.finish(30.0, origin=gp, box_uv=0.6)

    g3 = lib.Part("Gun_kwk36")
    # Internal mantlet: a curved shield with the gun and twin MG34s.
    lib.lathe(g3, [(0.0, -0.38), (0.27, -0.38), (0.29, -0.35), (0.29, 0.35), (0.27, 0.38), (0.0, 0.38)], gp, m.paint, seg=20)
    lib.tube(g3, gl(0, 0, -0.2), gl(0, 0, -0.42), 0.06, m.paint, 0.055, seg=12)
    lib.tube(g3, gl(0, 0, -0.42), gl(0, 0, -1.7), 0.034, m.paint, 0.031, seg=12, caps=False)
    lib.tube(g3, gl(0, 0, -1.69), gl(0, 0, -1.705), 0.02, m.black, seg=10)
    for x in (0.17, 0.26):
        lib.tube(g3, gl(x, 0.0, -0.22), gl(x, 0.0, -0.38), 0.03, m.steel, seg=8)
        lib.tube(g3, gl(x, 0.0, -0.37), gl(x, 0.0, -0.385), 0.012, m.black, seg=8)
    lib.box(g3, gl(-0.17, 0.05, -0.27), (0.06, 0.06, 0.02), m.black)
    g3.finish(30.0, origin=gp, box_uv=0.6)

    # ---------------------------------------------------------------- running gear and stowage
    tl.gear(m, G, wheel_kw={"holes": 8}, sprocket_kw={"teeth": 21}, idler_kw={"spokes": 8}, horn=G["horn"])
    tl.stowage(m, ROOF - 0.06, 1.45, 0.95, True)
    lk = lib.Part("Opt_links")
    for k in range(4):
        c = (-0.6 + k * 0.4, 0.98, -2.5)
        lib.box(lk, c, (0.38, 0.03, 0.12), m.track, -0.47)
    lib.box(lk, (0.0, 1.0, -2.46), (1.7, 0.02, 0.02), m.steel)
    lk.finish(30.0)
    wh = lib.Part("Opt_wheel")
    lib.lathe_y(wh, [(0.0, 0.0), (0.26, 0.0), (0.26, 0.11), (0.08, 0.13), (0.0, 0.13)], (-0.6, ROOF - 0.08, 1.9), m.rubber, seg=20)
    wh.finish(40.0)


if __name__ == "__main__":
    tl.run(build, "pz3")
