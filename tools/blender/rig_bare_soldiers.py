"""The soldiers without equipment, bare-headed: one man in his uniform and nothing else.

    blender -b --factory-startup -P tools/blender/rig_bare_soldiers.py -- [body ...] [--lod=0|1]

Like rig_trellis2_soldiers.py, whose steps it uses, but from raw/bare/<sheet>.glb (tools/bare_men.py),
and the tunic is a piece of its own: it is cut from the trousers along its hem, the legs go on up under
it, and its skirt hangs from the belt. So a knee that rises lifts the skirt instead of tearing it.
Then: tools/body_paint.py.
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Vector

sys.path.append(str(Path(__file__).resolve().parent))
import rig_trellis2_soldiers as rig  # noqa: E402
import soldier_arms as arms  # noqa: E402
import soldier_head as heads  # noqa: E402
import soldier_shell as shell  # noqa: E402

RAW = rig.RAW_DIR
BODIES = [s + r for s in ("de_", "su_") for r in ("rifleman", "officer", "medic", "crew")] + ["su_rifleman_pilotka"]
BODIES += [b + "_b" for b in BODIES]
OVERALLS = {"su_crew", "su_crew_b"}  # one piece from collar to boots
BELT = 1.02


def sheet_of(body):
    return body[:-2] + "_v2" if body.endswith("_b") else body + "_v1"


def find_hem(ob):
    """Height of the tunic's lower edge: where the most surface looks straight down, between hip and knee."""
    h = np.zeros(60)
    for f in ob.data.polygons:
        if f.normal.z < -0.6 and 0.62 < f.center.z < 0.92 and abs(f.center.x) < 0.26:
            h[int((f.center.z - 0.62) / 0.005)] += f.area
    s = np.convolve(h, np.ones(4), "same")
    z = 0.62 + 0.005 * (int(s.argmax()) + 0.5)
    print("HEM %.3f" % z, "%.4f m2" % s.max(), flush=True)
    return z, s.max()


def crumbs(bm):
    """Loose bits: a sleeve measured from one of them would belong to nothing."""
    total = len(bm.verts)
    todo, small = set(bm.verts), []
    while todo:
        st = [todo.pop()]
        comp = list(st)
        while st:
            for e in st.pop().link_edges:
                for w in e.verts:
                    if w in todo:
                        todo.discard(w)
                        st.append(w)
                        comp.append(w)
        if len(comp) < max(300, 0.04 * total):
            small += comp
    bmesh.ops.delete(bm, geom=small, context="VERTS")


