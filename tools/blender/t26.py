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
HW = 0.93           # hull half width
FEN_Y = 0.9


def build():
    m = tl.Mats(tl.SOVIET_4BO, seed=26)
    h = lib.Part("Hull")
    # The Vickers layout: a low hull with a long shallow glacis, the upright riveted fighting
    # compartment that reaches out over the tracks, and a lower engine deck falling to the rear.
    lib.prism(h, HW, [(0.38, -1.75), (0.6, -2.2), (0.8, -2.24), (1.02, -1.2), (1.02, 2.05), (0.8, 2.3), (0.45, 2.22), (0.38, 1.9)], m.paint)
    BX = 1.02
    lib.prism(h, BX, [(FEN_Y + 0.03, -1.26), (ROOF, -1.12), (ROOF, 0.52), (FEN_Y + 0.03, 0.52)], m.paint)
    lib.prism(h, HW, [(1.0, 0.5), (ROOF - 0.09, 0.5), (ROOF - 0.15, 1.4), (1.12, 2.12), (1.0, 2.12)], m.paint)
    # Driver on the right: a two-leaf hatch, the upper leaf with the armoured slit.
    lib.box(h, (0.42, 1.31, -1.2), (0.52, 0.2, 0.05), m.paint, 0.23)
    lib.box(h, (0.42, 1.09, -1.245), (0.52, 0.21, 0.05), m.paint, 0.23)
    lib.box(h, (0.42, 1.325, -1.225), (0.24, 0.055, 0.03), m.paint, 0.23)
    lib.box(h, (0.42, 1.325, -1.243), (0.17, 0.014, 0.012), m.black, 0.23)
    for x in (0.24, 0.6):
        lib.tube(h, (x - 0.05, 1.415, -1.17), (x + 0.05, 1.415, -1.17), 0.017, m.steel, seg=8)
        lib.tube(h, (x - 0.05, 0.985, -1.285), (x + 0.05, 0.985, -1.285), 0.017, m.steel, seg=8)
    # Transmission hatch and its bolts on the glacis; final-drive covers either side of the nose.
    lib.box(h, (0.0, 0.925, -1.72), (0.72, 0.035, 0.5), m.paint, -0.21)
    tl.rivets(h, m, (-0.32, 0.895, -1.93), (0.32, 0.895, -1.93), 7, 0.012, (0, 1, -0.2))
    tl.rivets(h, m, (-0.32, 0.985, -1.51), (0.32, 0.985, -1.51), 7, 0.012, (0, 1, -0.2))
    for s in (-1, 1):
        lib.lathe(h, [(0.0, s * 0.06), (0.17, s * 0.06), (0.2, 0.0), (0.2, -s * 0.06)], (s * (HW + 0.01), 0.62, -1.95), m.paint, seg=16)
    # Rivets along every joint of the fighting compartment.
    for s in (-1, 1):
        for y in (ROOF - 0.045, FEN_Y + 0.08):
            tl.rivets(h, m, (s * BX, y, -1.12), (s * BX, y, 0.47), 17, 0.012, (s, 0, 0))
        for z in (-0.28, 0.47):
            tl.rivets(h, m, (s * BX, FEN_Y + 0.1, z), (s * BX, ROOF - 0.09, z), 7, 0.012, (s, 0, 0))
        lib.box(h, (s * BX, 1.22, -0.72), (0.025, 0.05, 0.18), m.paint)  # pistol port and slit
        lib.box(h, (s * (BX + 0.013), 1.22, -0.72), (0.004, 0.012, 0.13), m.black)
        tl.rivets(h, m, (s * (BX - 0.05), 0.92, -1.265), (s * (BX - 0.05), ROOF - 0.05, -1.14), 7, 0.012, (0, 0, -1))
        tl.rivets(h, m, (s * HW, 0.45, -1.7), (s * HW, 0.45, 2.0), 24, 0.011, (s, 0, 0))
    tl.rivets(h, m, (-BX + 0.05, 0.9, -1.268), (0.1, 0.9, -1.268), 9, 0.012, (0, 0, -1))
    tl.rivets(h, m, (-BX + 0.05, ROOF - 0.045, -1.14), (0.1, ROOF - 0.045, -1.14), 9, 0.012, (0, 0, -1))
    tl.rivets(h, m, (-HW + 0.05, 0.75, -2.235), (HW - 0.05, 0.75, -2.235), 14, 0.011, (0, 0, -1))
    # Fenders with stowage boxes; the leaf-spring bogie units.
    for s in (-1, 1):
        tl.fender(h, m, s, HW - 0.01, 1.235, FEN_Y, -2.0, 2.15, front=0.42, rear=0.2, step=0.75)
        lib.box(h, (s * 1.09, FEN_Y + 0.13, 1.2), (0.26, 0.24, 0.8), m.paint)
        lib.hull(h, [(s * x, FEN_Y + y, 1.2 + sz * 0.42) for sz in (-1, 1) for x, y in ((0.95, 0.25), (1.23, 0.25), (1.23, 0.265), (0.95, 0.285))], m.paint)
        for z in (0.95, 1.45):
            lib.box(h, (s * 1.222, FEN_Y + 0.2, z), (0.014, 0.09, 0.04), m.steel)
        wz = G["wheels_z"]
        for k in range(2):
            z0, z1 = wz[4 * k], wz[4 * k + 3]
            zc = (z0 + z1) / 2
            lib.hull(h, [(s * x, y, zc + sz * d) for sz in (-1, 1) for x, y, d in ((HW - 0.02, 0.58, 0.16), (HW + 0.09, 0.53, 0.13), (HW - 0.02, 0.3, 0.24), (HW + 0.09, 0.32, 0.2))], m.cast)
            for n in range(6):   # the long quarter-elliptic springs
                lib.box(h, (s * (HW + 0.13), 0.4 - n * 0.013, zc), (0.07, 0.011, (z1 - z0) * (0.98 - n * 0.13)), m.steel)
            lib.box(h, (s * (HW + 0.13), 0.36, zc), (0.09, 0.12, 0.09), m.cast)
            for j in range(2):
                bz = (wz[4 * k + 2 * j] + wz[4 * k + 2 * j + 1]) / 2
                lib.hull(h, [(s * x, y, bz + dz) for x in (HW + 0.07, HW + 0.1) for y, dz in ((0.41, -0.05), (0.41, 0.05), (0.24, -0.2), (0.24, 0.2), (0.16, -0.19), (0.16, 0.19))], m.cast)
    # Rear: the big engine louvres, the silencer across the rear deck, tow hooks.
    lib.box(h, (0.0, ROOF - 0.095, 0.9), (1.5, 0.02, 0.62), m.black, 0.07)
    for k in range(7):
        lib.box(h, (0.0, ROOF - 0.075 - k * 0.006, 0.63 + k * 0.09), (1.5, 0.035, 0.03), m.paint, 0.5)
    lib.prism(h, 0.62, [(1.2, 1.3), (ROOF - 0.03, 1.36), (ROOF - 0.07, 1.86), (1.16, 1.98)], m.paint)
    for k in range(6):
        lib.box(h, (0.0, 1.21 + k * 0.032, 1.985 - k * 0.021), (1.1, 0.016, 0.03), m.black)
    lib.lathe(h, [(0.0, -0.76), (0.08, -0.75), (0.118, -0.71), (0.12, 0.0), (0.118, 0.71), (0.08, 0.75), (0.0, 0.76)], (0, ROOF - 0.12, 2.16), m.steel, seg=22)
    for x in (-0.5, 0.5):
        lib.box(h, (x, ROOF - 0.22, 2.12), (0.04, 0.2, 0.16), m.paint)
    lib.tube(h, (0.6, ROOF - 0.12, 2.15), (0.6, ROOF + 0.06, 2.05), 0.04, m.steel, seg=8)
    for s in (-1, 1):
        lib.box(h, (s * 0.55, 0.55, 2.28), (0.08, 0.12, 0.14), m.steel)
        lib.box(h, (s * 0.55, 0.62, -2.21), (0.08, 0.12, 0.2), m.steel, -0.5)
        tl.headlight(h, m, (s * 0.72, 1.12, -1.55), r=0.08)
    tl.tools_on_fender(h, m, -1.12, FEN_Y + 0.01, -0.55, -1)
    lib.box(h, (1.13, FEN_Y + 0.08, -0.9), (0.18, 0.15, 0.45), m.paint)
    tl.tow_cable(h, m, (BX + 0.02, 1.33, -0.55), (BX + 0.02, 1.33, 0.4), r=0.012)
    h.finish(30.0, box_uv=0.6)

    soviet45.turrets(m, TP, 0.62, 0.7, 0.62, 2.47, "33", "39")
    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.075, "gap": 0.06, "hub": 0.42, "nuts": 6, "dish": 0.2}, sprocket_kw={"teeth": 14, "holes": 7, "hole_r": 0.13},
            idler_kw={"spokes": 8, "rubber": True}, horn=G["horn"])
    tl.stowage(m, ROOF - 0.08, 1.5, 0.75, False, 2.05)


if __name__ == "__main__":
    tl.run(build, "t26")
