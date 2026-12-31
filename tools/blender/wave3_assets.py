"""Builds all Wave 3 Eastern Front assets in Blender 4.3 (Cycles OPTIX GPU):
  - 8 articulated emplaced/towable Field Guns (Carriage / Shield / Gun) + baked PBR + 8 chiaroscuro portraits
  - 2 real 3D WWII Aircraft (Ju-87 Stuka + IL-2 Sturmovik with spinning Prop) + baked PBR
  - 4 dramatic dark WWII chiaroscuro Fire Support 2D portraits (support_katyusha, support_nebelwerfer, support_stuka, support_il2)

Usage:
  blender -b --factory-startup -P tools/blender/wave3_assets.py -- all
  (or guns, air, portraits, or the names of single guns: mg34_tripod flak38 aa37)
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(HERE)
import lib  # noqa: E402
import tank_lib as tl  # noqa: E402
import tank_finish  # noqa: E402

OUT_VEH = os.path.abspath(os.path.join(HERE, "..", "..", "assets", "models", "vehicles"))
OUT_PORT = os.path.abspath(os.path.join(HERE, "..", "..", "assets", "ui", "unit_portraits"))

DUNKELGELB = (0.28, 0.23, 0.12)
LUFT_GREEN = (0.11, 0.14, 0.10)   # RLM 70/71 dark splinter green
SOVIET_AIR = (0.14, 0.19, 0.10)   # AMT-4 WWII Soviet aviation green


def gun_wheel(part, m, x_pos, r, w=0.11, spokes=8):
    """Artillery carriage rubber-tired steel wheel centered at (x_pos, r, 0)."""
    hw = w * 0.5
    prof = [
        (r * 0.62, x_pos - hw * 0.85), (r * 0.86, x_pos - hw), (r, x_pos - hw * 0.7),
        (r, x_pos + hw * 0.7), (r * 0.86, x_pos + hw), (r * 0.62, x_pos + hw * 0.85),
    ]
    lib.lathe(part, prof, (0.0, r, 0.0), m.rubber, seg=24)
    lib.lathe(part, [(0.0, x_pos - hw * 0.6), (r * 0.64, x_pos - hw * 0.6),
                     (r * 0.64, x_pos + hw * 0.6), (0.0, x_pos + hw * 0.6)], (0.0, r, 0.0), m.paint, seg=22)
    lib.lathe(part, [(0.0, x_pos - hw * 0.9), (r * 0.20, x_pos - hw * 0.9),
                     (r * 0.20, x_pos + hw * 0.9), (0.0, x_pos + hw * 0.9)], (0.0, r, 0.0), m.steel, seg=14)
    for k in range(spokes):
        a = math.tau * k / spokes
        lib.tube(part, (x_pos + (hw * 0.52 if x_pos >= 0 else -hw * 0.52), r + math.cos(a) * r * 0.22, math.sin(a) * r * 0.22),
                 (x_pos + (hw * 0.52 if x_pos >= 0 else -hw * 0.52), r + math.cos(a) * r * 0.56, math.sin(a) * r * 0.56),
                 0.016, m.steel, seg=6)


def split_trails(part, m, axle_y, spread_x, length, r_tube=0.055):
    """Two heavy split-trail legs angling backward (+Z) with anchor spades."""
    for s in (-1, 1):
        p0 = (s * 0.22, axle_y, 0.14)
        p1 = (s * spread_x, 0.09, length)
        lib.tube(part, p0, p1, r_tube, m.paint, r_tube * 0.85, seg=10)
        # Anchor spade digging into earth
        lib.box(part, (s * (spread_x + 0.03), 0.06, length + 0.10), (0.24, 0.22, 0.045), m.steel, -0.35)
        # Towing lunette handle
        lib.tube(part, (s * (spread_x - 0.08), 0.16, length - 0.22),
                 (s * (spread_x + 0.10), 0.16, length - 0.22), 0.018, m.steel, seg=8)


def muzzle_brake(part, m, tip, r_outer, length=0.26):
    x, y, z = tip
    lib.tube(part, (x, y, z), (x, y, z - length * 0.36), r_outer, m.paint, r_outer, seg=16)
    lib.tube(part, (x, y, z - length * 0.36), (x, y, z - length * 0.64), r_outer * 0.70, m.black, seg=14)
    lib.tube(part, (x, y, z - length * 0.64), (x, y, z - length), r_outer, m.paint, r_outer, seg=16)
    lib.tube(part, (x, y, z - length), (x, y, z - length - 0.01), r_outer * 0.52, m.black, seg=12)


# =========================================================================
# 1. 3.7 cm PaK 36 (DE)
# =========================================================================
def build_pak36():
    m = tl.Mats(tl.GERMAN_GREY, seed=36)
    c = lib.Part("Hull")
    gun_wheel(c, m, -0.78, 0.42, 0.11, 6)
    gun_wheel(c, m, 0.78, 0.42, 0.11, 6)
    lib.tube(c, (-0.78, 0.42, 0.0), (0.78, 0.42, 0.0), 0.045, m.steel, seg=10)
    lib.box(c, (0.0, 0.50, 0.02), (0.46, 0.16, 0.38), m.paint)
    split_trails(c, m, 0.44, 0.82, 2.05, 0.044)
    c.finish(30.0, box_uv=0.5)

    sh = lib.Part("Shield")
    # Iconic sloped two-piece German PaK 36 shield with central gun embrasure
    for s in (-1, 1):
        lib.hull(sh, [(s * x, y, z) for x, y, z in (
            (0.14, 0.40, -0.34), (0.74, 0.40, -0.18), (0.14, 1.12, -0.02), (0.64, 1.06, 0.10),
            (0.14, 0.40, -0.30), (0.74, 0.40, -0.14), (0.14, 1.12, 0.02), (0.64, 1.06, 0.14))], m.paint)
    lib.box(sh, (0.0, 0.44, -0.30), (0.42, 0.24, 0.03), m.paint)
    sh.finish(30.0, origin=(0, 0, 0), box_uv=0.5)

    gy = 0.74
    g = lib.Part("Gun")
    lib.box(g, (0.0, gy, 0.16), (0.20, 0.20, 0.52), m.steel)
    lib.box(g, (0.0, gy - 0.11, -0.22), (0.15, 0.12, 0.72), m.paint)
    lib.tube(g, (0.0, gy, -0.06), (0.0, gy, -1.78), 0.042, m.paint, 0.028, seg=14)
    lib.tube(g, (0.0, gy, -1.78), (0.0, gy, -1.79), 0.018, m.black, seg=10)
    g.finish(30.0, origin=(0, gy, 0), box_uv=0.5)


# =========================================================================
# 2. 7.5 cm PaK 40 (DE, 1942+)
# =========================================================================
def build_pak40():
    m = tl.Mats(DUNKELGELB, seed=40)
    c = lib.Part("Hull")
    gun_wheel(c, m, -0.98, 0.50, 0.14, 8)
    gun_wheel(c, m, 0.98, 0.50, 0.14, 8)
    lib.tube(c, (-0.98, 0.50, 0.0), (0.98, 0.50, 0.0), 0.060, m.steel, seg=12)
    lib.box(c, (0.0, 0.60, 0.04), (0.64, 0.22, 0.52), m.paint)
    split_trails(c, m, 0.52, 1.08, 2.85, 0.062)
    c.finish(30.0, box_uv=0.5)

    sh = lib.Part("Shield")
    # Iconic wide, steeply-sloped angled double-plate PaK 40 gun shield!
    for s in (-1, 1):
        lib.hull(sh, [(s * x, y, z) for x, y, z in (
            (0.18, 0.38, -0.52), (0.98, 0.42, -0.18), (0.18, 1.38, 0.06), (0.86, 1.26, 0.26),
            (0.18, 0.38, -0.46), (0.98, 0.42, -0.12), (0.18, 1.38, 0.12), (0.86, 1.26, 0.32))], m.paint)
    lib.box(sh, (0.0, 0.48, -0.44), (0.56, 0.28, 0.04), m.paint)
    sh.finish(30.0, origin=(0, 0, 0), box_uv=0.5)

    gy = 0.88
    g = lib.Part("Gun")
    lib.box(g, (0.0, gy, 0.32), (0.28, 0.28, 0.74), m.steel)
    lib.box(g, (0.0, gy - 0.15, -0.42), (0.22, 0.16, 1.18), m.paint)
    lib.tube(g, (0.0, gy, -0.05), (0.0, gy, -1.05), 0.11, m.paint, 0.088, seg=16)
    lib.tube(g, (0.0, gy, -1.05), (0.0, gy, -3.15), 0.072, m.paint, 0.056, seg=16, caps=False)
    muzzle_brake(g, m, (0.0, gy, -3.15), 0.106, 0.32)
    g.finish(30.0, origin=(0, gy, 0), box_uv=0.5)


# =========================================================================
# 3. 2 cm FlaK 38 AA/AUTOCANNON (DE)
# =========================================================================
def build_flak38():
    m = tl.Mats(tl.GERMAN_GREY, seed=38)
    c = lib.Part("Hull")
    # Distinctive triangular German 3-legged leveling pedestal base
    lib.lathe_y(c, [(0.0, 0.10), (0.48, 0.10), (0.48, 0.34), (0.34, 0.40), (0.0, 0.40)], (0, 0, 0), m.paint, seg=18)
    for k in range(3):
        a = math.tau * k / 3.0 + math.pi / 6.0
        ex, ez = math.sin(a) * 1.25, math.cos(a) * 1.25
        lib.tube(c, (math.sin(a) * 0.35, 0.22, math.cos(a) * 0.35), (ex, 0.14, ez), 0.068, m.paint, 0.055, seg=10)
        lib.lathe_y(c, [(0.0, 0.0), (0.18, 0.0), (0.18, 0.07), (0.0, 0.07)], (ex, 0.0, ez), m.steel, seg=12)
        lib.tube(c, (ex, 0.07, ez), (ex, 0.36, ez), 0.032, m.steel, seg=8)
    c.finish(30.0, box_uv=0.5)

    sh = lib.Part("Shield")
    lib.lathe_y(sh, [(0.0, 0.40), (0.42, 0.40), (0.42, 0.56), (0.0, 0.56)], (0, 0, 0), m.steel, seg=18)
    # Twin upright turret cheeks + armored split AA gun shield + gunner seat
    for s in (-1, 1):
        lib.box(sh, (s * 0.24, 0.88, 0.04), (0.07, 0.62, 0.38), m.paint)
        lib.hull(sh, [(s * x, y, z) for x, y, z in (
            (0.14, 0.56, -0.44), (0.76, 0.58, -0.22), (0.14, 1.46, -0.18), (0.68, 1.38, -0.02),
            (0.14, 0.56, -0.40), (0.76, 0.58, -0.18), (0.14, 1.46, -0.14), (0.68, 1.38, 0.02))], m.paint)
    lib.box(sh, (0.34, 0.82, 0.56), (0.34, 0.06, 0.32), m.steel)  # gunner seat
    lib.tube(sh, (0.34, 0.50, 0.32), (0.34, 0.82, 0.56), 0.028, m.steel, seg=8)
    sh.finish(30.0, origin=(0, 0, 0), box_uv=0.5)

    gy = 1.06
    g = lib.Part("Gun")
    lib.box(g, (0.0, gy, 0.08), (0.20, 0.24, 0.68), m.steel)
    lib.box(g, (-0.28, gy + 0.04, 0.02), (0.36, 0.16, 0.14), m.paint)  # horizontal 20-rd mag box
    lib.tube(g, (0.0, gy, -0.26), (0.0, gy, -0.62), 0.030, m.steel, 0.026, seg=14)
    lib.tube(g, (0.0, gy, -0.60), (0.0, gy, -1.98), 0.020, m.steel, 0.014, seg=14)
    lib.tube(g, (0.0, gy, -1.97), (0.0, gy, -2.14), 0.015, m.steel, 0.028, seg=14)  # conical flash hider
    g.finish(30.0, origin=(0, gy, 0), box_uv=0.5)


# =========================================================================
# 4. sMG 34 LAFETTE TRIPOD (DE)
# =========================================================================
def _cradle(p, m, y, z0, z1):
    """The Lafette's cradle: two pressed rails with their cross members and the spring housing."""
    for s in (-1, 1):
        lib.box(p, (s * 0.052, y, (z0 + z1) / 2), (0.014, 0.046, z1 - z0), m.paint)
        lib.box(p, (s * 0.052, y - 0.026, (z0 + z1) / 2), (0.030, 0.007, z1 - z0), m.paint)
    for k in range(5):
        z = z0 + 0.03 + (z1 - z0 - 0.06) * k / 4
        lib.tube(p, (-0.052, y - 0.004, z), (0.052, y - 0.004, z), 0.009, m.steel, seg=8)
    lib.tube(p, (0.0, y - 0.034, z0 + 0.10), (0.0, y - 0.034, z1 - 0.16), 0.017, m.steel, seg=12)


