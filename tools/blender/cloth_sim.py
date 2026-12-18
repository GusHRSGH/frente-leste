"""Real cloth on the soldiers: a garment cut from the body (uniform_lib.garment) is subdivided,
given slack, pinned where a belt, a cuff or a boot holds it, and dropped onto the body with
Blender's cloth solver. The result has true folds and drape:
- its large shape goes back onto the game garment (same vertices, so weights and UVs stay);
- its fine folds are baked into the garment's normal map and its creases into the colour
  (bake_from_hi).
"""
import bmesh
import bpy
from mathutils import Vector
from mathutils.kdtree import KDTree


def collider(src, name="Collider", exclude=()):
    """The body as a collision object in its own collection (cloth only collides with what the
    garment needs: the hanging hands would tear through the trousers)."""
    import uniform_lib as U
    me = src.data.copy()
    ob = bpy.data.objects.new(name, me)
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    col.objects.link(ob)
    if exclude:
        names = {g.index: g.name for g in src.vertex_groups}
        for g in src.vertex_groups:
            ob.vertex_groups.new(name=g.name)
        bm = bmesh.new()
        bm.from_mesh(me)
        deform = bm.verts.layers.deform.active
        drop = [v for v in bm.verts if U.starts(U.dominant(v, deform, names), exclude)]
        bmesh.ops.delete(bm, geom=drop, context="VERTS")
        bm.to_mesh(me)
        bm.free()
    ob["collection"] = col.name
    ob.matrix_world = src.matrix_world.copy()
    m = ob.modifiers.new("Collision", "COLLISION")
    ob.collision.thickness_outer = 0.004
    ob.collision.thickness_inner = 0.01
    ob.collision.cloth_friction = 8.0
    ob.hide_render = True
    return ob


def simulate(low, pin, tight=None, rest_fn=None, frames=36, shrink=-0.03, bending=0.4, mass=0.25,
             name=None, body=None, rest_smooth=20, grow=None, grow_max=-0.35, self_collide=False, off_min=0.007):
    """pin(co) -> 0..1 holds a vertex where it starts; tight(co, n) -> start position of a pinned
    vertex (a belt pulling the cloth in); slack(co) -> extra cloth (metres along the normal) in
    the rest shape. Returns the simulated high-resolution copy, and moves low's vertices onto it."""
    scene = bpy.context.scene
    me = low.data.copy()
    hi = bpy.data.objects.new(name or (low.name + "_hi"), me)
    scene.collection.objects.link(hi)
    hi.matrix_world = low.matrix_world.copy()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=1, use_grid_fill=True, smooth=0.0)
    bm.normal_update()
    # where the low mesh's vertices are now
    kd = KDTree(len(bm.verts))
    for v in bm.verts:
        kd.insert(v.co, v.index)
    kd.balance()
    low_map = [kd.find(v.co)[1] for v in low.data.vertices]
    orig = [v.co.copy() for v in bm.verts]
    nrm0 = [v.normal.copy() for v in bm.verts]
    weights = [pin(c) for c in orig]
    # Cloth is not skin: smooth the anatomy away (volume kept), then keep it off the body.
    smooth = list(orig)
    if rest_smooth > 0:
        rb = bm.copy()
        rb.verts.ensure_lookup_table()
        free = [v for v in rb.verts if not v.is_boundary and weights[v.index] == 0.0]
        for _ in range(rest_smooth):
            bmesh.ops.smooth_laplacian_vert(rb, verts=free, lambda_factor=0.6, lambda_border=0.0, use_x=True,
                                            use_y=True, use_z=True, preserve_volume=True)
        smooth = [v.co.copy() for v in rb.verts]
        rb.free()
    if body is not None:
        from mathutils.bvhtree import BVHTree
        bb = bmesh.new()
        bb.from_mesh(body.data)
        tree = BVHTree.FromBMesh(bb)
        bb.free()
        for i, p in enumerate(smooth):
            loc, n, _, _ = tree.find_nearest(p)
            if loc is not None and (p - loc).dot(n) < off_min:
                smooth[i] = loc + n * off_min
    start = list(smooth)
    rest = list(smooth)
    for i in range(len(orig)):
        if rest_fn is not None:
            rest[i] = rest_fn(smooth[i].copy(), nrm0[i])
        if tight is not None and weights[i] > 0.0:
            p = tight(orig[i], nrm0[i])
            start[i] = p if p is not None else orig[i]
    for i, v in enumerate(bm.verts):
        v.co = start[i]
    bm.to_mesh(me)
    bm.free()
    for m in list(hi.modifiers):
        hi.modifiers.remove(m)
    hi.vertex_groups.clear()
    g = hi.vertex_groups.new(name="pin")
    for i, w in enumerate(weights):
        if w > 0.0:
            g.add([i], w, "REPLACE")
    # extra cloth where it should gather (Blender ignores a rest shape key, but grows the
    # rest lengths through the shrink group with a negative factor)
    gg = hi.vertex_groups.new(name="grow")
    if grow is not None:
        for i, p in enumerate(smooth):
            w = grow(p)
            if w > 0.0:
                gg.add([i], w, "REPLACE")
    cl = hi.modifiers.new("Cloth", "CLOTH")
    s = cl.settings
    s.quality = 6
    s.mass = mass
    s.tension_stiffness = 40.0
    s.compression_stiffness = 40.0
    s.shear_stiffness = 6.0
    s.bending_stiffness = bending
    s.air_damping = 2.0
    s.vertex_group_mass = "pin"
    s.pin_stiffness = 2.0
    s.shrink_min = shrink
    s.shrink_max = grow_max
    s.vertex_group_shrink = "grow"
    c = cl.collision_settings
    c.distance_min = max(0.004, off_min - 0.004)
    c.collision_quality = 3
    c.use_self_collision = self_collide
    c.self_distance_min = 0.003
    if body is not None:
        c.collection = bpy.data.collections[body["collection"]]
    cl.point_cache.frame_start = 1
    cl.point_cache.frame_end = frames
    scene.frame_start = 1
    scene.frame_end = frames
    for f in range(1, frames + 1):
        scene.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = hi.evaluated_get(dg)
    cos = [v.co.copy() for v in ev.data.vertices]
    simmove = max((cos[i] - start[i]).length for i in range(len(cos)))
    print("cloth sim move from start %.3f m, grow verts %d" % (simmove, sum(1 for v in hi.data.vertices if any(g.group == gg.index for g in v.groups))))
    scene.frame_set(1)
    hi.modifiers.remove(cl)
    for i, p in enumerate(cos):
        hi.data.vertices[i].co = p
    hi.data.update()
    moved = 0.0
    for i, v in enumerate(low.data.vertices):
        p = cos[low_map[i]]
        moved = max(moved, (p - v.co).length)
        v.co = p
    low.data.update()
    print("cloth %s: %d verts, %d frames, largest move %.3f m" % (low.name, len(cos), frames, moved))
    return hi


