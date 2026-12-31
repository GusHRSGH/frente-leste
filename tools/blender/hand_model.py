"""The soldiers' hands: one pair for every body, sculpted from a distance field.

    blender -b --factory-startup -P tools/blender/hand_model.py -- OUT_DIR

A hand is drawn in a relaxed pose (bones, pads, knuckles, web of the thumb), meshed, unwrapped,
painted texel by texel, then taken back to the straight rest pose of BodyMesh.bone_table().
Writes hand.json (both sides) and hand.png (rgb = shade of the skin around 0.5, alpha = relief);
tools/hand_mesh.gd turns them into assets/models/soldiers/hands.res.

Frame here: p towards the palm, y up the arm, z backwards (the thumb is in front, at -z); wrist = 0.
"""
import json
import math
import os
import sys

import bpy
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1]
TEX = 1024
PALM = 0.085
# z of the finger, first length, rest of it up to the old tip (BodyMesh.FINGERS), thickness
FINGERS = [(-0.030, 0.035, 0.030, 1.12), (-0.022, 0.042, 0.034, 0.98), (-0.007, 0.046, 0.036, 1.02),
           (0.008, 0.043, 0.033, 0.97), (0.022, 0.034, 0.028, 0.84)]
MID = 0.56   # where the last joint sits in the second length (BodyMesh.FINGER_TIP)
TIP = 0.005  # flesh beyond the old tip
POSE = {0: (0.62, 0.34, 0.24, 0.0), 1: (0.20, 0.22, 0.24, 0.17), 2: (0.24, 0.26, 0.24, 0.03),
        3: (0.27, 0.28, 0.24, -0.11), 4: (0.30, 0.30, 0.24, -0.25)}


def rz(a):  # towards the palm
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1.0]])


def rx(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1.0, 0, 0], [0, c, -s], [0, s, c]])


def chains():
    """Per finger: joints as posed, joints at rest, rotations."""
    out = []
    for f, (z, l1, l2, _) in enumerate(FINGERS):
        rest = [np.array([0.012, -0.03, -0.028]) if f == 0 else np.array([0.0, -PALM, z])]
        rest.append(rest[0] + [0, -l1, 0])
        if f:
            rest.append(rest[1] + [0, -l2 * MID, 0])
        rest.append(rest[1] + [0, -l2 - TIP, 0])
        a, b, c, spread = POSE[f]
        R = [rx(a) @ rz(b)] if f == 0 else [rx(spread) @ rz(a)]
        R.append(R[0] @ rz(c if f == 0 else b))
        if f:
            R.append(R[1] @ rz(c))
        pos = [rest[0]]
        for i in range(len(R)):
            pos.append(pos[-1] + R[i] @ (rest[i + 1] - rest[i]))
        out.append((pos, rest, R))
    return out


CH = chains()


def cone(P, a, b, ra, rb):
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    t = np.clip(((P - a) @ d) / max(d @ d, 1e-12), 0, 1)
    return np.linalg.norm(P - a - t[:, None] * d, axis=1) - (ra + (rb - ra) * t)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def finger(P, f):
    pos, _, R = CH[f]
    s = FINGERS[f][3] * 0.0084
    if f == 0:
        d = cone(P, pos[0], pos[1], s * 1.18, s * 1.02)
        d = smin(d, cone(P, pos[1], pos[1], s * 1.10, 1e-4), 0.004)
        pad = pos[1] + R[1] @ np.array([0.0022, -0.017, 0])
        d = smin(d, cone(P, pos[1], pos[2] + R[1] @ np.array([0, s * 0.8, 0]), s * 1.0, s * 0.80), 0.004)
        return smin(d, cone(P, pad, pad + R[1] @ np.array([0, -0.006, 0]), s * 0.92, s * 0.80), 0.004)
    d = cone(P, pos[0], pos[1], s * 1.10, s * 0.94)
    d = smin(d, cone(P, pos[0] + R[0] @ np.array([0.0018, -0.012, 0]), pos[0] + R[0] @ np.array([0.0016, -0.028, 0]), s * 1.02, s * 0.92), 0.004)
    d = smin(d, cone(P, pos[1] + R[1] @ np.array([-0.0008, 0, 0]), pos[1], s * 1.02, s), 0.003)
    d = smin(d, cone(P, pos[1], pos[2], s * 0.95, s * 0.86), 0.003)
    d = smin(d, cone(P, pos[2] + R[2] @ np.array([-0.0004, 0, 0]), pos[2], s * 0.92, s * 0.9), 0.003)
    end = pos[3] + R[2] @ np.array([0, s * 0.74, 0])
    d = smin(d, cone(P, pos[2], end, s * 0.87, s * 0.74), 0.003)
    pad = pos[2] + R[2] @ np.array([0.0016, -0.009, 0])
    return smin(d, cone(P, pad, pad, s * 0.82, 1e-4), 0.004)


