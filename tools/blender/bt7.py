"""BT-7 obr. 1937 (conical turret) and obr. 1935 (cylindrical turret), 45 mm 20-K, summer 1941.
Christie suspension: four big road wheels, rear sprocket with rollers. Reference: docs/modelos/bt7.md.

blender -b --factory-startup -P tools/blender/bt7.py -- assets/models/vehicles/bt7.glb
"""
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
    # The pointed nose (narrowing in plan), the long hull, the sloped rear deck.
    pts = []
    for s in (-1, 1):
        pts += [(s * 0.42, 0.42, -2.62), (s * 0.42, 0.78, -2.92), (s * 0.5, 0.86, -2.9), (s * HW, 0.4, -1.95),
                (s * HW, 1.25, -1.95), (s * 0.6, 1.25, -2.15), (s * HW, ROOF, -1.55), (s * HW, ROOF, 1.1),
                (s * HW, ROOF - 0.18, 2.4), (s * HW, 0.95, 2.78), (s * HW, 0.42, 2.55)]
    lib.hull(h, pts, m.paint)
    # Driver's hatch with visor on the glacis.
    lib.box(h, (0.0, 1.33, -1.82), (0.5, 0.05, 0.42), m.paint, -0.6)
    lib.box(h, (0.0, 1.4, -1.98), (0.22, 0.02, 0.01), m.black, -0.6)
    # Fenders, bent at the front; the Christie spring housings show as the doubled hull side.
    for s in (-1, 1):
        lib.box(h, (s * 1.04, FEN_Y, 0.15), (0.34, 0.012, 4.9), m.paint)
        lib.box(h, (s * 1.04, FEN_Y - 0.12, -2.5), (0.34, 0.012, 0.42), m.paint, -0.55)
        lib.box(h, (s * 1.205, FEN_Y - 0.01, 0.15), (0.012, 0.04, 4.9), m.paint)
        lib.box(h, (s * (HW + 0.015), 0.68, 0.0), (0.03, 0.42, 3.9), m.paint)
        tl.rivets(h, m, (s * (HW + 0.03), 0.86, -1.9), (s * (HW + 0.03), 0.86, 1.95), 24, 0.011, (s, 0, 0))
        tl.rivets(h, m, (s * (HW + 0.03), 0.5, -1.9), (s * (HW + 0.03), 0.5, 1.95), 24, 0.011, (s, 0, 0))
        tl.headlight(h, m, (s * 0.65, 1.32, -2.05), r=0.07)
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