def _leg(p, m, a, b, r=0.019, spade=True):
    """A telescoping leg: thick outer tube, thin inner one, a clamp between them, a spade at the end."""
    q = [a[i] + (b[i] - a[i]) * 0.56 for i in range(3)]
    lib.tube(p, a, q, r, m.paint, seg=12)
    lib.tube(p, q, b, r * 0.72, m.steel, seg=10)
    e = [a[i] + (b[i] - a[i]) * 0.60 for i in range(3)]
    w = [a[i] + (b[i] - a[i]) * 0.53 for i in range(3)]
    lib.tube(p, w, e, r * 1.35, m.paint, seg=12)
    lib.tube(p, (q[0] - 0.045, q[1], q[2]), (q[0] + 0.045, q[1], q[2]), 0.007, m.steel, seg=8)
    if spade:
        lib.lathe_y(p, [(0.0, 0.0), (0.050, 0.0), (0.050, 0.012), (0.018, 0.024), (0.0, 0.024)], (b[0], 0.0, b[2]), m.steel, seg=14)
        lib.box(p, (b[0], 0.018, b[2] + 0.028), (0.060, 0.030, 0.012), m.steel, -0.5)


def build_mg34_tripod():
    """Lafette 34, set up for a kneeling gunner. The MG 34 itself is the one the men carry
    (def "weapon_model"); "Folded" is the mount on the second man's back."""
    m = tl.Mats(tl.GERMAN_GREY, seed=34)
    c = lib.Part("Hull")
    top = 0.60
    _leg(c, m, (0.0, top, -0.16), (0.0, 0.02, -0.86), 0.021)
    for s in (-1, 1):
        _leg(c, m, (s * 0.075, top - 0.02, 0.10), (s * 0.47, 0.02, 0.66))
        lib.tube(c, (s * 0.075, top - 0.02, 0.10), (0.0, top - 0.02, 0.05), 0.016, m.steel, seg=8)
        # back pads on the front leg
        lib.box(c, (s * 0.062, 0.39, -0.44), (0.080, 0.170, 0.030), m.canvas, 0.86)
    lib.lathe_y(c, [(0.0, top - 0.05), (0.075, top - 0.05), (0.090, top - 0.02), (0.090, top + 0.012), (0.0, top + 0.012)], (0, 0, 0.0), m.paint, seg=20)
    lib.box(c, (0.0, top - 0.02, -0.10), (0.085, 0.055, 0.15), m.paint)
    # the traversing bar across the rear legs
    lib.tube(c, (-0.24, 0.40, 0.33), (0.24, 0.40, 0.33), 0.012, m.steel, seg=10)
    # ammunition boxes, one of them open
    for bx, bz in ((-0.40, 0.02), (-0.52, 0.30)):
        lib.box(c, (bx, 0.095, bz), (0.105, 0.185, 0.36), m.paint)
        lib.box(c, (bx, 0.192, bz), (0.112, 0.014, 0.37), m.paint)
        lib.tube(c, (bx, 0.208, bz - 0.06), (bx, 0.208, bz + 0.06), 0.008, m.steel, seg=8)
        lib.box(c, (bx, 0.12, bz - 0.184), (0.03, 0.05, 0.010), m.steel)
    c.finish(30.0, box_uv=0.4)

    sh = lib.Part("Shield")
    # the arc on which it swings, the elevating gear with its handwheel, the grip with the trigger
    lib.lathe_y(sh, [(0.0, top + 0.012), (0.060, top + 0.012), (0.050, top + 0.070), (0.0, top + 0.070)], (0, 0, 0), m.steel, seg=16)
    lib.box(sh, (0.0, top + 0.075, 0.12), (0.070, 0.022, 0.42), m.paint)
    lib.tube(sh, (0.0, top + 0.07, 0.30), (0.0, top + 0.17, 0.30), 0.014, m.steel, seg=10)
    lib.lathe(sh, [(0.0, 0.055), (0.050, 0.055), (0.050, 0.070), (0.0, 0.070)], (0.0, top + 0.09, 0.30), m.steel, seg=16)
    sh.finish(30.0, origin=(0, 0, 0), box_uv=0.4)

    gy = 0.82
    g = lib.Part("Gun")
    _cradle(g, m, gy - 0.075, -0.34, 0.33)
    lib.box(g, (0.0, gy - 0.048, -0.31), (0.060, 0.050, 0.030), m.steel)
    lib.box(g, (0.0, gy - 0.10, 0.30), (0.040, 0.050, 0.060), m.steel)
    # MGZ 34 sight on its bracket, to the left
    lib.box(g, (-0.085, gy - 0.02, 0.12), (0.045, 0.020, 0.030), m.steel)
    lib.box(g, (-0.105, gy + 0.045, 0.12), (0.045, 0.110, 0.055), m.paint)
    lib.tube(g, (-0.105, gy + 0.085, 0.155), (-0.105, gy + 0.085, 0.215), 0.016, m.black, 0.021, seg=12)
    lib.tube(g, (-0.105, gy + 0.115, 0.085), (-0.105, gy + 0.115, 0.045), 0.018, m.paint, seg=12)
    # belt of 7.92 out of the box
    for k in range(9):
        u = k / 8.0
        lib.box(g, (-0.075 - 0.20 * u, gy + 0.006 - 0.10 * u * u, -0.105), (0.030, 0.010, 0.075), m.brass if hasattr(m, "brass") else m.steel)
    g.finish(30.0, origin=(0, gy, 0), box_uv=0.4)

    f = lib.Part("Folded")
    # upright on his back: cradle in the middle, legs folded along it
    for s in (-1, 1):
        lib.box(f, (s * 0.045, 0.02, 0.0), (0.014, 0.62, 0.046), m.paint)
        lib.tube(f, (s * 0.105, -0.30, 0.022), (s * 0.105, 0.17, 0.022), 0.019, m.paint, seg=12)
        lib.tube(f, (s * 0.105, 0.17, 0.022), (s * 0.105, 0.36, 0.022), 0.014, m.steel, seg=10)
        lib.box(f, (s * 0.105, 0.37, 0.022), (0.055, 0.020, 0.050), m.steel)
        lib.box(f, (s * 0.060, 0.06, -0.046), (0.085, 0.20, 0.028), m.canvas)
    for k in range(5):
        lib.tube(f, (-0.105, -0.26 + 0.13 * k, 0.0), (0.105, -0.26 + 0.13 * k, 0.0), 0.009, m.steel, seg=8)
    lib.tube(f, (0.0, -0.32, 0.045), (0.0, 0.20, 0.045), 0.021, m.paint, seg=12)
    lib.tube(f, (0.0, 0.20, 0.045), (0.0, 0.42, 0.045), 0.015, m.steel, seg=10)
    lib.box(f, (0.0, 0.43, 0.045), (0.070, 0.020, 0.060), m.steel)
    lib.box(f, (0.0, -0.10, 0.075), (0.11, 0.14, 0.05), m.paint)
    f.finish(30.0, origin=(0, 0, 0), box_uv=0.4)


