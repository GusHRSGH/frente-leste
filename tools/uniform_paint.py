"""Repairs and prepares the soldiers' uniforms: python tools/uniform_paint.py [body ...]

The bodies come out of image-to-3D with one painted picture each: the front of the belt copied on the
back, stray red marks, chalk-white metal. This tool knows where every texel lies on the body, so it
paints by place: it brings every uniform to the colour it was issued in, dulls the metal, tells wool from
leather, steel and skin, and writes

  assets/textures/soldiers/<body>_col.webp   the uniform
  assets/textures/soldiers/<body>_mask.webp  R skin, G tunic, B trousers (what each man may vary)
  assets/textures/soldiers/<body>_nrm.webp   the folds
  assets/textures/soldiers/<body>_aux.webp   R how much sky each fold sees, G roughness, B leather and steel

Run it again after tools/blender/rig_trellis2_soldiers.py. The far version (<body>_lod1) has its own pictures.
"""
import io, json, os, struct, sys
import numpy as np
from PIL import Image, ImageFilter

SRC, OUT = 'assets/models/soldiers/raw/rigged/', 'assets/textures/soldiers/'
BODIES = ['de_rifleman', 'de_rifleman_b', 'de_officer', 'de_medic', 'de_crew', 'su_rifleman', 'su_rifleman_b', 'su_rifleman_pilotka', 'su_officer', 'su_medic', 'su_crew']


def glb(path):
    b = open(path, 'rb').read()
    n = struct.unpack('<I', b[12:16])[0]
    j = json.loads(b[20:20 + n])
    data = b[28 + n:]

    def acc(i):
        a = j['accessors'][i]
        v = j['bufferViews'][a['bufferView']]
        t = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}[a['componentType']]
        k = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}[a['type']]
        o = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        return np.frombuffer(data, t, a['count'] * k, o).reshape(a['count'], k)

    def img(i):
        v = j['bufferViews'][j['images'][j['textures'][i]['source'] if 'source' in j['textures'][i] else
                                         j['textures'][i]['extensions']['EXT_texture_webp']['source']]['bufferView']]
        o = v.get('byteOffset', 0)
        return Image.open(io.BytesIO(data[o:o + v['byteLength']])).convert('RGB')
    p = j['meshes'][0]['primitives'][0]
    m = j['materials'][p['material']]
    at = p['attributes']
    names = [j['nodes'][k]['name'] for k in j['skins'][0]['joints']]
    ji, w = acc(at['JOINTS_0']), acc(at['WEIGHTS_0'])
    bone = np.array([names[ji[k, w[k].argmax()]] for k in range(len(ji))])
    return dict(pos=acc(at['POSITION']), nor=acc(at['NORMAL']), uv=acc(at['TEXCOORD_0']), tri=acc(p['indices']).reshape(-1, 3),
                bone=bone, col=img(m['pbrMetallicRoughness']['baseColorTexture']['index']),
                nrm=img(m['normalTexture']['index']) if 'normalTexture' in m else None)


# What came out of the depot: tunic, trousers (sRGB). The generated pictures are darker or yellower.
CLOTH = {
    'de': ((0.275, 0.295, 0.245), (0.285, 0.29, 0.28)), 'de_officer': ((0.30, 0.318, 0.268), (0.285, 0.30, 0.265)),
    'de_crew': ((0.105, 0.105, 0.11), (0.105, 0.105, 0.11)), 'su': ((0.385, 0.35, 0.255), (0.355, 0.32, 0.23)),
    'su_officer': ((0.385, 0.34, 0.235), (0.165, 0.18, 0.24)), 'su_crew': ((0.22, 0.24, 0.285), (0.21, 0.23, 0.27)),
}

GROUPS = ['none', 'head', 'hand', 'arm', 'body', 'leg', 'foot']


def group(b):
    if b.startswith('head') or b.startswith('jaw') or b.startswith('neck'):
        return 1
    if b.startswith('hand') or b[0] == 'f' and b[1].isdigit():
        return 2
    if 'arm' in b:
        return 3
    if b.startswith('thigh') or b.startswith('shin'):
        return 5
    return 6 if b.startswith('foot') else 4


