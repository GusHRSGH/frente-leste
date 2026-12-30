"""Hard-edged period props (summer 1941), all from this script: crates, drums, obstacles,
trench works, farmyard things, wrecks. Each .glb is one mesh with one surface.

Colour lives in the vertices (base colour x baked shade) and the vertex alpha says what it is
made of, so one material in the game (assets/shaders/prop.gdshader) draws them all:
  alpha 1.0 wood, 0.75 bare or rusted metal, 0.5 painted metal, 0.25 cloth, 0.17 thatch and straw, 0.0 earth or stone.
The UVs run along the grain in metres (u) and across it (v), a new bit of plank for every piece.

blender -b --factory-startup -P tools/blender/props/ww2_props.py -- OUT_DIR [name ...]
Units are metres at full size (the game scales them down with the buildings). Z up, front = -Y.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

WOOD, RUST, PAINT, CLOTH, THATCH, EARTH = 1.0, 0.75, 0.5, 0.25, 0.17, 0.0
PINE = (0.30, 0.205, 0.115)
OLD = (0.185, 0.16, 0.13)
DARK = (0.075, 0.055, 0.04)
CHAR = (0.018, 0.016, 0.015)
SU_GREEN = (0.085, 0.105, 0.045)
DE_GREY = (0.075, 0.085, 0.085)
IRON = (0.05, 0.047, 0.044)
RUSTY = (0.13, 0.058, 0.026)
BRASS = (0.36, 0.23, 0.07)
CANVAS = (0.17, 0.155, 0.095)
SOIL = (0.085, 0.062, 0.04)
STRAW = (0.36, 0.27, 0.11)
BRICK = (0.235, 0.085, 0.05)


class Prop:
    def __init__(self, seed=1):
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Col")
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.r = random.Random(seed)

    def _add(self, bm, m, col, cls, vary, smooth, grain=None):
        """grain: 0, 1, 2 for a board along x, y, z; "r" for something turned about z; None for none."""
        k = 1.0 + self.r.uniform(-vary, vary)
        warm = self.r.uniform(-vary, vary) * 0.35
        c = (col[0] * k * (1 + warm), col[1] * k, col[2] * k * (1 - warm), cls)
        vm = {v: self.bm.verts.new(m @ v.co) for v in bm.verts}
        u0, v0 = self.r.uniform(0, 9), self.r.uniform(0, 9)
        for f in bm.faces:
            try:
                nf = self.bm.faces.new([vm[v] for v in f.verts])
            except ValueError:
                continue
            nf.smooth = smooth
            cs = [v.co for v in f.verts]
            mid = sum(cs, Vector()) / len(cs)
            for lp, co in zip(nf.loops, cs):
                lp[self.col] = c
                if grain is None:
                    uv = (0.0, 0.0)
                elif grain == "r":
                    a = math.atan2(mid.y, mid.x)
                    d = (math.atan2(co.y, co.x) - a + math.pi) % math.tau - math.pi
                    uv = (co.z, (a + d) * max(mid.xy.length, 0.02))
                else:
                    o = [i for i in range(3) if i != grain]
                    uv = (co[grain], co[o[0]] + co[o[1]])
                lp[self.uv].uv = (uv[0] + u0, uv[1] + v0)
        bm.free()

    def box(self, c, s, col=PINE, cls=WOOD, rot=(0, 0, 0), bev=0.006, vary=0.14, wob=0.0):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co = Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))
            if wob:
                v.co += Vector([self.r.uniform(-wob, wob) for _ in range(3)])
        if bev:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bev, min(s) * 0.3), segments=1, affect="EDGES")
        self._add(bm, Matrix.Translation(c) @ Euler(rot).to_matrix().to_4x4(), col, cls, vary, False, max(range(3), key=lambda i: s[i]))

    def beam(self, a, b, w, h, col=PINE, cls=WOOD, roll=0.0, bev=0.006, vary=0.14):
        a, b = Vector(a), Vector(b)
        d = b - a
        q = d.to_track_quat("X", "Z").to_matrix().to_4x4()
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co = Vector((v.co.x * d.length, v.co.y * w, v.co.z * h))
        if bev:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bev, min(w, h) * 0.3), segments=1, affect="EDGES")
        self._add(bm, Matrix.Translation((a + b) / 2) @ q @ Matrix.Rotation(roll, 4, "X"), col, cls, vary, False, 0)

    def lathe(self, prof, m, col, cls, seg=20, vary=0.08, smooth=True):
        """prof: [(radius, height), ...] about the local Z of matrix m."""
        bm = bmesh.new()
        rings = []
        for r, h in prof:
            if r < 1e-4:
                rings.append([bm.verts.new((0, 0, h))])
            else:
                rings.append([bm.verts.new((math.cos(math.tau * k / seg) * r, math.sin(math.tau * k / seg) * r, h)) for k in range(seg)])
        for r0, r1 in zip(rings, rings[1:]):
            for k in range(seg):
                n = (k + 1) % seg
                if len(r0) == 1 and len(r1) == 1:
                    continue
                if len(r0) == 1:
                    bm.faces.new([r0[0], r1[k], r1[n]])
                elif len(r1) == 1:
                    bm.faces.new([r0[k], r0[n], r1[0]])
                else:
                    bm.faces.new([r0[k], r0[n], r1[n], r1[k]])
        self._add(bm, m, col, cls, vary, smooth, "r")

    def rod(self, a, b, r, col=IRON, cls=RUST, r1=None, seg=8, vary=0.1, caps=True):
        a, b = Vector(a), Vector(b)
        d = b - a
        r1 = r if r1 is None else r1
        p = [(r, 0), (r1, d.length)]
        if caps:
            p = [(0, 0)] + p + [(0, d.length)]
        self.lathe(p, Matrix.Translation(a) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4(), col, cls, seg, vary)

    def log(self, a, b, r, bark=(0.12, 0.085, 0.055), end=(0.36, 0.25, 0.14), seg=10):
        a, b = Vector(a), Vector(b)
        d = (b - a)
        q = Matrix.Translation(a) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        L = d.length
        n = 5
        self.lathe([(r * self.r.uniform(0.93, 1.05), L * i / n) for i in range(n + 1)], q, bark, WOOD, seg, 0.15)
        self.lathe([(0, -0.004), (r * 0.95, 0.0)], q, end, WOOD, seg, 0.12)
        self.lathe([(r * 0.95, L), (0, L + 0.004)], q, end, WOOD, seg, 0.12)

    def lump(self, c, s, col=SOIL, cls=EARTH, sub=2, rough=0.12, vary=0.1, flat=True):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
        for v in bm.verts:
            k = 1 + self.r.uniform(-rough, rough)
            z = v.co.z * s[2] * k
            v.co = Vector((v.co.x * s[0] * k, v.co.y * s[1] * k, max(z, 0.0) if flat else z))
        self._add(bm, Matrix.Translation(c), col, cls, vary, True)


# ------------------------------------------------------------------ crates and ammunition

def crate(p, c, s, col, yaw=0.0, lid=True, bands=True, cls=WOOD):
    """A nailed plank box with battens, steel bands and rope handles. s: length, width, height."""
    m = Matrix.Translation(c) @ Matrix.Rotation(yaw, 4, "Z")

    def b(o, sz, co=col, cl=cls, rot=0.0, v=0.13):
        p.box(m @ Vector(o), sz, co, cl, (0, 0, yaw + rot), 0.005, v)
    L, B, H = s
    n = max(2, round(H / 0.12))
    for i in range(n):
        z = H * (i + 0.5) / n
        for sy in (-1, 1):
            b((0, sy * (B / 2 - 0.01), z), (L, 0.02, H / n - 0.005))
        for sx in (-1, 1):
            b((sx * (L / 2 - 0.01), 0, z), (0.022, B - 0.03, H / n - 0.005))
    if lid:
        nl = max(2, round(B / 0.13))
        for i in range(nl):
            b((0, B * ((i + 0.5) / nl - 0.5), H + 0.01), (L + 0.03, B / nl - 0.004, 0.02))
        for sx in (-0.33, 0.33):
            b((sx * L, 0, H + 0.028), (0.06, B, 0.018))
    else:
        b((0, 0, 0.03), (L - 0.03, B - 0.03, 0.02), DARK)
    for sx in (-1, 1):
        b((sx * (L / 2 + 0.012), 0, H * 0.62), (0.025, B * 0.92, 0.05))
        for t in (-0.09, 0.0, 0.09):  # rope handle
            b((sx * (L / 2 + 0.035), t * B / 0.3, H * (0.52 - 0.09 * (1 - abs(t) / 0.09))), (0.018, 0.1 * B / 0.3, 0.018), (0.2, 0.16, 0.09), CLOTH)
    if bands:
        for sx in (-0.36, 0.36):
            for sy in (-1, 1):
                b((sx * L, sy * (B / 2 + 0.003), H / 2), (0.03, 0.006, H), IRON, RUST)
        for sx in (-0.18, 0.18):  # latches
            b((sx * L, -B / 2 - 0.012, H * 0.93), (0.05, 0.02, 0.06), IRON, RUST)


def shell(p, a, d, r=0.0425, L=0.55, case=0.32):
    a, d = Vector(a), Vector(d).normalized()
    p.rod(a, a + d * case, r, BRASS, PAINT, seg=10)
    q = Matrix.Translation(a + d * case) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    R = r * 0.93
    p.lathe([(R, 0), (R, (L - case) * 0.45), (R * 0.72, (L - case) * 0.8), (R * 0.25, L - case), (0, L - case)], q, (0.06, 0.06, 0.055), PAINT, 10)


def ammo_crates_su():
    p = Prop(3)
    g = SU_GREEN
    crate(p, (-0.36, 0.02, 0), (0.62, 0.42, 0.26), g, 0.05)
    crate(p, (0.36, 0.0, 0), (0.62, 0.42, 0.26), g, -0.07)
    crate(p, (0.02, 0.05, 0.31), (0.62, 0.42, 0.26), g, 0.16)
    crate(p, (-0.02, 0.62, 0), (0.62, 0.42, 0.26), g, 1.5)
    return p


def ammo_crates_de():
    p = Prop(5)
    w = (0.26, 0.19, 0.11)
    for i, (x, y, z, a) in enumerate([(-0.3, 0, 0, 0.03), (0.3, 0.02, 0, -0.05), (-0.28, 0.02, 0.27, -0.04), (0.33, 0.0, 0.27, 0.1), (0.02, 0.03, 0.54, 0.35)]):
        crate(p, (x, y, z), (0.52, 0.34, 0.22), w if i % 2 else DE_GREY, a)
    crate(p, (0.95, -0.25, 0), (0.52, 0.34, 0.22), w, 1.1)
    return p


def ammo_open():
    p = Prop(7)
    crate(p, (0, 0, 0), (0.86, 0.46, 0.2), SU_GREEN, 0.1, lid=False)
    ca, sa = math.cos(0.1), math.sin(0.1)
    for i in range(4):
        y = -0.15 + i * 0.1
        shell(p, (-0.32 * ca - y * sa, -0.32 * sa + y * ca, 0.11), (ca, sa, 0), 0.043, 0.62, 0.36)
    for i in range(9):  # spent cases thrown aside
        a = p.r.uniform(0, math.tau)
        x, y = 0.9 + p.r.uniform(-0.35, 0.35), 0.1 + p.r.uniform(-0.45, 0.45)
        p.rod((x, y, 0.043), (x + math.cos(a) * 0.36, y + math.sin(a) * 0.36, 0.043), 0.043, BRASS, PAINT, seg=10)
    p.box((-0.15, 0.55, 0.14), (0.9, 0.5, 0.025), SU_GREEN, rot=(-0.9, 0, 0.2))
    return p


def crate_single():
    p = Prop(11)
    crate(p, (0, 0, 0), (0.9, 0.62, 0.55), PINE, 0.0)
    return p


def crate_stack():
    """Supply dump: big crates under a lashed tarpaulin edge. Good cover for one or two men."""
    p = Prop(13)
    crate(p, (-0.5, 0, 0), (0.95, 0.75, 0.6), PINE, 0.03)
    crate(p, (0.52, 0.02, 0), (0.95, 0.75, 0.6), OLD, -0.03)
    crate(p, (-0.32, 0.0, 0.645), (0.95, 0.7, 0.5), OLD, 0.09)
    crate(p, (0.62, 0.05, 0.645), (0.62, 0.42, 0.26), SU_GREEN, -0.2)
    crate(p, (0.6, 0.05, 0.95), (0.62, 0.42, 0.26), SU_GREEN, 0.1)
    return p


# ------------------------------------------------------------------ fuel

def drum(p, m, col, cls):
    R, H = 0.29, 0.87
    pr = [(0, 0.02), (R - 0.02, 0.02), (R - 0.01, 0), (R + 0.004, 0.0), (R + 0.004, 0.02), (R, 0.03)]
    for z in (H / 3, 2 * H / 3):
        pr += [(R, z - 0.03), (R + 0.014, z - 0.012), (R + 0.014, z + 0.012), (R, z + 0.03)]
    pr += [(R, H - 0.03), (R + 0.004, H - 0.02), (R + 0.004, H), (R - 0.01, H), (R - 0.02, H - 0.02), (0, H - 0.02)]
    p.lathe(pr, m, col, cls, 22, 0.1)
    p.lathe([(0.035, H - 0.02), (0.035, H + 0.01), (0, H + 0.01)], m @ Matrix.Translation((0.19, 0, 0)), IRON, RUST, 10)


def drums():
    p = Prop(17)
    drum(p, Matrix.Translation((-0.33, 0, 0)), DE_GREY, PAINT)
    drum(p, Matrix.Translation((0.31, 0.08, 0)), SU_GREEN, PAINT)
    drum(p, Matrix.Translation((0.02, -0.55, 0)), RUSTY, RUST)
    drum(p, Matrix.Translation((0.75, -0.75, 0.3)) @ Euler((math.pi / 2, 0, 0.7)).to_matrix().to_4x4(), DE_GREY, PAINT)
    return p


def jerrycans():
    p = Prop(19)
    for i, (x, y, a) in enumerate([(-0.42, 0, 0.05), (-0.22, 0.02, -0.04), (0.0, 0.0, 0.02), (0.2, 0.04, 0.09), (0.5, -0.3, 1.2)]):
        m = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(a, 4, "Z")
        c = DE_GREY if i != 3 else (0.2, 0.17, 0.09)
        p.box(m @ Vector((0, 0, 0.21)), (0.16, 0.34, 0.42), c, PAINT, (0, 0, a), 0.03, 0.08)
        p.box(m @ Vector((0, 0, 0.21)), (0.168, 0.2, 0.02), c, PAINT, (0.6, 0, a), 0.004, 0.02)
        p.box(m @ Vector((0, 0, 0.21)), (0.168, 0.2, 0.02), c, PAINT, (-0.6, 0, a), 0.004, 0.02)
        for dx in (-0.045, 0, 0.045):
            p.rod(m @ Vector((dx, -0.02, 0.47)), m @ Vector((dx, 0.12, 0.47)), 0.009, c, PAINT, seg=6)
        p.rod(m @ Vector((0, -0.13, 0.4)), m @ Vector((0, -0.17, 0.48)), 0.03, c, PAINT, seg=8)
    return p


# ------------------------------------------------------------------ obstacles and trench works

def hedgehog():
    """Czech hedgehog: three I-beams through one pair of riveted gusset plates."""
    p = Prop(23)
    L, w = 1.75, 0.14
    ax = [Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))]
    # Stand it on three feet: turn the cube diagonal upright.
    q = Vector((1, 1, 1)).normalized().rotation_difference(Vector((0, 0, 1))).to_matrix()
    c = Vector((0, 0, L / 2 * 0.577 + 0.03))
    for i in range(3):
        d = q @ ax[i]
        n = q @ ax[(i + 1) % 3]
        o = c + (q @ ax[(i + 2) % 3]) * 0.075
        s = d.cross(n)
        a, b = o - d * L / 2, o + d * L / 2
        col = RUSTY if i else (0.085, 0.05, 0.034)
        m = Matrix((d, n, s)).transposed().to_4x4()
        for off, sz in ((0, (L, w, 0.012)), (w / 2, (L, 0.014, 0.075)), (-w / 2, (L, 0.014, 0.075))):
            bm = bmesh.new()
            bmesh.ops.create_cube(bm, size=1.0)
            for v in bm.verts:
                v.co = Vector((v.co.x * sz[0], v.co.y * sz[1] + off, v.co.z * sz[2]))
            p._add(bm, Matrix.Translation((a + b) / 2) @ m, col, RUST, 0.1, False)
        for t in (-0.13, 0.13):
            for u in (-0.04, 0.04):
                k = o + d * t + n * u + s * 0.006
                p.rod(k, k + s * 0.018, 0.013, col, RUST, seg=6)
    return p


def revetment():
    """Two metres of trench or breastwork wall: planks behind driven posts."""
    p = Prop(29)
    for i in range(5):
        p.log((-1.02 + p.r.uniform(-0.04, 0.04), 0, 0.09 + i * 0.17), (1.02 + p.r.uniform(-0.04, 0.04), p.r.uniform(-0.02, 0.02), 0.09 + i * 0.17), 0.085, seg=9)
    for x in (-0.75, 0.05, 0.8):
        p.log((x, -0.13, 0), (x + 0.02, -0.12, 1.02 + p.r.uniform(-0.05, 0.08)), 0.055, seg=8)
    return p


def duckboard():
    p = Prop(31)
    for y in (-0.2, 0.2):
        p.box((0, y, 0.03), (2.0, 0.06, 0.06), OLD)
    for i in range(13):
        p.box((-0.94 + i * 0.157, p.r.uniform(-0.02, 0.02), 0.075), (0.1, 0.62, 0.025), OLD, rot=(0, 0, p.r.uniform(-0.05, 0.05)))
    return p


def trench_ladder():
    p = Prop(37)
    for x in (-0.2, 0.2):
        p.log((x, 0, 0), (x * 0.9, 0.55, 1.5), 0.035, seg=7)
    for i in range(5):
        t = 0.12 + i * 0.19
        p.log((-0.25, 0.55 * t - 0.03, 1.5 * t), (0.25, 0.55 * t - 0.03, 1.5 * t), 0.025, seg=6)
    return p


# ------------------------------------------------------------------ farmyard

def firewood():
    p = Prop(41)
    for row in range(6):
        for i in range(13 - row % 2):
            x = -0.85 + i * 0.14 + (0.07 if row % 2 else 0)
            y = p.r.uniform(-0.03, 0.03)
            p.log((x, y - 0.2, 0.075 + row * 0.125), (x + p.r.uniform(-0.01, 0.01), y + 0.2, 0.075 + row * 0.125), p.r.uniform(0.055, 0.072), (0.15, 0.115, 0.085), seg=7)
    for x in (-0.98, 0.94):
        p.log((x, -0.05, 0), (x, -0.04, 0.95), 0.04, seg=7)
    p.log((1.45, 0, 0), (1.45, 0, 0.42), 0.2, seg=14)  # chopping block with the axe in it
    p.box((1.45, -0.06, 0.47), (0.03, 0.17, 0.09), IRON, RUST, (0.5, 0, 0))
    p.rod((1.45, -0.02, 0.5), (1.45, 0.52, 0.82), 0.016, PINE, WOOD, seg=6)
    return p


def barrel(p, c, k=1.0, open_top=True):
    m = Matrix.Translation(c) @ Matrix.Scale(k, 4)
    n = 14
    for i in range(n):
        a0, a1 = math.tau * i / n, math.tau * (i + 0.94) / n
        bm = bmesh.new()
        prev = None
        for r, z in ((0.24, 0), (0.285, 0.22), (0.3, 0.4), (0.285, 0.58), (0.24, 0.8)):
            cur = [bm.verts.new((math.cos(a) * r, math.sin(a) * r, z)) for a in (a0, a1)]
            if prev:
                bm.faces.new([prev[0], prev[1], cur[1], cur[0]])
            prev = cur
        p._add(bm, m, OLD, WOOD, 0.16, False)
    p.lathe([(0, 0.74 if open_top else 0.77), (0.25, 0.74 if open_top else 0.77)], m, (0.02, 0.03, 0.03) if open_top else PINE, WOOD, 14)
    for z, r in ((0.1, 0.268), (0.27, 0.297), (0.53, 0.297), (0.7, 0.268)):
        p.lathe([(r - 0.006, z - 0.02), (r + 0.006, z - 0.018), (r + 0.006, z + 0.018), (r - 0.006, z + 0.02)], m, IRON, RUST, 20)


def yard_barrels():
    p = Prop(43)
    barrel(p, (-0.3, 0, 0))
    barrel(p, (0.33, 0.12, 0), 0.85, False)
    p.lathe([(0.0, 0.0), (0.11, 0.0), (0.15, 0.26), (0.142, 0.26), (0.105, 0.03), (0, 0.03)], Matrix.Translation((0.1, -0.5, 0)), (0.14, 0.14, 0.135), PAINT, 14)
    return p


def trough():
    p = Prop(47)
    p.box((0, 0, 0.42), (2.0, 0.5, 0.05), OLD)
    for s in (-1, 1):
        p.box((0, s * 0.27, 0.56), (2.05, 0.05, 0.3), OLD, rot=(s * -0.18, 0, 0))
        p.box((s * 1.0, 0, 0.55), (0.05, 0.54, 0.28), OLD)
        for t in (-1, 1):
            p.beam((s * 0.75, t * 0.34, 0), (s * 0.75, t * -0.16, 0.48), 0.07, 0.07, DARK)
    p.box((0, 0, 0.6), (1.92, 0.46, 0.01), (0.03, 0.04, 0.04), PAINT, bev=0)
    return p


def bench():
    p = Prop(53)
    p.box((0, 0, 0.46), (1.7, 0.3, 0.05), OLD)
    for s in (-1, 1):
        p.log((s * 0.62, 0, 0), (s * 0.62, 0, 0.44), 0.1, seg=9)
    return p


def beehives():
    """Three painted frame hives on stakes, the standard orchard sight."""
    p = Prop(59)
    for i, (x, y, a) in enumerate([(-1.1, 0.1, 0.1), (0.0, -0.1, -0.08), (1.15, 0.15, 0.15)]):
        col = [(0.12, 0.2, 0.27), (0.42, 0.33, 0.13), (0.38, 0.38, 0.34)][i]
        m = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(a, 4, "Z")
        for sx in (-0.2, 0.2):
            for sy in (-0.2, 0.2):
                p.rod(m @ Vector((sx, sy, 0)), m @ Vector((sx, sy, 0.28)), 0.03, DARK, WOOD, seg=6)
        for k in range(4):
            p.box(m @ Vector((0, 0, 0.36 + k * 0.15)), (0.52, 0.52, 0.143), col, WOOD, (0, 0, a), 0.008, 0.07)
        p.box(m @ Vector((0, -0.275, 0.32)), (0.36, 0.09, 0.02), OLD, WOOD, (0, 0, a))
        p.box(m @ Vector((0, -0.262, 0.36)), (0.26, 0.01, 0.02), CHAR, WOOD, (0, 0, a), 0)
        for s in (-1, 1):
            p.box(m @ Vector((0, s * 0.16, 0.97)), (0.62, 0.37, 0.03), OLD, WOOD, (s * -0.42, 0, a))
        for s in (-1, 1):
            p.box(m @ Vector((s * 0.25, 0, 0.93)), (0.02, 0.36, 0.09), col, WOOD, (0, 0, a))
    return p


def outhouse():
    p = Prop(61)
    n = 7
    for i in range(n):
        x = -0.55 + (i + 0.5) * 1.1 / n
        for y, top in ((-0.6, 2.05), (0.6, 1.8)):
            p.box((x, y, top / 2), (1.1 / n - 0.01, 0.025, top), OLD, vary=0.2)
        yy = -0.6 + (i + 0.5) * 1.2 / n
        top = 2.05 - (yy + 0.6) / 1.2 * 0.25
        for sx in (-1, 1):
            p.box((sx * 0.55, yy, top / 2), (0.025, 1.2 / n - 0.01, top), OLD, vary=0.2)
    for z in (0.35, 1.65):
        p.box((0, -0.622, z), (0.7, 0.03, 0.09), DARK)
    p.box((0.29, -0.63, 1.0), (0.03, 0.04, 0.14), IRON, RUST)
    for i in range(5):
        p.box((-0.6 + (i + 0.5) * 0.28, 0, 1.96), (0.27, 1.55, 0.03), DARK, rot=(-0.205, 0, 0), vary=0.2)
    return p


def cellar():
    """Earth cellar (pohrib): a grassy mound with a plank door in a log frame."""
    p = Prop(67)
    p.lump((0, 0.95, 0), (1.75, 2.0, 1.4), (0.085, 0.095, 0.04), EARTH, 3, 0.05)
    for s in (-1, 1):
        p.log((s * 0.62, -1.3, 0), (s * 0.62, -1.3, 1.35), 0.09, seg=9)
        for i in range(4):
            p.log((s * 0.72, -1.35, 0.12 + i * 0.2), (s * 1.3 - s * i * 0.12, -0.95, 0.12 + i * 0.2), 0.09, seg=8)
    p.log((-0.85, -1.3, 1.4), (0.85, -1.3, 1.4), 0.1, seg=9)
    for i in range(5):
        p.box((-0.44 + i * 0.22, -1.27, 0.66), (0.21, 0.04, 1.3), OLD, vary=0.2)
    for z in (0.3, 1.0):
        p.box((0, -1.3, z), (1.0, 0.03, 0.09), DARK)
    return p


def crosses():
    p = Prop(71)
    for x, y, h, a in [(-1.5, 0, 1.5, 0.05), (-0.4, 0.3, 1.25, -0.08), (0.8, -0.1, 1.6, 0.03), (1.8, 0.35, 1.2, 0.12)]:
        p.beam((x, y, -0.1), (x + a * h * 0.4, y, h), 0.09, 0.06, OLD)
        t = lambda k: (x + a * h * 0.4 * k, y - 0.045, h * k)
        for k, w, tilt in ((0.88, 0.17, 0), (0.7, 0.36, 0), (0.38, 0.2, 0.09)):
            c = t(k)
            p.beam((c[0] - w, c[1], c[2] + tilt), (c[0] + w, c[1], c[2] - tilt), 0.03, 0.08, OLD)
        p.lump((x, y - 0.75, 0), (0.42, 0.85, 0.22), (0.1, 0.095, 0.045), EARTH, 2, 0.08)
    return p


def barrel_one():
    p = Prop(73)
    barrel(p, (0, 0, 0), 1.0, True)
    return p


def thatch(p, L, W, eave, ridge, over=0.42, hip=0.75, col=(0.2, 0.165, 0.105)):
    """A thatched roof over walls L x W: four thick shaggy slopes, combed downwards, with the ridge
    held by crossed poles."""
    hx, hy = L / 2 + over, W / 2 + over
    rx = L / 2 - hip
    low = eave - over * 0.55
    A, B = Vector((-hx, -hy, low)), Vector((hx, -hy, low))
    C, D = Vector((hx, hy, low)), Vector((-hx, hy, low))
    R, S = Vector((-rx, 0, ridge)), Vector((rx, 0, ridge))
    for a, b, c, d in ((A, B, S, R), (C, D, R, S), (B, C, S, S), (D, A, R, R)):
        n = (b - a).cross(d - a).normalized()
        nu = max(6, int((b - a).length / 0.16))
        nv = 14
        for skin in (0, 1):
            bm = bmesh.new()
            rows = []
            for j in range(nv + 1):
                t = j / nv
                row = []
                for i in range(nu + 1):
                    u = i / nu
                    q = a.lerp(b, u).lerp(d.lerp(c, u), t)
                    # Four courses, each lying on the one below, with a ragged lower edge.
                    step = 0.05 * (1.0 - (t * 4.0) % 1.0)
                    q = q + n * ((0.06 + step + p.r.uniform(-0.022, 0.022)) if not skin else -0.09)
                    if j == 0:
                        q = q + Vector((0, 0, p.r.uniform(-0.07, 0.05)))
                    row.append(bm.verts.new(q))
                rows.append(row)
            uvs = {}
            for j in range(nv):
                for i in range(nu):
                    vs = [rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]]
                    if (vs[2].co - vs[3].co).length < 1e-4:
                        vs = vs[:3]
                    if skin:
                        vs.reverse()
                    bm.faces.new(vs)
            along = (b - a).normalized()
            up = n.cross(along)
            M = Matrix((along, up, n)).transposed().to_4x4()
            bmesh.ops.transform(bm, matrix=M.inverted(), verts=bm.verts[:])
            k = col if not skin else tuple(v * 0.35 for v in col)
            p._add(bm, M, k, THATCH, 0.05, True, 1)
        # The cut edge at the eaves.
        for i in range(nu):
            q0, q1 = a.lerp(b, i / nu), a.lerp(b, (i + 1) / nu)
            p.beam(q0 - n * 0.015, q1 - n * 0.015, 0.15, 0.13, tuple(v * p.r.uniform(0.7, 1.0) for v in col), THATCH, bev=0)
    p.beam(R + Vector((-0.1, 0, 0.06)), S + Vector((0.1, 0, 0.06)), 0.34, 0.16, col, THATCH, bev=0.04)
    k = int(2 * rx / 0.55)
    for i in range(k + 1):
        x = -rx + 2 * rx * i / max(1, k)
        for s in (-1, 1):
            p.log((x + s * 0.03, s * 0.55, ridge - 0.42), (x - s * 0.03, -s * 0.16, ridge + 0.3), 0.032, seg=6)


def door(p, x, y, w, h, ajar=0.0, col=OLD):
    """A boarded door in the wall that faces -Y."""
    c, s = math.cos(ajar), math.sin(ajar)
    n = max(3, int(w / 0.17))
    for i in range(n):
        t = (i + 0.5) * w / n
        p.box((x - w / 2 + t * c, y - t * s - 0.02, h / 2 + 0.05), (w / n - 0.012, 0.03, h - 0.06), col, rot=(0, 0, -ajar), vary=0.22)
    for z in (h * 0.22, h * 0.8):
        p.box((x - w / 2 + w / 2 * c, y - w / 2 * s - 0.05, z), (w * 0.94, 0.03, 0.1), DARK, rot=(0, 0, -ajar))
    for sx in (-1, 1):
        p.box((x + sx * (w / 2 + 0.06), y - 0.03, h / 2 + 0.03), (0.1, 0.1, h + 0.06), DARK)
    p.box((x, y - 0.03, h + 0.08), (w + 0.24, 0.1, 0.1), DARK)
    if ajar:
        p.box((x, y + 0.01, h / 2), (w, 0.02, h), (0.008, 0.007, 0.006), EARTH)


def shed():
    """Khliv: the log byre at the back of the farmyard."""
    p = Prop(211)
    L, W, H, r = 4.6, 3.0, 1.95, 0.095
    n = int(H / (r * 1.86))
    grey = (0.14, 0.115, 0.09)
    for j in range(n):
        z = 0.1 + j * r * 1.86
        for s in (-1, 1):
            e = 0.24 + p.r.uniform(-0.05, 0.05)
            if s < 0 and z < 1.75:
                p.log((-L / 2 - e, -W / 2, z), (-0.05, -W / 2, z), r, grey, seg=9)
                p.log((1.05, -W / 2, z), (L / 2 + e, -W / 2, z), r, grey, seg=9)
            else:
                p.log((-L / 2 - e, s * W / 2, z), (L / 2 + e, s * W / 2, z), r, grey, seg=9)
            p.log((s * L / 2, -W / 2 - e, z + r * 0.93), (s * L / 2, W / 2 + e, z + r * 0.93), r, grey, seg=9)
    door(p, 0.5, -W / 2 - 0.08, 1.0, 1.7, 0.5)
    p.box((-1.35, -W / 2 - 0.1, 1.3), (0.42, 0.06, 0.3), (0.01, 0.009, 0.008), EARTH)
    for o in ((-1.35, 1.47, 0.52, 0.05), (-1.35, 1.13, 0.52, 0.05)):
        p.box((o[0], -W / 2 - 0.12, o[1]), (o[2], 0.05, o[3]), DARK)
    thatch(p, L, W, H, H + 1.55)
    # Tools and poles leant against the end wall.
    for i in range(3):
        p.log((L / 2 + 0.55 + i * 0.07, -0.7 + i * 0.35, 0), (L / 2 + 0.2, -0.5 + i * 0.3, 1.9), 0.022, seg=6)
    return p


def shed_wattle():
    """The clay-daubed kind: whitewash gone grey, the clay fallen off at the foot and the wattle showing."""
    p = Prop(223)
    L, W, H = 4.4, 2.9, 1.9
    for s, a, b in ((0, (-L / 2, -W / 2), (L / 2, -W / 2)), (1, (L / 2, -W / 2), (L / 2, W / 2)), (2, (L / 2, W / 2), (-L / 2, W / 2)), (3, (-L / 2, W / 2), (-L / 2, -W / 2))):
        a, b = Vector((*a, 0)), Vector((*b, 0))
        u = (b - a).normalized()
        n = Vector((u.y, -u.x, 0))
        nu, nv = int((b - a).length / 0.13), 15
        bm = bmesh.new()
        g = [[bm.verts.new(a.lerp(b, i / nu) + Vector((0, 0, H * j / nv)) + n * (0.07 + p.r.uniform(-0.012, 0.012))) for i in range(nu + 1)] for j in range(nv + 1)]
        for j in range(nv):
            for i in range(nu):
                hole = j < 5 and math.sin(i * 0.8 + s * 2.1) * 1.7 + p.r.uniform(-0.6, 0.6) > j * 0.7 + 0.5
                if not hole:
                    bm.faces.new([g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i]])
        p._add(bm, Matrix(), (0.36, 0.335, 0.285), EARTH, 0.05, True)
        for i in range(int((b - a).length / 0.42) + 1):
            q = a + u * i * 0.42
            p.log(q, q + Vector((0, 0, H)), 0.03, seg=6)
        for j in range(20):
            p.log(a + Vector((0, 0, 0.04 + j * 0.055)) + n * 0.025 * (-1) ** j, b + Vector((0, 0, 0.04 + j * 0.055)) + n * 0.025 * (-1) ** j, 0.02, seg=5)
        for q in (a, b):
            p.log(q + n * 0.04, q + n * 0.04 + Vector((0, 0, H)), 0.08, seg=8)
    door(p, 0.7, -W / 2 - 0.1, 0.95, 1.6, 0.0)
    thatch(p, L, W, H, H + 1.5, col=(0.165, 0.14, 0.1))
    return p


IZBA_OPEN = {"f": [(0.77, 1.1, 0), (-1.02, 0.72, 1)], "r": [(1.94, 0.72, 1), (-1.9, 0.72, 1)],
             "b": [(-1.04, 0.72, 1)], "l": [(-1.87, 0.72, 1), (1.9, 0.72, 1)]}  # HouseRoom.PLAN knows the same openings
BRICK = (0.2, 0.075, 0.048)


def izba(seed, bark, trim, roof):
    """A log house, its gable to the street. Openings are at the places the game's rooms expect."""
    p = Prop(seed)
    X, Y, H, r = 2.1, 3.0, 2.42, 0.105
    SILL, HEAD, DOOR = 0.95, 1.78, 1.92
    n = int((H - 0.1) / (r * 1.8))
    P = {"f": lambda a, z, o=0.0: Vector((a, -Y - o, z)), "b": lambda a, z, o=0.0: Vector((a, Y + o, z)),
         "r": lambda a, z, o=0.0: Vector((X + o, -a, z)), "l": lambda a, z, o=0.0: Vector((-X - o, -a, z))}
    for side, ops in IZBA_OPEN.items():
        L = X if side in "fb" else Y
        q = P[side]
        for j in range(n):
            z = 0.22 + j * r * 1.8 + (r * 0.9 if side in "rl" else 0.0)
            at = -L - 0.26 + p.r.uniform(-0.04, 0.04)
            for a, w, win in sorted(ops):
                lo, hi = (SILL, HEAD) if win else (0.0, DOOR)
                if lo - 0.04 < z < hi + 0.04:
                    p.log(q(at, z), q(a - w / 2, z), r, bark, seg=8)
                    at = a + w / 2
            p.log(q(at, z), q(L + 0.26 + p.r.uniform(-0.04, 0.04), z), r, bark, seg=8)
        for a, w, win in ops:
            lo, hi = (SILL, HEAD) if win else (0.12, DOOR)
            flat = side in "fb"

            def part(da, z, wa, hz, o, col, cls=WOOD, th=0.05, vary=0.1):
                c = q(a + da, z, o)
                p.box(c, (wa, th, hz) if flat else (th, wa, hz), col, cls, vary=vary)
            m = (lo + hi) / 2
            if win:
                part(0, m, w, hi - lo, 0.0, (0.012, 0.014, 0.017), EARTH)
                part(0, m, 0.035, hi - lo, 0.05, trim)
                part(0, hi - (hi - lo) * 0.36, w, 0.035, 0.05, trim)
                for s in (-1, 1):
                    part(s * (w / 2 + 0.05), m, 0.12, hi - lo + 0.12, 0.13, trim)
                    part(s * (w / 2 + 0.29), m, 0.33, hi - lo + 0.04, 0.125, tuple(v * 0.8 for v in trim), th=0.03)
                    for z in (lo + 0.12, hi - 0.12):
                        part(s * (w / 2 + 0.29), z, 0.33, 0.05, 0.15, trim, th=0.03)
                part(0, lo - 0.07, w + 0.34, 0.08, 0.16, trim, th=0.1)
                part(0, hi + 0.09, w + 0.36, 0.13, 0.15, trim, th=0.08)
                part(0, hi + 0.18, w + 0.12, 0.08, 0.15, trim, th=0.06)
                part(0, hi + 0.24, w * 0.45, 0.07, 0.15, trim, th=0.05)
            else:
                part(0, m, w, hi - lo, 0.01, DARK)
                for i in range(6):
                    part(-w / 2 + (i + 0.5) * w / 6, m, w / 6 - 0.012, hi - lo - 0.04, 0.05, (0.15, 0.1, 0.06), th=0.03, vary=0.22)
                for z in (lo + 0.35, hi - 0.35):
                    part(0, z, w * 0.94, 0.09, 0.08, DARK, th=0.03)
                for s in (-1, 1):
                    part(s * (w / 2 + 0.06), m, 0.13, hi - lo + 0.1, 0.11, OLD)
                part(0, hi + 0.07, w + 0.3, 0.13, 0.12, OLD)
    # The bank of earth behind boards that keeps the floor warm, not across the door.
    for side in "frbl":
        L = X if side in "fb" else Y
        a0, a1 = (-L - 0.2, 0.1) if side == "f" else (-L - 0.2, L + 0.2)
        c = P[side]((a0 + a1) / 2, 0.17, 0.24)
        s = (a1 - a0, 0.3, 0.3)
        p.box(c, s if side in "fb" else (s[1], s[0], s[2]), (0.11, 0.085, 0.06), EARTH, bev=0.03)
        for z in (0.1, 0.27):
            c = P[side]((a0 + a1) / 2, z, 0.41)
            p.box(c, (a1 - a0, 0.03, 0.15) if side in "fb" else (0.03, a1 - a0, 0.15), OLD)
    # Two plank steps and a small roof on posts over the door.
    p.box((0.77, -Y - 0.55, 0.1), (1.35, 0.95, 0.1), OLD)
    p.box((0.77, -Y - 1.15, 0.03), (1.2, 0.32, 0.08), OLD)
    for s in (-1, 1):
        p.log((0.77 + s * 0.6, -Y - 0.92, 0.0), (0.77 + s * 0.6, -Y - 0.92, 2.08), 0.045, bark, seg=7)
    for i in range(7):
        p.beam((0.77 - 0.78 + i * 0.26, -Y - 0.02, 2.4), (0.77 - 0.78 + i * 0.26, -Y - 1.2, 2.04), 0.25, 0.025, OLD, vary=0.22)
    ridge = H + 1.85
    if roof == "thatch":
        k = len(p.bm.verts)
        thatch(p, 2 * Y, 2 * X, H + 0.12, ridge + 0.1, over=0.5, hip=1.0)
        p.bm.verts.ensure_lookup_table()
        bmesh.ops.rotate(p.bm, verts=p.bm.verts[k:], cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, "Z"))
    else:
        # Boards from ridge to eave, two layers with the joints broken, moss and all.
        N = 34
        for s in (-1, 1):
            for lay in range(2):
                for i in range(N):
                    y = -Y - 0.55 + (i + 0.5 + lay * 0.5) * (2 * Y + 1.1) / (N + 0.5)
                    e = p.r.uniform(-0.05, 0.05)
                    dz = 0.028 * lay + p.r.uniform(0, 0.012)
                    p.beam((s * 0.0, y, ridge + dz), (s * (X + 0.52 + e), y, H - 0.42 + dz - e), 0.2, 0.026, (0.15, 0.128, 0.105), vary=0.26, bev=0)
        for s in (-1, 1):
            p.beam((s * 0.09, -Y - 0.6, ridge + 0.05), (s * 0.09, Y + 0.6, ridge + 0.05), 0.2, 0.035, DARK, roll=s * 0.7)
            for e in (-1, 1):
                p.beam((0, e * (Y + 0.6), ridge + 0.02), (s * (X + 0.56), e * (Y + 0.6), H - 0.43), 0.03, 0.17, trim)
        # Boarded gables, with the little loft window.
        for e in (-1, 1):
            for i in range(20):
                x = -X - 0.1 + (i + 0.5) * (2 * X + 0.2) / 20
                h = (ridge - H + 0.1) * (1 - abs(x) / (X + 0.5)) + 0.12
                p.box((x, e * (Y + 0.06), H - 0.16 + h / 2), (0.205, 0.03, h), OLD, vary=0.24)
            p.box((0, e * (Y + 0.1), H + 0.72), (0.34, 0.03, 0.42), (0.012, 0.014, 0.017), EARTH)
            for sx in (-1, 1):
                p.box((sx * 0.21, e * (Y + 0.12), H + 0.72), (0.09, 0.04, 0.56), trim)
            for z in (0.49, 0.96):
                p.box((0, e * (Y + 0.12), H + z), (0.52, 0.04, 0.08), trim)
    for j in range(9):
        z = ridge - 0.5 + j * 0.125
        for a in range(4):
            o = Matrix.Rotation(a * math.pi / 2, 3, "Z") @ Vector((0.12 if j % 2 else -0.12, -0.2, 0))
            p.box((0.75 + o.x, 0.7 + o.y, z), (0.26, 0.13, 0.11) if a % 2 == 0 else (0.13, 0.26, 0.11), BRICK, EARTH, vary=0.25, bev=0.008)
    p.box((0.75, 0.7, ridge + 0.62), (0.6, 0.6, 0.07), (0.15, 0.07, 0.05), EARTH)
    p.box((0.75, 0.7, ridge + 0.66), (0.24, 0.24, 0.03), (0.01, 0.01, 0.01), EARTH)
    return p


