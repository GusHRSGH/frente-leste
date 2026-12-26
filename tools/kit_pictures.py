"""Studio pictures of every piece a man can carry, one by one, for tools/kit_models.py and the icons
of the inventory. python tools/kit_pictures.py [piece ...]   (--missing: only what is not there yet)

Writes assets/refs/kit/<piece>.png. The wording is what we know of the piece from docs/modelos.
"""
import os
import sys
import tempfile

import numpy as np
from PIL import Image

from picture_edit import ROOT, edit

OUT = os.path.join(ROOT, 'assets', 'refs', 'kit')
LOOK = ('Studio product photograph of one single museum piece, Second World War, 1941: %s. The object alone, complete and '
        'centred with empty space all round, %s, soft even light without hard shadows, used and slightly '
        'worn, realistic materials, plain mid-grey background. No person, no text, no stand, nothing else.')
WORN = {  # what hangs on a man: these become models
    'de_helmet': 'German M35 steel helmet, matt dark field-grey paint, flared skirt over the ears and neck, small ventilation rivets, empty, seen from the front and slightly above',
    'de_medhelmet': 'German M35 steel helmet of a medic, matt field-grey paint, flared skirt over the ears and neck, a white round disc with a red cross painted on the front, empty, seen from the front and slightly above',
    'de_fieldcap': 'German army field-grey wool side cap (Feldmuetze M38), folded boat-shaped cap with a scalloped front, small eagle and round cockade',
    'de_cap': 'German army officer peaked cap, field-grey crown, dark green band, silver cord, glossy black visor',
    'de_beret': 'black wool padded tank crew beret, a plain round full beret alone, the headphones and ear pads are removed, nothing covers the ears, silver eagle and wreathed cockade on the front',
    'de_pouch': 'German black pebbled leather rifle ammunition pouch, three identical small box pockets side by side, each with a strap and stud, front view',
    'de_pouch_mp': 'German tan-green canvas magazine pouch for a submachine gun, three long upright narrow pockets side by side with leather flap straps, front view',
    'de_breadbag': 'German field-grey canvas bread bag, a wide flat satchel with a large rounded flap covering the front, two leather buttoned straps, two belt loops on top, front view, no shoulder strap',
    'de_canteen': 'German army canteen, oval bottle in brown felt cover, black painted cup upside down on its neck, a leather strap round it, upright, front view',
    'de_mask': 'German gas mask canister, fluted cylindrical steel tin with a flat round lid, matt field-grey paint, lying on its side, no strap',
    'de_spade': 'German army small entrenching spade, blade up in a black leather open frame carrier, short wooden handle with round knob pointing straight down, vertical, front view',
    'de_bayonet': 'German S84/98 bayonet in a blued steel scabbard with a black leather belt frog, wooden grips, vertical with the grip on top, side view',
    'de_pack': 'German army infantry knapsack (Tornister), square box-shaped field-grey canvas pack closed with a large flap and leather straps, a rolled grey blanket strapped in a horseshoe over the top and sides, front view of the flap',
    'de_aframe': 'German assault pack: a field-grey canvas webbing frame with a dark grey-green aluminium mess tin strapped on top and a tightly rolled camouflage shelter quarter strapped horizontally below it, front view',
    'de_holster': 'German black leather hard-shell pistol holster for a P08 Luger, closed flap with strap and buckle, side view, upright',
    'de_mapcase': 'German officer black leather map case, flat rectangular case with a full front flap and one buckle, upright, front view, no shoulder strap',
    'de_medbag': 'German army medic field-grey canvas shoulder bag, boxy, with one large flap covering its front, exactly one round white patch with a red cross in the middle of the flap, no other badge, front view, no shoulder strap',
    'de_ammobox': 'German machine gun ammunition box, dark grey steel can with a hinged lid and a carrying handle on top, three-quarter view',
    'de_tent': 'rolled German shelter quarter, one tight horizontal cylinder of splinter camouflage cotton held by three black leather straps with buckles, front view',
    'de_binoc': 'German army 6x30 field binoculars, black enamel with worn brass edges, upright, front view, no strap',
    'su_helmet': 'Soviet SSh-40 steel helmet, matt dark olive-green paint, smooth round dome with a slight brim, six small rivets, empty, seen from the front and slightly above',
    'su_medhelmet': 'Soviet SSh-40 steel helmet of a medic, matt dark olive-green paint, smooth round dome with a slight brim, a white round disc with a red cross painted on the front, empty, seen from the front and slightly above',
    'su_pilotka': 'Soviet khaki cotton garrison cap (pilotka), folded boat-shaped side cap with a small red enamel star at the front',
    'su_cap': 'Soviet infantry officer peaked cap, khaki crown, raspberry red band, small red star, black visor',
    'su_tanker': 'Soviet black canvas padded tank crew helmet with thick longitudinal ribs, ear flaps and goggles on the forehead, empty',
    'su_pouch': 'Soviet brown leather rifle cartridge pouch, two box pockets side by side with flaps and studs, front view',
    'su_drumpouch': 'Soviet khaki canvas round pouch for a submachine gun drum magazine, flat round shape with a flap on top and one button, front view',
    'su_panbag': 'Soviet khaki canvas bag for machine gun pan magazines, round flat drum-shaped carrier with a flap and two leather straps, front view, no shoulder strap',
    'su_sidor': 'Soviet soldier khaki canvas duffel backpack (veshmeshok sidor), a full soft round sack tied at the neck with its own cloth straps, plump, front view',
    'su_gasbag': 'Soviet khaki canvas gas mask satchel, upright rounded rectangular bag with a buttoned flap, front view, no shoulder strap',
    'su_canteen': 'Soviet army aluminium flask in a khaki cloth cover, flat oval bottle with a small neck and cork stopper, upright, front view',
    'su_spade': 'Soviet small infantry spade, square blade up in a khaki canvas cover, short wooden handle with a round knob pointing straight down, vertical, front view',
    'su_holster': 'Soviet brown leather pistol holster for a TT-33, closed flap with a strap, side view, upright',
    'su_mapcase': 'Soviet officer brown leather map case, flat rectangular case with a front flap and strap, upright, front view, no shoulder strap',
    'su_medbag': 'Soviet medic khaki canvas shoulder bag, boxy, with a flap and a round white patch with a red cross, front view, no shoulder strap',
    'su_binoc': 'Soviet army 6x30 field binoculars, black with worn paint, upright, front view, no strap',
    'su_coat': 'rolled Soviet greatcoat, one thick horizontal cylinder of brown-grey coarse wool tied by two leather straps',
    'de_m24': 'German M24 stick hand grenade, grey-green steel cylinder head on a long turned wooden handle, vertical with the head on top',
    'de_bundle': 'German bundle charge: one stick grenade with six more grenade heads without handles wired tightly round its head, vertical with the head on top',
    'su_rgd33': 'Soviet RGD-33 hand grenade, olive-green cylinder with a diamond pattern fragmentation sleeve on a short steel handle, vertical with the head on top',
    'su_bundle': 'bundle of five Soviet RGD-33 hand grenades tied together with cord, the middle handle longer, vertical with the heads on top',
    'su_bottle': 'Soviet incendiary glass bottle, brown half-litre beer bottle full of dark fluid, cork stopper, two long matches taped to its side, vertical',
}
LOOSE = {  # what lies in the bags: only an icon
    'clip_792': 'two brass stripper clips holding five 7.92 mm Mauser rifle cartridges each, lying side by side',
    'clip_762': 'two steel stripper clips holding five rimmed 7.62 mm Mosin rifle cartridges each, lying side by side',
    'mag_mp40': 'one long straight black steel box magazine of a German submachine gun, brass 9 mm rounds visible at the top',
    'mag_ppsh': 'one round black steel drum magazine of a Soviet submachine gun, flat side to the camera',
    'mag_svt': 'one short blued steel ten-round rifle box magazine with brass cartridges at the top',
    'mag_p08': 'one slim nickel steel pistol magazine with a round wooden bottom and brass 9 mm rounds',
    'mag_tt': 'one slim blued steel pistol magazine with small bottlenecked brass rounds',
    'belt_792': 'one coiled steel link machine gun belt full of brass 7.92 mm rifle cartridges',
    'pan_dp': 'one large flat round black steel pan magazine of a Soviet light machine gun, seen from above at an angle',
    'round_792at': 'three very long slim bottlenecked brass anti-tank rifle cartridges lying side by side',
    'round_145': 'three huge heavy 14.5 mm brass anti-tank rifle cartridges lying side by side',
    'shell_50': 'three small finned 50 mm mortar bombs, dark red-brown and grey steel, standing side by side',
    'bandage': 'one field dressing: a small flat sealed cloth packet of bandage tied with string beside a clean white gauze roll',
    'medkit': 'one small open tin first aid box with bandage rolls, a glass ampoule and scissors',
    'bread': 'one dark rye army bread loaf, a slice cut off',
    'tin': 'one plain unlabelled steel tin of preserved meat',
    'tobacco': 'one plain worn paper packet of loose tobacco with two hand-rolled cigarettes',
    'letters': 'one small bundle of folded old letters and a worn blank black-and-white snapshot tied with string',
}

