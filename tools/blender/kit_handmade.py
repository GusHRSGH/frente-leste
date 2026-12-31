"""Carried pieces of exact shape, modelled here because the picture model gets them wrong.

    blender -b --factory-startup -P tools/blender/kit_handmade.py [-- piece ...]

Writes assets/models/gear/raw/<piece>.blend, which tools/blender/kit_pieces.py takes before a .glb, and a
picture of each with a clear background, raw/shots/<piece>.png, for tools/kit_atlas.py's icons.
Metres; the front looks to -Y, up is Z.
"""
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / "assets/models/gear/raw"
TAU = math.tau
_mats = {}

# colour, colour of the wear, share worn, roughness, metal, bump (cloth weave, leather grain)
LOOKS = {
    "wool_de": ((0.105, 0.118, 0.092), (0.150, 0.158, 0.128), 0.45, 0.95, 0, "wool"),
    "wool_black": ((0.016, 0.016, 0.018), (0.034, 0.033, 0.034), 0.35, 0.95, 0, "wool"),
    "wool_coat": ((0.135, 0.108, 0.078), (0.190, 0.158, 0.120), 0.45, 0.95, 0, "wool"),
    "cotton_su": ((0.112, 0.092, 0.048), (0.165, 0.140, 0.078), 0.45, 0.92, 0, "weave"),
    "canvas_su": ((0.190, 0.168, 0.098), (0.285, 0.255, 0.165), 0.45, 0.92, 0, "weave"),
    "canvas_de": ((0.120, 0.118, 0.080), (0.200, 0.195, 0.145), 0.45, 0.92, 0, "weave"),
    "camo": ((0.150, 0.148, 0.085), (0.150, 0.148, 0.085), 0.0, 0.92, 0, "splinter"),
    "felt": ((0.125, 0.075, 0.042), (0.175, 0.115, 0.070), 0.45, 0.95, 0, "wool"),
    "leather": ((0.022, 0.018, 0.016), (0.085, 0.060, 0.042), 0.28, 0.5, 0, "grain"),
    "leather_su": ((0.130, 0.062, 0.028), (0.230, 0.130, 0.068), 0.32, 0.5, 0, "grain"),
    "glass_dark": ((0.012, 0.015, 0.017), (0.012, 0.015, 0.017), 0.0, 0.1, 0, "none"),
    "leather_tank": ((0.030, 0.025, 0.021), (0.062, 0.046, 0.034), 0.30, 0.55, 0, "grain"),
    "lacquer": ((0.012, 0.012, 0.013), (0.040, 0.038, 0.036), 0.20, 0.3, 0, "none"),
    "band_de": ((0.030, 0.046, 0.036), (0.052, 0.068, 0.055), 0.35, 0.95, 0, "wool"),
    "band_su": ((0.125, 0.011, 0.014), (0.160, 0.026, 0.025), 0.35, 0.95, 0, "wool"),
    "star": ((0.420, 0.020, 0.016), (0.480, 0.070, 0.045), 0.20, 0.35, 0, "none"),
    "bullion": ((0.235, 0.235, 0.222), (0.165, 0.165, 0.155), 0.35, 0.55, 1, "none"),
    "wood": ((0.260, 0.150, 0.070), (0.360, 0.235, 0.125), 0.4, 0.6, 0, "wood"),
    "wood_dark": ((0.090, 0.045, 0.022), (0.160, 0.090, 0.048), 0.4, 0.55, 0, "wood"),
    "paint_de": ((0.075, 0.088, 0.072), (0.200, 0.195, 0.180), 0.16, 0.55, 0, "none"),
    "paint_grey": ((0.062, 0.068, 0.070), (0.200, 0.195, 0.185), 0.16, 0.55, 0, "none"),
    "helm_de": ((0.075, 0.088, 0.072), (0.112, 0.122, 0.104), 0.40, 0.7, 0, "paint"),
    "helm_su": ((0.080, 0.092, 0.042), (0.118, 0.124, 0.066), 0.40, 0.7, 0, "paint"),
    "inside": ((0.020, 0.021, 0.019), (0.045, 0.043, 0.038), 0.30, 0.8, 0, "none"),
    "liner": ((0.150, 0.082, 0.040), (0.255, 0.155, 0.085), 0.40, 0.6, 0, "grain"),
    "paint_su": ((0.080, 0.092, 0.042), (0.190, 0.180, 0.150), 0.18, 0.55, 0, "none"),
    "steel": ((0.200, 0.200, 0.195), (0.110, 0.080, 0.058), 0.30, 0.45, 1, "none"),
    "blade": ((0.060, 0.062, 0.060), (0.150, 0.145, 0.135), 0.25, 0.45, 1, "none"),
    "blued": ((0.028, 0.030, 0.034), (0.130, 0.128, 0.125), 0.20, 0.4, 1, "none"),
    "black": ((0.014, 0.014, 0.015), (0.075, 0.072, 0.068), 0.20, 0.4, 0, "none"),
    "brass": ((0.330, 0.220, 0.075), (0.170, 0.115, 0.050), 0.35, 0.4, 1, "none"),
    "alu": ((0.360, 0.360, 0.350), (0.210, 0.210, 0.200), 0.35, 0.45, 1, "none"),
    "glass": ((0.060, 0.026, 0.008), (0.100, 0.048, 0.016), 0.30, 0.12, 0, "none"),
    "lens": ((0.020, 0.030, 0.045), (0.022, 0.033, 0.049), 0.30, 0.08, 0, "none"),
    "cork": ((0.330, 0.200, 0.105), (0.220, 0.130, 0.065), 0.45, 0.9, 0, "wool"),
    "red": ((0.330, 0.012, 0.012), (0.420, 0.050, 0.035), 0.25, 0.4, 0, "none"),
    "white": ((0.560, 0.545, 0.500), (0.420, 0.400, 0.350), 0.30, 0.6, 0, "none"),
    "cord": ((0.330, 0.270, 0.170), (0.230, 0.180, 0.110), 0.45, 0.9, 0, "weave"),
    "wool_navy": ((0.013, 0.015, 0.022), (0.030, 0.032, 0.040), 0.35, 0.95, 0, "wool"),
    "wool_border": ((0.040, 0.105, 0.042), (0.070, 0.140, 0.066), 0.35, 0.95, 0, "wool"),
    "band_navy": ((0.014, 0.018, 0.036), (0.028, 0.032, 0.052), 0.30, 0.95, 0, "wool"),
    "straw": ((0.250, 0.205, 0.095), (0.330, 0.285, 0.150), 0.45, 0.95, 0, "none"),
    "blade_green": ((0.070, 0.098, 0.030), (0.130, 0.140, 0.055), 0.45, 0.95, 0, "none"),
    "silver": ((0.400, 0.400, 0.385), (0.260, 0.260, 0.245), 0.35, 0.5, 1, "none"),
}