def split_hem(ob, z):
    """Two pieces: the tunic down to its edge, and the legs from a finger's breadth below it. The cut follows
    the edge round the body, for it hangs lower at the back than at the sides."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    n = 48
    turn = lambda v: (math.atan2(v.y, v.x) / math.tau + 0.5) * n  # noqa: E731
    # Where his outline steps in from the cloth to the trousers, sector by sector.
    step = 0.004
    zs = np.arange(z - 0.06, z + 0.06, step)
    far = np.zeros((n, len(zs)))
    for v in bm.verts:
        i = int((v.co.z - zs[0]) / step)
        if 0 <= i < len(zs) and abs(v.co.x) < 0.30:
            k = int(turn(v.co)) % n
            far[k, i] = max(far[k, i], math.hypot(v.co.x, v.co.y))
    line = np.full(n, z)
    for k in range(n):
        r = np.maximum(far[k], 0)
        drop = [np.median(r[i + 1:i + 5]) - np.median(r[max(i - 5, 0):i]) if i > 1 and i < len(zs) - 4 else 0 for i in range(len(zs))]
        drop = np.array(drop) - np.abs(zs - z) * 0.15
        if drop.max() > 0.006:
            line[k] = zs[int(np.argmax(drop))]
    line = np.median(np.stack([np.roll(line, i) for i in (-2, -1, 0, 1, 2)]), 0)
    for _ in range(3):
        line = 0.25 * np.roll(line, 1) + 0.5 * line + 0.25 * np.roll(line, -1)
    print("EDGE %.3f..%.3f" % (line.min(), line.max()), flush=True)

    def edge(v):
        k = turn(v) - 0.5
        i = int(math.floor(k))
        return line[i % n] * (1 - k + i) + line[(i + 1) % n] * (k - i)
    # Bend the edge level, cut there, bend it back.
    fade = lambda h: max(0.0, 1.0 - abs(h - z) / 0.15)  # noqa: E731
    for v in bm.verts:
        if abs(v.co.x) < 0.30:
            v.co.z -= (edge(v.co) - z) * fade(v.co.z)
    up, low = z + 0.003, z - 0.011
    for cut in (up, low):
        faces = [f for f in bm.faces if min(v.co.z for v in f.verts) < cut < max(v.co.z for v in f.verts) and abs(f.calc_center_median().x) < 0.30]
        geom = faces + list({e for f in faces for e in f.edges}) + list({v for f in faces for v in f.verts})
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, cut), plane_no=(0, 0, 1), dist=1e-5)
    gone = [f for f in bm.faces if low < f.calc_center_median().z < up and abs(f.calc_center_median().x) < 0.30]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    for v in bm.verts:
        if abs(v.co.x) < 0.30:
            d = edge(v.co) - z
            h = v.co.z
            for _ in range(4):
                h = v.co.z + d * fade(h)
            v.co.z = h
    crumbs(bm)
    bm.to_mesh(ob.data)
    bm.free()


def split_legs(ob):
    """Each trouser leg a tube of its own up to its rim, with an inner side: as one piece, the cloth between
    them was drawn out like gum when he knelt."""
    legs = part_of(ob)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    faces = [f for f in bm.faces if all(legs[v.index] > 0.5 for v in f.verts)]
    geom = faces + list({e for f in faces for e in f.edges}) + list({v for f in faces for v in f.verts})
    cut = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, 0), plane_no=(1, 0, 0), dist=1e-4)["geom_cut"]
    line = [e for e in cut if isinstance(e, bmesh.types.BMEdge)]
    if line:
        bmesh.ops.split_edges(bm, edges=line)
    n = 0
    for sx in (-1, 1):
        rim = [e for e in bm.edges if e.is_boundary and all(abs(v.co.x) < 1.5e-4 and v.co.z < 0.95 for v in e.verts)
               and e.link_faces[0].calc_center_median().x * sx > 0]
        todo = set(rim)
        while todo:
            st, loop = [todo.pop()], []
            while st:
                e = st.pop()
                loop.append(e)
                for v in e.verts:
                    for g in v.link_edges:
                        if g in todo:
                            todo.discard(g)
                            st.append(g)
            deg = {}
            for e in loop:
                for v in e.verts:
                    deg[v] = deg.get(v, 0) + 1
            ends = [v for v, k in deg.items() if k == 1]
            if len(ends) == 2:  # open at the waist: closed straight across
                loop.append(bm.edges.get(ends) or bm.edges.new(ends))
            if len(loop) < 3:
                continue
            new = [f for f in bmesh.ops.triangle_fill(bm, edges=loop, use_beauty=True, normal=(-sx, 0, 0))["geom"] if isinstance(f, bmesh.types.BMFace)]
            for f in new:
                f.normal_update()
                if f.normal.x * sx > 0:
                    f.normal_flip()
                f.smooth = True
            n += len(new)
            for v in deg:
                v.co.x = sx * 0.004
    crumbs(bm)
    bm.to_mesh(ob.data)
    bm.free()
    print("LEGS parted,", n, "faces inside", flush=True)


def part_of(ob):
    """1 for every vertex of the legs' piece, 0 for the tunic's and what is above it."""
    n = len(ob.data.vertices)
    root = np.arange(n)
    ed = np.empty(len(ob.data.edges) * 2, "i")
    ob.data.edges.foreach_get("vertices", ed)
    ed = ed.reshape(-1, 2)
    while True:
        m = np.minimum(root[ed[:, 0]], root[ed[:, 1]])
        new = root.copy()
        np.minimum.at(new, ed[:, 0], m)
        np.minimum.at(new, ed[:, 1], m)
        new = new[new]
        if (new == root).all():
            break
        root = new
    co = arms.coords(ob.data)
    top = np.zeros(n)
    np.maximum.at(top, root, co[:, 2])
    return (top[root] < 1.1).astype(float)


def sleeves(ob, line):
    """Arm and forearm shares. Below the armpit the sleeve and the tunic's side are told apart by how the
    cloth hangs together, not by distance: a flank that followed the arm tore into shreds."""
    share, fore, co = arms.arm_weights(ob, line)
    n = len(co)
    ed = np.empty(len(ob.data.edges) * 2, "i")
    ob.data.edges.foreach_get("vertices", ed)
    ed = ed.reshape(-1, 2)

    def pieces(h):
        ok = (co[:, 2] < h)
        e = ed[ok[ed].all(1)]
        root = np.arange(n)
        while True:
            m = np.minimum(root[e[:, 0]], root[e[:, 1]])
            new = root.copy()
            np.minimum.at(new, root[e[:, 0]], m)
            np.minimum.at(new, root[e[:, 1]], m)
            new = new[new]
            if (new == root).all():
                return ok, root
            root = new
    share = share.copy()
    # both ends are looked for on the garment itself, never on a loose bit
    whole = pieces(9.0)[1]
    size = np.bincount(whole, minlength=n) * (np.bincount(whole, co[:, 2] > 1.2, n) > 0)
    off = np.where(whole == size.argmax(), 0.0, 9.0)
    soft = np.zeros(n)  # the armpit itself: there the cloth gives over a hand's breadth, not in one fold
    for sx in (-1, 1):
        cuff = int(np.argmin(np.linalg.norm(co - line[2] * [sx, 1, 1], axis=1) + off))
        belly = int(np.argmin(np.linalg.norm(co - [0.0, 0.14, 1.12], axis=1) + off))
        pit = None
        for h in np.arange(1.42, 1.05, -0.01):
            ok, root = pieces(h)
            if root[cuff] != root[belly]:
                pit = h
                break
        if pit is None:
            print("NO PIT", sx, flush=True)
            continue
        side = co[:, 0] * sx > 0
        his = ok & (root == root[cuff])
        share[ok & side & ~his] = 0.0
        share[his] = np.maximum(share[his], ss(-0.03, 0.05, pit - co[his, 2]))
        print("PIT %.2f" % pit, flush=True)
        top = his & (co[:, 2] > pit - 0.03)
        if top.sum() > 4:
            near = np.sort(np.abs(co[top, 0]))[: max(3, int(top.sum()) // 5)].mean()
            soft = np.maximum(soft, ss(0.105, 0.045, np.hypot(co[:, 0] * sx - near, (co[:, 2] - pit) * 0.8)))
    deg = np.bincount(ed.ravel(), minlength=n)
    for _ in range(4 if n > 3500 else 2):
        acc = np.bincount(ed[:, 0], share[ed[:, 1]], n) + np.bincount(ed[:, 1], share[ed[:, 0]], n)
        share = 0.5 * share + 0.5 * acc / np.maximum(deg, 1)
    wide = share.copy()
    for _ in range(36 if n > 3500 else 12):
        acc = np.bincount(ed[:, 0], wide[ed[:, 1]], n) + np.bincount(ed[:, 1], wide[ed[:, 0]], n)
        wide = wide + soft * (0.6 * (acc / np.maximum(deg, 1) - wide))
    share = wide
    ob["soft"] = soft.tolist()
    share[share < 0.02] = 0.0
    return share, np.where(share > 0, fore, 0.0), co


def iron(ob):
    """The crumpled folds in the armpit are smoothed: raised, they stood out as shreds."""
    soft = np.array(ob["soft"])
    del ob["soft"]
    p = arms.coords(ob.data)
    n = len(p)
    ed = np.empty(len(ob.data.edges) * 2, "i")
    ob.data.edges.foreach_get("vertices", ed)
    ed = ed.reshape(-1, 2)
    deg = np.maximum(np.bincount(ed.ravel(), minlength=n), 1)[:, None]
    for _ in range(14 if n > 3500 else 5):
        m = np.stack([np.bincount(ed[:, 0], p[ed[:, 1], k], n) + np.bincount(ed[:, 1], p[ed[:, 0], k], n) for k in range(3)], 1) / deg
        p = p + (soft * 0.55)[:, None] * (m - p)
    ob.data.vertices.foreach_set("co", p.astype("f").ravel())
    ob.data.update()


def raise_legs(ob, up=0.15):
    """The trousers go on under the tunic, a little tighter."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uvl = bm.loops.layers.uv.active
    legs = part_of(ob)
    bm.verts.ensure_lookup_table()
    rim = [e for e in bm.edges if e.is_boundary and all(legs[v.index] > 0.5 and v.co.z > 0.60 for v in e.verts)]
    rows = 3
    uv = {}
    for e in rim:
        for lp in e.link_faces[0].loops:
            if lp.vert in e.verts:  # by edge too: where two pieces of the picture meet, each side keeps its own
                uv[lp.vert, e] = lp[uvl].uv.copy()
    # The cloth below the rim goes on above it, there and back: the rim's own row alone was drawn out into bars.
    path = {}
    for (v, e), start in uv.items():
        way, w, at = [(0.0, start)], v, start
        for _ in range(12):
            best = None
            for f in w.link_faces:
                here = {lp.vert: lp[uvl].uv for lp in f.loops}
                if (here[w] - at).length > 1e-4:
                    continue
                for o, q in here.items():
                    if o is not w and w.co.z - o.co.z > 0.002 and (best is None or o.co.z < best[0].co.z):
                        best = (o, q.copy())
            if best is None or v.co.z - best[0].co.z > 0.10:
                break
            w, at = best
            way.append((v.co.z - w.co.z, at))
        path[v, e] = way

    def cloth(v, e, row):
        way = path[v, e]
        h = min((0.0, 0.012, 0.07, 0.0)[row], way[-1][0])
        for (h0, q0), (h1, q1) in zip(way, way[1:]):
            if h <= h1:
                return q0.lerp(q1, (h - h0) / max(h1 - h0, 1e-6))
        return way[-1][1]
    last = {v: v for e in rim for v in e.verts}
    src = dict(last)
    for r in range(rows):
        now = {}
        for v0, v in last.items():
            t = (r + 1) / rows
            k = (0.94, 0.89, 0.86)[r]  # in at once: right under the edge it is dark
            cx = 0.09 * (1 if src[v0].co.x > 0 else -1)
            w = bm.verts.new((cx + (src[v0].co.x - cx) * k, src[v0].co.y * k, src[v0].co.z + (0.012, up * 0.5, up)[r]))
            now[v0] = w
        for e in rim:
            a, b = e.verts
            lf = e.link_faces[0]
            order = [lp.vert for lp in lf.loops]
            i = order.index(a)
            if order[(i + 1) % len(order)] is b:  # the new face runs the other way
                a, b = b, a
            f = bm.faces.new((last[a], last[b], now[b], now[a]))
            f.smooth = True
            for lp, q, h in zip(f.loops, (a, b, b, a), (r, r, r + 1, r + 1)):
                lp[uvl].uv = cloth(q, e, h)
        last = now
    bm.to_mesh(ob.data)
    bm.free()


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)  # a > b runs downwards
    return t * t * (3 - 2 * t)


