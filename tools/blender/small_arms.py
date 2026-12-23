"""The infantry weapons besides the Kar98k. The output's name picks which:

blender -b --factory-startup -P tools/blender/small_arms.py -- assets/models/weapons/mosin.glb

Reference sheets: docs/modelos/<id>.md. Game frame: right hand's grip at the origin, muzzle at -Z,
bore line at y = 0.02. Parts that move are objects of their own: Bolt, Mag (its origin in the
middle of the well) and Bipod (its origin at the hinge). Points the hands need are in
scripts/units/weapon_mesh.gd (HOLD) and must be kept in step with the shapes here.
"""
import math
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
from lib import box, loft, path_tube, section, tube  # noqa: E402

B = 0.02  # bore
M = {}


def materials():
    M["blued"] = lib.mat_metal("Blued", (0.045, 0.05, 0.06), 0.38)
    M["steel"] = lib.mat_metal("Bolt", (0.32, 0.32, 0.33), 0.3)
    M["worn"] = lib.mat_metal("Worn", (0.1, 0.1, 0.11), 0.45)
    M["leather"] = lib.mat_plain("Leather", (0.09, 0.05, 0.025), 0.6)
    M["black"] = lib.mat_plain("Slot", (0.02, 0.015, 0.01), 0.9)
    M["bakelite"] = lib.mat_plain("Bakelite", (0.06, 0.028, 0.018), 0.45)
    M["brass"] = lib.mat_metal("Brass", (0.55, 0.36, 0.12), 0.35)
    M["grey"] = lib.mat_plain("PaintGrey", (0.09, 0.1, 0.105), 0.7)
    M["green"] = lib.mat_plain("PaintGreen", (0.1, 0.125, 0.06), 0.7)


def wood(kind):
    if kind == "birch":
        img = lib.wood_image("birch_shellac", (0.44, 0.23, 0.09), (0.26, 0.11, 0.04), laminated=False, seed=17)
    else:
        img = lib.wood_image("walnut", (0.30, 0.17, 0.09), (0.16, 0.08, 0.04), laminated=False, seed=23)
    return lib.mat_textured("Wood", img, 0.5)


def ztube(p, z0, z1, r, mat, r1=None, y=B, x=0.0, seg=14):
    tube(p, (x, y, z0), (x, y, z1), r, mat, r1, seg=seg)


def stock(p, rings, mat, n=16):
    """rings: (z, top, bottom, half width, squareness)"""
    loft(p, [(z, section(0, t, b, hw, n, sq)) for z, t, b, hw, sq in rings], mat)


def band(p, z, w, top, bot, hw, mat):
    loft(p, [(z + w / 2, section(0, top, bot, hw, 16, 0.4)), (z - w / 2, section(0, top, bot, hw, 16, 0.4))], mat, False, False)


def guard(p, z0, z1, top, bot, mat):
    """Trigger guard between z0 (front) and z1 (back), and the trigger."""
    zm = (z0 + z1) / 2
    path_tube(p, [(0, top, z0), (0, bot + 0.004, z0 + 0.008), (0, bot, zm), (0, bot + 0.004, z1 - 0.008), (0, top, z1)], 0.0032, mat, seg=6)
    path_tube(p, [(0, top + 0.004, zm - 0.003), (0, top - 0.012, zm - 0.001), (0, bot + 0.008, zm - 0.007)], 0.0025, mat, seg=6)


def holes(p, z0, z1, nz, na, r, hole, y=B):
    """Round perforations of a barrel jacket."""
    for i in range(nz):
        z = z0 + (z1 - z0) * i / (nz - 1)
        for k in range(na):
            a = math.tau * (k + 0.5 * (i % 2)) / na
            c, s = math.cos(a), math.sin(a)
            tube(p, (c * (r - 0.002), y + s * (r - 0.002), z), (c * (r + 0.0005), y + s * (r + 0.0005), z), hole, M["black"], seg=8)


def slots(p, zs, length, angles, r, width, y=B):
    """Long cooling slots cut into a round jacket: dark strips lying on it."""
    for z in zs:
        for deg in angles:
            a = math.radians(deg)
            c, s = math.cos(a), math.sin(a)
            q = []
            for dz in (-length / 2, length / 2):
                for t in (-width / 2, width / 2):
                    q.append((c * (r + 0.0006) - s * t, y + s * (r + 0.0006) + c * t, z + dz))
            v = [p.bm.verts.new(lib.P(*x)) for x in q]
            p.face([v[0], v[1], v[3], v[2]], M["black"])


def sling(z0, y0, z1, y1, sag=0.022, x=-0.026):
    sl = lib.Part("sling")
    pts = []
    for k in range(9):
        t = k / 8.0
        pts.append((x, y0 + (y1 - y0) * t - sag * 4 * t * (1 - t), z0 + (z1 - z0) * t))
    lib.strap(sl, pts, 0.026, 0.003, M["leather"])
    sl.finish(60)


def bipod(z, y, length, spread, mat, feet=True):
    """Two legs from a hinge, standing. The game folds it back under the barrel."""
    bp = lib.Part("Bipod")
    for s in (-1, 1):
        a = (s * 0.012, y, z)
        b = (s * spread, y - length, z - 0.02)
        tube(bp, a, b, 0.0055, mat, 0.0045, seg=8)
        if feet:
            tube(bp, (b[0] - s * 0.004, b[1] + 0.004, b[2]), (b[0] + s * 0.014, b[1] - 0.004, b[2] + 0.004), 0.009, mat, seg=8)
    tube(bp, (-0.02, y, z), (0.02, y, z), 0.008, mat, seg=8)
    bp.finish(40, origin=(0, y, z))


# ------------------------------------------------------------------ rifles