# =========================================================================
# 5. 45 mm 53-K ANTI-TANK GUN (SU)
# =========================================================================
def build_m45_at():
    m = tl.Mats(tl.SOVIET_4BO, seed=45)
    c = lib.Part("Hull")
    gun_wheel(c, m, -0.82, 0.46, 0.12, 6)
    gun_wheel(c, m, 0.82, 0.46, 0.12, 6)
    lib.tube(c, (-0.82, 0.46, 0.0), (0.82, 0.46, 0.0), 0.048, m.steel, seg=10)
    lib.box(c, (0.0, 0.54, 0.02), (0.48, 0.18, 0.40), m.paint)
    split_trails(c, m, 0.48, 0.86, 2.25, 0.048)
    c.finish(30.0, box_uv=0.5)

    sh = lib.Part("Shield")
    # Sloped Soviet 45mm shield with angled top brow
    for s in (-1, 1):
        lib.hull(sh, [(s * x, y, z) for x, y, z in (
            (0.15, 0.40, -0.34), (0.76, 0.40, -0.22), (0.15, 1.18, -0.06), (0.68, 1.14, 0.04),
            (0.15, 0.40, -0.30), (0.76, 0.40, -0.18), (0.15, 1.18, -0.02), (0.68, 1.14, 0.08))], m.paint)
    lib.box(sh, (0.0, 0.44, -0.30), (0.44, 0.24, 0.03), m.paint)
    sh.finish(30.0, origin=(0, 0, 0), box_uv=0.5)

    gy = 0.78
    g = lib.Part("Gun")
    lib.box(g, (0.0, gy, 0.22), (0.22, 0.22, 0.58), m.steel)
    lib.box(g, (0.0, gy - 0.12, -0.28), (0.17, 0.14, 0.82), m.paint)
    lib.tube(g, (0.0, gy, -0.06), (0.0, gy, -2.05), 0.052, m.paint, 0.036, seg=14)
    lib.tube(g, (0.0, gy, -2.05), (0.0, gy, -2.06), 0.024, m.black, seg=10)
    g.finish(30.0, origin=(0, gy, 0), box_uv=0.5)


