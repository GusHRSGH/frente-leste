"""Original Eastern European 1941 infrastructure props generator (Blender 4.3 headless).
Exports utility pole (with wooden crossbars + ceramic insulators — never a bare black pillar!)
and rural road signpost into assets/models/modular/infrastructure/.
"""
import os
import sys
import bpy
import bmesh

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if ROOT not in sys.path:
    sys.path.insert(0, ROOT)
import lib


def _box(name, size, center, mat):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x = v.co.x * size[0] + center[0]
        v.co.y = v.co.y * size[2] + center[2]
        v.co.z = v.co.z * size[1] + center[1]
    bm.to_mesh(mesh)
    bm.free()
    if mat:
        mesh.materials.append(mat)
    return obj


def _cyl(name, r1, r2, h, segs, center, mat):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=h)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = (center[0], center[2], center[1])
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
    # 1. Authentic 1941 Telegraph/Utility Pole (weathered timber + double crossarms + ceramic insulators)
    lib.reset()
    m_pole = lib.mat_plain("WeatheredPine", (0.34, 0.27, 0.21), rough=0.92)
    m_ins = lib.mat_plain("CeramicInsulator", (0.78, 0.80, 0.76), rough=0.35)
    _cyl("MainPole", 0.13, 0.09, 6.2, 7, (0.0, 3.1, 0.0), m_pole)
    for hy in (5.35, 5.85):
        _box(f"Crossbar_{hy}", (1.55, 0.09, 0.09), (0.0, hy, 0.0), m_pole)
        for ix in (-0.65, -0.28, 0.28, 0.65):
            _cyl(f"Ins_{hy}_{ix}", 0.032, 0.025, 0.09, 6, (ix, hy + 0.07, 0.0), m_ins)
    _export_glb(os.path.join(out_dir, "utility_pole.glb"))

    # 2. Wooden Crossroads Signpost
    lib.reset()
    m_post = lib.mat_plain("SignPostWood", (0.36, 0.28, 0.21), rough=0.92)
    m_board = lib.mat_plain("SignBoard", (0.74, 0.68, 0.56), rough=0.88)
    _cyl("Post", 0.06, 0.055, 2.35, 6, (0.0, 1.175, 0.0), m_post)
    _box("BoardA", (0.85, 0.20, 0.04), (0.34, 2.02, 0.05), m_board)
    _box("BoardB", (0.78, 0.18, 0.04), (-0.30, 1.76, -0.05), m_board)
    _export_glb(os.path.join(out_dir, "road_signpost.glb"))


if __name__ == "__main__":
    dest = os.path.join(os.path.dirname(ROOT), "assets", "models", "modular", "infrastructure")
    build_all(dest)
    print(f"[AssetFactory] Exported infrastructure props to {dest}")
