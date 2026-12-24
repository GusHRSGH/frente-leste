"""Shared pieces for the tank scripts (see t34.py for the conventions).

Every tank .glb has: Hull, Turret (origin = turret ring centre), Gun_<id> (origin = trunnions),
Hatch (origin = hinge along X; the game opens it by rotating about X), Wheel, Sprocket,
Idler, optionally Roller, LinkA/LinkB, Opt_* (random stowage) and Var_<tag> (shown only when
the vehicle's "show" list has the tag, e.g. bolted-on armour of one variant).
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(HERE)
import lib  # noqa: E402

GERMAN_GREY = (0.088, 0.094, 0.1)   # Panzergrau, RAL 7021, as it looks outdoors and dusty (linear)
SOVIET_4BO = (0.112, 0.112, 0.051)


def vdef(vid):
    return json.load(open(os.path.join(HERE, "..", "..", "data", "vehicles.json"), encoding="utf-8"))[vid]


def add(a, b, k=1.0):
    return tuple(a[i] + b[i] * k for i in range(3))


class Mats:
    def __init__(self, paint_col, seed, chips=0.012):
        self.paint = lib.mat_plain("Paint", paint_col, 0.85)
        self.cast = lib.mat_plain("Cast", paint_col, 0.85)   # same paint over rough cast armour
        self.steel = lib.mat_metal("Steel", (0.07, 0.068, 0.062), 0.6, 0.7)
        self.track = lib.mat_metal("Track", (0.06, 0.055, 0.05), 0.75, 0.35)
        self.rubber = lib.mat_plain("Rubber", (0.025, 0.025, 0.025), 0.92)
        self.black = lib.mat_plain("Black", (0.015, 0.015, 0.015), 0.95)
        self.glass = lib.mat_metal("Glass", (0.1, 0.11, 0.112), 0.15, 0.3)
        self.canvas = lib.mat_plain("Canvas", (0.115, 0.105, 0.066), 0.95)
        self.wood = lib.mat_plain("Wood", (0.1, 0.073, 0.045), 0.85)
        self.strap = lib.mat_plain("Strap", (0.04, 0.025, 0.012), 0.8)
        self.jerry = lib.mat_plain("Jerrycan", (0.045, 0.05, 0.04), 0.7)


# ---------------------------------------------------------------- running gear

def _lobj(part, angle=40.0):
    return part.finish(angle)


def cut(ob, cutter):
    """Boolean difference, applied."""
    import bpy
    mod = ob.modifiers.new("cut", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = cutter
    ob.modifiers.move(len(ob.modifiers) - 1, 0)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="cut")
    bpy.data.objects.remove(cutter, do_unlink=True)


def join(name, obs):
    import bpy
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    obs[0].name = name
    obs[0].data.name = name
    return obs[0]


def ring_holes(m, n, at, rad, x0, x1, phase=0.5, seg=12):
    c = lib.Part("cutter")
    for k in range(n):
        a = math.tau * (k + phase) / n
        lib.tube(c, (x0, math.cos(a) * at, math.sin(a) * at), (x1, math.cos(a) * at, math.sin(a) * at), rad, m.paint, seg=seg)
    return c.finish(40.0)


def road_wheel(m, r, tyre_w=0.11, gap=0.06, holes=0, hole_r=0.09, hole_at=0.62, ribs=0, hub=0.27, hub_out=1.15,
               nuts=6, rim_nuts=0, rubber=True, dish=0.15, name="Wheel"):
    """A dual road wheel on the X axis (two discs either side of the guide-horn gap): a tyre on a
    flanged rim, a dished disc (with lightening holes or pressed ribs) and a bolted hub cap."""
    half = gap / 2 + tyre_w / 2
    done = []
    for o in (-1, 1):
        ox = o * half
        tw = tyre_w / 2
        w = lib.Part("disc")
        rt = min(0.075, r * 0.19) if rubber else 0.035
        rim = r - rt
        tm = m.rubber if rubber else m.steel
        t = lib.Part("tyre")
        lib.lathe(t, [(rim - 0.004, ox - tw * 0.92), (rim + rt * 0.45, ox - tw), (r - 0.012, ox - tw * 0.94), (r, ox - tw * 0.7),
                      (r, ox + tw * 0.7), (r - 0.012, ox + tw * 0.94), (rim + rt * 0.45, ox + tw), (rim - 0.004, ox + tw * 0.92),
                      (rim - 0.004, ox - tw * 0.92)], (0, 0, 0), tm, seg=36)
        done.append(t.finish(35.0))
        hr = r * hub
        lib.lathe(w, [(0.0, ox + o * tw * 0.8), (hr, ox + o * tw * 0.8), (hr * 1.25, ox + o * tw * (dish + 0.2)),
                      (rim * 0.88, ox + o * tw * dish), (rim * 0.93, ox + o * tw * 0.86), (rim, ox + o * tw * 0.86),
                      (rim, ox - o * tw * 0.86), (rim * 0.93, ox - o * tw * 0.86), (rim * 0.88, ox + o * tw * (dish - 0.4)),
                      (hr * 1.25, ox + o * tw * (dish - 0.3)), (hr, ox - o * tw), (0.0, ox - o * tw)], (0, 0, 0), m.paint, seg=36)
        d = w.finish(35.0)
        if holes:
            cut(d, ring_holes(m, holes, r * hole_at, r * hole_r, ox - tw * 1.2, ox + tw * 1.2))
        done.append(d)
        x = lib.Part("bits")
        for k in range(ribs):
            a = math.tau * k / ribs
            u, v = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
            q = []
            for rr, hh in ((hr * 1.1, 0.62), (rim * 0.9, 0.42)):
                for sd in (-1, 1):
                    for dx, wd in ((dish - 0.05, 0.02), (hh, 0.008)):
                        q.append((ox + o * tw * dx, u[0] * rr + v[0] * sd * wd, u[1] * rr + v[1] * sd * wd))
            lib.hull(x, q, m.paint)
        lib.lathe(x, [(hr * 0.72, ox + o * tw * 0.75), (hr * 0.7, ox + o * tw * hub_out), (hr * 0.5, ox + o * tw * (hub_out + 0.14)),
                      (0.0, ox + o * tw * (hub_out + 0.14))], (0, 0, 0), m.cast, seg=20)
        for k in range(nuts):
            a = math.tau * k / nuts
            y, z = math.cos(a) * hr * 0.86, math.sin(a) * hr * 0.86
            lib.tube(x, (ox + o * tw * 0.7, y, z), (ox + o * (tw * 0.8 + 0.012), y, z), 0.011, m.steel, seg=6)
        for k in range(rim_nuts):
            a = math.tau * (k + 0.5) / rim_nuts
            y, z = math.cos(a) * rim * 0.8, math.sin(a) * rim * 0.8
            lib.tube(x, (ox + o * tw * (dish - 0.1), y, z), (ox + o * (tw * dish + 0.012), y, z), 0.011, m.paint, seg=6)
        done.append(x.finish(35.0))
    ax = lib.Part("axle")
    lib.tube(ax, (-half, 0, 0), (half, 0, 0), r * 0.2, m.steel, seg=12)
    done.append(ax.finish(40.0))
    return join(name, done)


def sprocket(m, r, width, teeth=18, rollers=0, holes=8, hole_r=0.1, hub=0.34, hub_out=0.06):
    """Toothed drive sprocket (German, T-26, KV) or, with rollers > 0, the Christie roller type."""
    done = []
    for o in (-1, 1):
        ox = o * width / 2
        s = lib.Part("disc")
        lib.lathe(s, [(0.0, ox + o * 0.03), (r * hub, ox + o * 0.03), (r * (hub + 0.06), ox + o * 0.012), (r * 0.78, ox + o * 0.012),
                      (r * 0.8, ox + o * 0.024), (r * 0.9, ox + o * 0.02), (r * 0.9, ox - o * 0.02), (r * 0.78, ox - o * 0.012),
                      (0.0, ox - o * 0.012)], (0, 0, 0), m.paint, seg=36)
        d = s.finish(35.0)
        if holes:
            cut(d, ring_holes(m, holes, r * 0.6, r * hole_r, ox - 0.05, ox + 0.05))
        done.append(d)
        x = lib.Part("bits")
        for k in range(teeth):
            a = math.tau * k / teeth
            c = (ox, math.cos(a) * r * 0.93, math.sin(a) * r * 0.93)
            lib.hull(x, [(c[0] + dx, c[1] + math.cos(a) * dr + math.sin(a) * dt, c[2] + math.sin(a) * dr - math.cos(a) * dt)
                         for dx in (-0.014, 0.014) for dr in (-0.05, 0.05) for dt in ((-0.03, 0.03) if dr < 0 else (-0.011, 0.011))],
                     m.steel)
        lib.lathe(x, [(r * hub * 0.8, ox + o * 0.028), (r * hub * 0.76, ox + o * hub_out), (r * hub * 0.4, ox + o * (hub_out + 0.02)),
                      (0.0, ox + o * (hub_out + 0.02))], (0, 0, 0), m.cast, seg=20)
        for k in range(10):
            a = math.tau * k / 10
            for rr, h in ((r * hub * 0.9, 0.04), (r * 0.85, 0.032)):
                lib.tube(x, (ox + o * 0.01, math.cos(a) * rr, math.sin(a) * rr), (ox + o * h, math.cos(a) * rr, math.sin(a) * rr),
                         0.01, m.steel, seg=6)
        done.append(x.finish(35.0))
    s = lib.Part("mid")
    for k in range(rollers):
        a = math.tau * (k + 0.5) / rollers
        y, z = math.cos(a) * (r - 0.05), math.sin(a) * (r - 0.05)
        lib.tube(s, (-width / 2, y, z), (width / 2, y, z), 0.045, m.steel, seg=10)
    lib.tube(s, (-width / 2, 0, 0), (width / 2, 0, 0), r * 0.42, m.steel, seg=20)
    done.append(s.finish(40.0))
    return join("Sprocket", done)


def idler(m, r, width, spokes=6, open_=False, rim_w=0.03, rubber=False):
    """Idler wheel: open spokes (Panzer III, IV) or a dished disc with holes."""
    done = []
    for o in (-1, 1):
        ox = o * width / 2
        i = lib.Part("rim")
        tm = m.rubber if rubber else m.steel
        lib.lathe(i, [(r - 0.045, ox - rim_w), (r - 0.006, ox - rim_w * 1.1), (r, ox - rim_w * 0.8), (r, ox + rim_w * 0.8),
                      (r - 0.006, ox + rim_w * 1.1), (r - 0.045, ox + rim_w), (r - 0.045, ox - rim_w)], (0, 0, 0), tm, seg=36)
        lib.lathe(i, [(0.0, ox + o * rim_w * 1.6), (r * 0.17, ox + o * rim_w * 1.6), (r * 0.2, ox + o * rim_w * 1.2),
                      (r * 0.3, ox + o * rim_w), (r * 0.3, ox - o * rim_w), (0.0, ox - o * rim_w)], (0, 0, 0), m.cast, seg=20)
        if open_:
            for k in range(spokes):
                a = math.tau * k / spokes
                lib.tube(i, (ox, math.cos(a) * r * 0.22, math.sin(a) * r * 0.22), (ox, math.cos(a) * (r - 0.03), math.sin(a) * (r - 0.03)),
                         r * 0.075, m.paint, r * 0.06, seg=10, caps=False)
            done.append(i.finish(35.0))
        else:
            done.append(i.finish(35.0))
            d = lib.Part("disc")
            lib.lathe(d, [(0.0, ox + o * 0.018), (r * 0.35, ox + o * 0.014), (r * 0.8, ox), (r - 0.045, ox + o * rim_w * 0.7),
                          (r - 0.045, ox - o * rim_w * 0.7), (r * 0.8, ox - o * 0.016), (0.0, ox - o * 0.012)], (0, 0, 0), m.paint, seg=36)
            db = d.finish(35.0)
            if spokes:
                cut(db, ring_holes(m, spokes, r * 0.58, r * 0.13, ox - 0.05, ox + 0.05))
            done.append(db)
    ax = lib.Part("axle")
    lib.tube(ax, (-width / 2 - 0.05, 0, 0), (width / 2 + 0.05, 0, 0), r * 0.16, m.steel, seg=12)
    done.append(ax.finish(40.0))
    return join("Idler", done)


def roller(m, r, width):
    ro = lib.Part("Roller")
    for o in (-1, 1):
        ox, w = o * width * 0.28, width * 0.2
        lib.lathe(ro, [(0.0, ox - w), (r * 0.72, ox - w), (r * 0.98, ox - w), (r, ox - w * 0.8), (r, ox + w * 0.8), (r * 0.98, ox + w),
                       (r * 0.72, ox + w), (0.0, ox + w)], (0, 0, 0), m.rubber, seg=20)
        lib.lathe(ro, [(0.0, ox + o * (w + 0.02)), (r * 0.4, ox + o * (w + 0.018)), (r * 0.66, ox + o * (w + 0.004)), (r * 0.66, ox)],
                  (0, 0, 0), m.paint, seg=16)
    lib.tube(ro, (-width / 2, 0, 0), (width / 2, 0, 0), r * 0.35, m.steel, seg=10)
    ro.finish(35.0)


def links(m, g, horn="alt", grousers=2):
    """Two link meshes, +Y towards the wheels. horn: 'alt' (every other link, Christie
    and T-34), 'centre' (every link, one central horn), 'twin' (two horns per link), 'none'."""
    pitch, tw, t = g["pitch"], g["track_w"], g["link_t"]
    for name in ("LinkA", "LinkB"):
        lk = lib.Part(name)
        L = pitch * 0.92
        # Two pads joined by a web, the hinge lugs of one link sitting between those of the next.
        lib.box(lk, (0.0, 0.0, 0.0), (tw * 0.98, t * 0.34, L * 0.8), m.track)
        for sx in (-1, 1):
            lib.box(lk, (sx * tw * 0.31, 0.0, 0.0), (tw * 0.36, t * 0.62, L * 0.84), m.track)
        nl = 5 if tw > 0.35 else 3
        for k in range(nl):
            x = tw * 0.94 * ((k + 0.5) / nl - 0.5)
            lib.tube(lk, (x - tw * 0.42 / nl, 0.0, (L / 2) * (1 if k % 2 else -1)), (x + tw * 0.42 / nl, 0.0, (L / 2) * (1 if k % 2 else -1)),
                     t * 0.33, m.track, seg=8)
        for k in range(grousers):
            zz = (k + 0.5) / grousers * L - L / 2
            zw = min(0.03, L * 0.25)
            lib.hull(lk, [(sx * tw * 0.485, -t * 0.25, zz + sz * zw * 0.75) for sx in (-1, 1) for sz in (-1, 1)]
                     + [(sx * tw * 0.47, -t * 0.62, zz + sz * zw * 0.4) for sx in (-1, 1) for sz in (-1, 1)], m.track)
        for sx in (-1, 1):
            lib.tube(lk, (sx * tw * 0.5, 0.0, L / 2), (sx * tw * 0.485, 0.0, L / 2), t * 0.2, m.steel, seg=6)
        has = (horn == "alt" and name == "LinkA") or horn in ("centre", "twin")
        if has:
            hh = max(0.06, t * 1.8)
            xs = (0.0,) if horn != "twin" else (-0.04, 0.04)
            for x in xs:
                lib.hull(lk, [(x + sx * 0.022, t * 0.25, sz * L * 0.35) for sx in (-1, 1) for sz in (-1, 1)]
                         + [(x + sx * 0.016, t * 0.25 + hh, sz * L * 0.15) for sx in (-1, 1) for sz in (-1, 1)], m.track)
        lk.finish(35.0)


def gear(m, g, wheel_kw=None, sprocket_kw=None, idler_kw=None, horn="alt"):
    road_wheel(m, g["wheel_r"], **(wheel_kw or {}))
    sprocket(m, g["sprocket"][2], g["track_w"] * 0.55, **(sprocket_kw or {}))
    idler(m, g["idler"][2], g["track_w"] * 0.55, **(idler_kw or {}))
    if g.get("rollers"):
        roller(m, g["rollers"][0][2], g["track_w"] * 0.6)
    links(m, g, horn)


# ---------------------------------------------------------------- details

def outline(half, r=0.0, n=4):
    """A closed plan outline from its right half [(x, z), ...] (front to rear), corners rounded by r."""
    pts = list(half) + [(-x, z) for x, z in reversed(half)]
    if r <= 0.0:
        return pts
    out = []
    for i, p in enumerate(pts):
        a, b = pts[i - 1], pts[(i + 1) % len(pts)]
        la, lb = math.dist(p, a), math.dist(p, b)
        k = min(r, la * 0.45, lb * 0.45)
        pa = (p[0] + (a[0] - p[0]) / la * k, p[1] + (a[1] - p[1]) / la * k)
        pb = (p[0] + (b[0] - p[0]) / lb * k, p[1] + (b[1] - p[1]) / lb * k)
        for j in range(n + 1):
            t = j / n
            out.append(tuple(pa[c] * (1 - t) ** 2 + 2 * p[c] * t * (1 - t) + pb[c] * t * t for c in range(2)))
    return out


def shell(part, tp, levels, mat, lip=0.018):
    """Bent-plate armour: a solid through the same plan outline at several heights
    [(y, [(x, z), ...]), ...], bottom to top, with the roof edge eased by lip."""
    y1, top = levels[-1]
    cx, cz = sum(p[0] for p in top) / len(top), sum(p[1] for p in top) / len(top)

    def shrink(p, d):
        ln = math.hypot(p[0] - cx, p[1] - cz)
        return (p[0] - (p[0] - cx) / ln * d, p[1] - (p[1] - cz) / ln * d)
    lv = list(levels[:-1]) + [(y1 - lip, top), (y1, [shrink(p, lip) for p in top])]
    rings = [[part.bm.verts.new(lib.P(tp[0] + x, tp[1] + y, tp[2] + z)) for x, z in ps] for y, ps in lv]
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            part.face([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]], mat)
    part.face(list(reversed(rings[0])), mat)
    part.face(rings[-1], mat)


def seam(part, m, a, b, r=0.009):
    """A weld bead between two plates."""
    lib.tube(part, a, b, r, m.cast, seg=6, caps=False)


def fender(part, m, s, x0, x1, y, z0, z1, front=0.42, rear=0.3, step=0.85):
    """Sheet-metal track guard on side s: a flat run with a rolled lip and pressed ribs, curving down at both ends."""
    cx, w = s * (x0 + x1) / 2, x1 - x0
    lib.box(part, (cx, y, (z0 + z1) / 2), (w, 0.012, z1 - z0), m.paint)
    lib.box(part, (s * (x1 - 0.004), y - 0.018, (z0 + z1) / 2), (0.01, 0.045, z1 - z0), m.paint)
    k = int((z1 - z0) / step)
    for i in range(k + 1):
        z = z0 + (z1 - z0) * i / max(1, k)
        lib.box(part, (cx, y + 0.008, z), (w, 0.012, 0.028), m.paint)
        lib.hull(part, [(s * x1, y - 0.006, z + d) for d in (-0.006, 0.006)] + [(s * (x0 - 0.02), y - 0.006, z + d) for d in (-0.006, 0.006)]
                 + [(s * (x0 - 0.02), y - 0.13, z + d) for d in (-0.006, 0.006)], m.paint)
    for z, d, ln in ((z0, -1, front), (z1, 1, rear)):
        if ln <= 0.0:
            continue
        rr = ln / math.sin(math.radians(62))
        pts = [(y - rr * (1 - math.cos(a)), z + d * rr * math.sin(a)) for a in [math.radians(62) * j / 5 for j in range(6)]]
        for (ya, za), (yb, zb) in zip(pts, pts[1:]):
            lib.hull(part, [(s * x, yy + o, zz) for x in (x0, x1) for yy, zz in ((ya, za), (yb, zb)) for o in (-0.007, 0.006)], m.paint)
            lib.hull(part, [(s * x, yy + o, zz) for x in (x1 - 0.01, x1) for yy, zz in ((ya, za), (yb, zb)) for o in (-0.04, 0.006)], m.paint)


def visor(part, m, c, w=0.36, h=0.17):
    """A driver's armoured visor on a front plate: frame, two thick flaps and the slit between them."""
    lib.box(part, add(c, (0, 0, 0.0)), (w * 1.12, h * 1.2, 0.03), m.paint)
    lib.hull(part, [add(c, (sx * w / 2 * k, yy, zz)) for sx in (-1, 1) for yy, zz, k in
                    ((h * 0.56, -0.01, 1), (h * 0.5, -0.055, 0.94), (h * 0.08, -0.06, 0.94), (h * 0.06, -0.01, 1))], m.cast)
    lib.hull(part, [add(c, (sx * w / 2 * k, yy, zz)) for sx in (-1, 1) for yy, zz, k in
                    ((-h * 0.05, -0.01, 1), (-h * 0.07, -0.05, 0.94), (-h * 0.5, -0.045, 0.94), (-h * 0.56, -0.01, 1))], m.cast)
    lib.box(part, add(c, (0, 0, -0.02)), (w * 0.8, h * 0.12, 0.02), m.black)
    for sx in (-1, 1):
        lib.tube(part, add(c, (sx * w * 0.5, h * 0.62, -0.02)), add(c, (sx * w * 0.28, h * 0.62, -0.02)), 0.014, m.steel, seg=8)