# =========================================================================
# 6. 76.2 mm ZiS-3 DIVISIONAL / AT GUN (SU, 1942+)
# =========================================================================
def build_zis3():
    m = tl.Mats(tl.SOVIET_4BO, seed=763)
    c = lib.Part("Hull")
    gun_wheel(c, m, -0.96, 0.52, 0.15, 8)
    gun_wheel(c, m, 0.96, 0.52, 0.15, 8)
    lib.tube(c, (-0.96, 0.52, 0.0), (0.96, 0.52, 0.0), 0.062, m.steel, seg=12)
    lib.box(c, (0.0, 0.62, 0.04), (0.62, 0.22, 0.54), m.paint)
    split_trails(c, m, 0.54, 1.05, 2.95, 0.062)
    c.finish(30.0, box_uv=0.5)

    sh = lib.Part("Shield")
    # Iconic tall stepped ZiS-3 faceted gun shield + hinged lower apron
    for s in (-1, 1):
        lib.hull(sh, [(s * x, y, z) for x, y, z in (
            (0.18, 0.36, -0.44), (0.88, 0.38, -0.32), (0.18, 1.46, -0.06), (0.82, 1.38, 0.04),
            (0.18, 0.36, -0.39), (0.88, 0.38, -0.27), (0.18, 1.46, -0.01), (0.82, 1.38, 0.09))], m.paint)
    lib.box(sh, (0.0, 0.42, -0.40), (0.62, 0.32, 0.035), m.paint)
    sh.finish(30.0, origin=(0, 0, 0), box_uv=0.5)

    gy = 0.92
    g = lib.Part("Gun")
    lib.box(g, (0.0, gy, 0.34), (0.28, 0.28, 0.78), m.steel)
    lib.box(g, (0.0, gy - 0.16, -0.44), (0.22, 0.18, 1.24), m.paint)
    lib.tube(g, (0.0, gy, -0.06), (0.0, gy, -1.08), 0.105, m.paint, 0.084, seg=16)
    lib.tube(g, (0.0, gy, -1.08), (0.0, gy, -3.12), 0.072, m.paint, 0.058, seg=16, caps=False)
    muzzle_brake(g, m, (0.0, gy, -3.12), 0.102, 0.30)
    g.finish(30.0, origin=(0, gy, 0), box_uv=0.5)


