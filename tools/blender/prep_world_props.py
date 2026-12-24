"""Raw TRELLIS 2 mesh (hundreds of thousands of triangles, colour in the vertices) -> game model:
a light mesh whose colour and small relief are baked into textures, so nothing goes blurry.

blender -b --factory-startup -P tools/blender/prep_world_props.py -- IN.glb OUT.glb HEIGHT TRIS [TEX] [YAW_DEG] [axis=h|w] [CUT]
CUT removes a ground sheet the model came with: that share of the height, from below.
HEIGHT is the finished size in metres along Z (axis=h) or along the longest side (axis=w).
"""
import math
import os
import sys

import bpy
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
IN, OUT, SIZE, TRIS = os.path.abspath(a[0]), os.path.abspath(a[1]), float(a[2]), int(a[3])
TEX = int(a[4]) if len(a) > 4 else 1024
YAW = float(a[5]) if len(a) > 5 else 0.0
AXIS = a[6] if len(a) > 6 else "h"
CUT = float(a[7]) if len(a) > 7 else 0.0

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=IN)
hi = [o for o in bpy.data.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in hi:
    o.select_set(True)
bpy.context.view_layer.objects.active = hi[0]
if len(hi) > 1:
    bpy.ops.object.join()
hi = bpy.context.view_layer.objects.active
hi.parent = None
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
hi.rotation_mode = "XYZ"
hi.rotation_euler = (0, 0, math.radians(YAW))
bpy.ops.object.transform_apply(rotation=True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=1e-5)
bpy.ops.object.mode_set(mode="OBJECT")

# Drop crumbs floating apart from the prop.
import bmesh
bm = bmesh.new()
bm.from_mesh(hi.data)
if CUT:
    zs = [v.co.z for v in bm.verts]
    z0 = min(zs) + (max(zs) - min(zs)) * CUT
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < z0], context="VERTS")
seen, islands = set(), []
for v in bm.verts:
    if v in seen:
        continue
    st, isl = [v], []
    seen.add(v)
    while st:
        q = st.pop()
        isl.append(q)
        for e in q.link_edges:
            w = e.other_vert(q)
            if w not in seen:
                seen.add(w)
                st.append(w)
    islands.append(isl)
big = max(len(i) for i in islands)
bmesh.ops.delete(bm, geom=[v for i in islands if len(i) < big * 0.002 for v in i], context="VERTS")
bm.to_mesh(hi.data)
bm.free()

vs = [v.co for v in hi.data.vertices]
lo = Vector([min(v[i] for v in vs) for i in range(3)])
up = Vector([max(v[i] for v in vs) for i in range(3)])
d = up - lo
k = SIZE / (d.z if AXIS == "h" else max(d.x, d.y))
for v in hi.data.vertices:
    v.co = Vector(((v.co.x - (lo.x + up.x) / 2) * k, (v.co.y - (lo.y + up.y) / 2) * k, (v.co.z - lo.z) * k))
hi.data.update()

low = hi.copy()
low.data = hi.data.copy()
bpy.context.scene.collection.objects.link(low)
bpy.ops.object.select_all(action="DESELECT")
low.select_set(True)
bpy.context.view_layer.objects.active = low
n = len(hi.data.polygons)
# The raw mesh is full of cracks: rebuild it as one closed skin first, so thinning it opens no holes.
low.data.remesh_voxel_size = max(d) * k / float(os.environ.get("CELLS", 280))  # few cells: a smooth heap
bpy.ops.object.voxel_remesh()
bpy.ops.object.modifier_add(type="TRIANGULATE")
bpy.ops.object.modifier_apply(modifier=low.modifiers[0].name)
if len(low.data.polygons) > TRIS:
    m = low.modifiers.new("d", "DECIMATE")
    m.ratio = TRIS / len(low.data.polygons)
    bpy.ops.object.modifier_apply(modifier="d")
for c in list(low.data.color_attributes):
    low.data.color_attributes.remove(c)
while low.data.uv_layers:
    low.data.uv_layers.remove(low.data.uv_layers[0])
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(50))
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=2.5 / TEX, area_weight=0.3)
bpy.ops.object.mode_set(mode="OBJECT")

name = os.path.splitext(os.path.basename(OUT))[0]
mh = bpy.data.materials.new("src")
mh.use_nodes = True
nt = mh.node_tree
nt.nodes.clear()
em = nt.nodes.new("ShaderNodeEmission")
om = nt.nodes.new("ShaderNodeOutputMaterial")
at = nt.nodes.new("ShaderNodeVertexColor")
at.layer_name = hi.data.color_attributes[0].name
nt.links.new(at.outputs["Color"], em.inputs["Color"])
nt.links.new(em.outputs[0], om.inputs["Surface"])
hi.data.materials.clear()
hi.data.materials.append(mh)

ml = bpy.data.materials.new(name)
ml.use_nodes = True
nl = ml.node_tree
bs = nl.nodes["Principled BSDF"]
bs.inputs["Roughness"].default_value = 0.9
ml.use_backface_culling = True
low.data.materials.clear()
low.data.materials.append(ml)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 4
sc.render.bake.use_selected_to_active = True
sc.render.bake.cage_extrusion = max(d) * k * 0.02
sc.render.bake.max_ray_distance = max(d) * k * 0.05
sc.render.bake.margin = 6
hi.select_set(True)
low.select_set(True)
bpy.context.view_layer.objects.active = low
imgs = {}
for kind, noncol in (("col", False), ("nrm", True)):
    im = bpy.data.images.new("%s_%s" % (name, kind), TEX, TEX, alpha=False)
    im.colorspace_settings.name = "Non-Color" if noncol else "sRGB"
    t = nl.nodes.new("ShaderNodeTexImage")
    t.image = im
    nl.nodes.active = t
    bpy.ops.object.bake(type="NORMAL" if noncol else "EMIT")
    im.pack()
    imgs[kind] = t
nl.links.new(imgs["col"].outputs["Color"], bs.inputs["Base Color"])
nm = nl.nodes.new("ShaderNodeNormalMap")
nl.links.new(imgs["nrm"].outputs["Color"], nm.inputs["Color"])
nl.links.new(nm.outputs["Normal"], bs.inputs["Normal"])
bpy.data.objects.remove(hi)
low.name = name
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_image_format="JPEG", export_image_quality=88, export_yup=True)
print("PREP %s %d -> %d tris, %.2f x %.2f x %.2f m, %d KB" % (name, n, len(low.data.polygons), *low.dimensions, os.path.getsize(OUT) // 1024))
