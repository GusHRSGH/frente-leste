"""Village houses of the Ukraine and the Bryansk country, summer 1941, all from this script:
limewashed clay huts under thatch, log houses, the barn of the collective farm and the brick church. Openings are where scripts/world/structures/house_room.gd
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
SHINGLE, REDBRICK, LIMEBRICK = 0.87, 0.62, 0.25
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


def clay_walls(p, X, Y, H, ops, seed, SILL=SILL, HEAD=HEAD, DOOR=DOOR, R=0.13, rough=1.0, cls=LIME, D=0.17, step=0.24):
    """Four walls of clay on wattle: never quite straight, corners rounded by hand, deep reveals."""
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
            bulge = rough * (0.030 * n3(c, 0.9, seed) + 0.012 * n3(c, 3.1, seed) - 0.022 * (z / H) ** 2)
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
            aa += frange(cuts[i], cuts[i + 1], step)[:-1]
        aa.append(cuts[-1])
        zz = []
        zs = sorted(zs)
        for i in range(len(zs) - 1):
            zz += frange(zs[i], zs[i + 1], step)[:-1]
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
    p.put(bm, WHITE, cls, lambda f: keep[f])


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


def window(p, side, X, Y, a, wd, trim, seed, SILL=SILL, HEAD=HEAD, out=0.0):
    q0 = place(side, X, Y)
    q = lambda u, z, o=0.0: q0(u, z, o + out)  # noqa: E731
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


def plank_door(p, side, X, Y, a, wd, col, DOOR=DOOR, out=0.0):
    q0 = place(side, X, Y)
    q = lambda u, z, o=0.0: q0(u, z, o + out)  # noqa: E731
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


# ------------------------------------------------------------------ log houses

GREY = (0.58, 0.545, 0.505)
BOARD = (0.70, 0.67, 0.63)
MOSS = (0.17, 0.16, 0.085)
# Boards of the photograph shingle_col: rows of (top, bottom, edges between the boards), in its pixels.
SHINGLES = ((104, 290, (39, 143, 149, 256, 262, 389, 396, 491, 498, 609, 618, 740, 749, 915, 921, 1034, 1043, 1156, 1163, 1287)),
            (326, 484, (100, 222, 229, 423, 430, 551, 558, 669, 677, 880, 887, 1070, 1079, 1294)),
            (498, 686, (51, 152, 161, 289, 296, 482, 490, 606, 614, 816, 823, 1014, 1023, 1230)))


def turn_new(p, k, deg):
    """Turns everything added since vertex k about the upright axis."""
    p.bm.verts.ensure_lookup_table()
    bmesh.ops.rotate(p.bm, verts=p.bm.verts[k:], cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(deg), 3, "Z"))


def trunk(p, a, b, r, col, seg=8, vary=0.16):
    """A hewn log: hardly straight, thicker at one end, checked and grey at the cuts."""
    a, b = Vector(a), Vector(b)
    d = b - a
    L = d.length
    if L < 0.06:
        return
    n = max(1, int(round(L / 1.5)))
    u = d.normalized()
    s = u.cross(Vector((0, 0, 1)) if abs(u.z) < 0.9 else Vector((0, 1, 0))).normalized()
    t = s.cross(u)
    taper = p.r.uniform(-0.05, 0.05)
    bm = bmesh.new()
    rows = []
    for i in range(n + 1):
        c = a + d * i / n + (s * p.r.uniform(-0.012, 0.012) + t * p.r.uniform(-0.006, 0.006)) * (1 if 0 < i < n else 0)
        k = r * (1 + taper * (2 * i / n - 1) + p.r.uniform(-0.02, 0.02))
        rows.append([bm.verts.new(c + (s * math.cos(math.tau * j / seg) + t * math.sin(math.tau * j / seg)) * k) for j in range(seg)])
    ends = [[v.co.copy() for v in rows[0]], [v.co.copy() for v in rows[-1]]]
    info = {}
    u0, v0 = p.r.uniform(0, 9), p.r.uniform(0, 9)
    for i in range(n):
        for j in range(seg):
            m = (j + 1) % seg
            f = bm.faces.new([rows[i][j], rows[i][m], rows[i + 1][m], rows[i + 1][j]])
            x0, x1, y0, y1 = u0 + L * i / n, u0 + L * (i + 1) / n, v0 + r * math.tau * j / seg, v0 + r * math.tau * (j + 1) / seg
            info[f] = [(x0, y0), (x0, y1), (x1, y1), (x1, y0)]
    g = p.r.uniform(1 - vary, 1 + vary)
    p.put(bm, tuple(v * g for v in col), WOOD, lambda f: info[f])
    for row in (rows[0], rows[-1]):
        g = p.r.uniform(0.60, 0.95)
        cut = bmesh.new()
        cut.faces.new([cut.verts.new(c) for c in ends[0 if row is rows[0] else 1]])
        x0, y0 = p.r.uniform(0, 9), p.r.uniform(0, 9)
        p.put(cut, (0.86 * g, 0.76 * g, 0.62 * g), WOOD, lambda f: [(x0 + r * 0.6 * math.cos(math.tau * j / seg), y0 + r * math.sin(math.tau * j / seg)) for j in range(seg)], smooth=False)


def log_walls(p, X, Y, H, ops, r, pitch, sill, head, door, col, tail=0.24, z0=0.24, corner=True):
    """Round logs notched into one another at the corners, moss in the joints."""
    n = int((H - z0) / pitch) + 1
    for side in "frbl":
        L = X if side in "fb" else Y
        q = place(side, X, Y)
        for j in range(n):
            z = z0 + j * pitch + (pitch * 0.5 if side in "rl" and corner else 0.0)
            if z + r * 0.8 > H:
                break
            e0, e1 = [L + (tail + p.r.uniform(-0.05, 0.05) if corner else -0.2) for _ in range(2)]
            if z > H - 0.35 and side in "fb" and corner:  # the roof comes down here
                e0 = e1 = L + 0.02
            at = -e0
            cuts = []
            for a, wd, win in sorted(ops[side]):
                lo, hi = (sill, head) if win else (0.0, door)
                if lo < z < hi:
                    cuts.append((a - wd / 2, a + wd / 2))
            for lo, hi in cuts + [(e1, None)]:
                trunk(p, q(at, z), q(lo, z), r, col)
                if j and lo - at > 0.5:
                    g = p.r.uniform(0.7, 1.2)
                    c = q((max(at, -L) + min(lo, L)) / 2, z - pitch / 2, r * 0.60)
                    w_ = min(lo, L) - max(at, -L)
                    p.box(c, (w_, 0.04, 0.045) if side in "fb" else (0.04, w_, 0.045), tuple(v * g for v in MOSS), BRICK, bev=0, vary=0.2)
                at = hi
        for a, wd, win in ops[side]:  # the frame the cut logs are pinned to
            lo, hi = (sill, head) if win else (0.05, door)
            flat = side in "fb"
            for s in (-1, 1):
                c = q(a + s * (wd / 2 + 0.0), (lo + hi) / 2)
                p.box(c, (0.07, 2 * r + 0.04, hi - lo + 0.1) if flat else (2 * r + 0.04, 0.07, hi - lo + 0.1), GREY)
            for z in (lo - 0.02, hi + 0.02) if win else (hi + 0.02,):
                p.box(q(a, z), (wd + 0.1, 2 * r + 0.05, 0.08) if flat else (2 * r + 0.05, wd + 0.1, 0.08), GREY)


def fret(p, q, flat, a0, a1, z, o, size, col, step=None):
    """A sawn edge: a row of little points under a board."""
    n = max(1, int((a1 - a0) / (step or size * 1.25)))
    for i in range(n):
        a = a0 + (a1 - a0) * (i + 0.5) / n
        rot = (0, math.pi / 4, 0) if flat else (math.pi / 4, 0, 0)
        s = (size * 0.8, 0.022, size * 0.8) if flat else (0.022, size * 0.8, size * 0.8)
        p.box(q(a, z, o), s, col, PAINT, rot, bev=0, vary=0.08)


def carved(p, side, X, Y, a, wd, trim, sill, head, out, kind):
    """What a village carpenter puts over and under a window."""
    q = place(side, X, Y)
    flat = side in "fb"

    def part(da, z, wa, hz, o, col, th=0.04, rot=0.0):
        p.box(q(a + da, z, out + o), (wa, th, hz) if flat else (th, wa, hz), col, PAINT, (0, rot, 0) if flat else (rot, 0, 0), vary=0.08)
    pale = tuple(min(0.9, v * 1.5 + 0.18) for v in trim)
    if kind == 0:     # a gable of two boards
        for s in (-1, 1):
            part(s * wd * 0.33, head + 0.27, wd * 0.78, 0.075, 0.07, trim, rot=(0.42 if flat and side == "f" or side == "l" else 0.42) * s)
        part(0, head + 0.22, wd * 0.8, 0.13, 0.03, pale)
        fret(p, q, flat, a - wd * 0.62, a + wd * 0.62, head + 0.115, out + 0.085, 0.065, pale)
    elif kind == 1:   # a high straight crown
        part(0, head + 0.26, wd + 0.2, 0.19, 0.035, trim)
        part(0, head + 0.37, wd + 0.42, 0.045, 0.08, pale, th=0.13)
        fret(p, q, flat, a - wd * 0.6, a + wd * 0.6, head + 0.26, out + 0.07, 0.11, pale, 0.15)
    else:
        part(0, head + 0.24, wd * 0.9, 0.12, 0.035, trim)
        part(0, head + 0.33, wd * 0.5, 0.09, 0.035, trim)
        part(0, head + 0.25, wd * 0.24, 0.10, 0.06, pale, rot=math.pi / 4)
    part(0, sill - 0.13, wd + 0.08, 0.10, 0.035, trim)
    fret(p, q, flat, a - wd * 0.5, a + wd * 0.5, sill - 0.19, out + 0.035, 0.06, trim)


def shingled_roof(p, L, W, eave, ridge, course=0.26, wide=0.17, tone=(0.92, 0.88, 0.82), sag=0.05):
    """Split boards nailed up course by course, each cut from its own place in the photograph. Ridge along X."""
    S = math.hypot(W, ridge - eave)
    n = int(math.ceil(S / course))
    course = S / n
    scale = wide / 125.0

    def at(x, s, d, lift):
        t = d / S
        drop = sag * (1 - (x / L) ** 2) * (1 - 0.6 * t) + 0.02 * n3((x, d * s, 0), 0.8, L)
        nz, ny = W / S, (ridge - eave) / S
        return Vector((x, s * (W * t + ny * lift), ridge - (ridge - eave) * t - drop + nz * lift))
    bm = bmesh.new()
    info = {}
    for s in (-1, 1):
        for j in range(n + 1):
            d1 = min(S + 0.05, j * course + course * 0.98)
            d0 = max(0.0, d1 - course * 1.18)
            if d0 >= d1 - 0.03:
                continue
            x = -L - p.r.uniform(0, wide)
            row = p.r.randrange(3)
            y0, y1, ed = SHINGLES[row]
            i = p.r.randrange(len(ed) // 2)
            while x < L:
                e0, e1 = ed[2 * i], ed[2 * i + 1]
                i = (i + 1) % (len(ed) // 2)
                wd = (e1 - e0) * scale
                a, b = max(x + 0.004, -L - 0.03), min(x + wd - 0.004, L + 0.03)
                x += wd
                if b - a < 0.03 or p.r.random() < 0.006:
                    continue
                lift = 0.034 + p.r.uniform(-0.004, 0.012)
                slip = p.r.uniform(-0.02, 0.02) + (0.07 if p.r.random() < 0.02 else 0.0)
                tw = p.r.uniform(-0.008, 0.008)
                v = [at(a, s, d0, 0.006), at(b, s, d0, 0.006), at(b, s, d1 + slip, lift + tw), at(a, s, d1 + slip, lift - tw)]
                lip = [at(b, s, d1 + slip, lift + tw - 0.03), at(a, s, d1 + slip, lift - tw - 0.03)]
                vs = [bm.verts.new(c) for c in v + lip]
                f = bm.faces.new(vs[:4] if s < 0 else vs[3::-1])
                U = [(e0 / 1376, 1 - y0 / 768), (e1 / 1376, 1 - y0 / 768), (e1 / 1376, 1 - y1 / 768), (e0 / 1376, 1 - y1 / 768)]
                info[f] = U if s < 0 else U[::-1]
                g = bm.faces.new([vs[3], vs[2], vs[4], vs[5]])
                info[g] = [(e0 / 1376, 1 - (y1 - 12) / 768), (e1 / 1376, 1 - (y1 - 12) / 768), (e1 / 1376, 1 - y1 / 768), (e0 / 1376, 1 - y1 / 768)]
    p.put(bm, tone, SHINGLE, lambda f: info[f], smooth=False, vary=0.16)
    for s in (-1, 1):  # the laths under it, seen from below as one dark skin
        for i in range(8):
            x0, x1 = -L + 2 * L * i / 8, -L + 2 * L * (i + 1) / 8
            bm = bmesh.new()
            bm.faces.new([bm.verts.new(at(x, s, d, -0.012)) for x, d in ((x0, 0), (x1, 0), (x1, S), (x0, S))])
            p.put(bm, DARK, WOOD, lambda f: [(v.co.x, v.co.y) for v in f.verts])
    m = 6
    for i in range(m):  # the ridge: two boards on edge, following the sag
        x0, x1 = -L - 0.05 + (2 * L + 0.1) * i / m, -L - 0.05 + (2 * L + 0.1) * (i + 1) / m + 0.03
        for s in (-1, 1):
            a, b = at(max(-L, x0), s, 0.08, 0.05), at(min(L, x1), s, 0.08, 0.05)
            a.x, b.x = x0, x1
            p.beam(a, b, 0.20, 0.028, GREY, WOOD, roll=-s * math.atan2(ridge - eave, W), vary=0.2)
    return at


def board_roof(p, L, W, eave, ridge, tone, sag=0.05):
    """Two layers of long boards from the ridge to the eave, joints broken. Ridge along X."""
    n = int(2 * L / 0.215)
    for s in (-1, 1):
        for lay in range(2):
            for i in range(n + lay):
                x = -L + (i + 0.5 - lay * 0.5) * 2 * L / n
                drop = sag * (1 - (x / L) ** 2)
                e = p.r.uniform(-0.05, 0.06)
                dz = 0.030 * lay + p.r.uniform(0, 0.014) - drop
                p.beam((x, 0, ridge + dz), (x + p.r.uniform(-0.02, 0.02), s * (W + e), eave + dz - e), 0.205, 0.026, tone, WOOD, roll=p.r.uniform(-0.05, 0.05), vary=0.26, bev=0)
        p.beam((-L - 0.03, s * 0.09, ridge + 0.035), (L + 0.03, s * 0.09, ridge + 0.035), 0.20, 0.03, GREY, WOOD, roll=-s * 0.75)
        k = 0.72
        p.beam((-L, s * W * k, ridge + (eave - ridge) * k + 0.075), (L, s * W * k, ridge + (eave - ridge) * k + 0.075), 0.05, 0.05, DARK, WOOD)


def gable(p, X, Y, H, ridge, W, trim, kind):
    """Boarded gable ends with a loft window, barge boards with a sawn edge."""
    eave_at = lambda x: ridge - (ridge - H) * abs(x) / X  # noqa: E731
    for e in (-1, 1):
        n = 21
        for i in range(n):
            x = -X - 0.12 + (i + 0.5) * (2 * X + 0.24) / n
            h = max(0.06, eave_at(x) - H + 0.10)
            p.box((x, e * (Y + 0.055 + 0.008 * (i % 2)), H - 0.10 + h / 2), (0.198, 0.026, h), BOARD, WOOD, vary=0.24)
        q = lambda a, z, o=0.0, e=e: Vector((a, e * (Y + 0.08 + o), z))  # noqa: E731
        z = H + (ridge - H) * 0.40
        p.box(q(0, z, 0.0), (0.40, 0.03, 0.50), PANE, GLASS)
        for s in (-1, 1):
            p.box(q(s * 0.23, z, 0.02), (0.09, 0.05, 0.62), trim, PAINT)
        for dz, wa in ((-0.29, 0.62), (0.29, 0.62)):
            p.box(q(0, z + dz, 0.025), (wa, 0.06, 0.08), trim, PAINT)
        p.box(q(0, z, 0.02), (0.03, 0.03, 0.5), trim, PAINT)
        p.box(q(0, z, 0.02), (0.4, 0.03, 0.03), trim, PAINT)
        fret(p, q, True, -0.27, 0.27, z - 0.35, 0.025, 0.07, trim)
        p.box(q(0, H - 0.05, 0.03), (2 * X + 0.3, 0.05, 0.16), trim, PAINT)
        fret(p, q, True, -X - 0.1, X + 0.1, H - 0.14, 0.03, 0.09, trim, 0.13)
        y = e * (Y + 0.60)
        for s in (-1, 1):
            low = (ridge - H) / X * W
            a, b = Vector((0, y, ridge + 0.03)), Vector((s * (W + 0.04), y, ridge - low + 0.03))
            p.beam(a, b, 0.032, 0.19, trim, PAINT, vary=0.06)
            d = (b - a)
            m = int(d.length / 0.17)
            if kind != 2:
                for i in range(1, m):
                    c = a + d * i / m
                    p.box((c.x, y, c.z - 0.125), (0.075, 0.024, 0.075), trim, PAINT, (0, math.pi / 4 + s * math.atan2(-d.z, abs(d.x)), 0), bev=0)
        p.box((0, y + e * 0.012, ridge - 0.20), (0.15, 0.025, 0.55), trim, PAINT)
        p.box((0, y + e * 0.012, ridge - 0.50), (0.12, 0.025, 0.12), trim, PAINT, (0, math.pi / 4, 0))


def stones(p, X, Y, ops, h=0.2):
    """Field stones the lowest logs rest on."""
    for side in "frbl":
        L = X if side in "fb" else Y
        q = place(side, X, Y)
        n = int(2 * L / 0.42)
        for i in range(n + 1):
            a = -L + 2 * L * i / n + p.r.uniform(-0.08, 0.08)
            g = p.r.uniform(0.7, 1.2)
            c = q(a, -0.02, p.r.uniform(-0.03, 0.05))
            s = p.r.uniform(0.15, 0.27)
            p.lump(c, (s, 0.17, h * p.r.uniform(0.75, 1.1)) if side in "fb" else (0.17, s, h * p.r.uniform(0.75, 1.1)), (0.34 * g, 0.325 * g, 0.29 * g), BRICK, 2, 0.13)


def masonry(p, c, s, cls=REDBRICK, col=(0.95, 0.92, 0.88), yaw=0.0, vary=0.05, shrink=1.0):
    """A block of brickwork: courses lie level on every face. shrink: size of the top against the foot."""
    bm = bmesh.new()
    vs = [bm.verts.new((x * s[0] / 2 * (shrink if z > 0 else 1), y * s[1] / 2 * (shrink if z > 0 else 1), z * s[2] / 2)) for z in (-1, 1) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for f in ((0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)):
        bm.faces.new([vs[i] for i in f])
    if max(s) > 2.5:
        bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > 2.5], cuts=3, use_grid_fill=True)
    bm.normal_update()
    info = {}
    for f in bm.faces:
        n = f.normal
        if abs(n.z) > 0.8:
            info[f] = [(v.co.x + c[0], v.co.y + c[1]) for v in f.verts]
        elif abs(n.x) > abs(n.y):
            info[f] = [(v.co.y * (1 if n.x > 0 else -1) + c[1] + 3, v.co.z + c[2]) for v in f.verts]
        else:
            info[f] = [(v.co.x * (1 if n.y < 0 else -1) + c[0], v.co.z + c[2]) for v in f.verts]
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ Matrix.Rotation(yaw, 4, "Z"), verts=bm.verts[:])
    p.put(bm, col, cls, lambda f: info[f], smooth=False, vary=vary)


def brick_stack(p, x, y, base, top, s=0.54):
    masonry(p, (x, y, (base + top - 0.30) / 2), (s, s, top - 0.30 - base))
    for i, k in enumerate((1.12, 1.24, 1.12)):
        masonry(p, (x, y, top - 0.255 + i * 0.09), (s * k, s * k, 0.092))
    masonry(p, (x, y, top + 0.03), (s * 0.8, s * 0.8, 0.10), col=(0.35, 0.32, 0.30))
    p.box((x, y, top + 0.085), (s * 0.44, s * 0.44, 0.02), (0.02, 0.018, 0.016), BRICK)


def izba(seed, doors, windows, bark, trim, roof, kind, porch, stack):
    """A log house, its gable to the street."""
    p = House(seed)
    X, Y, H, r, sill, head, door = 2.1, 3.0, 2.46, 0.122, 0.98, 1.76, 1.94
    ops = {s: [] for s in "frbl"}
    for s, a, wd in doors:
        ops[s].append((a, wd, False))
    for s, a in windows:
        ops[s].append((a, 0.66, True))
    stones(p, X, Y, ops)
    log_walls(p, X, Y, H, ops, r, 0.211, sill, head, door, bark)
    for s in ops:
        for a, wd, win in ops[s]:
            if win:
                window(p, s, X, Y, a, wd, trim, seed, sill, head, r)
                carved(p, s, X, Y, a, wd, trim, sill, head, r, kind if s == "f" else 2)
            else:
                plank_door(p, s, X, Y, a, wd, GREY, door, r * 0.4)
    # Steps and a roof on posts over the door.
    d = ops["f"][[o[2] for o in ops["f"]].index(False)][0]
    deep = 1.15 if porch else 0.75
    for i in range(6):
        p.box((d - 0.64 + i * 0.256, -Y - 0.16 - deep / 2, 0.20), (0.245, deep, 0.045), BOARD, WOOD, vary=0.2)
    p.box((d, -Y - 0.16 - deep, 0.13), (1.54, 0.05, 0.17), GREY, WOOD)
    p.box((d, -Y - 0.36 - deep, 0.08), (1.2, 0.30, 0.05), BOARD, WOOD)
    zf, zb = 2.12, 2.44
    if porch:
        for s in (-1, 1):
            trunk(p, (d + s * 0.70, -Y - deep + 0.0, 0.1), (d + s * 0.70, -Y - deep, zf), 0.055, bark)
            p.beam((d + s * 0.70, -Y - deep, zf - 0.02), (d + s * 0.70, -Y - 0.05, zb - 0.04), 0.07, 0.08, GREY, WOOD)
            p.box((d + s * 0.70, -Y - 0.1 - deep / 2, 0.98), (0.06, deep, 0.07), trim, PAINT)
            if s * d > 0 or porch == 2:
                for i in range(6):
                    p.box((d + s * 0.70, -Y - 0.2 - (deep - 0.15) * i / 5.5, 0.6), (0.026, 0.085, 0.72), trim, PAINT)
        p.box((d, -Y - deep - 0.06, zf - 0.02), (1.72, 0.03, 0.15), trim, PAINT)
        fret(p, lambda a, z, o=0.0: Vector((a, -Y - deep - 0.06 - o, z)), True, d - 0.84, d + 0.84, zf - 0.11, 0.0, 0.09, trim, 0.13)
    else:
        for s in (-1, 1):
            p.beam((d + s * 0.62, -Y - 0.10, 1.78), (d + s * 0.62, -Y - deep, zf + 0.02), 0.06, 0.07, GREY, WOOD)
    for i in range(8):
        x = d - 0.84 + i * 0.24
        p.beam((x, -Y - 0.02, zb + 0.02), (x, -Y - deep - 0.16 + p.r.uniform(-0.03, 0.03), zf + 0.06), 0.235, 0.025, BOARD, WOOD, vary=0.24)
    ridge = H + 1.95
    k = len(p.bm.verts)
    W = X + 0.52
    if roof == "thatch":
        thatched_roof(p, Y - 0.05, X, H + 0.05, ridge + 0.05, over=0.52, seed=seed, tone=(0.80, 0.75, 0.66), hip=1.15)
        turn_new(p, k, 90)
        brick_stack(p, stack[0], stack[1], H, ridge + 0.72)
    else:
        low = (ridge - H) / X * W
        if roof == "shingle":
            shingled_roof(p, Y + 0.56, W, ridge - low, ridge)
        else:
            board_roof(p, Y + 0.56, W, ridge - low, ridge, BOARD)
        turn_new(p, k, 90)
        gable(p, X, Y, H, ridge - 0.05, W, trim, kind)
        brick_stack(p, stack[0], stack[1], H, ridge + 0.62)
    return p


def log_izba_a():
    return izba(271, [("f", 0.77, 0.9)], [("f", -0.95), ("r", 1.94), ("r", -1.9), ("b", -1.04), ("l", -1.87), ("l", 1.9)],
                (0.80, 0.69, 0.57), (0.50, 0.53, 0.52), "boards", 0, 1, (0.72, 0.7))


def log_izba_b():
    return izba(277, [("f", -0.77, 0.9)], [("f", 0.95), ("r", 1.6), ("r", -1.6), ("b", 1.04), ("l", -1.87), ("l", 0.6)],
                (0.63, 0.575, 0.51), (0.12, 0.22, 0.31), "thatch", 1, 0, (0.55, 0.5))


def log_izba_c():
    return izba(281, [("f", 0.77, 0.9)], [("f", -0.95), ("r", 1.94), ("r", 0.0), ("r", -1.9), ("b", -1.04), ("l", -1.2), ("l", 1.5)],
                (0.74, 0.60, 0.46), (0.13, 0.25, 0.17), "shingle", 1, 2, (0.72, 0.7))


# ------------------------------------------------------------------ the collective farm's barn

def kolkhoz_barn():
    """Limewashed brick piers, thick logs between them, a long shingled roof, gates standing open on both sides."""
    p = House(283)
    X, Y, H, r = 8.3, 4.3, 2.9, 0.142
    sill, head, door, pitch = 1.2, 1.95, 2.35, 0.257
    bays = 4
    xs = [-X + i * 2 * X / bays for i in range(bays + 1)]
    mid = [(xs[i] + xs[i + 1]) / 2 for i in range(bays)]
    ops = {"f": [(mid[1], 3.4, False)] + [(mid[i], 0.95, True) for i in (0, 2, 3)],
           "b": [(mid[1], 3.4, False)] + [(mid[i], 0.95, True) for i in (0, 2, 3)],
           "r": [(-2.1, 0.95, True), (2.1, 0.95, True)], "l": [(-2.1, 0.95, True), (2.1, 0.95, True)]}
    for x in xs:
        for s in (-1, 1):
            masonry(p, (x, s * Y, 0.16), (0.70, 0.70, 0.36), LIMEBRICK, WHITE)
            masonry(p, (x, s * Y, H / 2 - 0.02), (0.56, 0.56, H - 0.34), LIMEBRICK, WHITE, vary=0.08)
    for s in (-1, 1):
        masonry(p, (s * X, 0, H / 2), (0.56, 0.56, H + 0.1), LIMEBRICK, WHITE)
    for side in "frbl":
        L = X if side in "fb" else Y
        q = place(side, X, Y)
        n = int((H - 0.12) / pitch) + 1
        spans = list(zip(xs, xs[1:])) if side in "fb" else [(-Y, 0), (0, Y)]
        for a0, a1 in spans:
            # A low brick footing under the logs.
            gate = any(not w_ and a0 < a < a1 for a, _, w_ in ops[side])
            c, wd = (a0 + a1) / 2, a1 - a0 - 0.5
            if not gate:
                masonry(p, q(c, 0.06), (wd, 0.34, 0.2) if side in "fb" else (0.34, wd, 0.2), REDBRICK)
            for j in range(n):
                z = 0.27 + j * pitch
                if side in "fb" and z + r > H:
                    break
                parts = [(a0 + 0.22, a1 - 0.22)]
                for a, wd_, win in ops[side]:
                    lo, hi = (sill, head) if win else (0.0, door)
                    if a0 < a < a1 and lo < z < hi:
                        parts = [(a0 + 0.22, a - wd_ / 2), (a + wd_ / 2, a1 - 0.22)]
                for u0, u1 in parts:
                    if u1 - u0 > 0.30:
                        trunk(p, q(u0, z), q(u1, z), r, (0.64, 0.585, 0.525))
                        if u1 - u0 > 1.0 and j:
                            cc = q((u0 + u1) / 2, z - pitch / 2, r * 0.6)
                            p.box(cc, (u1 - u0, 0.04, 0.05) if side in "fb" else (0.04, u1 - u0, 0.05), MOSS, BRICK, bev=0, vary=0.3)
        flat = side in "fb"

        def part(a, z, wa, hz, o, col, th=0.05, cls=WOOD, rot=0.0, q=q, flat=flat):
            p.box(q(a, z, o), (wa, th, hz) if flat else (th, wa, hz), col, cls, (0, rot, 0) if flat else (rot, 0, 0), vary=0.2)
        for a, wd, win in ops[side]:
            if win:
                m, h = (sill + head) / 2, head - sill
                part(a, m, wd, h, -0.05, PANE, 0.02, GLASS)
                for s in (-1, 0, 1):
                    part(a + s * wd / 2, m, 0.09 if s else 0.04, h + 0.1, 0.02 if not s else 0.10, BOARD, 0.30 if s else 0.04)
                for z in (sill - 0.03, head + 0.03):
                    part(a, z, wd + 0.24, 0.09, 0.10, BOARD, 0.32)
                part(a, m, wd, 0.04, 0.02, BOARD, 0.04)
                part(a + wd * 0.95, m, wd * 0.8, h, 0.18, BOARD, 0.03, rot=p.r.uniform(-0.03, 0.03))
                for z in (m - 0.24, m + 0.24):
                    part(a + wd * 0.95, z, wd * 0.76, 0.08, 0.205, GREY, 0.03)
            else:
                part(a, door + 0.12, wd + 0.3, 0.24, 0.02, GREY, 0.30)
                for s in (-1, 1):  # the leaves are folded back against the wall
                    n_ = 7
                    ww = wd / 2 / n_
                    c = a + s * (wd * 0.75 + 0.10)
                    lean = s * 0.012
                    for i in range(n_):
                        part(c + (i - n_ / 2 + 0.5) * ww, door / 2 + 0.07, ww - 0.012, door - 0.08 - p.r.uniform(0, 0.05), 0.36, BOARD, 0.035, rot=lean)
                    for z in (0.45, 1.95):
                        part(c, z, wd / 2 - 0.05, 0.14, 0.395, GREY, 0.035, rot=lean)
                        part(c - s * wd * 0.20, z, 0.55, 0.05, 0.42, (0.07, 0.06, 0.055), 0.012, METAL, rot=lean)
                    t = math.atan2(1.35, wd / 2 - 0.2)
                    part(c, 1.2, math.hypot(1.35, wd / 2 - 0.2), 0.12, 0.392, GREY, 0.03, rot=t * s * (1 if side in "f" else -1))
    ridge, W = H + 2.75, Y + 0.72
    low = (ridge - H - 0.05) / Y * W
    at = shingled_roof(p, X + 0.65, W, ridge - low, ridge, 0.40, 0.235, (0.80, 0.77, 0.72), sag=0.13)
    for i in range(13):  # rafter ends
        x = -X - 0.3 + i * (2 * X + 0.6) / 12
        for s in (-1, 1):
            a, b = at(x, s, math.hypot(W, low) * 0.70, -0.09), at(x, s, math.hypot(W, low) - 0.06, -0.09)
            p.beam(a, b, 0.09, 0.12, DARK, WOOD, bev=0)
    for i in range(5):  # tie beams across the hall
        p.beam((xs[i], -Y, H - 0.02), (xs[i], Y, H - 0.02), 0.18, 0.20, DARK, WOOD)
    for e in (-1, 1):
        n = 38
        for i in range(n):
            y = -Y + (i + 0.5) * 2 * Y / n
            h = (ridge - H - 0.1) * (1 - abs(y) / Y) + 0.10
            if abs(y) < 0.62 and H + 0.35 < H + h:  # the hay door
                p.box((e * (X + 0.05), y, H + 0.16), (0.03, 2 * Y / n - 0.01, 0.40), BOARD, WOOD, vary=0.24)
                p.box((e * (X + 0.05), y, (H + 1.55 + H + h) / 2), (0.03, 2 * Y / n - 0.01, h - 1.55), BOARD, WOOD, vary=0.24)
                continue
            p.box((e * (X + 0.05), y, H - 0.05 + h / 2), (0.03, 2 * Y / n - 0.01, h), BOARD, WOOD, vary=0.24)
        p.box((e * (X + 0.02), 0, H + 0.95), (0.02, 1.3, 1.2), PANE, BRICK)
        for s in (-1, 1):
            p.box((e * (X + 0.09), s * 0.68, H + 0.95), (0.05, 0.10, 1.4), GREY, WOOD)
        p.box((e * (X + 0.09), 0, H + 0.32), (0.05, 1.5, 0.10), GREY, WOOD)
        p.box((e * (X + 0.09), 0, H + 1.60), (0.05, 1.5, 0.10), GREY, WOOD)
        for i in range(4):
            p.box((e * (X + 0.13), 0.30 - i * 0.20 - 0.05, H + 0.95), (0.03, 0.19, 1.18), BOARD, WOOD, vary=0.24)
        for s in (-1, 1):
            p.beam((e * (X + 0.66), 0, ridge + 0.02), (e * (X + 0.66), s * W, ridge - low + 0.02), 0.04, 0.20, GREY, WOOD)
        trunk(p, (e * (X - 0.2), 0, ridge - 0.45), (e * (X + 1.15), 0, ridge - 0.45), 0.075, (0.5, 0.42, 0.33))
    for x in (-5.0, 0.6, 5.2):  # airing shafts
        z = ridge + 0.05
        for sx, sy, a, b in ((-1, 0, 0.03, 0.62), (1, 0, 0.03, 0.62), (0, -1, 0.62, 0.03), (0, 1, 0.62, 0.03)):
            p.box((x + sx * 0.30, sy * 0.30, z), (a, b, 0.9), GREY, WOOD)
        for s in (-1, 1):
            p.beam((x, 0, z + 0.86), (x, s * 0.52, z + 0.60), 0.95, 0.03, BOARD, WOOD)
            for t in (-1, 1):
                p.box((x + t * 0.27, s * 0.27, z + 0.55), (0.05, 0.05, 0.3), DARK, WOOD)
    return p


# ------------------------------------------------------------------ the church

IRON = (0.17, 0.27, 0.20)
GILT = (0.42, 0.31, 0.12)


def spandrels(p, q, a, wd, top, cls=LIMEBRICK, D=0.32, n=8):
    """Turns the square head of an opening into a round one."""
    R = wd / 2
    for s in (-1, 1):
        bm = bmesh.new()
        info = {}
        arc = [(a + s * R * math.cos(math.pi / 2 * i / n), top - R + R * math.sin(math.pi / 2 * i / n)) for i in range(n + 1)]
        for (x0, z0), (x1, z1) in zip(arc, arc[1:]):
            f = bm.faces.new([bm.verts.new(q(x, z, o)) for x, z, o in ((x0, z0, 0.003), (x1, z1, 0.003), (a + s * R, top, 0.003))])
            info[f] = [(x0, z0), (x1, z1), (a + s * R, top)]
            f = bm.faces.new([bm.verts.new(q(x, z, o)) for x, z, o in ((x0, z0, 0.003), (x1, z1, 0.003), (x1, z1, -D), (x0, z0, -D))])
            info[f] = [(x0, z0), (x1, z1), (x1, z1 + D), (x0, z0 + D)]
        p.put(bm, WHITE, cls, lambda f: info[f], smooth=False)


def archivolt(p, q, a, wd, top, foot, w_=0.17, o=0.07, n=10):
    """A raised band round an arched opening."""
    R = wd / 2
    pts = [(-R, foot, -1, 0)] + [(-R * math.cos(math.pi * i / n), top - R + R * math.sin(math.pi * i / n), -math.cos(math.pi * i / n), math.sin(math.pi * i / n)) for i in range(n + 1)] + [(R, foot, 1, 0)]
    bm = bmesh.new()
    info = {}
    run = 0.0
    for (x0, z0, u0, v0), (x1, z1, u1, v1) in zip(pts, pts[1:]):
        ln = math.hypot(x1 - x0, z1 - z0)
        A = [(a + x0, z0), (a + x1, z1), (a + x1 + u1 * w_, z1 + v1 * w_), (a + x0 + u0 * w_, z0 + v0 * w_)]
        for quad in ([(A[0], o), (A[1], o), (A[2], o), (A[3], o)], [(A[3], o), (A[2], o), (A[2], -0.02), (A[3], -0.02)], [(A[0], o), (A[1], o), (A[1], -0.02), (A[0], -0.02)]):
            f = bm.faces.new([bm.verts.new(q(c[0], c[1], d)) for c, d in quad])
            info[f] = [(run, 1.6), (run + ln, 1.6), (run + ln, 1.6 + w_), (run, 1.6 + w_)]
        run += ln
    p.put(bm, WHITE, LIMEBRICK, lambda f: info[f], smooth=False)


def ring(p, c, prof, seg, col, cls, smooth=False, turn=0.5, wall=True):
    """A body of revolution (or a prism with few sides) with level courses of UV."""
    bm = bmesh.new()
    rows = [[bm.verts.new((c[0] + math.cos(math.tau * (j + turn) / seg) * r, c[1] + math.sin(math.tau * (j + turn) / seg) * r, z)) for j in range(seg)] for r, z in prof]
    info = {}
    v = 0.0
    for i in range(len(prof) - 1):
        r = max(prof[i][0], prof[i + 1][0])
        side = 2 * r * math.sin(math.pi / seg)
        dv = math.hypot(prof[i + 1][0] - prof[i][0], prof[i + 1][1] - prof[i][1])
        z0, z1 = (prof[i][1], prof[i + 1][1]) if wall else (v, v + dv)
        if abs(prof[i][1] - prof[i + 1][1]) < 0.02:
            z1 = z0 + dv
        for j in range(seg):
            m = (j + 1) % seg
            f = bm.faces.new([rows[i][j], rows[i][m], rows[i + 1][m], rows[i + 1][j]])
            info[f] = [(j * side, z0), ((j + 1) * side, z0), ((j + 1) * side, z1), (j * side, z1)]
        v += dv
    p.put(bm, col, cls, lambda f: info[f], smooth=smooth)


def onion(p, c, z, R, h, seg=24):
    """An onion dome of sheet iron with its seams, neck and cross."""
    prof = [(0.80, 0.0), (0.93, 0.07), (1.0, 0.17), (1.0, 0.27), (0.93, 0.38), (0.78, 0.49), (0.58, 0.60), (0.38, 0.70), (0.22, 0.79), (0.12, 0.88), (0.07, 1.0)]
    ring(p, c, [(r * R, z + t * h) for r, t in prof], seg, IRON, METAL, True, 0.0, False)
    for j in range(12):
        a = math.tau * j / 12
        pts = [Vector((c[0] + math.cos(a) * (r * R + 0.008), c[1] + math.sin(a) * (r * R + 0.008), z + t * h)) for r, t in prof[:9]]
        for k in range(0, 8, 1):
            p.beam(pts[k], pts[k + 1], 0.025, 0.035, tuple(v * 0.8 for v in IRON), METAL, roll=0, bev=0)
    top = z + h
    p.lathe([(0, -0.02), (0.10, 0.02), (0.13, 0.12), (0.10, 0.22), (0.03, 0.27)], Matrix.Translation((c[0], c[1], top - 0.03)), GILT, METAL, 12)
    x, y = c[0], c[1]
    zc = top + 0.22
    k = 0.55 + R * 0.28
    p.box((x, y, zc + 0.62 * k), (0.045, 0.035, 1.25 * k), GILT, METAL)
    p.box((x, y, zc + 0.80 * k), (0.62 * k, 0.035, 0.045), GILT, METAL)
    p.box((x, y, zc + 1.04 * k), (0.30 * k, 0.035, 0.04), GILT, METAL)
    p.box((x, y, zc + 0.38 * k), (0.36 * k, 0.035, 0.04), GILT, METAL, (0, 0.45, 0))


def arched_face(p, m, wd, z0, z1, ow, sill, top, D=0.28):
    """One wall of a tower stage with an arched opening. m(a, z, out) -> point."""
    bm = bmesh.new()
    info = {}

    def quad(pts):
        f = bm.faces.new([bm.verts.new(m(*c)) for c in pts])
        info[f] = [(a + o, z) for a, z, o in pts]
    R = ow / 2
    quad([(-wd / 2, z0, 0), (-R, z0, 0), (-R, z1, 0), (-wd / 2, z1, 0)])
    quad([(R, z0, 0), (wd / 2, z0, 0), (wd / 2, z1, 0), (R, z1, 0)])
    quad([(-R, z0, 0), (R, z0, 0), (R, sill, 0), (-R, sill, 0)])
    quad([(-R, top, 0), (R, top, 0), (R, z1, 0), (-R, z1, 0)])
    quad([(-R, sill, 0), (R, sill, 0), (R, sill, -D), (-R, sill, -D)])
    for s in (-1, 1):
        quad([(s * R, sill, 0), (s * R, top - R, 0), (s * R, top - R, -D), (s * R, sill, -D)])
    p.put(bm, WHITE, LIMEBRICK, lambda f: info[f], smooth=False)
    spandrels(p, m, 0.0, ow, top, D=D, n=5)


def cornice(p, X, Y, z, k=1.0, cy=0.0, dent=True):
    """Stepped bands of brick round a box, with a row of teeth below."""
    for i, (o, h) in enumerate(((0.06, 0.09), (0.13, 0.09), (0.21, 0.11))):
        zz = z + sum((0.09, 0.09, 0.11)[:i]) * k + h * k / 2
        for s in (-1, 1):
            masonry(p, (0, cy + s * (Y + o * k / 2), zz), (2 * X + 2 * o * k, o * k, h * k), LIMEBRICK, WHITE)
            masonry(p, (s * (X + o * k / 2), cy, zz), (o * k, 2 * Y, h * k), LIMEBRICK, WHITE)
    if dent:
        for s in (-1, 1):
            n = int(2 * X / 0.36)
            for i in range(n):
                masonry(p, (-X + (i + 0.5) * 2 * X / n, cy + s * (Y + 0.04), z - 0.09), (0.15, 0.09, 0.17), LIMEBRICK, WHITE)
            n = int(2 * Y / 0.36)
            for i in range(n):
                masonry(p, (s * (X + 0.04), cy - Y + (i + 0.5) * 2 * Y / n, z - 0.09), (0.09, 0.15, 0.17), LIMEBRICK, WHITE)


def church_01():
    """A village church of the last century: limewashed brick, green iron, the belfry over the door."""
    p = House(307)
    X, Y, H = 3.7, 6.4, 4.4
    sill, head, door = 1.08, 3.0, 2.75
    ops = {"f": [(0.0, 1.5, False), (-2.95, 0.72, True), (2.95, 0.72, True)], "b": [],
           "r": [(-4.4, 0.95, True), (-1.5, 0.95, True), (1.4, 0.95, True), (4.5, 0.95, True)],
           "l": [(-4.4, 0.95, True), (-1.5, 1.2, False), (1.4, 0.95, True), (4.5, 0.95, True)]}
    clay_walls(p, X, Y, H, ops, 3.0, sill, head, door, R=0.03, rough=0.35, cls=LIMEBRICK, D=0.34, step=0.55)
    for side in "frl":
        q = place(side, X, Y)
        flat = side in "fb"

        def part(a, z, wa, hz, o, col, cls=PAINT, th=0.05, q=q, flat=flat):
            p.box(q(a, z, o), (wa, th, hz) if flat else (th, wa, hz), col, cls, bev=0, vary=0.08)
        for a, wd, win in ops[side]:
            top = head if win else door
            spandrels(p, q, a, wd, top)
            archivolt(p, q, a, wd, top, sill if win else 0.45)
            if win:
                m = (sill + head) / 2
                part(a, m, wd, head - sill, -0.27, PANE, GLASS, 0.02)
                part(a, m, 0.05, head - sill, -0.23, WHITE)
                for z in (sill + 0.03, sill + 0.55, sill + 1.08, head - wd / 2):
                    part(a, z, wd, 0.045, -0.23, WHITE)
                for i in (-1, 1):  # the iron bars
                    part(a + i * wd * 0.25, m, 0.022, head - sill, -0.10, (0.07, 0.055, 0.045), METAL, 0.022)
                for z in (sill + 0.35, sill + 0.80, sill + 1.25):
                    part(a, z, wd, 0.028, -0.10, (0.07, 0.055, 0.045), METAL, 0.012)
                masonry(p, q(a, sill - 0.06, 0.06), (wd + 0.42, 0.14, 0.11) if flat else (0.14, wd + 0.42, 0.11), LIMEBRICK, WHITE)
            else:
                # Both leaves stand open into the dark of the porch.
                for s in (-1, 1):
                    n_ = 4
                    for i in range(n_):
                        c = q(a + s * (wd / 2 - 0.05 - i * 0.045), (door - 0.35) / 2, -0.38 - i * wd / 2 / n_)
                        p.box(c, (0.05, wd / 2 / n_ - 0.01, door - 0.4) if flat else (wd / 2 / n_ - 0.01, 0.05, door - 0.4), (0.16, 0.20, 0.15), PAINT, (0, 0, 0), vary=0.12)
                for i in range(3):
                    w_ = wd + 1.5 - i * 0.45
                    d = 0.95 - i * 0.30
                    c = q(a, 0.06 + i * 0.11, d / 2)
                    p.box(c, (w_, d, 0.13) if flat else (d, w_, 0.13), (0.42, 0.40, 0.36), BRICK, bev=0.02)
    # Plinth, pilasters and cornice.
    for side in "frbl":
        L = X if side in "fb" else Y
        q = place(side, X, Y)
        flat = side in "fb"
        ends = [-L - 0.08]
        for a, wd, win in sorted(ops[side]):
            if not win:
                ends += [a - wd / 2 - 0.16, a + wd / 2 + 0.16]
        ends.append(L + 0.08)
        for lo, hi in zip(ends[::2], ends[1::2]):
            c = q((lo + hi) / 2, 0.24, 0.04)
            masonry(p, c, (hi - lo, 0.09, 0.50) if flat else (0.09, hi - lo, 0.50), LIMEBRICK, WHITE)
        for a in ((-3.42, 3.42) if side == "b" else (-3.48, -2.0, 2.0, 3.48) if side == "f" else (-6.15, -2.95, -0.05, 2.95, 6.15)):
            c = q(a, H / 2 + 0.2, 0.05)
            w_ = 0.44
            masonry(p, c, (w_, 0.11, H - 0.5) if flat else (0.11, w_, H - 0.5), LIMEBRICK, WHITE)
            for z, k in ((0.56, 0.10), (H - 0.32, 0.12)):
                masonry(p, q(a, z, 0.06), (w_ + k, 0.13 + k * 0.4, 0.13) if flat else (0.13 + k * 0.4, w_ + k, 0.13), LIMEBRICK, WHITE)
    cornice(p, X, Y, H - 0.02)
    # The iron roof, its ridge from the belfry to the altar.
    ridge, W, L = H + 2.15, X + 0.42, Y + 0.30
    for s in (-1, 1):
        n = 20
        for i in range(n):
            y0, y1 = -L + 2 * L * i / n, -L + 2 * L * (i + 1) / n
            bm = bmesh.new()
            rows = [[bm.verts.new((s * W * t, y, H + 0.27 + (ridge - H - 0.27) * (1 - t) - 0.05 * math.sin(math.pi * t) + 0.01 * n3((t * 4, y, 0), 1.3))) for t in (0, 0.25, 0.5, 0.75, 1.0)] for y in (y0, y1)]
            for k in range(4):
                bm.faces.new([rows[0][k], rows[0][k + 1], rows[1][k + 1], rows[1][k]])
            p.put(bm, IRON, METAL, lambda f: [(v.co.x, v.co.y) for v in f.verts], vary=0.10)
            p.beam((0.0, y0, ridge + 0.012), (s * W, y0, H + 0.282), 0.03, 0.045, tuple(v * 0.85 for v in IRON), METAL, bev=0)
        p.beam((s * W, -L, H + 0.25), (s * W, L, H + 0.25), 0.05, 0.09, tuple(v * 0.7 for v in IRON), METAL)
    p.beam((0, -L, ridge + 0.03), (0, L, ridge + 0.03), 0.16, 0.05, tuple(v * 0.85 for v in IRON), METAL)
    for e in (-1, 1):
        bm = bmesh.new()
        f = bm.faces.new([bm.verts.new((x, e * (Y + 0.02), z)) for x, z in ((-X - 0.1, H + 0.2), (X + 0.1, H + 0.2), (0, ridge - 0.05))])
        p.put(bm, WHITE, LIMEBRICK, lambda f: [(v.co.x, v.co.z) for v in f.verts], smooth=False)
        for s in (-1, 1):
            p.beam((0, e * (Y + 0.12), ridge - 0.10), (s * (X + 0.2), e * (Y + 0.12), H + 0.22), 0.20, 0.13, WHITE, LIMEBRICK, bev=0)
    # The altar end: half an octagon under its own roof.
    R, hz = 2.35, 3.5
    pts = [(-R, Y - 0.05), (-R * 0.92, Y + 0.55), (-R * 0.45, Y + 1.35), (R * 0.45, Y + 1.35), (R * 0.92, Y + 0.55), (R, Y - 0.05)]
    bm = bmesh.new()
    info = {}
    run = 0.0
    iron = bmesh.new()
    peak = iron.verts.new((0, Y, hz + 1.25))
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        ln = math.hypot(x1 - x0, y1 - y0)
        f = bm.faces.new([bm.verts.new(c) for c in ((x0, y0, 0), (x1, y1, 0), (x1, y1, hz), (x0, y0, hz))])
        info[f] = [(run, 0), (run + ln, 0), (run + ln, hz), (run, hz)]
        run += ln
        k = 1.10
        iron.faces.new([iron.verts.new((x0 * k, Y + (y0 - Y) * k + 0.1, hz + 0.18)), iron.verts.new((x1 * k, Y + (y1 - Y) * k + 0.1, hz + 0.18)), peak])
        for o, h in ((0.07, 0.10), (0.15, 0.12)):
            a, b = Vector((x0, y0, hz + h - 0.05)), Vector((x1, y1, hz + h - 0.05))
            p.beam(a, b, 2 * o, 0.10, WHITE, LIMEBRICK, bev=0)
        p.beam((x0, y0, 0.24), (x1, y1, 0.24), 0.16, 0.5, WHITE, LIMEBRICK, bev=0)
    p.put(bm, WHITE, LIMEBRICK, lambda f: info[f], smooth=False)
    p.put(iron, IRON, METAL, lambda f: [(v.co.x, v.co.y) for v in f.verts], smooth=False)
    # The belfry: a square stage out of the roof, an open octagon with the bells, a dome.
    cy, T = -Y + 2.05, 2.05
    masonry(p, (0, cy, H + 1.65), (2 * T, 2 * T, 3.4), LIMEBRICK, WHITE)
    z1 = H + 3.35
    for sx in (-1, 1):
        for sy in (-1, 1):
            masonry(p, (sx * (T - 0.16), cy + sy * (T - 0.16), H + 1.65), (0.44, 0.44, 3.4), LIMEBRICK, WHITE)
    cornice(p, T, T, z1 - 0.1, 0.9, cy)
    for s, m in ((-1, lambda a, z, o=0.0: Vector((a, cy - T - o, z))), (1, lambda a, z, o=0.0: Vector((T + o, cy + a, z))), (0, lambda a, z, o=0.0: Vector((-T - o, cy - a, z)))):
        # A round window over the door and on the sides.
        n = 12
        for r0, r1, o, c, cls in ((0.0, 0.33, 0.012, PANE, GLASS), (0.33, 0.47, 0.07, WHITE, LIMEBRICK)):
            bm = bmesh.new()
            for i in range(n):
                a0, a1 = math.tau * i / n, math.tau * (i + 1) / n
                v = [(r0, a0), (r1, a0), (r1, a1), (r0, a1)] if r0 else [(0, a0), (r1, a0), (r1, a1)]
                bm.faces.new([bm.verts.new(m(r * math.cos(t), H + 2.74 + r * math.sin(t), o)) for r, t in v])
            p.put(bm, c, cls, lambda f: [(v.co.x + v.co.y, v.co.z) for v in f.verts], smooth=False)
    ring(p, (0, cy), [(T * 1.38, z1 + 0.16), (T * 1.02, z1 + 0.55)], 4, IRON, METAL, False, 0.5)
    ro, z2 = 1.72, z1 + 2.75
    ap = ro * math.cos(math.pi / 8)
    wd = 2 * ro * math.sin(math.pi / 8)
    for j in range(8):
        t = math.tau * j / 8
        n = Vector((math.cos(t), math.sin(t), 0))
        u = Vector((-n.y, n.x, 0))
        m = lambda a, z, o=0.0, n=n, u=u: Vector((0, cy, z)) + n * (ap + o) + u * a  # noqa: E731
        if j % 2 == 0:
            arched_face(p, m, wd, z1 + 0.3, z2, 0.82, z1 + 0.85, z2 - 0.32)
            archivolt(p, m, 0.0, 0.82, z2 - 0.32, z1 + 0.85, 0.10, 0.05, 6)
            p.rod(m(-0.41, z1 + 1.35, -0.1), m(0.41, z1 + 1.35, -0.1), 0.018, (0.07, 0.055, 0.045), METAL, seg=5)
        else:
            bm = bmesh.new()
            f = bm.faces.new([bm.verts.new(m(a, z)) for a, z in ((-wd / 2, z1 + 0.3), (wd / 2, z1 + 0.3), (wd / 2, z2), (-wd / 2, z2))])
            p.put(bm, WHITE, LIMEBRICK, lambda f: [(j + a, z) for a, z in ((0, z1), (wd, z1), (wd, z2), (0, z2))], smooth=False)
        e = Vector((0, cy, 0)) + Matrix.Rotation(t + math.pi / 8, 3, "Z") @ Vector((ro, 0, 0))
        masonry(p, (e.x, e.y, (z1 + 0.3 + z2) / 2), (0.24, 0.24, z2 - z1 - 0.3), LIMEBRICK, WHITE, t + math.pi / 8)
    ring(p, (0, cy), [(ro + 0.02, z2 - 0.12), (ro + 0.14, z2 - 0.10), (ro + 0.14, z2), (ro + 0.27, z2 + 0.02), (ro + 0.27, z2 + 0.13), (0.3, z2 + 0.16)], 8, WHITE, LIMEBRICK)
    p.rod((-1.5, cy, z2 - 0.35), (1.5, cy, z2 - 0.35), 0.06, DARK, WOOD, seg=6)
    p.rod((0, cy - 1.5, z2 - 0.42), (0, cy + 1.5, z2 - 0.42), 0.05, DARK, WOOD, seg=6)
    p.lathe([(0, 0), (0.12, -0.02), (0.19, -0.12), (0.22, -0.35), (0.33, -0.60), (0.35, -0.66), (0.29, -0.66)], Matrix.Translation((0, cy, z2 - 0.45)), (0.17, 0.15, 0.08), METAL, 16)
    p.lathe([(0, 0), (0.07, -0.02), (0.11, -0.10), (0.18, -0.34), (0.15, -0.34)], Matrix.Translation((0.85, cy, z2 - 0.42)), (0.17, 0.15, 0.08), METAL, 12)
    onion(p, (0, cy), z2 + 0.14, 1.55, 2.5)
    # The drum and dome over the nave.
    dy, r2, d0, d1 = 2.1, 1.22, ridge - 0.75, ridge + 1.35
    ring(p, (0, dy), [(r2, d0), (r2, d1)], 8, WHITE, LIMEBRICK)
    for j in range(8):
        t = math.tau * j / 8
        a_ = r2 * math.cos(math.pi / 8)
        n, u = Vector((math.cos(t), math.sin(t), 0)), Vector((-math.sin(t), math.cos(t), 0))
        m = lambda a, z, o=0.0, n=n, u=u: Vector((0, dy, z)) + n * (a_ + o) + u * a  # noqa: E731
        bm = bmesh.new()
        arc = [(-0.17, ridge + 0.20), (0.17, ridge + 0.20)] + [(0.17 * math.cos(math.pi * i / 6), ridge + 0.85 + 0.17 * math.sin(math.pi * i / 6)) for i in range(7)]
        bm.faces.new([bm.verts.new(m(a, z, 0.008)) for a, z in arc])
        p.put(bm, PANE, GLASS, lambda f: [(0, 0)] * len(f.verts), smooth=False)
        archivolt(p, m, 0.0, 0.34, ridge + 1.02, ridge + 0.20, 0.07, 0.04, 6)
    ring(p, (0, dy), [(r2 + 0.02, d1 - 0.14), (r2 + 0.12, d1 - 0.12), (r2 + 0.12, d1 - 0.02), (r2 + 0.22, d1), (r2 + 0.22, d1 + 0.10), (0.3, d1 + 0.12)], 8, WHITE, LIMEBRICK)
    onion(p, (0, dy), d1 + 0.10, 1.28, 2.0)
    return p


ALL = [khata_01, khata_02, log_izba_a, log_izba_b, log_izba_c, kolkhoz_barn, church_01]

if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    os.makedirs(a[0], exist_ok=True)
    for fn in ALL:
        if len(a) > 1 and fn.__name__ not in a[1:]:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        w.finish(fn(), fn.__name__, os.path.abspath(a[0]))