def palm(P):
    d = smin(cone(P, (0, 0.115, -0.008), (0, 0.0, -0.0115), 0.0225, 0.0155), cone(P, (0, 0.115, 0.008), (0, 0.0, 0.0115), 0.0215, 0.0152), 0.012)
    d = smin(d, cone(P, (-0.0065, 0.010, 0.0165), (-0.0065, 0.010, 0.0165), 0.0105, 1e-4), 0.006)  # head of the ulna
    for f in range(1, 5):
        z = FINGERS[f][0]
        up = (-0.0015, -0.012, z * 0.62)
        kn = (-0.0024 - 0.0012 * (f in (2, 3)), -PALM + 0.003, z)
        d = smin(d, cone(P, up, kn, 0.0128, 0.0098 * FINGERS[f][3]), 0.008)
        d = smin(d, cone(P, kn, kn, 0.0106 * FINGERS[f][3], 1e-4), 0.0035)
    d = smin(d, cone(P, (0.0085, -0.014, 0.016), (0.0075, -0.060, 0.0235), 0.0130, 0.0108), 0.010)    # ball of the little finger
    d = smin(d, cone(P, (0.0045, -0.076, -0.021), (0.0045, -0.074, 0.021), 0.0092, 0.0086), 0.008)     # pads under the fingers
    t0 = CH[0][0][0]
    d = smin(d, cone(P, (0.009, -0.010, -0.012), t0 + [0.001, -0.004, 0.004], 0.0138, 0.0135), 0.010)  # ball of the thumb
    d = smin(d, cone(P, t0 + [0.0, -0.004, 0.004], (0.0065, -0.050, -0.021), 0.0118, 0.0095), 0.010)
    return d


def web(P):
    pos = CH[0][0]
    return cone(P, (0.0035, -0.062, -0.026), pos[0] + (pos[1] - pos[0]) * 0.55, 0.0062, 0.0062)


def parts(P):
    base = palm(P)
    th = finger(P, 0)
    rest = None
    for f in range(1, 5):
        d = smin(base, finger(P, f), 0.0050)
        rest = d if rest is None else smin(rest, d, 0.0012)
    return base, th, rest


def field(P):
    _, th, rest = parts(P)
    return smin(smin(rest, web(P), 0.012), th, 0.009)


def grad(P, e=0.0004):
    g = np.stack([field(P + np.eye(3)[i] * e) - field(P - np.eye(3)[i] * e) for i in range(3)], 1)
    return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)


def surface_nets(lo, hi, h):
    n = np.ceil((hi - lo) / h).astype(int)
    ax = [lo[i] + np.arange(n[i]) * h for i in range(3)]
    G = np.empty(n, "f4")
    for i in range(0, n[0], 8):
        X, Y, Z = np.meshgrid(ax[0][i:i + 8], ax[1], ax[2], indexing="ij")
        G[i:i + 8] = field(np.stack([X, Y, Z], -1).reshape(-1, 3)).reshape(X.shape)
    neg = G < 0
    c = np.zeros(n - 1, int)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                c += neg[dx:n[0] - 1 + dx, dy:n[1] - 1 + dy, dz:n[2] - 1 + dz]
    act = (c > 0) & (c < 8)
    idx = -np.ones(n - 1, int)
    cells = np.argwhere(act)
    idx[act] = np.arange(len(cells))
    V = lo + (cells + 0.5) * h
    for _ in range(6):  # onto the surface
        V = V - grad(V) * np.clip(field(V), -h, h)[:, None] * 0.8
    Q = []
    for a in range(3):
        b, d = (a + 1) % 3, (a + 2) % 3
        s0 = [slice(1, n[i] - 1) for i in range(3)]
        s1 = list(s0)
        s0[a], s1[a] = slice(0, n[a] - 1), slice(1, n[a])
        A, B = neg[tuple(s0)], neg[tuple(s1)]
        e = np.argwhere(A != B)
        flip = A[tuple(e.T)]
        o = np.array([1, 1, 1])
        o[a] = 0
        e = e + o
        u, w = np.zeros(3, int), np.zeros(3, int)
        u[b], w[d] = 1, 1
        q = np.stack([idx[tuple((e - u - w).T)], idx[tuple((e - w).T)], idx[tuple(e.T)], idx[tuple((e - u).T)]], 1)
        q[~flip] = q[~flip][:, ::-1]
        Q.append(q)
    Q = np.concatenate(Q)
    return V, Q[(Q >= 0).all(1)]


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def local(P, f, j):
    pos, _, R = CH[f]
    return (P - pos[j]) @ R[j]


