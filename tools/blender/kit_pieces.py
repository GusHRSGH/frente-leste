"""The game's versions of the carried pieces, from the raw TRELLIS models (tools/kit_models.py).

    blender -b --factory-startup -P tools/blender/kit_pieces.py [-- piece ...]

Each raw model is turned, brought to its real size, wrapped in one closed skin, reduced to two levels
of detail, and its colour and relief are baked into its own tile. Writes assets/models/gear/gear.glb
(nodes <piece> and <piece>_far) and raw/tiles/<piece>_col|nrm.png; tools/kit_atlas.py lays the tiles
out in one picture for all of them. In the game's axes a piece looks to -Z (away from the body), stands
upright, and has its origin in the middle of its back; a helmet has it in the middle of its rim.
"""
import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
sys.path.append(str(ROOT / "tools"))
sys.path.append(str(ROOT / "tools/blender"))
from kit_table import ATLAS, PIECES, tile_of  # noqa: E402
from soldier_shell import _core  # noqa: E402

RAW = ROOT / "assets/models/gear/raw"
TILES = RAW / "tiles"
PARTS = RAW / "parts"


def only(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def points(ob):
    a = np.zeros(len(ob.data.vertices) * 3)
    ob.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def load(name):
    made = RAW / (name + ".blend")  # tools/blender/kit_handmade.py
    if made.exists():
        with bpy.data.libraries.load(str(made)) as (src, dst):
            dst.objects = src.objects
        for o in dst.objects:
            if o.type == "MESH":
                bpy.context.scene.collection.objects.link(o)
        for o in [o for o in bpy.data.objects if o.type != "MESH"]:
            bpy.data.objects.remove(o)
        bpy.context.view_layer.update()
    else:
        bpy.ops.import_scene.gltf(filepath=str(RAW / (name + ".glb")))
    ms = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for m in ms:
        m.select_set(True)
    bpy.context.view_layer.objects.active = ms[0]
    if len(ms) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.data.objects):
        if o != ob:
            bpy.data.objects.remove(o, do_unlink=True)
    return ob


def biggest_only(ob):
    """Of what the wrapping made, the outermost skin."""
    only(ob)
    bpy.ops.mesh.separate(type="LOOSE")
    parts = list(bpy.context.selected_objects)
    best = max(parts, key=lambda o: o.dimensions.x * o.dimensions.y * o.dimensions.z)
    ob.data = best.data.copy()
    for o in parts:
        if o != ob:
            bpy.data.objects.remove(o, do_unlink=True)


def decimate(ob, tris):
    only(ob)
    ob.data.calc_loop_triangles()
    n = len(ob.data.loop_triangles)
    if n > tris:
        m = ob.modifiers.new("d", "DECIMATE")
        m.ratio = tris / n
        m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m.name)


