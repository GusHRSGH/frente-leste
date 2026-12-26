"""The weapon photographs as skins: ComfyUI's python, tools/gun_skins.py [gun ...]

Lays each photograph (assets/refs/guns/<gun>.png) exactly on the outline of the game's model
(<gun>_shape.png), carries its colours outwards past the edge, and writes assets/textures/weapons/<gun>.webp
and <gun>_aux.webp (green how rough, blue how metallic). WeaponMesh lays them on from both sides.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gun_pictures import GUNS, OUT, ROOT  # noqa: E402
from picture_edit import cutout  # noqa: E402
from uniform_paint import import_as  # noqa: E402

TO = os.path.join(ROOT, 'assets/textures/weapons')


def cut(p):
    a = np.asarray(Image.open(p).convert('RGB').resize((1536, 640), Image.LANCZOS), np.float32)
    if p.endswith('_shape.png'):
        return a, np.abs(a - a[4, 4]).max(2) > 14
    f = p[:-4] + '_cut.png'
    if not os.path.exists(f) or os.path.getmtime(f) < os.path.getmtime(p):  # ComfyUI must be running
        cutout(p, f)
    return a, np.asarray(Image.open(f).convert('L').resize((1536, 640))) > 100


if __name__ == '__main__':
    os.makedirs(TO, exist_ok=True)
    for k in sys.argv[1:] or [g for g in GUNS if os.path.exists(os.path.join(OUT, g + '.png'))]:
        a, m = cut(os.path.join(OUT, k + '.png'))
        _, want = cut(os.path.join(OUT, k + '_shape.png'))
        # whole picture first: ends on ends
        xs, xw = np.nonzero(m.any(0))[0], np.nonzero(want.any(0))[0]
        ys, yw = np.nonzero(m.any(1))[0], np.nonzero(want.any(1))[0]
        fx, fy = np.ptp(xs) / np.ptp(xw), np.ptp(ys) / np.ptp(yw)
        off = (fx, fy)
        if not (0.85 < fx < 1.18 and 0.85 < fy < 1.18):
            print('!! %s does not keep its proportions: %.2f x %.2f' % (k, fx, fy))
        Y, X = np.mgrid[0:640, 0:1536].astype(np.float32)
        X, Y = xs[0] + (X - xw[0]) * fx, ys[0] + (Y - yw[0]) * fy
        m2 = ndimage.map_coordinates(m.astype(np.float32), [Y, X], order=1) > 0.5
        core = ndimage.binary_erosion(m2, iterations=2)
        c = np.stack([ndimage.map_coordinates(a[..., i], [Y, X], order=1, mode='nearest') for i in range(3)], 2)
        near = ndimage.distance_transform_edt(~core, return_distances=False, return_indices=True)
        c = c[near[0], near[1]]
        c = c * 0.86  # the studio's light
        lum, sat = c.mean(2), (c.max(2) - c.min(2)) / np.maximum(c.max(2), 1)
        wood = np.clip((sat - 0.26) / 0.14, 0, 1) * (c[..., 0] > c[..., 2] * 1.25)
        wood = ndimage.gaussian_filter(wood, 2.5)
        if k in ('legrw36', 'rm40'):
            wood[:] = 0.8
        rough = 0.38 + 0.18 * wood - 0.10 * np.clip(lum / 255 - 0.35, 0, 0.5)
        metal = 0.62 * (1 - wood)
        c = np.where((metal > 0.3)[..., None], c * 1.25, c)  # metal takes its light from around it
        aux = np.stack([np.ones_like(rough), rough, metal], 2)
        iou = (m2 & want).sum() / (m2 | want).sum()
        Image.fromarray(np.clip(c, 0, 255).astype(np.uint8)).save(os.path.join(TO, k + '.webp'), quality=93, method=5)
        Image.fromarray((np.clip(aux, 0, 1) * 255).astype(np.uint8)).resize((768, 320), Image.LANCZOS).save(os.path.join(TO, k + '_aux.webp'), quality=90)
        for f in (k + '.webp', k + '_aux.webp'):
            import_as(os.path.join(TO, f), False)
        print('%-10s outline agrees %.0f%%  scale %.2f x %.2f' % (k, iou * 100, *off))