def mosin(scope=False):
    w = wood("birch")
    st = lib.Part("stock")
    stock(st, [
        (0.348, 0.000, -0.118, 0.0205, 0.5), (0.30, 0.002, -0.110, 0.0215, 0.45), (0.22, 0.000, -0.092, 0.0215, 0.4),
        (0.15, -0.002, -0.070, 0.0195, 0.35), (0.10, 0.000, -0.050, 0.0175, 0.3), (0.05, 0.005, -0.041, 0.0178, 0.3),
        (0.01, 0.010, -0.038, 0.0200, 0.4), (-0.05, 0.012, -0.040, 0.0220, 0.5), (-0.13, 0.012, -0.038, 0.0220, 0.5),
        (-0.20, 0.012, -0.032, 0.0205, 0.45), (-0.30, 0.014, -0.027, 0.0185, 0.4), (-0.55, 0.016, -0.021, 0.0165, 0.4),
        (-0.765, 0.016, -0.015, 0.0142, 0.4)], w)
    loft(st, [(z, section(0, B + 0.018, B - 0.004, hw, 12, 0.2)) for z, hw in ((-0.315, 0.0138), (-0.55, 0.0138), (-0.745, 0.0128))], w)
    st.finish(40)
    m = lib.Part("metal")
    loft(m, [(0.3485, section(0, 0.002, -0.120, 0.0212, 16, 0.5)), (0.356, section(0, 0.002, -0.120, 0.0212, 16, 0.5))], M["worn"])
    box(m, (0, 0.004, 0.335), (0.026, 0.005, 0.036), M["worn"])
    for z in (0.225, -0.40):  # sling slots with their steel rims and leather collars
        y = -0.052 if z > 0 else -0.004
        box(m, (0, y, z), (0.046 if z > 0 else 0.038, 0.012, 0.030), M["black"])
        path_tube(m, [(-0.021, y, z), (-0.030, y - 0.018, z), (-0.026, y - 0.034, z)], 0.004, M["leather"], seg=6)
    ztube(m, 0.025, -0.02, 0.0155, M["blued"])
    ztube(m, -0.02, -0.115, 0.0148, M["blued"], y=B - 0.004)
    ztube(m, -0.115, -0.175, 0.0178, M["blued"], seg=8)  # the round receiver ring
    box(m, (0, B + 0.012, -0.018), (0.013, 0.010, 0.010), M["blued"])
    box(m, (0, 0.012, 0.05), (0.014, 0.006, 0.055), M["blued"])
    # The single-stack magazine in front of the guard, a wedge deeper at the front
    lib.prism(m, 0.0095, [(-0.030, -0.028), (-0.030, -0.118), (-0.064, -0.112), (-0.080, -0.078), (-0.066, -0.032)], M["blued"])
    guard(m, -0.030, 0.038, -0.040, -0.064, M["blued"])
    ztube(m, -0.175, -0.32, 0.0150, M["blued"], 0.0125, seg=16)
    ztube(m, -0.32, -0.77, 0.0122, M["blued"], 0.0100, seg=16)
    ztube(m, -0.77, -0.88, 0.0090, M["blued"], 0.0084, seg=16)
    ztube(m, -0.878, -0.881, 0.0042, M["black"], seg=10)
    box(m, (0, B + 0.016, -0.255), (0.019, 0.010, 0.085), M["blued"])
    box(m, (0, B + 0.024, -0.250), (0.015, 0.004, 0.080), M["blued"], rot_x=0.05)
    box(m, (0, B + 0.029, -0.215), (0.017, 0.008, 0.006), M["blued"])
    for z in (-0.375, -0.665):
        band(m, z, 0.013, B + 0.0195, -0.0265 if z > -0.5 else -0.0205, 0.0185 if z > -0.5 else 0.0165, M["blued"])
    loft(m, [(-0.755, section(0, B + 0.014, -0.016, 0.0150, 16, 0.4)), (-0.775, section(0, B + 0.012, -0.014, 0.0135, 16, 0.4))], M["blued"])
    ztube(m, -0.77, -0.845, 0.0030, M["worn"], y=-0.004, seg=8)
    ztube(m, -0.845, -0.858, 0.0045, M["worn"], y=-0.004, seg=8)
    box(m, (0, B + 0.012, -0.852), (0.011, 0.009, 0.026), M["blued"])
    ztube(m, -0.842, -0.864, 0.0085, M["blued"], y=B + 0.0245, seg=12)  # globe over the post
    ztube(m, -0.8415, -0.8645, 0.0066, M["black"], y=B + 0.0245, seg=12)
    if scope:
        x = -0.012
        ztube(m, 0.045, -0.115, 0.0125, M["blued"], y=B + 0.052, x=x, seg=16)
        ztube(m, 0.045, 0.065, 0.0150, M["blued"], y=B + 0.052, x=x, seg=16)
        ztube(m, -0.115, -0.140, 0.0150, M["blued"], y=B + 0.052, x=x, seg=16)
        tube(m, (x, B + 0.052, -0.04), (x, B + 0.075, -0.04), 0.0075, M["blued"], seg=10)
        tube(m, (x, B + 0.052, -0.04), (x - 0.024, B + 0.052, -0.04), 0.0075, M["blued"], seg=10)
        box(m, (-0.021, B + 0.022, -0.045), (0.008, 0.055, 0.075), M["blued"])
        for z in (-0.005, -0.085):
            band(m, z, 0.012, B + 0.067, B + 0.037, 0.0260, M["blued"])
    m.finish(35)
    bo = lib.Part("Bolt")
    ztube(bo, 0.030, -0.105, 0.0095, M["steel"], y=B + 0.003, seg=12)
    ztube(bo, 0.030, 0.062, 0.0118, M["steel"], y=B + 0.003, seg=12)
    ztube(bo, 0.062, 0.078, 0.0125, M["steel"], y=B + 0.003, seg=12)  # the cocking knob
    if scope:
        path_tube(bo, [(0.008, B + 0.004, -0.004), (0.034, B - 0.006, 0.000), (0.050, B - 0.042, 0.006)], 0.0050, M["steel"])
        tube(bo, (0.050, B - 0.042, 0.006), (0.052, B - 0.056, 0.008), 0.0095, M["steel"], seg=12)
    else:
        tube(bo, (0.008, B + 0.003, -0.004), (0.056, B + 0.003, -0.004), 0.0052, M["steel"], 0.0048, seg=10)
        tube(bo, (0.056, B + 0.003, -0.004), (0.070, B + 0.003, -0.004), 0.0095, M["steel"], seg=12)
    bo.finish(35)
    sling(0.225, -0.086, -0.40, -0.038)


