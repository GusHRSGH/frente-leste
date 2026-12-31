"""Second half of the vehicle, gun and aircraft cards: paints the photographs of tools/unit_portraits.gd over
in the dark manner of the men's portraits, with the local FLUX.2 klein (tools/picture_edit.py).

    python tools/card_paint.py [card ...] [--out=folder] [--missing]     (ComfyUI running; then --import)
    --missing paints only what is not in raw/cards/painted yet; the rest is only developed again

Reads raw/cards/<card>.png, writes assets/ui/unit_portraits/<card>.jpg. The model decides shape, gun and paint.
Never give an old card along as an example of the light: its tank grows into the picture.
"""
import glob
import os
import sys

import numpy as np
from PIL import Image

from picture_edit import ROOT, edit

NAME = {
    'de_brummbar': 'Sturmpanzer IV Brummbär assault gun', 'de_flak38': '2 cm Flak 38 anti-aircraft gun on its ground mount', 'de_horch70': 'Horch 901 staff car',
    'de_kubelwagen': 'Kübelwagen', 'de_marder2': 'Marder II tank destroyer', 'de_mg34_tripod': 'MG 34 machine gun on a tall Lafette tripod',
    'de_opel_blitz': 'Opel Blitz lorry with open bed and bare canvas hoops', 'de_pak36': '3.7 cm Pak 36 anti-tank gun', 'de_pak40': '7.5 cm Pak 40 anti-tank gun',
    'de_panther': 'Panther tank', 'de_panzerwerfer': 'Panzerwerfer 42 half-track rocket launcher', 'de_puma': 'Sd.Kfz. 234/2 Puma eight-wheeled armoured car',
    'de_pz4_h': 'Panzer IV Ausf. H tank with side skirts', 'de_sdkfz222': 'Sd.Kfz. 222 four-wheeled armoured car', 'de_sdkfz250': 'Sd.Kfz. 250 half-track',
    'de_sdkfz251': 'Sd.Kfz. 251 half-track', 'de_sdkfz251_16': 'Sd.Kfz. 251/16 flamethrower half-track', 'de_sdkfz251_2': 'Sd.Kfz. 251/2 mortar half-track',
    'de_sdkfz251_9': 'Sd.Kfz. 251/9 half-track with a short 7.5 cm gun', 'de_sdkfz7_1': 'Sd.Kfz. 7/1 half-track with a quadruple anti-aircraft gun',
    'de_stug3': 'Sturmgeschütz III assault gun', 'de_tiger1': 'Tiger I tank', 'de_wirbelwind': 'Wirbelwind anti-aircraft tank with four thin barrels',
    'su_aa37': '37 mm 61-K anti-aircraft gun', 'su_ba10': 'BA-10 six-wheeled armoured car', 'su_ba64': 'BA-64 small armoured car',
    'su_bm13_katyusha': 'BM-13 Katyusha rocket lorry', 'su_gaz67': 'GAZ-67 field car', 'su_gaz_aaa_4m': 'GAZ-AAA lorry with quadruple Maxim guns',
    'su_is2': 'IS-2 heavy tank', 'su_isu152': 'ISU-152 heavy assault gun', 'su_kv2': 'KV-2 heavy tank with its tall slab turret', 'su_m3_halftrack': 'M3 half-track',
    'su_m3_scout': 'M3 scout car', 'su_m45_at': '45 mm M1937 anti-tank gun', 'su_maxim': 'Maxim M1910 machine gun with ribbed water jacket on its small wheeled Sokolov mount with shield',
    'su_ot34': 'OT-34 flamethrower tank', 'su_studebaker': 'Studebaker US6 lorry with open bed and bare canvas hoops', 'su_su76': 'SU-76 self-propelled gun',
    'su_su85': 'SU-85 tank destroyer', 'su_t34_85': 'T-34-85 tank', 'su_zis3': '76 mm ZiS-3 field gun with exactly two large wheels', 'su_zis5': 'ZiS-5 lorry', 'su_zsu37': 'ZSU-37 anti-aircraft vehicle',
    'support_katyusha': 'BM-13 Katyusha rocket lorry', 'support_nebelwerfer': 'Nebelwerfer 41 rocket launcher: six open tubes on two wheels with split trails',
    'support_stuka': 'Junkers Ju 87 Stuka dive bomber', 'support_il2': 'Ilyushin Il-2 Sturmovik ground attack aircraft',
}
PATCHES = 'dark yellow ochre with large patches of olive green and red-brown camouflage'
PAINT = dict.fromkeys(['de_brummbar', 'de_panther', 'de_panzerwerfer', 'de_puma', 'de_pz4_h', 'de_sdkfz251_16', 'de_sdkfz251_9', 'de_tiger1', 'de_wirbelwind'], PATCHES)
PAINT.update(de_pak40='plain dark yellow ochre', support_stuka='dark green with yellow markings', support_il2='green and brown with red stars',
             support_nebelwerfer='plain dark steel grey')
