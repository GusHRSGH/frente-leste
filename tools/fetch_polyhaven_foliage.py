"""Download curated CC0 Eastern Front foliage models from Poly Haven API (1k glTF)
into scratch/polyhaven_raw/ and optimize each into assets/models/foliage/<id>.glb
via Blender 4.3.

Usage: python tools/fetch_polyhaven_foliage.py
"""
import json
import os
import subprocess
import urllib.request

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
RAW_DIR = r"C:\Users\Diplomat 2\.gemini\antigravity\brain\1ecc1a3d-9370-4d4b-8074-46251198a6b1\scratch\polyhaven_raw"
OUT_DIR = os.path.join(REPO, "assets", "models", "foliage")
BLENDER = r"C:\Users\Diplomat 2\Tools\blender-4.3\blender-4.3.2-windows-x64\blender.exe"
PREP_PY = os.path.join(REPO, "tools", "blender", "prep_foliage_glb.py")

os.makedirs(RAW_DIR, exist_ok=True)
os.makedirs(OUT_DIR, exist_ok=True)

# (asset_id, target_height_m, max_tris)
ASSETS = [
    ("pine_tree_01", 11.5, 2800),
    ("fir_tree_01", 10.5, 2800),
    ("tree_small_02", 7.8, 2600),
    ("shrub_01", 1.25, 800),
    ("shrub_03", 1.15, 800),
    ("fern_02", 0.75, 500),
    ("nettle_plant", 0.85, 500),
    ("grass_medium_01", 0.48, 350),
    ("tree_stump_01", 0.65, 500),
    ("rock_moss_set_01", 0.55, 500),
]

HEADERS = {"User-Agent": "FrenteLeste1941/1.0"}


def fetch_json(url):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=25) as r:
        return json.loads(r.read().decode("utf-8"))


def download_file(url, dest):
    if os.path.exists(dest) and os.path.getsize(dest) > 0:
        return
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=45) as r:
        with open(dest, "wb") as f:
            f.write(r.read())


for idx, (aid, target_h, max_tris) in enumerate(ASSETS, 1):
    out_glb = os.path.join(OUT_DIR, f"{aid}.glb")
    if os.path.exists(out_glb) and os.path.getsize(out_glb) > 2000:
        print(f"[{idx}/{len(ASSETS)}] SKIP {aid}.glb (already exists)", flush=True)
        continue

    print(f"[{idx}/{len(ASSETS)}] Fetching {aid} from Poly Haven API...", flush=True)
    files_data = fetch_json(f"https://api.polyhaven.com/files/{aid}")
    gltf_block = files_data.get("gltf", {})
    # Prefer 1k for RTS performance & small exe size; fallback to 2k
    res_key = "1k" if "1k" in gltf_block else (next(iter(gltf_block.keys())) if gltf_block else None)
    if not res_key:
        print(f"  WARNING: No glTF found for {aid}, skipping.", flush=True)
        continue
    entry = gltf_block[res_key].get("gltf", {})
    main_url = entry.get("url")
    if not main_url:
        print(f"  WARNING: Missing URL for {aid}, skipping.", flush=True)
        continue

    asset_dir = os.path.join(RAW_DIR, aid)
    os.makedirs(asset_dir, exist_ok=True)
    main_name = os.path.basename(main_url.split("?")[0])
    gltf_path = os.path.join(asset_dir, main_name)
    download_file(main_url, gltf_path)

    for rel_path, info in entry.get("include", {}).items():
        inc_url = info.get("url")
        if inc_url:
            download_file(inc_url, os.path.join(asset_dir, rel_path))

    print(f"[{idx}/{len(ASSETS)}] Optimizing {aid} in Blender (h={target_h}m, max_tris={max_tris})...", flush=True)
    cmd = [BLENDER, "-b", "-P", PREP_PY, "--", gltf_path, out_glb, str(target_h), str(max_tris)]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0 or not os.path.exists(out_glb):
        print(f"  ERROR optimizing {aid}: {res.stderr[-400:]}", flush=True)
        continue
    kb = os.path.getsize(out_glb) / 1024.0
    print(f"[{idx}/{len(ASSETS)}] DONE {aid}.glb ({kb:.1f} KB)", flush=True)

print("POLY HAVEN FOLIAGE BATCH COMPLETE!", flush=True)
