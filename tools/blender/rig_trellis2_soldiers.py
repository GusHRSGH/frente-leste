#!/usr/bin/env python3
"""
Post-processes raw Trellis 2 soldier GLBs (assets/models/soldiers/raw/*.glb) in Blender 4.3:
1. Removes loose floating islands, normalizes height (1.76 m), centers X/Y, places soles at Z=0,
   and rotates 180° around Z so all soldiers face +Y in Blender (= -Z in Godot glTF export).
2. Enforces matte military PBR (roughness >= 0.86, metallic <= 0.10, zero emission) and resizes
   embedded textures safely (1024x1024 LOD0, 512x512 LOD1).
3. Decimates cleanly to RTS budget (~7,200 tris LOD0, ~2,800 tris LOD1).
4. Computes clean anatomical capsule-based skinning directly against the 39-bone donor_rig.glb
   posed in the mesh's exact A-pose (rigid helmet/head & boot soles, smooth shoulder/hip blends,
   max 4 influences/vertex), then smoothly bakes the A-pose arms down into the canonical Rest Pose
   (matching BodyMesh.make_skin() 1:1 with zero shoulder spikes).
5. Exports rigged LOD0 (<name>.glb) and LOD1 (<name>_lod1.glb) to assets/models/soldiers/.
"""

import json
import math
import sys
import tempfile
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Euler

PROJECT_ROOT = Path(r"c:\Users\Diplomat 2\Desktop\FreeLLMAPI - Teste\frente-leste")
DONOR_RIG = PROJECT_ROOT / "tools" / "blender" / "donor_rig.glb"
RAW_DIR = PROJECT_ROOT / "assets" / "models" / "soldiers" / "raw"
OUT_DIR = PROJECT_ROOT / "assets" / "models" / "soldiers"
STATS_PATH = RAW_DIR / "rig_stats.json"

TARGET_HEIGHT = 1.76
LOD0_TRIS = 7200
LOD1_TRIS = 2800

# Visually verified per-model Trellis 2 Z-rotation (degrees) from raw orientation -> +Y in Blender (-Z in Godot)
ROTATE_Z_DEG = {
    "de_rifleman": 0.0,
    "de_medic": 0.0,
    "de_officer": 180.0,
    "de_crew": 180.0,
    "su_rifleman": 90.0,
    "su_rifleman_pilotka": 180.0,
    "su_officer": 180.0,
    "su_medic": 180.0,
    "su_crew": 90.0,
}


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    only = set()
    for a in argv:
        if a.startswith("--only="):
            only = {s.strip() for s in a.split("=", 1)[1].split(",") if s.strip()}
    return only


def get_world_bbox(obj):
    pts = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    zs = [p.z for p in pts]
    return Vector((min(xs), min(ys), min(zs))), Vector((max(xs), max(ys), max(zs)))


def remove_small_islands(obj, min_ratio=0.015):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    visited = set()
    components = []
    for v in bm.verts:
        if v.index in visited:
            continue
        stack = [v]
        comp = []
        visited.add(v.index)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.link_edges:
                other = e.other_vert(cur)
                if other.index not in visited:
                    visited.add(other.index)
                    stack.append(other)
        components.append(comp)

    if len(components) > 1:
        components.sort(key=len, reverse=True)
        main_len = len(components[0])
        to_del = []
        for comp in components[1:]:
            if len(comp) < main_len * min_ratio:
                to_del.extend(comp)
        if to_del:
            bmesh.ops.delete(bm, geom=to_del, context="VERTS")
            bm.to_mesh(obj.data)
            obj.data.update()
    bm.free()


def normalize_and_orient(obj, soldier_name: str):
    """
    Normalize height to TARGET_HEIGHT, soles on Z=0, centered X/Y, and apply verified
    facing orientation so every single soldier faces +Y in Blender (= -Z in Godot).
    """
    bpy.context.view_layer.update()
    bmin, bmax = get_world_bbox(obj)
    h = max(0.001, bmax.z - bmin.z)
    sc = TARGET_HEIGHT / h
    cx = 0.5 * (bmin.x + bmax.x)
    cy = 0.5 * (bmin.y + bmax.y)

    obj.location = Vector((-cx * sc, -cy * sc, -bmin.z * sc))
    obj.scale = obj.scale * sc
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.select_set(False)

    deg = ROTATE_Z_DEG.get(soldier_name, 0.0)
    if abs(deg) > 0.1:
        obj.rotation_mode = "XYZ"
        obj.rotation_euler = Euler((0.0, 0.0, math.radians(deg)), "XYZ")
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
        obj.select_set(False)

    # Re-seat soles exactly on Z = 0 and center X/Y
    bmin, bmax = get_world_bbox(obj)
    obj.location = Vector((-0.5 * (bmin.x + bmax.x), -0.5 * (bmin.y + bmax.y), -bmin.z))
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    obj.select_set(False)


