#!/usr/bin/env python3
"""
Post-processes raw Trellis 2 soldier GLBs (assets/models/soldiers/raw/*.glb) in Blender 4.3:
1. Removes loose floating islands, normalizes height (1.76 m), centers X/Y, places soles at Z=0,
   and rotates 180° around Z so all soldiers face +Y in Blender (= -Z in Godot glTF export).
2. Wraps it in a clean new skin, reduced to ~15,000 tris (LOD1 ~4,200), with the original's colour and
   relief baked in (see soldier_shell.py). Matte everywhere: uniforms do not shine.
3. Skins it to the 39 bones of donor_rig.glb. Arms are measured on the mesh, hung straight on the
   skeleton, and get our own articulated hands (see soldier_arms.py).
4. Exports rigged LOD0 (<name>.glb) and LOD1 (<name>_lod1.glb) to assets/models/soldiers/.
"""

import json
import math
import sys
import tempfile
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector, Euler

sys.path.append(str(Path(__file__).resolve().parent))
import soldier_arms as arms  # noqa: E402
import soldier_head as heads  # noqa: E402
import soldier_shell as shell  # noqa: E402

PROJECT_ROOT = Path(__file__).resolve().parents[2]
DONOR_RIG = PROJECT_ROOT / "tools" / "blender" / "donor_rig.glb"
RAW_DIR = PROJECT_ROOT / "assets" / "models" / "soldiers" / "raw"
OUT_DIR = PROJECT_ROOT / "assets" / "models" / "soldiers"
STATS_PATH = RAW_DIR / "rig_stats.json"

TARGET_HEIGHT = 1.76
LOD0_TRIS = 15000
LOD1_TRIS = 4200
HEAD_DIR = RAW_DIR / "heads"

# game body -> picture it was made from: raw/<picture>.glb is the whole man, raw/heads/<picture>.glb the
# close-up of his head. Riflemen come with more than one face.
MEN = {
    "de_rifleman": "de_rifleman_v1",
    "de_rifleman_b": "de_rifleman_v2",
    "de_officer": "de_officer_v2",
    "de_medic": "de_medic_v2",
    "de_crew": "de_crew_v1",
    "su_rifleman": "su_rifleman_v1",
    "su_rifleman_b": "su_rifleman_v2",
    "su_rifleman_pilotka": "su_rifleman_pilotka_v1",
    "su_officer": "su_officer_v1",
    "su_medic": "su_medic_v1",
    "su_crew": "su_crew_v2",
}
GRAFT = set()  # men whose own face is not good enough: they wear the one from raw/heads
HEAD_TURN = {}  # degrees, where a close-up did not come out facing the camera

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
    "su_crew": 180.0,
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

    deg = ROTATE_Z_DEG.get(soldier_name, 180.0)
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


