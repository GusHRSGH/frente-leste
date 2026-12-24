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

GERMAN_GREY = (0.08, 0.085, 0.09)    # Panzergrau, RAL 7021 (dark grey; linear values)
SOVIET_4BO = (0.15, 0.18, 0.08)


def vdef(vid):
    return json.load(open(os.path.join(HERE, "..", "..", "data", "vehicles.json"), encoding="utf-8"))[vid]


def add(a, b, k=1.0):
    return tuple(a[i] + b[i] * k for i in range(3))


class Mats:
    def __init__(self, paint_col, seed, chips=0.012):
        self.paint = lib.mat_textured("Paint", lib.paint_image("paint", paint_col, seed=seed, chips=chips), 0.85)
        self.steel = lib.mat_metal("Steel", (0.07, 0.068, 0.062), 0.6, 0.7)
        self.track = lib.mat_metal("Track", (0.06, 0.055, 0.05), 0.75, 0.35)
        self.rubber = lib.mat_plain("Rubber", (0.025, 0.025, 0.025), 0.92)
        self.black = lib.mat_plain("Black", (0.015, 0.015, 0.015), 0.95)
        self.glass = lib.mat_metal("Glass", (0.05, 0.07, 0.08), 0.15, 0.3)
        self.canvas = lib.mat_plain("Canvas", (0.17, 0.15, 0.085), 0.95)
        self.wood = lib.mat_plain("Wood", (0.17, 0.1, 0.045), 0.85)
        self.strap = lib.mat_plain("Strap", (0.04, 0.025, 0.012), 0.8)
        self.jerry = lib.mat_plain("Jerrycan", (0.045, 0.05, 0.04), 0.7)


# ---------------------------------------------------------------- running gear

def road_wheel(m, r, tyre_w=0.11, gap=0.06, holes=6, rubber=True, name="Wheel", spokes=0):
    """A dual road wheel on the X axis (two discs either side of the guide-horn gap)."""
    w = lib.Part(name)
    half = gap / 2 + tyre_w / 2
    for ox in (-half, half):
        o = 1 if ox > 0 else -1
        tw = tyre_w / 2
        if rubber:
            rt = min(0.07, r * 0.2)
            lib.lathe(w, [(r - rt, ox - tw), (r - 0.01, ox - tw), (r, ox - tw * 0.7), (r, ox + tw * 0.7),
                          (r - 0.01, ox + tw), (r - rt, ox + tw), (r - rt, ox - tw)], (0, 0, 0), m.rubber, seg=24)
            rim = r - rt
        else:
            rim = r
            lib.lathe(w, [(r - 0.03, ox - tw), (r, ox - tw * 0.8), (r, ox + tw * 0.8), (r - 0.03, ox + tw),
                          (r - 0.03, ox - tw)], (0, 0, 0), m.steel, seg=24)
        dish = tw * 0.6
        lib.lathe(w, [(0.0, ox + o * dish), (r * 0.28, ox + o * dish * 1.2), (r * 0.42, ox + o * dish * 0.6),
                      (rim, ox + o * dish * 0.8), (rim, ox - o * dish * 0.8), (r * 0.42, ox - o * dish * 0.5),
                      (0.0, ox - o * dish)], (0, 0, 0), m.paint, seg=24)
        for k in range(holes):
            a = math.tau * (k + 0.5) / holes
            rr = (r * 0.42 + rim) * 0.5
            lib.tube(w, (ox + o * dish * 0.75, math.cos(a) * rr, math.sin(a) * rr),
                     (ox + o * dish * 0.95, math.cos(a) * rr, math.sin(a) * rr), r * 0.11, m.black, seg=8)
        for k in range(spokes):
            a = math.tau * k / spokes
            lib.tube(w, (ox + o * dish, math.cos(a) * r * 0.25, math.sin(a) * r * 0.25),
                     (ox + o * dish * 0.8, math.cos(a) * rim * 0.95, math.sin(a) * rim * 0.95), r * 0.06, m.paint, seg=6)
        lib.lathe(w, [(0.0, ox + o * dish * 1.7), (r * 0.17, ox + o * dish * 1.7), (r * 0.2, ox + o * dish)],
                  (0, 0, 0), m.steel, seg=12)
    lib.tube(w, (-half, 0, 0), (half, 0, 0), r * 0.18, m.steel, seg=10)
    w.finish(40.0)


