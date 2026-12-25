"""Arms and hands of the TRELLIS soldiers (used by rig_trellis2_soldiers.py).

The generated bodies hold their arms out and forward, elbows bent. Here the middle line of each
arm is measured on the mesh, the sleeve is weighted along it, straightened onto the skeleton's
arm, and the generated hand (a rigid glove) is replaced by one of ours: a palm and five fingers
bound to the finger bones of BodyMesh.bone_table(), with a patch of the model's own skin colour.

Blender frame: X right, Y forward, Z up. Game (x, y, z) = Blender (x, z, -y).
"""
import math

import bmesh
import bpy
import numpy as np

SHOULDER = np.array([0.185, 0.0, 1.435])
ELBOW = np.array([0.185, 0.0, 1.145])
WRIST = np.array([0.185, 0.0, 0.89])
UPPER, FORE = 0.29, 0.255

# BodyMesh.FINGERS: how far back each finger sits, its two lengths; then our own radius.
PALM = 0.085
FINGERS = [
    (-0.030, 0.035, 0.030, 0.0108),
    (-0.022, 0.042, 0.034, 0.0088),
    (-0.007, 0.046, 0.036, 0.0092),
    (0.008, 0.043, 0.033, 0.0088),
    (0.022, 0.034, 0.028, 0.0078),
]


def coords(me):
    a = np.empty(len(me.vertices) * 3, "f")
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3).astype("d")


def base_image(mat):
    for l in mat.node_tree.links:
        if l.to_socket.name == "Base Color" and l.from_node.type == "TEX_IMAGE":
            return l.from_node.image
    return None


def vertex_colours(ob):
    me = ob.data
    if len(me.color_attributes):  # painted on the corners
        a = me.color_attributes[0]
        c = np.empty(len(a.data) * 4, "f")
        a.data.foreach_get("color_srgb", c)
        c = c.reshape(-1, 4)[:, :3]
        if a.domain == "POINT":
            return c
        li = np.empty(len(me.loops), "i")
        me.loops.foreach_get("vertex_index", li)
        col = np.zeros((len(me.vertices), 3), "f")
        col[li] = c
        return col
    img = base_image(me.materials[0])
    w, h = img.size
    px = np.empty(w * h * 4, "f")
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    li = np.empty(len(me.loops), "i")
    me.loops.foreach_get("vertex_index", li)
    uv = np.empty(len(me.loops) * 2, "f")
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    col = np.zeros((len(me.vertices), 3), "f")
    col[li] = px[(uv[:, 1] * h).astype(int) % h, (uv[:, 0] * w).astype(int) % w, :3]
    return col


def measure(ob):
    """Middle line of both arms (averaged, mirrored): shoulder, elbow, cuff, and the skin colour."""
    co = coords(ob.data)
    col = vertex_colours(ob)
    skin = (col[:, 0] > 0.33) & ((col[:, 0] - col[:, 1]) / np.maximum(col[:, 0], 1e-3) > 0.17)
    res = []
    tones = []
    for s in (-1.0, 1.0):
        a = co.copy()
        a[:, 0] *= s
        m = (a[:, 0] > 0.17) & (a[:, 2] > 0.7) & (a[:, 2] < 1.5)
        q, k = a[m], skin[m]
        far = q[:, 0] - 0.5 * q[:, 2]
        # The hand: skin far out from the body.
        hand = q[k & (q[:, 0] > 0.36)]
        d = np.linalg.norm(hand - np.array([0.19, -0.05, 1.41]), axis=1)
        tip = hand[d > d.max() - 0.02].mean(0)
        c = hand.mean(0)
        dr = np.array([0.19, -0.05, 1.41]) - c
        dr /= np.linalg.norm(dr)
        c = c - dr * 0.02
        line = []
        for _ in range(60):
            for _k in range(3):
                r = q - c
                al = r @ dr
                pr = np.linalg.norm(r - al[:, None] * dr, axis=1)
                sel = (np.abs(al) < 0.014) & (pr < 0.085)
                if sel.sum() < 12:
                    break
                # Middle of the ring's extent, not of its vertices (they bunch up on folds).
                u = np.cross(dr, [0, 0, 1.0]); u /= np.linalg.norm(u)
                v = np.cross(dr, u)
                pu, pv = r[sel] @ u, r[sel] @ v
                off = u * (np.percentile(pu, 3) + np.percentile(pu, 97)) / 2 + v * (np.percentile(pv, 3) + np.percentile(pv, 97)) / 2
                c = c + off * 0.7
            if sel.sum() < 12:
                break
            line.append((c.copy(), float(k[sel].mean()), float(np.percentile(pr[sel], 85))))
            if len(line) >= 4:
                nd = line[-1][0] - line[-4][0]
                nd /= np.linalg.norm(nd)
                dr = dr * 0.6 + nd * 0.4
                dr /= np.linalg.norm(dr)
            c = c + dr * 0.012
            if c[0] < 0.235:
                break
        pts = np.array([p for p, _, _ in line])
        sk = np.array([f for _, f, _ in line])
        # The cuff is where skin gives way to sleeve.
        ci = next((i for i in range(len(sk)) if sk[i] < 0.5), 4)
        cuff = pts[ci]
        # Near the armpit the ring takes in the trunk, so the last stretch runs straight to the joint.
        keep = np.array([i >= ci and p[0] > 0.30 for i, p in enumerate(pts)])
        near = pts[keep][-1]
        sh = np.array([0.185, near[1] - 0.045, 1.395])
        path = np.vstack([pts[keep], sh])
        seg = np.linalg.norm(np.diff(path, axis=0), axis=1)
        cum = np.concatenate([[0], np.cumsum(seg)])
        want = cum[-1] * (FORE - 0.02) / (FORE - 0.02 + UPPER)
        el = np.array([np.interp(want, cum, path[:, i]) for i in range(3)])
        res.append((sh, el, cuff, tip))
        tones.append(np.median(col[m][k & (q[:, 0] > 0.36)], axis=0))
    out = [(res[0][i] + res[1][i]) / 2 for i in range(4)]
    return out, np.mean(tones, axis=0)


