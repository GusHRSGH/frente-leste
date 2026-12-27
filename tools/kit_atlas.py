"""One picture for all carried pieces: python tools/kit_atlas.py

Lays the tiles of tools/blender/kit_pieces.py out as tools/kit_table.py says, draws the straps, and writes
assets/textures/gear/gear_col.webp (alpha: how much it shines) and gear_nrm.webp. Also the icons of the
inventory, assets/ui/items/<item>.webp, cut from assets/refs/kit.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from kit_pictures import LOOSE, WORN
from kit_table import ATLAS, PIECES, STRAPS, STRIP, STRIP_Y, tile_of
from picture_edit import ROOT, cutout
from soldier_weights import Glb

TILES = os.path.join(ROOT, 'assets/models/gear/raw/tiles')
OUT = os.path.join(ROOT, 'assets/textures/gear')
rng = np.random.default_rng(3)


def noise(h, w, cell):
    a = rng.random((h // cell + 2, w // cell + 2)) * 255
    return np.asarray(Image.fromarray(a.astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255 - 0.5


def strap(name):
    """STRIP pixels, runs along the picture's width: half a metre of it (a buckle: just itself)."""
    w, h = STRIP
    v = np.abs((np.arange(h) + 0.5) / h - 0.5)[:, None] * 2
    if name == 'mg_belt':
        w, h = 512, 24
        col = np.zeros((h, w, 3), np.float32) + [0.10, 0.10, 0.09]
        sh = np.full((h, w), 0.6, np.float32)
        hgt = np.zeros((h, w), np.float32)
        for i in range(20):
            x0 = i * w / 20
            for x in range(int(x0), int(x0 + w / 20)):
                u = (x - x0) / (w / 20)
                if 0.12 < u < 0.88:
                    r = np.sqrt(max(0.0, 1 - ((u - 0.5) / 0.38) ** 2))
                    hgt[:, x] = r
                    brass = np.array([0.42, 0.31, 0.14]) * (0.45 + 0.6 * r)
                    col[:, x % w] = brass
                    col[-6:, x % w] = np.array([0.30, 0.18, 0.11]) * (0.45 + 0.6 * r)  # the bullets' tips
                    col[8:12, x % w] = np.array([0.13, 0.13, 0.12]) * (0.6 + 0.5 * r)  # the link
        big = lambda a: np.asarray(Image.fromarray(a.astype(np.float32)).resize(STRIP, Image.BICUBIC))  # noqa: E731
        return np.stack([big(col[..., i]) for i in range(3)], 2), big(sh), big(hgt) * 3
    if name.endswith('buckle'):
        W, H = 240, 160
        im = Image.new('RGB', (W, H), (66, 67, 61) if name[:2] == 'de' else (34, 23, 15))
        d = ImageDraw.Draw(im)
        if name[:2] == 'de':  # the plain field-grey box plate with its raised ring
            d.rectangle((3, 3, W - 4, H - 4), None, (48, 49, 45), 5)
            for r, c in ((58, (42, 43, 39)), (54, (96, 97, 89)), (48, (50, 51, 47)), (42, (68, 69, 63))):
                d.ellipse((W / 2 - r, H / 2 - r, W / 2 + r, H / 2 + r), c)
        else:  # an open frame with one tongue
            d.rounded_rectangle((18, 6, W - 60, H - 7), 16, None, (118, 114, 102), 17)
            d.line((60, H / 2, W - 62, H / 2), (128, 124, 110), 13)
        c = np.asarray(im.resize(STRIP, Image.LANCZOS), np.float32) / 255
        lum = c.mean(2)
        g = noise(h, w, 56) * 0.45  # drawn wide, worn narrow: no fine grain here
        return c * (1 + g[..., None]), np.where(lum > 0.16, 0.62, 0.3).astype(np.float32), lum * 5
    leather = name != 'su_strap'
    base = {'de_belt': (0.105, 0.085, 0.069), 'de_strap': (0.112, 0.090, 0.071), 'su_belt': (0.205, 0.132, 0.080), 'su_strap': (0.275, 0.245, 0.160)}[name]
    col = np.zeros((h, w, 3), np.float32) + base
    x, yy = np.arange(w)[None], np.arange(h)[:, None]
    fine, mid, big = noise(h, w, 2), noise(h, w, 9), noise(h, w, 56)
    if leather:  # creased across, cracked, worn brown along the edges and wherever it bends
        crease = np.clip(np.repeat(noise(1, w, 5), h, 0) * 1.6 + mid * 1.2 - 0.42, 0, 1)
        hgt = fine * 0.5 + mid * 1.2 - crease * 3
        col = col * (1 + 0.35 * fine + 0.45 * mid + 0.55 * big)[..., None] * (1 - 0.55 * crease)[..., None]
        rub = np.clip((v - 0.80) / 0.2 + mid * 0.9 + big * 0.7, 0, 1) * (v > 0.55) + np.clip(big + mid - 0.34, 0, 0.5)
        tan = np.array([0.36, 0.262, 0.175]) if name[:2] == 'de' else np.array([0.42, 0.285, 0.17])
        col = col + (tan * (0.85 + fine)[..., None] - col) * np.clip(rub * 0.62, 0, 0.6)[..., None]
        groove = np.exp(-((v - 0.70) / 0.05) ** 2)
        stitch = groove * ((x // 6) % 2 == 0)
        col = col * (1 - 0.35 * groove)[..., None] + stitch[..., None] * [0.045, 0.036, 0.025]
        hgt = hgt - groove * 1.2 + stitch * 1.5
        shine = 0.30 + 0.16 * rub
    else:  # webbing: ribs along it, dirt in them, frayed pale edges
        rib = np.sin(yy * 2 * np.pi / 5.0) * 0.5 + np.sin(x * 2 * np.pi / 4.0) * 0.35
        col = col * (1 + 0.16 * rib + 0.25 * fine + 0.35 * mid + 0.55 * big)[..., None]
        soil = np.clip(big * 1.2 + mid + 0.12, 0, 0.7)
        col = col + (np.array([0.13, 0.10, 0.068]) - col) * soil[..., None]
        col = col * (1 + 0.28 * (v > 0.86))[..., None]
        hgt, shine = rib * 0.8 + mid, np.zeros((h, w), np.float32)
    if name in ('de_strap', 'su_strap'):  # adjusting holes, and one buckle in every half metre
        for i in range(5):
            r = np.hypot(x - (360 + i * 40), yy - h / 2)
            hole = np.clip((6.5 - r) / 2, 0, 1)
            col = col * (1 - 0.8 * hole)[..., None]
            hgt = hgt - 3 * hole
        dx, dy = np.abs(x - 610) / 38, v / 0.96
        o = np.maximum(dx, dy)
        frame = np.clip((1 - o) * 12, 0, 1) * np.clip((o - 0.66) * 12, 0, 1)
        frame = np.maximum(frame, np.clip((0.13 - v) * 20, 0, 1) * (np.abs(x - 610) < 34))
        dark = np.exp(-np.clip(o - 1, 0, 9) * 7) * (o >= 1) + 0.7 * (o < 0.66)
        steel = np.array([0.30, 0.295, 0.275]) * (1 + 0.6 * mid + 0.5 * fine)[..., None]
        col = col * (1 - 0.55 * dark)[..., None] * (1 - frame[..., None]) + steel * frame[..., None]
        hgt, shine = hgt * (1 - frame) + frame * 5, shine * (1 - frame) + 0.66 * frame
        keep = np.clip((13 - np.abs(x - 700)) / 3, 0, 1)  # the loop that holds the loose end
        col, hgt = col * (1 - 0.30 * keep)[..., None], hgt + keep * 3
    return np.clip(col, 0.01, 1), np.asarray(shine, np.float32) * np.ones((h, w), np.float32), hgt * 0.45


def aged(im, on, name, shine):
    """Every thing as it looks after a summer of war: dirt that gathers in patches and hollows, edges rubbed, wood gone
    dark with sweat. Red crosses and white fields stay what they are, only dirtier."""
    f = im.astype(np.float32) / 255
    h, w = f.shape[:2]
    lw = np.array([0.3, 0.59, 0.11])
    l = f @ lw
    wood = np.clip((f[..., 0] - f[..., 2] - 0.20) / 0.08, 0, 1) * np.clip((l - 0.30) / 0.08, 0, 1) * (f[..., 1] > f[..., 0] * 0.62)
    f = f * (1 - wood[..., None] * [0.36, 0.42, 0.46])
    l = f @ lw
    soft = np.asarray(Image.fromarray((l * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(w / 90)), np.float32) / 255
    line = np.clip(l / np.maximum(soft, 0.02) - 1, -0.6, 0.6)
    f = f * (1 + 0.55 * line)[..., None]  # seams, hems and folds speak louder
    k = w // 256
    big, mid, fine = noise(h, w, 34 * k), noise(h, w, 11 * k), noise(h, w, 3 * k)
    f = f * (1 + 0.42 * big + 0.26 * mid + 0.12 * fine)[..., None]
    tin = 'helmet' in name
    soil = np.clip(0.16 + 0.8 * big + 0.6 * mid + 0.3 * fine - 0.5 * line, 0, 1) * (0.38 if tin else 0.62 if shine < 0.1 else 0.42)
    f = f + (np.array([0.150, 0.118, 0.080]) - f) * soil[..., None]
    if shine >= 0.1 and not tin:  # leather and paint worn through in places
        rub = np.clip((mid + 0.8 * fine + 0.35 * line - 0.40) * 2.4, 0, 1) * (0.20 if shine > 0.35 else 0.34)
        f = f + (np.maximum(f * 1.7, 0.16 * np.array([1.12, 1.0, 0.86])) - f) * rub[..., None]
    return np.where(on[..., None], np.clip(f, 0, 1) * 255, im).astype(np.uint8)


def bumps(z):
    gy, gx = np.gradient(z)
    n = np.stack([-gx, gy, np.ones_like(z)], 2)
    return (n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5) * 255


STEEL = {'de_helmet': (0.232, 0.245, 0.228), 'su_helmet': (0.222, 0.234, 0.168)}  # as they were painted


def covered(g, name, box, s):
    """Where the piece itself lies on its tile, and where its flat top does. Black there is paint, not emptiness."""
    out = []
    pr = g.doc['meshes'][next(n for n in g.doc['nodes'] if n['name'] == name)['mesh']]['primitives'][0]
    at = {k: np.array(g.view(i)) for k, i in pr['attributes'].items()}
    px = at['TEXCOORD_0'] * np.array(ATLAS) - np.array(box)
    tri = np.array(g.view(pr['indices'])).reshape(-1, 3).astype(int)
    p = at['POSITION'][tri].astype(float)
    up = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    top = (up[:, 1] / np.maximum(np.linalg.norm(up, axis=1), 1e-12) > 0.7) & (p[:, :, 1].mean(1) > at['POSITION'][:, 1].max() * 0.6)
    for sel in (tri, tri[top]):
        m = Image.new('L', (s, s))
        d = ImageDraw.Draw(m)
        for f in sel:
            q = [tuple(map(float, a)) for a in px[f]]
            d.polygon(q, fill=255)
            d.line(q + q[:1], fill=255, width=5)
        out.append(np.asarray(m) > 0)
    return out


def atlas():
    g = Glb(os.path.join(ROOT, 'assets/models/gear/gear.glb'))
    col = np.zeros((ATLAS[1], ATLAS[0], 4), np.uint8)
    nrm = np.zeros((ATLAS[1], ATLAS[0], 3), np.uint8) + np.array([128, 128, 255], np.uint8)
    for n, d in PIECES.items():
        p = os.path.join(TILES, n + '_col.png')
        if not os.path.exists(p):
            print('missing', n)
            continue
        x, y, s = tile_of(n)
        i = int(s * 0.98)
        o = (s - i) // 2
        c = np.asarray(Image.open(p).convert('RGB').resize((i, i), Image.LANCZOS))
        if d['shine'] < 0.1 and d.get('origin') != 'rim':  # canvas no brighter than the uniform it hangs on, and calmer than the photo
            f = c.astype(np.float32)
            mid = np.median(f[f.sum(2) > 30], 0)
            k = min(1.0, (0.29 if n[:2] == 'de' else 0.345) * 255 / max(mid @ [0.3, 0.59, 0.11], 1))
            c = np.where(f.sum(2, keepdims=True) > 30, np.clip((mid + (f - mid) * 0.8) * k, 0, 255), 0).astype(np.uint8)
        elif 'med' not in n or 'helmet' not in n:  # chips and glints: fewer and duller than in the photo
            f = c.astype(np.float32)
            on = f.sum(2) > 30
            mid = np.median(f[on], 0)
            over = np.maximum((f @ [0.3, 0.59, 0.11]) / max(mid @ [0.3, 0.59, 0.11], 1) - 1.0, 0)
            grey = f.max(2) - f.min(2) < 26 + 0.25 * f.max(2)
            most = 0.14 if n in ('de_mask', 'de_m24', 'de_bundle', 'de_spade', 'su_rgd33', 'su_bundle', 'su_spade', 'de_ammobox') else 0.45  # painted tin
            calm = np.where(grey, (1 + most * np.tanh(over / most)) / (1 + over), 1.0)
            f = f * calm[..., None]
            if n in STEEL:
                want = np.array(STEEL[n]) * 255
                f = want * (1 + 0.80 * (f @ [0.3, 0.59, 0.11] / max(mid @ [0.3, 0.59, 0.11], 1) - 1))[..., None]
            c = np.where(on[..., None], np.clip(f, 0, 255), 0).astype(np.uint8)
        on, top = covered(g, n, (x, y), s)
        if n == 'de_cap':  # field-grey cloth, dull silver cords, a black peak
            f = c.astype(np.float32)
            l = f @ [0.3, 0.59, 0.11] / 255
            plain = f.max(2) - f.min(2) < 22
            felt = np.array([0.262, 0.278, 0.242]) * 255
            cloth = plain & (l > 0.17) & (l < 0.62)
            mid = np.median(l[cloth])
            f = np.where(cloth[..., None], felt * (1 + 0.5 * np.clip(l / mid - 1, -0.6, 0.4))[..., None], f)
            f = np.where((plain & (l >= 0.62))[..., None], np.array([0.47, 0.47, 0.44]) * 255 * (l / 0.8)[..., None], f)
            f = np.where((top[o:o + i, o:o + i] & plain & (l > 0.62))[..., None], felt, f)
            c = np.clip(f, 0, 255).astype(np.uint8)
        im = np.zeros((s, s, 3), np.uint8) + np.median(c[c.sum(2) > 12], 0).astype(np.uint8)
        im[o:o + i, o:o + i] = np.where(on[o:o + i, o:o + i, None] | (c.sum(2, keepdims=True) > 6), c, im[o:o + i, o:o + i])
        col[y:y + s, x:x + s, :3] = im
        im = aged(im, on, n, d['shine'])
        col[y:y + s, x:x + s, :3] = im
        lum = im.astype(np.float32) @ [0.3, 0.59, 0.11] / 255
        sat = (im.max(2).astype(np.float32) - im.min(2)) / np.maximum(im.max(2), 1)
        shine = np.full((s, s), d['shine'], np.float32)
        if d['shine'] < 0.1:  # leather straps and buckles on canvas
            shine = np.maximum(shine, 0.32 * ((lum < 0.16) | ((sat > 0.42) & (im[..., 0] > im[..., 1] * 1.25))))
        col[y:y + s, x:x + s, 3] = np.clip(shine * 255, 0, 255)
        nrm[y + o:y + o + i, x + o:x + o + i] = np.asarray(Image.open(os.path.join(TILES, n + '_nrm.png')).convert('RGB').resize((i, i), Image.LANCZOS))
    for k, n in enumerate(STRAPS):
        c, s, z = strap(n)
        y, (w, h) = STRIP_Y + k * STRIP[1], STRIP
        col[y:y + h, :w, :3] = np.clip(c, 0, 1) * 255
        col[y:y + h, :w, 3] = np.clip(s, 0, 1) * 255
        nrm[y:y + h, :w] = bumps(z)
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray(col).save(OUT + '/gear_col.webp', quality=92, method=5, exact=True)
    Image.fromarray(nrm).save(OUT + '/gear_nrm.webp', quality=93, method=5)


# item -> picture, where they differ
ICON = {'de_pouches': 'de_pouch', 'de_pouches_mp': 'de_pouch_mp', 'su_pouches': 'su_pouch', 'm24': 'de_m24', 'rgd33': 'su_rgd33', 'bundle_de': 'de_bundle', 'bundle_su': 'su_bundle', 'molotov': 'su_bottle'}


def icon(pic, item, side=192):
    src = os.path.join(ROOT, 'assets/refs/kit', pic + '.png')
    shot = os.path.join(ROOT, 'assets/models/gear/raw/shots', pic + '.png')
    if os.path.exists(shot):  # tools/blender/kit_handmade.py, already without a background
        out = Image.open(shot).convert('RGBA')
        out = out.crop(out.getchannel('A').point(lambda v: 255 if v > 40 else 0).getbbox())
        out.thumbnail((side, side), Image.LANCZOS)
        out.save(os.path.join(ROOT, 'assets/ui/items', item + '.webp'), quality=90)
        return
    cut = src[:-4] + '_cut.png'
    if not os.path.exists(cut):  # needs ComfyUI running, once for every picture
        cutout(src, cut)
    im = Image.open(src).convert('RGB')
    al = Image.open(cut).convert('L').resize(im.size, Image.LANCZOS)
    box = al.point(lambda v: 255 if v > 100 else 0).getbbox() or (0, 0) + im.size
    out = im.convert('RGBA')
    out.putalpha(al)
    out = out.crop((max(box[0] - 6, 0), max(box[1] - 6, 0), min(box[2] + 6, im.width), min(box[3] + 6, im.height)))
    out.thumbnail((side, side), Image.LANCZOS)
    os.makedirs(os.path.join(ROOT, 'assets/ui/items'), exist_ok=True)
    out.save(os.path.join(ROOT, 'assets/ui/items', item + '.webp'), quality=90)


def clothes():
    """The uniforms from the pictures of the men, the belts from their own strips."""
    to = os.path.join(ROOT, 'assets/ui/items/')
    for item, man, low in (('de_tunic', 'de_rifleman_v1', 0.56), ('su_tunic', 'su_rifleman_v1', 0.57), ('de_panzer', 'de_crew_v1', 0.52), ('su_overall', 'su_crew_v1', 0.9)):
        f = os.path.join(ROOT, 'assets/refs/bare', man + '_front')
        im = Image.open(f + '.png').convert('RGBA')
        al = Image.open(f + '_cut.png').convert('L').resize(im.size, Image.LANCZOS)
        x0, y0, x1, y1 = al.point(lambda v: 255 if v > 100 else 0).getbbox()
        a, h = np.asarray(im.convert('RGB')).astype(int), y1 - y0
        m = np.asarray(al).copy()
        skin = (a[..., 0] - a[..., 1] > 24) & (a[..., 0] - a[..., 2] > 38)
        yy, xx = np.mgrid[0:im.height, 0:im.width]
        side = np.abs(xx - (x0 + x1) / 2) > (x1 - x0) * 0.36
        m[yy < y0 + h * 0.165] = 0
        m[yy > y0 + h * low] = 0
        m[skin & (side | (yy < y0 + h * 0.2))] = 0
        im.putalpha(Image.fromarray(m).filter(ImageFilter.MedianFilter(7)))
        im = im.crop(im.getchannel('A').point(lambda v: 255 if v > 60 else 0).getbbox())
        im.thumbnail((192, 192), Image.LANCZOS)
        im.save(to + item + '.webp', quality=90)
    for item, name in (('de_belt', 'de_belt'), ('de_belt_plain', 'de_belt'), ('su_belt', 'su_belt')):
        w, h = 288, 96
        c = np.clip(strap(name)[0] * (2.0 if name[:2] == 'de' else 1.35), 0, 1) * 255
        band = Image.fromarray(c.astype(np.uint8)).resize((w, 30), Image.LANCZOS)
        im = Image.new('RGBA', (w, h))
        im.paste(band, (0, 33))
        d = ImageDraw.Draw(im)
        if name[:2] == 'de':
            if item == 'de_belt':  # the Y-straps lie over it
                tie = Image.fromarray(np.clip(strap('de_strap')[0] * 2.0 * 255, 0, 255).astype(np.uint8)).resize((60, 13)).rotate(90, expand=True)
                for x in (52, 222):
                    im.paste(tie, (x, 2))
            d.rounded_rectangle((120, 28, 168, 68), 4, (118, 122, 116, 255), (62, 64, 62, 255), 2)
            d.ellipse((133, 37, 155, 59), None, (74, 77, 74, 255), 2)
        else:
            d.rounded_rectangle((124, 26, 162, 70), 5, None, (140, 134, 118, 255), 5)
            d.line((143, 48, 166, 48), (160, 152, 132, 255), 4)
        im.save(to + item + '.webp', quality=90)


if __name__ == '__main__':
    if '--icons' not in sys.argv:
        atlas()
    back = {v: k for k, v in ICON.items()}
    for p in list(WORN) + list(LOOSE):
        if os.path.exists(os.path.join(ROOT, 'assets/refs/kit', p + '.png')):
            icon(p, back.get(p, p))
    clothes()