def log_izba_a():
    return izba(271, (0.15, 0.115, 0.08), (0.42, 0.43, 0.4), "planks")


def log_izba_b():
    return izba(277, (0.115, 0.094, 0.074), (0.12, 0.22, 0.3), "thatch")


def log_izba_c():
    return izba(281, (0.17, 0.115, 0.07), (0.16, 0.25, 0.17), "planks")


def kolkhoz_barn():
    """The collective farm's cattle barn: brick piers, log walls between them, a long shingled roof."""
    p = Prop(283)
    X, Y, H, r = 8.3, 4.3, 2.9, 0.11
    bays = 4
    white = (0.4, 0.375, 0.33)

    def pier(x, y):
        for j in range(22):
            k = 0.52 + (0.03 if j % 2 else 0.0)
            chip = p.r.random() < 0.07 or j < 4
            p.box((x, y, 0.07 + j * 0.134), (k, k, 0.128), BRICK if chip else white, EARTH, vary=0.12, bev=0.01)
    xs = [-X + i * 2 * X / bays for i in range(bays + 1)]
    for x in xs:
        for s in (-1, 1):
            pier(x, s * Y)
    for s in (-1, 1):
        pier(s * X, 0)
    grey = (0.135, 0.11, 0.085)
    for j in range(14):
        z = 0.14 + j * r * 1.86
        for s in (-1, 1):
            for i in range(bays):
                a, b = xs[i] + 0.2, xs[i + 1] - 0.2
                mid = (a + b) / 2
                gate = s < 0 and i == 1 and z < 2.4
                win = not gate and 1.7 < z < 2.35 and not (s < 0 and i == 1)
                if gate:
                    continue
                if win:
                    p.log((a, s * Y, z), (mid - 0.4, s * Y, z), r, grey, seg=8)
                    p.log((mid + 0.4, s * Y, z), (b, s * Y, z), r, grey, seg=8)
                else:
                    p.log((a, s * Y, z), (b, s * Y, z), r, grey, seg=8)
            for a, b, g in ((-Y + 0.2, -0.2, 0), (0.2, Y - 0.2, 0)):
                p.log((s * X, a, z), (s * X, b, z), r, grey, seg=8)
    for s in (-1, 1):
        for i in range(bays):
            mid = (xs[i] + xs[i + 1]) / 2
            if s < 0 and i == 1:
                for d in (-1, 1):
                    for k in range(8):
                        p.box((mid + d * (0.12 + k * 0.23), -Y - 0.1, 1.24), (0.215, 0.035, 2.4), OLD, vary=0.24)
                    for z in (0.45, 2.05):
                        p.box((mid + d * 0.93, -Y - 0.14, z), (1.8, 0.035, 0.13), DARK)
                    p.beam((mid + d * 0.1, -Y - 0.145, 0.45), (mid + d * 1.75, -Y - 0.145, 2.05), 0.035, 0.12, DARK)
                p.box((mid, -Y - 0.05, 2.55), (4.0, 0.2, 0.16), DARK)
                continue
            p.box((mid, s * Y, 2.03), (0.8, 0.05, 0.62), (0.012, 0.014, 0.016), EARTH)
            for sx in (-1, 0, 1):
                p.box((mid + sx * 0.42, s * (Y + 0.09), 2.03), (0.07, 0.05, 0.72), OLD)
            for z in (1.68, 2.38):
                p.box((mid, s * (Y + 0.09), z), (0.96, 0.06, 0.08), OLD)
    ridge = H + 2.7
    rows = 13
    for s in (-1, 1):
        a = Vector((0, 0, ridge))
        b = Vector((0, s * (Y + 0.75), H - 0.38))
        p.beam((0, b.y / 2, (a.z + b.z) / 2 - 0.12), (0.001, b.y / 2, (a.z + b.z) / 2 - 0.12), 0.01, 0.01, DARK)
        q = (b - a).normalized()
        p.box(((0, b.y / 2, (a.z + b.z) / 2 - 0.09)), (2 * X + 1.1, (b - a).length - 0.1, 0.02), DARK, rot=(math.atan2(q.z, q.y), 0, 0), bev=0)
        for j in range(rows):
            t0, t1 = j / rows, min(1.02, (j + 1.35) / rows)
            m = 44
            for i in range(m):
                x = -X - 0.65 + (i + 0.5 + (j % 2) * 0.4) * (2 * X + 1.3) / (m + 0.4)
                q0, q1 = a.lerp(b, t0), a.lerp(b, t1 + p.r.uniform(-0.012, 0.012))
                p.beam((x, q0.y, q0.z - 0.02), (x, q1.y, q1.z + 0.05), 0.385, 0.022, (0.14, 0.122, 0.102), vary=0.12, bev=0)
    p.beam((-X - 0.7, 0, ridge + 0.05), (X + 0.7, 0, ridge + 0.05), 0.4, 0.06, DARK)
    for e in (-1, 1):
        for i in range(30):
            y = -Y - 0.15 + (i + 0.5) * (2 * Y + 0.3) / 30
            h = (ridge - H) * (1 - abs(y) / (Y + 0.35)) + 0.1
            p.box((e * (X + 0.05), y, H + h / 2 - 0.05), (0.035, 0.27, h), OLD, vary=0.24)
        p.box((e * (X + 0.09), 0, H + 0.95), (0.04, 1.1, 1.3), DARK)
    for x in (-4.2, 0.0, 4.2):
        p.box((x, 0, ridge + 0.3), (0.55, 0.55, 0.6), OLD)
        p.box((x, 0, ridge + 0.68), (0.85, 0.85, 0.06), DARK)
    return p