def svt40():
    w = wood("birch")
    st = lib.Part("stock")
    stock(st, [
        (0.358, -0.002, -0.120, 0.0205, 0.5), (0.30, 0.001, -0.110, 0.0215, 0.45), (0.20, -0.001, -0.086, 0.0210, 0.4),
        (0.13, -0.002, -0.064, 0.0190, 0.35), (0.085, 0.001, -0.050, 0.0178, 0.3), (0.045, 0.005, -0.064, 0.0180, 0.3),
        (0.012, 0.010, -0.056, 0.0195, 0.4), (-0.03, 0.010, -0.042, 0.0220, 0.5), (-0.17, 0.010, -0.040, 0.0220, 0.5),
        (-0.30, 0.013, -0.032, 0.0200, 0.45), (-0.44, 0.014, -0.025, 0.0185, 0.4)], w)
    loft(st, [(z, section(0, B + 0.024, B - 0.004, hw, 12, 0.3)) for z, hw in ((-0.23, 0.0165), (-0.44, 0.0165))], w)
    st.finish(40)
    m = lib.Part("metal")
    loft(m, [(0.3585, section(0, 0.000, -0.122, 0.0212, 16, 0.5)), (0.366, section(0, 0.000, -0.122, 0.0212, 16, 0.5))], M["worn"])
    box(m, (0, B - 0.002, -0.085), (0.034, 0.034, 0.250), M["blued"])
    box(m, (0, B + 0.018, 0.01), (0.026, 0.010, 0.050), M["blued"])
    box(m, (0.0172, B + 0.006, -0.105), (0.0015, 0.014, 0.075), M["black"])
    guard(m, -0.030, 0.034, -0.042, -0.068, M["blued"])
    # steel handguard with its round vents, and the gas tube above
    loft(m, [(-0.44, section(0, B + 0.023, B - 0.022, 0.0178, 16, 0.35)), (-0.585, section(0, B + 0.021, B - 0.018, 0.0155, 16, 0.35))], M["worn"])
    for z in (-0.462, -0.488, -0.514, -0.540, -0.566):
        for s in (-1, 1):
            tube(m, (s * 0.012, B + 0.004, z), (s * 0.0178, B + 0.004, z), 0.0055, M["black"], seg=8)
    ztube(m, -0.585, -0.70, 0.0062, M["blued"], y=B + 0.017, seg=10)
    box(m, (0, B + 0.012, -0.695), (0.017, 0.026, 0.040), M["blued"])
    ztube(m, -0.20, -0.80, 0.0112, M["blued"], 0.0092, seg=16)
    ztube(m, -0.795, -0.866, 0.0135, M["blued"], 0.0145, seg=14)
    slots(m, (-0.812, -0.830, -0.848), 0.008, (0, 180, 25, 155), 0.0142, 0.014)
    ztube(m, -0.864, -0.867, 0.0048, M["black"], seg=10)
    box(m, (0, B + 0.028, -0.750), (0.012, 0.012, 0.024), M["blued"])
    ztube(m, -0.742, -0.760, 0.0080, M["blued"], y=B + 0.041, seg=12)
    ztube(m, -0.7415, -0.7605, 0.0062, M["black"], y=B + 0.041, seg=12)
    box(m, (0, B + 0.027, -0.235), (0.018, 0.009, 0.060), M["blued"])
    box(m, (0, B + 0.034, -0.212), (0.016, 0.008, 0.006), M["blued"])
    ztube(m, -0.44, -0.66, 0.0030, M["worn"], y=-0.010, seg=8)
    m.finish(35)
    bo = lib.Part("Bolt")
    box(bo, (0, B + 0.020, -0.085), (0.022, 0.011, 0.130), M["steel"])
    tube(bo, (0.010, B + 0.014, -0.055), (0.042, B + 0.014, -0.055), 0.0050, M["steel"], seg=10)
    bo.finish(35)
    mg = lib.Part("Mag")
    loft(mg, [(-0.066, section(0, -0.030, -0.096, 0.0105, 12, 0.8)), (-0.132, section(0, -0.030, -0.106, 0.0105, 12, 0.8))], M["blued"])
    box(mg, (0, -0.101, -0.099), (0.024, 0.005, 0.070), M["blued"], rot_x=0.15)
    mg.finish(35, origin=(0, -0.060, -0.10))
    sling(0.27, -0.085, -0.42, -0.034)


# ------------------------------------------------------------------ submachine guns

