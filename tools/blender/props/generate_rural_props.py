"""Original Eastern European 1941 rural props generator (Blender 4.3 headless).
Exports low-poly PBR GLBs into assets/models/modular/props/.
"""
import math
import os
import sys
import bpy
import bmesh

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if ROOT not in sys.path:
    sys.path.insert(0, ROOT)
import lib


def _box(name, size, center, mat, rot=(0.0, 0.0, 0.0)):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[2]
        v.co.z *= size[1]
    bm.to_mesh(mesh)
    bm.free()
    obj.location = (center[0], center[2], center[1])
    obj.rotation_euler = rot
    if mat:
        mesh.materials.append(mat)
    return obj


def _cyl(name, r1, r2, h, segs, center, mat, rot=(0.0, 0.0, 0.0)):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=h)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = (center[0], center[2], center[1])
    obj.rotation_euler = rot
    if mat:
        mesh.materials.append(mat)
    return obj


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
    # 1. Wooden Farm Cart (Telega)
    lib.reset()
    m_wood = lib.mat_plain("CartWood", (0.38, 0.29, 0.20), rough=0.90)
    m_iron = lib.mat_metal("CartIron", (0.20, 0.20, 0.22), rough=0.62, metal=0.65)
    _box("Bed", (1.25, 0.10, 2.25), (0.0, 0.62, 0.0), m_wood)
    _box("SideL", (0.08, 0.42, 2.25), (-0.60, 0.85, 0.0), m_wood)
    _box("SideR", (0.08, 0.42, 2.25), (0.60, 0.85, 0.0), m_wood)
    _box("Front", (1.24, 0.42, 0.08), (0.0, 0.85, -1.10), m_wood)
    _box("Back", (1.24, 0.42, 0.08), (0.0, 0.85, 1.10), m_wood)
    for sx in (-0.72, 0.72):
        for sz in (-0.72, 0.72):
            _cyl(f"Wheel_{sx}_{sz}", 0.44, 0.44, 0.10, 10, (sx, 0.44, sz), m_iron, rot=(0.0, math.pi * 0.5, 0.0))
    _export_glb(os.path.join(out_dir, "wooden_cart.glb"))

    # 2. Round Haystack (Stog)
    lib.reset()
    m_hay = lib.mat_plain("GoldenHay", (0.62, 0.50, 0.25), rough=0.96)
    _cyl("Base", 1.38, 1.48, 1.15, 12, (0.0, 0.58, 0.0), m_hay)
    _cyl("Dome", 1.48, 0.22, 1.10, 12, (0.0, 1.70, 0.0), m_hay)
    _export_glb(os.path.join(out_dir, "haystack_round.glb"))

    # 3. Stacked Log Pile (firewood / forestry cover)
    lib.reset()
    m_bark = lib.mat_plain("LogBark", (0.30, 0.22, 0.16), rough=0.94)
    for row, cnt in [(0, 4), (1, 3), (2, 2)]:
        for i in range(cnt):
            x = (i - (cnt - 1) * 0.5) * 0.34
            y = 0.17 + row * 0.28
            _cyl(f"Log_{row}_{i}", 0.16, 0.16, 2.4, 7, (x, y, 0.0), m_bark, rot=(math.pi * 0.5, 0.0, 0.0))
    _export_glb(os.path.join(out_dir, "log_pile.glb"))

    # 4. Village Timber Well (Kolodets)
    lib.reset()
    m_log = lib.mat_plain("WellLog", (0.36, 0.28, 0.20), rough=0.92)
    m_roof = lib.mat_plain("WellShingle", (0.32, 0.26, 0.21), rough=0.94)
    _box("WellBox", (1.28, 0.92, 1.28), (0.0, 0.46, 0.0), m_log)
    _cyl("PostL", 0.07, 0.07, 2.1, 6, (-0.58, 1.05, 0.0), m_log)
    _cyl("PostR", 0.07, 0.07, 2.1, 6, (0.58, 1.05, 0.0), m_log)
    _box("RoofL", (1.55, 0.10, 0.95), (0.0, 2.22, -0.34), m_roof, rot=(0.55, 0.0, 0.0))
    _box("RoofR", (1.55, 0.10, 0.95), (0.0, 2.22, 0.34), m_roof, rot=(-0.55, 0.0, 0.0))
    _export_glb(os.path.join(out_dir, "village_well.glb"))

    # 5. Wattle Rural Fence Segment (3.2m)
    lib.reset()
    m_wattle = lib.mat_plain("WattleWood", (0.42, 0.34, 0.24), rough=0.94)
    for px in (-1.5, -0.5, 0.5, 1.5):
        _cyl(f"Stake_{px}", 0.045, 0.04, 1.18, 5, (px, 0.59, 0.0), m_wattle)
    for py in (0.28, 0.58, 0.88):
        _box(f"Rail_{py}", (3.15, 0.07, 0.06), (0.0, py, 0.0), m_wattle)
    _export_glb(os.path.join(out_dir, "fence_wattle.glb"))


if __name__ == "__main__":
    dest = os.path.join(os.path.dirname(ROOT), "assets", "models", "modular", "props")
    build_all(dest)
    print(f"[AssetFactory] Exported rural props to {dest}")
