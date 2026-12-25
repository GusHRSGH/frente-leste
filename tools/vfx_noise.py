"""The noise every cloud of smoke, dust and fire is cut from: a 64-cube that repeats in all directions,
laid out as 8 x 8 slices. Red: big billows. Green: fine curls. Our own maths, nothing downloaded.

python tools/vfx_noise.py  ->  assets/textures/vfx/volume_noise.png
"""
import numpy as np
from PIL import Image

N = 64
rng = np.random.default_rng(1941)


def cells(k):
    """1 at the middle of a cell, 0 half way to its neighbours; k cells along each side, wrapped."""
    pts = rng.random((k, k, k, 3))
    g = (np.arange(N) + 0.5) / N * k
    z, y, x = np.meshgrid(g, g, g, indexing="ij")
    iz, iy, ix = z.astype(int), y.astype(int), x.astype(int)
    best = np.full((N, N, N), 9.0)
    for dz in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                cz, cy, cx = iz + dz, iy + dy, ix + dx
                p = pts[cz % k, cy % k, cx % k]
                d = (cz + p[..., 0] - z) ** 2 + (cy + p[..., 1] - y) ** 2 + (cx + p[..., 2] - x) ** 2
                best = np.minimum(best, d)
    return 1.0 - np.clip(np.sqrt(best), 0, 1)


def waves(k):
    """Soft gradients, k swells along each side."""
    f = np.fft.fftfreq(N) * N
    fz, fy, fx = np.meshgrid(f, f, f, indexing="ij")
    r = np.sqrt(fx ** 2 + fy ** 2 + fz ** 2)
    s = np.fft.fftn(rng.standard_normal((N, N, N))) * np.exp(-((r - k) / (k * 0.45)) ** 2)
    v = np.fft.ifftn(s).real
    return np.clip(v / (v.std() * 5.0) + 0.5, 0, 1)


def spread(v):
    lo, hi = np.percentile(v, [1, 99])
    return np.clip((v - lo) / (hi - lo), 0, 1)


big = spread(cells(4) * 0.55 + cells(8) * 0.25 + waves(3) * 0.55)
fine = spread(cells(11) * 0.55 + cells(20) * 0.3 + waves(12) * 0.4)
sheet = np.zeros((N * 8, N * 8, 3), np.uint8)
for s in range(N):
    y, x = s // 8 * N, s % 8 * N
    sheet[y:y + N, x:x + N, 0] = np.round(big[s] * 255)
    sheet[y:y + N, x:x + N, 1] = np.round(fine[s] * 255)
Image.fromarray(sheet).save("assets/textures/vfx/volume_noise.png", optimize=True)
print("volume_noise.png", big.mean().round(2), fine.mean().round(2))
