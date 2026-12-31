"""The finish every tank gets after it is modelled: hidden faces dropped, one texture atlas unwrapped
over all its parts, and three maps baked in Cycles from procedural materials:

  <vid>_col.webp  colour: paint, chips down to primer and steel, grime in the corners, rain streaks
  <vid>_nrm.webp  normals: rounded plate edges, weld fillets, cast and rolled steel, canvas, wood
  <vid>_orm.webp  R ambient shade, G roughness, B metal

The .glb carries only geometry (material "Tank"); scripts/vehicles/tank_model.gd puts the maps on.
Materials are picked by name: Paint, Cast, Steel, Track, Rubber, Black, Glass, Canvas, Wood, Strap, Jerrycan.
"""
import math
import os

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

GEAR = ("Wheel", "Sprocket", "Idler", "Roller", "Link")


# ---------------------------------------------------------------- geometry clean-up

def _dirs(n):
    out = []
    for k in range(n):
        y = 1 - 2 * (k + 0.5) / n
        r = math.sqrt(1 - y * y)
        a = k * 2.399963
        out.append(Vector((math.cos(a) * r, y, math.sin(a) * r)))
    return out


def _spots(f, step=0.09):
    """Points over a face: the middle, the corners, and a grid when it is large. A big plate may carry a
    spare track or a bolt on every one of the first few and still be in plain sight."""
    c = f.calc_center_median()
    out = [c] + [c.lerp(l.vert.co, 0.94) for l in f.loops]
    v = [l.vert.co for l in f.loops]
    for i in range(1, len(v) - 1):
        a, b, d = v[0], v[i], v[i + 1]
        n = min(12, int(max((b - a).length, (d - a).length, (d - b).length) / step))
        for j in range(1, n):
            for k in range(1, n - j):
                out.append(a + (b - a) * (j / n) + (d - a) * (k / n))
    return out


def cull_hidden(ob, dirs=_dirs(40)):
    """Deletes faces buried inside the same part: they would only eat texture space. A face whose back is the
    side in plain sight was modelled inside out: it is turned round, not thrown away."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)

    def seen(f, n):
        for p in _spots(f):
            o = p + n * 0.0015
            for d in dirs:
                if d.dot(n) > 0.05 and tree.ray_cast(o, d)[0] is None:
                    return True
        return False

    dead, turned = [], []
    for f in bm.faces:
        if not seen(f, f.normal):
            (turned if f.calc_area() > 1e-4 and seen(f, -f.normal) else dead).append(f)
    n = len(bm.faces)
    if turned:
        print("   turned round %d faces, %.2f m2 in %s" % (len(turned), sum(f.calc_area() for f in turned), ob.name))
        bmesh.ops.reverse_faces(bm, faces=turned)
    if dead and len(dead) < n:
        bmesh.ops.delete(bm, geom=dead, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    return len(dead), n


def _small_parts(ob):
    """Rivets, bolts and the like: one flat island each, not one per side."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uv = bm.loops.layers.uv.active
    done = set()
    small = set()
    for f0 in bm.faces:
        if f0.index in done:
            continue
        comp, todo = [], [f0]
        done.add(f0.index)
        while todo:
            f = todo.pop()
            comp.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in done:
                        done.add(g.index)
                        todo.append(g)
        vs = {v for f in comp for v in f.verts}
        lo = Vector([min(v.co[i] for v in vs) for i in range(3)])
        hi = Vector([max(v.co[i] for v in vs) for i in range(3)])
        if (hi - lo).length > 0.075 or len(comp) > 60:
            continue
        n = max(comp, key=lambda f: f.calc_area()).normal.normalized()
        u = n.orthogonal().normalized()
        w = n.cross(u)
        mid = (lo + hi) * 0.5
        top = max(v.co.dot(n) for v in vs)
        for f in comp:
            small.add(f.index)
            for l in f.loops:
                d = l.vert.co - mid
                q = Vector((d.dot(u), d.dot(w)))
                deep = top - l.vert.co.dot(n)
                if q.length > 1e-6:
                    q += q.normalized() * deep
                l[uv].uv = q
    bm.to_mesh(ob.data)
    bm.free()
    return small


