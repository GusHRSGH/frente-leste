"""Batch-generate 5 standalone world props via local ComfyUI (TRELLIS 2) and optimize
each one with Blender 4.3 for Godot 4.3.
"""
import copy
import glob
import json
import os
import shutil
import subprocess
import time
import urllib.request

API = "http://127.0.0.1:8188"
COMFY_ROOT = r"C:\Users\Diplomat 2\Desktop\FreeLLMAPI - Teste\ComfyUI_windows_portable\ComfyUI"
REPO = r"c:\Users\Diplomat 2\Desktop\FreeLLMAPI - Teste\frente-leste"
BLENDER = r"C:\Users\Diplomat 2\Tools\blender-4.3\blender-4.3.2-windows-x64\blender.exe"
PROMPT_TEMPLATE = r"C:\Users\Diplomat 2\.gemini\antigravity\brain\1ecc1a3d-9370-4d4b-8074-46251198a6b1\scratch\proven_trellis2_prompt.json"

PROPS = [
    ("pich_stove", os.path.join("assets", "refs", "furniture", "pich_stove_01.jpg"), 2.1, 8000),
    ("table_benches", os.path.join("assets", "refs", "furniture", "table_benches_01.jpg"), 0.85, 7000),
    ("pokut_icon", os.path.join("assets", "refs", "furniture", "pokut_icon_01.jpg"), 0.85, 5000),
    ("well", os.path.join("assets", "refs", "props", "well_01.jpg"), 4.2, 8000),
    ("tractor", os.path.join("assets", "refs", "props", "tractor_01.jpg"), 1.85, 10000),
]

base_prompt = json.load(open(PROMPT_TEMPLATE, encoding="utf-8"))


def queue_prompt(prompt_dict):
    data = json.dumps({"prompt": prompt_dict}).encode("utf-8")
    req = urllib.request.Request(API + "/prompt", data=data, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode())["prompt_id"]


def wait_prompt(prompt_id, timeout_s=420):
    t0 = time.time()
    while time.time() - t0 < timeout_s:
        with urllib.request.urlopen(f"{API}/history/{prompt_id}", timeout=10) as r:
            h = json.loads(r.read().decode())
        if prompt_id in h:
            status = h[prompt_id].get("status", {})
            if status.get("status_str") == "error":
                raise RuntimeError(f"ComfyUI error: {status}")
            return h[prompt_id]
        time.sleep(3)
    raise TimeoutError(f"Timed out waiting for {prompt_id}")


for idx, (name, rel_img, target_h, max_tris) in enumerate(PROPS, 1):
    t_start = time.time()
    src_img = os.path.join(REPO, rel_img)
    in_name = f"frente_prop_{name}.jpg"
    shutil.copy2(src_img, os.path.join(COMFY_ROOT, "input", in_name))

    prompt = copy.deepcopy(base_prompt)
    prompt["324"]["inputs"]["image"] = in_name
    st = json.loads(prompt["324"]["inputs"]["LoadImageMiniState"])
    st["orig_name"] = in_name
    prompt["324"]["inputs"]["LoadImageMiniState"] = json.dumps(st)
    prompt["335"]["inputs"]["filename_prefix"] = f"3d/frente_prop_{name}"

    print(f"[{idx}/{len(PROPS)}] Queuing prop {name}...", flush=True)
    pid = queue_prompt(prompt)
    wait_prompt(pid)

    matches = sorted(
        glob.glob(os.path.join(COMFY_ROOT, "output", "3d", f"frente_prop_{name}*.glb")),
        key=os.path.getmtime,
    )
    if not matches:
        raise FileNotFoundError(f"No GLB found for prop {name}")
    raw_glb = matches[-1]
    out_glb = os.path.join(REPO, "assets", "models", "props", f"{name}.glb")

    print(f"[{idx}/{len(PROPS)}] Optimizing {os.path.basename(raw_glb)} -> {name}.glb...", flush=True)
    res = subprocess.run(
        [BLENDER, "-b", "-P", os.path.join(REPO, "tools", "blender", "prep_ai_prop.py"), "--", raw_glb, out_glb, str(target_h), str(max_tris), "0"],
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        print(res.stdout[-500:], res.stderr[-500:], flush=True)
        raise RuntimeError(f"Blender prep failed for {name}")
    sz = os.path.getsize(out_glb) / 1024.0
    print(f"[{idx}/{len(PROPS)}] DONE {name}.glb ({sz:.1f} KB) in {time.time() - t_start:.1f}s", flush=True)

print("ALL 5 WORLD PROPS GENERATED AND OPTIMIZED!", flush=True)
