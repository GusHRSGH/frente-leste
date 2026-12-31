"""What crews hang on their vehicles, one box of it per army: kit_de.glb, kit_su.glb (each with one shared set of maps).

    blender -b --factory-startup -P tools/blender/stowage_kit.py -- de OUT_DIR      then tank_weather.py on the result

D_* pieces lie on a deck: middle of the base at the origin. H_* pieces hang on a plate: the plate is z = 0 and they stick
out towards -Z (front), so the game turns -Z along the plate's normal. Where each one goes: stowage_fit.py.
"""
import math
import os
import random
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
import tank_finish  # noqa: E402
import tank_lib as tl  # noqa: E402

R = random.Random(11)


def mats(de):
    m = tl.Mats((0.10, 0.105, 0.108) if de else tl.SOVIET_4BO, 5)
    m.canvas = lib.mat_plain("Canvas", (0.098, 0.105, 0.072) if de else (0.150, 0.128, 0.076), 0.95)
    m.wool = lib.mat_plain("Canvas_wool", (0.088, 0.090, 0.082) if de else (0.118, 0.098, 0.072), 0.95)
    m.net = lib.mat_plain("Canvas_net", (0.066, 0.078, 0.036), 0.95)
    m.rope = lib.mat_plain("Canvas_rope", (0.20, 0.16, 0.095), 0.95)
    m.leaf = lib.mat_plain("Canvas_leaf", (0.052, 0.080, 0.022), 0.95)
    m.dry = lib.mat_plain("Canvas_dry", (0.125, 0.098, 0.040), 0.95)
    m.wood["base"] = (0.20, 0.145, 0.082)
    m.dunkel = lib.mat_plain("Paint_can", (0.060, 0.064, 0.050) if de else (0.050, 0.062, 0.030), 0.8)
    for c in (m.canvas, m.wool, m.net):
        c["fold_dark"] = 0.62
    return m


def cloth(p, mat, c, size, folds=0.02, seed=1, n=22, sag=0.0, sq=0.62):
    """A folded or stuffed cloth thing: a rounded box with creases running over it."""
    r = random.Random(seed)
    ph = [r.uniform(0, 6.3) for _ in range(6)]
    w, h, d = size
    rings = []
    N = 13
    for k in range(N):
        t = k / (N - 1) * 2 - 1
        f = max(0.30, (1 - abs(t) ** 5) ** 0.5) if abs(t) < 1 else 0.30
        pts = []
        for j, (x, y) in enumerate(lib.section(0.0, h * f, 0.0, d / 2 * (0.86 + 0.14 * f), n, sq)):
            a = math.tau * j / n
            q = folds * (math.sin(5 * t + 2 * a + ph[0]) + 0.6 * math.sin(11 * t - 3 * a + ph[1]) + 0.35 * math.sin(19 * t + 5 * a + ph[2]))
            y2 = y + (q if y > h * 0.2 else 0.0) - sag * (1 - t * t) * (y / h)
            pts.append((x * (1 + q / d), max(0.0, y2)))
        rings.append((t * w / 2, pts))
    vs = [[p.bm.verts.new(lib.P(c[0] + z, c[1] + y, c[2] + x)) for x, y in ring] for z, ring in rings]
    for a, b in zip(vs, vs[1:]):
        for j in range(n):
            p.face([a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]], mat)
    p.face(list(reversed(vs[0])), mat)
    p.face(vs[-1], mat)


def roll(p, m, mat, c, length, r, straps=2, seg=16, tail=True):
    """A rolled tarpaulin or blanket along X: the spiral shows at the ends."""
    x0 = c[0] - length / 2
    prof = [(0.0, 0.035), (r * 0.30, 0.030), (r * 0.34, 0.012), (r * 0.62, 0.016), (r * 0.66, 0.0), (r * 0.94, 0.004)]
    n = 9
    for k in range(1, n):
        prof.append((r * (1.0 + 0.055 * math.sin(k * 2.3 + length)), length * k / n))
    prof += [(r * 0.94, length - 0.004), (r * 0.66, length), (r * 0.62, length - 0.016), (r * 0.34, length - 0.012), (r * 0.30, length - 0.03), (0.0, length - 0.035)]
    lib.lathe(p, prof, (x0, c[1], c[2]), mat, seg=seg)
    if tail:   # the loose edge of the cloth
        lib.hull(p, [(c[0] + sx * length * 0.48, c[1] - r * 0.55 + dy, c[2] - r * 0.80 - dz) for sx in (-1, 1) for dy, dz in ((0, 0), (0.05, 0.035), (-0.05, 0.045))], mat)
    for k in range(straps):
        x = c[0] + length * ((k + 0.5) / straps - 0.5) * 1.15
        lib.lathe(p, [(r * 0.98, x - 0.017), (r * 1.09, x - 0.015), (r * 1.09, x + 0.015), (r * 0.98, x + 0.017)], (0.0, c[1], c[2]), m.strap, seg=seg)
        lib.box(p, (x, c[1] + r * 0.72, c[2] - r * 0.86), (0.045, 0.035, 0.02), m.steel)


