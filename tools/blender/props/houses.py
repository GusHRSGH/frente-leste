"""Village houses of the Ukraine and the Bryansk country, summer 1941, all from this script:
limewashed clay huts under thatch. Openings are where scripts/world/structures/house_room.gd
(PLAN) expects them. One mesh, one surface each, drawn by assets/shaders/house.gdshader.

blender -b --factory-startup -P tools/blender/props/houses.py -- assets/models/houses [name ...]
Then: godot --headless --path . --import
Units are metres at full size. Z up, front = -Y.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ww2_props as w  # noqa: E402

WOOD, METAL, PAINT, GLASS, THATCH, LIME, BRICK = 1.0, 0.75, 0.5, 0.33, 0.17, 0.08, 0.0
WHITE = (0.86, 0.85, 0.82)
OLD = (0.62, 0.56, 0.50)       # tints of the wood texture
DARK = (0.36, 0.31, 0.26)
PANE = (0.022, 0.027, 0.032)
SILL, HEAD, DOOR = 0.95, 1.72, 1.86


def n3(p, k, seed=0.0):
    return noise.noise(Vector((p[0] * k + seed, p[1] * k - seed, p[2] * k + 3.1)))


class House(w.Prop):
    def put(self, bm, col, cls, uvs, smooth=True, vary=0.0):
        """Adds a mesh whose UVs are given per face corner."""
        vm = {v: self.bm.verts.new(v.co) for v in bm.verts}
        for f in bm.faces:
            try:
                nf = self.bm.faces.new([vm[v] for v in f.verts])
            except ValueError:
                continue
            nf.smooth = smooth
            k = 1.0 + self.r.uniform(-vary, vary)
            for lp, uv in zip(nf.loops, uvs(f)):
                lp[self.col] = (col[0] * k, col[1] * k, col[2] * k, cls)
                lp[self.uv].uv = uv
        bm.free()


def frange(a, b, step):
    n = max(1, int(math.ceil((b - a) / step - 1e-6)))
    return [a + (b - a) * i / n for i in range(n + 1)]


def place(side, X, Y):
    """Maps (along, height, outward) on a side to the house's own axes."""
    return {"f": lambda a, z, o=0.0: Vector((a, -Y - o, z)), "b": lambda a, z, o=0.0: Vector((a, Y + o, z)),
            "r": lambda a, z, o=0.0: Vector((X + o, -a, z)), "l": lambda a, z, o=0.0: Vector((-X - o, -a, z))}[side]


