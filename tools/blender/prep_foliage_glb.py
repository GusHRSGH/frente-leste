"""Optimize a Poly Haven glTF foliage/tree asset for Godot 4.3 RTS MultiMesh usage:
- Imports .gltf with all PBR textures
- Keeps only the largest/primary object if the asset is a multi-variant set (or joins clean parts)
- Centers X/Y at origin and grounds min Z = 0
- Scales to real-world target height (metres)
- Decimates gently to RTS triangle budget while preserving UVs and alpha-card materials
- Downscales oversized textures (>512px) so the exported .glb stays compact
- Exports single self-contained .glb

Usage:
blender -b -P tools/blender/prep_foliage_glb.py -- input.gltf output.glb target_height max_tris
"""
import os
import sys
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
IN_GLTF = os.path.abspath(args[0])
OUT_GLB = os.path.abspath(args[1])
TARGET_H = float(args[2]) if len(args) > 2 else 2.0
MAX_TRIS = int(args[3]) if len(args) > 3 else 2000

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=IN_GLTF)

meshes = [o for o in bpy.data.objects if o.type == "MESH"]
assert meshes, f"No mesh found in {IN_GLTF}"

# If Poly Haven asset packs multiple separate variants side-by-side (e.g. 5 bushes/rocks in a row),
# pick the single most central/representative variant so MultiMesh instances one clean plant!
if len(meshes) > 1:
    # Check if objects are spatially separated horizontally (variant set) vs hierarchical parts (trunk + leaves)
    xs = sorted(o.matrix_world.translation.x for o in meshes)
    spread = xs[-1] - xs[0]
    if spread > 1.2 and len(meshes) <= 12:
        # Pick the object closest to median X with decent size
        med_x = xs[len(xs) // 2]
        keep = min(meshes, key=lambda o: abs(o.matrix_world.translation.x - med_x))
        for o in list(meshes):
            if o != keep:
                bpy.data.objects.remove(o, do_unlink=True)
        meshes = [keep]

# Apply transforms and join remaining parts into 1 single Mesh for Godot MultiMesh compatibility
bpy.ops.object.select_all(action="DESELECT")
for m in meshes:
    m.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
if len(meshes) > 1:
    bpy.ops.object.join()

obj = bpy.context.view_layer.objects.active
obj.name = os.path.splitext(os.path.basename(OUT_GLB))[0]

# Compute bounds, center X/Y, ground Z=0, scale to TARGET_H
bbox = [obj.matrix_world @ Vector(b) for b in obj.bound_box]
min_x = min(v.x for v in bbox)
max_x = max(v.x for v in bbox)
min_y = min(v.y for v in bbox)
max_y = max(v.y for v in bbox)
min_z = min(v.z for v in bbox)
max_z = max(v.z for v in bbox)
cur_h = max(0.01, max_z - min_z)
scale_f = TARGET_H / cur_h

cx = (min_x + max_x) * 0.5
cy = (min_y + max_y) * 0.5
obj.location = Vector((-cx * scale_f, -cy * scale_f, -min_z * scale_f))
obj.scale = Vector((scale_f, scale_f, scale_f))
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# Decimate firmly to true RTS triangle budget (no 8% floor that leaves 100k-tri trees!)
polys = len(obj.data.polygons)
if polys > MAX_TRIS:
    mod = obj.modifiers.new("DecimateRTS", "DECIMATE")
    mod.ratio = max(0.003, float(MAX_TRIS) / float(polys))
    bpy.ops.object.modifier_apply(modifier=mod.name)
    print(f"Decimated {polys} -> {len(obj.data.polygons)} polys")

# Downscale textures to <= 512px to keep .glb & exe lean (<1 MB each)
for img in bpy.data.images:
    try:
        if img.size[0] > 512 or img.size[1] > 512:
            img.scale(min(512, img.size[0]), min(512, img.size[1]))
    except Exception:
        pass

# Ensure alpha-tested foliage materials use CLIP (Alpha Scissor in Godot)
for mat in bpy.data.materials:
    if mat.use_nodes:
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                if node.inputs["Alpha"].is_linked:
                    mat.blend_method = "CLIP"
                    mat.alpha_threshold = 0.45

bpy.ops.object.select_all(action="DESELECT")
obj.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,
    export_format="GLB",
    use_selection=True,
    export_apply=True,
    export_materials="EXPORT",
    export_image_format="WEBP",
    export_image_quality=78,
    export_yup=True,
)
print(f"EXPORTED {OUT_GLB} (polys={len(obj.data.polygons)})")