def side_visor(part, m, c, s, w=0.24, h=0.12):
    """The same on a side plate facing +-X."""
    lib.box(part, c, (0.03, h * 1.25, w * 1.15), m.paint)
    lib.hull(part, [add(c, (s * dx, sy * h / 2 * k, sz * w / 2 * k)) for dx, k in ((0.012, 1.0), (0.045, 0.86)) for sy in (-1, 1) for sz in (-1, 1)], m.cast)
    lib.box(part, add(c, (s * 0.046, 0, 0)), (0.006, 0.018, w * 0.6), m.black)


def ball_mg(part, m, c, r=0.11, length=0.35, dirv=(0.0, 0.0, -1.0)):
    """Hull or turret machine gun: armoured collar, ball and the finned barrel jacket."""
    f = 1 if dirv[2] < 0 else -1
    lib.tube(part, add(c, (0, 0, 0.06 * f)), add(c, (0, 0, -0.02 * f)), r * 1.32, m.cast, r * 1.18, seg=24)
    lib.lathe(part, [(math.sin(math.pi * k / 8) * r, -math.cos(math.pi * k / 8) * r) for k in range(9)], add(c, (0, 0, -0.03 * f)), m.cast, seg=18)
    mz = add(c, dirv, r * 1.0)
    lib.tube(part, mz, add(mz, dirv, length * 0.8), 0.021, m.steel, seg=10)
    lib.tube(part, add(mz, dirv, length * 0.78), add(mz, dirv, length), 0.012, m.steel, seg=8)
    lib.tube(part, add(mz, dirv, length * 0.8), add(mz, dirv, length * 0.88), 0.025, m.steel, 0.018, seg=10)