def weights(P):
    """Columns: forearm, hand, then f_a, f_b, f_c per finger (the thumb has no c)."""
    W = np.zeros((len(P), 17))
    _, th, rest = parts(P)
    g = 1 / (1 + np.exp(np.clip((th - rest) / 0.0030, -40, 40)))
    ds = np.stack([finger(P, f) for f in range(1, 5)], 1)
    sm = np.exp(-(ds - ds.min(1, keepdims=True)) / 0.0013)
    sm /= sm.sum(1, keepdims=True)
    a = step(0.018, -0.016, local(P, 0, 0)[:, 1]) * g
    b = step(0.007, -0.007, local(P, 0, 1)[:, 1])
    W[:, 2], W[:, 3] = a * (1 - b), a * b
    left = 1 - a
    for f in range(1, 5):
        a = step(0.010, -0.011, local(P, f, 0)[:, 1]) * sm[:, f - 1] * left
        b = step(0.0065, -0.0065, local(P, f, 1)[:, 1])
        c = step(0.0045, -0.0045, local(P, f, 2)[:, 1])
        W[:, 2 + f * 3], W[:, 3 + f * 3], W[:, 4 + f * 3] = a * (1 - b), a * b * (1 - c), a * b * c
    hand = 1 - W[:, 2:].sum(1)
    arm = step(-0.006, 0.024, P[:, 1])
    W[:, 0], W[:, 1] = hand * arm, hand * (1 - arm)
    return W


def to_rest(P, N, W):
    M = np.tile(np.eye(4), (17, 1, 1))
    for f in range(5):
        pos, rest, R = CH[f]
        for j in range(len(R)):
            M[2 + f * 3 + j][:3, :3] = R[j]
            M[2 + f * 3 + j][:3, 3] = pos[j] - R[j] @ rest[j]
    B = np.linalg.inv(np.einsum("ij,jkl->ikl", W, M))
    p = np.einsum("ikl,il->ik", B, np.concatenate([P, np.ones((len(P), 1))], 1))[:, :3]
    n = np.einsum("ikl,il->ik", B[:, :3, :3], N)
    return p, n / np.linalg.norm(n, axis=1, keepdims=True)


_rng = np.random.RandomState(4)
_perm = _rng.rand(64, 64, 64).astype("f4")


def noise(P, s):
    q = P / s + 100.0
    i = np.floor(q).astype(int)
    t = q - i
    t = t * t * (3 - 2 * t)
    out = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                w = np.abs(1 - a - t[:, 0]) * np.abs(1 - b - t[:, 1]) * np.abs(1 - c - t[:, 2])
                out = out + w * _perm[(i[:, 0] + a) % 64, (i[:, 1] + b) % 64, (i[:, 2] + c) % 64]
    return out


def line(d, w):
    return np.exp(-(d / w) ** 2)


