"""Photographs every man's face on the shape of his own head: ComfyUI's python, tools/face_paint.py [body ...]

A picture of a face laid over a head from in front never fits it: the lids, nose and mouth of the picture fall beside
the modelled ones and he has four eyes. Here the bare shape of the head, with his eyes marked where they are modelled,
is itself the picture that FLUX.2 klein turns into a photograph (ComfyUI must be running), from in front and from both
sides. Writes assets/refs/faces; tools/body_paint.py lays them on with wear(). New body: measure EYES first.
"""
import os
import sys
import tempfile

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from soldier_paint import raster  # noqa: E402
from soldier_weights import Glb  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPAN = 0.30  # metres of the head in a picture
# Where his eyes are modelled, in thousandths of the front picture: left and right of the picture, height. Read off
# the bare shape; the modelled eyes are so shallow that a painter would otherwise put them where he likes.
EYES = {'de_crew': (395, 615, 545), 'de_crew_b': (390, 615, 505), 'de_medic': (398, 612, 536), 'de_medic_b': (386, 624, 502),
        'de_officer': (396, 612, 527), 'de_officer_b': (393, 620, 527), 'de_rifleman': (393, 620, 541), 'de_rifleman_b': (385, 620, 485),
        'su_crew': (380, 634, 487), 'su_crew_b': (385, 620, 533), 'su_medic': (385, 620, 527), 'su_medic_b': (380, 625, 497),
        'su_officer': (385, 625, 512), 'su_officer_b': (385, 622, 529), 'su_rifleman': (380, 620, 510), 'su_rifleman_b': (385, 628, 502),
        'su_rifleman_pilotka': (382, 625, 531), 'su_rifleman_pilotka_b': (378, 632, 546)}


class Head:
    def __init__(self, body):
        g = Glb(os.path.join(ROOT, 'assets/models/soldiers', body + '.glb'))
        pr = [p for m in g.doc['meshes'] for p in m['primitives']][0]
        at = {k: np.array(g.view(i)) for k, i in pr['attributes'].items()}
        self.p = at['POSITION'].astype(float)
        self.uv = at['TEXCOORD_0'].astype(float)
        tri = np.array(g.view(pr['indices'])).reshape(-1, 3).astype(np.int64)
        self.tri = tri[self.p[tri, 1].min(1) > 1.42]
        self.tri = self.tri[np.abs(self.p[self.tri, 0]).max(1) < 0.2]
        f = np.cross(self.p[self.tri[:, 1]] - self.p[self.tri[:, 0]], self.p[self.tri[:, 2]] - self.p[self.tri[:, 0]])
        key = np.unique(np.round(self.p * 20000).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
        n = np.zeros((key.max() + 1, 3))
        for k in range(3):
            np.add.at(n, key[self.tri[:, k]], f)
        self.n = n[key] / np.maximum(np.linalg.norm(n[key], axis=1, keepdims=True), 1e-12)
        s = self.p[(self.p[:, 1] > 1.6)]
        self.mid = np.array([0.0, s[:, 1].max() - 0.125, (s[:, 2].min() + s[:, 2].max()) / 2])

    def axes(self, deg):
        """Right, up and towards the camera; 0 is straight in front, positive turns to his left."""
        a = np.radians(deg)
        back = np.array([np.sin(a), 0, -np.cos(a)])
        return np.cross([0, 1.0, 0], back), np.array([0, 1.0, 0]), back

    def project(self, p, deg, size):
        r, u, b = self.axes(deg)
        d = p - self.mid
        return np.stack([d @ r / SPAN + 0.5, 0.5 - d @ u / SPAN], -1) * size, d @ b

    def view(self, deg, size, tex=None):
        xy, dep = self.project(self.p, deg, 1.0)
        order = np.argsort(dep[self.tri].mean(1), kind='stable')
        v, hit = raster(xy, self.tri[order], np.concatenate([self.uv, self.n, dep[:, None]], 1).astype(np.float32), size)
        return v[..., :2], v[..., 2:5], v[..., 5], hit > 0


def clay(h, deg, size):
    uv, n, d, hit = h.view(deg, size)
    r, u, b = h.axes(deg)
    n = n / np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6)
    l = 0.30 + 0.40 * np.clip(n @ (0.45 * u + 0.80 * b), 0, 1) + 0.30 * np.clip(n @ b, 0, 1)
    near = ndimage.distance_transform_edt(~hit, return_distances=False, return_indices=True)
    z = d[near[0], near[1]]  # no line round him
    line = (z - ndimage.gaussian_filter(z, size / 200)) * 260  # hollows and ridges, or the eyes drown in one grey
    return np.where(hit, np.clip((l + np.clip(line, -0.35, 0.2)) * 205, 0, 250), 90)


