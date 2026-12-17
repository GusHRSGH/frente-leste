"""T-40 (amphibious, 12.7 mm DShK) and T-60 (20 mm TNSh), the Soviet light scouts of 1941.
Reference: docs/modelos/t40.md. Conventions as t34.py / tank_lib.py. The output name picks the tank:

blender -b --factory-startup -P tools/blender/t40.py -- assets/models/vehicles/t40.glb
blender -b --factory-startup -P tools/blender/t40.py -- assets/models/vehicles/t60.glb
"""
import math
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
import tank_lib as tl  # noqa: E402
from tank_lib import add  # noqa: E402

VID = "t60" if "t60" in os.path.basename(lib.out_path("t40.glb")) else "t40"
D = tl.vdef(VID)
G = D["gear"]
TP = D["turret"]["pos"]
ROOF = D["hull_height"]


def T(x, y, z):
    return (TP[0] + x, TP[1] + y, TP[2] + z)


def turret(m, r, h, gun_y):
    """Faceted (eight-sided) turret, its hatch and the gun mount; returns the gun pivot."""
    t = lib.Part("Turret")
    lib.lathe_y(t, [(0.0, 0.0), (r, 0.0), (r * 0.9, h), (0.0, h)], T(0, 0, 0), m.paint, seg=8, sz=1.12)
    for k in range(3):
        a = math.pi / 2 + (k - 1) * 0.9
        p = T(math.cos(a) * r * 0.95, h * 0.55, math.sin(a) * r * 1.07)
        lib.box(t, p, (0.08, 0.025, 0.08), m.black)
    lib.box(t, T(-0.2, h + 0.04, -0.25), (0.1, 0.08, 0.12), m.paint)
    lib.box(t, T(-0.2, h + 0.06, -0.31), (0.07, 0.03, 0.01), m.glass)
    lib.box(t, T(0.0, h + 0.003, 0.12), (0.5, 0.008, 0.46), m.black)
    t.finish(30.0, origin=T(0, 0, 0), box_uv=0.6)
    hatch = lib.Part("Hatch")
    lib.box(hatch, T(0.0, h + 0.02, 0.12), (0.48, 0.035, 0.44), m.paint)
    lib.tube(hatch, T(-0.12, h + 0.01, -0.1), T(0.12, h + 0.01, -0.1), 0.02, m.steel, seg=8)
    hatch.finish(30.0, origin=T(0.0, h + 0.01, -0.1), box_uv=0.6)
    return T(0.0, gun_y, -r * 1.12 + 0.12)


def mount(g, m, gp, w=0.42, hh=0.3):
    lib.lathe(g, [(0.0, -w / 2), (hh * 0.55, -w / 2), (hh * 0.6, -w / 2 + 0.03), (hh * 0.6, w / 2 - 0.03),
                  (hh * 0.55, w / 2), (0.0, w / 2)], gp, m.paint, seg=14)
    lib.hull(g, [add(gp, (sx * w * 0.55, sy * hh * 0.5, z)) for sx in (-1, 1) for sy in (-1, 1) for z in (-0.05, -0.14)], m.paint)


def build_t40(m):
    h = lib.Part("Hull")
    # Lower hull between the tracks, the boat-shaped upper hull over them (it floats).
    lib.prism(h, 0.85, [(0.3, -1.6), (0.7, -2.02), (0.86, -2.06), (ROOF, -1.15), (ROOF, 1.7), (0.86, 2.02),
                        (0.42, 1.88), (0.3, 1.55)], m.paint)
    lib.prism(h, 1.16, [(0.8, -1.95), (0.86, -2.06), (ROOF, -1.15), (ROOF, 1.7), (0.86, 2.02), (0.8, 1.98)], m.paint)
    gl_a = math.atan2(ROOF - 0.86, -1.15 - -2.06)
    # Driver's hatch with visor in the middle of the glacis; the folding trim vane.
    lib.box(h, (0.0, 1.22, -1.43), (0.5, 0.05, 0.42), m.paint, -(math.pi / 2 - gl_a))
    lib.box(h, (0.0, 1.27, -1.62), (0.22, 0.02, 0.01), m.black)
    lib.box(h, (0.0, 0.98, -1.88), (1.9, 0.025, 0.3), m.paint, -(math.pi / 2 - gl_a) - 0.12)
    for s in (-1, 1):
        tl.headlight(h, m, (s * 0.75, 1.05, -1.78), r=0.065)
        lib.box(h, (s * 0.45, 0.6, -2.0), (0.08, 0.1, 0.16), m.steel, -0.8)
    # Engine deck on the right: grille and access plate; exhaust; rear: the propeller and rudder.
    lib.box(h, (0.45, ROOF + 0.01, 0.6), (0.6, 0.02, 0.9), m.black)
    for k in range(7):
        lib.box(h, (0.45, ROOF + 0.02, 0.22 + k * 0.125), (0.6, 0.025, 0.025), m.paint, 0.5)
    lib.box(h, (-0.4, ROOF + 0.01, 1.2), (0.7, 0.02, 0.6), m.paint)
    lib.tube(h, (0.75, 1.1, 1.85), (0.75, 1.1, 2.15), 0.05, m.steel, seg=8)
    lib.tube(h, (0.0, 0.48, 1.78), (0.0, 0.48, 2.06), 0.06, m.steel, seg=10)
    for k in range(3):
        a = math.tau * k / 3
        lib.box(h, (math.cos(a) * 0.11, 0.48 + math.sin(a) * 0.11, 2.04), (0.05 + abs(math.cos(a)) * 0.12,
                0.05 + abs(math.sin(a)) * 0.12, 0.02), m.steel)
    lib.box(h, (0.0, 0.52, 2.2), (0.02, 0.3, 0.2), m.paint)
    lib.box(h, (0.0, 0.7, 1.98), (0.5, 0.02, 0.4), m.paint)
    tl.tow_cable(h, m, (-1.17, 1.15, -0.9), (-1.17, 1.15, 1.4), r=0.012)
    h.finish(30.0, box_uv=0.6)

    gp = turret(m, 0.56, 0.46, 0.22)
    g = lib.Part("Gun_dshk")
    mount(g, m, gp, 0.5, 0.28)
    # DShK: finned barrel and muzzle brake; the coaxial DT on its left.
    lib.tube(g, add(gp, (0.06, 0, -0.12)), add(gp, (0.06, 0, -0.55)), 0.05, m.paint, seg=12)
    lib.tube(g, add(gp, (0.06, 0, -0.55)), add(gp, (0.06, 0, -1.42)), 0.018, m.steel, seg=8, caps=False)
    for k in range(7):
        z = -0.62 - k * 0.055
        lib.tube(g, add(gp, (0.06, 0, z)), add(gp, (0.06, 0, z - 0.012)), 0.032, m.steel, seg=10)
    lib.tube(g, add(gp, (0.06, 0, -1.38)), add(gp, (0.06, 0, -1.46)), 0.03, m.steel, seg=10)
    lib.tube(g, add(gp, (-0.12, 0, -0.12)), add(gp, (-0.12, 0, -0.42)), 0.025, m.steel, seg=8)
    lib.tube(g, add(gp, (-0.12, 0, -0.41)), add(gp, (-0.12, 0, -0.425)), 0.011, m.black, seg=8)
    g.finish(30.0, origin=gp, box_uv=0.6)


