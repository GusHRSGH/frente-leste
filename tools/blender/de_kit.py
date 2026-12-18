"""German rifleman, summer 1941: the M36 tunic's details, the belt kit and the M35 helmet.
See docs/modelos/soldado_alemao.md. Called from soldier_body.py after the garments exist."""
import math

import bmesh
from mathutils import Vector

import gear_lib as K
import uniform_lib as U

LEATHER = (0.075, 0.07, 0.064)
BUCKLE = (0.40, 0.41, 0.37)
BUTTON = (0.33, 0.34, 0.30)
CANVAS = (0.36, 0.35, 0.28)
FELT = (0.40, 0.31, 0.22)
BLACK = (0.08, 0.08, 0.075)
CANISTER = (0.35, 0.37, 0.32)
WOOD = (0.47, 0.34, 0.21)
STEEL = (0.25, 0.26, 0.26)
HELMET = (0.32, 0.35, 0.30)
PIPING = (0.82, 0.82, 0.77)
LITZE = (0.60, 0.62, 0.57)
EAGLE = (0.64, 0.64, 0.58)

BELT_Z = 1.01
BELT_W = 0.045


def jitter(rng, c, k=0.05):
    return lambda p: tuple(max(0.0, min(1.0, x * (1.0 + rng.uniform(-k, k)))) for x in c)