def sprocket(m, r, width, teeth=18, rollers=0):
    """Toothed drive sprocket (German, T-26, KV) or, with rollers > 0, the Christie roller type."""
    s = lib.Part("Sprocket")
    for ox in (-width / 2, width / 2):
        o = 1 if ox > 0 else -1
        lib.lathe(s, [(0.0, ox + o * 0.03), (r * 0.85, ox + o * 0.02), (r * 0.9, ox), (r * 0.85, ox - o * 0.02),
                      (r * 0.3, ox - o * 0.03), (0.0, ox - o * 0.03)], (0, 0, 0), m.paint, seg=24)
        if teeth:
            for k in range(teeth):
                a = math.tau * k / teeth
                c = (ox, math.cos(a) * r * 0.93, math.sin(a) * r * 0.93)
                lib.hull(s, [(c[0] + dx, c[1] + math.cos(a) * dr + math.sin(a) * dt, c[2] + math.sin(a) * dr - math.cos(a) * dt)
                             for dx in (-0.015, 0.015) for dr in (-0.05, 0.05) for dt in ((-0.03, 0.03) if dr < 0 else (-0.012, 0.012))],
                       m.steel)
        for k in range(6):
            a = math.tau * k / 6
            lib.tube(s, (ox + o * 0.028, math.cos(a) * r * 0.55, math.sin(a) * r * 0.55),
                     (ox + o * 0.034, math.cos(a) * r * 0.55, math.sin(a) * r * 0.55), r * 0.14, m.black, seg=8)
    for k in range(rollers):
        a = math.tau * (k + 0.5) / rollers
        y, z = math.cos(a) * (r - 0.05), math.sin(a) * (r - 0.05)
        lib.tube(s, (-width / 2, y, z), (width / 2, y, z), 0.045, m.steel, seg=10)
    lib.tube(s, (-width / 2 - 0.06, 0, 0), (width / 2 + 0.06, 0, 0), r * 0.28, m.steel, seg=14)
    s.finish(40.0)


def idler(m, r, width, spokes=6):
    i = lib.Part("Idler")
    for ox in (-width / 2, width / 2):
        o = 1 if ox > 0 else -1
        lib.lathe(i, [(r - 0.04, ox - o * 0.035), (r, ox - o * 0.03), (r, ox + o * 0.03), (r - 0.04, ox + o * 0.035),
                      (r - 0.04, ox - o * 0.035)], (0, 0, 0), m.steel, seg=24)
        lib.lathe(i, [(0.0, ox + o * 0.03), (r * 0.25, ox + o * 0.04), (r - 0.04, ox + o * 0.015),
                      (r - 0.04, ox - o * 0.015), (0.0, ox - o * 0.03)], (0, 0, 0), m.paint, seg=24)
        for k in range(spokes):
            a = math.tau * (k + 0.5) / spokes
            rr = r * 0.6
            lib.tube(i, (ox + o * 0.03, math.cos(a) * rr, math.sin(a) * rr), (ox + o * 0.04, math.cos(a) * rr, math.sin(a) * rr),
                     r * 0.15, m.black, seg=8)
    lib.tube(i, (-width / 2 - 0.08, 0, 0), (width / 2 + 0.08, 0, 0), r * 0.22, m.steel, seg=12)
    i.finish(40.0)


def roller(m, r, width):
    ro = lib.Part("Roller")
    lib.lathe(ro, [(0.0, -width / 2), (r * 0.75, -width / 2), (r, -width / 2 + 0.01), (r, width / 2 - 0.01),
                   (r * 0.75, width / 2), (0.0, width / 2)], (0, 0, 0), m.rubber, seg=16)
    lib.lathe(ro, [(0.0, width / 2 + 0.03), (r * 0.5, width / 2 + 0.02), (r * 0.6, width / 2)], (0, 0, 0), m.steel, seg=10)
    lib.lathe(ro, [(0.0, -width / 2 - 0.03), (r * 0.5, -width / 2 - 0.02), (r * 0.6, -width / 2)], (0, 0, 0), m.steel, seg=10)
    ro.finish(40.0)