def clay_walls(p, X, Y, H, ops, seed):
    """Four walls of clay on wattle: never quite straight, corners rounded by hand, deep reveals."""
    R = 0.13
    turn = {"f": 0.0, "r": 2 * X, "b": 2 * X + 2 * Y, "l": 4 * X + 2 * Y}
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("u")
    for side in "frbl":
        L = X if side in "fb" else Y
        q = place(side, X, Y)
        flip = side in "rb"

        def at(a, z, depth=0.0):
            t = max(0.0, abs(a) - (L - R)) / R * math.pi / 4
            al = math.copysign(L - R + R * math.sin(t), a) if abs(a) > L - R else a
            out = -R + R * math.cos(t)
            c = q(al, z, out)
            bulge = 0.030 * n3(c, 0.9, seed) + 0.012 * n3(c, 3.1, seed) - 0.022 * (z / H) ** 2
            d = (q(0, 0, 1) - q(0, 0, 0)).normalized()
            e = (q(1, 0) - q(0, 0)).normalized() * math.copysign(1.0, a)
            n = d * math.cos(t) + e * math.sin(t)
            return c + n * bulge - d * depth

        cuts = {-L, L, -L + R, L - R, -L + R * 0.5, L - R * 0.5}
        zs = {0.0, H, SILL, HEAD, DOOR}
        for a, wd, win in ops[side]:
            cuts |= {a - wd / 2, a + wd / 2}
        cuts = sorted(cuts)
        aa = []
        for i in range(len(cuts) - 1):
            aa += frange(cuts[i], cuts[i + 1], 0.24)[:-1]
        aa.append(cuts[-1])
        zz = []
        zs = sorted(zs)
        for i in range(len(zs) - 1):
            zz += frange(zs[i], zs[i + 1], 0.24)[:-1]
        zz.append(zs[-1])

        def opened(a, z):
            for m, wd, win in ops[side]:
                if abs(a - m) < wd / 2 and (SILL < z < HEAD if win else z < DOOR):
                    return True
            return False

        def quad(pts, us):
            vs = [bm.verts.new(c) for c in pts]
            if flip:
                vs.reverse()
                us = us[::-1]
            f = bm.faces.new(vs)
            for lp, u in zip(f.loops, us):
                lp[uv].uv = u
        s = turn[side] + L
        for i in range(len(aa) - 1):
            for j in range(len(zz) - 1):
                a0, a1, z0, z1 = aa[i], aa[i + 1], zz[j], zz[j + 1]
                if opened((a0 + a1) / 2, (z0 + z1) / 2):
                    continue
                quad([at(a0, z0), at(a1, z0), at(a1, z1), at(a0, z1)],
                     [(s + a0, z0), (s + a1, z0), (s + a1, z1), (s + a0, z1)])
        D = 0.17
        for m, wd, win in ops[side]:
            a0, a1 = m - wd / 2, m + wd / 2
            z0, z1 = (SILL, HEAD) if win else (0.0, DOOR)
            ring = [(a0, z) for z in zz if z0 <= z <= z1] + [(a, z1) for a in aa if a0 < a <= a1] \
                + [(a1, z) for z in reversed(zz) if z0 <= z < z1] + ([(a, z0) for a in reversed(aa) if a0 <= a < a1] if win else [])
            for (a, z), (b, y) in zip(ring, ring[1:]):
                quad([at(a, z), at(b, y), at(b, y, D), at(a, z, D)],
                     [(s + a, z), (s + b, y), (s + b + D, y + D), (s + a + D, z + D)])
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0015)
    keep = {f: [tuple(lp[uv].uv) for lp in f.loops] for f in bm.faces}
    p.put(bm, WHITE, LIME, lambda f: keep[f])


def earth_bench(p, X, Y, ops, col, seed, wide=0.30, high=0.34):
    """The clay bank round the foot of the walls, smeared smooth and painted, not across a door."""
    for side in "frbl":
        L = X if side in "fb" else Y
        q = place(side, X, Y)
        ends = [-L - wide * 0.8]
        for a, wd, win in sorted(ops[side]):
            if not win:
                ends += [a - wd / 2 - 0.08, a + wd / 2 + 0.08]
        ends.append(L + wide * 0.8)
        prof = [(1.12, 0.0), (1.02, 0.35), (0.96, 0.80), (0.84, 0.96), (0.45, 1.02), (-0.1, 1.08)]
        for lo, hi in zip(ends[::2], ends[1::2]):
            aa = frange(lo, hi, 0.28)
            bm = bmesh.new()
            rows = []
            for i, a in enumerate(aa):
                shut = 0.35 if i in (0, len(aa) - 1) else 1.0
                row = []
                for o, z in prof:
                    c = q(a, 0)
                    k = 1 + 0.16 * n3(c, 1.3, seed + 5)
                    row.append(bm.verts.new(q(a, z * high * k * (0.8 + 0.2 * shut), o * wide * k * shut)))
                rows.append(row)
            info = {}
            for i in range(len(aa) - 1):
                for j in range(len(prof) - 1):
                    vs = [rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1]]
                    if side in "rb":
                        vs.reverse()
                    info[bm.faces.new(vs)] = None
            for e in (0, -1):
                bm.faces.new(rows[e])
            pos = {v: (aa[i], j * 0.13 + 1.6) for i, row in enumerate(rows) for j, v in enumerate(row)}
            p.put(bm, col, LIME, lambda f: [pos[v] for v in f.verts])


