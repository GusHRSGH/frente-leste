"""The war on top of the paint: a second bake over a finished vehicle (tank_finish.py), whatever script made it.

Reads assets/models/vehicles/<id>.glb and its three clean maps, and writes the same three maps with what months in the
field do to them: paint rubbed off the edges down to primer and bare steel, rust running from it, plates that no longer
match, oil on the engine deck, grease round the hubs, earth caked in the hollows, track shoes ground bright where they
touch the road. The shape is not touched, so doors, seats and crews stay as they are.

    blender -b --factory-startup -P tools/blender/tank_weather.py -- CLEAN_DIR OUT_DIR t34 kv1 ...

CLEAN_DIR holds the untouched .glb and maps (run it on its own output and the wear piles up). TANK_DRAFT=1: half size.
"""
import os
import sys
import time

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from tank_finish import N  # noqa: E402

EARTH, EARTH_DARK, EARTH_PALE = (0.105, 0.075, 0.046), (0.045, 0.032, 0.021), (0.24, 0.19, 0.125)
PRIMER, RUST, RUST_DARK, STEEL = (0.115, 0.038, 0.022), (0.17, 0.062, 0.022), (0.045, 0.024, 0.015), (0.155, 0.148, 0.138)


def rgb(n, col):
    return n.node("ShaderNodeSeparateColor", {0: col}).outputs


def common(n, tex, seed):
    col, orm = tex["col"].outputs[0], rgb(n, tex["orm"].outputs[0])
    soft = n.mul(n.step(orm[1], 0.825, 0.86), n.m("SUBTRACT", 1.0, n.step(orm[2], 0.02, 0.06)))   # canvas, wood, rubber
    steel = n.step(orm[2], 0.14, 0.24)
    paint = n.mul(n.m("SUBTRACT", 1.0, soft), n.m("SUBTRACT", 1.0, steel))
    return col, orm, soft, steel, paint


def edges(n, r):
    """1 on the outward corners, fading over r metres."""
    bev = n.node("ShaderNodeBevel", {"Radius": r}, samples=6).outputs[0]
    d = n.node("ShaderNodeVectorMath", {0: bev, 1: n.geo.outputs["Normal"]}, operation="DOT_PRODUCT").outputs["Value"]
    out = n.step(n.ao(0.05, True), 0.70, 0.92)
    return n.mul(n.step(n.m("SUBTRACT", 1.0, d), 0.008, 0.16), out)