def unwrap(obs):
    small = {}
    for ob in obs:
        me = ob.data
        while me.uv_layers:
            me.uv_layers.remove(me.uv_layers[0])
        me.uv_layers.new(name="UVMap")
        small[ob.name] = _small_parts(ob)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
        k = small[ob.name]
        ob.data.polygons.foreach_set("select", [p.index not in k for p in ob.data.polygons])
    bpy.context.view_layer.objects.active = obs[0]
    bpy.context.scene.tool_settings.mesh_select_mode = (False, False, True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0, scale_to_bounds=False, correct_aspect=False)
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True, rotate_method="AXIS_ALIGNED", margin_method="FRACTION", margin=0.0011, shape_method="AABB")
    bpy.ops.object.mode_set(mode="OBJECT")


# ---------------------------------------------------------------- materials

class N:
    """A thin wrapper so the node graphs below read like formulas."""

    def __init__(self, mat):
        mat.use_nodes = True
        self.nt = mat.node_tree
        self.nt.nodes.clear()
        self.geo = self.node("ShaderNodeNewGeometry")
        self.co = self.node("ShaderNodeTexCoord").outputs["Object"]

    def node(self, kind, inputs=None, **props):
        n = self.nt.nodes.new(kind)
        for k, v in props.items():
            setattr(n, k, v)
        for k, v in (inputs or {}).items():
            self.put(n.inputs[k], v)
        return n

    def put(self, sock, v):
        if isinstance(v, bpy.types.NodeSocket):
            self.nt.links.new(v, sock)
        elif isinstance(v, tuple) and len(v) == 3 and sock.type == "RGBA":
            sock.default_value = (*v, 1.0)
        else:
            sock.default_value = v

    def m(self, op, a, b=0.0, c=0.0):
        n = self.node("ShaderNodeMath", {0: a, 1: b, 2: c}, operation=op)
        return n.outputs[0]

    def mul(self, *a):
        r = a[0]
        for b in a[1:]:
            r = self.m("MULTIPLY", r, b)
        return r

    def step(self, v, lo, hi):
        n = self.node("ShaderNodeMapRange", {"Value": v, "From Min": lo, "From Max": hi}, interpolation_type="SMOOTHSTEP")
        return n.outputs[0]

    def noise(self, scale, detail=3.0, stretch=None, off=0.0):
        v = self.co
        mp = self.node("ShaderNodeMapping", {"Vector": v, "Location": (off, off * 0.7, off * 1.3), "Scale": stretch or (1, 1, 1)})
        return self.node("ShaderNodeTexNoise", {"Vector": mp.outputs[0], "Scale": scale, "Detail": detail, "Roughness": 0.6}).outputs[0]

    def mix(self, a, b, f):
        n = self.node("ShaderNodeMix", data_type="RGBA")
        cols = [s for s in n.inputs if s.type == "RGBA"]
        self.put(n.inputs[0], f)
        self.put(cols[0], a)
        self.put(cols[1], b)
        return [s for s in n.outputs if s.type == "RGBA"][0]

    def gain(self, col, k):
        n = self.node("ShaderNodeVectorMath", {0: col, 3: k}, operation="SCALE")
        return n.outputs[0]

    def ao(self, dist, local=False):
        return self.node("ShaderNodeAmbientOcclusion", {"Distance": dist}, samples=8, only_local=local).outputs["AO"]