def bake_from_hi(pairs, size=2048, name="uniform", extra_self=()):
    """pairs: [(hi, low)]: bake hi's procedural material (colour, folds, local occlusion) into one
    albedo and one normal map in the shared body UV layout, and give each low an image material.
    extra_self: low objects baked from their own procedural material (boots)."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 8
    alb = bpy.data.images.new(name + "_albedo", size, size, alpha=False)
    alb.generated_color = (0.3, 0.3, 0.3, 1.0)
    nrm = bpy.data.images.new(name + "_normal", size, size, alpha=False)
    nrm.generated_color = (0.5, 0.5, 1.0, 1.0)
    nrm.colorspace_settings.name = "Non-Color"
    finals = {}

    def final_mat(src_mat):
        if src_mat.name in finals:
            return finals[src_mat.name]
        rough = src_mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value
        m = bpy.data.materials.new(src_mat.name + "_baked")
        m.use_nodes = True
        nodes, links = m.node_tree.nodes, m.node_tree.links
        b = nodes["Principled BSDF"]
        b.inputs["Roughness"].default_value = rough
        ta = nodes.new("ShaderNodeTexImage")
        ta.image = alb
        links.new(ta.outputs["Color"], b.inputs["Base Color"])
        tn = nodes.new("ShaderNodeTexImage")
        tn.image = nrm
        nm = nodes.new("ShaderNodeNormalMap")
        links.new(tn.outputs["Color"], nm.inputs["Color"])
        links.new(nm.outputs["Normal"], b.inputs["Normal"])
        finals[src_mat.name] = m
        return m

    def target(ob, img):
        for m in ob.data.materials:
            n = m.node_tree.nodes.get("bake_target")
            if n is None:
                n = m.node_tree.nodes.new("ShaderNodeTexImage")
                n.name = "bake_target"
            n.image = img
            m.node_tree.nodes.active = n

    # while baking, each low object wears a bare material holding only the target image (an
    # image can't be read and written at once); the hi copies keep the procedural one
    tmp = bpy.data.materials.new("bake_tmp")
    tmp.use_nodes = True
    srcs = {}
    for hi, low in pairs:
        src = low.data.materials[0]
        srcs[low] = src
        low.data.materials.clear()
        low.data.materials.append(tmp)
        hi.data.materials.clear()
        hi.data.materials.append(src)
    for img, kind in ((alb, "DIFFUSE"), (nrm, "NORMAL")):
        for hi, low in pairs:
            target(low, img)
            bpy.ops.object.select_all(action="DESELECT")
            hi.select_set(True)
            low.select_set(True)
            bpy.context.view_layer.objects.active = low
            kw = dict(type=kind, use_selected_to_active=True, cage_extrusion=0.015, max_ray_distance=0.03,
                      margin=8, use_clear=False)
            if kind == "DIFFUSE":
                kw["pass_filter"] = {"COLOR"}
            else:
                kw["normal_space"] = "TANGENT"
            bpy.ops.object.bake(**kw)
    for hi, low in pairs:
        low.data.materials.clear()
        low.data.materials.append(final_mat(srcs[low]))
    # boots and the like: from themselves, then the same image material
    for ob in extra_self:
        src = ob.data.materials[0]
        for img, kind in ((alb, "DIFFUSE"), (nrm, "NORMAL")):
            target(ob, img)
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
            kw = dict(type=kind, margin=8, use_clear=False)
            if kind == "DIFFUSE":
                kw["pass_filter"] = {"COLOR"}
            else:
                kw["normal_space"] = "TANGENT"
            bpy.ops.object.bake(**kw)
        ob.data.materials.clear()
        ob.data.materials.append(final_mat(src))
    alb.pack()
    nrm.pack()
    for m in finals.values():
        t = m.node_tree.nodes.get("bake_target")
        if t is not None:
            m.node_tree.nodes.remove(t)