def fence_picket():
    """The fence of the street front: pickets on two rails, no two cut alike."""
    p = Prop(227)
    for x in (-1.5, 0.0):
        p.log((x, 0.06, -0.3), (x + p.r.uniform(-0.02, 0.02), 0.06, 1.16), 0.055, seg=8)
    for z in (0.32, 0.86):
        p.beam((-1.5, 0.0, z), (1.5, 0.0, z + p.r.uniform(-0.02, 0.02)), 0.04, 0.075, OLD)
    n = 19
    for i in range(n):
        h = 1.1 + p.r.uniform(-0.05, 0.05)
        x = -1.5 + (i + 0.5) * 3.0 / n
        w = p.r.uniform(0.068, 0.088)
        lean = p.r.uniform(-0.03, 0.03)
        bm = bmesh.new()
        pr = [(-w / 2, 0.05), (w / 2, 0.05), (w / 2, h - 0.08), (0, h), (-w / 2, h - 0.08)]
        f = [bm.verts.new((q[0] + lean * q[1], -0.032, q[1])) for q in pr]
        k = [bm.verts.new((q[0] + lean * q[1], -0.01, q[1])) for q in pr]
        bm.faces.new(f)
        bm.faces.new(k[::-1])
        for j in range(5):
            bm.faces.new([f[j], k[j], k[(j + 1) % 5], f[(j + 1) % 5]])
        p._add(bm, Matrix.Translation((x, 0, 0)), OLD, WOOD, 0.24, False, 2)
    return p