def build(human, arm, tunic, collar, neck_c, tunic_rgb, hair_objects, rng, mat, opts):
    kit = K.Kit()
    torso = K.Surface(tunic, exclude=U.ARMS + U.HANDS)
    whole = K.Surface(tunic)
    ref = K.Weights(human, exclude=U.ARMS + U.HANDS)
    wt = ref.at

    # the waist's axis
    band = [v.co for v in tunic.data.vertices if abs(v.co.z - BELT_Z) < 0.02]
    cx = sum(c.x for c in band) / len(band)
    cy = sum(c.y for c in band) / len(band)

    # ---------------------------------------------------------- belt (Koppel)
    ring, ring_n = [], []
    for i in range(72):
        a = math.pi / 2 + math.tau * i / 72  # starts at the front
        loc, n = torso.towards_axis(BELT_Z, a, cx, cy)
        if loc is None:
            continue
        ring.append(loc)
        ring_n.append(n)
    v, f = K.strip(ring, ring_n, BELT_W, 0.004, 0.0045, closed=True)
    kit.add(v, f, LEATHER, wt)
    arc = [0.0]
    for i in range(1, len(ring)):
        arc.append(arc[-1] + (ring[i] - ring[i - 1]).length)
    total = arc[-1] + (ring[0] - ring[-1]).length

    def on_belt(s):
        """Point and normal on the belt at arc length s from the front (s > 0 = man's left
        side? no: the ring runs counter-clockwise from the front, i.e. toward -X = his left)."""
        s %= total
        for i in range(len(arc)):
            a0 = arc[i]
            a1 = arc[i + 1] if i + 1 < len(arc) else total
            if a0 <= s <= a1:
                t = (s - a0) / max(1e-6, a1 - a0)
                j = (i + 1) % len(ring)
                return ring[i].lerp(ring[j], t), ring_n[i].lerp(ring_n[j], t).normalized()
        return ring[0], ring_n[0]

    def belt_angle(ang):
        best, bi = 9.0, 0
        for i, p in enumerate(ring):
            a = math.atan2(p.y - cy, p.x - cx)
            d = abs((a - ang + math.pi) % math.tau - math.pi)
            if d < best:
                best, bi = d, i
        return ring[bi], ring_n[bi]

    # buckle (Koppelschloss), worn over the 4th button
    p, n = on_belt(0.0)
    side, up, out = K.frame(n)
    c = p + out * 0.008
    kit.add_bm(K.box(c, side, up, out, 0.062, 0.049, 0.006, 0.003), jitter(rng, BUCKLE, 0.03), wt(p))
    kit.add_bm(K.cylinder(c + out * 0.0035, out, 0.0175, 0.016, 0.003, 18), BUCKLE, wt(p),
               shade=lambda q: 0.85)

    # ---------------------------------------------------------- ammunition pouches (2 x 3)
    top_z = BELT_Z + BELT_W / 2
    hooks = {}
    for sgn in (1, -1):
        for k, s in enumerate((0.064, 0.123, 0.182)):
            p, n = on_belt(sgn * s)
            side, up, out = K.frame(n)
            c = Vector((p.x, p.y, top_z + 0.006 - 0.0385)) + out * 0.023
            kit.add_bm(K.box(c, side, up, out, 0.056, 0.077, 0.036, 0.007), jitter(rng, LEATHER, 0.06), wt(p))
            # the flap over the top and down the front, its strap and stud
            fc = c + up * 0.0255 + out * 0.0185
            kit.add_bm(K.box(fc, side, up, out, 0.059, 0.031, 0.004, 0.0015), LEATHER, wt(p),
                       shade=lambda q: 1.25)
            kit.add_bm(K.box(c + up * 0.0395 + out * 0.001, side, up, out, 0.059, 0.003, 0.039, 0.0012),
                       LEATHER, wt(p), shade=lambda q: 1.25)
            kit.add_bm(K.box(c + up * 0.002 + out * 0.0195, side, up, out, 0.011, 0.03, 0.003, 0.001),
                       LEATHER, wt(p), shade=lambda q: 1.4)
            kit.add_bm(K.cylinder(c - up * 0.012 + out * 0.0205, out, 0.0035, 0.003, 0.003, 8), STEEL, wt(p))
            if k == 1:
                hooks[sgn] = c + up * 0.04 - out * 0.016

    # ---------------------------------------------------------- Y-straps (Koppeltraggestell)
    back = Vector((cx, cy - 0.17, 1.24))
    bp, bn = torso.ray(Vector((cx, -0.7, back.z)), Vector((0, 1, 0)), 1.4)
    for sgn in (1, -1):  # +1 = the ring's +s side = his left (-X)
        hk = hooks[sgn]
        x = hk.x
        pts = [hk + Vector((0, 0.03, 0.0)),
               Vector((x * 0.97, 0.25, 1.15)), Vector((x * 0.93, 0.25, 1.30)),
               Vector((x * 0.95, 0.12, 1.42)), Vector((x * 0.97, 0.0, 1.52)),
               Vector((x * 0.95, -0.15, 1.42)), Vector((x * 0.55, -0.25, 1.33)),
               bp + Vector((math.copysign(0.012, x), 0, 0.006))]
        ps, ns = K.lay(torso, K.resample(pts, 0.012), iters=6)
        v, f = K.strip(ps, ns, 0.025, 0.0035, 0.0065)
        kit.add(v, f, LEATHER, wt)
    # the back ring and the single strap down to the belt
    kit.add_bm(K.cylinder(bp + bn * 0.008, bn, 0.014, 0.014, 0.004, 12), STEEL, wt(bp))
    p, n = belt_angle(-math.pi / 2)
    ps, ns = K.lay(torso, K.resample([bp, Vector((p.x, p.y - 0.02, top_z + 0.004))], 0.012), iters=3)
    v, f = K.strip(ps, ns, 0.025, 0.0035, 0.0065)
    kit.add(v, f, LEATHER, wt)

    # ---------------------------------------------------------- bread bag + canteen (his right hip)
    p, n = belt_angle(-0.62)
    side, up, out = K.frame(n)
    bag_top = BELT_Z + 0.005
    c = Vector((p.x, p.y, bag_top - 0.095)) + out * 0.036
    kit.add_bm(K.box(c, side, up, out, 0.26, 0.19, 0.055, 0.02, 3), jitter(rng, CANVAS, 0.05), wt(p))
    kit.add_bm(K.box(c + up * 0.03 + out * 0.028, side, up, out, 0.262, 0.13, 0.008, 0.006, 2),
               jitter(rng, CANVAS, 0.05), wt(p), shade=lambda q: 1.06)
    for d in (-0.07, 0.07):
        kit.add_bm(K.box(c + side * d + up * 0.0 + out * 0.033, side, up, out, 0.016, 0.085, 0.003, 0.001),
                   LEATHER, wt(p))
    # the canteen hangs on the bag's front, toward the back
    cc = c + out * 0.07 - side * 0.055 - up * 0.01
    kit.add_bm(K.ellipsoid(cc, side, up, out, 0.068, 0.105, 0.038, 18, 12), jitter(rng, FELT, 0.06), wt(p))
    kit.add_bm(K.cylinder(cc + up * 0.105, up, 0.044, 0.04, 0.07, 16), BLACK, wt(p))
    kit.add_bm(K.box(cc + out * 0.036, side, up, out, 0.014, 0.21, 0.004, 0.0015), LEATHER, wt(p))
    kit.add_bm(K.box(cc + out * 0.036 + up * 0.03, side, up, out, 0.15, 0.013, 0.004, 0.0015), LEATHER, wt(p))

    # ---------------------------------------------------------- spade + bayonet (his left hip)
    p, n = belt_angle(math.pi + 0.42)
    side, up, out = K.frame(n)
    c = Vector((p.x, p.y, BELT_Z - 0.075)) + out * 0.02
    kit.add_bm(K.box(c, side, up, out, 0.15, 0.18, 0.024, 0.02, 3), jitter(rng, LEATHER, 0.05), wt(p))
    rear = side if side.dot(Vector((0, -1, 0))) > 0 else -side
    hd = (-up * 0.85 + rear * 0.5).normalized()
    h0 = c - up * 0.08 + out * 0.004
    kit.add_bm(K.cylinder(h0 + hd * 0.15, hd, 0.016, 0.017, 0.30, 12), jitter(rng, WOOD, 0.07), wt(p))
    b0 = c + out * 0.02 - rear * 0.03
    kit.add_bm(K.box(b0 + hd * 0.13, hd.cross(out).normalized(), hd, out, 0.028, 0.27, 0.014, 0.006),
               BLACK, wt(p))
    kit.add_bm(K.box(b0 - hd * 0.04, hd.cross(out).normalized(), hd, out, 0.026, 0.09, 0.022, 0.006),
               WOOD, wt(p), shade=lambda q: 0.8)

    # ---------------------------------------------------------- gas mask canister (behind, his left)
    p, n = belt_angle(-math.pi / 2 - 0.25)
    side, up, out = K.frame(n)
    ax = (up * math.cos(0.4) + side * math.sin(0.4) * (1 if side.x > 0 else -1)).normalized()
    c = Vector((p.x, p.y, BELT_Z - 0.10)) + out * 0.058
    col = jitter(rng, CANISTER, 0.04)
    kit.add_bm(K.cylinder(c, ax, 0.054, 0.054, 0.25, 20), col, wt(p))
    for d in (-0.075, 0.0, 0.075):
        kit.add_bm(K.cylinder(c + ax * d, ax, 0.0575, 0.0575, 0.008, 20), col, wt(p), shade=lambda q: 0.9)
    kit.add_bm(K.cylinder(c + ax * 0.135, ax, 0.057, 0.055, 0.03, 20), col, wt(p), shade=lambda q: 1.05)

    # ---------------------------------------------------------- tunic: buttons, pockets, badges
    def btn(p, n, r=0.0095):
        kit.add_bm(K.dome(p + n * 0.003, n, r, 0.0045), jitter(rng, BUTTON, 0.05), wt(p))

    for z in (1.405, 1.27, 1.135, 0.865):
        loc, n = torso.from_front(0.0, z)
        if loc is not None:
            btn(loc, n)

    tone = tuple(x * 0.97 for x in tunic_rgb)

    def pocket(x, z_top, w, h, flap_h):
        # the pocket (a box pleat down the middle) and the scalloped flap
        vs, ns, qs, uv = K.patch(torso, x, z_top - 0.005, w, h, nu=10, nv=10)
        pv, pf, _ = K.plate(vs, ns, qs, 0.0035, 0.0035)
        shade = {}
        for i, (u, vv) in enumerate(uv):
            shade[i] = 0.82 if abs(abs(u) - 0.014) < 0.004 else 1.0
        cols = []
        kit.add(pv, pf, tone, wt, shade=lambda q: 1.0)
        # pleat shadows as thin dark strips
        for du in (-0.014, 0.014):
            vs2, ns2, qs2, _ = K.patch(torso, x + du, z_top - flap_h, 0.003, h - flap_h, nu=1, nv=6)
            pv2, pf2, _ = K.plate(vs2, ns2, qs2, 0.0039, 0.0005)
            kit.add(pv2, pf2, tuple(c * 0.72 for c in tunic_rgb), wt)
        half = w / 2

        def scallop(u):
            t = abs(u) / (half + 0.002)
            return 0.013 * max(0.0, 1.0 - t) ** 1.6
        vs, ns, qs, uv = K.patch(torso, x, z_top, w + 0.004, flap_h, nu=12, nv=4, bottom=scallop)
        pv, pf, _ = K.plate(vs, ns, qs, 0.0068, 0.0028)
        kit.add(pv, pf, tone, wt, shade=lambda q: 1.04)
        loc, n = torso.from_front(x, z_top - flap_h - 0.006)
        if loc is not None:
            btn(loc + n * 0.004, n, 0.0085)

    for sgn in (1, -1):
        pocket(sgn * 0.093, 1.335, 0.115, 0.135, 0.05)
        pocket(sgn * 0.118, 0.985, 0.15, 0.17, 0.055)

    # breast eagle over his right pocket (+X)
    def eagle_keep(u, v):
        a = abs(u)
        if a < 0.0055 and -0.017 < v < 0.017:
            return True  # body and head
        if a < 0.047:
            top = 0.004 + 0.012 * (a / 0.047) ** 1.3
            low = -0.006 + 0.012 * (a / 0.047) - 0.004 * (int(a / 0.008) % 2)
            if low < v < top:
                return True
        r = math.hypot(u, v + 0.019)
        return 0.0035 < r < 0.0075  # the wreath
    vs, ns, qs, _ = K.patch(torso, 0.094, 1.395, 0.1, 0.03, nu=40, nv=12, keep=eagle_keep)
    vs = [p + Vector((0, 0, 0.0)) for p in vs]
    pv, pf, _ = K.plate(vs, ns, qs, 0.0042, 0.001)
    kit.add(pv, pf, EAGLE, wt)

    # shoulder straps with white piping (infantry)
    for sgn in (1, -1):
        pts = []
        for i in range(10):
            x = sgn * (0.09 + 0.085 * i / 9)
            loc, n = whole.ray(Vector((x, neck_c.y - 0.005, 1.8)), Vector((0, 0, -1)), 1.0)
            if loc is not None:
                pts.append((loc, n))
        if len(pts) > 2:
            ps = [q[0] for q in reversed(pts)]
            ns = [q[1] for q in reversed(pts)]
            v, f = K.strip(ps, ns, 0.051, 0.002, 0.0055, taper_end=0.35)
            kit.add(v, f, PIPING, wt)
            v, f = K.strip(ps, ns, 0.045, 0.002, 0.0072, taper_end=0.3)
            kit.add(v, f, tuple(c * 0.95 for c in tunic_rgb), wt)
            btn(ps[-2] + ns[-2] * 0.0055, ns[-2], 0.007)

    # collar patches (Litzen): two bars each side of the throat
    if collar is not None:
        cs = K.Surface(collar)
        for sgn in (1, -1):
            for dz in (-0.009, 0.009):
                ps, ns = [], []
                for i in range(6):
                    a = math.pi / 2 + sgn * (0.42 + 0.5 * i / 5)
                    d = Vector((math.cos(a), math.sin(a), 0))
                    loc, n = cs.ray(Vector((neck_c.x, neck_c.y, 1.48 + dz)) + d * 0.3, -d, 0.4)
                    if loc is not None:
                        ps.append(loc)
                        ns.append(n)
                if len(ps) > 1:
                    v, f = K.strip(ps, ns, 0.0055, 0.0015, 0.0012)
                    kit.add(v, f, LITZE, {"neck": 0.6, "chest": 0.4})

    # ---------------------------------------------------------- M35 helmet
    if opts.get("helmet", True):
        helmet(kit, human, hair_objects, rng)

    return kit.build("Kit", arm, mat)