def look(name):
    if name in _mats:
        return _mats[name]
    col, worn, share, rough, metal, kind = LOOKS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = 0.6 * metal
    co = nt.nodes.new("ShaderNodeTexCoord").outputs["Object"]

    def noise(scale, detail=6.0, stretch=(1, 1, 1)):
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        nt.links.new(co, mp.inputs["Vector"])
        n = nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        nt.links.new(mp.outputs[0], n.inputs["Vector"])
        return n.outputs[0]

    def ramp(src, a, z, ca, cz):
        r = nt.nodes.new("ShaderNodeValToRGB")
        r.color_ramp.elements[0].position, r.color_ramp.elements[1].position = a, z
        r.color_ramp.elements[0].color, r.color_ramp.elements[1].color = (*ca, 1), (*cz, 1)
        nt.links.new(src, r.inputs[0])
        return r.outputs[0]

    def times(a, k):
        x = nt.nodes.new("ShaderNodeMix")
        x.data_type, x.blend_type = "RGBA", "MULTIPLY"
        x.inputs[0].default_value = 1.0
        nt.links.new(a, x.inputs[6])
        nt.links.new(k, x.inputs[7])
        return x.outputs[2]

    if kind == "splinter":  # German Splittertarnmuster: sharp green and brown shards on tan
        v = nt.nodes.new("ShaderNodeTexVoronoi")
        v.inputs["Scale"].default_value = 26
        nt.links.new(co, v.inputs["Vector"])
        r = nt.nodes.new("ShaderNodeValToRGB")
        r.color_ramp.interpolation = "CONSTANT"
        e = r.color_ramp.elements
        e[0].color, e[1].color, e[1].position = (0.215, 0.195, 0.120, 1), (0.062, 0.085, 0.045, 1), 0.42
        q = e.new(0.70)
        q.color = (0.125, 0.066, 0.036, 1)
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(v.outputs["Color"], sep.inputs[0])
        nt.links.new(sep.outputs[0], r.inputs[0])
        c = r.outputs[0]
    else:
        if kind != "none":  # cloth and leather fade, paint chips
            worn = tuple(a + 0.45 * (z - a) for a, z in zip(col, worn))
        n = noise(130 if kind == "none" else 55, 8) if kind != "wood" else noise(38, 7, (6, 6, 0.6))
        mid = 0.5 + 0.44 * (0.5 - share)
        wide = 0.05 if kind == "none" else 0.16
        c = ramp(n, mid - wide, mid + wide, col, worn)
    c = times(c, ramp(noise(9, 4), 0.30, 0.72, (0.74, 0.73, 0.70), (1.12, 1.11, 1.09)))
    if kind in ("wool", "weave", "splinter"):
        c = times(c, ramp(noise(900, 2), 0.3, 0.7, (0.78, 0.78, 0.78), (1.18, 1.18, 1.18)))
    nt.links.new(c, b.inputs["Base Color"])
    if kind != "none":
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Distance"].default_value = {"grain": 0.0006, "wood": 0.0004, "paint": 0.00022}.get(kind, 0.0008)
        bump.inputs["Strength"].default_value = 0.6
        nt.links.new(noise({"grain": 420, "wood": 60, "paint": 700}.get(kind, 480), 3), bump.inputs["Height"])
        nt.links.new(bump.outputs[0], b.inputs["Normal"])
    _mats[name] = m
    return m


# ---------------------------------------------------------------- building blocks

def add(bm, mat, m=None, smooth=True):
    if m is not None:
        bm.transform(m)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = smooth
    me = bpy.data.meshes.new("p")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(look(mat))
    ob = bpy.data.objects.new("p", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def box(mat, at, size, bev=0.004, rot=None, seg=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    if bev:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bev, min(size) * 0.45), segments=seg, affect="EDGES", profile=0.6)
    m = Matrix.Translation(at)
    return add(bm, mat, m @ rot if rot is not None else m)


def lathe(mat, prof, at=(0, 0, 0), axis="Z", n=36, oval=1.0, flutes=(0, 0.0), arc=None):
    """prof: [(radius, height)]. oval squeezes it from front to back."""
    bm = bmesh.new()
    rows = []
    for r, z in prof:
        row = []
        for i in range(n):
            a = TAU * i / n
            q = r * (1 + (flutes[1] * math.cos(flutes[0] * a) if flutes[0] else 0))
            row.append(bm.verts.new((q * math.cos(a), q * math.sin(a) * oval, z)))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bm.faces.new(rows[0])
    bm.faces.new(rows[-1])
    rot = {"Z": Matrix(), "X": Matrix.Rotation(math.pi / 2, 4, "Y"), "Y": Matrix.Rotation(math.pi / 2, 4, "X")}[axis]
    return add(bm, mat, Matrix.Translation(at) @ rot)


