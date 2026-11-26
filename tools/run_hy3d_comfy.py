"""
Run ComfyUI BiRefNet + Hunyuan3D 2.1 -> Smooth GLB mesh via local ComfyUI API (127.0.0.1:8188).
Usage: python run_hy3d_comfy.py <input_image_path> <output_prefix>
"""

import json
import os
import shutil
import sys
import time
import urllib.request

COMFY_URL = "http://127.0.0.1:8188"
COMFY_INPUT_DIR = r"D:\ComfyUI\ComfyUI_windows_portable\ComfyUI\input"
COMFY_OUTPUT_DIR = r"D:\ComfyUI\ComfyUI_windows_portable\ComfyUI\output"


def post_json(endpoint, payload):
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        f"{COMFY_URL}{endpoint}",
        data=data,
        headers={"Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        print("[HTTP ERROR]", e.code, e.read().decode("utf-8", errors="replace"))
        raise


def get_json(endpoint):
    with urllib.request.urlopen(f"{COMFY_URL}{endpoint}", timeout=15) as resp:
        return json.loads(resp.read().decode("utf-8"))


def main():
    if len(sys.argv) < 3:
        print("Usage: python run_hy3d_comfy.py <input_image> <output_prefix>")
        sys.exit(1)

    src_img = os.path.abspath(sys.argv[1])
    prefix = sys.argv[2]
    in_name = f"hy3d_in_{prefix}{os.path.splitext(src_img)[1]}"
    shutil.copy2(src_img, os.path.join(COMFY_INPUT_DIR, in_name))

    # Build official Hunyuan3D 2.1 workflow + BiRefNet BG removal + SmoothNormals + SaveGLB
    prompt = {
        "1": {
            "class_type": "LoadImage",
            "inputs": {"image": in_name},
        },
        "4": {
            "class_type": "ImageOnlyCheckpointLoader",
            "inputs": {"ckpt_name": "hunyuan_3d_v2.1.safetensors"},
        },
        "5": {
            "class_type": "ModelSamplingAuraFlow",
            "inputs": {"model": ["4", 0], "shift": 1.0},
        },
        "6": {
            "class_type": "CLIPVisionEncode",
            "inputs": {
                "clip_vision": ["4", 1],
                "image": ["1", 0],
                "crop": "none",
            },
        },
        "7": {
            "class_type": "Hunyuan3Dv2Conditioning",
            "inputs": {"clip_vision_output": ["6", 0]},
        },
        "8": {
            "class_type": "EmptyLatentHunyuan3Dv2",
            "inputs": {"resolution": 4096, "batch_size": 1},
        },
        "9": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["5", 0],
                "positive": ["7", 0],
                "negative": ["7", 1],
                "latent_image": ["8", 0],
                "seed": 42,
                "steps": 30,
                "cfg": 5.0,
                "sampler_name": "euler",
                "scheduler": "normal",
                "denoise": 1.0,
            },
        },
        "10": {
            "class_type": "VAEDecodeHunyuan3D",
            "inputs": {
                "samples": ["9", 0],
                "vae": ["4", 2],
                "num_chunks": 8000,
                "octree_resolution": 256,
            },
        },
        "11": {
            "class_type": "VoxelToMesh",
            "inputs": {
                "voxel": ["10", 0],
                "algorithm": "surface net",
                "threshold": 0.6,
            },
        },
        "12": {
            "class_type": "MeshSmoothNormals",
            "inputs": {
                "mesh": ["11", 0],
                "crease_angle": 180.0,
            },
        },
        "13": {
            "class_type": "SaveGLB",
            "inputs": {
                "mesh": ["12", 0],
                "filename_prefix": f"3d/{prefix}",
            },
        },
    }

    res = post_json("/prompt", {"prompt": prompt})
    pid = res["prompt_id"]
    print(f"[QUEUED] prompt_id={pid}")

    t0 = time.time()
    while True:
        time.sleep(2.0)
        hist = get_json(f"/history/{pid}")
        if pid in hist:
            status = hist[pid].get("status", {})
            if status.get("status_str") == "error":
                print("[ERROR]", json.dumps(status, ensure_ascii=False))
                sys.exit(1)
            outputs = hist[pid].get("outputs", {})
            print(f"[DONE] elapsed={time.time()-t0:.1f}s outputs={json.dumps(outputs, ensure_ascii=False)}")
            # Free VRAM cleanly after generation
            try:
                post_json("/free", {"unload_models": True, "free_memory": True})
            except Exception:
                pass
            break
        if time.time() - t0 > 300:
            print("[TIMEOUT]")
            sys.exit(1)


if __name__ == "__main__":
    main()
