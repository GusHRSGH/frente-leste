"""Pictures of the unit files (scripts/ui/unit_history.gd), cut from period documents.

python -I tools/history_pictures.py FOLDER     FOLDER/<code>.jpg, addresses and licences in docs/CREDITS.md
What stands beside a figure is painted over in the colour of the paper; the only legible swastika of these
plates sits on the eagle shield next to the infantryman and goes with it.
"""
import os
import sys

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets/history')
WHITE = (254, 254, 254)
CUTS = {  # name: source, box, areas painted over (inside the box), turn
    'de_infantry': ('us43a', (430, 715, 960, 1960), [((0, 0, 360, 18), WHITE), ((0, 0, 165, 110), WHITE), ((355, 0, 530, 250), WHITE), ((480, 250, 530, 1245), WHITE), ((0, 640, 15, 700), WHITE)], 0),
    'de_gunner': ('us43a', (40, 200, 430, 1400), [((372, 200, 390, 600), WHITE)], 0),
    'de_panzer': ('us43b', (40, 205, 475, 1420), [], 0),
    'de_assault_gun': ('us43b', (960, 205, 1395, 1420), [], 0),
    'su_infantry': ('okh_inf', (590, 20, 1050, 1585), [], 0),
    'su_colours': ('okh_col', (1200, 30, 2300, 1610), [], -90),
    'su_patches': ('tafel', (1140, 112, 1940, 850), [], 0),
}
os.makedirs(OUT, exist_ok=True)
for name, (src, box, over, turn) in CUTS.items():
    im = Image.open(os.path.join(sys.argv[1], src + '.jpg')).convert('RGB').crop(box)
    d = ImageDraw.Draw(im)
    for area, colour in over:
        d.rectangle(area, fill=colour)
    if turn:
        im = im.rotate(turn, expand=True)
    if src.startswith('us43'):  # the scan is stark white; the sheet it lies on is not
        im = Image.merge('RGB', [c.point(lambda v, f=f: int(v * f)) for c, f in zip(im.split(), (.93, .88, .78))])
    im.thumbnail((1000, 900), Image.LANCZOS)
    im.save(os.path.join(OUT, name + '.jpg'), quality=88)
    print(name, im.size)