def weld_seams(obj):
    """glTF splits vertices along texture seams; joined again, the body is one surface."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def smoothstep(e0: float, e1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - e0) / max(1e-6, e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def assign_anatomical_weights(soldier, arm, arm_share, fore_share):
    """
    Skinning directly onto the 39 canonical bones of donor_rig.glb. Arms come measured from
    soldier_arms.arm_weights; what is left of each vertex belongs to head, trunk and legs by height.
    """
    soldier.vertex_groups.clear()
    vgs = {}
    for b in arm.data.bones:
        vgs[b.name] = soldier.vertex_groups.new(name=b.name)

    for v in soldier.data.vertices:
        x, y, z = v.co.x, v.co.y, v.co.z
        ax = abs(x)
        side = "_l" if x < 0.0 else "_r"
        weights = {}
        aw = float(arm_share[v.index])
        fw = float(fore_share[v.index])

        # 1. Rigid helmet & skull (never stretches)
        if z >= 1.54 and ax < 0.20:
            weights["head"] = 1.0
            aw = 0.0

        # 2. Rigid boot soles
        elif z <= 0.075:
            weights["foot" + side] = 1.0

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

        # 3. The arm takes its share from whatever the height said
        if aw > 0.001:
            weights = {k: w * (1.0 - aw) for k, w in weights.items()}
            weights["upperarm" + side] = aw * (1.0 - fw)
            weights["forearm" + side] = aw * fw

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


def build_rigged(raw_glb: Path, name: str, head: Path) -> dict:
    """Both detail levels of one soldier, from one shell."""
    stats = {}
    for lod, tris, tex in ((0, LOD0_TRIS, 2048), (1, LOD1_TRIS, 1024)):
        stats["lod%d" % lod] = build_variant(raw_glb, name, head, lod, tris, tex)
    return stats


def build_variant(raw_glb: Path, name: str, head: Path, lod: int, target_tris: int, max_tex: int) -> dict:
    out_glb = OUT_DIR / (name + ("_lod1.glb" if lod else ".glb"))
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
    raw = raw_meshes[0]
    raw.name = raw_glb.stem
    for o in list(bpy.data.objects):
        if o != raw:
            bpy.data.objects.remove(o, do_unlink=True)

    heads.corner_paint(raw)
    normalize_and_orient(raw, raw_glb.stem)
    weld_seams(raw)  # before looking for crumbs: every texture chart is an island until then
    remove_small_islands(raw)
    line, tone = arms.measure(raw)
    # Stand him over his own spine: shoulders above the skeleton's shoulders.
    dy = -0.75 * float(line[0][1])
    for v in raw.data.vertices:
        v.co.y += dy
    for p in line:
        p[1] += dy
    if name in GRAFT:
        heads.graft(raw, head, HEAD_TURN.get(head.stem, 180.0))
    (RAW_DIR / "rigged").mkdir(exist_ok=True)
    soldier = shell.wrap(raw)
    arms.cut_hands(soldier, line)
    shell.reduce(soldier, target_tris - (900 if lod == 0 else 240))
    shell.unwrap(soldier)
    shell.bake(raw, soldier, max_tex, RAW_DIR / "rigged" / ("%s%s_ao.png" % (name, "_lod1" if lod else "")))
    bpy.data.objects.remove(raw, do_unlink=True)
    patch = arms.paint_patch(soldier, tone)
    print("ARM", raw_glb.stem, "shift %.3f" % dy, "tone", [round(float(c) * 255) for c in tone],
          " ".join("(%.3f %.3f %.3f)" % tuple(p) for p in line), flush=True)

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

    # 3. Weigh the body in the pose it was generated in, then hang the arms on the skeleton.
    arm_share, fore_share, co = arms.arm_weights(soldier, line)
    assign_anatomical_weights(soldier, arm, arm_share, fore_share)
    arms.straighten(soldier, line, arm_share, fore_share, co)
    arms.add_hands(soldier, patch, lod, [g.name for g in soldier.vertex_groups])
    final_tris = sum(len(p.vertices) - 2 for p in soldier.data.polygons)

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

    # Twice: with the baked pictures for uniform_paint.py, bare for the game, which wears the painted ones.
    for path, pictures in ((RAW_DIR / "rigged" / out_glb.name, "JPEG"), (out_glb, "NONE")):
        path.parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.export_scene.gltf(
            filepath=str(path),
            export_format="GLB",
            use_selection=True,
            export_skins=True,
            export_animations=False,
            export_texcoords=True,
            export_normals=True,
            export_materials="EXPORT",
            export_image_format=pictures,
            export_jpeg_quality=95,
            # The game writes each point's place on the body there (body_mesh.gd), if it comes empty.
            export_vertex_color="NONE",
            export_all_vertex_colors=False,
            export_active_vertex_color_when_no_material=False,
        )
    return {
        "tris": final_tris,
        "tex_max": max_tex,
        "size_kb": round(out_glb.stat().st_size / 1024.0, 1),
    }


def main():
    only = parse_args()
    todo = [n for n in MEN if not only or n in only]

    stats = {}
    if STATS_PATH.exists():
        try:
            stats = json.loads(STATS_PATH.read_text(encoding="utf-8"))
        except Exception:
            stats = {}

    for name in todo:
        raw_glb, head = RAW_DIR / (MEN[name] + ".glb"), HEAD_DIR / (MEN[name] + ".glb")
        print(f"=== Rigging {name} ===", flush=True)
        res = build_rigged(raw_glb, name, head)
        s0, s1 = res["lod0"], res["lod1"]
        stats[name] = {"lod0": s0, "lod1": s1}
        if not only:  # several may run side by side
            STATS_PATH.write_text(json.dumps(stats, indent=2), encoding="utf-8")
        print(
            f"  [OK] {name}: LOD0={s0['tris']} tris ({s0['size_kb']} KB), "
            f"LOD1={s1['tris']} tris ({s1['size_kb']} KB)",
            flush=True,
        )


if __name__ == "__main__":
    main()
