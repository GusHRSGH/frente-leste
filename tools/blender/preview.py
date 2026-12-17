"""Renders a .glb from a few angles to PNGs, for checking a model by eye.

blender -b -P tools/blender/preview.py -- model.glb out_prefix
"""
import math
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
src, prefix = args[0], args[1]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
lo = Vector((1e9, 1e9, 1e9))
hi = Vector((-1e9, -1e9, -1e9))
for o in objs:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        lo = Vector(map(min, lo, w))
        hi = Vector(map(max, hi, w))
centre = (lo + hi) / 2
size = max(hi - lo)

scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
scene.render.resolution_x = 1600
scene.render.resolution_y = 700
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.57, 0.6, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.5
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(30))
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
scene.collection.objects.link(cam)
scene.camera = cam

views = {
    "right": (Vector((1, 0, 0)), 1.0),
    "left": (Vector((-1, 0, 0)), 1.0),
    "top": (Vector((0, 0, 1)), 1.0),
    "three_q": (Vector((0.8, 0.5, 0.45)).normalized(), 1.0),
    "close": (Vector((0.9, 0.25, 0.35)).normalized(), 0.35),
}
for name, (d, zoom) in views.items():
    cam.data.ortho_scale = size * 1.08 * zoom
    target = centre if zoom == 1.0 else centre + Vector((0, -0.05, 0))
    cam.location = target + d * 3.0
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y" if abs(d.z) < 0.99 else "X").to_euler()
    scene.render.filepath = f"{prefix}_{name}.png"
    bpy.ops.render.render(write_still=True)
    print("RENDERED", scene.render.filepath)