FROM = {'support_katyusha': 'raw/cards/su_bm13_katyusha.png', 'su_maxim': 'raw/cards/maxim_mould.png'}  # everything else is photographed under its own name
SEED = {'su_zis3': 33}
PLACE = ('It stands on dark bare earth that fades into black. The background is a nearly black dark grey void with faint soft smoke, '
         'darker towards the edges.')
SKY = 'It flies, propeller spinning, through a nearly black dark grey void with faint soft smoke, darker towards the edges. No ground, no landscape.'
WORDS = ('Turn this into a dark realistic war painting of the same {name}. '
         'It is painted {paint}. '
         'Keep its outline, proportions, position in the picture, viewing angle, gun, wheels, markings and paint colours exactly as they are. '
         'Add real surface detail: weld seams, bolts, worn edges, dust and a little dried mud low down. '
         '{place} Moody chiaroscuro: one soft cold light from the upper left, deep shadows, muted desaturated colours. No people, no text, no border.')


def paint(card, out, seed=0):
    side = card.split('_')[0]
    place = SKY if card in ('support_stuka', 'support_il2') else PLACE
    if card == 'support_katyusha':
        place += ' It is firing: burning rockets leave it to the upper right with orange flame, sparks and smoke that light it up.'
    if card == 'support_nebelwerfer':
        place += ' It has just fired: orange glow and thick smoke behind the lower end of the tubes.'
    text = WORDS.format(name=NAME[card], place=place, paint=PAINT.get(card, 'plain dark steel grey' if side == 'de' else 'plain dark olive green'))
    tmp = os.path.join('raw', 'cards', 'painted', card + '.png')
    edit([FROM.get(card, 'raw/cards/%s.png' % card)], text, tmp, (768, 768), seed or SEED.get(card, 7))
    develop(tmp, os.path.join(out, card + '.jpg'))


def develop(tmp, to):
    """As bright as its neighbours on the bar (they are seen 60 pixels wide), black at the edges like them."""
    a = np.asarray(Image.open(tmp).convert('RGB').resize((512, 512), Image.LANCZOS)).astype(float) / 255
    mid = a[150:400, 60:450].mean(2)
    bright = np.sort(mid.ravel())[int(mid.size * 0.8)]
    a = a ** float(np.clip(np.log(0.34) / np.log(max(bright, 0.02)), 0.55, 1.15))
    a = a.mean(2, keepdims=True) + (a - a.mean(2, keepdims=True)) * 0.8  # faded, like the men's cloth
    if os.path.basename(to).startswith('su_') or 'katyusha' in to:
        lit = np.clip((a.mean(2, keepdims=True) - 0.14) / 0.16, 0, 1)  # him, not the smoke behind
        a = a * (1 + lit * (0.05, 0.02, -0.17))  # 4BO is olive, the painter leans to grey-green
    y, x = np.mgrid[-1:1:512j, -1:1:512j]
    a *= (1 - 0.6 * np.clip((np.maximum(abs(x), abs(y)) - 0.8) / 0.2, 0, 1) ** 1.5)[..., None]
    Image.fromarray((a.clip(0, 1) * 255).astype('uint8')).save(to, quality=92)


if __name__ == '__main__':
    os.chdir(ROOT)
    opt = dict(a[2:].partition('=')[::2] for a in sys.argv[1:] if a[:2] == '--')
    out = opt.get('out', 'assets/ui/unit_portraits')
    os.makedirs(out, exist_ok=True)
    todo = [a for a in sys.argv[1:] if a[:2] != '--'] or [os.path.basename(f)[:-4] for f in sorted(glob.glob('raw/cards/*.png')) if 'mould' not in f] + ['support_katyusha']
    for c in todo:
        if 'missing' in opt and os.path.exists('raw/cards/painted/%s.png' % c):
            develop('raw/cards/painted/%s.png' % c, os.path.join(out, c + '.jpg'))
            continue
        paint(c, out, int(opt.get('seed', 0)))
        print('painted', c, flush=True)