SEED = {'su_crew_b': 921, 'su_rifleman': 921}  # these two came out with their eyes too high at first
FACES = os.path.join(ROOT, 'assets/refs/faces')
SIZE = 832
SKIN = ('Smooth healthy skin with fine pores. '
        'Completely flat even shadowless light from everywhere, matte, no highlights, no shine, no cast shadows, like a texture scan. '
        'Calm serious face, mouth closed, eyes open and natural. Plain grey background.')
KEEP = (' Keep the framing and every position of the picture exactly: outline of the head, eyes, eyelids, brows, nose, lips, ears, '
        'hairline, jaw and neck stay at the very same pixels. ')


def with_eyes(a, body):
    im = Image.fromarray(a.clip(0, 255).astype(np.uint8)).convert('RGB').resize((SIZE * 3, SIZE * 3), Image.LANCZOS)
    d, k = ImageDraw.Draw(im), SIZE * 3 / 1000
    x0, x1, y = EYES[body]
    for x in (x0, x1):
        t = [i / 20 * 2 - 1 for i in range(21)]
        up = [((x + 40 * u) * k, (y + 2 - 13 * (1 - u * u)) * k) for u in t]
        low = [((x + 40 * u) * k, (y + 2 + 10 * (1 - u * u)) * k) for u in t]
        eye = Image.new('L', im.size)
        ImageDraw.Draw(eye).polygon(up + low[::-1], fill=255)
        ball = Image.new('RGB', im.size, (206, 202, 196))
        b = ImageDraw.Draw(ball)
        for r, c in ((15, (70, 72, 70)), (13, (112, 116, 112)), (6, (22, 22, 22))):
            b.ellipse([(x - r) * k, (y - 1 - r) * k, (x + r) * k, (y - 1 + r) * k], fill=c)
        im.paste(ball, (0, 0), eye)
        d.line(up, fill=(52, 48, 46), width=int(5 * k))
        d.line(low, fill=(120, 114, 110), width=int(2 * k))
    return im.resize((SIZE, SIZE), Image.LANCZOS)


def settled(body):
    """The front picture with his pupils drawn onto the modelled eyes, for the last few millimetres."""
    a = np.asarray(Image.open(os.path.join(FACES, body + '_front.png')).convert('RGB'), np.float32)
    n = a.shape[0]
    k = n / 1000
    l = np.log(a.mean(2) + 8)
    yy, xx = np.mgrid[-14:15, -40:41].astype(np.float32)
    disc = (np.hypot(xx, yy) < 11).astype(np.float32)  # the iris, and the white on both sides of it
    white = ((np.hypot(np.abs(xx) - 24, yy * 1.4) < 7)).astype(np.float32)
    mark = white / white.sum() - disc / disc.sum()
    Y, X = np.mgrid[0:n, 0:n].astype(np.float32)
    x0, x1, y = EYES[body]
    dx = dy = 0
    fine = ndimage.gaussian_filter(np.asarray(Image.fromarray(l).resize((1000, 1000), Image.BICUBIC)), 1.5)
    for x in (x0, x1):
        t, s = y - 24, x - 16
        box = ndimage.correlate(fine[t - 20:y + 34, s - 46:x + 62], mark)[20:20 + 38, 46:46 + 32]
        box = box - 0.00025 * ((np.arange(38)[:, None] - 24) ** 2 + (np.arange(32)[None] - 16) ** 2)
        v, u = np.unravel_index(box.argmax(), box.shape)
        off = ((s + u - x) * k, (t + v - (y - 1)) * k)
        w = np.exp(-(((X - x * k) / (52 * k)) ** 2 + ((Y - y * k) / (42 * k)) ** 2) ** 1.5)
        dx, dy = dx + w * off[0], dy + w * off[1]
        print('   %s eye off by %+.1f %+.1f mm' % (body, off[0] / n * SPAN * 1000, off[1] / n * SPAN * 1000), flush=True)
    return np.stack([ndimage.map_coordinates(a[..., i], [Y + dy, X + dx], order=1, mode='nearest') for i in range(3)], 2)


