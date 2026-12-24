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
FEN_Y = 0.955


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
        tl.fender(h, m, s, HW - 0.01, 1.205, FEN_Y, -2.42, 2.62, front=0.42, rear=0.3, step=0.95)
        tl.seam(h, m, (s * HW, 0.98, -1.8), (s * HW, ROOF, -1.0), 0.01)
        tl.seam(h, m, (s * HW, ROOF, -1.0), (s * HW, ROOF, 1.1), 0.01)
        for z in G["wheels_z"]:   # vertical spring cylinders between the double hull walls
            lib.lathe_y(h, [(0.075, 0.0), (0.075, 0.26), (0.05, 0.29), (0.0, 0.29)], (s * (HW + 0.05), 0.62, z + 0.42 if z < 1.5 else z - 0.42), m.cast, seg=16)
        lib.box(h, (s * (HW + 0.015), 0.68, 0.0), (0.03, 0.42, 3.9), m.paint)
        tl.rivets(h, m, (s * (HW + 0.03), 0.86, -1.9), (s * (HW + 0.03), 0.86, 1.95), 24, 0.011, (s, 0, 0))
        tl.rivets(h, m, (s * (HW + 0.03), 0.5, -1.9), (s * (HW + 0.03), 0.5, 1.95), 24, 0.011, (s, 0, 0))
        tl.headlight(h, m, (s * 1.02, FEN_Y + 0.19, -2.1), r=0.085)
        lib.box(h, (s * 1.04, FEN_Y + 0.13, 1.45), (0.27, 0.23, 0.8), m.paint)
        lib.hull(h, [(s * x, FEN_Y + y, 1.45 + sz * 0.42) for sz in (-1, 1) for x, y in ((0.9, 0.245), (1.19, 0.245), (1.19, 0.26), (0.9, 0.285))], m.paint)
        for z in (1.2, 1.7):
            lib.box(h, (s * 1.18, FEN_Y + 0.2, z), (0.014, 0.09, 0.04), m.steel)
    # Engine deck louvres, the twin exhausts over the rear, tow hooks.
    lib.box(h, (0.0, ROOF + 0.005, 0.0), (1.4, 0.02, 1.1), m.black)
    for k in range(9):
        lib.box(h, (0.0, ROOF + 0.015, -0.45 + k * 0.115), (1.4, 0.03, 0.03), m.paint, 0.5)
    for s in (-1, 1):
        lib.tube(h, (s * 0.35, ROOF - 0.12, 1.9), (s * 0.35, ROOF - 0.12, 2.9), 0.075, m.steel, seg=12)
        lib.tube(h, (s * 0.35, ROOF - 0.12, 2.9), (s * 0.35, ROOF - 0.12, 2.92), 0.05, m.black, seg=12)
        for z in (2.15, 2.7):
            lib.lathe_y(h, [(0.0, 0.0), (0.09, 0.0), (0.09, 0.02), (0.0, 0.02)], (s * 0.35, ROOF - 0.21, z), m.steel, seg=14)
        lib.box(h, (s * 0.35, ROOF - 0.18, 2.4), (0.08, 0.1, 0.06), m.steel)
        lib.box(h, (s * 0.55, 0.55, 2.7), (0.08, 0.12, 0.14), m.steel)
    tl.tools_on_fender(h, m, -1.05, FEN_Y + 0.01, -0.7, -1)
    lib.box(h, (1.06, FEN_Y + 0.08, -0.9), (0.2, 0.15, 0.5), m.paint)
    # A driving wheel's spare tyre track links and the tow rope over the engine deck side.
    tl.tow_cable(h, m, (HW + 0.02, ROOF - 0.12, -0.7), (HW + 0.02, ROOF - 0.12, 0.95), r=0.013)
    h.finish(30.0, box_uv=0.6)

    soviet45.turrets(m, TP, 0.62, 0.7, 0.62, 2.67, "35", "37")
    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.095, "gap": 0.06, "ribs": 12, "hub": 0.22, "nuts": 8, "rim_nuts": 12, "dish": 0.0},
            sprocket_kw={"teeth": 0, "rollers": 6, "holes": 6, "hole_r": 0.13}, idler_kw={"spokes": 6, "rubber": True}, horn="alt")
    tl.stowage(m, ROOF - 0.08, 1.6, 0.75, False, 2.12)


if __name__ == "__main__":
    tl.run(build, "bt7")