def raster(g, n):
    """For every texel of an n x n picture: the place on the body, its normal, its limb."""
    pos = np.zeros((n, n, 3), np.float32)
    nor = np.zeros((n, n, 3), np.float32)
    grp = np.zeros((n, n), np.uint8)
    gb = np.array([group(b) for b in g['bone']], np.uint8)
    uv = g['uv'] * n - 0.5
    for t in g['tri']:
        a, b, c = uv[t]
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 1
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, n - 1), min(y1, n - 1)
        d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(d) < 1e-9 or x1 < x0 or y1 < y0:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        v = ((X - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (Y - a[1])) / d
        w = ((b[0] - a[0]) * (Y - a[1]) - (X - a[0]) * (b[1] - a[1])) / d
        e = 1.5 / max(abs(d) ** 0.5, 1.0)  # a little past the edge, for the seams
        ok = (v >= -e) & (w >= -e) & (v + w <= 1 + e)
        edge = ok & ~((v >= 0) & (w >= 0) & (v + w <= 1)) & (grp[Y, X] > 0)
        ok &= ~edge
        if not ok.any():
            continue
        Y, X, v, w = Y[ok], X[ok], v[ok][:, None], w[ok][:, None]
        pos[Y, X] = g['pos'][t[0]] * (1 - v - w) + g['pos'][t[1]] * v + g['pos'][t[2]] * w
        nor[Y, X] = g['nor'][t[0]] * (1 - v - w) + g['nor'][t[1]] * v + g['nor'][t[2]] * w
        grp[Y, X] = gb[t[0]]
    return pos, nor / np.maximum(np.linalg.norm(nor, axis=2, keepdims=True), 1e-6), grp


def soft(m, r=1.2):
    return np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), np.float32)[..., None] / 255


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def import_as(path, normal):
    """Godot must shrink them well for distant men and keep them small on the card."""
    p = path + '.import'
    if not os.path.exists(p):
        return
    s = open(p, encoding='utf-8').read()
    for a, b in (('compress/mode=0', 'compress/mode=2'), ('mipmaps/generate=false', 'mipmaps/generate=true'), ('compress/normal_map=0', 'compress/normal_map=%d' % (1 if normal else 0)), ('detect_3d/compress_to=1', 'detect_3d/compress_to=0')):
        s = s.replace(a, b)
    open(p, 'w', encoding='utf-8', newline='\n').write(s)