def _surface(kind, base, seed, geared, camo=0.0, fold_dark=0.5):
    """Returns build(N) -> (colour, roughness, metal, bump height, bump strength, bevel radius)."""

    def common(n, r):
        bev = n.node("ShaderNodeBevel", {"Radius": r}, samples=8).outputs[0]
        near = n.ao(0.07, True)
        d = n.node("ShaderNodeVectorMath", {0: bev, 1: n.geo.outputs["Normal"]}, operation="DOT_PRODUCT").outputs["Value"]
        edge = n.mul(n.step(n.m("SUBTRACT", 1.0, d), 0.02, 0.2), n.step(near, 0.72, 0.9))
        grime = n.m("SUBTRACT", 1.0, n.step(near, 0.35, 0.92))
        return bev, edge, grime

    def paint(n):
        r = 0.011 if not geared else 0.007
        bev, edge, grime = common(n, r)
        nz = n.node("ShaderNodeSeparateXYZ", {0: n.geo.outputs["Normal"]}).outputs[2]
        upright = n.m("SUBTRACT", 1.0, n.step(n.m("ABSOLUTE", nz), 0.45, 0.85))
        big, mid, fine = n.noise(1.3, 4, off=seed), n.noise(7.0, 5, off=seed + 3), n.noise(38.0, 4, off=seed + 5)
        c = n.gain(base, n.m("MULTIPLY_ADD", big, 0.95, 0.53))
        if camo and not geared:
            # Olive green and red brown sprayed by the crew over the dark yellow, soft at the edges.
            for col, off, lo in (((0.062, 0.078, 0.036), 40, 0.54), ((0.105, 0.046, 0.026), 71, 0.58)):
                band = n.noise(1.05, 2, (1.0, 0.62, 1.0), seed + off)
                k = n.mul(n.step(band, lo, lo + 0.035), camo)
                c = n.mix(c, n.gain(col, n.m("MULTIPLY_ADD", big, 0.95, 0.6)), k)
        # Sun-bleached on top, and the colour drifts a little toward the primer in patches.
        c = n.mix(c, n.gain(n.mix(base, (0.26, 0.24, 0.19), 0.24), 1.1), n.mul(n.step(nz, 0.3, 0.95), n.step(mid, 0.35, 0.75), 0.55))
        # Rain takes dust and grease down the upright plates.
        streak = n.mul(n.step(n.noise(15.0, 3, (1, 1, 0.07), seed + 8), 0.5, 0.74), n.step(n.noise(2.1, 2, off=seed + 12), 0.4, 0.62), upright)
        c = n.mix(c, n.gain(base, 0.42), n.mul(streak, 0.7))
        pale = n.mul(n.step(n.noise(21.0, 3, (1, 1, 0.05), seed + 21), 0.6, 0.78), upright)
        c = n.mix(c, (0.27, 0.235, 0.165), n.mul(pale, 0.3))
        c = n.mix(c, (0.035, 0.029, 0.021), n.mul(grime, n.m("MULTIPLY_ADD", mid, 0.5, 0.5), 0.82))
        # Edges: rubbed paler first, then chipped to primer and steel.
        c = n.mix(c, n.gain(base, 1.55), n.mul(edge, 0.55))
        wear = n.m("ADD", n.mul(edge, 0.42), n.mul(n.step(big, 0.42, 0.62), 0.13))
        chip = n.step(n.m("ADD", n.m("MULTIPLY_ADD", mid, 0.45, n.mul(fine, 0.55)), wear), 0.76, 0.82)
        rust = n.mix((0.05, 0.043, 0.036), (0.13, 0.058, 0.026), n.step(n.noise(17.0, 2, off=seed + 30), 0.42, 0.62))
        c = n.mix(c, rust, n.mul(chip, 0.9))
        bare = n.mul(chip, n.step(edge, 0.35, 0.8))
        c = n.mix(c, (0.2, 0.195, 0.185), n.mul(bare, 0.55))
        rough = n.m("ADD", n.m("MULTIPLY_ADD", mid, 0.22, 0.60), n.mul(bare, -0.22))
        cast = kind == "Cast"
        h = n.m("ADD", n.mul(n.noise(46.0 if cast else 26.0, 5), 1.0 if cast else 0.35), n.mul(chip, -0.35))
        return c, rough, n.mul(bare, 0.7), h, 0.0035 if cast else 0.0016, bev

    def steel(n):
        bev, edge, grime = common(n, 0.006)
        mid, fine = n.noise(9.0, 4, off=seed), n.noise(45.0, 4, off=seed + 2)
        track = kind == "Track"
        c = n.mix((0.062, 0.058, 0.053), (0.1, 0.068, 0.043), n.step(mid, 0.46, 0.74))
        if track:
            c = n.mix(c, (0.15, 0.12, 0.08), n.mul(n.step(fine, 0.4, 0.62), 0.4))   # dried earth
        c = n.mix(c, (0.03, 0.024, 0.017), n.mul(grime, 0.75))
        shine = n.mul(edge, n.step(fine, 0.3, 0.55))
        c = n.mix(c, (0.36, 0.345, 0.32), n.mul(shine, 0.75))
        return c, n.m("MULTIPLY_ADD", shine, -0.35, 0.78), n.m("MULTIPLY_ADD", shine, 0.6, 0.25), n.mul(fine, 1.0), 0.002, bev

    def soft(n):
        bev, edge, grime = common(n, 0.012 if kind == "Canvas" else 0.006)
        mid, fine = n.noise(6.0, 4, off=seed), n.noise(60.0, 3, off=seed + 2)
        st = 0.0015
        h = fine
        c = n.gain(base, n.m("MULTIPLY_ADD", mid, 0.7, 0.65))
        ro = 0.93
        if kind == "Wood":
            g = n.noise(30.0, 4, (1, 1, 1) if False else (1.0, 0.09, 1.0), seed)
            g2 = n.noise(30.0, 4, (0.09, 1.0, 1.0), seed + 4)
            g = n.m("MINIMUM", g, g2)
            c = n.mix(n.gain(base, 1.15), n.gain(base, 0.42), n.step(g, 0.36, 0.56))
            c = n.mix(c, (0.2, 0.185, 0.155), n.mul(n.step(mid, 0.45, 0.7), 0.4))
            h, st = g, 0.004
        elif kind == "Canvas":
            fold = n.noise(5.0, 3, (1.0, 1.0, 2.2), seed + 6)
            c = n.mix(c, n.gain(base, fold_dark), n.step(fold, 0.55, 0.36))
            h, st = n.m("MULTIPLY_ADD", fold, 9.0, fine), 0.006
        elif kind == "Rubber":
            c = n.mix(c, (0.13, 0.11, 0.08), n.mul(n.step(mid, 0.4, 0.7), 0.45))
        c = n.mix(c, n.gain(base, 1.7), n.mul(edge, 0.4))
        c = n.mix(c, (0.02, 0.017, 0.013), n.mul(grime, 0.7))
        return c, ro, 0.0, h, st, bev

    def flat(n):
        bev, _e, _g = common(n, 0.004)
        glass = kind == "Glass"
        return n.gain(base, n.m("MULTIPLY_ADD", n.noise(20.0), 0.5, 0.75)), 0.16 if glass else 0.95, 0.0, 0.0, 0.0, bev

    return {"Paint": paint, "Cast": paint, "Steel": steel, "Track": steel, "Black": flat, "Glass": flat}.get(kind, soft)


