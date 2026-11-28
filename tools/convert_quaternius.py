import bpy
import os

NATURE_DIR = r"D:\godot-web-game\tools\quaternius_packs\Stylized Nature MegaKit[Standard]\glTF"
CITY_DIR = r"D:\godot-web-game\tools\quaternius_packs\Downtown City MegaKit[Standard]\Exports\glTF (Godot)"
OUT_DIR = r"D:\godot-web-game\assets\quaternius"

NATURE_MODELS = [
    "CommonTree_1.gltf", "CommonTree_2.gltf", "CommonTree_3.gltf",
    "Pine_1.gltf", "Pine_2.gltf", "TwistedTree_1.gltf",
    "Bush_Common.gltf", "Bush_Common_Flowers.gltf",
    "Flower_3_Group.gltf", "Flower_4_Group.gltf",
    "Rock_Medium_1.gltf", "Rock_Medium_2.gltf",
    "RockPath_Round_Wide.gltf", "RockPath_Round_Small_1.gltf",
    "Grass_Common_Tall.gltf", "Fern_1.gltf",
]

CITY_MODELS = [
    "Building_Small_1.gltf", "Building_Medium_2_001.gltf", "Building_Large_2.gltf",
    "Prop_Planter_Single.gltf", "Prop_Bollard.gltf",
]

def convert_one(src_path: str, dst_name: str, max_tex: int):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_path)

    for img in list(bpy.data.images):
        w, h = img.size[0], img.size[1]
        if w == 0 or h == 0:
            continue
        iname = img.name.lower()
        target = 256 if ("normal" in iname or "orm" in iname or "rough" in iname) else max_tex
        if w > target or h > target:
            sc = min(target / float(w), target / float(h))
            img.scale(max(32, int(round(w * sc))), max(32, int(round(h * sc))))

    dst_path = os.path.join(OUT_DIR, dst_name)
    bpy.ops.export_scene.gltf(
        filepath=dst_path,
        export_format='GLB',
        export_image_format='WEBP',
        export_image_quality=80,
        export_texcoords=True,
        export_normals=True,
        export_materials='EXPORT',
        export_apply=True,
    )
    kb = os.path.getsize(dst_path) / 1024.0
    print(f"[OK] {dst_name}: {kb:.1f} KB")

if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    for fn in NATURE_MODELS:
        convert_one(os.path.join(NATURE_DIR, fn), fn.replace(".gltf", ".glb"), 512)
    for fn in CITY_MODELS:
        convert_one(os.path.join(CITY_DIR, fn), fn.replace(".gltf", ".glb"), 512)
