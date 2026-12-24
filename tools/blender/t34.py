"""T-34, summer 1941: welded turret, obr. 1940 (L-11) and obr. 1941 (F-34) guns.
Reference: docs/modelos/t34.md. Game frame: +X right, +Y up, the tank faces -Z, origin on the
ground under the hull centre (as data/vehicles.json). Running gear sizes come from that file.

One .glb with separate objects, each with its origin at its pivot:
  Hull, Turret (turret ring centre), Gun_f34 / Gun_l11 (trunnions), Hatch (its hinge),
  Wheel / Sprocket / Idler (axle centre, axis X), LinkA / LinkB (one track link, +Y towards
  the wheels, length along Z), Opt_* (stowage the game shows at random).

blender -b --factory-startup -P tools/blender/t34.py -- assets/models/vehicles/t34.glb
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(HERE)
import lib  # noqa: E402

DEF = json.load(open(os.path.join(HERE, "..", "..", "data", "vehicles.json"), encoding="utf-8"))["t34"]
G = DEF["gear"]
TP = DEF["turret"]["pos"]          # turret ring centre on the roof
GUN_L = (0.0, 0.36, -0.62)         # trunnions, turret-local


def T(x, y, z):
    return (TP[0] + x, TP[1] + y, TP[2] + z)


def add(a, b, k=1.0):
    return tuple(a[i] + b[i] * k for i in range(3))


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


def build():
    lib.reset()
    paint = lib.mat_textured("Paint_4BO", lib.paint_image("t34_4bo", (0.15, 0.18, 0.08), seed=34), 0.85)
    steel = lib.mat_metal("Steel", (0.07, 0.068, 0.062), 0.6, 0.7)
    track = lib.mat_metal("Track", (0.06, 0.055, 0.05), 0.75, 0.35)
    rubber = lib.mat_plain("Rubber", (0.025, 0.025, 0.025), 0.92)
    black = lib.mat_plain("Black", (0.015, 0.015, 0.015), 0.95)
    glass = lib.mat_metal("Glass", (0.05, 0.07, 0.08), 0.15, 0.3)
    canvas = lib.mat_plain("Canvas", (0.17, 0.15, 0.085), 0.95)
    wood = lib.mat_plain("Wood", (0.17, 0.1, 0.045), 0.85)
    strap = lib.mat_plain("Strap", (0.04, 0.025, 0.012), 0.8)

    # ---------------------------------------------------------------- hull
    h = lib.Part("Hull")
    # Upper hull: glacis, sloped sponson sides over the tracks, roof, sloped rear.
    up = []
    for s in (-1, 1):
        up += [(s * 1.2, NOSE_Y, NOSE_Z), (s * 1.5, 0.98, -2.61), (s * 1.06, GL_TOP_Y, GL_TOP_Z),
               (s * 1.06, 1.5, RR_TOP[1]), (s * 1.5, 0.98, RR_BOT[1])]
    lib.hull(h, up, paint)
    # Lower hull between the tracks: the lower nose plate (53 degrees) and the rear.
    lo = []
    for s in (-1, 1):
        lo += [(s * 0.93, 0.4, -2.46), (s * 0.93, NOSE_Y, NOSE_Z), (s * 0.93, 0.98, NOSE_Z + 0.1),
               (s * 0.93, 0.4, 2.72), (s * 0.93, 0.98, 2.92)]
    lib.hull(h, lo, paint)

    # Driver's hatch on the left of the glacis, with its two periscopes.
    c = glacis(-0.42, 0.56, 0.025)
    lib.box(h, c, (0.62, 0.05, 0.5), paint, GL_ROT)
    for dx in (-0.14, 0.14):
        pc = add(glacis(-0.42 + dx, 0.66, 0.07), (0, 0, 0))
        lib.box(h, pc, (0.13, 0.07, 0.09), paint, GL_ROT)
        lib.box(h, add(pc, GL_U, -0.046), (0.1, 0.04, 0.012), glass, GL_ROT)
    # Hull DT in its ball mount, right of the glacis.
    bc = glacis(0.46, 0.5, 0.0)
    lib.lathe(h, [(0.0, -0.13), (0.1, -0.12), (0.14, -0.06), (0.15, 0.0), (0.14, 0.06), (0.1, 0.12), (0.0, 0.13)],
              add(bc, GL_N, 0.03), paint, seg=14)
    mz = add(bc, GL_N, 0.06)
    lib.tube(h, mz, add(mz, (0.0, -0.06, -1.0), 0.32), 0.03, steel, seg=10)
    lib.tube(h, add(mz, (0.0, -0.06, -1.0), 0.3), add(mz, (0.0, -0.06, -1.0), 0.42), 0.012, black, seg=8)
    # Headlight, left front of the glacis, in its bracket.
    hl = glacis(-0.92, 0.8, 0.1)
    lib.tube(h, add(hl, (0, 0, 0.06)), add(hl, (0, 0, -0.12)), 0.085, steel, seg=14)
    lib.tube(h, add(hl, (0, 0, -0.12)), add(hl, (0, 0, -0.125)), 0.075, glass, seg=14)
    lib.box(h, add(glacis(-0.92, 0.8, 0.03), (0, 0, 0)), (0.05, 0.1, 0.08), steel)
    # Tow hooks front and rear; the nose weld seam.
    for s in (-1, 1):
        lib.box(h, (s * 0.62, 0.62, -2.84), (0.08, 0.12, 0.22), steel, -0.9)
        lib.box(h, (s * 0.62, 0.62, 2.95), (0.08, 0.12, 0.16), steel)
    lib.tube(h, (-1.2, NOSE_Y, NOSE_Z - 0.005), (1.2, NOSE_Y, NOSE_Z - 0.005), 0.018, paint, seg=6)

    # Engine deck: louvred grille, the engine access hatch, air intakes along the sides.
    lib.box(h, (0.0, 1.515, 0.42), (1.0, 0.04, 0.62), paint)
    for k in range(6):
        lib.box(h, (0.0, 1.52, 0.42 + (k - 2.5) * 0.09), (0.9, 0.012, 0.012), paint)
    lib.box(h, (0.0, 1.51, 1.42), (1.2, 0.02, 1.2), black)
    for k in range(11):
        lib.box(h, (0.0, 1.53, 0.86 + k * 0.11), (1.2, 0.04, 0.03), paint, 0.5)
    for s in (-1, 1):
        lib.box(h, (s * 0.84, 1.51, 1.25), (0.26, 0.02, 1.45), black)
        for k in range(9):
            lib.box(h, (s * 0.84, 1.525, 0.6 + k * 0.16), (0.28, 0.025, 0.045), paint, 0.6)
    # Rear plate: round transmission hatch, two exhausts under armoured covers.
    rc = rear(0.0, 0.48, 0.0)
    lib.tube(h, rc, add(rc, RR_N, 0.035), 0.42, paint, seg=28)
    for k in range(12):
        a = math.tau * k / 12
        bp = add(rc, (math.cos(a) * 0.38, math.sin(a) * 0.38 * RR_U[1] * -1, math.sin(a) * 0.38 * RR_U[2] * -1))
        lib.tube(h, add(bp, RR_N, 0.03), add(bp, RR_N, 0.055), 0.018, paint, seg=6)
    for s in (-1, 1):
        ex = rear(s * 0.62, 0.62, 0.0)
        lib.tube(h, ex, add(ex, (0.0, -0.35, 1.0), 0.18), 0.075, steel, seg=12)
        lib.tube(h, add(ex, (0.0, -0.35, 1.0), 0.17), add(ex, (0.0, -0.35, 1.0), 0.19), 0.05, black, seg=12)
        lib.tube(h, add(ex, RR_N, -0.02), add(ex, RR_N, 0.12), 0.12, paint, 0.1, seg=12)
    # Tow cables along the sloped sides, with their eyes.
    for s in (-1, 1):
        x = s * 1.395
        pts = [(x, 1.12, -1.75), (x, 1.13, -0.4), (x, 1.13, 0.9), (x, 1.12, 2.0)]
        lib.path_tube(h, pts, 0.017, steel, seg=6)
        for z in (-1.82, 2.07):
            lib.tube(h, (x - s * 0.01, 1.12, z), (x + s * 0.01, 1.12, z), 0.055, steel, seg=10)
    # Storage boxes strapped on the sides behind the turret.
    for s in (-1, 1):
        lib.box(h, (s * 1.33, 1.2, 1.55), (0.14, 0.34, 0.75), paint)
        lib.box(h, (s * 1.33, 1.2, 1.55), (0.16, 0.36, 0.04), strap)
    # Front mud flaps over the idlers, rear flaps over the sprockets.
    for s in (-1, 1):
        lib.box(h, (s * 1.225, 0.97, -2.78), (0.56, 0.02, 0.36), paint, -0.25)
        lib.box(h, (s * 1.225, 0.97, 2.98), (0.56, 0.02, 0.25), paint, 0.3)
    h.finish(30.0, box_uv=0.6)

    # ---------------------------------------------------------------- turret
    t = lib.Part("Turret")
    body = []
    for s in (-1, 1):
        body += [T(s * 0.62, 0.0, -0.78), T(s * 0.86, 0.0, -0.35), T(s * 0.86, 0.0, 0.45), T(s * 0.7, 0.0, 0.62),
                 T(s * 0.4, 0.8, -0.34), T(s * 0.62, 0.8, -0.12), T(s * 0.62, 0.8, 0.5), T(s * 0.5, 0.8, 0.6)]
    lib.hull(t, body, paint)
    bustle = []
    for s in (-1, 1):
        bustle += [T(s * 0.7, 0.16, 0.42), T(s * 0.56, 0.16, 1.12), T(s * 0.52, 0.78, 0.55), T(s * 0.46, 0.7, 1.04)]
    lib.hull(t, bustle, paint)
    # Bolted rear plate for pulling the gun out.
    lib.box(t, T(0.0, 0.42, 1.115), (0.8, 0.42, 0.03), paint, -0.25)
    for s in (-1, 1):
        for y in (0.25, 0.6):
            lib.tube(t, T(s * 0.35, y, 1.11), T(s * 0.35, y, 1.15), 0.018, paint, seg=6)
    # Roof: PT-6 periscope front left, ventilator over the gun, lifting hooks.
    lib.box(t, T(-0.3, 0.88, -0.24), (0.14, 0.18, 0.2), paint)
    lib.box(t, T(-0.3, 0.92, -0.345), (0.1, 0.06, 0.012), glass)
    lib.tube(t, T(0.12, 0.8, -0.24), T(0.12, 0.87, -0.24), 0.13, paint, 0.09, seg=16)
    for s in (-1, 1):
        lib.path_tube(t, [T(s * 0.5, 0.8, 0.05), T(s * 0.5, 0.86, 0.1), T(s * 0.5, 0.8, 0.15)], 0.014, paint, seg=6)
    # Side vision slits with armoured blocks, and the pistol ports.
    for s in (-1, 1):
        lib.box(t, T(s * 0.62, 0.48, -0.3), (0.07, 0.1, 0.22), paint)
        lib.box(t, T(s * 0.66, 0.5, -0.3), (0.012, 0.02, 0.16), black)
        lib.lathe(t, [(0.0, 0.0), (0.065, 0.0), (0.065, s * 0.035), (0.0, s * 0.035)], T(s * 0.74, 0.32, 0.15), paint, seg=12)
    # Hatch ring (the hatch itself is its own object).
    lib.box(t, T(0.0, 0.805, 0.2), (1.0, 0.02, 0.86), black)
    t.finish(30.0, origin=T(0, 0, 0), box_uv=0.6)

    hatch = lib.Part("Hatch")
    hinge = T(0.0, 0.81, -0.21)
    lib.box(hatch, T(0.0, 0.83, 0.2), (0.96, 0.045, 0.82), paint)
    lib.box(hatch, T(-0.25, 0.91, 0.02), (0.11, 0.13, 0.12), paint)  # PT-4-7 periscope
    lib.box(hatch, T(-0.25, 0.95, -0.045), (0.08, 0.05, 0.012), glass)
    lib.tube(hatch, T(0.2, 0.85, 0.35), T(0.2, 0.9, 0.35), 0.07, paint, 0.05, seg=12)
    for s in (-1, 1):
        lib.tube(hatch, T(s * 0.4, 0.82, -0.21), T(s * 0.25, 0.82, -0.21), 0.03, steel, seg=8)
    hatch.finish(30.0, origin=hinge, box_uv=0.6)

    # ---------------------------------------------------------------- guns
    gp = T(*GUN_L)

    def gl(x, y, z):
        return (gp[0] + x, gp[1] + y, gp[2] + z)

    f = lib.Part("Gun_f34")
    lib.lathe(f, [(0.0, -0.36), (0.25, -0.36), (0.27, -0.33), (0.27, 0.33), (0.25, 0.36), (0.0, 0.36)], gp, paint, seg=20)
    lib.tube(f, gl(0, -0.01, -0.18), gl(0, -0.01, -0.62), 0.15, paint, 0.14, seg=16)
    lib.tube(f, gl(0, -0.01, -0.62), gl(0, -0.01, -0.66), 0.14, paint, 0.08, seg=16)
    lib.tube(f, gl(0, 0, -0.6), gl(0, 0, -3.38), 0.06, paint, 0.051, seg=14, caps=False)
    lib.tube(f, gl(0, 0, -3.37), gl(0, 0, -3.385), 0.038, black, seg=12)
    lib.tube(f, gl(-0.21, 0.03, -0.2), gl(-0.21, 0.03, -0.34), 0.03, steel, seg=8)
    lib.tube(f, gl(-0.21, 0.03, -0.33), gl(-0.21, 0.03, -0.345), 0.012, black, seg=8)
    f.finish(30.0, origin=gp, box_uv=0.6)

    l11 = lib.Part("Gun_l11")
    lib.box(l11, gl(0, 0.0, -0.16), (0.74, 0.52, 0.24), paint)
    lib.box(l11, gl(0, 0.0, -0.3), (0.62, 0.44, 0.06), paint, 0.0)
    # The armoured recoil buffer above the barrel: the L-11's give-away.
    lib.tube(l11, gl(0, 0.15, -0.28), gl(0, 0.15, -0.84), 0.105, paint, 0.1, seg=16)
    lib.tube(l11, gl(0, 0.15, -0.84), gl(0, 0.15, -0.9), 0.1, paint, 0.05, seg=16)
    lib.tube(l11, gl(0, 0, -0.3), gl(0, 0, -0.62), 0.085, paint, 0.075, seg=14)
    lib.tube(l11, gl(0, 0, -0.62), gl(0, 0, -2.48), 0.058, paint, 0.052, seg=14, caps=False)
    lib.tube(l11, gl(0, 0, -2.47), gl(0, 0, -2.485), 0.038, black, seg=12)
    lib.tube(l11, gl(-0.24, 0.03, -0.27), gl(-0.24, 0.03, -0.4), 0.03, steel, seg=8)
    lib.tube(l11, gl(-0.24, 0.03, -0.39), gl(-0.24, 0.03, -0.405), 0.012, black, seg=8)
    l11.finish(30.0, origin=gp, box_uv=0.6)

    # ---------------------------------------------------------------- running gear
    R = G["wheel_r"]
    w = lib.Part("Wheel")
    for ox in (-0.13, 0.13):
        tyre = [(R - 0.085, ox - 0.075), (R - 0.012, ox - 0.075), (R, ox - 0.055), (R, ox + 0.055),
                (R - 0.012, ox + 0.075), (R - 0.085, ox + 0.075), (R - 0.085, ox - 0.075)]
        lib.lathe(w, tyre, (0, 0, 0), rubber, seg=28)
        o = 1 if ox > 0 else -1
        disc = [(0.0, ox + o * 0.05), (0.11, ox + o * 0.065), (0.17, ox + o * 0.035), (R - 0.08, ox + o * 0.045),
                (R - 0.08, ox - o * 0.04), (0.17, ox - o * 0.03), (0.11, ox - o * 0.06), (0.0, ox - o * 0.05)]
        lib.lathe(w, disc, (0, 0, 0), paint, seg=28)
        for k in range(6):
            a = math.tau * (k + 0.5) / 6
            y, z = math.cos(a) * 0.235, math.sin(a) * 0.235
            lib.tube(w, (ox + o * 0.034, y, z), (ox + o * 0.046, y, z), 0.045, black, seg=10)
        lib.lathe(w, [(0.0, ox + o * 0.09), (0.065, ox + o * 0.09), (0.075, ox + o * 0.06)], (0, 0, 0), steel, seg=14)
    lib.tube(w, (-0.1, 0, 0), (0.1, 0, 0), 0.07, steel, seg=12)
    w.finish(40.0)

    sp = lib.Part("Sprocket")
    SR = G["sprocket"][2]
    for ox in (-0.1, 0.1):
        o = 1 if ox > 0 else -1
        lib.lathe(sp, [(0.0, ox + o * 0.03), (SR - 0.02, ox + o * 0.02), (SR, ox), (SR - 0.02, ox - o * 0.02),
                       (0.09, ox - o * 0.03), (0.0, ox - o * 0.03)], (0, 0, 0), paint, seg=24)
        for k in range(6):
            a = math.tau * k / 6
            lib.tube(sp, (ox + o * 0.028, math.cos(a) * 0.17, math.sin(a) * 0.17),
                     (ox + o * 0.034, math.cos(a) * 0.17, math.sin(a) * 0.17), 0.05, black, seg=8)
    for k in range(6):
        a = math.tau * (k + 0.5) / 6
        y, z = math.cos(a) * (SR - 0.05), math.sin(a) * (SR - 0.05)
        lib.tube(sp, (-0.1, y, z), (0.1, y, z), 0.045, steel, seg=10)
    lib.tube(sp, (-0.16, 0, 0), (0.16, 0, 0), 0.09, steel, seg=14)
    sp.finish(40.0)

    idl = lib.Part("Idler")
    IR = G["idler"][2]
    for ox in (-0.12, 0.12):
        o = 1 if ox > 0 else -1
        lib.lathe(idl, [(0.0, ox + o * 0.04), (0.1, ox + o * 0.05), (IR - 0.03, ox + o * 0.035), (IR, ox + o * 0.03),
                        (IR, ox - o * 0.03), (IR - 0.03, ox - o * 0.035), (0.0, ox - o * 0.04)], (0, 0, 0), paint, seg=24)
        for k in range(5):
            a = math.tau * k / 5
            lib.tube(idl, (ox + o * 0.042, math.cos(a) * 0.17, math.sin(a) * 0.17),
                     (ox + o * 0.05, math.cos(a) * 0.17, math.sin(a) * 0.17), 0.055, black, seg=8)
    lib.tube(idl, (-0.2, 0, 0), (0.2, 0, 0), 0.07, steel, seg=12)
    idl.finish(40.0)

    PITCH = G["pitch"]
    TW = G["track_w"]
    for name, horn in (("LinkA", True), ("LinkB", False)):
        lk = lib.Part(name)
        L = PITCH * 0.93
        lib.box(lk, (0.0, 0.0, 0.0), (TW, 0.035, L), track)
        # Waffle grousers on the outside (-Y), hinge knuckles at both ends.
        for zz in (-L * 0.25, L * 0.25):
            lib.box(lk, (0.0, -0.025, zz), (TW * 0.94, 0.02, 0.03), track)
        for xx in (-TW * 0.3, 0.0, TW * 0.3):
            lib.box(lk, (xx, -0.025, 0.0), (0.04, 0.018, L * 0.8), track)
        segs = 5
        for k in range(segs):
            x0 = -TW / 2 + TW * k / segs
            x1 = x0 + TW / segs * 0.92
            zz = (L / 2 if k % 2 == 0 else -L / 2) if horn else (-L / 2 if k % 2 == 0 else L / 2)
            lib.tube(lk, (x0, 0.0, zz), (x1, 0.0, zz), 0.022, track, seg=8)
        if horn:
            hp = []
            for sx in (-1, 1):
                hp += [(sx * 0.03, 0.015, -0.06), (sx * 0.03, 0.015, 0.06), (sx * 0.022, 0.13, -0.03), (sx * 0.022, 0.13, 0.03)]
            lib.hull(lk, hp, track)
        lk.finish(35.0)

    # ---------------------------------------------------------------- stowage, shown at random in game
    tarp = lib.Part("Opt_tarp")
    lib.tube(tarp, (-0.65, 1.66, 2.08), (0.65, 1.66, 2.08), 0.14, canvas, 0.13, seg=14)
    for x in (-0.4, 0.4):
        lib.tube(tarp, (x - 0.02, 1.66, 2.08), (x + 0.02, 1.66, 2.08), 0.145, strap, seg=14)
    tarp.finish(40.0)
    log = lib.Part("Opt_log")
    lib.tube(log, (-1.25, 1.62, 1.82), (1.25, 1.62, 1.82), 0.1, wood, 0.095, seg=10)
    log.finish(40.0)
    crate = lib.Part("Opt_crate")
    lib.box(crate, (0.55, 1.62, 0.55), (0.5, 0.22, 0.34), wood)
    lib.box(crate, (0.55, 1.62, 0.55), (0.52, 0.04, 0.36), strap)
    crate.finish(40.0)
    links = lib.Part("Opt_links")
    for k in range(3):
        c = glacis(0.0 + (k - 1) * 0.56, 0.2, 0.03)
        lib.box(links, c, (0.53, 0.04, 0.16), track, GL_ROT)
        lib.box(links, add(c, GL_N, 0.06), (0.05, 0.1, 0.1), track, GL_ROT)
    links.finish(40.0)
    bags = lib.Part("Opt_bags")
    for c in ((-0.55, 1.62, 0.6), (-0.3, 1.6, 0.75)):
        lib.hull(bags, [(c[0] + dx, c[1] + dy, c[2] + dz)
                        for dx in (-0.16, 0.16) for dy in (-0.08, 0.08) for dz in (-0.12, 0.12)]
                 + [(c[0], c[1] + 0.13, c[2]), (c[0] + 0.2, c[1], c[2])], canvas)
    bags.finish(25.0)


if __name__ == "__main__":
    out = lib.out_path(os.path.join(HERE, "..", "..", "assets", "models", "vehicles", "t34.glb"))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    build()
    import tank_lib
    tank_lib.weather()
    lib.export(out, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
