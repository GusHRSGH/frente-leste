"""Clothes cut from the MakeHuman body: a garment is a copy of the body's skin over one region,
pushed out by the cloth's thickness and smoothed, so it keeps the body's bone weights and UVs
(all garments share the body's UV layout, so one baked texture serves the whole uniform).

Coordinates are Blender's (Z up), in the game's rest pose: arms hanging, man facing +Y
(= -Z in Godot). Heights are the game skeleton's (body_mesh.gd).
"""
import math

import bmesh
import bpy
from mathutils import Vector

HANDS = ("hand_", "f0_", "f1_")
ARMS = ("upperarm_", "forearm_")
LEGS = ("thigh_", "shin_")
FEET = ("foot_",)


def group_names(ob):
    return {g.index: g.name for g in ob.vertex_groups}


def dominant(v, deform, names):
    best, bw = "", -1.0
    for gi, w in v[deform].items():
        if w > bw:
            best, bw = names.get(gi, ""), w
    return best


def starts(name, prefixes):
    return any(name.startswith(p) for p in prefixes)


def _copy_object(src, name):
    me = src.data.copy()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for g in src.vertex_groups:
        ob.vertex_groups.new(name=g.name)
    ob.matrix_world = src.matrix_world.copy()
    return ob


def attach(ob, arm):
    ob.parent = arm
    for m in list(ob.modifiers):
        ob.modifiers.remove(m)
    mod = ob.modifiers.new("Skeleton", "ARMATURE")
    mod.object = arm


