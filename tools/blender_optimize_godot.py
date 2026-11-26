"""
Headless Blender -> Godot 4.x (.glb) Asset Optimizer
Usage:
  blender --background --factory-startup --python blender_optimize_godot.py -- ^
    --input <file_or_dir> --output <file_or_dir> ^
    [--target-tris 4000] [--max-tex 512] [--target-height 0] ^
    [--no-origin-bottom] [--collision] [--tex-format AUTO|JPEG|WEBP]
"""

import argparse
import os
import sys
import time
import bpy
from mathutils import Vector

SUPPORTED_EXTS = {".glb", ".gltf", ".obj", ".fbx"}


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []

    parser = argparse.ArgumentParser(
        description="Headless Blender optimizer for Godot 4 .glb assets"
    )
    parser.add_argument("--input", required=True, help="Input 3D file or folder")
    parser.add_argument("--output", required=True, help="Output .glb file or folder")
    parser.add_argument(
        "--target-tris",
        type=int,
        default=4000,
        help="Target max triangles per asset (0 = no decimation, default: 4000)",
    )
    parser.add_argument(
        "--max-tex",
        type=int,
        default=512,
        help="Max texture width/height in px (0 = keep original, default: 512)",
    )
    parser.add_argument(
        "--target-height",
        type=float,
        default=0.0,
        help="Normalize asset height in meters (0 = keep original, default: 0)",
    )
    parser.add_argument(
        "--no-origin-bottom",
        action="store_true",
        help="Do not shift mesh origin to bottom-center",
    )
    parser.add_argument(
        "--collision",
        action="store_true",
        help="Append -col suffix so Godot auto-generates StaticBody3D collision",
    )
    parser.add_argument(
        "--tex-format",
        choices=["AUTO", "JPEG", "WEBP"],
        default="AUTO",
        help="Texture format in exported GLB (default: AUTO)",
    )
    return parser.parse_args(argv)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_asset(filepath):
    ext = os.path.splitext(filepath)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=filepath)
    elif ext == ".obj":
        bpy.ops.wm.obj_import(filepath=filepath)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=filepath)
    else:
        raise ValueError(f"Unsupported format: {ext}")


def get_mesh_objects():
    return [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]


def count_triangles(meshes):
    total = 0
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for obj in meshes:
        eval_obj = obj.evaluated_get(depsgraph)
        mesh = eval_obj.to_mesh()
        mesh.calc_loop_triangles()
        total += len(mesh.loop_triangles)
        eval_obj.to_mesh_clear()
    return total


def world_bbox(meshes):
    min_v = Vector((float("inf"), float("inf"), float("inf")))
    max_v = Vector((float("-inf"), float("-inf"), float("-inf")))
    for obj in meshes:
        for corner in obj.bound_box:
            wc = obj.matrix_world @ Vector(corner)
            min_v.x = min(min_v.x, wc.x)
            min_v.y = min(min_v.y, wc.y)
            min_v.z = min(min_v.z, wc.z)
            max_v.x = max(max_v.x, wc.x)
            max_v.y = max(max_v.y, wc.y)
            max_v.z = max(max_v.z, wc.z)
    return min_v, max_v


def decimate_meshes(meshes, target_tris):
    if target_tris <= 0:
        return
    current_tris = count_triangles(meshes)
    if current_tris <= target_tris or current_tris == 0:
        return

    ratio = max(0.02, min(0.99, target_tris / float(current_tris)))
    for obj in meshes:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new(name="GodotDecimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)


def normalize_transform(meshes, origin_bottom=True, target_height=0.0):
    if not meshes:
        return

    # Clear parents while keeping world transforms
    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")

    # Remove non-mesh empty/camera/light clutter
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)

    bpy.context.view_layer.update()
    min_v, max_v = world_bbox(meshes)

    if origin_bottom:
        cx = (min_v.x + max_v.x) * 0.5
        cy = (min_v.y + max_v.y) * 0.5
        offset = Vector((-cx, -cy, -min_v.z))
        for obj in meshes:
            obj.location += offset
        bpy.context.view_layer.update()

    if target_height > 0.0:
        min_v, max_v = world_bbox(meshes)
        height = max_v.z - min_v.z
        if height > 1e-6:
            scale_factor = target_height / height
            for obj in meshes:
                obj.scale *= scale_factor
                obj.location *= scale_factor
            bpy.context.view_layer.update()

    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def resize_textures(max_tex):
    if max_tex <= 0:
        return 0
    resized = 0
    for img in bpy.data.images:
        w, h = img.size[0], img.size[1]
        if w <= 0 or h <= 0:
            continue
        longest = max(w, h)
        if longest > max_tex:
            scale = max_tex / float(longest)
            nw = max(16, int(round(w * scale)))
            nh = max(16, int(round(h * scale)))
            img.scale(nw, nh)
            try:
                img.pack()
            except Exception:
                pass
            resized += 1
    return resized


