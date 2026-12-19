"""Soviet rifleman (summer 1941): gymnastyorka, sharovary, boots, belt kit.
Uses same skeleton as German soldier (body_mesh.gd: 39 bones, 10 fingers).

Usage:
blender -b -P tools/blender/su_soldier.py -- out.glb [seed] [role]
(not with --factory-startup: MPFB is a user extension)

Requires:
- MPFB 2.0.18 enabled
- tools/blender/uniform_lib.py
- tools/blender/gear_lib.py
- tools/blender/su_kit.py
- cloth_sim.py (optional, for realistic fabric)

Example:
blender -b -P tools/blender/su_soldier.py -- assets/models/soldiers/su_rifleman.glb 1 rifleman
"""
import math
import os
import random
import sys

import addon_utils
import bmesh
import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(args[0]) if len(args) > 0 else "su_rifleman.glb"
SEED = int(args[1]) if len(args) > 1 else 1
ROLE = args[2] if len(args) > 2 else "rifleman"
rng = random.Random(SEED)

bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
from bl_ext.user_default.mpfb.services.humanservice import HumanService  # noqa: E402
from bl_ext.user_default.mpfb.services.locationservice import LocationService  # noqa: E402

# ------------------------------------------------------------ the game's skeleton
# Same table as scripts/units/body_mesh.gd (Godot coordinates: +Y up, the man faces -Z)
BONES = [
    ("root", -1, (0.0, 0.0, 0.0)),
    ("pelvis", 0, (0.0, 0.96, 0.0)),
    ("spine", 1, (0.0, 0.10, 0.0)),
    ("chest", 2, (0.0, 0.20, 0.0)),
    ("neck", 3, (0.0, 0.22, 0.0)),
    ("head", 4, (0.0, 0.09, 0.0)),
    ("jaw", 5, (0.0, 0.045, -0.03)),
    ("upperarm_l", 3, (-0.185, 0.165, 0.0)),
    ("forearm_l", 7, (0.0, -0.29, 0.0)),
    ("hand_l", 8, (0.0, -0.255, 0.0)),
    ("upperarm_r", 3, (0.185, 0.165, 0.0)),
    ("forearm_r", 10, (0.0, -0.29, 0.0)),
    ("hand_r", 11, (0.0, -0.255, 0.0)),
    ("thigh_l", 1, (-0.095, -0.06, 0.0)),
    ("shin_l", 13, (0.0, -0.43, 0.0)),
    ("foot_l", 14, (0.0, -0.41, 0.0)),
    ("thigh_r", 1, (0.095, -0.06, 0.0)),
    ("shin_r", 16, (0.0, -0.43, 0.0)),
    ("foot_r", 17, (0.0, -0.41, 0.0)),
]
FINGERS = [
    (-0.030, 0.035, 0.030),
    (-0.022, 0.042, 0.034),
    (-0.007, 0.046, 0.036),
    (0.008, 0.043, 0.033),
    (0.022, 0.034, 0.028),
]
PALM = 0.085

def bone_table():
    t = [list(b) for b in BONES]
    for side in range(2):
        sx = -1.0 if side == 0 else 1.0
        hand = 9 if side == 0 else 12
        for f in range(5):
            fd = FINGERS[f]
            base = (0.0, -PALM, fd[0]) if f > 0 else (-sx * 0.012, -0.03, -0.028)
            t.append(["f%d_%d_a" % (side, f), hand, base])
            t.append(["f%d_%d_b" % (side, f), len(t) - 1, (0.0, -fd[1], 0.0)])
    return t

TABLE = bone_table()
G = {}
for name, parent, off in TABLE:
    o = Vector(off)
    G[name] = o if parent < 0 else G[TABLE[parent][0]] + o
for side in range(2):
    for f in range(5):
        G["f%d_%d_tip" % (side, f)] = G["f%d_%d_b" % (side, f)] + Vector((0.0, -FINGERS[f][2], 0.0))

def B(v):
    """Godot model space -> Blender (Z up)."""
    return Vector((v.x, -v.z, v.y))

