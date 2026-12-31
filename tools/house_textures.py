"""Textures for the village houses, made from the photographs in assets/textures/world:
tileable colour and normal maps of limewashed clay, thatch and old wood.

  lime_col   limewash with the bare patches painted over; alpha = how bare the spot is in clay_col
  clay_col   the same wall with its lime fallen off in patches
  straw_col, wood_col, and *_nrm for each.
  brick_col     old brick laid in lime; shingle_col: the photograph whole, houses.py cuts single boards out of it (SHINGLES)

python tools/house_textures.py     (needs numpy, scipy, Pillow), then godot --headless --path . --import
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage as nd

SRC, OUT = "assets/textures/world/", "assets/textures/houses/"


def load(name):
    return np.asarray(Image.open(SRC + name).convert("RGB"), np.float32) / 255


def tile(a, share=0.14):
    """Lets a picture repeat: its far edges are faded into its near ones."""
    for ax in (0, 1):
        n = a.shape[ax]
        w = int(n * share)
        a = np.moveaxis(a, ax, 0)
        t = np.linspace(0, 1, w).reshape((-1,) + (1,) * (a.ndim - 1))
        t = t * t * (3 - 2 * t)
        body = a[: n - w].copy()
        body[:w] = body[:w] * t + a[n - w:] * (1 - t)
        a = np.moveaxis(body, 0, ax)
    return a


def fit(a, w, h):
    return np.stack([np.asarray(Image.fromarray(a[..., i]).resize((w, h), Image.LANCZOS)) for i in range(a.shape[2])], -1)


def level(a, size):
    """Takes the large light and dark areas out, so the repeat does not show."""
    low = np.stack([nd.gaussian_filter(a[..., i], size, mode="wrap") for i in range(3)], -1)
    return np.clip(a * (a.mean((0, 1)) / np.maximum(low, 0.02)) ** 0.75, 0, 1)


def normal(height, power):
    s = 0
    for sig, k in ((0.7, 0.5), (2.0, 1.0), (5.0, 1.3)):
        s = s + nd.gaussian_filter(height, sig, mode="wrap") * k
    dx = (np.roll(s, -1, 1) - np.roll(s, 1, 1)) * power
    dy = (np.roll(s, -1, 0) - np.roll(s, 1, 0)) * power
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True) * 0.5 + 0.5


def save(name, a):
    a = (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(a).save(OUT + name + ".webp", quality=92, exact=True)  # exact: keep the colour where alpha is 0
    print(name, a.shape)


def main():
    os.makedirs(OUT, exist_ok=True)
    # ---- limewashed clay
    a = fit(tile(load("khata_clay_wall_02.jpg")), 1536, 1024)
    sat = (a.max(-1) - a.min(-1)) / np.maximum(a.max(-1), 0.05)
    bare = nd.gaussian_filter((sat > 0.42).astype(np.float32), 2.0, mode="wrap")
    bare = np.clip(bare * 1.4, 0, 1)
    hole = nd.binary_dilation(bare > 0.12, iterations=7)
    # Lime over the bare patches: colour taken from the lime around, relief from the photograph.
    w = (~hole).astype(np.float32)
    fill = np.stack([nd.gaussian_filter(a[..., i] * w, 40, mode="wrap") / np.maximum(nd.gaussian_filter(w, 40, mode="wrap"), 1e-3) for i in range(3)], -1)
    lum = a.mean(-1)
    rel = lum / np.maximum(nd.gaussian_filter(lum, 9, mode="wrap"), 0.05)
    soft = nd.gaussian_filter(hole.astype(np.float32), 4, mode="wrap")[..., None]
    lime = a * (1 - soft) + fill * np.clip(rel, 0.8, 1.15)[..., None] * soft
    grey = lime.mean(-1, keepdims=True)
    lime = grey + (lime - grey) * 0.6
    # How deep in a patch a spot lies: patches can shrink to their heart.
    deep = nd.distance_transform_edt(np.tile(bare > 0.4, (3, 3)))[1024:2048, 1536:3072]
    deep = np.clip(deep / 45.0, 0, 1) * 0.85 + (bare > 0.4) * 0.15
    clay = a.copy()
    g = clay.mean(-1, keepdims=True)
    clay = g + (clay - g) * 0.72
    save("lime_col", np.concatenate([lime, nd.gaussian_filter(deep, 1.0, mode="wrap")[..., None]], -1))
    save("clay_col", clay)
    save("lime_nrm", normal(lum * 0.5 - bare * 0.55, 5.0))
    # ---- thatch
    s = level(fit(tile(load("thatch_roof_01.jpg")), 1024, 1024), 120)
    green = np.clip((s[..., 1] - s[..., 0]) * 12, 0, 1)[..., None]
    s = s * (1 - green * 0.35)
    save("straw_col", s)
    save("straw_nrm", normal(s.mean(-1), 6.0))
    # ---- old wood: the six logs of the photograph, each cut out between its joints
    b = load("log_wall_01.jpg")
    rows = [(75, 185), (225, 340), (385, 490), (535, 635), (685, 785), (835, 945)]
    strips = [fit(b[y0:y1], 1024, 170 if i else 174) for i, (y0, y1) in enumerate(rows)]
    m = np.concatenate(strips, 0)
    n = int(1024 * 0.14)
    t = np.linspace(0, 1, n)[None, :, None]
    body = m[:, : 1024 - n].copy()
    body[:, :n] = body[:, :n] * t + m[:, 1024 - n:] * (1 - t)
    m = level(fit(body, 1024, 1024), 60)
    save("wood_col", m)
    save("wood_nrm", normal(m.mean(-1), 5.0))
    # ---- brick, and shingles
    k = level(fit(tile(load("red_brick_01.jpg"), 0.115), 1024, 1024), 200)
    g = k.mean(-1, keepdims=True)
    k = g + (k - g) * 0.8
    save("brick_col", k)
    save("brick_nrm", normal(k.mean(-1), 4.0))
    s = level(load("wood_shingles_02.jpg"), 160)
    save("shingle_col", s)
    save("shingle_nrm", normal(s.mean(-1), 5.0))


main()
