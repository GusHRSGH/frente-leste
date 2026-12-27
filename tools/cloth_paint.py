"""Photographs every man's uniform on the shape of his own body: ComfyUI's python, tools/cloth_paint.py [body ...]

The same way as tools/face_paint.py: a picture laid over a body it was not made on smears pockets and buttons. Here the
raw model itself (its folds, pockets and seams), seen from in front, behind and both sides, is the picture that
FLUX.2 klein turns into worn wool (ComfyUI must be running). Writes assets/refs/cloth; tools/body_paint.py lays it on.
"""
import io
import os
import sys
import tempfile

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from soldier_paint import raster  # noqa: E402
from soldier_weights import Glb  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, 'assets/models/soldiers/raw/bare/rigged/')
CLOTHS = os.path.join(ROOT, 'assets/refs/cloth')
SIZE = 1024
VIEWS = {'front': 0, 'back': 180, 'left': 90, 'right': -90}
# The two halves of him: where the middle of the picture is (metres above the ground) and how much it shows.
HALVES = {'up': (1.17, 1.06), 'low': (0.45, 0.98)}


class Body:
    """As the raw model stands (his arms away from him): Blender metres, his right is +x, he looks to +y."""

    def __init__(self, body):
        g = Glb(RAW + body + '.glb')
        pr = [p for m in g.doc['meshes'] for p in m['primitives']][0]
        at = {k: np.array(g.view(i)) for k, i in pr['attributes'].items()}
        self.tri = np.array(g.view(pr['indices'])).reshape(-1, 3).astype(np.int64)
        self.uv = at['TEXCOORD_0'].astype(float)
        self.p = np.stack([at['TEXCOORD_1'][:, 0], at['TEXCOORD_2'][:, 0], 1.0 - at['TEXCOORD_1'][:, 1]], 1).astype(float)
        names = [g.doc['nodes'][i]['name'] for i in g.doc['skins'][0]['joints']]
        w = at['WEIGHTS_0'].astype(float)
        self.arm = sum(np.where(np.isin(at['JOINTS_0'][:, k], [i for i, b in enumerate(names) if 'arm' in b or b[:4] == 'hand' or b[0] == 'f' and b[1].isdigit()]), w[:, k], 0) for k in range(4)) / w.sum(1)
        f = np.cross(self.p[self.tri[:, 1]] - self.p[self.tri[:, 0]], self.p[self.tri[:, 2]] - self.p[self.tri[:, 0]])
        key = np.unique(np.round(self.p * 5000).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
        n = np.zeros((key.max() + 1, 3))
        for k in range(3):
            np.add.at(n, key[self.tri[:, k]], f)
        self.n = n[key] / np.maximum(np.linalg.norm(n[key], axis=1, keepdims=True), 1e-12)
        im = g.doc['images'][g.doc['textures'][g.doc['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index']]['source']]
        v = g.doc['bufferViews'][im['bufferView']]
        self.col = np.asarray(Image.open(io.BytesIO(bytes(g.bin[v.get('byteOffset', 0):][:v['byteLength']]))).convert('RGB'), np.float32)
        t = (self.p[:, 2] > 1.0) & (self.p[:, 2] < 1.4) & (self.arm < 0.1)
        self.mid = np.array([0.0, (self.p[t, 1].min() + self.p[t, 1].max()) / 2])

    def axes(self, deg):
        a = np.radians(deg)
        back = np.array([-np.sin(a), np.cos(a), 0.0])  # towards the camera
        return np.cross([0, 0, 1.0], back), np.array([0, 0, 1.0]), back

    def project(self, p, view, half, size=SIZE):
        r, u, b = self.axes(VIEWS[view])
        z, span = HALVES[half]
        d = p - np.array([self.mid[0], self.mid[1], z])
        return np.stack([d @ r / span + 0.5, 0.5 - d @ u / span], -1) * size, d @ b

    def view(self, view, half, size=SIZE):
        """uv, normal, depth and whether he is there."""
        xy, dep = self.project(self.p, view, half, 1.0)
        tri = self.tri
        tri = tri[np.argsort(dep[tri].mean(1), kind='stable')]
        v, hit = raster(xy, tri, np.concatenate([self.uv, self.n, dep[:, None]], 1).astype(np.float32), size)
        return v[..., :2], v[..., 2:5], v[..., 5], hit > 0


def model(h, view, half, size=SIZE, colour=0.45):
    """The raw model under a soft lamp."""
    uv, n, d, hit = h.view(view, half, size)
    r, u, b = h.axes(VIEWS[view])
    n = n / np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6)
    l = 0.42 + 0.34 * np.clip(n @ (0.5 * u + 0.75 * b), 0, 1) + 0.24 * np.clip(n @ b, 0, 1)
    near = ndimage.distance_transform_edt(~hit, return_distances=False, return_indices=True)
    z = d[near[0], near[1]]
    line = (z - ndimage.gaussian_filter(z, size / 170)) * 45
    m = h.col.shape[0]
    c = np.stack([ndimage.map_coordinates(h.col[..., i], [uv[..., 1] * m - 0.5, uv[..., 0] * m - 0.5], order=1) for i in range(3)], 2)
    hole = hit & (c.max(2) < 9)  # what the raw model left black takes the colour beside it
    if hole.any():
        src = ndimage.distance_transform_edt(~(hit & ~ndimage.binary_dilation(hole, iterations=2)), return_distances=False, return_indices=True)
        c = np.where(ndimage.binary_dilation(hole, iterations=2)[..., None], c[src[0], src[1]], c)
    grey = np.median(c[hit], 0)
    c = c * colour + grey * (1 - colour)
    lo = np.clip((26 - c.mean(2)) / 26, 0, 1)[..., None] * 30  # black boots, or he takes them for trousers
    c = c + lo * [1.05, 0.95, 0.85]
    return np.where(hit[..., None], np.clip(c * (l + np.clip(line, -0.3, 0.15))[..., None] * 1.25, 0, 250), 128.0)


