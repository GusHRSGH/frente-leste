"""Icons of the battle screen from the side views of tools/unit_icons.gd:

    python tools/unit_icons.py FOLDER       (Pillow and numpy; then --import)

Writes assets/ui/unit_icons/<id>.png, white with alpha, so that the game can colour them: every tank by its
id in vehicles.json, and per side (de_, su_) rifle, smg, mg, sniper, at, mortar, plus medic.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

SRC = Path(sys.argv[1])
OUT = Path(__file__).resolve().parent.parent / "assets/ui/unit_icons"
W, H = 208, 80  # shown at 52 x 20 and smaller
BIG = 4

wide = lambda im, k: im.filter(ImageFilter.MaxFilter(k)) if k > 1 else im
thin = lambda im, k: im.filter(ImageFilter.MinFilter(k)) if k > 1 else im


def crop(ims):
    box = ims[0].point(lambda v: 255 * (v > 40)).getbbox()
    return [i.crop(box) for i in ims]


def fit(shape, light, w=W, h=H):
    """Both to the largest size that fits, in the middle, four times too big."""
    k = min(w * BIG / shape.width, h * BIG / shape.height)
    size = (max(1, round(shape.width * k)), max(1, round(shape.height * k)))
    out = []
    for im in (shape, light):
        page = Image.new("L", (W * BIG, H * BIG))
        page.paste(im.resize(size, Image.LANCZOS), ((W * BIG - size[0]) // 2, (H * BIG - size[1]) // 2))
        out.append(page)
    return out


def save(name, shape, light):
    a = np.asarray(shape, float) / 255 * (np.asarray(light, float) / 255)
    im = Image.fromarray((a * 255).astype(np.uint8)).resize((W, H), Image.LANCZOS)
    page = Image.new("RGBA", (W, H), (255, 255, 255, 0))
    page.putalpha(im)
    page.save(OUT / f"{name}.png")


def tank(name):
    a = np.asarray(Image.open(SRC / f"{name}.png").convert("RGB")).astype(float)
    on = a[..., 2] > 128
    core = np.logical_and.reduce([np.roll(on, k, 1) for k in range(-4, 5)])  # the aerial is thin sideways and goes,
    on = np.logical_or.reduce([np.roll(core, k, 1) for k in range(-4, 5)])  # the gun is not and stays
    shape = Image.fromarray((on * 255).astype(np.uint8))
    y, x = np.nonzero(np.asarray(shape))
    top, bottom = y.min(), y.max()
    light = np.full(a.shape[:2], 255.0)
    # Edges between the parts, from the distance to the viewer
    far = Image.fromarray(a[..., 1].astype(np.uint8))
    step = np.asarray(ImageChops.subtract(wide(far, 5), thin(far, 5))).astype(float)
    light[step > 9] = 95
    row = np.arange(a.shape[0])[:, None]
    light *= np.where(row > bottom - (bottom - top) * 0.36, 0.86, 1.0)  # the running gear steps back
    light *= 0.94 + 0.06 * np.clip((a[..., 0] - 90) / 100, 0, 1)
    shape = wide(shape, 7)
    light = Image.fromarray(np.where(a[..., 2] > 128, light, 255).clip(0, 255).astype(np.uint8))
    save(name, *fit(*crop([shape, light])))


def gun(name):
    a = np.asarray(Image.open(SRC / f"{name}.png").convert("RGB"))
    im = Image.fromarray(((a[..., 2] > 128) * 255).astype(np.uint8))
    return crop([im])[0]


def turned(im, deg):
    return crop([im.rotate(deg, Image.BICUBIC, expand=True)])[0]


def crossed(name, a, thick, deg=27):
    one = wide(a.resize((900, round(a.height * 900 / a.width))), thick)
    page = Image.new("L", (1300, 1300))
    r = one.rotate(deg, Image.BICUBIC, expand=True)
    page.paste(r, ((1300 - r.width) // 2, (1300 - r.height) // 2))
    other = page.transpose(Image.FLIP_LEFT_RIGHT)
    both = ImageChops.lighter(ImageChops.subtract(other, wide(page, 21)), page)
    both = crop([both])[0]
    save(name, *fit(both, Image.new("L", both.size, 255)))


def single(name, a, thick, deg=0):
    im = wide(a.resize((900, round(a.height * 900 / a.width))), thick)
    page = Image.new("L", (im.width + 40, im.height + 40)); page.paste(im, (20, 20))
    im = turned(wide(page, 3), deg) if deg else crop([page])[0]
    save(name, *fit(im, Image.new("L", im.size, 255)))


OUT.mkdir(parents=True, exist_ok=True)
guns = {"de": dict(rifle="kar98k", smg="mp40", mg="mg34", sniper="kar98k_zf", at="pzb39", mortar="legrw36"),
        "su": dict(rifle="mosin", smg="ppsh41", mg="dp28", sniper="mosin_pu", at="ptrd41", mortar="rm40")}
for side, g in guns.items():
    crossed(f"{side}_rifle", gun(g["rifle"]), 9)
    single(f"{side}_smg", gun(g["smg"]), 11, 8)
    single(f"{side}_mg", gun(g["mg"]), 11)
    single(f"{side}_sniper", gun(g["sniper"]), 11, 10)
    single(f"{side}_at", gun(g["at"]), 13)
    single(f"{side}_mortar", gun(g["mortar"]), 9, 58)
for f in SRC.glob("*.png"):
    if f.stem not in [x for g in guns.values() for x in g.values()]:
        tank(f.stem)
im = Image.new("L", (400, 400)); d = ImageDraw.Draw(im)
d.rounded_rectangle((140, 10, 260, 390), 18, fill=255); d.rounded_rectangle((10, 140, 390, 260), 18, fill=255)
save("medic", *fit(im, Image.new("L", im.size, 255)))
