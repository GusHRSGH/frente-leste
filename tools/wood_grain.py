"""Draws assets/textures/world/wood_grain.png: grain, splits and knots of weathered timber, for the prop
shader (R: light and dark of the grain, G: cracks). Tiles both ways; the grain runs along x.
Run with a Python that has Pillow and numpy."""
import os

import numpy as np
from PIL import Image

N = 1024
r = np.random.default_rng(3)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures", "world", "wood_grain.png")


def noise(fx, fy, octaves=4):
    """Tiling noise with features N/fx by N/fy pixels large."""
    kx = np.fft.fftfreq(N) * N
    X, Y = np.meshgrid(kx, kx)
    out = np.zeros((N, N))
    for o in range(octaves):
        f = np.exp(-((X / (fx * 2 ** o)) ** 2 + (Y / (fy * 2 ** o)) ** 2))
        n = np.real(np.fft.ifft2(np.fft.fft2(r.normal(size=(N, N))) * f))
        out += n / n.std() * 0.6 ** o
    return out / out.std()


Y, X = np.mgrid[0:N, 0:N].astype(float)
bend = noise(2, 5, 3) * 7
knots = np.zeros((N, N))
for i in range(13):
    x, y, s = r.uniform(0, N), r.uniform(0, N), r.uniform(9, 20)
    dx = (X - x + N / 2) % N - N / 2
    dy = (Y - y + N / 2) % N - N / 2
    d = np.exp(-(dx / (s * 3.6)) ** 2 - (dy / (s * 1.5)) ** 2)
    bend += d * np.sign(dy) * s * 1.1
    knots = np.maximum(knots, np.exp(-(dx / s) ** 2 - (dy / (s * 0.62)) ** 2))
fine = noise(3, 260, 2)
broad = noise(2, 46, 3)
iy, ix = ((Y + bend) % N).astype(int), X.astype(int)
g = 0.55 + 0.17 * fine[iy, ix] + 0.13 * broad[iy, ix] + 0.05 * noise(8, 8, 3)
split = noise(5, 150, 1)[iy, ix]
crack = np.clip((split - 1.75) * 1.5, 0, 1)
g = np.clip(g - knots * 0.42, 0, 1) * (1 - crack * 0.75)
im = np.dstack([g, crack, knots])
Image.fromarray(np.uint8(np.clip(im, 0, 1) * 255)).save(OUT)
