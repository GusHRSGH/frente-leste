"""Paints the soldiers without equipment: python tools/body_paint.py [body ...]     (ComfyUI's python, needs scipy)

Reads raw/bare/rigged/<body>.glb from tools/blender/rig_bare_soldiers.py: the colour baked from the raw model,
and in two more UV layers where every point stood in the picture the man was made from. The front,
back and side pictures (assets/refs/bare) are laid over him from there, much sharper than the raw model; what
none of them sees keeps the raw colour, brought to the same tone. Writes <body>_col, _mask, _nrm and _aux
(see UNIFORM_SHADER in body_mesh.gd).
"""
import io
import os
import sys

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from soldier_paint import raster  # noqa: E402
from soldier_weights import Glb  # noqa: E402
from uniform_paint import import_as  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, 'assets/models/soldiers/raw/bare/rigged/')
OUT = os.path.join(ROOT, 'assets/textures/soldiers/')
# Everybody's cloth as the depot issued it (sRGB, 0..1): tunic, trousers.
CLOTH = {'de': ((0.262, 0.256, 0.202), (0.250, 0.241, 0.202)), 'su': ((0.380, 0.330, 0.232), (0.350, 0.303, 0.213)),
         'de_crew': ((0.105, 0.105, 0.11), (0.105, 0.105, 0.11)), 'su_crew': ((0.22, 0.24, 0.285), (0.21, 0.23, 0.27)),
         'de_officer': ((0.30, 0.318, 0.268), (0.285, 0.30, 0.265)), 'su_officer': ((0.385, 0.34, 0.235), (0.165, 0.18, 0.24))}


FACE_TONE = (0.465, 0.345, 0.272)  # and everybody's skin, before the game tints each man


def sheet_of(b):
    return b[:-2] + '_v2' if b.endswith('_b') else b + '_v1'


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class View:
    """One picture, and where a man's metres are in it."""

    def __init__(self, sheet, side):
        f = os.path.join(ROOT, 'assets/refs/bare', '%s_%s' % (sheet, side))
        self.a = np.asarray(Image.open(f + '.png').convert('RGB'), np.float32)
        m = np.asarray(Image.open(f + '_cut.png').convert('L').resize(self.a.shape[1::-1]), np.float32) > 128
        ys = np.nonzero(m.sum(1) > 6)[0]
        self.top, self.low = ys[0], ys[-1]
        self.k = (self.low - self.top) / 1.76
        band = m[self.top + int(0.05 * self.k):self.top + int(0.15 * self.k)]
        xs = np.nonzero(band.sum(0) > band.shape[0] * 0.5)[0]
        self.mid = (xs[0] + xs[-1]) / 2
        self.side = side
        # colour carried outwards, so that his edge never shows the wall
        core = ndimage.binary_erosion(m, iterations=3)
        near = ndimage.distance_transform_edt(~core, return_distances=False, return_indices=True)
        self.a = self.a[near[0], near[1]]
        self.inner = np.clip(1.0 - ndimage.distance_transform_edt(~core) / 14.0, 0, 1).astype(np.float32)

    def at(self, x, y, z, mid_y):
        """Blender metres (his right is +x, he looks to +y) -> pixels."""
        a = {'front': -x, 'back': x, 'side': mid_y - y}[self.side]
        return self.mid + a * self.k, self.low - z * self.k

    def look(self, u, v):
        c = np.stack([ndimage.map_coordinates(self.a[..., i], [v, u], order=1, mode='nearest') for i in range(3)], 1)
        return c, ndimage.map_coordinates(self.inner, [v, u], order=1, mode='constant')


class Around:
    """Averages over the man's surface itself, not over his picture, so that no seam of the unwrapping shows.
    The sleeves, the tunic and each trouser leg are kept apart although they touch."""

    def __init__(self, rest, part, cell):
        at = (rest - rest.min(0)) / cell + 4
        at[:, 0] += part * (int(at[:, 0].max()) + 8)
        i = np.floor(at).astype(int)
        self.shape = tuple(i.max(0) + 5)
        self.i = np.ravel_multi_index(i.T, self.shape)
        self.at = (at - 0.5).T
        self.cell = cell

    def mean(self, val, weight, metres):
        """val averaged with weight over so many metres (gaussian), at every point."""
        n = int(np.prod(self.shape))
        a = np.bincount(self.i, val * weight, n).reshape(self.shape)
        w = np.bincount(self.i, weight, n).reshape(self.shape)
        s = metres / self.cell
        a, w = (ndimage.gaussian_filter(g, s, mode='constant') for g in (a, w))
        a, w = (ndimage.map_coordinates(g, self.at, order=1, mode='nearest') for g in (a, w))
        return a / np.maximum(w, 1e-9), w


