"""Grades the pictures of tools/map_pictures.gd for the menu: python tools/map_pictures.py FOLDER"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "assets" / "ui" / "maps"
OUT.mkdir(parents=True, exist_ok=True)
# the two pictures of each field and how much light each needs
PICK = {
    "eastern_sector_1941": ((3, 1.45), (0, 1.5)),
    "summer_forest": ((1, 1.5), (0, 1.25)),
    "winter_steppe": ((3, .95), (0, .95)),
    "rasputitsa_1941": ((1, 1.75), (3, 1.75)),
    "sandbox_flat": ((0, 1.35), (1, 1.35)),
}
W, H = 1280, 640

for name, shots in PICK.items():
    for n, (view, light) in enumerate(shots):
        im = Image.open(Path(sys.argv[1]) / f"{name}_view{view}.png").convert("RGB")
        w, h = im.size
        im = im.crop((0, h - w * H // W, w, h)).resize((W, H), Image.LANCZOS)  # the far edge of the world stays out
        x = np.asarray(im, float) / 255 * light
        grey = (x @ [.35, .5, .15])[..., None]
        x = grey + (x - grey) * .80
        x = x * np.array([1.05, 1.0, .91])
        x = np.where(x < .5, 2 * x * x * .55 + x * .45, x * .45 + (1 - 2 * (1 - x) ** 2) * .55)
        yy, xx = np.mgrid[-1:1:H * 1j, -1:1:W * 1j]
        x *= (1.04 - .30 * np.clip(xx ** 2 + yy ** 2 - .35, 0, 1))[..., None]
        x += np.random.default_rng(n).normal(0, .012, x.shape[:2])[..., None]
        Image.fromarray((np.clip(x, 0, 1) * 255).astype(np.uint8)).save(OUT / f"{name}_{n}.jpg", quality=85)
