"""Inventory pictures of the uniforms and hats of scripts/units/wardrobe.gd: python tools/wardrobe_icons.py

The four photographed uniforms (tools/kit_atlas.py) in the colours of SUITS, camouflage printed over them;
the hats from the shots of tools/blender/kit_handmade.py. Then run Godot with --import.
"""
import os
import re

import numpy as np
from PIL import Image

from kit_atlas import ROOT, icon

ITEMS = os.path.join(ROOT, 'assets/ui/items/')
BASE = {'de_panzer': 'de_panzer', 'de_stug': 'de_panzer', 'su_overall': 'su_overall', 'de_': 'de_tunic', 'su_': 'su_tunic'}
LUM = np.array([.2126, .7152, .0722])


def lin(a):
    return np.where(a < .04045, a / 12.92, ((a + .055) / 1.055) ** 2.4)


def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a < .0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - .055)


src = open(os.path.join(ROOT, 'scripts/units/wardrobe.gd'), encoding='utf-8').read()
src = src[src.index('const SUITS'):src.index('const COMPANIES')]
for name, body in re.findall(r'"(\w+)": \{(.*)\},', src):
    if name in BASE.values():
        continue
    base = next(v for k, v in BASE.items() if name.startswith(k))
    im = Image.open(ITEMS + base + '.webp').convert('RGBA')
    a = np.asarray(im).astype(float) / 255
    c = lin(a[..., :3])
    li = c @ LUM
    mid = np.median(li[a[..., 3] > .9])
    shade = np.clip(li / mid, .25, 2.2)[..., None]
    kind = int((re.search(r'"kind": (\d)', body) or [0, 0])[1])
    coat = re.search(r'"coat": Color\(([^)]*)\)', body)
    if kind in (1, 3):
        p = np.asarray(Image.open(os.path.join(ROOT, 'assets/textures/soldiers/camo.png')).resize((256, 256), Image.LANCZOS)).astype(float) / 255
        p = p[:a.shape[0], :a.shape[1]]
        if kind == 1:
            cloth = np.where(p[..., :1] > .5, [.020, .015, .010], [.056, .063, .027])
        else:
            cloth = np.where(p[..., 1:2] > .75, [.031, .043, .024], np.where(p[..., 1:2] > .25, [.048, .030, .019], [.108, .095, .060]))
    elif coat:
        cloth = np.array([float(v) for v in coat[1].split(',')])
    else:
        cloth = np.median(c[a[..., 3] > .9], 0)
    a[..., :3] = srgb(cloth * 1.7 * shade)
    Image.fromarray((a * 255).round().astype('uint8')).save(ITEMS + name + '.webp', quality=90)
for hat in ('su_helmet36', 'su_capgreen', 'su_sailorcap', 'de_blackcap'):
    icon(hat, hat)
