"""Soviet rifleman kit (summer 1941): gymnastyorka, sharovary, boots, belt kit.
See docs/modelos/soldado_sovietico.md. Called from su_soldier.py."""
import math

import bmesh
from mathutils import Vector

import gear_lib as K
import uniform_lib as U

# Colors
GREY = (0.30, 0.32, 0.30)          # sharovary trousers
TUNIC = (0.54, 0.52, 0.42)         # cáqui-oliva 4BO
BOOT = (0.07, 0.06, 0.05)          # couro marrom
CANVAS = (0.36, 0.35, 0.28)        # bolsos, bolsa de gás
FELT = (0.40, 0.31, 0.22)          # cantil
LEATHER = (0.12, 0.11, 0.10)       # cinto, alças
STEEL = (0.25, 0.26, 0.26)         # metãos, ferrões
WOOD = (0.47, 0.34, 0.21)          # pá, baioneta
BLACK = (0.08, 0.08, 0.075)
WHITE = (0.92, 0.92, 0.90)        # bordas

BELT_Z = 0.98
BELT_W = 0.04


def jitter(rng, c, k=0.05):
    return lambda p: tuple(max(0.0, min(1.0, x * (1.0 + rng.uniform(-k, k)))) for x in c)


def B(v):
    """Godot model space -> Blender (Z up)."""
    return Vector((v.x, -v.z, v.y))