def cupola(part, m, tp, c, r, h, slits=5, base=0.3):
    """German commander's cupola: a cast drum with armoured vision blocks round it."""
    lib.lathe_y(part, [(0.0, -base), (r * 1.02, -base), (r * 1.02, h * 0.3), (r * 0.97, h * 0.4), (r * 0.97, h * 0.86), (r * 0.9, h), (0.0, h)],
                add(tp, c), m.cast, seg=36)
    for k in range(slits):
        a = -math.pi / 2 + (k - (slits - 1) / 2) * math.tau / slits
        n, u = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
        for dy0, dy1, out in ((0.62, 0.8, 0.05), (0.3, 0.48, 0.055)):
            lib.hull(part, [(tp[0] + c[0] + n[0] * rr + u[0] * w, tp[1] + c[1] + h * y, tp[2] + c[2] + n[1] * rr + u[1] * w)
                            for y in (dy0, dy1) for rr, w0 in ((r * 0.9, 0.085), (r + out, 0.065)) for w in (-w0, w0)], m.cast)
        lib.hull(part, [(tp[0] + c[0] + n[0] * rr + u[0] * w, tp[1] + c[1] + h * y, tp[2] + c[2] + n[1] * rr + u[1] * w)
                        for y in (0.48, 0.62) for rr in (r * 0.9, r + 0.012) for w in (-0.055, 0.055)], m.black)