def plate(mat, outline, y, thick, bev=0.003, bulge=0.0):
    """An outline in x, z standing before y (its back), thick towards the front."""
    bm = bmesh.new()
    f = bm.faces.new([bm.verts.new((x, y, z)) for x, z in outline])
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    vs = [v for v in r["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0, -thick, 0), verts=vs)
    if bev:
        bmesh.ops.bevel(bm, geom=[e for e in bm.edges if all(v in vs for v in e.verts)], offset=bev, segments=3, affect="EDGES", profile=0.6)
    return add(bm, mat)


def rounded(w, h, r, x=0.0, z=0.0, n=5, top=True, low=True):
    out = []
    for cx, cz, a0, on in ((w / 2, h / 2, 0, top), (-w / 2, h / 2, 90, top), (-w / 2, -h / 2, 180, low), (w / 2, -h / 2, 270, low)):
        q = r if on else 0.002
        for i in range(n + 1):
            a = math.radians(a0 + 90 * i / n)
            out.append((x + cx - math.copysign(q, cx) + q * math.cos(a), z + cz - math.copysign(q, cz) + q * math.sin(a)))
    return out


def band(mat, rx, ry, z, h, t=0.003, n=40, axis="Z", at=(0, 0, 0)):
    """A strap round something oval."""
    return lathe(mat, [(rx, z - h / 2), (rx + t, z - h / 2 + 0.001), (rx + t, z + h / 2 - 0.001), (rx, z + h / 2)], at, axis, n, ry / rx)


def buckle(at, s=0.016, mat="steel"):
    for dx, dz, w, h in ((-s / 2, 0, 0.0025, s), (s / 2, 0, 0.0025, s), (0, s / 2, s, 0.0025), (0, -s / 2, s, 0.0025), (0, 0, 0.002, s)):
        box(mat, (at[0] + dx, at[1], at[2] + dz), (w, 0.003, h), 0.0006, seg=1)


def stud(at, r=0.004, mat="steel"):
    lathe(mat, [(r, 0), (r, 0.0015), (r * 0.6, 0.003)], at, "Y", 14)


# ---------------------------------------------------------------- headgear

def eagle(at, w, mat="silver", tip=0.0):
    x, y, z = at
    rot = Matrix.Rotation(tip, 4, "X")
    for s in (-1, 1):
        for i in range(3):
            box(mat, (x + s * w * 0.27, y, z + w * (0.10 - 0.055 * i)), (w * (0.46 - 0.10 * i), 0.0025, w * 0.05), 0.0006, rot, 1)
    box(mat, (x, y - 0.0005, z), (w * 0.12, 0.003, w * 0.34), 0.001, rot, 1)
    lathe(mat, [(w * 0.11, 0), (w * 0.11, 0.002), (w * 0.06, 0.003)], (x, y, z - w * 0.24), "Y", 16)


def star(at, r, mat="red", tip=0.0):
    bm = bmesh.new()
    top = bm.verts.new((0, -0.004, 0))
    ring = [bm.verts.new((r * (1 if i % 2 == 0 else 0.42) * math.sin(TAU * i / 10), 0, r * (1 if i % 2 == 0 else 0.42) * math.cos(TAU * i / 10))) for i in range(10)]
    for i in range(10):
        bm.faces.new((top, ring[i], ring[(i + 1) % 10]))
    bm.faces.new(ring)
    add(bm, mat, Matrix.Translation(at) @ Matrix.Rotation(tip, 4, "X"), False)
    lathe("brass", [(r * 0.24, 0), (r * 0.24, 0.0015)], (at[0], at[1] - 0.0028, at[2]), "Y", 12)


def _between(x, pts):
    for (a, p), (b, q) in zip(pts, pts[1:]):
        if x <= b:
            t = max(0.0, (x - a) / (b - a))
            return p + (q - p) * t * t * (3 - 2 * t)
    return pts[-1][1]


def steel_hat(paint, ax, ay, high, wall, rim, flare, n=52, square=2.0, visor=2.4):
    """A helmet as it was pressed: a dome, a wall under it drawn out to the brim, the edge rolled in, the
    inside dark and a leather liner a finger's breadth from the steel. ax, ay: half its width and depth;
    wall: where the dome ends; rim, flare: height of the edge and how far it stands out, by degrees from
    the front. The front edge is at z = 0."""
    dome = [math.radians(d) for d in (9, 22, 36, 50, 64, 77, 90)]
    skirt = (0.3, 0.55, 0.8, 1.0)

    def at(th, row, off):
        d = (math.sin(th), -math.cos(th))
        deg = abs(math.degrees(math.atan2(d[0], -d[1])))
        zr, out = _between(deg, rim), _between(deg, flare)
        if row < len(dome):
            s, z = math.sin(dome[row]) ** (2 / square), wall + (high - wall) * math.cos(dome[row]) ** (2 / square)
            up = math.cos(dome[row])
            side = math.sin(dome[row])
        else:
            t = skirt[row - len(dome)]
            s, z, up, side = 1.0, wall + (zr - wall) * t, 0.0, 1.0
            off = off - out * t ** visor
        return ((ax * s - off * side) * d[0], (ay * s - off * side) * d[1], z - off * up)

    ths = [TAU * i / n for i in range(n)]
    last = len(dome) + len(skirt) - 1

    def skin(mat, rows, top=None):
        bm = bmesh.new()
        vs = [[bm.verts.new(p) for p in row] for row in rows]
        for a, b in zip(vs, vs[1:]):
            for i in range(n):
                bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
        if top is not None:
            c = bm.verts.new(top)
            for i in range(n):
                bm.faces.new((c, vs[0][(i + 1) % n], vs[0][i]))
        return bm

    def finish(bm, mat, inward=False):
        ob = add(bm, mat)
        want = -1 if inward else 1
        me = ob.data
        f = min(me.polygons, key=lambda q: abs(q.center.z - wall - 0.02) - (0.5 if q.center.y < -ay * 0.7 else 0))
        if (f.normal.x * f.center.x + f.normal.y * f.center.y) * want < 0:
            me.flip_normals()
        return ob

    rows = [[at(th, r, 0.0) for th in ths] for r in range(last + 1)]
    edge = []
    for off, dz in ((-0.0016, -0.0014), (-0.0004, -0.0032), (0.0024, -0.0022)):  # the rolled edge
        edge.append([(x, y, z + dz) for x, y, z in (at(th, last, off) for th in ths)])
    finish(skin(paint, rows + edge, (0, 0, high)), paint)
    finish(skin("inside", [[at(th, r, 0.0024) for th in ths] for r in (3, 5, 6, 7, 9)] + [edge[-1]]), "inside", True)
    band_ = []
    for z, off in ((0.055, 0.007), (0.034, 0.0085), (0.009, 0.0095), (0.0065, 0.008)):
        band_.append([((ax - off) * math.sin(th), -(ay - off) * math.cos(th), z) for th in ths])
    finish(skin("liner", band_), "liner", True)

    def rivet(deg, z, r, h=0.0016):
        th = math.radians(deg)
        for k in range(200):  # on the steel, wherever it stands at that height
            row = k / 199 * last
            i, f = int(min(row, last - 1)), row - int(min(row, last - 1))
            a, b = Vector(at(th, i, 0.0)), Vector(at(th, i + 1, 0.0))
            p = a.lerp(b, f)
            if p.z <= z:
                break
        m = Matrix.Translation(p) @ Vector((math.sin(th), -math.cos(th), 0.25)).to_track_quat("Z", "Y").to_matrix().to_4x4()
        bm = bmesh.new()
        c = bm.verts.new((0, 0, h))
        ring = [[bm.verts.new((q * math.cos(TAU * i / 10), q * math.sin(TAU * i / 10), hh)) for i in range(10)] for q, hh in ((r * 0.65, h * 0.8), (r, -0.0008))]
        for i in range(10):
            bm.faces.new((c, ring[0][i], ring[0][(i + 1) % 10]))
            bm.faces.new((ring[0][i], ring[1][i], ring[1][(i + 1) % 10], ring[0][(i + 1) % 10]))
        add(bm, paint, m)

    return rivet


def de_helmet():
    """Stahlhelm M35: short visor, sides drawn down over the ears, neck guard, rolled edge."""
    rivet = steel_hat("helm_de", 0.1035, 0.1285, 0.121, 0.030,
                      ((0, 0.0), (30, -0.001), (62, -0.034), (86, -0.052), (180, -0.054)),
                      ((0, 0.024), (32, 0.018), (60, 0.006), (95, 0.011), (140, 0.024), (180, 0.031)), square=2.15)
    for d in (-52, 52, 180):
        rivet(d, 0.024, 0.0042)
    for d in (-78, 78):  # the airing holes, with their collars
        rivet(d, 0.046, 0.0048, 0.0024)


def su_helmet():
    """SSh-40: a rounder dome, a narrow brim all round, six rivets low on the wall."""
    rivet = steel_hat("helm_su", 0.1030, 0.1270, 0.124, 0.036,
                      ((0, 0.0), (30, -0.002), (80, -0.022), (120, -0.028), (180, -0.030)),
                      ((0, 0.019), (40, 0.012), (80, 0.007), (130, 0.010), (180, 0.013)), visor=2.0)
    for d in (-140, -88, -36, 36, 88, 140):
        rivet(d, 0.020, 0.0040)


def su_helmet36():
    """SSh-36: a deep dome with a small comb over its airing hole and a wide sloping brim, broadest at the sides."""
    high = 0.127
    rivet = steel_hat("helm_su", 0.1030, 0.1270, high, 0.040,
                      ((0, 0.0), (32, -0.004), (75, -0.030), (110, -0.035), (180, -0.029)),
                      ((0, 0.033), (35, 0.025), (75, 0.031), (115, 0.034), (180, 0.030)), visor=1.7)
    for d in (-105, 0, 105):
        rivet(d, 0.034, 0.0038)
    bm, rows = bmesh.new(), []
    for i in range(13):  # the comb
        t = -1 + i / 6
        y = 0.050 * t
        z = 0.040 + (high - 0.040) * math.sqrt(1 - (y / 0.127) ** 2)
        h = 0.0135 * (1 - abs(t) ** 3) - 0.0012
        rows.append([bm.verts.new((x * (0.45 + 0.55 * (1 - abs(t) ** 4)), y, z + dz)) for x, dz in ((-0.0095, -0.002), (-0.0060, h * 0.75), (0.0, h), (0.0060, h * 0.75), (0.0095, -0.002))])
    for p, q in zip(rows, rows[1:]):
        for i in range(4):
            bm.faces.new((p[i], p[i + 1], q[i + 1], q[i]))
    add(bm, "helm_su")


def on_steel(tufts):
    """What is tied round the M35: the strap of the bread bag, and grass pushed under it. Same place as the helmet."""
    rx, ry, z0 = 0.1050, 0.1300, 0.046
    band("canvas_de", rx, ry, z0, 0.017, 0.0022, 48)
    th = math.radians(28)
    buckle((rx * math.sin(th), -ry * math.cos(th) - 0.002, z0), 0.011)
    rnd = random.Random(1941)
    for k in range(tufts):
        th = TAU * (k + rnd.uniform(-0.3, 0.3)) / tufts
        straw = rnd.random() < 0.45
        bm = bmesh.new()
        for j in range(rnd.randint(4, 7)):
            a = th + rnd.uniform(-0.11, 0.11)
            out, along = Vector((math.sin(a), -math.cos(a), 0)), Vector((math.cos(a), math.sin(a), 0))
            root = Vector((rx * out.x, ry * out.y, z0 + rnd.uniform(-0.006, 0.004)))
            up = 1 if rnd.random() < 0.78 else -0.45
            long, lean, turn = rnd.uniform(0.040, 0.085), rnd.uniform(0.10, 0.55), rnd.uniform(-0.5, 0.5)
            w = rnd.uniform(0.0016, 0.0032)
            pts = []
            for s in (0.0, 0.4, 0.75, 1.0):
                hug = -0.030 * s if up > 0 else 0.0  # the dome falls away from it
                p = root + out * (0.0025 + long * lean * s * s + hug * (1 - lean)) + along * turn * long * s + Vector((0, 0, up * long * s * (1 - 0.25 * s)))
                pts.append((p, w * (1 - 0.85 * s)))
            for flip in (1, -1):
                v = [(bm.verts.new(p - along * q + out * 0.0003 * flip), bm.verts.new(p + along * q + out * 0.0003 * flip)) for p, q in pts]
                for (a0, a1), (b0, b1) in zip(v, v[1:]):
                    f = (a0, a1, b1, b0)
                    bm.faces.new(f if flip > 0 else f[::-1])
        add(bm, "straw" if straw else "blade_green")


def de_leaf():
    on_steel(26)


def de_helmband():
    on_steel(0)


def side_cap(cloth, german):
    a, b, top, n = 0.080, 0.131, 0.108, 44
    shape = lambda t: ((1 - t ** 2.1) ** 0.62 * 0.92 + 0.08, 1.0 - 0.17 * t ** 2)  # noqa: E731

    def ridge(y):  # the top line sinks between front and back
        return top - 0.016 * (1 - (y / b) ** 2)

    def shell(rows, out, cap):
        bm = bmesh.new()
        vs = []
        for j, f in enumerate(rows):
            o = -0.004 if cap is None and j == len(rows) - 1 else out  # the flap closes on the crown
            row = []
            for i in range(n):
                th = TAU * i / n
                y = b * math.sin(th)
                t = f(th)
                sx, sy = shape(t)
                row.append(bm.verts.new(((a * sx + o) * math.copysign(abs(math.cos(th)) ** 0.9, math.cos(th)), (b * sy + o) * math.sin(th), t * ridge(y))))
            vs.append(row)
        for p, q in zip(vs, vs[1:]):
            for i in range(n):
                bm.faces.new((p[i], p[(i + 1) % n], q[(i + 1) % n], q[i]))
        bm.faces.new(vs[0])
        bm.faces.new(vs[-1])
        return add(bm, cloth)

    shell([(lambda th, k=k: k / 8) for k in range(9)], 0.0, True)
    if german:  # low scoop over the forehead
        edge = lambda th: 0.62 - 0.30 * math.exp(-((math.sin(th) + 1) / 0.16) ** 2)  # noqa: E731
    else:  # rises to a point before and behind
        edge = lambda th: 0.56 + 0.20 * abs(math.sin(th)) ** 6  # noqa: E731
    shell([(lambda th, k=k: edge(th) * k / 4) for k in range(5)] + [edge], 0.0045, None)
    if german:
        eagle((0, -0.1215, 0.077), 0.036, "silver", -0.25)
        for r, m, d in ((0.0095, "black", 0), (0.0068, "white", 0.0012), (0.0040, "red", 0.0024)):
            lathe(m, [(r, 0), (r, 0.002)], (0, -0.1258 - d, 0.052), "Y", 18)
    else:
        star((0, -0.1348, 0.056), 0.0165, "red", -0.12)


def de_fieldcap():
    side_cap("wool_de", True)


def de_blackcap():
    """The side cap of the tank crews, black, from 1940."""
    side_cap("wool_black", True)


def su_pilotka():
    side_cap("cotton_su", False)


def de_beret():
    lathe("wool_black", [(0.092, 0.0), (0.099, 0.002), (0.100, 0.018), (0.108, 0.028), (0.122, 0.042), (0.128, 0.058), (0.122, 0.076), (0.102, 0.090), (0.070, 0.099), (0.030, 0.103), (0.004, 0.104)],
          n=64, oval=1.12)
    band("wool_black", 0.100, 0.112, 0.010, 0.020, 0.0025, 64)
    eagle((0, -0.1420, 0.066), 0.044, "silver", -0.12)
    lathe("silver", [(0.012, 0), (0.013, 0.002), (0.009, 0.003)], (0, -0.1280, 0.036), "Y", 20)
    lathe("red", [(0.004, 0), (0.004, 0.0015)], (0, -0.1308, 0.036), "Y", 14)


def _skin(mat, rows, lid=None, inward=False):
    """A skin through rings of points, from the top down; lid: the point that closes it above."""
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in row] for row in rows]
    n = len(rows[0])
    for a, b in zip(vs, vs[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    if lid is not None:
        c = bm.verts.new(lid)
        for i in range(n):
            bm.faces.new((c, vs[0][(i + 1) % n], vs[0][i]))
    ob = add(bm, mat)
    me = ob.data
    out = sum(f.area * (f.normal.x * f.center.x + f.normal.y * f.center.y) for f in me.polygons)
    if (out < 0) != inward:
        me.flip_normals()
    return ob


def stuffed(path, r, mat="leather_tank", flat=1.0):
    """A stuffed roll, a cord or a strap along a line round the head."""
    rings = []
    for i, p in enumerate(path):
        d = (Vector(path[min(i + 1, len(path) - 1)]) - Vector(path[max(i - 1, 0)])).normalized()
        u = Vector((p[0], p[1], 0.3 * max(p[2], 0.0))).normalized()
        v = d.cross(u).normalized()
        q = r * (0.35 if i in (0, len(path) - 1) else 1.0)
        rings.append([Vector(p) + (u * math.cos(TAU * k / 8) + v * (math.sin(TAU * k / 8) * flat)) * q for k in range(8)])
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in ring] for ring in rings]
    for a, b in zip(vs, vs[1:]):
        for k in range(8):
            bm.faces.new((a[k], a[(k + 1) % 8], b[(k + 1) % 8], b[k]))
    bm.faces.new(vs[0])
    bm.faces.new(vs[-1])
    add(bm, mat)


