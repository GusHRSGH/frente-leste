"""Soviet rifleman kit (summer 1941): gymnastyorka, sharovary, boots, belt kit.
See docs/modelos/soldado_sovietico.md. Called from su_soldier.py."""
import math

import bmesh
from mathutils import Vector

import gear_lib as K
import uniform_lib as U

# Historical Summer 1941 Red Army Colors
TUNIC = (0.45, 0.43, 0.30)         # khaki-olive cotton gymnastyorka
CRIMSON = (0.46, 0.11, 0.13)       # infantry petlitsy collar tabs
SHAROVARY = (0.36, 0.35, 0.26)     # trousers
BOOT = (0.07, 0.06, 0.05)          # black/dark-brown leather
CANVAS = (0.42, 0.40, 0.31)        # bread bag / pouches
SKATKA = (0.35, 0.31, 0.26)        # rolled grey-brown wool greatcoat
FELT = (0.40, 0.31, 0.22)          # canteen cover
LEATHER = (0.20, 0.13, 0.09)       # brown leather belt & straps
BRASS = (0.62, 0.50, 0.24)         # star belt buckle & buttons
STEEL = (0.25, 0.26, 0.26)         # shovel blade
WOOD = (0.47, 0.34, 0.21)          # shovel haft
BLACK = (0.08, 0.08, 0.075)
HELMET = (0.22, 0.28, 0.17)        # SSh-40 olive-green

BELT_Z = 0.99
BELT_W = 0.044


def jitter(rng, c, k=0.05):
    return lambda p: tuple(max(0.0, min(1.0, x * (1.0 + rng.uniform(-k, k)))) for x in c)