def thatched_roof(p, X, Y, H, ridge, over=0.52, thick=0.27, seed=1.0, tone=(0.92, 0.88, 0.80), hip=1.3):
    """Rye straw laid in courses from the eaves up, thick and combed, soft at the hips, sagging a little."""
    hx, hy = X + over, Y + over
    eave = H - 0.20 + thick * 0.6
    s = (ridge - eave) / hy
    COURSES = 6
    run = hy / COURSES

    def shape(x, y, lift=True):
        dy = hy - math.sqrt(y * y + 0.02)
        dx = (hx - abs(x))
        a, b = s * dy, s * hip * dx
        k = 0.22
        h = max(k - abs(a - b), 0.0) / k
        z = min(a, b) - h * h * k * 0.25
        side = a < b
        d = dy if side else dx * hip
        c = Vector((x, y, 0))
        z += 0.035 * n3(c, 0.7, seed) + 0.015 * n3(c, 2.3, seed) - 0.09 * max(0.0, 1 - (x / X) ** 2) * (z / (ridge - eave))
        if lift:  # every course lies on the one below
            f = (max(d, 0.0) / run + 0.10 * n3(c, 1.1, seed + 9)) % 1.0
            z += 0.085 * (1.0 - f) if d < hy - 0.15 else 0.03
        # The edge droops.
        z -= 0.10 * max(0.0, 1 - min(dy, dx) / 0.22) ** 2
        return eave + z, side, d

    ys = sorted({round(v, 4) for k in range(COURSES) for v in (hy - k * run, hy - k * run - 0.05, hy - (k + 0.55) * run)} | {0.0, 0.16})
    ys = sorted({-v for v in ys} | set(ys))
    xs = {0.0}
    for k in range(int(hx * hip / run) + 1):
        for f in (0.0, 0.05 / hip, 0.55 * run / hip):
            v = hx - k * run / hip - f
            if v > X - hy / hip - 0.4:
                xs.add(round(v, 4))
    inner = min(xs - {0.0}) if len(xs) > 1 else hx
    xs |= set(frange(0, inner, 0.27))
    xs = sorted({-v for v in xs} | xs)
    bm = bmesh.new()
    grid = [[bm.verts.new((x, y, shape(x, y)[0])) for y in ys] for x in xs]
    for i in range(len(xs) - 1):
        for j in range(len(ys) - 1):
            bm.faces.new([grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]])
    slope = math.sqrt(1 + s * s)

    def uvs(f):
        m = sum((v.co for v in f.verts), Vector()) / len(f.verts)
        side = shape(m.x, m.y)[1]
        if side:
            return [((hy - abs(v.co.y)) * slope, v.co.x + (20 if m.y > 0 else 0)) for v in f.verts]
        return [((hx - abs(v.co.x)) * slope, v.co.y + (40 if m.x > 0 else 60)) for v in f.verts]
    p.put(bm, tone, THATCH, uvs, vary=0.05)

    # The cut edge and the underside.
    edge = [(x, -hy) for x in xs] + [(hx, y) for y in ys[1:]] + [(x, hy) for x in reversed(xs[:-1])] + [(-hx, y) for y in reversed(ys[1:-1])]
    bm = bmesh.new()
    rings = [[], [], [], []]
    run_u = 0.0
    us = []
    for i, (x, y) in enumerate(edge):
        z = shape(x, y)[0]
        o = Vector((x, y, 0)).normalized()
        o = Vector((math.copysign(1, x) if abs(x) > hx - 1e-3 else 0, math.copysign(1, y) if abs(y) > hy - 1e-3 else 0, 0))
        t = thick * (1 + 0.12 * n3((x, y, 0), 2.0, seed))
        top = Vector((x, y, z))
        for k, (dz, do) in enumerate(((0, 0), (0.45, 0.035), (1.0, -0.05))):
            rings[k].append(bm.verts.new(top + o * do + Vector((0, 0, -t * dz))))
        ins = Vector((max(-X - 0.0, min(X, x)), max(-Y, min(Y, y)), H + 0.02))
        rings[3].append(bm.verts.new(ins))
        us.append(run_u)
        nx = edge[(i + 1) % len(edge)]
        run_u += math.hypot(nx[0] - x, nx[1] - y)
    where = {}
    for i in range(len(edge)):
        n = (i + 1) % len(edge)
        for k in range(3):
            try:
                f = bm.faces.new([rings[k][i], rings[k + 1][i], rings[k + 1][n], rings[k][n]])
            except ValueError:
                continue
            u0, u1 = us[i], us[n] if n else run_u
            v0, v1 = k * 0.13, (k + 1) * 0.13 if k < 2 else 0.8
            where[f] = [(v0, u0), (v1, u0), (v1, u1), (v0, u1)]
    p.put(bm, tuple(v * 0.62 for v in tone), THATCH, lambda f: where[f], vary=0.08)

    # Loose ends of straw: at the eaves and along every course.
    bm = bmesh.new()
    where = {}

    def wisp(c, down, across, ln, wd):
        a = bm.verts.new(c - across * wd / 2)
        b = bm.verts.new(c + across * wd / 2)
        t = bm.verts.new(c + down * ln + across * p.r.uniform(-0.03, 0.03))
        f = bm.faces.new([a, b, t])
        u, v = p.r.uniform(0, 5), p.r.uniform(0, 5)
        where[f] = [(u, v), (u, v + wd), (u + ln, v + wd / 2)]
    for i in range(len(edge)):
        (x0, y0), (x1, y1) = edge[i], edge[(i + 1) % len(edge)]
        ln = math.hypot(x1 - x0, y1 - y0)
        if ln < 1e-4:
            continue
        al = Vector((x1 - x0, y1 - y0, 0)) / ln
        o = Vector((al.y, -al.x, 0))
        for k in range(max(1, int(ln / 0.045))):
            t = (k + p.r.random()) / max(1, int(ln / 0.045))
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            z = shape(x, y)[0]
            for lay in range(2):
                dz = p.r.uniform(0.0, thick * 0.5) if lay == 0 else p.r.uniform(0.5, 0.95) * thick
                d = (o * p.r.uniform(0.1, 0.5) + Vector((0, 0, -1))).normalized()
                wisp(Vector((x, y, z - dz)) + o * 0.03, d, al, p.r.uniform(0.05, 0.14), p.r.uniform(0.018, 0.045))
    for c in range(1, COURSES):
        for sy in (-1, 1):
            half = hx - c * run / hip
            for k in range(int(2 * half / 0.10)):
                x = -half + 2 * half * (k + p.r.random()) / int(2 * half / 0.10)
                y = sy * (hy - c * run + p.r.uniform(-0.03, 0.05))
                z, side, d = shape(x, y)
                if side:
                    dn = Vector((0, sy, -s)).normalized()
                    wisp(Vector((x, y - sy * 0.05, z + 0.045)), dn, Vector((1, 0, 0)), p.r.uniform(0.12, 0.26), p.r.uniform(0.04, 0.09))
        for sx in (-1, 1):
            half = hy - c * run
            for k in range(int(2 * half / 0.10)):
                y = -half + 2 * half * (k + p.r.random()) / int(2 * half / 0.10)
                x = sx * (hx - c * run / hip)
                z, side, d = shape(x, y)
                if not side:
                    dn = Vector((sx, 0, -s * hip)).normalized()
                    wisp(Vector((x - sx * 0.04, y, z + 0.045)), dn, Vector((0, 1, 0)), p.r.uniform(0.12, 0.26), p.r.uniform(0.04, 0.09))
    p.put(bm, tone, THATCH, lambda f: where[f], smooth=False, vary=0.22)

    # The ridge: a thick roll of straw held down by crossed poles.
    rx = hx - hy / hip + 0.12
    N, M = 22, 9
    bm = bmesh.new()
    rows = []
    for i in range(N + 1):
        x = -rx + 2 * rx * i / N
        end = min(1.0, (rx - abs(x)) / 0.22 + 0.25)
        z = shape(x, 0.0, False)[0] + 0.02
        row = []
        for j in range(M):
            a = math.pi * j / (M - 1)
            k = (1 + 0.10 * n3((x, a, 0), 4.0, seed)) * end
            row.append(bm.verts.new((x, -math.cos(a) * 0.40 * k, z - 0.26 + (math.sin(a) ** 0.8 * 0.40) * k)))
        rows.append(row)
    pos = {v: (j * 0.12, -rx + 2 * rx * i / N) for i, row in enumerate(rows) for j, v in enumerate(row)}
    for i in range(N):
        for j in range(M - 1):
            bm.faces.new([rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1]])
    p.put(bm, tuple(v * 0.9 for v in tone), THATCH, lambda f: [pos[v] for v in f.verts], vary=0.06)
    k = max(2, int(2 * rx / 0.62))
    for i in range(k + 1):
        x = -rx + 0.12 + (2 * rx - 0.24) * i / k + p.r.uniform(-0.06, 0.06)
        z = shape(x, 0.0, False)[0] + 0.20
        for sy in (-1, 1):
            d = p.r.uniform(-0.04, 0.04)
            a = Vector((x + sy * 0.045 + d, sy * 0.66, z - 0.62 * s * 1.02))
            b = Vector((x + sy * 0.045 - d, -sy * p.r.uniform(0.16, 0.26), z + 0.17))
            p.rod(a, b, 0.030, DARK, WOOD, r1=0.022, seg=6, vary=0.2)
    return shape


