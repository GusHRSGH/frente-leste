"""Puts a head of its own on a TRELLIS soldier (used by rig_trellis2_soldiers.py).

In the picture of a whole man the face is some forty pixels wide, and the generated face looks it.
So the head is generated again from a close-up of the same picture (tools/soldier_heads.py) and
takes the place of the old one: everything inside the collar, from the neck of the tunic up.
"""
import math

import bmesh
import bpy
import numpy as np

NECK = 0.107  # half width of what is swapped, half its depth, and where it begins
DEEP = 0.112
FROM = 0.292  # metres below the crown of the helmet


def _co(ob):
    a = np.empty(len(ob.data.vertices) * 3, "f")
    ob.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3).astype("d")


def _profile(co, top, n=26, reach=0.26):
    """Half widths and front/back edges of the head, slice by slice from the crown down."""
    out = []
    for i in range(n):
        z = top - reach * (i + 0.5) / n
        s = co[np.abs(co[:, 2] - z) < reach / n * 0.7]
        s = s[(np.abs(s[:, 0]) < 0.17)]
        if len(s) < 4:
            out.append((np.nan,) * 4)
            continue
        out.append((s[:, 0].min(), s[:, 0].max(), s[:, 1].min(), s[:, 1].max()))
    return np.array(out)


def _keep(ob, test):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    kill = [f for f in bm.faces if not test(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()


def corner_paint(ob):
    """The generator paints corners, not a picture: a material that shows them."""
    if not len(ob.data.color_attributes):
        return
    ob.data.color_attributes[0].name = "Paint"
    mat = bpy.data.materials.new("Paint")
    mat.use_nodes = True
    nt = mat.node_tree
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = "Paint"
    nt.links.new(at.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)


def graft(body, path, turn=180.0):
    """body: stands at its final size, facing +Y. Returns the crown's height."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.data.objects if o not in before]
    head = next(o for o in new if o.type == "MESH")
    bpy.ops.object.select_all(action="DESELECT")
    head.select_set(True)
    bpy.context.view_layer.objects.active = head
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in new:
        if o != head:
            bpy.data.objects.remove(o, do_unlink=True)
    h = _co(head)
    a = math.radians(turn)
    h = np.stack([h[:, 0] * math.cos(a) - h[:, 1] * math.sin(a), h[:, 0] * math.sin(a) + h[:, 1] * math.cos(a), h[:, 2]], 1)
    b = _co(body)
    near = b[(b[:, 2] > 1.4) & (np.abs(b[:, 0]) < 0.2)]
    top = near[:, 2].max()
    want = _profile(near, top)
    hx, htop = (h[h[:, 2] > np.percentile(h[:, 2], 60)][:, 0]), h[:, 2].max()
    h[:, 0] -= (hx.min() + hx.max()) / 2
    h[:, 2] -= htop
    # Its size: the one whose outline fits the old head best.
    best = None
    size = h[:, 2].max() - h[:, 2].min()
    figure = size > 1.5 * (h[:, 0].max() - h[:, 0].min())
    if size > 1.5 * (h[:, 0].max() - h[:, 0].min()):
        # A small body under a giant's head (soldier_heads.py): only the head counts, 0.48 of the figure.
        low = h[:, 2] < -0.43 * size
        size *= 0.48
        bm = bmesh.new()
        bm.from_mesh(head.data)
        bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if low[v.index]], context="VERTS")
        bm.to_mesh(head.data)
        bm.free()
        h = h[~low]
    for k in np.linspace(0.29, 0.40, 45) / size:
        q = h * k
        q[:, 2] += top
        p = _profile(q, top)
        dx = np.nanmean(np.abs((p[:, 1] - p[:, 0]) - (want[:, 1] - want[:, 0])))
        dy = np.nanmean(np.abs((p[:, 3] - p[:, 2]) - (want[:, 3] - want[:, 2])))
        if best is None or dx + dy * 0.6 < best[0]:
            best = (dx + dy * 0.6, k, p)
    err, k, p = best
    h *= k
    h[:, 0] += np.nanmedian((want[:18, 0] + want[:18, 1]) / 2 - (p[:18, 0] + p[:18, 1]) / 2)
    h[:, 1] += np.nanmedian((want[:18, 2] + want[:18, 3]) / 2 - (p[:18, 2] + p[:18, 3]) / 2)
    h[:, 2] += top
    head.data.vertices.foreach_set("co", h.astype("f").ravel())
    head.data.update()
    axis = float(np.median(h[np.abs(h[:, 2] - (top - 0.2)) < 0.02][:, 1]))
    cut = top - FROM
    print("HEAD %s fit %.1f mm, %.3f m tall, crown %.3f, axis y %.3f" % (path.stem, err * 1000, size * k, top, axis), flush=True)

    def inside(c, grow):
        if c.z < cut - grow:
            return False
        if c.z > top - 0.2:
            return abs(c.x) < 0.2
        return (c.x / (NECK + grow)) ** 2 + ((c.y - axis) / (DEEP + grow)) ** 2 < 1.0

    def skull(c, wide, back):
        """Head and neck without the collar: the man keeps his own."""
        if c.z > top - 0.19:
            return abs(c.x) < 0.2
        d = c.y - axis
        if c.z > top - 0.262:  # down to the chin, the whole face
            return (c.x / 0.108) ** 2 + (d / (0.2 if d > 0 else back)) ** 2 < 1.0
        return c.z > top - 0.33 and (c.x / wide) ** 2 + (d / wide) ** 2 < 1.0

    if figure:
        _keep(head, lambda c: skull(c, 0.074, 0.105))
        _keep(body, lambda c: not skull(c, 0.052, 0.085))
    else:
        _keep(head, lambda c: inside(c, 0.006))
        _keep(body, lambda c: not inside(c, 0.0))
    corner_paint(head)
    bpy.ops.object.select_all(action="DESELECT")
    head.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    return top