# Headgear of cloth and leather is drawn round a head of 186 by 226 mm at the brow (hair and all), the front
# of its lower edge at z = 0: tools/gear_fit.py brings that ring to the size of each man's own head.
HEAD_X, HEAD_Y = 0.093, 0.113


def peaked_cap(cloth, sash, piping, rise, spread, sag, peak=True):
    """Band, crown and peak. rise: how high the crown stands in front and behind; spread: how far it
    stands out over the band; sag: how deep its top sinks."""
    n = 64
    ths = [TAU * i / n for i in range(n)]
    ax, ay, high = HEAD_X + 0.0035, HEAD_Y + 0.0035, 0.040

    def ring(off, z, lift=0.0):
        rows = []
        for th in ths:
            f = 0.5 + 0.5 * math.cos(th)  # 1 in front, 0 behind
            up = rise[1] + (rise[0] - rise[1]) * f ** 1.4
            up = up - 0.005 * lift * math.sin(th) ** 2 + 0.0016 * lift * math.sin(5 * th + 1.0)  # soft cloth, not tin
            q = off + 0.0014 * lift * math.sin(3 * th + 0.6)
            rows.append(((ax + q) * math.sin(th), -(ay + q) * math.cos(th), z + lift * up))
        return rows

    _skin(sash, [ring(0.0, high + 0.004), ring(0.0008, high * 0.5), ring(0.0, 0.0), ring(-0.0035, 0.0005)])
    _skin("inside", [ring(-0.002, high), ring(-0.0035, 0.0005)], None, True)
    crown = [(0.0, high, 0.0), (0.005, high + 0.002, 0.10), (0.46, high + 0.002, 0.28), (0.78, high + 0.003, 0.54), (0.95, high + 0.003, 0.76), (1.0, high + 0.004, 0.91),
             (0.94, high + 0.004, 1.02), (0.78, high + 0.003, 1.05)]
    rows = [ring(spread * a if a != 0.005 else 0.0025, z, k) for a, z, k in crown]
    edge = rows[-1]
    for t in (0.72, 0.40, 0.14):  # the top, sunk a little to the middle
        rows.append([(x * t, y * t, z * t + (high + 0.5 * (rise[0] + rise[1])) * (1 - t) - sag * (1 - t * t)) for x, y, z in edge])
    mid = (0, 0, high + 0.5 * (rise[0] + rise[1]) - sag)
    _skin(cloth, rows[::-1], mid)

    def cord(off, z, lift, r, mat):
        c = ring(off, z, lift)
        rows = []
        for k in range(7):
            a = TAU * k / 6
            rows.append([(x + r * math.cos(a) * math.sin(th), y - r * math.cos(a) * math.cos(th), zz + r * math.sin(a)) for (x, y, zz), th in zip(c, ths)])
        _skin(mat, rows)

    cord(spread * 1.0, high + 0.004, 0.96, 0.0019, piping)
    cord(0.0016, high + 0.001, 0.0, 0.0024, piping)
    if not peak:
        return
    # the peak: a stiff half-moon, bent down before the brow
    wide, m = math.radians(66), 26
    top, low = [], []
    for j in range(6):
        t = j / 5
        for part, dz in ((top, 0.0), (low, -0.0022)):
            row = []
            for i in range(m + 1):
                th = -wide + 2 * wide * i / m
                out = 0.047 * math.cos(th / wide * math.pi / 2) ** 0.62 * t
                row.append(((ax + 0.001 + out) * math.sin(th), -(ay + 0.001 + out) * math.cos(th), 0.0085 + dz - out * (0.42 + 5.0 * out) - 0.004 * (1 - math.cos(th))))
            part.append(row)
    bm = bmesh.new()
    a, b = ([[bm.verts.new(p) for p in row] for row in part] for part in (top, low))
    for rows in (a, b):
        for p, q in zip(rows, rows[1:]):
            for i in range(m):
                bm.faces.new((p[i], p[i + 1], q[i + 1], q[i]))
    for i in range(m):
        bm.faces.new((a[-1][i], a[-1][i + 1], b[-1][i + 1], b[-1][i]))
    add(bm, "lacquer")