def gate():
    """One leaf of a yard gate: boards on a frame with a brace, hung on its post at -X."""
    p = Prop(229)
    p.log((-1.17, 0, -0.3), (-1.17, 0, 1.75), 0.085, seg=10)
    for z in (0.28, 1.12):
        p.beam((-1.1, 0.03, z), (1.12, 0.03, z), 0.045, 0.09, DARK)
    p.beam((-1.05, 0.035, 0.3), (1.05, 0.035, 1.1), 0.04, 0.085, DARK)
    n = 13
    for i in range(n):
        h = 1.22 + 0.16 * math.sin(math.pi * (i + 0.5) / n) + p.r.uniform(-0.02, 0.02)
        p.box((-1.08 + (i + 0.5) * 2.2 / n, -0.01, 0.1 + h / 2), (2.2 / n - 0.02, 0.026, h), OLD, vary=0.22)
    for z in (0.28, 1.12):
        p.box((-1.0, 0.055, z), (0.36, 0.012, 0.05), IRON, RUST)
    return p


def dung():
    """The heap behind the byre, with the fork left in it."""
    p = Prop(233)
    p.lump((0, 0, 0), (1.25, 1.0, 0.75), (0.095, 0.075, 0.045), THATCH, 3, 0.09)
    p.lump((0.75, 0.3, 0), (0.8, 0.7, 0.42), (0.12, 0.095, 0.055), THATCH, 3, 0.1)
    for i in range(46):
        a, d = p.r.uniform(0, math.tau), p.r.uniform(0.2, 1.15)
        x, y = math.cos(a) * d * 1.1, math.sin(a) * d * 0.9
        z = 0.75 * math.sqrt(max(0.0, 1 - (d / 1.2) ** 2))
        q = p.r.uniform(0, math.pi)
        p.rod((x, y, z), (x + math.cos(q) * 0.3, y + math.sin(q) * 0.3, max(0.02, z - 0.05 + p.r.uniform(-0.05, 0.06))), 0.009, STRAW, THATCH, seg=4, caps=False)
    p.rod((0.2, -0.2, 0.55), (0.55, -0.85, 1.75), 0.019, OLD, WOOD, seg=7)
    return p