def paint(body):
    g = glb(SRC + body + '.glb')
    n = g['col'].size[0]
    c = np.asarray(g['col'], np.float32) / 255
    pos, nor, grp = raster(g, n)
    x, y, z = pos[..., 0], pos[..., 1], pos[..., 2]
    r, gr, b = c[..., 0], c[..., 1], c[..., 2]
    lum = c @ np.array([0.3, 0.59, 0.11], np.float32)
    sat = c.max(2) - c.min(2)
    de = body.startswith('de_')
    # The hands were replaced by ones with fingers, one flat colour: all of them are skin.
    skin = ((grp == 2) & (r > gr * 1.1)) | ((grp == 1) & (y < 1.7) & (r > gr * 1.13) & (b > r * 0.42) & (b < gr * 1.06) & (r > 0.27))
    # what is left of the first hand shows inside the cuff
    stump = (grp == 3) & (r > gr * 1.13) & (r > 0.3) & (y < 1.05)
    top = (grp == 4) | (grp == 3)
    legs = grp == 5
    rng = np.random.default_rng(len(body))
    grain = np.asarray(Image.fromarray((rng.random((n // 4, n // 4)) * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC), np.float32) / 255 - 0.5

    def cloth_of(area):
        k = area & (lum > 0.1) & (sat < 0.24) & ~skin
        return np.median(c[k], axis=0)
    tunic, trou = cloth_of(top if de else grp == 3), cloth_of(legs & (y > 0.55))
    # The rolled greatcoat across a Soviet rifleman's chest: greyer wool than his shirt.
    roll = np.zeros((n, n), np.float32)
    if body.startswith('su_rifleman'):
        grey = (b / np.maximum(gr, 0.02) > tunic[2] / tunic[1] + 0.05) & (lum > 0.22) & (sat < 0.16) & ~skin & (grp == 4) & (y > 0.85)
        have = Image.fromarray(((grp > 0) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(n / 200))
        near = Image.fromarray((grey * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(n / 200))
        roll = step(0.45, 0.6, np.asarray(near, np.float32) / np.maximum(np.asarray(have, np.float32), 20)) * (grp == 4) * ~skin
    back = (nor[..., 2] > 0.1) & (z > 0) & (grp == 4)

    def cover(where, colour, keep=0.0, r=1.2):
        k = soft(where & (grp > 0), r)
        lit = 1 + grain[..., None] * 0.16 + (np.clip(lum, 0, 0.6)[..., None] - 0.3) * keep
        c[:] = c * (1 - k) + np.asarray(colour, np.float32) * lit * k

    if de and body.startswith('de_rifleman') or body.startswith('de_medic'):
        # A private's shoulder boards are field grey, not a general's silver.
        cover(top & (y > 1.33) & (np.abs(x) > 0.07) & (lum > tunic.mean() * 1.7) & (sat < 0.2), tunic * 0.86, 0.5, 0.8)
    cover(stump, tunic * 0.45, 0.0, 1.8)
    purple = (grp > 1) & (b > gr * 1.08) & (b > r * 1.02) & (b > 0.25) & (y > 1.0) & (z > -0.02)
    if not body.endswith('crew'):
        cover(purple, tunic, 0.4)
    if 'medic' in body:
        cover(back & (y > 1.1) & (r > gr * 1.5), tunic)
    # White metal goes dull.
    lum2 = c @ np.array([0.3, 0.59, 0.11], np.float32)
    white = (lum2 > 0.5) & ((c.max(2) - c.min(2)) < 0.14) & ~skin & (grp != 1)
    if 'medic' in body:
        white &= ~((grp == 3) & (y > 1.05))  # the armband stays white
    k = soft(white, 0.8) * 0.6
    c = c * (1 - k) + (lum2[..., None] * np.array([0.5, 0.51, 0.47], np.float32)) * k

    def like(col, area, tol):
        d = np.abs(c / np.maximum(lum2[..., None], 0.02) - col / (col @ np.array([0.3, 0.59, 0.11]))).max(2)
        q = lum2 / max(float(col @ np.array([0.3, 0.59, 0.11])), 0.02)
        return area * (1 - step(tol, tol * 1.7, d)) * step(0.45, 0.62, q) * (1 - step(1.7, 2.1, q)) * ~skin
    mask = np.stack([skin.astype(np.float32), like(tunic, top | (legs & (y > 0.72)) | ((grp == 1) & (y < 1.47)), 0.2), like(trou, legs & ((y > 0.42) | (lum > trou.mean() * 0.6)), 0.2)], 2)
    mask[..., 1] *= (1 - mask[..., 2] * legs) * (1 - roll)
    # Every man in the colour of the depot, cloth first, what he carries half as much.
    want = CLOTH.get(body.replace('_lod1', ''), CLOTH[body[:2]])
    gt, gl = np.array(want[0]) / np.maximum(tunic, 0.03), np.array(want[1]) / np.maximum(trou, 0.03)
    # One dye: the pictures are blotched green and grey, wool only varies in how dark it is.
    for k, tone in ((1, tunic), (2, trou)):
        w = np.array([0.3, 0.59, 0.11], np.float32)
        even = (c @ w)[..., None] * tone / (tone @ w)
        c = c + (even - c) * mask[..., k:k + 1] * 0.75
    lift = float(np.clip(gt.mean(), 0.7, 1.9)) ** 0.5
    gain = np.full(c.shape, lift, np.float32)
    gain = gain * (1 - mask[..., 1:2]) + gt * mask[..., 1:2]
    gain = gain * (1 - mask[..., 2:3]) + gl * mask[..., 2:3]
    gain = gain * (1 - mask[..., :1]) + mask[..., :1]
    if roll.any():
        coat = np.array([0.33, 0.30, 0.265]) / np.median(c[roll > 0.5], axis=0)
        gain = gain * (1 - roll[..., None]) + coat * roll[..., None]
    c = np.clip(c * gain, 0, 1)
    # Metal, lace and cloth stains stay below chalk white; only the red cross bands are really white.
    lit = c @ np.array([0.3, 0.59, 0.11], np.float32)
    cap = np.where(lit > 0.27, 0.27 + (lit - 0.27) * 0.25, lit) / np.maximum(lit, 0.02)
    hot = (grp > 2) & ~skin & (sat < 0.35)
    if 'medic' in body:
        hot &= ~(((grp == 3) & (y > 1.05)) | ((grp == 4) & (y < 1.1)))
    c = np.where(hot[..., None], c * cap[..., None], c)
    if 'pilotka' not in body:  # boots are blackened leather, however brown the picture
        k = soft(((grp == 6) | (grp == 5) & (y < 0.42)) & (mask[..., 1] + mask[..., 2] < 0.4), 1.5) * 0.75
        c = c * (1 - k) + (c @ np.array([0.3, 0.59, 0.11], np.float32))[..., None] * np.array([0.74, 0.68, 0.62], np.float32) * k
    # A face from a picture is lit and shaded already: bring all of them to one exposure.
    face = skin & (grp == 1)
    if face.any():
        k = np.array([0.54, 0.40, 0.32]) / np.median(c[face], axis=0)
        c = np.where(soft(face, 1.0) > 0, c * (1 + (k - 1) * soft(face, 1.5)), c)
    hands = skin & (grp == 2)
    if hands.any() and face.any():
        k = np.median(c[face], axis=0) * 0.93 / np.median(c[hands], axis=0)
        c = np.where(hands[..., None], c * k, c)
    c = np.clip(c, 0, 1)
    ao = np.asarray(Image.open(SRC + body + '_ao.png').convert('L').resize((n, n), Image.BICUBIC), np.float32) / 255
    ao = np.where(grp == 2, 0.92, ao)
    lum3 = c @ np.array([0.3, 0.59, 0.11], np.float32)
    sat3 = c.max(2) - c.min(2)
    wool = np.clip(mask[..., 1] + mask[..., 2] + roll, 0, 1)
    hide = (1 - wool) * (1 - mask[..., 0]) * (grp > 0)
    boots = ((grp == 6) | ((grp == 5) & (y < 0.42))) & (lum3 < 0.3)
    steel = (grp == 1) & (y > 1.6) & ('pilotka' not in body) & ('crew' not in body) & ('officer' not in body)
    rough = 0.94 * wool + 0.52 * mask[..., 0] + hide * 0.72
    rough = np.where(boots, 0.5 + 0.3 * lum3, rough)
    rough = np.where(steel & (mask[..., 0] < 0.5), 0.56, rough)
    rough = np.where((hide > 0.5) & (lum3 > 0.42) & (sat3 < 0.12) & (grp == 4), 0.38, rough)  # buckles
    aux = np.stack([ao, np.clip(rough, 0, 1), np.where(steel, 1.0, hide)], 2)
    # Empty texels take their neighbours' colour, so that no black line shows far away.
    im = Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8))
    full = np.asarray(im, np.float32)
    have = (grp > 0).astype(np.float32)[..., None]
    fill, wsum = full * have, have
    for rad in (2, 6, 20):
        bl = np.stack([np.asarray(Image.fromarray(np.clip(full[..., i] * have[..., 0], 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(rad)), np.float32) for i in range(3)], 2)
        bw = np.asarray(Image.fromarray((have[..., 0] * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(rad)), np.float32)[..., None] / 255
        new = (bw > 0.02) & (wsum == 0)
        fill = np.where(new, bl / np.maximum(bw, 0.02), fill)
        wsum = np.where(new, 1, wsum)
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray(np.clip(fill, 0, 255).astype(np.uint8)).save(OUT + body + '_col.webp', quality=93, method=5)
    Image.fromarray((np.clip(mask, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7)).save(OUT + body + '_mask.webp', quality=90)
    Image.fromarray((np.clip(aux, 0, 1) * 255).astype(np.uint8)).resize((n // 2, n // 2), Image.LANCZOS).save(OUT + body + '_aux.webp', quality=92)
    if g['nrm'] is not None:
        g['nrm'].save(OUT + body + '_nrm.webp', quality=94, method=5)
    for k in ('col', 'mask', 'nrm', 'aux'):
        import_as(OUT + body + '_' + k + '.webp', k == 'nrm')
    print('%-20s tunic %s trousers %s  y %.2f..%.2f z %.2f..%.2f  skin %.1f%%' % (body, np.round(tunic, 2), np.round(trou, 2), g['pos'][:, 1].min(), g['pos'][:, 1].max(), g['pos'][:, 2].min(), g['pos'][:, 2].max(), skin.mean() * 100))


if __name__ == '__main__':
    for body_name in sys.argv[1:] or [b + e for b in BODIES for e in ("", "_lod1")]:
        paint(body_name)