def mp40():
    m = lib.Part("metal")
    ztube(m, 0.050, -0.245, 0.0190, M["blued"], seg=16)
    ztube(m, 0.050, 0.062, 0.0175, M["worn"], seg=16)
    ztube(m, -0.245, -0.262, 0.0215, M["blued"], seg=16)  # barrel nut
    ztube(m, -0.262, -0.470, 0.0100, M["blued"], 0.0085, seg=14)
    ztube(m, -0.470, -0.500, 0.0115, M["blued"], seg=14)
    ztube(m, -0.499, -0.502, 0.0047, M["black"], seg=10)
    box(m, (0, B - 0.017, -0.400), (0.012, 0.018, 0.145), M["bakelite"])  # resting bar
    box(m, (0, B - 0.026, -0.462), (0.012, 0.016, 0.010), M["bakelite"])
    box(m, (0, B + 0.015, -0.482), (0.010, 0.012, 0.014), M["blued"])
    ztube(m, -0.475, -0.490, 0.0088, M["blued"], y=B + 0.026, seg=12)
    ztube(m, -0.4745, -0.4905, 0.0068, M["black"], y=B + 0.026, seg=12)
    box(m, (0, B + 0.023, -0.060), (0.016, 0.012, 0.020), M["blued"])
    box(m, (-0.0188, B + 0.004, -0.130), (0.002, 0.008, 0.130), M["black"])  # cocking slot, left side
    box(m, (0.0165, B + 0.008, -0.195), (0.006, 0.016, 0.050), M["black"])  # ejection port
    # magazine housing, held by the left hand
    loft(m, [(-0.176, section(0, 0.012, -0.066, 0.0165, 12, 0.8)), (-0.224, section(0, 0.012, -0.066, 0.0165, 12, 0.8))], M["blued"])
    for y in (-0.018, -0.034, -0.050):
        box(m, (0, y, -0.200), (0.0350, 0.003, 0.040), M["worn"])
    # bakelite lower and grip
    loft(m, [(0.056, section(0, 0.006, -0.026, 0.0150, 12, 0.6)), (-0.02, section(0, 0.006, -0.040, 0.0165, 12, 0.6)),
             (-0.170, section(0, 0.006, -0.026, 0.0160, 12, 0.6))], M["bakelite"])
    g = [(0.026, -0.022, -0.030), (0.034, -0.028, -0.060), (0.042, -0.020, -0.090), (0.052, -0.018, -0.118)]
    for i in range(len(g) - 1):  # raked pistol grip
        z0, _, y0 = g[i]
        z1, _, y1 = g[i + 1]
        lib.hull(m, [(sx * 0.0135, y0, z0 + dz) for sx in (-1, 1) for dz in (-0.021, 0.021)] +
                 [(sx * 0.0135, y1, z1 + dz) for sx in (-1, 1) for dz in (-0.021, 0.021)] +
                 [(sx * 0.0165, (y0 + y1) / 2, (z0 + z1) / 2) for sx in (-1, 1)], M["bakelite"])
    guard(m, -0.052, 0.012, -0.036, -0.066, M["blued"])
    # stock unfolded: two arms and the plate
    for s in (-1, 1):
        tube(m, (s * 0.0175, -0.012, 0.050), (s * 0.0145, -0.020, 0.318), 0.0048, M["blued"], seg=8)
    tube(m, (-0.022, -0.012, 0.050), (0.022, -0.012, 0.050), 0.0095, M["blued"], seg=12)
    lib.hull(m, [(sx * hx, y, z) for sx in (-1, 1) for hx, y, z in
                 ((0.010, 0.022, 0.318), (0.020, -0.010, 0.314), (0.021, -0.050, 0.314), (0.012, -0.098, 0.322),
                  (0.010, 0.022, 0.326), (0.020, -0.010, 0.322), (0.021, -0.050, 0.322), (0.012, -0.098, 0.330))], M["worn"])
    m.finish(35)
    bo = lib.Part("Bolt")
    tube(bo, (-0.014, B + 0.004, -0.150), (-0.044, B + 0.004, -0.150), 0.0045, M["steel"], seg=10)
    tube(bo, (-0.036, B + 0.004, -0.150), (-0.050, B + 0.004, -0.150), 0.0065, M["steel"], seg=10)
    bo.finish(35)
    mg = lib.Part("Mag")
    loft(mg, [(-0.184, section(0, -0.030, -0.245, 0.0115, 12, 0.8)), (-0.216, section(0, -0.030, -0.245, 0.0115, 12, 0.8))], M["blued"])
    box(mg, (0, -0.246, -0.200), (0.027, 0.006, 0.038), M["worn"])
    mg.finish(35, origin=(0, -0.066, -0.200))


def ppsh41():
    w = wood("birch")
    st = lib.Part("stock")
    stock(st, [
        (0.365, -0.004, -0.118, 0.0205, 0.5), (0.31, -0.002, -0.110, 0.0215, 0.45), (0.21, -0.004, -0.084, 0.0205, 0.4),
        (0.13, -0.004, -0.058, 0.0185, 0.35), (0.08, 0.000, -0.046, 0.0175, 0.3), (0.045, 0.002, -0.062, 0.0178, 0.3),
        (0.012, 0.004, -0.054, 0.0195, 0.4), (-0.02, 0.004, -0.040, 0.0215, 0.5), (-0.085, 0.004, -0.036, 0.0220, 0.6)], w)
    st.finish(40)
    m = lib.Part("metal")
    loft(m, [(0.3655, section(0, -0.002, -0.120, 0.0212, 16, 0.5)), (0.373, section(0, -0.002, -0.120, 0.0212, 16, 0.5))], M["worn"])
    # receiver cover: a rounded pressing, then the jacket
    loft(m, [(0.055, section(0, B + 0.012, -0.004, 0.0165, 16, 0.4)), (0.040, section(0, B + 0.022, -0.006, 0.0200, 16, 0.4)),
             (-0.205, section(0, B + 0.022, -0.006, 0.0200, 16, 0.4))], M["blued"])
    loft(m, [(-0.205, section(0, B + 0.020, B - 0.020, 0.0180, 16, 0.35)), (-0.445, section(0, B + 0.020, B - 0.020, 0.0180, 16, 0.35)),
             ], M["worn"])
    # slanted muzzle: the top runs further forward than the bottom
    lib.hull(m, [(sx * 0.0165, y, z) for sx in (-1, 1) for y, z in ((B + 0.0185, -0.444), (B - 0.018, -0.444), (B - 0.018, -0.448), (B + 0.0185, -0.473))], M["worn"])
    for z in (-0.232, -0.284, -0.336, -0.388):
        for s in (-1, 1):
            box(m, (s * 0.0174, B + 0.002, z), (0.002, 0.011, 0.036), M["black"])
        box(m, (0, B + 0.0194, z), (0.011, 0.002, 0.030), M["black"])
    ztube(m, -0.440, -0.468, 0.0078, M["blued"], y=B, seg=12)
    box(m, (0, B + 0.028, -0.425), (0.004, 0.016, 0.012), M["blued"])
    for s in (-1, 1):
        box(m, (s * 0.007, B + 0.028, -0.425), (0.002, 0.018, 0.016), M["blued"])
    box(m, (0, B + 0.027, -0.075), (0.016, 0.012, 0.022), M["blued"])
    box(m, (0.0192, B + 0.007, -0.075), (0.003, 0.009, 0.110), M["black"])
    box(m, (0, -0.020, -0.130), (0.036, 0.034, 0.075), M["blued"])
    guard(m, -0.052, 0.022, -0.036, -0.066, M["blued"])
    m.finish(35)
    bo = lib.Part("Bolt")
    tube(bo, (0.014, B + 0.007, -0.105), (0.040, B + 0.007, -0.105), 0.0048, M["steel"], seg=10)
    tube(bo, (0.036, B + 0.007, -0.105), (0.046, B + 0.007, -0.105), 0.0072, M["steel"], seg=10)
    bo.finish(35)
    mg = lib.Part("Mag")
    c = (0, -0.092, -0.132)
    tube(mg, (0, c[1], c[2] + 0.030), (0, c[1], c[2] - 0.030), 0.074, M["blued"], seg=24)
    tube(mg, (0, c[1], c[2] - 0.030), (0, c[1], c[2] - 0.034), 0.060, M["worn"], 0.056, seg=24)
    tube(mg, (0, c[1], c[2] - 0.034), (0, c[1], c[2] - 0.040), 0.014, M["worn"], seg=12)
    tube(mg, (0, c[1], c[2] + 0.030), (0, c[1], c[2] + 0.033), 0.066, M["worn"], 0.062, seg=24)
    box(mg, (0, -0.022, -0.132), (0.030, 0.020, 0.040), M["blued"])
    mg.finish(35, origin=(0, -0.092, -0.132))
    sling(0.30, -0.075, -0.24, -0.006, 0.03)