# Clean cloth is asked for: when told of dirt the model strews twigs and rust over him, on every side others. Wear and
# dirt are painted afterwards (worn() in body_paint.py), where a soldier gets them.
WOOL, TWILL = 'smooth dense dark field-grey wool cloth', 'washed dark khaki cotton twill'
SHIRT = ' The jacket is a pullover shirt: its short placket ends on the chest, below it the front is one plain piece of cloth.'
TALL = 'tall knee-high jackboots of dull black leather: leather all the way from the foot up to the knee, where the trousers end, without laces, creased at the ankle'
# His jacket, his trousers, his buttons, his footwear and anything to be said about the cut.
CLOTH = {'de': (WOOL, 'dark stone-grey wool cloth', 'dull grey metal', TALL, ''), 'su': (TWILL, TWILL, 'dull brown', TALL, SHIRT),
         'de_crew': ('black wool cloth', 'black wool cloth', 'black', 'black leather ankle boots with laces', ''),
         'su_crew': ('dark blue-grey cotton twill', 'dark blue-grey cotton twill', 'black', TALL, ' Jacket and trousers are one overall.'),
         'su_officer': (TWILL, 'dark navy blue wool cloth', 'dull brass', TALL, SHIRT)}
LOOK = {'up': 'The jacket becomes clean {0} with a fine even weave, soft crumpled folds and creases with deep shade in them, neat sewn seams and pocket edges with thread of the same colour, '
              'and dull {2} buttons only where there are buttons already.{4} The trousers are clean {1}. The head stays as it is. ',
        'low': 'The trousers become clean {1} with a fine even weave, soft crumpled folds and creases with deep shade in them, neat seams sewn with thread of the same colour. '
               'The jacket hem is clean {0}. He wears {3}. '}
KEEP = ('Same crop, same scale, same pose: nothing in the picture moves. The outline, collar, buttons, pockets, folds, hem and every edge stay at exactly the same pixels. '
        'Dark muted colours, flat overcast light, matte. The cloth is whole, plain and clean: no stains, no dirt, no spots, no lint, no loose threads, no frayed edges, no contrasting stitching, '
        'no added buttons, no belt, no straps, no badges, no text. Plain grey background.')


def wear(body, p, n):
    """What the pictures say about points of the raw model (metres) with these normals: colour, how sure."""
    h = Body(body)
    new, total = np.zeros((len(p), 3)), np.zeros(len(p))
    lw = np.array([0.3, 0.59, 0.11])
    for half, (mid, span) in HALVES.items():
        z = p[:, 2]
        part = np.clip((z - 0.77) / 0.05, 0, 1) if half == 'up' else np.clip((0.82 - z) / 0.05, 0, 1)
        for v in VIEWS:
            a = np.asarray(Image.open(os.path.join(CLOTHS, '%s_%s_%s.png' % (body, v, half))).convert('RGB'), np.float32)
            size = a.shape[0]
            uvn = h.view(v, half, 512)
            hit = np.asarray(Image.fromarray(uvn[3]).resize((size, size)))
            him = ndimage.binary_erosion(hit, iterations=5)  # colour carried outwards over the wall
            near = ndimage.distance_transform_edt(~him, return_distances=False, return_indices=True)
            a = a[near[0], near[1]]
            xy, d = h.project(p, v, half, size)
            dep = ndimage.minimum_filter(np.where(uvn[3], uvn[2], 9.0), 3)
            dep = np.where(dep > 8, -9, dep)
            ij = np.clip(xy / size * 512, 0, 511).astype(int)
            face = n @ h.axes(VIEWS[v])[2]
            free = np.clip(1 - (dep[ij[:, 1], ij[:, 0]] - d - 0.006) / 0.012, 0, 1)
            w = np.clip((face - 0.10) / 0.75, 0, 1) ** (3 if v in ('front', 'back') else 5) * free * part
            got = np.stack([ndimage.map_coordinates(a[..., i], [xy[:, 1] - 0.5, xy[:, 0] - 0.5], order=1, mode='nearest') for i in range(3)], 1)
            new += got * w[:, None]
            total += w
    return new / np.maximum(total, 1e-6)[:, None], total


def shoot(body, only=None, seed=11):
    from picture_edit import edit
    os.makedirs(CLOTHS, exist_ok=True)
    h = Body(body)
    for half in HALVES:
        for v in VIEWS:
            if only and v + '_' + half not in only:
                continue
            tmp = os.path.join(tempfile.gettempdir(), 'ost_cloth_%s_%s_%s.png' % (body, v, half))
            Image.fromarray(model(h, v, half).astype(np.uint8)).save(tmp)
            edit([tmp], 'Retouch this picture: replace only the smooth computer-made surface by a real photographed one. ' + LOOK[half].format(*CLOTH.get(body.replace('_b', ''), CLOTH[body[:2]])) + KEEP,
                 os.path.join(CLOTHS, '%s_%s_%s.png' % (body, v, half)), (SIZE, SIZE), seed, 5)
    print(body, 'photographed', flush=True)


if __name__ == '__main__':
    # cloth_paint.py [body ...] [--front_up ...]
    only = [a[2:] for a in sys.argv[1:] if a[:2] == '--']
    for b in [a for a in sys.argv[1:] if a[:2] != '--'] or sorted(f[:-4] for f in os.listdir(RAW) if f.endswith('.glb') and 'lod1' not in f):
        shoot(b, only)
