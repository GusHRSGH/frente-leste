"""The face of the game: program icon, window icon, first picture, lettering, mouse pointer.

    python tools/brand.py

Writes assets/branding/ and the two .svg (then run Godot with --import). The mark is an O with cut corners and a whole
compass needle on its pin, the red half to the east. A lone red half was taken for an arrow: always draw both halves.
"""
import re
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = Path(__file__).resolve().parents[1] / "assets" / "branding"
IVORY, RED = (236, 227, 202), (206, 66, 40)
O_OUT = [(0, 15), (15, 0), (53, 0), (68, 15), (68, 85), (53, 100), (15, 100), (0, 85)]
O_IN = [(21, 22), (21, 78), (25, 82), (43, 82), (47, 78), (47, 22), (43, 18), (25, 18)]
PIN, REACH, WAIST = (34, 50), 48, 9
STEEL = (150, 152, 140)
# the rest of the word: where each letter stands and its outline
LETTERS = [(0, "M0 15L15 0H53L68 15V85L53 100H15L0 85ZM21 22V78L25 82H43L47 78V22L43 18H25Z"),
           (92, "M0 15L15 0H65V18H25L21 22V36L65 56V85L50 100H0V82H40L44 78V68L0 48Z"), (166, "M0 0H66V19H44V100H22V19H0Z"),
           (242, "M0 0H60V19H22V42H52V60H22V100H0Z"), (310, "M0 0H52L67 15V48L54 61L71 100H48L32 64H22V100H0ZM22 18V46H41L46 41V23L41 18Z"),
           (390, "M0 15L15 0H53L68 15V85L53 100H15L0 85ZM21 22V78L25 82H43L47 78V22L43 18H25Z"),
           (469, "M0 100V0H20L50 55V0H70V100H51L20 44V100Z"), (548, "M0 0H66V19H44V100H22V19H0Z")]


def needle(reach=REACH, waist=WAIST):
    """Its four facets: shape and colour, light from above."""
    x, y = PIN
    up, down, c = (x, y - waist), (x, y + waist), (x, y)
    e, w = (x + reach, y), (x - reach, y)
    return [([up, e, c], (224, 76, 48)), ([c, e, down], (164, 44, 28)), ([up, w, c], STEEL), ([c, w, down], (98, 100, 92))]


def rim(grow, reach=REACH, waist=WAIST):
    x, y = PIN
    return [(x - reach - grow * 2.4, y), (x, y - waist - grow), (x + reach + grow * 2.4, y), (x, y + waist + grow)]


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
    k, at = u * 1.0, (u * 30, u * 14)
    o, iron = mask(n, O_OUT, hole=O_IN, at=at, k=k), mask(n, rim(0), at=at, k=k)
    # shadows first, then the paint: chipped where the plate stands proud
    sh = np.roll(soft(o, u * 1.8), (int(u * 1.9), int(u * 1.3)), (0, 1))
    base *= (1 - .62 * sh)[..., None]
    chip = noise(n, 7, 11) * .45 + noise(n, 22, 12) * .35 + noise(n, 90, 13) * .2
    near = 1 - np.clip((soft(o, u * 1.4) - .5) * 2.2, 0, 1)  # paint goes first at the edges
    a = np.asarray(o, float) / 255 * np.clip((chip - .245 - near * .085) * 22, 0, 1)
    ivory = np.array(IVORY, float) * (1.06 - .24 * yy + (grain - .5) * .16)[..., None] + lit(soft(o, u * .9), 620)[..., None]
    base = base * (1 - a[..., None]) + ivory * a[..., None]
    sh = np.roll(soft(iron, u * 1.5), (int(u * 2.6), int(u * 1.2)), (0, 1))
    base *= (1 - .62 * sh)[..., None]
    for shape, col in needle():
        a = np.asarray(mask(n, shape, at=at, k=k), float)[..., None] / 255
        base = base * (1 - a) + np.array(col, float) * (1 + (grain - .5) * .16 + (brush - .5) * .06)[..., None] * a
    base += (lit(soft(iron, u * .5), 300) * (np.asarray(iron, float) / 255))[..., None]
    yy, xx = np.mgrid[0:n, 0:n] / u
    far = np.hypot(xx - at[0] / u - PIN[0], yy - at[1] / u - PIN[1])
    for r, col in ((4.1, (226, 216, 190)), (2.7, (26, 30, 28))):
        a = np.clip((r - far) * u, 0, 1)[..., None]
        base = base * (1 - a) + np.array(col, float) * a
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
    f = lambda ps: [(m * .202 + x * k, m * .065 + y * k) for x, y in ps]
    d.polygon(f(O_OUT), fill=IVORY)
    d.polygon(f(O_IN), fill=(30, 38, 36, 255))
    d.polygon(f(rim(5, 50, 11)), fill=(30, 38, 36, 255))
    for shape, col in needle(52, 11):
        d.polygon(f(shape), fill=(226, 72, 42) if col[0] > 160 else (150, 154, 144))
    return im.resize((n, n), Image.LANCZOS)