# ------------------------------------------------------------------ machine guns

def mg34():
    m = lib.Part("metal")
    # butt: bakelite, flaring to a fishtail
    loft(m, [(0.110, section(0, B + 0.018, B - 0.022, 0.0180, 14, 0.4)), (0.190, section(0, B + 0.018, B - 0.030, 0.0180, 14, 0.4)),
             (0.270, section(0, B + 0.018, -0.062, 0.0200, 14, 0.5)), (0.330, section(0, B + 0.012, -0.092, 0.0215, 14, 0.55))], M["bakelite"])
    ztube(m, 0.115, 0.060, 0.0205, M["blued"], seg=14)
    loft(m, [(0.062, section(0, B + 0.024, -0.016, 0.0230, 12, 0.75)), (-0.205, section(0, B + 0.024, -0.016, 0.0230, 12, 0.75))], M["blued"])
    box(m, (0, B + 0.030, -0.095), (0.048, 0.016, 0.170), M["blued"])  # feed cover
    box(m, (0, B + 0.039, -0.060), (0.020, 0.006, 0.060), M["worn"])
    box(m, (-0.030, B + 0.018, -0.105), (0.018, 0.018, 0.060), M["blued"])  # feed tray, left
    g = [(0.022, -0.018), (0.034, -0.052), (0.044, -0.082), (0.054, -0.112)]
    for (z0, y0), (z1, y1) in zip(g, g[1:]):
        lib.hull(m, [(sx * 0.0135, y0, z0 + dz) for sx in (-1, 1) for dz in (-0.021, 0.021)] +
                 [(sx * 0.0135, y1, z1 + dz) for sx in (-1, 1) for dz in (-0.021, 0.021)] +
                 [(sx * 0.0165, (y0 + y1) / 2, (z0 + z1) / 2) for sx in (-1, 1)], M["bakelite"])
    guard(m, -0.050, 0.010, -0.014, -0.052, M["blued"])
    ztube(m, -0.205, -0.235, 0.0265, M["blued"], seg=18)
    ztube(m, -0.235, -0.780, 0.0232, M["worn"], seg=18)
    holes(m, -0.262, -0.720, 12, 6, 0.0232, 0.0068)
    ztube(m, -0.780, -0.800, 0.0245, M["blued"], seg=18)
    ztube(m, -0.800, -0.850, 0.0225, M["blued"], 0.0150, seg=18)
    ztube(m, -0.850, -0.889, 0.0150, M["blued"], 0.0190, seg=18)
    ztube(m, -0.888, -0.891, 0.0100, M["black"], seg=12)
    box(m, (0, B + 0.034, -0.755), (0.005, 0.026, 0.010), M["blued"])
    box(m, (0, B + 0.036, -0.250), (0.014, 0.024, 0.010), M["blued"])
    path_tube(m, [(0.0, B + 0.022, -0.290), (0.020, B + 0.062, -0.290), (0.020, B + 0.062, -0.400), (0.0, B + 0.022, -0.400)], 0.0050, M["worn"], seg=6)
    m.finish(35)
    bo = lib.Part("Bolt")
    tube(bo, (0.020, B - 0.004, -0.120), (0.050, B - 0.004, -0.120), 0.0050, M["steel"], seg=10)
    tube(bo, (0.044, B + 0.010, -0.120), (0.044, B - 0.022, -0.120), 0.0065, M["steel"], seg=10)
    bo.finish(35)
    mg = lib.Part("Mag")
    c = (-0.082, B - 0.020, -0.105)
    tube(mg, (c[0], c[1], c[2] + 0.034), (c[0], c[1], c[2] - 0.034), 0.054, M["grey"], seg=20)
    tube(mg, (c[0], c[1], c[2] + 0.034), (c[0], c[1], c[2] + 0.037), 0.040, M["worn"], 0.036, seg=20)
    box(mg, (-0.050, B + 0.018, -0.105), (0.040, 0.012, 0.058), M["grey"])
    for k in range(4):  # the first rounds of the belt going in
        tube(mg, (-0.030 - k * 0.013, B + 0.027 - k * 0.002, -0.080), (-0.030 - k * 0.013, B + 0.027 - k * 0.002, -0.128), 0.0052, M["brass"], seg=8)
    mg.finish(35, origin=c)
    bipod(-0.740, B - 0.020, 0.270, 0.110, M["blued"])