def de_cap():
    """Officer's Schirmmuetze: high saddle front, dark green band between cords, silver chin cord."""
    peaked_cap("wool_de", "band_de", "bullion", (0.062, 0.030), 0.028, 0.012)
    y = -(HEAD_Y + 0.0035)
    for dz in (-0.0024, 0.0024):  # the chin cord over the peak, from button to button
        stuffed([((HEAD_X + 0.0062) * math.sin(a), -(HEAD_Y + 0.0062) * math.cos(a), 0.0135 + dz) for a in [math.radians(-66 + 132 * i / 24) for i in range(25)]], 0.0024, "bullion")
    for s in (-1, 1):
        stud((s * (HEAD_X + 0.004) * math.sin(math.radians(66)), -(HEAD_Y + 0.004) * math.cos(math.radians(66)), 0.0125), 0.0055, "silver")
    for s in (-1, 1):  # oak leaves round the cockade
        for i in range(4):
            box("silver", (s * (0.0105 + 0.004 * i), y - 0.0016, 0.0205 + 0.0035 * i), (0.0085, 0.0028, 0.0050), 0.001, Matrix.Rotation(-s * 0.7, 4, "Y"), 1)
    for r, m, d in ((0.0075, "black", 0), (0.0056, "white", 0.0010), (0.0034, "red", 0.0020)):
        lathe(m, [(r, 0), (r, 0.002)], (0, y - d, 0.0245), "Y", 18)
    eagle((0, y - 0.0215, 0.078), 0.040, "silver", 0.42)


def su_cap(cloth="cotton_su", sash="band_su"):
    """Commander's cap of 1935: khaki crown, crimson band, black peak, the star on the band."""
    peaked_cap(cloth, sash, "band_su", (0.047, 0.031), 0.027, 0.009)
    y = -(HEAD_Y + 0.0035)
    # the black strap over the peak
    stuffed([((HEAD_X + 0.0050) * math.sin(a), -(HEAD_Y + 0.0050) * math.cos(a), 0.0135) for a in [math.radians(-66 + 132 * i / 24) for i in range(25)]], 0.0022, "lacquer", 2.0)
    for s in (-1, 1):
        stud((s * (HEAD_X + 0.004) * math.sin(math.radians(66)), -(HEAD_Y + 0.004) * math.cos(math.radians(66)), 0.0125), 0.0055, "brass")
    star((0, y - 0.0012, 0.0265), 0.0145, "star", 0.0)


def su_capgreen():
    """The cap of the border troops, all ranks: green crown, dark blue band, crimson piping."""
    su_cap("wool_border", "band_navy")


def su_sailorcap():
    """Beskozyrka of the Red Fleet: a flat black crown without a peak, the ribbon with its two loose ends."""
    peaked_cap("wool_navy", "wool_navy", "white", (0.026, 0.024), 0.031, 0.004, False)
    y = -(HEAD_Y + 0.0035)
    band("lacquer", HEAD_X + 0.0050, HEAD_Y + 0.0050, 0.018, 0.026, 0.0010, 48)
    star((0, y - 0.0020, 0.0560), 0.0115, "star", 0.25)
    for s in (-1, 1):
        for i in range(11):  # gold letters, too small to read
            if i != 5:
                box("cord", ((i - 5) * 0.0075, y - 0.0030 + 0.00012 * (i - 5) ** 2, 0.018), (0.0042, 0.0008, 0.0085), 0.0, None, 1)
        bm, rows = bmesh.new(), []
        for i in range(8):
            t = i / 7
            p = Vector((s * (0.012 + 0.020 * t), HEAD_Y + 0.0065 + 0.012 * math.sin(2.4 * t), 0.012 - 0.185 * t))
            rows.append([bm.verts.new(p + Vector((dx, 0.0012 * k, 0))) for k in (1, -1) for dx in (-0.0125, 0.0125)])
        for p, q in zip(rows, rows[1:]):
            bm.faces.new((p[0], p[1], q[1], q[0]))
            bm.faces.new((p[3], p[2], q[2], q[3]))
        add(bm, "lacquer")


def su_tanker():
    """Tankman's padded helmet: rolls from brow to nape over the crown, a pad across the brow, flaps down to
    the jaw with the round pockets of the earphones, goggles pushed up."""
    n = 96
    ths = [TAU * i / n for i in range(n)]
    # half width, front and back of the head at each height over the brow, hair and ears and all
    shape = ((-0.120, 0.084, 0.100, 0.084), (-0.095, 0.091, 0.106, 0.092), (-0.070, 0.098, 0.110, 0.102), (-0.040, 0.101, 0.112, 0.110),
             (-0.010, 0.097, 0.113, 0.113), (0.028, 0.094, 0.113, 0.113))
    lower = ((0, 0.0), (34, -0.001), (48, -0.020), (60, -0.058), (72, -0.094), (84, -0.111), (100, -0.108), (125, -0.092), (180, -0.086))
    wall, high = 0.028, 0.104

    def size(z):
        z = max(min(z, shape[-1][0]), shape[0][0])
        for p, q in zip(shape, shape[1:]):
            if z <= q[0]:
                t = (z - p[0]) / (q[0] - p[0])
                return [p[k] + (q[k] - p[k]) * t for k in (1, 2, 3)]

    def edge(th):
        return _between(abs(math.degrees(math.atan2(math.sin(th), math.cos(th)))), lower)

    def at(th, row, off):
        s, c = math.sin(th), math.cos(th)
        if row <= 11:  # the crown
            a = math.radians(6 + 84 * row / 11)
            w, f, b = shape[-1][1:]
            k = math.sin(a) ** 0.93
            x, y, z = w * k * s, -(f if c > 0 else b) * k * c, wall + (high - wall) * math.cos(a)
            roll = abs(math.sin(math.pi * x / 0.037 + math.pi / 2)) ** 0.7 * min(1.0, 2.2 * math.cos(a) + 0.12)
            off = off + 0.0075 * roll if off > 0 else off
            return (x + off * math.sin(a) * s, y - off * math.sin(a) * c, z + off * math.cos(a))
        z = wall + (edge(th) - wall) * (row - 11) / 11
        w, f, b = size(z)
        return ((w + off) * s, -((f if c > 0 else b) + off) * c, z)

    outer = [[at(th, r, 0.0085) for th in ths] for r in range(23)]
    hem = [[(x, y, z - 0.002) for x, y, z in (at(th, 22, o) for th in ths)] for o in (0.0070, 0.0035)]
    _skin("leather_tank", outer + hem, (0, 0, high + 0.016))
    _skin("inside", [[at(th, r, 0.0030) for th in ths] for r in (9, 11, 13, 15, 17, 19, 21)] + [hem[-1]], None, True)

    def on(th, z, off):  # a point of the leather at this height
        w, f, b = size(z)
        return ((w + off) * math.sin(th), -((f if math.cos(th) > 0 else b) + off) * math.cos(th), z)

    stuffed([on(math.radians(a), 0.0075, 0.0090) for a in range(-50, 51, 5)], 0.0085)  # the pad over the brow
    stuffed([(x, y, z + 0.003) for x, y, z in (at(math.radians(a), 22, 0.0080) for a in range(40, 321, 5))], 0.0032)  # the hem
    for s in (-1, 1):  # earphones under round leather pockets
        m = Matrix.Translation((s * 0.1055, 0.014, -0.052)) @ Matrix.Rotation(s * math.pi / 2, 4, "Y")
        bm = bmesh.new()
        rows = []
        for r, h in ((0.040, 0.000), (0.039, 0.006), (0.034, 0.0115), (0.030, 0.0125), (0.028, 0.0105), (0.012, 0.0120)):
            rows.append([bm.verts.new((r * math.cos(TAU * i / 32), r * 0.94 * math.sin(TAU * i / 32), h)) for i in range(32)])
        for a, b in zip(rows, rows[1:]):
            for i in range(32):
                bm.faces.new((a[i], a[(i + 1) % 32], b[(i + 1) % 32], b[i]))
        bm.faces.new(rows[-1])
        add(bm, "leather_tank", m)
    # goggles on the forehead, their strap round the crown
    strap_ = [[on(th, 0.030 + dz + 0.010 * (1 - math.cos(th)) * 0.5, o) for th in ths] for dz, o in ((0.0085, 0.0085), (0.0080, 0.0125), (-0.0080, 0.0125), (-0.0085, 0.0085))]
    _skin("leather", strap_)
    for s in (-1, 1):
        th = s * math.radians(19)
        p = Vector(on(th, 0.034, 0.0095))
        m = Matrix.Translation(p) @ Matrix.Rotation(th * 1.05, 4, "Z") @ Matrix.Rotation(math.pi / 2 - 0.16, 4, "X")
        for mat, prof in (("black", ((0.0300, -0.004), (0.0305, 0.006), (0.0280, 0.0105), (0.0245, 0.0110), (0.0240, 0.0080))), ("glass_dark", ((0.0243, 0.0078), (0.0140, 0.0094), (0.002, 0.0100)))):
            bm = bmesh.new()
            rows = [[bm.verts.new((r * math.cos(TAU * i / 28), 0.80 * r * math.sin(TAU * i / 28), h)) for i in range(28)] for r, h in prof]
            for a, b in zip(rows, rows[1:]):
                for i in range(28):
                    bm.faces.new((a[i], a[(i + 1) % 28], b[(i + 1) % 28], b[i]))
            if mat == "glass_dark":
                bm.faces.new(rows[-1])
            add(bm, mat, m)
    box("black", on(0.0, 0.034, 0.0150), (0.012, 0.005, 0.007), 0.002)


