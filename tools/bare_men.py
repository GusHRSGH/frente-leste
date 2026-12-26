"""The men without equipment as raw models: python tools/bare_men.py [sheet ...] [--missing]

Start ComfyUI first. Reads assets/refs/bare/<sheet>_front.png (tools/bare_sheets.py), writes
assets/models/soldiers/raw/bare/<sheet>.glb. About three minutes each. Then rig_bare_soldiers.py.
"""
import glob
import os
import sys

from PIL import Image

from picture_edit import ROOT
from soldier_heads import COMFY, queue, wait

if __name__ == '__main__':
    os.chdir(ROOT)
    todo = [a for a in sys.argv[1:] if a[:2] != '--'] or [os.path.basename(f)[:-10] for f in sorted(glob.glob('assets/refs/bare/*_front.png'))]
    for k in todo:
        to = 'assets/models/soldiers/raw/bare/%s.glb' % k
        if '--missing' in sys.argv and os.path.exists(to):
            continue
        im = Image.open('assets/refs/bare/%s_front.png' % k).convert('RGB')
        sq = Image.new('RGB', (im.height, im.height), im.getpixel((5, 5)))
        sq.paste(im, ((im.height - im.width) // 2, 0))
        sq.resize((1024, 1024), Image.LANCZOS).save(COMFY + 'input/ost_bare_%s.png' % k)
        wait(queue('ost_bare_%s.png' % k, 'ost_bare_' + k, 7, 1536, 768, 300000), 'ost_bare_' + k, to)