def window(p, side, X, Y, a, wd, trim, seed):
    q = place(side, X, Y)
    flat = side in "fb"
    m, h = (SILL + HEAD) / 2, HEAD - SILL

    def part(da, z, wa, hz, o, col, cls=PAINT, th=0.045, vary=0.08, rot=0.0):
        p.box(q(a + da, z, o), (wa, th, hz) if flat else (th, wa, hz), col, cls, vary=vary,
              rot=(0, rot, 0) if flat else (rot, 0, 0))
    part(0, m, wd, h, -0.15, PANE, GLASS, th=0.02)
    for s in (-1, 1):
        part(s * (wd / 2 - 0.03), m, 0.06, h, -0.12, WHITE, vary=0.04)
    part(0, SILL + 0.03, wd, 0.06, -0.12, WHITE, vary=0.04)
    part(0, HEAD - 0.03, wd, 0.06, -0.12, WHITE, vary=0.04)
    part(0, m, 0.035, h, -0.115, WHITE, vary=0.04)
    part(0, HEAD - h * 0.36, wd, 0.035, -0.115, WHITE, vary=0.04)
    # Casing of flat boards, a sill board, a shallow head.
    for s in (-1, 1):
        part(s * (wd / 2 + 0.045), m, 0.10, h + 0.06, 0.03, trim)
    part(0, HEAD + 0.06, wd + 0.26, 0.11, 0.035, trim)
    part(0, HEAD + 0.125, wd + 0.32, 0.03, 0.06, trim, th=0.09)
    part(0, SILL - 0.045, wd + 0.28, 0.05, 0.07, trim, th=0.15)
    # Shutters folded back against the wall; now and then one hangs by a hinge.
    for s in (-1, 1):
        tilt = p.r.choice([0.0, 0.0, 0.0, 0.05, -0.04]) + p.r.uniform(-0.008, 0.008)
        c = s * (wd / 2 + 0.105 + wd * 0.25)
        for i in range(3):
            part(c + (i - 1) * wd * 0.165, m, wd * 0.165 - 0.006, h + 0.02, 0.055, trim, th=0.028, vary=0.16, rot=tilt)
        for z in (-0.27, 0.27):
            part(c, m + z * h / 0.77, wd * 0.47, 0.06, 0.08, tuple(v * 0.82 for v in trim), th=0.022, rot=tilt)