def apply_collision_suffix(meshes):
    for obj in meshes:
        if not obj.name.endswith("-col"):
            obj.name = f"{obj.name}-col"


def export_glb(filepath, tex_format="AUTO"):
    os.makedirs(os.path.dirname(os.path.abspath(filepath)), exist_ok=True)
    kwargs = dict(
        filepath=filepath,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format=tex_format,
    )
    if tex_format in ("JPEG", "WEBP"):
        kwargs["export_image_quality"] = 85
    bpy.ops.export_scene.gltf(**kwargs)


def process_file(in_path, out_path, args):
    t0 = time.time()
    in_size_kb = os.path.getsize(in_path) / 1024.0

    clear_scene()
    import_asset(in_path)
    meshes = get_mesh_objects()
    if not meshes:
        print(f"[SKIP] No mesh found in {in_path}")
        return False

    tris_before = count_triangles(meshes)
    decimate_meshes(meshes, args.target_tris)
    normalize_transform(
        meshes,
        origin_bottom=not args.no_origin_bottom,
        target_height=args.target_height,
    )
    tex_resized = resize_textures(args.max_tex)
    if args.collision:
        apply_collision_suffix(meshes)

    tris_after = count_triangles(meshes)
    export_glb(out_path, tex_format=args.tex_format)

    out_size_kb = os.path.getsize(out_path) / 1024.0
    elapsed = time.time() - t0
    pct = (1.0 - out_size_kb / in_size_kb) * 100.0 if in_size_kb > 0 else 0.0
    print(
        f"[OK] {os.path.basename(in_path)} -> {os.path.basename(out_path)} | "
        f"tris: {tris_before} -> {tris_after} | "
        f"size: {in_size_kb:.1f}KB -> {out_size_kb:.1f}KB ({pct:+.1f}%) | "
        f"tex_resized: {tex_resized} | {elapsed:.2f}s"
    )
    return True


def main():
    args = parse_args()
    in_path = os.path.abspath(args.input)
    out_path = os.path.abspath(args.output)

    if os.path.isdir(in_path):
        os.makedirs(out_path, exist_ok=True)
        files = [
            f
            for f in sorted(os.listdir(in_path))
            if os.path.splitext(f)[1].lower() in SUPPORTED_EXTS
        ]
        if not files:
            print(f"[WARN] No supported 3D files found in {in_path}")
            return
        ok = 0
        for fname in files:
            src = os.path.join(in_path, fname)
            stem = os.path.splitext(fname)[0]
            dst = os.path.join(out_path, f"{stem}.glb")
            if process_file(src, dst, args):
                ok += 1
        print(f"[DONE] Processed {ok}/{len(files)} assets -> {out_path}")
    elif os.path.isfile(in_path):
        if out_path.lower().endswith(".glb"):
            dst = out_path
        else:
            os.makedirs(out_path, exist_ok=True)
            stem = os.path.splitext(os.path.basename(in_path))[0]
            dst = os.path.join(out_path, f"{stem}.glb")
        process_file(in_path, dst, args)
    else:
        print(f"[ERROR] Input not found: {in_path}")
        sys.exit(1)


if __name__ == "__main__":
    main()