# ---------------------------------------------------------------- tools and tins

def de_spade():
    # the blade stands up in its open leather frame, the handle hangs down
    plate("blade", rounded(0.140, 0.185, 0.030, 0, 0.165, low=False), -0.004, 0.004, 0.0015)
    plate("leather", rounded(0.155, 0.205, 0.034, 0, 0.165, low=False), 0.0, 0.004, 0.0015)
    for x in (-0.068, 0.068):
        box("leather", (x, -0.010, 0.160), (0.020, 0.005, 0.190), 0.002)
    box("leather", (0, -0.010, 0.075), (0.155, 0.005, 0.030), 0.002)
    box("leather", (0, -0.012, 0.168), (0.150, 0.004, 0.020), 0.0015)
    buckle((0.030, -0.016, 0.168))
    for x in (-0.066, 0.066):
        for z in (0.075, 0.12, 0.215, 0.245):
            stud((x, -0.013, z), 0.003)
    lathe("steel", [(0.011, 0.0), (0.016, 0.03), (0.016, 0.075)], (0, -0.012, 0.0), n=20)
    lathe("wood", [(0.014, 0.01), (0.0125, -0.05), (0.0125, -0.16), (0.014, -0.205), (0.021, -0.222), (0.023, -0.236), (0.019, -0.248), (0.006, -0.253)], (0, -0.012, 0.0), n=22)


def su_spade():
    out = [(-0.075, 0.07), (0.075, 0.07), (0.075, 0.215), (0.058, 0.240), (0.0, 0.262), (-0.058, 0.240), (-0.075, 0.215)]
    plate("canvas_su", out, 0.0, 0.020, 0.007)
    plate("canvas_su", [(-0.078, 0.165), (0.078, 0.165), (0.078, 0.218), (0.060, 0.243), (0, 0.265), (-0.060, 0.243), (-0.078, 0.218)], 0.002, 0.026, 0.006)
    box("canvas_su", (0, -0.026, 0.150), (0.022, 0.004, 0.060), 0.0015)
    stud((0, -0.028, 0.130), 0.005, "steel")
    lathe("steel", [(0.012, 0.0), (0.017, 0.03), (0.018, 0.075)], (0, -0.010, 0.0), n=20)
    lathe("wood", [(0.015, 0.01), (0.0135, -0.05), (0.0135, -0.16), (0.015, -0.195), (0.022, -0.210), (0.023, -0.222), (0.019, -0.232), (0.006, -0.236)], (0, -0.010, 0.0), n=22)


def de_mask():
    lathe("paint_de", [(0.050, -0.127), (0.054, -0.124), (0.054, -0.118)], axis="X", n=48)
    lathe("paint_de", [(0.052, -0.119), (0.0535, -0.112), (0.0535, 0.074), (0.052, 0.080)], axis="X", n=96, flutes=(16, 0.030))
    lathe("paint_de", [(0.0565, 0.070), (0.0575, 0.073), (0.0575, 0.112), (0.053, 0.122), (0.040, 0.127), (0.006, 0.128)], axis="X", n=48)
    band("paint_de", 0.0575, 0.0575, 0.078, 0.005, 0.0015, 48, "X")
    box("steel", (0.074, -0.058, 0.006), (0.040, 0.006, 0.016), 0.002)
    box("steel", (0.060, 0.0, 0.058), (0.030, 0.018, 0.005), 0.002)
    box("canvas_su", (-0.090, 0.0, 0.056), (0.022, 0.030, 0.004), 0.001)


def roll(cloth, half, r, straps, leather, turns=5, squash=0.96):
    prof = [(r * 0.10, -half - 0.001)]
    for i in range(turns):  # the wound edges at its ends
        q = r * (0.2 + 0.72 * i / (turns - 1))
        prof += [(q, -half - 0.001 + 0.003 * (i % 2)), (q + r * 0.06, -half + 0.003 * ((i + 1) % 2))]
    prof += [(r * 0.985, -half + 0.008), (r, -half + 0.03), (r * 1.01, 0), (r, half - 0.03), (r * 0.985, half - 0.008)]
    prof += [(q, -z) for q, z in reversed(prof[:turns * 2 + 1])]
    ob = lathe(cloth, prof, axis="X", n=56, oval=squash)
    for v in ob.data.vertices:  # soft cloth: it bulges between the straps
        a = math.atan2(v.co.z, v.co.y)
        k = 1 + 0.018 * math.sin(v.co.x * 61 + 2 * a) + 0.014 * math.sin(3 * a + v.co.x * 23)
        for x in straps:
            k -= 0.07 * math.exp(-((v.co.x - x) / 0.016) ** 2)
        v.co.y *= k
        v.co.z *= k
    lip = box(cloth, (0, -r * 0.70, r * 0.66), (half * 1.94, 0.010, 0.006), 0.002, Matrix.Rotation(0.85, 4, "X"))
    lip.data.update()
    for x in straps:
        lathe(leather, [(r * 0.955, x - 0.010), (r * 0.985, x - 0.009), (r * 0.985, x + 0.009), (r * 0.955, x + 0.010)], axis="X", n=48, oval=squash)
        buckle((x, -r * squash - 0.001, 0.0), 0.020)
        box(leather, (x, -r * squash - 0.001, -0.020), (0.015, 0.004, 0.030), 0.001)


def de_tent():
    roll("camo", 0.180, 0.057, (-0.125, 0.0, 0.125), "leather")


def de_aframe():
    """Webbing frame with the mess tin above, a small bag and the shelter quarter below."""
    for a in (-1, 1):
        box("canvas_de", (a * 0.070, -0.010, 0.030), (0.036, 0.010, 0.270), 0.003, Matrix.Rotation(a * 0.22, 4, "Y"))
    box("canvas_de", (0, -0.040, -0.010), (0.215, 0.070, 0.130), 0.018, seg=4)
    box("canvas_de", (0, -0.078, 0.020), (0.210, 0.010, 0.070), 0.004)
    for x in (-0.060, 0.060):
        box("leather", (x, -0.085, -0.010), (0.014, 0.004, 0.060), 0.001)
        buckle((x, -0.088, -0.018), 0.016)
    lathe("paint_de", [(0.004, 0.062), (0.066, 0.063), (0.070, 0.068), (0.070, 0.135), (0.073, 0.137), (0.073, 0.143), (0.070, 0.146), (0.068, 0.186), (0.060, 0.192), (0.004, 0.193)], (0, -0.050, 0), n=40, oval=0.62)
    box("leather", (0, -0.0965, 0.125), (0.015, 0.004, 0.130), 0.0015)
    buckle((0, -0.0995, 0.110), 0.018)
    had = set(bpy.context.scene.objects)
    roll("camo", 0.155, 0.050, (-0.095, 0.095), "leather")
    for o in set(bpy.context.scene.objects) - had:
        o.matrix_world = Matrix.Translation((0, -0.052, -0.112)) @ o.matrix_world