# Headgear is taken off the men of our own reference sheets, or it comes out as some other army's.
FROM = {'de_helmet': 'de_rifleman_v1', 'de_cap': 'de_officer_v2', 'de_medhelmet': 'de_medic_v2', 'de_beret': 'de_crew_v1', 'su_helmet': 'su_rifleman_v1',
        'su_pilotka': 'su_rifleman_pilotka_v1', 'su_cap': 'su_officer_v1', 'su_medhelmet': 'su_medic_v1', 'su_tanker': 'su_crew_v2'}
TAKE = ('Studio product photograph of only the headgear this man wears, taken off and empty, floating upright in the middle, exactly the same '
        'shape, colour and badges: %s. Seen straight from the front at its own height, large, sharp, realistic materials, plain mid-grey background. '
        'The chin strap is removed: nothing hangs below the rim. No shadow, no head, no face, no person, no text.')


# Made by changing a picture that already has the right shape (it must exist first).
FROM_PIECE = {'de_fieldcap': ('su_pilotka', 'Change this soft folded boat-shaped side cap into the German army field cap Feldmuetze M38 of 1941: the same boat shape without '
                              'any visor or peak, field-grey wool cloth, a scalloped turn-up at the front, no red star; in its place a small flat pale-grey woven '
                              'German eagle with straight spread wings at the top and below it a small round black-white-red cockade. Plain mid-grey background, no text.'),
              'su_cap': ('de_cap', 'Change this officer peaked cap into the cap of a Soviet infantry officer of 1941: the same view and shape, empty, khaki brown-green wool crown, a raspberry red '
                         'cloth band, a small plain red enamel five-pointed star on the band, a black glossy visor, a narrow black strap above the visor. No eagle, no wreath, no silver cord. '
                         'Plain mid-grey background, no text, no person.')}


