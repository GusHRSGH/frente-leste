"""The 45 mm turrets the T-26 and BT-7 shared: the cylindrical turret with its radio bustle
(T-26 obr. 1933, BT-7 obr. 1935) and the welded conical one (T-26 obr. 1939, BT-7 obr. 1937),
both with the 20-K gun and a coaxial DT. Used by t26.py and bt7.py."""
import math

import lib
import tank_lib as tl
from tank_lib import add


def turrets(m, tp, cyl_r, con_r, h, gun_len, tag_cyl, tag_con, bustle=0.45):
    """Builds Turret_<tag_cyl>, Turret_<tag_con>, Hatch_<tag>s and Gun_20k (shared by both turrets).
    tp: turret ring centre. Returns nothing; the number/commander positions go in vehicles.json."""

    def T(x, y, z):
        return (tp[0] + x, tp[1] + y, tp[2] + z)

    # --- cylindrical, riveted-and-welded, with the rear radio bustle
    c = lib.Part("Turret_" + tag_cyl)
    lib.lathe_y(c, [(0.0, 0.0), (cyl_r, 0.0), (cyl_r, h), (cyl_r - 0.03, h + 0.02), (0.0, h + 0.02)], T(0, 0, 0), m.paint, seg=48)
    lib.lathe_y(c, [(0.0, -0.01), (cyl_r + 0.03, -0.01), (cyl_r + 0.03, 0.04), (0.0, 0.04)], T(0, 0, 0), m.cast, seg=48)
    lib.hull(c, [T(sx * cyl_r * 0.72, y, z) for sx in (-1, 1) for y in (0.08, h - 0.04) for z in (cyl_r * 0.5, cyl_r + bustle)]
             + [T(sx * cyl_r * 0.6, h - 0.08, cyl_r + bustle + 0.03) for sx in (-1, 1)], m.paint)
    for s in (-1, 1):
        a = math.radians(55) * s
        p = T(math.sin(a) * cyl_r, h * 0.55, -math.cos(a) * cyl_r)
        lib.box(c, add(p, (math.sin(a) * 0.02, 0, -math.cos(a) * 0.02)), (0.12, 0.08, 0.12), m.paint)
        lib.lathe(c, [(0.0, 0.0), (0.05, 0.0), (0.05, s * 0.03), (0.0, s * 0.03)], T(s * cyl_r, h * 0.4, 0.15), m.paint, seg=10)
    for k in range(18):
        a = math.tau * k / 18
        tl.rivets(c, m, T(math.cos(a) * cyl_r, h - 0.05, math.sin(a) * cyl_r), T(math.cos(a) * cyl_r, h - 0.05, math.sin(a) * cyl_r),
                  1, 0.012, (math.cos(a), 0, math.sin(a)))
    lib.tube(c, T(-0.25, h, -0.13), T(-0.25, h + 0.04, -0.13), 0.085, m.cast, 0.075, seg=18)
    lib.box(c, T(-0.25, h + 0.06, -0.15), (0.1, 0.12, 0.14), m.paint)        # PT-1 periscope
    lib.box(c, T(-0.25, h + 0.09, -0.225), (0.08, 0.04, 0.01), m.glass)
    lib.box(c, T(0.12, h + 0.025, 0.12), (0.52, 0.01, 0.5), m.black)
    c.finish(30.0, origin=T(0, 0, 0), box_uv=0.6)
    hc = lib.Part("Hatch_" + tag_cyl)
    lib.box(hc, T(0.12, h + 0.04, 0.12), (0.5, 0.035, 0.48), m.paint)
    lib.tube(hc, T(-0.05, h + 0.03, -0.13), T(0.29, h + 0.03, -0.13), 0.02, m.steel, seg=8)
    hc.finish(30.0, origin=T(0.12, h + 0.03, -0.13), box_uv=0.6)

    # --- conical, welded, sloped 18 degrees, with a sloped bustle
    top = con_r - h * math.tan(math.radians(18))
    k = lib.Part("Turret_" + tag_con)
    # One plan all the way up: a round front whose sides run back as tangents into the bustle, leaning in 18 degrees.
    def plan(r, back):
        arc = [(math.sin(a) * r, -math.cos(a) * r) for a in [math.radians(-104 + 208 * q / 26) for q in range(27)]]
        return arc + [(r * 0.80, back * 0.62), (r * 0.66, back - 0.035), (r * 0.60, back), (-r * 0.60, back), (-r * 0.66, back - 0.035), (-r * 0.80, back * 0.62)]
    tl.shell(k, T(0, 0, 0), [(0.045, plan(con_r - 0.045 * math.tan(math.radians(18)), con_r + bustle)), (h, plan(top, top + bustle * 0.86))], m.paint)
    lib.lathe_y(k, [(0.0, -0.01), (con_r + 0.03, -0.01), (con_r + 0.03, 0.045), (0.0, 0.05)], T(0, 0, 0), m.cast, seg=48)
    rb, rt, bb, bt = con_r - 0.015, top, con_r + bustle, top + bustle * 0.86
    for s in (-1, 1):
        tl.seam(k, m, T(s * rb * 0.80, 0.05, bb * 0.62), T(s * rt * 0.80, h - 0.01, bt * 0.62), 0.009)
        tl.seam(k, m, T(s * rb * 0.60, 0.05, bb), T(s * rt * 0.60, h - 0.01, bt), 0.009)
        lib.path_tube(k, [T(s * 0.42, h, -0.1), T(s * 0.42, h + 0.05, -0.08), T(s * 0.42, h + 0.05, 0.0), T(s * 0.42, h, 0.02)], 0.012, m.steel, seg=8)
        # pistol-port plug on its chain, lifting eye at the back
        lib.tube(k, T(s * (con_r + top) * 0.46, h * 0.46, 0.22), T(s * ((con_r + top) * 0.46 + 0.035), h * 0.46 + 0.012, 0.22), 0.045, m.cast, 0.032, seg=14)
        lib.path_tube(k, [T(s * top * 0.5, h, bt - 0.12), T(s * top * 0.5, h + 0.045, bt - 0.10), T(s * top * 0.5, h + 0.045, bt - 0.04), T(s * top * 0.5, h, bt - 0.03)], 0.011, m.steel, seg=7)
    # The door in the back of the bustle that the gun comes out through, bolted all round, with the rear machine-gun ball
    lean = (bb - bt) / h
    q = lambda x, y, d: T(x, y, bb - y * lean + d)
    lib.hull(k, [q(sx * x, y, d) for sx in (-1, 1) for x, y in ((0.27, 0.11), (0.29, 0.14), (0.27, h - 0.09), (0.25, h - 0.07)) for d in (0.0, 0.016)], m.paint)
    for sx in (-1, 1):
        tl.rivets(k, m, q(sx * 0.255, 0.15, 0.016), q(sx * 0.24, h - 0.11, 0.016), 5, 0.011, (0, 0.2, 1))
    tl.rivets(k, m, q(-0.2, 0.13, 0.016), q(0.2, 0.13, 0.016), 5, 0.011, (0, 0.2, 1))
    lib.tube(k, q(0, h * 0.52, 0.0), q(0, h * 0.52, 0.06), 0.11, m.cast, 0.085, seg=20)
    lib.tube(k, q(0, h * 0.52, 0.04), q(0, h * 0.52, 0.10), 0.05, m.steel, 0.035, seg=14)
    lib.tube(k, q(0, h * 0.52, 0.08), q(0, h * 0.52, 0.42), 0.013, m.steel, seg=8)
    # roof: ventilator, the plate's bolts, a weld round its edge
    lib.lathe_y(k, [(0, 0), (0.10, 0), (0.105, 0.02), (0.07, 0.05), (0, 0.055)], T(0.0, h - 0.003, bt - 0.24), m.cast, seg=20)
    for q_ in range(14):
        a = math.radians(-100 + 200 * q_ / 13)
        lib.lathe_y(k, [(0, 0), (0.012, 0), (0.012, 0.008), (0, 0.01)], T(math.sin(a) * (top - 0.05), h, -math.cos(a) * (top - 0.05)), m.steel, seg=6)
    for s in (-1, 1):
        a = math.radians(55) * s
        r = (con_r + top) / 2
        p = T(math.sin(a) * r, h * 0.5, -math.cos(a) * r)
        lib.box(k, add(p, (math.sin(a) * 0.02, 0, -math.cos(a) * 0.02)), (0.12, 0.08, 0.12), m.paint)
    lib.tube(k, T(-0.25, h, -0.13), T(-0.25, h + 0.04, -0.13), 0.085, m.cast, 0.075, seg=18)
    lib.box(k, T(-0.25, h + 0.06, -0.12), (0.1, 0.12, 0.14), m.paint)
    lib.box(k, T(-0.25, h + 0.09, -0.195), (0.08, 0.04, 0.01), m.glass)
    lib.tube(k, T(0.25, h, -0.18), T(0.25, h + 0.06, -0.18), 0.07, m.paint, 0.05, seg=12)
    lib.box(k, T(0.0, h + 0.004, 0.1), (0.5, 0.01, 0.46), m.black)
    k.finish(30.0, origin=T(0, 0, 0), box_uv=0.6)
    hk = lib.Part("Hatch_" + tag_con)
    lib.box(hk, T(0.0, h + 0.02, 0.1), (0.48, 0.035, 0.44), m.paint)
    lib.tube(hk, T(-0.17, h + 0.01, -0.12), T(0.17, h + 0.01, -0.12), 0.02, m.steel, seg=8)
    hk.finish(30.0, origin=T(0.0, h + 0.01, -0.12), box_uv=0.6)

    # --- 20-K 45 mm with the coaxial DT on its right, in a curved shield
    front = min(cyl_r, con_r)
    gp = T(0.0, h * 0.5, -front + 0.12)

    def gl(x, y, z):
        return (gp[0] + x, gp[1] + y, gp[2] + z)

    g = lib.Part("Gun_20k")
    lib.lathe(g, [(0.0, -0.28), (0.2, -0.28), (0.22, -0.25), (0.22, 0.25), (0.2, 0.28), (0.0, 0.28)], gp, m.cast, seg=16)
    lib.loft(g, [(gp[2] + z, lib.section(gp[0], gp[1] + b, gp[1] - b, w, n=24, sq=0.7)) for z, b, w in ((-0.08, 0.185, 0.31), (-0.18, 0.18, 0.3), (-0.215, 0.14, 0.25))], m.cast)
    lib.tube(g, gl(0, 0, -0.2), gl(0, 0, -0.5), 0.075, m.cast, 0.06, seg=20)
    lib.tube(g, gl(0, 0, -0.5), gl(0, 0, -gun_len), 0.036, m.paint, 0.032, seg=12, caps=False)
    lib.tube(g, gl(0, 0, -gun_len + 0.01), gl(0, 0, -gun_len - 0.005), 0.022, m.black, seg=10)
    lib.tube(g, gl(0.17, 0, -0.2), gl(0.17, 0, -0.33), 0.03, m.steel, seg=8)
    lib.tube(g, gl(0.17, 0, -0.32), gl(0.17, 0, -0.335), 0.012, m.black, seg=8)
    lib.box(g, gl(-0.16, 0.05, -0.205), (0.05, 0.05, 0.02), m.black)
    for sx in (-1, 1):   # bolts of the shield, sight tube
        tl.rivets(g, m, gl(sx * 0.225, 0.10, -0.214), gl(sx * 0.225, -0.10, -0.214), 3, 0.012, (0, 0, -1))
    for sy in (-1, 1):
        tl.rivets(g, m, gl(-0.12, sy * 0.115, -0.214), gl(0.12, sy * 0.115, -0.214), 3, 0.012, (0, 0, -1))
    lib.tube(g, gl(0, 0, -0.49), gl(0, 0, -0.53), 0.052, m.paint, 0.050, seg=18)
    g.finish(30.0, origin=gp, box_uv=0.6)