def su_coat():
    roll("wool_coat", 0.220, 0.066, (-0.135, 0.135), "leather_su", 6)


def binoc(shell, edge):
    for s in (-1, 1):
        lathe(shell, [(0.0245, -0.062), (0.0245, -0.052), (0.0225, -0.050), (0.0205, -0.006), (0.024, 0.0)], (s * 0.050, 0, 0), n=28)
        lathe(edge, [(0.0248, -0.0635), (0.0252, -0.061), (0.0248, -0.0575)], (s * 0.050, 0, 0), n=28)
        lathe("lens", [(0.019, -0.0640), (0.004, -0.0650)], (s * 0.050, 0, 0), n=24)
        box(shell, (s * 0.0425, 0, 0.018), (0.062, 0.046, 0.036), 0.012, seg=4)
        box(edge, (s * 0.0425, 0, 0.0365), (0.056, 0.040, 0.0025), 0.001)
        lathe(shell, [(0.0125, 0.034), (0.0125, 0.046), (0.0155, 0.048), (0.0155, 0.053), (0.0180, 0.056), (0.0175, 0.061), (0.009, 0.062)], (s * 0.033, 0, 0), n=24)
        lathe("lens", [(0.008, 0.0625), (0.002, 0.063)], (s * 0.033, 0, 0), n=16)
        box(shell, (s * 0.073, 0, 0.034), (0.006, 0.014, 0.012), 0.002)
    lathe(shell, [(0.0075, -0.030), (0.0085, -0.028), (0.0085, 0.040), (0.0075, 0.043)], n=18)
    for z in (-0.016, 0.028):
        box(shell, (0, 0, z), (0.066, 0.016, 0.009), 0.003)


def de_binoc():
    binoc("black", "brass")


def su_binoc():
    binoc("black", "alu")


def de_ammobox():
    box("paint_grey", (0, 0, 0), (0.095, 0.290, 0.160), 0.006)
    box("paint_grey", (0, 0, 0.079), (0.100, 0.296, 0.016), 0.004)
    for y in (-0.075, 0.075):
        for s in (-1, 1):
            box("paint_grey", (s * 0.0475, y, -0.004), (0.004, 0.110, 0.115), 0.002)
    for s in (-1, 1):
        box("paint_grey", (0, s * 0.146, -0.004), (0.060, 0.004, 0.115), 0.002)
    box("steel", (0, -0.151, 0.066), (0.020, 0.006, 0.040), 0.002)
    for y in (-0.050, 0.050):
        box("steel", (0, y, 0.092), (0.020, 0.008, 0.012), 0.002)
    lathe("leather", [(0.004, -0.050), (0.0065, -0.030), (0.0065, 0.030), (0.004, 0.050)], (0, 0, 0.099), "Y", 14)


def de_canteen():
    body = [(0.004, -0.117), (0.034, -0.116), (0.050, -0.106), (0.058, -0.080), (0.061, -0.040), (0.060, 0.0), (0.052, 0.030), (0.034, 0.048), (0.022, 0.053)]
    lathe("felt", body, n=44, oval=0.60)
    lathe("alu", [(0.016, 0.048), (0.016, 0.066)], n=24)
    lathe("black", [(0.030, 0.046), (0.032, 0.048), (0.036, 0.090), (0.0375, 0.108), (0.0345, 0.113), (0.006, 0.114)], (0, 0, 0.004), n=36, oval=0.78)
    band("leather", 0.0565, 0.0345, 0.004, 0.016, 0.003, 44)
    box("leather", (0, -0.0365, -0.030), (0.017, 0.004, 0.160), 0.0015)
    box("leather", (0, -0.0315, 0.080), (0.017, 0.004, 0.070), 0.0015)
    buckle((0, -0.0400, 0.030), 0.019)
    box("leather", (0, 0.035, 0.030), (0.022, 0.006, 0.090), 0.002)


def su_canteen():
    body = [(0.004, -0.100), (0.040, -0.099), (0.058, -0.088), (0.066, -0.055), (0.0665, -0.015), (0.060, 0.022), (0.044, 0.045), (0.024, 0.056), (0.017, 0.060)]
    lathe("canvas_su", body, n=44, oval=0.55)
    lathe("alu", [(0.0135, 0.055), (0.0135, 0.076), (0.0155, 0.078), (0.0155, 0.084)], n=22)
    lathe("cork", [(0.011, 0.083), (0.012, 0.096), (0.009, 0.101)], n=18)
    box("canvas_su", (0, -0.0375, -0.010), (0.004, 0.004, 0.110), 0.001)
    for z in (0.030, 0.0):
        stud((0, -0.0370 if z < 0.01 else -0.0330, z), 0.0055, "steel")
    band("canvas_su", 0.0615, 0.0345, 0.018, 0.010, 0.0025, 44)


def holster(l, w, flap, brown):
    m = "leather_su" if brown else "leather"
    if flap == "big":  # P08: a hard shell with a big domed flap and the magazine pocket along its front
        plate(m, [(-0.030, -0.110), (0.012, -0.110), (0.024, -0.085), (0.060, 0.020), (0.060, 0.080), (-0.056, 0.080), (-0.056, 0.0), (-0.044, -0.085)], 0.0, 0.036, 0.013)
        plate(m, rounded(0.126, 0.088, 0.026, 0.002, 0.063), 0.002, 0.050, 0.018)
        box(m, (0.040, -0.020, -0.020), (0.030, 0.030, 0.105), 0.009, Matrix.Rotation(-0.30, 4, "Y"), 3)
        box(m, (0.0, -0.050, 0.012), (0.018, 0.005, 0.050), 0.002)
        buckle((0.0, -0.047, -0.010), 0.020)
    else:
        plate(m, [(-0.026, -0.110), (0.010, -0.110), (0.024, -0.095), (0.056, 0.030), (0.056, 0.080), (-0.050, 0.080), (-0.050, 0.0), (-0.038, -0.095)], 0.0, 0.034, 0.011)
        plate(m, [(-0.056, 0.012), (0.0, -0.012), (0.060, 0.012), (0.060, 0.095), (0.045, 0.108), (-0.042, 0.108), (-0.056, 0.095)], 0.002, 0.045, 0.013)
        box(m, (0.0, -0.045, -0.018), (0.015, 0.005, 0.045), 0.002)
        stud((0.0, -0.046, -0.030), 0.005, "brass")
        box(m, (0.045, -0.018, -0.035), (0.022, 0.024, 0.090), 0.006, Matrix.Rotation(-0.24, 4, "Y"), 3)


def de_holster():
    holster(0.22, 0.125, "big", False)


def su_holster():
    holster(0.22, 0.125, "point", True)


def de_bayonet():
    # hilt up, scabbard in its frog
    plate("blued", [(-0.0135, 0.060), (0.0135, 0.060), (0.0125, -0.180), (0.004, -0.198), (-0.004, -0.198), (-0.0125, -0.180)], -0.006, 0.011, 0.004)
    lathe("blued", [(0.006, 0), (0.007, 0.004), (0.004, 0.008)], (0, -0.0115, -0.206), n=14)
    plate("leather", [(-0.024, 0.175), (0.024, 0.175), (0.026, 0.085), (0.020, -0.010), (-0.020, -0.010), (-0.026, 0.085)], 0.002, 0.007, 0.003)
    box("leather", (0, -0.0145, 0.030), (0.040, 0.010, 0.052), 0.004)
    for z in (0.012, 0.048):
        stud((0.014, -0.0195, z), 0.0025, "brass")
    box("blued", (0, -0.0115, 0.066), (0.036, 0.013, 0.007), 0.002)
    box("wood_dark", (0, -0.0115, 0.122), (0.023, 0.019, 0.098), 0.006, seg=3)
    for z in (0.098, 0.146):
        lathe("steel", [(0.004, 0), (0.004, 0.001)], (0, -0.0215, z), "Y", 12)
    plate("blued", [(-0.012, 0.172), (0.012, 0.172), (0.020, 0.190), (0.018, 0.206), (0.004, 0.212), (-0.012, 0.206)], -0.003, 0.017, 0.004)


