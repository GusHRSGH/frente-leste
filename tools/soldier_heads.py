"""Whole men from the turnaround pictures, with the local TRELLIS 2.

At this quality a whole man comes with a good face. Where one does not, --heads makes the head once
more from a close-up, and tools/blender/soldier_head.py puts it on the body (see GRAFT there).

  start ComfyUI (../ComfyUI_windows_portable), then
  python tools/soldier_heads.py [picture ...]        e.g. de_rifleman_v2 su_medic_v1
  --missing makes only what is not there yet, --cut only the cut-out pictures

Reads assets/refs/soldiers/<picture>.jpg (front view on the left), writes
assets/models/soldiers/raw/<picture>.glb and raw/heads/<picture>.glb. About three minutes each.
Then: blender -b --factory-startup -P tools/blender/rig_trellis2_soldiers.py, python tools/uniform_paint.py
"""
import json
import os
import shutil
import sys
import time
import urllib.request

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

REFS, RAW = 'assets/refs/soldiers/', 'assets/models/soldiers/raw/'
COMFY = '../ComfyUI_windows_portable/ComfyUI/'
API = 'http://127.0.0.1:8188'
USED = ['de_rifleman_v1', 'de_rifleman_v2', 'de_officer_v2', 'de_medic_v2', 'de_crew_v1', 'su_rifleman_v1',
        'su_rifleman_v2', 'su_rifleman_pilotka_v1', 'su_officer_v1', 'su_medic_v1', 'su_crew_v2']


