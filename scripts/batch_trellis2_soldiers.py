#!/usr/bin/env python3
"""
Batch Trellis 2 Soldier Generator via local ComfyUI REST API (http://127.0.0.1:8188).
- Crops frontal A-pose from 4-view turnaround sheets in assets/refs/soldiers/
- Cleans workflow graph (removes UI notes/previews, wires ApplyTextureToMesh directly)
- Adapts resolution/decimation to detected GPU VRAM (6 GB safe profile)
- Preserves PixaromaFreeVram after texture decode and calls /free between jobs
- Logs deterministic seeds, timing, and output paths into assets/models/soldiers/raw/manifest.json
"""

import argparse
import io
import json
import os
import shutil
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from PIL import Image

COMFY_URL = "http://127.0.0.1:8188"
COMFY_OUTPUT_DIR = Path(r"C:\Users\Diplomat 2\Desktop\FreeLLMAPI - Teste\ComfyUI_windows_portable\ComfyUI\output")
DEFAULT_WORKFLOW = Path(r"C:\Users\Diplomat 2\Downloads\2. Trellis 2 - Image to 3D Model - HQ + PBR Textures.json")
PROJECT_ROOT = Path(__file__).resolve().parent.parent
REFS_DIR = PROJECT_ROOT / "assets" / "refs" / "soldiers"
RAW_OUT_DIR = PROJECT_ROOT / "assets" / "models" / "soldiers" / "raw"
MANIFEST_PATH = RAW_OUT_DIR / "manifest.json"

REMOVE_NODE_IDS = {
    "329", "331", "332", "333", "336", "337",  # PixaromaNote
    "246", "323", "282", "252",                # Fast vertex-color & blob previews
    "164", "207", "208", "226", "235",         # Texture PreviewImage nodes
    "326",                                     # PixaromaPreview
    "262", "263", "272",                       # Any leftover preview/info nodes if present
}


def http_json(method: str, path: str, payload=None, timeout: int = 30):
    url = f"{COMFY_URL}{path}"
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    headers = {"Content-Type": "application/json"} if data is not None else {}
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = resp.read()
        return json.loads(raw.decode("utf-8")) if raw else {}


def detect_vram_gb() -> float:
    try:
        stats = http_json("GET", "/system_stats")
        devices = stats.get("devices", [])
        if devices:
            vram_bytes = devices[0].get("vram_total", 0)
            return vram_bytes / (1024 ** 3)
    except Exception as e:
        print(f"[WARN] Could not query /system_stats: {e}")
    return 6.0


def free_vram(unload_models: bool = False):
    try:
        http_json("POST", "/free", {"unload_models": unload_models, "free_memory": True})
    except Exception as e:
        print(f"[WARN] /free failed: {e}")


def crop_frontal_turnaround(img_path: Path) -> bytes:
    """
    The reference sheets in assets/refs/soldiers are 4-view horizontal turnarounds
    (Front | Left | Back | Right) on a flat neutral grey studio backdrop.
    Extract only the frontal A-pose view (left 34.5% width) and center it on a
    1024x1024 square using the sampled studio backdrop color.
    """
    img = Image.open(img_path).convert("RGB")
    w, h = img.size
    if w > h * 1.35:
        crop_w = int(w * 0.345)
        front = img.crop((0, 0, crop_w, h))
        bg_color = img.getpixel((4, 4))
        side = max(front.size[0], front.size[1])
        canvas = Image.new("RGB", (side, side), bg_color)
        ox = (side - front.size[0]) // 2
        oy = (side - front.size[1]) // 2
        canvas.paste(front, (ox, oy))
        canvas = canvas.resize((1024, 1024), Image.Resampling.LANCZOS)
    else:
        canvas = img.resize((1024, 1024), Image.Resampling.LANCZOS)

    buf = io.BytesIO()
    canvas.save(buf, format="PNG")
    return buf.getvalue()


