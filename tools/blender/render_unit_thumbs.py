"""Render crisp 256x256 studio portrait thumbnails of actual 3D unit GLBs
with a matte dark-grey backdrop (#23262A) for the Diorama HUD reinforcement cards.
"""
import math
import os
import bpy
from mathutils import Vector

REPO = r"c:\Users\Diplomat 2\Desktop\FreeLLMAPI - Teste\frente-leste"
OUT_DIR = os.path.join(REPO, "assets", "ui", "unit_thumbs")
os.makedirs(OUT_DIR, exist_ok=True)

UNITS = [
    ("rifle", os.path.join("assets", "models", "soldiers", "de_rifleman.glb"), "soldier", 0.35),
    ("smg", os.path.join("assets", "models", "soldiers", "de_officer.glb"), "soldier", -0.35),
    ("at", os.path.join("assets", "models", "soldiers", "de_crew.glb"), "soldier", 0.45),
    ("mortar", os.path.join("assets", "models", "soldiers", "su_crew.glb"), "soldier", -0.25),
    ("sniper", os.path.join("assets", "models", "soldiers", "su_rifleman.glb"), "soldier", 0.40),
    ("medic_unit", os.path.join("assets", "models", "soldiers", "de_medic.glb"), "soldier", 0.25),
    ("light_tank", os.path.join("assets", "models", "vehicles", "pz38t.glb"), "tank", 0.65),
    ("med_tank", os.path.join("assets", "models", "vehicles", "pz4.glb"), "tank", 0.65),
    ("heavy_tank", os.path.join("assets", "models", "vehicles", "kv1.glb"), "tank", 0.65),
]


def setup_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.render.resolution_x = 256
    sc.render.resolution_y = 256
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "AgX"

    # Matte dark-grey studio background (#23262A)
    world = bpy.data.worlds.new("StudioWorld")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.042, 0.046, 0.052, 1.0)
        bg.inputs[1].default_value = 1.0

    # Bright 3-point studio lighting positioned on the FRONT (+Y) side of the unit
    for name, loc, energy, color in [
        ("Key", (3.8, 4.5, 5.2), 540.0, (1.0, 0.95, 0.88)),
        ("Fill", (-4.5, 3.0, 3.2), 230.0, (0.78, 0.88, 1.0)),
        ("Rim", (-1.5, -4.8, 4.5), 240.0, (0.98, 0.94, 0.86)),
    ]:
        ldata = bpy.data.lights.new(name, type="AREA")
        ldata.energy = energy
        ldata.color = color
        ldata.size = 3.2
        lobj = bpy.data.objects.new(name, ldata)
        sc.collection.objects.link(lobj)
        lobj.location = loc
        direction = Vector((0, 0, 1.0)) - Vector(loc)
        lobj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 55.0
    cam = bpy.data.objects.new("Cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    return sc, cam


def frame_bounds(objs):
    min_v = Vector((1e9, 1e9, 1e9))
    max_v = Vector((-1e9, -1e9, -1e9))
    found = False
    for o in objs:
        if o.type != "MESH":
            continue
        found = True
        for corner in o.bound_box:
            w = o.matrix_world @ Vector(corner)
            min_v.x = min(min_v.x, w.x); min_v.y = min(min_v.y, w.y); min_v.z = min(min_v.z, w.z)
            max_v.x = max(max_v.x, w.x); max_v.y = max(max_v.y, w.y); max_v.z = max(max_v.z, w.z)
    if not found:
        return Vector((0, 0, 0.9)), Vector((1, 1, 1.8))
    return (min_v + max_v) * 0.5, (max_v - min_v)


for uid, rel_path, kind, yaw in UNITS:
    src = os.path.join(REPO, rel_path)
    if not os.path.exists(src):
        print(f"SKIP {uid}: missing {src}")
        continue
    sc, cam = setup_scene()
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=src)
    imported = [o for o in bpy.data.objects if o not in before]

    # Rotate imported root(s) to front 3/4 portrait angle (+PI to face camera)
    roots = [o for o in imported if o.parent is None]
    for r in roots:
        r.rotation_euler.z += math.pi + yaw
    bpy.context.view_layer.update()

    center, dims = frame_bounds(imported)
    if kind == "soldier":
        # Front 3/4 upper-body military portrait framing (+Y is front in glTF import)
        target = Vector((center.x, center.y, center.z + dims.z * 0.14))
        dist = max(dims.z * 1.05, 1.75)
        cam.location = target + Vector((dist * math.sin(yaw), dist * math.cos(yaw), dims.z * 0.12))
    else:
        # Crisp front 3/4 elevated diorama tank shot (gun barrel & glacis facing camera!)
        target = center
        span = max(dims.x, dims.y, dims.z)
        dist = max(span * 1.48, 3.4)
        cam.location = target + Vector((dist * math.sin(yaw), dist * math.cos(yaw), dist * 0.46))

    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    out_png = os.path.join(OUT_DIR, f"{uid}.png")
    sc.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print(f"RENDERED {uid}.png", flush=True)

print("ALL UNIT THUMBNAILS RENDERED!", flush=True)
