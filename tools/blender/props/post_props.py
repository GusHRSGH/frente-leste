"""What stands in the command post of the main menu: the field set, a storm lantern, the telephone,
an enamel mug, binoculars, a map case, an ash tin, filled sandbags. Same way of working as
ww2_props.py (one mesh, colour and material in the vertices), but seen from an arm's length, so
the edges are rounder and the small parts are there.

blender -b --factory-startup -P tools/blender/props/post_props.py -- OUT_DIR [name ...]
Metres, Z up, front = -Y.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ww2_props as W
from ww2_props import CLOTH, DARK, IRON, PAINT, RUST, WOOD, Prop

GREY = (0.105, 0.115, 0.108)
BLACK = (0.014, 0.014, 0.015)
IVORY = (0.42, 0.37, 0.26)
STEEL = (0.20, 0.20, 0.195)
LEATHER = (0.085, 0.043, 0.02)
JUTE = (0.215, 0.168, 0.105)


def T(x, y, z, rx=0.0, ry=0.0, rz=0.0):
    return Matrix.Translation((x, y, z)) @ Euler((rx, ry, rz)).to_matrix().to_4x4()


FRONT = math.pi / 2  # a lathe turned to look at the front (-Y)


def knob(p, x, z, r, y, h=0.018, col=BLACK, mark=True):
    n = 14
    p.lathe([(0, h), (r * 0.72, h), (r * 0.86, h * 0.86), (r * 0.9, h * 0.3), (r * 1.18, h * 0.24), (r * 1.2, 0)], T(x, y, z, FRONT), col, PAINT, 22, 0.02)
    for k in range(n):  # the ribs one turns it by
        a = math.tau * k / n
        p.box((x + math.cos(a) * r * 0.88, y - h * 0.55, z + math.sin(a) * r * 0.88), (r * 0.16, h * 0.66, r * 0.16), col, PAINT, (0, -a, 0), 0.0006, 0.02)
    if mark:
        p.box((x, y - h - 0.0006, z + r * 0.42), (r * 0.10, 0.0012, r * 0.5), IVORY, PAINT, bev=0)


def screw(p, x, z, y, r=0.004):
    p.lathe([(0, 0.002), (r * 0.7, 0.002), (r, 0)], T(x, y, z, FRONT), STEEL, RUST, 10, 0.05)
    p.box((x, y - 0.0022, z), (r * 1.5, 0.0006, r * 0.28), BLACK, PAINT, (0, p.r.uniform(0, 3), 0), 0)


def field_radio():
    """A receiver in a sheet-steel case: tuning scale, meter, knobs, sockets, headphones on top."""
    p = Prop(31)
    L, B, H = 0.36, 0.215, 0.235
    p.box((0, 0, H / 2), (L, B, H), GREY, PAINT, bev=0.008, vary=0.0)
    y = -B / 2
    for sx in (-1, 1):  # the frame round the front panel
        p.box((sx * (L / 2 - 0.007), y - 0.006, H / 2), (0.014, 0.014, H), GREY, PAINT, bev=0.003, vary=0.03)
    for z in (0.007, H - 0.007):
        p.box((0, y - 0.006, z), (L - 0.02, 0.014, 0.014), GREY, PAINT, bev=0.003, vary=0.03)
    pan = (0.055, 0.060, 0.058)
    p.box((0, y - 0.0015, H / 2), (L - 0.026, 0.004, H - 0.026), pan, PAINT, bev=0.001, vary=0.0)
    y -= 0.0035
    # the big scale behind its window: a half circle with its hand
    cx, cz = -0.052, 0.118
    p.lathe([(0.062, 0), (0.064, 0.007), (0.059, 0.010), (0.056, 0.007), (0.055, 0.002)], T(cx, y, cz, FRONT), BLACK, PAINT, 40, 0.0)
    p.lathe([(0.0555, 0.0022), (0, 0.0022)], T(cx, y, cz, FRONT), IVORY, PAINT, 40, 0.0)
    for k in range(41):
        a = math.radians(-120 + 240 * k / 40)
        ln = 0.010 if k % 5 == 0 else 0.0055
        r = 0.051 - ln / 2
        p.box((cx + math.sin(a) * r, y - 0.0026, cz + math.cos(a) * r), (0.0009, 0.0006, ln), BLACK, PAINT, (0, a, 0), 0)
    a = math.radians(37)
    p.box((cx + math.sin(a) * 0.018, y - 0.0040, cz + math.cos(a) * 0.018), (0.0016, 0.0008, 0.060), (0.30, 0.03, 0.02), PAINT, (0, a, 0), 0)
    p.lathe([(0, 0.006), (0.006, 0.006), (0.007, 0.002)], T(cx, y, cz, FRONT), BLACK, PAINT, 16, 0.0)
    # meter
    mx, mz = 0.115, 0.180
    p.lathe([(0.027, 0), (0.028, 0.007), (0.024, 0.009), (0.022, 0.003), (0.0, 0.003)], T(mx, y, mz, FRONT), BLACK, PAINT, 28, 0.0)
    p.lathe([(0.0215, 0.0036), (0, 0.0036)], T(mx, y, mz, FRONT), IVORY, PAINT, 28, 0.0)
    for k in range(11):
        a = math.radians(-50 + 10 * k)
        p.box((mx + math.sin(a) * 0.017, y - 0.0040, mz - 0.006 + math.cos(a) * 0.017), (0.0007, 0.0004, 0.004), BLACK, PAINT, (0, a, 0), 0)
    a = math.radians(-18)
    p.box((mx + math.sin(a) * 0.009, y - 0.0044, mz - 0.006 + math.cos(a) * 0.009), (0.0008, 0.0004, 0.019), BLACK, PAINT, (0, a, 0), 0)
    knob(p, 0.052, 0.180, 0.013, y)
    knob(p, 0.052, 0.128, 0.017, y, 0.022)
    knob(p, 0.115, 0.118, 0.021, y, 0.026)
    for x in (-0.145, -0.105):
        knob(p, x, 0.040, 0.011, y, 0.015)
    knob(p, 0.142, 0.052, 0.012, y, 0.016)
    for i in range(4):  # sockets with their plate
        x = -0.045 + i * 0.024
        p.lathe([(0.0075, 0), (0.0075, 0.004), (0.004, 0.004), (0.004, 0.001), (0, 0.001)], T(x, y, 0.040, FRONT), STEEL if i % 2 else BLACK, RUST, 14, 0.0)
    for x, z, w in ((-0.052, 0.200, 0.07), (0.115, 0.082, 0.036), (0.052, 0.098, 0.030), (-0.125, 0.062, 0.06), (0.142, 0.030, 0.026), (0.0, 0.018, 0.05)):
        p.box((x, y - 0.0004, z), (w, 0.001, 0.0062), STEEL, RUST, bev=0, vary=0.03)
        for k in range(int(w / 0.0045)):  # writing one cannot read
            if p.r.random() < 0.8:
                p.box((x - w / 2 + 0.003 + k * 0.0045, y - 0.0010, z), (0.0026, 0.0003, p.r.uniform(0.0018, 0.0032)), BLACK, PAINT, bev=0)
    for x in (-L / 2 + 0.021, L / 2 - 0.021):
        for z in (0.021, H - 0.021):
            screw(p, x, z, y)
    # sides: louvres, carrying handle; top: leather handle
    for sx in (-1, 1):
        for k in range(6):
            p.box((sx * (L / 2 + 0.001), 0.03, 0.06 + k * 0.016), (0.005, 0.085, 0.005), GREY, PAINT, (0, sx * 0.6, 0), 0.001)
        for z in (0.045, H - 0.045):
            p.box((sx * (L / 2 + 0.003), -0.075, z), (0.008, 0.026, 0.020), STEEL, RUST, bev=0.002)
    pts = [(-0.075, 0.03, H), (-0.070, 0.03, H + 0.016), (-0.04, 0.03, H + 0.024), (0.04, 0.03, H + 0.024), (0.070, 0.03, H + 0.016), (0.075, 0.03, H)]
    for a, b in zip(pts, pts[1:]):
        p.beam(a, b, 0.024, 0.007, LEATHER, CLOTH, bev=0.002, vary=0.04)
    # the lead to the headphones: along the table, in loops
    return p


def headphones():
    p = Prop(33)
    for sx in (-1, 1):
        m = T(sx * 0.074, 0, 0.034, 0.0, sx * math.pi / 2)
        p.lathe([(0, 0.016), (0.020, 0.016), (0.030, 0.010), (0.033, 0.0), (0.030, -0.010), (0.010, -0.012), (0, -0.007)], m, BLACK, PAINT, 26, 0.02)
        p.rod((sx * 0.088, 0, 0.030), (sx * 0.088, 0, 0.082), 0.0018, STEEL, RUST)
    n = 18
    for o in (-0.006, 0.006):
        pts = [(math.cos(math.pi * k / n) * 0.088, o, 0.075 + math.sin(math.pi * k / n) * 0.075) for k in range(n + 1)]
        for a, b in zip(pts, pts[1:]):
            p.beam(a, b, 0.009, 0.0028, LEATHER, CLOTH, bev=0, vary=0.02)
    return p


def lantern():
    """A tubular storm lantern. Its glass and flame are made in the game."""
    p = Prop(35)
    tin = (0.15, 0.145, 0.13)
    m = T(0, 0, 0)
    p.lathe([(0, 0.004), (0.066, 0.004), (0.072, 0), (0.075, 0.004), (0.075, 0.034), (0.070, 0.044), (0.052, 0.050), (0.040, 0.054), (0.040, 0.066), (0.046, 0.069), (0.046, 0.074), (0.0, 0.076)], m, tin, RUST, 40, 0.0)
    p.lathe([(0.016, 0.074), (0.014, 0.094), (0.009, 0.097), (0, 0.096)], m, (0.30, 0.19, 0.06), RUST, 20, 0.0)
    p.lathe([(0.048, 0.198), (0.050, 0.202), (0.044, 0.210), (0.036, 0.214), (0.034, 0.236), (0.042, 0.240), (0.030, 0.254), (0.012, 0.260), (0, 0.260)], m, tin, RUST, 40, 0.0)
    p.lathe([(0.011, 0.049), (0.011, 0.056), (0, 0.058)], T(0.052, -0.02, 0), tin, RUST, 14, 0.0)
    for sx in (-1, 1):
        n = 14
        pts = [Vector((sx * 0.055, 0, 0.044)), Vector((sx * 0.080, 0, 0.056))]
        pts += [Vector((sx * (0.086 + 0.010 * math.sin(math.pi * k / n)), 0, 0.066 + 0.140 * k / n)) for k in range(n + 1)]
        pts += [Vector((sx * 0.078, 0, 0.222)), Vector((sx * 0.058, 0, 0.231)), Vector((sx * 0.034, 0, 0.229))]
        for a, b in zip(pts, pts[1:]):
            p.rod(a, b, 0.0062, tin, RUST, seg=10, vary=0.0, caps=False)
    for z in (0.104, 0.142, 0.180):  # the wire guard
        n = 28
        r = 0.050 + 0.006 * math.sin(math.pi * (z - 0.07) / 0.14)
        for k in range(n):
            a, b = math.tau * k / n, math.tau * (k + 1) / n
            p.rod((math.cos(a) * r, math.sin(a) * r, z), (math.cos(b) * r, math.sin(b) * r, z), 0.0011, STEEL, RUST, seg=5, caps=False)
    for k in range(4):
        a = math.tau * (k + 0.5) / 4
        q = [(math.cos(a) * (0.046 + 0.010 * math.sin(math.pi * i / 6)), math.sin(a) * (0.046 + 0.010 * math.sin(math.pi * i / 6)), 0.072 + 0.128 * i / 6) for i in range(7)]
        for u, v in zip(q, q[1:]):
            p.rod(u, v, 0.0011, STEEL, RUST, seg=5, caps=False)
    n = 20  # the bail, fallen to one side
    q = [Vector((math.cos(math.pi * k / n) * 0.092, -math.sin(math.pi * k / n) * 0.085, 0.206 - math.sin(math.pi * k / n) * 0.045)) for k in range(n + 1)]
    for a, b in zip(q, q[1:]):
        p.rod(a, b, 0.0018, STEEL, RUST, seg=6, caps=False)
    return p


def mug():
    p = Prop(37)
    e = (0.17, 0.20, 0.185)
    p.lathe([(0, 0.002), (0.036, 0.002), (0.039, 0.0), (0.041, 0.004), (0.0425, 0.080), (0.0445, 0.083), (0.0445, 0.086), (0.0425, 0.086), (0.0405, 0.080), (0.039, 0.006), (0, 0.006)], T(0, 0, 0), e, PAINT, 40, 0.0)
    p.lathe([(0.0446, 0.0828), (0.0452, 0.0845), (0.0446, 0.0864)], T(0, 0, 0), (0.02, 0.025, 0.04), PAINT, 40, 0.0)
    p.lathe([(0.0402, 0.066), (0, 0.066)], T(0, 0, 0), (0.028, 0.013, 0.006), PAINT, 32, 0.0)
    n = 14
    q = [Vector((0.041 + 0.027 * math.sin(math.pi * k / n), 0, 0.070 - 0.052 * k / n)) for k in range(n + 1)]
    for a, b in zip(q, q[1:]):
        p.beam(a, b, 0.011, 0.0035, e, PAINT, bev=0.001, vary=0.0)
    for k in range(5):  # chipped enamel
        a = p.r.uniform(0, 6.28)
        p.lump((math.cos(a) * 0.0425, math.sin(a) * 0.0425, p.r.uniform(0.006, 0.08)), (0.004, 0.004, 0.003), BLACK, RUST, 1, 0.3, flat=False)
    return p


def telephone():
    """A field telephone in its box, the lid open, handset across it."""
    p = Prop(39)
    bk = (0.036, 0.034, 0.032)
    L, B, H = 0.27, 0.105, 0.135
    p.box((0, 0, H / 2), (L, B, H), bk, PAINT, bev=0.008, vary=0.0)
    p.box((0, 0, H - 0.012), (L + 0.006, B + 0.006, 0.008), bk, PAINT, bev=0.002, vary=0.0)
    p.box((0, B / 2 + 0.030, H + 0.034), (L + 0.004, 0.012, 0.105), bk, PAINT, (-0.5, 0, 0), 0.004, 0.0)
    p.box((0, B / 2 + 0.024, H + 0.033), (L - 0.05, 0.002, 0.075), IVORY, PAINT, (-0.5, 0, 0), 0, 0.0)
    for k in range(9):
        p.box((p.r.uniform(-0.02, 0.0), B / 2 + 0.0228 + (k - 4) * 0.0039, H + 0.033 + (4 - k) * -0.0071), (p.r.uniform(0.12, 0.18), 0.0008, 0.0014), BLACK, PAINT, (-0.5, 0, 0), 0)
    for x in (-0.085, 0.085):
        p.box((x, -0.01, H + 0.008), (0.030, 0.034, 0.020), bk, PAINT, bev=0.004)
    n = 12
    q = [Vector((-0.100 + 0.200 * k / n, -0.01, H + 0.032 + 0.013 * math.sin(math.pi * k / n))) for k in range(n + 1)]
    for a, b in zip(q, q[1:]):
        p.rod(a, b, 0.0125, BLACK, PAINT, seg=14, vary=0.0, caps=False)
    for x in (-0.105, 0.105):
        p.lathe([(0, 0.012), (0.018, 0.012), (0.027, 0.004), (0.029, -0.012), (0.026, -0.018), (0, -0.016)], T(x, -0.01, H + 0.030), BLACK, PAINT, 26, 0.0)
    p.rod((L / 2, 0, 0.085), (L / 2 + 0.028, 0, 0.085), 0.006, STEEL, RUST)  # crank
    p.rod((L / 2 + 0.026, 0, 0.085), (L / 2 + 0.026, -0.030, 0.050), 0.0045, STEEL, RUST)
    p.rod((L / 2 + 0.026, -0.030, 0.050), (L / 2 + 0.062, -0.030, 0.050), 0.008, BLACK, PAINT, seg=12)
    n = 150  # the coiled lead
    prev = None
    for k in range(n + 1):
        u = k / n
        c = Vector((-0.115 - 0.05 * u, -0.045 - 0.040 * math.sin(u * 3.1), H * (1 - u) ** 1.6 + 0.007))
        w = Vector((0, math.cos(k * 1.05) * 0.0055, math.sin(k * 1.05) * 0.0055))
        if prev:
            p.rod(prev, c + w, 0.0018, (0.05, 0.035, 0.022), CLOTH, seg=5, caps=False, vary=0.0)
        prev = c + w
    n = 16
    q = [Vector((0.10 * math.cos(math.pi * k / n), -B / 2 - 0.004, H * 0.80 - 0.075 * math.sin(math.pi * k / n))) for k in range(n + 1)]
    for a, b in zip(q, q[1:]):  # the strap hangs down in front
        p.beam(a, b, 0.004, 0.022, LEATHER, CLOTH, bev=0.001, vary=0.03)
    return p


def field_glasses():
    p = Prop(41)
    for sx in (-1, 1):
        m = T(sx * 0.034, 0, 0.029, FRONT)
        p.lathe([(0, 0.052), (0.023, 0.052), (0.0275, 0.060), (0.0285, 0.060), (0.0285, 0.046), (0.024, 0.040), (0.021, 0.006), (0.0225, 0.0), (0, 0.0)], m, BLACK, PAINT, 30, 0.0)
        p.box((sx * 0.029, 0.020, 0.029), (0.038, 0.044, 0.046), BLACK, PAINT, bev=0.009, vary=0.0)
        p.lathe([(0.0145, 0.0), (0.0145, 0.026), (0.019, 0.030), (0.019, 0.042), (0.013, 0.043), (0, 0.040)], T(sx * 0.032, 0.038, 0.029, -FRONT), BLACK, PAINT, 26, 0.0)
        p.lathe([(0.0225, 0.0545), (0, 0.0560)], m, (0.05, 0.06, 0.09), PAINT, 26, 0.0)
    p.rod((0, -0.022, 0.034), (0, 0.062, 0.034), 0.0065, STEEL, RUST, seg=14)
    p.box((0, -0.012, 0.031), (0.05, 0.010, 0.014), BLACK, PAINT, bev=0.003)
    p.box((0, 0.045, 0.031), (0.05, 0.010, 0.012), BLACK, PAINT, bev=0.003)
    q = [Vector((0.055 + 0.075 * math.sin(k / 22 * math.pi) + 0.012 * math.sin(k), 0.03 - 0.12 * k / 22 + 0.10 * math.sin(k / 22 * math.pi), 0.004)) for k in range(23)]
    for a, b in zip(q, q[1:]):
        p.beam(a, b, 0.011, 0.0025, LEATHER, CLOTH, bev=0, vary=0.03)
    return p


def map_case():
    p = Prop(43)
    p.box((0, 0, 0.011), (0.245, 0.31, 0.022), LEATHER, CLOTH, bev=0.007, vary=0.0, wob=0.0015)
    p.box((0, -0.045, 0.0245), (0.250, 0.225, 0.005), (0.10, 0.052, 0.025), CLOTH, bev=0.002, vary=0.0, wob=0.001)
    for x in (-0.066, 0.066):
        p.box((x, -0.115, 0.0285), (0.021, 0.12, 0.003), LEATHER, CLOTH, bev=0.001)
        p.box((x, -0.150, 0.031), (0.029, 0.021, 0.004), STEEL, RUST, bev=0.001)
    for i, (h, c) in enumerate([(0.05, (0.30, 0.03, 0.02)), (0.055, (0.03, 0.06, 0.2)), (0.045, (0.25, 0.17, 0.08))]):
        p.rod((-0.035 + i * 0.014, 0.108, 0.027), (-0.035 + i * 0.014, 0.108 + h, 0.027), 0.004, c, PAINT, seg=6)
    return p


def ash_tin():
    p = Prop(45)
    p.lathe([(0, 0.002), (0.046, 0.002), (0.048, 0.0), (0.050, 0.003), (0.050, 0.019), (0.0515, 0.021), (0.0495, 0.021), (0.048, 0.004), (0, 0.004)], T(0, 0, 0), (0.17, 0.155, 0.12), RUST, 36, 0.0)
    p.lump((0.004, 0, 0.004), (0.036, 0.034, 0.007), (0.13, 0.125, 0.12), 0.0, 2, 0.3)
    for k in range(6):
        a = p.r.uniform(0, 6.28)
        r = p.r.uniform(0, 0.02)
        c = Vector((math.cos(a) * r, math.sin(a) * r, 0.011))
        d = Vector((math.cos(a * 2.3), math.sin(a * 2.3), 0.25)).normalized()
        p.rod(c, c + d * 0.017, 0.0036, (0.42, 0.38, 0.30), CLOTH, seg=8)
        p.rod(c + d * 0.017, c + d * 0.021, 0.0034, BLACK, CLOTH, seg=8)
    return p


def _bag(seed, L=0.62, B=0.34, H=0.165):
    """A filled jute sack: flat below, slack on top, sewn shut at one end and tied at the other."""
    p = Prop(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=5, radius=1.0)
    off = Vector((seed * 3.1, seed * 1.7, 0))
    for v in bm.verts:
        n = v.co.copy()
        e = 0.62  # squarer than an egg
        q = Vector([math.copysign(abs(c) ** e, c) for c in n])
        x, y, z = q.x, q.y, q.z
        s = 1 - 0.10 * abs(x) ** 4
        co = Vector((x * L / 2, y * B / 2 * s, z * H / 2 * (1 - 0.35 * abs(x) ** 5)))
        if x > 0.80:  # gathered towards the string
            t = (x - 0.80) / 0.20
            co.y *= 1 - 0.55 * t
            co.y += math.sin(math.atan2(n.z, n.y) * 9) * 0.010 * t
        co += n * (noise.noise(n * 1.7 + off) * 0.030 + noise.noise(n * 4.2 + off) * 0.011)
        fold = abs(noise.noise(Vector((n.x * 2.4, n.y * 7.0, n.z * 7.0)) + off))
        co -= n * max(0.0, 0.16 - fold) * 0.055  # creases run from end to end
        if co.z < -H * 0.36:
            co.z = -H * 0.36 + (co.z + H * 0.36) * 0.15
        co.z -= 0.022 * (1 - (co.x / (L / 2)) ** 2) * (1 if z > 0 else 0)
        v.co = co
    p._add(bm, Matrix.Translation((0, 0, H * 0.40)), JUTE, CLOTH, 0.0, True, 0)
    n = 13
    for k in range(n):  # the stitches of the sewn end
        y = (k / (n - 1) - 0.5) * B * 0.62
        p.beam((-L / 2 + 0.004, y - 0.006, H * 0.40 - 0.014), (-L / 2 + 0.002, y + 0.006, H * 0.40 + 0.014), 0.003, 0.003, (0.35, 0.30, 0.2), CLOTH, bev=0)
    return p


def sandbag_a():
    return _bag(51)


def sandbag_b():
    return _bag(58, 0.58, 0.36, 0.18)


def sandbag_c():
    return _bag(67, 0.65, 0.32, 0.155)


W.SOIL = (0.10, 0.075, 0.05)
ALL = [field_radio, headphones, lantern, mug, telephone, field_glasses, map_case, ash_tin, sandbag_a, sandbag_b, sandbag_c]

if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    os.makedirs(a[0], exist_ok=True)
    for fn in ALL:
        if len(a) > 1 and fn.__name__ not in a[1:]:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        W.finish(fn(), fn.__name__, os.path.abspath(a[0]), False)