def garment(body, arm, name, keep, offset, smooth=None, mat=None, shape=None):
    """keep(co, bone) -> bool picks the body's vertices; offset(co, bone) is how far the cloth
    stands off the skin along the normal; smooth(co, bone) -> iterations softens features
    (toes under a boot); shape(co, bone, normal) may return a final position."""
    ob = _copy_object(body, name)
    names = group_names(ob)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    deform = bm.verts.layers.deform.active
    bm.normal_update()
    bone = {v: dominant(v, deform, names) for v in bm.verts}
    drop = [v for v in bm.verts if not keep(v.co, bone[v])]
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    if smooth is not None:
        for it in range(40):
            sel = [v for v in bm.verts if smooth(v.co, bone[v]) > it]
            if not sel:
                break
            bmesh.ops.smooth_vert(bm, verts=sel, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.normal_update()
        # (re-read normals of the smoothed surface; the rest keep the body's)
    for v in bm.verts:
        n = v.normal.copy()
        v.co = v.co + n * offset(v.co, bone[v])
        if shape is not None:
            p = shape(v.co, bone[v], n)
            if p is not None:
                v.co = p
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.materials.clear()
    if mat is not None:
        ob.data.materials.append(mat)
    attach(ob, arm)
    return ob


def strip_body(body, keep):
    """Delete the skin under the clothes (it would poke through when the joints bend)."""
    names = group_names(body)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    deform = bm.verts.layers.deform.active
    drop = [v for v in bm.verts if not keep(v.co, dominant(v, deform, names))]
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    bm.to_mesh(body.data)
    bm.free()


def level_rim(ob, select, z):
    """Put the open edge picked by select(co) at one height, so a cut hem is straight instead
    of following the body's vertex rows."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    n = 0
    for v in bm.verts:
        if v.is_boundary and select(v.co):
            v.co.z = z
            n += 1
    bm.to_mesh(ob.data)
    bm.free()
    return n


def shape_rim(ob, select, place):
    """Move the open edge picked by select(co) to place(co) (a smooth cut line)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for v in bm.verts:
        if v.is_boundary and select(v.co):
            v.co = place(v.co)
    bm.to_mesh(ob.data)
    bm.free()


def extrude_rim(ob, select, lift, push, mat_index):
    """Extrude the open rim picked by select(co) (the neck hole) into a collar band: up by
    `lift` and out from the vertical axis by `push`. The new faces take material mat_index."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    edges = [e for e in bm.edges if e.is_boundary and all(select(v.co) for v in e.verts)]
    if not edges:
        bm.free()
        return 0
    cx = sum((v.co.x for e in edges for v in e.verts)) / (2 * len(edges))
    cy = sum((v.co.y for e in edges for v in e.verts)) / (2 * len(edges))
    res = bmesh.ops.extrude_edge_only(bm, edges=edges)
    new_verts = [g for g in res["geom"] if isinstance(g, bmesh.types.BMVert)]
    for v in new_verts:
        d = Vector((v.co.x - cx, v.co.y - cy, 0.0))
        if d.length > 1e-6:
            d.normalize()
        v.co = v.co + Vector((0.0, 0.0, lift)) + d * push
    for f in [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)]:
        f.material_index = mat_index
    bm.to_mesh(ob.data)
    bm.free()
    return len(new_verts)


def _mesh_object(name, verts, faces, arm, weights, mat):
    """A new skinned object: weights[i] = {bone: w}."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    groups = {}
    for i, w in enumerate(weights):
        for bn, x in w.items():
            if bn not in groups:
                groups[bn] = ob.vertex_groups.new(name=bn)
            groups[bn].add([i], x, "REPLACE")
    if mat is not None:
        me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    attach(ob, arm)
    return ob


def tube(rings, closed_start=False, closed_end=False):
    """rings: lists of points (same count). Returns verts, faces."""
    n = len(rings[0])
    verts = [p for r in rings for p in r]
    faces = []
    for i in range(len(rings) - 1):
        for j in range(n):
            j2 = (j + 1) % n
            faces.append((i * n + j, i * n + j2, (i + 1) * n + j2, (i + 1) * n + j))
    if closed_start:
        c = len(verts)
        verts.append(sum(rings[0], Vector()) / n)
        for j in range(n):
            faces.append((c, (j + 1) % n, j))
    if closed_end:
        c = len(verts)
        verts.append(sum(rings[-1], Vector()) / n)
        base = (len(rings) - 1) * n
        for j in range(n):
            faces.append((c, base + j, base + (j + 1) % n))
    return verts, faces


def collar_band(tunic, arm, centre, top_z, mat, seg=28, top_r=0.064, select=lambda co: co.z > 1.38):
    """A standing collar round the neck: its foot hugs the tunic's neck hole (picked by
    select), its top runs along the smooth line top_z(angle). Two walls and a rolled top."""
    rim = [v.co.copy() for v in tunic.data.vertices
           if select(v.co) and math.hypot(v.co.x - centre.x, v.co.y - centre.y) < 0.11]
    # only the true boundary verts
    bm = bmesh.new()
    bm.from_mesh(tunic.data)
    rim = [v.co.copy() for v in bm.verts if v.is_boundary and select(v.co)]
    bm.free()
    if not rim:
        return None
    outer_b, outer_t, inner_t, inner_b = [], [], [], []
    for j in range(seg):
        a = math.tau * j / seg
        d = Vector((math.cos(a), math.sin(a), 0.0))
        # rim verts within this sector
        best = None
        for c in rim:
            dc = Vector((c.x - centre.x, c.y - centre.y, 0.0))
            if dc.length < 1e-5:
                continue
            ang = abs(math.atan2(dc.x * d.y - dc.y * d.x, dc.dot(d)))
            if ang < math.tau / seg * 1.2:
                if best is None or c.z < best.z:
                    best = c
        if best is None:
            best = Vector((centre.x + d.x * 0.075, centre.y + d.y * 0.075, 1.44))
        r_b = math.hypot(best.x - centre.x, best.y - centre.y) + 0.008
        zb = best.z - 0.008
        zt = top_z(a)
        cen = Vector((centre.x, centre.y, 0.0))
        outer_b.append(cen + d * r_b + Vector((0, 0, zb)))
        outer_t.append(cen + d * (top_r + 0.004) + Vector((0, 0, zt)))
        inner_t.append(cen + d * (top_r - 0.002) + Vector((0, 0, zt - 0.004)))
        inner_b.append(cen + d * (top_r - 0.004) + Vector((0, 0, zb + 0.01)))
    verts, faces = tube([outer_b, outer_t, inner_t, inner_b])
    weights = []
    for v in verts:
        k = max(0.0, min(1.0, (v.z - 1.42) / 0.08))
        weights.append({"neck": 0.35 + 0.6 * k, "chest": 0.65 - 0.6 * k})
    return _mesh_object("Collar", verts, faces, arm, weights, mat)


def boot_foot(arm, x0, mat, name, seg=20):
    """The foot of a marching boot: superelliptic sections from heel to toe cap, the top of
    the heel high enough to swallow the shaft's lower rim."""
    rings = []
    ys = [-0.095, -0.085, -0.06, -0.02, 0.03, 0.08, 0.12, 0.155, 0.18, 0.2, 0.212, 0.22]
    for y in ys:
        t = (y + 0.095) / 0.315
        half_w = 0.040 + 0.012 * math.sin(math.pi * min(1.0, t * 1.15))
        top = 0.175 - 0.105 * max(0.0, min(1.0, (t - 0.25) / 0.55))
        bot = -0.012
        if y < -0.07:  # rounded heel
            k = (y + 0.07) / -0.025
            half_w *= 1.0 - 0.25 * k * k
            bot += 0.004 * k
        if t > 0.78:  # toe cap
            k = math.sqrt(max(0.0, 1.0 - ((t - 0.78) / 0.22) ** 2))
            half_w *= 0.35 + 0.65 * k
            top = bot + 0.012 + (top - bot - 0.012) * (0.4 + 0.6 * k)
        zc, hz = (top + bot) / 2, (top - bot) / 2
        ring = []
        for j in range(seg):
            a = math.tau * j / seg
            c, s = math.cos(a), math.sin(a)
            p = 2.6
            px = half_w * math.copysign(abs(c) ** (2 / p), c)
            pz = hz * math.copysign(abs(s) ** (2 / p), s)
            ring.append(Vector((x0 + px, y, zc + pz)))
        rings.append(ring)
    verts, faces = tube(rings, True, True)
    side = "l" if x0 < 0 else "r"
    weights = []
    for v in verts:
        k = max(0.0, min(1.0, (v.z - 0.09) / 0.08))
        weights.append({"foot_" + side: 1.0 - 0.6 * k, "shin_" + side: 0.6 * k})
    return _mesh_object(name, verts, faces, arm, weights, mat)


# ------------------------------------------------------------ materials


def srgb(c):
    """Game colours are sRGB; Blender node colours are linear."""
    def ch(x):
        return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    return (ch(c[0]), ch(c[1]), ch(c[2]), 1.0)


def plain(name, rgb, rough=0.85, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = srgb(rgb)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


def _gauss_z(nodes, links, pos_z, centre, width):
    """exp(-((z - c) / w)^2) as nodes."""
    sub = nodes.new("ShaderNodeMath")
    sub.operation = "SUBTRACT"
    links.new(pos_z, sub.inputs[0])
    sub.inputs[1].default_value = centre
    div = nodes.new("ShaderNodeMath")
    div.operation = "DIVIDE"
    links.new(sub.outputs[0], div.inputs[0])
    div.inputs[1].default_value = width
    sq = nodes.new("ShaderNodeMath")
    sq.operation = "MULTIPLY"
    links.new(div.outputs[0], sq.inputs[0])
    links.new(div.outputs[0], sq.inputs[1])
    neg = nodes.new("ShaderNodeMath")
    neg.operation = "MULTIPLY"
    links.new(sq.outputs[0], neg.inputs[0])
    neg.inputs[1].default_value = -1.0
    ex = nodes.new("ShaderNodeMath")
    ex.operation = "EXPONENT"
    links.new(neg.outputs[0], ex.inputs[0])
    return ex.outputs[0]


def cloth(name, rgb, fibre=0.07, mottle=0.1, dust=0.0, dust_top=0.5, folds=1.0, rough=0.93,
          leather=False, sweat=0.0, ao=0.0, wear=0.0, seams=()):
    """Procedural wool / leather, baked to the shared uniform texture later.
    - fibre: fine noise of the weave; mottle: blotchy dye differences
    - dust: summer dust climbing from the boots up to dust_top (metres)
    - folds: wrinkle bands at the elbows, knees and waist (bump, baked to the normal map)
    """
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = nodes["Principled BSDF"]
    geo = nodes.new("ShaderNodeNewGeometry")
    sep = nodes.new("ShaderNodeSeparateXYZ")
    links.new(geo.outputs["Position"], sep.inputs[0])
    z = sep.outputs["Z"]

    fine = nodes.new("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value = 260.0 if not leather else 90.0
    fine.inputs["Detail"].default_value = 3.0
    links.new(geo.outputs["Position"], fine.inputs["Vector"])
    blot = nodes.new("ShaderNodeTexNoise")
    blot.inputs["Scale"].default_value = 7.0
    blot.inputs["Detail"].default_value = 2.0
    links.new(geo.outputs["Position"], blot.inputs["Vector"])

    # value = 1 + fibre*(fine-0.5)*2 + mottle*(blot-0.5)*2
    def centred(out, k):
        a = nodes.new("ShaderNodeMath")
        a.operation = "SUBTRACT"
        links.new(out, a.inputs[0])
        a.inputs[1].default_value = 0.5
        b = nodes.new("ShaderNodeMath")
        b.operation = "MULTIPLY"
        links.new(a.outputs[0], b.inputs[0])
        b.inputs[1].default_value = 2.0 * k
        return b.outputs[0]

    s1 = nodes.new("ShaderNodeMath")
    s1.operation = "ADD"
    links.new(centred(fine.outputs["Fac"], fibre), s1.inputs[0])
    links.new(centred(blot.outputs["Fac"], mottle), s1.inputs[1])
    s2 = nodes.new("ShaderNodeMath")
    s2.operation = "ADD"
    links.new(s1.outputs[0], s2.inputs[0])
    s2.inputs[1].default_value = 1.0
    base = nodes.new("ShaderNodeMix")
    base.data_type = "RGBA"
    base.blend_type = "MULTIPLY"
    base.inputs["Factor"].default_value = 1.0
    base.inputs[6].default_value = srgb(rgb)
    comb = nodes.new("ShaderNodeCombineXYZ")
    for i in range(3):
        links.new(s2.outputs[0], comb.inputs[i])
    links.new(comb.outputs[0], base.inputs[7])
    col = base.outputs[2]

    if dust > 0.0:
        # 1 at the ground, 0 at dust_top, broken up by the blotch noise
        mr = nodes.new("ShaderNodeMapRange")
        links.new(z, mr.inputs["Value"])
        mr.inputs["From Min"].default_value = 0.0
        mr.inputs["From Max"].default_value = dust_top
        mr.inputs["To Min"].default_value = dust
        mr.inputs["To Max"].default_value = 0.0
        brk = nodes.new("ShaderNodeMath")
        brk.operation = "MULTIPLY"
        links.new(mr.outputs[0], brk.inputs[0])
        links.new(blot.outputs["Fac"], brk.inputs[1])
        brk2 = nodes.new("ShaderNodeMath")
        brk2.operation = "MULTIPLY"
        links.new(brk.outputs[0], brk2.inputs[0])
        brk2.inputs[1].default_value = 1.6
        dm = nodes.new("ShaderNodeMix")
        dm.data_type = "RGBA"
        links.new(brk2.outputs[0], dm.inputs["Factor"])
        links.new(col, dm.inputs[6])
        dm.inputs[7].default_value = srgb((0.56, 0.5, 0.41))
        col = dm.outputs[2]

    if sweat > 0.0:
        # darker under the arms and down the back
        g = _gauss_z(nodes, links, z, 1.33, 0.07)
        sw = nodes.new("ShaderNodeMath")
        sw.operation = "MULTIPLY"
        links.new(g, sw.inputs[0])
        sw.inputs[1].default_value = sweat
        sm = nodes.new("ShaderNodeMix")
        sm.data_type = "RGBA"
        sm.blend_type = "MULTIPLY"
        links.new(sw.outputs[0], sm.inputs["Factor"])
        links.new(col, sm.inputs[6])
        sm.inputs[7].default_value = (0.55, 0.55, 0.55, 1.0)
        col = sm.outputs[2]

    if wear > 0.0:
        # fold ridges rub pale and dusty, the hollows between them keep the dye
        pt = nodes.new("ShaderNodeMapRange")
        links.new(geo.outputs["Pointiness"], pt.inputs["Value"])
        pt.inputs["From Min"].default_value = 0.5
        pt.inputs["From Max"].default_value = 0.56
        pt.inputs["To Min"].default_value = 0.0
        pt.inputs["To Max"].default_value = wear
        wm = nodes.new("ShaderNodeMix")
        wm.data_type = "RGBA"
        links.new(pt.outputs[0], wm.inputs["Factor"])
        links.new(col, wm.inputs[6])
        wm.inputs[7].default_value = srgb(tuple(min(1.0, c * 1.35 + 0.05) for c in rgb))
        col = wm.outputs[2]
    for line in seams:
        # a stitched seam: a thin darker line where line(x, y, z) crosses zero
        sepx = sep
        f = line(nodes, links, sepx)
        dm = nodes.new("ShaderNodeMix")
        dm.data_type = "RGBA"
        dm.blend_type = "MULTIPLY"
        links.new(f, dm.inputs["Factor"])
        links.new(col, dm.inputs[6])
        dm.inputs[7].default_value = (0.55, 0.55, 0.55, 1.0)
        col = dm.outputs[2]
    if ao > 0.0:
        # creases and folds darken (only this object's own geometry: baked from the cloth sim)
        occ = nodes.new("ShaderNodeAmbientOcclusion")
        occ.only_local = True
        occ.samples = 16
        occ.inputs["Distance"].default_value = 0.03
        am = nodes.new("ShaderNodeMix")
        am.data_type = "RGBA"
        am.blend_type = "MULTIPLY"
        am.inputs["Factor"].default_value = ao
        links.new(col, am.inputs[6])
        links.new(occ.outputs["Color"], am.inputs[7])
        col = am.outputs[2]
    links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    if leather:
        bsdf.inputs["Roughness"].default_value = 0.55

    # Folds: bands around the limbs, strongest at the joints, plus a fine cloth grain.
    wave = nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "Z"
    wave.inputs["Scale"].default_value = 9.0
    wave.inputs["Distortion"].default_value = 9.0
    wave.inputs["Detail"].default_value = 3.0
    wave.inputs["Detail Scale"].default_value = 1.5
    links.new(geo.outputs["Position"], wave.inputs["Vector"])
    mask = None
    for c, w in ((1.135, 0.06), (0.47, 0.07), (0.95, 0.05), (1.36, 0.05), (0.33, 0.05)):
        g = _gauss_z(nodes, links, z, c, w)
        if mask is None:
            mask = g
        else:
            add = nodes.new("ShaderNodeMath")
            add.operation = "ADD"
            links.new(mask, add.inputs[0])
            links.new(g, add.inputs[1])
            mask = add.outputs[0]
    fold = nodes.new("ShaderNodeMath")
    fold.operation = "MULTIPLY"
    links.new(wave.outputs["Fac"], fold.inputs[0])
    links.new(mask, fold.inputs[1])
    grain = nodes.new("ShaderNodeMath")
    grain.operation = "MULTIPLY_ADD"
    links.new(fine.outputs["Fac"], grain.inputs[0])
    grain.inputs[1].default_value = 0.08
    links.new(fold.outputs[0], grain.inputs[2])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.6 * folds
    bump.inputs["Distance"].default_value = 0.004
    links.new(grain.outputs[0], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    m["baked"] = True
    return m


def seam_line(axis, value, width=0.0018, zmin=-9.0, zmax=9.0, side=None):
    """A seam for cloth(seams=...): the plane axis == value (axis 'X', 'Y' or 'Z'), limited to
    zmin..zmax, and to side > 0 / < 0 of Y (front / back) when side is given."""
    def build(nodes, links, sep):
        a = nodes.new("ShaderNodeMath")
        a.operation = "SUBTRACT"
        links.new(sep.outputs[axis], a.inputs[0])
        a.inputs[1].default_value = value
        b = nodes.new("ShaderNodeMath")
        b.operation = "ABSOLUTE"
        links.new(a.outputs[0], b.inputs[0])
        m = nodes.new("ShaderNodeMapRange")
        links.new(b.outputs[0], m.inputs["Value"])
        m.inputs["From Min"].default_value = width * 0.4
        m.inputs["From Max"].default_value = width
        m.inputs["To Min"].default_value = 1.0
        m.inputs["To Max"].default_value = 0.0
        out = m.outputs[0]
        for lo, hi in ((zmin, None), (None, zmax)):
            c = nodes.new("ShaderNodeMath")
            c.operation = "GREATER_THAN" if lo is not None else "LESS_THAN"
            links.new(sep.outputs["Z"], c.inputs[0])
            c.inputs[1].default_value = lo if lo is not None else hi
            k = nodes.new("ShaderNodeMath")
            k.operation = "MULTIPLY"
            links.new(out, k.inputs[0])
            links.new(c.outputs[0], k.inputs[1])
            out = k.outputs[0]
        if side is not None:
            c = nodes.new("ShaderNodeMath")
            c.operation = "GREATER_THAN" if side > 0 else "LESS_THAN"
            links.new(sep.outputs["Y"], c.inputs[0])
            c.inputs[1].default_value = 0.0
            k = nodes.new("ShaderNodeMath")
            k.operation = "MULTIPLY"
            links.new(out, k.inputs[0])
            links.new(c.outputs[0], k.inputs[1])
            out = k.outputs[0]
        return out
    return build


def bake_uniform(objects, size=2048, name="uniform"):
    """Bake every procedural (cloth) material of these objects into one albedo and one normal
    texture in the shared body UV layout, then swap the materials for image-based ones."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    alb = bpy.data.images.new(name + "_albedo", size, size, alpha=False)
    alb.generated_color = (0.3, 0.3, 0.3, 1.0)
    nrm = bpy.data.images.new(name + "_normal", size, size, alpha=False)
    nrm.generated_color = (0.5, 0.5, 1.0, 1.0)
    nrm.colorspace_settings.name = "Non-Color"
    mats = []
    every = []  # Cycles wants a target image in every material of a baked object
    for ob in objects:
        for m in ob.data.materials:
            if m is not None and m not in every:
                every.append(m)
                if m.get("baked"):
                    mats.append(m)
    if not mats:
        return

    def set_target(img):
        for m in every:
            nodes = m.node_tree.nodes
            n = nodes.get("bake_target") or nodes.new("ShaderNodeTexImage")
            n.name = "bake_target"
            n.image = img
            nodes.active = n

    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    set_target(alb)
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, margin=6, use_clear=False)
    set_target(nrm)
    bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", margin=6, use_clear=False)
    alb.pack()
    nrm.pack()
    for m in mats:
        rough = m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value
        m.node_tree.nodes.clear()
        nodes, links = m.node_tree.nodes, m.node_tree.links
        out = nodes.new("ShaderNodeOutputMaterial")
        b = nodes.new("ShaderNodeBsdfPrincipled")
        b.inputs["Roughness"].default_value = rough
        links.new(b.outputs[0], out.inputs[0])
        ta = nodes.new("ShaderNodeTexImage")
        ta.image = alb
        links.new(ta.outputs["Color"], b.inputs["Base Color"])
        tn = nodes.new("ShaderNodeTexImage")
        tn.image = nrm
        nm = nodes.new("ShaderNodeNormalMap")
        links.new(tn.outputs["Color"], nm.inputs["Color"])
        links.new(nm.outputs["Normal"], b.inputs["Normal"])
        m["baked"] = False