def ammo_box(p, m, c, size, yaw=0.0):
    """A plank ammunition box: battens, hinges, rope handles, a stencilled-looking dark band."""
    q = lib.Part("tmp")
    w, h, d = size
    y0 = h / 2
    for k in range(3):
        y = h * (k + 0.5) / 3
        for s in (-1, 1):
            lib.box(q, (0, y, s * (d / 2 - 0.009)), (w, h / 3 - 0.006, 0.018), m.wood)
            lib.box(q, (s * (w / 2 - 0.009), y, 0), (0.018, h / 3 - 0.006, d - 0.036), m.wood)
    for k in range(3):
        lib.box(q, (0, h + 0.007, d * ((k + 0.5) / 3 - 0.5)), (w + 0.01, 0.018, d / 3 - 0.006), m.wood)
    for s in (-1, 1):
        lib.box(q, (s * w * 0.33, h + 0.022, 0), (0.055, 0.016, d + 0.01), m.wood)
        for f in (-1, 1):
            lib.box(q, (s * w * 0.33, y0, f * (d / 2 + 0.007)), (0.055, h, 0.016), m.wood)
        lib.path_tube(q, [(s * (w / 2 + 0.002), h * 0.62, -d * 0.24), (s * (w / 2 + 0.030), h * 0.46, -d * 0.12), (s * (w / 2 + 0.034), h * 0.42, 0),
                          (s * (w / 2 + 0.030), h * 0.46, d * 0.12), (s * (w / 2 + 0.002), h * 0.62, d * 0.24)], 0.010, m.rope, seg=6)
        lib.box(q, (s * w * 0.18, h * 0.82, -(d / 2 + 0.006)), (0.03, h * 0.30, 0.012), m.steel)
    put(p, q, c, yaw)


def put(p, q, c, yaw=0.0, tilt=0.0):
    """Moves everything built in q into p, turned about Y and set at c."""
    from mathutils import Matrix, Vector
    T = Matrix.Translation(Vector(lib.P(*c))) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
    vm = {v: p.bm.verts.new(T @ v.co) for v in q.bm.verts}
    for f in q.bm.faces:
        g = p.bm.faces.new([vm[v] for v in f.verts])
        g.material_index = p.slot(q.mats[f.material_index])
        g.smooth = True
    q.bm.free()


def can(p, m, c, de, yaw=0.0):
    q = lib.Part("tmp")
    if de:
        tl.jerrycan(q, m, (0, 0.17, 0))
    else:   # plain Soviet fuel can: soldered box, spout at the corner, one handle
        lib.loft(q, [(z, lib.section(0, 0.34, 0.0, 0.085 - e, 16, 0.86)) for z, e in ((-0.125, 0.012), (-0.118, 0.0), (0.118, 0.0), (0.125, 0.012))], m.dunkel)
        for z in (-0.06, 0.06):
            for s in (-1, 1):
                lib.box(q, (s * 0.085, 0.17, z), (0.008, 0.26, 0.016), m.dunkel)
        lib.path_tube(q, [(0, 0.335, 0.03), (0, 0.385, 0.03), (0, 0.385, -0.07), (0, 0.335, -0.07)], 0.009, m.steel, seg=6)
        lib.tube(q, (0, 0.33, 0.085), (0, 0.375, 0.10), 0.026, m.steel, seg=12)
    put(p, q, c, yaw)