def rivets(part, m, a, b, n, r=0.012, normal=(1, 0, 0)):
    """A row of domed rivet heads from a to b, standing out along normal."""
    for k in range(n):
        t = k / max(1, n - 1)
        p = tuple(a[i] + (b[i] - a[i]) * t for i in range(3))
        lib.tube(part, add(p, normal, -0.002), add(p, normal, 0.011), r * 1.1, m.paint, r * 0.55, seg=8)


def jerrycan(part, m, c):
    """20 l Wehrmacht can: rounded shoulders, pressed cross on the sides, three handles."""
    x, y, z = c
    lib.loft(part, [(z + dz, lib.section(x, y + 0.17 - dy, y - 0.17 + dy, 0.082 - dy, n=16, sq=0.9))
                    for dz, dy in ((-0.12, 0.02), (-0.105, 0.0), (0.105, 0.0), (0.12, 0.02))], m.jerry)
    for s in (-1, 1):
        for sg in (-1, 1):
            lib.path_tube(part, [(x + s * 0.082, y - 0.11, z - sg * 0.075), (x + s * 0.082, y + 0.11, z + sg * 0.075)], 0.007, m.jerry, seg=6)
    for dx in (-0.05, 0.0, 0.05):
        lib.path_tube(part, [(x + dx, y + 0.165, z - 0.02), (x + dx, y + 0.2, z - 0.005), (x + dx, y + 0.2, z + 0.075), (x + dx, y + 0.165, z + 0.09)],
                      0.009, m.jerry, seg=6)
    lib.tube(part, (x, y + 0.15, z - 0.075), (x, y + 0.2, z - 0.1), 0.03, m.jerry, seg=10)