def yard_well():
    """Log crib, windlass and a little boarded roof."""
    p = Prop(239)
    k = 0.52
    for j in range(5):
        z = 0.09 + j * 0.165
        for s in (-1, 1):
            p.log((-k - 0.17, s * k, z), (k + 0.17, s * k, z), 0.088, (0.13, 0.105, 0.08), seg=9)
            p.log((s * k, -k - 0.17, z + 0.082), (s * k, k + 0.17, z + 0.082), 0.088, (0.13, 0.105, 0.08), seg=9)
    p.box((0, 0, 0.45), (0.96, 0.96, 0.02), (0.006, 0.006, 0.007), EARTH)
    for s in (-1, 1):
        p.log((s * 0.72, 0, 0), (s * 0.72, 0, 1.95), 0.06, seg=9)
    p.log((-0.85, 0, 1.3), (0.8, 0, 1.3), 0.085, seg=12)
    for i in range(6):
        p.rod((-0.16 + i * 0.03, 0, 1.205), (-0.145 + i * 0.03, 0, 1.395), 0.1, (0.05, 0.045, 0.04), RUST, seg=10, caps=False)
    p.rod((0.8, 0, 1.3), (0.95, 0, 1.3), 0.014, IRON, RUST)
    p.rod((0.95, 0, 1.3), (0.95, 0.05, 1.02), 0.014, IRON, RUST)
    p.rod((0.95, 0.05, 1.02), (1.15, 0.05, 1.02), 0.018, OLD, WOOD)
    p.rod((-0.05, -0.09, 1.3), (-0.05, -0.09, 1.02), 0.006, IRON, RUST)
    p.lathe([(0.0, 0.0), (0.1, 0.0), (0.135, 0.24), (0.125, 0.24), (0.09, 0.02)], Matrix.Translation((-0.05, -0.09, 0.74)), (0.11, 0.11, 0.11), RUST, 14)
    for s in (-1, 1):
        for i in range(8):
            x = -0.95 + (i + 0.5) * 1.9 / 8
            p.beam((x, 0, 2.18 + p.r.uniform(0, 0.015)), (x, s * 0.72, 1.74), 0.225, 0.022, OLD, vary=0.22)
    p.beam((-0.95, 0, 2.2), (0.95, 0, 2.2), 0.12, 0.035, DARK)
    return p


def chopping_block():
    p = Prop(241)
    p.log((0, 0, -0.02), (0, 0, 0.5), 0.27, seg=16)
    p.rod((0.02, 0.0, 0.62), (-0.5, -0.12, 0.98), 0.018, (0.24, 0.17, 0.1), WOOD, seg=8)
    p.box((0.05, 0.01, 0.55), (0.05, 0.035, 0.17), IRON, RUST, rot=(0, 0.6, 0.2))
    for i in range(17):
        a, d = p.r.uniform(0, math.tau), p.r.uniform(0.42, 1.05)
        x, y, q = math.cos(a) * d, math.sin(a) * d, p.r.uniform(0, math.pi)
        z = 0.06 + (0.1 if i % 5 == 0 else 0)
        p.beam((x - math.cos(q) * 0.2, y - math.sin(q) * 0.2, z), (x + math.cos(q) * 0.2, y + math.sin(q) * 0.2, z + p.r.uniform(-0.02, 0.03)), 0.1, 0.085, PINE if i % 3 else (0.13, 0.09, 0.06), roll=p.r.uniform(0, 1.5), bev=0.012)
    return p


def grindstone():
    p = Prop(251)
    for s in (-1, 1):
        p.beam((-0.55, s * 0.17, 0.72), (0.55, s * 0.17, 0.72), 0.07, 0.09, OLD)
        for x in (-0.45, 0.45):
            p.beam((x, s * 0.17, 0.72), (x * 1.25, s * 0.27, 0), 0.07, 0.07, OLD)
    p.lathe([(0.0, -0.06), (0.36, -0.06), (0.37, 0.0), (0.36, 0.06), (0.0, 0.06)], Matrix.Translation((0, 0, 0.8)) @ Matrix.Rotation(math.pi / 2, 4, "X"), (0.24, 0.225, 0.2), EARTH, 26)
    p.rod((0, -0.36, 0.8), (0, 0.3, 0.8), 0.016, IRON, RUST)
    p.rod((0, -0.36, 0.8), (0.1, -0.36, 1.0), 0.014, IRON, RUST)
    p.rod((0.1, -0.36, 1.0), (0.1, -0.5, 1.0), 0.02, OLD, WOOD)
    return p


def notice_board():
    """The board of the village soviet, still papered with the orders of June."""
    p = Prop(257)
    for s in (-1, 1):
        p.log((s * 0.78, 0, -0.2), (s * 0.78, 0, 2.0), 0.055, seg=9)
    for i in range(6):
        p.box((0, -0.05, 0.92 + i * 0.165), (1.72, 0.03, 0.158), OLD, vary=0.18)
    p.box((0, -0.12, 2.0), (1.95, 0.34, 0.03), DARK, rot=(0.25, 0, 0))
    for x, z, w, h, a in ((-0.5, 1.45, 0.36, 0.5, 0.03), (-0.05, 1.5, 0.42, 0.56, -0.04), (0.47, 1.38, 0.34, 0.44, 0.06), (0.5, 1.72, 0.3, 0.2, -0.02), (-0.45, 1.08, 0.26, 0.2, 0.1)):
        p.box((x, -0.071, z), (w, 0.004, h), (0.44, 0.4, 0.31) if w < 0.4 else (0.36, 0.1, 0.07), CLOTH, rot=(0, a, 0), bev=0, vary=0.08)
        for k in range(5):
            if w < 0.4 and h > 0.3:
                p.box((x, -0.0745, z + h * (0.3 - k * 0.14)), (w * 0.7, 0.002, 0.018), (0.1, 0.09, 0.08), CLOTH, rot=(0, a, 0), bev=0)
    return p


def harrow():
    """Spike harrow, as pulled behind a horse or the tractor."""
    p = Prop(263)
    for i in range(5):
        x = -0.7 + i * 0.35
        pts = [(x + (0.09 if j % 2 else -0.09), -0.75 + j * 0.3, 0.2) for j in range(6)]
        for a, b in zip(pts, pts[1:]):
            p.beam(a, b, 0.04, 0.022, RUSTY, RUST, bev=0.003)
        for q in pts:
            p.rod((q[0], q[1], 0.24), (q[0], q[1], 0.0), 0.014, IRON, RUST, 0.004, seg=5)
    for y in (-0.6, 0.0, 0.6):
        p.beam((-0.84, y, 0.225), (0.84, y, 0.225), 0.05, 0.02, RUSTY, RUST, bev=0.003)
    p.beam((-0.85, -0.95, 0.2), (0.85, -0.95, 0.2), 0.07, 0.07, OLD)
    for s in (-1, 1):
        p.rod((s * 0.6, -0.95, 0.2), (s * 0.55, -0.72, 0.2), 0.01, IRON, RUST, seg=5)
    return p


# ------------------------------------------------------------------ road and rail side

def pole(p, h=6.6, lean=0.0, broken=False):
    top = Vector((lean, 0, h))
    p.rod((0, 0, -0.5), top, 0.125, (0.095, 0.075, 0.055), WOOD, 0.085, 10)
    p.rod((0.2, 0.05, -0.4), (0.16, 0.05, 1.3), 0.1, DARK, WOOD, 0.09, 8)  # the ground stub it is wired to
    for z in (0.45, 1.05):
        p.lathe([(0.17, 0), (0.17, 0.05)], Matrix.Translation((0.08, 0.02, z)), IRON, RUST, 10)
    if broken:
        return
    for dz in (0.25, 0.7):
        z = h - dz
        p.box((lean * z / h, 0.0, z), (1.35, 0.09, 0.1), DARK)
        for x in (-0.58, -0.25, 0.25, 0.58):
            m = Matrix.Translation((lean * z / h + x, 0, z + 0.05))
            p.lathe([(0.012, 0), (0.012, 0.06), (0.04, 0.06), (0.045, 0.1), (0.028, 0.12), (0.036, 0.15), (0, 0.17)], m, (0.45, 0.47, 0.44), PAINT, 9)


def telegraph_pole():
    p = Prop(73)
    pole(p)
    return p


def telegraph_broken():
    p = Prop(79)
    pole(p, 1.9, 0.12, True)
    a, b = Vector((0.12, 0, 1.85)), Vector((3.9, 0.9, 0.12))
    p.rod(a, b, 0.115, (0.095, 0.075, 0.055), WOOD, 0.085, 10)
    d = (b - a).normalized()
    for k in (0.5, 0.95):
        c = b - d * k
        p.beam(c + Vector((0.1, -0.65, 0.1)), c + Vector((-0.1, 0.65, 0.02)), 0.09, 0.1, DARK)
    for _ in range(5):  # splinters at the break
        p.beam(a + Vector((p.r.uniform(-0.08, 0.08), p.r.uniform(-0.08, 0.08), -0.1)), a + Vector((p.r.uniform(-0.1, 0.1), p.r.uniform(-0.1, 0.1), p.r.uniform(0.1, 0.32))), 0.03, 0.02, (0.33, 0.23, 0.13), bev=0)
    return p


# ------------------------------------------------------------------ rubble

def brick_rubble():
    p = Prop(83)
    p.lump((0, 0, 0), (1.35, 0.95, 0.42), (0.13, 0.085, 0.06), EARTH, 3, 0.14)
    for _ in range(120):
        a, d = p.r.uniform(0, math.tau), math.sqrt(p.r.random())
        x, y = math.cos(a) * d * 1.45, math.sin(a) * d * 1.05
        z = max(0.03, 0.44 * math.sqrt(max(0, 1 - (x / 1.4) ** 2 - (y / 1.0) ** 2)))
        white = p.r.random() < 0.2
        k = p.r.choice((1.0, 1.0, 0.55))
        p.box((x, y, z), (0.25 * k, 0.12, 0.065), (0.42, 0.38, 0.31) if white else BRICK, EARTH, [p.r.uniform(-0.7, 0.7) for _ in range(2)] + [p.r.uniform(0, 3)], 0.006, 0.22)
    for i in range(5):
        a = p.r.uniform(0, math.tau)
        p.beam((math.cos(a) * 0.2, math.sin(a) * 0.2, 0.35), (math.cos(a) * 1.5, math.sin(a) * 1.3, p.r.uniform(0.1, 0.85)), 0.12, 0.1, CHAR if i % 2 else DARK)
    return p


def burnt_beams():
    p = Prop(89)
    p.lump((0, 0, 0), (1.6, 1.3, 0.2), (0.03, 0.028, 0.026), EARTH, 3, 0.12)
    for i in range(16):
        a = p.r.uniform(0, math.tau)
        x, y = p.r.uniform(-0.6, 0.6), p.r.uniform(-0.5, 0.5)
        L = p.r.uniform(0.7, 1.7)
        z = p.r.uniform(0.08, 0.4)
        p.log((x - math.cos(a) * L / 2, y - math.sin(a) * L / 2, z), (x + math.cos(a) * L / 2, y + math.sin(a) * L / 2, z + p.r.uniform(-0.05, 0.4)), p.r.uniform(0.05, 0.1), CHAR if i % 3 else (0.05, 0.035, 0.025), (0.03, 0.025, 0.02), 7)
    return p


def fallen_log():
    p = Prop(97)
    p.log((-1.9, 0, 0.2), (1.7, 0.15, 0.17), 0.21, seg=14)
    for x, a in ((-0.9, 0.5), (0.2, -0.7), (1.0, 0.8)):
        p.log((x, 0.05, 0.25), (x + 0.25, a * 0.7, 0.55), 0.045, seg=7)
    return p


def tent():
    """Pup tent from two buttoned shelter quarters."""
    p = Prop(101)
    bm = bmesh.new()
    n, L = 8, 2.1
    rows = []
    for i in range(n + 1):
        y = -L / 2 + L * i / n
        sag = 0.07 * math.sin(math.pi * i / n)
        rows.append([bm.verts.new((x, y, z)) for x, z in ((-0.85, 0.0), (-0.45, 0.42 - sag), (0, 0.98 - sag), (0.45, 0.42 - sag), (0.85, 0.0))])
    for a, b in zip(rows, rows[1:]):
        for k in range(4):
            bm.faces.new([a[k], a[k + 1], b[k + 1], b[k]])
    bm.faces.new([rows[-1][k] for k in range(5)])
    bm.faces.new([rows[0][0], rows[0][1], rows[0][2]])
    p._add(bm, Matrix(), CANVAS, CLOTH, 0.05, False)
    p.rod((0, -L / 2 - 0.02, 0), (0, -L / 2 - 0.02, 1.02), 0.018, PINE, WOOD, seg=6)
    for s in (-1, 1):
        for y in (-0.9, 0, 0.9):
            p.rod((s * 0.98, y, 0), (s * 0.86, y, 0.1), 0.014, DARK, WOOD, seg=5)
    p.lump((0.0, 0.1, 0), (0.6, 0.85, 0.08), STRAW, CLOTH, 2, 0.2)
    return p