def helmet(p, m, c, de, yaw=0.0, tilt=0.0, seed=0):
    q = lib.Part("tmp")
    r = 0.125
    if de:
        prof = [(0.0, 0.165), (r * 0.45, 0.158), (r * 0.80, 0.125), (r * 0.98, 0.075), (r * 1.02, 0.030), (r * 1.17, -0.005), (r * 1.15, -0.012), (r * 0.97, 0.020)]
    else:
        prof = [(0.0, 0.160), (r * 0.50, 0.150), (r * 0.86, 0.112), (r * 1.02, 0.060), (r * 1.08, 0.015), (r * 1.17, -0.012), (r * 1.15, -0.020), (r * 1.02, 0.012)]
    lib.lathe_y(q, prof, (0, 0, 0), m.dunkel, seg=22, sx=0.92, sz=1.16)
    lib.lathe_y(q, [(0.0, 0.010), (r * 0.98, 0.012)], (0, 0, 0), m.black, seg=22, sx=0.92, sz=1.16)
    lib.path_tube(q, [(-0.11, 0.01, 0.0), (-0.10, -0.07, 0.03), (-0.03, -0.12, 0.05), (0.04, -0.11, 0.05), (0.11, 0.01, 0.0)], 0.007, m.strap, seg=5)
    put(p, q, c, yaw, tilt)


def pack(p, m, c, de, yaw=0.0):
    """Knapsack: German frame pack with the rolled blanket round it, or the Soviet sack tied at the neck. Back at z = 0."""
    q = lib.Part("tmp")
    if de:
        lib.loft(q, [(z, lib.section(0, 0.33 + e, 0.0 - e * 0.5, 0.155 + e, 18, 0.78)) for z, e in ((0.0, -0.02), (-0.015, 0.0), (-0.115, 0.004), (-0.135, -0.018))], m.canvas)
        lib.hull(q, [(sx * 0.158, y, z) for sx in (-1, 1) for y, z in ((0.335, -0.005), (0.335, -0.125), (0.13, -0.150), (0.13, -0.135))], m.canvas)
        pts = [(-0.205, 0.05), (-0.205, 0.30), (-0.13, 0.395), (0.13, 0.395), (0.205, 0.30), (0.205, 0.05)]
        lib.path_tube(q, [(x, y, -0.06) for x, y in pts], 0.052, m.wool, seg=10)
        for x in (-0.07, 0.07):
            lib.box(q, (x, 0.12, -0.155), (0.022, 0.20, 0.010), m.strap)
            lib.box(q, (x, 0.05, -0.160), (0.032, 0.026, 0.012), m.steel)
            lib.box(q, (x, 0.40, -0.06), (0.024, 0.115, 0.125), m.strap)
    else:
        vs = [(0.0, 0.0), (0.12, 0.005), (0.165, 0.06), (0.170, 0.15), (0.140, 0.25), (0.075, 0.315), (0.040, 0.335), (0.062, 0.365), (0.070, 0.385), (0.0, 0.380)]
        lib.lathe_y(q, vs, (0, 0, -0.085), m.canvas, seg=18, sx=1.0, sz=0.62)
        lib.lathe_y(q, [(0.044, 0.325), (0.053, 0.330), (0.053, 0.345), (0.044, 0.350)], (0, 0, -0.085), m.rope, seg=14, sz=0.8)
        for s in (-1, 1):
            lib.path_tube(q, [(0, 0.335, -0.06), (s * 0.10, 0.36, -0.01), (s * 0.15, 0.20, 0.0), (s * 0.13, 0.03, -0.02)], 0.012, m.strap, seg=6)
    put(p, q, c, yaw)


def shovel(p, m, a, b, blade=0.24):
    from mathutils import Vector
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    lib.tube(p, tuple(a), tuple(b), 0.017, m.wood, 0.015, seg=8)
    side = d.cross(Vector((0, 1, 0)) if abs(d.y) < 0.8 else Vector((0, 0, 1))).normalized()
    up = side.cross(d)
    lib.hull(p, [tuple(b + d * u + side * v + up * w) for u, v in ((-0.02, 0.075), (-0.02, -0.075), (blade * 0.7, 0.085), (blade * 0.7, -0.085), (blade, 0.0)) for w in (-0.004, 0.006)], m.steel)
    lib.tube(p, tuple(b - d * 0.10), tuple(b + d * 0.03), 0.022, m.steel, 0.014, seg=8)


