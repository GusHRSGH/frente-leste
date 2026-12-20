"""
Retargets SAM 3D Body OpenPose GLB animations (assets/animations/sam3d_raw/*.glb)
onto Frente Leste 1941's 39-bone soldier rig (tools/blender/donor_rig.glb) using
frame-by-frame joint-direction retargeting (scale/axis/proportion invariant).

Exports clean animation-only GLBs to assets/animations/soldiers/<base_name>.glb
with the exact 39-bone hierarchy so Godot 4.3 AnimationPlayer / SoldierAnimator
can play them directly on every soldier model with zero rig distortion.
"""
import math
import os
import sys
from pathlib import Path
import bpy
from mathutils import Vector, Matrix, Quaternion

DONOR_RIG = Path(r"c:\Users\Diplomat 2\Desktop\FreeLLMAPI - Teste\frente-leste\tools\blender\donor_rig.glb")
RAW_DIR = Path(r"c:\Users\Diplomat 2\Desktop\FreeLLMAPI - Teste\frente-leste\assets\animations\sam3d_raw")
OUT_DIR = Path(r"c:\Users\Diplomat 2\Desktop\FreeLLMAPI - Teste\frente-leste\assets\animations\soldiers")

# Canonical state mapping: keywords in video filename -> SoldierAnimConfig clip name
STATE_MAP = [
    ("crouch-walking", "crouch_walk"),
    ("crouching_with", "crouch"),
    ("dropping_into_tactical", "cover"),
    ("kneeling", "crouch"),
    ("belly_crawling", "crawl"),
    ("belly-diving", "dive"),
    ("diving_with", "dive"),
    ("lying_prone", "prone"),
    ("lying_flat", "prone"),
    ("lying_injured", "down"),
    ("injured_person_walking", "walk_injured"),
    ("sprinting", "run"),
    ("running_in_panic", "run_panic"),
    ("running", "run"),
    ("jogging", "run"),
    ("jogs_with", "run"),
    ("marching", "walk"),
    ("walking_with_heavy", "walk"),
    ("walking", "walk"),
    ("stepping_backward", "aim"),
    ("strafing", "aim"),
    ("pivoting", "alert"),
    ("standing_with_confident", "idle"),
    ("standing_in_studio", "idle"),
    ("holding_wooden_dowel_anxi", "alert"),
    ("holding_wooden_dowel_stan", "idle"),
    ("standing_with_wooden", "idle"),
    ("standing_carrying", "idle"),
    ("vaults_over", "vault"),
    ("stand-up", "stand_up"),
    ("lowering_into_prone", "prone"),
]


def get_joint_world(arm_obj, bone_name: str) -> Vector | None:
    pb = arm_obj.pose.bones.get(bone_name)
    if pb is None:
        return None
    return arm_obj.matrix_world @ pb.head