# ------------------------------------------------------------------ burnt-out GAZ-AA lorry

def truck_wreck():
    """GAZ-AA lorry, burnt out: 5.3 x 2.0 x 1.97 m, wheelbase 3.34 m, single front and twin rear wheels."""
    p = Prop(103)
    B, R = (0.075, 0.042, 0.027), (0.15, 0.07, 0.033)
    for s in (-1, 1):
        p.box((s * 0.42, 0.15, 0.62), (0.07, 4.9, 0.14), B, RUST)
    for y in (-2.0, -0.8, 0.5, 1.5, 2.45):
        p.box((0, y, 0.62), (0.84, 0.07, 0.09), B, RUST)
    fy, ry = -1.72, 1.62
    for y in (fy, ry):
        p.rod((-0.75, y, 0.4), (0.75, y, 0.4), 0.045, B, RUST)
    p.lathe([(0, -0.16), (0.12, -0.14), (0.17, 0), (0.12, 0.14), (0, 0.16)], Matrix.Translation((0, ry, 0.4)) @ Euler((0, math.pi / 2, 0)).to_matrix().to_4x4(), B, RUST, 12)

    def wheel(x, y, z, tilt=0.0, tyre=False):
        m = Matrix.Translation((x, y, z)) @ Euler((0, math.pi / 2 + tilt, 0)).to_matrix().to_4x4()
        for a in (0.27, ):
            p.lathe([(a, -0.055), (a + 0.035, -0.06), (a + 0.02, -0.02), (a + 0.02, 0.02), (a + 0.035, 0.06), (a, 0.055), (a, -0.055)], m, R, RUST, 22)
        p.lathe([(0, -0.05), (0.09, -0.05), (0.11, 0.0), (0.09, 0.05), (0, 0.05)], m, B, RUST, 12)
        for k in range(6):
            t = math.tau * k / 6
            p.rod(m @ Vector((math.cos(t) * 0.08, math.sin(t) * 0.08, 0)), m @ Vector((math.cos(t) * 0.27, math.sin(t) * 0.27, 0)), 0.028, R, RUST, seg=6)
        if tyre:
            p.lathe([(0.29, -0.07), (0.36, -0.08), (0.41, -0.05), (0.415, 0.05), (0.36, 0.08), (0.29, 0.07)], m, (0.02, 0.019, 0.018), EARTH, 24)
    wheel(-0.74, fy, 0.31, 0.06)
    wheel(0.74, fy, 0.4, -0.05, True)
    for x in (-0.86, -0.68, 0.86):
        wheel(x, ry, 0.31)
    # Bonnet, engine, radiator, wings.
    p.box((0, -2.28, 0.98), (0.56, 0.09, 0.68), B, RUST, bev=0.03)
    p.box((0, -2.33, 0.98), (0.44, 0.02, 0.56), (0.03, 0.022, 0.018), RUST)
    p.box((0, -1.75, 0.85), (0.34, 0.75, 0.42), (0.045, 0.04, 0.036), RUST, bev=0.03)
    p.box((-0.17, -1.72, 1.29), (0.34, 1.05, 0.02), R, RUST, (0, -0.35, 0.02))
    p.box((0.52, -1.6, 0.97), (0.02, 1.0, 0.5), R, RUST, (0, 0.9, 0.15))
    for s in (-1, 1):
        prev = None
        bm = bmesh.new()
        for k in range(9):
            a = math.pi * (0.06 + 0.72 * k / 8)
            c = Vector((0, fy - math.cos(a) * 0.52, 0.4 + math.sin(a) * 0.5 + (0.06 if s > 0 else -0.04)))
            cur = [bm.verts.new(c + Vector((s * x, 0, z))) for x, z in ((0.55, 0.0), (0.72, 0.03), (0.93, -0.03))]
            if prev:
                bm.faces.new([prev[0], cur[0], cur[1], prev[1]])
                bm.faces.new([prev[1], cur[1], cur[2], prev[2]])
            prev = cur
        p._add(bm, Matrix(), R, RUST, 0.06, True)
        p.box((s * 0.78, -0.65, 0.55), (0.3, 1.1, 0.03), R, RUST, (0.02 * s, 0.04, 0))
        p.lathe([(0, -0.12), (0.06, -0.11), (0.115, 0.0), (0.12, 0.05), (0.1, 0.055), (0, 0.03)], Matrix.Translation((s * 0.45, -2.35, 1.02)) @ Euler((math.pi / 2, 0, 0)).to_matrix().to_4x4(), B, RUST, 14)
    # Cab shell: panels, window posts, sagging roof frame, seat springs, wheel.
    p.box((0, -1.12, 1.05), (1.18, 0.03, 0.62), R, RUST)
    p.box((0, 0.02, 1.15), (1.3, 0.03, 0.85), R, RUST)
    for s in (-1, 1):
        p.box((s * 0.65, -0.3, 0.98), (0.03, 0.62, 0.55), R if s > 0 else B, RUST)
        p.beam((s * 0.6, -1.12, 1.3), (s * 0.6, -0.98, 1.93), 0.05, 0.05, B, RUST)
        p.beam((s * 0.64, 0.02, 1.5), (s * 0.63, 0.0, 1.93), 0.06, 0.05, B, RUST)
        p.beam((s * 0.6, -0.98, 1.93), (s * 0.63, 0.0, 1.93), 0.05, 0.05, B, RUST)
    p.box((0.64, -1.28, 0.98), (0.03, 0.62, 0.55), R, RUST, (0, 0, 1.0))
    p.beam((-0.6, -0.98, 1.93), (0.6, -0.98, 1.93), 0.05, 0.06, B, RUST)
    p.beam((-0.63, 0, 1.93), (0.63, 0, 1.93), 0.05, 0.06, B, RUST)
    for y in (-0.65, -0.32):
        p.beam((-0.6, y, 1.93), (0.6, y, 1.86), 0.04, 0.02, B, RUST)
    p.box((0.28, -0.5, 1.9), (0.62, 0.95, 0.012), R, RUST, (0.02, 0.09, 0))
    p.box((0, -0.25, 0.85), (1.1, 0.5, 0.16), CHAR, RUST, bev=0.03)
    p.lathe([(0.19, -0.012), (0.205, 0), (0.19, 0.012), (0.178, 0), (0.19, -0.012)], Matrix.Translation((-0.3, -0.75, 1.24)) @ Euler((-0.6, 0, 0)).to_matrix().to_4x4(), CHAR, RUST, 18)
    p.rod((-0.3, -0.75, 1.24), (-0.3, -1.12, 0.95), 0.018, CHAR, RUST, seg=6)
    # Load bed: scorched planks, some burnt through, one side board left.
    for i in range(12):
        x = -0.92 + (i + 0.5) * 1.84 / 12
        if i in (3, 4, 8):
            a, b = (0.15, p.r.uniform(0.7, 1.1)), (p.r.uniform(1.9, 2.1), 2.6)
        elif i == 9:
            continue
        else:
            a, b = (0.15, 2.6), None
        for seg in (a, b):
            if seg:
                p.box((x, (seg[0] + seg[1]) / 2, 0.86), (0.145, seg[1] - seg[0], 0.03), CHAR if i % 2 else (0.05, 0.038, 0.03), WOOD, vary=0.3)
    for y in (0.35, 1.05, 1.75, 2.4):
        p.box((0, y, 0.78), (1.84, 0.09, 0.11), CHAR, WOOD)
    for k in range(3):
        p.box((-0.93, 1.38 + 0.15 * (k == 2), 1.0 + k * 0.17), (0.03, 2.44 - 0.5 * (k == 2), 0.155), CHAR if k else (0.06, 0.045, 0.033), WOOD, vary=0.25)
        if k < 2:
            p.box((0, 0.16, 1.0 + k * 0.17), (1.84, 0.03, 0.155), CHAR, WOOD, vary=0.25)
    for y in (0.4, 1.2, 2.2):
        p.box((-0.955, y, 1.1), (0.03, 0.06, 0.6), B, RUST)
    p.box((1.25, 1.5, 0.05), (0.45, 2.3, 0.03), CHAR, WOOD, (0.0, 0.05, 0.1))
    p.lump((0, 0.2, 0), (1.25, 2.6, 0.05), (0.024, 0.021, 0.019), EARTH, 3, 0.1)
    return p


# ------------------------------------------------------------------ burnt-out tanks, from our own tank models

def tank_wreck(tank, turret, gun, hatch, turret_yaw, blown, seed):
    """Our own tank model after a fire: rust and soot, hatches open, a track thrown, wheels missing."""
    import json
    p = Prop(seed)
    repo = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
    g = json.load(open(os.path.join(repo, "data", "vehicles.json"), encoding="utf-8"))[tank]["gear"]
    bpy.ops.import_scene.gltf(filepath=os.path.join(repo, "assets", "models", "vehicles", tank + ".glb"))
    parts = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
    B, R = (0.06, 0.036, 0.025), (0.125, 0.06, 0.03)

    def put(name, m, col, cls=RUST, keep=None):
        o = parts[name]
        bm = bmesh.new()
        bm.from_mesh(o.data)
        if keep:
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())], context="FACES")
        if cls == RUST:  # buckled by the heat
            for v in bm.verts:
                v.co += Vector((math.sin(v.co.y * 3.1 + seed), 0, math.sin(v.co.x * 4.0 + v.co.y * 2.0))) * 0.012
        p._add(bm, m, col, cls, 0.05, False)

    V = lambda x, y, z: Vector((x, -z, y))  # game frame to Blender
    put("Hull", Matrix(), B)
    piv = parts[turret].location.copy()
    if blown:
        tm = Matrix.Translation(V(*blown)) @ Euler((0.5, 2.75, turret_yaw)).to_matrix().to_4x4()
        p.lathe([(0, 0), (0.6, 0.0)], Matrix.Translation(piv + Vector((0, 0, 0.01))), CHAR, RUST, 20)
    else:
        tm = Matrix.Translation(piv + Vector((0.03, 0, 0.02))) @ Euler((0.03, -0.04, turret_yaw)).to_matrix().to_4x4()
    put(turret, tm, R)
    go = parts[gun].location - piv
    put(gun, tm @ Matrix.Translation(go) @ Matrix.Rotation(-0.16, 4, "X"), B)
    ho = parts[hatch].location - piv
    put(hatch, tm @ Matrix.Translation(ho) @ Matrix.Rotation(1.9, 4, "X"), R)
    for s in (-1, 1):
        x = s * g["track_x"]
        for i, z in enumerate(g["wheels_z"]):
            if s < 0 and i == 1:
                put("Wheel", Matrix.Translation(V(x - 1.0, 0.1, z + 0.5)) @ Matrix.Rotation(1.45, 4, "Y"), R)
                continue
            put("Wheel", Matrix.Translation(V(x, g["wheel_y"], z)), R if i % 2 else B)
        put("Sprocket", Matrix.Translation(V(x, g["sprocket"][1], g["sprocket"][0])), B)
        put("Idler", Matrix.Translation(V(x, g["idler"][1], g["idler"][0])), B)
        n = int(5.2 / g["pitch"])
        for i in range(n):
            z = -2.0 + i * g["pitch"]
            y, xx, roll = g["link_t"] * 0.5, x, 0.0
            if s < 0:  # thrown track: trails off behind, twisting
                z += 1.6
                xx = x - 0.3 * max(0.0, (z - 1.2)) ** 1.4
                y += 0.05 * abs(math.sin(i * 0.31)) * (z > 1.0)
            elif i * g["pitch"] > 4.0:
                break
            put("LinkA" if i % 2 else "LinkB", Matrix.Translation(V(xx, y, z)), B)
    p.lump((0, 0.1, 0), (1.55, 2.75, 0.07), (0.02, 0.018, 0.017), EARTH, 3, 0.1)
    for o in list(parts.values()):
        bpy.data.objects.remove(o)
    return p


def wreck_t26():
    return tank_wreck("t26", "Turret_39", "Gun_20k", "Hatch_39", 0.6, None, 111)


def wreck_bt7():
    return tank_wreck("bt7", "Turret_37", "Gun_20k", "Hatch_37", 0.9, (-2.1, 0.62, 1.2), 113)


def wreck_pz38t():
    return tank_wreck("pz38t", "Turret", "Gun_kwk38t", "Hatch", -0.45, None, 127)


# ------------------------------------------------------------------ fences, walls, wire: modules 3 m long that tile