def links(p, m, c, n, w, pitch, upright):
    """A strip of spare track: laid flat, or hung edge to edge on a plate."""
    for k in range(n):
        u = (k - (n - 1) / 2) * pitch
        q = lib.Part("tmp")
        lib.box(q, (0, 0.022, 0), (w, 0.022, pitch * 0.80), m.track)
        for s in (-1, 1):
            lib.box(q, (s * w * 0.32, 0.026, 0), (w * 0.33, 0.036, pitch * 0.86), m.track)
            lib.box(q, (s * w * 0.30, 0.050, pitch * 0.20), (w * 0.36, 0.022, 0.024), m.track)
        lib.hull(q, [(sx * 0.024, 0.03, sz * pitch * 0.32) for sx in (-1, 1) for sz in (-1, 1)] + [(sx * 0.015, 0.105, sz * pitch * 0.14) for sx in (-1, 1) for sz in (-1, 1)], m.track)
        for j in range(5):
            x = w * ((j + 0.5) / 5 - 0.5)
            lib.tube(q, (x - w * 0.085, 0.022, pitch * 0.5 * (1 if j % 2 else -1)), (x + w * 0.085, 0.022, pitch * 0.5 * (1 if j % 2 else -1)), 0.017, m.track, seg=8)
        put(p, q, (c[0], c[1] + (u if upright else 0.0), c[2] + (0.0 if upright else u)), 0.0, -math.pi / 2 if upright else 0.0)


def cable(p, m, c, r=0.24, turns=3):
    pts = []
    n = 16
    for k in range(turns * n + 1):
        a = math.tau * k / n
        rr = r * (1 + 0.05 * math.sin(a * 0.37 + k * 0.11))
        pts.append((c[0] + math.cos(a) * rr, c[1] + 0.018 + 0.026 * (k / n) * (0.8 + 0.2 * math.sin(k)), c[2] + math.sin(a) * rr * 0.86))
    lib.path_tube(p, pts, 0.014, m.steel, seg=6)
    for a in (0.6, 3.0, 4.9):
        lib.box(p, (c[0] + math.cos(a) * r, c[1] + 0.05, c[2] + math.sin(a) * r * 0.86), (0.05, 0.10, 0.05), m.rope)


def branch(p, m, c, length, seed, dry=False, yaw=0.0):
    """A cut branch laid over the plate: the crews' own camouflage."""
    r = random.Random(seed)
    leaf = m.dry if dry else m.leaf
    q = lib.Part("tmp")
    tips = [((-length / 2, 0.03, 0.0), (length * 0.35, 0.06, 0.0), 0.014)]
    for k in range(7):
        t = -length / 2 + length * (0.22 + 0.10 * k)
        s = 1 if k % 2 else -1
        tips.append(((t, 0.05, 0.0), (t + r.uniform(0.16, 0.30), 0.05 + r.uniform(0.02, 0.13), s * r.uniform(0.12, 0.30)), 0.007))
    for a, b, th in tips:
        lib.tube(q, a, b, th, m.wood, th * 0.5, seg=5)
        for j in range(13 if th < 0.01 else 9):
            t = 0.25 + 0.75 * (j + r.random()) / 13
            o = [a[i] + (b[i] - a[i]) * t + r.uniform(-0.035, 0.035) for i in range(3)]
            o[1] = max(0.012, o[1])
            an, up, ln, wd = r.uniform(0, math.tau), r.uniform(-0.25, 0.75), r.uniform(0.055, 0.095), r.uniform(0.020, 0.034)
            d = (math.cos(an) * math.cos(up), math.sin(up), math.sin(an) * math.cos(up))
            sd = (-math.sin(an), 0.0, math.cos(an))
            v = [tuple(o), tuple(o[i] + d[i] * ln * 0.5 + sd[i] * wd + (0.010 if i == 1 else 0) for i in range(3)), tuple(o[i] + d[i] * ln for i in range(3)),
                 tuple(o[i] + d[i] * ln * 0.5 - sd[i] * wd + (0.010 if i == 1 else 0) for i in range(3))]
            lib.hull(q, v + [tuple(o[i] + d[i] * ln * 0.5 - (0.006 if i == 1 else 0) for i in range(3))], leaf)
    put(p, q, c, yaw)


