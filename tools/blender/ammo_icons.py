"""Cartridges, clips, magazines and bombs for the inventory, turned to their real measures:

blender -b --factory-startup -P tools/blender/ammo_icons.py [-- item ...]      -> assets/ui/items/<item>.webp

Sizes in millimetres. 7.62x54R: 77 long, rimmed. 7.92x57: 80.5, rimless. 7.92x94 (Pz.B. 39): 118.
14.5x114: 156. 5 cm Wgr.36: 220 long; 8 cm Wgr.34: 329, both drops with a finned tail.
"""
import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(HERE)
import lib  # noqa: E402
import small_arms as A  # noqa: E402

ITEMS = os.path.join(HERE, "../../assets/ui/items/")


def turned(p, rings, at=(0, 0, 0), seg=28):
    """rings: (height mm, diameter mm, material of the piece above it)"""
    x, y, z = at
    for (h0, d0, mat), (h1, d1, _) in zip(rings, rings[1:]):
        lib.tube(p, (x, y + h0 / 1000, z), (x, y + max(h1, h0 + 0.05) / 1000, z), d0 / 2000, A.M[mat], d1 / 2000, seg=seg)


def ogive(rings, h0, h1, d, mat, n=7):
    for k in range(n + 1):
        t = k / n
        rings.append((h0 + (h1 - h0) * t, max(0.6, d * math.sqrt(1 - t ** 1.9)), mat))


CASES = {  # rim, base, shoulder at, shoulder, neck at, neck, case end, bullet, overall
    "762": (14.5, 12.4, 38, 11.6, 43, 8.5, 53.7, 7.9, 77.1), "792": (11.9, 11.9, 46, 10.9, 49, 9.1, 57, 8.2, 80.5),
    "792at": (20.9, 20.9, 70, 18.5, 82, 9.1, 94.6, 8.2, 118), "145": (26.9, 26.9, 88, 25.5, 93, 16.4, 114, 14.9, 155.8)}


def cartridge(p, kind, at=(0, 0, 0)):
    rim, base, sh, sd, nk, nd, end, bul, tot = CASES[kind]
    r = [(0, rim, "brass"), (1.5, rim, "brass"), (1.6, base * (1.0 if rim > base else 0.88), "brass"), (3.4, base, "brass"), (sh, sd, "brass"), (nk, nd, "brass"), (end, nd, "copper"), (end + 0.01, bul, "copper"), (end + (tot - end) * 0.25, bul, "copper")]
    ogive(r, end + (tot - end) * 0.25, tot, bul, "copper")
    turned(p, r, at)


def clip(p, kind):
    rim = CASES[kind][0]
    for i in range(5):
        cartridge(p, kind, ((i - 2) * (rim + 0.3) / 1000, 0, 0))
    w = (rim + 0.3) * 5 / 1000
    lib.box(p, (0, 0.004, -0.0085), (w, 0.011, 0.0012), A.M["worn"])
    lib.box(p, (0, 0.0005, 0.0), (w, 0.0012, 0.017), A.M["worn"])


def bomb(p, d, total, body, mat, x=0.0):
    r = [(0, 20 * d / 50, "worn"), (total - body, 22 * d / 50, "worn")]
    turned(p, r, (x, 0, 0))
    b0 = total - body
    prof = [(b0, d * 0.42, mat), (b0 + body * 0.30, d * 0.86, mat), (b0 + body * 0.48, d, mat), (b0 + body * 0.56, d, mat), (b0 + body * 0.78, d * 0.72, mat), (b0 + body * 0.86, d * 0.50, "worn"), (b0 + body * 0.97, d * 0.34, "worn"), (total, d * 0.16, "worn")]
    turned(p, prof, (x, 0, 0), 36)
    for k in range(6):  # the tail fins
        a = math.tau * k / 6
        c, s = math.cos(a), math.sin(a)
        q = [(0.0, 0.0), (d * 0.49, 0.0), (d * 0.49, (total - body) * 0.62), (d * 0.22, total - body)]
        lib.hull(p, [(x + (c * r_ - s * t) / 1000, h / 1000, (s * r_ + c * t) / 1000) for r_, h in q for t in (-0.6, 0.6)], A.M["worn"])


def magazine(gun):
    """The magazine off the gun itself, standing upright."""
    def make(p):
        A.BUILD[gun]()
        for o in list(bpy.data.objects):
            if not o.name.startswith("Mag"):
                bpy.data.objects.remove(o)
    return make


def tellermine(p):  # T.Mi.35: 318 mm across, 76 high, a pressure plate and a carrying handle
    turned(p, [(0, 290, "grey"), (8, 318, "grey"), (48, 318, "grey"), (60, 296, "grey"), (61, 200, "worn"), (70, 200, "grey"), (76, 180, "grey"), (77, 46, "worn"), (84, 40, "worn"), (85, 1, "worn")], seg=48)
    lib.path_tube(p, [(-0.05, 0.030, 0.158), (-0.045, 0.030, 0.200), (0.045, 0.030, 0.200), (0.05, 0.030, 0.158)], 0.005, A.M["worn"])


