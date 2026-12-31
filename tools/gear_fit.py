"""Where every piece of equipment sits on every body: python tools/gear_fit.py [body ...]

Reads the finished bodies (assets/models/soldiers/<body>.glb) and the pieces (assets/models/gear/gear.glb),
writes data/gear_fit.json for scripts/units/gear.gd. Belts and straps are laid on the man's own surface;
pouches and bags are pushed out until their back touches it. Game axes: X right, Y up, he looks to -Z.
Angles go round him from the front (0) over his right side (90) to the back (180).
"""
import json
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from kit_table import PIECES, strip_of  # noqa: E402
from soldier_weights import Glb  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
MODELS = ROOT / 'assets/models/soldiers'
OUT = ROOT / 'data/gear_fit.json'
BELT_Y = 1.02
NUM = {'pelvis': 1, 'spine': 2, 'chest': 3, 'neck': 4, 'head': 5}

# piece in the game: (model, angle, height over the belt line, roll in degrees, extra distance)
BELTED = {
    'de_pouch_l': ('de_pouch', -37, -0.022, 0, 0), 'de_pouch_r': ('de_pouch', 37, -0.022, 0, 0),
    'de_pouch_mp_l': ('de_pouch_mp', -40, -0.085, 6, 0), 'de_pouch_mp_r': ('de_pouch_mp', 40, -0.085, -6, 0),
    'de_breadbag': ('de_breadbag', 118, -0.135, 0, 0), 'de_canteen': ('de_canteen', 138, -0.145, 4, 0.045),
    'de_mask': ('de_mask', 196, -0.075, 12, 0), 'de_spade': ('de_spade', -112, -0.215, 3, 0),
    'de_bayonet': ('de_bayonet', -96, -0.185, 3, 0.03), 'de_holster': ('de_holster', -66, -0.085, 4, 0),
    'de_mapcase': ('de_mapcase', 108, -0.165, 0, 0.026), 'de_medbag': ('de_medbag', 104, -0.17, 0, 0),
    'de_ammobox': ('de_ammobox', 62, -0.15, 0, 0),
    'su_pouch_l': ('su_pouch', -37, -0.02, 0, 0), 'su_pouch_r': ('su_pouch', 37, -0.02, 0, 0),
    'su_drumpouch': ('su_drumpouch', 58, -0.075, 0, 0), 'su_panbag': ('su_panbag', 168, -0.17, 0, 0),
    'su_gasbag': ('su_gasbag', -108, -0.175, 0, 0), 'su_canteen': ('su_canteen', 136, -0.125, 0, 0),
    'su_spade': ('su_spade', 104, -0.205, -3, 0), 'su_holster': ('su_holster', 68, -0.085, -4, 0),
    'su_mapcase': ('su_mapcase', -108, -0.175, 0, 0.026), 'su_medbag': ('su_medbag', -106, -0.175, 0, 0),
    'de_m24_1': ('de_m24', -13, 0.035, 14, -0.018), 'de_m24_2': ('de_m24', 12, 0.03, 10, -0.018),
    'de_bundle_1': ('de_bundle', 16, 0.03, 0, -0.05), 'de_bundle_2': ('de_bundle', -18, 0.03, 0, -0.05),
    'su_rgd33_1': ('su_rgd33', -13, -0.045, 5, -0.006), 'su_rgd33_2': ('su_rgd33', 13, -0.045, -4, -0.006),
    'su_bundle_1': ('su_bundle', 15, -0.05, 0, -0.03), 'su_bundle_2': ('su_bundle', -16, -0.05, 0, -0.03),
    'su_bottle_1': ('su_bottle', -72, -0.075, 4, 0), 'su_bottle_2': ('su_bottle', -86, -0.075, -3, 0),
}
BACK = {'de_pack': 1.235, 'de_aframe': 1.235, 'de_tent': 1.115, 'su_sidor': 1.235, 'su_coat': 1.33}
# headgear: how far its top stands over the skull, how far forward it sits, degrees it is tipped back
# (steel: how high its front edge lies over the tip of his nose, just clear of the brows)
HEAD = {'de_helmet': (0.053, 0.0, 0), 'de_medhelmet': (0.053, 0.0, 0), 'de_fieldcap': (0.028, 0.0, 4),
        'de_blackcap': (0.028, 0.0, 4), 'su_helmet36': (0.055, 0.0, 0),
        'su_helmet': (0.055, 0.0, 0), 'su_medhelmet': (0.055, 0.0, 0), 'su_pilotka': (0.022, 0.0, 3)}