def paint(P, N):
    """Shade (rgb, 0.5 = the man's own skin tone) and relief of every point."""
    back = step(0.25, -0.45, N[:, 0])    # 1 on the back of the hand, 0 in the palm
    n1, n2, n3 = noise(P, 0.0015), noise(P, 0.006), noise(P, 0.018)
    c = np.ones((len(P), 3)) * [1.0, 1.0, 1.0]
    c *= (1 + (1 - back)[:, None] * [0.10, 0.03, 0.03])
    red = 0.35 * (1 - back) * n3
    h = (n1 - 0.5) * 0.10
    dirt = 0.42 * step(0.42, 0.85, n3) + 0.20 * step(0.5, 0.8, n2)
    nail_all = np.zeros(len(P))
    wob = (n2 - 0.5) * 0.003
    # tendons and veins on the back
    for f in range(1, 5):
        z = FINGERS[f][0]
        t = np.clip(-P[:, 1] / PALM, 0, 1)
        d = P[:, 2] - z * (0.35 + 0.65 * t)
        on = back * step(-0.080, -0.066, P[:, 1]) * step(-0.004, -0.028, P[:, 1])
        h += 0.55 * on * line(d, 0.0024)
        c *= (1 + 0.05 * on * line(d, 0.0022))[:, None]
    v = np.abs(noise(P * [1, 0.45, 1] + 0.031, 0.013) - 0.5)
    vein = line(v, 0.035) * back * step(-0.076, -0.058, P[:, 1]) * step(0.05, 0.02, P[:, 1])
    h += 0.40 * vein
    c *= 1 - vein[:, None] * [0.08, 0.03, 0.015]
    # knuckles of the fist
    for f in range(1, 5):
        k = P - np.array([-0.012, -PALM + 0.003, FINGERS[f][0]])
        r = np.linalg.norm(k, axis=1)
        red += 0.55 * back * line(r, 0.0085)
        for o in (-0.004, -0.0012, 0.0018, 0.0046):
            h -= 0.20 * back * line(k[:, 1] - o - wob, 0.0006) * step(0.0085, 0.004, np.abs(k[:, 2]))
    # lines of the palm
    pal = 1 - back
    y, z = P[:, 1], P[:, 2]
    for d in (y + 0.066 - 9.0 * (z - 0.004) ** 2 - 0.10 * z, y + 0.052 + 0.28 * z,
              np.hypot(y + 0.026, (z + 0.030) * 1.05) - 0.030):
        g = pal * line(d + wob * 0.6, 0.0008) * step(-0.080, -0.072, y) * step(-0.006, -0.014, y)
        h -= 0.30 * g
        c *= (1 - 0.08 * g)[:, None]
        dirt += 0.16 * g
    _, th, rest = parts(P)
    ds = np.stack([finger(P, f) for f in range(5)], 1)
    who = ds.argmin(1)
    for f in range(5):
        m = (who == f) & (P[:, 1] < (-0.035 if f == 0 else -PALM - 0.004))
        s = FINGERS[f][3]
        for j in range(1, len(CH[f][2])):  # the joints
            q = local(P, f, j)
            bk = step(0.15, -0.35, (N @ CH[f][2][j])[:, 0]) * m
            pm = m * (1 - bk)
            wide = (1.0 if j == 1 else 0.7) * s
            red += 0.60 * bk * line(q[:, 1], 0.0055 * wide)
            for o in (-0.0036, -0.0022, -0.0007, 0.0009, 0.0024, 0.0040):
                g = line(q[:, 1] - o * wide - wob * 0.5, 0.00042)
                h -= 0.24 * bk * g
                c *= (1 - 0.07 * bk * g)[:, None]
            for o in ((-0.0009, 0.0011) if j == 1 else (0.0,)):
                g = line(q[:, 1] - o - wob * 0.25, 0.00055)
                h -= 0.36 * pm * g
                c *= (1 - 0.10 * pm * g)[:, None]
                dirt += 0.18 * pm * g
        last = len(CH[f][2]) - 1
        q = local(P, f, last)
        L = np.linalg.norm(CH[f][0][-1] - CH[f][0][-2])
        w, l = 0.0056 * s, (0.0066 if f == 0 else 0.0056) * s
        mid = -L + l + 0.0012
        e = (np.abs(q[:, 2] / w) ** 3.2 + np.abs((q[:, 1] - mid) / l) ** 3.2) ** (1 / 3.2)
        top = m * (((N @ CH[f][2][last])[:, 0]) < 0.25)
        nail = top * step(1.03, 0.95, e)
        rim = top * line(e - 1.05, 0.05)
        nail_all = np.maximum(nail_all, nail)
        free = nail * step(mid - l * 0.62, mid - l * 0.80, q[:, 1])
        moon = nail * step(0.95, 0.75, np.hypot(q[:, 2] / w * 1.2, (q[:, 1] - mid - l) / l * 1.3))
        tint = np.ones((len(P), 3)) * [1.10, 1.02, 1.00] * (1 + 0.10 * moon[:, None])
        tint = tint * (1 - 0.45 * free[:, None]) * (0.94 + 0.10 * noise(P * [1, 0.1, 1], 0.0007))[:, None]
        c = c * (1 - nail[:, None]) + tint * nail[:, None]
        c *= (1 - 0.16 * rim)[:, None]
        h = h * (1 - nail) + 0.22 * nail - 0.45 * rim
        dirt = dirt * (1 - 0.6 * nail) + 0.30 * rim + 0.75 * free
        dirt += 0.35 * m * step(-L * 0.45, -L, q[:, 1]) * (0.4 + n2)
        red += 0.30 * m * step(-L * 0.2, -L, q[:, 1]) * (1 - nail)
    red = np.clip(red, 0, 1) * (1 - nail_all)
    c *= 1 + red[:, None] * [0.02, -0.10, -0.10]
    ao = np.clip(field(P + N * 0.010) / 0.010, 0, 1) * 0.6 + np.clip(field(P + N * 0.004) / 0.004, 0, 1) * 0.4
    c *= (0.50 + 0.50 * ao)[:, None] * [1.0, 0.97, 0.95]
    dirt = np.clip(dirt, 0, 1)[:, None] * 0.62
    c = c * (1 - dirt) + np.array([0.36, 0.33, 0.31]) * dirt
    c *= (1 + (n2 - 0.5) * 0.10 + (n3 - 0.5) * 0.22)[:, None]
    return np.clip(c * 0.5, 0, 1), np.clip(0.5 + h * 0.4, 0, 1)