def head_of(sheet):
    im = Image.open(os.path.join(ROOT, 'assets/refs/soldiers', sheet + '.jpg')).convert('RGB').crop((8, 0, 452, 330))
    a = np.asarray(im).astype(int)
    m = np.abs(a - a[5:20, 5:20].mean((0, 1))).max(2) > 24
    top = np.where(m.sum(1) > 8)[0].min()
    xs = np.where(m[top + 10:top + 50].sum(0) > 8)[0]
    x = (xs.min() + xs.max()) // 2
    p = os.path.join(tempfile.gettempdir(), 'ost_head_%s.png' % sheet)
    im.crop((x - 75, top - 25, x + 75, top + 125)).resize((768, 768), Image.LANCZOS).save(p)
    return p


if __name__ == '__main__':
    todo = [a for a in sys.argv[1:] if a[:2] != '--'] or list(WORN) + list(LOOSE)
    for k in todo:
        p = os.path.join(OUT, k + '.png')
        if '--missing' in sys.argv and os.path.exists(p):
            continue
        if k in FROM_PIECE:
            edit([os.path.join(OUT, FROM_PIECE[k][0] + '.png')], FROM_PIECE[k][1], p, (1024, 1024), seed=11, steps=6)
            print(k, flush=True)
            continue
        if k in FROM:
            edit([head_of(FROM[k])], TAKE % WORN[k], p, (1024, 1024), seed=11, steps=6)
            print(k, flush=True)
            continue
        edit([], LOOK % ({**WORN, **LOOSE}[k], 'seen straight from the front at its own height' if k in WORN else 'seen from the front and above'), p, (1024, 1024), seed=11, steps=4)
        print(k, flush=True)