def build(human, arm, tunic, collar, neck_c, tunic_rgb, hair_objects, rng, mat, opts):
    """Build Soviet 1941 rifleman uniform and equipment kit."""
    kit = K.Kit()
    torso = K.Surface(tunic, exclude=U.ARMS + U.HANDS)
    ref = K.Weights(human, exclude=U.ARMS + U.HANDS)
    wt = ref.at

    # ---------------------------------------------------------- belt & brass star buckle
    band = [v.co for v in tunic.data.vertices if abs(v.co.z - BELT_Z) < 0.02]
    cx = sum(c.x for c in band) / max(1, len(band))
    cy = sum(c.y for c in band) / max(1, len(band))

    ring = []
    for i in range(72):
        a = math.pi / 2 + math.tau * i / 72
        loc, n = torso.towards_axis(BELT_Z, a, cx, cy)
        if loc is not None:
            ring.append((loc, n))

    if len(ring) > 3:
        v, f = K.strip([p for p, _ in ring], [n for _, n in ring], BELT_W, 0.004, 0.0045, closed=True)
        kit.add(v, f, LEATHER, wt)

        # Rectangular brass buckle
        p, n = ring[0]
        side, up, out = K.frame(n)
        kit.add_bm(K.box(p + out * 0.008, side, up, out, 0.058, 0.046, 0.006, 0.003),
                   jitter(rng, BRASS, 0.04), wt(p))

    # ---------------------------------------------------------- Mosin 91/30 ammo pouches (2 front hips)
    top_z = BELT_Z + BELT_W / 2
    for sgn in (1, -1):
        p, n = torso.towards_axis(BELT_Z, math.pi / 2 + sgn * 0.34, cx, cy)
        if p is None:
            continue
        side, up, out = K.frame(n)
        c = Vector((p.x, p.y, top_z - 0.036)) + out * 0.024
        # Double-cell Mosin pouch
        kit.add_bm(K.box(c, side, up, out, 0.095, 0.075, 0.038, 0.007),
                   jitter(rng, LEATHER, 0.05), wt(p))
        fc = c + up * 0.024 + out * 0.018
        kit.add_bm(K.box(fc, side, up, out, 0.097, 0.030, 0.004, 0.0015),
                   LEATHER, wt(p), shade=lambda q: 1.15)

    # ---------------------------------------------------------- diagonal rolled greatcoat (skatka)
    # Worn over left shoulder (-X) down to right hip (+X)
    sk_pts = [
        Vector((cx - 0.14, cy + 0.11, 1.46)),
        Vector((cx - 0.04, cy + 0.15, 1.32)),
        Vector((cx + 0.07, cy + 0.14, 1.14)),
        Vector((cx + 0.16, cy + 0.05, 0.98)),
        Vector((cx + 0.15, cy - 0.10, 0.96)),
        Vector((cx + 0.04, cy - 0.17, 1.12)),
        Vector((cx - 0.08, cy - 0.15, 1.32)),
        Vector((cx - 0.14, cy - 0.04, 1.45)),
    ]
    ps, ns = K.lay(torso, K.resample(sk_pts, 0.02), iters=4)
    v, f = K.strip(ps, ns, 0.095, 0.042, 0.036, closed=True)
    kit.add(v, f, jitter(rng, SKATKA, 0.04), wt)

    # ---------------------------------------------------------- bread bag + canteen (right hip)
    p, n = torso.towards_axis(BELT_Z, -0.58, cx, cy)
    if p is not None:
        side, up, out = K.frame(n)
        c = Vector((p.x, p.y, top_z - 0.09)) + out * 0.035
        kit.add_bm(K.box(c, side, up, out, 0.24, 0.18, 0.052, 0.018, 3),
                   jitter(rng, CANVAS, 0.05), wt(p))
        kit.add_bm(K.box(c + up * 0.028 + out * 0.026, side, up, out, 0.244, 0.12, 0.008, 0.005, 2),
                   jitter(rng, CANVAS, 0.05), wt(p), shade=lambda q: 1.06)
        # Canteen in felt cover
        cc = c + out * 0.068 - side * 0.05 - up * 0.01
        kit.add_bm(K.ellipsoid(cc, side, up, out, 0.065, 0.10, 0.036, 16, 10),
                   jitter(rng, FELT, 0.06), wt(p))
        kit.add_bm(K.cylinder(cc + up * 0.10, up, 0.022, 0.020, 0.03, 12),
                   BLACK, wt(p))

    # ---------------------------------------------------------- MPL-50 shovel (rear right hip)
    p, n = torso.towards_axis(BELT_Z, -math.pi * 0.68, cx, cy)
    if p is not None:
        side, up, out = K.frame(n)
        c = Vector((p.x, p.y, BELT_Z - 0.075)) + out * 0.02
        kit.add_bm(K.box(c, side, up, out, 0.15, 0.17, 0.022, 0.015, 3),
                   jitter(rng, CANVAS, 0.05), wt(p))
        hd = (-up * 0.92 + side * 0.15).normalized()
        h0 = c - up * 0.08 + out * 0.004
        kit.add_bm(K.cylinder(h0 + hd * 0.15, hd, 0.015, 0.016, 0.30, 10),
                   jitter(rng, WOOD, 0.07), wt(p))

    # ---------------------------------------------------------- gymnastyorka pullover: upper placket + 2 chest pockets
    def btn(pt, nrm, r=0.0085):
        kit.add_bm(K.dome(pt + nrm * 0.003, nrm, r, 0.004), jitter(rng, BRASS, 0.05), wt(pt))

    for z in (1.41, 1.32, 1.23):
        loc, nrm = torso.from_front(0.0, z)
        if loc is not None:
            btn(loc, nrm)

    tone = tunic_rgb
    for sgn in (1, -1):
        vs, ns, qs, _ = K.patch(torso, sgn * 0.092, 1.33, 0.11, 0.13, nu=8, nv=8)
        pv, pf, _ = K.plate(vs, ns, qs, 0.0035, 0.003)
        kit.add(pv, pf, tone, wt)
        vs, ns, qs, _ = K.patch(torso, sgn * 0.092, 1.33, 0.114, 0.045, nu=10, nv=4)
        pv, pf, _ = K.plate(vs, ns, qs, 0.0062, 0.0025)
        kit.add(pv, pf, tone, wt, shade=lambda q: 1.05)
        loc, nrm = torso.from_front(sgn * 0.092, 1.28)
        if loc is not None:
            btn(loc + nrm * 0.004, nrm, 0.0075)

    # ---------------------------------------------------------- crimson infantry petlitsy (collar tabs)
    if collar is not None:
        cs = K.Surface(collar)
        for sgn in (1, -1):
            ps, ns = [], []
            for i in range(6):
                a = math.pi / 2 + sgn * (0.38 + 0.45 * i / 5)
                d = Vector((math.cos(a), math.sin(a), 0))
                loc, nrm = cs.ray(Vector((neck_c.x, neck_c.y, 1.48)) + d * 0.3, -d, 0.4)
                if loc is not None:
                    ps.append(loc)
                    ns.append(nrm)
            if len(ps) > 1:
                v, f = K.strip(ps, ns, 0.018, 0.0018, 0.0014)
                kit.add(v, f, CRIMSON, {"neck": 0.6, "chest": 0.4})

    # ---------------------------------------------------------- SSh-40 steel helmet
    if opts.get("helmet", True):
        ssh40_helmet(kit, human, hair_objects, rng)

    return kit.build("Kit", arm, mat)