def estimate_a_pose_angle(obj) -> float:
    angles = []
    sh_x = 0.185
    sh_z = 1.43
    for v in obj.data.vertices:
        ax = abs(v.co.x)
        if ax > 0.27 and 0.85 < v.co.z < 1.44:
            dx = ax - sh_x
            dz = sh_z - v.co.z
            if dz > 0.05:
                ang = math.atan2(dx, dz)
                if 0.15 < ang < 1.35:
                    angles.append(ang)
    if not angles:
        return math.radians(38.0)
    angles.sort()
    med = angles[int(len(angles) * 0.65)]
    return max(math.radians(24.0), min(math.radians(52.0), med))


def enforce_matte_pbr_and_resize(obj, max_tex_size: int):
    tmp_dir = Path(tempfile.gettempdir()) / "frente_leste_tex_tmp"
    tmp_dir.mkdir(parents=True, exist_ok=True)

    for idx, img in enumerate(list(bpy.data.images)):
        if img.size[0] == 0 or img.size[1] == 0:
            continue
        if img.size[0] > max_tex_size or img.size[1] > max_tex_size:
            img.pixels[0]
            img.scale(max_tex_size, max_tex_size)
            tmp_png = tmp_dir / f"tex_{idx}_{max_tex_size}.png"
            img.filepath_raw = str(tmp_png)
            img.file_format = "PNG"
            img.save()
            img.reload()
            img.pack()

    for mat in obj.data.materials:
        if mat is None or not mat.use_nodes:
            continue
        nt = mat.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = 0.0
        met_in = bsdf.inputs.get("Metallic")
        if met_in is not None and not met_in.is_linked:
            met_in.default_value = min(met_in.default_value, 0.10)
        rough_in = bsdf.inputs.get("Roughness")
        if rough_in is not None and not rough_in.is_linked:
            rough_in.default_value = max(rough_in.default_value, 0.86)
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.22