def unwrap(P, F):
    """Back and front of the palm and of every finger, each rolled flat into a box of its own."""
    C = P[F].mean(1)
    fn = grad(C)
    ds = np.stack([finger(C, f) for f in range(5)], 1)
    who = ds.argmin(1) + 1
    for f in range(5):
        low = local(C, f, 0)[:, 1] < (-0.012 if f == 0 else -0.006)
        who[(who == f + 1) & ~(low & (ds[:, f] < (0.0005 if f == 0 else 0.002)))] = 0
    UV = np.zeros((len(F), 3, 2))
    for f in range(6):
        for side in (0, 1):
            if f == 0:
                R, o, rz_, rp = np.eye(3), np.array([0.002, 0, 0]), 0.036, 0.016
            else:
                R, o, rz_, rp = CH[f - 1][2][0], CH[f - 1][0][0], 0.01, 0.01
            m = (who == f) & (((fn @ R)[:, 0] > 0) == bool(side))
            if not m.any():
                continue
            q = P[F[m]].reshape(-1, 3)
            L = (q - o) @ R
            if f:  # the bend of the finger taken out
                for j in range(1, len(CH[f - 1][2])):
                    n = (q - CH[f - 1][0][j]) @ CH[f - 1][2][j]
                    n[:, 1] += (CH[f - 1][1][j] - CH[f - 1][1][0])[1]
                    use = n[:, 1] < (CH[f - 1][1][j] - CH[f - 1][1][0])[1]
                    L[use] = n[use]
            u = np.arctan2(L[:, 2] / rz_, (1 if side else -1) * L[:, 0] / rp)
            u = np.clip(u, -2.4, 2.4)
            uv = np.stack([u, L[:, 1]], 1)
            lo, hi = uv.min(0), uv.max(0)
            box = (0.5 * side, 0.45, 0.5, 0.55) if f == 0 else (0.1 * (2 * (f - 1) + side), 0.0, 0.1, 0.45)
            g = 0.006
            uv = (uv - lo) / (hi - lo) * [box[2] - 2 * g, box[3] - 2 * g] + [box[0] + g, box[1] + g]
            UV[m] = uv.reshape(-1, 3, 2)
    return UV