def dp28():
    w = wood("birch")
    st = lib.Part("stock")
    stock(st, [(0.352, 0.006, -0.122, 0.0210, 0.5), (0.29, 0.008, -0.112, 0.0220, 0.45), (0.20, 0.004, -0.084, 0.0210, 0.4),
               (0.13, 0.000, -0.058, 0.0185, 0.35), (0.085, 0.002, -0.050, 0.0178, 0.3), (0.045, 0.004, -0.064, 0.0180, 0.3),
               (0.012, 0.004, -0.050, 0.0190, 0.4)], w)
    st.finish(40)
    m = lib.Part("metal")
    loft(m, [(0.3525, section(0, 0.008, -0.124, 0.0216, 16, 0.5)), (0.360, section(0, 0.008, -0.124, 0.0216, 16, 0.5))], M["worn"])
    loft(m, [(0.030, section(0, B + 0.018, -0.022, 0.0200, 12, 0.7)), (-0.030, section(0, B + 0.022, -0.030, 0.0230, 12, 0.7)),
             (-0.235, section(0, B + 0.022, -0.026, 0.0230, 12, 0.7))], M["blued"])
    guard(m, -0.045, 0.024, -0.026, -0.062, M["blued"])
    ztube(m, -0.235, -0.610, 0.0255, M["worn"], seg=18)
    slots(m, (-0.300, -0.420, -0.540), 0.085, (0, 55, 125, 180), 0.0255, 0.011)
    ztube(m, -0.610, -0.632, 0.0275, M["blued"], seg=18)
    ztube(m, -0.632, -0.830, 0.0115, M["blued"], 0.0105, seg=14)
    ztube(m, -0.830, -0.910, 0.0130, M["blued"], 0.0225, seg=16)
    ztube(m, -0.909, -0.912, 0.0185, M["black"], seg=14)
    ztube(m, -0.235, -0.560, 0.0095, M["blued"], y=B - 0.036, seg=12)
    box(m, (0, B - 0.020, -0.560), (0.018, 0.040, 0.030), M["blued"])
    box(m, (0, B + 0.036, -0.618), (0.005, 0.026, 0.010), M["blued"])
    for s in (-1, 1):
        box(m, (s * 0.009, B + 0.034, -0.618), (0.002, 0.024, 0.014), M["blued"])
    box(m, (0, B + 0.036, 0.004), (0.016, 0.026, 0.018), M["blued"])
    m.finish(35)
    bo = lib.Part("Bolt")
    tube(bo, (0.018, -0.006, -0.100), (0.048, -0.006, -0.100), 0.0055, M["steel"], 0.0070, seg=10)
    bo.finish(35)
    mg = lib.Part("Mag")
    c = (0, B + 0.040, -0.125)
    lib.lathe_y(mg, [(0.0, -0.014), (0.118, -0.014), (0.130, -0.006), (0.130, 0.006), (0.122, 0.014), (0.060, 0.019), (0.042, 0.024), (0.0, 0.024)], c, M["blued"], seg=32)
    lib.lathe_y(mg, [(0.0, 0.030), (0.018, 0.030), (0.020, 0.022)], c, M["worn"], seg=14)
    for k in range(12):  # pressed ribs
        a = math.tau * k / 12
        tube(mg, (math.cos(a) * 0.066, c[1] + 0.0185, c[2] + math.sin(a) * 0.066), (math.cos(a) * 0.116, c[1] + 0.0145, c[2] + math.sin(a) * 0.116), 0.0030, M["worn"], seg=6)
    mg.finish(35, origin=c)
    bipod(-0.620, B - 0.028, 0.265, 0.115, M["blued"])


# ------------------------------------------------------------------ anti-tank rifles

def pzb39():
    m = lib.Part("metal")
    loft(m, [(0.060, section(0, B + 0.026, -0.022, 0.0230, 12, 0.7)), (-0.175, section(0, B + 0.028, -0.026, 0.0260, 12, 0.7))], M["blued"])
    box(m, (0, B + 0.004, -0.070), (0.058, 0.044, 0.060), M["worn"])  # falling block
    for s in (-1, 1):
        box(m, (s * 0.050, -0.004, -0.115), (0.036, 0.066, 0.092), M["grey"])
        for k in range(5):
            tube(m, (s * 0.050, 0.028, -0.080 - k * 0.0170), (s * 0.050, 0.052, -0.080 - k * 0.0170), 0.0055, M["brass"], seg=8)
    g = [(0.016, -0.018), (0.026, -0.052), (0.036, -0.084), (0.046, -0.114)]
    for (z0, y0), (z1, y1) in zip(g, g[1:]):
        lib.hull(m, [(sx * 0.0135, y0, z0 + dz) for sx in (-1, 1) for dz in (-0.021, 0.021)] +
                 [(sx * 0.0135, y1, z1 + dz) for sx in (-1, 1) for dz in (-0.021, 0.021)] +
                 [(sx * 0.0165, (y0 + y1) / 2, (z0 + z1) / 2) for sx in (-1, 1)], M["bakelite"])
    guard(m, -0.052, 0.004, -0.020, -0.056, M["blued"])
    ztube(m, 0.060, 0.380, 0.0135, M["blued"], y=B - 0.004, seg=12)
    tube(m, (0, -0.030, 0.120), (0, -0.062, 0.380), 0.0070, M["blued"], seg=8)
    loft(m, [(0.375, section(0, B + 0.032, -0.100, 0.0240, 14, 0.5)), (0.420, section(0, B + 0.028, -0.096, 0.0250, 14, 0.5))], M["leather"])
    loft(m, [(0.180, section(0, B + 0.034, B - 0.006, 0.0200, 12, 0.4)), (0.300, section(0, B + 0.034, B - 0.006, 0.0200, 12, 0.4))], M["leather"])  # cheek pad
    ztube(m, -0.175, -0.300, 0.0190, M["blued"], 0.0150, seg=16)
    ztube(m, -0.300, -1.130, 0.0135, M["blued"], 0.0105, seg=14)
    ztube(m, -1.130, -1.200, 0.0190, M["blued"], seg=16)
    slots(m, (-1.150, -1.180), 0.010, (0, 90, 180, 270), 0.0190, 0.014)
    ztube(m, -1.199, -1.202, 0.0055, M["black"], seg=10)
    box(m, (0, B + 0.036, -0.150), (0.014, 0.014, 0.030), M["blued"])
    box(m, (0, B + 0.022, -1.090), (0.004, 0.022, 0.010), M["blued"])
    path_tube(m, [(0.0, B + 0.014, -0.330), (0.0, B + 0.056, -0.335), (0.0, B + 0.056, -0.445), (0.0, B + 0.013, -0.450)], 0.0060, M["bakelite"], seg=8)
    m.finish(35)
    bipod(-0.300, B - 0.016, 0.270, 0.115, M["blued"])