def tm35(p):  # a sheet-steel box with a lid that is pressed down
    lib.box(p, (0, 0.045, 0), (0.255, 0.090, 0.225), A.M["green"])
    lib.box(p, (0, 0.101, 0), (0.262, 0.022, 0.232), A.M["green"])
    for x in (-0.07, 0.07):
        lib.box(p, (x, 0.113, 0), (0.012, 0.004, 0.232), A.M["worn"])
    lib.path_tube(p, [(-0.04, 0.060, 0.113), (-0.036, 0.060, 0.140), (0.036, 0.060, 0.140), (0.04, 0.060, 0.113)], 0.004, A.M["worn"])


def smine(p):  # S.Mi.35: 102 mm across, 127 high, the three prongs of its igniter on top
    turned(p, [(0, 100, "grey"), (4, 102, "grey"), (120, 102, "grey"), (127, 96, "grey"), (127.1, 28, "worn"), (150, 24, "worn"), (150.1, 13, "worn"), (188, 12, "worn"), (189, 1, "worn")], seg=36)
    for k in range(3):
        a = math.tau * k / 3 + 0.4
        lib.tube(p, (0, 0.186, 0), (math.cos(a) * 0.016, 0.212, math.sin(a) * 0.016), 0.0016, A.M["worn"], seg=6)


def pomz(p):  # a cast sleeve in six rows of squares on a wooden stake
    A.M["stake"] = lib.mat_plain("Stake", (0.33, 0.23, 0.12), 0.8)
    turned(p, [(-210, 4, "stake"), (-170, 28, "stake"), (0, 30, "stake")])
    for r in range(6):
        for k in range(8):
            a = math.tau * k / 8
            c, s = math.cos(a), math.sin(a)
            q = [(23, -9.5), (30, -8.5), (30, 8.5), (23, 9.5)]
            lib.hull(p, [((c * u - s * t) / 1000, (r * 21 + h) / 1000, (s * u + c * t) / 1000) for u, t in q for h in (1, 19)], A.M["green"])
    turned(p, [(0, 48, "worn"), (127, 48, "green"), (128, 20, "worn"), (165, 16, "worn"), (166, 1, "worn")])


ICONS = {
    "mine_at_de": (tellermine, 20), "mine_at_su": (tm35, 32), "mine_ap_de": (smine, 0), "mine_ap_su": (pomz, 0),
    "clip_762": (lambda p: clip(p, "762"), 18), "clip_792": (lambda p: clip(p, "792"), 18),
    "round_145": (lambda p: cartridge(p, "145"), 0), "round_792at": (lambda p: cartridge(p, "792at"), 0),
    "shell_50": (lambda p: [bomb(p, 50, 220, 150, "shell", (i - 1) * 0.062) for i in range(3)], 12),
    "shell_81": (lambda p: [bomb(p, 81, 329, 225, "shell", (i - 0.5) * 0.098) for i in range(2)], 12),
    "mag_svt": (magazine("svt40"), 62), "mag_g43": (magazine("g43"), 62), "mag_stg44": (magazine("stg44"), 74), "mag_pps43": (magazine("pps43"), 74),
    "mag_ppsh": (magazine("ppsh41"), -28), "rocket_pf60": (lambda p: A.panzerfaust(tube=False), 90),
}


def shoot(name, turn):
    sc = bpy.context.scene
    obs = [o for o in sc.objects if o.type == "MESH"]
    import mathutils
    rot = mathutils.Matrix.Rotation(math.radians(turn), 4, "Z")
    for o in obs:
        o.matrix_world = rot @ o.matrix_world
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ v.co for o in obs for v in o.data.vertices]
    lo = [min(q[i] for q in pts) for i in range(3)]
    hi = [max(q[i] for q in pts) for i in range(3)]
    mid = mathutils.Vector([(a + b) / 2 for a, b in zip(lo, hi)])
    span = max(hi[0] - lo[0], hi[2] - lo[2]) * 1.2
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = span
    up = 0.62 if name in ("mine_at_de", "mine_at_su") else 0.16
    d = mathutils.Vector((0, -math.cos(up), math.sin(up)))
    cam.location = mid + d * 2
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    for e, rx, rz in ((3.2, 48, -38), (1.2, 70, 60), (0.8, 110, 170)):
        l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        l.data.energy = e
        l.rotation_euler = (math.radians(rx), 0, math.radians(rz))
        sc.collection.objects.link(l)
    wd = bpy.data.worlds.new("w")
    wd.use_nodes = True
    wd.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.45, 0.50, 1)
    sc.world = wd
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = 512
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    out = os.path.abspath(os.path.join(ITEMS, name + ".png"))
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print("ICON", out)


if __name__ == "__main__":
    for k in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ICONS):
        lib.reset()
        A.materials()
        A.M["copper"] = lib.mat_metal("Copper", (0.50, 0.24, 0.11), 0.35)
        A.M["shell"] = lib.mat_plain("Shell", (0.13, 0.055, 0.038), 0.55)
        make, turn = ICONS[k]
        p = lib.Part("round")
        make(p)
        if k[:3] in ("cli", "rou", "she", "min"):
            p.finish(40)
        shoot(k, turn)