def handle(part, m, a, b, r=0.016):
    lib.tube(part, a, b, r, m.wood, seg=8)


def clamps(part, m, pts, w=0.07):
    for p in pts:
        lib.box(part, p, (w, 0.035, 0.03), m.steel)


def tools_on_fender(part, m, x, y, z0, side):
    """Shovel, axe and sledge clamped on a fender, and the starting crank."""
    handle(part, m, (x - side * 0.03, y + 0.03, z0 - 0.35), (x - side * 0.03, y + 0.03, z0 + 0.45), 0.017)
    lib.hull(part, [(x - side * 0.03 + dx, y + 0.03 + dy, z0 - 0.35 + dz) for dx, dy, dz in
                    ((-0.045, 0, 0.05), (0.045, 0, 0.05), (-0.095, 0.012, -0.03), (0.095, 0.012, -0.03), (-0.09, 0.0, -0.2), (0.09, 0.0, -0.2),
                     (0, -0.012, -0.27), (0, 0.022, -0.1))], m.steel)
    lib.tube(part, (x - side * 0.08, y + 0.03, z0 + 0.45), (x + side * 0.02, y + 0.03, z0 + 0.45), 0.016, m.wood, seg=8)
    handle(part, m, (x + side * 0.075, y + 0.03, z0 - 0.3), (x + side * 0.075, y + 0.03, z0 + 0.4), 0.015)
    lib.hull(part, [(x + side * 0.075 + dx, y + 0.03 + dy, z0 + 0.38 + dz) for dx, dy, dz in
                    ((-0.03, -0.02, -0.02), (-0.03, 0.02, -0.02), (-0.03, -0.02, 0.03), (-0.03, 0.02, 0.03), (0.09, 0.0, -0.06), (0.09, 0.0, 0.07))], m.steel)
    lib.path_tube(part, [(x, y + 0.03, z0 + 0.62), (x, y + 0.03, z0 + 1.1), (x + side * 0.08, y + 0.03, z0 + 1.1), (x + side * 0.08, y + 0.03, z0 + 1.25)],
                  0.014, m.steel, seg=8)
    clamps(part, m, [(x - side * 0.03, y + 0.03, z0 + 0.25), (x + side * 0.075, y + 0.03, z0 + 0.05), (x, y + 0.03, z0 + 0.75), (x - side * 0.03, y + 0.03, z0 - 0.05)])