def outline(im):
    """What is not the plain studio wall."""
    p = np.asarray(im.filter(ImageFilter.GaussianBlur(0.6))).astype(int)
    same = (np.abs(p - p[5:20, 5:20].mean((0, 1))).max(2) < 12)
    near = Image.fromarray((same * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).copy()
    for x in range(0, im.width, 4):
        for q in ((x, 0), (0, min(x * 2, im.height - 1)), (im.width - 1, min(x * 2, im.height - 1))):
            if near.getpixel(q) == 255:
                ImageDraw.floodfill(near, q, 128)
    wide = np.asarray(Image.fromarray(((np.asarray(near) == 128) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))) > 0
    return Image.fromarray((~(wide & same) * 255).astype(np.uint8))


def cut(pic):
    """Two pictures of 1024: the whole man, and the whole man with a giant's head.

    A bust alone comes out as a face on a wall more often than not; a whole figure never does. So the
    head is blown up on a small body, and soldier_head.py uses only what is above the collar."""
    im = Image.open(REFS + pic + '.jpg').convert('RGB')
    im = im.crop((8, 0, 452, min(im.height, 760) - 2))
    wall = im.getpixel((5, 5))
    a = im.crop((0, 40, 444, min(740, im.height)))
    sq = Image.new('RGB', (700, 700), wall)
    sq.paste(a, (128, 0))
    sq.resize((1024, 1024), Image.LANCZOS).filter(ImageFilter.UnsharpMask(2, 60, 2)).save(COMFY + 'input/ost_body_%s.png' % pic)
    man = outline(im)
    m = np.asarray(man) > 0
    top = np.where(m.sum(1) > 6)[0].min()
    feet = np.where(m.sum(1) > 6)[0].max()
    xs = np.where(m[top + 15:top + 60].sum(0) > 8)[0]
    mid = int((xs.min() + xs.max()) / 2)
    box = (mid - 60, top - 2, mid + 60, top + 116)
    k = 3.3
    head = im.crop(box).resize((int(120 * k), int(118 * k)), Image.BICUBIC).filter(ImageFilter.UnsharpMask(5, 110, 2))
    shape = man.crop(box).resize(head.size, Image.BICUBIC).filter(ImageFilter.GaussianBlur(3)).point(lambda v: max(0, min(255, (v - 100) * 5)))
    yy, xx = np.mgrid[0:head.height, 0:head.width]
    u = (xx - head.width / 2) / (head.width / 2)
    keep = (yy < head.height * 0.78) | (((yy - head.height * 0.78) / (head.height * 0.21)) ** 2 + (u / 0.62) ** 2 < 1)
    keep &= (np.abs(u) < 0.62) | (yy < head.height * 0.72)
    shape = Image.fromarray(np.where(keep, np.asarray(shape), 0).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5))
    out = Image.new('RGB', (1024, 1024), wall)
    s = 0.92
    low = im.crop((0, top + 84, 444, feet + 14))
    low = low.resize((int(low.width * s), int(low.height * s)), Image.LANCZOS)
    y0 = 1024 - low.height - 6
    out.paste(low, (512 - int(mid * s), y0))
    out.paste(head, (512 - head.width // 2, max(y0 - int(head.height * 0.86), 4)), shape)
    out.save(COMFY + 'input/ost_head_%s.png' % pic)


def queue(img, out, seed, res, remesh, faces):
    p = json.load(open('tools/trellis2_prompt.json', encoding='utf-8'))
    for k in ('246', '247', '4', '331', '332', '333', '338', '339', '329', '202'):  # its own unwrap and preview
        p.pop(k, None)
    p['241']['inputs']['mesh'] = ['92', 0]
    p['241']['inputs']['resolution'] = remesh
    p['186']['inputs']['target_face_count'] = faces
    if res == 512:  # without the second, big pass: enough for a bag, and a third of the memory
        p['92']['inputs']['samples'] = ['18', 0]
        p['98']['inputs'] = {'positive': ['91', 0], 'negative': ['91', 1], 'shape_latent': ['18', 0]}
        p.pop('94')
        p.pop('23')
    else:
        p['94']['inputs']['target_resolution'] = res
    p['324'] = {'class_type': 'LoadImage', 'inputs': {'image': img}}
    p['327']['inputs'] = {'seed': seed, 'SeedState': '{"runSeed":%d}' % seed}
    p['335']['inputs']['filename_prefix'] = '3d/' + out
    r = urllib.request.Request(API + '/prompt', data=json.dumps({'prompt': p}).encode(), headers={'Content-Type': 'application/json'})
    return json.loads(urllib.request.urlopen(r).read())['prompt_id']


def slab(path):
    """A head on a wall or a floor: something much wider than a cap reaches the top or lies flat below."""
    with open(path, 'rb') as f:
        d = f.read()
    n = int.from_bytes(d[12:16], 'little')
    g = json.loads(d[20:20 + n])
    a = g['accessors'][g['meshes'][0]['primitives'][0]['attributes']['POSITION']]
    v = g['bufferViews'][a['bufferView']]
    p = np.frombuffer(d, '<f4', a['count'] * 3, 28 + n + v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, 3)
    p = (p - p.min(0)) / (p.max(0) - p.min(0)).max()
    top = p[p[:, 1] > p[:, 1].max() - 0.03]
    flat = max(np.histogram(p[:, k], 200)[0].max() / len(p) for k in (1, 2))
    return p[:, 1].max() < 0.7 or np.ptp(top[:, 0]) > 0.75 or flat > 0.06


def wait(job, out, to):
    while True:
        h = json.loads(urllib.request.urlopen(API + '/history/' + job).read())
        if job in h:
            break
        time.sleep(3)
    print(out, h[job]['status']['status_str'], flush=True)
    made = sorted(f for f in os.listdir(COMFY + 'output/3d') if f.startswith(out + '_0'))
    if h[job]['status']['status_str'] == 'success' and made:
        os.makedirs(os.path.dirname(to), exist_ok=True)
        made = COMFY + 'output/3d/' + made[-1]
        if 'head' in out and slab(made):
            return False
        shutil.copy(made, to)
        return True
    return False


if __name__ == '__main__':
    pics = [a for a in sys.argv[1:] if a[:2] != '--'] or USED
    for pic in pics:
        cut(pic)
    if '--cut' in sys.argv:  # only the pictures, to look at them first
        sys.exit()
    parts = ('head', 'body') if '--heads' in sys.argv else ('body',)
    for pic in pics:
        for part, seeds, res, mesh, faces in (('head', (33, 7, 101, 5), 1536, 768, 300000), ('body', (7, 33), 1536, 768, 300000)):
            if part not in parts:
                continue
            name = 'ost_%s_%s' % (part, pic)
            to = RAW + ('heads/' if part == 'head' else '') + pic + '.glb'
            if '--missing' in sys.argv and os.path.exists(to):
                continue
            for seed in seeds:
                if wait(queue(name + '.png', name, seed, res, mesh, faces), name, to):
                    break
                print('  again', name)
