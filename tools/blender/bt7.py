"""BT-7 obr. 1937 (conical turret) and obr. 1935 (cylindrical turret), 45 mm 20-K, summer 1941.
Christie suspension: four big road wheels, rear sprocket with rollers. Reference: docs/modelos/bt7.md.

blender -b --factory-startup -P tools/blender/bt7.py -- assets/models/vehicles/bt7.glb
"""
import math
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
import soviet45  # noqa: E402
import tank_lib as tl  # noqa: E402

D = tl.vdef("bt7")
G = D["gear"]
TP = D["turret"]["pos"]
ROOF = D["hull_height"]
HW = 0.88
FEN_Y = 0.92


def build():
    m = tl.Mats(tl.SOVIET_4BO, seed=7)
    h = lib.Part("Hull")
    # The Christie hull: an upright box between the wheels, the nose tapering in plan to a blunt
    # point, and the driver's narrow compartment standing on it with its own sloped front plate.
    lib.prism(h, HW, [(0.42, -1.8), (0.98, -1.8), (ROOF, -1.0), (ROOF, 1.1), (ROOF - 0.18, 2.4), (0.95, 2.78), (0.42, 2.55)], m.paint)
    lib.hull(h, [(s * HW, y, -1.79) for s in (-1, 1) for y in (0.42, 0.98)]
             + [(s * 0.3, y, z) for s in (-1, 1) for y, z in ((0.5, -2.82), (0.8, -2.94))] + [(s * 0.42, 0.42, -2.5) for s in (-1, 1)], m.paint)
    lib.hull(h, [(s * 0.32, 0.8, -2.72) for s in (-1, 1)] + [(s * 0.38, ROOF - 0.02, -1.42) for s in (-1, 1)]
             + [(s * 0.6, ROOF - 0.02, -0.95) for s in (-1, 1)] + [(s * 0.62, 0.8, -1.5) for s in (-1, 1)], m.paint)
    lib.tube(h, (-0.36, 0.68, -2.86), (0.36, 0.68, -2.86), 0.06, m.steel, seg=10)
    # Driver's two-leaf hatch and visor on that plate.
    a = -math.atan2(ROOF - 0.82, 1.3)
    lib.box(h, (0.0, 1.24, -1.93), (0.5, 0.035, 0.56), m.paint, a)
    lib.box(h, (0.0, 1.36, -1.72), (0.3, 0.06, 0.09), m.paint, a)
    lib.box(h, (0.0, 1.365, -1.775), (0.2, 0.016, 0.02), m.black, a)
    for x in (-0.18, 0.18):
        lib.tube(h, (x - 0.05, 1.41, -1.62), (x + 0.05, 1.41, -1.62), 0.017, m.steel, seg=8)
    # Fenders, bent at the front; the Christie spring housings show as the doubled hull side.
    for s in (-1, 1):
        lib.box(h, (s * 1.04, FEN_Y, 0.15), (0.34, 0.012, 4.9), m.paint)
        lib.box(h, (s * 1.04, FEN_Y - 0.12, -2.5), (0.34, 0.012, 0.42), m.paint, -0.55)
        lib.box(h, (s * 1.205, FEN_Y - 0.01, 0.15), (0.012, 0.04, 4.9), m.paint)
        lib.box(h, (s * (HW + 0.015), 0.68, 0.0), (0.03, 0.42, 3.9), m.paint)
        tl.rivets(h, m, (s * (HW + 0.03), 0.86, -1.9), (s * (HW + 0.03), 0.86, 1.95), 24, 0.011, (s, 0, 0))
        tl.rivets(h, m, (s * (HW + 0.03), 0.5, -1.9), (s * (HW + 0.03), 0.5, 1.95), 24, 0.011, (s, 0, 0))
        tl.headlight(h, m, (s * 1.0, FEN_Y + 0.17, -1.95), r=0.08)
        lib.box(h, (s * 1.02, FEN_Y + 0.12, 1.3), (0.28, 0.22, 0.75), m.paint)
    # Engine deck louvres, the twin exhausts over the rear, tow hooks.
    lib.box(h, (0.0, ROOF + 0.005, 0.0), (1.4, 0.02, 1.1), m.black)
    for k in range(9):
        lib.box(h, (0.0, ROOF + 0.015, -0.45 + k * 0.115), (1.4, 0.03, 0.03), m.paint, 0.5)
    for s in (-1, 1):
        lib.tube(h, (s * 0.35, ROOF - 0.12, 1.9), (s * 0.35, ROOF - 0.12, 2.9), 0.075, m.steel, seg=12)
        lib.tube(h, (s * 0.35, ROOF - 0.12, 2.9), (s * 0.35, ROOF - 0.12, 2.92), 0.05, m.black, seg=12)
        lib.box(h, (s * 0.35, ROOF - 0.18, 2.4), (0.08, 0.1, 0.06), m.steel)
        lib.box(h, (s * 0.55, 0.55, 2.7), (0.08, 0.12, 0.14), m.steel)
    tl.tools_on_fender(h, m, -1.04, FEN_Y + 0.01, -0.4, -1)
    h.finish(30.0, box_uv=0.6)

    soviet45.turrets(m, TP, 0.62, 0.7, 0.62, 2.67, "35", "37")
    tl.gear(m, G, wheel_kw={"holes": 8, "tyre_w": 0.09, "gap": 0.06, "spokes": 0}, sprocket_kw={"teeth": 0, "rollers": 6},
            idler_kw={"spokes": 6}, horn="alt")
    tl.stowage(m, ROOF - 0.08, 1.6, 0.75, False)


if __name__ == "__main__":
    tl.run(build, "bt7")
