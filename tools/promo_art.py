"""The art of .github/: banner, social preview, store header and wallpaper, from two pictures of our opening.

    python tools/promo_art.py FOLDER        (de_1.png and de_3.png, 3840 wide, from tools/loading_shots.gd)

No trench, sandbags, mast or wheat around a post, no tanks: see CLAUDE.md, "A Coluna".
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

import brand

ROOT = Path(__file__).resolve().parents[1]
FROM = Path(sys.argv[1])


def scene(name, w, h, zoom=1.0, cx=.5, cy=.5, keep=.74):
    im = Image.open(FROM / name).convert("RGB")
    k = min(im.width / w, im.height / h) / zoom
    cw, ch = w * k, h * k
    x, y = min(max(cx * im.width - cw / 2, 0), im.width - cw), min(max(cy * im.height - ch / 2, 0), im.height - ch)
    a = np.asarray(im.resize((w, h), Image.LANCZOS, (x, y, x + cw, y + ch)), float) / 255
    grey = (a @ [.35, .5, .15])[..., None]
    return (grey + (a - grey) * keep) * [1.0, .97, .92]


def finish(a, logo_w, x, y, out, dark=.72, quality=90):
    """Darkens the side where the name stands and puts it there. x, y: where its middle goes, in parts."""
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.hypot((xx / w - x) / .46, (yy / h - y) / .75)
    a = a * (1 - dark * np.clip(1 - r, 0, 1) ** .8)[..., None]
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
    mark = brand.lettering(logo_w)
    im.alpha_composite(mark, (round(w * x - mark.width / 2), round(h * y - mark.height / 2)))
    im.convert("RGB").save(ROOT / ".github" / out, quality=quality)


if __name__ == "__main__":
    finish(scene("de_1.png", 1800, 520, 1, .5, .47), 560, .255, .28, "ostfront.png")
    finish(scene("de_1.png", 1280, 640, 1, .5, .5), 600, .5, .22, "social-preview.jpg")
    finish(scene("de_3.png", 920, 430, 1, .5, .45, .9) * 1.25, 480, .5, .25, "branding/steam-header.png")
    finish(scene("de_1.png", 3840, 2160), 900, .5, .20, "branding/ostfront-4k.jpg", .5)