def decimate_mesh(obj, target_tris: int):
    cur_tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if cur_tris <= target_tris:
        return cur_tris
    ratio = max(0.01, min(1.0, float(target_tris) / float(cur_tris)))
    mod = obj.modifiers.new(name="RTS_Decimate", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def smoothstep(e0: float, e1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - e0) / max(1e-6, e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def assign_anatomical_weights(soldier, arm, apose_ang: float):
    """
    Clean anatomical skinning directly onto the 39 canonical bones of donor_rig.glb,
    computed in the soldier's actual A-pose geometry so arms, shoulders, coat skirt,
    helmet, and boots deform cleanly with ZERO spikes or stray torso-to-arm bleeding.
    """
    soldier.vertex_groups.clear()
    vgs = {}
    for b in arm.data.bones:
        vgs[b.name] = soldier.vertex_groups.new(name=b.name)

    sh_x = 0.185
    sh_z = 1.435
    # Unit direction along the A-pose arm from shoulder toward wrist
    arm_dx = math.sin(apose_ang)
    arm_dz = -math.cos(apose_ang)

    for v in soldier.data.vertices:
        x, y, z = v.co.x, v.co.y, v.co.z
        ax = abs(x)
        side = "_l" if x < 0.0 else "_r"
        weights = {}

        # 1. Rigid helmet & skull (never stretches)
        if z >= 1.54 and ax < 0.20:
            weights["head"] = 1.0

        # 2. Rigid boot soles
        elif z <= 0.075:
            weights["foot" + side] = 1.0

        # 3. Arms & smooth shoulder transition (computed along the actual A-pose arm axis!)
        elif ax > 0.175 and 0.72 < z < 1.52:
            # Project onto arm axis starting from shoulder (sh_x, sh_z)
            rx = ax - sh_x
            rz = z - sh_z
            along = rx * arm_dx + rz * arm_dz  # 0 at shoulder, ~0.29 at elbow, ~0.55 at wrist
            perp = abs(rx * (-arm_dz) + rz * arm_dx)

            # Is this vertex on the arm (or shoulder cap) vs. lower torso/hip pouch?
            is_arm = (along > -0.06 and perp < 0.145 and (ax > 0.225 or z > 1.24))
            if is_arm:
                # Smooth shoulder blend from chest -> upperarm across along in [-0.04..+0.07]
                arm_w = smoothstep(-0.04, 0.075, along)
                if along < 0.25:
                    ua_w = arm_w
                    fa_w = 0.0
                    ha_w = 0.0
                elif along < 0.34:
                    t_el = smoothstep(0.24, 0.34, along)
                    ua_w = arm_w * (1.0 - t_el)
                    fa_w = arm_w * t_el
                    ha_w = 0.0
                elif along < 0.50:
                    ua_w = 0.0
                    fa_w = arm_w
                    ha_w = 0.0
                else:
                    t_wr = smoothstep(0.49, 0.56, along)
                    ua_w = 0.0
                    fa_w = arm_w * (1.0 - t_wr)
                    ha_w = arm_w * t_wr

                if 1.0 - arm_w > 0.001:
                    weights["chest"] = 1.0 - arm_w
                if ua_w > 0.001:
                    weights["upperarm" + side] = ua_w
                if fa_w > 0.001:
                    weights["forearm" + side] = fa_w
                if ha_w > 0.001:
                    weights["hand" + side] = ha_w

        # 4. Legs & smooth coat-skirt / hip transition
        if not weights and z < 0.92:
            if z < 0.14:
                t_an = smoothstep(0.075, 0.14, z)
                weights["foot" + side] = 1.0 - t_an
                weights["shin" + side] = t_an
            elif z < 0.44:
                weights["shin" + side] = 1.0
            elif z < 0.54:
                t_kn = smoothstep(0.44, 0.54, z)
                weights["shin" + side] = 1.0 - t_kn
                weights["thigh" + side] = t_kn
            elif z < 0.78:
                weights["thigh" + side] = 1.0
            else:
                # Smooth hip/tunic skirt blend: thigh -> pelvis across z in [0.78..0.92]
                t_hip = smoothstep(0.78, 0.92, z)
                weights["thigh" + side] = 1.0 - t_hip
                weights["pelvis"] = t_hip

        # 5. Torso / Neck / Head transition
        if not weights:
            if z < 1.04:
                t_sp = smoothstep(0.92, 1.04, z)
                weights["pelvis"] = 1.0 - t_sp
                weights["spine"] = t_sp
            elif z < 1.24:
                t_ch = smoothstep(1.06, 1.24, z)
                weights["spine"] = 1.0 - t_ch
                weights["chest"] = t_ch
            elif z < 1.44:
                weights["chest"] = 1.0
            elif z < 1.50:
                t_nk = smoothstep(1.43, 1.50, z)
                weights["chest"] = 1.0 - t_nk
                weights["neck"] = t_nk
            else:
                t_hd = smoothstep(1.49, 1.55, z)
                weights["neck"] = 1.0 - t_hd
                weights["head"] = t_hd

        total = sum(weights.values())
        if total > 1e-6:
            for bname, w in weights.items():
                if bname in vgs and w > 0.001:
                    vgs[bname].add([v.index], w / total, "REPLACE")

    bpy.context.view_layer.objects.active = soldier
    soldier.select_set(True)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    soldier.select_set(False)


def lower_apose_arms_directly(soldier, apose_ang: float):
    """
    Directly rotates A-pose arm vertices DOWN into the canonical arms-down Rest Pose
    around each shoulder pivot (±0.185, 0, 1.435) in the world X-Z plane.
    100% immune to bone local-axis ambiguity: |x| strictly decreases toward 0.185 and z moves down!
    """
    sh_x = 0.185
    sh_z = 1.435
    arm_dx = math.sin(apose_ang)
    arm_dz = -math.cos(apose_ang)
    # Rotating (rx, rz) from (sin(a), -cos(a)) to (0, -1):
    # rx' = rx * cos(a) + rz * sin(a)
    # rz' = -rx * sin(a) + rz * cos(a)
    for v in soldier.data.vertices:
        x, y, z = v.co.x, v.co.y, v.co.z
        ax = abs(x)
        if ax > 0.175 and 0.72 < z < 1.52:
            rx = ax - sh_x
            rz = z - sh_z
            along = rx * arm_dx + rz * arm_dz
            perp = abs(rx * (-arm_dz) + rz * arm_dx)
            if along > -0.05 and perp < 0.145 and (ax > 0.225 or z > 1.24):
                w = smoothstep(-0.04, 0.09, along)
                ang = apose_ang * w
                ca = math.cos(ang)
                sa = math.sin(ang)
                new_rx = rx * ca + rz * sa
                new_rz = -rx * sa + rz * ca
                sgn = -1.0 if x < 0.0 else 1.0
                v.co.x = sgn * (sh_x + new_rx)
                v.co.z = sh_z + new_rz
    soldier.data.update()


def build_rigged_variant(raw_glb: Path, out_glb: Path, target_tris: int, max_tex: int) -> dict:
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # 1. Import Trellis 2 raw mesh
    bpy.ops.import_scene.gltf(filepath=str(raw_glb))
    raw_meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not raw_meshes:
        raise RuntimeError(f"No mesh found in {raw_glb}")

    if len(raw_meshes) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for m in raw_meshes:
            m.select_set(True)
        bpy.context.view_layer.objects.active = raw_meshes[0]
        bpy.ops.object.join()
    soldier = raw_meshes[0]
    soldier.name = raw_glb.stem

    for o in list(bpy.data.objects):
        if o != soldier:
            bpy.data.objects.remove(o, do_unlink=True)

    remove_small_islands(soldier)
    normalize_and_orient(soldier, raw_glb.stem)
    enforce_matte_pbr_and_resize(soldier, max_tex)
    final_tris = decimate_mesh(soldier, target_tris)
    apose_ang = estimate_a_pose_angle(soldier)

    # 2. Import donor_rig.glb (keeping ONLY the 39-bone Armature in pure Rest Pose)
    pre_objs = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(DONOR_RIG))
    new_objs = [o for o in bpy.data.objects if o not in pre_objs]
    arm = next((o for o in new_objs if o.type == "ARMATURE"), None)
    if arm is None:
        raise RuntimeError("donor_rig.glb missing Armature!")

    for o in list(bpy.data.objects):
        if o not in (soldier, arm):
            bpy.data.objects.remove(o, do_unlink=True)

    # 3. Assign clean anatomical weights in A-pose BEFORE lowering arms, then lower arms mathematically
    #    directly in the world X-Z plane so they align 1:1 with the arms-down Rest Pose skeleton!
    assign_anatomical_weights(soldier, arm, apose_ang)
    lower_apose_arms_directly(soldier, apose_ang)

    # Ensure armature is in pure canonical Rest Pose (0, 0, 0)
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
    bpy.context.view_layer.update()

    # Re-attach clean Armature parent & modifier
    soldier.data.validate(verbose=False)
    soldier.parent = arm
    arm_mod = soldier.modifiers.new(name="Armature", type="ARMATURE")
    arm_mod.object = arm

    # Select only arm + soldier and export GLB
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    soldier.select_set(True)
    bpy.context.view_layer.objects.active = arm

    out_glb.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_glb),
        export_format="GLB",
        use_selection=True,
        export_skins=True,
        export_animations=False,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_jpeg_quality=88,
    )
    return {
        "tris": final_tris,
        "tex_max": max_tex,
        "apose_deg": round(math.degrees(apose_ang), 1),
        "size_kb": round(out_glb.stat().st_size / 1024.0, 1),
    }


def main():
    only = parse_args()
    raw_files = sorted(RAW_DIR.glob("*.glb"))
    if only:
        raw_files = [p for p in raw_files if p.stem in only]

    stats = {}
    if STATS_PATH.exists():
        try:
            stats = json.loads(STATS_PATH.read_text(encoding="utf-8"))
        except Exception:
            stats = {}

    for raw_glb in raw_files:
        name = raw_glb.stem
        print(f"=== Rigging {name} ===", flush=True)
        lod0_out = OUT_DIR / f"{name}.glb"
        lod1_out = OUT_DIR / f"{name}_lod1.glb"
        s0 = build_rigged_variant(raw_glb, lod0_out, LOD0_TRIS, 1024)
        s1 = build_rigged_variant(raw_glb, lod1_out, LOD1_TRIS, 512)
        stats[name] = {"lod0": s0, "lod1": s1}
        STATS_PATH.write_text(json.dumps(stats, indent=2), encoding="utf-8")
        print(
            f"  [OK] {name}: LOD0={s0['tris']} tris ({s0['size_kb']} KB), "
            f"LOD1={s1['tris']} tris ({s1['size_kb']} KB), A-pose={s0['apose_deg']}°",
            flush=True,
        )


if __name__ == "__main__":
    main()
