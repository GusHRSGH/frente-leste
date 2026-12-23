"""Turns videos of one person into raw captures (SAM 3D Body, openpose joints) for retarget_clips.py.
Runs on the user's own graphics card through a local ComfyUI, one video at a time.

    python tools/video_to_mocap.py FOLDER_WITH_MP4 [name ...]

Needs ComfyUI running on 127.0.0.1:8188 with sam_3d_body_dinov3_bf16.safetensors in models/detection.
Each FOLDER/name.mp4 becomes assets/animations/sam3d_raw/name.glb. Videos already done are skipped.
"""
import json, os, shutil, sys, time, urllib.request

HOST = "http://127.0.0.1:8188"
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
RAW = os.path.join(ROOT, "assets", "animations", "sam3d_raw")
COMFY = os.path.join(ROOT, "..", "ComfyUI_windows_portable", "ComfyUI")


def call(path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(HOST + path, data, {"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(req, timeout=30))


def graph(video, prefix):
    """Nested choices are given flat, as "format.mesh_style"."""
    return {
        "1": {"class_type": "LoadVideo", "inputs": {"file": video}},
        "2": {"class_type": "GetVideoComponents", "inputs": {"video": ["1", 0]}},
        "3": {"class_type": "UNETLoader", "inputs": {"unet_name": "rt_detr_v4-x-hgnet_fp32.safetensors", "weight_dtype": "default"}},
        "4": {"class_type": "RTDETR_detect", "inputs": {"model": ["3", 0], "image": ["2", 0], "threshold": 0.5, "class_name": "person", "max_detections": 1}},
        "5": {"class_type": "SAM3DBody_Loader", "inputs": {"model_file": "sam_3d_body_dinov3_bf16.safetensors"}},
        "6": {"class_type": "SAM3DBody_Predict", "inputs": {"sam3d_body_model": ["5", 0], "image": ["2", 0], "bboxes": ["4", 0],
              "run_hand_refinement": False, "fov": 0.0, "batch_size": 8}},
        "7": {"class_type": "SAM3DBody_Smooth", "inputs": {"mhr_pose_data": ["6", 0], "strength": 1.0, "method": "savgol", "window": 7,
              "rotation_threshold_degrees": 30.0}},
        "8": {"class_type": "BuildPoseFile", "inputs": {"pose_data": ["7", 0], "format": "glb", "format.mesh_style": "openpose",
              "format.mesh_style.marker_radius_m": 0.01, "format.mesh_style.stick_radius_m": 0.008, "format.mesh_style.include_hands": False,
              "format.mesh_style.hand_marker_radius_m": 0.005, "format.mesh_style.hand_stick_radius_m": 0.003,
              "format.mesh_style.face_style": "full", "format.mesh_style.face_marker_radius_m": 0.0, "format.bone_smooth_window": 0,
              "sam3d_body_model": ["5", 0], "fps": 24.0, "camera_translation": "off", "track_index": -1}},
        "9": {"class_type": "SaveGLB", "inputs": {"mesh": ["8", 0], "filename_prefix": prefix}},
    }


def main():
    folder, only = sys.argv[1], sys.argv[2:]
    os.makedirs(os.path.join(COMFY, "input", "mocap"), exist_ok=True)
    jobs = {}
    for f in sorted(os.listdir(folder)):
        name = f[:-4]
        if not f.endswith(".mp4") or (only and name not in only) or (not only and os.path.exists(os.path.join(RAW, name + ".glb"))):
            continue
        shutil.copy(os.path.join(folder, f), os.path.join(COMFY, "input", "mocap", f))
        try:
            jobs[name] = call("/prompt", {"prompt": graph("mocap/" + f, "3d/mocap_" + name)})["prompt_id"]
        except urllib.error.HTTPError as e:
            sys.exit(name + ": " + e.read().decode()[:3000])
    print(len(jobs), "videos queued", flush=True)
    start = time.time()
    while jobs:
        time.sleep(1)
        for name, pid in list(jobs.items()):
            h = call("/history/" + pid).get(pid)
            if not h:
                continue
            del jobs[name]
            files = [x for o in h["outputs"].values() for v in o.values() if isinstance(v, list) for x in v if isinstance(x, dict) and str(x.get("filename", "")).endswith(".glb")]
            if not files:
                print("FAILED", name, json.dumps(h["status"])[-1500:], flush=True)
                continue
            shutil.copy(os.path.join(COMFY, "output", files[0].get("subfolder", ""), files[0]["filename"]), os.path.join(RAW, name + ".glb"))
            print("done %s at %.0f s" % (name, time.time() - start), flush=True)


main()