def links(m, g, horn="alt", grousers=2):
    """Two link meshes, +Y towards the wheels. horn: 'alt' (every other link, Christie
    and T-34), 'centre' (every link, one central horn), 'twin' (two horns per link), 'none'."""
    pitch, tw, t = g["pitch"], g["track_w"], g["link_t"]
    for name in ("LinkA", "LinkB"):
        lk = lib.Part(name)
        L = pitch * 0.92
        lib.box(lk, (0.0, 0.0, 0.0), (tw, t * 0.6, L), m.track)
        for k in range(grousers):
            zz = (k + 0.5) / grousers * L - L / 2
            lib.box(lk, (0.0, -t * 0.42, zz), (tw * 0.95, t * 0.3, min(0.03, L * 0.25)), m.track)
        for sx in (-1, 1):
            lib.tube(lk, (sx * tw * 0.5, 0.0, L / 2), (sx * tw * 0.5 - sx * tw * 0.12, 0.0, L / 2), t * 0.35, m.steel, seg=6)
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

def vision_slot(part, m, c, size, rot=0.0):
    """An armoured visor: a raised block with a dark slit."""
    lib.box(part, c, size, m.paint, rot)
    lib.box(part, add(c, (0, 0, -size[2] * 0.52)), (size[0] * 0.75, size[1] * 0.18, 0.01), m.black, rot)


def ball_mg(part, m, c, r=0.11, length=0.35, dirv=(0.0, 0.0, -1.0)):
    lib.lathe(part, [(0.0, -r), (r * 0.7, -r * 0.9), (r, 0.0), (r * 0.7, r * 0.9), (0.0, r)], c, m.paint, seg=12)
    mz = add(c, dirv, r * 0.8)
    lib.tube(part, mz, add(mz, dirv, length), 0.022, m.steel, seg=8)
    lib.tube(part, add(mz, dirv, length - 0.01), add(mz, dirv, length + 0.01), 0.011, m.black, seg=6)


def cupola(part, m, c, r, h, slits=5):
    lib.lathe_y(part, [(r, 0.0), (r, h), (r * 0.82, h + 0.02), (0.0, h + 0.02)], c, m.paint, seg=20)
    for k in range(slits):
        a = math.tau * k / slits + math.pi / 2
        p = (c[0] + math.cos(a) * r, c[1] + h * 0.6, c[2] + math.sin(a) * r)
        lib.tube(part, add(p, (math.cos(a), 0, math.sin(a)), -0.01), add(p, (math.cos(a), 0, math.sin(a)), 0.012),
                 0.035, m.glass, seg=6)


def rivets(part, m, a, b, n, r=0.012, normal=(1, 0, 0)):
    """A row of rivet heads from a to b, standing out along normal."""
    for k in range(n):
        t = k / max(1, n - 1)
        p = tuple(a[i] + (b[i] - a[i]) * t for i in range(3))
        lib.tube(part, p, add(p, normal, 0.012), r, m.paint, seg=6)


def jerrycan(part, m, c):
    lib.box(part, c, (0.16, 0.34, 0.24), m.jerry)
    lib.box(part, add(c, (0, 0.18, -0.06)), (0.04, 0.04, 0.08), m.jerry)


def tools_on_fender(part, m, x, y, z0, side):
    """Shovel, pick/axe and a jack along a fender."""
    lib.box(part, (x, y + 0.02, z0), (0.14, 0.03, 0.85), m.wood)
    lib.box(part, (x, y + 0.02, z0 - 0.5), (0.2, 0.03, 0.22), m.steel)
    lib.box(part, (x + side * 0.18, y + 0.04, z0 + 0.15), (0.06, 0.04, 0.9), m.wood)
    lib.tube(part, (x + side * 0.05, y + 0.08, z0 + 0.85), (x + side * 0.05, y + 0.08, z0 + 1.25), 0.06, m.steel, seg=10)


