"""T-34, summer 1941: welded turret, obr. 1940 (L-11) and obr. 1941 (F-34) guns.
Reference: docs/modelos/t34.md. Game frame: +X right, +Y up, the tank faces -Z, origin on the
ground under the hull centre (as data/vehicles.json). Running gear sizes come from that file.

One .glb with separate objects, each with its origin at its pivot:
  Hull, Turret (turret ring centre), Gun_f34 / Gun_l11 (trunnions), Hatch (its hinge),
  Wheel / Sprocket / Idler (axle centre, axis X), LinkA / LinkB (one track link, +Y towards
  the wheels, length along Z), Opt_* (stowage the game shows at random).

blender -b --factory-startup -P tools/blender/t34.py -- assets/models/vehicles/t34.glb
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(HERE)
import lib  # noqa: E402
import tank_lib as tl  # noqa: E402
from tank_lib import add  # noqa: E402

DEF = tl.vdef("t34")
G = DEF["gear"]
TP = DEF["turret"]["pos"]          # turret ring centre on the roof
GUN_L = (0.0, 0.34, -0.66)         # trunnions, turret-local
TH = 0.7                           # turret roof


def T(x, y, z):
    return (TP[0] + x, TP[1] + y, TP[2] + z)


# The upper glacis: from the nose edge up to the roof, 60 degrees from vertical.
NOSE_Y, NOSE_Z = 0.78, -2.96
GL_TOP_Y, GL_TOP_Z = 1.5, -1.71
GL_LEN = math.hypot(GL_TOP_Y - NOSE_Y, GL_TOP_Z - NOSE_Z)
GL_U = (0.0, (GL_TOP_Y - NOSE_Y) / GL_LEN, (GL_TOP_Z - NOSE_Z) / GL_LEN)
GL_N = (0.0, GL_U[2], -GL_U[1])     # outward: up and forward
GL_ROT = math.atan2(GL_N[2], GL_N[1])


def glacis(x, t, off=0.0):
    p = (x, NOSE_Y + GL_U[1] * GL_LEN * t, NOSE_Z + GL_U[2] * GL_LEN * t)
    return add(p, GL_N, off)


# The upper rear plate, 47 degrees.
RR_TOP = (1.5, 2.3)
RR_BOT = (0.98, 2.86)
RR_LEN = math.hypot(RR_TOP[0] - RR_BOT[0], RR_TOP[1] - RR_BOT[1])
RR_U = (0.0, (RR_BOT[0] - RR_TOP[0]) / RR_LEN, (RR_BOT[1] - RR_TOP[1]) / RR_LEN)
RR_N = (0.0, -RR_U[2], RR_U[1])
RR_N = (0.0, abs(RR_N[1]), abs(RR_N[2]))


def rear(x, t, off=0.0):
    p = (x, RR_TOP[0] + RR_U[1] * RR_LEN * t, RR_TOP[1] + RR_U[2] * RR_LEN * t)
    return add(p, RR_N, off)


# The sloped side over the tracks: from the roof (x 1.06) down to the sponson edge (x 1.44).
SX0, SX1, SPY = 1.06, 1.44, 0.98
SL = math.hypot(SX1 - SX0, 1.5 - SPY)
SN = ((1.5 - SPY) / SL, (SX1 - SX0) / SL)     # outward normal (x, y) of the right side


def side(s, t, z, off=0.0):
    """A point on the sloped side s; t = 0 at the bottom edge, 1 at the roof."""
    return (s * (SX1 + (SX0 - SX1) * t + SN[0] * off), SPY + (1.5 - SPY) * t + SN[1] * off, z)


def side_plate(part, s, t0, t1, z0, z1, off, mat, o0=0.0):
    lib.hull(part, [side(s, t, z, o) for t in (t0, t1) for z in (z0, z1) for o in (o0, off)], mat)


def on(fn, x, t, w, ln, h, mat, part, taper=0.0):
    """A slab lying on the glacis / rear plate: w across, ln along the slope, h thick."""
    g = GL_LEN if fn is glacis else RR_LEN
    lib.hull(part, [fn(x + sx * (w / 2 - k * taper), t + st * (ln / 2 - k * taper) / g, k * h) for sx in (-1, 1) for st in (-1, 1) for k in (0, 1)], mat)


def build():
    m = tl.Mats(tl.SOVIET_4BO, seed=34)

    # ---------------------------------------------------------------- hull
    h = lib.Part("Hull")
    # Upper hull: glacis, sloped sponson sides over the tracks, roof, sloped rear.
    up = []
    for s in (-1, 1):
        up += [(s * 0.95, NOSE_Y, NOSE_Z), (s * SX1, SPY, -2.61), (s * SX0, GL_TOP_Y, GL_TOP_Z),
               (s * SX0, 1.5, RR_TOP[1]), (s * SX1, SPY, RR_BOT[1])]
    lib.hull(h, up, m.paint)
    lo = []
    for s in (-1, 1):
        lo += [(s * 0.93, 0.4, -2.46), (s * 0.93, NOSE_Y, NOSE_Z), (s * 0.93, 0.98, NOSE_Z + 0.1),
               (s * 0.93, 0.4, 2.72), (s * 0.93, 0.98, 2.92)]
    lib.hull(h, lo, m.paint)
    # The nose beam that joins the two bow plates, and the interlocked plate joints of the glacis.
    lib.tube(h, (-0.95, NOSE_Y - 0.01, NOSE_Z + 0.025), (0.95, NOSE_Y - 0.01, NOSE_Z + 0.025), 0.06, m.cast, seg=14)
    for s in (-1, 1):
        tl.seam(h, m, glacis(s * 0.97, 0.02, 0.002), (s * SX1, SPY, -2.61))
        tl.seam(h, m, (s * SX1, SPY, -2.61), (s * SX0, 1.5, GL_TOP_Z), 0.012)
        tl.seam(h, m, (s * SX1, SPY, RR_BOT[1]), (s * SX0, 1.5, RR_TOP[1]), 0.012)
        tl.seam(h, m, (s * SX0, 1.5, GL_TOP_Z), (s * SX0, 1.5, RR_TOP[1]))
    tl.seam(h, m, (-SX0, 1.5, GL_TOP_Z), (SX0, 1.5, GL_TOP_Z), 0.012)
    # Narrow track guards along the sponson edge, curving down over idler and sprocket.
    for s in (-1, 1):
        tl.fender(h, m, s, 0.96, 1.5, 0.985, -2.6, 2.86, front=0.4, rear=0.24, step=1.3)

    # Driver's hatch: a thick cast lid with two armoured periscope hoods, hinges and splash strip.
    dx, dt = -0.42, 0.56
    on(glacis, dx, dt, 0.7, 0.62, 0.022, m.cast, h, 0.015)
    on(glacis, dx, dt, 0.6, 0.52, 0.06, m.cast, h, 0.03)
    for ox in (-0.14, 0.14):
        lib.hull(h, [glacis(dx + ox + sx * 0.075, dt + a, o) for sx in (-1, 1) for a, o in ((0.02, 0.05), (0.13, 0.05), (0.05, 0.13), (0.11, 0.13))], m.cast)
        lib.hull(h, [glacis(dx + ox + sx * 0.05, dt + a, o) for sx in (-1, 1) for a, o in ((0.022, 0.066), (0.037, 0.112), (0.03, 0.062), (0.045, 0.108))], m.glass)
        lib.tube(h, glacis(dx + ox * 1.4 - 0.05, dt + 0.21, 0.035), glacis(dx + ox * 1.4 + 0.05, dt + 0.21, 0.035), 0.03, m.steel, seg=10)
    # Hull DT: bulged armoured housing over the ball.
    bc = glacis(0.46, 0.52, 0.0)
    rings = [(0.0, 0.215), (0.05, 0.205), (0.1, 0.165), (0.135, 0.11)]
    u2 = GL_U
    for (h0, r0), (h1, r1) in zip(rings, rings[1:]):
        lib.tube(h, add(bc, GL_N, h0), add(bc, GL_N, h1), r0, m.cast, r1, seg=26, caps=h1 == 0.135)
    mz = add(bc, GL_N, 0.09)
    lib.lathe(h, [(math.sin(math.pi * k / 8) * 0.095, -math.cos(math.pi * k / 8) * 0.095) for k in range(9)], add(mz, (0, 0.0, -0.05)), m.cast, seg=16)
    d = (0.0, -0.06, -1.0)
    lib.tube(h, add(mz, d, 0.1), add(mz, d, 0.34), 0.026, m.steel, seg=10)
    lib.tube(h, add(mz, d, 0.33), add(mz, d, 0.47), 0.012, m.steel, seg=8)
    # Headlight in its bracket, horn, towing hooks, spare-link brackets.
    tl.headlight(h, m, glacis(-0.93, 0.74, 0.17), r=0.09)
    hn = glacis(-0.72, 0.8, 0.0)
    lib.tube(h, add(hn, (0, 0.03, 0)), add(hn, (0, 0.05, -0.1)), 0.03, m.steel, 0.045, seg=12)
    for s in (-1, 1):
        for z0, z1, y in ((NOSE_Z + 0.16, NOSE_Z - 0.04, 0.62), (2.8, 2.98, 0.62)):
            for ox in (-0.035, 0.035):
                lib.hull(h, [(s * 0.64 + ox + t, y + dy, z) for t in (-0.014, 0.014) for dy, z in ((0.09, z0), (-0.09, z0), (0.06, z1), (-0.03, z1))], m.cast)
            lib.tube(h, (s * 0.64 - 0.06, y + 0.015, z1 * 0.96 + z0 * 0.04), (s * 0.64 + 0.06, y + 0.015, z1 * 0.96 + z0 * 0.04), 0.02, m.steel, seg=8)
        lib.tube(h, glacis(s * 0.3, 0.1, 0.02), glacis(s * 0.3, 0.1, 0.07), 0.022, m.steel, seg=8)

    # Roof: bolted plate behind the turret, engine access hatch with its bulge, side intake louvres,
    # the big mesh-covered radiator outlet at the rear.
    lib.box(h, (0.0, 1.503, 0.55), (1.95, 0.018, 0.4), m.paint)
    for k in range(10):
        lib.tube(h, (-0.9 + k * 0.2, 1.508, 0.4), (-0.9 + k * 0.2, 1.522, 0.4), 0.018, m.paint, 0.01, seg=8)
    lib.box(h, (0.0, 1.512, 1.12), (0.86, 0.035, 0.66), m.paint)
    lib.hull(h, [(sx * a, y, 1.12 + sz * b) for sx in (-1, 1) for sz in (-1, 1) for a, b, y in ((0.32, 0.24, 1.525), (0.26, 0.18, 1.575))], m.paint)
    for k in range(6):
        lib.box(h, (0.0, 1.572, 0.97 + k * 0.06), (0.44, 0.02, 0.02), m.black)
    for sx in (-0.38, 0.38):
        lib.tube(h, (sx - 0.05, 1.54, 0.8), (sx + 0.05, 1.54, 0.8), 0.025, m.steel, seg=10)
    for s in (-1, 1):
        lib.box(h, (s * 0.78, 1.512, 1.2), (0.42, 0.03, 0.98), m.paint)
        lib.box(h, (s * 0.78, 1.526, 1.2), (0.34, 0.008, 0.88), m.black)
        for k in range(9):
            lib.box(h, (s * 0.78, 1.538, 0.8 + k * 0.1), (0.34, 0.045, 0.012), m.paint, 0.65)
    lib.box(h, (0.0, 1.512, 1.98), (1.72, 0.03, 0.52), m.paint)
    lib.box(h, (0.0, 1.526, 1.98), (1.6, 0.008, 0.42), m.black)
    for k in range(22):
        lib.box(h, (-0.78 + k * 0.0743, 1.533, 1.98), (0.008, 0.01, 0.42), m.steel)
    for k in range(7):
        lib.box(h, (0.0, 1.537, 1.79 + k * 0.063), (1.6, 0.01, 0.008), m.steel)
    for sx in (-0.4, 0.4):
        lib.box(h, (sx, 1.535, 1.98), (0.04, 0.02, 0.5), m.paint)

    # Rear plate: round transmission hatch with its bolts, two exhausts under cast covers, hinges.
    rc = rear(0.0, 0.5, 0.0)
    lib.tube(h, rc, add(rc, RR_N, 0.03), 0.32, m.cast, 0.31, seg=36)
    lib.tube(h, add(rc, RR_N, 0.03), add(rc, RR_N, 0.045), 0.2, m.cast, 0.18, seg=28)
    for k in range(14):
        a = math.tau * k / 14
        bp = rear(math.cos(a) * 0.275, 0.5 + math.sin(a) * 0.275 / RR_LEN, 0.028)
        lib.tube(h, bp, add(bp, RR_N, 0.018), 0.019, m.steel, 0.013, seg=8)
    for s in (-1, 1):
        ex = rear(s * 0.6, 0.6, 0.0)
        for (o0, r0), (o1, r1) in zip(((0.0, 0.17), (0.03, 0.165), (0.09, 0.12)), ((0.03, 0.165), (0.09, 0.12), (0.13, 0.1))):
            lib.tube(h, add(ex, RR_N, o0), add(ex, RR_N, o1), r0, m.cast, r1, seg=22, caps=False)
        dn = (0.0, -0.42, 1.0)
        lib.tube(h, add(ex, RR_N, 0.02), add(add(ex, RR_N, 0.05), dn, 0.2), 0.07, m.steel, seg=16)
        lib.tube(h, add(add(ex, RR_N, 0.05), dn, 0.196), add(add(ex, RR_N, 0.05), dn, 0.203), 0.055, m.black, seg=14)
        for k in range(5):
            bp = rear(s * (0.12 + k * 0.2), 0.05, 0.0)
            lib.tube(h, bp, add(bp, RR_N, 0.014), 0.017, m.paint, 0.01, seg=8)
            bp = rear(s * (0.12 + k * 0.2), 0.95, 0.0)
            lib.tube(h, bp, add(bp, RR_N, 0.014), 0.017, m.paint, 0.01, seg=8)
        lib.tube(h, rear(s * 0.95 - 0.09, 1.0, 0.02), rear(s * 0.95 + 0.09, 1.0, 0.02), 0.035, m.cast, seg=12)
    # Sides: tow cable, grab rails, tool box and long stowage boxes on the guards.
    for s in (-1, 1):
        a, b = side(s, 0.62, -1.5, 0.03), side(s, 0.62, 0.55, 0.03)
        tl.tow_cable(h, m, a, b, r=0.016)
        side_plate(h, s, 0.02, 0.5, 0.95, 1.75, 0.16, m.paint)
        side_plate(h, s, 0.0, 0.52, 0.94, 1.76, 0.172, m.paint, 0.15)
        for z in (1.12, 1.58):
            side_plate(h, s, 0.0, 0.54, z - 0.018, z + 0.018, 0.18, m.steel)
        for z in (-0.9, 0.2, 2.15):
            lib.path_tube(h, [side(s, 0.86, z - 0.14, 0.0), side(s, 0.86, z - 0.14, 0.05), side(s, 0.86, z + 0.14, 0.05), side(s, 0.86, z + 0.14, 0.0)], 0.012, m.steel, seg=8)
    side_plate(h, 1, 0.04, 0.36, -1.9, -1.3, 0.13, m.paint)
    # Saw and shovel on the left guard.
    lib.tube(h, side(-1, 0.25, -1.75, 0.045), side(-1, 0.25, -0.95, 0.045), 0.017, m.wood, seg=8)
    side_plate(h, -1, 0.12, 0.38, -2.02, -1.75, 0.05, m.steel, 0.035)
    side_plate(h, -1, 0.1, 0.3, -0.7, 0.35, 0.035, m.steel, 0.02)
    # Suspension arms' bump stops seen between the wheels.
    for s in (-1, 1):
        for z in G["wheels_z"]:
            lib.tube(h, (s * 0.92, 0.5, z + 0.12), (s * 1.0, 0.5, z + 0.12), 0.11, m.steel, 0.09, seg=14)
    h.finish(32.0)

    # ---------------------------------------------------------------- turret
    t = lib.Part("Turret")
    bot = tl.outline([(0.36, -0.98), (0.66, -0.84), (0.86, -0.38), (0.87, 0.3), (0.74, 0.62), (0.4, 0.74)], 0.2, 5)
    top = tl.outline([(0.25, -0.66), (0.42, -0.58), (0.58, -0.26), (0.6, 0.34), (0.54, 0.62), (0.4, 0.72)], 0.14, 5)
    tl.shell(t, TP, [(0.0, bot), (TH, top)], m.paint, 0.025)
    b0 = tl.outline([(0.6, 0.1), (0.73, 0.62), (0.6, 1.16)], 0.1, 5)
    b1 = tl.outline([(0.42, 0.1), (0.52, 0.62), (0.46, 0.98)], 0.08, 5)
    tl.shell(t, TP, [(0.17, b0), (TH, b1)], m.paint, 0.025)
    # Turret race guard, welds, the bolted rear plate for pulling the gun out.
    lib.lathe_y(t, [(0.0, -0.012), (0.86, -0.012), (0.86, 0.03), (0.0, 0.03)], T(0, 0, 0), m.cast, seg=48)

    def back(x, y, off):
        k = (y - 0.17) / (TH - 0.17)
        return T(x, y + off * 0.3, 1.16 - 0.18 * k + off * 0.95)
    lib.hull(t, [back(sx * (0.37 - 0.05 * yy), 0.27 + 0.32 * yy, o) for sx in (-1, 1) for yy in (0, 1) for o in (0.0, 0.028)], m.paint)
    for sx in (-1, 1):
        for y in (0.3, 0.43, 0.56):
            lib.tube(t, back(sx * 0.31, y, 0.026), back(sx * 0.31, y, 0.045), 0.019, m.steel, 0.013, seg=8)

    def tside(s, y, z, off=0.0):
        k = y / TH
        return T(s * (0.865 - 0.27 * k + off * 0.93), y + off * 0.36, z)
    for s in (-1, 1):
        # Vision block with its slit, pistol port plug below it, grab rail.
        lib.hull(t, [tside(s, y, z, o) for o, y0, y1, z0, z1 in ((0.0, 0.38, 0.54, -0.3, -0.06), (0.05, 0.4, 0.52, -0.27, -0.09)) for y in (y0, y1) for z in (z0, z1)], m.cast)
        lib.hull(t, [tside(s, y, z, o) for o in (0.045, 0.053) for y in (0.45, 0.468) for z in (-0.25, -0.11)], m.black)
        lib.tube(t, tside(s, 0.25, -0.02, 0.0), tside(s, 0.25, -0.02, 0.03), 0.062, m.cast, 0.054, seg=18)
        lib.tube(t, tside(s, 0.25, -0.02, 0.03), tside(s, 0.25, -0.02, 0.045), 0.02, m.steel, seg=10)
        lib.path_tube(t, [T(s * 0.47, TH - 0.01, 0.8), T(s * 0.47, TH + 0.055, 0.83), T(s * 0.47, TH + 0.055, 0.91), T(s * 0.47, TH - 0.03, 0.94)], 0.015, m.steel, seg=8)
        lib.path_tube(t, [T(s * 0.42, TH - 0.01, -0.44), T(s * 0.42, TH + 0.055, -0.42), T(s * 0.42, TH + 0.055, -0.34), T(s * 0.42, TH - 0.01, -0.32)], 0.015, m.steel, seg=8)
    # Roof: PT-6 periscope, ventilator dome, hatch coaming.
    lib.tube(t, T(-0.3, TH - 0.01, -0.36), T(-0.3, TH + 0.05, -0.36), 0.1, m.cast, 0.09, seg=20)
    lib.tube(t, T(-0.3, TH + 0.05, -0.36), T(-0.3, TH + 0.17, -0.36), 0.066, m.paint, 0.06, seg=16)
    lib.box(t, T(-0.3, TH + 0.125, -0.42), (0.075, 0.055, 0.02), m.glass)
    for (y0, r0), (y1, r1) in zip(((-0.01, 0.13), (0.035, 0.125), (0.06, 0.09)), ((0.035, 0.125), (0.06, 0.09), (0.07, 0.03))):
        lib.tube(t, T(0.14, TH + y0, -0.4), T(0.14, TH + y1, -0.4), r0, m.cast, r1, seg=22, caps=y1 == 0.07)
    lib.box(t, T(0.0, TH + 0.004, 0.22), (1.0, 0.02, 0.86), m.black)
    t.finish(32.0, origin=T(0, 0, 0))

    hatch = lib.Part("Hatch")
    hinge = T(0.0, TH + 0.02, -0.19)
    lib.hull(hatch, [T(sx * a, TH + y, 0.22 + sz * b) for sx in (-1, 1) for sz in (-1, 1) for a, b, y in ((0.48, 0.41, 0.012), (0.48, 0.41, 0.032), (0.46, 0.39, 0.045))], m.paint)
    # Pressed stiffening, the PT-4-7 periscope under its hood, signal port and grab handles.
    lib.hull(hatch, [T(0.1 + sx * a, TH + y, 0.3 + sz * b) for sx in (-1, 1) for sz in (-1, 1) for a, b, y in ((0.28, 0.22, 0.04), (0.25, 0.19, 0.06))], m.paint)
    lib.tube(hatch, T(-0.27, TH + 0.04, 0.03), T(-0.27, TH + 0.08, 0.03), 0.1, m.cast, 0.085, seg=20)
    lib.tube(hatch, T(-0.27, TH + 0.08, 0.03), T(-0.27, TH + 0.18, 0.03), 0.06, m.paint, 0.054, seg=16)
    lib.box(hatch, T(-0.27, TH + 0.14, -0.025), (0.07, 0.05, 0.02), m.glass)
    lib.tube(hatch, T(0.18, TH + 0.055, 0.34), T(0.18, TH + 0.085, 0.34), 0.055, m.cast, 0.045, seg=16)
    for s in (-1, 1):
        lib.tube(hatch, T(s * 0.42, TH + 0.025, -0.19), T(s * 0.24, TH + 0.025, -0.19), 0.032, m.steel, seg=12)
        lib.path_tube(hatch, [T(s * 0.36, TH + 0.04, 0.52), T(s * 0.36, TH + 0.075, 0.54), T(s * 0.22, TH + 0.075, 0.54), T(s * 0.22, TH + 0.04, 0.52)], 0.01, m.steel, seg=8)
    hatch.finish(35.0, origin=hinge)

    # ---------------------------------------------------------------- guns
    gp = T(*GUN_L)

    def gl(x, y, z):
        return (gp[0] + x, gp[1] + y, gp[2] + z)

    def barrel(part, z0, z1, r0, r1):
        lib.tube(part, gl(0, 0, z0), gl(0, 0, z1), r0, m.paint, r1, seg=20, caps=False)
        # Bored muzzle: a rounded lip and the dark bore.
        lib.tube(part, gl(0, 0, z1), gl(0, 0, z1 - 0.012), r1, m.steel, r1 - 0.007, seg=20, caps=False)
        lib.tube(part, gl(0, 0, z1 - 0.012), gl(0, 0, z1 + 0.25), r1 - 0.007, m.steel, 0.038, seg=20, caps=False)
        lib.tube(part, gl(0, 0, z1 + 0.02), gl(0, 0, z1 + 0.026), 0.039, m.black, seg=20)

    def coax(part, x):
        lib.tube(part, gl(x, 0.02, -0.16), gl(x, 0.02, -0.31), 0.055, m.cast, 0.04, seg=16)
        lib.tube(part, gl(x, 0.02, -0.3), gl(x, 0.02, -0.4), 0.024, m.steel, seg=10)
        lib.tube(part, gl(x, 0.02, -0.4), gl(x, 0.02, -0.47), 0.011, m.steel, seg=8)
        lib.tube(part, gl(-x, 0.06, -0.2), gl(-x, 0.06, -0.3), 0.045, m.cast, 0.036, seg=14)
        lib.tube(part, gl(-x, 0.06, -0.296), gl(-x, 0.06, -0.303), 0.02, m.black, seg=10)

    f = lib.Part("Gun_f34")
    # Cast, rolled mantlet and the tapering armoured sleeve round the recuperators.
    lib.lathe(f, [(0.0, -0.4), (0.2, -0.4), (0.26, -0.37), (0.285, -0.3), (0.29, 0.0), (0.285, 0.3), (0.26, 0.37), (0.2, 0.4), (0.0, 0.4)], gp, m.cast, seg=36)
    lib.loft(f, [(gp[2] + z, lib.section(gp[0], gp[1] + a, gp[1] - b, w, n=24, sq=0.35)) for z, a, b, w in
                 ((-0.12, 0.23, 0.22, 0.24), (-0.34, 0.185, 0.18, 0.18), (-0.6, 0.16, 0.155, 0.155), (-0.66, 0.145, 0.14, 0.14), (-0.69, 0.095, 0.09, 0.09))], m.cast)
    for k in range(6):
        a = math.tau * (k + 0.5) / 6
        lib.tube(f, gl(math.cos(a) * 0.118, math.sin(a) * 0.12, -0.65), gl(math.cos(a) * 0.118, math.sin(a) * 0.12, -0.69), 0.014, m.steel, seg=6)
    barrel(f, -0.6, -3.34, 0.062, 0.05)
    coax(f, -0.24)
    f.finish(35.0, origin=gp)

    l11 = lib.Part("Gun_l11")
    lib.lathe(l11, [(0.0, -0.4), (0.2, -0.4), (0.26, -0.37), (0.285, -0.3), (0.29, 0.0), (0.285, 0.3), (0.26, 0.37), (0.2, 0.4), (0.0, 0.4)], gp, m.cast, seg=36)
    lib.hull(l11, [gl(sx * a, sy * b, z) for sx in (-1, 1) for sy in (-1, 1) for a, b, z in ((0.33, 0.24, -0.1), (0.31, 0.22, -0.29), (0.27, 0.18, -0.33))], m.cast)
    # The armoured recoil buffer above the barrel: the L-11's give-away.
    for z0, z1, r0, r1 in ((-0.28, -0.8, 0.112, 0.106), (-0.8, -0.87, 0.106, 0.085), (-0.87, -0.9, 0.085, 0.04)):
        lib.tube(l11, gl(0, 0.13, z0), gl(0, 0.13, z1), r0, m.cast, r1, seg=24, caps=z1 == -0.9)
    lib.tube(l11, gl(0, 0, -0.3), gl(0, 0, -0.62), 0.1, m.cast, 0.085, seg=22)
    barrel(l11, -0.6, -2.44, 0.06, 0.052)
    coax(l11, -0.22)
    l11.finish(35.0, origin=gp)

    # ---------------------------------------------------------------- running gear
    tl.road_wheel(m, G["wheel_r"], tyre_w=0.16, gap=0.1, holes=0, ribs=10, hub=0.24, hub_out=1.0, nuts=8, rim_nuts=10, dish=0.0)
    tl.sprocket(m, G["sprocket"][2], 0.2, teeth=0, rollers=6, holes=6, hole_r=0.13, hub=0.36, hub_out=0.08)
    tl.idler(m, G["idler"][2], 0.24, spokes=5, rim_w=0.045)

    PITCH = G["pitch"]
    TW = G["track_w"]
    for name, horn in (("LinkA", True), ("LinkB", False)):
        lk = lib.Part(name)
        L = PITCH * 0.95
        lib.box(lk, (0.0, 0.004, 0.0), (TW * 0.99, 0.022, L * 0.86), m.track)
        # Waffle: raised rim and cross ribs on the ground side, hinge knuckles at both ends.
        for zz in (-L * 0.36, 0.0, L * 0.36):
            lib.box(lk, (0.0, -0.02, zz), (TW * 0.97, 0.026, 0.016), m.track)
        for k in range(6):
            lib.box(lk, (TW * (k / 5 - 0.5) * 0.95, -0.018, 0.0), (0.018, 0.024, L * 0.72), m.track)
        segs = 7
        for k in range(segs):
            x0 = -TW / 2 + TW * k / segs
            zz = (L / 2 if k % 2 == 0 else -L / 2) if horn else (-L / 2 if k % 2 == 0 else L / 2)
            lib.tube(lk, (x0 + 0.003, 0.0, zz), (x0 + TW / segs - 0.003, 0.0, zz), 0.021, m.track, seg=10)
        if horn:
            hp = []
            for sx in (-1, 1):
                hp += [(sx * 0.034, 0.01, -0.066), (sx * 0.034, 0.01, 0.066), (sx * 0.026, 0.1, -0.05), (sx * 0.026, 0.1, 0.05),
                       (sx * 0.018, 0.135, -0.022), (sx * 0.018, 0.135, 0.022)]
            lib.hull(lk, hp, m.track)
        lk.finish(35.0)

    # ---------------------------------------------------------------- stowage, shown at random in game
    tarp = lib.Part("Opt_tarp")
    tl.bedroll(tarp, m, (0.0, 1.65, 2.2), 1.35, 0.125)
    tarp.finish(50.0)
    lg = lib.Part("Opt_log")
    tl.log(lg, m, (0.0, 1.63, 1.86), 2.2, 0.095)
    lg.finish(50.0)
    cr = lib.Part("Opt_crate")
    tl.crate(cr, m, (0.62, 1.63, 0.62), (0.52, 0.2, 0.32))
    cr.finish(40.0)
    links = lib.Part("Opt_links")
    for k in range(3):
        x = 0.1 + (k - 1) * 0.58
        on(glacis, x, 0.16, 0.54, 0.16, 0.03, m.track, links)
        for zt in (-0.045, 0.0, 0.045):
            on(glacis, x, 0.16 + zt, 0.52, 0.016, 0.052, m.track, links)
        if k % 2:
            lib.hull(links, [glacis(x + sx * a, 0.16 + st * b, o) for sx in (-1, 1) for st in (-1, 1) for a, b, o in ((0.034, 0.045, 0.02), (0.02, 0.018, 0.15))], m.track)
    links.finish(40.0)
    bags = lib.Part("Opt_bags")
    tl.bag(bags, m, (-0.55, 1.61, 0.62), (0.52, 0.26, 0.32), 0.25)
    tl.bag(bags, m, (-0.2, 1.6, 0.72), (0.44, 0.22, 0.28), -0.5)
    bags.finish(60.0)


if __name__ == "__main__":
    tl.run(build, "t34")
