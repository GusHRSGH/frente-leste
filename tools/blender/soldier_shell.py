"""A clean skin for the TRELLIS soldiers (used by rig_trellis2_soldiers.py).

The generated mesh has doubled inner walls and splits along every texture seam, so reducing it
directly shattered the uniform. Here it is wrapped in a new closed shell, whatever cannot be seen
from outside is thrown away, the rest is reduced (the face keeps more), and the colour and relief
of the original are baked onto it.
"""
import bmesh
import bpy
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


def _remesh(raw, voxel):
    ob = raw.copy()
    ob.data = raw.data.copy()
    ob.name = raw.name + "_shell"
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.clear()
    _only(ob)
    ob.data.remesh_voxel_size = voxel
    ob.data.use_remesh_preserve_volume = True
    bpy.ops.object.voxel_remesh()
    return ob


def wrap(raw):
    """New closed shell around the raw mesh, without its hidden inner walls."""
    # As fine as it can be while still sealing the raw mesh's little holes: a man filled in is
    # some 0.11 m3, one that leaked is two thin walls with far less between them. When nothing
    # seals him (a hollow pack, say), the finest will do: the inner walls go below anyway.
    for voxel in (0.0045, 0.0055, 0.0065, 0.0075, 0.0045):
        ob = _remesh(raw, voxel)
        vol = _volume(ob)
        print("SHELL", raw.name, voxel, "%.3f m3" % vol, flush=True)
        if vol > 0.095 or voxel == 0.0045 and "tried" in raw:
            break
        raw["tried"] = 1
        bpy.data.objects.remove(ob, do_unlink=True)
    _decimate(ob, 60000)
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
    hidden = [f for f in bm.faces if f not in seen]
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
        if len(comp) < 60:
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
            k = 0.75  # the face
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


def unwrap(ob):
    _only(ob)
    while ob.data.uv_layers:
        ob.data.uv_layers.remove(ob.data.uv_layers[0])
    ob.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.003, area_weight=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    for l in ob.data.uv_layers[0].data:
        l.uv = (l.uv[0], l.uv[1] * (1.0 - ATLAS_FREE))


def bake(raw, ob, size):
    """Colour and tangent-space relief of the raw mesh onto the new skin."""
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
    # The raw material shows its bare colour, so that baking light plays no part.
    rm = raw.data.materials[0].node_tree
    src = next(l.from_socket for l in rm.links if l.to_socket.name == "Base Color")
    out = next(n for n in rm.nodes if n.type == "OUTPUT_MATERIAL")
    surf = out.inputs["Surface"].links[0].from_socket
    em = rm.nodes.new("ShaderNodeEmission")
    rm.links.new(src, em.inputs["Color"])
    bpy.ops.object.select_all(action="DESELECT")
    raw.hide_render = False
    raw.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    kw = dict(use_selected_to_active=True, cage_extrusion=0.022, max_ray_distance=0.05, margin=max(4, size // 128))
    nt.nodes.active = tc
    rm.links.new(em.outputs[0], out.inputs["Surface"])
    bpy.ops.object.bake(type="EMIT", **kw)
    rm.links.new(surf, out.inputs["Surface"])
    nt.nodes.active = tn
    bpy.ops.object.bake(type="NORMAL", **kw)
    nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    for im in (col, nrm):
        im.pack()
