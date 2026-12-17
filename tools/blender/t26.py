"""T-26 obr. 1933 (cylindrical turret) and obr. 1939 (conical turret), 45 mm 20-K, summer 1941.
Reference: docs/modelos/t26.md. Conventions as t34.py / tank_lib.py.

blender -b --factory-startup -P tools/blender/t26.py -- assets/models/vehicles/t26.glb
"""
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
import soviet45  # noqa: E402
import tank_lib as tl  # noqa: E402

D = tl.vdef("t26")
G = D["gear"]
TP = D["turret"]["pos"]
ROOF = D["hull_height"]
HW = 0.94           # hull half width
FEN_Y = 0.82


def build():
    m = tl.Mats(tl.SOVIET_4BO, seed=26)
    h = lib.Part("Hull")
    # Riveted box hull: sloped nose and glacis, the driver's cab on the right, flat roof, rear deck.
    lib.prism(h, HW, [(0.38, -1.78), (0.66, -2.26), (0.82, -2.28), (1.12, -1.72), (ROOF - 0.08, -1.45), (ROOF, 0.55),
                      (ROOF - 0.12, 1.9), (1.0, 2.3), (0.5, 2.26), (0.38, 2.0)], m.paint)
    lib.prism(h, 0.3, [(1.12, -1.75), (ROOF + 0.05, -1.48), (ROOF + 0.05, -1.1), (1.12, -1.1)], m.paint, 0.5)
    lib.box(h, (0.5, ROOF - 0.12, -1.66), (0.3, 0.14, 0.06), m.paint, -0.6)
    lib.box(h, (0.5, ROOF - 0.1, -1.7), (0.2, 0.02, 0.01), m.black, -0.6)
    # Rivet rows along the plate joints.
    for s in (-1, 1):
        tl.rivets(h, m, (s * HW, ROOF - 0.04, -1.4), (s * HW, ROOF - 0.04, 1.8), 22, 0.011, (s, 0, 0))
        tl.rivets(h, m, (s * HW, 0.45, -1.7), (s * HW, 0.45, 2.0), 24, 0.011, (s, 0, 0))
        tl.rivets(h, m, (s * HW, 0.95, -2.0), (s * HW, ROOF - 0.08, -1.48), 4, 0.011, (s, 0, 0))
    tl.rivets(h, m, (-HW + 0.05, 0.83, -2.29), (HW - 0.05, 0.83, -2.29), 14, 0.011, (0, 0, -1))
    # Fenders with stowage boxes; the leaf-spring bogie units.
    for s in (-1, 1):
        lib.box(h, (s * 1.09, FEN_Y, 0.0), (0.3, 0.012, 4.4), m.paint)
        lib.box(h, (s * 1.09, FEN_Y - 0.1, -2.25), (0.3, 0.012, 0.4), m.paint, -0.5)
        lib.box(h, (s * 1.235, FEN_Y - 0.01, 0.0), (0.012, 0.04, 4.4), m.paint)
        lib.box(h, (s * 1.08, FEN_Y + 0.13, 1.2), (0.26, 0.25, 0.7), m.paint)
        wz = G["wheels_z"]
        for k in range(2):
            z0, z1 = wz[4 * k], wz[4 * k + 3]
            zc = (z0 + z1) / 2
            lib.box(h, (s * (HW + 0.05), 0.42, zc), (0.1, 0.24, 0.45), m.paint)          # bogie housing
            lib.box(h, (s * (HW + 0.12), 0.33, zc), (0.05, 0.05, z1 - z0 + 0.1), m.steel)  # leaf spring
            for j in range(2):
                bz = (wz[4 * k + 2 * j] + wz[4 * k + 2 * j + 1]) / 2
                lib.box(h, (s * (HW + 0.12), 0.22, bz), (0.05, 0.1, 0.38), m.paint)        # bogie arm
    # Rear: the big engine louvres, the silencer across the rear deck, tow hooks.
    lib.box(h, (0.0, ROOF - 0.02, 1.05), (1.4, 0.02, 1.2), m.black)
    for k in range(9):
        lib.box(h, (0.0, ROOF - 0.01 - k * 0.012, 0.55 + k * 0.125), (1.4, 0.03, 0.03), m.paint, 0.5)
    lib.tube(h, (-0.75, ROOF - 0.05, 2.15), (0.75, ROOF - 0.05, 2.15), 0.12, m.paint, seg=14)
    lib.tube(h, (0.6, ROOF - 0.05, 2.15), (0.6, ROOF + 0.12, 2.05), 0.04, m.steel, seg=8)
    for s in (-1, 1):
        lib.box(h, (s * 0.55, 0.55, 2.28), (0.08, 0.12, 0.14), m.steel)
        lib.box(h, (s * 0.55, 0.6, -2.27), (0.08, 0.12, 0.16), m.steel, -0.8)
        tl.headlight(h, m, (s * 0.7, 1.15, -1.95), r=0.065)
    tl.tools_on_fender(h, m, -1.09, FEN_Y + 0.01, -0.3, -1)
    h.finish(30.0, box_uv=0.6)

    soviet45.turrets(m, TP, 0.62, 0.7, 0.62, 2.47, "33", "39")
    tl.gear(m, G, wheel_kw={"holes": 4, "tyre_w": 0.08, "gap": 0.05}, sprocket_kw={"teeth": 14},
            idler_kw={"spokes": 5}, horn=G["horn"])
    tl.stowage(m, ROOF - 0.08, 1.5, 0.75, False)


if __name__ == "__main__":
    tl.run(build, "t26")
