"""Shared helpers for the Blender model scripts (run with blender -b -P script.py -- out.glb).

Everything is given in the GAME's frame, as the weapons in scripts/units/weapon_mesh.gd:
+X right, +Y up, -Z towards the muzzle, origin at the right hand's grip. P() turns that
into Blender's frame (Z up); the glTF exporter turns it back into Godot's.
"""
import math
import random
import sys

import bmesh
import bpy


def P(x, y, z):
    return (x, -z, y)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def out_path(default):
    argv = sys.argv
    if "--" in argv and len(argv) > argv.index("--") + 1:
        return argv[argv.index("--") + 1]
    return default


# ---------------------------------------------------------------- materials

def mat_metal(name, col, rough=0.42, metal=0.85):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    return m


def mat_plain(name, col, rough=0.7):
    return mat_metal(name, col, rough, 0.0)


def mat_textured(name, img, rough=0.55):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = 0.0
    return m


def _noise1(x, seed):
    # Smooth 1D value noise, enough for wood grain wobble.
    i = math.floor(x)
    f = x - i
    r0 = random.Random(seed * 7919 + i).random()
    r1 = random.Random(seed * 7919 + i + 1).random()
    f = f * f * (3 - 2 * f)
    return r0 * (1 - f) + r1 * f


def wood_image(name, base, dark, laminated=True, size=256, seed=1):
    """Grain along U (the length of the part). Laminated beech shows fine, even bands;
    walnut shows broad soft figure."""
    img = bpy.data.images.new(name, size, size, alpha=False)
    px = [0.0] * (size * size * 4)
    freq = 26.0 if laminated else 7.0
    for j in range(size):
        v = j / size
        for i in range(size):
            u = i / size
            w = _noise1(u * 6.0 + v * 2.0, seed) * 1.4 + _noise1(u * 23.0, seed + 3) * 0.25
            wob = 0.02 if laminated else 0.08
            s = 0.5 + 0.5 * math.sin((v + w * wob) * freq * math.tau)
            if laminated:
                s = s ** 2
            k = s * (0.32 if laminated else 0.55) + _noise1(u * 90.0 + v * 7.0, seed + 5) * 0.12
            o = (j * size + i) * 4
            for c in range(3):
                px[o + c] = base[c] * (1 - k) + dark[c] * k
            px[o + 3] = 1.0
    img.pixels = px
    img.file_format = "PNG"
    img.pack()
    return img


# ---------------------------------------------------------------- geometry

class Part:
    """One object being built: a bmesh plus its material slots."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.mats = []

    def slot(self, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def face(self, verts, mat, uvs=None):
        f = self.bm.faces.new(verts)
        f.material_index = self.slot(mat)
        f.smooth = True
        if uvs:
            for loop, uv in zip(f.loops, uvs):
                loop[self.uv].uv = uv
        return f

    def finish(self, smooth_angle=50.0):
        me = bpy.data.meshes.new(self.name)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        mod = ob.modifiers.new("smooth", "EDGE_SPLIT")
        mod.split_angle = math.radians(smooth_angle)
        return ob


def section(cx, top, bottom, hw, n=12, sq=0.35):
    """A rounded-rectangle cross-section (in game x/y) as a list of (x, y) points.
    sq: 0 = ellipse, 1 = rectangle."""
    pts = []
    cy = (top + bottom) * 0.5
    hh = (top - bottom) * 0.5
    e = 2.0 / (1.0 + sq * 6.0)  # superellipse exponent: 2 is an ellipse
    for k in range(n):
        a = math.tau * k / n
        c, s = math.cos(a), math.sin(a)
        x = math.copysign(abs(c) ** e, c) * hw
        y = math.copysign(abs(s) ** e, s) * hh
        pts.append((cx + x, cy + y))
    return pts


def loft(part, rings, mat, cap0=True, cap1=True):
    """rings: [(z, [(x, y), ...]), ...] all with the same point count, along -Z or +Z."""
    n = len(rings[0][1])
    vs = []
    zs = [r[0] for r in rings]
    zmin, zmax = min(zs), max(zs)
    for z, pts in rings:
        vs.append([part.bm.verts.new(P(x, y, z)) for x, y in pts])
    for r in range(len(rings) - 1):
        u0 = (rings[r][0] - zmin) / max(zmax - zmin, 1e-6)
        u1 = (rings[r + 1][0] - zmin) / max(zmax - zmin, 1e-6)
        for k in range(n):
            k1 = (k + 1) % n
            v0, v1 = k / n, (k + 1) / n
            part.face([vs[r][k], vs[r][k1], vs[r + 1][k1], vs[r + 1][k]], mat,
                      [(u0, v0), (u0, v1), (u1, v1), (u1, v0)])
    if cap0:
        part.face(list(reversed(vs[0])), mat)
    if cap1:
        part.face(vs[-1], mat)


def tube(part, a, b, r0, mat, r1=None, seg=10, caps=True):
    """A (tapered) cylinder between two game-frame points."""
    if r1 is None:
        r1 = r0
    ax = [b[i] - a[i] for i in range(3)]
    ln = math.sqrt(sum(c * c for c in ax))
    d = [c / ln for c in ax]
    ref = (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0)
    u = _norm(_cross(d, ref))
    w = _cross(d, u)
    rings = []
    for t, r in ((0.0, r0), (1.0, r1)):
        c = [a[i] + ax[i] * t for i in range(3)]
        ring = []
        for k in range(seg):
            ang = math.tau * k / seg
            p = [c[i] + (u[i] * math.cos(ang) + w[i] * math.sin(ang)) * r for i in range(3)]
            ring.append(part.bm.verts.new(P(*p)))
        rings.append(ring)
    for k in range(seg):
        k1 = (k + 1) % seg
        part.face([rings[0][k], rings[0][k1], rings[1][k1], rings[1][k]], mat,
                  [(0, k / seg), (0, (k + 1) / seg), (1, (k + 1) / seg), (1, k / seg)])
    if caps:
        part.face(list(reversed(rings[0])), mat)
        part.face(rings[1], mat)


def box(part, c, s, mat, rot_x=0.0):
    """An axis-aligned box (game frame) at centre c, size s, optionally pitched about X."""
    hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
    cs, sn = math.cos(rot_x), math.sin(rot_x)
    vs = []
    for x in (-hx, hx):
        for y in (-hy, hy):
            for z in (-hz, hz):
                yy = y * cs - z * sn
                zz = y * sn + z * cs
                vs.append(part.bm.verts.new(P(c[0] + x, c[1] + yy, c[2] + zz)))
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        part.face([vs[i] for i in f], mat)


def path_tube(part, pts, r, mat, seg=8):
    for i in range(len(pts) - 1):
        tube(part, pts[i], pts[i + 1], r, mat, seg=seg, caps=(i == 0 or i == len(pts) - 2))


def strap(part, pts, width, thick, mat):
    """A flat leather strap through the points, lying in the plane of x (its broad face sideways)."""
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        quad = []
        for p in (a, b):
            quad.append((p[0], p[1] + width / 2, p[2]))
            quad.append((p[0], p[1] - width / 2, p[2]))
        for dx in (-thick / 2, thick / 2):
            v = [part.bm.verts.new(P(q[0] + dx, q[1], q[2])) for q in quad]
            part.face([v[0], v[1], v[3], v[2]] if dx > 0 else [v[0], v[2], v[3], v[1]], mat)


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _norm(a):
    ln = math.sqrt(sum(c * c for c in a))
    return tuple(c / ln for c in a)


def export(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True,
                              export_yup=True, export_image_format="AUTO")
    print("EXPORTED", path)