def upload_image(filename: str, png_bytes: bytes) -> str:
    boundary = "----AntigravityTrellisBoundary7MA4YWxkTrZu0gW"
    parts = []
    parts.append(
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="image"; filename="{filename}"\r\n'
        f"Content-Type: image/png\r\n\r\n".encode("utf-8")
        + png_bytes
        + b"\r\n"
    )
    parts.append(
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="overwrite"\r\n\r\n'
        f"true\r\n".encode("utf-8")
    )
    parts.append(
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="type"\r\n\r\n'
        f"input\r\n".encode("utf-8")
    )
    parts.append(f"--{boundary}--\r\n".encode("utf-8"))
    body = b"".join(parts)

    req = urllib.request.Request(
        f"{COMFY_URL}/upload/image",
        data=body,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        res = json.loads(resp.read().decode("utf-8"))
    sub = res.get("subfolder", "")
    name = res.get("name", filename)
    return f"{sub}/{name}" if sub else name


def build_prompt(base_wf: dict, uploaded_image: str, soldier_name: str, seed: int, vram_gb: float, low_mem_retry: bool = False) -> dict:
    wf = json.loads(json.dumps(base_wf))

    # 1. Remove visual notes & preview-only nodes
    for nid in list(wf.keys()):
        if nid in REMOVE_NODE_IDS:
            wf.pop(nid, None)
        else:
            ctype = wf[nid].get("class_type", "")
            if ctype in ("PixaromaNote", "Preview3DAdvanced", "PreviewImage", "PixaromaPreview"):
                wf.pop(nid, None)

    # 2. Replace PixaromaLoadImageMini (324) with standard LoadImage for API reliability
    wf["324"] = {
        "class_type": "LoadImage",
        "inputs": {"image": uploaded_image},
        "_meta": {"title": "Load Soldier Front Ref"},
    }

    # 3. Wire Trellis2Conditioning (299) directly to ImageCropToMask (312)
    if "299" in wf:
        wf["299"]["inputs"]["image"] = ["312", 0]

    # 4. Wire ApplyTextureToMesh (210) directly to Bake nodes (147, 224, 233)
    if "210" in wf:
        wf["210"]["inputs"]["base_color"] = ["147", 0]
        wf["210"]["inputs"]["metallic"] = ["147", 1]
        wf["210"]["inputs"]["roughness"] = ["147", 2]
        wf["210"]["inputs"]["normal_map"] = ["224", 0]
        wf["210"]["inputs"]["occlusion"] = ["233", 0]

    # 5. Deterministic seed (327)
    if "327" in wf:
        wf["327"]["inputs"]["seed"] = seed
        wf["327"]["inputs"]["SeedState"] = json.dumps({"runSeed": seed})

    # 6. VRAM-adapted settings
    if low_mem_retry:
        upsample_res = 1024
        remesh_res = 384
        decimate_faces = 60000
        tex_size = 1024
        normal_res = 1024
    elif vram_gb <= 10.5:
        upsample_res = 1024
        remesh_res = 512
        decimate_faces = 100000
        tex_size = 2048
        normal_res = 1024
    else:
        upsample_res = 1536
        remesh_res = 768
        decimate_faces = 150000
        tex_size = 2048
        normal_res = 2048

    if "94" in wf:
        wf["94"]["inputs"]["target_resolution"] = upsample_res
    if "241" in wf:
        wf["241"]["inputs"]["resolution"] = remesh_res
    if "186" in wf:
        wf["186"]["inputs"]["target_face_count"] = decimate_faces
    if "288" in wf:
        wf["288"]["inputs"]["value"] = tex_size
    if "224" in wf:
        wf["224"]["inputs"]["resolution"] = normal_res
    if "233" in wf:
        wf["233"]["inputs"]["resolution"] = 1024

    # 7. Preserve PixaromaFreeVram (328) after VaeDecodeTextureTrellis (93)
    if "328" in wf:
        wf["328"]["inputs"]["value"] = ["93", 0]

    # 8. Unique output filename prefix in Save3DAdvanced (322)
    if "322" in wf:
        wf["322"]["inputs"]["filename_prefix"] = f"3d/soldiers/{soldier_name}"

    return wf


def queue_and_wait(prompt_graph: dict, poll_interval: float = 3.0, timeout_sec: int = 1200) -> dict:
    resp = http_json("POST", "/prompt", {"prompt": prompt_graph})
    if "error" in resp or resp.get("node_errors"):
        raise RuntimeError(f"ComfyUI rejected prompt: {json.dumps(resp)}")
    prompt_id = resp["prompt_id"]
    t0 = time.time()
    while True:
        time.sleep(poll_interval)
        elapsed = time.time() - t0
        hist = http_json("GET", f"/history/{prompt_id}")
        if prompt_id in hist:
            entry = hist[prompt_id]
            status = entry.get("status", {})
            if status.get("status_str") == "error":
                msgs = status.get("messages", [])
                raise RuntimeError(f"ComfyUI execution error after {elapsed:.1f}s: {msgs}")
            if status.get("completed", False) or entry.get("outputs"):
                return entry
        if elapsed > timeout_sec:
            raise TimeoutError(f"Prompt {prompt_id} timed out after {timeout_sec}s")


def find_saved_glb(history_entry: dict, soldier_name: str, started_ts: float) -> Path | None:
    # 1. Inspect history outputs from node 322
    outputs = history_entry.get("outputs", {})
    for nid, out_data in outputs.items():
        if not isinstance(out_data, dict):
            continue
        for key, items in out_data.items():
            if not isinstance(items, list):
                continue
            for item in items:
                if isinstance(item, dict) and str(item.get("filename", "")).lower().endswith(".glb"):
                    sub = item.get("subfolder", "")
                    cand = COMFY_OUTPUT_DIR / sub / item["filename"]
                    if cand.exists():
                        return cand

    # 2. Fallback: newest matching GLB in output/3d/soldiers/
    search_dir = COMFY_OUTPUT_DIR / "3d" / "soldiers"
    if search_dir.exists():
        matches = sorted(
            [p for p in search_dir.glob(f"{soldier_name}*.glb") if p.stat().st_mtime >= started_ts - 5],
            key=lambda p: p.stat().st_mtime,
            reverse=True,
        )
        if matches:
            return matches[0]
    return None


def discover_soldiers(variant: str = "v1") -> list[tuple[str, Path]]:
    suffix = f"_{variant}.jpg"
    items = []
    for p in sorted(REFS_DIR.glob(f"*{suffix}")):
        archetype = p.stem[: -len(f"_{variant}")]
        items.append((archetype, p))
    return items


def load_manifest() -> dict:
    if MANIFEST_PATH.exists():
        try:
            return json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {"vram_gb": 0.0, "soldiers": {}}


def save_manifest(manifest: dict):
    RAW_OUT_DIR.mkdir(parents=True, exist_ok=True)
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--workflow", type=Path, default=DEFAULT_WORKFLOW)
    parser.add_argument("--only", type=str, default="", help="Comma-separated archetype names to process")
    parser.add_argument("--variant", type=str, default="v1")
    parser.add_argument("--base-seed", type=int, default=194101)
    parser.add_argument("--skip-existing", action="store_true")
    args = parser.parse_args()

    if not args.workflow.exists():
        print(f"[ERROR] Workflow not found: {args.workflow}")
        sys.exit(1)

    base_wf = json.loads(args.workflow.read_text(encoding="utf-8"))
    vram_gb = detect_vram_gb()
    print(f"[INFO] ComfyUI online at {COMFY_URL} | Detected GPU VRAM: {vram_gb:.2f} GB")

    soldiers = discover_soldiers(args.variant)
    if args.only:
        allowed = {s.strip() for s in args.only.split(",") if s.strip()}
        soldiers = [(name, path) for name, path in soldiers if name in allowed]

    if not soldiers:
        print("[ERROR] No matching soldier reference images found.")
        sys.exit(1)

    RAW_OUT_DIR.mkdir(parents=True, exist_ok=True)
    manifest = load_manifest()
    manifest["vram_gb"] = round(vram_gb, 2)

    ok_count = 0
    for idx, (name, ref_path) in enumerate(soldiers):
        out_glb = RAW_OUT_DIR / f"{name}.glb"
        if args.skip_existing and out_glb.exists() and out_glb.stat().st_size > 100_000:
            print(f"[SKIP] {name}: already exists ({out_glb.stat().st_size // 1024} KB)")
            ok_count += 1
            continue

        seed = args.base_seed + idx * 101
        print(f"\n=== [{idx + 1}/{len(soldiers)}] Processing {name} (seed={seed}) ===")
        t_start = time.time()

        png_bytes = crop_frontal_turnaround(ref_path)
        uploaded_name = upload_image(f"trellis2_front_{name}.png", png_bytes)
        print(f"  Uploaded cropped frontal view -> {uploaded_name}")

        success = False
        last_err = ""
        for attempt in range(2):
            low_mem = attempt == 1
            if low_mem:
                print(f"  [RETRY] Freeing VRAM completely and retrying {name} with low-memory profile...")
                free_vram(unload_models=True)
                time.sleep(2.0)

            prompt_graph = build_prompt(base_wf, uploaded_name, name, seed, vram_gb, low_mem_retry=low_mem)
            try:
                hist = queue_and_wait(prompt_graph)
                saved_glb = find_saved_glb(hist, name, t_start)
                if not saved_glb:
                    raise RuntimeError("Execution finished but no output .glb was found.")
                shutil.copy2(saved_glb, out_glb)
                elapsed = time.time() - t_start
                size_mb = out_glb.stat().st_size / (1024 * 1024)
                print(f"  [OK] {name} -> {out_glb.name} ({size_mb:.2f} MB) in {elapsed:.1f}s")
                manifest["soldiers"][name] = {
                    "ref": str(ref_path.name),
                    "seed": seed,
                    "raw_glb": str(out_glb.relative_to(PROJECT_ROOT)).replace("\\", "/"),
                    "size_mb": round(size_mb, 2),
                    "elapsed_sec": round(elapsed, 1),
                    "low_mem_retry": low_mem,
                    "status": "OK",
                }
                save_manifest(manifest)
                success = True
                ok_count += 1
                break
            except Exception as e:
                last_err = str(e)
                print(f"  [ERR] Attempt {attempt + 1} failed for {name}: {last_err}")

        if not success:
            manifest["soldiers"][name] = {
                "ref": str(ref_path.name),
                "seed": seed,
                "status": "ERROR",
                "error": last_err,
            }
            save_manifest(manifest)

        free_vram(unload_models=False)

    print(f"\n[DONE] Batch finished: {ok_count}/{len(soldiers)} succeeded.")
    if ok_count < len(soldiers):
        sys.exit(2)


if __name__ == "__main__":
    main()