# ---------------------------------------------------------------- things that go bang

def stick(z=0.0, x=0.0, y=0.0):
    lathe("wood", [(0.0105, -0.120), (0.0125, -0.105), (0.0115, 0.0), (0.0135, 0.090), (0.0165, 0.122)], (x, y, z - 0.055), n=22)
    lathe("paint_de", [(0.0125, -0.128), (0.0150, -0.126), (0.0150, -0.106), (0.0125, -0.104)], (x, y, z - 0.055), n=20)
    lathe("paint_de", [(0.0165, 0.064), (0.0175, 0.070), (0.0175, 0.076)], (x, y, z), n=22)


def head(x=0.0, y=0.0, z=0.0):
    lathe("paint_de", [(0.017, 0.076), (0.030, 0.077), (0.033, 0.081), (0.033, 0.086), (0.0322, 0.088), (0.0322, 0.168), (0.033, 0.170), (0.033, 0.176), (0.029, 0.181), (0.004, 0.182)], (x, y, z), n=30)


def de_m24():
    stick()
    head()


def de_bundle():
    stick()
    head()
    for i in range(6):
        a = TAU * i / 6 + TAU / 12
        head(0.0655 * math.cos(a), 0.0655 * math.sin(a), -0.004 + 0.003 * (i % 3))
    for z in (0.105, 0.150):
        for k in range(3):
            band("steel", 0.0985, 0.0985, z + 0.004 * k, 0.0025, 0.0012, 24)


def rgd(x=0.0, y=0.0, z=0.0, handle=True):
    lathe("paint_su", [(0.012, 0.010), (0.024, 0.012), (0.0255, 0.016), (0.0255, 0.092), (0.022, 0.097), (0.004, 0.098)], (x, y, z), n=28)
    # the sleeve with its diamonds
    n, rows = 48, 17
    bm = bmesh.new()
    vs = []
    for j in range(rows):
        row = []
        for i in range(n):
            a = TAU * i / n
            u, v = i / n * 16, j / (rows - 1) * 5
            k = max(abs(((u + v) % 2) - 1), abs(((u - v) % 2) - 1))
            r = 0.0282 - 0.0016 * (k > 0.86)
            row.append(bm.verts.new((x + r * math.cos(a), y + r * math.sin(a), z + 0.022 + 0.062 * j / (rows - 1))))
        vs.append(row)
    for p, q in zip(vs, vs[1:]):
        for i in range(n):
            bm.faces.new((p[i], p[(i + 1) % n], q[(i + 1) % n], q[i]))
    bm.faces.new(vs[0])
    bm.faces.new(vs[-1])
    add(bm, "paint_su", None, False)
    if handle:
        lathe("paint_su", [(0.0120, 0.012), (0.0120, -0.030), (0.0135, -0.032), (0.0135, -0.092), (0.0150, -0.094), (0.0150, -0.100), (0.004, -0.102)], (x, y, z), n=22)
        box("steel", (x, y - 0.0125, z - 0.012), (0.009, 0.004, 0.024), 0.001)


def su_rgd33():
    rgd()


def su_bundle():
    rgd()
    for i in range(4):
        a = TAU * i / 4 + TAU / 8
        rgd(0.055 * math.cos(a), 0.055 * math.sin(a), 0.002 * (i % 3), i % 2 == 0)
    for z in (0.012, 0.018, 0.088, 0.094):
        bm = bmesh.new()  # cord round four corners
        q = []
        for i in range(48):
            a = TAU * i / 48
            r = 0.0835 * (1 - 0.13 * abs(math.sin(2 * a + math.pi / 2)))
            q.append((r * math.cos(a), r * math.sin(a), z))
        for i, p in enumerate(q):
            v = Vector(q[(i + 1) % 48]) - Vector(p)
            t = bmesh.ops.create_cone(bm, segments=6, radius1=0.0022, radius2=0.0022, depth=v.length * 1.15, cap_ends=True)["verts"]
            bmesh.ops.transform(bm, verts=t, matrix=Matrix.Translation(Vector(p) + v / 2) @ v.to_track_quat("Z", "Y").to_matrix().to_4x4())
        add(bm, "cord")


def su_bottle():
    lathe("glass", [(0.006, -0.118), (0.030, -0.120), (0.035, -0.115), (0.0352, -0.110), (0.0352, 0.018), (0.033, 0.034), (0.024, 0.056), (0.0165, 0.072), (0.0140, 0.084), (0.0140, 0.102), (0.0165, 0.103), (0.0165, 0.110), (0.0140, 0.112)], n=36)
    lathe("cork", [(0.0110, 0.110), (0.0115, 0.122), (0.0095, 0.125)], n=18)
    for x in (-0.010, 0.010):
        lathe("wood", [(0.0028, -0.075), (0.0028, 0.012)], (x, -0.0375, 0), n=8)
        lathe("red", [(0.0024, 0.010), (0.0042, 0.014), (0.0042, 0.022), (0.002, 0.026)], (x, -0.0375, 0), n=10)
    for z in (-0.062, -0.012):
        band("cord", 0.0355, 0.0395, z, 0.006, 0.0015, 36)


PIECES = [de_helmet, su_helmet, de_aframe, de_fieldcap, su_pilotka, de_beret, de_cap, su_cap, su_tanker, de_spade, su_spade, de_mask, de_tent, su_coat, de_binoc, su_binoc, de_ammobox, de_canteen,
          su_helmet36, su_capgreen, su_sailorcap, de_blackcap, de_leaf, de_helmband, su_canteen, de_holster, su_holster, de_bayonet, de_m24, de_bundle, su_rgd33, su_bundle, su_bottle]
ASKEW = {"su_helmet36": 38, "su_capgreen": 32, "su_sailorcap": 32, "de_blackcap": 38, "de_helmet": 38, "su_helmet": 38, "de_aframe": 24, "de_fieldcap": 38, "su_pilotka": 38, "de_beret": 20, "de_cap": 32, "su_cap": 32, "su_tanker": 38, "de_ammobox": 35, "de_mask": 18, "de_tent": 14, "su_coat": 14}


def shot(name):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 24
    sc.render.threads_mode, sc.render.threads = "FIXED", 4
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = 512
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.exposure = 0.55
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.80, 0.90, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    sc.world = w
    s = bpy.data.lights.new("s", "SUN")
    s.energy, s.angle = 3.2, 0.3
    so = bpy.data.objects.new("s", s)
    so.rotation_euler = (math.radians(48), 0, math.radians(-38))
    sc.collection.objects.link(so)
    pts = [o.matrix_world @ v.co for o in sc.objects if o.type == "MESH" for v in o.data.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    c = bpy.data.cameras.new("c")
    c.type = "ORTHO"
    co = bpy.data.objects.new("c", c)
    sc.collection.objects.link(co)
    co.rotation_euler = (math.radians(80), 0, math.radians(-ASKEW.get(name, 0)))
    bpy.context.view_layer.update()
    r = co.rotation_euler.to_matrix()
    q = [r.transposed() @ (p - (lo + hi) / 2) for p in pts]
    x0, x1, y0, y1 = min(p.x for p in q), max(p.x for p in q), min(p.y for p in q), max(p.y for p in q)
    c.ortho_scale = max(x1 - x0, y1 - y0) * 1.04
    co.location = (lo + hi) / 2 + r @ Vector(((x0 + x1) / 2, (y0 + y1) / 2, 3))
    sc.camera = co
    sc.render.filepath = str(RAW / "shots" / (name + ".png"))
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    (RAW / "shots").mkdir(parents=True, exist_ok=True)
    for f in PIECES:
        if args and f.__name__ not in args:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        _mats.clear()
        f()
        bpy.ops.wm.save_as_mainfile(filepath=str(RAW / (f.__name__ + ".blend")), compress=True)
        shot(f.__name__)
        print("MADE", f.__name__, flush=True)
