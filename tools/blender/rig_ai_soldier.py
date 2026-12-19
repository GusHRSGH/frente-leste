"""Auto-align and transfer the game's 39-bone skeleton weights from de_rifleman.glb
onto an AI-generated A-pose soldier .glb (e.g. ComfyUI TRELLIS 2 / Tripo / Rodin).

Steps:
1. Load de_rifleman.glb (39-bone Skeleton, rest pose = hanging arms, facing +Y in Blender / -Z in Godot).
2. Pose the donor skeleton's arms outward into A-pose (~38 deg) so its arms overlap the AI mesh's A-pose arms.
3. Align AI mesh (yaw, height=1.78 m, feet at Z=0), auto-decimate if >28k faces, transfer 39-bone weights.
4. Return the skeleton to rest pose (hanging arms) and bake that pose into the AI mesh so its rest shape
   matches body_mesh.gd's exact 39-bone rest pose!
5. Export clean Godot-ready .glb.

Usage:
blender -b -P tools/blender/rig_ai_soldier.py -- input.glb output.glb [yaw_deg] [apose_deg] [target_height]
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
IN_GLB = os.path.abspath(args[0])
OUT_GLB = os.path.abspath(args[1])
YAW_DEG = float(args[2]) if len(args) > 2 else 180.0
APOSE_DEG = float(args[3]) if len(args) > 3 else 38.0
TARGET_H = float(args[4]) if len(args) > 4 else 1.78

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
_donor_backup = os.path.join(REPO, "tools", "blender", "donor_rig.glb")
DONOR_GLB = _donor_backup if os.path.exists(_donor_backup) else os.path.join(REPO, "assets", "models", "soldiers", "de_rifleman.glb")

bpy.ops.wm.read_factory_settings(use_empty=True)

# 1. Import donor (de_rifleman.glb) for the exact 39-bone Skeleton + reference weights
bpy.ops.import_scene.gltf(filepath=DONOR_GLB)
donor_arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
assert donor_arm is not None, "Donor armature not found in de_rifleman.glb"
donor_meshes = [o for o in bpy.data.objects if o.type == "MESH"]

# Pose donor arms outward into A-pose so donor mesh matches AI mesh's A-pose arms
def swing_arms(arm_obj, deg):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")
    rad = math.radians(deg)
    for bname, sgn in (("upperarm_l", 1.0), ("upperarm_r", -1.0)):
        pb = arm_obj.pose.bones.get(bname)
        if pb is not None:
            # Swing outward in world X-Z plane (rotation around world Y axis)
            head = pb.head.copy()
            rot = Matrix.Rotation(sgn * rad, 4, "Y")
            m = Matrix.Translation(head) @ rot @ Matrix.Translation(-head) @ pb.bone.matrix_local
            pb.matrix = m
    bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")


swing_arms(donor_arm, APOSE_DEG)

# Bake posed donor meshes into one temporary A-pose weight-source mesh
posed_donors = []
for m in donor_meshes:
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = m
    m.select_set(True)
    for mod in list(m.modifiers):
        if mod.type == "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=mod.name)
    m.parent = None
    posed_donors.append(m)

bpy.ops.object.select_all(action="DESELECT")
for m in posed_donors:
    m.select_set(True)
bpy.context.view_layer.objects.active = posed_donors[0]
if len(posed_donors) > 1:
    bpy.ops.object.join()
donor_mesh = bpy.context.view_layer.objects.active
donor_mesh.name = "_DonorWeightSource"

# 2. Import the AI-generated .glb
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=IN_GLB)
imported = [o for o in bpy.data.objects if o not in before]
ai_meshes = [o for o in imported if o.type == "MESH"]
assert ai_meshes, "No mesh found in input GLB"

for o in ai_meshes:
    mat_w = o.matrix_world.copy()
    o.parent = None
    o.matrix_world = mat_w
    for mod in list(o.modifiers):
        if mod.type == "ARMATURE":
            o.modifiers.remove(mod)
    for g in list(o.vertex_groups):
        o.vertex_groups.remove(g)
for o in imported:
    if o not in ai_meshes:
        bpy.data.objects.remove(o, do_unlink=True)

bpy.ops.object.select_all(action="DESELECT")
for o in ai_meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = ai_meshes[0]
if len(ai_meshes) > 1:
    bpy.ops.object.join()
ai = bpy.context.view_layer.objects.active
ai.name = "Body"

bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
ai.rotation_mode = "XYZ"
if abs(YAW_DEG) > 1e-4:
    ai.rotation_euler = (0.0, 0.0, math.radians(YAW_DEG))
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

coords = [ai.matrix_world @ Vector(c) for c in ai.bound_box]
min_x, max_x = min(c.x for c in coords), max(c.x for c in coords)
min_y, max_y = min(c.y for c in coords), max(c.y for c in coords)
min_z, max_z = min(c.z for c in coords), max(c.z for c in coords)
scale = TARGET_H / max(1e-4, max_z - min_z)

ai.location = Vector((-(min_x + max_x) * 0.5, -(min_y + max_y) * 0.5, -min_z))
bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
ai.scale = (scale, scale, scale)
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

# Auto-decimate dense AI meshes (>28k faces) to ~22k tris for smooth RTS performance
cur_polys = len(ai.data.polygons)
if cur_polys > 28000:
    dec = ai.modifiers.new("AutoDecimate", "DECIMATE")
    dec.decimate_type = "COLLAPSE"
    dec.ratio = 22000.0 / float(cur_polys)
    bpy.ops.object.modifier_apply(modifier=dec.name)
    print(f"Decimated {cur_polys} -> {len(ai.data.polygons)} polygons")

# 3. Transfer all 39 bone vertex groups from A-pose donor_mesh onto A-pose ai
dt = ai.modifiers.new("TransferWeights", "DATA_TRANSFER")
dt.object = donor_mesh
dt.use_vert_data = True
dt.data_types_verts = {"VGROUP_WEIGHTS"}
dt.vert_mapping = "POLYINTERP_NEAREST"
bpy.ops.object.datalayout_transfer(modifier=dt.name)
bpy.ops.object.modifier_apply(modifier=dt.name)

bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)

# 4. Deform AI mesh from A-pose back to hanging-arms rest pose (body_mesh.gd rest pose!)
swing_arms(donor_arm, -APOSE_DEG)

bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = ai
ai.select_set(True)
tmp_arm = ai.modifiers.new("ToRestPose", "ARMATURE")
tmp_arm.object = donor_arm
bpy.ops.object.modifier_apply(modifier=tmp_arm.name)

# Reset donor_arm back to clean 0-rotation rest pose and bind ai permanently
swing_arms(donor_arm, 0.0)

ai.parent = donor_arm
arm_mod = ai.modifiers.new("Skeleton", "ARMATURE")
arm_mod.object = donor_arm
bpy.data.objects.remove(donor_mesh, do_unlink=True)

# 5. Export clean Godot-ready GLB
os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,
    export_format="GLB",
    use_selection=False,
    export_apply=False,
    export_image_format="JPEG",
    export_animations=False,
)
print(f"Rigged AI soldier exported: {OUT_GLB} (yaw={YAW_DEG}, apose={APOSE_DEG}, verts={len(ai.data.vertices)})")
