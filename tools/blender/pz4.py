"""Panzer IV Ausf. E (stepped front, bolted 30 mm plates) and Ausf. F (straight 50 mm front), 1941,
both with the 7.5 cm KwK 37 L/24. Reference: docs/modelos/pz4.md. Conventions as t34.py / tank_lib.py.

blender -b --factory-startup -P tools/blender/pz4.py -- assets/models/vehicles/pz4.glb
"""
import math
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
import tank_lib as tl  # noqa: E402
from tank_lib import add  # noqa: E402

D = tl.vdef("pz4")
G = D["gear"]
TP = D["turret"]["pos"]
GUN = (0.0, 0.34, -0.74)
SUP = 1.16
LOW = 0.97
FEN_Y = 1.14
ROOF = D["hull_height"]
FRONT_Z = -1.9          # driver's plate
TSL = math.tan(math.radians(25))
TB = 0.92
TH = 0.68


def T(x, y, z):
    return (TP[0] + x, TP[1] + y, TP[2] + z)


def tside(s, y, z, off=0.0):
    return T(s * (TB - y * TSL + off), y, z)


def build():
    m = tl.Mats(tl.GERMAN_GREY, seed=4)

    # ---------------------------------------------------------------- hull
    h = lib.Part("Hull")
    lib.prism(h, LOW, [(0.4, -2.3), (0.78, -2.86), (1.05, -2.9), (FEN_Y + 0.02, -2.86), (FEN_Y, 2.62),
                       (0.7, 2.72), (0.4, 2.45)], m.paint)
    # Glacis over the transmission, with its two brake access hatches.
    lib.prism(h, SUP, [(FEN_Y - 0.02, -2.88), (1.27, FRONT_Z + 0.25), (1.27, FRONT_Z + 0.3), (FEN_Y - 0.02, FRONT_Z + 0.3)], m.paint)
    for s in (-1, 1):
        lib.box(h, (s * 0.5, 1.18, -2.4), (0.62, 0.03, 0.55), m.paint, -0.15)
        lib.box(h, (s * 0.5, 1.21, -2.3), (0.08, 0.04, 0.05), m.steel)
    # Superstructure (from the radio operator's recessed plate back), the raised turret roof, the engine deck.
    lib.prism(h, SUP, [(FEN_Y, FRONT_Z + 0.28), (ROOF, FRONT_Z + 0.3), (ROOF, 0.95), (ROOF - 0.08, 1.05),
                       (ROOF - 0.08, 2.5), (FEN_Y, 2.62)], m.paint)
    for s in (-1, 1):
        tl.fender(h, m, s, SUP - 0.02, 1.43, FEN_Y, -2.45, 2.6, front=0.5, rear=0.28)
        tl.side_visor(h, m, (s * (SUP + 0.005), 1.5, -1.3), s, 0.3, 0.15)
        tl.seam(h, m, (s * SUP, FEN_Y, FRONT_Z + 0.28), (s * SUP, ROOF, FRONT_Z + 0.3), 0.011)
        tl.seam(h, m, (s * SUP, ROOF, FRONT_Z + 0.3), (s * SUP, ROOF, 0.95))
        tl.rivets(h, m, (s * SUP, FEN_Y + 0.05, -1.55), (s * SUP, FEN_Y + 0.05, 1.3), 18, 0.013, (s, 0, 0))
        tl.rivets(h, m, (s * LOW, 1.0, -2.6), (s * LOW, 1.0, 2.5), 20, 0.013, (s, 0, 0))
    # Leaf-spring bogie housings above each pair of road wheels.
    for s in (-1, 1):
        for k in range(4):
            z = (G["wheels_z"][2 * k] + G["wheels_z"][2 * k + 1]) / 2
            lib.hull(h, [(s * x, y, z + sz * d) for sz in (-1, 1) for x, y, d in ((LOW - 0.02, 0.68, 0.16), (LOW + 0.09, 0.62, 0.13), (LOW - 0.02, 0.4, 0.24), (LOW + 0.09, 0.42, 0.2))], m.cast)
            lib.tube(h, (s * (LOW + 0.02), 0.44, z), (s * (LOW + 0.12), 0.44, z), 0.07, m.cast, seg=16)
            for n in range(5):   # quarter-elliptic leaf spring
                lib.box(h, (s * (LOW + 0.07), 0.36 - n * 0.014, z - 0.02 * n), (0.075, 0.012, 0.56 - n * 0.09), m.steel)
            for d in (-0.24, 0.24):
                lib.hull(h, [(s * x, yy, z + zz) for x in (LOW + 0.03, LOW + 0.09) for yy, zz in ((0.47, d * 0.2), (0.4, d * 0.2), (0.32, d * 1.05), (0.25, d * 1.05))], m.cast)
            lib.box(h, (s * (LOW + 0.05), 0.69, z), (0.09, 0.05, 0.12), m.rubber)
    # Engine deck: two hatches, the cooling air louvres on both rear sides.
    dk = ROOF - 0.075
    for s in (-1, 1):
        lib.box(h, (s * 0.45, dk, 1.55), (0.72, 0.03, 0.85), m.paint)
        lib.box(h, (s * 0.45, dk + 0.02, 1.15), (0.1, 0.03, 0.05), m.steel)
        lib.box(h, (s * (SUP + 0.05), 1.41, 1.85), (0.12, 0.44, 0.9), m.paint)
        for k in range(6):
            lib.box(h, (s * (SUP + 0.108), 1.25 + k * 0.06, 1.85), (0.012, 0.032, 0.82), m.black)
            lib.box(h, (s * (SUP + 0.115), 1.275 + k * 0.06, 1.85), (0.02, 0.012, 0.84), m.paint)
    # Rear: the big silencer on the left, the generator exhaust on the right, smoke candles.
    lib.lathe(h, [(0.0, -0.56), (0.1, -0.55), (0.155, -0.5), (0.16, 0.0), (0.155, 0.5), (0.1, 0.55), (0.0, 0.56)], (-0.3, 0.95, 2.86), m.steel, seg=24)
    for x in (-0.62, 0.02):
        lib.lathe(h, [(0.159, x - 0.02), (0.168, x - 0.02), (0.168, x + 0.02), (0.159, x + 0.02)], (0.0, 0.95, 2.86), m.paint, seg=24)
    lib.tube(h, (-0.3, 0.95, 2.86), (-0.3, 1.25, 2.95), 0.05, m.steel, seg=8)
    lib.tube(h, (0.6, 0.95, 2.82), (0.6, 1.05, 2.82), 0.06, m.steel, seg=8)
    lib.box(h, (0.55, 1.25, 2.68), (0.55, 0.12, 0.14), m.paint)
    for k in range(5):
        lib.tube(h, (0.33 + k * 0.11, 1.3, 2.68), (0.33 + k * 0.11, 1.38, 2.68), 0.04, m.paint, seg=8)
    for s in (-1, 1):
        tl.shackle(h, m, (s * 0.62, 0.58, 2.7))
        tl.shackle(h, m, (s * 0.62, 0.62, -2.9))
        tl.headlight(h, m, (s * 1.27, FEN_Y + 0.19, -2.4), r=0.08)
    tl.notek(h, m, (-1.12, FEN_Y + 0.13, -2.45))
    lib.box(h, (-0.9, 1.4, 2.63), (0.1, 0.06, 0.04), m.black)
    tl.antenna(h, m, (1.25, FEN_Y + 0.4, 0.75), 1.9)
    lib.box(h, (1.25, FEN_Y + 0.2, 0.75), (0.06, 0.42, 0.08), m.steel)
    lib.box(h, (1.24, FEN_Y + 0.035, -0.1), (0.07, 0.07, 1.5), m.wood)
    tl.tools_on_fender(h, m, -1.3, FEN_Y + 0.01, 0.1, -1)
    lib.tube(h, (1.36, FEN_Y + 0.04, -1.9), (1.36, FEN_Y + 0.04, -0.6), 0.016, m.steel, seg=8)
    tl.clamps(h, m, [(1.36, FEN_Y + 0.03, -1.7), (1.36, FEN_Y + 0.03, -0.8)])
    tl.jack(h, m, (1.36, FEN_Y + 0.2, 0.35))
    tl.extinguisher(h, m, (-1.34, FEN_Y + 0.075, -1.6))
    tl.tow_cable(h, m, (-(SUP + 0.02), 1.68, -1.2), (-(SUP + 0.02), 1.68, 1.25))
    h.finish(30.0, box_uv=0.6)

    # Ausf. E: the driver's plate stands forward of the radio operator's (ball MG in the recess),
    # with 30 mm plates bolted on the front and the bow.
    e = lib.Part("Var_e")
    lib.prism(e, SUP / 2, [(FEN_Y, FRONT_Z), (ROOF, FRONT_Z + 0.02), (ROOF, FRONT_Z + 0.32), (FEN_Y, FRONT_Z + 0.32)], m.paint, -SUP / 2)
    lib.box(e, (-SUP / 2, 1.44, FRONT_Z - 0.03), (SUP - 0.04, 0.6, 0.03), m.paint)
    tl.bolts(e, m, (-SUP / 2, 1.44, FRONT_Z - 0.045), (SUP - 0.2, 0.48), (0, 0, -1), 4, 3)
    tl.visor(e, m, (-0.52, 1.5, FRONT_Z - 0.05), 0.42, 0.18)
    tl.ball_mg(e, m, (0.5, 1.45, FRONT_Z + 0.26), r=0.12, length=0.3)
    lib.box(e, (0.0, 0.92, -2.93), (1.95, 0.22, 0.03), m.paint)
    tl.bolts(e, m, (0.0, 0.92, -2.95), (1.8, 0.14), (0, 0, -1), 6, 2)
    e.finish(30.0, box_uv=0.6)

    f = lib.Part("Var_f")
    lib.prism(f, SUP, [(FEN_Y, FRONT_Z), (ROOF, FRONT_Z + 0.02), (ROOF, FRONT_Z + 0.32), (FEN_Y, FRONT_Z + 0.32)], m.paint)
    tl.visor(f, m, (-0.52, 1.5, FRONT_Z - 0.005), 0.42, 0.18)
    tl.ball_mg(f, m, (0.5, 1.45, FRONT_Z - 0.04), r=0.13, length=0.3)
    f.finish(30.0, box_uv=0.6)

    # ---------------------------------------------------------------- turret
    t = lib.Part("Turret")
    top = TB - TH * TSL
    tl.shell(t, TP, [(0.0, tl.outline([(0.6, -0.88), (TB - 0.03, -0.54), (TB, 0.55), (0.66, 0.96), (0.3, 1.02)], 0.16, 5)),
                     (TH, tl.outline([(0.48, -0.76), (top - 0.02, -0.44), (top, 0.44), (0.44, 0.82), (0.25, 0.86)], 0.13, 5))], m.paint)
    lib.lathe_y(t, [(0.0, -0.01), (0.9, -0.01), (0.9, 0.03), (0.0, 0.03)], T(0, 0, 0), m.steel, seg=48)
    for s in (-1, 1):
        for z0, z1 in ((-0.4, -0.12), (-0.11, 0.17)):
            q = [tside(s, y, z, off) for y in (0.12, 0.56) for z in (z0, z1) for off in (0.0, 0.025)]
            lib.hull(t, q, m.paint)
            lib.box(t, tside(s, 0.4, (z0 + z1) / 2, 0.035), (0.03, 0.1, 0.14), m.paint)
            lib.box(t, tside(s, 0.4, (z0 + z1) / 2, 0.055), (0.01, 0.02, 0.1), m.black)
        lib.tube(t, tside(s, 0.22, 0.64, -0.01), tside(s, 0.22, 0.64, 0.035), 0.045, m.paint, seg=10)
        tl.visor(t, m, T(s * 0.53, 0.44, -0.785), 0.15, 0.1)
    cz = 0.66
    tl.cupola(t, m, TP, (0.0, TH, cz), 0.3, 0.215)
    lib.box(t, T(0.0, TH + 0.215, cz), (0.44, 0.01, 0.44), m.black)
    lib.tube(t, T(0.3, TH, -0.3), T(0.3, TH + 0.08, -0.3), 0.11, m.paint, 0.09, seg=14)   # ventilator
    lib.tube(t, T(-0.3, TH, -0.15), T(-0.3, TH + 0.06, -0.15), 0.06, m.paint, seg=12)       # signal port
    for s in (-1, 1):
        lib.path_tube(t, [T(s * 0.45, TH, 0.1), T(s * 0.45, TH + 0.06, 0.15), T(s * 0.45, TH, 0.2)], 0.013, m.steel, seg=6)
    t.finish(30.0, origin=T(0, 0, 0), box_uv=0.6)

    bin_ = lib.Part("TOpt_bin")
    lib.box(bin_, T(0.0, 0.32, 1.2), (1.25, 0.44, 0.42), m.paint)
    lib.box(bin_, T(0.0, 0.55, 1.2), (1.27, 0.03, 0.44), m.paint)
    bin_.finish(30.0, box_uv=0.6)

    hatch = lib.Part("Hatch")
    hinge = T(0.0, TH + 0.22, cz + 0.25)
    lib.lathe_y(hatch, [(0.0, TH + 0.22), (0.24, TH + 0.22), (0.24, TH + 0.25), (0.21, TH + 0.265), (0.0, TH + 0.265)],
                T(0, 0, cz), m.paint, seg=20)
    lib.box(hatch, T(0.0, TH + 0.27, cz), (0.02, 0.012, 0.42), m.steel)
    hatch.finish(30.0, origin=hinge, box_uv=0.6)

    gp = T(*GUN)

    def gl(x, y, z):
        return (gp[0] + x, gp[1] + y, gp[2] + z)

    g = lib.Part("Gun_kwk37")
    lib.lathe(g, [(0.0, -0.33), (0.23, -0.33), (0.25, -0.3), (0.25, 0.3), (0.23, 0.33), (0.0, 0.33)], gp, m.cast, seg=18)
    lib.hull(g, [gl(sx * 0.36, sy * 0.24, z) for sx in (-1, 1) for sy in (-1, 1) for z in (-0.06, -0.2)]
             + [gl(sx * 0.3, sy * 0.19, -0.25) for sx in (-1, 1) for sy in (-1, 1)], m.paint)
    lib.tube(g, gl(0, 0, -0.25), gl(0, 0, -0.62), 0.115, m.paint, 0.11, seg=16)
    lib.tube(g, gl(0, 0, -0.62), gl(0, 0, -1.72), 0.078, m.paint, 0.074, seg=16, caps=False)
    lib.tube(g, gl(0, 0, -1.65), gl(0, 0, -1.73), 0.085, m.paint, seg=16)
    lib.tube(g, gl(0, 0, -1.72), gl(0, 0, -1.735), 0.038, m.black, seg=12)
    lib.tube(g, gl(0.22, -0.02, -0.2), gl(0.22, -0.02, -0.35), 0.03, m.steel, seg=8)
    lib.tube(g, gl(0.22, -0.02, -0.34), gl(0.22, -0.02, -0.355), 0.012, m.black, seg=8)
    lib.box(g, gl(-0.21, 0.06, -0.255), (0.06, 0.06, 0.02), m.black)
    g.finish(30.0, origin=gp, box_uv=0.6)

    # ---------------------------------------------------------------- running gear and stowage
    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.1, "gap": 0.08, "hub": 0.4, "hub_out": 1.3, "nuts": 8, "rim_nuts": 8, "dish": 0.05},
            sprocket_kw={"teeth": 20, "holes": 6, "hole_r": 0.15}, idler_kw={"spokes": 7, "open_": True}, horn=G["horn"])
    tl.stowage(m, ROOF - 0.12, 1.75, 1.0, True)
    lk = lib.Part("Opt_links")
    for k in range(4):
        lib.box(lk, (-0.6 + k * 0.4, 1.2, -2.7), (0.36, 0.035, 0.12), m.track, -0.17)
        lib.box(lk, (-0.6 + k * 0.4, 1.225, -2.7), (0.35, 0.03, 0.02), m.track, -0.17)
    lk.finish(30.0)
    sw = lib.Part("Opt_wheels")
    for z in (-1.15, -0.66):
        lib.lathe(sw, [(0.19, -0.05), (0.235, -0.04), (0.235, 0.04), (0.19, 0.05)], (-1.3, FEN_Y + 0.245, z), m.rubber, seg=30)
        lib.lathe(sw, [(0.0, -0.06), (0.08, -0.06), (0.1, -0.01), (0.17, -0.015), (0.19, -0.05), (0.19, 0.05), (0.0, 0.05)], (-1.3, FEN_Y + 0.245, z), m.paint, seg=30)
    sw.finish(40.0)


if __name__ == "__main__":
    tl.run(build, "pz4")
