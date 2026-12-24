"""Cut single props out of the reference sheets in assets/refs and turn each one into a
raw 3D model with the local TRELLIS 2 (ComfyUI must be running on port 8188).

python comfy_batch_world.py RAW_DIR [--crops-only] [name ...]
The game-ready files come from tools/blender/prep_world_props.py.
"""
import copy, json, os, shutil, sys, time, urllib.request
import numpy as np
from PIL import Image
from scipy import ndimage as nd

API = "http://127.0.0.1:8188"
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMFY = os.path.join(os.path.dirname(REPO), "ComfyUI_windows_portable", "ComfyUI")
F1, F2 = "props/fortifications_01", "props/fortifications_02"
M1, M2 = "props/new_maps_01", "props/new_maps_02"
K = "buildings/fences_kit_01"
C1, C2 = "props/cart_haystack_01", "props/cart_haystack_02"
# name: sheet, x0, y0, x1, y1, point inside the prop (keeps that blob only) or None
CUTS = {
    "sandbags_a": (F1, 14, 284, 358, 497, None),
    "crate_cart_a": (C1, 30, 155, 825, 668, (400, 300)),
    "haystack_a": (C1, 700, 105, 1360, 640, (1030, 400)),
    "sandbags_b": (F2, 12, 302, 356, 487, None),
    "logs_a": (F2, 1079, 270, 1362, 490, None),
    "bunker_a": (F1, 804, 268, 1137, 497, None),
    "ruin_wall": (K, 1095, 235, 1366, 630, None),
    "brick_ruin_a": (M1, 838, 24, 1222, 395, (1103, 214)),
    "brick_ruin_b": (M2, 815, 15, 1208, 398, None),
    "factory_ruin": (M2, 855, 192, 1338, 750, (1289, 575)),
    "crate_cart_b": (C2, 34, 140, 695, 646, (300, 350)),
    "haystack_b": (C2, 655, 126, 1370, 683, (1030, 400)),
    "logs_b": (F1, 1139, 266, 1360, 497, None),
    "bunker_b": (F2, 794, 272, 1078, 490, None),
}


def cut(name):
    sheet, x0, y0, x1, y1, seed = CUTS[name]
    im = Image.open(os.path.join(REPO, "assets", "refs", sheet + ".jpg")).convert("RGB")
    a = np.asarray(im).astype(int)
    if seed:
        w = a.shape[1]
        bg = nd.gaussian_filter(np.median(a[:, [2, 3, w - 4, w - 3]], axis=1), (9, 0))[:, None, :]
        lab, _ = nd.label(nd.binary_closing(abs(a - bg).max(2) > 16, iterations=6))
        keep = nd.binary_dilation(lab == lab[seed[1], seed[0]], iterations=3)
        a = np.where(keep[..., None], a, bg.astype(int))
    c = Image.fromarray(a.astype("uint8")).crop((x0, y0, x1, y1))
    side = int(max(c.size) * 1.12)
    out = Image.new("RGB", (side, side), c.getpixel((2, 2)))
    out.paste(c, ((side - c.width) // 2, (side - c.height) // 2))
    return out.resize((1024, 1024), Image.LANCZOS)


def call(path, data=None):
    req = urllib.request.Request(API + path, data=data, headers={"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req, timeout=30).read().decode())


def main():
    raw = sys.argv[1]
    names = [a for a in sys.argv[2:] if not a.startswith("--")] or list(CUTS)
    os.makedirs(raw, exist_ok=True)
    base = json.load(open(os.path.join(REPO, "tools", "trellis2_prompt.json"), encoding="utf-8"))
    for n in names:
        img = "frente_w_%s.png" % n
        cut(n).save(os.path.join(raw, n + ".png"))
        if "--crops-only" in sys.argv:
            continue
        shutil.copy2(os.path.join(raw, n + ".png"), os.path.join(COMFY, "input", img))
        p = copy.deepcopy(base)
        p["324"]["inputs"]["image"] = img
        st = json.loads(p["324"]["inputs"]["LoadImageMiniState"])
        st["orig_name"] = img
        p["324"]["inputs"]["LoadImageMiniState"] = json.dumps(st)
        p["335"]["inputs"]["filename_prefix"] = "3d/frente_w_" + n
        t = time.time()
        pid = call("/prompt", json.dumps({"prompt": p}).encode())["prompt_id"]
        while True:
            h = call("/history/" + pid)
            if pid in h:
                break
            time.sleep(3)
        if h[pid]["status"].get("status_str") == "error":
            print("FAIL", n, str(h[pid]["status"])[-400:], flush=True)
            continue
        d = os.path.join(COMFY, "output", "3d")
        f = max((os.path.join(d, x) for x in os.listdir(d) if x.startswith("frente_w_" + n + "_")), key=os.path.getmtime)
        shutil.copy2(f, os.path.join(raw, n + ".glb"))
        print("OK %s %.0fs" % (n, time.time() - t), flush=True)


main()