def ptrd41():
    w = wood("birch")
    m = lib.Part("metal")
    ztube(m, 0.070, -0.215, 0.0275, M["blued"], seg=18)
    box(m, (0.020, B + 0.014, -0.090), (0.018, 0.020, 0.120), M["black"])  # loading port
    lib.hull(m, [(sx * 0.0150, y, z) for sx in (-1, 1) for y, z in ((-0.004, 0.012), (-0.004, 0.056), (-0.112, 0.070), (-0.112, 0.030))], w)
    guard(m, -0.050, 0.010, -0.008, -0.050, M["blued"])
    ztube(m, 0.070, 0.440, 0.0200, M["worn"], y=B - 0.006, seg=14)
    ztube(m, 0.150, 0.360, 0.0225, M["blued"], y=B - 0.006, seg=14)
    lib.hull(m, [(sx * 0.0170, y, z) for sx in (-1, 1) for y, z in ((B + 0.046, 0.200), (B + 0.046, 0.310), (B + 0.004, 0.330), (B + 0.004, 0.180))], w)  # cheek piece
    lib.hull(m, [(sx * 0.0150, y, z) for sx in (-1, 1) for y, z in ((-0.010, 0.250), (-0.010, 0.310), (-0.085, 0.300), (-0.085, 0.262))], w)  # left hand's grip under the stock
    loft(m, [(0.440, section(0, B + 0.050, -0.090, 0.0290, 14, 0.5)), (0.500, section(0, B + 0.046, -0.086, 0.0300, 14, 0.5))], M["leather"])
    ztube(m, -0.215, -0.420, 0.0205, M["blued"], 0.0165, seg=16)
    ztube(m, -0.420, -1.400, 0.0160, M["blued"], 0.0130, seg=14)
    box(m, (0, B, -1.460), (0.062, 0.042, 0.120), M["blued"])
    for z in (-1.430, -1.465, -1.500):
        for s in (-1, 1):
            box(m, (s * 0.0312, B, z), (0.001, 0.030, 0.018), M["black"])
    ztube(m, -1.519, -1.522, 0.0080, M["black"], seg=12)
    box(m, (-0.030, B + 0.040, -0.160), (0.008, 0.050, 0.018), M["blued"])
    box(m, (-0.024, B + 0.032, -1.360), (0.008, 0.036, 0.012), M["blued"])
    path_tube(m, [(0.0, B + 0.016, -0.520), (0.0, B + 0.062, -0.525), (0.0, B + 0.062, -0.640), (0.0, B + 0.015, -0.645)], 0.0065, w, seg=8)
    ztube(m, -0.700, -0.735, 0.0215, M["blued"], seg=14)
    m.finish(35)
    bo = lib.Part("Bolt")
    ztube(bo, 0.060, -0.140, 0.0150, M["steel"], y=B + 0.004, seg=12)
    tube(bo, (0.018, B + 0.004, 0.030), (0.062, B - 0.022, 0.034), 0.0060, M["steel"], seg=10)
    tube(bo, (0.062, B - 0.022, 0.034), (0.070, B - 0.028, 0.035), 0.0115, M["steel"], seg=12)
    bo.finish(35)
    bipod(-0.718, B - 0.022, 0.290, 0.130, M["blued"])


# ------------------------------------------------------------------ pistols

def _pistol_grip(p, mat, y0, y1, rake, z0, depth, hw):
    """Raked grip from height y0 down to y1; rake = how far back the bottom sits."""
    lib.hull(p, [(sx * hw, y, z) for sx in (-1, 1) for y, z in ((y0, z0 - depth / 2), (y0, z0 + depth / 2), (y1, z0 + rake + depth / 2), (y1, z0 + rake - depth / 2))] +
             [(sx * (hw + 0.002), (y0 + y1) / 2, z0 + rake / 2) for sx in (-1, 1)], mat)


def p08():
    w = wood("walnut")
    m = lib.Part("metal")
    _pistol_grip(m, M["blued"], 0.006, -0.092, 0.046, 0.004, 0.042, 0.0115)
    _pistol_grip(m, w, -0.004, -0.086, 0.040, 0.006, 0.032, 0.0140)
    box(m, (0, 0.014, -0.020), (0.022, 0.020, 0.105), M["blued"])
    ztube(m, -0.060, -0.080, 0.0105, M["blued"], y=0.030, seg=14)
    ztube(m, -0.080, -0.146, 0.0075, M["blued"], 0.0065, y=0.030, seg=14)
    ztube(m, -0.1455, -0.1475, 0.0045, M["black"], y=0.030, seg=10)
    lib.hull(m, [(sx * 0.002, y, z) for sx in (-1, 1) for y, z in ((0.036, -0.122), (0.036, -0.145), (0.045, -0.142))], M["blued"])
    guard(m, -0.062, -0.014, 0.006, -0.020, M["blued"])
    m.finish(35)
    bo = lib.Part("Bolt")
    box(bo, (0, 0.030, -0.012), (0.018, 0.016, 0.075), M["worn"])
    tube(bo, (-0.019, 0.034, 0.022), (0.019, 0.034, 0.022), 0.0095, M["worn"], seg=14)
    box(bo, (0, 0.030, 0.036), (0.016, 0.014, 0.022), M["worn"])
    bo.finish(35)
    mg = lib.Part("Mag")
    _pistol_grip(mg, M["steel"], -0.010, -0.094, 0.040, 0.007, 0.026, 0.0085)
    tube(mg, (-0.012, -0.098, 0.050), (0.012, -0.098, 0.050), 0.0095, w, seg=12)
    mg.finish(35, origin=(0, -0.050, 0.028))