def helmet(kit, human, hair_objects, rng):
    names = U.group_names(human)
    bm = bmesh.new()
    bm.from_mesh(human.data)
    deform = bm.verts.layers.deform.active
    head = [v.co.copy() for v in bm.verts if U.dominant(v, deform, names) == "head"]
    bm.free()
    for o in hair_objects:
        head += [v.co.copy() for v in o.data.vertices]
    top = max(p.z for p in head)
    bandv = [p for p in head if top - 0.11 < p.z < top - 0.04]
    xmin, xmax = min(p.x for p in bandv), max(p.x for p in bandv)
    ymin, ymax = min(p.y for p in bandv), max(p.y for p in bandv)
    cx, cy = (xmin + xmax) / 2, (ymin + ymax) / 2 - 0.004
    ax, ay = (xmax - xmin) / 2 + 0.017, (ymax - ymin) / 2 + 0.017
    top_h = top + 0.012
    zc, az = top_h - 0.1, 0.1

    def rim_drop(phi):  # phi 0 = front (+Y)
        return 0.1275 - 0.035 * math.cos(phi) - 0.0075 * math.cos(2 * phi) + 0.012

    def r0(phi):
        s, c = math.sin(phi), math.cos(phi)
        return 1.0 / math.sqrt((s / ax) ** 2 + (c / ay) ** 2)

    def flare_amt(phi):
        c = math.cos(phi)
        return 0.024 - 0.012 * max(0.0, c) + 0.006 * max(0.0, -c)

    def surf(phi, u):
        """u 0 = crown .. 1 = rim; returns the outer point."""
        zr = top_h - rim_drop(phi)
        z = top_h + (zr - top_h) * u
        k = (z - zc) / az
        r = r0(phi) * (math.sqrt(max(0.0, 1.0 - k * k)) if z > zc else 1.0)
        above = z - zr
        f = flare_amt(phi) * max(0.0, 1.0 - above / 0.05) ** 2.2
        # the M35's crisp step between the dome and the skirt
        f += 0.003 * max(0.0, 1.0 - abs(above - 0.05) / 0.012)
        r += f
        return Vector((cx + r * math.sin(phi), cy + r * math.cos(phi), z))

    seg = 48
    us = [0.03, 0.07, 0.12, 0.18, 0.25, 0.33, 0.41, 0.49, 0.57, 0.65, 0.72, 0.78, 0.83, 0.87, 0.9, 0.93,
          0.955, 0.975, 0.99, 1.0]
    outer = [[surf(math.tau * j / seg, u) for j in range(seg)] for u in us]
    rim = outer[-1]
    lip = []
    for j, p in enumerate(rim):
        phi = math.tau * j / seg
        d = Vector((math.sin(phi), math.cos(phi), 0))
        lip.append(p + d * 0.0025 - Vector((0, 0, 0.003)))
    inner = []
    for ring in reversed(outer):
        rr = []
        for j, p in enumerate(ring):
            phi = math.tau * j / seg
            d = Vector((math.sin(phi), math.cos(phi), 0))
            rr.append(p - d * 0.004 - Vector((0, 0, 0.002)))
        inner.append(rr)
    rings = outer + [lip] + inner
    v, f = U.tube(rings, True, True)
    noise = {}

    def hcol(p):
        k = 1.0 + rng.uniform(-0.035, 0.035)
        return tuple(c * k for c in HELMET)
    kit.add(v, f, hcol, {"head": 1.0})
    # the two vent lugs
    for sgn in (1, -1):
        phi = sgn * math.pi / 2 - sgn * 0.08
        p = surf(phi, 0.62)
        d = Vector((math.sin(phi), math.cos(phi), 0))
        kit.add_bm(K.cylinder(p + d * 0.001, d, 0.0075, 0.006, 0.006, 10), HELMET, {"head": 1.0},
                   shade=lambda q: 0.9)
    # the decal on the left side: silver eagle on a black shield
    phi0 = -math.pi / 2 - 0.15
    grid = []
    nu, nv = 10, 12
    for j in range(nv + 1):
        for i in range(nu + 1):
            phi = phi0 + (i / nu - 0.5) * 0.035 / r0(phi0) * 1.0
            u = 0.38 + 0.2 * j / nv
            p = surf(phi, u)
            d = Vector((math.sin(phi), math.cos(phi), 0.25)).normalized()
            grid.append((p + d * 0.0009, i / nu - 0.5, 0.5 - j / nv))
    quads = []
    for j in range(nv):
        for i in range(nu):
            a = j * (nu + 1) + i
            uc = (grid[a][1] + grid[a + 1][1]) / 2
            vc = (grid[a][2] + grid[a + nu + 1][2]) / 2
            if vc < -0.2 and abs(uc) > 0.5 * (0.5 + vc) + 0.25:
                continue  # the shield's pointed foot
            quads.append((a, a + 1, a + nu + 2, a + nu + 1))

    def deccol(p):
        best = min(grid, key=lambda g: (g[0] - p).length)
        u, vv = best[1], best[2]
        wing = abs(u) < 0.38 and -0.05 < vv - 0.25 * abs(u) < 0.12
        body = abs(u) < 0.07 and -0.3 < vv < 0.3
        return EAGLE if (wing or body) else BLACK
    kit.add([g[0] for g in grid], quads, deccol, {"head": 1.0})

    # hair under the shell goes
    for o in hair_objects:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        drop = []
        for vv in bm.verts:
            phi = math.atan2(vv.co.x - cx, vv.co.y - cy)
            if vv.co.z > top_h - rim_drop(phi) + 0.004:
                drop.append(vv)
            elif vv.co.y > cy - 0.01 and vv.co.z > top - 0.2:
                drop.append(vv)  # temples and sideburns would show cut edges
            elif vv.co.z < top - 0.2:
                drop.append(vv)
        bmesh.ops.delete(bm, geom=drop, context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