def lay(h, front, deg, size):
    """The clay seen from the side, already wearing the front picture where that one saw him well."""
    uv, n, d, hit = h.view(deg, size)
    r, u, b = h.axes(deg)
    r0, u0, b0 = h.axes(0)
    n = n / np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6)
    Y, X = np.mgrid[0:size, 0:size]
    p = ((X + 0.5) / size - 0.5)[..., None] * SPAN * r + (0.5 - (Y + 0.5) / size)[..., None] * SPAN * u + d[..., None] * b
    xy = np.stack([p @ r0 / SPAN + 0.5, 0.5 - p @ u0 / SPAN], -1) * front.shape[0] - 0.5
    got = np.stack([ndimage.map_coordinates(front[..., i], [xy[..., 1], xy[..., 0]], order=1, mode='nearest') for i in range(3)], 2)
    k = np.clip((n @ b0 - 0.30) / 0.25, 0, 1) * hit
    return clay(h, deg, size)[..., None] * (1 - k[..., None]) + got * k[..., None]


def shoot(body, only=None):
    """Three pictures of him, each made on the very shape of his head, so that every line falls where it is modelled.
    One picture goes in, never two: with a second one to look at, the model moves the eyes."""
    from bare_sheets import FACE
    from body_paint import sheet_of
    from picture_edit import edit
    os.makedirs(FACES, exist_ok=True)
    tmp = os.path.join(tempfile.gettempdir(), 'ost_face_' + body)
    h, who = Head(body), FACE[sheet_of(body)].split(', in khaki breeches')[0]
    at = lambda v: os.path.join(FACES, '%s_%s.png' % (body, v))  # noqa: E731
    seed = SEED.get(body, 41 + 13 * list(FACE).index(sheet_of(body)))
    if not only or 'front' in only:
        with_eyes(clay(h, 0, SIZE), body).save(tmp + '.png')
        edit([tmp + '.png'], 'Turn this grey clay bust into a photograph of a living man, ' + who + ', seen straight from the front.' + KEEP + SKIN,
             at('front'), (SIZE, SIZE), seed, 5)
    front = settled(body)
    for v, deg in (('left', 62), ('right', -62)):
        if only and v not in only:
            continue
        Image.fromarray(lay(h, front, deg, SIZE).clip(0, 255).astype(np.uint8)).save(tmp + '.png')
        edit([tmp + '.png'], 'This picture is half finished: the grey clay parts of the head are still unpainted. Finish it into a photograph of a living man, ' + who +
             ': paint ear, temple, cheek, neck and hair to match the painted part of the face, one skin tone without any border.' + KEEP + SKIN,
             at(v), (SIZE, SIZE), seed, 5)
    print(body, 'photographed', flush=True)


