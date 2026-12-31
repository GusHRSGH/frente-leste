"""Takes the invented collar patches out of the pictures of two bodies; the real ones are drawn by `badge` in body_mesh.gd.

Needs scipy (the Python of ComfyUI has it): ../ComfyUI_windows_portable/python_embeded/python.exe tools/unpatch.py
"""
import numpy as np
from PIL import Image
from scipy import ndimage

D = "assets/textures/soldiers/"
for k in ("su_officer_b", "su_officer_b_lod1", "su_crew", "su_crew_lod1"):
    c = np.array(Image.open(D + k + "_col.webp").convert("RGB"))
    m = np.array(Image.open(D + k + "_mask.webp").convert("RGB").resize(c.shape[1::-1], Image.LANCZOS))
    f = c.astype(float) / 255
    red = ((f[..., 0] > 1.28 * f[..., 1]) & (f[..., 2] > 0.88 * f[..., 1]) & (f[..., 0] > 0.16) & (m[..., 0] < (190 if "crew" in k else 100))).astype("uint8")
    lab, n = ndimage.label(red, np.ones((3, 3)))
    size = np.bincount(lab.ravel())
    s = c.shape[0] / 2048
    keep = np.isin(lab, [i for i in range(1, n + 1) if size[i] > 90 * s * s]).astype("uint8")
    w = int(26 * s) | 1
    hole = (ndimage.distance_transform_edt(keep == 0) < w / 2).astype("uint8")
    flesh, n = ndimage.label(m[..., 0] > 90)  # scraps of patch once taken for skin go too, neck and hands stay
    small = np.bincount(flesh.ravel()) < 3500 * s * s
    bare = (m[..., 0] > 200) & ~(small[flesh] & (flesh > 0))
    hole[bare] = 0
    good = ((hole == 0) & (m[..., 0] < 60) & (m[..., 1] > 128)).astype(float)  # cloth of the tunic round it
    out, left = c.astype(float), hole > 0
    for r in (4, 9, 20, 45, 100):
        k_ = np.maximum(ndimage.gaussian_filter(good, r * s), 1e-9)
        far = np.dstack([ndimage.gaussian_filter(out[..., i] * good, r * s) / k_ for i in range(3)])
        now = left & (k_ > 0.03)
        out[now] = far[now]
        left &= ~now
    grain = np.random.default_rng(3).normal(0, 3.0, c.shape[:2])[..., None]
    out = np.where(hole[..., None] > 0, np.clip(out + grain, 0, 255), c).astype("uint8")
    m[hole > 0] = (0, 255, 0)
    Image.fromarray(out).save(D + k + "_col.webp", quality=95, method=5)
    Image.fromarray(m).save(D + k + "_mask.webp", quality=95, method=5)
    print(k, int(keep.sum()), int(hole.sum()))
