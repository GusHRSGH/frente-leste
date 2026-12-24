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
    if VID == "t40":     # a plain cone
        lib.lathe_y(t, [(0.0, 0.0), (r, 0.0), (r * 0.86, h - 0.02), (r * 0.83, h), (0.0, h)], T(0, 0, 0), m.paint, seg=48, sz=1.06)
        for k in range(22):
            a = math.tau * k / 22
            tl.rivets(t, m, T(math.cos(a) * r * 0.99, 0.05, math.sin(a) * r * 1.05), T(0, 0, 0), 1, 0.011, (math.cos(a), 0.2, math.sin(a)))
    else:                # eight welded plates, flat to the sides
        def octo(q):
            c = q / math.cos(math.pi / 8)
            return [(math.sin(a) * c, -math.cos(a) * c * 1.1) for a in [math.pi / 8 + math.pi / 4 * k for k in range(8)]]
        tl.shell(t, TP, [(0.0, octo(r)), (h, octo(r * 0.87))], m.paint)
        for (x0, z0), (x1, z1) in zip(octo(r), octo(r * 0.87)):
            tl.seam(t, m, T(x0, 0.01, z0), T(x1, h - 0.02, z1), 0.01)
    lib.lathe_y(t, [(0.0, -0.01), (r * 0.94, -0.01), (r * 0.94, 0.03), (0.0, 0.03)], T(0, 0, 0), m.steel, seg=36)
    for s in (-1, 1):
        lib.path_tube(t, [T(s * 0.34, h, -0.3), T(s * 0.34, h + 0.05, -0.28), T(s * 0.34, h + 0.05, -0.2), T(s * 0.34, h, -0.18)], 0.011, m.steel, seg=8)
    for k in range(3):
        a = math.pi / 2 + (k - 1) * 0.9
        p = T(math.cos(a) * r * 0.95, h * 0.55, math.sin(a) * r * 1.07)
        lib.box(t, p, (0.08, 0.025, 0.08), m.black)
    lib.tube(t, T(-0.2, h, -0.25), T(-0.2, h + 0.03, -0.25), 0.08, m.cast, 0.07, seg=16)
    lib.tube(t, T(-0.2, h + 0.03, -0.25), T(-0.2, h + 0.11, -0.25), 0.045, m.paint, seg=14)
    lib.box(t, T(-0.2, h + 0.08, -0.292), (0.055, 0.035, 0.012), m.glass)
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
    # The bow narrows in plan to the width between the tracks.
    sl = (ROOF - 0.86) / (2.06 - 1.15)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in ((0.85, 0.82, -1.98), (0.85, 0.86, -2.06), (1.16, 0.82, -1.48), (1.16, 0.86 + 0.58 * sl, -1.48),
             (1.12, ROOF, -1.15), (1.12, ROOF, 1.7), (1.16, 1.2, 1.82), (1.16, 0.82, 1.9), (0.95, 0.82, 2.0), (0.95, 0.86, 2.02))], m.paint)
    gl_a = math.atan2(ROOF - 0.86, -1.15 - -2.06)
    # Driver's hatch with visor in the middle of the glacis; the folding trim vane.
    lib.box(h, (0.0, 1.22, -1.43), (0.5, 0.05, 0.42), m.paint, -(math.pi / 2 - gl_a))
    lib.box(h, (0.0, 1.27, -1.62), (0.22, 0.02, 0.01), m.black)
    lib.box(h, (0.0, 0.98, -1.88), (1.66, 0.025, 0.3), m.paint, -(math.pi / 2 - gl_a) - 0.12)
    for s in (-1, 1):
        for a, b in (((s * 0.85, 0.86, -2.06), (s * 1.16, 0.86 + 0.58 * sl, -1.48)), ((s * 1.16, 0.86 + 0.58 * sl, -1.48), (s * 1.12, ROOF, -1.15)), ((s * 1.12, ROOF, -1.15), (s * 1.12, ROOF, 1.7))):
            tl.seam(h, m, a, b, 0.01)
        lib.box(h, (s * 1.165, 0.88, 0.1), (0.02, 0.05, 3.1), m.paint)
        tl.fender(h, m, s, 0.87, 1.13, 0.81, -1.62, -1.4, front=0.34, rear=0.0)
        tl.rivets(h, m, (s * 1.128, ROOF - 0.05, -1.0), (s * 1.128, ROOF - 0.05, 1.6), 16, 0.011, (s, 0, 0))
        tl.side_visor(h, m, (s * 1.165, 1.22, -0.95), s, 0.2, 0.09)
        tl.headlight(h, m, (s * 0.75, 1.13, -1.72), r=0.065)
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
    lib.hull(h, [(sx * a, ROOF - 0.25 + 0.47 * t + o * 0.7, -1.45 + 0.45 * t - o * 0.7) for sx in (-1, 1) for a, t, o in ((0.24, 0.2, 0.0), (0.24, 0.9, 0.0), (0.22, 0.24, 0.035), (0.22, 0.86, 0.035))], m.cast)
    lib.hull(h, [(sx * 0.13, ROOF - 0.25 + 0.47 * t + o * 0.7, -1.45 + 0.45 * t - o * 0.7) for sx in (-1, 1) for t in (0.62, 0.67) for o in (0.03, 0.04)], m.black)
    # Fenders out over the tracks with their mud flaps.
    for s in (-1, 1):
        tl.fender(h, m, s, 0.79, 1.13, 0.815, -1.72, 1.75, front=0.34, rear=0.2, step=0.8)
        tl.seam(h, m, (s * 0.8, 0.78, -2.02), (s * 0.8, ROOF, -0.85), 0.01)
        tl.seam(h, m, (s * 0.8, ROOF, -0.85), (s * 0.8, ROOF, 1.65), 0.01)
        tl.headlight(h, m, (s * 0.6, 1.07, -1.66), r=0.06)
        lib.box(h, (s * 0.45, 0.55, -1.98), (0.08, 0.1, 0.16), m.steel, -0.8)
    lib.box(h, (0.45, ROOF + 0.01, 0.7), (0.6, 0.02, 0.9), m.black)
    for k in range(7):
        lib.box(h, (0.45, ROOF + 0.02, 0.32 + k * 0.125), (0.6, 0.025, 0.025), m.paint, 0.5)
    lib.box(h, (-0.4, ROOF + 0.01, 1.2), (0.6, 0.02, 0.6), m.paint)
    lib.tube(h, (0.6, 1.0, 1.85), (0.6, 1.0, 2.1), 0.05, m.steel, seg=8)
    lib.box(h, (0.95, 0.88, 0.4), (0.15, 0.15, 0.6), m.paint)
    tl.tools_on_fender(h, m, -0.98, 0.82, -0.1, -1)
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
    tl.gear(m, G, wheel_kw={"holes": 8, "hole_r": 0.1, "tyre_w": 0.08, "gap": 0.05, "hub": 0.3, "nuts": 6}, sprocket_kw={"teeth": 14, "holes": 6, "hole_r": 0.13},
            idler_kw={"spokes": 6, "rubber": True}, horn=G["horn"])
    tl.stowage(m, ROOF, 1.2, 0.6, False, 1.68)


if __name__ == "__main__":
    tl.run(build, VID, 1024)
