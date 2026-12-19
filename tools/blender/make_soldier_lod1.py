"""Batch-generate lightweight HQ LOD1 (~3000 tris) rigged .glb meshes from all
existing HQ AI soldier .glb files in assets/models/soldiers/, preserving the exact
39-bone Skeleton, vertex weights, and vertex colors (Color attribute).

Usage:
blender -b -P tools/blender/make_soldier_lod1.py
"""
import glob
import os
import bpy

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SOLDIER_DIR = os.path.join(REPO, "assets", "models", "soldiers")
TARGET_FACES = 3000

glbs = sorted(
    p for p in glob.glob(os.path.join(SOLDIER_DIR, "*.glb"))
    if not p.endswith("_lod1.glb")
)

for src in glbs:
    base = os.path.splitext(src)[0]
    dst = base + "_lod1.glb"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    for m in meshes:
        polys = len(m.data.polygons)
        if polys > TARGET_FACES:
            bpy.ops.object.select_all(action="DESELECT")
            bpy.context.view_layer.objects.active = m
            m.select_set(True)
            mod = m.modifiers.new("DecimateLOD1", "DECIMATE")
            mod.ratio = max(0.05, float(TARGET_FACES) / float(polys))
            bpy.ops.object.modifier_apply(modifier=mod.name)
            print(f"{os.path.basename(src)}: {polys} -> {len(m.data.polygons)} tris")

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_skins=True,
        export_all_influences=False,
        export_animations=False,
        export_yup=True,
    )
    kb = os.path.getsize(dst) / 1024.0
    print(f"EXPORTED {os.path.basename(dst)} ({kb:.1f} KB)")

print("ALL SOLDIER LOD1 MESHES DONE!")
