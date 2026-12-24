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
SUP = 0.92
LOW = 0.76
FEN_Y = 1.0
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
    lib.prism(h, LOW, [(0.38, -1.82), (0.72, -2.24), (0.88, -2.26), (0.98, -2.0), (0.98, 2.1), (0.62, 2.22), (0.38, 2.0)], m.paint)
    lib.prism(h, LOW, [(0.95, -2.05), (1.12, FRONT_Z - 0.03), (1.12, FRONT_Z), (0.95, FRONT_Z)], m.paint)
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
    tl.visor(h, m, (0.46, 1.4, fz - 0.03), 0.36, 0.17)
    tl.ball_mg(h, m, (-0.46, 1.35, fz - 0.03), r=0.12, length=0.28)
    lib.tube(h, (-0.46, 1.35, fz - 0.15), (-0.46, 1.35, fz - 0.4), 0.032, m.paint, seg=10)   # MG armour sleeve
    for s in (-1, 1):
        tl.side_visor(h, m, (s * (SUP + 0.005), 1.36, -1.15), s, 0.26, 0.12)
        tl.fender(h, m, s, 0.76, 1.075, FEN_Y, -1.98, 2.0, front=0.42, rear=0.28, step=0.8)
        for z in (-0.86, 0.86):   # the big leaf spring over each pair of wheels
            for n in range(6):
                lib.box(h, (s * (LOW + 0.05), 0.8 - n * 0.016, z), (0.08, 0.013, 0.9 - n * 0.12), m.steel)
            lib.box(h, (s * (LOW + 0.05), 0.74, z), (0.12, 0.16, 0.12), m.cast)
        tl.headlight(h, m, (s * 0.93, FEN_Y + 0.17, -1.85), r=0.07)
        tl.shackle(h, m, (s * 0.45, 0.55, 2.2))
        tl.shackle(h, m, (s * 0.45, 0.6, -2.26))
    tl.notek(h, m, (-0.8, FEN_Y + 0.13, -1.92))
    # Engine deck: hatches, the louvred cooling grille, the silencer across the rear.
    dk = ROOF - 0.12
    lib.box(h, (0.0, dk + 0.005, 1.2), (1.2, 0.025, 0.4), m.paint)
    lib.box(h, (0.0, ROOF - 0.155, 1.75), (1.5, 0.02, 0.5), m.black)
    for k in range(5):
        lib.box(h, (0.0, ROOF - 0.15, 1.55 + k * 0.1), (1.5, 0.03, 0.025), m.paint, 0.5)
    lib.lathe(h, [(0.0, -0.66), (0.07, -0.65), (0.108, -0.61), (0.11, 0.0), (0.108, 0.61), (0.07, 0.65), (0.0, 0.66)], (0, 0.95, 2.26), m.steel, seg=22)
    lib.tube(h, (0.45, 0.95, 2.26), (0.45, 1.15, 2.2), 0.04, m.steel, seg=8)
    tl.antenna(h, m, (-0.85, ROOF - 0.1, 1.1), 1.8)
    tl.tools_on_fender(h, m, 1.0, FEN_Y + 0.01, 0.2, 1)
    tl.jack(h, m, (-1.0, FEN_Y + 0.19, 1.5))
    tl.extinguisher(h, m, (-1.0, FEN_Y + 0.07, 0.9))
    lib.box(h, (-1.0, FEN_Y + 0.1, -0.35), (0.14, 0.19, 0.75), m.paint)
    lib.box(h, (-1.0, FEN_Y + 0.2, -0.35), (0.155, 0.016, 0.77), m.paint)
    h.finish(30.0)

    e = lib.Part("Var_e")
    lib.box(e, (0.0, 1.31, FRONT_Z - 0.013), (1.8, 0.56, 0.028), m.paint)
    tl.bolts(e, m, (0.0, 1.31, FRONT_Z - 0.027), (1.7, 0.48), (0, 0, -1), 6, 3)
    lib.box(e, (0.0, 0.56, -2.05), (1.4, 0.5, 0.025), m.paint, -0.89)
    e.finish(30.0, box_uv=0.6)

    t = lib.Part("Turret")
    top = TB - TH * TSL
    tl.shell(t, TP, [(0.0, tl.outline([(0.5, -0.7), (TB, -0.42), (TB, 0.56), (0.46, 0.86), (0.2, 0.88)], 0.09, 4)),
                     (TH - 0.06, tl.outline([(0.46, -0.65), (top + 0.01, -0.4), (top + 0.01, 0.52), (0.42, 0.81), (0.19, 0.83)], 0.08, 4)),
                     (TH, tl.outline([(0.43, -0.5), (top - 0.01, -0.36), (top - 0.01, 0.5), (0.41, 0.79), (0.18, 0.81)], 0.08, 4))], m.paint)
    lib.lathe_y(t, [(0.0, -0.01), (0.69, -0.01), (0.69, 0.03), (0.0, 0.03)], T(0, 0, 0), m.steel, seg=44)
    for s in (-1, 1):
        tl.rivets(t, m, tside(s, TH - 0.05, -0.38), tside(s, TH - 0.05, 0.6), 9, 0.011, (s, 0, 0))
        tl.rivets(t, m, tside(s, 0.06, -0.38), tside(s, 0.06, 0.6), 9, 0.011, (s, 0, 0))
        lib.hull(t, [tside(s, y, z, o) for y in (0.35, 0.47) for z in (-0.26, -0.04) for o in (0.0, 0.04)], m.cast)
        lib.hull(t, [tside(s, y, z, o) for y in (0.402, 0.418) for z in (-0.22, -0.08) for o in (0.02, 0.046)], m.black)
        tl.rivets(t, m, T(s * 0.44, 0.08, -0.7), T(s * 0.41, TH - 0.12, -0.66), 5, 0.011, (0, 0, -1))
    # Commander's cupola with four periscopes, front left of the roof; the rear hatch.
    cc = T(-0.22, TH, 0.0)
    lib.lathe_y(t, [(0.0, 0.0), (0.235, 0.0), (0.235, 0.03), (0.22, 0.035), (0.22, 0.15), (0.2, 0.175), (0.0, 0.175)], cc, m.cast, seg=32)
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
    lib.lathe(g, [(0.0, -0.32), (0.21, -0.32), (0.23, -0.29), (0.23, 0.29), (0.21, 0.32), (0.0, 0.32)], gp, m.cast, seg=16)
    lib.tube(g, gl(-0.07, 0, -0.18), gl(-0.07, 0, -0.62), 0.065, m.paint, 0.06, seg=14)   # recoil sleeve
    lib.tube(g, gl(-0.07, 0, -0.62), gl(-0.07, 0, -1.93), 0.03, m.paint, 0.028, seg=12, caps=False)
    lib.tube(g, gl(-0.07, 0, -1.92), gl(-0.07, 0, -1.935), 0.018, m.black, seg=10)
    lib.lathe(g, [(0.0, -0.08), (0.08, -0.07), (0.1, 0.0), (0.08, 0.07), (0.0, 0.08)], gl(0.18, 0, -0.2), m.paint, seg=12)
    lib.tube(g, gl(0.18, 0, -0.25), gl(0.18, 0, -0.5), 0.035, m.paint, seg=10)            # MG 37(t) sleeve
    lib.tube(g, gl(0.18, 0, -0.49), gl(0.18, 0, -0.505), 0.014, m.black, seg=8)
    g.finish(30.0, origin=gp, box_uv=0.6)

    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.085, "gap": 0.07, "hub": 0.24, "hub_out": 1.2, "nuts": 8, "rim_nuts": 16, "dish": 0.35}, sprocket_kw={"teeth": 19, "holes": 8, "hole_r": 0.12}, idler_kw={"spokes": 8},
            horn=G["horn"])
    tl.stowage(m, ROOF - 0.14, 1.5, 0.75, True, 2.05)


if __name__ == "__main__":
    tl.run(build, "pz38t")
