"""
Stage 1: Generate clean Genshin/Pixar/Nintendo stylized 3D game-asset food reference image
on pure white background using local ComfyUI Z-Image-Turbo (z_image_turbo_bf16.safetensors).
"""

import json
import os
import sys
import time
import urllib.request

COMFY_URL = "http://127.0.0.1:8188"
OUT_DIR = r"D:\ComfyUI\ComfyUI_windows_portable\ComfyUI\output"


def post_json(ep, payload):
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(f"{COMFY_URL}{ep}", data=data, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        print("[HTTP ERROR]", e.code, e.read().decode("utf-8", errors="replace"))
        raise


def get_json(ep):
    with urllib.request.urlopen(f"{COMFY_URL}{ep}", timeout=15) as r:
        return json.loads(r.read().decode("utf-8"))


def main():
    prefix = sys.argv[1] if len(sys.argv) > 1 else "zimg_stylized_ramen"
    text_prompt = (
        sys.argv[2]
        if len(sys.argv) > 2
        else (
            "A mouth-watering stylized 3D game asset render of a single bowl of Japanese chashu ramen, "
            "Pixar and Nintendo style, clean smooth 3D clay and glossy ceramic materials. "
            "Inside a dark matte ceramic Japanese ramen bowl: rich glossy warm orange-red broth, "
            "neat wavy golden ramen noodles, 3 thick seared chashu pork belly slices on the left, "
            "2 glossy soft-boiled egg halves with vibrant orange yolks on the right, "
            "a neat appetizing pile of chunky green onion rings in the center, and one pink-white narutomaki slice. "
            "Isometric 45-degree three-quarter view, soft studio lighting, centered with generous margin, "
            "completely isolated on a pure solid white background. No table, no chopsticks, no text, no shadows on background."
        )
    )
    seed = int(sys.argv[3]) if len(sys.argv) > 3 else 4201

    prompt = {
        "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "z_image_turbo_bf16.safetensors", "weight_dtype": "default"}},
        "2": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["1", 0], "shift": 3.0}},
        "3": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen_3_4b.safetensors", "type": "lumina2", "device": "default"}},
        "4": {"class_type": "VAELoader", "inputs": {"vae_name": "ae.safetensors"}},
        "5": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["3", 0], "text": text_prompt}},
        "6": {"class_type": "ConditioningZeroOut", "inputs": {"conditioning": ["5", 0]}},
        "7": {"class_type": "EmptySD3LatentImage", "inputs": {"width": 1024, "height": 1024, "batch_size": 1}},
        "8": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["2", 0],
                "positive": ["5", 0],
                "negative": ["6", 0],
                "latent_image": ["7", 0],
                "seed": seed,
                "steps": 8,
                "cfg": 1.0,
                "sampler_name": "res_multistep",
                "scheduler": "simple",
                "denoise": 1.0,
            },
        },
        "9": {"class_type": "VAEDecode", "inputs": {"samples": ["8", 0], "vae": ["4", 0]}},
        "10": {"class_type": "SaveImage", "inputs": {"images": ["9", 0], "filename_prefix": prefix}},
    }

    res = post_json("/prompt", {"prompt": prompt})
    pid = res["prompt_id"]
    print(f"[QUEUED] {pid}")
    t0 = time.time()
    while True:
        time.sleep(1.5)
        hist = get_json(f"/history/{pid}")
        if pid in hist:
            st = hist[pid].get("status", {})
            if st.get("status_str") == "error":
                print("[ERROR]", json.dumps(st, ensure_ascii=False))
                sys.exit(1)
            fname = hist[pid]["outputs"]["10"]["images"][0]["filename"]
            print(f"[OK] {os.path.join(OUT_DIR, fname)} ({time.time()-t0:.1f}s)")
            try:
                post_json("/free", {"unload_models": True, "free_memory": True})
            except Exception:
                pass
            break


if __name__ == "__main__":
    main()