def _material(src, images, seed, geared):
    name = src.name.split(".")[0]
    kind = next((k for k in ("Paint", "Cast", "Steel", "Track", "Rubber", "Black", "Glass", "Canvas", "Wood", "Strap", "Jerrycan")
                 if name.startswith(k)), "Paint")
    base = tuple(src["base"]) if "base" in src else tuple(src.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value[:3])
    src["base"] = base
    mat = bpy.data.materials.new("bake_%s_%d" % (kind, geared))
    n = N(mat)
    c, rough, metal, h, strength, bev = _surface(kind, base, seed, geared, float(src.get("camo", 0.0)), float(src.get("fold_dark", 0.5)))(n)
    nrm = bev
    if strength:
        nrm = n.node("ShaderNodeBump", {"Height": h, "Distance": strength, "Strength": 1.0, "Normal": bev}).outputs[0]
    far = n.m("MULTIPLY_ADD", n.mul(n.ao(0.75), n.ao(0.18)), 1.0, 0.0)
    orm = n.node("ShaderNodeCombineColor", {0: n.m("POWER", far, 0.75), 1: rough, 2: metal}).outputs[0]
    out = n.node("ShaderNodeOutputMaterial")
    sh = {"col": n.node("ShaderNodeEmission", {0: c}).outputs[0], "orm": n.node("ShaderNodeEmission", {0: orm}).outputs[0],
          "nrm": n.node("ShaderNodeBsdfDiffuse", {"Normal": nrm}).outputs[0]}
    tex = {k: n.node("ShaderNodeTexImage", image=im) for k, im in images.items()}

    def use(p):
        n.nt.links.new(sh[p], out.inputs[0])
        n.nt.nodes.active = tex[p]
    return mat, use