# drawn round a head of ROUND metres (kit_handmade.py): how high its lower edge lies over the tip of his nose, in front and behind
HATS = {'de_cap': (0.080, 0.056), 'de_beret': (0.082, 0.056), 'su_cap': (0.080, 0.056), 'su_tanker': (0.074, 0.074),
        'su_capgreen': (0.080, 0.056), 'su_sailorcap': (0.084, 0.058)}
ROUND = (0.186, 0.226)


class Body:
    def __init__(self, path):
        g = Glb(path)
        names = [g.doc['nodes'][i]['name'] for i in g.doc['skins'][0]['joints']]
        pr = [p for m in g.doc['meshes'] for p in m['primitives']][0]
        at = {k: np.array(g.view(i)) for k, i in pr['attributes'].items()}
        self.p = at['POSITION'].astype(float)
        self.t = np.array(g.view(pr['indices'])).reshape(-1, 3).astype(int)
        w = at['WEIGHTS_0'].astype(float)
        w = w / w.sum(1, keepdims=True)
        self.w = np.zeros((len(self.p), 6))
        self.arm = np.zeros(len(self.p))
        for k in range(4):
            for i, n in enumerate(names):
                m = at['JOINTS_0'][:, k] == i
                if n in NUM:
                    self.w[m, NUM[n]] += w[m, k]
                elif n.startswith('thigh'):  # the skirt under the belt: a bag there stays with the hip
                    self.w[m, 1] += w[m, k]
                elif n.startswith(('upperarm', 'forearm', 'hand', 'f0', 'f1')):
                    self.arm[m] += w[m, k]
        trunk = self.t[(self.arm[self.t].max(1) < 0.55) & (self.p[self.t][:, :, 1].min(1) > 0.5)
                       & (self.w[self.t][:, :, 5].max(1) < 0.3)]
        self.trunk = self.p[trunk]
        self.skull = self.p[self.t[self.w[self.t][:, :, 5].min(1) > 0.4]]
        k = (self.arm < 0.3) & (self.p[:, 1] > 0.75)
        self.vp, self.vw = self.p[k], self.w[k]

    def hit(self, a, d, of=None):
        """The farthest point of the trunk (or of other triangles) along the ray from a in direction d, or None."""
        of = self.trunk if of is None else of
        v0, v1, v2 = of[:, 0], of[:, 1], of[:, 2]
        e1, e2 = v1 - v0, v2 - v0
        h = np.cross(d, e2)
        det = (e1 * h).sum(1)
        ok = np.abs(det) > 1e-12
        f = np.where(ok, 1 / np.where(ok, det, 1), 0)
        s = a - v0
        u = f * (s * h).sum(1)
        q = np.cross(s, e1)
        v = f * (q @ d)
        t = f * (e2 * q).sum(1)
        m = ok & (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6) & (t > 0)
        return a + d * t[m].max() if m.any() else None

    def carried(self, p, bones=(1, 2, 3)):
        """Two bones and their shares at a point."""
        i = np.argsort(((self.vp - p) ** 2).sum(1))[:12]
        w = self.vw[i].mean(0)
        w = np.array([w[b] for b in bones])
        if w.sum() < 1e-6:
            return [bones[-1], 1.0, 0, 0.0]
        k = np.argsort(-w)[:2]
        s = w[k] / w[k].sum()
        return [bones[k[0]], round(float(s[0]), 3), bones[k[1]], round(float(s[1]), 3)]


def way(a):
    a = math.radians(a)
    return np.array([math.sin(a), 0.0, -math.cos(a)])


