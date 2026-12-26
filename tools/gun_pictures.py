"""Photographs of the weapons in exactly the proportions of the game's own ones, so that hands, sights and
muzzles stay where they are: python tools/gun_pictures.py [gun ...] [--missing]

Start ComfyUI first. Reads assets/refs/guns/<gun>_shape.png (tools/gun_icons.gd -- shapes), writes
assets/refs/guns/<gun>.png. Then tools/gun_models.py.
"""
import os
import sys

from picture_edit import ROOT, edit

OUT = os.path.join(ROOT, 'assets/refs/guns')
WOOD = 'oiled brown walnut stock with fine grain, plain smooth dark grey-black steel receiver without any side plate, steel edges rubbed to bare grey'
GUNS = {
    'kar98k': ('German Mauser Karabiner 98k bolt-action rifle', WOOD + ', turned-down bolt handle, barrel bands, hooded front sight'),
    'kar98k_zf': ('German Mauser Karabiner 98k sniper rifle with a ZF39 telescopic sight on its mount', WOOD),
    'mp40': ('German MP 40 submachine gun with its folding stock opened', 'dark bakelite lower receiver and grip, dark grey-black gunmetal, long straight magazine'),
    'mg34': ('German MG 34 machine gun', 'perforated barrel jacket, dark grey-black gunmetal, dark bakelite butt and grip, bipod folded down'),
    'p08': ('German Luger P08 pistol', 'toggle lock, thin barrel, strongly raked grip with checkered walnut plates, dark grey-black gunmetal'),
    'pzb39': ('German Panzerbüchse 39 anti-tank rifle', 'very long thin barrel, muzzle brake, bipod, pistol grip, dark grey-black gunmetal'),
    'legrw36': ('German 5 cm leichter Granatwerfer 36 light mortar, lying on its side', 'short tube, base plate, field-grey painted steel, chipped'),
    'mosin': ('Soviet Mosin-Nagant 91/30 bolt-action rifle', 'orange-brown varnished wooden stock with fine grain, dark grey-black steel, straight bolt handle, barrel bands'),
    'mosin_pu': ('Soviet Mosin-Nagant 91/30 sniper rifle with a PU telescopic sight', 'orange-brown varnished wooden stock with fine grain, dark grey-black steel'),
    'svt40': ('Soviet Tokarev SVT-40 semi-automatic rifle', 'orange-brown varnished wooden stock, perforated metal handguard, ten-round box magazine, muzzle brake'),
    'ppsh41': ('Soviet PPSh-41 submachine gun with its drum magazine', 'orange-brown varnished wooden stock, slotted barrel jacket, dark grey-black gunmetal, round drum'),
    'dp28': ('Soviet Degtyaryov DP-28 light machine gun with its flat pan magazine on top', 'orange-brown varnished wooden butt, dark grey-black gunmetal, bipod'),
    'tt33': ('Soviet Tokarev TT-33 pistol', 'slab-sided steel slide with vertical grooves, black grip plates with a star, exposed hammer, dark grey-black gunmetal'),
    'ptrd41': ('Soviet PTRD-41 single-shot anti-tank rifle', 'extremely long barrel, muzzle brake, bipod, padded butt, wooden grip'),
    'rm40': ('Soviet 50 mm RM-40 company mortar, lying on its side', 'smooth tube, base plate, bipod legs, olive green painted steel, chipped'),
}
SAY = ('Turn this simple 3D model into a photorealistic museum photograph of a real %s: %s. Real mechanical details, screws, '
       'pins, sights, trigger and engraved markings, clean and well oiled, only lightly worn at the edges, uniform colour, no chips, no flakes, no spots, no scratches, no blue colour.  Remove the carrying strap. Seen exactly from the side without perspective. Keep exactly the same '
       'side view, outline, length, proportions and position in the picture, every part where it is. No shadow, plain flat light grey background.')

if __name__ == '__main__':
    todo = [a for a in sys.argv[1:] if a[:2] != '--'] or list(GUNS)
    for k in todo:
        p = os.path.join(OUT, k + '.png')
        if '--missing' in sys.argv and os.path.exists(p):
            continue
        edit([os.path.join(OUT, k + '_shape.png')], SAY % GUNS[k], p, (1536, 640), seed=23, steps=8)
        print(k, flush=True)
