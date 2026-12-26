"""Models of the pieces a man carries, one TRELLIS run each: python tools/kit_models.py [piece ...] [--missing]

Start ComfyUI first; reads assets/refs/kit/<piece>.png (tools/kit_pictures.py), writes
assets/models/gear/raw/<piece>.glb. Then tools/blender/kit_pieces.py makes the game's versions.
"""
import os
import sys

from PIL import Image

from kit_pictures import OUT, WORN
from picture_edit import ROOT
from soldier_heads import COMFY, queue, wait

RAW = os.path.join(ROOT, 'assets/models/gear/raw/')
# At 1024 a full bag needs more than the 6 GB of the card (11 minutes or a stall); 512 is plenty at its size on a man.
SMALL = ("su_helmet", "su_medhelmet", "su_cap", "su_tanker", "de_helmet", "de_medhelmet", "de_cap", "de_pouch", "de_pouch_mp", "de_breadbag")

if __name__ == '__main__':
    os.chdir(ROOT)
    todo = [a for a in sys.argv[1:] if a[:2] != '--'] or list(WORN)
    for k in todo:
        if os.path.exists(RAW + k + '.blend'):  # modelled by hand: tools/blender/kit_handmade.py
            continue
        if '--missing' in sys.argv and os.path.exists(RAW + k + '.glb'):
            continue
        Image.open(os.path.join(OUT, k + '.png')).convert('RGB').save(COMFY + 'input/ost_kit_%s.png' % k)
        wait(queue('ost_kit_%s.png' % k, 'ost_kit_' + k, 7, 1024 if k in SMALL else 512, 512, 120000), 'ost_kit_' + k, RAW + k + '.glb')
