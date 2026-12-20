"""Original Eastern European 1941 riverbank & hydrology assets (Blender 4.3 headless).
Exports low-poly PBR GLBs into assets/models/modular/hydrology/:
  - reeds_cluster.glb
  - river_rock.glb
  - driftwood_log.glb
  - bridge_pier_timber.glb
"""
import math
import os
import random
import sys
import bpy
import bmesh

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if ROOT not in sys.path:
    sys.path.insert(0, ROOT)
import lib


def _export_glb(filepath):
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=False,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
    )


def build_all(out_dir):
    rng = random.Random(1941)

    # 1. Reeds & Cattail Cluster (reeds_cluster.glb)
    lib.reset()
    m_reed = lib.mat_plain("ReedStalk", (0.34, 0.40, 0.20), rough=0.92)
    m_head = lib.mat_plain("CattailHead", (0.28, 0.19, 0.12), rough=0.95)
    mesh = bpy.data.meshes.new("Reeds")
    obj = bpy.data.objects.new("Reeds", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    for i in range(11):
        ang = (i / 11.0) * math.tau + rng.uniform(-0.2, 0.2)
        rad = rng.uniform(0.06, 0.34)
        h = rng.uniform(0.85, 1.55)
        cx, cz = math.cos(ang) * rad, math.sin(ang) * rad
        ret = bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.028, radius2=0.008, depth=h)
        lean_x = rng.uniform(-0.14, 0.14)
        lean_z = rng.uniform(-0.14, 0.14)
        for v in ret["verts"]:
            t = (v.co.z + h * 0.5) / h
            v.co.x += cx + lean_x * t * t
            v.co.y += cz + lean_z * t * t
            v.co.z += h * 0.5
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(m_reed)
    _export_glb(os.path.join(out_dir, "reeds_cluster.glb"))

    # 2. Smooth Weathered River Rock (river_rock.glb)
    lib.reset()
    m_rock = lib.mat_plain("RiverStone", (0.38, 0.37, 0.34), rough=0.88)
    mesh = bpy.data.meshes.new("RiverRock")
    obj = bpy.data.objects.new("RiverRock", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.52)
    for v in bm.verts:
        n = 0.85 + 0.25 * math.sin(v.co.x * 5.0 + v.co.y * 4.0)
        v.co.x *= 1.25 * n
        v.co.y *= 0.92 * n
        v.co.z *= 0.62 * n
        v.co.z += 0.16
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(m_rock)
    _export_glb(os.path.join(out_dir, "river_rock.glb"))

    # 3. Driftwood Log (driftwood_log.glb)
    lib.reset()
    m_drift = lib.mat_plain("Driftwood", (0.44, 0.40, 0.35), rough=0.94)
    mesh = bpy.data.meshes.new("Driftwood")
    obj = bpy.data.objects.new("Driftwood", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    ret = bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.14, radius2=0.07, depth=2.3)
    for v in ret["verts"]:
        # Lay horizontally along X with slight organic bend
        x = v.co.z
        y = v.co.y + math.sin(x * 1.4) * 0.10
        z = v.co.x + 0.10
        v.co = (x, y, z)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(m_drift)
    _export_glb(os.path.join(out_dir, "driftwood_log.glb"))

    # 4. Timber Bridge Pier (bridge_pier_timber.glb)
    lib.reset()
    m_timber = lib.mat_plain("BridgeTimber", (0.32, 0.25, 0.18), rough=0.92)
    mesh = bpy.data.meshes.new("BridgePier")
    obj = bpy.data.objects.new("BridgePier", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    for sx in (-0.42, 0.0, 0.42):
        ret = bmesh.ops.create_cone(bm, cap_ends=True, segments=7, radius1=0.14, radius2=0.12, depth=3.0)
        for v in ret["verts"]:
            v.co.x += sx
            v.co.z += 1.5
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(m_timber)
    _export_glb(os.path.join(out_dir, "bridge_pier_timber.glb"))


if __name__ == "__main__":
    dest = os.path.join(os.path.dirname(os.path.dirname(ROOT)), "assets", "models", "modular", "hydrology")
    build_all(dest)
    print(f"[AssetFactory] Exported hydrology assets to {dest}")