def crate(part, m, c, size):
    """A plank box with battens and rope handles."""
    x, y, z = c
    w, h, d = size
    n = 3
    for k in range(n):
        yy = y - h / 2 + h * (k + 0.5) / n
        lib.box(part, (x, yy, z), (w, h / n * 0.95, d), m.wood)
    for k in range(3):
        lib.box(part, (x, y + h / 2 + 0.008, z + d * ((k + 0.5) / 3 - 0.5)), (w * 1.01, 0.018, d / 3 * 0.95), m.wood)
    for sx in (-1, 1):
        lib.box(part, (x + sx * w * 0.36, y, z), (0.05, h * 1.02, d + 0.03), m.wood)
        lib.path_tube(part, [(x + sx * w / 2, y + 0.03, z - 0.06), (x + sx * (w / 2 + 0.03), y - 0.01, z), (x + sx * w / 2, y + 0.03, z + 0.06)], 0.009, m.canvas, seg=6)


def bag(part, m, c, size, yaw=0.0):
    """A stuffed sack or bedroll, sagging under its own weight."""
    cs, sn = math.cos(yaw), math.sin(yaw)
    rings = []
    for k in range(7):
        t = k / 6 * 2 - 1
        f = (1 - abs(t) ** 3.2) ** 0.5 if abs(t) < 1 else 0.0
        f = max(0.22, f)
        rings.append((t, f))
    n = 12
    vs = []
    for t, f in rings:
        ring = []
        for j in range(n):
            a = math.tau * j / n
            lx, ly = t * size[0] / 2, math.sin(a) * size[1] / 2 * f
            lz = math.cos(a) * size[2] / 2 * f * (1.0 + 0.12 * math.sin(3 * a + t * 4))
            ly = max(ly, -size[1] * 0.36)
            ring.append(part.bm.verts.new(lib.P(c[0] + lx * cs - lz * sn, c[1] + ly, c[2] + lx * sn + lz * cs)))
        vs.append(ring)
    for a, b in zip(vs, vs[1:]):
        for j in range(n):
            part.face([a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]], m.canvas)
    part.face(list(reversed(vs[0])), m.canvas)
    part.face(vs[-1], m.canvas)