def main():
    os.makedirs(OUT, exist_ok=True)
    V, Q = surface_nets(np.array([-0.036, -0.190, -0.105]), np.array([0.062, 0.086, 0.062]), 0.00125)
    me = bpy.data.meshes.new("hand")
    me.from_pydata(V.tolist(), [], Q.tolist())
    ob = bpy.data.objects.new("hand", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    mod = ob.modifiers.new("d", "DECIMATE")
    mod.ratio = 4600 / (len(Q) * 2)
    bpy.ops.object.modifier_apply(modifier="d")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.quads_convert_to_tris()
    bpy.ops.object.mode_set(mode="OBJECT")
    me = ob.data
    P = np.array([v.co[:] for v in me.vertices])
    P -= grad(P) * field(P)[:, None]
    N = grad(P)
    F = np.array([p.vertices[:] for p in me.polygons])
    UV = unwrap(P, F)
    # texels
    pos = np.full((TEX, TEX, 3), np.nan)
    for t in range(len(F)):
        uv = UV[t] * TEX - 0.5
        a, b = np.floor(uv.min(0)).astype(int) - 2, np.ceil(uv.max(0)).astype(int) + 3
        a, b = np.maximum(a, 0), np.minimum(b, TEX)
        X, Y = np.meshgrid(np.arange(a[0], b[0]), np.arange(a[1], b[1]))
        u1, u2 = uv[1] - uv[0], uv[2] - uv[0]
        d = u1[0] * u2[1] - u1[1] * u2[0]
        if abs(d) < 1e-9 or X.size == 0:
            continue
        e = np.stack([X, Y], -1) - uv[0]
        l1 = (e[..., 0] * (uv[2] - uv[0])[1] - e[..., 1] * (uv[2] - uv[0])[0]) / d
        l2 = ((uv[1] - uv[0])[0] * e[..., 1] - (uv[1] - uv[0])[1] * e[..., 0]) / d
        l0 = 1 - l1 - l2
        inside = np.minimum(np.minimum(l0, l1), l2)
        pt = l0[..., None] * P[F[t][0]] + l1[..., None] * P[F[t][1]] + l2[..., None] * P[F[t][2]]
        sub = pos[a[1]:b[1], a[0]:b[0]]
        put = (inside >= -1e-4) | ((inside > -0.6) & np.isnan(sub[..., 0]))
        sub[put] = pt[put]
    ok = ~np.isnan(pos[..., 0])
    T = pos[ok]
    img = np.zeros((TEX, TEX, 4), "f4")
    img[...] = (0.5, 0.42, 0.40, 0.5)
    cols, rel = [], []
    for i in range(0, len(T), 200000):
        q = T[i:i + 200000]
        n = grad(q)
        q = q - n * field(q)[:, None]
        c, h = paint(q, n)
        cols.append(c)
        rel.append(h)
    img[ok] = np.concatenate([np.concatenate(cols), np.concatenate(rel)[:, None]], 1)
    im = bpy.data.images.new("hand", TEX, TEX, alpha=True)
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(img.ravel())
    im.filepath_raw = os.path.join(OUT, "hand.png")
    im.file_format = "PNG"
    im.save()
    # one vertex per corner of the unwrapping
    key, seen, tri = {}, [], []
    for t in range(len(F)):
        for k in range(3):
            q = (int(F[t][k]), round(UV[t][k][0], 5), round(UV[t][k][1], 5))
            if q not in key:
                key[q] = len(seen)
                seen.append(q)
            tri.append(key[q])
    vi = np.array([q[0] for q in seen])
    W = weights(P)
    R, RN = to_rest(P, N, W)
    order = np.argsort(-W, 1)[:, :4]
    ww = np.take_along_axis(W, order, 1)
    ww /= ww.sum(1, keepdims=True)
    tri = np.array(tri).reshape(-1, 3)
    fn = np.cross(P[vi[tri[:, 1]]] - P[vi[tri[:, 0]]], P[vi[tri[:, 2]]] - P[vi[tri[:, 0]]])
    bad = np.einsum("ij,ij->i", fn, N[vi[tri[:, 0]]]) < 0
    tri[bad] = tri[bad][:, ::-1]
    json.dump({"pos": np.round(R[vi], 6).tolist(), "nrm": np.round(RN[vi], 4).tolist(),
               "uv": [[q[1], round(1 - q[2], 5)] for q in seen], "bones": order[vi].tolist(),
               "weights": np.round(ww[vi], 4).tolist(), "tri": tri.tolist()},
              open(os.path.join(OUT, "hand.json"), "w"), separators=(",", ":"))
    print("HAND", len(seen), "verts", len(tri), "tris", "rest", R.min(0), R.max(0))


main()
