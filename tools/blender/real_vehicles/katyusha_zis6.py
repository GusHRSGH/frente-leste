"""The Katyusha of 1941: launcher and sub-frame of ours (bm13_katyusha) on the cab and frame of the ZiS-5,
with a second rear axle, which is what a ZiS-6 was. The lend-lease lorries under it came from 1942 on.

blender -b --factory-startup -P tools/blender/real_vehicles/katyusha_zis6.py     (from the project folder)
python tools/blender/real_vehicles/katyusha_zis6.py                              the two atlases side by side
"""
import os
import sys

V = "assets/models/vehicles/"
NEW = "bm13_zis6"


def atlases():
    from PIL import Image
    for m in ("col", "nrm", "orm"):
        a, b = [Image.open(V + "%s_%s.webp" % (k, m)).convert("RGB") for k in ("zis5", "bm13_katyusha")]
        w = Image.new("RGB", (4096, 2048))
        w.paste(a, (0, 0))
        w.paste(b, (2048, 0))
        w.save(V + "%s_%s.webp" % (NEW, m), quality=90, method=5)


def split(o, keep):
    """Drop every loose piece of the mesh for which keep(count, box) is false. box: x0 x1 y0 y1 z0 z1 as in the game."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.transform(o.matrix_world)
    up = {}

    def root(k):
        while up.setdefault(k, k) != k:
            up[k] = up[up[k]]
            k = up[k]
        return k

    key = lambda v: tuple(round(c, 4) for c in v.co)
    for f in bm.faces:
        r = root(key(f.verts[0]))
        for v in f.verts[1:]:
            up[root(key(v))] = r
    box, n = {}, {}
    for v in bm.verts:
        r = root(key(v))
        p = (v.co.x, v.co.z, -v.co.y)
        b = box.setdefault(r, [9, -9, 9, -9, 9, -9])
        for i in range(3):
            b[2 * i] = min(b[2 * i], p[i])
            b[2 * i + 1] = max(b[2 * i + 1], p[i])
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(box[root(key(f.verts[0]))])], context="FACES")
    o.matrix_world.identity()
    bm.to_mesh(o.data)
    bm.free()


def build():
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    got = {}
    for k, shift in (("zis5", 0.0), ("bm13_katyusha", 0.5)):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=V + k + ".glb")
        for o in [o for o in bpy.data.objects if o not in before]:
            if o.type != "MESH":
                continue
            for u in o.data.uv_layers[0].data:
                u.uv.x = (u.uv.x % 1.0 if not 0 <= u.uv.x <= 1 else u.uv.x) * 0.5 + shift
            got[k, o.name.split(".")[0]] = o
    split(got["zis5", "Hull"], lambda b: b[4] < 0.27)
    split(got["bm13_katyusha", "Hull"], lambda b: b[4] > -0.3 or (b[5] > 3.3 and b[3] < 0.95))
    for k in (("zis5", "Leaf0"), ("bm13_katyusha", "FrontWheel"), ("bm13_katyusha", "Wheel")):
        bpy.data.objects.remove(got.pop(k))
    mat = got["zis5", "Hull"].data.materials[0]
    for o in got.values():
        o.data.materials.clear()
        o.data.materials.append(mat)
    hull = got["zis5", "Hull"]
    bpy.context.view_layer.objects.active = hull
    for o in bpy.data.objects:
        o.select_set(o in (hull, got["bm13_katyusha", "Hull"]))
    bpy.ops.object.join()
    mat.name = "Tank"
    for k, o in got.items():
        if k != ("bm13_katyusha", "Hull"):
            o.name = k[1]
            o.data.name = k[1]
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(V + NEW + ".glb"), export_yup=True, export_tangents=False)
    print("BUILT", [(o.name, len(o.data.vertices)) for o in bpy.data.objects if o.type == "MESH"])


if __name__ == "__main__":
    try:
        import bpy  # noqa: F401
    except ImportError:
        atlases()
        sys.exit()
    build()