def bedroll(part, m, c, length, r):
    """A rolled tarpaulin across the deck, strapped down."""
    n = 9
    rings = []
    for k in range(n):
        t = k / (n - 1)
        rr = r * (1.0 + 0.07 * math.sin(k * 2.3))
        rings.append((rr, (t - 0.5) * length))
    prof = [(0.0, rings[0][1] + 0.03)] + [(rings[0][0] * 0.55, rings[0][1] + 0.02)] + [(rings[0][0] * 0.93, rings[0][1])] + rings[1:-1] \
        + [(rings[-1][0] * 0.93, rings[-1][1]), (rings[-1][0] * 0.55, rings[-1][1] - 0.02), (0.0, rings[-1][1] - 0.03)]
    lib.lathe(part, prof, c, m.canvas, seg=18)
    for x in (-length * 0.28, length * 0.28):
        lib.lathe(part, [(r * 1.09, x - 0.02), (r * 1.11, x - 0.015), (r * 1.11, x + 0.015), (r * 1.09, x + 0.02)], c, m.strap, seg=18)


def stowage(m, deck_y, deck_z, half_w, german, rear=None):
    """Opt_* pieces: what crews piled on the engine deck. `rear` is where the deck ends, so nothing hangs in the air."""
    last = deck_z + 0.75 if rear is None else min(deck_z + 0.75, rear - 0.14)
    tarp = lib.Part("Opt_tarp")
    bedroll(tarp, m, (0.0, deck_y + 0.12, min(deck_z + 0.3, last - 0.24)), half_w * 1.5, 0.12)
    tarp.finish(50.0)
    cr = lib.Part("Opt_crate")
    crate(cr, m, (half_w * 0.45, deck_y + 0.11, deck_z - 0.35), (0.5, 0.2, 0.32))
    cr.finish(40.0)
    bags = lib.Part("Opt_bags")
    bag(bags, m, (-half_w * 0.5, deck_y + 0.09, deck_z - 0.3), (0.5, 0.24, 0.3), 0.3)
    bag(bags, m, (-half_w * 0.12, deck_y + 0.08, deck_z - 0.12), (0.42, 0.2, 0.26), -0.6)
    bags.finish(60.0)
    if german:
        cans = lib.Part("Opt_jerrycans")
        for k in range(3):
            jerrycan(cans, m, (-half_w * 0.6 + k * 0.19, deck_y + 0.17, last))
        lib.path_tube(cans, [(-half_w * 0.6 - 0.11, deck_y + 0.12, last - 0.13), (-half_w * 0.6 + 0.49, deck_y + 0.12, last - 0.13),
                             (-half_w * 0.6 + 0.49, deck_y + 0.12, last + 0.13), (-half_w * 0.6 - 0.11, deck_y + 0.12, last + 0.13),
                             (-half_w * 0.6 - 0.11, deck_y + 0.12, last - 0.13)], 0.01, m.steel, seg=6)
        cans.finish(40.0)
    else:
        lg = lib.Part("Opt_log")
        log(lg, m, (0.0, deck_y + 0.1, last), half_w * 2.1, 0.085)
        lg.finish(50.0)


def log(part, m, c, length, r):
    """The unditching log, a little crooked, held by two straps."""
    pts = [(math.sin(k * 1.7) * 0.012, math.cos(k * 2.1) * 0.01) for k in range(6)]
    for k in range(5):
        a = (c[0] + (k / 5 - 0.5) * length, c[1] + pts[k][0], c[2] + pts[k][1])
        b = (c[0] + ((k + 1) / 5 - 0.5) * length, c[1] + pts[k + 1][0], c[2] + pts[k + 1][1])
        lib.tube(part, a, b, r * (1.0 - 0.03 * k), m.wood, r * (0.97 - 0.03 * k), seg=12, caps=k in (0, 4))
    for x in (-length * 0.3, length * 0.3):
        lib.lathe(part, [(r * 1.05, x - 0.018), (r * 1.08, x - 0.014), (r * 1.08, x + 0.014), (r * 1.05, x + 0.018)], c, m.steel, seg=14)


def headlight(part, m, c, r=0.09, depth=0.14):
    """A Bosch-type headlight pointing forward (-Z): bowl, rim, lens and a bent bracket."""
    lib.tube(part, add(c, (0, 0, depth * 0.55)), add(c, (0, 0, depth * 0.3)), r * 0.45, m.paint, r * 0.82, seg=20)
    lib.tube(part, add(c, (0, 0, depth * 0.3)), add(c, (0, 0, -depth * 0.35)), r * 0.82, m.paint, r, seg=20)
    lib.tube(part, add(c, (0, 0, -depth * 0.35)), add(c, (0, 0, -depth * 0.5)), r * 1.07, m.paint, r * 1.04, seg=20)
    lib.tube(part, add(c, (0, 0, -depth * 0.5)), add(c, (0, 0, -depth * 0.5 - 0.012)), r * 0.92, m.glass, r * 0.6, seg=20)
    lib.path_tube(part, [add(c, (0, -r * 0.8, 0)), add(c, (0, -r - 0.08, 0.02)), add(c, (0, -r - 0.16, 0.08))], 0.016, m.steel, seg=8)