# =========================================================================
# 7. 37 mm 61-K AA AUTOCANNON (SU)
# =========================================================================
def build_aa37():
    m = tl.Mats(tl.SOVIET_4BO, seed=61)
    c = lib.Part("Hull")
    # Cruciform outrigger platform with 4 folded road wheels at the corners
    lib.box(c, (0.0, 0.32, 0.0), (1.05, 0.22, 2.35), m.paint)
    lib.box(c, (0.0, 0.26, 0.0), (2.45, 0.16, 0.38), m.paint)
    for sx in (-1, 1):
        for sz in (-1, 1):
            gun_wheel(c, m, sx * 0.88, 0.38, 0.12, 6)
            # Offset wheels fore/aft
            lib.box(c, (sx * 1.18, 0.08, 0.0), (0.24, 0.10, 0.24), m.steel)
    c.finish(30.0, box_uv=0.5)

    sh = lib.Part("Shield")
    lib.lathe_y(sh, [(0.0, 0.42), (0.48, 0.42), (0.48, 0.64), (0.0, 0.64)], (0, 0, 0), m.steel, seg=18)
    for s in (-1, 1):
        lib.box(sh, (s * 0.26, 1.02, 0.04), (0.08, 0.72, 0.44), m.paint)
        lib.box(sh, (s * 0.44, 0.96, 0.46), (0.30, 0.06, 0.28), m.steel)  # twin gunner seats
    # Sloped AA shield
    for s in (-1, 1):
        lib.hull(sh, [(s * x, y, z) for x, y, z in (
            (0.16, 0.62, -0.50), (0.78, 0.64, -0.26), (0.16, 1.62, -0.20), (0.70, 1.54, -0.04),
            (0.16, 0.62, -0.45), (0.78, 0.64, -0.21), (0.16, 1.62, -0.15), (0.70, 1.54, 0.01))], m.paint)
    sh.finish(30.0, origin=(0, 0, 0), box_uv=0.5)

    gy = 1.24
    g = lib.Part("Gun")
    lib.box(g, (0.0, gy, 0.14), (0.24, 0.28, 0.82), m.steel)
    lib.box(g, (0.0, gy + 0.34, 0.02), (0.14, 0.44, 0.18), m.paint)  # vertical 5-rd clip hopper!
    lib.tube(g, (0.0, gy, -0.26), (0.0, gy, -0.95), 0.048, m.paint, 0.040, seg=14)
    lib.tube(g, (0.0, gy, -0.93), (0.0, gy, -2.58), 0.031, m.paint, 0.024, seg=14)
    lib.tube(g, (0.0, gy, -2.56), (0.0, gy, -2.76), 0.025, m.steel, 0.046, seg=14)  # flash cone
    g.finish(30.0, origin=(0, gy, 0), box_uv=0.5)


# =========================================================================
# 8. PM M1910 MAXIM HEAVY MG (SU)
# =========================================================================
def build_maxim():
    m = tl.Mats(tl.SOVIET_4BO, seed=1910)
    c = lib.Part("Hull")
    # Iconic Sokolov low 2-wheeled mount + U-shaped rear trail handle + ammo box
    gun_wheel(c, m, -0.36, 0.24, 0.055, 8)
    gun_wheel(c, m, 0.36, 0.24, 0.055, 8)
    lib.tube(c, (-0.36, 0.24, 0.0), (0.36, 0.24, 0.0), 0.025, m.steel, seg=8)
    for s in (-1, 1):
        lib.tube(c, (s * 0.14, 0.24, 0.04), (s * 0.24, 0.06, 0.92), 0.022, m.paint, seg=8)
    lib.tube(c, (-0.24, 0.06, 0.92), (0.24, 0.06, 0.92), 0.022, m.paint, seg=8)
    lib.box(c, (0.0, 0.36, 0.02), (0.20, 0.24, 0.20), m.paint)
    lib.box(c, (0.30, 0.14, 0.12), (0.14, 0.24, 0.30), m.paint)  # Maxim steel ammo box
    c.finish(30.0, box_uv=0.4)

    sh = lib.Part("Shield")
    # Classic rectangular Soviet Maxim gun shield with sight slot
    lib.box(sh, (0.0, 0.62, -0.18), (0.56, 0.44, 0.025), m.paint, -0.14)
    sh.finish(30.0, origin=(0, 0, 0), box_uv=0.4)

    gy = 0.64
    g = lib.Part("Gun")
    lib.box(g, (0.0, gy, 0.16), (0.12, 0.16, 0.38), m.steel)  # Maxim receiver + spade grips
    for s in (-1, 1):
        lib.tube(g, (s * 0.065, gy - 0.08, 0.38), (s * 0.065, gy + 0.08, 0.38), 0.015, m.wood, seg=8)
    # Iconic fat fluted cylindrical water-cooling jacket!
    lib.tube(g, (0.0, gy + 0.02, -0.02), (0.0, gy + 0.02, -0.74), 0.068, m.paint, 0.065, seg=16)
    lib.tube(g, (0.0, gy + 0.02, -0.74), (0.0, gy + 0.02, -0.84), 0.022, m.steel, seg=10)
    g.finish(30.0, origin=(0, gy, 0), box_uv=0.4)