# ---------------------------------------------------------------- the whole run

def finish(out, size=2048, seed=1.0):
    import time
    t0 = time.time()
    draft = os.environ.get("TANK_DRAFT") == "1"   # half size, few samples: for looking at shapes
    if draft:
        size //= 2
    obs = [o for o in bpy.data.objects if o.type == "MESH"]
    gone = total = 0
    for ob in obs:
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        if not ob.name.startswith("Link"):
            a, b = cull_hidden(ob)
            gone += a
            total += b
    print("culled %d of %d faces" % (gone, total))
    print("cull %.0fs" % (time.time() - t0))
    unwrap(obs)
    print("unwrap %.0fs" % (time.time() - t0))
    dg = bpy.context.evaluated_depsgraph_get()
    for ob in obs:  # edge split for good, so the bake and the game share the same normals
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        ob.modifiers.clear()
        ob.data = me
    area = sum(p.area for o in obs for p in o.data.polygons)
    used = 0.0
    for o in obs:
        uv = o.data.uv_layers[0].data
        for p in o.data.polygons:
            q = [uv[i].uv for i in p.loop_indices]
            used += abs(sum(q[i].x * q[i - 1].y - q[i - 1].x * q[i].y for i in range(len(q)))) / 2
    print("ATLAS %.1f m2, %.0f%% used, %.0f px/m" % (area, used * 100, size * math.sqrt(used / area)))

    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    pr = bpy.context.preferences.addons["cycles"].preferences
    pr.compute_device_type = "OPTIX"
    pr.get_devices()
    for d in pr.devices:
        d.use = d.type == "OPTIX"
    sc.cycles.device = "GPU"
    sc.cycles.use_denoising = False
    sc.render.bake.margin = 4
    sc.render.bake.margin_type = "EXTEND"
    sc.render.bake.use_clear = False
    images = {}
    for p in ("col", "nrm", "orm"):
        im = bpy.data.images.new(p, size, size, alpha=False)
        im.colorspace_settings.name = "sRGB" if p == "col" else "Non-Color"
        im.generated_color = (0.5, 0.5, 1.0, 1.0) if p == "nrm" else (0.06, 0.06, 0.05, 1.0) if p == "col" else (1, 0.8, 0, 1)
        images[p] = im
    cache, uses = {}, []
    for ob in obs:
        geared = ob.name.startswith(GEAR)
        for i, src in enumerate(ob.data.materials):
            k = (src.name, geared)
            if k not in cache:
                cache[k], use = _material(src, images, seed, geared)
                uses.append(use)
            ob.data.materials[i] = cache[k]
    hull = next((o for o in obs if o.name.startswith("Hull")), None)
    for p, spp in (("col", 24), ("orm", 48), ("nrm", 16)):
        for use in uses:
            use(p)
        sc.cycles.samples = spp // 4 if draft else spp
        print("bake %s at %.0fs" % (p, time.time() - t0))
        for ob in obs:
            for o in obs:  # turrets, guns and stowage are shaded by the hull they stand on
                o.hide_render = o is not ob and not (o is hull and not ob.name.startswith(GEAR + ("Hull", "Gun")))
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.bake(type="NORMAL" if p == "nrm" else "EMIT")
    stem = os.path.splitext(os.path.abspath(out))[0]
    st = sc.render.image_settings
    for p, im in images.items():
        im.filepath_raw = "%s_%s.webp" % (stem, p)
        im.file_format = "WEBP"
        im.save(quality=92)
    tank = bpy.data.materials.new("Tank")
    for ob in obs:
        ob.hide_render = False
        ob.data.materials.clear()
        ob.data.materials.append(tank)
        ob.data.polygons.foreach_set("material_index", [0] * len(ob.data.polygons))
        ob.data.calc_loop_triangles()
    print("done %.0fs" % (time.time() - t0))
    print("TRIS", sum(len(o.data.loop_triangles) for o in obs), {o.name: len(o.data.loop_triangles) for o in obs})