def notek(part, m, c):
    """The blackout driving light: a small hooded lamp on a stalk."""
    lib.loft(part, [(c[2] + z, lib.section(c[0], c[1] + h, c[1] - 0.03, w, n=14, sq=0.35)) for z, h, w in
                    ((0.07, 0.01, 0.02), (0.04, 0.045, 0.055), (-0.03, 0.055, 0.07), (-0.08, 0.05, 0.075))], m.paint)
    lib.box(part, add(c, (0, 0.0, -0.081)), (0.09, 0.02, 0.006), m.glass)
    lib.tube(part, add(c, (0, -0.02, 0)), add(c, (0, -0.12, 0)), 0.012, m.steel, seg=8)


def jack(part, m, c):
    """The screw jack lying in its clamps along the fender."""
    y = c[1] - 0.12
    lib.tube(part, (c[0], y, c[2] - 0.22), (c[0], y, c[2] + 0.14), 0.06, m.paint, 0.05, seg=16)
    lib.tube(part, (c[0], y, c[2] + 0.14), (c[0], y, c[2] + 0.26), 0.026, m.steel, seg=10)
    lib.box(part, (c[0], y, c[2] - 0.235), (0.15, 0.13, 0.03), m.paint)
    lib.box(part, (c[0], y, c[2] + 0.27), (0.08, 0.07, 0.025), m.steel)
    for z in (-0.12, 0.08):
        lib.box(part, (c[0], y - 0.005, c[2] + z), (0.135, 0.13, 0.025), m.steel)


def extinguisher(part, m, c, along=(0, 0, 1)):
    lib.tube(part, add(c, along, -0.2), add(c, along, 0.17), 0.052, m.paint, seg=16)
    lib.tube(part, add(c, along, 0.17), add(c, along, 0.21), 0.052, m.paint, 0.025, seg=16)
    lib.tube(part, add(c, along, 0.21), add(c, along, 0.27), 0.02, m.steel, seg=8)
    for z in (-0.1, 0.09):
        lib.box(part, add(c, along, z), (0.115, 0.115, 0.022), m.steel)


def tow_cable(part, m, a, b, r=0.016):
    """Steel rope along a hull side, sagging between its clips, with spliced eyes."""
    n = 10
    pts = []
    for k in range(n + 1):
        t = k / n
        p = [a[i] + (b[i] - a[i]) * t for i in range(3)]
        p[1] -= 0.045 * abs(math.sin(t * math.pi * 3))
        pts.append(tuple(p))
    lib.path_tube(part, pts, r, m.steel, seg=8)
    for t in (0, 1, 2, 3):
        p = [a[i] + (b[i] - a[i]) * t / 3 for i in range(3)]
        lib.box(part, tuple(p), (0.045, 0.05, 0.03), m.paint)
    for e, d in ((a, -1), (b, 1)):
        z = 1 if abs(b[2] - a[2]) > abs(b[0] - a[0]) else 0
        ring = []
        for k in range(9):
            an = math.tau * k / 8
            ring.append(add(e, (0, math.sin(an) * r * 2.4, d * (r * 3.2 - math.cos(an) * r * 3.2))))
        lib.path_tube(part, ring, r * 0.95, m.steel, seg=6)


def antenna(part, m, base, h=2.0):
    lib.tube(part, base, add(base, (0, 0.12, 0)), 0.035, m.steel, seg=8)
    lib.tube(part, add(base, (0, 0.12, 0)), add(base, (0, h, 0)), 0.008, m.steel, 0.004, seg=5)


def shackle(part, m, c, axis_z=True):
    """Tow bracket: two cheeks welded on the hull end plate, a pin and the hanging shackle."""
    f = -1 if c[2] < 0 else 1
    for dx in (-0.045, 0.045):
        lib.hull(part, [(c[0] + dx + t, c[1] + dy, c[2] + f * dz) for t in (-0.012, 0.012) for dy, dz in ((0.06, -0.45), (-0.06, -0.45), (0.045, 0.0), (-0.045, 0.0), (0.0, 0.05))], m.paint)
    lib.tube(part, add(c, (-0.075, 0, 0)), add(c, (0.075, 0, 0)), 0.02, m.steel, seg=10)
    lib.path_tube(part, [add(c, (sx * 0.025, sy, f * 0.01)) for sx, sy in ((-1, 0.0), (-1.6, -0.09), (0, -0.14), (1.6, -0.09), (1, 0.0))], 0.014, m.steel, seg=8)


def bolts(part, m, c, size, normal, nx=4, ny=3, r=0.014):
    """A grid of bolt heads on a plate centred at c, size (u, v) spanning the two
    axes other than the normal (an axis vector like (0, 0, -1))."""
    ax = [i for i in range(3) if abs(normal[i]) < 0.5]
    for i in range(nx):
        for j in range(ny):
            p = list(c)
            p[ax[0]] += (i / max(1, nx - 1) - 0.5) * size[0]
            p[ax[1]] += (j / max(1, ny - 1) - 0.5) * size[1]
            lib.tube(part, add(tuple(p), normal, -0.004), add(tuple(p), normal, 0.015), r * 1.15, m.paint, r * 0.6, seg=8)


def run(build, vid, size=2048):
    import tank_finish
    out = lib.out_path(os.path.join(HERE, "..", "..", "assets", "models", "vehicles", vid + ".glb"))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    lib.reset()
    build()
    tank_finish.finish(out, size, seed=float(sum(map(ord, vid)) % 40))
    lib.export(out)