def armour(n, tex, seed, gun):
    col, orm, soft, steel, paint = common(n, tex, seed)
    pos = n.node("ShaderNodeSeparateXYZ", {0: n.co}).outputs
    nz = n.node("ShaderNodeSeparateXYZ", {0: n.geo.outputs["Normal"]}).outputs[2]
    flat = n.step(nz, 0.55, 0.92)
    upright = n.m("SUBTRACT", 1.0, n.step(n.m("ABSOLUTE", nz), 0.5, 0.85))
    big, mid = n.noise(1.7, 4, off=seed), n.noise(8.0, 5, off=seed + 2)
    fine, grit = n.noise(42.0, 5, off=seed + 4), n.noise(120.0, 3, off=seed + 6)
    ragged = n.m("ADD", n.mul(mid, 0.35), n.m("ADD", n.mul(fine, 0.45), n.mul(grit, 0.2)))
    edge = edges(n, 0.016)
    hollow = n.m("SUBTRACT", 1.0, n.step(n.ao(0.10), 0.45, 0.95))

    # Every plate took the sun, the soot and the touch-up brush its own way.
    lot = n.geo.outputs["Random Per Island"]
    c = n.gain(col, n.m("ADD", n.m("MULTIPLY_ADD", lot, 0.22, 0.86), n.mul(n.m("SUBTRACT", big, 0.5), 0.5)))
    # Sun and rain bleach what faces the sky; soot and hands darken the rest in blotches.
    c = n.mix(c, n.node("ShaderNodeHueSaturation", {"Saturation": 0.62, "Value": 1.32, "Color": col}).outputs[0],
              n.mul(flat, n.step(mid, 0.38, 0.68), paint, 0.55))
    c = n.mix(c, (0.020, 0.018, 0.015), n.mul(n.step(n.noise(3.1, 5, off=seed + 9), 0.56, 0.74), n.step(fine, 0.36, 0.62), paint, 0.42))
    # Earth washed down and dried in runs on the upright plates, thickest low down.
    run = n.mul(n.step(n.noise(19.0, 4, (1, 1, 0.05), seed + 11), 0.50, 0.70), n.step(n.noise(2.6, 3, off=seed + 13), 0.40, 0.62), upright)
    c = n.mix(c, EARTH_PALE, n.mul(run, 0.38))
    # Hollows: a dark line of oil and earth round everything bolted or welded on.
    c = n.mix(c, EARTH_DARK, n.mul(hollow, n.m("MULTIPLY_ADD", fine, 0.6, 0.45), 0.85))
    c = n.mix(c, EARTH_PALE, n.mul(n.step(hollow, 0.12, 0.55), flat, n.step(fine, 0.42, 0.60), 0.55))   # dust drifts against them
    # Paint: rubbed pale first, then red primer, then steel. Boots do the same to the decks.
    worn = n.m("ADD", n.mul(edge, 0.40), n.mul(flat, n.step(n.noise(2.3, 3, off=seed + 17), 0.52, 0.72), 0.10))
    worn = n.mul(n.m("ADD", ragged, worn), paint)
    rub, prime, bare = n.step(worn, 0.64, 0.74), n.step(worn, 0.735, 0.765), n.step(worn, 0.79, 0.83)
    c = n.mix(c, n.gain(col, 1.65), n.mul(rub, 0.5))
    c = n.mix(c, n.mix(PRIMER, RUST_DARK, n.step(mid, 0.42, 0.58)), n.mul(prime, 0.88))
    c = n.mix(c, n.mix((0.080, 0.076, 0.072), RUST_DARK, n.step(n.noise(24.0, 3, off=seed + 19), 0.42, 0.56)), n.mul(bare, 0.92))
    # Scratches along the flanks: hedges, walls, other tanks.
    sc = n.mul(n.step(n.noise(30.0, 2, (1.0, 0.035, 1.6), seed + 23), 0.665, 0.70), n.step(n.noise(2.0, 2, off=seed + 25), 0.50, 0.62), upright, paint)
    c = n.mix(c, n.gain(col, 1.9), n.mul(sc, 0.55))
    # Rust weeping down from chips and seams.
    weep = n.mul(n.step(n.noise(34.0, 3, (1, 1, 0.045), seed + 27), 0.57, 0.72), n.step(n.noise(3.4, 3, off=seed + 29), 0.54, 0.68), upright, paint)
    c = n.mix(c, RUST, n.mul(weep, 0.55))
    # Bare fittings, tools and spare links rust; their corners stay bright.
    c = n.mix(c, n.mix(RUST_DARK, RUST, n.step(fine, 0.42, 0.62)), n.mul(steel, n.step(mid, 0.40, 0.62), 0.62))
    glint = n.mul(steel, edge, n.step(fine, 0.36, 0.55))
    c = n.mix(c, STEEL, n.mul(glint, 0.8))
    # Oil and petrol: the engine deck, behind the turret.
    oil = n.mul(n.step(n.noise(3.6, 4, off=seed + 31), 0.50, 0.60), flat)
    oil = n.mul(oil, 0.0) if gun else n.mul(oil, n.step(n.m("MULTIPLY", pos[1], -1.0), 0.5, 1.3), n.m("SUBTRACT", 1.0, soft))
    c = n.mix(c, (0.014, 0.012, 0.010), n.mul(oil, 0.72))
    # Cloth, wood and rubber only get dirty.
    c = n.mix(c, EARTH, n.mul(soft, n.step(n.noise(6.0, 5, off=seed + 33), 0.44, 0.68), 0.45))
    if gun:   # powder smoke round the muzzle
        lo = float(gun)
        soot = n.mul(n.step(pos[1], lo - 0.5, lo - 0.03), n.m("MULTIPLY_ADD", mid, 0.7, 0.45))
        c = n.mix(c, (0.016, 0.015, 0.014), n.mul(soot, 0.85))
    rough = n.m("ADD", orm[1], n.m("ADD", n.mul(n.m("SUBTRACT", fine, 0.5), 0.35), n.mul(hollow, 0.12)))
    for k, to in ((rub, 0.52), (prime, 0.86), (bare, 0.55), (glint, 0.34), (oil, 0.24)):
        rough = n.node("ShaderNodeMix", {0: k, 2: rough, 3: to}, data_type="FLOAT").outputs[0]
    metal = n.m("MAXIMUM", orm[2], n.m("MAXIMUM", n.mul(bare, 0.45), n.mul(glint, 0.95)))
    metal = n.mul(metal, n.m("SUBTRACT", 1.0, n.mul(oil, 0.8)))
    h = n.m("ADD", n.mul(prime, -0.35), n.mul(n.mul(fine, hollow), 1.2))
    return c, rough, metal, h, 0.0015


