"""Equipment for the MakeHuman soldiers: belts, straps, pouches, bags, buttons, badges, helmets.

Everything is gathered into one Kit: a single skinned mesh with vertex colours and one material,
so the whole kit is one draw call in the game. Positions are found on the garments themselves
(ray casts and nearest points), so the kit fits whatever body the seed made.

Blender coordinates: Z up, the man faces +Y, his left is -X.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import uniform_lib as U


# ------------------------------------------------------------ surfaces


class Surface:
    """A garment (or body) as a BVH, optionally without some bone regions (the hanging arms
    would catch rays meant for the hips)."""

    def __init__(self, ob, exclude=()):
        names = U.group_names(ob)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        deform = bm.verts.layers.deform.active
        if exclude and deform is not None:
            drop = [v for v in bm.verts if U.starts(U.dominant(v, deform, names), exclude)]
            bmesh.ops.delete(bm, geom=drop, context="VERTS")
        bm.normal_update()
        self.bvh = BVHTree.FromBMesh(bm)
        bm.free()

    def ray(self, origin, direction, dist=2.0):
        loc, nrm, _, _ = self.bvh.ray_cast(origin, direction.normalized(), dist)
        return loc, nrm

    def towards_axis(self, z, ang, cx=0.0, cy=0.0):
        """Hit on the surface at height z, coming from outside at angle ang (0 = +X,
        pi/2 = front)."""
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        o = Vector((cx, cy, z)) + d * 0.6
        return self.ray(o, -d, 0.8)

    def from_front(self, x, z):
        return self.ray(Vector((x, 0.6, z)), Vector((0, -1, 0)), 1.2)

    def nearest(self, p):
        loc, nrm, _, _ = self.bvh.find_nearest(p)
        return loc, nrm


class Weights:
    """Bone weights of the nearest point of a reference mesh (the body before the clothes cut
    it), so a strap moves with the skin under it."""

    def __init__(self, ob, exclude=()):
        self.names = U.group_names(ob)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        deform = bm.verts.layers.deform.active
        if exclude:
            drop = [v for v in bm.verts if U.starts(U.dominant(v, deform, self.names), exclude)]
            bmesh.ops.delete(bm, geom=drop, context="VERTS")
        bm.faces.ensure_lookup_table()
        self.bm = bm
        self.deform = deform
        self.bvh = BVHTree.FromBMesh(bm)

    def at(self, p):
        loc, _, fi, _ = self.bvh.find_nearest(p)
        acc = {}
        for v in self.bm.faces[fi].verts:
            k = 1.0 / ((v.co - loc).length + 1e-4)
            for gi, w in v[self.deform].items():
                n = self.names.get(gi, "")
                if n:
                    acc[n] = acc.get(n, 0.0) + w * k
        top = sorted(acc.items(), key=lambda kv: -kv[1])[:4]
        s = sum(x for _, x in top) or 1.0
        return {n: x / s for n, x in top}


# ------------------------------------------------------------ the kit


class Kit:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.cols = []
        self.wts = []

    def add(self, verts, faces, color, weights, shade=None):
        """weights: a dict (rigid) or a function p -> dict. color: rgb or a function p -> rgb."""
        used = sorted({i for f in faces for i in f})
        remap = {old: k for k, old in enumerate(used)}
        verts = [verts[i] for i in used]
        faces = [tuple(remap[i] for i in f) for f in faces]
        base = len(self.verts)
        for p in verts:
            p = Vector(p)
            self.verts.append(p)
            c = color(p) if callable(color) else color
            if shade is not None:
                k = shade(p)
                c = (c[0] * k, c[1] * k, c[2] * k)
            self.cols.append(c)
            self.wts.append(weights(p) if callable(weights) else weights)
        for f in faces:
            self.faces.append(tuple(base + i for i in f))

    def add_bm(self, bm, color, weights, shade=None):
        bm.verts.ensure_lookup_table()
        verts = [v.co.copy() for v in bm.verts]
        faces = [[v.index for v in f.verts] for f in bm.faces]
        self.add(verts, faces, color, weights, shade)
        bm.free()

    def build(self, name, arm, mat):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        me.update()
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        attr = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
        for i, c in enumerate(self.cols):
            attr.data[i].color_srgb = (c[0], c[1], c[2], 1.0)
        for p in me.polygons:
            p.use_smooth = True
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        groups = {}
        for i, w in enumerate(self.wts):
            for bn, x in w.items():
                if bn not in groups:
                    groups[bn] = ob.vertex_groups.new(name=bn)
                groups[bn].add([i], x, "REPLACE")
        me.materials.append(mat)
        U.attach(ob, arm)
        return ob


def kit_material(name="gear"):
    """Vertex colour as albedo; the game swaps in its own shader that reads the same colours."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    ca = nt.nodes.new("ShaderNodeVertexColor")
    ca.layer_name = "Col"
    nt.links.new(ca.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.72
    return m


# ------------------------------------------------------------ shapes


def frame(n, up=Vector((0, 0, 1))):
    """Axes (side, up, out) for a part that faces along n (horizontal part of n)."""
    out = Vector((n.x, n.y, 0.0))
    if out.length < 1e-4:
        out = Vector((0, 1, 0))
    out.normalize()
    side = up.cross(out).normalized()
    up2 = out.cross(side).normalized()
    return side, up2, out


def box(center, side, up, out, sx, sy, sz, bevel=0.004, segs=2):
    """A bevelled box: sx along side, sy along up, sz along out (full sizes)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    m = Matrix((
        (side.x * sx, up.x * sy, out.x * sz, center.x),
        (side.y * sx, up.y * sy, out.y * sz, center.y),
        (side.z * sx, up.z * sy, out.z * sz, center.z),
        (0, 0, 0, 1)))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, 0.49 * min(sx, sy, sz)), segments=segs,
                        affect="EDGES", profile=0.5)
    return bm


def cylinder(center, axis, r1, r2, length, segs=16):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=length)
    rot = Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ rot, verts=bm.verts)
    return bm


def ellipsoid(center, side, up, out, rx, ry, rz, segs=16, rings=10):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    m = Matrix((
        (side.x * rx, up.x * ry, out.x * rz, center.x),
        (side.y * rx, up.y * ry, out.y * rz, center.y),
        (side.z * rx, up.z * ry, out.z * rz, center.z),
        (0, 0, 0, 1)))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return bm


def dome(center, n, r, h, segs=10):
    """A button: a flattened half sphere on the surface."""
    side, up, out = frame(n, Vector((0, 0, 1)) if abs(n.z) < 0.9 else Vector((0, 1, 0)))
    if abs(n.z) >= 0.9:
        out = n.normalized()
        side = Vector((1, 0, 0))
        up = out.cross(side).normalized()
    else:
        out = n.normalized()
        side = Vector((0, 0, 1)).cross(out).normalized()
        up = out.cross(side).normalized()
    bm = ellipsoid(center, side, up, out, r, r, h, segs, 6)
    return bm


def strip(points, normals, width, thick, off, closed=False, taper_end=0.0, widths=None):
    """A flat band laid on a surface: points and normals along its middle line."""
    n = len(points)
    verts, faces = [], []
    for i in range(n):
        p, nr = points[i], normals[i].normalized()
        a = points[(i - 1) % n] if (closed or i > 0) else points[i]
        b = points[(i + 1) % n] if (closed or i < n - 1) else points[i]
        t = (b - a)
        t = t - nr * t.dot(nr)
        if t.length < 1e-6:
            t = Vector((1, 0, 0))
        t.normalize()
        s = t.cross(nr).normalized()
        w = (widths[i] if widths else width) * 0.5
        if taper_end > 0 and i == n - 1:
            w *= taper_end
        top = p + nr * off
        bot = p + nr * (off - thick)
        verts += [top - s * w, top + s * w, bot + s * w, bot - s * w]
    rng = n if closed else n - 1
    for i in range(rng):
        a, b = 4 * i, 4 * ((i + 1) % n)
        for k in range(4):
            k2 = (k + 1) % 4
            faces.append((a + k, a + k2, b + k2, b + k))
    if not closed:
        faces.append((0, 1, 2, 3))
        e = 4 * (n - 1)
        faces.append((e + 3, e + 2, e + 1, e))
    return verts, faces


def resample(pts, step, closed=False):
    """Even spacing along a polyline."""
    path = list(pts) + ([pts[0]] if closed else [])
    out = [path[0].copy()]
    acc = 0.0
    for i in range(len(path) - 1):
        a, b = path[i], path[i + 1]
        seg = (b - a).length
        d = step - acc
        while d <= seg:
            out.append(a.lerp(b, d / seg))
            d += step
        acc = seg - (d - step)
    if not closed and (out[-1] - path[-1]).length > step * 0.3:
        out.append(path[-1].copy())
    if closed and (out[-1] - out[0]).length < step * 0.5:
        out.pop()
    return out


def lay(surface, pts, iters=4, closed=False):
    """Put a path on a surface: snap, smooth, snap again. Returns points and normals."""
    ps = [surface.nearest(p)[0] for p in pts]
    for _ in range(iters):
        sm = []
        for i, p in enumerate(ps):
            if not closed and (i == 0 or i == len(ps) - 1):
                sm.append(p)
                continue
            a, b = ps[i - 1], ps[(i + 1) % len(ps)]
            sm.append(p * 0.5 + (a + b) * 0.25)
        ps = [surface.nearest(p)[0] for p in sm]
    ns = [surface.nearest(p)[1] for p in ps]
    return ps, ns


def patch(surface, centre_x, z_top, w, h, ray_dir=Vector((0, -1, 0)), nu=10, nv=8, bottom=None,
          keep=None, origin_y=0.6):
    """A grid laid on the surface by rays from the front (or ray_dir). u runs across (-w/2..w/2),
    v down from z_top. bottom(u) -> extra depth of the lower edge (scallops).
    keep(u, v) -> False drops a quad (shaped badges). Returns verts, normals, quads, uv."""
    verts, nrms, uv = [], [], []
    for j in range(nv + 1):
        for i in range(nu + 1):
            u = -w / 2 + w * i / nu
            depth = h + (bottom(u) if bottom else 0.0)
            v = -depth * j / nv
            o = Vector((centre_x + u, origin_y, z_top + v)) - ray_dir * 0.0
            loc, n = surface.ray(o, ray_dir, 2.0)
            if loc is None:
                loc, n = surface.nearest(Vector((centre_x + u, 0.0, z_top + v)))
            verts.append(loc)
            nrms.append(n)
            uv.append((u, v))
    quads = []
    for j in range(nv):
        for i in range(nu):
            a = j * (nu + 1) + i
            q = (a, a + 1, a + nu + 2, a + nu + 1)
            if keep is not None:
                cu = sum(uv[k][0] for k in q) / 4
                cv = sum(uv[k][1] for k in q) / 4
                if not keep(cu, cv):
                    continue
            quads.append(q)
    return verts, nrms, quads, uv


def plate(verts, nrms, quads, off, thick):
    """Give a laid grid thickness: top at off, bottom at off - thick, with side walls on the
    open edges."""
    n = len(verts)
    top = [verts[i] + nrms[i].normalized() * off for i in range(n)]
    bot = [verts[i] + nrms[i].normalized() * (off - thick) for i in range(n)]
    faces = [q for q in quads] + [tuple(reversed([k + n for k in q])) for q in quads]
    edges = {}
    for q in quads:
        for k in range(4):
            e = (q[k], q[(k + 1) % 4])
            key = (min(e), max(e))
            edges[key] = edges.get(key, 0) + 1
    for q in quads:
        for k in range(4):
            a, b = q[k], q[(k + 1) % 4]
            if edges[(min(a, b), max(a, b))] == 1:
                faces.append((b, a, a + n, b + n))
    used = sorted({i for q in quads for i in q})
    return top + bot, faces, used