def plank_door(p, side, X, Y, a, wd, col):
    q = place(side, X, Y)
    flat = side in "fb"

    def part(da, z, wa, hz, o, c, cls=WOOD, th=0.05, vary=0.12):
        p.box(q(a + da, z, o), (wa, th, hz) if flat else (th, wa, hz), c, cls, vary=vary)
    part(0, DOOR / 2, wd, DOOR, -0.17, (0.02, 0.018, 0.016), BRICK, th=0.02)
    for i in range(5):
        part(-wd / 2 + (i + 0.5) * wd / 5, DOOR / 2 + 0.02, wd / 5 - 0.010, DOOR - 0.05, -0.12, col, th=0.035, vary=0.22)
    for z in (0.42, 1.42):
        part(0, z, wd * 0.94, 0.10, -0.09, tuple(v * 0.75 for v in col), th=0.03)
    for s in (-1, 1):
        part(s * (wd / 2 + 0.03), DOOR / 2, 0.12, DOOR + 0.04, 0.0, DARK, th=0.12)
    part(0, DOOR + 0.05, wd + 0.30, 0.13, 0.015, DARK, th=0.13)
    part(wd * 0.36, 0.98, 0.03, 0.16, -0.07, (0.06, 0.05, 0.045), METAL, th=0.03)
    part(0, 0.05, wd + 0.18, 0.10, 0.02, DARK, th=0.22)
    part(0, 0.03, wd + 0.40, 0.09, 0.36, OLD, th=0.42)