def build(human, arm, tunic, collar, neck_c, tunic_rgb, hair_objects, rng, mat, opts):
    """Build Soviet rifleman uniform and equipment kit."""
    kit = K.Kit()
    torso = K.Surface(tunic, exclude=U.ARMS + U.HANDS)
    whole = K.Surface(tunic)
    ref = K.Weights(human, exclude=U.ARMS + U.HANDS)
    wt = ref.at

    # ---------------------------------------------------------- belt kit
    band = [v.co for v in tunic.data.vertices if abs(v.co.z - BELT_Z) < 0.02]
    cx = sum(c.x for c in band) / len(band)
    cy = sum(c.y for c in band) / len(band)

    # Belt (крест)
    ring = []
    for i in range(72):
        a = math.pi / 2 + math.tau * i / 72
        loc, n = torso.towards_axis(BELT_Z, a, cx, cy)
        if loc is None:
            continue
        ring.append((loc, n))

    # Convert to strips for kit
    v, f = K.strip([p for p, _ in ring], [n for _, n in ring], BELT_W, 0.004, 0.0045, closed=True)
    kit.add(v, f, LEATHER, wt)

    # Buckle
    p, n = ring[0]
    side, up, out = K.frame(n)
    kit.add_bm(K.box(p + out * 0.008, side, up, out, 0.062, 0.049, 0.006, 0.003),
               jitter(rng, BUCKLE, 0.03), wt(p))
    kit.add_bm(K.cylinder(p + out * 0.0035, out, 0.0175, 0.016, 0.003, 18),
               BUCKLE, wt(p), shade=lambda q: 0.85)

    # Ammunition pouches (3 pouches each side = 6 total for Mosin 5-shot clips)
    top_z = BELT_Z + BELT_W / 2
    hooks = {}
    for sgn in (1, -1):
        for k, s in enumerate((0.064, 0.123, 0.182)):
            p, n = torso.towards_axis(BELT_Z, sgn * s, cx, cy)
            if p is None:
                continue
            side, up, out = K.frame(n)
            c = Vector((p.x, p.y, top_z + 0.006 - 0.0385)) + out * 0.023
            # pouch bag
            kit.add_bm(K.box(c, side, up, out, 0.056, 0.077, 0.036, 0.007),
                       jitter(rng, CANVAS, 0.05), wt(p))
            # flap
            fc = c + up * 0.0255 + out * 0.0185
            kit.add_bm(K.box(fc, side, up, out, 0.059, 0.031, 0.004, 0.0015),
                       CANVAS, wt(p), shade=lambda q: 1.25)
            # strap
            kit.add_bm(K.box(c + up * 0.0395 + out * 0.001, side, up, out, 0.011, 0.03, 0.003, 0.001),
                       LEATHER, wt(p), shade=lambda q: 1.4)
            # stud
            kit.add_bm(K.box(c + up * 0.002 + out * 0.0195, side, up, out, 0.005, 0.015, 0.002, 0.001),
                       STEEL, wt(p))
            if k == 1:
                hooks[sgn] = c + up * 0.04 - out * 0.016

    # Y-straps across back
    back = Vector((cx, cy - 0.17, 1.24))
    bp, bn = torso.ray(Vector((cx, -0.7, back.z)), Vector((0, 1, 0)), 1.4)
    for sgn in (1, -1):
        hk = hooks.get(sgn)
        if hk is None:
            continue
        x = hk.x
        pts = [hk + Vector((0, 0.03, 0.0)),
               Vector((x * 0.97, 0.25, 1.15)), Vector((x * 0.93, 0.25, 1.30)),
               Vector((x * 0.95, 0.12, 1.42)), Vector((x * 0.97, 0.0, 1.52)),
               Vector((x * 0.95, -0.15, 1.42)), Vector((x * 0.55, -0.25, 1.33)),
               bp + Vector((math.copysign(0.012, x), 0, 0.006))]
        ps, ns = K.lay(torso, K.resample(pts, 0.012), iters=6)
        v, f = K.strip(ps, ns, 0.025, 0.0035, 0.0065)
        kit.add(v, f, LEATHER, wt)

    # Back ring and strap to belt
    kit.add_bm(K.cylinder(bp + bn * 0.008, bn, 0.014, 0.014, 0.004, 12), STEEL, wt(bp))
    p, n = torso.towards_axis(BELT_Z, math.pi / 2, cx, cy)
    if p is not None:
        ps, ns = K.lay(torso, K.resample([bp, Vector((p.x, p.y - 0.02, top_z + 0.004))], 0.012), iters=3)
        v, f = K.strip(ps, ns, 0.025, 0.0035, 0.0065)
        kit.add(v, f, LEATHER, wt)

    # ---------------------------------------------------------- bread bag + canteen (right hip)
    p, n = torso.towards_axis(BELT_Z, -0.62, cx, cy)
    if p is not None:
        side, up, out = K.frame(n)
        bag_top = BELT_Z + 0.005
        c = Vector((p.x, p.y, bag_top - 0.095)) + out * 0.036
        # bread bag
        kit.add_bm(K.box(c, side, up, out, 0.26, 0.19, 0.055, 0.02, 3),
                   jitter(rng, CANVAS, 0.05), wt(p))
        kit.add_bm(K.box(c + up * 0.03 + out * 0.028, side, up, out, 0.262, 0.13, 0.008, 0.006, 2),
                   jitter(rng, CANVAS, 0.05), wt(p), shade=lambda q: 1.06)
        # straps
        for d in (-0.07, 0.07):
            kit.add_bm(K.box(c + side * d + up * 0.0 + out * 0.033, side, up, out, 0.016, 0.085, 0.003, 0.001),
                       LEATHER, wt(p))
        # canteen hangs on bag's front
        cc = c + out * 0.07 - side * 0.055 - up * 0.01
        kit.add_bm(K.ellipsoid(cc, side, up, out, 0.068, 0.105, 0.038, 18, 12),
                   jitter(rng, FELT, 0.06), wt(p))
        kit.add_bm(K.cylinder(cc + up * 0.105, up, 0.044, 0.04, 0.07, 16),
                   BLACK, wt(p))
        kit.add_bm(K.box(cc + out * 0.036, side, up, out, 0.014, 0.21, 0.004, 0.0015),
                   LEATHER, wt(p))
        kit.add_bm(K.box(cc + out * 0.036 + up * 0.03, side, up, out, 0.15, 0.013, 0.004, 0.0015),
                   LEATHER, wt(p))

    # ---------------------------------------------------------- shovel + bayonet (left hip)
    p, n = torso.towards_axis(BELT_Z, math.pi + 0.42, cx, cy)
    if p is not None:
        side, up, out = K.frame(n)
        c = Vector((p.x, p.y, BELT_Z - 0.075)) + out * 0.02
        # shovel haft
        kit.add_bm(K.box(c, side, up, out, 0.15, 0.18, 0.024, 0.02, 3),
                   jitter(rng, LEATHER, 0.05), wt(p))
        rear = side if side.dot(Vector((0, -1, 0))) > 0 else -side
        hd = (-up * 0.85 + rear * 0.5).normalized()
        h0 = c - up * 0.08 + out * 0.004
        kit.add_bm(K.cylinder(h0 + hd * 0.15, hd, 0.016, 0.017, 0.30, 12),
                   jitter(rng, WOOD, 0.07), wt(p))
        # bayonet sheath
        b0 = c + out * 0.02 - rear * 0.03
        kit.add_bm(K.box(b0 + hd * 0.13, hd.cross(out).normalized(), hd, out, 0.028, 0.27, 0.014, 0.006),
                   BLACK, wt(p))
        kit.add_bm(K.box(b0 - hd * 0.04, hd.cross(out).normalized(), hd, out, 0.026, 0.09, 0.022, 0.006),
                   WOOD, wt(p), shade=lambda q: 0.8)

    # ---------------------------------------------------------- gas mask canister (behind left shoulder)
    p, n = torso.towards_axis(BELT_Z, -math.pi / 2 - 0.25, cx, cy)
    if p is not None:
        side, up, out = K.frame(n)
        ax = (up * math.cos(0.4) + side * math.sin(0.4) * (1 if side.x > 0 else -1)).normalized()
        c = Vector((p.x, p.y, BELT_Z - 0.10)) + out * 0.058
        col = jitter(rng, CANISTER, 0.04)
        kit.add_bm(K.cylinder(c, ax, 0.054, 0.054, 0.25, 20), col, wt(p))
        for d in (-0.075, 0.0, 0.075):
            kit.add_bm(K.cylinder(c + ax * d, ax, 0.0575, 0.0575, 0.008, 20), col, wt(p),
                       shade=lambda q: 0.9)
        kit.add_bm(K.cylinder(c + ax * 0.135, ax, 0.057, 0.055, 0.03, 20), col, wt(p),
                   shade=lambda q: 1.05)

    # ---------------------------------------------------------- tunic: buttons, pockets, insignia
    def btn(p, n, r=0.0095):
        kit.add_bm(K.dome(p + n * 0.003, n, r, 0.0045), jitter(rng, BUTTON, 0.05), wt(p))

    for z in (1.405, 1.27, 1.135, 0.865):
        loc, n = torso.from_front(0.0, z)
        if loc is not None:
            btn(loc, n)

    tone = tunic_rgb

    def pocket(x, z_top, w, h, flap_h):
        # pocket with scalloped flap
        vs, ns, qs, uv = K.patch(torso, x, z_top - 0.005, w, h, nu=10, nv=10)
        pv, pf, _ = K.plate(vs, ns, qs, 0.0035, 0.0035)
        shade = {}
        for i, (u, vv) in enumerate(uv):
            shade[i] = 0.82 if abs(abs(u) - 0.014) < 0.004 else 1.0
        kit.add(pv, pf, tone, wt, shade=lambda q: 1.0)
        # pleat shadows
        for du in (-0.014, 0.014):
            vs2, ns2, qs2, _ = K.patch(torso, x + du, z_top - flap_h, 0.003, h - flap_h, nu=1, nv=6)
            pv2, pf2, _ = K.plate(vs2, ns2, qs2, 0.0039, 0.0005)
            kit.add(pv2, pf2, tuple(c * 0.72 for c in tone), wt)
        half = w / 2

        def scallop(u):
            t = abs(u) / (half + 0.002)
            return 0.013 * max(0.0, 1.0 - t) ** 1.6

        vs, ns, qs, uv = K.patch(torso, x, z_top, w + 0.004, flap_h, nu=12, nv=4, bottom=scallop)
        pv, pf, _ = K.plate(vs, ns, qs, 0.0068, 0.0028)
        kit.add(pv, pf, tone, wt, shade=lambda q: 1.04)
        loc, nv = torso.from_front(x, z_top - flap_h - 0.006)
        if loc is not None:
            btn(loc + nv * 0.004, nv, 0.0085)

    for sgn in (1, -1):
        pocket(sgn * 0.093, 1.335, 0.115, 0.135, 0.05)
        pocket(sgn * 0.118, 0.985, 0.15, 0.17, 0.055)

    # Cyrillic star (soviet signal) over right pocket (+X)
    def star_keep(u, v):
        r = math.hypot(u, v)
        if r < 0.003:
            return True  # center point
        angle = math.atan2(v, u)
        if abs(angle) < math.pi / 5:  # 5-pointed star
            return r < 0.025 * (0.6 + 0.4 * abs(math.sin(angle * 5 / 2)))
        return False

    vs, ns, qs, _ = K.patch(torso, 0.094, 1.395, 0.1, 0.03, nu=40, nv=12, keep=star_keep)
    vs = [p + Vector((0, 0, 0.0)) for p in vs]
    pv, pf, _ = K.plate(vs, ns, qs, 0.0042, 0.001)
    kit.add(pv, pf, WHITE, wt)

    # shoulder straps (white piping)
    for sgn in (1, -1):
        pts = []
        for i in range(10):
            x = sgn * (0.09 + 0.085 * i / 9)
            loc, nv = whole.ray(Vector((x, neck_c.y - 0.005, 1.8)), Vector((0, 0, -1)), 1.0)
            if loc is not None:
                pts.append((loc, nv))
        if len(pts) > 2:
            ps = [q[0] for q in reversed(pts)]
            ns = [q[1] for q in reversed(pts)]
            v, f = K.strip(ps, ns, 0.051, 0.002, 0.0055, taper_end=0.35)
            kit.add(v, f, WHITE, wt)
            v, f = K.strip(ps, ns, 0.045, 0.002, 0.0072, taper_end=0.3)
            kit.add(v, f, tunic_rgb, wt)
            btn(ps[-2] + ns[-2] * 0.0055, ns[-2], 0.007)

    # collar patches (sharovary fabric)
    if collar is not None:
        cs = K.Surface(collar)
        for sgn in (1, -1):
            for dz in (-0.009, 0.009):
                pts = []
                for i in range(6):
                    a = math.pi / 2 + sgn * (0.42 + 0.5 * i / 5)
                    d = Vector((math.cos(a), math.sin(a), 0))
                    loc, nv = cs.ray(Vector((neck_c.x, neck_c.y, 1.48 + dz)) + d * 0.3, -d, 0.4)
                    if loc is not None:
                        pts.append((loc, nv))
                if len(pts) > 1:
                    v, f = K.strip(pts, [n for _, n in pts], 0.0055, 0.0015, 0.0012)
                    kit.add(v, f, GREY, {"neck": 0.6, "chest": 0.4})

    return kit.build("Kit", arm, mat)


# Color constants
BUCKLE = (0.40, 0.41, 0.37)
BUTTON = (0.33, 0.34, 0.30)
CANISTER = (0.35, 0.37, 0.32)