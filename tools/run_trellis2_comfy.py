"""
Run ComfyUI BiRefNet + TRELLIS.2 (Upsample 1024 + Solid Remesh + Decimate 7000 + SmoothNormals + 512px PBR Bake)
Usage: python run_trellis2_comfy.py <input_image_path> <output_prefix>
"""

import json
import os
import shutil
import sys
import time
import urllib.request

COMFY_URL = "http://127.0.0.1:8188"
COMFY_INPUT_DIR = r"D:\ComfyUI\ComfyUI_windows_portable\ComfyUI\input"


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
    src = os.path.abspath(sys.argv[1])
    prefix = sys.argv[2]
    in_name = f"tr2_in_{prefix}{os.path.splitext(src)[1]}"
    shutil.copy2(src, os.path.join(COMFY_INPUT_DIR, in_name))

    prompt = {
        "1": {"class_type": "LoadImage", "inputs": {"image": in_name}},
        "2": {"class_type": "LoadBackgroundRemovalModel", "inputs": {"bg_removal_name": "birefnet.safetensors"}},
        "3": {"class_type": "RemoveBackground", "inputs": {"bg_removal_model": ["2", 0], "image": ["1", 0]}},
        "4": {"class_type": "InvertMask", "inputs": {"mask": ["3", 0]}},
        "5": {"class_type": "JoinImageWithAlpha", "inputs": {"image": ["1", 0], "alpha": ["4", 0]}},
        "6": {"class_type": "CLIPVisionLoader", "inputs": {"clip_name": "dino_v3_L_naf_fp32.safetensors"}},
        "7": {"class_type": "Trellis2Conditioning", "inputs": {"clip_vision_model": ["6", 0], "image": ["5", 0]}},
        "8": {"class_type": "UNETLoader", "inputs": {"unet_name": "trellis_2_int8_convrot.safetensors", "weight_dtype": "default"}},
        "9": {"class_type": "VAELoader", "inputs": {"vae_name": "trellis_2_shape_vae_bf16.safetensors"}},
        "10": {"class_type": "VAELoader", "inputs": {"vae_name": "trellis_2_texture_vae_bf16.safetensors"}},
        # Stage 1: Structure
        "11": {"class_type": "EmptyTrellis2LatentStructure", "inputs": {"batch_size": 1}},
        "12": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["8", 0], "positive": ["7", 0], "negative": ["7", 1], "latent_image": ["11", 0],
                "seed": 42, "steps": 12, "cfg": 7.5, "sampler_name": "euler", "scheduler": "simple", "denoise": 1.0,
            },
        },
        "13": {"class_type": "VaeDecodeStructureTrellis2", "inputs": {"samples": ["12", 0], "vae": ["9", 0], "resolution": "32"}},
        # Stage 2: Shape + Upsample 1024
        "14": {"class_type": "Trellis2ShapeStage", "inputs": {"positive": ["7", 0], "negative": ["7", 1], "voxel": ["13", 0]}},
        "15": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["8", 0], "positive": ["14", 0], "negative": ["14", 1], "latent_image": ["14", 2],
                "seed": 42, "steps": 12, "cfg": 7.5, "sampler_name": "euler", "scheduler": "simple", "denoise": 1.0,
            },
        },
        # Stage 2: Native 512 Shape Decode (fast & crisp on 8GB VRAM)
        "18": {"class_type": "VaeDecodeShapeTrellis", "inputs": {"samples": ["15", 0], "vae": ["9", 0]}},
        # Stage 3: Texture PBR
        "19": {"class_type": "Trellis2TextureStage", "inputs": {"positive": ["7", 0], "negative": ["7", 1], "shape_latent": ["15", 0]}},
        "20": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["8", 0], "positive": ["19", 0], "negative": ["19", 1], "latent_image": ["19", 2],
                "seed": 42, "steps": 12, "cfg": 7.5, "sampler_name": "euler", "scheduler": "simple", "denoise": 1.0,
            },
        },
        "21": {"class_type": "VaeDecodeTextureTrellis", "inputs": {"samples": ["20", 0], "vae": ["10", 0], "shape_subdivides": ["18", 1]}},
        # Stage 4: Fast Smooth Lightweight Decimate + Unwrap + SmoothNormals + Bake PBR (skip slow CelloCut!)
        "23": {"class_type": "DecimateMesh", "inputs": {"mesh": ["18", 0], "target_face_count": 7000, "placement_mode": "midpoint"}},
        "24": {"class_type": "UnwrapMesh", "inputs": {"mesh": ["23", 0], "segmenter": "pec", "resolution": 512, "padding": 2, "weld_distance": 0.0}},
        "25": {"class_type": "MeshSmoothNormals", "inputs": {"mesh": ["24", 0], "crease_angle": 180.0}},
        "26": {"class_type": "BakeTextureFromVoxel", "inputs": {"mesh": ["25", 0], "voxel_colors": ["21", 0], "texture_size": 512}},
        "26b": {
            "class_type": "ApplyTextureToMesh",
            "inputs": {
                "mesh": ["25", 0],
                "base_color": ["26", 0],
                "metallic": ["26", 1],
                "roughness": ["26", 2],
            },
        },
        "27": {"class_type": "SaveGLB", "inputs": {"mesh": ["26b", 0], "filename_prefix": f"3d/{prefix}"}},
    }

    res = post_json("/prompt", {"prompt": prompt})
    pid = res["prompt_id"]
    print(f"[QUEUED] {pid}")
    t0 = time.time()
    while True:
        time.sleep(2.0)
        hist = get_json(f"/history/{pid}")
        if pid in hist:
            st = hist[pid].get("status", {})
            if st.get("status_str") == "error":
                print("[ERROR]", json.dumps(st, ensure_ascii=False))
                sys.exit(1)
            print(f"[DONE] elapsed={time.time()-t0:.1f}s outputs={json.dumps(hist[pid].get('outputs', {}), ensure_ascii=False)}")
            try:
                post_json("/free", {"unload_models": True, "free_memory": True})
            except Exception:
                pass
            break
        if time.time() - t0 > 360:
            print("[TIMEOUT]")
            sys.exit(1)


if __name__ == "__main__":
    main()