def weigh(ob, arm, arm_share, fore_share, hem, legs, apart):
    """Bones by place on the body; the skirt of the tunic follows both thighs, less the nearer the belt."""
    ob.vertex_groups.clear()
    vg = {b.name: ob.vertex_groups.new(name=b.name) for b in arm.data.bones}
    co = arms.coords(ob.data)
    x, y, z = co.T
    n = len(co)
    W = {}

    def add(b, w):
        W[b] = W.get(b, np.zeros(n)) + w
    right = ss(-0.035, 0.035, x)
    in_leg = legs > 0.5
    # legs
    hip = np.where(in_leg, 1.0 - ss(0.86, 0.96, z), 0.0)
    foot = 1.0 - ss(0.075, 0.15, z)
    knee = ss(0.415, 0.565, z)
    for s, w in (("_l", 1.0 - right), ("_r", right)):
        w = np.where(in_leg & apart | (z < 0.70), (x > 0) == (s == "_r"), w).astype(float) * hip
        add("foot" + s, w * foot)
        add("shin" + s, w * (1 - foot) * (1 - knee))
        add("thigh" + s, w * (1 - foot) * knee)
    add("pelvis", np.where(in_leg, 1.0 - hip, 0.0))
    # tunic, neck, head
    up = ~in_leg
    drop = np.clip((BELT - 0.045 - z) / max(BELT - 0.045 - hem, 0.05), 0.0, 1.2)
    front = ss(-0.06, 0.08, y)  # Blender: +Y is the front
    swing = np.where(up, np.clip(drop, 0, 1) ** 1.25 * (0.42 + 0.46 * front), 0.0)
    soft = ss(-0.10, 0.10, x)  # over the middle the cloth is shared, or it would tear there
    add("thigh_l", swing * (1.0 - soft))
    add("thigh_r", swing * soft)
    rest = np.where(up, 1.0 - swing, 0.0)
    sp = ss(0.96, 1.10, z)
    ch = ss(1.10, 1.30, z)
    # The neck is the column in the middle; collar and shoulders stay on the chest.
    ax = np.hypot(x, y * 0.9)
    nk = ss(1.445, 1.50, z) * (1.0 - ss(0.075, 0.10, ax) * (1.0 - ss(1.50, 1.54, z)))
    chin = 1.535 - 0.03 * ss(-0.02, 0.08, y)
    hd = ss(0.0, 1.0, (z - chin + 0.022) / 0.044)
    add("pelvis", rest * (1 - sp))
    add("spine", rest * sp * (1 - ch))
    add("chest", rest * sp * ch * (1 - nk))
    add("neck", rest * sp * ch * nk * (1 - hd))
    add("head", rest * sp * ch * nk * hd)
    aw = np.where(up, arm_share, 0.0)
    for b in W:
        W[b] = W[b] * (1.0 - aw)
    for s, m in (("_l", x < 0), ("_r", x >= 0)):
        add("upperarm" + s, aw * (1 - fore_share) * m)
        add("forearm" + s, aw * fore_share * m)
    names = list(W)
    a = np.stack([W[b] for b in names], 1)
    a[a < 0.004] = 0.0
    kill = np.argsort(-a, axis=1)[:, 4:]
    np.put_along_axis(a, kill, 0.0, 1)
    a /= np.maximum(a.sum(1, keepdims=True), 1e-9)
    for k, b in enumerate(names):
        for i in np.nonzero(a[:, k])[0]:
            vg[b].add([int(i)], float(a[i, k]), "REPLACE")


