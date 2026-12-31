"""IS-2 obr. 1944: hull and turret by hand from the real dimensions. Called by confs.py; game axes, metres, front at -z."""
import math


def curve(pts, n):
    """n points on a closed Catmull-Rom curve through pts, evenly spread."""
    m = len(pts)
    raw = []
    for i in range(m):
        a, b, c, d = pts[i - 1], pts[i], pts[(i + 1) % m], pts[(i + 2) % m]
        for k in range(16):
            t = k / 16
            raw.append(tuple(0.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t * t + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t ** 3) for j in (0, 1)))
    cum = [0.0]
    for p, q in zip(raw, raw[1:] + raw[:1]):
        cum.append(cum[-1] + math.dist(p, q))
    out, i = [], 0
    for k in range(n):
        s = cum[-1] * k / n
        while cum[i + 1] < s:
            i += 1
        f = (s - cum[i]) / max(1e-9, cum[i + 1] - cum[i])
        p, q = raw[i], raw[(i + 1) % len(raw)]
        out.append((p[0] + (q[0] - p[0]) * f, p[1] + (q[1] - p[1]) * f))
    return out


def build(G, out, M, part, add, cutfaces, tub):
    l, tl = G["lib"], G["tl"]
    H = out["Hull"]
    pa, c, st = M.paint, M.cast, M.steel
    p = part(G)
    tub(G, p, M)
    F, D = 1.13, 1.60           # track guards, roof
    two = lambda x, y, z: [(s * x, y, z) for s in (-1, 1)]
    # ---- hull. Lower nose, the straight glacis with its cheeks, the fighting compartment over the tracks, the engine deck
    l.hull(p, two(.80, 1.00, -3.10) + two(.80, .92, -3.13) + two(.80, .55, -2.86) + two(.80, .45, -2.55) + two(.80, .45, -1.9) + two(.80, 1.05, -1.9), c)
    l.hull(p, two(.80, 1.00, -3.10) + two(.50, D, -2.02) + two(.86, F - .02, -2.62) + two(1.40, F - .02, -1.42) + two(1.06, D, -1.18) + two(1.40, F - .02, .66) + two(1.06, D, .66) + two(.80, .95, .66), c)
    l.hull(p, two(1.24, F - .02, .60) + two(1.00, D - .01, .60) + two(1.00, D - .06, 2.26) + two(1.24, F - .02, 2.42), pa)
    l.hull(p, two(1.00, D - .06, 2.22) + two(1.12, F - .02, 2.40) + two(1.02, 1.06, 3.00) + two(.80, 1.00, 3.02) + two(.80, 1.0, 2.2), pa)   # upper rear plate
    l.hull(p, two(.80, 1.06, 3.01) + two(.80, .80, 3.10) + two(.80, .52, 2.86) + two(.80, .45, 2.4) + two(.80, 1.0, 2.3), pa)
    for s in (-1, 1):
        for a, b in (((.80, 1.0, -3.10), (.50, D, -2.02)), ((.50, D, -2.02), (1.06, D, -1.18)), ((.86, F, -2.62), (.50, D, -2.02)), ((1.40, F, -1.42), (1.06, D, -1.18)), ((1.0, D - .06, 2.24), (1.02, 1.06, 3.0))):
            tl.seam(p, M, (s * a[0], a[1], a[2]), (s * b[0], b[1], b[2]), .013)
    tl.seam(p, M, (-.80, .965, -3.125), (.80, .965, -3.125), .014)
    l.lathe_y(p, [(0, -.04), (1.03, -.04), (1.03, .035), (.99, .065), (0, .065)], (0, D, -.42), c, seg=56)    # turret race with its splash ring
    g = lambda x, y: (x, y, -3.10 + (y - 1.0) / .60 * 1.08)     # a point on the glacis
    n = (0, .874, -.486)
    on = lambda q, d: tuple(q[i] + n[i] * d for i in range(3))
    # driver's plug: thick cast block with its slit, middle of the glacis
    q = [(sx * .21, y) for sx in (-1, 1) for y in (1.36, 1.52)]
    l.hull(p, [on(g(x, y), .0) for x, y in q] + [on(g(x * .82, 1.44 + (y - 1.44) * .72), .075) for x, y in q], c)
    l.hull(p, [on(g(x, y), d) for x in (-.105, .105) for y in (1.452, 1.468) for d in (.06, .079)], M.black)
    for s in (-1, 1):
        l.tube(p, on(g(s * .27, 1.40), .0), on(g(s * .27, 1.40), .03), .022, st, seg=8)
        # tow hooks with their shackles, headlight and horn
        l.hull(p, [(s * x, y, z) for x in (.50, .56) for y, z in ((.96, -3.08), (.80, -3.06), (.82, -3.24), (.90, -3.27), (.95, -3.22))], c)
        l.path_tube(p, [(s * .43, .90, -3.20), (s * .43, .76, -3.27), (s * .53, .70, -3.29), (s * .63, .76, -3.27), (s * .63, .90, -3.20)], .022, st, seg=8)
        l.hull(p, [(s * x, y, z) for x in (.50, .56) for y, z in ((.98, 3.02), (.80, 3.06), (.82, 3.22), (.92, 3.24))], c)
    # spare shoes across the lower glacis, each held by its bar
    for k in range(5):
        x = -.52 + k * .26
        q = lambda u, v, d: on(g(x + u, 1.17 + v), d)
        l.hull(p, [q(u, v, d) for u in (-.105, .105) for v in (-.062, .062) for d in (.004, .034)], M.track)
        for v in (-.036, .036):
            l.hull(p, [q(u, v + w, d) for u in (-.10, .10) for w, d in ((-.010, .03), (.010, .03), (0, .055))], M.track)
        l.hull(p, [q(u, v, d) for u, v, d in ((-.02, -.03, .03), (.02, -.03, .03), (-.02, .03, .03), (.02, .03, .03), (-.012, -.01, .11), (.012, -.01, .11), (-.012, .01, .11), (.012, .01, .11))], M.track)
    l.tube(p, on(g(-.68, 1.17), .062), on(g(.68, 1.17), .062), .011, st, seg=6)
    # ---- track guards the whole length, brackets, boxes, drums
    for s in (-1, 1):
        tl.fender(p, M, s, .84, 1.545, F, -2.72, 2.62, front=.50, rear=.34, step=.92)
        l.box(p, (s * 1.34, F + .105, -2.18), (.30, .19, .74), pa)
        l.box(p, (s * 1.34, F + .205, -2.18), (.32, .018, .76), pa)
        for z in (-2.42, -1.94):
            l.box(p, (s * 1.495, F + .15, z), (.016, .09, .04), st)
        for z in (1.03, 1.98) if s < 0 else (-.15 + 1.18, 1.98):      # fuel drums, canted against the hull
            y, x, r = F + .235, s * 1.315, .205
            prof = [(0, -.38), (r * .90, -.38), (r * .92, -.40), (r, -.40), (r, -.375), (r * .985, -.36), (r * .985, -.15), (r * 1.03, -.14), (r * 1.03, -.12), (r * .985, -.11),
                    (r * .985, .11), (r * 1.03, .12), (r * 1.03, .14), (r * .985, .15), (r * .985, .36), (r, .375), (r, .40), (r * .92, .40), (r * .90, .38), (0, .38)]
            sec = [(z + dz, [(x + math.cos(math.tau * k / 20) * rr, y + math.sin(math.tau * k / 20) * rr) for k in range(20)]) for rr, dz in prof[1:-1]]
            l.loft(p, sec, pa)
            for dz in (-.25, .25):
                l.path_tube(p, [(x + math.cos(a) * (r + .012), y + math.sin(a) * (r + .012), z + dz) for a in [math.tau * k / 14 for k in range(15)]], .010, st, seg=5)
                l.hull(p, [(s * 1.10, F, z + dz + e) for e in (-.02, .02)] + [(s * 1.52, F, z + dz + e) for e in (-.02, .02)] + [(s * 1.12, F + .12, z + dz + e) for e in (-.02, .02)] + [(s * 1.51, F + .09, z + dz + e) for e in (-.02, .02)], pa)
            l.tube(p, (x, y + r, z), (x, y + r + .03, z), .035, st, seg=10)
        # rails for the riders on the sloping sides
        for z in (-.95, .02):
            q = lambda t, d: (s * (1.40 - .34 * t + d * .81), F + .47 * t + d * .58, z)
            zz = (-.24, .24)
            l.path_tube(p, [(q(.62, 0)[0], q(.62, 0)[1], z + zz[0]), (q(.62, .07)[0], q(.62, .07)[1], z + zz[0]), (q(.62, .07)[0], q(.62, .07)[1], z + zz[1]), (q(.62, 0)[0], q(.62, 0)[1], z + zz[1])], .013, st, seg=7)
    tl.tow_cable(p, M, (-1.31, 1.27, -1.25), (-1.31, 1.27, .42), .017)
    l.box(p, (1.375, 1.27, -.42), (.022, .11, 1.12), M.wood)      # two-man saw in its cover
    tl.headlight(p, M, (.98, F + .20, -2.72), .085, .15)
    l.lathe(p, [(0, -.04), (.05, -.04), (.07, .0), (.05, .04), (0, .04)], (-.98, F + .16, -2.66), st, seg=16)
    # ---- roof: driver's two periscopes, engine hatch, louvres, exhausts
    for s in (-1, 1):
        l.lathe_y(p, [(0, 0), (.09, 0), (.09, .035), (.06, .05), (0, .05)], (s * .33, D, -1.72), c, seg=18)
        l.box(p, (s * .33, D + .075, -1.74), (.12, .06, .09), pa)
        l.box(p, (s * .33, D + .078, -1.788), (.09, .03, .006), M.glass)
    y = D - .015
    l.box(p, (0, y + .012, 1.10), (.92, .036, .74), pa, -.03)
    l.lathe_y(p, [(0, 0), (.27, 0), (.27, .03), (.20, .055), (0, .06)], (0, y + .02, 1.10), c, seg=30)
    tl.bolts(p, M, (0, y + .03, 1.10), (.84, .66), (0, 1, 0), 6, 5, .012)
    for s in (-1, 1):
        l.box(p, (s * .74, y - .004, 1.18), (.40, .024, 1.10), M.black, -.03)
        for k in range(15):
            l.box(p, (s * .74, y + .012 - k * .0022, .68 + k * .071), (.40, .022, .020), pa, .5)
        for x in (.54, .94):
            l.box(p, (s * x, y + .012, 1.18), (.03, .042, 1.14), pa, -.03)
        l.box(p, (s * .50, D - .052, 2.03), (.78, .030, .26), M.black, -.03)
        for k in range(12):
            l.box(p, (s * .50 - .35 + k * .064, D - .040, 2.03), (.012, .022, .27), st)
        l.hull(p, [(s * x, D - .05 + h, z) for x, h, z in ((.14, 0, 1.58), (.40, 0, 1.58), (.14, 0, 1.86), (.40, 0, 1.86), (.17, .10, 1.63), (.37, .10, 1.63), (.17, .085, 1.80), (.37, .085, 1.80))], c)
        l.box(p, (s * .27, D + .005, 1.872), (.17, .06, .012), M.black)
        # upper rear plate: round access covers, smoke drums, hinges
        rn = (0, .85, .53)
        r0 = (s * .42, 1.32, 2.615)
        q = lambda d: tuple(r0[i] + rn[i] * d for i in range(3))
        l.tube(p, q(-.01), q(.028), .19, pa, .18, seg=28)
        for k in range(8):
            a = math.tau * k / 8
            e = (math.cos(a) * .155, -math.sin(a) * .155 * .53, math.sin(a) * .155 * .85)
            l.tube(p, tuple(q(.02)[i] + e[i] for i in range(3)), tuple(q(.045)[i] + e[i] for i in range(3)), .014, st, seg=6)
        l.tube(p, (s * .92, 1.42, 2.62), (s * .92, 1.24, 2.98), .085, M.jerry, seg=16)
        for t in (.25, .75):
            l.tube(p, (s * .92, 1.42 - .18 * t, 2.62 + .36 * t), (s * .92, 1.42 - .18 * t - .012, 2.62 + .36 * t + .024), .092, st, seg=16)
        l.tube(p, (s * .60, D - .055, 2.24), (s * .30, D - .055, 2.24), .022, st, seg=8)
    cutfaces(H, lambda x, y, z: True)
    add(G, out, "Hull", p, 32)

    # ---- the turret: one casting. Undercut to the ring, widest low down, sides leaning in to a flat roof
    ty = 1.68
    t = part(G, "Turret")
    R = []
    #        z     half  low  top   roof half
    for z, hw, b, h, rf in ((-1.36, .60, .10, .60, .50), (-1.30, .73, .05, .66, .57), (-1.12, .87, .01, .705, .62), (-.85, .965, .0, .73, .66), (-.50, 1.02, .0, .745, .69), (-.10, 1.035, .0, .755, .70),
                            (.25, 1.01, .02, .76, .69), (.60, .945, .07, .76, .66), (.90, .85, .12, .755, .61), (1.15, .74, .16, .74, .54), (1.32, .62, .20, .70, .46), (1.41, .46, .25, .63, .36), (1.45, .30, .32, .56, .24)):
        T = h - b
        side = [(hw * .80, b), (hw * .95, b + T * .10), (hw, b + T * .27), (hw * .985, b + T * .45), (hw * .90 + rf * .05, b + T * .72), (rf + (hw - rf) * .32, h - .035), (rf, h), (rf * .5, h + .006)]
        ring = [(x, y) for x, y in side] + [(0, h + .008)] + [(-x, y) for x, y in reversed(side)] + [(0, b)]
        R.append((z, [(x, ty + y) for x, y in curve(ring, 52)]))
    l.loft(t, R, c)
    top = ty + .755
    x, z = -.40, .34
    l.lathe_y(t, [(0, -.14), (.37, -.14), (.365, .06), (.35, .10), (.345, .185), (.315, .205), (0, .205)], (x, top - .01, z), c, seg=36)      # commander's cupola
    for k in range(6):
        a = k * math.tau / 6 + .26
        l.hull(t, [(x + math.sin(a) * r + math.cos(a) * w, top + yy, z + math.cos(a) * r - math.sin(a) * w) for r in (.325, .362) for w in (-.075, .075) for yy in (.115, .165)], M.glass)
        l.hull(t, [(x + math.sin(a) * r + math.cos(a) * w, top + yy, z + math.cos(a) * r - math.sin(a) * w) for r in (.33, .385) for w in (-.09, .09) for yy in (.172, .188)], pa)
    l.lathe_y(t, [(0, 0), (.27, 0), (.27, .03), (.22, .045), (0, .05)], (x, top + .19, z), pa, seg=30)
    l.lathe_y(t, [(0, -.06), (.30, -.06), (.30, .02), (.275, .045), (0, .05)], (.43, top - .01, .16), pa, seg=32, sz=.82)   # loader's hatch
    l.tube(t, (.20, top + .035, .42), (.66, top + .035, .42), .024, st, seg=10)
    l.path_tube(t, [(.36, top + .03, .02), (.36, top + .075, .02), (.50, top + .075, .02), (.50, top + .03, .02)], .010, st, seg=6)
    for px, pz in ((-.42, -.52), (.45, -.62)):      # MK-4 periscopes
        l.lathe_y(t, [(0, -.03), (.115, -.03), (.115, .03), (.085, .045), (0, .045)], (px, top - .012, pz), c, seg=20)
        l.box(t, (px, top + .09, pz), (.13, .10, .12), pa)
        l.box(t, (px, top + .10, pz - .062), (.10, .045, .006), M.glass)
    l.lathe_y(t, [(0, -.06), (.20, -.06), (.21, .035), (.17, .075), (.06, .10), (0, .10)], (.02, top - .02, .86), c, seg=28)      # fan dome
    for s in (-1, 1):
        for z0, z1, w in ((-.62, -.10, 1.0), (.08, .56, .965)):
            xx = s * w * .985
            l.path_tube(t, [(xx * .97, ty + .40, z0), (xx + s * .075, ty + .43, z0), (xx + s * .075, ty + .43, z1), (xx * .95, ty + .40, z1)], .014, st, seg=7)
        l.path_tube(t, [(s * .66, ty + .46, 1.10), (s * .78, ty + .48, 1.22), (s * .50, ty + .48, 1.50), (s * .40, ty + .46, 1.36)], .014, st, seg=7)
        for z0 in (-.95, .85):     # lifting eyes
            w = .72 if z0 < 0 else .68
            l.path_tube(t, [(s * w, top - .06, z0 - .05), (s * (w + .05), top - .005, z0 - .04), (s * (w + .05), top - .005, z0 + .04), (s * w, top - .06, z0 + .05)], .017, st, seg=7)
        l.tube(t, (s * .985, ty + .47, -.28 + (s > 0) * .1), (s * 1.0, ty + .478, -.28 + (s > 0) * .1), .040, st, .034, seg=14)       # pistol ports
    l.tube(t, (-.40, ty + .43, 1.26), (-.40, ty + .44, 1.43), .15, c, .12, seg=22)       # rear machine gun
    l.tube(t, (-.40, ty + .44, 1.40), (-.40, ty + .445, 1.50), .075, st, .05, seg=16)
    l.tube(t, (-.40, ty + .445, 1.46), (-.40, ty + .45, 1.86), .015, st, seg=10)
    add(G, out, "Turret", t, 40, (0, ty, -.42))
    # ---- 122 mm D-25T in the wide mantlet
    g_ = part(G, "Gun")
    gy = ty + .37
    q = lambda z: (0, gy, z)
    l.loft(g_, [(-1.30, l.section(.03, gy + .29, gy - .29, .60, 30, .72)), (-1.44, l.section(.03, gy + .30, gy - .30, .61, 30, .70)), (-1.56, l.section(.02, gy + .27, gy - .27, .55, 30, .60)),
                (-1.64, l.section(.01, gy + .215, gy - .215, .40, 30, .42)), (-1.70, l.section(0, gy + .185, gy - .185, .25, 30, .20)), (-1.80, l.section(0, gy + .175, gy - .175, .185, 30, .02))], c)
    l.tube(g_, q(-1.78), q(-2.32), .172, c, .158, seg=32)
    l.tube(g_, q(-2.30), q(-2.36), .165, pa, .165, seg=32)
    l.tube(g_, q(-2.35), q(-3.55), .124, pa, .118, seg=30)
    l.tube(g_, q(-3.53), q(-3.60), .126, pa, .112, seg=30)
    l.tube(g_, q(-3.58), q(-5.56), .106, pa, .088, seg=30)
    for a, b, r0, r1 in ((-5.50, -5.55, .092, .118), (-5.55, -5.60, .118, .165), (-5.60, -5.655, .165, .168), (-5.655, -5.74, .098, .098), (-5.74, -5.79, .150, .162), (-5.79, -5.83, .162, .158), (-5.83, -5.90, .098, .098), (-5.90, -5.965, .140, .120)):
        l.tube(g_, q(a), q(b), r0, pa, r1, seg=30)
    for z0, z1 in ((-5.655, -5.74), (-5.83, -5.90)):       # the baffles are joined above and below, open at the sides
        for s in (-1, 1):
            l.hull(g_, [(sx * .075, gy + s * yy, z) for sx in (-1, 1) for yy in (.085, .142) for z in (z0 + .005, z1 - .005)], pa)
    l.tube(g_, q(-5.955), q(-5.968), .061, M.black, seg=22)
    l.tube(g_, (-.36, gy + .08, -1.50), (-.36, gy + .08, -1.585), .032, M.black, seg=14)      # sight
    l.tube(g_, (.33, gy + .02, -1.50), (.33, gy + .02, -1.60), .045, c, seg=16)
    l.tube(g_, (.33, gy + .02, -1.58), (.33, gy + .02, -1.72), .014, st, seg=10)
    add(G, out, "Gun_d25t", g_, 32, (0, gy, -1.45))
