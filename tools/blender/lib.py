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

    def finish(self, smooth_angle=50.0, origin=None, box_uv=0.0, recalc=True):
        """origin: a game-frame pivot; the object is placed there with its vertices relative
        to it (geometry is still given in absolute game coordinates).
        box_uv: if > 0, faces of materials named Paint* get box-projected UVs (metres * box_uv)."""
        if box_uv > 0.0:
            for f in self.bm.faces:
                if not self.mats[f.material_index].name.startswith("Paint"):
                    continue
                n = f.normal if f.normal.length > 0 else None
                if n is None:
                    f.normal_update()
                    n = f.normal
                ax = max(range(3), key=lambda i: abs(n[i]))
                for loop in f.loops:
                    co = loop.vert.co
                    if ax == 0:
                        uv = (co.y, co.z)
                    elif ax == 1:
                        uv = (co.x, co.z)
                    else:
                        uv = (co.x, co.y)
                    loop[self.uv].uv = (uv[0] * box_uv, uv[1] * box_uv)
        me = bpy.data.meshes.new(self.name)
        if recalc:
            bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        if origin is not None:
            o = P(*origin)
            bmesh.ops.translate(self.bm, vec=(-o[0], -o[1], -o[2]), verts=self.bm.verts)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        if origin is not None:
            ob.location = P(*origin)
        mod = ob.modifiers.new("smooth", "EDGE_SPLIT")
        mod.split_angle = math.radians(smooth_angle)
        return ob


def hull(part, pts, mat):
    """A convex solid around the given game-frame points (armour plates, turrets), flat-shaded."""
    before = set(part.bm.faces)
    vs = [part.bm.verts.new(P(*p)) for p in pts]
    res = bmesh.ops.convex_hull(part.bm, input=vs, use_existing_faces=False)
    junk = list({g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)})
    if junk:
        bmesh.ops.delete(part.bm, geom=junk, context="VERTS")
    new = [f for f in part.bm.faces if f not in before]
    # Merge the coplanar triangles back into whole plates.
    bmesh.ops.dissolve_limit(part.bm, angle_limit=math.radians(0.5), verts=[],
                             edges=list({e for f in new for e in f.edges}), delimit=set())
    k = part.slot(mat)
    for f in part.bm.faces:
        if f not in before:
            f.material_index = k
            f.smooth = False


def lathe(part, prof, c, mat, seg=24):
    """Revolve a profile [(radius, x_offset), ...] around an axis parallel to game X through c."""
    rings = []
    for r, dx in prof:
        if r < 1e-5:
            rings.append([part.bm.verts.new(P(c[0] + dx, c[1], c[2]))])
            continue
        ring = []
        for k in range(seg):
            a = math.tau * k / seg
            ring.append(part.bm.verts.new(P(c[0] + dx, c[1] + math.cos(a) * r, c[2] + math.sin(a) * r)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(seg):
            k1 = (k + 1) % seg
            if len(r0) == 1 and len(r1) == 1:
                continue
            if len(r0) == 1:
                part.face([r0[0], r1[k], r1[k1]], mat)
            elif len(r1) == 1:
                part.face([r0[k], r1[0], r0[k1]], mat)
            else:
                part.face([r0[k], r1[k], r1[k1], r0[k1]], mat,
                          [(i / len(rings), k / seg), (i / len(rings) + 0.1, k / seg),
                           (i / len(rings) + 0.1, (k + 1) / seg), (i / len(rings), (k + 1) / seg)])


def lathe_y(part, prof, c, mat, seg=24, sx=1.0, sz=1.0):
    """Revolve a profile [(radius, y_offset), ...] around a vertical axis through c
    (sx, sz stretch it into an ellipse: conical turrets, cupolas)."""
    rings = []
    for r, dy in prof:
        if r < 1e-5:
            rings.append([part.bm.verts.new(P(c[0], c[1] + dy, c[2]))])
            continue
        ring = []
        for k in range(seg):
            a = math.tau * k / seg
            ring.append(part.bm.verts.new(P(c[0] + math.cos(a) * r * sx, c[1] + dy, c[2] + math.sin(a) * r * sz)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(seg):
            k1 = (k + 1) % seg
            if len(r0) == 1 and len(r1) == 1:
                continue
            if len(r0) == 1:
                part.face([r0[0], r1[k1], r1[k]], mat)
            elif len(r1) == 1:
                part.face([r0[k], r0[k1], r1[0]], mat)
            else:
                part.face([r0[k], r0[k1], r1[k1], r1[k]], mat)


def prism(part, xh, prof, mat, x0=0.0):
    """A solid with the convex side profile [(y, z), ...], extruded across x0 +- xh."""
    hull(part, [(x0 + s * xh, y, z) for s in (-1, 1) for y, z in prof], mat)


def frustum(part, y0, y1, bot, top, mat, cx=0.0, cz=0.0):
    """Convex solid between two horizontal outlines [(x, z), ...] at heights y0 and y1."""
    hull(part, [(cx + x, y0, cz + z) for x, z in bot] + [(cx + x, y1, cz + z) for x, z in top], mat)


def paint_image(name, base, size=512, seed=1, chips=0.012, mottle=0.08):
    """Worn single-colour paint: broad mottling, fine grain, small chips showing dark primer and steel."""
    rnd = random.Random(seed)
    img = bpy.data.images.new(name, size, size, alpha=False)
    px = [0.0] * (size * size * 4)
    chip_mask = [0.0] * (size * size)
    for _ in range(int(size * size * chips / 30)):
        cx, cy = rnd.randrange(size), rnd.randrange(size)
        rr = rnd.uniform(0.8, 3.2)
        for dy in range(-4, 5):
            for dx in range(-4, 5):
                if dx * dx + dy * dy * rnd.uniform(0.6, 1.6) <= rr * rr:
                    chip_mask[((cy + dy) % size) * size + (cx + dx) % size] = 1.0
    for j in range(size):
        v = j / size
        for i in range(size):
            u = i / size
            m = (_noise1(u * 5.0 + 13.1 * math.floor(v * 5.0), seed) - 0.5) * 0.5 \
                + (_noise1(v * 7.0 + u * 3.0, seed + 2) - 0.5) * 0.6 \
                + (_noise1(u * 61.0 + v * 59.0, seed + 4) - 0.5) * 0.25
            k = 1.0 + m * mottle * 2.0
            streak = (_noise1(u * 140.0, seed + 6) - 0.5) * 0.05
            o = (j * size + i) * 4
            ch = chip_mask[j * size + i]
            for c in range(3):
                col = base[c] * (k + streak)
                if ch:
                    col = 0.09 if c < 2 else 0.085
                px[o + c] = max(0.0, col)
            px[o + 3] = 1.0
    img.pixels = px
    img.file_format = "PNG"
    img.pack()
    return img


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


def export(path, **kw):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True,
                              export_yup=True, export_image_format="AUTO", **kw)
    print("EXPORTED", path)