def build_t60(m):
    h = lib.Part("Hull")
    lib.prism(h, 0.8, [(0.3, -1.55), (0.62, -2.0), (0.78, -2.02), (ROOF, -0.85), (ROOF, 1.65), (0.82, 2.0),
                       (0.42, 1.88), (0.3, 1.55)], m.paint)
    gl_a = math.atan2(ROOF - 0.78, -0.85 - -2.02)
    # The driver's raised cab in the middle front.
    lib.prism(h, 0.32, [(ROOF - 0.25, -1.45), (ROOF + 0.22, -1.0), (ROOF + 0.22, -0.55), (ROOF - 0.05, -0.55)], m.paint)
    lib.box(h, (0.0, ROOF + 0.1, -1.24), (0.22, 0.02, 0.01), m.black)
    # Fenders out over the tracks with their mud flaps.
    for s in (-1, 1):
        lib.box(h, (s * 0.96, 0.8, 0.0), (0.34, 0.012, 3.95), m.paint)
        lib.box(h, (s * 0.96, 0.72, -1.95), (0.34, 0.012, 0.3), m.paint, -0.5)
        lib.box(h, (s * 1.125, 0.79, 0.0), (0.012, 0.04, 3.95), m.paint)
        tl.headlight(h, m, (s * 0.65, 0.98, -1.75), r=0.06)
        lib.box(h, (s * 0.45, 0.55, -1.98), (0.08, 0.1, 0.16), m.steel, -0.8)
    lib.box(h, (0.45, ROOF + 0.01, 0.7), (0.6, 0.02, 0.9), m.black)
    for k in range(7):
        lib.box(h, (0.45, ROOF + 0.02, 0.32 + k * 0.125), (0.6, 0.025, 0.025), m.paint, 0.5)
    lib.box(h, (-0.4, ROOF + 0.01, 1.2), (0.6, 0.02, 0.6), m.paint)
    lib.tube(h, (0.6, 1.0, 1.85), (0.6, 1.0, 2.1), 0.05, m.steel, seg=8)
    lib.box(h, (0.95, 0.88, 0.4), (0.15, 0.15, 0.6), m.paint)
    tl.tools_on_fender(h, m, -0.98, 0.81, 0.3, -1)
    h.finish(30.0, box_uv=0.6)

    gp = turret(m, 0.55, 0.44, 0.22)
    g = lib.Part("Gun_tnsh")
    mount(g, m, gp, 0.46, 0.26)
    # TNSh: a long thin barrel in a protective jacket; DT on the left.
    lib.tube(g, add(gp, (0.05, 0, -0.12)), add(gp, (0.05, 0, -0.75)), 0.04, m.paint, 0.035, seg=12)
    lib.tube(g, add(gp, (0.05, 0, -0.75)), add(gp, (0.05, 0, -1.65)), 0.016, m.steel, seg=8, caps=False)
    lib.tube(g, add(gp, (0.05, 0, -1.6)), add(gp, (0.05, 0, -1.66)), 0.022, m.steel, seg=8)
    lib.tube(g, add(gp, (-0.12, 0, -0.12)), add(gp, (-0.12, 0, -0.4)), 0.025, m.steel, seg=8)
    lib.tube(g, add(gp, (-0.12, 0, -0.39)), add(gp, (-0.12, 0, -0.405)), 0.011, m.black, seg=8)
    g.finish(30.0, origin=gp, box_uv=0.6)


def build():
    m = tl.Mats(tl.SOVIET_4BO, seed=40 if VID == "t40" else 60)
    if VID == "t40":
        build_t40(m)
    else:
        build_t60(m)
    tl.gear(m, G, wheel_kw={"holes": 5, "tyre_w": 0.08, "gap": 0.05}, sprocket_kw={"teeth": 14},
            idler_kw={"spokes": 5}, horn=G["horn"])
    tl.stowage(m, ROOF, 1.2, 0.6, False)


if __name__ == "__main__":
    tl.run(build, VID)
