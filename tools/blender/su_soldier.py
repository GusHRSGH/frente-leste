"""Soviet rifleman (summer 1941): gymnastyorka, sharovary, boots, belt kit.
Uses the same MakeHuman + 39-bone skeleton pipeline as soldier_body.py and outfits
the character with tools/blender/su_kit.py.

Usage:
blender -b -P tools/blender/su_soldier.py -- out.glb [seed] [role]
(not with --factory-startup: MPFB is a user extension)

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
HumanService = None
LocationService = None
for _ext in ("bl_ext.blender_org.mpfb", "bl_ext.user_default.mpfb"):
    try:
        addon_utils.enable(_ext, default_set=True)
        HumanService = __import__(_ext + ".services.humanservice", fromlist=["HumanService"]).HumanService
        LocationService = __import__(_ext + ".services.locationservice", fromlist=["LocationService"]).LocationService
        break
    except Exception:
        pass
assert HumanService is not None, "MPFB extension not found"

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import cloth_sim as CS  # noqa: E402
import gear_lib as K  # noqa: E402
import su_kit  # noqa: E402
import uniform_lib as U  # noqa: E402

# Same bone table as scripts/units/body_mesh.gd (Godot coordinates: +Y up, -Z forward)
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
    return Vector((v.x, -v.z, v.y))


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------ create MakeHuman character
macro = {
    "gender": 1.0,
    "age": 0.5 + rng.uniform(-0.08, 0.08),
    "muscle": 0.45 + rng.uniform(0.0, 0.2),
    "weight": 0.48 + rng.uniform(-0.1, 0.15),
    "proportions": 0.6 + rng.uniform(-0.05, 0.05),
    "height": 0.68 + rng.uniform(-0.03, 0.03),
    "cupsize": 0.5,
    "firmness": 0.5,
    "race": {"asian": rng.uniform(0.05, 0.2), "caucasian": rng.uniform(0.7, 0.9), "african": 0.0},
}
human = HumanService.create_human(macro_detail_dict=macro, scale=0.1)
DATA = LocationService.get_user_data()


def asset(*parts):
    return os.path.join(DATA, *parts)


HumanService.set_character_skin(asset("skins", "young_caucasian_male", "young_caucasian_male.mhmat"), human, skin_type="GAMEENGINE")
rig = HumanService.add_builtin_rig(human, "game_engine")
for kind, rel in [
    ("Eyes", ("eyes", "low-poly", "low-poly.mhclo")),
    ("Eyebrows", ("eyebrows", "eyebrow001", "eyebrow001.mhclo")),
    ("Eyelashes", ("eyelashes", "eyelashes02", "eyelashes02.mhclo")),
    ("Hair", ("hair", "short02", "short02.mhclo")),
]:
    HumanService.add_mhclo_asset(asset(*rel), human, asset_type=kind, subdiv_levels=0, material_type="GAMEENGINE")
meshes = [o for o in bpy.data.objects if o.type == "MESH" and (o is human or o.parent in (human, rig))]

bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = human
human.select_set(True)
if human.data.shape_keys:
    bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
gi = human.vertex_groups["body"].index
bm = bmesh.new()
bm.from_mesh(human.data)
deform = bm.verts.layers.deform.active
bmesh.ops.delete(bm, geom=[v for v in bm.verts if gi not in v[deform]], context="VERTS")
bm.to_mesh(human.data)
bm.free()
for m in list(human.modifiers):
    if m.type == "MASK":
        human.modifiers.remove(m)

# Rotate to face +Y in Blender and scale to game's proportions
bpy.ops.object.select_all(action="DESELECT")
rig.rotation_euler = (0.0, 0.0, math.pi)
bpy.context.view_layer.update()
for o in [rig] + meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

neck_z = (rig.matrix_world @ rig.data.bones["neck_01"].head_local).z
foot_z = (rig.matrix_world @ rig.data.bones["foot_l"].head_local).z
S = (G["neck"].y - G["foot_l"].y) / (neck_z - foot_z)
rig.scale = (S, S, S)
bpy.context.view_layer.update()
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

# ------------------------------------------------------------ pose onto game joints
MAP_POSE = {"pelvis": ("pelvis", None, False), "neck_01": ("neck", "head", True), "head": ("head", None, False)}
FINGER_MH = ["thumb", "index", "middle", "ring", "pinky"]
for side, s in ((0, "l"), (1, "r")):
    MAP_POSE["upperarm_" + s] = ("upperarm_" + s, "forearm_" + s, True)
    MAP_POSE["lowerarm_" + s] = ("forearm_" + s, "hand_" + s, True)
    G["palm_" + s] = G["hand_" + s] + Vector((0.0, -PALM, 0.0))
    MAP_POSE["hand_" + s] = ("hand_" + s, "palm_" + s, False)
    for f in range(5):
        a, b, tip = "f%d_%d_a" % (side, f), "f%d_%d_b" % (side, f), "f%d_%d_tip" % (side, f)
        MAP_POSE["%s_01_%s" % (FINGER_MH[f], s)] = (a, b, False)
        MAP_POSE["%s_02_%s" % (FINGER_MH[f], s)] = (b, tip, False)
    MAP_POSE["thigh_" + s] = ("thigh_" + s, "shin_" + s, True)
    MAP_POSE["calf_" + s] = ("shin_" + s, "foot_" + s, True)
    MAP_POSE["foot_" + s] = ("foot_" + s, None, False)

bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for eb in rig.data.edit_bones:
    eb.use_connect = False
bpy.ops.object.mode_set(mode="POSE")
for b in rig.data.bones:
    b.inherit_scale = "NONE"


def depth(b):
    d = 0
    while b.parent:
        d += 1
        b = b.parent
    return d


for pb in sorted(rig.pose.bones, key=lambda p: depth(p.bone)):
    m = MAP_POSE.get(pb.name)
    if m is None:
        continue
    bpy.context.view_layer.update()
    cur = pb.matrix.copy()
    h = B(G[m[0]])
    rot3 = cur.to_3x3().normalized()
    y = rot3.col[1].normalized()
    scale_y = 1.0
    if m[1] is None:
        rot3 = (rig.matrix_world.to_3x3() @ pb.bone.matrix_local.to_3x3()).normalized()
    else:
        d = B(G[m[1]]) - h
        rot3 = y.rotation_difference(d.normalized()).to_matrix() @ rot3
        if m[2]:
            scale_y = d.length / pb.bone.length
    mat = rot3.to_4x4()
    mat.col[1] = mat.col[1] * scale_y
    mat.translation = h
    pb.matrix = mat
bpy.context.view_layer.update()
bpy.ops.object.mode_set(mode="OBJECT")

for o in meshes:
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    for mod in list(o.modifiers):
        if mod.type == "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=mod.name)
    o.parent = None
    o.matrix_world = Matrix.Identity(4)

# ------------------------------------------------------------ swap rig for 39-bone skeleton
MAP_W = {"Root": "pelvis", "pelvis": "pelvis", "spine_01": "spine", "spine_02": "spine", "spine_03": "chest",
         "neck_01": "neck", "head": "head"}
for side, s in ((0, "l"), (1, "r")):
    MAP_W["clavicle_" + s] = "chest"
    MAP_W["upperarm_" + s] = "upperarm_" + s
    MAP_W["lowerarm_" + s] = "forearm_" + s
    MAP_W["hand_" + s] = "hand_" + s
    for f in range(5):
        MAP_W["%s_01_%s" % (FINGER_MH[f], s)] = "f%d_%d_a" % (side, f)
        MAP_W["%s_02_%s" % (FINGER_MH[f], s)] = "f%d_%d_b" % (side, f)
        MAP_W["%s_03_%s" % (FINGER_MH[f], s)] = "f%d_%d_b" % (side, f)
    MAP_W["thigh_" + s] = "thigh_" + s
    MAP_W["calf_" + s] = "shin_" + s
    MAP_W["foot_" + s] = "foot_" + s
    MAP_W["ball_" + s] = "foot_" + s

bpy.data.objects.remove(rig)
arm_data = bpy.data.armatures.new("Skeleton")
arm = bpy.data.objects.new("Skeleton", arm_data)
bpy.context.scene.collection.objects.link(arm)
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = arm
arm.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
children = {}
for i, (_, parent, _) in enumerate(TABLE):
    children.setdefault(parent, []).append(i)
ebs = []
for i, (bname, parent, _) in enumerate(TABLE):
    eb = arm_data.edit_bones.new(bname)
    eb.head = B(G[bname])
    tail = B(G[bname[:-2] + "_tip"]) if bname.endswith("_b") and (bname[:-2] + "_tip") in G else None
    for c in children.get(i, []):
        cand = B(G[TABLE[c][0]])
        if (cand - eb.head).length > 0.02 and not TABLE[c][0].startswith("f"):
            tail = cand
            break
    eb.tail = tail if tail is not None else eb.head + Vector((0.0, 0.0, 0.05))
    if parent >= 0:
        eb.parent = ebs[parent]
    ebs.append(eb)
bpy.ops.object.mode_set(mode="OBJECT")

for o in meshes:
    me = o.data
    old = {g.index: g.name for g in o.vertex_groups}
    acc = [{} for _ in range(len(me.vertices))]
    for v in me.vertices:
        for ge in v.groups:
            target = MAP_W.get(old.get(ge.group, ""))
            if target and ge.weight > 0.0:
                acc[v.index][target] = acc[v.index].get(target, 0.0) + ge.weight
    for g in list(o.vertex_groups):
        o.vertex_groups.remove(g)
    groups = {bname: o.vertex_groups.new(name=bname) for bname, _, _ in TABLE}
    for vi, w in enumerate(acc):
        if not w:
            w = {"head": 1.0}
        top = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        total = sum(x for _, x in top)
        for bname, x in top:
            groups[bname].add([vi], x / total, "REPLACE")
    o.parent = arm
    o.modifiers.new("Skeleton", "ARMATURE").object = arm

# ------------------------------------------------------------ Soviet uniform + kit + export
tone = rng.uniform(0.94, 1.06)
tunic_rgb = tuple(c * tone for c in su_kit.TUNIC)
tunic_m = U.cloth("gymnastyorka", tunic_rgb, dust=0.14, dust_top=1.0, sweat=0.22, folds=0.25, ao=0.8, wear=0.35)
trous_m = U.cloth("sharovary", su_kit.SHAROVARY, dust=0.5, dust_top=0.8, folds=0.25, ao=0.8, wear=0.4)
boot_m = U.cloth("sapogi", su_kit.BOOT, fibre=0.03, mottle=0.2, dust=0.38, dust_top=0.3, folds=1.6, leather=True)
collar_m = U.plain("su_collar", tunic_rgb, rough=0.9)

NECK_C = Vector((0.0, 0.0))
_gn = U.group_names(human)
_neck_i = [i for i, n in _gn.items() if n == "neck"]
ring = [v.co for v in human.data.vertices if 1.45 < v.co.z < 1.50
        and any(g.group in _neck_i and g.weight > 0.5 for g in v.groups)]
if ring:
    NECK_C.x = sum(c.x for c in ring) / len(ring)
    NECK_C.y = sum(c.y for c in ring) / len(ring)


def collar_bot(co):
    ang = math.atan2(co.y - NECK_C.y, co.x - NECK_C.x)
    return 1.452 - 0.016 * math.sin(ang) + 0.016


def neck_r(co):
    return math.hypot(co.x - NECK_C.x, co.y - NECK_C.y)


torso = ("pelvis", "spine", "chest", "root")


def tunic_keep(co, b):
    if U.starts(b, U.HANDS) or b in ("head", "jaw"):
        return False
    if U.starts(b, U.ARMS) and co.z < 0.905:
        return False
    if co.z > collar_bot(co) and (neck_r(co) < 0.082 or b == "neck"):
        return False
    return 0.78 < co.z


def tunic_off(co, b):
    o = 0.018 if b in torso else 0.013
    if b in torso and 0.88 < co.z < 1.30:
        o += 0.006
    if co.z < 0.93:
        o += 0.014 * smoothstep(0.93, 0.78, co.z)
    return o


def trous_off(co, b):
    o = 0.011 + (0.010 if U.starts(b, ("thigh_",)) else 0.0)
    o = 0.004 + (o - 0.004) * (1.0 - smoothstep(0.70, 0.78, co.z))
    o += 0.011 * math.exp(-((co.z - 0.43) / 0.035) ** 2)
    return o


from mathutils.kdtree import KDTree  # noqa: E402
coll = CS.collider(human, "CollTunic", exclude=U.HANDS)
coll2 = CS.collider(human, "CollTrousers", exclude=U.HANDS + U.ARMS)
tunic = U.garment(human, arm, "Tunic", tunic_keep, tunic_off, mat=tunic_m)
U.level_rim(tunic, lambda co: co.z < 0.85, 0.78 - 0.012)
U.level_rim(tunic, lambda co: 0.86 < co.z < 0.96, 0.905)
U.shape_rim(tunic, lambda co: co.z > 1.38, lambda co: Vector((co.x, co.y, collar_bot(co))))

_tn = U.group_names(tunic)
_cpts = [v.co.copy() for v in tunic.data.vertices if v.co.z < 0.95 and any(
    U.starts(_tn.get(g.group, ""), U.ARMS) and g.weight > 0.5 for g in v.groups)]
cuff_kd = KDTree(max(1, len(_cpts)))
for _i, _p in enumerate(_cpts):
    cuff_kd.insert(_p, _i)
cuff_kd.balance()


def tunic_pin(co):
    if co.z > collar_bot(co) - 0.014 and neck_r(co) < 0.12:
        return 1.0
    if abs(co.z - su_kit.BELT_Z) < 0.022:
        return 1.0
    if co.z < 0.95 and cuff_kd.find(co)[2] < 0.012:
        return 1.0
    return 0.0


def tunic_tight(co, n):
    if abs(co.z - su_kit.BELT_Z) < 0.022:
        return co - n * 0.013
    if co.z < 0.95 and cuff_kd.find(co)[2] < 0.012:
        return co - n * 0.004
    return None


tunic_hi = CS.simulate(
    tunic, tunic_pin, tunic_tight,
    grow=lambda co: smoothstep(su_kit.BELT_Z + 0.015, su_kit.BELT_Z + 0.05, co.z) * smoothstep(1.32, 1.22, co.z),
    frames=60, shrink=-0.03, body=coll, self_collide=True, off_min=0.013, bending=0.06,
)
collar = U.collar_band(tunic, arm, NECK_C, lambda a: 1.452 - 0.016 * math.sin(a) + 0.060, collar_m)
trousers = U.garment(human, arm, "Trousers",
                     lambda co, b: 0.30 < co.z < 1.02 and (U.starts(b, U.LEGS) or b in torso),
                     trous_off, mat=trous_m)
trous_hi = CS.simulate(
    trousers,
    lambda co: 1.0 if (co.z > 0.985 or co.z < 0.385) else 0.0,
    lambda co, n: co - n * 0.008 if co.z < 0.385 else None,
    grow=lambda co: smoothstep(0.39, 0.42, co.z) * smoothstep(0.66, 0.55, co.z),
    frames=60, shrink=-0.03, body=coll2, bending=0.06,
)
boots = U.garment(human, arm, "Boots",
                  lambda co, b: 0.11 < co.z < 0.405 and (U.starts(b, U.LEGS) or U.starts(b, U.FEET)),
                  lambda co, b: 0.008 + 0.011 * smoothstep(0.16, 0.40, co.z), mat=boot_m)
U.level_rim(boots, lambda co: co.z > 0.3, 0.405)
sole_m = U.plain("sapogi_sole", (0.085, 0.078, 0.07), rough=0.55)
feet = [U.boot_foot(arm, B(G["foot_l"]).x, sole_m, "BootFoot_l"), U.boot_foot(arm, B(G["foot_r"]).x, sole_m, "BootFoot_r")]

CS.bake_from_hi([(trous_hi, trousers), (tunic_hi, tunic)], 2048, "su_uniform", extra_self=[boots])
for o in (tunic_hi, trous_hi, coll, coll2):
    bpy.data.objects.remove(o)

ref_body = U._copy_object(human, "RefBody")
U.strip_body(human, lambda co, b: U.starts(b, U.HANDS) or (U.starts(b, U.ARMS) and co.z < 0.925) or (co.z > collar_bot(co) - 0.035 and neck_r(co) < 0.097) or b in ("head", "jaw"))
hair = [o for o in meshes if "hair" in o.name.lower() or "short" in o.name.lower()]
kit = su_kit.build(ref_body, arm, tunic, collar, NECK_C, tunic_rgb, hair, rng, K.kit_material(), {"helmet": True})
bpy.data.objects.remove(ref_body)

for m in human.data.materials:
    if m.use_nodes:
        for n in m.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                a = n.inputs["Alpha"]
                for link in list(a.links):
                    m.node_tree.links.remove(link)
                a.default_value = 1.0
    if hasattr(m, "surface_render_method"):
        m.surface_render_method = "DITHERED"

meshes += [tunic, trousers, boots, kit] + feet + ([collar] if collar else [])
human.name = "Body"
for o in list(bpy.data.objects):
    if o.type == "MESH" and o not in meshes:
        bpy.data.objects.remove(o)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False, export_apply=False,
                          export_image_format="JPEG", export_animations=False)
print("exported", OUT)