# =========================================================================
# 9. JUNKERS Ju-87 STUKA DIVE BOMBER (DE — REAL 3D AIRCRAFT)
# =========================================================================
def build_ju87_stuka():
    m = tl.Mats(LUFT_GREEN, seed=87)
    h = lib.Part("Hull")
    # Fuselage (nose at -Z = -5.4, tail at +Z = +5.6)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.32, 0.10, -5.2), (0.32, 0.42, -5.2), (0.56, -0.35, -3.2), (0.56, 0.66, -3.2),
        (0.56, -0.32, 0.6), (0.52, 0.66, 0.6), (0.22, -0.05, 5.2), (0.18, 0.56, 5.2))], m.paint)
    # Iconic chin radiator scoop under nose
    lib.box(h, (0.0, -0.48, -3.85), (0.64, 0.42, 1.35), m.paint)
    lib.box(h, (0.0, -0.48, -4.54), (0.54, 0.34, 0.05), m.black)
    # Long greenhouse Stuka glass canopy (pilot + rear gunner)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.46, 0.66, -2.0), (0.34, 1.18, -1.4), (0.34, 1.18, 1.25), (0.46, 0.66, 1.95))], m.glass)
    for z in (-1.35, -0.45, 0.45, 1.20):
        lib.box(h, (0.0, 0.94, z), (0.76, 0.50, 0.06), m.paint)
    # INVERTED GULL WINGS (unmistakable Stuka silhouette!)
    for s in (-1, 1):
        # Inner downward-drooping gull section (0.5m -> 2.4m)
        lib.hull(h, [
            (s * 0.50, -0.15, -2.1), (s * 0.50, 0.16, -2.1), (s * 0.50, -0.10, 0.15), (s * 0.50, 0.08, 0.15),
            (s * 2.35, -0.78, -1.95), (s * 2.35, -0.48, -1.95), (s * 2.35, -0.74, 0.10), (s * 2.35, -0.56, 0.10),
        ], m.paint)
        # Outer upward-dihedral main wing (2.35m -> 6.9m)
        lib.hull(h, [
            (s * 2.35, -0.78, -1.95), (s * 2.35, -0.48, -1.95), (s * 2.35, -0.74, 0.10), (s * 2.35, -0.56, 0.10),
            (s * 6.90, 0.34, -1.25), (s * 6.90, 0.50, -1.25), (s * 6.90, 0.36, -0.20), (s * 6.90, 0.46, -0.20),
        ], m.paint)
        # Iconic fixed spatted "trouser" landing gear at gull elbow!
        lib.hull(h, [
            (s * 2.20, -0.75, -1.45), (s * 2.50, -0.75, -1.45), (s * 2.20, -0.75, -0.75), (s * 2.50, -0.75, -0.75),
            (s * 2.22, -1.92, -1.85), (s * 2.48, -1.92, -1.85), (s * 2.22, -1.85, -0.55), (s * 2.48, -1.85, -0.55),
        ], m.paint)
        # Under-wing dive brakes
        lib.box(h, (s * 3.85, -0.58, -1.48), (1.45, 0.06, 0.24), m.steel)
    # Angular Stuka vertical fin + strut-braced horizontal tailplane
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.10, 0.48, 3.85), (0.06, 2.08, 4.55), (0.06, 2.08, 5.55), (0.10, 0.35, 5.65))], m.paint)
    lib.box(h, (0.0, 0.52, 4.78), (4.20, 0.10, 0.95), m.paint)
    # Belly SC 250 bomb on swinging crutch
    lib.tube(h, (0.0, -0.68, -2.05), (0.0, -0.68, -0.45), 0.18, m.steel, 0.14, seg=14)
    lib.tube(h, (0.0, -0.68, -2.05), (0.0, -0.68, -2.35), 0.18, m.steel, 0.03, seg=12)
    h.finish(30.0, box_uv=0.8)

    # Spinning 3-blade Propeller + nose spinner
    pr = lib.Part("Prop")
    lib.tube(pr, (0.0, 0.22, -5.20), (0.0, 0.22, -5.85), 0.30, m.paint, 0.04, seg=16)
    for k in range(3):
        a = math.tau * k / 3.0
        bx, by = math.cos(a) * 1.55, 0.22 + math.sin(a) * 1.55
        lib.tube(pr, (0.0, 0.22, -5.42), (bx, by, -5.42), 0.09, m.black, 0.04, seg=8)
    pr.finish(30.0, origin=(0.0, 0.22, -5.42), box_uv=0.5)


# =========================================================================
# 10. ILYUSHIN IL-2 STURMOVIK CAS (SU — REAL 3D AIRCRAFT)
# =========================================================================
def build_il2_sturmovik():
    m = tl.Mats(SOVIET_AIR, seed=202)
    h = lib.Part("Hull")
    # Sleek armored inline fuselage (nose -5.6 to tail +5.8)
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.32, 0.05, -5.5), (0.32, 0.36, -5.5), (0.62, -0.36, -3.0), (0.60, 0.64, -3.0),
        (0.60, -0.34, 0.8), (0.52, 0.64, 0.8), (0.20, -0.02, 5.5), (0.16, 0.52, 5.5))], m.paint)
    # Ventral oil cooler radiator fairing under center belly
    lib.box(h, (0.0, -0.48, -1.65), (0.76, 0.30, 1.55), m.paint)
    # Armored IL-2 canopy + rear gunner dome
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.48, 0.62, -2.05), (0.34, 1.16, -1.35), (0.34, 1.12, 1.15), (0.46, 0.62, 1.85))], m.glass)
    # Broad swept-tapered IL-2 attack wings (14.6m span!) + underwing landing gear pods + VYa-23 cannons + RS-82 rockets!
    for s in (-1, 1):
        lib.hull(h, [
            (s * 0.56, -0.26, -2.55), (s * 0.56, 0.14, -2.55), (s * 0.56, -0.22, 0.45), (s * 0.56, 0.08, 0.45),
            (s * 7.25, 0.22, -1.15), (s * 7.25, 0.38, -1.15), (s * 7.25, 0.24, 0.05), (s * 7.25, 0.34, 0.05),
        ], m.paint)
        # Signature protruding landing-gear pods beneath wings
        lib.hull(h, [(s * x, y, z) for x, y, z in (
            (1.95, -0.48, -2.05), (2.42, -0.48, -2.05), (1.95, -0.18, -2.05), (2.42, -0.18, -2.05),
            (2.00, -0.46, -0.35), (2.38, -0.46, -0.35), (2.00, -0.18, -0.35), (2.38, -0.18, -0.35))], m.paint)
        # 23mm VYa-23 cannon barrel protruding from leading edge
        lib.tube(h, (s * 3.15, -0.02, -1.95), (s * 3.15, -0.02, -3.15), 0.042, m.steel, 0.028, seg=10)
        # 2 underwing RS-82 rockets per wing (4 total)
        for rx in (3.85, 4.75):
            lib.tube(h, (s * rx, -0.12, -1.55), (s * rx, -0.12, -0.68), 0.052, m.steel, 0.048, seg=10)
    # Rounded Soviet tail fin + horizontal stabilizer
    lib.hull(h, [(s * x, y, z) for s in (-1, 1) for x, y, z in (
        (0.10, 0.45, 3.85), (0.06, 2.02, 4.72), (0.06, 1.88, 5.65), (0.10, 0.32, 5.78))], m.paint)
    lib.box(h, (0.0, 0.48, 4.88), (4.65, 0.11, 1.05), m.paint)
    h.finish(30.0, box_uv=0.8)

    pr = lib.Part("Prop")
    lib.tube(pr, (0.0, 0.18, -5.45), (0.0, 0.18, -6.12), 0.32, m.paint, 0.04, seg=16)
    for k in range(3):
        a = math.tau * k / 3.0
        bx, by = math.cos(a) * 1.65, 0.18 + math.sin(a) * 1.65
        lib.tube(pr, (0.0, 0.18, -5.68), (bx, by, -5.68), 0.095, m.black, 0.042, seg=8)
    pr.finish(30.0, origin=(0.0, 0.18, -5.68), box_uv=0.5)