def chimney(p, x, y, base, top):
    for z0, z1, s0, s1 in ((base, top - 0.24, 0.62, 0.52), (top - 0.24, top - 0.12, 0.66, 0.70), (top - 0.12, top, 0.60, 0.54)):
        bm = bmesh.new()
        rows = []
        for z, s in ((z0, s0), ((z0 + z1) / 2, (s0 + s1) / 2), (z1, s1)):
            row = []
            for i in range(16):
                a = math.tau * i / 16
                r = s / 2 / max(abs(math.cos(a)), abs(math.sin(a))) ** 0.86
                c = Vector((x + math.cos(a) * r, y + math.sin(a) * r, z))
                row.append(bm.verts.new(c + Vector((n3(c, 4), n3(c, 4, 7), 0)) * 0.03))
            rows.append(row)
        pos = {v: (i * s0 * 0.25, 2.0 + v.co.z * 0.5) for row in rows for i, v in enumerate(row)}
        for r0, r1 in zip(rows, rows[1:]):
            for i in range(16):
                bm.faces.new([r0[i], r0[(i + 1) % 16], r1[(i + 1) % 16], r1[i]])
        bm.faces.new(rows[-1])
        dark = 1.0 if z0 == base else 0.72
        p.put(bm, tuple(v * dark for v in WHITE), LIME, lambda f: [pos[v] for v in f.verts])
    p.box((x, y, top + 0.004), (0.30, 0.30, 0.02), (0.02, 0.018, 0.016), BRICK)


def khata(seed, X, Y, doors, windows, trim, band, ridge, stack, tone):
    p = House(seed)
    H = 2.32
    ops = {s: [] for s in "frbl"}
    for s, a, wd in doors:
        ops[s].append((a, wd, False))
    for s, a in windows:
        ops[s].append((a, 0.62, True))
    clay_walls(p, X, Y, H, ops, seed * 0.37)
    earth_bench(p, X, Y, ops, band, seed)
    for s in ops:
        for a, wd, win in ops[s]:
            if win:
                window(p, s, X, Y, a, wd, trim, seed)
            else:
                plank_door(p, s, X, Y, a, wd, OLD)
    # Ends of the ceiling beams under the eaves.
    n = int(2 * X / 0.95)
    for i in range(n + 1):
        x = -X + 0.18 + (2 * X - 0.36) * i / n
        for sy in (-1, 1):
            p.beam((x, sy * (Y - 0.1), H - 0.10), (x, sy * (Y + 0.34), H - 0.14), 0.12, 0.12, DARK, vary=0.2)
    shape = thatched_roof(p, X, Y, H, ridge, seed=seed, tone=tone)
    chimney(p, stack[0], stack[1], shape(stack[0], stack[1], False)[0] - 0.7, ridge + 0.62)
    return p


def khata_01():
    return khata(11, 3.55, 2.1, [("f", -0.43, 0.85), ("r", 0.45, 0.85)],
                 [("f", -2.23), ("f", 2.3), ("r", -1.13), ("b", 2.2), ("l", -0.83), ("l", 0.9)],
                 (0.10, 0.20, 0.30), (0.30, 0.215, 0.145), 4.45, (1.0, 0.45), (0.95, 0.90, 0.80))


def khata_02():
    return khata(23, 3.15, 1.85, [("f", 0.48, 0.85)],
                 [("f", -2.17), ("f", -1.08), ("r", 0.86), ("r", -1.0), ("b", 2.0), ("b", -1.05), ("l", -1.02), ("l", 0.75)],
                 (0.13, 0.22, 0.14), (0.30, 0.25, 0.20), 4.2, (0.6, 0.4), (0.80, 0.74, 0.64))


ALL = [khata_01, khata_02]

if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    os.makedirs(a[0], exist_ok=True)
    for fn in ALL:
        if len(a) > 1 and fn.__name__ not in a[1:]:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        w.finish(fn(), fn.__name__, os.path.abspath(a[0]))