def make(name):
    d = PIECES[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    raw = load(name.replace("med", "") if name.endswith("medhelmet") else name)  # the medic's is the same helmet, painted
    # Blender: X right, Z up; the front of the picture is -Y. The game's -Z is Blender's +Y.
    raw.data.transform(Matrix.Rotation(math.radians(180.0 + d.get("turn", 0.0)), 4, "Z"))
    if "tilt" in d:
        raw.data.transform(Matrix.Rotation(math.radians(d["tilt"]), 4, "X"))
    if "roll" in d:
        raw.data.transform(Matrix.Rotation(math.radians(d["roll"]), 4, "Y"))
    p = points(raw)
    lo, hi = p.min(0), p.max(0)
    size = hi - lo
    want = d["size"]  # wide, high, deep in metres; 0 = follows
    k = [want[0] / size[0] if want[0] else 0, want[2] / size[1] if want[2] else 0, want[1] / size[2] if want[1] else 0]
    base = next((v for v in k if v), 1.0)  # no size given: modelled as large as it is
    k = [v or base for v in k]
    mid = (lo + hi) / 2
    at = Vector((mid[0], lo[1], mid[2]))  # the middle of its back
    if d.get("origin") == "rim":
        at = Vector((mid[0], mid[1], lo[2]))
    elif d.get("origin") == "mid":
        at = Vector(mid)
    raw.data.transform(Matrix.Diagonal((k[0], k[1], k[2], 1.0)) @ Matrix.Translation(-at))
    ob = raw.copy()
    ob.data = raw.data.copy()
    ob.name = name
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.clear()
    only(ob)
    big = max(size[0] * k[0], size[1] * k[1], size[2] * k[2])
    solid = d.get("origin") != "rim" and not (RAW / (name + ".blend")).exists()
    if solid:  # a generated bag is hollow, with doubled walls that come out torn: it is filled first
        _core(raw, big / 90).select_set(True)
        bpy.ops.object.join()
    if not d.get("exact"):  # what was modelled light and clean stays as it is
        ob.data.remesh_voxel_size = big / d.get("vox", 110)
        bpy.ops.object.voxel_remesh()
    if solid:
        biggest_only(ob)
    decimate(ob, d["tris"])
    for f in ob.data.polygons:
        f.use_smooth = True
    only(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    if not d.get("exact"):
        bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.012, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin=0.012)
    bpy.ops.object.mode_set(mode="OBJECT")
    if solid:
        lay_photo(raw, name)
    if name.endswith("medhelmet"):
        lay_cross(raw, up=0.122 if name[:2] == "de" else 0.100)
    bake(raw, ob, name, tile_of(name)[2], big)
    bpy.data.objects.remove(raw, do_unlink=True)
    far = ob.copy()
    far.data = ob.data.copy()
    far.name = name + "_far"
    bpy.context.scene.collection.objects.link(far)
    decimate(far, d.get("far", max(40, d["tris"] // 6)))
    x, y, s = tile_of(name)
    for o in (ob, far):
        o.data.materials.clear()
        for l in o.data.uv_layers[0].data:
            u, v = l.uv
            l.uv = ((x + (0.01 + u * 0.98) * s) / ATLAS[0], 1.0 - (y + (1.0 - (0.01 + v * 0.98)) * s) / ATLAS[1])
    PARTS.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.wm.save_as_mainfile(filepath=str(PARTS / (name + ".blend")))
    print("PIECE", name, [round(float(a * b), 3) for a, b in zip(size, k)], len(ob.data.polygons), len(far.data.polygons), flush=True)


def lay_photo(raw, name):
    """The photograph the bag was made from, over its front: buckles, stamps and crosses as sharp as there."""
    pic = ROOT / "assets/refs/kit" / (name + ".png")
    cut = ROOT / "assets/refs/kit" / (name + "_cut.png")
    if not cut.exists():
        return
    im = bpy.data.images.load(str(cut))
    w, h = im.size
    a = np.empty(w * h * 4, "f")
    im.pixels.foreach_get(a)
    a = a.reshape(h, w, 4)
    m = (a[..., 3] if a[..., 3].min() < 0.5 else a[..., 0]) > 0.5
    xs, ys = np.nonzero(m.sum(0) > 3)[0], np.nonzero(m.sum(1) > 3)[0]
    x0, x1, y0, y1 = xs[0] / w, (xs[-1] + 1) / w, ys[0] / h, (ys[-1] + 1) / h
    me = raw.data
    p = points(raw)
    lo, hi = p.min(0), p.max(0)
    nrm = np.empty(len(me.vertices) * 3, "f")
    me.vertices.foreach_get("normal", nrm)
    facing = np.clip((nrm.reshape(-1, 3)[:, 1] - 0.35) / 0.35, 0, 1)
    at = np.empty(len(me.loops), "i")
    me.loops.foreach_get("vertex_index", at)
    uv = np.empty((len(at), 2), "f")
    uv[:, 0] = x1 - (p[at, 0] - lo[0]) / (hi[0] - lo[0]) * (x1 - x0)  # it was turned round: his right is our left
    uv[:, 1] = y0 + (p[at, 2] - lo[2]) / (hi[2] - lo[2]) * (y1 - y0)
    # never the wall behind it: in by a hair at the rim
    mid = np.array([(x0 + x1) / 2, (y0 + y1) / 2])
    uv = mid + (uv - mid) * 0.975
    layer = me.uv_layers.new(name="photo", do_init=False)
    layer.data.foreach_set("uv", uv.ravel())
    inside = m[(uv[:, 1] * h).astype(int).clip(0, h - 1), (uv[:, 0] * w).astype(int).clip(0, w - 1)]
    keep = me.color_attributes.new("front", "FLOAT_COLOR", "CORNER")
    c = np.repeat((facing[at] * inside)[:, None], 4, 1).astype("f")
    keep.data.foreach_set("color", c.ravel())
    for mat in me.materials:
        nt = mat.node_tree
        l = next(l for l in nt.links if l.to_socket.name == "Base Color")
        old, to = l.from_socket, l.to_socket
        u, t, k, mix = (nt.nodes.new("ShaderNode" + n) for n in ("UVMap", "TexImage", "VertexColor", "MixRGB"))
        u.uv_map, k.layer_name = "photo", "front"
        t.image = bpy.data.images.load(str(pic))
        nt.links.new(u.outputs[0], t.inputs[0])
        nt.links.new(k.outputs[0], mix.inputs[0])
        nt.links.new(old, mix.inputs[1])
        nt.links.new(t.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], to)


def lay_cross(raw, r=0.042, up=0.105):
    """A red cross on a white disc, painted on the forehead of a helmet."""
    n = 256
    y, x = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
    pic = np.ones((n, n, 4), "f") * [0.62, 0.6, 0.55, 1.0]
    red = (np.abs(x) < 0.2) & (np.abs(y) < 0.62) | (np.abs(y) < 0.2) & (np.abs(x) < 0.62)
    pic[red] = [0.42, 0.03, 0.03, 1.0]
    im = bpy.data.images.new("cross", n, n)
    im.pixels.foreach_set(pic.astype("f").ravel())
    me = raw.data
    p = points(raw)
    at = np.empty(len(me.loops), "i")
    me.loops.foreach_get("vertex_index", at)
    uv = np.stack([0.5 - p[at, 0] / r / 2, 0.5 + (p[at, 2] - up) / r / 2], 1)
    me.uv_layers.new(name="photo", do_init=False).data.foreach_set("uv", uv.astype("f").ravel())
    for mat in me.materials:
        nt = mat.node_tree
        l = next(l for l in nt.links if l.to_socket.name == "Base Color")
        old, to = l.from_socket, l.to_socket
        nw = lambda k: nt.nodes.new("ShaderNode" + k)  # noqa: E731
        u, t, geo, sep, dist, near, front, both, mix = (nw(k) for k in ("UVMap", "TexImage", "NewGeometry", "SeparateXYZ", "VectorMath", "Math", "Math", "Math", "MixRGB"))
        u.uv_map, t.image = "photo", im
        t.extension = "EXTEND"
        dist.operation = "DISTANCE"
        dist.inputs[1].default_value = (0.5, 0.5, 0.0)
        near.operation = "LESS_THAN"
        near.inputs[1].default_value = 0.5
        front.operation = "GREATER_THAN"
        front.inputs[1].default_value = 0.0
        both.operation = "MULTIPLY"
        nt.links.new(u.outputs[0], t.inputs[0])
        nt.links.new(u.outputs[0], dist.inputs[0])
        nt.links.new(dist.outputs["Value"], near.inputs[0])
        nt.links.new(geo.outputs["Position"], sep.inputs[0])
        nt.links.new(sep.outputs["Y"], front.inputs[0])
        nt.links.new(near.outputs[0], both.inputs[0])
        nt.links.new(front.outputs[0], both.inputs[1])
        nt.links.new(both.outputs[0], mix.inputs[0])
        nt.links.new(old, mix.inputs[1])
        nt.links.new(t.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], to)


def bake(raw, ob, name, size, big):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 1
    sc.render.threads_mode = "FIXED"
    sc.render.threads = 4
    mat = bpy.data.materials.new("m")
    mat.use_nodes = True
    nt = mat.node_tree
    ob.data.materials.append(mat)
    col = bpy.data.images.new("col", size, size)
    nrm = bpy.data.images.new("nrm", size, size)
    nrm.colorspace_settings.name = "Non-Color"
    node = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = node
    for m in raw.data.materials:
        rm = m.node_tree
        src = next(l.from_socket for l in rm.links if l.to_socket.name == "Base Color")
        out = next(n for n in rm.nodes if n.type == "OUTPUT_MATERIAL")
        em = rm.nodes.new("ShaderNodeEmission")
        rm.links.new(src, em.inputs["Color"])
        m["surf"] = 1
        kept = out.inputs["Surface"].links[0].from_socket
        rm.links.new(em.outputs[0], out.inputs["Surface"])
        m_back = (rm, kept, out)
        raw["b"] = 1
        _back.append(m_back)
    bpy.ops.object.select_all(action="DESELECT")
    raw.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    kw = dict(use_selected_to_active=True, cage_extrusion=big * 0.03, max_ray_distance=big * 0.08, margin=6)
    if PIECES[name].get("exact"):  # onto itself: a longer reach would print the badge on the cloth behind it
        kw.update(cage_extrusion=0.0006, max_ray_distance=0.0045)
    TILES.mkdir(parents=True, exist_ok=True)
    for im, kind in ((col, "EMIT"), (nrm, "NORMAL")):
        node.image = im
        if kind == "NORMAL":
            for rm, kept, out in _back:
                rm.links.new(kept, out.inputs["Surface"])
        bpy.ops.object.bake(type=kind, **kw)
        im.filepath_raw = str(TILES / ("%s_%s.png" % (name, "col" if kind == "EMIT" else "nrm")))
        im.file_format = "PNG"
        im.save()
    _back.clear()


_back = []


def strip_lining(ob):
    """No straps and rags hanging inside a helmet: they went through the face of whoever wore it."""
    me = ob.data
    p = points(ob)
    top = p[:, 2].max()
    mid = (p[p[:, 2] > top - 0.09].max(0) + p[p[:, 2] > top - 0.09].min(0)) / 2
    way = lambda q: ((np.arctan2(q[:, 0] - mid[0], q[:, 1] - mid[1]) / (2 * math.pi) + 0.5) * 36).astype(int) % 36  # noqa: E731
    far = lambda q: np.hypot(q[:, 0] - mid[0], q[:, 1] - mid[1])  # noqa: E731
    wall = np.zeros(36)
    np.maximum.at(wall, way(p), far(p))
    wall = np.maximum(wall, np.maximum(np.roll(wall, 1), np.roll(wall, -1)) * 0.96)
    c = np.array([f.center for f in me.polygons])
    rim = np.full(36, 9.0)
    o = far(p) > wall[way(p)] - 0.03
    np.minimum.at(rim, way(p)[o], p[o, 2])
    out = (c[:, 2] < top - 0.075) & (far(c) < wall[way(c)] - 0.03)
    for i in np.nonzero(out)[0]:  # only what hangs under the rim or has the wall well outside it
        d = Vector((c[i, 0] - mid[0], c[i, 1] - mid[1], 0.0)).normalized()
        hit, at, _, _ = ob.ray_cast(Vector(c[i]) + d * 0.002, d)
        out[i] = c[i, 2] < rim[way(c[i:i + 1])[0]] or hit and (at - Vector(c[i])).length > 0.016
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in np.nonzero(out)[0]], context="FACES")
    seen, best = set(), []  # and what is left hanging on nothing
    for v in bm.verts:
        if v in seen:
            continue
        lump, todo = [], [v]
        seen.add(v)
        while todo:
            a = todo.pop()
            lump.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    todo.append(b)
        best.append(lump)
    best.sort(key=len)
    bmesh.ops.delete(bm, geom=[v for l in best[:-1] for v in l], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    print("LINING", ob.name, len(c), "->", len(me.polygons), flush=True)


def gather():
    """All finished pieces in one file."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for n in PIECES:
        f = PARTS / (n + ".blend")
        if f.exists():
            with bpy.data.libraries.load(str(f)) as (src, dst):
                dst.objects = [o for o in src.objects if o in (n, n + "_far")]
            for o in dst.objects:
                bpy.context.scene.collection.objects.link(o)
                if n == "su_tanker":
                    strip_lining(o)
                if n == "su_tanker":  # the flaps lie beside his face; as they came they closed over his eyes
                    for v in o.data.vertices:
                        x, y, z = v.co  # he looks to +y
                        k = min(max((y + 0.02) / 0.05, 0.0), 1.0) * min(max((0.175 - z) / 0.03, 0.0), 1.0)
                        wide = 0.078 + (abs(x) - 0.04) * 0.55
                        if abs(x) > 0.035 and wide > abs(x):
                            v.co.x += (math.copysign(wide, x) - x) * k
    bpy.ops.export_scene.gltf(filepath=str(ROOT / "assets/models/gear/gear.glb"), export_format="GLB", export_materials="NONE",
                              export_tangents=True, export_animations=False)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if args != ["gather"]:
        for n in args or [n for n in PIECES if (RAW / (n + ".glb")).exists() or (RAW / (n + ".blend")).exists()]:
            make(n)
    if not args or args == ["gather"]:
        gather()
