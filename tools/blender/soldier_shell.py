"""A clean skin for the TRELLIS soldiers (used by rig_trellis2_soldiers.py).

The generated mesh has doubled inner walls and splits along every texture seam, so reducing it
directly shattered the uniform. Here it is wrapped in a new closed shell, whatever cannot be seen
from outside is thrown away, the rest is reduced (the face keeps more), and the colour and relief
of the original are baked onto it.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ATLAS_FREE = 0.045  # strip kept empty at the top of the texture, for the hands' skin


def _only(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def _decimate(ob, tris, group=None):
    cur = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    if cur <= tris:
        return cur
    _only(ob)
    mod = ob.modifiers.new("d", "DECIMATE")
    mod.ratio = tris / cur
    mod.use_collapse_triangulate = True
    if group:
        mod.vertex_group = group
        mod.invert_vertex_group = True
        mod.vertex_group_factor = 1.0
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return len(ob.data.polygons)


def _volume(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    v = bm.calc_volume()
    bm.free()
    return v


def _core(raw, cell=0.006):
    """What is inside the man, as one solid block. The generated skin has holes, and a shell wrapped
    round it would run inside and come out as torn double walls. A cell is inside when it is walled in
    on five of its six sides; the gap between two legs is not."""
    me = raw.data
    me.calc_loop_triangles()
    co = np.empty(len(me.vertices) * 3, "f")
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    tri = np.empty(len(me.loop_triangles) * 3, "i")
    me.loop_triangles.foreach_get("vertices", tri)
    p = co[tri.reshape(-1, 3)]
    lo = co.min(0) - cell * 3
    dim = np.ceil((co.max(0) + cell * 3 - lo) / cell).astype(int)
    wall = np.zeros(dim, bool)
    long = np.linalg.norm(p - np.roll(p, 1, 1), axis=2).max(1)
    for n in range(1, 40):  # as many points on every triangle as it needs
        k = np.ceil(long / (cell * 0.7)).clip(1, 39) == n
        if not k.any():
            continue
        for i in range(n + 1):
            for j in range(n + 1 - i):
                q = p[k, 0] * (i / n) + p[k, 1] * (j / n) + p[k, 2] * ((n - i - j) / n)
                x = ((q - lo) / cell).astype(int)
                wall[x[:, 0], x[:, 1], x[:, 2]] = True
    shut = np.zeros(dim, np.uint8)
    for ax in range(3):
        shut += np.logical_or.accumulate(wall, axis=ax)
        shut += np.flip(np.logical_or.accumulate(np.flip(wall, ax), axis=ax), ax)
    full = (shut >= 5) & ~wall
    for ax in range(3):  # nothing thinner than three cells
        full &= np.roll(full, 1, ax) & np.roll(full, -1, ax)
    fat = full.copy()
    for ax in range(3):
        fat |= np.roll(full, 1, ax) | np.roll(full, -1, ax)
    full = fat
    vs, fs = [], []
    n = 0
    for ax in range(3):
        u, v = (ax + 1) % 3, (ax + 2) % 3
        for s in (1, -1):
            at = np.argwhere(full & ~np.roll(full, -s, ax)).astype("f")
            quad = np.zeros((4, 3), "f")
            quad[:, ax] = 1.0 if s > 0 else 0.0
            quad[[1, 2], u] = 1.0
            quad[[2, 3], v] = 1.0
            if s < 0:
                quad = quad[::-1]
            vs.append((at[:, None] + quad[None]).reshape(-1, 3))
            fs.append(np.arange(n, n + len(at) * 4).reshape(-1, 4))
            n += len(at) * 4
    v = np.concatenate(vs)
    key = (v @ np.array([1, 2048, 2048 * 2048])).astype(np.int64)
    _, first, back = np.unique(key, return_index=True, return_inverse=True)
    new = bpy.data.meshes.new("core")
    new.from_pydata((v[first] * cell + lo).tolist(), [], back.reshape(-1)[np.concatenate(fs)].tolist())
    ob = bpy.data.objects.new("core", new)
    bpy.context.scene.collection.objects.link(ob)
    print("CORE %.3f m3" % (full.sum() * cell ** 3), flush=True)
    return ob


def _remesh(raw, voxel, core=False):
    ob = raw.copy()
    ob.data = raw.data.copy()
    ob.name = raw.name + "_shell"
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.clear()
    _only(ob)
    if core:
        _core(raw).select_set(True)
        bpy.ops.object.join()
    ob.data.remesh_voxel_size = voxel
    ob.data.use_remesh_preserve_volume = True
    bpy.ops.object.voxel_remesh()
    return ob


def wrap(raw):
    """New closed shell around the raw mesh, without its hidden inner walls."""
    # As fine as it can be while still sealing the raw mesh's little holes: a man filled in is
    # some 0.11 m3, one that leaked is two thin walls with far less between them. When nothing
    # seals him he is filled first.
    for voxel in (0.0036, 0.0045, 0.0055, 0.0065, 0.0036):
        ob = _remesh(raw, voxel, voxel == 0.0036 and "tried" in raw)
        vol = _volume(ob)
        print("SHELL", raw.name, voxel, "%.3f m3" % vol, flush=True)
        if vol > 0.095 or voxel == 0.0036 and "tried" in raw:
            break
        raw["tried"] = 1
        bpy.data.objects.remove(ob, do_unlink=True)
    _decimate(ob, 130000)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    dirs = [Vector((x, y, z)).normalized() for x in (-1, -0.4, 0.4, 1) for y in (-1, -0.4, 0.4, 1) for z in (-1, -0.3, 0.3, 1)]
    seen = set()
    for f in bm.faces:
        o = f.calc_center_median() + f.normal * 0.002
        for d in dirs:
            if d.dot(f.normal) > 0.1 and tree.ray_cast(o, d)[0] is None:
                seen.add(f)
                break
    for _ in range(2):  # a rim around what is seen, so that folds stay closed
        seen |= {g for f in list(seen) for e in f.edges for g in e.link_faces}
    # Under the arms and between the legs nothing is seen from afar either, but there it is his own cloth: taken
    # away, it left holes with torn edges that opened as soon as he raised an arm.
    todo, best = set(bm.faces), set()
    while todo:
        st = [todo.pop()]
        comp = set(st)
        while st:
            for e in st.pop().edges:
                for g in e.link_faces:
                    if g in todo:
                        todo.discard(g)
                        comp.add(g)
                        st.append(g)
        if len(comp) > len(best):
            best = comp

    def nook(c):
        return 0.07 < abs(c.x) < 0.32 and 1.00 < c.z < 1.42 or abs(c.x) < 0.13 and 0.45 < c.z < 0.86
    hidden = [f for f in bm.faces if f not in seen and not (f in best and nook(f.calc_center_median()))]
    bmesh.ops.delete(bm, geom=hidden, context="FACES")
    # crumbs
    todo = set(bm.verts)
    crumbs = []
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
        if len(comp) < 400:
            crumbs += comp
    bmesh.ops.delete(bm, geom=crumbs, context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def reduce(ob, tris):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    rim = {v.index for v in bm.verts if v.is_boundary and abs(v.co.x) > 0.33}
    bm.free()
    g = ob.vertex_groups.new(name="keep")
    for v in ob.data.vertices:
        # 0 = reduce freely, 1 = leave alone
        k = 0.0
        if v.co.z > 1.5 and v.co.y > -0.02:
            k = 0.82  # the face
        elif v.co.z > 1.5:
            k = 0.3
        if v.index in rim:
            k = 0.93  # the cuff's edge
        g.add([v.index], k, "REPLACE")
    n = _decimate(ob, tris, "keep")
    ob.vertex_groups.clear()
    for p in ob.data.polygons:
        p.use_smooth = True
    return n


def unwrap(ob, part=None):
    """part: a number for every vertex (sleeve, trunk, head); pieces with different numbers get their own charts."""
    _only(ob)
    while ob.data.uv_layers:
        ob.data.uv_layers.remove(ob.data.uv_layers[0])
    ob.data.uv_layers.new(name="UVMap")
    _cut_charts(ob)
    if part is not None:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.faces.ensure_lookup_table()
        own = [max(part[v.index] for v in f.verts) for f in bm.faces]
        for e in bm.edges:
            if len(e.link_faces) == 2 and own[e.link_faces[0].index] != own[e.link_faces[1].index]:
                e.seam = True
        bm.to_mesh(ob.data)
        bm.free()
    for i in range(1 if part is None else 5):
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.0)
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.average_islands_scale()
        bpy.ops.object.mode_set(mode="OBJECT")
        if part is not None and not _free_starved(ob, i == 4):
            break
    _enlarge_head(ob)
    for l in ob.data.uv_layers[0].data:
        l.uv = (l.uv[0], l.uv[1] * (1.0 - ATLAS_FREE))


def _free_starved(ob, last):
    """Where a chart had to be squeezed flat its cloth gets a chart of its own. How many faces were freed."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    uvl = bm.loops.layers.uv.active
    real = np.array([f.calc_area() for f in bm.faces])
    flat = np.zeros(len(real))
    for i, f in enumerate(bm.faces):
        u = [l[uvl].uv for l in f.loops]
        flat[i] = abs(sum((u[k] - u[0]).cross(u[k + 1] - u[0]) for k in range(1, len(u) - 1))) / 2
    r = flat / np.maximum(real, 1e-12)
    r /= np.average(r, weights=real)
    ed = np.array([(e.link_faces[0].index, e.link_faces[1].index) for e in bm.edges if len(e.link_faces) == 2 and not e.seam])
    poor = (r < 0.28).astype(float)
    print("STARVED %.1f%% of the cloth" % (100 * real[r < 0.28].sum() / real.sum()), flush=True)
    if last or real[r < 0.28].sum() < real.sum() * 0.006:
        bm.free()
        return 0
    # whole patches, not single triangles
    for _ in range(4):
        n, w = np.zeros(len(real)), np.zeros(len(real))
        for i, j in ((0, 1), (1, 0)):
            np.add.at(n, ed[:, i], poor[ed[:, j]])
            np.add.at(w, ed[:, i], 1)
        poor = 0.5 * poor + 0.5 * n / np.maximum(w, 1)
    out = poor > 0.33
    for e in bm.edges:
        if len(e.link_faces) == 2 and out[e.link_faces[0].index] != out[e.link_faces[1].index]:
            e.seam = True
    bm.to_mesh(ob.data)
    bm.free()
    return int(out.sum())