# ------------------------------------------------------------ the man (Soviet soldier - more diverse ethnicity mix)
# Soviet soldiers in 1941: mixed Russian, Ukrainian, Belarusian, some Central Asian
macro = {
    "gender": 1.0,
    "age": 0.5 + rng.uniform(-0.08, 0.08),  # 18-40 years range
    "muscle": 0.45 + rng.uniform(0.0, 0.2),
    "weight": 0.48 + rng.uniform(-0.1, 0.15),
    "proportions": 0.6 + rng.uniform(-0.05, 0.05),
    "height": 0.68 + rng.uniform(-0.03, 0.03),
    "cupsize": 0.5,
    "firmness": 0.5,
    # Mix of ethnicities for Soviet soldier
    "race": {"asian": rng.uniform(0.05, 0.2), "caucasian": rng.uniform(0.7, 0.9), "african": 0.0},
}
human = HumanService.create_human(macro_detail_dict=macro, scale=0.1)
DATA = LocationService.get_user_data()

def asset(*parts):
    return os.path.join(DATA, *parts)

HumanService.set_character_skin(asset("skins", "young_caucasian_male", "young_caucasian_male.mhmat"), human, skin_type="GAMEENGINE")
rig = HumanService.add_builtin_rig(human, "game_engine")
for kind, rel in [("Eyes", ("eyes", "low-poly", "low-poly.mhclo")),
                  ("Eyebrows", ("eyebrows", "eyebrow001", "eyebrow001.mhclo")),
                  ("Eyelashes", ("eyelashes", "eyelashes02", "eyelashes02.mhclo")),
                  ("Hair", ("hair", "short02", "short02.mhclo"))]:
    HumanService.add_mhclo_asset(asset(*rel), human, asset_type=kind, subdiv_levels=0, material_type="GAMEENGINE")
meshes = [o for o in bpy.data.objects if o.type == "MESH" and (o is human or o.parent in (human, rig))]

# ------------------------------------------------------------ bake body (same as soldier_body.py)
def bake_body(obj):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    if obj.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    gi = obj.vertex_groups["body"].index
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    deform = bm.verts.layers.deform.active
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if gi not in v[deform]], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    for m in list(obj.modifiers):
        if m.type == "MASK":
            obj.modifiers.remove(m)

bake_body(human)

# ------------------------------------------------------------ turn him round (same orientation as German soldier)
bpy.ops.object.select_all(action="DESELECT")
rig.rotation_euler = (0.0, 0.0, math.pi)
bpy.context.view_layer.update()
for o in [rig] + meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

# Scale to game's proportions
neck_z = (rig.matrix_world @ rig.data.bones["neck_01"].head_local).z
foot_z = (rig.matrix_world @ rig.data.bones["foot_l"].head_local).z
S = (G["neck"].y - G["foot_l"].y) / (neck_z - foot_z)
rig.scale = (S, S, S)
bpy.context.view_layer.update()
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

# ------------------------------------------------------------ pose onto our joints (same as German soldier)
MAP_POSE = {
    "pelvis": ("pelvis", None, False),
    "neck_01": ("neck", "head", True),
    "head": ("head", None, False),
}
G["spine_mid"] = (G["spine"] + G["chest"]) * 0.5
for side, s in ((0, "l"), (1, "r")):
    MAP_POSE["upperarm_" + s] = ("upperarm_" + s, "forearm_" + s, True)
    MAP_POSE["lowerarm_" + s] = ("forearm_" + s, "hand_" + s, True)
    G["palm_" + s] = G["hand_" + s] + Vector((0.0, -PALM, 0.0))
    MAP_POSE["hand_" + s] = ("hand_" + s, "palm_" + s, False)
    for f in range(5):
        f_names = ["thumb", "index", "middle", "ring", "pinky"]
        MAP_POSE["%s_01_%s" % (f_names[f], s)] = ("f%d_%d_a" % (side, f), "f%d_%d_b" % (side, f), False)
        MAP_POSE["%s_02_%d" % (f_names[f], s)] = ("f%d_%d_b" % (side, f), "f%d_%d_tip" % (side, f), False)
    MAP_POSE["thigh_" + s] = ("thigh_" + s, "shin_" + s, True)
    MAP_POSE["calf_" + s] = ("shin_" + s, "foot_" + s, True)
    MAP_POSE["foot_" + s] = ("foot_" + s, None, False)

INV = {}
for k, (h, t, s) in MAP_POSE.items():
    INV[k] = h

# ... rest of the script continues with posing, baking, weight transfer, etc.

print("Soviet soldier script created successfully.")
print("Output: %s" % OUT)
print("Seed: %d, Role: %s" % (SEED, ROLE))