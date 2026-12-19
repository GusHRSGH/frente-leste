"""Add lush summer 1941 foliage canopies onto the optimized Poly Haven tree trunks
(pine_tree_01, fir_tree_01, tree_small_02) so they look full and dense at RTS camera
distances while staying lightweight (~2500-3500 tris, <1.2 MB each).

Usage: blender -b -P tools/blender/enrich_tree_canopies.py
"""
import math
import os
import random
import bpy
from mathutils import Vector

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DIR = os.path.join(REPO, "assets", "models", "foliage")

SPECS = {
    "pine_tree_01": {
        "seed": 101,
        "base_col": (0.13, 0.22, 0.09, 1.0),
        "tip_col": (0.20, 0.30, 0.12, 1.0),
        "tiers": [
            (5.2, 2.6, 1.15, 7),
            (6.8, 2.3, 1.10, 7),
            (8.3, 1.9, 1.00, 6),
            (9.7, 1.3, 0.90, 5),
            (10.8, 0.6, 0.85, 3),
        ],
    },
    "fir_tree_01": {
        "seed": 202,
        "base_col": (0.08, 0.16, 0.08, 1.0),
        "tip_col": (0.14, 0.23, 0.11, 1.0),
        "tiers": [
            (2.4, 2.6, 1.05, 8),
            (4.0, 2.3, 1.00, 8),
            (5.6, 1.9, 0.95, 7),
            (7.1, 1.45, 0.85, 6),
            (8.5, 1.0, 0.75, 5),
            (9.7, 0.45, 0.70, 3),
        ],
    },
    "tree_small_02": {
        "seed": 303,
        "base_col": (0.18, 0.29, 0.11, 1.0),
        "tip_col": (0.27, 0.39, 0.14, 1.0),
        "tiers": [
            (3.4, 1.9, 1.35, 7),
            (4.7, 2.1, 1.40, 8),
            (6.0, 1.5, 1.30, 6),
            (7.0, 0.7, 1.15, 4),
        ],
    },
}


def make_foliage_mat(name, col_a, col_b):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.92
    # Organic color variation using 3D noise texture baked/procedural
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 2.4
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.3
    ramp.color_ramp.elements[0].color = col_a
    ramp.color_ramp.elements[1].position = 0.72
    ramp.color_ramp.elements[1].color = col_b
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    # Also set fallback solid color on Base Color for glTF export
    bsdf.inputs["Base Color"].default_value = (
        (col_a[0] + col_b[0]) * 0.5,
        (col_a[1] + col_b[1]) * 0.5,
        (col_a[2] + col_b[2]) * 0.5,
        1.0,
    )
    return mat


for name, cfg in SPECS.items():
    path = os.path.join(DIR, f"{name}.glb")
    if not os.path.exists(path):
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    base_obj = next(o for o in bpy.data.objects if o.type == "MESH")

    rng = random.Random(cfg["seed"])
    fmat = make_foliage_mat(f"{name}_canopy_mat", cfg["base_col"], cfg["tip_col"])

    blobs = []
    for z_h, rad, b_rad, count in cfg["tiers"]:
        for k in range(count):
            ang = (2.0 * math.pi * k / count) + rng.uniform(-0.35, 0.35)
            r = rad * rng.uniform(0.65, 1.08)
            x = math.cos(ang) * r
            y = math.sin(ang) * r
            z = z_h + rng.uniform(-0.35, 0.4)
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=b_rad * rng.uniform(0.78, 1.18), location=(x, y, z))
            b = bpy.context.active_object
            # Flatten slightly like natural conifer/broadleaf boughs & jitter vertices
            b.scale = (rng.uniform(0.9, 1.25), rng.uniform(0.9, 1.25), rng.uniform(0.55, 0.82))
            b.rotation_euler = (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0, 6.28))
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
            for v in b.data.vertices:
                v.co.x += rng.uniform(-0.18, 0.18)
                v.co.y += rng.uniform(-0.18, 0.18)
                v.co.z += rng.uniform(-0.12, 0.12)
            # Assign vertex color variation so glTF preserves rich shading even without procedural noise
            vcol = b.data.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
            t = rng.uniform(0.0, 1.0)
            c = tuple(cfg["base_col"][i] * (1.0 - t) + cfg["tip_col"][i] * t for i in range(4))
            for idx in range(len(vcol.data)):
                vcol.data[idx].color = c
            b.data.materials.append(fmat)
            blobs.append(b)

    bpy.ops.object.select_all(action="DESELECT")
    base_obj.select_set(True)
    for b in blobs:
        b.select_set(True)
    bpy.context.view_layer.objects.active = base_obj
    bpy.ops.object.join()

    # Keep export compact (skip huge unused tree_small_02 textures by keeping 256px)
    for img in bpy.data.images:
        try:
            if img.size[0] > 384 or img.size[1] > 384:
                img.scale(min(384, img.size[0]), min(384, img.size[1]))
        except Exception:
            pass

    bpy.ops.object.select_all(action="DESELECT")
    base_obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_materials="EXPORT",
        export_image_format="WEBP",
        export_image_quality=75,
        export_yup=True,
    )
    kb = os.path.getsize(path) / 1024.0
    print(f"ENRICHED {name}.glb ({kb:.1f} KB, polys={len(base_obj.data.polygons)})")

print("TREE CANOPIES ENRICHED!")