def _cut_charts(ob, rounds=40):
    """Seams for a few big pieces, as a tailor would cut them: every face goes with the side of the body
    it looks to, and gives in to its neighbours until no scraps are left."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    dirs = [Vector((math.sin(a), math.cos(a), 0.0)) for a in (k * math.tau / 4 for k in range(4))] + [Vector((0, 0, 1)), Vector((0, 0, -1))]
    n = len(bm.faces)
    pull = np.array([[max(0.0, f.normal.dot(d)) ** 2 * (0.8 if k > 3 else 1.0) for k, d in enumerate(dirs)] for f in bm.faces])
    ed = np.array([(e.link_faces[0].index, e.link_faces[1].index, e.calc_length()) for e in bm.edges if len(e.link_faces) == 2])
    a, b, w = ed[:, 0].astype(int), ed[:, 1].astype(int), ed[:, 2] / ed[:, 2].mean()
    lab = pull.argmax(1)
    for i in range(rounds):
        vote = np.zeros((n, 6))
        np.add.at(vote, (a, lab[b]), w)
        np.add.at(vote, (b, lab[a]), w)
        new = (vote + pull * 0.9).argmax(1)
        lab = np.where((np.arange(n) + i) % 2 == 0, new, lab)  # half at a time, or they flip for ever
    # what is still a scrap goes to the neighbour it shares most edge with
    for _ in range(4):
        root = np.arange(n)
        same = lab[a] == lab[b]
        for _k in range(200):
            m = np.minimum(root[a], root[b])
            old = root.copy()
            np.minimum.at(root, a[same], m[same])
            np.minimum.at(root, b[same], m[same])
            root = root[root]
            if (old == root).all():
                break
        size = np.bincount(root, minlength=n)
        small = size[root] < 60
        vote = np.zeros((n, 6))
        k = ~same
        np.add.at(vote, (root[a[k]], lab[b[k]]), w[k])
        np.add.at(vote, (root[b[k]], lab[a[k]]), w[k])
        has = vote[root].sum(1) > 0
        lab = np.where(small & has, vote[root].argmax(1), lab)
    for e in bm.edges:
        e.seam = bool(len(e.link_faces) == 2 and lab[e.link_faces[0].index] != lab[e.link_faces[1].index])
    print("CHARTS", len(set(root[~small])), "scraps", int(small.sum()), flush=True)
    bm.to_mesh(ob.data)
    bm.free()


def _enlarge_head(ob, k=1.8):
    """The camera gets close to faces: their charts get more of the picture."""
    me = ob.data
    uv = me.uv_layers[0].data
    root = list(range(len(me.polygons)))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    at = {}
    for p in me.polygons:
        for li in p.loop_indices:
            key = (me.loops[li].vertex_index, round(uv[li].uv[0], 5), round(uv[li].uv[1], 5))
            if key in at:
                root[find(p.index)] = find(at[key])
            else:
                at[key] = p.index
    z = {}
    for p in me.polygons:
        z.setdefault(find(p.index), []).append(p)
    for faces in z.values():
        area = sum(p.area for p in faces)
        if sum(p.center.z * p.area for p in faces) / max(area, 1e-9) > 1.5:
            for p in faces:
                for li in p.loop_indices:
                    uv[li].uv = uv[li].uv * k
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin=0.0025)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(raw, ob, size, ao_path):
    """Colour and tangent-space relief of the raw mesh onto the new skin; how much sky each fold sees."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 1
    sc.render.threads_mode = "FIXED"
    sc.render.threads = 4
    mat = bpy.data.materials.new("Soldier")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.9
    bsdf.inputs["Metallic"].default_value = 0.0
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    col = bpy.data.images.new("%s_col_%d" % (raw.name, size), size, size, alpha=False)
    nrm = bpy.data.images.new("%s_nrm_%d" % (raw.name, size), size, size, alpha=False)
    nrm.colorspace_settings.name = "Non-Color"
    tc = nt.nodes.new("ShaderNodeTexImage")
    tc.image = col
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = nrm
    # The raw materials show their bare colour, so that baking light plays no part.
    bare = []
    for m in raw.data.materials:
        rm = m.node_tree
        src = next(l.from_socket for l in rm.links if l.to_socket.name == "Base Color")
        out = next(n for n in rm.nodes if n.type == "OUTPUT_MATERIAL")
        surf = out.inputs["Surface"].links[0].from_socket
        em = rm.nodes.new("ShaderNodeEmission")
        rm.links.new(src, em.inputs["Color"])
        bare.append((rm, em, out, surf))
    bpy.ops.object.select_all(action="DESELECT")
    raw.hide_render = False
    raw.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    kw = dict(use_selected_to_active=True, cage_extrusion=0.022, max_ray_distance=0.05, margin=max(4, size // 128))
    nt.nodes.active = tc
    for rm, em, out, surf in bare:
        rm.links.new(em.outputs[0], out.inputs["Surface"])
    bpy.ops.object.bake(type="EMIT", **kw)
    for rm, em, out, surf in bare:
        rm.links.new(surf, out.inputs["Surface"])
    nt.nodes.active = tn
    bpy.ops.object.bake(type="NORMAL", **kw)
    ao = bpy.data.images.new("ao", size // 2, size // 2, alpha=False)
    ta = nt.nodes.new("ShaderNodeTexImage")
    ta.image = ao
    nt.nodes.active = ta
    raw.hide_render = True
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.light_settings.distance = 0.22
    sc.cycles.samples = 48
    _only(ob)
    bpy.ops.object.bake(type="AO", margin=4)
    ao.filepath_raw = str(ao_path)
    ao.file_format = "PNG"
    ao.save()
    nt.nodes.remove(ta)
    nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    for im in (col, nrm):
        im.pack()