def bucket(p, m, c):
    lib.lathe_y(p, [(0.0, 0.004), (0.105, 0.004), (0.108, 0.0), (0.145, 0.27), (0.153, 0.272), (0.150, 0.285), (0.138, 0.275), (0.102, 0.02), (0.0, 0.02)], c, m.dunkel, seg=20)
    lib.path_tube(p, [(c[0] - 0.148, c[1] + 0.26, c[2]), (c[0] - 0.12, c[1] + 0.14, c[2] - 0.13), (c[0], c[1] + 0.09, c[2] - 0.165), (c[0] + 0.12, c[1] + 0.14, c[2] - 0.13), (c[0] + 0.148, c[1] + 0.26, c[2])], 0.006, m.steel, seg=5)


def build(de):
    m = mats(de)
    P = lib.Part
    out = []

    def piece(name, ang=42.0):
        p = P(name)
        out.append((p, ang))
        return p

    p = piece("D_roll")
    roll(p, m, m.canvas, (0, 0.125, 0), 1.15, 0.12, 3)
    p = piece("D_roll2")
    roll(p, m, m.canvas, (0, 0.105, -0.09), 0.86, 0.10, 2)
    roll(p, m, m.wool, (0.05, 0.090, 0.115), 0.62, 0.085, 2)
    p = piece("D_tarp", 60)
    cloth(p, m.canvas, (0, 0, 0), (0.78, 0.17, 0.50), 0.013, 4, sq=0.72)
    for x in (-0.2, 0.2):
        lib.box(p, (x, 0.090, 0), (0.030, 0.196, 0.512), m.strap)
    p = piece("D_net", 70)
    cloth(p, m.net, (0, 0, 0), (0.86, 0.23, 0.56), 0.030, 9, sq=0.35, n=26)
    r = random.Random(3)
    for k in range(70):   # strips of garnish tied into the net
        x, z = r.uniform(-0.40, 0.40), r.uniform(-0.25, 0.25)
        y = 0.22 * max(0.0, 1 - (abs(x) / 0.46) ** 4) * max(0.0, 1 - (abs(z) / 0.30) ** 3) + 0.006
        a, ln = r.uniform(0, 6.3), r.uniform(0.05, 0.10)
        lib.hull(p, [(x + math.cos(a) * ln * u - math.sin(a) * w, y + h, z + math.sin(a) * ln * u + math.cos(a) * w) for u, w, h in
                     ((-0.5, 0.012, 0.0), (-0.5, -0.012, 0.0), (0.5, 0.014, 0.012), (0.5, -0.014, 0.012), (0.0, 0.0, 0.026))], r.choice((m.net, m.leaf, m.dry)))
    p = piece("D_box")
    ammo_box(p, m, (0, 0, 0), (0.72, 0.24, 0.32))
    p = piece("D_boxes")
    ammo_box(p, m, (0, 0, 0), (0.62, 0.20, 0.34))
    ammo_box(p, m, (0.05, 0.236, 0.01), (0.56, 0.18, 0.30), 0.13)
    p = piece("D_cans")
    for k in range(3):
        can(p, m, (-0.19 + k * 0.19, 0.012, 0), de, 0.03 * (k - 1))
    for y in (0.012, 0.20):
        lib.path_tube(p, [(-0.30, y, -0.15), (0.30, y, -0.15), (0.30, y, 0.15), (-0.30, y, 0.15), (-0.30, y, -0.15)], 0.009, m.steel, seg=6)
    for sx in (-1, 1):
        for sz in (-1, 1):
            lib.tube(p, (sx * 0.30, 0.0, sz * 0.15), (sx * 0.30, 0.205, sz * 0.15), 0.009, m.steel, seg=6)
    p = piece("D_packs", 60)
    pk = P("tmp2")
    pack(pk, m, (0, 0, 0), de)
    put(p, pk, (-0.18, 0.012, 0.13), 0.35, math.radians(-80))
    pk = P("tmp3")
    pack(pk, m, (0, 0, 0), de)
    put(p, pk, (0.24, 0.012, 0.15), -0.5, math.radians(-82))
    helmet(p, m, (0.22, 0.175, -0.02), de, 0.7, 0.25)
    p = piece("D_kit", 50)   # bucket, folded blanket, tool
    bucket(p, m, (-0.20, 0.0, 0.0))
    cloth(p, m.wool, (0.17, 0.0, 0.0), (0.36, 0.15, 0.30), 0.010, 7, sq=0.75)
    lib.box(p, (0.17, 0.079, 0), (0.026, 0.170, 0.312), m.strap)
    p = piece("D_links")
    links(p, m, (0, 0, 0), 5, 0.36 if de else 0.46, 0.13 if de else 0.16, False)
    p = piece("D_cable")
    cable(p, m, (0, 0, 0))
    p = piece("D_tools")
    shovel(p, m, (-0.50, 0.022, -0.05), (0.32, 0.022, -0.05))
    lib.tube(p, (-0.42, 0.020, 0.075), (0.40, 0.020, 0.075), 0.017, m.wood, seg=8)
    lib.hull(p, [(0.36 + x, 0.020 + y, 0.075 + z) for x, y, z in ((-0.03, -0.018, -0.03), (-0.03, 0.018, -0.03), (0.03, -0.018, -0.03), (0.03, 0.018, -0.03), (-0.055, 0.0, 0.14), (0.055, 0.0, 0.14))], m.steel)
    for x in (-0.2, 0.18):
        lib.box(p, (x, 0.024, 0.012), (0.032, 0.052, 0.20), m.strap)
    p = piece("D_leaves", 40)
    branch(p, m, (0, 0, -0.10), 1.05, 21, False, 0.10)
    branch(p, m, (0.05, 0.02, 0.12), 0.90, 22, False, -0.25)
    p = piece("D_leaves2", 40)
    branch(p, m, (0, 0, 0.0), 0.95, 31, False, 0.4)
    branch(p, m, (0.0, 0.03, 0.05), 0.85, 32, True, -0.5)
    if not de:
        p = piece("D_log", 50)
        tl.log(p, m, (0, 0.105, 0), 1.9, 0.10)

    p = piece("H_helmet", 50)
    helmet(p, m, (0, 0.0, -0.035), de, 0.0, math.radians(-62))
    p = piece("H_pack", 55)
    pack(p, m, (0, -0.17, 0), de)
    p = piece("H_packs", 55)
    pack(p, m, (-0.23, -0.17, 0), de)
    pack(p, m, (0.23, -0.19, 0), de)
    p = piece("H_can")
    can(p, m, (0, -0.19, -0.13), de)
    lib.path_tube(p, [(-0.11, -0.10, 0.0), (-0.11, -0.10, -0.265), (0.11, -0.10, -0.265), (0.11, -0.10, 0.0)], 0.009, m.steel, seg=6)
    lib.box(p, (0, -0.198, -0.13), (0.22, 0.012, 0.27), m.steel)
    p = piece("H_roll")
    roll(p, m, m.canvas, (0, 0, -0.115), 0.95, 0.105, 2, tail=False)
    for x in (-0.27, 0.27):
        lib.box(p, (x, 0.04, -0.03), (0.034, 0.012, 0.07), m.strap)
    p = piece("H_mess", 50)   # mess tin, bottle, gas mask tin on their straps
    lib.loft(p, [(z, lib.section(-0.13, 0.02, -0.15, 0.075 - e, 16, 0.55)) for z, e in ((-0.01, 0.006), (-0.02, 0.0), (-0.10, 0.0), (-0.11, 0.008))], m.dunkel)
    lib.lathe_y(p, [(0.0, -0.20), (0.055, -0.20), (0.068, -0.17), (0.068, -0.05), (0.030, -0.005), (0.018, 0.03), (0.0, 0.03)], (0.04, 0, -0.06), m.wool, seg=16, sz=0.75)
    if de:
        lib.lathe_y(p, [(0.0, -0.25), (0.058, -0.25), (0.060, -0.24), (0.060, 0.0), (0.063, 0.005), (0.063, 0.03), (0.05, 0.04), (0.0, 0.04)], (0.19, 0, -0.066), m.dunkel, seg=18)
    else:
        cloth(p, m.canvas, (0.20, -0.22, -0.065), (0.19, 0.24, 0.12), 0.006, 12, sq=0.8)
    for x, y in ((-0.13, 0.02), (0.04, 0.02), (0.19, 0.03)):
        lib.path_tube(p, [(x, y, -0.05), (x * 0.8, 0.13, -0.012)], 0.008, m.strap, seg=5)
    p = piece("H_links")
    links(p, m, (0, 0, 0), 3, 0.34 if de else 0.44, 0.13 if de else 0.155, True)
    p = piece("H_shovel")
    shovel(p, m, (0.42, 0.0, -0.03), (-0.36, 0.0, -0.03))
    for x in (0.25, -0.2):
        lib.box(p, (x, 0.0, -0.022), (0.035, 0.055, 0.044), m.steel)
    p = piece("H_leaves", 40)
    q = P("tmp4")
    branch(q, m, (0, 0, 0), 0.95, 41, False)
    put(p, q, (0, 0, 0), 0.0, -math.pi / 2)
    p = piece("H_cable")
    lib.path_tube(p, [(-0.75, 0.05, -0.03), (-0.5, -0.02, -0.035), (-0.25, 0.03, -0.03), (0, -0.045, -0.035), (0.25, 0.03, -0.03), (0.5, -0.02, -0.035), (0.75, 0.05, -0.03)], 0.014, m.steel, seg=7)
    for x in (-0.75, -0.25, 0.25, 0.75):
        lib.box(p, (x, 0.04, -0.02), (0.04, 0.05, 0.04), m.steel)
    for s in (-1, 1):
        lib.path_tube(p, [(s * (0.80 + 0.05 * math.cos(a)), 0.05 + 0.04 * math.sin(a), -0.03) for a in [math.tau * k / 8 for k in range(9)]], 0.012, m.steel, seg=5)
    if de:   # X_*: fixed to one vehicle, in its own axes. The Opel's bed: boards, stakes, hinges, and what hangs under it
        p = piece("X_opel_blitz")
        r = random.Random(8)
        for s in (-1, 1):
            for k in range(5):
                y, d = 1.165 + k * 0.124, r.uniform(-0.002, 0.002)
                lib.box(p, (s * (1.099 + d), y, 1.53), (0.018, 0.115, 3.40), m.paint)
            for z in (-0.10, 0.72, 1.53, 2.34, 3.16):
                lib.box(p, (s * 1.122, 1.40, z), (0.030, 0.72, 0.055), m.paint)
                lib.box(p, (s * 1.112, 1.055, z), (0.060, 0.10, 0.09), m.steel)
                tl.rivets(p, m, (s * 1.137, 1.16, z), (s * 1.137, 1.66, z), 5, 0.010, (s, 0, 0))
                lib.path_tube(p, [(s * 1.10, 1.03, z + 0.14), (s * 1.15, 1.00, z + 0.14), (s * 1.15, 1.00, z + 0.22), (s * 1.10, 1.03, z + 0.22)], 0.008, m.steel, seg=5)
            for z in (-0.17, 3.23):     # corner irons and the drop-side latches
                lib.box(p, (s * 1.112, 1.40, z), (0.012, 0.66, 0.05), m.steel)
                lib.tube(p, (s * 1.12, 1.60, z - 0.03), (s * 1.16, 1.60, z - 0.03), 0.016, m.steel, seg=8)
            lib.box(p, (s * 1.100, 1.735, 1.53), (0.034, 0.022, 3.42), m.steel)
        lib.box(p, (-0.93, 0.86, 0.62), (0.30, 0.28, 0.62), m.paint)     # tool locker, and two cans in a rack opposite
        for z in (0.45, 0.79):
            lib.box(p, (-1.086, 0.93, z), (0.012, 0.08, 0.035), m.steel)
        for z in (0.30, 0.50):
            can(p, m, (0.93, 0.74, z), de, math.pi / 2)
        lib.path_tube(p, [(0.80, 0.80, 0.16), (1.07, 0.80, 0.16), (1.07, 0.80, 0.64), (0.80, 0.80, 0.64)], 0.012, m.steel, seg=6)
        lib.path_tube(p, [(0.82, 1.06, 0.16), (0.82, 0.73, 0.16), (1.05, 0.73, 0.16), (1.05, 0.73, 0.64), (0.82, 0.73, 0.64), (0.82, 1.06, 0.64)], 0.012, m.steel, seg=6)
    for p, ang in out:
        p.finish(ang)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    lib.reset()
    build(a[0] == "de")
    os.makedirs(a[1], exist_ok=True)
    f = os.path.join(a[1], "kit_%s.glb" % a[0])
    tank_finish.finish(f, 2048, seed=3.0 if a[0] == "de" else 17.0)
    lib.export(f)
