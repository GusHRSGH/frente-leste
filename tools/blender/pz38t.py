"""Pz.Kpfw. 38(t) Ausf. E (25 mm plates bolted on the front) and Ausf. C, 1941: the riveted Czech tank,
3.7 cm KwK 38(t) and MG 37(t). Reference: docs/modelos/pz38t.md. Conventions as t34.py / tank_lib.py.

blender -b --factory-startup -P tools/blender/pz38t.py -- assets/models/vehicles/pz38t.glb
"""
import math
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
import tank_lib as tl  # noqa: E402
from tank_lib import add  # noqa: E402

D = tl.vdef("pz38t")
G = D["gear"]
TP = D["turret"]["pos"]
GUN = (0.0, 0.34, -0.62)
SUP = 1.0
LOW = 0.76
FEN_Y = 0.86
ROOF = D["hull_height"]
FRONT_Z = -1.45
TSL = math.tan(math.radians(10))
TB = 0.71
TH = 0.7


def T(x, y, z):
    return (TP[0] + x, TP[1] + y, TP[2] + z)


def tside(s, y, z, off=0.0):
    return T(s * (TB - y * TSL + off), y, z)


def build():
    m = tl.Mats(tl.GERMAN_GREY, seed=38)
    h = lib.Part("Hull")
    lib.prism(h, LOW, [(0.38, -1.82), (0.72, -2.24), (0.86, -2.26), (FEN_Y, 2.1), (0.62, 2.22), (0.38, 2.0)], m.paint)
    lib.prism(h, SUP, [(FEN_Y - 0.02, -2.2), (1.12, FRONT_Z - 0.03), (1.12, FRONT_Z), (FEN_Y - 0.02, FRONT_Z)], m.paint)
    lib.prism(h, SUP, [(FEN_Y, FRONT_Z), (ROOF, FRONT_Z), (ROOF, 0.85), (ROOF - 0.12, 1.0), (ROOF - 0.17, 2.05),
                       (FEN_Y, 2.1)], m.paint)
    # Rivets: the Czech tank's signature, along every joint.
    for s in (-1, 1):
        tl.rivets(h, m, (s * SUP, ROOF - 0.04, FRONT_Z + 0.05), (s * SUP, ROOF - 0.04, 0.85), 16, 0.011, (s, 0, 0))
        tl.rivets(h, m, (s * SUP, FEN_Y + 0.05, FRONT_Z + 0.05), (s * SUP, FEN_Y + 0.05, 2.0), 22, 0.011, (s, 0, 0))
        tl.rivets(h, m, (s * SUP, FEN_Y + 0.1, FRONT_Z + 0.04), (s * SUP, ROOF - 0.08, FRONT_Z + 0.04), 5, 0.011, (s, 0, 0))
        tl.rivets(h, m, (s * LOW, 0.45, -1.7), (s * LOW, 0.45, 1.9), 22, 0.011, (s, 0, 0))
    tl.rivets(h, m, (-SUP + 0.05, ROOF - 0.04, FRONT_Z - 0.005), (SUP - 0.05, ROOF - 0.04, FRONT_Z - 0.005), 12, 0.011, (0, 0, -1))
    tl.rivets(h, m, (-LOW + 0.05, 0.84, -2.27), (LOW - 0.05, 0.84, -2.27), 10, 0.011, (0, 0, -1))
    # Driver's visor on the right, the MG 37(t) ball mount on the left (the Czech layout).
    fz = FRONT_Z - 0.01
    lib.box(h, (0.48, 1.38, fz - 0.03), (0.36, 0.18, 0.06), m.paint)
    lib.box(h, (0.48, 1.38, fz - 0.065), (0.22, 0.022, 0.01), m.black)
    tl.ball_mg(h, m, (-0.48, 1.33, fz - 0.03), r=0.12, length=0.28)
    lib.tube(h, (-0.48, 1.33, fz - 0.15), (-0.48, 1.33, fz - 0.4), 0.032, m.paint, seg=10)   # MG armour sleeve
    for s in (-1, 1):
        lib.box(h, (s * (SUP + 0.02), 1.28, -1.15), (0.05, 0.13, 0.26), m.paint)
        lib.box(h, (s * (SUP + 0.045), 1.28, -1.15), (0.01, 0.022, 0.16), m.black)
        lib.box(h, (s * 0.88, FEN_Y + 0.005, 0.0), (0.27, 0.012, 4.3), m.paint)
        lib.box(h, (s * 0.88, FEN_Y - 0.09, -2.12), (0.27, 0.012, 0.36), m.paint, -0.45)
        lib.box(h, (s * 1.015, FEN_Y - 0.01, 0.0), (0.012, 0.04, 4.3), m.paint)
        tl.headlight(h, m, (s * 0.88, 1.0, -1.9), r=0.07)
        tl.shackle(h, m, (s * 0.45, 0.55, 2.2))
        tl.shackle(h, m, (s * 0.45, 0.6, -2.26))
    tl.notek(h, m, (-0.88, 0.93, -2.0))
    # Engine deck: hatches, the louvred cooling grille, the silencer across the rear.
    dk = ROOF - 0.12
    lib.box(h, (0.0, dk + 0.005, 1.2), (1.2, 0.025, 0.4), m.paint)
    lib.box(h, (0.0, ROOF - 0.155, 1.75), (1.6, 0.02, 0.5), m.black)
    for k in range(5):
        lib.box(h, (0.0, ROOF - 0.15, 1.55 + k * 0.1), (1.6, 0.03, 0.025), m.paint, 0.5)
    lib.tube(h, (-0.65, 0.95, 2.26), (0.65, 0.95, 2.26), 0.11, m.paint, seg=14)
    lib.tube(h, (0.45, 0.95, 2.26), (0.45, 1.15, 2.2), 0.04, m.steel, seg=8)
    tl.antenna(h, m, (-0.85, ROOF - 0.1, 1.1), 1.8)
    tl.tools_on_fender(h, m, 0.88, FEN_Y + 0.01, 0.4, 1)
    tl.jack(h, m, (-0.88, FEN_Y + 0.2, 1.5))
    tl.extinguisher(h, m, (-0.9, FEN_Y + 0.07, -0.6))
    h.finish(30.0, box_uv=0.6)

    e = lib.Part("Var_e")
    lib.box(e, (0.0, 1.24, FRONT_Z - 0.03), (1.95, 0.7, 0.025), m.paint)
    tl.bolts(e, m, (0.0, 1.24, FRONT_Z - 0.045), (1.8, 0.58), (0, 0, -1), 6, 3)
    lib.box(e, (0.0, 0.56, -2.05), (1.4, 0.5, 0.025), m.paint, -0.89)
    e.finish(30.0, box_uv=0.6)

    t = lib.Part("Turret")
    pts = []
    for s in (-1, 1):
        top = TB - TH * TSL
        pts += [T(s * 0.5, 0.0, -0.68), T(s * TB, 0.0, -0.42), T(s * TB, 0.0, 0.62), T(s * 0.56, 0.0, 0.86),
                T(s * 0.45, TH, -0.62), T(s * top, TH, -0.4), T(s * top, TH, 0.58), T(s * 0.52, TH, 0.8)]
    lib.hull(t, pts, m.paint)
    for s in (-1, 1):
        tl.rivets(t, m, tside(s, TH - 0.05, -0.38), tside(s, TH - 0.05, 0.6), 9, 0.011, (s, 0, 0))
        tl.rivets(t, m, tside(s, 0.06, -0.38), tside(s, 0.06, 0.6), 9, 0.011, (s, 0, 0))
        lib.box(t, tside(s, 0.4, -0.15, 0.02), (0.04, 0.1, 0.2), m.paint)
        lib.box(t, tside(s, 0.4, -0.15, 0.042), (0.01, 0.02, 0.13), m.black)
    # Commander's cupola with four periscopes, front left of the roof; the rear hatch.
    cc = T(-0.22, TH, 0.0)
    lib.lathe_y(t, [(0.0, 0.0), (0.22, 0.0), (0.22, 0.16), (0.2, 0.175), (0.0, 0.175)], cc, m.paint, seg=20)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        p = add(cc, (math.cos(a) * 0.17, 0.2, math.sin(a) * 0.17))
        lib.box(t, p, (0.07, 0.06, 0.07), m.paint)
        lib.box(t, add(p, (math.cos(a) * 0.036, 0.0, math.sin(a) * 0.036)), (0.05, 0.03, 0.05), m.glass)
    lib.box(t, T(0.25, TH + 0.015, 0.35), (0.42, 0.03, 0.36), m.paint)
    t.finish(30.0, origin=T(0, 0, 0), box_uv=0.6)

    hatch = lib.Part("Hatch")
    lib.lathe_y(hatch, [(0.0, 0.0), (0.17, 0.0), (0.17, 0.025), (0.0, 0.04)], add(cc, (0, 0.235, 0)), m.paint, seg=16)
    hatch.finish(30.0, origin=add(cc, (0.0, 0.235, 0.17)), box_uv=0.6)

    gp = T(*GUN)

    def gl(x, y, z):
        return (gp[0] + x, gp[1] + y, gp[2] + z)

    g = lib.Part("Gun_kwk38t")
    lib.lathe(g, [(0.0, -0.32), (0.21, -0.32), (0.23, -0.29), (0.23, 0.29), (0.21, 0.32), (0.0, 0.32)], gp, m.paint, seg=16)
    lib.tube(g, gl(-0.07, 0, -0.18), gl(-0.07, 0, -0.62), 0.065, m.paint, 0.06, seg=14)   # recoil sleeve
    lib.tube(g, gl(-0.07, 0, -0.62), gl(-0.07, 0, -1.93), 0.03, m.paint, 0.028, seg=12, caps=False)
    lib.tube(g, gl(-0.07, 0, -1.92), gl(-0.07, 0, -1.935), 0.018, m.black, seg=10)
    lib.lathe(g, [(0.0, -0.08), (0.08, -0.07), (0.1, 0.0), (0.08, 0.07), (0.0, 0.08)], gl(0.18, 0, -0.2), m.paint, seg=12)
    lib.tube(g, gl(0.18, 0, -0.25), gl(0.18, 0, -0.5), 0.035, m.paint, seg=10)            # MG 37(t) sleeve
    lib.tube(g, gl(0.18, 0, -0.49), gl(0.18, 0, -0.505), 0.014, m.black, seg=8)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 6, "tyre_w": 0.1, "gap": 0.04}, sprocket_kw={"teeth": 19}, idler_kw={"spokes": 6},
            horn=G["horn"])
    tl.stowage(m, ROOF - 0.14, 1.5, 0.75, True)


if __name__ == "__main__":
    tl.run(build, "pz38t")