def wheel(n, tex, seed, radius):
    col, orm, soft, steel, paint = common(n, tex, seed)
    pos = n.node("ShaderNodeSeparateXYZ", {0: n.co}).outputs
    r = n.m("SQRT", n.m("ADD", n.mul(pos[1], pos[1]), n.mul(pos[2], pos[2])))
    mid, fine = n.noise(9.0, 5, off=seed), n.noise(44.0, 5, off=seed + 3)
    ragged = n.m("ADD", n.mul(mid, 0.45), n.mul(fine, 0.55))
    edge = edges(n, 0.010)
    hollow = n.m("SUBTRACT", 1.0, n.step(n.ao(0.13), 0.40, 0.92))
    c = n.gain(col, n.m("MULTIPLY_ADD", mid, 0.9, 0.52))
    c = n.mix(c, n.gain((0.040, 0.037, 0.033), n.m("MULTIPLY_ADD", mid, 0.9, 0.55)), n.mul(soft, 0.72))   # rubber, darker than the dust on it
    worn = n.mul(n.m("ADD", ragged, n.mul(edge, 0.34)), paint)
    prime, bare = n.step(worn, 0.68, 0.72), n.step(worn, 0.74, 0.79)
    c = n.mix(c, n.mix(PRIMER, RUST_DARK, n.step(mid, 0.40, 0.56)), n.mul(prime, 0.85))
    c = n.mix(c, STEEL, n.mul(bare, 0.75))
    # Earth packs into the dish and cracks off the high places.
    clod = n.m("ADD", n.mul(hollow, 0.75), n.mul(n.m("SUBTRACT", ragged, 0.5), 1.5))
    cake, damp = n.step(clod, 0.34, 0.46), n.step(clod, 0.52, 0.80)
    c = n.mix(c, n.mix(EARTH, EARTH_PALE, n.step(fine, 0.40, 0.64)), n.mul(cake, 0.88))
    c = n.mix(c, EARTH_DARK, n.mul(damp, 0.70))
    c = n.mix(c, n.mix(EARTH, EARTH_PALE, 0.45), n.mul(n.m("SUBTRACT", 1.0, cake), n.step(mid, 0.36, 0.66), 0.34))   # dust over all of it
    # The hub weeps grease.
    grease = n.mul(n.step(n.m("ADD", r, n.mul(n.m("SUBTRACT", mid, 0.5), radius * 0.5)), radius * 0.36, radius * 0.22), 0.8)
    c = n.mix(c, (0.016, 0.013, 0.010), n.mul(grease, 0.75))
    # Steel tyres and sprocket teeth are polished by the track.
    rim = n.mul(n.step(r, radius * 0.955, radius * 0.985), n.m("SUBTRACT", 1.0, soft), n.step(fine, 0.30, 0.50))
    c = n.mix(c, (0.20, 0.19, 0.175), n.mul(rim, 0.8))
    rough = orm[1]
    for k, to in ((cake, 0.97), (bare, 0.42), (grease, 0.32), (rim, 0.30)):
        rough = n.node("ShaderNodeMix", {0: k, 2: rough, 3: to}, data_type="FLOAT").outputs[0]
    metal = n.m("MAXIMUM", n.mul(n.m("MAXIMUM", orm[2], n.mul(bare, 0.9)), n.m("SUBTRACT", 1.0, cake)), n.mul(rim, 0.95))
    return c, rough, metal, n.m("ADD", n.mul(cake, fine, 2.2), n.mul(prime, -0.5)), 0.0035


def link(n, tex, seed, box):
    """Track shoe, +Z towards the wheels. box: lowest z, highest z of the pad, half width."""
    low, _high, half = box
    orm = rgb(n, tex["orm"].outputs[0])
    pos = n.node("ShaderNodeSeparateXYZ", {0: n.co}).outputs
    nz = n.node("ShaderNodeSeparateXYZ", {0: n.geo.outputs["Normal"]}).outputs[2]
    mid, fine = n.noise(12.0, 5, off=seed), n.noise(55.0, 5, off=seed + 3)
    hollow = n.m("SUBTRACT", 1.0, n.step(n.ao(0.045), 0.45, 0.92))
    c = n.mix((0.050, 0.040, 0.032), (0.125, 0.062, 0.030), n.step(n.m("ADD", n.mul(mid, 0.5), n.mul(fine, 0.5)), 0.42, 0.62))
    clod = n.m("ADD", hollow, n.m("SUBTRACT", mid, 0.5))
    cake = n.step(clod, 0.38, 0.62)
    c = n.mix(c, n.mix(EARTH, EARTH_PALE, n.step(fine, 0.38, 0.66)), n.mul(cake, 0.92))
    # Ground bright: the grousers underneath, the wheel path and the horn on top, every corner a little.
    road = n.step(pos[2], low * 0.62, low * 0.92)
    path = n.mul(n.step(nz, 0.5, 0.9), n.step(n.m("ABSOLUTE", pos[0]), half * 0.80, half * 0.62))
    polish = n.m("MAXIMUM", n.m("MAXIMUM", road, n.mul(path, 0.70)), n.mul(edges(n, 0.005), 0.65))
    polish = n.mul(polish, n.step(n.m("ADD", n.mul(fine, 0.6), n.mul(mid, 0.4)), 0.36, 0.52))
    c = n.mix(c, n.mix((0.115, 0.102, 0.090), (0.225, 0.212, 0.195), n.step(fine, 0.42, 0.62)), polish)
    rough = n.node("ShaderNodeMix", {0: polish, 2: 0.90, 3: 0.30}, data_type="FLOAT").outputs[0]
    metal = n.m("MAXIMUM", n.mul(orm[2], n.m("SUBTRACT", 1.0, cake), 0.5), n.mul(polish, 0.95))
    return c, rough, metal, n.mul(cake, fine, 2.0), 0.003


