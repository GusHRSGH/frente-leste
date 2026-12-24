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
SUP = 1.1                        # superstructure half width; the track guards show outside it
LOW = 0.96                        # lower hull half width (between the tracks)
FEN_Y = 1.09                    # fender / sponson floor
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
    for s in (-1, 1):
        tl.fender(h, m, s, SUP - 0.02, 1.485, FEN_Y, -2.05, 2.35, front=0.52, rear=0.26)
        tl.seam(h, m, (s * SUP, FEN_Y, FRONT_Z), (s * SUP, ROOF, FRONT_Z + 0.06), 0.011)
        tl.seam(h, m, (s * SUP, ROOF, FRONT_Z + 0.06), (s * SUP, ROOF, 0.55))
    # Bolted joint of superstructure and hull, brake access hatches on the glacis.
    tl.rivets(h, m, (-SUP + 0.06, FEN_Y + 0.07, FRONT_Z + 0.005), (SUP - 0.06, FEN_Y + 0.07, FRONT_Z + 0.005), 13, 0.014, (0, 0, -1))
    for s in (-1, 1):
        tl.rivets(h, m, (s * SUP, FEN_Y + 0.05, -1.85), (s * SUP, FEN_Y + 0.05, 2.2), 24, 0.013, (s, 0, 0))
        tl.rivets(h, m, (s * LOW, 0.95, -2.2), (s * LOW, 0.95, 2.3), 18, 0.013, (s, 0, 0))
        def gla(x, t, o):
            return (x, 0.9 + 0.19 * t + o * 0.8, -2.62 + 0.3 * t - o * 0.55)
        lib.hull(h, [gla(s * 0.5 + sx * a, t, o) for sx in (-1, 1) for a, t, o in ((0.33, 0.02, 0.0), (0.33, 0.98, 0.0), (0.32, 0.05, 0.03), (0.32, 0.95, 0.03))], m.paint)
        for sx in (-0.2, 0.2):
            lib.tube(h, (s * 0.5 + sx - 0.05, 1.12, -2.3), (s * 0.5 + sx + 0.05, 1.12, -2.3), 0.022, m.steel, seg=10)
    # Driver's visor (Fahrersehklappe 50) left, hull MG ball mount (Kugelblende 50) right.
    fz = FRONT_Z + 0.03
    tl.visor(h, m, (-0.5, 1.42, fz - 0.02), 0.42, 0.19)
    for dx in (-0.06, 0.06):
        lib.tube(h, (-0.5 + dx, 1.575, fz + 0.02), (-0.5 + dx, 1.575, fz - 0.03), 0.022, m.cast, seg=12)
        lib.tube(h, (-0.5 + dx, 1.575, fz - 0.028), (-0.5 + dx, 1.575, fz - 0.034), 0.012, m.black, seg=10)
    tl.ball_mg(h, m, (0.5, 1.4, fz - 0.04), r=0.12, length=0.36)
    for s in (-1, 1):
        tl.side_visor(h, m, (s * (SUP + 0.005), 1.42, -1.62), s, 0.3, 0.15)
    # Escape hatches in the hull sides (two-piece), between the 2nd and 3rd wheels.
    for s in (-1, 1):
        for z in (-0.62, -0.28):
            lib.box(h, (s * (SUP + 0.01), 1.36, z), (0.03, 0.4, 0.31), m.paint)
            lib.tube(h, (s * (SUP + 0.02), 1.36, z + 0.08), (s * (SUP + 0.045), 1.36, z + 0.08), 0.025, m.steel, seg=10)
            for dy in (-0.13, 0.13):
                lib.tube(h, (s * (SUP + 0.025), 1.36 + dy - 0.04, z - 0.15 * (1 if z < -0.4 else -1)), (s * (SUP + 0.025), 1.36 + dy + 0.04, z - 0.15 * (1 if z < -0.4 else -1)), 0.02, m.steel, seg=8)
    # Engine deck: two big access hatches, side intake grilles, the cooling louvres at the rear.
    dk = ROOF + 0.005
    for s in (-1, 1):
        lib.box(h, (s * 0.42, dk - 0.012 - 0.05, 1.25), (0.74, 0.03, 0.9), m.paint)
        lib.box(h, (s * 0.42, dk - 0.04, 0.84), (0.12, 0.03, 0.05), m.steel)
        lib.box(h, (s * 0.93, dk - 0.035, 1.4), (0.24, 0.02, 1.1), m.black)
        for k in range(7):
            lib.box(h, (s * 0.93, dk - 0.03, 0.92 + k * 0.155), (0.24, 0.03, 0.03), m.paint, 0.5)
    # Rear: transverse silencer, smoke candle rack, tow shackles, tail light.
    lib.lathe(h, [(0.0, -0.79), (0.09, -0.78), (0.135, -0.74), (0.14, -0.6), (0.14, 0.6), (0.135, 0.74), (0.09, 0.78), (0.0, 0.79)], (0, 0.92, 2.58), m.steel, seg=24)
    for x in (-0.45, 0.45):
        lib.lathe(h, [(0.139, x - 0.02), (0.147, x - 0.02), (0.147, x + 0.02), (0.139, x + 0.02)], (0, 0.92, 2.58), m.paint, seg=24)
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
        tl.headlight(h, m, (s * 1.27, FEN_Y + 0.19, -2.0), r=0.08)
    tl.notek(h, m, (-1.1, FEN_Y + 0.13, -2.08))
    # Antenna on the right with its folding trough, tools on both guards, tow cables, spare road wheel hub.
    tl.antenna(h, m, (1.16, FEN_Y + 0.42, 0.55), 1.9)
    lib.box(h, (1.17, FEN_Y + 0.22, 0.55), (0.06, 0.44, 0.08), m.steel)
    lib.box(h, (1.2, FEN_Y + 0.035, 1.35), (0.07, 0.07, 1.5), m.wood)
    tl.tools_on_fender(h, m, -1.3, FEN_Y + 0.01, 0.55, -1)
    lib.tube(h, (1.42, FEN_Y + 0.04, -1.5), (1.42, FEN_Y + 0.04, -0.2), 0.016, m.steel, seg=8)
    tl.clamps(h, m, [(1.42, FEN_Y + 0.03, -1.3), (1.42, FEN_Y + 0.03, -0.4)])
    tl.jack(h, m, (1.38, FEN_Y + 0.2, 1.35))
    lib.box(h, (1.38, FEN_Y + 0.07, 0.75), (0.17, 0.12, 0.2), m.wood)
    tl.extinguisher(h, m, (-1.36, FEN_Y + 0.075, -0.75))
    lib.box(h, (-1.3, FEN_Y + 0.11, -1.35), (0.28, 0.2, 0.5), m.paint)
    lib.box(h, (-1.3, FEN_Y + 0.215, -1.35), (0.3, 0.02, 0.52), m.paint)
    lib.box(h, (1.3, FEN_Y + 0.1, 0.12), (0.3, 0.18, 0.55), m.paint)
    lib.box(h, (1.3, FEN_Y + 0.195, 0.12), (0.32, 0.02, 0.57), m.paint)
    tl.tow_cable(h, m, (SUP + 0.02, 1.6, -1.35), (SUP + 0.02, 1.6, 1.9))
    tl.tow_cable(h, m, (-(SUP + 0.02), 1.6, -1.35), (-(SUP + 0.02), 1.6, 1.9))
    h.finish(30.0, box_uv=0.6)

    # Ausf. H: 30 mm plates bolted on the superstructure front and the bow.
    v = lib.Part("Var_h")
    lib.box(v, (0.0, 1.4, FRONT_Z + 0.005), (2.12, 0.46, 0.04), m.paint)
    tl.visor(v, m, (-0.5, 1.42, FRONT_Z - 0.02), 0.42, 0.19)
    tl.ball_mg(v, m, (0.5, 1.4, FRONT_Z - 0.05), r=0.12, length=0.36)
    tl.bolts(v, m, (0.0, 1.4, FRONT_Z - 0.015), (1.98, 0.38), (0, 0, -1), 8, 2)
    bow = (0.0, 0.86, -2.66)
    lib.box(v, bow, (1.95, 0.2, 0.03), m.paint)
    tl.bolts(v, m, add(bow, (0, 0, -0.02)), (1.8, 0.12), (0, 0, -1), 6, 2)
    v.finish(30.0, box_uv=0.6)

    # ---------------------------------------------------------------- turret
    t = lib.Part("Turret")
    top = TB - TH * TSL
    tl.shell(t, TP, [(0.0, tl.outline([(0.6, -0.86), (TB - 0.03, -0.52), (TB, 0.55), (0.62, 0.95), (0.3, 1.0)], 0.16, 5)),
                     (TH, tl.outline([(0.46, -0.72), (top - 0.02, -0.42), (top, 0.42), (0.42, 0.8), (0.24, 0.84)], 0.13, 5))], m.paint)
    lib.lathe_y(t, [(0.0, -0.01), (0.84, -0.01), (0.84, 0.03), (0.0, 0.03)], T(0, 0, 0), m.steel, seg=48)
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
        tl.visor(t, m, T(s * 0.52, 0.42, -0.755), 0.15, 0.1)
    # Commander's cupola at the rear, cut into the rear plate.
    cz = 0.62
    tl.cupola(t, m, TP, (0.0, TH, cz), 0.29, 0.215)
    lib.box(t, T(0.0, TH + 0.215, cz), (0.44, 0.01, 0.44), m.black)
    # Roof: signal port, ventilator, lifting eyes; the rear stowage rail.
    lib.tube(t, T(0.28, TH, -0.2), T(0.28, TH + 0.06, -0.2), 0.07, m.paint, seg=12)
    lib.box(t, T(-0.25, TH + 0.02, -0.3), (0.22, 0.04, 0.22), m.paint)
    for s in (-1, 1):
        lib.path_tube(t, [T(s * 0.4, TH, 0.02), T(s * 0.4, TH + 0.055, 0.04), T(s * 0.4, TH + 0.055, 0.12), T(s * 0.4, TH, 0.14)], 0.014, m.steel, seg=8)
        lib.path_tube(t, [T(s * 0.36, TH, -0.6), T(s * 0.36, TH + 0.055, -0.58), T(s * 0.36, TH + 0.055, -0.5), T(s * 0.36, TH, -0.48)], 0.014, m.steel, seg=8)
        tl.rivets(t, m, T(s * 0.44, TH - 0.003, -0.4), T(s * 0.44, TH - 0.003, 0.3), 6, 0.012, (0, 1, 0))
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
    lib.lathe(g5, [(0.0, -0.32), (0.22, -0.32), (0.24, -0.29), (0.24, 0.29), (0.22, 0.32), (0.0, 0.32)], gp, m.cast, seg=18)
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
    lib.lathe(g3, [(0.0, -0.38), (0.27, -0.38), (0.29, -0.35), (0.29, 0.35), (0.27, 0.38), (0.0, 0.38)], gp, m.cast, seg=20)
    lib.tube(g3, gl(0, 0, -0.2), gl(0, 0, -0.42), 0.06, m.paint, 0.055, seg=12)
    lib.tube(g3, gl(0, 0, -0.42), gl(0, 0, -1.7), 0.034, m.paint, 0.031, seg=12, caps=False)
    lib.tube(g3, gl(0, 0, -1.69), gl(0, 0, -1.705), 0.02, m.black, seg=10)
    for x in (0.17, 0.26):
        lib.tube(g3, gl(x, 0.0, -0.22), gl(x, 0.0, -0.38), 0.03, m.steel, seg=8)
        lib.tube(g3, gl(x, 0.0, -0.37), gl(x, 0.0, -0.385), 0.012, m.black, seg=8)
    lib.box(g3, gl(-0.17, 0.05, -0.27), (0.06, 0.06, 0.02), m.black)
    g3.finish(30.0, origin=gp, box_uv=0.6)

    # ---------------------------------------------------------------- running gear and stowage
    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.1, "gap": 0.09, "hub": 0.42, "nuts": 10, "rim_nuts": 8, "dish": 0.1}, sprocket_kw={"teeth": 21, "holes": 8, "hole_r": 0.12},
            idler_kw={"spokes": 8, "open_": True}, horn=G["horn"])
    tl.stowage(m, ROOF - 0.05, 1.45, 0.9, True, 2.3)
    lk = lib.Part("Opt_links")
    for k in range(4):
        c = (-0.6 + k * 0.4, 0.82, -2.63)
        lib.box(lk, c, (0.38, 0.12, 0.035), m.track)
        lib.box(lk, tl.add(c, (0, 0, -0.02)), (0.36, 0.02, 0.03), m.track)
    lib.box(lk, (0.0, 0.89, -2.65), (1.7, 0.02, 0.02), m.steel)
    lk.finish(30.0)
    wh = lib.Part("Opt_wheel")
    lib.lathe_y(wh, [(0.21, 0.0), (0.26, 0.01), (0.26, 0.1), (0.21, 0.11)], (-0.6, ROOF - 0.08, 1.9), m.rubber, seg=30)
    lib.lathe_y(wh, [(0.21, 0.0), (0.21, 0.1), (0.18, 0.1), (0.17, 0.05), (0.12, 0.06), (0.1, 0.11), (0.0, 0.12)], (-0.6, ROOF - 0.08, 1.9), m.paint, seg=30)
    wh.finish(40.0)


if __name__ == "__main__":
    tl.run(build, "pz3")