# =========================================================================
# CYCLES OPTIX CHIAROSCURO PORTRAIT RENDERERS
# =========================================================================
def _bind_baked_tank_mat(stem_path):
    tank_mat = bpy.data.materials.get("Tank")
    if tank_mat is None:
        return
    tank_mat.use_nodes = True
    nt = tank_mat.node_tree
    nt.nodes.clear()
    out_n = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])
    col_p, nrm_p, orm_p = stem_path + "_col.webp", stem_path + "_nrm.webp", stem_path + "_orm.webp"
    if os.path.exists(col_p):
        tc = nt.nodes.new("ShaderNodeTexImage")
        tc.image = bpy.data.images.load(col_p, check_existing=True)
        nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
    if os.path.exists(orm_p):
        to = nt.nodes.new("ShaderNodeTexImage")
        to.image = bpy.data.images.load(orm_p, check_existing=True)
        to.image.colorspace_settings.name = "Non-Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(to.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    if os.path.exists(nrm_p):
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = bpy.data.images.load(nrm_p, check_existing=True)
        tn.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])


def _setup_chiaroscuro_scene(out_jpg, cam_loc, cam_target, key_loc, rim_loc, key_e=650.0, lens=54.0, ground=True):
    sc = bpy.context.scene
    if ground:
        bpy.ops.mesh.primitive_plane_add(size=40.0, location=(0, 0, -0.01))
        gp = bpy.context.active_object
        gm = bpy.data.materials.new("GroundDark")
        gm.use_nodes = True
        gb = gm.node_tree.nodes["Principled BSDF"]
        gb.inputs["Base Color"].default_value = (0.016, 0.018, 0.022, 1.0)
        gb.inputs["Roughness"].default_value = 0.94
        gp.data.materials.append(gm)

    w = bpy.data.worlds.new("ChiaroscuroWorld")
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.014, 0.017, 0.022, 1.0)
    bg.inputs["Strength"].default_value = 0.95
    sc.world = w

    def add_light(name, loc, target, energy, col, size=2.4):
        ld = bpy.data.lights.new(name, "AREA")
        ld.energy = energy
        ld.color = col
        ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = lib.P(*loc)
        lo.rotation_euler = (Vector(lib.P(*target)) - lo.location).to_track_quat("-Z", "Y").to_euler()
        bpy.context.collection.objects.link(lo)

    add_light("Key", key_loc, cam_target, key_e, (1.0, 0.88, 0.72), size=2.4)
    add_light("Rim", rim_loc, cam_target, key_e * 0.48, (0.56, 0.68, 0.88), size=3.0)
    add_light("Fill", (-key_loc[0] * 0.7, key_loc[1] * 0.5, key_loc[2]), cam_target, key_e * 0.16, (0.65, 0.72, 0.80), size=3.8)

    cam_d = bpy.data.cameras.new("PortCam")
    cam_d.lens = lens
    cam_o = bpy.data.objects.new("PortCam", cam_d)
    cam_o.location = lib.P(*cam_loc)
    cam_o.rotation_euler = (Vector(lib.P(*cam_target)) - cam_o.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(cam_o)
    sc.camera = cam_o

    sc.render.engine = "CYCLES"
    sc.cycles.device = "GPU"
    sc.cycles.samples = 32
    sc.cycles.use_denoising = True
    sc.render.resolution_x = 512
    sc.render.resolution_y = 512
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.render.image_settings.file_format = "JPEG"
    sc.render.image_settings.quality = 92
    sc.render.filepath = out_jpg
    bpy.ops.render.render(write_still=True)
    print("[PORTRAIT] Rendered %s" % out_jpg)


def render_support_rocket_portraits():
    """Renders dramatic chiaroscuro 2D portraits for BM-13 Katyusha & 15cm Nebelwerfer 41."""
    os.makedirs(OUT_PORT, exist_ok=True)
    # --- 1. BM-13 KATYUSHA SALVO ---
    lib.reset()
    m = tl.Mats(tl.SOVIET_4BO, seed=13)
    h = lib.Part("Katyusha")
    lib.box(h, (0.0, 1.10, -1.65), (1.15, 0.62, 1.45), m.paint)   # hood
    lib.box(h, (0.0, 1.48, -0.45), (1.68, 1.24, 1.15), m.paint)   # cab
    lib.box(h, (0.0, 0.88, 1.35), (2.05, 0.16, 2.85), m.steel)    # rear frame
    for s in (-1, 1):
        gun_wheel(h, m, s * 0.94, 0.45, 0.22, 6)
    # Iconic 8 angled steel launch rails carrying 16 M-13 rockets tilted 32° up!
    for k in range(8):
        rx = -0.84 + k * 0.24
        lib.tube(h, (rx, 1.15, 2.55), (rx, 2.85, -0.35), 0.042, m.steel, seg=8)
        lib.tube(h, (rx, 1.45, 2.25), (rx, 2.95, -0.25), 0.072, m.paint, 0.068, seg=10)
    h.finish(30.0, box_uv=0.6)
    # Glowing warm amber firing rocket exhaust plumes angled cleanly toward upper-right (keeps top-left CP badge dark & legible!)
    em = bpy.data.materials.new("RocketFlame")
    em.use_nodes = True
    eb = em.node_tree.nodes["Principled BSDF"]
    eb.inputs["Base Color"].default_value = (1.0, 0.38, 0.06, 1.0)
    eb.inputs["Emission Color"].default_value = (1.0, 0.42, 0.06, 1.0)
    eb.inputs["Emission Strength"].default_value = 9.5
    p_fl = lib.Part("Flames")
    for k in (2, 4):
        rx = -0.84 + k * 0.24
        lib.tube(p_fl, (rx, 2.98, -0.32), (rx, 3.65, -1.35), 0.055, em, 0.012, seg=10)
        lib.tube(p_fl, (rx, 1.25, 2.48), (rx, 0.72, 3.32), 0.12, em, 0.20, seg=10)
    p_fl.finish(30.0)
    _setup_chiaroscuro_scene(
        os.path.join(OUT_PORT, "support_katyusha.jpg"),
        cam_loc=(5.4, 2.2, -5.2), cam_target=(0.0, 1.75, 0.4),
        key_loc=(4.5, 4.8, -3.6), rim_loc=(-4.5, 3.6, 4.2), key_e=380.0, lens=50.0, ground=True)

    # --- 2. 15 cm NEBELWERFER 41 ---
    lib.reset()
    m = tl.Mats(tl.GERMAN_GREY, seed=41)
    h = lib.Part("Nebelwerfer")
    gun_wheel(h, m, -0.78, 0.42, 0.12, 6)
    gun_wheel(h, m, 0.78, 0.42, 0.12, 6)
    lib.tube(h, (-0.78, 0.42, 0.0), (0.78, 0.42, 0.0), 0.05, m.steel, seg=10)
    split_trails(h, m, 0.44, 0.85, 2.05, 0.048)
    # Iconic 6-barrel circular revolving cluster tilted 35° up!
    ang = math.radians(34.0)
    ca, sa = math.cos(ang), math.sin(ang)
    for k in range(6):
        a = math.tau * k / 6.0
        ox, oy = math.cos(a) * 0.21, math.sin(a) * 0.21
        p0 = (ox, 0.85 + oy * ca - 0.65 * sa, 0.65 * ca + oy * sa)
        p1 = (ox, 0.85 + oy * ca + 0.95 * sa, -0.95 * ca + oy * sa)
        lib.tube(h, p0, p1, 0.088, m.paint, 0.088, seg=14)
    h.finish(30.0, box_uv=0.5)
    em2 = bpy.data.materials.new("NebelFlame")
    em2.use_nodes = True
    eb2 = em2.node_tree.nodes["Principled BSDF"]
    eb2.inputs["Emission Color"].default_value = (1.0, 0.55, 0.14, 1.0)
    eb2.inputs["Emission Strength"].default_value = 16.0
    pf2 = lib.Part("NebelFlames")
    lib.tube(pf2, (0.21, 1.38, -0.78), (0.21, 2.35, -2.22), 0.085, em2, 0.02, seg=10)
    lib.tube(pf2, (0.21, 0.48, 0.56), (0.21, 0.12, 1.48), 0.16, em2, 0.28, seg=10)
    pf2.finish(30.0)
    _setup_chiaroscuro_scene(
        os.path.join(OUT_PORT, "support_nebelwerfer.jpg"),
        cam_loc=(-2.7, 1.35, -2.5), cam_target=(0.0, 0.95, 0.05),
        key_loc=(-3.4, 4.2, -3.0), rim_loc=(3.8, 3.2, 3.2), key_e=420.0, lens=48.0, ground=True)


GUNS = [
    ("pak36",       "de", build_pak36,       3.1, 0.82),
    ("pak40",       "de", build_pak40,       4.6, 0.92),
    ("flak38",      "de", build_flak38,      3.4, 1.02),
    ("mg34_tripod", "de", build_mg34_tripod, 2.0, 0.62),
    ("m45_at",      "su", build_m45_at,      3.4, 0.86),
    ("zis3",        "su", build_zis3,        4.6, 0.95),
    ("aa37",        "su", build_aa37,        4.2, 1.15),
    ("maxim",       "su", build_maxim,       1.9, 0.54),
]

AIRCRAFT = [
    ("ju87_stuka",    "support_stuka.jpg", build_ju87_stuka),
    ("il2_sturmovik", "support_il2.jpg",   build_il2_sturmovik),
]


def main():
    argv = sys.argv
    only = argv[argv.index("--") + 1:] if "--" in argv else ["all"]
    os.makedirs(OUT_VEH, exist_ok=True)
    os.makedirs(OUT_PORT, exist_ok=True)

    if only == ["all"] or "guns" in only or any(g[0] in only for g in GUNS):
        for gid, side, fn, cam_d, tgt_y in GUNS:
            if only != ["all"] and "guns" not in only and gid not in only:
                continue
            out_glb = os.path.join(OUT_VEH, gid + ".glb")
            stem = os.path.splitext(out_glb)[0]
            print("================ BUILDING GUN %s (%s) ================" % (gid, side))
            lib.reset()
            fn()
            tank_finish.finish(out_glb, size=1024, seed=float(sum(map(ord, gid)) % 40))
            lib.export(out_glb)
            _bind_baked_tank_mat(stem)
            if gid == "mg34_tripod":
                bpy.data.objects.remove(bpy.data.objects["Folded"])
                had = set(bpy.data.objects)
                bpy.ops.import_scene.gltf(filepath=os.path.join(OUT_VEH, "..", "weapons", "mg34.glb"))
                for ob in set(bpy.data.objects) - had:
                    if ob.name.startswith("Bipod"):
                        bpy.data.objects.remove(ob)
                    elif ob.parent is None:
                        ob.location.z += 0.82
            _setup_chiaroscuro_scene(
                os.path.join(OUT_PORT, "%s_%s.jpg" % (side, gid)),
                cam_loc=(-cam_d * 0.65, tgt_y + cam_d * 0.24, -cam_d * 0.78),
                cam_target=(0.0, tgt_y * 0.88, -0.35),
                key_loc=(-4.0, 5.2, -4.0), rim_loc=(4.5, 3.8, 3.8),
                key_e=580.0, lens=52.0, ground=True)

    if only == ["all"] or "air" in only or "portraits" in only:
        for aid, port_name, fn in AIRCRAFT:
            out_glb = os.path.join(OUT_VEH, aid + ".glb")
            stem = os.path.splitext(out_glb)[0]
            print("================ BUILDING AIRCRAFT %s ================" % aid)
            lib.reset()
            fn()
            if only != ["portraits"]:
                tank_finish.finish(out_glb, size=1024, seed=float(sum(map(ord, aid)) % 40))
                lib.export(out_glb)
            _bind_baked_tank_mat(stem)
            # Tight dramatic banked attack shot filling 80% of the dark chiaroscuro card!
            for obj in bpy.context.scene.objects:
                if obj.type == "MESH":
                    obj.rotation_euler = (math.radians(-22.0), math.radians(32.0), math.radians(-16.0))
            _setup_chiaroscuro_scene(
                os.path.join(OUT_PORT, port_name),
                cam_loc=(-7.2, 3.2, -7.8), cam_target=(0.0, 0.0, -0.4),
                key_loc=(-8.0, 10.0, -7.0), rim_loc=(9.0, 5.0, 8.0),
                key_e=1150.0, lens=54.0, ground=False)

    if only == ["all"] or "portraits" in only:
        render_support_rocket_portraits()
    print("WAVE3_ASSETS_ALL_DONE")


if __name__ == "__main__":
    main()