def tt33():
    m = lib.Part("metal")
    _pistol_grip(m, M["blued"], 0.006, -0.094, 0.018, 0.012, 0.044, 0.0120)
    _pistol_grip(m, M["bakelite"], -0.006, -0.086, 0.015, 0.014, 0.036, 0.0145)
    box(m, (0, 0.009, -0.055), (0.021, 0.016, 0.150), M["blued"])
    guard(m, -0.066, -0.012, 0.002, -0.024, M["blued"])
    lib.hull(m, [(sx * 0.003, y, z) for sx in (-1, 1) for y, z in ((0.020, 0.040), (0.040, 0.050), (0.036, 0.056), (0.014, 0.046))], M["blued"])
    ztube(m, -0.128, -0.137, 0.0070, M["steel"], y=0.030, seg=12)
    ztube(m, -0.1365, -0.1385, 0.0040, M["black"], y=0.030, seg=10)
    m.finish(35)
    bo = lib.Part("Bolt")
    loft(bo, [(0.042, section(0, 0.042, 0.017, 0.0118, 12, 0.6)), (-0.130, section(0, 0.042, 0.017, 0.0118, 12, 0.6))], M["blued"])
    for k in range(6):
        box(bo, (0, 0.030, 0.036 - k * 0.006), (0.0245, 0.018, 0.002), M["black"])
    box(bo, (0, 0.044, -0.122), (0.003, 0.006, 0.010), M["blued"])
    box(bo, (0, 0.044, 0.034), (0.012, 0.005, 0.007), M["blued"])
    bo.finish(35)
    mg = lib.Part("Mag")
    _pistol_grip(mg, M["steel"], -0.010, -0.098, 0.018, 0.012, 0.028, 0.0085)
    mg.finish(35, origin=(0, -0.050, 0.020))


# ------------------------------------------------------------------ light mortars (tube up the -Z axis)

def mortar(soviet):
    c = M["green"] if soviet else M["grey"]
    m = lib.Part("metal")
    ln = 0.60 if soviet else 0.465
    ztube(m, -0.030, -ln, 0.0300, c, 0.0285, y=0.0, seg=20)
    ztube(m, -ln, -ln - 0.012, 0.0320, M["worn"], y=0.0, seg=20)
    ztube(m, -ln - 0.0115, -ln - 0.0125, 0.0252, M["black"], y=0.0, seg=16)
    ztube(m, 0.005, -0.050, 0.0360, c, y=0.0, seg=20)
    if soviet:
        ztube(m, -0.050, -0.075, 0.0390, M["worn"], y=0.0, seg=20)
        lib.hull(m, [(x, y, z) for z in (0.010, 0.028) for x, y in ((-0.110, -0.040), (-0.070, 0.085), (0.070, 0.085), (0.110, -0.040), (0.050, -0.085), (-0.050, -0.085))], c)
        band(m, -0.390, 0.040, 0.040, -0.040, 0.0400, M["worn"])
        for s in (-1, 1):
            tube(m, (s * 0.030, -0.030, -0.390), (s * 0.150, -0.330, -0.130), 0.0085, c, seg=8)
            tube(m, (s * 0.034, 0.0, -0.400), (s * 0.034, 0.0, -0.260), 0.0100, M["worn"], seg=10)
        box(m, (-0.050, 0.030, -0.360), (0.030, 0.040, 0.050), M["blued"])
    else:
        lib.hull(m, [(sx * 0.155, sy * 0.105, z) for sx in (-1, 1) for sy in (-1, 1) for z in (0.012, 0.030)], c)
        for x in (-0.105, -0.035, 0.035, 0.105):
            box(m, (x, 0, 0.008), (0.010, 0.190, 0.010), c)
        tube(m, (0, -0.085, 0.010), (0, -0.038, -0.250), 0.0130, c, seg=12)
        tube(m, (-0.045, -0.075, -0.040), (0.045, -0.075, -0.040), 0.0085, M["worn"], seg=10)
        tube(m, (0.045, -0.075, -0.040), (0.053, -0.075, -0.040), 0.0270, M["worn"], seg=14)
        band(m, -0.250, 0.035, 0.038, -0.045, 0.0380, M["worn"])
        path_tube(m, [(0, 0.030, -0.300), (0, 0.070, -0.305), (0, 0.070, -0.395), (0, 0.030, -0.400)], 0.0075, M["bakelite"], seg=8)
    m.finish(35)


BUILD = {
    "mosin": mosin, "mosin_pu": lambda: mosin(True), "svt40": svt40, "mp40": mp40, "ppsh41": ppsh41,
    "mg34": mg34, "dp28": dp28, "pzb39": pzb39, "ptrd41": ptrd41, "p08": p08, "tt33": tt33,
    "legrw36": lambda: mortar(False), "rm40": lambda: mortar(True),
}

if __name__ == "__main__":
    outs = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["assets/models/weapons/%s.glb" % k for k in BUILD]
    for out in outs:
        lib.reset()
        materials()
        BUILD[os.path.splitext(os.path.basename(out))[0]]()
        os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
        lib.export(os.path.abspath(out))
