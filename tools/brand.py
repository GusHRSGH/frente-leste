"""The face of the game: program icon, window icon, first picture, lettering, mouse pointer.

    python tools/brand.py

Writes assets/branding/ (then run Godot with --import). The shapes are those of .github/branding/wordmark.svg: an O with
cut corners and a compass needle that points east. Here they are paint on a steel plate that has been in the field.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = Path(__file__).resolve().parents[1] / "assets" / "branding"
IVORY, RED = (236, 227, 202), (206, 66, 40)
O_OUT = [(0, 15), (15, 0), (53, 0), (68, 15), (68, 85), (53, 100), (15, 100), (0, 85)]
O_IN = [(21, 22), (21, 78), (25, 82), (43, 82), (47, 78), (47, 22), (43, 18), (25, 18)]
NEEDLE = [(28, 60), (87, 29), (68, 58), (54, 52)]
NEEDLE_DARK = [(28, 60), (87, 29), (54, 52)]  # the facet turned from the light


def noise(n, cell, seed):
    r = np.random.default_rng(seed)
    k = max(2, n // cell)
    im = Image.fromarray((r.random((k, k)) * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC)
    return np.asarray(im, float) / 255


def mask(n, *polys, hole=None, at=(0, 0), k=1.0):
    im = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(im)
    f = lambda ps: [(at[0] + x * k, at[1] + y * k) for x, y in ps]
    for p in polys:
        d.polygon(f(p), fill=255)
    if hole:
        d.polygon(f(hole), fill=0)
    return im


def soft(im, r):
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r)), float) / 255


def lit(h, k):
    """Light from the upper left on a relief."""
    gy, gx = np.gradient(h)
    return -(gx + gy) * k


def emblem(n=1024):
    """The plate, the letter and the needle, as an RGBA picture."""
    u = n / 128
    plate = Image.new("L", (n, n), 0)
    ImageDraw.Draw(plate).rounded_rectangle((u * 2, u * 2, n - u * 2 - 1, n - u * 2 - 1), u * 19, fill=255)
    yy, xx = np.mgrid[0:n, 0:n] / n
    grain = noise(n, 3, 1) * .4 + noise(n, 9, 2) * .3 + noise(n, 60, 3) * .3
    brush = np.asarray(Image.fromarray((np.random.default_rng(4).random((n // 2, 24)) * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC), float) / 255
    base = np.stack([np.full((n, n), c) for c in (44., 52., 49.)], -1)
    base *= (1.30 - .62 * yy - .22 * np.hypot(xx - .42, yy - .35))[..., None]
    base *= (1 + (grain - .5) * .30 + (brush - .5) * .07)[..., None]
    edge = soft(plate, u * 1.1)
    base += lit(edge, 900)[..., None] * np.array([1., 1., .95]) * .8
    rust = np.clip((noise(n, 120, 7) * .6 + noise(n, 24, 8) * .4 - .60) * 5, 0, 1) * np.clip(1.25 - soft(plate, u * 9) * 1.3, 0, 1)
    base = base * (1 - .6 * rust[..., None]) + np.array([96., 52., 28.]) * .6 * rust[..., None]
    k, at = u * 1.0, (u * 25.5, u * 14)
    o, needle, dark = mask(n, O_OUT, hole=O_IN, at=at, k=k), mask(n, NEEDLE, at=at, k=k), mask(n, NEEDLE_DARK, at=at, k=k)
    # shadows first, then the paint: chipped where the plate stands proud
    sh = np.roll(soft(o, u * 1.8), (int(u * 1.9), int(u * 1.3)), (0, 1))
    base *= (1 - .62 * sh)[..., None]
    chip = noise(n, 7, 11) * .45 + noise(n, 22, 12) * .35 + noise(n, 90, 13) * .2
    near = 1 - np.clip((soft(o, u * 1.4) - .5) * 2.2, 0, 1)  # paint goes first at the edges
    a = np.asarray(o, float) / 255 * np.clip((chip - .245 - near * .085) * 22, 0, 1)
    ivory = np.array(IVORY, float) * (1.06 - .24 * yy + (grain - .5) * .16)[..., None] + lit(soft(o, u * .9), 620)[..., None]
    base = base * (1 - a[..., None]) + ivory * a[..., None]
    sh = np.roll(soft(needle, u * 1.5), (int(u * 2.4), int(u * 1.4)), (0, 1))
    base *= (1 - .55 * sh)[..., None]
    a, dk = np.asarray(needle, float) / 255, np.asarray(dark.filter(ImageFilter.GaussianBlur(u * .12)), float) / 255
    red = np.array(RED, float) * (1.16 - .42 * dk + (grain - .5) * .14)[..., None] + lit(soft(needle, u * .6), 380)[..., None]
    base = base * (1 - a[..., None]) + red * a[..., None]
    im = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8)).convert("RGBA")
    im.putalpha(plate)
    return im


def small(n):
    """Sixteen to thirty-two points: no room for wear, only the shape, and it fills the field."""
    m = n * 16
    im = Image.new("RGBA", (m, m), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, m - 1, m - 1), m * .16, fill=(30, 38, 36, 255))
    k = m / 114
    f = lambda ps: [(m * .135 + x * k, m * .065 + y * k) for x, y in ps]
    d.polygon(f(O_OUT), fill=IVORY)
    d.polygon(f(O_IN), fill=(30, 38, 36, 255))
    d.polygon(f([(22, 64), (91, 24), (70, 64), (54, 55)]), fill=(222, 70, 42))
    return im.resize((n, n), Image.LANCZOS)


def lettering(w):
    """The whole name on nothing: UNDER ORDERS between red rules, OSTFRONT below it."""
    word = Image.open(OUT / "wordmark.png").convert("RGBA")
    h = round(w * word.height / word.width)
    top = round(w * .105)
    im = Image.new("RGBA", (w, top + h), (0, 0, 0, 0))
    im.paste(word.resize((w, h), Image.LANCZOS), (0, top))
    d = ImageDraw.Draw(im)
    font = ImageFont.truetype("georgiab.ttf", round(w * .043))
    text, gap = "UNDER ORDERS", w * .0175
    wide = sum(d.textlength(c, font) + gap for c in text) - gap
    x = (w - wide) / 2
    for c in text:
        d.text((x, w * .030), c, font=font, fill=IVORY + (255,), anchor="lm")
        x += d.textlength(c, font) + gap
    bar = w * .125
    for x in (0, w - bar):
        d.rectangle((x, w * .0265, x + bar, w * .0335), fill=(206, 85, 56, 255))
    return im


def splash(w=1920, h=1080):
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.hypot((xx - w / 2) / w, (yy - h * .47) / h * .72)
    g = np.clip(1 - r * 1.75, 0, 1) ** 1.5
    c = np.array([7., 7., 6.]) + np.array([27., 31., 28.]) * g[..., None]
    c += (np.random.default_rng(5).random((h, w)) - .5)[..., None] * 2.2  # so the dark does not band
    im = Image.fromarray(np.clip(c, 0, 255).astype(np.uint8)).convert("RGBA")
    mark = lettering(860)
    im.alpha_composite(mark, ((w - mark.width) // 2, round(h * .47) - mark.height // 2))
    return im.convert("RGB")


def pointer():
    """The needle as the mouse pointer: ivory, dark round the edge, a red heel."""
    m = 32 * 16
    im = Image.new("RGBA", (m, m), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    f = lambda ps: [(x * 16, y * 16) for x, y in ps]
    shape = [(1.2, 1.2), (8.4, 24.6), (12.2, 14.6), (22.2, 10.4)]
    d.line(f(shape + shape[:2]), fill=(14, 15, 13, 255), width=40, joint="curve")
    d.polygon(f(shape), fill=IVORY + (255,))
    d.polygon(f([(1.2, 1.2), (12.2, 14.6), (22.2, 10.4)]), fill=(206, 196, 170, 255))
    d.polygon(f([(6.6, 18.8), (8.4, 24.6), (12.2, 14.6), (22.2, 10.4), (17.0, 8.15), (10.4, 11.7)]), fill=RED + (255,))
    return im.resize((32, 32), Image.LANCZOS)


if __name__ == "__main__":
    big = emblem()
    big.resize((512, 512), Image.LANCZOS).save(OUT / "ostfront.png")
    sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
    pics = [small(s) if s <= 32 else big.resize((s, s), Image.LANCZOS).filter(ImageFilter.UnsharpMask(1, 60 if s < 100 else 0, 0)) for s in sizes]
    pics[-1].save(OUT / "ostfront.ico", sizes=[(s, s) for s in sizes], append_images=pics[:-1], bitmap_format="bmp")
    lettering(1200).save(OUT / "logo.png")
    splash().save(OUT / "boot_splash.png")
    pointer().save(OUT / "pointer.png")