def ring(b, y, n=40):
    """Points round the waist. Folds are bridged: a belt is tight."""
    mid = np.array([0.0, y, 0.0])
    pts = []
    for i in range(n):
        d = way(360.0 * i / n)
        r = max(np.linalg.norm(h - mid) if (h := b.hit(mid + np.array([0, dy, 0]), d)) is not None else 0.0 for dy in (-0.018, 0.0, 0.018))
        pts.append(r)
    r = np.array(pts)
    r = np.where(r < 0.05, np.median(r), r)
    for _ in range(4):
        r = np.maximum(r, 0.5 * (np.roll(r, 1) + np.roll(r, -1)))
    r = 0.25 * np.roll(r, 1) + 0.5 * r + 0.25 * np.roll(r, -1)
    return r + 0.003


def frame(out, roll=0.0):
    z = -out / np.linalg.norm(out)  # the piece looks to -Z, away from him
    y = np.array([0.0, 1.0, 0.0])
    x = np.cross(y, z)
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    c, s = math.cos(math.radians(roll)), math.sin(math.radians(roll))
    return np.stack([x * c + y * s, y * c - x * s, z])


def pushed(b, at, ax, size, sink=0.006):
    """How far along the outward way the back of a piece must stand to clear the body."""
    out = -ax[2]
    far = []
    for u in np.linspace(-0.36, 0.36, 4):
        for v in np.linspace(-0.4, 0.4, 5):
            o = at + ax[0] * u * size[0] + ax[1] * v * size[1]
            h = b.hit(o - out * 0.12, out)
            if h is not None:
                far.append((h - at) @ out)
    return (np.percentile(far, 88) if far else 0.0) - sink


def rows(ax, at):
    return [round(float(v), 5) for v in np.concatenate([ax[0], ax[1], ax[2], at])]


def strap(b, guide, off=0.0075):
    """Lays a line of [origin, way] on the body; bones by the cloth beneath."""
    pts = []
    for o, d in guide:
        o, d = np.array(o, float), np.array(d, float) / np.linalg.norm(d)
        near = [h for x in (-0.011, 0.0, 0.011) if (h := b.hit(o + [x, 0, 0], d)) is not None]  # its edges must clear the cloth too
        h = o + d * max((h - o) @ d for h in near) if near else None
        pts.append(h if h is not None else (pts[-1] if pts else np.array(o, float)))
    p = np.array(pts)
    d = np.array([np.array(q[1], float) / np.linalg.norm(q[1]) for q in guide])
    for _ in range(3):  # over the folds, not into them
        m = p.copy()
        m[1:-1] = 0.5 * (p[:-2] + p[2:])
        k = ((m - p) * d).sum(1)
        p = p + d * np.maximum(k, 0)[:, None]
    m = p.copy()
    m[1:-1] = 0.25 * p[:-2] + 0.5 * p[1:-1] + 0.25 * p[2:]
    p = m + d * off
    return [[round(float(v), 4) for v in np.concatenate([a, n])] + b.carried(a) for a, n in zip(p, d)]