def ssh40_helmet(kit, human, hair_objects, rng):
    """Build Soviet SSh-40 steel helmet: smooth rounded dome with modest brim flare."""
    names = U.group_names(human)
    bm = bmesh.new()
    bm.from_mesh(human.data)
    deform = bm.verts.layers.deform.active
    head = [v.co.copy() for v in bm.verts if U.dominant(v, deform, names) == "head"]
    bm.free()
    for o in hair_objects:
        head += [v.co.copy() for v in o.data.vertices]
    if not head:
        return
    top = max(p.z for p in head)
    bandv = [p for p in head if top - 0.11 < p.z < top - 0.04]
    xmin, xmax = min(p.x for p in bandv), max(p.x for p in bandv)
    ymin, ymax = min(p.y for p in bandv), max(p.y for p in bandv)
    cx, cy = (xmin + xmax) / 2, (ymin + ymax) / 2 - 0.004
    ax, ay = (xmax - xmin) / 2 + 0.018, (ymax - ymin) / 2 + 0.018
    top_h = top + 0.014
    zc, az = top_h - 0.105, 0.105

    def rim_drop(phi):
        return 0.122 - 0.022 * math.cos(phi) - 0.004 * math.cos(2 * phi)

    def r0(phi):
        s, c = math.sin(phi), math.cos(phi)
        return 1.0 / math.sqrt((s / ax) ** 2 + (c / ay) ** 2)

    def surf(phi, u):
        zr = top_h - rim_drop(phi)
        z = top_h + (zr - top_h) * u
        k = (z - zc) / az
        r = r0(phi) * (math.sqrt(max(0.0, 1.0 - k * k)) if z > zc else 1.0)
        above = z - zr
        r += 0.014 * max(0.0, 1.0 - above / 0.045) ** 2.0
        return Vector((cx + r * math.sin(phi), cy + r * math.cos(phi), z))

    seg = 40
    us = [0.05, 0.12, 0.22, 0.34, 0.48, 0.62, 0.74, 0.84, 0.92, 0.97, 1.0]
    outer = [[surf(math.tau * j / seg, u) for j in range(seg)] for u in us]
    rim = outer[-1]
    lip = [
        p + Vector((math.sin(math.tau * j / seg), math.cos(math.tau * j / seg), 0)) * 0.002 - Vector((0, 0, 0.002))
        for j, p in enumerate(rim)
    ]
    inner = [
        [
            p - Vector((math.sin(math.tau * j / seg), math.cos(math.tau * j / seg), 0)) * 0.004 - Vector((0, 0, 0.002))
            for j, p in enumerate(ring)
        ]
        for ring in reversed(outer)
    ]
    v, f = U.tube(outer + [lip] + inner, True, True)
    kit.add(v, f, lambda p: tuple(c * (1.0 + rng.uniform(-0.03, 0.03)) for c in HELMET), {"head": 1.0})

    # Trim hair under the helmet shell
    for o in hair_objects:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        drop = []
        for vv in bm.verts:
            phi = math.atan2(vv.co.x - cx, vv.co.y - cy)
            if vv.co.z > top_h - rim_drop(phi) + 0.004:
                drop.append(vv)
            elif vv.co.y > cy - 0.01 and vv.co.z > top - 0.2:
                drop.append(vv)
            elif vv.co.z < top - 0.2:
                drop.append(vv)
        bmesh.ops.delete(bm, geom=drop, context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
