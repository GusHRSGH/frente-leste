"""A soldier's body from MakeHuman (MPFB, CC0 assets), fitted to the game's own skeleton.

1. MPFB builds a man (skin, eyes, brows, lashes, hair) and rigs him with its game_engine rig.
2. The rig is posed so every joint lands where the game's skeleton has it (body_mesh.gd: arms
   hanging, facing -Z in Godot), and that pose is applied as the new rest shape.
3. The MPFB rig is swapped for the game's 39 bones; vertex weights are summed bone by bone.
4. Exported as .glb. Godot rebuilds the skin binds from body_mesh.gd, so only the bone names
   and the rest shape matter here.

blender -b -P tools/blender/soldier_body.py -- out.glb [seed]
(not with --factory-startup: MPFB is a user extension)
"""
import math
import os
import random
import sys

import addon_utils
import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

args = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(args[0])
SEED = int(args[1]) if len(args) > 1 else 1
rng = random.Random(SEED)

bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
from bl_ext.user_default.mpfb.services.humanservice import HumanService  # noqa: E402
from bl_ext.user_default.mpfb.services.locationservice import LocationService  # noqa: E402

# ------------------------------------------------------------ the game's skeleton
# Same table as scripts/units/body_mesh.gd (Godot coordinates: +Y up, the man faces -Z).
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
FINGERS = [  # z offset, base length, tip length (thumb, index, middle, ring, little)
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
G = {}  # bone name -> rest position, Godot model space
for name, parent, off in TABLE:
    o = Vector(off)
    G[name] = o if parent < 0 else G[TABLE[parent][0]] + o
for side in range(2):
    for f in range(5):
        G["f%d_%d_tip" % (side, f)] = G["f%d_%d_b" % (side, f)] + Vector((0.0, -FINGERS[f][2], 0.0))


def B(v):
    """Godot model space -> Blender (Z up). glTF export maps it back."""
    return Vector((v.x, -v.z, v.y))


# ------------------------------------------------------------ the man
macro = {
    "gender": 1.0,
    "age": 0.5 + rng.uniform(-0.06, 0.05),
    "muscle": 0.55 + rng.uniform(0.0, 0.2),
    "weight": 0.45 + rng.uniform(0.0, 0.15),
    "proportions": 0.6,
    "height": 0.68,
    "cupsize": 0.5,
    "firmness": 0.5,
    "race": {"asian": 0.0, "caucasian": 1.0, "african": 0.0},
}
human = HumanService.create_human(macro_detail_dict=macro, scale=0.1)
DATA = LocationService.get_user_data()


def asset(*parts):
    return os.path.join(DATA, *parts)


HumanService.set_character_skin(asset("skins", "young_caucasian_male", "young_caucasian_male.mhmat"), human, skin_type="GAMEENGINE")
# The rig first: assets added after it get their weights from the body.
rig = HumanService.add_builtin_rig(human, "game_engine")
for kind, rel in [("Eyes", ("eyes", "low-poly", "low-poly.mhclo")),
                  ("Eyebrows", ("eyebrows", "eyebrow001", "eyebrow001.mhclo")),
                  ("Eyelashes", ("eyelashes", "eyelashes02", "eyelashes02.mhclo")),
                  ("Hair", ("hair", "short02", "short02.mhclo"))]:
    HumanService.add_mhclo_asset(asset(*rel), human, asset_type=kind, subdiv_levels=0, material_type="GAMEENGINE")
meshes = [o for o in bpy.data.objects if o.type == "MESH" and (o is human or o.parent in (human, rig))]
print("meshes:", [o.name for o in meshes])


def bake_body(obj):
    """Fold the shape keys into the mesh and drop the hidden helper geometry."""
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

# ------------------------------------------------------------ turn him round
# MakeHuman faces -Y in Blender (= +Z in glTF). The game's man faces -Z: turn 180 degrees.
bpy.ops.object.select_all(action="DESELECT")
rig.rotation_euler = (0.0, 0.0, math.pi)
bpy.context.view_layer.update()
for o in [rig] + meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

# Scale him to the game's man: neck to ankle as long as ours.
neck_z = (rig.matrix_world @ rig.data.bones["neck_01"].head_local).z
foot_z = (rig.matrix_world @ rig.data.bones["foot_l"].head_local).z
S = (G["neck"].y - G["foot_l"].y) / (neck_z - foot_z)
print("scale %.3f" % S)
rig.scale = (S, S, S)
bpy.context.view_layer.update()
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

# ------------------------------------------------------------ pose onto our joints
MAP_POSE = {  # MPFB bone -> (head target, tail target, stretch to length?)
    # The spine keeps its own proportions: only the pelvis and the neck are pinned.
    "pelvis": ("pelvis", None, False),
    "neck_01": ("neck", "head", True),
    "head": ("head", None, False),
}
G["spine_mid"] = (G["spine"] + G["chest"]) * 0.5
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

INV = {}
for k, (h, t, s) in MAP_POSE.items():
    INV[k] = h
for b in rig.data.bones:
    hl = rig.matrix_world @ b.head_local
    ours = INV.get(b.name)
    if ours and not b.name.startswith(("index", "middle", "ring", "pinky", "thumb")):
        print("joint %-12s mh (%.3f %.3f %.3f)  ours (%.3f %.3f %.3f)" % ((b.name,) + tuple(hl) + tuple(B(G[ours]))))
for o in meshes:
    print("mods", o.name, [m.type for m in o.modifiers], "groups", len(o.vertex_groups))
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


report = []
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
        # Pinned bones (pelvis, head, feet) keep the way they were turned at rest, so the
        # head does not tip back with the straightened neck.
        rot3 = (rig.matrix_world.to_3x3() @ pb.bone.matrix_local.to_3x3()).normalized()
    else:
        d = B(G[m[1]]) - h
        q = y.rotation_difference(d.normalized())
        rot3 = q.to_matrix() @ rot3
        if m[2]:
            scale_y = d.length / pb.bone.length
    report.append("%-12s moved %.3f  stretch %.2f" % (pb.name, (cur.translation - h).length, scale_y))
    mat = rot3.to_4x4()
    mat.col[1] = mat.col[1] * scale_y
    mat.translation = h
    pb.matrix = mat
bpy.context.view_layer.update()
print("\n".join(report))
bpy.ops.object.mode_set(mode="OBJECT")

# Apply the pose to the meshes as their new rest shape.
for o in meshes:
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    for mod in list(o.modifiers):
        if mod.type == "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=mod.name)
    o.parent = None
    o.matrix_world = Matrix.Identity(4)

# ------------------------------------------------------------ our skeleton and weights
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
for i, (name, parent, off) in enumerate(TABLE):
    children.setdefault(parent, []).append(i)
ebs = []
for i, (name, parent, off) in enumerate(TABLE):
    eb = arm_data.edit_bones.new(name)
    eb.head = B(G[name])
    tail = None
    if name + "_tip" in [k for k in G] and name.endswith("_b"):
        tail = B(G[name[:-2] + "_tip"])
    for c in children.get(i, []):
        cand = B(G[TABLE[c][0]])
        if (cand - eb.head).length > 0.02 and not TABLE[c][0].startswith("f"):
            tail = cand
            break
    if tail is None:
        tail = eb.head + Vector((0.0, 0.0, 0.05))
    eb.tail = tail
    if parent >= 0:
        eb.parent = ebs[parent]
    ebs.append(eb)
bpy.ops.object.mode_set(mode="OBJECT")

for o in meshes:
    me = o.data
    old = {g.index: g.name for g in o.vertex_groups}
    acc = [dict() for _ in range(len(me.vertices))]
    for v in me.vertices:
        for ge in v.groups:
            target = MAP_W.get(old.get(ge.group, ""))
            if target and ge.weight > 0.0:
                acc[v.index][target] = acc[v.index].get(target, 0.0) + ge.weight
    for g in list(o.vertex_groups):
        o.vertex_groups.remove(g)
    groups = {name: o.vertex_groups.new(name=name) for name, _, _ in TABLE}
    unweighted = 0
    for vi, w in enumerate(acc):
        if not w:
            unweighted += 1
            w = {"head": 1.0}
        top = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        total = sum(x for _, x in top)
        for name, x in top:
            groups[name].add([vi], x / total, "REPLACE")
    o.parent = arm
    mod = o.modifiers.new("Skeleton", "ARMATURE")
    mod.object = arm
    print("weights", o.name, "verts", len(me.vertices), "unweighted", unweighted)

# ------------------------------------------------------------ the uniform
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import uniform_lib as U  # noqa: E402

FACTION = args[2] if len(args) > 2 else "de"
garments = []


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


if FACTION == "de":
    tone = rng.uniform(0.94, 1.06)
    tunic_m = U.cloth("feldbluse", (0.33 * tone, 0.36 * tone, 0.29 * tone), dust=0.12, dust_top=1.0, sweat=0.22, folds=0.25, ao=0.8, wear=0.35,
                      seams=(U.seam_line("X", 0.012, zmin=0.8, zmax=1.45, side=1),  # front closure
                             U.seam_line("Z", 0.80, zmax=0.95),  # hem stitching
                             U.seam_line("Z", 0.945, zmax=0.96)))  # cuff seams
    trous_m = U.cloth("hose", (0.30, 0.315, 0.29), dust=0.5, dust_top=0.8, folds=0.25, ao=0.8, wear=0.4)
    boot_m = U.cloth("stiefel", (0.07, 0.062, 0.055), fibre=0.03, mottle=0.2, dust=0.35, dust_top=0.3,
                     folds=1.6, leather=True)
    collar_m = U.plain("kragen", (0.13, 0.17, 0.14), rough=0.9)
    torso = ("pelvis", "spine", "chest", "root")

    def tunic_keep(co, b):
        if starts(b, U.HANDS) or b in ("head", "jaw"):
            return False
        if starts(b, U.ARMS) and co.z < 0.905:
            return False
        if co.z > collar_bot(co) and (neck_r(co) < NECK_HOLE or b == "neck"):
            return False
        return 0.80 < co.z

    NECK_C = Vector((0.0, 0.0))
    NECK_HOLE = 0.082

    def neck_ang(co):
        return math.atan2(co.y - NECK_C.y, co.x - NECK_C.x)

    def collar_bot(co):
        # the neck hole: low at the throat (+Y), high at the nape
        return 1.452 - 0.016 * math.sin(neck_ang(co)) + 0.016

    def neck_r(co):
        return math.hypot(co.x - NECK_C.x, co.y - NECK_C.y)

    def neck_cut(co):
        # the collar line: low at the throat, high at the nape (man faces +Y)
        return 1.462 + 0.04 * smoothstep(0.02, -0.07, co.y)

    def boot_shape(co, b, n):
        """A marching boot's foot: rounded toe cap, flat sole, heel, rising instep."""
        if co.z > 0.15:
            return None
        x0 = B(G["foot_l" if co.x < 0 else "foot_r"]).x
        y = max(-0.085, min(0.235, co.y))
        t = (y + 0.085) / 0.32  # 0 heel .. 1 toe
        half_w = 0.046 + 0.009 * math.sin(math.pi * min(1.0, t * 1.3))
        top = 0.15 - 0.085 * smoothstep(0.3, 0.92, t)
        if t > 0.8:
            k = math.sqrt(max(0.0, 1.0 - ((t - 0.8) / 0.2) ** 2))
            half_w *= 0.45 + 0.55 * k
            top = 0.012 + (top - 0.012) * (0.55 + 0.45 * k)
        bot = -0.012
        zc, hz = (top + bot) / 2, (top - bot) / 2
        a = math.atan2((co.z - zc) / hz, (co.x - x0) / half_w)
        c, s = math.cos(a), math.sin(a)
        p = 2.8
        px = half_w * math.copysign(abs(c) ** (2 / p), c)
        pz = hz * math.copysign(abs(s) ** (2 / p), s)
        tgt = Vector((x0 + px, y, zc + pz))
        w = smoothstep(0.15, 0.11, co.z)
        return co.lerp(tgt, w)

    def tunic_off(co, b):
        o = 0.018 if b in torso else 0.013
        if b in torso and 0.88 < co.z < 1.30:
            o += 0.006
        if co.z < 0.93:
            o += 0.014 * smoothstep(0.93, 0.80, co.z)
        return o

    def trous_keep(co, b):
        return 0.30 < co.z < 1.02 and (starts(b, U.LEGS) or b in torso)

    def trous_off(co, b):
        o = 0.011
        if starts(b, ("thigh_",)):
            o += 0.008
        # under the tunic's skirt the trousers lie flat, so the skirt always covers them
        o = 0.004 + (o - 0.004) * (1.0 - smoothstep(0.70, 0.80, co.z))
        o += 0.009 * math.exp(-((co.z - 0.43) / 0.035) ** 2)  # bloused over the boot top
        return o

    def boot_keep(co, b):
        return 0.11 < co.z < 0.405 and (starts(b, U.LEGS) or starts(b, U.FEET))

    def boot_smooth(co, b):
        return 40 if co.z < 0.10 else (8 if co.z < 0.2 else 0)

    def boot_off(co, b):
        return 0.008 + 0.011 * smoothstep(0.16, 0.40, co.z)

    def body_keep(co, b):
        if starts(b, U.HANDS):
            return True
        if starts(b, U.ARMS) and co.z < 0.925:
            return True
        return (co.z > collar_bot(co) - 0.035 and neck_r(co) < NECK_HOLE + 0.015) or b in ("head", "jaw")

    def starts(name, prefixes):
        return U.starts(name, prefixes)

    # the neck's axis, from the skin around it
    _gn = U.group_names(human)
    _neck_i = [i for i, n in _gn.items() if n == "neck"]
    ring = [v.co for v in human.data.vertices if 1.45 < v.co.z < 1.50
            and any(g.group in _neck_i and g.weight > 0.5 for g in v.groups)]
    print("neck ring", len(ring))
    NECK_C.x = sum(c.x for c in ring) / len(ring)
    NECK_C.y = sum(c.y for c in ring) / len(ring)
    import cloth_sim as CS  # noqa: E402
    from mathutils.kdtree import KDTree  # noqa: E402
    coll = CS.collider(human, "CollTunic", exclude=U.HANDS)
    coll2 = CS.collider(human, "CollTrousers", exclude=U.HANDS + U.ARMS)
    tunic = U.garment(human, arm, "Tunic", tunic_keep, tunic_off, mat=tunic_m)
    U.level_rim(tunic, lambda co: co.z < 0.86, 0.80 - 0.012)
    U.level_rim(tunic, lambda co: 0.86 < co.z < 0.96, 0.905)
    U.shape_rim(tunic, lambda co: co.z > 1.38,
                lambda co: Vector((co.x, co.y, collar_bot(co))))

    def near_set(pts):
        kd = KDTree(max(1, len(pts)))
        for i, p in enumerate(pts):
            kd.insert(p, i)
        kd.balance()
        return kd

    _tn = U.group_names(tunic)
    cuff_kd = near_set([v.co.copy() for v in tunic.data.vertices if v.co.z < 0.95 and any(
        U.starts(_tn.get(g.group, ""), U.ARMS) and g.weight > 0.5 for g in v.groups)])
    BELT = 1.01

    def tunic_pin(co):
        if co.z > collar_bot(co) - 0.014 and neck_r(co) < 0.12:
            return 1.0
        if abs(co.z - BELT) < 0.021:
            return 1.0
        if co.z < 0.95 and cuff_kd.find(co)[2] < 0.012:
            return 1.0
        return 0.0

    def tunic_tight(co, n):
        if abs(co.z - BELT) < 0.021:
            return co - n * 0.013  # the belt pulls the cloth in
        if co.z < 0.95 and cuff_kd.find(co)[2] < 0.012:
            return co - n * 0.004
        return None

    def zmap(z, z0, z1, k):
        """Stretch [z0, z1] by k, shifting what lies above: extra cloth along the length."""
        if z <= z0:
            return z
        if z <= z1:
            return z0 + (z - z0) * k
        return z + (z1 - z0) * (k - 1.0)

    def tunic_rest(co, n):
        # more cloth between the belt and the chest (it blouses over the belt) and down the
        # sleeves (they gather at the elbow and the cuff)
        co.z = zmap(co.z, BELT + 0.02, 1.28, 1.3)
        return co

    tunic_hi = CS.simulate(tunic, tunic_pin, tunic_tight, grow=lambda co: smoothstep(BELT + 0.015, BELT + 0.05, co.z) * smoothstep(1.32, 1.22, co.z), frames=60, shrink=-0.03, body=coll, self_collide=True, off_min=0.013,
                           bending=0.06)

    def collar_top(a):
        # angle 0 = +X; the nape (-Y) is higher than the throat (+Y)
        return 1.452 - 0.016 * math.sin(a) + 0.016 + 0.044

    collar = U.collar_band(tunic, arm, NECK_C, collar_top, collar_m)
    n_collar = len(collar.data.vertices) if collar else 0
    trousers = U.garment(human, arm, "Trousers", trous_keep, trous_off, mat=trous_m)

    def trous_pin(co):
        if co.z > 0.985 or co.z < 0.385:
            return 1.0
        return 0.0

    def trous_tight(co, n):
        if co.z < 0.385:
            return co - n * 0.008  # tucked into the boot
        return None

    def trous_rest(co, n):
        co.z = zmap(co.z, 0.385, 0.62, 1.35)  # long in the leg: it bunches over the boot top
        return co

    trous_hi = CS.simulate(trousers, trous_pin, trous_tight, grow=lambda co: smoothstep(0.39, 0.42, co.z) * smoothstep(0.66, 0.55, co.z), frames=60, shrink=-0.03, body=coll2,
                           bending=0.06)
    boots = U.garment(human, arm, "Boots", boot_keep, boot_off, mat=boot_m)
    sole_m = U.plain("stiefel_fuss", (0.085, 0.078, 0.07), rough=0.55)
    feet = [U.boot_foot(arm, B(G["foot_l"]).x, sole_m, "BootFoot_l"), U.boot_foot(arm, B(G["foot_r"]).x, sole_m, "BootFoot_r")]
    U.level_rim(boots, lambda co: co.z > 0.3, 0.405)
    ref_body = U._copy_object(human, "RefBody")
    U.strip_body(human, body_keep)
    garments = [tunic, trousers, boots]
    extras = feet + ([collar] if collar else [])
    print("uniform: tunic %d, trousers %d, boots %d verts, collar %d, body left %d" % (
        len(tunic.data.vertices), len(trousers.data.vertices), len(boots.data.vertices), n_collar,
        len(human.data.vertices)))
    if os.environ.get("DEBUG_HI"):
        bpy.ops.object.select_all(action="DESELECT")
        for o in (tunic_hi, trous_hi):
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.environ["DEBUG_HI"], export_format="GLB", use_selection=True)
    CS.bake_from_hi([(trous_hi, trousers), (tunic_hi, tunic)], 2048, "de_uniform", extra_self=[boots])
    for o in (tunic_hi, trous_hi, coll, coll2):
        bpy.data.objects.remove(o)
    import de_kit  # noqa: E402
    hair = [o for o in meshes if "hair" in o.name.lower() or "short" in o.name.lower()]
    print("hair objects", [o.name for o in hair], "all", [o.name for o in meshes])
    kit = de_kit.build(ref_body, arm, tunic, collar, NECK_C, (0.33 * tone, 0.36 * tone, 0.29 * tone), hair, rng,
                       __import__("gear_lib").kit_material(), {"helmet": True})
    print("kit verts", len(kit.data.vertices))
    bpy.data.objects.remove(ref_body)
    meshes += garments + extras + [kit]

# ------------------------------------------------------------ materials and export


def make_opaque(mat):
    if mat.use_nodes:
        for n in mat.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                a = n.inputs["Alpha"]
                for link in list(a.links):
                    mat.node_tree.links.remove(link)
                a.default_value = 1.0
    if hasattr(mat, "surface_render_method"):
        mat.surface_render_method = "DITHERED"


for m in human.data.materials:
    make_opaque(m)
human.name = "Body"
for o in list(bpy.data.objects):
    if o.type == "MESH" and o not in meshes:
        print("removing stray", o.name)
        bpy.data.objects.remove(o)
lo = min((o.matrix_world @ Vector(c)).z for o in meshes for c in o.bound_box)
hi = max((o.matrix_world @ Vector(c)).z for o in meshes for c in o.bound_box)
print("height %.3f (feet %.3f, top %.3f)" % (hi - lo, lo, hi))
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False, export_apply=False,
                          export_image_format="JPEG",
                          export_animations=False)
print("exported", OUT)
