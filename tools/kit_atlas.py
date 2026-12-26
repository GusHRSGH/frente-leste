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
from kit_table import ATLAS, PIECES, STRAPS, STRIP_Y, tile_of
from picture_edit import ROOT, cutout
from soldier_weights import Glb

TILES = os.path.join(ROOT, 'assets/models/gear/raw/tiles')
OUT = os.path.join(ROOT, 'assets/textures/gear')
rng = np.random.default_rng(3)


def noise(h, w, cell):
    a = rng.random((h // cell + 2, w // cell + 2)) * 255
    return np.asarray(Image.fromarray(a.astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255 - 0.5


def strap(name):
    """512 x 24, runs along the picture's width."""
    h, w = 24, 512
    v = np.abs((np.arange(h) + 0.5) / h - 0.5)[:, None] * 2
    if name == 'mg_belt':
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
                    brass = np.array([0.50, 0.38, 0.17]) * (0.45 + 0.6 * r)
                    col[:, x % w] = brass
                    col[-6:, x % w] = np.array([0.33, 0.20, 0.13]) * (0.45 + 0.6 * r)  # the bullets' tips
                    col[8:12, x % w] = np.array([0.13, 0.13, 0.12]) * (0.6 + 0.5 * r)  # the link
        return col, sh, hgt * 3
    base = {'de_belt': (0.130, 0.102, 0.079), 'de_strap': (0.165, 0.127, 0.095), 'su_belt': (0.215, 0.145, 0.09), 'su_strap': (0.33, 0.29, 0.19)}[name]
    g = noise(h, w, 3) * 0.25 + noise(h, w, 24) * 0.35
    col = np.array(base, np.float32) * (1 + g[..., None])
    col = col * (1 + 0.25 * np.clip((v - 0.72) / 0.28, 0, 1) * (1.6 if name[:2] == 'de' else 1 if 'belt' in name else 0.4))[..., None]  # rubbed pale at the edges
    stitch = (np.abs(v - 0.74) < 0.06) & ((np.arange(w)[None] // 4) % 2 == 0)
    col = np.where(stitch[..., None], col * 1.14 + 0.006, col)
    return col, np.full((h, w), 0.32 if name != 'su_strap' else 0.0, np.float32), g * 0.7 - stitch * 0.3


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
        lum = im.astype(np.float32) @ [0.3, 0.59, 0.11] / 255
        sat = (im.max(2).astype(np.float32) - im.min(2)) / np.maximum(im.max(2), 1)
        shine = np.full((s, s), d['shine'], np.float32)
        if d['shine'] < 0.1:  # leather straps and buckles on canvas
            shine = np.maximum(shine, 0.32 * ((lum < 0.16) | ((sat > 0.42) & (im[..., 0] > im[..., 1] * 1.25))))
        col[y:y + s, x:x + s, 3] = np.clip(shine * 255, 0, 255)
        nrm[y + o:y + o + i, x + o:x + o + i] = np.asarray(Image.open(os.path.join(TILES, n + '_nrm.png')).convert('RGB').resize((i, i), Image.LANCZOS))
    for k, n in enumerate(STRAPS):
        c, s, z = strap(n)
        y = STRIP_Y + k * 24
        col[y:y + 24, :512, :3] = np.clip(c, 0, 1) * 255
        col[y:y + 24, :512, 3] = s * 255
        nrm[y:y + 24, :512] = bumps(z)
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