def outline(path):
    """The corners of a path made of M, L, H, V and Z, one list for each closed part."""
    parts, x, y = [], 0, 0
    for c, nums in re.findall(r"([MLHVZ])([^MLHVZ]*)", path):
        v = [float(i) for i in nums.split()]
        if c == "M":
            parts.append([])
        if c != "Z":
            x, y = (v[0], y) if c == "H" else (x, v[0]) if c == "V" else v
            parts[-1].append((x, y))
    return parts


def wordmark(h=400, over=4):
    """OSTFRONT; the needle stands clear of its O by a thin gap, so that it reads on any ground."""
    k, left = h * over / 100, 16
    im = Image.new("L", (round(630 * k), h * over), 0)
    d = ImageDraw.Draw(im)
    f = lambda ps, at=0: [((left + at + x) * k, y * k) for x, y in ps]
    for at, path in LETTERS:
        for i, part in enumerate(outline(path)):
            d.polygon(f(part, at), fill=0 if i else 255)
    d.polygon(f(rim(2.6)), fill=0)
    out = Image.new("RGBA", im.size, (243, 238, 219, 0))
    out.putalpha(im)
    d = ImageDraw.Draw(out)
    for shape, col in needle():
        d.polygon(f(shape), fill=col + (255,))
    x, y = f([PIN])[0]
    d.ellipse((x - 3 * k, y - 3 * k, x + 3 * k, y + 3 * k), fill=(243, 238, 219, 255))
    return out.resize((round(630 * h / 100), h), Image.LANCZOS)


def vectors():
    """The same mark for whoever needs it as lines."""
    pts = lambda ps: "M" + "L".join(f"{x:g} {y:g}" for x, y in ps) + "Z"
    hand = f'<path fill="BACK" d="{pts(rim(2.6))}"/>' + "".join(f'<path fill="#{c[0]:02x}{c[1]:02x}{c[2]:02x}" d="{pts(s)}"/>' for s, c in needle())
    hand += f'<circle cx="{PIN[0]}" cy="{PIN[1]}" r="3" fill="#f3eedb"/>'
    letter = lambda at, p: f'<path transform="translate({at})" fill="#f3eedb" fill-rule="evenodd" d="{p}"/>'
    (OUT / "ostfront.svg").write_text('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128"><title>Under Orders: Ostfront</title>\n'
        '<rect width="128" height="128" rx="20" fill="#18201f"/>\n<g transform="translate(30 14)">' + letter(0, LETTERS[0][1]) + hand.replace("BACK", "#18201f") + "</g>\n</svg>\n", encoding="utf-8", newline="\n")
    (OUT.parents[1] / ".github/branding/wordmark.svg").write_text('<svg xmlns="http://www.w3.org/2000/svg" width="2520" height="540" viewBox="-16 -35 630 135">\n<title>Under Orders: Ostfront</title>\n'
        '<path fill="#d34830" d="M-16 -20h67v4h-67zm563 0h67v4h-67z"/>\n<text x="299" y="-10" fill="#f3eedb" text-anchor="middle" font-family="Georgia,serif" font-weight="bold" font-size="24" textLength="430" lengthAdjust="spacing">UNDER ORDERS</text>\n'
        '<mask id="gap"><path fill="#fff" d="M-20 -5h640v110h-640z"/><path fill="#000" d="' + pts(rim(2.6)) + '"/></mask>\n'
        '<g mask="url(#gap)">' + "\n".join(letter(*l) for l in LETTERS) + "</g>\n" + hand.split("/>", 1)[1] + "\n</svg>\n", encoding="utf-8", newline="\n")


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
    """The red half of the needle as the mouse pointer, with the pin where the hand would hold it."""
    m, q = 32 * 16, 2 ** -.5
    im = Image.new("RGBA", (m, m), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    f = lambda ps: [((1.6 + (a * .92 - b) * q) * 16, (1.6 + (a * 1.08 + b) * q) * 16) for a, b in ps]  # a: along from the tip, b: across
    whole = [(0, 0), (25, -7.2), (34, 0), (25, 7.2)]
    d.line(f(whole + whole[:2]), fill=(14, 15, 13, 255), width=38, joint="curve")
    d.polygon(f([(0, 0), (25, -7.2), (25, 0)]), fill=(232, 84, 54, 255))
    d.polygon(f([(0, 0), (25, 7.2), (25, 0)]), fill=(178, 48, 30, 255))
    d.polygon(f([(25, -7.2), (34, 0), (25, 7.2)]), fill=IVORY + (255,))
    (x, y), r = f([(25, 0)])[0], 34
    d.ellipse((x - r, y - r, x + r, y + r), fill=IVORY + (255,), outline=(14, 15, 13, 255), width=12)
    return im.resize((32, 32), Image.LANCZOS)


if __name__ == "__main__":
    big = emblem()
    big.resize((512, 512), Image.LANCZOS).save(OUT / "ostfront.png")
    sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
    pics = [small(s) if s <= 32 else big.resize((s, s), Image.LANCZOS).filter(ImageFilter.UnsharpMask(1, 60 if s < 100 else 0, 0)) for s in sizes]
    pics[-1].save(OUT / "ostfront.ico", sizes=[(s, s) for s in sizes], append_images=pics[:-1], bitmap_format="bmp")
    vectors()
    wordmark().save(OUT / "wordmark.png")
    lettering(1200).save(OUT / "logo.png")
    splash().save(OUT / "boot_splash.png")
    pointer().save(OUT / "pointer.png")