def cut(a):
    """The picture without its wall: his colour carried outwards over it."""
    n = a.shape[0]
    wall = np.median(np.concatenate([a[4:n // 3, 4:20].reshape(-1, 3), a[4:n // 3, -20:-4].reshape(-1, 3)]), 0)
    lab, _ = ndimage.label(np.abs(a - wall).max(2) < 36)
    ids = np.unique(np.concatenate([lab[2], lab[: n // 2, 2], lab[: n // 2, -3]]))
    him = ndimage.binary_erosion(~np.isin(lab, ids[ids > 0]), iterations=8)
    near = ndimage.distance_transform_edt(~him, return_distances=False, return_indices=True)
    a = a[near[0], near[1]]
    return a, 1 - 0.97 * ((np.ptp(a, axis=2) < 16) & (np.abs(a - wall).max(2) < 50))


def plain(a):
    """The photograph as a game's painter would have done it: broad planes and the lines that make a face, no pores,
    no single hairs. A real skin on a man of a few thousand triangles looks like a mask (he asked for simpler faces)."""
    n = a.shape[0]
    a = a / 255
    first = a.copy()
    for r, eps in ((n / 170, 0.0010), (n / 110, 0.0006)):  # guided filter: soft inside, sharp at the edges
        k = int(r) * 2 + 1
        box = lambda v: ndimage.uniform_filter(v, k)  # noqa: E731
        g = a.mean(2)
        m = box(g)
        var = box(g * g) - m * m
        for i in range(3):
            mi = box(a[..., i])
            s = (box(g * a[..., i]) - m * mi) / (var + eps)
            a[..., i] = box(s) * g + box(mi - s * m)
    # the lines of age, drawn a little stronger than they are
    g = first.mean(2)
    line = ndimage.gaussian_filter(g, n / 420) - ndimage.gaussian_filter(g, n / 70)
    return (a * (1 + np.clip(line * 1.5, -0.22, 0.05))[..., None]).clip(0, 1) * 255


def shape(h, p, deg=0):
    """How deep each point lies in the hollows of his face (positive) or stands out of it, from the shape alone."""
    d, hit = h.view(deg, 512)[2:]
    near = ndimage.distance_transform_edt(~hit, return_distances=False, return_indices=True)
    z = d[near[0], near[1]]
    out = 0
    for s, k in ((4, 90.0), (11, 40.0)):
        out = out + np.clip((ndimage.gaussian_filter(z, s) - z) * k, -0.35, 0.8)
    xy = h.project(p, deg, 512)[0]
    return ndimage.map_coordinates(ndimage.gaussian_filter(out, 1.2), [xy[:, 1] - 0.5, xy[:, 0] - 0.5], order=1, mode='nearest')


def wear(body, p, n):
    """What the three pictures say about points on his head (rest pose, metres) with these normals: colour, how sure."""
    h = Head(body)
    new, total = np.zeros((len(p), 3)), np.zeros(len(p))
    lw = np.array([0.3, 0.59, 0.11])
    for v, deg in (('front', 0), ('left', 62), ('right', -62)):
        a = settled(body) if v == 'front' else np.asarray(Image.open(os.path.join(FACES, '%s_%s.png' % (body, v))).convert('RGB'), np.float32)
        a, own = cut(a)
        a = plain(a)
        size = a.shape[0]
        xy, d = h.project(p, deg, size)
        dep, hit = h.view(deg, 512)[2:]
        dep = ndimage.minimum_filter(np.where(hit, dep, 9.0), 3)
        dep = np.where(dep > 8, -9, dep)
        ij = np.clip(xy / size * 512, 0, 511).astype(int)
        face = n @ h.axes(deg)[2]
        w = np.clip((face - 0.12) / 0.75, 0, 1) ** 4 * np.clip(1 - (dep[ij[:, 1], ij[:, 0]] - d - 0.004) / 0.008, 0, 1)
        if v == 'front':  # eyes, nose and mouth from one picture only: two mixed give him two mouths
            w = np.where(face > 0.12, np.maximum(w, 30 * np.clip((face - 0.42) / 0.22, 0, 1) ** 2 * (w > 0)), 0)
        w = w * ndimage.map_coordinates(own, [xy[:, 1] - 0.5, xy[:, 0] - 0.5], order=1, mode='nearest')
        got = np.stack([ndimage.map_coordinates(a[..., i], [xy[:, 1] - 0.5, xy[:, 0] - 0.5], order=1, mode='nearest') for i in range(3)], 1)
        if v != 'front':  # one lamp for all three
            both = (w > 0.02) & (total > 0.05)
            old = new / np.maximum(total, 1e-6)[:, None]
            both &= (got @ lw > 90) & (old @ lw > 90)
            if both.sum() > 200:
                got = got * np.clip(np.median(old[both], 0) / np.median(got[both], 0), 0.6, 1.6)
        new += got * w[:, None]
        total += w
    return new / np.maximum(total, 1e-6)[:, None], np.clip(total / 0.06, 0, 1)


if __name__ == '__main__':
    # face_paint.py [body ...] [--front | --left | --right]
    only = [a[2:] for a in sys.argv[1:] if a[:2] == '--']
    for b in [a for a in sys.argv[1:] if a[:2] != '--'] or list(EYES):
        shoot(b, only)
