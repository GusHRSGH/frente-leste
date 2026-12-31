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


def details(h, m):
    """What makes the hull read as riveted plate and not as boxes."""
    # stern: angle irons, the two doors to the engine, starter cover, number-plate lamp
    zs = lambda y: 2.3 - (0.8 - y) * 0.23
    for y in (0.5, 0.76):
        tl.rivets(h, m, (-0.86, y, zs(y)), (0.86, y, zs(y)), 16, 0.012, (0, 0, 1))
    for s in (-1, 1):
        lib.hull(h, [(s * x, y, zs(y) + d) for x in (0.12, 0.44) for y in (0.54, 0.73) for d in (-0.01, 0.016)], m.paint)
        for y in (0.58, 0.69):
            lib.tube(h, (s * 0.44, y - 0.025, zs(y) + 0.015), (s * 0.44, y + 0.025, zs(y) + 0.015), 0.012, m.steel, seg=8)
        lib.path_tube(h, [(s * 0.70, 0.64, 2.27), (s * 0.70, 0.52, 2.38), (s * 0.80, 0.52, 2.38), (s * 0.80, 0.64, 2.27)], 0.016, m.steel, seg=8)
        # angle iron along the foot of the fighting compartment and up its corners
        lib.box(h, (s * 1.035, FEN_Y + 0.035, -0.36), (0.035, 0.05, 1.72), m.paint)
        for z in (-1.13, 0.50):
            lib.box(h, (s * 1.026, 1.17, z), (0.014, 0.50, 0.05), m.paint)
        tl.rivets(h, m, (s * 0.90, 1.05, 0.62), (s * 0.90, 1.05, 2.0), 13, 0.011, (s, 0, 0))
        # struts of the track guards
        for z in (-1.75, 1.95):
            lib.tube(h, (s * 0.93, 0.62, z), (s * 1.20, FEN_Y - 0.03, z), 0.012, m.steel, seg=6)
        # boxes: straps, padlock hasp, a rib pressed in the lid
        for z in (0.93, 1.47):
            lib.box(h, (s * 1.09, FEN_Y + 0.275, z), (0.27, 0.010, 0.035), m.steel)
        lib.box(h, (s * 1.226, FEN_Y + 0.19, 1.2), (0.02, 0.06, 0.05), m.steel)
        # grab rail on the side of the compartment
        lib.path_tube(h, [(s * 1.02, 1.335, -1.0), (s * 1.07, 1.335, -1.0), (s * 1.07, 1.335, -0.80), (s * 1.02, 1.335, -0.80)], 0.010, m.steel, seg=6)
        lib.path_tube(h, [(s * 0.72, 1.02, -1.42), (s * 0.80, 1.10, -1.48), (s * 0.72, 1.12, -1.50)], 0.012, m.steel, seg=6)      # lamp stays
    # spare road wheel lying on the engine deck's cover, spare shoes on the glacis under a bar
    c = (0.38, ROOF - 0.075, 1.60)
    lib.lathe_y(h, [(0.03, 0.0), (0.15, 0.0), (0.155, 0.01), (0.155, 0.07), (0.145, 0.08), (0.115, 0.08), (0.11, 0.05), (0.05, 0.03), (0.05, 0.09), (0.03, 0.09)], c, m.rubber if hasattr(m, "rubber") else m.black, seg=24)
    lib.lathe_y(h, [(0.0, 0.0), (0.112, 0.0), (0.112, 0.055), (0.05, 0.035), (0.05, 0.095), (0.0, 0.095)], c, m.paint, seg=24)
    g = lambda x, z, d: (x, 0.80 + (z + 2.24) * 0.2115 + d, z)
    for k in range(7):
        x = -0.36 + k * 0.12
        lib.hull(h, [g(x + a, -2.08 + b, d) for a in (-0.048, 0.048) for b in (-0.11, 0.11) for d in (0.004, 0.030)], m.track)
        lib.hull(h, [g(x + a, -2.08 + b, d) for a in (-0.02, 0.02) for b, d in ((-0.03, 0.03), (0.03, 0.03), (0, 0.08))], m.track)
    lib.tube(h, g(-0.46, -2.13, 0.045), g(0.46, -2.13, 0.045), 0.010, m.steel, seg=6)
    # engine deck: filler caps, hinges and handles of the doors
    for x in (-0.62, 0.62):
        lib.lathe_y(h, [(0, 0), (0.07, 0), (0.07, 0.025), (0.05, 0.04), (0, 0.04)], (x, ROOF - 0.115, 1.32), m.cast, seg=16)
    for x in (-0.3, 0.3):
        lib.box(h, (x, ROOF - 0.045, 1.42), (0.14, 0.02, 0.05), m.steel)
    lib.box(h, (0.0, ROOF - 0.05, 1.60), (0.012, 0.03, 0.46), m.black, 0.08)
    # silencer: straps and the pipe that feeds it
    for x in (-0.52, 0.52):
        lib.tube(h, (x - 0.02, ROOF - 0.12, 2.16), (x + 0.02, ROOF - 0.12, 2.16), 0.128, m.steel, seg=20)
    lib.path_tube(h, [(-0.62, ROOF - 0.10, 1.75), (-0.70, ROOF - 0.04, 1.92), (-0.68, ROOF - 0.08, 2.10)], 0.04, m.steel, seg=10)
    # horn and signal lamp beside the driver, wire run in its tube
    lib.lathe(h, [(0, -0.05), (0.055, -0.05), (0.03, 0.0), (0.03, 0.06), (0, 0.06)], (0.80, 1.22, -1.27), m.steel, seg=14)
    lib.path_tube(h, [(0.72, 1.06, -1.52), (0.80, 1.00, -1.36), (0.84, 1.04, -1.27)], 0.008, m.black, seg=5)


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
    details(h, m)
    h.finish(30.0, box_uv=0.6)

    soviet45.turrets(m, TP, 0.62, 0.7, 0.62, 2.47, "33", "39")
    tl.gear(m, G, wheel_kw={"holes": 0, "tyre_w": 0.075, "gap": 0.06, "hub": 0.42, "nuts": 6, "dish": 0.2}, sprocket_kw={"teeth": 14, "holes": 7, "hole_r": 0.13},
            idler_kw={"spokes": 8, "rubber": True}, horn=G["horn"])
    tl.stowage(m, ROOF - 0.08, 1.5, 0.75, False, 2.05)


if __name__ == "__main__":
    tl.run(build, "t26")