def fence_plank(gaps=(), lean=0.0, seed=131):
    p = Prop(seed)
    for x in (-1.5, 0.0):
        p.log((x, 0.05, -0.3), (x + p.r.uniform(-0.03, 0.03), 0.05 + lean, 1.5), 0.055, seg=8)
    for z in (0.35, 1.1):
        p.beam((-1.5, 0.0, z), (1.5, 0.0, z + p.r.uniform(-0.03, 0.03)), 0.04, 0.09, DARK)
    n = 20
    for i in range(n):
        if i in gaps:
            continue
        h = 1.38 + p.r.uniform(-0.1, 0.08)
        x = -1.5 + (i + 0.5) * 3.0 / n
        p.box((x, -0.035 + lean * 0.5, h / 2 + 0.04), (3.0 / n - 0.018, 0.022, h), OLD, rot=(-lean * 0.7, p.r.uniform(-0.03, 0.03), 0), vary=0.25)
    return p


def fence_plank_a():
    return fence_plank()


def fence_plank_b():
    p = fence_plank((5, 6, 13), 0.1, 137)
    p.box((0.6, -0.5, 0.03), (1.3, 0.13, 0.022), OLD, rot=(0, 0, 0.5))
    p.box((-0.6, -0.35, 0.03), (1.25, 0.13, 0.022), OLD, rot=(0, 0, -0.2))
    return p


def fence_wattle():
    """Tyn: hazel rods woven between stakes, the fence of every Ukrainian yard."""
    p = Prop(139)
    n = 8
    for i in range(n):
        x = -1.5 + i * 3.0 / n
        p.log((x, 0, -0.2), (x + p.r.uniform(-0.04, 0.04), p.r.uniform(-0.03, 0.03), 1.12 + p.r.uniform(0, 0.25)), 0.03, seg=6)
    rows = 21
    for j in range(rows):
        z = 0.05 + j * 0.05
        ph = math.pi * (j % 2)
        prev = None
        r = p.r.uniform(0.02, 0.028)
        bm = bmesh.new()
        ring0 = None
        for k in range(33):
            x = -1.5 + 3.0 * k / 32
            y = 0.045 * math.cos(math.pi * (x + 1.5) * n / 3.0 + ph)
            zz = z + 0.012 * math.sin(x * 5 + j)
            ring = [bm.verts.new((x, y + math.cos(a) * r, zz + math.sin(a) * r)) for a in (0.4, 1.97, 3.54, 5.11)]
            if ring0:
                for q in range(4):
                    bm.faces.new([ring0[q], ring0[(q + 1) % 4], ring[(q + 1) % 4], ring[q]])
            ring0 = ring
        p._add(bm, Matrix(), [(0.15, 0.105, 0.065), (0.19, 0.145, 0.1), (0.11, 0.08, 0.055)][j % 3], WOOD, 0.2, True, 0)
    return p


def fence_pole():
    p = Prop(149)
    for x in (-1.5, 0.0):
        p.log((x, 0, -0.3), (x, 0, 1.15), 0.06, seg=8)
    for z in (0.35, 0.68, 1.0):
        p.log((-1.55, -0.07, z + p.r.uniform(-0.04, 0.04)), (1.55, -0.07, z + p.r.uniform(-0.04, 0.04)), 0.045, seg=7)
    return p


def stone_wall():
    p = Prop(151)
    for row in range(5):
        z, w = 0.1 + row * 0.19, 0.56 - row * 0.045
        for side in (-1, 1):
            x = -1.5 + (0.12 if row % 2 else 0)
            while x < 1.45:
                L = min(p.r.uniform(0.24, 0.5), 1.5 - x)
                g = p.r.uniform(0.8, 1.15)
                p.box((x + L / 2, side * w * 0.27, z), (L - 0.012, w * 0.5, 0.185), (0.2 * g, 0.19 * g, 0.165 * g), EARTH, [p.r.uniform(-0.06, 0.06) for _ in range(3)], 0.03, 0.12, 0.012)
                x += L
    return p


def wire():
    """Barbed wire on screw pickets: two aprons and a tangle."""
    p = Prop(157)
    for x in (-1.5, 0.0):
        for y, h in ((-0.75, 0.6), (0.0, 1.15), (0.75, 0.6)):
            p.log((x, y, -0.2), (x + p.r.uniform(-0.06, 0.06), y, h), 0.035, seg=6)
    W = 0.009
    def strand(a, b):
        a, b = Vector(a), Vector(b)
        prev = a
        for k in range(1, 7):
            q = a.lerp(b, k / 6) + Vector((0, 0, -0.07 * math.sin(math.pi * k / 6)))
            p.rod(prev, q, W, RUSTY, RUST, seg=3, caps=False)
            t = prev.lerp(q, 0.5)
            p.rod(t + Vector((-0.02, -0.03, -0.03)), t + Vector((0.02, 0.03, 0.03)), W * 0.8, IRON, RUST, seg=3, caps=False)
            prev = q
    for x0, x1 in ((-1.5, 0.0), (0.0, 1.5)):
        for y, h in ((-0.75, 0.6), (0.0, 1.15), (0.75, 0.6)):
            for z in ((0.25, 0.55) if h < 1 else (0.35, 0.72, 1.08)):
                strand((x0, y, z), (x1, y, z))
        for s in (-1, 1):
            strand((x0, 0, 1.1), (x1, s * 0.75, 0.3))
            strand((x1, 0, 1.1), (x0, s * 0.75, 0.3))
    prev = None
    for k in range(97):  # loose coil
        a = k / 96 * math.tau * 8
        q = Vector((-1.5 + 3.0 * k / 96, 0.38 + math.cos(a) * 0.32, 0.36 + math.sin(a) * 0.32))
        if prev:
            p.rod(prev, q, W, RUSTY, RUST, seg=3, caps=False)
        prev = q
    return p


def burnt_house():
    """What a fire leaves of a peasant house: the brick stove with its chimney, and black sill logs."""
    p = Prop(163)
    B1, B2 = (0.23, 0.105, 0.07), (0.17, 0.085, 0.06)
    p.lump((0, 0, 0), (4.0, 2.7, 0.16), (0.03, 0.027, 0.025), EARTH, 4, 0.12)
    # Sill courses, higher in one corner.
    for i in range(6):
        z = 0.13 + i * 0.21
        for a, b in (((-3.7, -2.4), (3.7, -2.4)), ((-3.7, 2.4), (3.7, 2.4)), ((-3.7, -2.4), (-3.7, 2.4)), ((3.7, -2.4), (3.7, 2.4))):
            k = {0: 1.0, 1: p.r.uniform(0.5, 1.0), 2: p.r.uniform(0.2, 0.6)}.get(i, p.r.uniform(0.05, 0.35))
            if i > 2 and a != (-3.7, 2.4) and a != (-3.7, -2.4):
                continue
            if i > 2 and a == (-3.7, -2.4):
                a, b = b, a
            q = (a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k)
            p.log((a[0], a[1], z), (q[0], q[1], z + p.r.uniform(-0.02, 0.02)), 0.105, CHAR, seg=8)

    def bricks(cx, cy, w, d, z0, z1):
        z, j = z0, 0
        while z < z1:
            for sx, sy, L, ax in ((0, -d / 2, w, 0), (0, d / 2, w, 0), (-w / 2, 0, d, 1), (w / 2, 0, d, 1)):
                n = max(1, round(L / 0.27))
                for i in range(n):
                    t = -L / 2 + (i + 0.5) * L / n + (0.06 if j % 2 else -0.06)
                    if p.r.random() < 0.03:
                        continue
                    pos = (cx + sx + (t if not ax else 0), cy + sy + (t if ax else 0), z + 0.045)
                    g = p.r.uniform(0.6, 1.15) * (0.55 if p.r.random() < 0.3 else 1)
                    c = B1 if p.r.random() < 0.6 else B2
                    p.box(pos, ((L / n - 0.015, 0.12, 0.08) if not ax else (0.12, L / n - 0.015, 0.08)), tuple(v * g for v in c), EARTH, vary=0.1)
            p.box((cx, cy, z + 0.045), (w - 0.06, d - 0.06, 0.09), (0.12, 0.11, 0.1), EARTH)
            z += 0.092
            j += 1

    bricks(0.5, 0.3, 1.7, 1.3, 0.1, 1.45)
    bricks(0.95, 0.45, 0.62, 0.62, 1.45, 4.3)
    p.box((0.5, -0.37, 0.75), (0.62, 0.1, 0.5), (0.012, 0.011, 0.01), EARTH)
    for i in range(7):
        a = p.r.uniform(0, math.pi)
        x, y, L = p.r.uniform(-3, 2.6), p.r.uniform(-1.9, 1.9), p.r.uniform(0.9, 1.9)
        p.log((x - math.cos(a) * L, y - math.sin(a) * L, 0.12), (x + math.cos(a) * L, y + math.sin(a) * L, p.r.uniform(0.2, 0.9)), 0.085, CHAR, seg=7)
    p.log((-3.6, 1.2, 1.1), (0.0, 0.6, 1.5), 0.09, CHAR, seg=7)
    return p


# ------------------------------------------------------------------ what the war leaves of people

def stretcher():
    """Two poles, canvas gone brown in the middle, set down in the dirt."""
    p = Prop(211)
    for y in (-0.27, 0.27):
        p.rod((-1.12, y, 0.13), (1.12, y, 0.13), 0.022, PINE, WOOD, seg=8)
        for x in (-0.72, 0.72):
            p.box((x, y, 0.055), (0.05, 0.03, 0.11), IRON, RUST)
    for x in (-0.72, 0.72):
        p.box((x, 0, 0.115), (0.03, 0.52, 0.012), IRON, RUST)
    n = 16
    for i in range(n):
        x = -0.92 + 1.84 * (i + 0.5) / n
        old = math.exp(-((x + 0.15) / 0.28) ** 2)
        for j in range(6):
            y = (j + 0.5) / 6 * 0.54 - 0.27
            sag = 0.022 * (1 - (y / 0.27) ** 2)
            k = max(0.0, old * (1 - abs(y) / 0.30) * 1.1 - 0.15)
            c = tuple(a * (1 - k) + b * k for a, b in zip((0.33, 0.30, 0.20), (0.055, 0.014, 0.010)))
            p.box((x, y, 0.125 - sag), (1.84 / n + 0.004, 0.095, 0.012), c, CLOTH, (-y * 0.37, 0, 0), 0, 0.05)
    return p


def mound(p, y=0.0):
    # Spadefuls, not one smooth loaf: a row of overlapping heaps, beaten flat on top.
    for t in (-0.5, 0.0, 0.5):
        p.lump((0, y + t, 0), (0.37, 0.5, 0.2), SOIL, EARTH, 3, 0.08, 0.03)
    for i in range(46):
        a, d, s = p.r.uniform(0, math.tau), math.sqrt(p.r.random()), p.r.uniform(0.05, 0.13)
        p.lump((math.cos(a) * d * 0.36, y + math.sin(a) * d * 0.95, 0.19 * (1 - d * d)), (s, s * p.r.uniform(0.7, 1.3), s * 0.55), SOIL, EARTH, 1, 0.22, 0.16)
    for i in range(34):
        a = p.r.uniform(0, math.tau)
        s = p.r.uniform(0.04, 0.1)
        p.lump((math.cos(a) * p.r.uniform(0.38, 0.56), y + math.sin(a) * p.r.uniform(0.9, 1.15), 0), (s, s, s * 0.7), SOIL, EARTH, 1, 0.2)


def grave_de():
    """A birch cross tied in a minute, with a name scratched on a board nobody can read from here."""
    p = Prop(213)
    mound(p)
    birch = (0.42, 0.40, 0.36)
    p.log((0.0, 1.08, -0.1), (0.03, 1.10, 1.02), 0.038, birch, seg=9)
    p.log((-0.31, 1.04, 0.74), (0.33, 1.05, 0.78), 0.032, birch, seg=9)
    p.box((0.02, 1.005, 0.76), (0.24, 0.016, 0.11), PINE, WOOD, (0, -0.05, 0))
    for r in (-0.5, 0.5):
        p.box((0.015, 1.06, 0.76), (0.14, 0.09, 0.018), (0.2, 0.16, 0.09), CLOTH, (0, r, 0))
    return p


def grave_su():
    """A small pyramid of boards with a star cut from tin."""
    p = Prop(214)
    mound(p)
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        p.beam((sx * 0.17, 1.15 + sy * 0.17, -0.05), (sx * 0.05, 1.15 + sy * 0.05, 0.86), 0.05, 0.03, OLD)
    for z, w in ((0.14, 0.32), (0.32, 0.27), (0.5, 0.21), (0.68, 0.15)):
        for a in range(4):
            q = Matrix.Rotation(a * math.pi / 2, 4, "Z")
            c = q @ Vector((0, -w / 2 - 0.02, z))
            p.box((c.x, 1.15 + c.y, c.z), (w + 0.05, 0.018, 0.15), OLD, WOOD, (0, 0, a * math.pi / 2))
    bm = bmesh.new()
    vs = []
    for i in range(10):
        r = 0.11 if i % 2 == 0 else 0.045
        a = math.pi / 2 + i * math.tau / 10
        vs.append((math.cos(a) * r, math.sin(a) * r))
    f = [bm.verts.new((x, -0.006, y)) for x, y in vs]
    b = [bm.verts.new((x, 0.006, y)) for x, y in vs]
    cf, cb = bm.verts.new((0, -0.018, 0)), bm.verts.new((0, 0.018, 0))
    for i in range(10):
        n = (i + 1) % 10
        bm.faces.new((cf, f[i], f[n]))
        bm.faces.new((cb, b[n], b[i]))
        bm.faces.new((f[i], b[i], b[n], f[n]))
    p._add(bm, Matrix.Translation((0, 1.15, 0.98)), (0.19, 0.03, 0.022), PAINT, 0.05, False)
    return p


