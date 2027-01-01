"""Gives the pictures of tools/loading_shots.gd the look of an old colour print: python tools/loading_grade.py FOLDER"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "assets" / "ui" / "loading"
KEEP = {"su_1": .34}  # how much colour stays; the burning sky was all red

for i, p in enumerate(sorted(Path(sys.argv[1]).glob("??_?.png"))):
    x = np.asarray(Image.open(p).convert("RGB").resize((1920, 1080), Image.LANCZOS), float) / 255
    grey = (x @ [.35, .5, .15])[..., None]
    x = grey + (x - grey) * KEEP.get(p.stem, .62)
    x = x * np.array([1.02, .99, .93]) * .88
    x = x + (np.random.default_rng(i).normal(0, .022, x.shape[:2]))[..., None]
    Image.fromarray((np.clip(x, 0, 1) * 255).astype(np.uint8)).save(OUT / f"{p.stem}.jpg", quality=86)
