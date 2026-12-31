"""Where the picture of each body has plain sleeve cloth and what his skin is like: ComfyUI's python, tools/sleeve_cloth.py

Writes data/bare_arms.json for scripts/units/bare_arms.gd: the cuff of a rolled sleeve is cut from that piece of cloth, and
the hands and bare arms take the tone of his face. New body or new painting: run it again.
"""
import glob
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from soldier_weights import Glb  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PICS = os.path.join(ROOT, 'assets/textures/soldiers/')
N = 1024
REF = np.array([0.494, 0.369, 0.298])  # the face the drawn hands were matched to (su_rifleman)


def pic(name, size=N):
    return np.array(Image.open(PICS + name + '.webp').convert('RGB').resize((size, size), Image.BOX)) / 255.0


def face(body):
    a, m = pic(body + '_col'), pic(body + '_mask')[..., 0] > 0.8
    m[:int(N * 0.042), :int(N * 0.042)] = False
    c = a[m]
    li = c.mean(1)
    return np.median(c[(li > np.percentile(li, 45)) & (li < np.percentile(li, 85))], 0)


out = {}
for path in sorted(glob.glob(os.path.join(ROOT, 'assets/models/soldiers/*.glb'))):
    body = os.path.basename(path)[:-4]
    g = Glb(path)
    pr = [p for m in g.doc['meshes'] for p in m['primitives']][0]
    at = {k: np.array(g.view(i)) for k, i in pr['attributes'].items()}
    p, uv = at['POSITION'].astype(float), at['TEXCOORD_0'].astype(float)
    tri = np.array(g.view(pr['indices'])).reshape(-1, 3).astype(np.int64)
    q = p[tri]
    mid = q.mean(1)
    tri = tri[(np.abs(mid[:, 0]) > 0.15) & (mid[:, 1] > 1.0) & (mid[:, 1] < 1.33)]
    area = np.linalg.norm(np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]]), axis=1).sum()
    e1, e2 = uv[tri[:, 1]] - uv[tri[:, 0]], uv[tri[:, 2]] - uv[tri[:, 0]]
    per_m = float(np.sqrt(np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]).sum() / area))

    im = Image.new('L', (N, N))

    d = ImageDraw.Draw(im)
    for t in uv[tri] * N:
        d.polygon([tuple(v) for v in t], fill=255)
    m, aux, col = pic(body + '_mask'), pic(body + '_aux'), pic(body + '_col')
    ok = (np.array(im) > 0) & (m[..., 1] + m[..., 2] > 0.7) & (m[..., 0] < 0.2) & (aux[..., 2] < 0.3)
    ok = ndimage.binary_opening(ok, iterations=2)
    li = ndimage.gaussian_filter(col.mean(2), 3)
    ok &= np.abs(li - np.median(li[ok])) < 0.06  # neither deep fold nor bright edge
    far = ndimage.distance_transform_edt(ndimage.binary_closing(ok, iterations=2))
    y, x = np.unravel_index(far.argmax(), far.shape)
    f = np.clip(face(body.replace('_lod1', '')) / REF, 0.85, 1.12)
    f = np.clip(f.mean() + (f - f.mean()) * 0.4, 0.88, 1.05)  # his tone, not every cast of the picture
    lin = np.where(col < 0.04045, col / 12.92, ((col + 0.055) / 1.055) ** 2.4) @ [0.2126, 0.7152, 0.0722]
    tone = [round(float(np.median(lin[(m[..., k] > 0.8) & (aux[..., 2] < 0.2)])), 4) for k in (1, 2)]  # tunic, trousers
    out[body] = {'tone': tone, 'cloth': [round(float(x) / N, 4), round(float(y) / N, 4), round(float(far.max()) / N * 0.66, 4), round(per_m, 4)],
                 'skin': [round(float(v), 3) for v in f ** 2.2]}
    print(body, out[body], flush=True)
with open(os.path.join(ROOT, 'data/bare_arms.json'), 'w', newline='\n') as fh:
    json.dump(out, fh, indent=1)
