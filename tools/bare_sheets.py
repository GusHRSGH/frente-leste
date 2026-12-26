"""The men of the reference sheets again, without equipment and bare-headed: ComfyUI's python (scipy), tools/bare_sheets.py [sheet ...]

Bodies are made from these, so that belts, bags and helmets can be separate pieces (tools/kit_models.py).
Every view is worked on by itself and at twice the size. Reads assets/refs/soldiers/<sheet>.jpg, writes
assets/refs/bare/<sheet>_front.png _back.png and _side.png, and each one's cut-out (_cut). --missing skips finished ones.
"""
import functools
import glob
import os
import sys
import tempfile

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from picture_edit import ROOT, cutout, edit  # noqa: E402

SRC, OUT = os.path.join(ROOT, 'assets/refs/soldiers'), os.path.join(ROOT, 'assets/refs/bare')
WEAR = {
    'de': 'field-grey wool tunic with four buttoned patch pockets, closed by its buttons, drawn in at the waist, its short skirt ending at the hips',
    'su': 'khaki cotton gymnastyorka shirt-tunic with two breast pockets, drawn in at the waist with folds, its short skirt ending at the hips',
    'de_crew': 'short black double-breasted wool jacket that ends at the waist like a blouse, above black trousers',
    'su_crew': 'dark blue-grey one-piece mechanic overalls, one garment from the collar to the ankles, drawn in at the waist, without any skirt',
}
# No two of them are brothers.
FACE = {
    'de_rifleman_v1': 'aged 22, oval face, short dark-blond hair combed to the side',
    'de_rifleman_v2': 'aged 34, broad weathered face, clean-shaven, strong jaw, short black hair, thick eyebrows',
    'de_officer_v1': 'aged 40, lean severe face, hollow cheeks, high forehead, short brown hair greying at the temples',
    'de_officer_v2': 'aged 30, long narrow face, pointed chin, short light-blond hair combed back',
    'de_medic_v1': 'aged 27, round soft face, short reddish-brown hair, freckles',
    'de_medic_v2': 'aged 38, tired square face, clean-shaven, short dark-brown hair',
    'de_crew_v1': 'aged 20, thin boyish face, short pale-blond hair',
    'de_crew_v2': 'aged 31, wide face, broken nose, clean skin, short dark-brown hair',
    'su_rifleman_v1': 'aged 21, round Slavic face, snub nose, very short cropped light-brown hair',
    'su_rifleman_v2': 'aged 36, broad cheekbones, stubble, very short cropped black hair, dark eyes',
    'su_rifleman_pilotka_v1': 'aged 19, slim freckled face, very short cropped red-blond hair',
    'su_rifleman_pilotka_v2': 'aged 29, Central Asian face, high cheekbones, very short cropped black hair',
    'su_officer_v1': 'aged 42, heavy face, deep lines, short dark hair greying, clean-shaven, in khaki breeches tucked into tall black leather knee boots',
    'su_officer_v2': 'aged 28, sharp handsome face, short brown hair combed back',
    'su_medic_v1': 'aged 24, gentle long face, short light-brown hair',
    'su_medic_v2': 'aged 45, wrinkled calm serious face, closed mouth, grey moustache, short grey-brown hair',
    'su_crew_v1': 'aged 26, square clean face, thick eyebrows, very short cropped brown hair',
    'su_crew_v2': 'aged 33, narrow clean-shaven face, very short cropped black hair',
}
SAY = ('Remove all equipment from this man: remove the belt, buckle, shoulder straps, ammunition pouches, bags, canteen, canister, '
       'spade, bayonet, holster, binoculars, armband, rolled coat and every strap across body and shoulders. Under it show his complete %s. '
       'Remove the helmet, hat or hood and its chin strap: he is bareheaded, not bald, with visible ears. He is a man %s. '
       'Keep his collar and badges, trousers and boots. Keep exactly the same standing pose: both arms straight, '
       'held out and down away from the body, both open hands empty, legs apart. Keep his size and place in the picture. %s '
       'Sharp detailed photograph, soft even light, plain flat grey background.')
VIEWS = {'front': (0, 'He is seen straight from the front.'), 'back': (2, 'He is seen straight from behind, his back to us.'),
         'side': (1, 'He is seen exactly in profile from his left side, facing the left edge of the picture.')}


@functools.lru_cache(2)
def alone(sheet):
    src = os.path.join(SRC, sheet + '.jpg')
    return np.asarray(Image.open(cutout(src, os.path.join(tempfile.gettempdir(), 'ost_%s_cut.png' % sheet))).convert('L')) > 110


def crop(sheet, view):
    """One of the four views, whole, with both hands and without his neighbours'."""
    im = Image.open(os.path.join(SRC, sheet + '.jpg')).convert('RGB')
    m = alone(sheet)
    n = VIEWS[view][0]
    # each man by his chest and belly, the middle of his quarter of the sheet
    lab, k = ndimage.label(ndimage.binary_opening(m, iterations=2))
    at = (235, 545, 855, 1175)[n]
    band = lab[260:620, at - 45:at + 45]
    who = int(np.bincount(band[band > 0]).argmax())
    his = ndimage.binary_dilation(lab == who, iterations=4)
    xs = np.nonzero(his[600:].sum(0) > 2)[0]
    xs = xs[abs(xs - at) < 130]
    mid = int((xs.min() + xs.max()) / 2)
    wall = np.array(im.getpixel((5, 5)))
    p = np.where((m & ~his)[..., None], wall, np.asarray(im)).astype(np.uint8)
    out = Image.new('RGB', (448, 736), tuple(int(v) for v in wall))
    left = mid - 224
    out.paste(Image.fromarray(p).crop((max(left, 0), 10, min(left + 448, im.width), 746)), (max(-left, 0), 0))
    return out


if __name__ == '__main__':
    todo = [a for a in sys.argv[1:] if a[:2] != '--'] or [os.path.basename(f)[:-4] for f in sorted(glob.glob(SRC + '/*.jpg'))]
    tmp = lambda k, v: os.path.join(tempfile.gettempdir(), 'ost_%s_%s.png' % (k, v))  # noqa: E731
    jobs = [(k, v, os.path.join(OUT, '%s_%s.png' % (k, v))) for k in todo for v in VIEWS]
    new = [j for j in jobs if '--missing' not in sys.argv or not os.path.exists(j[2])]
    # one model at a time: changing them takes longer than the work
    for k, v, _ in new:
        crop(k, v).resize((896, 1472), Image.LANCZOS).save(tmp(k, v))
    for k, v, p in new:
        kind = k[:7] if k[3:7] == 'crew' else k[:2]
        say = SAY % (WEAR[kind], FACE[k], VIEWS[v][1])
        src = [tmp(k, v)]
        if v == 'back':  # the same man in the same stance; for the profile it would turn him to the front
            src.append(os.path.join(OUT, k + '_front.png'))
            say += ' The second picture shows the same man from the front, already without equipment: same hair, same uniform, same colours. The back of his jacket is plain cloth with a middle seam, without any pockets.'
        edit(src, say, p, (896, 1472), seed=11 + 7 * list(FACE).index(k), steps=6)
        print(k, v, flush=True)
    for k, v, p in jobs:
        c = p[:-4] + '_cut.png'
        if (k, v, p) in new or not os.path.exists(c):
            cutout(p, c)