def register(v, u, t, z, c, ok):
    """How far the picture lies off the model, height by height, in pixels: the raw model took its colours from
    that very picture, so its buttons, eyes and seams say where they belong."""
    pic = v.a.mean(2)
    pic = pic - ndimage.gaussian_filter(pic, 14)
    pic = ndimage.gaussian_filter(pic, 1.5)
    hs, du, dt = [], [], []
    for h in (0.45, 0.65, 0.95, 1.15, 1.35, 1.53, 1.62, 1.70):
        w = 0.045 if h > 1.5 else 0.10
        m = np.nonzero(ok & (np.abs(z - h) < w))[0]
        if len(m) < 2000:
            continue
        m = m[:: max(1, len(m) // 12000)]
        a = c[m].mean(1)
        # the slow changes of tone say nothing
        gx, gy = (u[m] / 24).astype(int), (t[m] / 24).astype(int)
        key = gx * 1000 + gy
        _, inv = np.unique(key, return_inverse=True)
        a = a - (np.bincount(inv, a) / np.bincount(inv))[inv]
        best = (-1, 0, 0)
        for y0 in range(-16, 17, 2):
            for x0 in range(-10, 11, 2):
                b = ndimage.map_coordinates(pic, [t[m] + y0, u[m] + x0], order=1, mode='nearest')
                r = (a * b).sum() / np.sqrt((a * a).sum() * (b * b).sum() + 1e-6) - 0.002 * (abs(x0) + abs(y0))
                if r > best[0]:
                    best = (r, x0, y0)
        if h > 1.6:  # eyes and brow sit right already, and there the raw face is too vague to go by
            best = (1, 0, 0)
        if best[0] > 0.12:
            hs.append(h), du.append(best[1]), dt.append(best[2])
    print('   slip', [(h, a, b) for h, a, b in zip(hs, du, dt)], flush=True)
    return (hs, du, dt) if hs else ([0.0], [0.0], [0.0])


def settle_collar(body, mask):
    """The collar stays on the shoulders when he turns his head: what is painted as cloth is not moved by the skull."""
    path = os.path.join(ROOT, 'assets/models/soldiers', body + '.glb')
    g = Glb(path)
    pr = [p for m in g.doc['meshes'] for p in m['primitives']][0]
    at = {k: g.view(i) for k, i in pr['attributes'].items()}
    first = Glb(RAW + body + '.glb')  # from the weights as they were made, however often this runs
    fr = [p for m in first.doc['meshes'] for p in m['primitives']][0]['attributes']
    assert np.allclose(first.view(fr['POSITION']), at['POSITION'], atol=1e-5), 'rig it again: ' + body
    for k in ('JOINTS_0', 'WEIGHTS_0'):
        at[k][:] = first.view(fr[k])
    names = [g.doc['nodes'][i]['name'] for i in g.doc['skins'][0]['joints']]
    head, neck = names.index('head'), names.index('neck')
    p, n = np.array(at['POSITION']), len(mask)
    px = np.clip(np.array(at['TEXCOORD_0']) * n, 0, n - 1).astype(int)
    cloth = mask[px[:, 1], px[:, 0], 1:].max(1) / 255.0 * (p[:, 1] < 1.57)  # never the face
    same = np.unique(np.round(p * 5000).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    most = np.zeros(same.max() + 1)
    np.maximum.at(most, same, cloth)  # both sides of a seam alike
    cloth = most[same]
    js, ws = at['JOINTS_0'], at['WEIGHTS_0']
    moved = 0
    for i in np.nonzero(cloth > 0.3)[0]:
        a = [k for k in range(4) if js[i, k] == head and ws[i, k] > 0]
        if not a:
            continue
        b = [k for k in range(4) if js[i, k] == neck and ws[i, k] > 0]
        moved += 1
        if b:
            ws[i, b[0]] += ws[i, a[0]]
            ws[i, a[0]] = 0
        else:
            js[i, a[0]] = neck
    # The chin and the jaw belong to the skull, whole: half bound to the neck they were drawn out to a point.
    f, up = p[:, 2], p[:, 1]
    mid = (f[up > 1.6].min() + f[up > 1.6].max()) / 2
    ahead, bare = mid - f, (cloth < 0.3) & (up > 1.47)  # he looks towards -Z
    chin = np.percentile(up[bare & (ahead > 0.062) & (np.abs(p[:, 0]) < 0.02)], 2)
    jaw = chin + 0.004 + 0.60 * np.clip(0.070 - ahead, 0, 0.09)
    bare = bare | ((ahead > 0.03) & (up > jaw - 0.012) & (up < 1.7))  # no collar reaches there, whatever the mask says
    hold = ss(-0.042, -0.010, up - jaw) * ss(-0.02, 0.01, ahead) * bare * (np.abs(p[:, 0]) < 0.1)
    least = np.ones(same.max() + 1)
    np.minimum.at(least, same, hold)
    hold = least[same]
    for i in np.nonzero(hold > 0.01)[0]:
        full = float(ws[i].sum())
        has = [k for k in range(4) if js[i, k] == head and ws[i, k] > 0]
        now = sum(float(ws[i, k]) for k in has) / full
        if now >= hold[i]:
            continue
        s = has[0] if has else int(np.argmin(ws[i]))
        if not has:
            js[i, s], ws[i, s] = head, 0
        rest = [k for k in range(4) if k not in (has or [s])]
        left = sum(float(ws[i, k]) for k in rest)
        for k in rest:
            ws[i, k] = ws[i, k] * (1 - hold[i]) * full / max(left, 1e-6)
        ws[i, s] = full - sum(float(ws[i, k]) for k in rest)
    g.save(path)
    print('   collar', moved, flush=True)


def tidy_head(c, q, nv, skin, hair, hand, seen, mid_y):
    """Hair, nape and neck in one piece. Three pictures under three lamps left him patched hair with hard edges,
    a torn collar line and black specks beneath the ear. The front of his face stays as it was painted."""
    lw = np.array([0.3, 0.59, 0.11])
    a = np.nonzero((q[:, 2] > 1.38) & ~hand & (np.abs(q[:, 0]) < 0.17))[0]
    cc, p, n, sk, hr = c[a].copy(), q[a, :3], nv[a], skin[a].copy(), hair[a]
    x, z, ry = np.abs(p[:, 0]), p[:, 2], p[:, 1] - mid_y
    dz = q[:, 2].max() - z
    rest = Around(q[a, 10:13].astype(float), np.zeros(len(a)), 0.003)
    near = lambda v, w, m: rest.mean(v, w, m)[0]  # noqa: E731
    # Where the hair ends, seen from the side: brow, temple, over the ear, behind it, nape.
    ends = np.interp(ry, (-0.10, -0.060, -0.047, -0.036, -0.012, 0.012, 0.030, 0.045), (0.186, 0.180, 0.158, 0.126, 0.112, 0.120, 0.108, 0.085))
    soft = np.interp(ry, (-0.06, -0.036, 0.0), (0.017, 0.009, 0.007))
    l = np.log(np.maximum(cc @ lw, 4.0))
    one = np.ones(len(a))
    grain = np.clip(l - near(l, one, 0.007), -0.4, 0.4)
    grown = ss(-1, 1, (ends - dz + 0.010 * grain) / soft)
    # the ear, wherever it stands on this man: what sticks out beyond the skull beside it
    ear = ss(1.25, 0.85, np.hypot((ry + 0.015) / 0.027, (dz - 0.147) / 0.034)) * ss(0.071, 0.077, x)
    grown *= 1 - ear
    front = ss(0.030, 0.056, ry)  # there the front picture is right
    face = (sk > 0.9) & (ry > 0.05) & (n[:, 1] > 0.4) & (seen[a] > 0.6) & (z > 1.5)
    if not face.any() or not hr.any():
        return c, skin, hair
    tone = np.median(cc[face], 0)
    lt = np.log(tone @ lw)
    pick = lambda m, d: np.median(cc[m], 0) if m.sum() > 300 else d  # noqa: E731
    all_hair = np.median(cc[hr], 0)
    top = pick(hr & (n[:, 1] > 0.2) & (ry > 0.04) & (dz < 0.07) & (seen[a] > 0.5), all_hair)
    nape = pick(hr & (n[:, 1] < -0.3) & (x < 0.04) & (dz > 0.11) & (dz < 0.165), all_hair)
    nape = nape * np.clip(0.80 * (top @ lw) / (nape @ lw), 0.6, 1.5)  # clipped short: darker, but the same man's
    g = ss(0.0, 0.15, dz - 0.25 * ry)[:, None]
    lock = (top * 0.55 + all_hair * 0.45) * (1 - g) + (nape * 0.75 + top * 0.8 * 0.25) * g
    lock = lock / (lock @ lw)[:, None] * np.minimum(lock @ lw, 0.80 * (tone @ lw))[:, None]
    mane = lock * np.exp(np.clip(l - near(l, one, 0.008), -0.40, 0.32))[:, None]
    # Skin beside and below the face: his own colour, the picture gives only its lines.
    side = 1 - ss(0.015, 0.062, ry) * ss(-0.45, 0.0, n[:, 2])
    side *= 1 - 0.45 * ear
    # The throat, from below the jaw to the collar: the pictures meet there with a flat patch and hard borders.
    chin = np.percentile(z[(ry > 0.062) & (x < 0.02) & (z > 1.47)], 1)
    jaw = chin + 0.006 + 0.60 * np.clip(0.070 - ry, 0, 0.09)
    throat = ss(0.006, -0.008, z - jaw)
    side = np.maximum(side, throat)
    # Cheeks: no eye, nose or mouth there, so whatever has a hard border or no colour is a fault of the pictures.
    top_z = q[:, 2].max()
    cheek = ss(0.038, 0.052, x) * ss(-0.02, 0.0, ry) * ss(-0.004, 0.010, z - jaw) * ss(top_z - 0.122, top_z - 0.140, z) * (1 - ear)
    under = 1 - 0.30 * ss(0.0, 0.7, -n[:, 2]) - 0.10 * ss(0.17, 0.23, dz)
    # What is neck and what is collar, by the surface and not by speckles
    low = ss(1.560, 1.545, z)
    part = near(sk * (1 - 0.9 * (cc @ lw < 0.33 * (tone @ lw))), one, 0.0105)
    sk = sk * (1 - low) + ss(0.40, 0.60, part) * low
    flesh = tone * 0.90 * (under * np.exp(np.clip(0.8 * (l - near(l, sk + 1e-4, 0.016)), -0.22, 0.18)))[:, None]
    smooth = tone * 0.90 * (under * np.exp(np.clip(0.5 * (l - near(l, sk + 1e-4, 0.010)), -0.07, 0.06)))[:, None]
    flesh = flesh + (smooth - flesh) * throat[:, None]
    skin_now = cc + (flesh - cc) * (side * sk)[:, None]
    sk = np.maximum(sk, ss(0.2, 0.6, cheek))
    warm = lambda v: np.log(np.maximum(v[..., 0], 4) / np.maximum(v[..., 2], 4))  # noqa: E731
    good = np.clip(1 - 2.5 * np.abs(warm(cc) - warm(tone)), 0.02, 1) * (z > jaw) * (z < top_z - 0.115) * (ry > -0.01)
    broad = np.minimum(near(l, good, 0.022), lt + 0.10)
    broad = broad + 0.5 * (np.maximum(broad, lt - 0.30) - broad)
    even = tone * np.exp(broad - lt + np.clip(l - near(l, one, 0.006), -0.10, 0.08))[:, None]
    skin_now = skin_now + (even - skin_now) * (0.85 * cheek)[:, None]
    # hair that was painted below the hairline becomes skin
    stray = (hr & (grown < 0.98)) * (1 - front)
    skin_now = skin_now + (flesh - skin_now) * (stray * side)[:, None]
    k = (grown * (1 - front) * (dz < 0.21))[:, None]
    out = skin_now * (1 - k) + mane * k
    # The collar beside the neck: neither white rim nor black holes
    cloth = (1 - sk) * (z < 1.56)
    calm = (cloth > 0.9) & (z < 1.47)
    dye = np.median(cc[calm], 0)
    off = np.abs(l - np.log(dye @ lw))
    edge = ss(0.02, 0.12, near(sk, one, 0.016))
    tie = (x < 0.045) & (n[:, 1] > 0.1)
    kc = cloth * edge * ~tie * ss(0.10, 0.32, off)
    plain = dye * np.exp(np.clip(l - near(l, one, 0.01), -0.2, 0.15))[:, None]
    out = out + (plain - out) * kc[:, None]
    if dye @ lw > 35:  # not the tank man's grey shirt: the inside of a collar is no brighter than the rest
        glare = cloth * edge * tie * ss(1.15, 1.45, (cc @ lw) / (dye @ lw))
        out = out + (1.12 * plain - out) * glare[:, None]
    # shade where the one goes into the other
    line = 4 * near(sk, one, 0.005) * (1 - near(sk, one, 0.005)) * low * (1 - grown)
    out = out * (1 - 0.28 * line)[:, None]
    c, skin, hair = c.copy(), skin.copy(), hair.copy()
    c[a] = out
    skin[a] = np.where(front > 0.5, sk, np.clip(sk + stray, 0, 1) * (1 - k[:, 0]))
    hair[a] = np.where(front > 0.5, hr, k[:, 0] > 0.5)
    return c, skin, hair


def even_light(got, p, hair, tone):
    """The lamp of the photographer taken out of his skin: one cheek white and the other black is what made him look
    like a mask, whatever light the game threw on him. Both halves get the same broad light, brows and lips stay."""
    from scipy.spatial import cKDTree
    lw = np.array([0.3, 0.59, 0.11])
    other = cKDTree(p).query(p * [-1, 1, 1], workers=2)[1]
    man = Around(p, np.zeros(len(p)), 0.003)
    skin = np.where(hair, 1e-4, 1.0)
    lt = np.log(tone @ lw)
    l = np.log(np.maximum(got @ lw, 3))
    hue = got / np.maximum(got @ lw, 3)[:, None]
    near = man.mean(l, skin, 0.010)[0]
    l1 = l + 0.92 * (0.5 * (near + near[other]) - near) * ~hair
    l1 = l1 - 0.85 * (man.mean(l1, skin, 0.026)[0] - lt) * ~hair
    l1 = np.where(l1 < lt - 0.55, lt - 0.55 - 0.45 * (lt - 0.55 - l1), l1) * ~hair + l * hair  # no brow of tar
    l1 = np.where(hair, l, np.minimum(l1, l + 0.45))
    top = lt + 0.06
    l1 = np.where(~hair & (l1 > top), top + 0.10 * np.tanh((l1 - top) * 3), l1)  # nothing on a face is white
    own = tone / (tone @ lw)
    for i in range(3):
        broad = man.mean(hue[:, i], skin, 0.008)[0]
        hue[:, i] += (0.35 * (broad + broad[other]) + 0.30 * own[i] - broad) * ~hair
    return hue * np.exp(l1)[:, None]


def new_face(body, c, q, nv, skin, hair, want, mid_y):
    """His face from the pictures made on his own head (tools/face_paint.py), in the skin tone of his neck and hands."""
    from face_paint import wear
    lw = np.array([0.3, 0.59, 0.11])
    a = np.nonzero((q[:, 8] > 0.05) & (q[:, 11] > 1.44) & (np.abs(q[:, 10]) < 0.13))[0]
    p, n = q[a, 10:13].astype(float), np.stack([nv[a, 0], nv[a, 2], -nv[a, 1]], 1)
    got, sure = wear(body.replace('_lod1', ''), p, n)
    ry, z = q[a, 1] - mid_y, q[a, 2]
    chin = np.percentile(z[(ry > 0.062) & (np.abs(q[a, 0]) < 0.02) & (z > 1.47)], 1)
    jaw = chin + 0.004 + 0.60 * np.clip(0.070 - ry, 0, 0.09)
    front = (sure > 0.9) & (n[:, 2] < -0.6) & (z > jaw + 0.01) & (z < q[:, 2].max() - 0.10)
    tone = np.median(got[front], 0)
    gain = (want / tone) ** 0.85
    got = got * gain
    tone = tone * gain
    # the light of the pictures: wide shade and gloss are none of his
    l = np.log(np.maximum(got @ lw, 3))
    flesh = ss(0.55, 0.75, (got @ lw) / (tone @ lw)) + 1e-4
    rest = Around(p, np.zeros(len(a)), 0.003)
    wide = rest.mean(l, flesh, 0.018)[0]
    one0 = np.ones(len(a))
    lt = np.log(tone @ lw)
    l2 = l - 0.75 * np.clip(wide - lt, -0.7, 0.5) * np.maximum(flesh, 0.8 * (rest.mean(flesh, one0, 0.02)[0] > 0.6))
    l2 = np.where(l2 > lt + 0.10, lt + 0.10 + 0.22 * np.tanh((l2 - lt - 0.10) * 2.5), l2)
    got = got * np.exp(l2 - l)[:, None]
    got = even_light(got, p, hair[a], tone)
    # Painted like the rest of the game: shade in the hollows, weather on nose, cheeks and ears, a beard of some days,
    # and eyes that do not shine out of the face.
    from face_paint import EYES, SPAN, Head, shape
    who = body.replace('_lod1', '')
    man = Head(who)
    deep = shape(man, p) * ss(0.0, 0.5, -n[:, 2])
    got = got * np.exp(-0.62 * np.clip(deep, -0.12, 0.9) * (0.35 + 0.65 * flesh))[:, None]
    x0, x1, ey = EYES[who]
    eye_y = man.mid[1] + (0.5 - ey / 1000) * SPAN
    ex = [(0.5 - x / 1000) * SPAN for x in (x0, x1)]  # the picture's left is his right
    dx = np.minimum(abs(p[:, 0] - ex[0]), abs(p[:, 0] - ex[1]))
    dy = p[:, 1] - eye_y
    ahead = ss(0.1, 0.5, -n[:, 2])
    ball = np.exp(-((dx / 0.0125) ** 4 + (dy / 0.0058) ** 4)) * ahead
    lum = np.maximum(got @ lw, 1)
    top = (tone @ lw) * 0.60
    got = got * (1 + (np.minimum(1, top / lum) - 1) * ball)[:, None]
    socket = np.exp(-((dx / 0.024) ** 2 + ((dy - 0.003) / 0.013) ** 2)) * ahead * (1 - ball)
    got = got * (1 - socket[:, None] * [0.20, 0.25, 0.25])
    r = np.random.default_rng(sum(map(ord, who)))
    nose = eye_y - 0.036
    red = np.exp(-((p[:, 0] / 0.014) ** 2 + ((p[:, 1] - nose) / 0.014) ** 2)) * ahead + 0.65 * np.exp(-(((abs(p[:, 0]) - 0.043) / 0.017) ** 2 + ((p[:, 1] - nose - 0.002) / 0.017) ** 2)) + 0.6 * (abs(p[:, 0]) > 0.078) * (z > jaw)
    got = got * (1 + (red * flesh * r.uniform(0.5, 1.0))[:, None] * [0.05, -0.13, -0.15])
    mouth = nose - 0.030
    edge = nose - 0.014 + 0.028 * ss(0.030, 0.075, abs(p[:, 0]))  # from the lip in a curve up to the ear
    beard = ss(edge + 0.012, edge - 0.012, p[:, 1]) * ss(-0.030, 0.010, ry) * ss(-0.03, 0.0, z - jaw) * (1 - np.exp(-((p[:, 0] / 0.027) ** 4 + ((p[:, 1] - mouth) / 0.0085) ** 4)))
    dots = np.random.default_rng(3).standard_normal(len(a))
    speck = np.exp(0.16 * dots)
    # weather: patches a finger wide, redder or paler, none of them with an edge
    blot = rest.mean(dots, one0, 0.0045)[0]
    blot = np.clip(blot / max(blot.std(), 1e-6), -2.2, 2.2) * flesh * (1 - ball)
    got = got * (1 + blot[:, None] * [0.020, 0.045, 0.050])
    days = {'su_medic_b': 0.0, 'de_crew': 0.05, 'su_rifleman_pilotka': 0.05}.get(who, r.uniform(0.10, 0.42))
    grey = (got @ lw)[:, None] * [0.92, 0.88, 0.84]
    got = got + (grey * 0.62 * speck[:, None] - got) * (beard * days * flesh)[:, None]
    k = sure * ss(-0.012, 0.008, z - jaw)
    # what no picture saw of his hair takes its colour from what they did
    mane = hair[a] & (k > 0.8) & (l < lt - 0.25)
    old = c[a].copy()
    dark = hair[a] & (z > 1.55)
    if mane.sum() > 200 and dark.sum() > 200:
        old = np.where(dark[:, None], old * np.clip(np.median(got[mane], 0) / np.maximum(np.median(old[dark], 0), 3), 0.3, 2.5), old)
    # his neck, one skin with the face
    low = np.nonzero((skin > 0.6) & (q[:, 6] < 0.5) & (q[:, 11] > 1.38) & (np.abs(q[:, 10]) < 0.13))[0]
    c = c.copy()
    nk = q[low, 2] < chin
    if nk.sum() > 200:
        fix = np.clip(tone * 0.86 / np.maximum(np.median(c[low][nk], 0), 4), 0.6, 1.6)
        c[low] = c[low] * (1 + (fix - 1) * skin[low][:, None])
        under = skin[a] > 0.6
        old = np.where((under & ~dark)[:, None], old * fix, old)
    c[a] = old + (got - old) * k[:, None]
    # One clean line where the collar begins: no torn rim, no speck of cloth on his throat, and the shade in there.
    j = np.nonzero((q[:, 6] < 0.5) & (q[:, 2] > 1.38) & (q[:, 2] < 1.60) & (np.abs(q[:, 10]) < 0.12))[0]
    skin = skin.copy()
    s0 = skin[j]
    man = Around(q[j, 10:13].astype(float), np.zeros(len(j)), 0.003)
    one = np.ones(len(j))
    zone = ss(0.20, 0.45, q[j, 13]) * ss(1.60, 1.57, q[j, 2]) * ~hair[j]
    s1 = ss(0.42, 0.62, man.mean(s0, one, 0.0125)[0]) - s0
    s1 = s0 + s1 * np.where(s1 > 0, ss(1.60, 1.57, q[j, 2]) * (~hair[j] | (q[j, 2] < 1.53)), zone)  # an island of cloth in skin is skin
    more, less = np.clip(s1 - s0, 0, 1)[:, None], np.clip(s0 - s1, 0, 1)[:, None]
    dye = np.median(c[j][(s0 < 0.1) & (q[j, 2] < 1.47)], 0)
    grain = np.exp(np.clip(np.log(np.maximum(c[j] @ lw, 3)) - man.mean(np.log(np.maximum(c[j] @ lw, 3)), one, 0.006)[0], -0.08, 0.08))[:, None]
    cj = c[j] * (1 - more) + tone * 0.80 * grain * more
    cj = cj * (1 - less) + dye * 0.8 * grain * less
    calm = np.stack([man.mean(cj[:, i], s1 + 1e-4, 0.006)[0] for i in range(3)], 1)
    cj = cj + (calm - cj) * (0.75 * s1 * ss(1.53, 1.50, q[j, 2]))[:, None]
    deep = man.mean(1 - s1, one, 0.013)[0] * s1 * zone
    c[j] = cj * (1 - 0.75 * np.clip(deep, 0, 0.6))[:, None]
    skin[j] = s1
    return c, skin


def noise(p, cell, seed):
    """Smooth lumps so many metres wide, -1..1, the same from every side."""
    g = np.random.default_rng(seed).standard_normal((48, 48, 48)).astype(np.float32)
    at = (p / cell) % 48
    return np.clip(ndimage.map_coordinates(g, at.T, order=1, mode='grid-wrap') * 0.8, -1, 1)


def worn(c, q, cloth, boots, low, arm, near, kind):
    """What months at the front do to a uniform, each thing where it happens: seams, pocket edges and folds rubbed pale,
    grime along them, elbows, seat and knees polished and then dirty, sweat under the arms and down the back, earth from
    the hem of the trousers up, dust and scratches on the boots."""
    lw = np.array([0.3, 0.59, 0.11])
    if kind[:2] == 'de':  # the pictures give wool too coarse a grain: smooth cloth, with its seams left sharp
        g = np.log(np.maximum(c @ lw, 3))
        soft = near.mean(g, cloth + 1e-6, 0.0035)[0]
        c = c * np.exp(-0.62 * np.clip(g - soft, -0.16, 0.16) * cloth)[:, None]
    p = q[:, 10:13].astype(float)  # as he stands in the game: y up, he looks to -z
    y = p[:, 1]
    r = sum(map(ord, kind))
    big, mid, small = noise(p, 0.055, r), noise(p, 0.017, r + 1), noise(p, 0.0048, r + 2)
    l = np.log(np.maximum(c @ lw, 3))
    w = cloth + 1e-6
    cut = np.clip(near.mean(l, w, 0.004)[0] - l, 0, 1)  # the dark line of a seam or an edge
    beside = near.mean(cut, w, 0.0055)[0]
    crest = np.clip(near.mean(l, w, 0.006)[0] - near.mean(l, w, 0.02)[0], 0, 0.5)
    rub = np.clip(beside * 6.0, 0, 1) * (0.55 + 0.45 * mid) + crest * 1.6 * (0.6 + 0.4 * big)
    crew = 0.30 if kind == 'de_crew' else 0.55 if 'crew' in kind else 1.0
    # buttons and thread no brighter than dull metal
    mid_l = near.mean(l, w, 0.03)[0]
    glare = np.clip(l - mid_l - 0.16, 0, 2) * cloth
    c = c * np.exp(-1.05 * glare)[:, None]
    pale = np.array([1.34, 1.27, 1.12]) if kind[:2] == 'de' else np.array([1.30, 1.25, 1.14])
    c = c * (1 + (pale - 1) * (np.clip(rub, 0, 1) * cloth * crew)[:, None])
    c = c * np.exp(-0.9 * np.clip(cut, 0, 0.5) * cloth)[:, None]
    # grime: brown and darker, in patches
    knee = np.exp(-((y - 0.50) / 0.075) ** 2) * ss(0.02, -0.03, p[:, 2]) * low
    elbow = np.exp(-((y - 1.13) / 0.06) ** 2) * (arm > 0.5) * ss(-0.02, 0.03, p[:, 2])
    seat = np.exp(-((y - 0.86) / 0.07) ** 2) * ss(0.02, 0.06, p[:, 2]) * (arm < 0.3)
    cuff = np.exp(-((y - q[arm > 0.5, 11].min()) / 0.16) ** 2 * 1.3) * (arm > 0.5) if (arm > 0.5).any() else 0
    collar = np.exp(-((y - 1.50) / 0.035) ** 2) * (arm < 0.3)
    leg = ss(0.62, 0.34, y) * low
    dirt = np.clip(0.75 * knee + 0.65 * elbow + 0.45 * seat + 0.35 * cuff + 0.35 * collar + 0.70 * leg + 0.16, 0, 1)
    dirt = np.clip(dirt * (0.62 + 0.55 * big + 0.35 * mid + 0.18 * small) * 1.15, 0, 0.85)
    earth = np.array([0.155, 0.122, 0.085]) * 255
    lum = np.exp(l - near.mean(l, w, 0.02)[0])[:, None]
    c = c + (earth * np.clip(lum, 0.5, 1.6) - c) * (dirt * 0.62 * cloth * crew)[:, None]
    # sweat dried in: a darker field with a pale rim of salt
    d = np.minimum(np.hypot((np.abs(p[:, 0]) - 0.15) / 0.055, (y - 1.27) / 0.085), np.where(p[:, 2] > 0.03, np.hypot(p[:, 0] / 0.07, (y - 1.30) / 0.12), 9)) + 0.22 * big + 0.1 * mid
    c = c * (1 - 0.15 * ss(1.15, 0.45, d) * cloth)[:, None]
    c = c * (1 + 0.05 * np.exp(-((d - 1.12) / 0.10) ** 2) * cloth)[:, None]
    # the dye itself has faded unevenly
    c = c * np.exp((0.085 * big + 0.06 * mid + 0.045 * small) * cloth)[:, None]
    c = c * (1 + np.array([0.05, 0.0, -0.06]) * (noise(p, 0.11, r + 3) * cloth)[:, None])
    # boots: brown where the black is worn off, dust in the creases, earth round the sole
    scuff = ss(0.25, 0.8, mid + 0.4 * small) * ss(0.02, 0.10, crest + 0.35 * np.exp(-((y - 0.07) / 0.05) ** 2))
    dust = np.clip(ss(0.17, 0.02, y) * 0.75 + 0.16, 0, 1) * np.clip(0.55 + 0.6 * big + 0.4 * small, 0, 1)
    c = c + (np.array([92.0, 70, 50]) - c) * (0.45 * scuff * boots)[:, None]
    c = c + (np.array([104.0, 88, 66]) * np.clip(lum, 0.6, 1.5) - c) * (0.60 * dust * boots)[:, None]
    return c


def paint(body):
    g = Glb(RAW + body + '.glb')
    pr = [p for m in g.doc['meshes'] for p in m['primitives']][0]
    at = {k: np.array(g.view(i)) for k, i in pr['attributes'].items()}
    tri = np.array(g.view(pr['indices'])).reshape(-1, 3).astype(np.int64)
    ims = []
    for im in g.doc['images']:
        v = g.doc['bufferViews'][im['bufferView']]
        ims.append(Image.open(io.BytesIO(bytes(g.bin[v.get('byteOffset', 0):][:v['byteLength']]))).convert('RGB'))
    mt = g.doc['materials'][0]
    tex = lambda i: ims[g.doc['textures'][i]['source']]  # noqa: E731
    col = tex(mt['pbrMetallicRoughness']['baseColorTexture']['index'])
    nrm = tex(mt['normalTexture']['index'])
    n = col.size[0]
    raw = np.asarray(col, np.float32)
    names = [g.doc['nodes'][i]['name'] for i in g.doc['skins'][0]['joints']]
    w = at['WEIGHTS_0'].astype(float)
    w /= w.sum(1, keepdims=True)
    share = lambda test: sum(np.where(np.isin(at['JOINTS_0'][:, k], [i for i, b in enumerate(names) if test(b)]), w[:, k], 0) for k in range(4))  # noqa: E731
    hand = share(lambda b: b[:4] == 'hand' or b[0] == 'f' and b[1].isdigit())
    arm = share(lambda b: 'arm' in b)
    head = share(lambda b: b == 'head')
    foot = share(lambda b: b[:4] == 'foot')
    neck = share(lambda b: b in ('neck', 'head'))
    # glTF turns v round
    p = np.stack([at['TEXCOORD_1'][:, 0], at['TEXCOORD_2'][:, 0], 1.0 - at['TEXCOORD_1'][:, 1]], 1).astype(float)
    nn = np.zeros_like(p)
    f = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
    key = np.unique(np.round(p * 5000).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    for k in range(3):
        np.add.at(nn, tri[:, k], f)
    tot = np.zeros((key.max() + 1, 3))
    np.add.at(tot, key, nn)
    nn = tot[key]
    nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-12)
    rest = at['POSITION'].astype(float)
    vals = np.concatenate([p, nn, np.stack([hand, arm, head, foot], 1), rest, neck[:, None]], 1).astype(np.float32)
    # The trousers under the tunic wear the same paint as the cloth below them: that cloth has the last word.
    tx, hit = raster(at['TEXCOORD_0'], tri[np.argsort(-p[tri, 2].mean(1), kind='stable')], vals, n)
    k = hit > 0
    q = tx[k]
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    nv = q[:, 3:6] / np.maximum(np.linalg.norm(q[:, 3:6], axis=1, keepdims=True), 1e-6)
    hand, arm, head, foot = q[:, 6] > 0.5, q[:, 7], q[:, 8], q[:, 9]
    throat = q[:, 13]
    c = raw[k]
    cell = 0.006
    dark = c.max(1) < 9
    new, total = np.zeros_like(c), np.zeros(len(c))
    brow = (z > z.max() - 0.15) & (z < z.max() - 0.05)
    mid_y = (y[brow].min() + y[brow].max()) / 2
    is_head = head > 0.5
    for side, a, d, n3 in (('front', x, y, nv[:, 1]), ('back', x, -y, -nv[:, 1]), ('side', y, np.abs(x), np.abs(nv[:, 0]))):
        v = View(sheet_of(body.replace('_lod1', '')), side)
        # what hides behind a sleeve or a leg; from the side the arms are elsewhere in the picture
        ia, iz = (a / cell + 120).astype(int).clip(0, 239), (z / cell).astype(int).clip(0, 319)
        far = np.full((240, 320), -9.0)
        them = arm < 0.4 if side == 'side' else np.ones(len(x), bool)
        np.maximum.at(far, (ia[them], iz[them]), d[them])
        s = ss(0.10, 0.75, n3) ** 2 * (1 - ss(0.02, 0.045, far[ia, iz] - d)) * ~hand
        if side == 'side':  # there the sleeve lies over the tunic from the armpit to the hip
            s = s * np.where(is_head, 1.0, np.where(z < 0.80, 0.7, 0.0) * (arm < 0.1))
        if side == 'side':  # on his face the front picture speaks alone: two mixed give him two mouths
            s = s * np.where(is_head, 1 - ss(0.12, 0.45, nv[:, 1]), 1.0)
        elif side == 'front':
            s = np.where(is_head & (z > z.max() - 0.26), np.maximum(s, ss(0.16, 0.36, n3) * (1 - ss(0.02, 0.045, far[ia, iz] - d))), s)
        u, t = v.at(x, y, z, mid_y)
        if side == 'front':
            slip = register(v, u, t, z, c, (s > 0.3) & ~dark)
        if side != 'side':
            u, t = u + np.interp(z, slip[0], slip[1]) * (1 if side == 'front' else -1), t + np.interp(z, slip[0], slip[2])
        got, inside = v.look(u, t)
        # the three pictures do not agree on the dye: the front one says what the trousers look like
        leg = (z > 0.40) & (z < 0.78) & (arm < 0.1) & (s > 0.3)
        if side == 'front':
            dye = np.median(got[leg], 0) if leg.sum() > 200 else None
        elif dye is not None and leg.sum() > 200:
            r = np.clip(dye / np.maximum(np.median(got[leg], 0), 4), 0.4, 2.2)
            got = got * (1 + (r - 1) * (ss(0.36, 0.40, z) * (1 - ss(0.78, 0.84, z)) * (arm < 0.3))[:, None])
        # and the same skin and hair under all three lamps
        for w, lo, hi in ((is_head & (z < z.max() - 0.13), 0.6, 1.6), (is_head & (z > z.max() - 0.13), 0.75, 1.1)):
            both = w & (s > 0.03) & (total > 0.03)
            if side != 'front' and both.sum() > 300:
                r = np.median(new[both] / total[both][:, None], 0) / np.maximum(np.median(got[both], 0), 4)
                got = np.where(w[:, None], got * np.clip(r, lo, hi), got)
        s = s * inside + 1e-9
        new += got * s[:, None]
        total += s
    # Below the collar the pictures made on his own body have the word (tools/cloth_paint.py): there every pocket, button
    # and fold lies where it is modelled.
    from cloth_paint import wear as dressed
    his, sure = dressed(body.replace('_lod1', ''), q[:, :3].astype(float), nv)
    below = ss(1.56, 1.50, z) * (~is_head) * ~hand * ~((c[:, 0] - c[:, 1] > 26) & (z > 1.36))  # not his throat
    new = new * (1 - below)[:, None] + his * (sure * below)[:, None]
    total = total * (1 - below) + sure * below
    total = np.where(total < 1e-6, 0, total)
    seen = ss(0.02, 0.22, total)
    new /= np.maximum(total, 1e-6)[:, None]
    # raw colour to the picture's tone, zone by zone
    dead = c.max(1) < 9
    fix = c.copy()
    pink = c[:, 0] - c[:, 1] > 26  # the raw model's skin; its hair is pale straw
    zone = np.where(head > 0.5, np.where(pink, 0, 4), np.where(z > 0.86, 1, np.where(z > 0.36, 2, 3)))
    for i in range(5):
        a = (zone == i) & (seen > 0.6) & ~dead
        if a.sum() > 200:
            r = np.median(new[a], 0) / np.maximum(np.median(c[a], 0), 3)
            fix[zone == i] *= np.clip(r, 0.35, 1.7)
    for i in range(5):  # what the raw model left black
        a = zone == i
        if (a & ~dead).any():
            fix[a & dead] = np.median(fix[a & ~dead], 0) * 0.7
    c = fix * (1 - seen[:, None]) + new * seen[:, None]
    kind = body.replace('_lod1', '').replace('_b', '')
    lum, hue = c.mean(1), c[:, 0] - c[:, 2]
    im = np.zeros((n, n), np.float32)

    def solid(m, r):
        im[:] = 0
        im[k] = m
        o = ndimage.gaussian_filter(im, r * n / 2048)
        b = ndimage.gaussian_filter(k.astype(np.float32), r * n / 2048)
        return (o / np.maximum(b, 1e-3))[k]
    # What is what
    skinny = (c[:, 0] > c[:, 1] * 1.10) & (hue > 22) & (lum > 60)
    tone = np.median(lum[is_head & skinny & (nv[:, 1] > 0.3)]) if (is_head & skinny).any() else 130
    crown = z > z.max() - 0.20 + 0.05 * ss(0.0, -0.06, y - mid_y)  # hair grows lower at the nape
    hair = is_head & crown & ((lum < tone * 0.62) | (hue < 20) & ((y < mid_y + 0.02) | (lum < tone * 0.9)) | (nv[:, 1] < -0.1) & (hue < 60) & (lum < tone * 0.95) | (nv[:, 2] > 0.75) & (z > z.max() - 0.06) | (y < mid_y - 0.035) & (z > z.max() - 0.165))
    hair = is_head & (solid(hair, 5.0) > 0.5)
    own = np.median(c[(z > 1.0) & (z < 1.35) & (arm < 0.1)], 0)
    pinker = (c[:, 0] > c[:, 1] * max(1.12, 1.16 * own[0] / own[1])) & (hue > 24)  # than his own cloth: a khaki collar is no neck
    skin = (is_head & ~hair) | hand | ((throat > 0.3) & (q[:, 11] > 1.475) & (nv[:, 2] < -0.35)) | (skinny & pinker & (z > 1.44) & (np.abs(x) < 0.09) & ((throat > 0.5) | (nv[:, 1] > 0.0) & (np.abs(x) < 0.055))) | ((throat > 0.6) & ~hair & (nv[:, 1] > 0.1) & (np.abs(x) < 0.06))
    # the first hands left a pink stump inside the cuffs
    # (told from warm khaki by the man's own cloth, and only near the hand)
    wrist = q[:, 11] < (q[hand, 11].max() if hand.any() else 0.0) + 0.07
    stump = (arm > 0.3) & ~hand & wrist & (c[:, 0] > c[:, 1] * max(1.12, 1.10 * own[0] / own[1])) & (c[:, 0] - c[:, 2] > 14)
    boots = (z < (0.17 if kind == 'de_crew' else 0.37)) & (lum < 78) | (z < (0.12 if kind == 'de_crew' else 0.31)) & ~hand & (arm < 0.3) | (foot > 0.5)
    skin = np.where(hand, 1.0, np.where(is_head, ss(0.2, 0.8, solid(skin, 5.0)), ss(0.4, 0.6, solid(skin, 7.0))))
    boots = ss(0.4, 0.6, solid(boots, 3.0)) * (z < 0.45)
    stump = ss(0.15, 0.4, solid(stump, 5.0)) * (arm > 0.3) * ~hand
    sleeve = (arm > 0.5) & (stump < 0.05) & ~hand
    c = c + (np.median(c[sleeve], 0) * 0.92 - c) * stump[:, None]
    cloth = (1 - skin) * (1 - boots) * ~hair * ~is_head
    hem = {'de_crew': 0.98, 'su_crew': 0.98}.get(kind, 0.0)
    if not hem:  # the tunic ends where the cloth's piece ends: the legs carry no weight above
        hem = 0.80
    low = z < hem
    dyes = CLOTH.get(kind, CLOTH[kind[:2]])
    lw = np.array([0.3, 0.59, 0.11])
    for sel, want in ((~low, dyes[0]), (low, dyes[1])):
        a = sel & (cloth > 0.9) & (seen > 0.5)
        if a.sum() < 100:
            continue
        now = np.median(c[a], 0)
        want = np.array(want) * 255
        even = (c @ lw)[:, None] * now / (now @ lw)
        off = np.abs(c / np.maximum(c @ lw, 6)[:, None] - now / (now @ lw)).max(1)
        if kind[:2] == 'su' and kind != 'su_officer':  # nothing on these but khaki; what looked redder was the light
            off = np.where(c[:, 0] > c[:, 1] * 1.7, off, 0.0)
        plain = (1 - ss(0.16, 0.34, off)) * ss(0.35, 0.6, (c @ lw) / (now @ lw))  # not the collar, badges, buttons
        k2 = (cloth * sel * plain)[:, None]
        dyed = (c * 0.12 + even * 0.88) * want / now
        c = c * (1 - k2) + dyed * k2
        rest_k = (cloth * sel * (1 - plain))[:, None]
        c = c * (1 - rest_k) + c * (want @ lw) / (now @ lw) * rest_k
    # The pictures were lit from above: their shadows and blotches lay on the cloth like camouflage, wherever the
    # man turned. What is wider than a fold is evened out, seams, pockets, buttons and fine creases stay.
    piece = np.where(arm > 0.5, np.where(q[:, 10] < 0, 1, 2), np.where(low, np.where(q[:, 10] < 0, 3, 4), 0))
    skin3 = Around(q[:, 10:13].astype(float), piece, 0.005)
    lum = np.maximum(c @ lw, 3.0)
    good = cloth * (0.08 + seen) * (lum > 14)
    wide = np.maximum(skin3.mean(np.log(lum), good, 0.045)[0], 0.5)
    fold = skin3.mean(np.log(lum), good, 0.010)[0]
    mean = np.zeros(len(c))
    for i in range(5):
        a = (piece == i) & (cloth > 0.9) & (seen > 0.4)
        a = a if a.sum() > 200 else (cloth > 0.9) & (low == (i > 2))
        mean[piece == i] = np.median(np.log(lum[a])) if a.any() else 4.0
    for one, two in ((1, 2), (3, 4)):  # both sleeves and both legs alike
        m = 0.5 * (mean[piece == one][:1].sum() + mean[piece == two][:1].sum())
        mean[(piece == one) | (piece == two)] = m
    known = ss(0.18, 0.60, total)  # where a picture only grazed him, its folds are smears
    even = mean + 0.30 * np.clip(wide - mean, -0.8, 0.8) + (0.25 + 1.05 * known) * np.clip(fold - wide, -0.7, 0.22) + (0.15 + 1.05 * known) * np.clip(np.log(lum) - fold, -1.2, 0.8)
    for _ in range(2):  # and no side of him darker than another
        even -= 0.75 * (skin3.mean(even, cloth + 1e-6, 0.07)[0] - mean)
    c = c * np.exp((even - np.log(lum)) * cloth)[:, None]
    for sel, want in ((~low, dyes[0]), (low, dyes[1])):  # one vat of dye, badges and collars left out
        want = np.array(want)
        l = np.maximum(c @ lw, 1.0)[:, None]
        off = np.abs(c / l - want / (want @ lw)).max(1)
        c = c + (want / (want @ lw) * l - c) * (0.85 * cloth * sel * (1 - ss(0.22, 0.36, off)))[:, None]
    # Between the legs and under the tunic no picture reaches: plain cloth, a shade darker, not smears
    inside = (cloth * low * ss(0.60, 0.66, z) * (1 - ss(0.02, 0.10, total)))[:, None]
    c = c + (np.array(dyes[1]) * 255 * 0.72 - c) * inside
    # Boots: the lamps' reflections are no part of the leather, and the foot is of the same hide as the shaft.
    leather = boots > 0.5
    if leather.sum() > 500:
        lb = np.maximum(c @ lw, 3.0)
        calf = leather & (z > 0.20)
        base = np.median(c[calf if calf.sum() > 300 else leather], 0)
        wide, _ = skin3.mean(np.log(lb), boots * (lb < np.median(lb[leather]) * 2.0) + 1e-6, 0.03)
        d = np.log(lb) - wide
        d = np.where(d > 0.25, 0.25 + 0.25 * np.tanh((d - 0.25) * 1.5), np.maximum(d, -0.9))
        tone = np.log(base @ lw) + 0.25 * np.clip(wide - np.log(base @ lw), -0.6, 0.6) + d * (0.35 + 0.5 * known)
        hide = (c / lb[:, None] * 0.35 + base / (base @ lw) * 0.65) * np.exp(tone)[:, None]
        c = c + (hide - c) * boots[:, None]
    c = worn(c, q, cloth, boots, low, arm, skin3, kind)
    face = (skin > 0.9) & (head > 0.5) & (seen > 0.6)
    if face.any():
        gain = np.array(FACE_TONE) * 255 / np.median(c[face], 0)
        gain = 1 + (gain - 1) * 0.9
        c = c * (1 - skin[:, None]) + c * gain * skin[:, None]
        shine = np.maximum(c @ lw, 1.0) / max(np.median(c[face] @ lw), 5.0)  # the lamps' gloss is no part of him
        dull = np.where(shine > 1.05, (1.05 + 0.2 * np.tanh((shine - 1.05) * 2.0)) / shine, 1.0)
        c = c * np.where(skin > 0.5, dull, 1.0)[:, None]
        crop = hair * (1 - skin)  # the same lamps shone on his hair
        c = c * (1 - crop[:, None]) + c * gain * np.array([0.92, 1.0, 1.04]) * crop[:, None]
        tone = np.median(c[face], 0) * 0.93
        h = np.median(c[hand], 0) if hand.any() else tone
        c = np.where(hand[:, None], c * tone / np.maximum(h, 4), c)
    c = c * (1 - boots[:, None] * np.array([0.32, 0.36, 0.40]))
    if hair.any():  # what no picture showed of the hair takes the colour of the rest
        good = hair & (seen > 0.8) & (hue > 16)
        if good.sum() > 200:
            want = np.median(c[good], 0)
            odd = hair & ~good
            want = want * min(1.0, np.median(c[hair] @ lw) / max(want @ lw, 5))
            new = want * np.clip((c @ lw) / max(np.median(c[odd] @ lw), 5), 0.75, 1.15)[:, None]
            c = c + (new - c) * (solid(odd, 9.0) * hair * 0.8)[:, None]  # no line between the pictures
    if face.any():  # the raw skin inside the collar is too pale
        have = np.median(c[face], 0) * 0.82
        k3 = skin * ~hand * (1 - ss(0.3, 0.8, seen)) * (z < z.max() - 0.18)
        c = c + (have * np.clip((c @ lw) / (have @ lw), 0.86, 1.05)[:, None] - c) * k3[:, None]
    c, skin, hair = tidy_head(c, q, nv, skin, hair, hand, seen, mid_y)
    want = np.array(FACE_TONE) * 255
    c, skin = new_face(body, c, q, nv, skin, hair, want, mid_y)
    cloth = cloth * (1 - skin)
    c = np.clip(c, 0, 250)
    out = np.zeros((n, n, 3), np.float32)
    out[k] = c
    if 'medic' in body:  # the Geneva armband, on his left arm at rest
        rx, ry, rz = q[:, 10], q[:, 11], q[:, 12]
        on = ((arm > 0.6) & (rx < 0) & ~hand) * ss(0.050, 0.046, np.abs(ry - 1.262))
        turn = np.abs(rz) + 9 * (rx > -0.185)
        cross = ((turn < 0.0105) & (np.abs(ry - 1.262) < 0.032)) | ((turn < 0.032) & (np.abs(ry - 1.262) < 0.0105))
        fold = np.clip(c @ lw / max(np.median(c[arm > 0.6] @ lw), 5), 0.7, 1.25)[:, None]
        linen = np.where(cross[:, None], [142.0, 24.0, 22.0], [196.0, 190.0, 174.0]) * fold
        c = np.clip(c + (linen - c) * on[:, None], 0, 250)
        cloth = cloth * (1 - on)
        out[k] = c
    ao = np.asarray(Image.open(RAW + body + '_ao.png').convert('L').resize((n, n), Image.BICUBIC), np.float32)[k] / 255
    mask = np.zeros((n, n, 3), np.float32)
    mask[k] = np.stack([skin, cloth * ~low, cloth * low], 1) * 255
    settled = np.zeros((n, n, 3), np.float32)
    settled[k] = mask[k]
    ao = np.where(hand, 0.92, np.maximum(ao, np.where(z > 1.42, 0.6, 0.25)))
    rough = 0.94 * cloth + 0.70 * skin + 0.56 * boots + 0.8 * hair
    aux = np.ones((n, n, 3), np.float32) * 255
    aux[k] = np.stack([ao, np.clip(rough, 0.3, 1), boots], 1) * 255
    # No black line round the pieces from afar
    near = ndimage.distance_transform_edt(~k, return_distances=False, return_indices=True)
    out, mask, aux = (a[near[0], near[1]] for a in (out, mask, aux))
    settle_collar(body, mask)
    # Fine relief of the weave and folds, from the picture itself
    base = np.asarray(nrm.resize((n, n), Image.LANCZOS), np.float32) / 127.5 - 1
    zz = out @ lw / 255
    fine = zz - ndimage.gaussian_filter(zz, 5 * n / 2048)
    gy, gx = np.gradient(ndimage.gaussian_filter(fine, 0.7))
    amt = 3.0 * (1 - 0.6 * mask[..., 0] / 255) * ndimage.binary_erosion(k, iterations=3)
    base[..., 0] -= gx * amt
    base[..., 1] += gy * amt
    base /= np.linalg.norm(base, axis=2, keepdims=True)
    to8 = lambda a: Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))  # noqa: E731
    to8(out).save(OUT + body + '_col.webp', quality=93, method=5)
    to8(mask).save(OUT + body + '_mask.webp', quality=90)
    to8(base * 127.5 + 127.5).save(OUT + body + '_nrm.webp', quality=94, method=5)
    to8(aux).resize((n // 2, n // 2), Image.LANCZOS).save(OUT + body + '_aux.webp', quality=92)
    for m in ('col', 'mask', 'nrm', 'aux'):
        import_as(OUT + body + '_' + m + '.webp', m == 'nrm')
    print('%-24s painted from the pictures %.0f%%  skin %.0f%%  boots %.0f%%' % (body, 100 * seen.mean(), 100 * skin.mean(), 100 * boots.mean()), flush=True)


if __name__ == '__main__':
    os.chdir(ROOT)
    todo = sys.argv[1:] or sorted(f[:-4] for f in os.listdir(RAW) if f.endswith('.glb'))
    for b in todo:
        paint(b)
        if len(sys.argv) > 1:
            paint(b + '_lod1')
