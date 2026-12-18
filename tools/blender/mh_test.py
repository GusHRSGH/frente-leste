"""First check of the MakeHuman (MPFB, CC0 assets) pipeline: builds one young man, with skin,
eyes, brows, lashes and short hair, rigs him with the MPFB game_engine rig and exports a .glb.

blender -b -P tools/blender/mh_test.py -- out.glb [seed]
(not with --factory-startup: MPFB is a user extension)
"""
import os
import random
import sys

import addon_utils
import bpy

args = sys.argv[sys.argv.index("--") + 1:]
out = args[0]
seed = int(args[1]) if len(args) > 1 else 1
rng = random.Random(seed)

addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
from bl_ext.user_default.mpfb.services.humanservice import HumanService  # noqa: E402
from bl_ext.user_default.mpfb.services.locationservice import LocationService  # noqa: E402

bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)

macro = {
    "gender": 1.0,
    "age": 0.5 + rng.uniform(-0.06, 0.04),  # 0.5 = 25 years
    "muscle": 0.55 + rng.uniform(0.0, 0.2),
    "weight": 0.45 + rng.uniform(0.0, 0.15),
    "proportions": 0.6,
    "height": 0.5 + rng.uniform(-0.1, 0.1),
    "cupsize": 0.5,
    "firmness": 0.5,
    "race": {"asian": 0.0, "caucasian": 1.0, "african": 0.0},
}
human = HumanService.create_human(macro_detail_dict=macro, scale=0.1)
data = LocationService.get_user_data()


def p(*parts):
    return os.path.join(data, *parts)


HumanService.set_character_skin(p("skins", "young_caucasian_male", "young_caucasian_male.mhmat"), human, skin_type="GAMEENGINE")
for kind, rel in [("Eyes", ("eyes", "low-poly", "low-poly.mhclo")),
                  ("Eyebrows", ("eyebrows", "eyebrow001", "eyebrow001.mhclo")),
                  ("Eyelashes", ("eyelashes", "eyelashes02", "eyelashes02.mhclo")),
                  ("Hair", ("hair", "short02", "short02.mhclo"))]:
    f = p(*rel)
    if os.path.isfile(f):
        HumanService.add_mhclo_asset(f, human, asset_type=kind, subdiv_levels=0, material_type="GAMEENGINE")
    else:
        print("missing", f)
rig = HumanService.add_builtin_rig(human, "game_engine")
print("bones:", len(rig.data.bones), [b.name for b in rig.data.bones][:60])


def bake_body(obj):
    """Fold the shape keys into the mesh and drop the hidden helper geometry (tights, skirt,
    hair and joint helpers), which would otherwise be exported over the skin."""
    import bmesh
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    if obj.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    gi = obj.vertex_groups["body"].index
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    deform = bm.verts.layers.deform.active
    drop = [v for v in bm.verts if gi not in v[deform]]
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    for m in list(obj.modifiers):
        if m.type == "MASK":
            obj.modifiers.remove(m)


bake_body(human)


def make_opaque(mat):
    """The skin must not export as alpha-blended: glTF BLEND sorts per object and the body
    breaks into patches. Cut the alpha link and render it solid."""
    if mat.use_nodes:
        for n in mat.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                a = n.inputs["Alpha"]
                for link in list(a.links):
                    mat.node_tree.links.remove(link)
                a.default_value = 1.0
    if hasattr(mat, "surface_render_method"):
        mat.surface_render_method = "DITHERED"
    if hasattr(mat, "blend_method"):
        mat.blend_method = "OPAQUE"


for m in human.data.materials:
    make_opaque(m)
for o in list(bpy.data.objects):
    # MPFB leaves a bone-shape widget mesh around; it has no material.
    if o.type == "MESH" and o is not human and len(o.data.materials) == 0:
        print("removing", o.name)
        bpy.data.objects.remove(o)
dims = human.dimensions
print("height m:", round(max(dims), 3), "verts:", len(human.data.vertices))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=False, export_apply=True)
print("exported", out)