def aim_bone_local(pb, target_world_dir: Vector, arm_obj) -> Quaternion:
    """Computes local pose quaternion for pose bone pb so its +Y axis aligns with target_world_dir."""
    if target_world_dir.length < 1e-5:
        return Quaternion()
    tdir = target_world_dir.normalized()
    # Parent world matrix (excluding pb's own pose rotation)
    if pb.parent is not None:
        parent_w = arm_obj.matrix_world @ pb.parent.matrix
        rest_rel = pb.parent.bone.matrix_local.inverted() @ pb.bone.matrix_local
        base_w = parent_w @ rest_rel
    else:
        base_w = arm_obj.matrix_world @ pb.bone.matrix_local
    rest_dir = (base_w.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
    # Rotation in world space from rest_dir -> tdir, converted to bone local space
    rot_w = rest_dir.rotation_difference(tdir)
    base_rot = base_w.to_3x3().to_quaternion()
    return base_rot.inverted() @ rot_w @ base_rot


def retarget_one(src_glb: Path, dst_glb: Path) -> bool:
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # 1. Import SAM 3D OpenPose GLB
    bpy.ops.import_scene.gltf(filepath=str(src_glb))
    src_arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if src_arm is None or src_arm.animation_data is None or src_arm.animation_data.action is None:
        print(f"SKIP (no armature/action): {src_glb.name}", flush=True)
        return False

    act = src_arm.animation_data.action
    f_start = int(round(act.frame_range[0]))
    f_end = int(round(act.frame_range[1]))
    if f_end <= f_start:
        print(f"SKIP (empty range): {src_glb.name}", flush=True)
        return False

    # Sample OpenPose joint trajectories across all frames
    scene = bpy.context.scene
    scene.render.fps = 24
    joint_names = [
        "openpose_Neck", "openpose_Nose",
        "openpose_LShoulder", "openpose_LElbow", "openpose_LWrist",
        "openpose_RShoulder", "openpose_RElbow", "openpose_RWrist",
        "openpose_LHip", "openpose_LKnee", "openpose_LAnkle",
        "openpose_RHip", "openpose_RKnee", "openpose_RAnkle",
    ]
    samples = []
    for f in range(f_start, f_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        frame_pts = {}
        for jn in joint_names:
            p = get_joint_world(src_arm, jn)
            if p is not None:
                frame_pts[jn] = p.copy()
        samples.append((f - f_start, frame_pts))

    # 2. Fresh scene with our exact 39-bone donor_rig.glb (keeping only the armature)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(DONOR_RIG))
    dst_arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if dst_arm is None:
        print("ERROR: donor_rig.glb has no ARMATURE!", flush=True)
        return False

    # Remove donor mesh objects so output GLB is a lightweight pure animation clip (~40-90 KB)
    for o in list(bpy.data.objects):
        if o != dst_arm:
            bpy.data.objects.remove(o, do_unlink=True)

    dst_arm.animation_data_create()
    clip_name = dst_glb.stem
    new_act = bpy.data.actions.new(name=clip_name)
    dst_arm.animation_data.action = new_act

    for pb in dst_arm.pose.bones:
        pb.rotation_mode = "QUATERNION"

    # Reference hip height on frame 0 for clean in-place pelvis vertical motion
    f0_pts = samples[0][1]
    hip0 = (f0_pts["openpose_LHip"] + f0_pts["openpose_RHip"]) * 0.5 if ("openpose_LHip" in f0_pts and "openpose_RHip" in f0_pts) else Vector((0, 0, 1))
    pelvis_pb = dst_arm.pose.bones.get("pelvis")

    # Chain order (parent -> child) so child world matrices include parent pose.
    # Bone names MUST match donor_rig.glb & BodyMesh.BONES exactly (upperarm_l / upperarm_r).
    chain = [
        ("spine", "hip_mid", "openpose_Neck"),
        ("chest", "hip_mid", "openpose_Neck"),
        ("neck", "openpose_Neck", "openpose_Nose"),
        ("head", "openpose_Neck", "openpose_Nose"),
        ("upperarm_l", "openpose_LShoulder", "openpose_LElbow"),
        ("forearm_l", "openpose_LElbow", "openpose_LWrist"),
        ("upperarm_r", "openpose_RShoulder", "openpose_RElbow"),
        ("forearm_r", "openpose_RElbow", "openpose_RWrist"),
        ("thigh_l", "openpose_LHip", "openpose_LKnee"),
        ("shin_l", "openpose_LKnee", "openpose_LAnkle"),
        ("thigh_r", "openpose_RHip", "openpose_RKnee"),
        ("shin_r", "openpose_RKnee", "openpose_RAnkle"),
    ]

    scene = bpy.context.scene
    scene.render.fps = 24
    scene.frame_start = 0
    scene.frame_end = len(samples) - 1

    for frame_i, pts in samples:
        scene.frame_set(frame_i)
        if "openpose_LHip" not in pts or "openpose_RHip" not in pts or "openpose_Neck" not in pts:
            continue
        hip_mid = (pts["openpose_LHip"] + pts["openpose_RHip"]) * 0.5
        pts["hip_mid"] = hip_mid

        # Root pelvis vertical delta (crouching/prone/standing) + yaw facing
        if pelvis_pb is not None:
            dz = (hip_mid.z - hip0.z)
            pelvis_pb.location = Vector((0.0, dz * 0.85, 0.0))
            pelvis_pb.keyframe_insert(data_path="location", frame=frame_i)
            lr = (pts["openpose_RHip"] - pts["openpose_LHip"])
            lr_flat = Vector((lr.x, lr.y, 0.0))
            if lr_flat.length > 1e-4:
                yaw = math.atan2(lr_flat.y, lr_flat.x)
                pelvis_pb.rotation_quaternion = Quaternion((0.0, 0.0, 1.0), yaw * 0.35)
                pelvis_pb.keyframe_insert(data_path="rotation_quaternion", frame=frame_i)

        bpy.context.view_layer.update()
        for bname, j_a, j_b in chain:
            pb = dst_arm.pose.bones.get(bname)
            if pb is None or j_a not in pts or j_b not in pts:
                continue
            d = pts[j_b] - pts[j_a]
            q = aim_bone_local(pb, d, dst_arm)
            # Soften spine/chest split (50% each)
            if bname in ("spine", "chest"):
                q = Quaternion().slerp(q, 0.5)
            pb.rotation_quaternion = q
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame_i)
            bpy.context.view_layer.update()

    # Export clean animation-only GLB
    dst_glb.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(dst_glb),
        export_format="GLB",
        export_animations=True,
        export_skins=True,
        export_materials="NONE",
    )
    print(f"RETARGET OK: {dst_glb.name} ({len(samples)} frames, {round(dst_glb.stat().st_size/1024, 1)} KB)", flush=True)
    return True


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    raw_files = sorted(RAW_DIR.glob("*.glb"))
    ok_count = 0
    for src in raw_files:
        dst = OUT_DIR / src.name
        if dst.exists() and dst.stat().st_mtime >= src.stat().st_mtime:
            ok_count += 1
            continue
        if retarget_one(src, dst):
            ok_count += 1
    print(f"TOTAL RETARGETED: {ok_count}/{len(raw_files)}", flush=True)


if __name__ == "__main__":
    main()
