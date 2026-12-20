"""Modular Eastern European 1941 architectural building kit generator (Blender 4.3 headless).
Exports original low-poly PBR GLB pieces into assets/models/modular/buildings/.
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


def _make_box(name, size, center, mat):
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
    # 1. Wall Plaster (3.0m x 2.6m x 0.28m) with stone plinth foundation
    lib.reset()
    m_plaster = lib.mat_plain("Plaster", (0.76, 0.72, 0.64), rough=0.92)
    m_stone = lib.mat_plain("StoneBase", (0.38, 0.36, 0.33), rough=0.94)
    _make_box("Foundation", (3.04, 0.42, 0.34), (0.0, 0.21, 0.0), m_stone)
    _make_box("WallBody", (3.0, 2.22, 0.28), (0.0, 1.52, 0.0), m_plaster)
    _export_glb(os.path.join(out_dir, "wall_plaster.glb"))

    # 2. Wall with Window + painted blue/wood shutters (classic Eastern Front khata)
    lib.reset()
    m_plaster = lib.mat_plain("Plaster", (0.78, 0.74, 0.66), rough=0.92)
    m_stone = lib.mat_plain("StoneBase", (0.38, 0.36, 0.33), rough=0.94)
    m_frame = lib.mat_plain("WindowFrame", (0.28, 0.40, 0.46), rough=0.84)
    m_glass = lib.mat_metal("WindowGlass", (0.14, 0.19, 0.24), rough=0.22, metal=0.15)
    _make_box("Foundation", (3.04, 0.42, 0.34), (0.0, 0.21, 0.0), m_stone)
    _make_box("WallBody", (3.0, 2.22, 0.28), (0.0, 1.52, 0.0), m_plaster)
    _make_box("Glass", (0.86, 0.96, 0.31), (0.0, 1.56, 0.0), m_glass)
    _make_box("FrameTop", (1.04, 0.10, 0.36), (0.0, 2.08, 0.0), m_frame)
    _make_box("FrameBot", (1.10, 0.11, 0.40), (0.0, 1.04, 0.0), m_frame)
    _make_box("ShutterL", (0.36, 0.98, 0.06), (-0.64, 1.56, 0.17), m_frame)
    _make_box("ShutterR", (0.36, 0.98, 0.06), (0.64, 1.56, 0.17), m_frame)
    _export_glb(os.path.join(out_dir, "wall_window.glb"))

    # 3. Wall with Wooden Door & Timber Porch Awning
    lib.reset()
    m_plaster = lib.mat_plain("Plaster", (0.75, 0.71, 0.63), rough=0.92)
    m_wood = lib.mat_plain("TimberDoor", (0.34, 0.24, 0.16), rough=0.88)
    m_stone = lib.mat_plain("StoneStep", (0.40, 0.38, 0.34), rough=0.94)
    _make_box("WallBody", (3.0, 2.62, 0.28), (0.0, 1.31, 0.0), m_plaster)
    _make_box("DoorLeaf", (0.98, 1.98, 0.32), (0.0, 1.02, 0.0), m_wood)
    _make_box("Step", (1.26, 0.20, 0.65), (0.0, 0.10, 0.32), m_stone)
    _make_box("Awning", (1.42, 0.12, 0.72), (0.0, 2.20, 0.38), m_wood)
    _export_glb(os.path.join(out_dir, "wall_door.glb"))

    # 4. Chimney (weathered brick)
    lib.reset()
    m_brick = lib.mat_plain("ChimneyBrick", (0.50, 0.25, 0.19), rough=0.92)
    m_cap = lib.mat_plain("ChimneyCap", (0.32, 0.30, 0.28), rough=0.94)
    _make_box("Stack", (0.56, 1.65, 0.56), (0.0, 0.825, 0.0), m_brick)
    _make_box("Crown", (0.68, 0.14, 0.68), (0.0, 1.68, 0.0), m_cap)
    _export_glb(os.path.join(out_dir, "chimney_brick.glb"))

    # 5. Timber Barn Wall (vertical weathered planks + cross bracing)
    lib.reset()
    m_barn = lib.mat_plain("BarnTimber", (0.36, 0.27, 0.19), rough=0.92)
    m_dark = lib.mat_plain("BarnTrim", (0.24, 0.18, 0.13), rough=0.94)
    _make_box("PlankWall", (3.6, 3.0, 0.26), (0.0, 1.5, 0.0), m_barn)
    for px in (-1.7, 0.0, 1.7):
        _make_box(f"Post_{px}", (0.18, 3.05, 0.34), (px, 1.52, 0.0), m_dark)
    _export_glb(os.path.join(out_dir, "barn_wall.glb"))


if __name__ == "__main__":
    dest = os.path.join(os.path.dirname(ROOT), "assets", "models", "modular", "buildings")
    build_all(dest)
    print(f"[AssetFactory] Exported modular building kit to {dest}")