def stowage(m, deck_y, deck_z, half_w, german):
    """Opt_* pieces: what crews piled on the engine deck."""
    tarp = lib.Part("Opt_tarp")
    lib.tube(tarp, (-half_w * 0.8, deck_y + 0.12, deck_z + 0.3), (half_w * 0.8, deck_y + 0.12, deck_z + 0.3), 0.13, m.canvas, 0.12, seg=14)
    for x in (-half_w * 0.45, half_w * 0.45):
        lib.tube(tarp, (x - 0.02, deck_y + 0.12, deck_z + 0.3), (x + 0.02, deck_y + 0.12, deck_z + 0.3), 0.135, m.strap, seg=14)
    tarp.finish(40.0)
    crate = lib.Part("Opt_crate")
    lib.box(crate, (half_w * 0.45, deck_y + 0.11, deck_z - 0.35), (0.48, 0.22, 0.32), m.wood)
    lib.box(crate, (half_w * 0.45, deck_y + 0.11, deck_z - 0.35), (0.5, 0.04, 0.34), m.strap)
    crate.finish(40.0)
    bags = lib.Part("Opt_bags")
    for c in ((-half_w * 0.5, deck_y + 0.1, deck_z - 0.3), (-half_w * 0.2, deck_y + 0.08, deck_z - 0.15)):
        lib.hull(bags, [(c[0] + dx, c[1] + dy, c[2] + dz) for dx in (-0.15, 0.15) for dy in (-0.08, 0.08) for dz in (-0.11, 0.11)]
                 + [(c[0], c[1] + 0.12, c[2]), (c[0] + 0.19, c[1], c[2])], m.canvas)
    bags.finish(25.0)
    if german:
        cans = lib.Part("Opt_jerrycans")
        for k in range(3):
            jerrycan(cans, m, (-half_w * 0.6 + k * 0.18, deck_y + 0.17, deck_z + 0.75))
        cans.finish(30.0)
    else:
        log = lib.Part("Opt_log")
        lib.tube(log, (-half_w - 0.05, deck_y + 0.1, deck_z + 0.75), (half_w + 0.05, deck_y + 0.1, deck_z + 0.75), 0.09, m.wood, 0.085, seg=10)
        log.finish(40.0)


def headlight(part, m, c, r=0.09, depth=0.14):
    """A Bosch-type headlight pointing forward (-Z), on a short stalk."""
    lib.tube(part, add(c, (0, 0, depth * 0.5)), add(c, (0, 0, -depth * 0.5)), r, m.paint, r * 0.8, seg=14)
    lib.tube(part, add(c, (0, 0, -depth * 0.5)), add(c, (0, 0, -depth * 0.5 - 0.005)), r * 0.85, m.glass, seg=14)
    lib.tube(part, add(c, (0, -r, 0)), add(c, (0, -r - 0.08, 0)), 0.018, m.steel, seg=6)


def notek(part, m, c):
    """The blackout driving light: a small hooded lamp."""
    lib.box(part, c, (0.1, 0.07, 0.07), m.paint)
    lib.box(part, add(c, (0, 0.04, -0.02)), (0.12, 0.012, 0.1), m.paint)
    lib.box(part, add(c, (0, -0.005, -0.036)), (0.06, 0.012, 0.004), m.glass)


def jack(part, m, c):
    lib.tube(part, add(c, (0, -0.16, 0)), add(c, (0, 0.16, 0)), 0.06, m.paint, seg=12)
    lib.box(part, add(c, (0, -0.18, 0)), (0.16, 0.03, 0.16), m.paint)
    lib.box(part, add(c, (0.08, 0, 0)), (0.02, 0.3, 0.04), m.strap)


def extinguisher(part, m, c, along=(0, 0, 1)):
    lib.tube(part, add(c, along, -0.22), add(c, along, 0.22), 0.06, m.paint, seg=12)
    lib.tube(part, add(c, along, 0.22), add(c, along, 0.27), 0.03, m.steel, seg=8)


def tow_cable(part, m, a, b, r=0.016):
    lib.tube(part, a, b, r, m.steel, seg=6)
    for e in (a, b):
        lib.tube(part, add(e, (0.01, 0, 0)), add(e, (-0.01, 0, 0)), r * 3.2, m.steel, seg=10)