def bundle(p, c, s, col, tie=True):
    """Bedding or clothes tied up in a sheet."""
    c = Vector(c)
    p.lump(c, s, col, CLOTH, 3, 0.07, 0.12)
    if tie:
        p.lump(c + Vector((0, 0, s[2] * 0.92)), (0.07, 0.07, 0.09), col, CLOTH, 1, 0.25)
        for a in (0.5, 2.4, 4.1):
            d = Vector((math.cos(a), math.sin(a), 0.4))
            p.beam(c + Vector((0, 0, s[2])), c + Vector((0, 0, s[2])) + d * 0.16, 0.06, 0.02, col, CLOTH)


def suitcase(p, c, yaw, col, lying=False, s=(0.62, 0.2, 0.4)):
    m = Matrix.Translation(c) @ Matrix.Rotation(yaw, 4, "Z") @ (Matrix.Rotation(math.pi / 2, 4, "X") if lying else Matrix())
    e = m.to_euler()
    p.box(m @ Vector((0, 0, 0)), s, col, CLOTH, tuple(e), 0.02, 0.06)
    for x in (-0.2, 0.2):
        p.box(m @ Vector((x, 0, 0)), (0.035, s[1] + 0.012, s[2] + 0.012), DARK, CLOTH, tuple(e), 0.004)
    p.box(m @ Vector((0, 0, s[2] / 2 + 0.03)), (0.16, 0.03, 0.02), DARK, CLOTH, tuple(e), 0.004)


SHEET, BLANKET, SHAWL = (0.40, 0.36, 0.29), (0.13, 0.10, 0.085), (0.17, 0.075, 0.06)


def cart_wheel(p, c, r=0.42):
    c = Vector(c)
    m = Matrix.Translation(c) @ Matrix.Rotation(math.pi / 2, 4, "X")
    p.lathe([(r - 0.05, -0.03), (r, -0.03), (r, 0.03), (r - 0.05, 0.03), (r - 0.05, -0.03)], m, OLD, WOOD, 24)
    p.lathe([(r, -0.032), (r + 0.012, -0.032), (r + 0.012, 0.032), (r, 0.032)], m, IRON, RUST, 24)
    p.lathe([(0, -0.1), (0.07, -0.1), (0.085, 0), (0.07, 0.1), (0, 0.1)], m, OLD, WOOD, 12)
    for i in range(10):
        a = math.tau * i / 10 + 0.1
        d = Vector((math.cos(a), 0, math.sin(a)))
        p.rod(c + d * 0.06, c + d * (r - 0.04), 0.018, OLD, WOOD, seg=6)


def refugee_cart():
    """A family's farm cart left where the horse was taken out of it, loaded with all they had."""
    p = Prop(221)
    for x in (-0.85, 0.85):
        for y in (-0.62, 0.62):
            cart_wheel(p, (x, y, 0.43))
        p.rod((x, -0.66, 0.43), (x, 0.66, 0.43), 0.04, OLD, WOOD)
    for i in range(6):
        p.box((0, -0.4 + i * 0.16, 0.62), (2.5, 0.15, 0.03), OLD)
    for s in (-1, 1):  # sloping ladder sides
        for z, y in ((0.7, 0.48), (1.08, 0.66)):
            p.rod((-1.3, s * y, z), (1.3, s * y, z), 0.03, OLD, WOOD)
        for i in range(9):
            x = -1.2 + i * 0.3
            p.rod((x, s * 0.48, 0.7), (x, s * 0.66, 1.08), 0.017, OLD, WOOD, seg=6)
    for y in (-0.36, 0.36):  # shafts down on the road
        p.rod((1.2, y, 0.5), (2.9, y * 0.85, 0.08), 0.035, OLD, WOOD)
    for i, c in enumerate((SHEET, BLANKET, SHEET)):  # mattresses
        p.box((-0.35 + i * 0.03, 0.02 * i, 0.72 + i * 0.12), (1.5, 0.86, 0.11), c, CLOTH, (0, 0.02 * i, 0.03 * i), 0.04, 0.05, 0.012)
    bundle(p, (0.75, -0.18, 0.64), (0.34, 0.3, 0.36), SHAWL)
    bundle(p, (0.72, 0.3, 0.64), (0.3, 0.25, 0.28), SHEET)
    bundle(p, (-0.75, 0.12, 1.02), (0.36, 0.33, 0.27), BLANKET)
    suitcase(p, (-0.1, -0.24, 1.17), 0.2, (0.14, 0.075, 0.04), True)
    # A chair upside down on top
    for x in (0.0, 0.36):
        for y in (0.05, 0.4):
            p.rod((x, y, 1.1), (x, y, 1.52), 0.018, OLD, WOOD, seg=6)
    p.box((0.18, 0.22, 1.12), (0.42, 0.42, 0.03), OLD)
    m = Matrix.Translation((-1.12, -0.18, 0.64))  # zinc tub
    p.lathe([(0, 0.02), (0.2, 0.0), (0.27, 0.3), (0.25, 0.3), (0.19, 0.03)], m, (0.16, 0.165, 0.17), RUST, 18)
    p.lathe([(0, 0), (0.11, 0), (0.13, 0.12), (0.08, 0.2), (0, 0.22)], Matrix.Translation((1.15, 0.05, 0.64)), (0.07, 0.065, 0.06), RUST, 14)
    return p


def refugee_goods():
    """Dropped at the roadside when it was too much to carry."""
    p = Prop(223)
    bundle(p, (0.0, 0.0, 0.0), (0.33, 0.3, 0.3), SHEET)
    bundle(p, (0.62, 0.25, 0.0), (0.27, 0.24, 0.22), SHAWL)
    suitcase(p, (-0.55, 0.2, 0.2), 0.5, (0.14, 0.075, 0.04))
    suitcase(p, (-0.5, -0.45, 0.1), -0.35, (0.075, 0.07, 0.06), True)
    # One burst open: clothes in the mud
    p.box((0.3, -0.62, 0.05), (0.6, 0.4, 0.1), (0.1, 0.06, 0.04), CLOTH, (0, 0, 0.3))
    p.box((0.42, -0.2, 0.2), (0.6, 0.02, 0.4), (0.1, 0.06, 0.04), CLOTH, (-0.3, 0, 0.3))
    for i in range(8):
        a = p.r.uniform(0, math.tau)
        c = [SHEET, BLANKET, SHAWL, (0.1, 0.12, 0.15)][i % 4]
        p.lump((0.35 + math.cos(a) * p.r.uniform(0.1, 0.6), -0.8 + math.sin(a) * 0.35, 0.0 if i > 2 else 0.09), (p.r.uniform(0.1, 0.24), p.r.uniform(0.08, 0.16), 0.04), c, CLOTH, 2, 0.3)
    p.lathe([(0, 0), (0.1, 0), (0.12, 0.13), (0.11, 0.13), (0.09, 0.02)], Matrix.Translation((0.95, -0.35, 0.1)) @ Matrix.Rotation(1.5, 4, "Y"), (0.13, 0.135, 0.13), RUST, 14)
    return p


def torn_trunk():
    """A tree taken off by a shell: a stump of long pale splinters and the crown beside it."""
    p = Prop(227)
    p.lathe([(0.34, -0.1), (0.24, 0.15), (0.2, 0.6), (0.19, 1.15)], Matrix(), (0.085, 0.07, 0.055), WOOD, 14, 0.12)
    raw = (0.38, 0.27, 0.15)
    for i in range(26):
        a = math.tau * i / 26 + p.r.uniform(-0.1, 0.1)
        r = 0.17 * math.sqrt(p.r.uniform(0.2, 1))
        h = p.r.uniform(0.12, 0.42) + (0.5 if math.cos(a - 0.8) > 0.55 else 0)
        b = Vector((math.cos(a) * r, math.sin(a) * r, 1.0))
        p.rod(b, b + Vector((math.cos(a) * 0.05, math.sin(a) * 0.05, 0.13 + h)), 0.035, raw if i % 4 else CHAR, WOOD, 0.004, 5)
    p.log((0.55, 0.3, 0.2), (3.6, 1.0, 0.22), 0.17, (0.085, 0.07, 0.055), raw, 12)
    for i in range(14):
        x = p.r.uniform(1.4, 3.6)
        a, s = p.r.uniform(0.3, 1.2), 1 if i % 2 else -1
        o = Vector((x, 0.3 + (x - 0.55) * 0.23, 0.25))
        e = o + Vector((0.55, s * 0.9 * math.cos(a), 0.9 * math.sin(a))) * p.r.uniform(0.6, 1.2)
        p.rod(o, e, 0.045, (0.075, 0.06, 0.048), WOOD, 0.012, 6)
        for k in range(3):
            q = o.lerp(e, p.r.uniform(0.4, 0.9))
            p.rod(q, q + Vector((p.r.uniform(0, 0.4), p.r.uniform(-0.3, 0.3), p.r.uniform(0.0, 0.35))), 0.016, (0.07, 0.056, 0.045), WOOD, 0.004, 4)
    return p


ALL = [log_izba_a, log_izba_b, log_izba_c, kolkhoz_barn, barrel_one, shed, shed_wattle, fence_picket, gate, dung, yard_well, chopping_block, grindstone, notice_board, harrow, burnt_house, fence_plank_a, fence_plank_b, fence_wattle, fence_pole, stone_wall, wire, wreck_t26, wreck_bt7, wreck_pz38t, ammo_crates_su, ammo_crates_de, ammo_open, crate_single, crate_stack, drums, jerrycans, hedgehog, revetment,
       duckboard, trench_ladder, firewood, yard_barrels, trough, bench, beehives, outhouse, cellar, crosses,
       telegraph_pole, telegraph_broken, brick_rubble, burnt_beams, fallen_log, tent, truck_wreck,
       stretcher, grave_de, grave_su, refugee_cart, refugee_goods, torn_trunk]


def finish(p, name, out, mud_on=True):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces)
    p.bm.to_mesh(me)
    p.bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    base = [tuple(c.color) for c in me.color_attributes["Col"].data]
    # Shade baked into the vertices: what is tucked away or near the ground is darker.
    me.color_attributes.new("AO", "FLOAT_COLOR", "CORNER")
    me.color_attributes.active_color = me.color_attributes["AO"]
    me.uv_layers.active = me.uv_layers["UVMap"]
    pl = bpy.data.meshes.new("ground")
    s = 8.0
    pl.from_pydata([(-s, -s, -0.01), (s, -s, -0.01), (s, s, -0.01), (-s, s, -0.01)], [], [(0, 1, 2, 3)])
    g = bpy.data.objects.new("ground", pl)
    bpy.context.scene.collection.objects.link(g)
    mat = bpy.data.materials.new("Prop")
    mat.use_nodes = True
    me.materials.append(mat)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    ao = [c.color[0] for c in me.color_attributes["AO"].data]
    att = me.color_attributes["Col"].data
    vs = me.vertices
    rnd = random.Random(5)
    wear = {}
    for i, lp in enumerate(me.loops):
        v = vs[lp.vertex_index].co
        k = 0.28 + 0.72 * min(1.0, ao[i] * 1.15)
        key = lp.vertex_index
        if key not in wear:
            wear[key] = rnd.uniform(0.9, 1.1)
        k *= wear[key]
        mud = max(0.0, 1.0 - max(v.z, 0) / 0.22) * 0.45 if mud_on else 0.0
        c = base[i]
        att[i].color = tuple(c[j] * k * (1 - mud) + SOIL[j] * k * mud for j in range(3)) + (c[3],)
    me.color_attributes.remove(me.color_attributes["AO"])
    me.color_attributes.active_color = me.color_attributes["Col"]
    me.color_attributes.render_color_index = 0
    bpy.data.objects.remove(g)
    # Drive the material from the attribute so the exporter keeps it.
    nt = mat.node_tree
    n = nt.nodes.new("ShaderNodeVertexColor")
    n.layer_name = "Col"
    nt.links.new(n.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    me.calc_loop_triangles()
    most = 7500 if name.startswith("shed") else 11000 if name.startswith("log_") else 18000 if name.startswith("khata") else 22000 if name == "kolkhoz_barn" else 15000  # there is one of the first two in every farmyard
    if len(me.loop_triangles) > most:
        md = ob.modifiers.new("d", "DECIMATE")
        md.ratio = most / len(me.loop_triangles)
        md.delimit = {"UV"}
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_texcoords=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    d = ob.dimensions
    print("PROP %s %d tris  %.2f x %.2f x %.2f" % (name, len(me.loop_triangles), d.x, d.y, d.z))


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    os.makedirs(a[0], exist_ok=True)
    for fn in ALL:
        if len(a) > 1 and fn.__name__ not in a[1:]:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        finish(fn(), fn.__name__, os.path.abspath(a[0]))
