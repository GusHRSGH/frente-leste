"""Optimize and normalize a static AI-generated prop .glb (from ComfyUI TRELLIS 2)
for Godot 4.3: centered X/Y, grounded at Z=0, scaled to target height, decimated.

Usage:
blender -b -P tools/blender/prep_ai_prop.py -- input.glb output.glb target_height max_tris [yaw_deg]
"""
import math
import os
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
IN_GLB = os.path.abspath(args[0])
OUT_GLB = os.path.abspath(args[1])
TARGET_H = float(args[2]) if len(args) > 2 else 1.5
MAX_TRIS = int(args[3]) if len(args) > 3 else 8000
YAW_DEG = float(args[4]) if len(args) > 4 else 0.0

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=IN_GLB)

meshes = [o for o in bpy.data.objects if o.type == "MESH"]
assert meshes, "No mesh found in input GLB"

for o in meshes:
    mat_w = o.matrix_world.copy()
    o.parent = None
    o.matrix_world = mat_w
for o in list(bpy.data.objects):
    if o not in meshes:
        bpy.data.objects.remove(o, do_unlink=True)

bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
ob.name = "Prop"

bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
ob.rotation_mode = "XYZ"
if abs(YAW_DEG) > 1e-4:
    ob.rotation_euler = (0.0, 0.0, math.radians(YAW_DEG))
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

coords = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
min_x, max_x = min(c.x for c in coords), max(c.x for c in coords)
min_y, max_y = min(c.y for c in coords), max(c.y for c in coords)
min_z, max_z = min(c.z for c in coords), max(c.z for c in coords)
scale = TARGET_H / max(1e-4, max_z - min_z)

ob.location = Vector((-(min_x + max_x) * 0.5, -(min_y + max_y) * 0.5, -min_z))
bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
ob.scale = (scale, scale, scale)
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

cur_polys = len(ob.data.polygons)
if cur_polys > MAX_TRIS:
    dec = ob.modifiers.new("AutoDecimate", "DECIMATE")
    dec.decimate_type = "COLLAPSE"
    dec.ratio = float(MAX_TRIS) / float(cur_polys)
    bpy.ops.object.modifier_apply(modifier=dec.name)
    print(f"Decimated {cur_polys} -> {len(ob.data.polygons)} polygons")

os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,
    export_format="GLB",
    use_selection=False,
    export_apply=False,
    export_image_format="JPEG",
    export_animations=False,
)
print(f"Exported prop: {OUT_GLB} (h={TARGET_H}m, polys={len(ob.data.polygons)})")