def antenna(part, m, base, h=2.0):
    lib.tube(part, base, add(base, (0, 0.12, 0)), 0.035, m.steel, seg=8)
    lib.tube(part, add(base, (0, 0.12, 0)), add(base, (0, h, 0)), 0.008, m.steel, 0.004, seg=5)


def shackle(part, m, c, axis_z=True):
    if axis_z:
        lib.lathe_y(part, [(0.05, -0.03), (0.07, 0.0), (0.05, 0.03)], c, m.steel, seg=10)
    lib.box(part, c, (0.05, 0.05, 0.1), m.steel)


def bolts(part, m, c, size, normal, nx=4, ny=3, r=0.014):
    """A grid of bolt heads on a plate centred at c, size (u, v) spanning the two
    axes other than the normal (an axis vector like (0, 0, -1))."""
    ax = [i for i in range(3) if abs(normal[i]) < 0.5]
    for i in range(nx):
        for j in range(ny):
            p = list(c)
            p[ax[0]] += (i / max(1, nx - 1) - 0.5) * size[0]
            p[ax[1]] += (j / max(1, ny - 1) - 0.5) * size[1]
            lib.tube(part, tuple(p), add(tuple(p), normal, 0.015), r, m.paint, seg=6)


GEAR = ("Wheel", "Sprocket", "Idler", "Roller", "Link")


def weather():
    """Finishes every part the same way: chamfered plate edges, plates cut fine enough to carry
    shade, and in the vertices what the game's paint shader reads (R ambient shade, G worn edge)."""
    import bmesh
    import bpy
    obs = [o for o in bpy.data.objects if o.type == "MESH"]
    for ob in obs:
        me = ob.data
        paint = {i for i, m in enumerate(me.materials) if m.name.startswith("Paint")}
        bm = bmesh.new()
        bm.from_mesh(me)
        wl = bm.faces.layers.int.new("wear")
        geared = ob.name.startswith(GEAR)
        if not geared:
            es = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_length() > 0.1
                  and all(f.material_index in paint and f.calc_area() > 0.004 for f in e.link_faces)
                  and e.calc_face_angle(0.0) > math.radians(28)]
            if es:
                r = bmesh.ops.bevel(bm, geom=es, offset=0.011, offset_type="OFFSET", segments=1, profile=0.5,
                                    affect="EDGES", clamp_overlap=True)
                for f in r["faces"]:
                    f[wl] = 1
            for _ in range(6):
                bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
                lng = {e for f in bm.faces if f.material_index in paint and f[wl] == 0 for e in [max(f.edges, key=lambda e: e.calc_length())]
                       if e.calc_length() > 0.24}
                if not lng:
                    break
                bmesh.ops.subdivide_edges(bm, edges=list(lng), cuts=1)
        bm.to_mesh(me)
        bm.free()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 40
    if sc.world is None:
        sc.world = bpy.data.worlds.new("w")
    sc.world.light_settings.distance = 0.7
    hulls = [o for o in obs if o.name.startswith("Hull")]
    for ob in obs:
        for o in obs:
            o.hide_render = o is not ob and not (o in hulls[:1] and not ob.name.startswith(GEAR + ("Hull", "Gun")))
        me = ob.data
        me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        me.color_attributes.active_color = me.color_attributes["Col"]
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
        at = me.color_attributes["Col"].data
        w = me.attributes["wear"].data
        for p in me.polygons:
            pt = me.materials[p.material_index].name.startswith("Paint")
            for li in p.loop_indices:
                a = min(1.0, at[li].color[0] * 1.12)
                at[li].color = (a, float(w[p.index].value), 0.0, 1.0) if pt else (0.4 + 0.6 * a,) * 3 + (1.0,)
        me.color_attributes.render_color_index = 0
        me.calc_loop_triangles()
        print("PART %s %d tris" % (ob.name, len(me.loop_triangles)))
    for o in obs:
        o.hide_render = False


def run(build, vid):
    out = lib.out_path(os.path.join(HERE, "..", "..", "assets", "models", "vehicles", vid + ".glb"))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    lib.reset()
    build()
    weather()
    lib.export(out, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