def keep_pose(ob):
    """Where every point stood in the picture: two more UV layers, for body_paint.py."""
    co = arms.coords(ob.data)
    me = ob.data
    a, b = me.uv_layers.new(name="posed_xz"), me.uv_layers.new(name="posed_y")
    for l in me.loops:
        p = co[l.vertex_index]
        a.data[l.index].uv = (p[0], p[2])
        b.data[l.index].uv = (p[1], 1.0)
    me.uv_layers.active_index = 0


def build(body, lod, tris, tex):
    sheet = sheet_of(body)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(RAW / "bare" / (sheet + ".glb")))
    raw = [o for o in bpy.data.objects if o.type == "MESH"][0]
    raw.name = sheet
    bpy.ops.object.select_all(action="DESELECT")
    raw.select_set(True)
    bpy.context.view_layer.objects.active = raw
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    heads.corner_paint(raw)
    rig.normalize_and_orient(raw, sheet)
    rig.weld_seams(raw)
    rig.remove_small_islands(raw)
    line, tone = arms.measure(raw)
    dy = -0.75 * float(line[0][1])
    for v in raw.data.vertices:
        v.co.y += dy
    for p in line:
        p[1] += dy
    ob = shell.wrap(raw)
    arms.cut_hands(ob, line)
    hem = 0.80
    if body not in OVERALLS:
        hem, much = find_hem(ob)
        split_hem(ob, hem)
        split_legs(ob)
    else:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        crumbs(bm)
        bm.to_mesh(ob.data)
        bm.free()
    shell.reduce(ob, tris - (1300 if lod == 0 else 380))
    at = arms.coords(ob.data)
    sleeve = sleeves(ob, line)[0] > 0.5
    ob.vertex_groups.clear()
    neck = (at[:, 2] > 1.47) & (np.hypot(at[:, 0], at[:, 1]) < 0.16)
    shell.unwrap(ob, np.where(sleeve, np.where(at[:, 0] > 0, 1, 2), np.where(neck, 3, 0)))
    ao = RAW / "bare" / "rigged" / ("%s%s_ao.png" % (body, "_lod1" if lod else ""))
    ao.parent.mkdir(parents=True, exist_ok=True)
    shell.bake(raw, ob, tex, ao)
    bpy.data.objects.remove(raw, do_unlink=True)
    patch = arms.paint_patch(ob, tone)
    if body not in OVERALLS:
        raise_legs(ob)
        legs = part_of(ob)
    else:
        legs = (arms.coords(ob.data)[:, 2] < 0.93).astype(float)
    keep_pose(ob)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(rig.DONOR_RIG))
    arm = next(o for o in bpy.data.objects if o not in before and o.type == "ARMATURE")
    for o in list(bpy.data.objects):
        if o not in (ob, arm):
            bpy.data.objects.remove(o, do_unlink=True)
    share, fore, co = sleeves(ob, line)
    weigh(ob, arm, share, fore, hem, legs, body not in OVERALLS)
    arms.straighten(ob, line, share, fore, co)
    iron(ob)
    arms.add_hands(ob, patch, lod, [g.name for g in ob.vertex_groups])
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = Euler((0, 0, 0), "XYZ")
    bpy.context.view_layer.update()
    ob.data.validate(verbose=False)
    ob.parent = arm
    ob.modifiers.new(name="Armature", type="ARMATURE").object = arm
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = arm
    name = body + ("_lod1.glb" if lod else ".glb")
    for path, pics in ((RAW / "bare" / "rigged" / name, "JPEG"), (OUT / name, "NONE")):
        if pics == "NONE":
            for n in ("posed_xz", "posed_y"):
                ob.data.uv_layers.remove(ob.data.uv_layers[n])
        path.parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_skins=True, export_animations=False,
                                  export_texcoords=True, export_normals=True, export_materials="EXPORT", export_image_format=pics, export_jpeg_quality=95,
                                  export_vertex_color="NONE", export_all_vertex_colors=False, export_active_vertex_color_when_no_material=False)
    print("DONE", name, sum(len(p.vertices) - 2 for p in ob.data.polygons), "arm line", [[round(float(c), 3) for c in p] for p in line], flush=True)


OUT = rig.OUT_DIR
if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    lods = [int(a[-1]) for a in args if a.startswith("--lod=")] or [0, 1]  # one Blender for each saves half the time
    for b in [a for a in args if a[:2] != "--"] or BODIES:
        if 0 in lods:
            build(b, 0, 15000, 2048)
        if 1 in lods:
            build(b, 1, 4200, 1024)
