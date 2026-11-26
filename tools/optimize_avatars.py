import bpy
import os

BACKUP_DIR = r"D:\godot-web-game\tools\backup_avatars_orig"
OUT_DIR = r"D:\godot-web-game\assets\avatars"

def optimize_avatar(filename: str):
    src = os.path.join(BACKUP_DIR, filename)
    dst = os.path.join(OUT_DIR, filename)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)

    # 1) Remove shape keys (unused in Godot script) so Decimate modifier can be applied cleanly
    for obj in bpy.data.objects:
        if obj.type == 'MESH' and obj.data.shape_keys:
            obj.shape_key_clear()

    # 2) Decimate meshes while preserving UV and vertex weights (Armature skinning)
    for obj in list(bpy.data.objects):
        if obj.type != 'MESH':
            continue
        name_l = obj.name.lower()
        ratio = 0.25
        if "face" in name_l:
            ratio = 0.48
        elif "hair" in name_l:
            ratio = 0.28
        elif "body" in name_l:
            ratio = 0.24

        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        mod = obj.modifiers.new(name="DecimateOpt", type='DECIMATE')
        mod.decimate_type = 'COLLAPSE'
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.select_set(False)

    # 3) Downscale large textures to max 512px (256px for small eye/brow/lash parts)
    for img in list(bpy.data.images):
        if img.name.lower().find("thumbnail") != -1:
            bpy.data.images.remove(img)
            continue
        w, h = img.size[0], img.size[1]
        if w == 0 or h == 0:
            continue
        max_dim = 512
        iname = img.name.lower()
        if "brow" in iname or "lash" in iname or "highlight" in iname or "extra" in iname:
            max_dim = 256
        elif "nml" in iname or "normal" in iname:
            max_dim = 256
        if w > max_dim or h > max_dim:
            scale = min(max_dim / float(w), max_dim / float(h))
            nw = max(32, int(round(w * scale)))
            nh = max(32, int(round(h * scale)))
            img.scale(nw, nh)

    # 4) Export optimized GLB with WebP textures and skinning preserved
    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format='GLB',
        export_image_format='WEBP',
        export_image_quality=82,
        export_texcoords=True,
        export_normals=True,
        export_materials='EXPORT',
        export_skins=True,
        export_all_influences=False,
        export_animations=False,
        export_apply=False,
    )

    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    verts = sum(len(o.data.vertices) for o in meshes)
    polys = sum(len(o.data.polygons) for o in meshes)
    size_kb = os.path.getsize(dst) / 1024.0
    print(f"[DONE] {filename}: verts={verts}, polys={polys}, file_size={size_kb:.1f} KB")

if __name__ == "__main__":
    for fn in ["avatar_a.glb", "avatar_b.glb"]:
        optimize_avatar(fn)
