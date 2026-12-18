"""Renders a soldier .glb (from the MakeHuman pipeline) full length and the head close up.

blender -b --factory-startup -P tools/blender/mh_preview.py -- model.glb out_prefix
"""
import math
import os
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
src, prefix = os.path.abspath(args[0]), os.path.abspath(args[1])

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
# (the importer adds an "Icosphere" bone shape with no material: leave it out)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and len(o.data.materials) > 0]
for o in meshes:
    print("mesh", o.name, len(o.data.vertices), [m.name for m in o.data.materials])
for m in bpy.data.materials:
    print("mat", m.name, getattr(m, "blend_method", "?"), getattr(m, "surface_render_method", "?"))

scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
scene.render.resolution_x = 900
scene.render.resolution_y = 1200
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.53, 0.58, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(55), math.radians(0), math.radians(35))
scene.collection.objects.link(sun)
fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN"))
fill.data.energy = 1.6
fill.rotation_euler = (math.radians(-60), math.radians(0), math.radians(20))
scene.collection.objects.link(fill)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
scene.camera = cam

lo = Vector((1e9, 1e9, 1e9))
hi = Vector((-1e9, -1e9, -1e9))
for o in meshes:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        lo = Vector(map(min, lo, w))
        hi = Vector(map(max, hi, w))
height = hi.z - lo.z
print("bounds", tuple(round(x, 3) for x in lo), tuple(round(x, 3) for x in hi))


def shot(name, target, dist, yaw, lens):
    cam.data.lens = lens
    d = Vector((math.sin(math.radians(yaw)), -math.cos(math.radians(yaw)), 0.08))
    cam.location = target + d * dist
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = prefix + "_" + name + ".png"
    bpy.ops.render.render(write_still=True)


mid = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + height * 0.5))
shot("full", mid, height * 1.9, 205, 50)
shot("back", mid, height * 1.9, 25, 50)
head = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + height * 0.93))
shot("head", head, 0.75, 200, 85)
shot("head_side", head, 0.75, 255, 85)
mid2 = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + 0.62 * (hi.z - lo.z)))
shot("mid", mid2, 1.0, 215, 75)
shot("legs", Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + 0.3 * (hi.z - lo.z))), 1.0, 215, 75)
feet = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + 0.15))
shot("feet", feet, 1.1, 230, 60)
