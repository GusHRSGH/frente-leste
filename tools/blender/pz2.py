"""Panzer II Ausf. C (1940-41 bolted plates on the front) and Ausf. F (flat 35 mm front), 1941,
2 cm KwK 30 and coaxial MG 34. Reference: docs/modelos/pz2.md. Conventions as t34.py / tank_lib.py.

blender -b --factory-startup -P tools/blender/pz2.py -- assets/models/vehicles/pz2.glb
"""
import math
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
import tank_lib as tl  # noqa: E402
from tank_lib import add  # noqa: E402

D = tl.vdef("pz2")
G = D["gear"]
TP = D["turret"]["pos"]
GUN = (0.0, 0.29, -0.6)
SUP = 0.92
LOW = 0.79
FEN_Y = 0.93
ROOF = D["hull_height"]
FRONT_Z = -1.55
TSL = math.tan(math.radians(20))
TB = 0.62
TH = 0.55


def T(x, y, z):
    return (TP[0] + x, TP[1] + y, TP[2] + z)


def tside(s, y, z, off=0.0):
    return T(s * (TB - y * TSL + off), y, z)


def build():
    m = tl.Mats(tl.GERMAN_GREY, seed=2)

    h = lib.Part("Hull")
    lib.prism(h, LOW, [(0.34, -1.8), (0.62, -2.3), (0.82, -2.38), (FEN_Y - 0.02, -2.3), (FEN_Y, 2.32), (0.6, 2.4), (0.34, 2.12)], m.paint)
    lib.prism(h, SUP, [(FEN_Y - 0.02, -2.32), (1.12, FRONT_Z - 0.05), (1.12, FRONT_Z), (FEN_Y - 0.02, FRONT_Z)], m.paint)
    lib.prism(h, SUP, [(FEN_Y, FRONT_Z), (ROOF, FRONT_Z + 0.08), (ROOF, 0.4), (ROOF - 0.07, 2.2), (FEN_Y, 2.32)], m.paint)
    for s in (-1, 1):
        tl.fender(h, m, s, SUP - 0.02, 1.12, FEN_Y, -1.95, 2.2, front=0.42, rear=0.24, step=0.8)
        tl.side_visor(h, m, (s * (SUP + 0.005), 1.24, -1.28), s, 0.26, 0.12)
        tl.seam(h, m, (s * SUP, FEN_Y, FRONT_Z), (s * SUP, ROOF, FRONT_Z + 0.08), 0.01)
        tl.rivets(h, m, (s * SUP, FEN_Y + 0.045, -1.4), (s * SUP, FEN_Y + 0.045, 2.1), 20, 0.012, (s, 0, 0))
        tl.rivets(h, m, (s * LOW, 0.8, -2.1), (s * LOW, 0.8, 2.2), 18, 0.012, (s, 0, 0))
        for z in G["wheels_z"]:   # quarter-elliptic springs and wheel arms
            lib.hull(h, [(s * x, y, z + dz) for x in (LOW - 0.02, LOW + 0.05) for y, dz in ((0.62, -0.05), (0.66, 0.1), (0.36, -0.07), (0.28, 0.06))], m.cast)
            for n in range(4):
                lib.box(h, (s * (LOW + 0.03), 0.64 + n * 0.013, z + 0.16 - n * 0.03), (0.06, 0.011, 0.34 - n * 0.06), m.steel)
    # Engine deck: hatch, grilles; rear: silencer, smoke candles, tow shackles.
    dk = ROOF - 0.035
    lib.box(h, (0.0, dk, 1.0), (1.1, 0.03, 0.7), m.paint)
    for s in (-1, 1):
        lib.box(h, (s * 0.7, dk - 0.01, 1.6), (0.36, 0.02, 0.9), m.black)
        for k in range(6):
            lib.box(h, (s * 0.72, dk, 1.22 + k * 0.15), (0.36, 0.03, 0.03), m.paint, 0.5)
    lib.lathe(h, [(0.0, -0.61), (0.08, -0.6), (0.118, -0.56), (0.12, 0.0), (0.118, 0.56), (0.08, 0.6), (0.0, 0.61)], (0, 0.85, 2.47), m.steel, seg=22)
    lib.tube(h, (0.45, 0.85, 2.48), (0.45, 1.05, 2.4), 0.04, m.steel, seg=8)
    lib.box(h, (-0.45, 1.05, 2.4), (0.45, 0.1, 0.12), m.paint)
    for k in range(4):
        lib.tube(h, (-0.6 + k * 0.1, 1.09, 2.4), (-0.6 + k * 0.1, 1.16, 2.4), 0.035, m.paint, seg=8)
    for s in (-1, 1):
        tl.shackle(h, m, (s * 0.5, 0.5, 2.4))
        tl.shackle(h, m, (s * 0.5, 0.55, -2.38))
        tl.headlight(h, m, (s * 1.0, FEN_Y + 0.17, -1.85), r=0.07)
    tl.notek(h, m, (-0.86, FEN_Y + 0.13, -1.9))
    lib.box(h, (-0.75, 1.15, 2.33), (0.09, 0.05, 0.04), m.black)
    tl.antenna(h, m, (-0.85, ROOF, 0.8), 1.4)
    tl.tools_on_fender(h, m, 1.03, FEN_Y + 0.01, 0.35, 1)
    tl.jack(h, m, (-1.03, FEN_Y + 0.2, 1.5))
    lib.box(h, (-1.02, FEN_Y + 0.09, -0.85), (0.18, 0.16, 0.5), m.paint)
    lib.box(h, (-1.02, FEN_Y + 0.175, -0.85), (0.2, 0.016, 0.52), m.paint)
    tl.extinguisher(h, m, (-1.04, FEN_Y + 0.07, 0.3))
    h.finish(30.0, box_uv=0.6)

    # Ausf. C: the 1940-41 appliqué, bolted over the round nose and the superstructure front.
    c = lib.Part("Var_c")
    lib.box(c, (0.0, 0.47, -2.07), (1.55, 0.52, 0.04), m.paint, -1.06)
    lib.box(c, (0.0, 0.47, -2.1), (1.4, 0.04, 0.04), m.paint)
    lib.box(c, (0.0, 1.19, FRONT_Z - 0.01), (1.8, 0.48, 0.05), m.paint)
    tl.bolts(c, m, (0.0, 1.19, FRONT_Z - 0.034), (1.68, 0.38), (0, 0, -1), 6, 2)
    tl.visor(c, m, (-0.4, 1.22, FRONT_Z - 0.04), 0.36, 0.15)
    c.finish(30.0, box_uv=0.6)
    # Ausf. F: a single flat 35 mm front plate, the driver's visor and a dummy visor on the right.
    f = lib.Part("Var_f")
    lib.box(f, (0.0, 1.19, FRONT_Z - 0.01), (1.84, 0.5, 0.06), m.paint)
    lib.box(f, (0.0, 0.47, -2.08), (1.58, 0.54, 0.05), m.paint, -1.06)
    for x in (-0.4, 0.4):
        tl.visor(f, m, (x, 1.22, FRONT_Z - 0.045), 0.36, 0.15)
    f.finish(30.0, box_uv=0.6)

    t = lib.Part("Turret")
    top = TB - TH * TSL
    tl.shell(t, TP, [(0.0, tl.outline([(0.44, -0.68), (TB - 0.02, -0.4), (TB, 0.42), (0.42, 0.76), (0.2, 0.8)], 0.13, 5)),
                     (TH, tl.outline([(0.34, -0.61), (top - 0.01, -0.35), (top, 0.36), (0.32, 0.66), (0.17, 0.69)], 0.1, 5))], m.paint)
    lib.lathe_y(t, [(0.0, -0.01), (0.6, -0.01), (0.6, 0.025), (0.0, 0.025)], T(0, 0, 0), m.steel, seg=40)
    for s in (-1, 1):
        lib.hull(t, [tside(s, y, z, o) for y in (0.26, 0.38) for z in (-0.3, -0.1) for o in (0.0, 0.04)], m.cast)
        lib.hull(t, [tside(s, y, z, o) for y in (0.312, 0.328) for z in (-0.27, -0.13) for o in (0.02, 0.046)], m.black)
        tl.visor(t, m, T(s * 0.375, 0.34, -0.63), 0.12, 0.09)
        lib.path_tube(t, [T(s * 0.3, TH, -0.45), T(s * 0.3, TH + 0.05, -0.43), T(s * 0.3, TH + 0.05, -0.36), T(s * 0.3, TH, -0.34)], 0.012, m.steel, seg=8)
    lib.box(t, T(0.0, 0.32, 0.79), (0.35, 0.12, 0.04), m.paint)
    cz = 0.22
    tl.cupola(t, m, TP, (0.0, TH, cz), 0.215, 0.17, slits=8, base=0.2)
    lib.box(t, T(0.0, TH + 0.17, cz), (0.34, 0.01, 0.34), m.black)
    lib.tube(t, T(-0.28, TH, -0.3), T(-0.28, TH + 0.05, -0.3), 0.05, m.paint, seg=10)
    t.finish(30.0, origin=T(0, 0, 0), box_uv=0.6)

    hatch = lib.Part("Hatch")
    hinge = T(0.0, TH + 0.18, cz + 0.19)
    lib.lathe_y(hatch, [(0.0, TH + 0.18), (0.18, TH + 0.18), (0.18, TH + 0.205), (0.15, TH + 0.215), (0.0, TH + 0.215)],
                T(0, 0, cz), m.paint, seg=18)
    hatch.finish(30.0, origin=hinge, box_uv=0.6)

    gp = T(*GUN)

    def gl(x, y, z):
        return (gp[0] + x, gp[1] + y, gp[2] + z)

    g = lib.Part("Gun_kwk30")
    lib.lathe(g, [(0.0, -0.26), (0.17, -0.26), (0.19, -0.23), (0.19, 0.23), (0.17, 0.26), (0.0, 0.26)], gp, m.cast, seg=16)
    lib.hull(g, [gl(sx * 0.27, sy * 0.17, z) for sx in (-1, 1) for sy in (-1, 1) for z in (-0.05, -0.16)]
             + [gl(sx * 0.22, sy * 0.13, -0.2) for sx in (-1, 1) for sy in (-1, 1)], m.paint)
    lib.tube(g, gl(-0.05, 0, -0.2), gl(-0.05, 0, -0.45), 0.045, m.paint, 0.04, seg=12)
    lib.tube(g, gl(-0.05, 0, -0.45), gl(-0.05, 0, -1.12), 0.022, m.steel, 0.02, seg=10, caps=False)
    lib.tube(g, gl(-0.05, 0, -1.05), gl(-0.05, 0, -1.15), 0.028, m.steel, seg=10)
    lib.tube(g, gl(-0.05, 0, -1.145), gl(-0.05, 0, -1.155), 0.014, m.black, seg=8)
    lib.tube(g, gl(0.12, 0, -0.18), gl(0.12, 0, -0.32), 0.028, m.steel, seg=8)
    lib.tube(g, gl(0.12, 0, -0.31), gl(0.12, 0, -0.325), 0.011, m.black, seg=8)
    lib.box(g, gl(-0.16, 0.05, -0.205), (0.05, 0.05, 0.02), m.black)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.1, "gap": 0.05, "hub": 0.3, "nuts": 6, "rim_nuts": 6, "ribs": 0, "dish": 0.1}, sprocket_kw={"teeth": 18, "holes": 6, "hole_r": 0.14}, idler_kw={"spokes": 6, "open_": True},
            horn=G["horn"])
    tl.stowage(m, ROOF - 0.08, 1.5, 0.75, True, 2.2)


if __name__ == "__main__":
    tl.run(build, "pz2")
