"""Changes a picture by words with the local FLUX.2 klein 4B (Apache 2.0): used to take the kit off the
reference sheets and to photograph every piece of equipment by itself.

Start ComfyUI first. Models: diffusion_models/flux-2-klein-4b-fp8, text_encoders/qwen_3_4b_fp4_flux2,
vae/flux2-vae.

    from picture_edit import edit
    edit(['in.png'], 'Remove the belt.', 'out.png', (1344, 752), seed=7)
"""
import json
import os
import shutil
import time
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMFY = os.path.join(ROOT, '..', 'ComfyUI_windows_portable', 'ComfyUI')
API = 'http://127.0.0.1:8188'


def post(prompt):
    r = urllib.request.Request(API + '/prompt', data=json.dumps({'prompt': prompt}).encode(), headers={'Content-Type': 'application/json'})
    try:
        return json.loads(urllib.request.urlopen(r).read())['prompt_id']
    except urllib.error.HTTPError as e:
        raise RuntimeError(e.read().decode()[:2000])


def result(job):
    while True:
        h = json.loads(urllib.request.urlopen(API + '/history/' + job).read())
        if job in h:
            if h[job]['status']['status_str'] != 'success':
                raise RuntimeError(json.dumps(h[job]['status'])[-1500:])
            return h[job]['outputs']
        time.sleep(1)


def graph(images, text, size, seed, steps):
    w, h = size
    g = {
        'unet': {'class_type': 'UNETLoader', 'inputs': {'unet_name': 'flux-2-klein-4b-fp8.safetensors', 'weight_dtype': 'default'}},
        'clip': {'class_type': 'CLIPLoader', 'inputs': {'clip_name': 'qwen_3_4b_fp4_flux2.safetensors', 'type': 'flux2', 'device': 'default'}},
        'vae': {'class_type': 'VAELoader', 'inputs': {'vae_name': 'flux2-vae.safetensors'}},
        'text': {'class_type': 'CLIPTextEncode', 'inputs': {'clip': ['clip', 0], 'text': text}},
        'none': {'class_type': 'ConditioningZeroOut', 'inputs': {'conditioning': ['text', 0]}},
        'empty': {'class_type': 'EmptyFlux2LatentImage', 'inputs': {'width': w, 'height': h, 'batch_size': 1}},
        'sig': {'class_type': 'Flux2Scheduler', 'inputs': {'steps': steps, 'width': w, 'height': h}},
        'noise': {'class_type': 'RandomNoise', 'inputs': {'noise_seed': seed}},
        'euler': {'class_type': 'KSamplerSelect', 'inputs': {'sampler_name': 'euler'}},
    }
    pos, neg = ['text', 0], ['none', 0]
    for i, name in enumerate(images):
        g['im%d' % i] = {'class_type': 'LoadImage', 'inputs': {'image': name}}
        g['en%d' % i] = {'class_type': 'VAEEncode', 'inputs': {'pixels': ['im%d' % i, 0], 'vae': ['vae', 0]}}
        for k in 'pn':
            g['%s%d' % (k, i)] = {'class_type': 'ReferenceLatent', 'inputs': {'conditioning': pos if k == 'p' else neg, 'latent': ['en%d' % i, 0]}}
        pos, neg = ['p%d' % i, 0], ['n%d' % i, 0]
    g['guide'] = {'class_type': 'CFGGuider', 'inputs': {'model': ['unet', 0], 'positive': pos, 'negative': neg, 'cfg': 1.0}}
    g['run'] = {'class_type': 'SamplerCustomAdvanced', 'inputs': {'noise': ['noise', 0], 'guider': ['guide', 0], 'sampler': ['euler', 0], 'sigmas': ['sig', 0], 'latent_image': ['empty', 0]}}
    g['dec'] = {'class_type': 'VAEDecode', 'inputs': {'samples': ['run', 0], 'vae': ['vae', 0]}}
    g['save'] = {'class_type': 'SaveImage', 'inputs': {'images': ['dec', 0], 'filename_prefix': 'ost_edit/p'}}
    return g


def edit(images, text, out, size, seed=7, steps=4):
    names = []
    for i, p in enumerate(images):
        n = 'ost_in_%s_%d%s' % (os.path.splitext(os.path.basename(out))[0], i, os.path.splitext(p)[1])
        shutil.copy(p, os.path.join(COMFY, 'input', n))
        names.append(n)
    o = result(post(graph(names, text, size, seed, steps)))['save']['images'][0]
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    shutil.copy(os.path.join(COMFY, 'output', o['subfolder'], o['filename']), out)
    return out


def cutout(path, out):
    """The man or thing alone: a grey picture, white where he is (BiRefNet, already used before TRELLIS)."""
    n = 'ost_cut_' + os.path.basename(path)
    shutil.copy(path, os.path.join(COMFY, 'input', n))
    g = {'im': {'class_type': 'LoadImage', 'inputs': {'image': n}},
         'cut': {'class_type': 'PixaromaRemoveBackground', 'inputs': {'model': 'birefnet.safetensors', 'image': ['im', 0]}},
         'pic': {'class_type': 'MaskToImage', 'inputs': {'mask': ['cut', 1]}},
         'save': {'class_type': 'SaveImage', 'inputs': {'images': ['pic', 0], 'filename_prefix': 'ost_edit/m'}}}
    o = result(post(g))['save']['images'][0]
    shutil.copy(os.path.join(COMFY, 'output', o['subfolder'], o['filename']), out)
    return out