def over(x, front_y, back_y, n=34, x_front=None, x_back=None):
    """From the front of the trunk over the shoulder and down the back."""
    xf, xb = x if x_front is None else x_front, x if x_back is None else x_back
    g = []
    top = 1.30
    for t in np.linspace(0, 1, n // 3 + 1)[:-1]:
        g.append(((xf + (x - xf) * t, front_y + (top - front_y) * t, 0.0), (0, 0, -1)))
    for a in np.linspace(0, math.pi, n // 2 + 1):
        g.append(((x, top, 0.0), (0, math.sin(a), -math.cos(a))))
    for t in np.linspace(0, 1, n // 3 + 1)[1:]:
        g.append(((x + (xb - x) * t, top + (back_y - top) * t, 0.0), (0, 0, 1)))
    return g


def fit(name, sizes):
    b = Body(MODELS / (name + '.glb'))
    f = {}
    side = name[:2]
    n = 40
    r = ring(b, BELT_Y, n)
    on_belt = b.carried(np.array([0, BELT_Y, -r[0]]), (1, 2))
    belt = []
    for i in range(n):
        d = way(360.0 * i / n)
        t = way(360.0 * (i + 1) / n) * r[(i + 1) % n] - way(360.0 * (i - 1) / n) * r[i - 1]
        nn = np.cross(np.array([0, 1.0, 0]), t)
        nn /= np.linalg.norm(nn)
        nn *= np.sign(nn @ d)
        belt.append([round(float(v), 4) for v in np.concatenate([d * r[i] + [0, BELT_Y, 0], nn])] + on_belt)
    f[side + '_belt'] = {'path': [belt], 'closed': True, 'w': 0.045 if side == 'de' else 0.04, 't': 0.0035, 'uv': strip_of(side + '_belt'), 'rep': 0.5}
    f[side + '_belt']['also'] = [side + '_buckle']
    plate = 0.062 if side == 'de' else 0.052
    front = np.array(belt[0])
    f[side + '_buckle'] = {'path': [[[round(x, 4)] + belt[0][1:2] + [round(float(min(front[2], belt[1][2], belt[-1][2])) - 0.003, 4), 0.0, 0.0, -1.0] + on_belt for x in np.linspace(-plate / 2, plate / 2, 3)]],
                           'w': 0.049 if side == 'de' else 0.052, 't': 0.0045, 'uv': strip_of(side + '_buckle'), 'rep': plate + 0.0001}
    for k, (m, ang, dy, roll, more) in BELTED.items():
        if k[:2] != side or m not in sizes:
            continue
        i = ang / 360.0 * n
        nn = np.array(belt[int(round(i)) % n][3:6])
        ax = frame(nn, roll)
        size = sizes[m]
        at = way(ang) * float(np.interp(i % n, np.arange(n + 1), np.append(r, r[0]))) + [0, BELT_Y + dy, 0]
        if PIECES[m].get('origin') == 'mid':  # stuck behind the belt or hanging from it
            at = at + nn * (size[2] * 0.5 + more)
        else:
            low = pushed(b, at, ax, size)
            on = float((belt_point(belt, ang) - at) @ nn)  # the loops lie over the belt, not in it
            at = at + nn * (max(low, on - 0.004) + more)
        f[k] = {'m': m, 'xf': rows(ax, at), 'b': on_belt}
    for m, y in BACK.items():
        if m[:2] != side or m not in sizes:
            continue
        ax = frame(np.array([0.0, 0.0, 1.0]))
        at = np.array([0.0, y, 0.0])
        at = at + [0, 0, pushed(b, at, ax, sizes[m], 0.012)]
        f[m] = {'m': m, 'xf': rows(ax, at), 'b': [3, 1.0], 'back': round(float(at[2] + sizes[m][2]), 3)}
    back = b.hit(np.array([0, 1.25, 0.0]), np.array([0, 0, 1.0]))
    f['sling'] = {'z': round(float(back[2]), 3)}
    # Straps
    if side == 'de':
        f['de_ystrap'] = {'path': [strap(b, over(s * 0.088, BELT_Y, 1.165, 40, s * 0.105, s * 0.012)) for s in (-1, 1)] + [strap(b, [((0, y, 0), (0, 0, 1)) for y in np.linspace(1.17, BELT_Y, 6)])],
                          'w': 0.023, 't': 0.003, 'uv': strip_of('de_strap'), 'rep': 0.5}
        f['de_mgbelts'] = {'path': [strap(b, [((s * (0.085 - 0.12 * t), 1.36 - 0.25 * t, 0), (0, 0, -1)) for t in np.linspace(1, 0, 8)] + [((s * 0.085, 1.33, 0), (0, math.sin(a), -math.cos(a))) for a in np.linspace(0.3, 2.4, 7)], 0.010) for s in (-1, 1)],
                            'w': 0.058, 't': 0.008, 'uv': strip_of('mg_belt'), 'rep': 0.25}
    cross = 1 if side == 'su' else -1  # the shoulder it lies on; the bag hangs on the other side
    hip = -cross
    g = [((hip * 0.05, y, 0), way(90 * hip - hip * a)) for y, a in ((0.95, 0), (1.0, 18), (1.05, 38), (1.10, 58))]
    g += [((hip * 0.05 + (cross * 0.07 - hip * 0.05) * t, 1.13 + 0.17 * t, 0), (0, 0, -1)) for t in np.linspace(0, 1, 6)]
    g += [((cross * 0.075, 1.31, 0), (0, math.sin(a), -math.cos(a))) for a in np.linspace(0.25, math.pi - 0.25, 9)]
    g += [((cross * 0.07 + (hip * 0.05 - cross * 0.07) * t, 1.30 - 0.17 * t, 0), (0, 0, 1)) for t in np.linspace(0, 1, 6)]
    g += [((hip * 0.05, y, 0), way(90 * hip + hip * a)) for y, a in ((1.10, 58), (1.05, 38), (1.0, 18), (0.95, 0))]
    f[side + '_bagstrap'] = {'path': [strap(b, g)], 'w': 0.03, 't': 0.0025, 'uv': strip_of(side + '_strap'), 'rep': 0.5}
    pk = []
    for s in (-1, 1):
        q = [((s * 0.088, 1.31, 0), (0, math.sin(a), -math.cos(a))) for a in np.linspace(math.pi - 0.1, 0.1, 10)]
        q += [((s * (0.095 + 0.02 * t), 1.30 - 0.12 * t, 0), (s * 0.25 * t, 0, -1)) for t in np.linspace(0, 1, 5)[1:]]
        q += [((s * 0.06, 1.17 - 0.04 * t, 0), way(s * (40 + 125 * t))) for t in np.linspace(0, 1, 8)]
        pk.append(strap(b, q))
    f[side + '_packstrap'] = {'path': pk, 'w': 0.032, 't': 0.003, 'uv': strip_of(side + '_strap'), 'rep': 0.5}
    for m in (side + '_binoc',):
        if m in sizes:
            ax = frame(np.array([0.0, 0.0, -1.0]))
            at = np.array([0.0, 1.235, 0.0])
            at = at + [0, 0, -pushed(b, at, ax, sizes[m], 0.002)]
            f[m] = {'m': m, 'xf': rows(ax, at), 'b': [3, 1.0]}
            both = []
            for s in (-1, 1):  # up from the glasses, and in under the collar
                q = [((s * (0.045 + 0.030 * t), 1.27 + 0.05 * t, 0), (0, 0, -1)) for t in np.linspace(0, 1, 6)]
                q += [((s * (0.078 - 0.022 * t), 1.32, 0), (0, math.sin(a), -math.cos(a))) for t, a in zip(np.linspace(0, 1, 9), np.linspace(0.25, 1.75, 9))]
                both.append(strap(b, q, 0.010))
            f[side + '_neckstrap'] = {'path': both, 'w': 0.014, 't': 0.002, 'uv': strip_of(side + '_strap'), 'rep': 0.5}
    # Head
    h = b.p[(b.w[:, 5] > 0.95) & (b.p[:, 1] > 1.6)]
    top = float(np.percentile(h[:, 1], 99.8))
    skull = h[h[:, 1] > top - 0.10]
    mid = (skull.max(0) + skull.min(0)) / 2
    front = h[(np.abs(h[:, 0]) < 0.012) & (h[:, 1] < 1.7)]
    nose = float(front[front[:, 2].argmin(), 1])
    wide, deep = np.ptp(skull[:, 0]), np.ptp(skull[:, 2])
    for m, (fore, aft) in HATS.items():
        if m[:2] != side or m not in sizes:
            continue
        mid_y = nose + (fore + aft) / 2
        slope = (fore - aft) / ROUND[1]
        s = h[np.abs(h[:, 1] - mid_y + slope * (h[:, 2] + 0.05) - 0.004) < 0.012]  # the slanting ring it closes on
        lo, hi = np.percentile(s, 0.5, axis=0), np.percentile(s, 99.5, axis=0)
        tanker = m == 'su_tanker'
        room = 0.004 if tanker else 0.008
        kx, kz = ((hi[i] - lo[i] + room) / ROUND[j] for j, i in enumerate((0, 2)))
        if tanker:  # it goes over the ears as well
            e = h[np.abs(h[:, 1] - nose - 0.032) < 0.014]
            kx = max(kx, (np.ptp(e[:, 0]) + 0.004) / 0.202)
        kx, kz = np.clip([kx, kz], 0.88, 1.16)
        ky = float(np.clip((kx + kz) / 2, 0.95, 1.08))
        t = math.atan2(fore - aft, ROUND[1] * kz)
        c, sn = math.cos(t), math.sin(t)
        ax = np.array([[kx, 0, 0], [0, c * ky, sn * ky], [0, -sn * kz, c * kz]])
        rim = [mid_y + (fore - aft) / 2 * math.cos(math.radians(a)) for a in (0, 45, 90, 180)]
        cut = [round(float(v + m_), 3) for v, m_ in zip(rim, (0.008, 0.006, -0.001, -0.002))]
        if tanker:  # ears and nape are under its leather, the face between the flaps stays
            cut = [cut[0], cut[1], round(nose - 0.022, 3), round(nose + 0.004, 3)]
        f[m] = {'m': m, 'xf': rows(ax, np.array([(lo[0] + hi[0]) / 2, mid_y, (lo[2] + hi[2]) / 2])), 'b': [5, 1.0], 'cut': cut}
        if tanker:
            f[m]['also'] = [side + '_chinstrap']
    for m, (clear, fwd, tip) in HEAD.items():
        if m[:2] != side or m not in sizes:
            continue
        s = sizes[m]
        real = 'helmet' in m  # modelled in its true size round a head of 185 by 225 mm, hair and all
        k = float(np.clip(max((wide - 0.036 + (0.05 if real else 0.018)) / s[0], (deep - 0.036 + (0.055 if real else 0.022)) / s[2]), 0.92, 1.15))
        if real:
            at_brow = h[np.abs(h[:, 1] - nose - 0.075) < 0.012]
            mid = (at_brow.max(0) + at_brow.min(0)) / 2
            k = float(np.clip(max(np.ptp(at_brow[:, 0]) / 0.187, np.ptp(at_brow[:, 2]) / 0.226), 0.96, 1.07))
        c, sn = math.cos(math.radians(tip)), math.sin(math.radians(tip))
        ax = np.array([[1, 0, 0], [0, c, sn], [0, -sn, c]]) * k
        if m[3:] in ('pilotka', 'fieldcap', 'blackcap'):  # drawn over the hair, however wide that is
            at_rim = h[np.abs(h[:, 1] - nose - 0.080) < 0.014]
            mid = (at_rim.max(0) + at_rim.min(0)) / 2
            wide_k, deep_k = ((np.ptp(at_rim[:, i]) + 0.007) / s[i] for i in (0, 2))
            ax = ax / k * np.clip([wide_k, k, deep_k], 0.92, 1.28)[:, None]
        at = np.array([mid[0], top - 0.018 + clear - s[1] * k, mid[2] - fwd])
        low = [edge(lib_points(m), a) for a in (0, 45, 90, 180)]
        if real:
            at[1] = nose + clear - low[0] * k
        # what is higher than its edge is hidden: hair would stick out through it (BodyMesh, "tuck")
        cut = [round(float(at[1] + low[i] * k + (0.034 if real else 0.004)), 3) for i in range(4)]
        f[m] = {'m': m, 'xf': rows(ax, at), 'b': [5, 1.0], 'cut': cut}
        if real:
            f[m].update(also=[side + '_chinstrap'], steel=True)
            f[side + '_chinstrap'] = {'path': [chin_strap(b, mid, nose, nose + clear)], 'w': 0.0135, 't': 0.0022, 'uv': strip_of(side + '_strap'), 'rep': 0.5}
    for m in ('de_leaf', 'de_helmband'):  # tied round the helmet, wherever that sits
        if side == 'de' and m in sizes:
            f[m] = {'m': m, 'xf': f['de_helmet']['xf'], 'b': [5, 1.0]}
    print('%-22s waist %.3f..%.3f  skull %.3f x %.3f top %.3f' % (name, r.min(), r.max(), wide, deep, top), flush=True)
    return f


def chin_strap(b, mid, nose, rim):
    """From inside the helmet down before the ear, under the jaw behind the chin, and up the other side."""
    low = b.skull.reshape(-1, 3)
    front = low[(np.abs(low[:, 0]) < 0.02) & (low[:, 1] < nose - 0.045) & (low[:, 1] > nose - 0.12)]
    chin = float(front[:, 2].min()) if len(front) else mid[2] - 0.11
    o = np.array([mid[0], rim + 0.004, mid[2] - 0.020])
    under = np.array([mid[0], nose - 0.085, chin + 0.022]) - o
    under /= np.linalg.norm(under)
    p, d = [], []
    for a in np.radians(np.linspace(-96, 96, 33)):
        w = np.array([math.sin(a), 0, 0]) + under * math.cos(a)
        r = [np.dot(q - o, w) for s in (-0.006, 0.0, 0.006) if (q := b.hit(o + [0, 0, s], w, b.skull)) is not None]
        p.append(max(r) if r else np.nan)
        d.append(w)
    r = np.array(p)
    r = np.interp(np.arange(len(r)), np.nonzero(~np.isnan(r))[0], r[~np.isnan(r)])
    d = np.array(d)
    q = o + d * r[:, None]
    for _ in range(6):  # drawn tight: it bridges the hollow of the cheek
        m = q.copy()
        m[1:-1] = 0.5 * (q[:-2] + q[2:])
        q = q + d * np.maximum(((m - q) * d).sum(1), 0)[:, None]
    q = q + d * 0.0015
    return [[round(float(v), 4) for v in np.concatenate([a, n])] + [5, 1.0, 0, 0.0] for a, n in zip(q, d)]


def lib_points(name):
    if name not in LIB:
        g = Glb(ROOT / 'assets/models/gear/gear.glb')
        for nd in g.doc['nodes']:
            if nd['name'] in HEAD:
                LIB[nd['name']] = np.array(g.view(g.doc['meshes'][nd['mesh']]['primitives'][0]['attributes']['POSITION'])).astype(float)
    return LIB[name]


def edge(p, a):
    """How low a hat comes, this many degrees from the front, on the worse of both sides."""
    r, az = np.hypot(p[:, 0], p[:, 2]), np.degrees(np.arctan2(p[:, 0], -p[:, 2]))
    low = []
    for side in (1, -1):
        m = np.abs((az - a * side + 180) % 360 - 180) < 14
        low.append(p[m & (r > r[m].max() - 0.04)][:, 1].min())
    return float(max(low))


LIB = {}


def belt_point(belt, ang):
    i = (ang / 360.0 * len(belt)) % len(belt)
    a, c = np.array(belt[int(i)][:3]), np.array(belt[(int(i) + 1) % len(belt)][:3])
    return a + (c - a) * (i - int(i))


if __name__ == '__main__':
    lib = Glb(ROOT / 'assets/models/gear/gear.glb')
    size = {}
    for nd in lib.doc['nodes']:
        if 'mesh' in nd and not nd['name'].endswith('_far'):
            a = lib.doc['accessors'][lib.doc['meshes'][nd['mesh']]['primitives'][0]['attributes']['POSITION']]
            size[nd['name']] = np.array(a['max']) - np.array(a['min'])
    out = json.loads(OUT.read_text()) if OUT.exists() else {}
    for body in sys.argv[1:] or sorted(f.stem for f in MODELS.glob('*.glb') if not f.stem.endswith('_lod1')):
        out[body] = fit(body, size)
    OUT.write_text(json.dumps(out, separators=(',', ':')))