def weather(src, out, vid, draft):
    t0 = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(src, vid + ".glb"))
    obs = [o for o in bpy.data.objects if o.type == "MESH"]
    old, new = {}, {}
    for p in ("col", "nrm", "orm"):
        im = bpy.data.images.load(os.path.abspath(os.path.join(src, "%s_%s.webp" % (vid, p))))
        im.colorspace_settings.name = "sRGB" if p == "col" else "Non-Color"
        old[p] = im
        size = im.size[0] // (2 if draft else 1)
        k = im.copy()                      # what no triangle covers keeps the old pixels
        k.scale(size, size)
        k.pack()
        new[p] = k
    seed = float(sum(map(ord, vid)) % 40) + 50.0
    uses = []
    for ob in obs:
        name = ob.name.split(".")[0]
        co = [v.co for v in ob.data.vertices]
        mat = bpy.data.materials.new("war_" + name)
        n = N(mat)
        uv = n.node("ShaderNodeTexCoord").outputs["UV"]
        tex = {p: n.node("ShaderNodeTexImage", {"Vector": uv}, image=im) for p, im in old.items()}
        if name.startswith("Link"):
            body = [abs(c.x) for c in co]
            c, rough, metal, h, st = link(n, tex, seed, (min(v.z for v in co), max(v.z for v in co), max(body)))
        elif name.startswith(("Wheel", "FrontWheel", "Sprocket", "Idler", "Roller")):
            c, rough, metal, h, st = wheel(n, tex, seed, max((v.y ** 2 + v.z ** 2) ** 0.5 for v in co))
        else:
            c, rough, metal, h, st = armour(n, tex, seed, max(v.y for v in co) if name.startswith("Gun_") else None)
        orm = n.node("ShaderNodeCombineColor", {0: rgb(n, tex["orm"].outputs[0])[0], 1: n.node("ShaderNodeClamp", {0: rough}).outputs[0], 2: metal}).outputs[0]
        base = n.node("ShaderNodeNormalMap", {"Color": tex["nrm"].outputs[0]}).outputs[0]
        bump = n.node("ShaderNodeBump", {"Height": h, "Distance": st, "Strength": 1.0, "Normal": base}).outputs[0]
        end = n.node("ShaderNodeOutputMaterial")
        sh = {"col": n.node("ShaderNodeEmission", {0: c}).outputs[0], "orm": n.node("ShaderNodeEmission", {0: orm}).outputs[0],
              "nrm": n.node("ShaderNodeBsdfDiffuse", {"Normal": bump}).outputs[0]}
        to = {p: n.node("ShaderNodeTexImage", image=im) for p, im in new.items()}
        ob.data.materials.clear()
        ob.data.materials.append(mat)
        ob.data.polygons.foreach_set("material_index", [0] * len(ob.data.polygons))
        uses.append((n, sh, to, end))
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
    hull = next((o for o in obs if o.name.startswith("Hull")), None)
    for p, spp in (("col", 20), ("orm", 20), ("nrm", 10)):
        for n, sh, to, end in uses:
            n.nt.links.new(sh[p], end.inputs[0])
            n.nt.nodes.active = to[p]
        sc.cycles.samples = spp // 4 if draft else spp
        for ob in obs:
            for o in obs:
                o.hide_render = o is not ob and not (o is hull and ob.name.startswith("Turret"))
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.bake(type="NORMAL" if p == "nrm" else "EMIT")
    os.makedirs(out, exist_ok=True)
    for p, im in new.items():
        im.filepath_raw = os.path.abspath(os.path.join(out, "%s_%s.webp" % (vid, p)))
        im.file_format = "WEBP"
        im.save(quality=92)
    print("WAR %s %d px %.0fs" % (vid, new["col"].size[0], time.time() - t0), flush=True)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    for v in a[2:]:
        weather(a[0], a[1], v, os.environ.get("TANK_DRAFT") == "1")