def _seg(p, a, b):
    ab = b - a
    t = (p - a) @ ab / (ab @ ab)
    tc = np.clip(t, 0, 1)
    return t, np.linalg.norm(p - (a + tc[:, None] * ab), axis=1)


def _ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cut_hands(ob, arms):
    """Cuts the generated hands off, straight across the cuff."""
    sh, el, cuff, tip = arms
    d = (cuff - el) / np.linalg.norm(cuff - el)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for s in (-1.0, 1.0):
        c = cuff * np.array([s, 1, 1]) - d * np.array([s, 1, 1]) * 0.004
        n = d * np.array([s, 1, 1])

        def near(p):
            r = np.array(p) - c
            return p.x * s > 0.33 and p.z < 1.2 and np.linalg.norm(r) < 0.27

        geom = [f for f in bm.faces if near(f.calc_center_median())]
        geom += list({e for f in geom for e in f.edges}) + list({v for f in geom for v in f.verts})
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=c, plane_no=n, dist=1e-5)
        kill = [v for v in bm.verts if near(v.co) and (np.array(v.co) - c) @ n > 1e-4]
        bmesh.ops.delete(bm, geom=kill, context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()


def arm_weights(ob, arms):
    """[n x 4] chest, upper arm, forearm, hand share for every vertex, and which side it is on."""
    sh, el, cuff, tip = arms
    co = coords(ob.data)
    a = co.copy()
    a[:, 0] = np.abs(a[:, 0])
    n = len(a)
    tu, du = _seg(a, sh, el)
    wr = el + (cuff - el) * FORE / (FORE - 0.02)
    tf, df = _seg(a, el, wr)
    tu_m = tu * np.linalg.norm(el - sh)
    # The plane between trunk and arm runs from the strap down to the armpit.
    member = (np.minimum(du, df) < 0.088) & (a[:, 2] < 1.5)
    member &= (tu_m > 0.05) | (a[:, 2] > sh[2] - 0.13)
    member &= ~((a[:, 0] < 0.225) & (a[:, 2] < sh[2] - 0.12))
    arm = np.where(member, _ss(-0.045, 0.06, tu_m), 0.0)
    arm = np.where(member & (df < du), 1.0, arm)
    fo = _ss(-0.14, 0.14, np.where(df < du + 0.02, tf, (tu - 1.0)))
    fo = np.where(tu < 0.75, 0.0, fo)
    # Neighbours share: this is what keeps the armpit from tearing into fans.
    ed = np.empty(len(ob.data.edges) * 2, "i")
    ob.data.edges.foreach_get("vertices", ed)
    ed = ed.reshape(-1, 2)
    # vertices split along texture seams are the same place on the body
    key = np.round(co * 5000).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    e = inv[ed]
    e = e[e[:, 0] != e[:, 1]]
    m = len(first)
    deg = np.bincount(np.concatenate([e[:, 0], e[:, 1]]), minlength=m).astype("d")
    val = arm[first]
    rounds = 5 if n > 3500 else 2
    pin = (val > 0.999) & (tu_m[first] > 0.13)
    for _ in range(rounds):
        acc = np.bincount(e[:, 0], val[e[:, 1]], m) + np.bincount(e[:, 1], val[e[:, 0]], m)
        nv = np.where(deg > 0, 0.5 * val + 0.5 * acc / np.maximum(deg, 1), val)
        val = np.where(pin, 1.0, nv)
    arm = val[inv]
    return arm, fo, co


def _rot_to_down(d):
    """The smallest turn that takes direction d to straight down."""
    b = np.array([0, 0, -1.0])
    v = np.cross(d, b)
    c = d @ b
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def straighten(ob, arms, arm, fo, co):
    """Brings the sleeves from the posed arm onto the skeleton's hanging arm."""
    sh, el, cuff, tip = arms
    wr = el + (cuff - el) * FORE / (FORE - 0.02)
    a = co.copy()
    sg = np.where(a[:, 0] < 0, -1.0, 1.0)
    a[:, 0] = np.abs(a[:, 0])

    def move(p0, p1, q0, ln):
        d = p1 - p0
        l0 = np.linalg.norm(d)
        d = d / l0
        r = a - p0
        along = r @ d
        r = r + (along * (ln / l0 - 1.0))[:, None] * d  # stretched to the bone's length
        return q0 + r @ _rot_to_down(d).T

    up = move(sh, el, SHOULDER, UPPER)
    fa = move(el, wr, ELBOW, FORE)
    limb = up * (1 - fo)[:, None] + fa * fo[:, None]
    out = a * (1 - arm)[:, None] + limb * arm[:, None]
    out[:, 0] *= sg
    ob.data.vertices.foreach_set("co", out.astype("f").ravel())
    ob.data.update()


# ---------------------------------------------------------------- texture patch

def paint_patch(ob, tone):
    """Paints the hand's skin in the strip soldier_shell keeps free. Returns u0, v0, size."""
    best = (0.006, 1.0 - 0.036, 0.032)
    u0, v0, sz = best
    mat = ob.data.materials[0]
    base = base_image(mat)
    rnd = np.random.RandomState(7)
    for node in mat.node_tree.nodes:
        if node.type != "TEX_IMAGE" or node.image is None:
            continue
        img = node.image
        w, h = img.size
        px = np.empty(w * h * 4, "f")
        img.pixels.foreach_get(px)
        px = px.reshape(h, w, 4)
        x0, x1 = int(u0 * w), int((u0 + sz) * w)
        y0, y1 = int(v0 * h), int((v0 + sz) * h)
        gx, gy = np.meshgrid(np.linspace(0, 1, x1 - x0), np.linspace(0, 1, y1 - y0))
        if img == base:
            # left to right: palm (paler, redder) to back of the hand; bottom to top: fingertip to wrist
            c = np.array(tone)[None, None, :] * 0.88 * (1.0 - 0.10 * gx + 0.05)[..., None]
            c = c * (1.0 + (rnd.rand(*gx.shape)[..., None] - 0.5) * 0.07)
            c[..., 0] *= 1.0 + 0.06 * (1 - gx)
            c *= (0.86 + 0.14 * np.clip(gy * 4, 0, 1))[..., None]  # dirty fingertips
            px[y0:y1, x0:x1, :3] = np.clip(c, 0, 1)
        else:
            px[y0:y1, x0:x1, :3] = (0.5, 0.5, 1.0)
        px[y0:y1, x0:x1, 3] = 1.0
        img.pixels.foreach_set(px.ravel())
        img.update()
        img.pack()
    return best


# ---------------------------------------------------------------- the hand itself

def _ring(c, hx, hz, n, sq=0.0, tilt=0.0):
    pts = []
    e = 2.0 / (1.0 + sq * 4.0)
    for k in range(n):
        a = math.tau * (k + 0.5) / n
        x = math.copysign(abs(math.cos(a)) ** e, math.cos(a)) * hx
        z = math.copysign(abs(math.sin(a)) ** e, math.sin(a)) * hz
        pts.append((c[0] + x, c[1] + x * tilt, c[2] + z))
    return pts


def add_hands(ob, patch, lod, vg_names):
    """Palm and fingers in game coordinates around the hand bone, bound bone by bone."""
    u0, v0, sz = patch
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uvl = bm.loops.layers.uv.active
    dl = bm.verts.layers.deform.verify()
    gi = {n: i for i, n in enumerate(vg_names)}
    tris = 0
    made = []
    for side, sx in ((0, -1.0), (1, 1.0)):
        sfx = "_l" if side == 0 else "_r"
        wx, wy = 0.185 * sx, 0.89  # game x, y of the wrist
        inn = -sx  # towards the thigh: the palm's side

        def loft(rings, n, close=True):
            nonlocal tris
            vs = []
            for pts, w in rings:
                row = []
                for p in pts:
                    v = bm.verts.new((wx + p[0], -p[2], wy + p[1]))
                    for b, ww in w.items():
                        v[dl][gi[b]] = ww
                    row.append((v, p))
                vs.append(row)
            faces = []
            for r in range(len(vs) - 1):
                for k in range(n):
                    k1 = (k + 1) % n
                    faces.append([vs[r][k], vs[r][k1], vs[r + 1][k1], vs[r + 1][k]])
            if close:
                faces.append(list(vs[-1]))
            for q in faces:
                f = bm.faces.new([v for v, _ in q])
                f.smooth = True
                made.append(f)
                tris += len(q) - 2
                for lp, (_, p) in zip(f.loops, q):
                    # which side of the hand, and how far down it
                    u = 0.5 - 0.42 * max(-1.0, min(1.0, p[0] * inn / 0.016))
                    v = 0.92 + 0.84 * max(-1.0, min(0.0, (p[1] - 0.03) / 0.21))
                    lp[uvl].uv = (u0 + u * sz, v0 + v * sz)

        ha, fa = "hand" + sfx, "forearm" + sfx
        n = 12 if lod == 0 else 6
        palm = [
            (0.045, 0.0, 0.0215, 0.0265, 0.0, 0.0),
            (0.004, 0.0, 0.0195, 0.0265, 0.0, 0.1),
            (-0.022, 0.0, 0.0185, 0.0315, -0.002, 0.25),
            (-0.045, 0.001, 0.0175, 0.0365, -0.003, 0.35),
            (-0.068, 0.0005, 0.0150, 0.0375, -0.0015, 0.4),
            (-0.086, -0.0005, 0.0118, 0.0360, 0.0, 0.45),
            (-0.096, -0.0005, 0.0060, 0.0325, 0.0, 0.4),
        ]
        if lod == 1:
            palm = [palm[i] for i in (0, 2, 4, 6)]
        rings = []
        for i, (y, x, hx, hz, zc, sq) in enumerate(palm):
            w = {fa: 1.0} if i == 0 else ({ha: 0.6, fa: 0.4} if y > 0 else {ha: 1.0})
            rings.append((_ring((x * inn, y, zc), hx, hz, n, sq), w))
        loft(rings, n)
        # Fingers. The last joint has no bone of its own, so it is modelled already bent a little.
        fn = 7 if lod == 0 else 4
        for f, (z, l1, l2, r) in enumerate(FINGERS):
            a, b = "f%d_%d_a" % (side, f), "f%d_%d_b" % (side, f)
            by = -PALM if f else -0.03
            bx = 0.0 if f else 0.012 * inn
            if f == 0:
                z = -0.028
            j2 = by - l1
            tip = j2 - l2
            hook = 0.0085 * inn if f else 0.003 * inn
            if f == 0:
                # the ball of the thumb grows out of the palm
                rs = [
                    ((bx * 0.4, by + 0.022, z + 0.012), r * 0.9, r * 1.25, {ha: 1.0}),
                    ((bx, by + 0.004, z), r * 1.15, r * 1.2, {ha: 0.55, a: 0.45}),
                    ((bx, by - l1 * 0.55, z - 0.001), r * 1.0, r * 1.02, {a: 1.0}),
                    ((bx, j2, z - 0.001), r * 0.98, r * 1.0, {a: 0.5, b: 0.5}),
                    ((bx + hook * 0.3, j2 - l2 * 0.5, z - 0.001), r * 0.92, r * 0.98, {b: 1.0}),
                    ((bx + hook, tip + 0.004, z - 0.001), r * 0.62, r * 0.72, {b: 1.0}),
                    ((bx + hook * 1.2, tip, z - 0.001), r * 0.25, r * 0.3, {b: 1.0}),
                ]
            else:
                rs = [
                    ((0.0, by + 0.012, z), r * 1.0, r * 1.0, {ha: 0.8, a: 0.2}),
                    ((-0.001 * inn, by - 0.002, z), r * 1.1, r * 1.02, {ha: 0.45, a: 0.55}),
                    ((0.0, by - l1 * 0.5, z), r * 0.98, r * 0.97, {a: 1.0}),
                    ((-0.0008 * inn, j2, z), r * 0.98, r * 0.98, {a: 0.5, b: 0.5}),
                    ((0.0012 * inn, j2 - l2 * 0.42, z), r * 0.88, r * 0.9, {b: 1.0}),
                    ((hook * 0.6, tip + 0.007, z), r * 0.78, r * 0.82, {b: 1.0}),
                    ((hook, tip, z), r * 0.42, r * 0.5, {b: 1.0}),
                ]
            if lod == 1:
                rs = [rs[1], rs[3], rs[6]]
                rs[2] = (rs[2][0], rs[2][1] * 1.7, rs[2][2] * 1.7, rs[2][3])
            loft([(_ring(c, hx, hz, fn), w) for c, hx, hz, w in rs], fn)
    bmesh.ops.recalc_face_normals(bm, faces=made)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return tris
