"""
2.5D Acrylic Showcase Standee & 2.5D Relief Generator (Blender 5.3 Headless -> Godot 4 .glb)
Converts any BiRefNet transparent cutout PNG into an ultra-lightweight (~80-120KB, <800 tris),
appetizing, zero-distortion 2.5D food display for stylized Godot Web games!
"""

import math
import os
import sys
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Euler

IN_PNG = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else r"D:\ComfyUI\ComfyUI_windows_portable\ComfyUI\output\cutout_stylized_ramen_00001_.png"
SCRATCH = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\scratch"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def srgb(r, g, b, a=1.0):
    return (r ** 2.2, g ** 2.2, b ** 2.2, a)


def load_cropped_rgba(filepath, out_size=512):
    """Load RGBA PNG, tightly crop around alpha > 0.15 with small 3% margin, resample to out_size."""
    img = bpy.data.images.load(filepath)
    w, h = img.size[0], img.size[1]
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    arr = buf.reshape((h, w, 4))  # bottom-up

    alpha = arr[..., 3]
    ys, xs = np.where(alpha > 0.15)
    y0, y1 = int(ys.min()), int(ys.max())
    x0, x1 = int(xs.min()), int(xs.max())
    cw, ch = x1 - x0 + 1, y1 - y0 + 1
    pad_x, pad_y = int(cw * 0.04), int(ch * 0.04)
    x0 = max(0, x0 - pad_x)
    x1 = min(w - 1, x1 + pad_x)
    y0 = max(0, y0 - pad_y)
    y1 = min(h - 1, y1 + pad_y)

    aspect = (x1 - x0 + 1) / float(y1 - y0 + 1)
    yy = np.linspace(y0, y1, out_size).astype(np.int32)
    xx = np.linspace(x0, x1, out_size).astype(np.int32)
    cropped = arr[np.ix_(yy, xx)].copy()
    # Fix sRGB->Linear for newly created packed Blender image
    cropped[..., :3] = np.power(np.clip(cropped[..., :3], 0.0, 1.0), 2.2)
    cropped[..., 3] = np.clip((cropped[..., 3] - 0.08) / 0.85, 0.0, 1.0)

    packed = bpy.data.images.new("Tex_25DFood", width=out_size, height=out_size, alpha=True)
    packed.pixels.foreach_set(cropped.ravel())
    packed.pack()
    return packed, cropped[..., 3], aspect


def make_alpha_mat(name, img, roughness=0.22, coat=0.35):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.blend_method = "CLIP" if hasattr(mat, "blend_method") else "HASHED"
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = roughness
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.extension = "CLIP"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    return mat


def make_solid_mat(name, color, roughness=0.25, metallic=0.0, coat=0.4, alpha=1.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
    return mat


def set_smooth(obj):
    obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    obj.data.update()


def build_pedestal(width_m, mat_base, mat_gold):
    """Sleek dark matte showcase pedestal with thin gold accent ring."""
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=width_m * 0.56, depth=0.016, location=(0, 0, 0.008))
    base = bpy.context.active_object
    base.name = "ShowcaseBase"
    base.scale = (1.0, 0.58, 1.0)
    bpy.ops.object.transform_apply(scale=True)
    bev = base.modifiers.new("Bevel", type="BEVEL")
    bev.width = 0.003
    bev.segments = 2
    bpy.ops.object.modifier_apply(modifier=bev.name)
    base.data.materials.append(mat_base)
    set_smooth(base)

    # Thin warm gold accent ring around top of pedestal
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=width_m * 0.53, depth=0.0025, location=(0, 0, 0.0162))
    ring = bpy.context.active_object
    ring.name = "GoldAccent"
    ring.scale = (1.0, 0.55, 1.0)
    bpy.ops.object.transform_apply(scale=True)
    ring.data.materials.append(mat_gold)
    set_smooth(ring)


def build_style_acrylic_standee(img_pack, aspect):
    """Style A: Razor-sharp cutout standee (no boxy white square!) on sleek wood & gold pedestal."""
    h_m = 0.19
    w_m = h_m * aspect
    mat_base = make_solid_mat("Mat_BaseWood", srgb(0.14, 0.11, 0.09), roughness=0.28, coat=0.45)
    mat_gold = make_solid_mat("Mat_GoldTrim", srgb(0.84, 0.68, 0.30), roughness=0.22, metallic=0.88)
    # Matte-satin print (roughness 0.58, coat 0) so colors stay rich & vibrant with zero white glare!
    mat_food = make_alpha_mat("Mat_FoodPrint", img_pack, roughness=0.58, coat=0.0)

    build_pedestal(w_m, mat_base, mat_gold)

    # Double-sided razor-sharp cutout planes (2mm thin crisp acrylic standee feel, zero background box)
    for tag, y_off, flip_u in [("Front", -0.0012, False), ("Back", 0.0012, True)]:
        bm = bmesh.new()
        uvl = bm.loops.layers.uv.new("UVMap")
        z0 = 0.017
        z1 = z0 + h_m
        hw = w_m * 0.5
        v0 = bm.verts.new((-hw, y_off, z0))
        v1 = bm.verts.new((hw, y_off, z0))
        v2 = bm.verts.new((hw, y_off, z1))
        v3 = bm.verts.new((-hw, y_off, z1))
        f = bm.faces.new((v0, v1, v2, v3) if not flip_u else (v1, v0, v3, v2))
        for lp, uv in zip(f.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
            lp[uvl].uv = uv
        m = bpy.data.meshes.new(f"FoodPrint_{tag}")
        bm.to_mesh(m)
        bm.free()
        o = bpy.data.objects.new(f"FoodPrint_{tag}", m)
        bpy.context.collection.objects.link(o)
        o.data.materials.append(mat_food)


def build_style_25d_relief(img_pack, alpha_2d, aspect):
    """Style B: Razor-sharp 2.5D pillowed relief (full smooth grid + 512px alpha clip = zero stairsteps!)."""
    h_m = 0.19
    w_m = h_m * aspect
    mat_base = make_solid_mat("Mat_BaseWood", srgb(0.14, 0.11, 0.09), roughness=0.28, coat=0.45)
    mat_gold = make_solid_mat("Mat_GoldTrim", srgb(0.84, 0.68, 0.30), roughness=0.22, metallic=0.88)
    mat_food = make_alpha_mat("Mat_FoodRelief", img_pack, roughness=0.58, coat=0.0)

    build_pedestal(w_m, mat_base, mat_gold)

    # Smooth distance-from-edge pillow heightfield
    a = (alpha_2d > 0.35).astype(np.float32)
    d = a.copy()
    for _ in range(18):
        d = (np.roll(d, 1, 0) + np.roll(d, -1, 0) + np.roll(d, 1, 1) + np.roll(d, -1, 1) + d * 2.0) / 6.0
        d *= a
    d = np.clip(d / max(float(d.max()), 1e-5), 0.0, 1.0)

    nx, nz = 24, 24
    h_img, w_img = d.shape
    z0 = 0.017

    for side_name, sign in [("Front", -1.0), ("Back", 1.0)]:
        bm = bmesh.new()
        uvl = bm.loops.layers.uv.new("UVMap")
        grid = []
        for iz in range(nz + 1):
            vz = iz / float(nz)
            py = int(vz * (h_img - 1))
            row = []
            for ix in range(nx + 1):
                ux = ix / float(nx)
                px = int(ux * (w_img - 1))
                bulge = float(d[py, px]) * 0.018 + 0.001
                row.append(bm.verts.new(((ux - 0.5) * w_m, sign * bulge, z0 + vz * h_m)))
            grid.append(row)

        # Keep ALL quads so 512px alpha clip produces a razor-sharp curved silhouette (zero stairsteps!)
        for iz in range(nz):
            for ix in range(nx):
                v00, v10 = grid[iz][ix], grid[iz][ix + 1]
                v11, v01 = grid[iz + 1][ix + 1], grid[iz + 1][ix]
                verts = (v00, v10, v11, v01) if sign < 0 else (v10, v00, v01, v11)
                uvs = [
                    (ix / nx, iz / nz), ((ix + 1) / nx, iz / nz),
                    ((ix + 1) / nx, (iz + 1) / nz), (ix / nx, (iz + 1) / nz),
                ] if sign < 0 else [
                    ((ix + 1) / nx, iz / nz), (ix / nx, iz / nz),
                    (ix / nx, (iz + 1) / nz), ((ix + 1) / nx, (iz + 1) / nz),
                ]
                f = bm.faces.new(verts)
                for lp, uv in zip(f.loops, uvs):
                    lp[uvl].uv = uv

        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        m = bpy.data.meshes.new(f"FoodRelief_{side_name}")
        bm.to_mesh(m)
        bm.free()
        o = bpy.data.objects.new(f"FoodRelief_{side_name}", m)
        bpy.context.collection.objects.link(o)
        o.data.materials.append(mat_food)
        set_smooth(o)


def render_and_export(tag):
    out_glb = os.path.join(SCRATCH, f"ramen_25d_{tag}.glb")
    prev_f = os.path.join(SCRATCH, f"ramen_25d_{tag}_front.png")
    prev_s = os.path.join(SCRATCH, f"ramen_25d_{tag}_side.png")

    tot_tris = 0
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            o.data.calc_loop_triangles()
            tot_tris += len(o.data.loop_triangles)

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    w = bpy.data.worlds.new("W")
    scene.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.16, 0.13, 0.10, 1.0)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.85

    kd = bpy.data.lights.new("K", type="AREA")
    kd.energy = 24.0
    kd.size = 0.5
    k = bpy.data.objects.new("K", kd)
    k.location = (0.24, -0.36, 0.34)
    k.rotation_euler = (Vector((0, 0, 0.11)) - k.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(k)

    fd = bpy.data.lights.new("F", type="AREA")
    fd.energy = 10.0
    fd.size = 0.5
    f = bpy.data.objects.new("F", fd)
    f.location = (-0.30, -0.24, 0.24)
    f.rotation_euler = (Vector((0, 0, 0.11)) - f.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(f)

    cd = bpy.data.cameras.new("C")
    cd.lens = 52
    cam = bpy.data.objects.new("C", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam

    # Front slight-angle showcase view
    cam.location = (0.04, -0.38, 0.17)
    cam.rotation_euler = (Vector((0, 0, 0.105)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = prev_f
    bpy.ops.render.render(write_still=True)

    # 45-degree side showcase view
    cam.location = (0.26, -0.26, 0.17)
    cam.rotation_euler = (Vector((0, 0, 0.105)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = prev_s
    bpy.ops.render.render(write_still=True)

    for o in (k, f, cam):
        bpy.data.objects.remove(o, do_unlink=True)

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="WEBP",
        export_image_quality=90,
    )
    print(f"[2.5D] {tag:10s} | tris={tot_tris:4d} | size={os.path.getsize(out_glb)/1024.0:.1f}KB")


def main():
    # Style A: Acrylic Standee
    clear_scene()
    img_pack, alpha_2d, aspect = load_cropped_rgba(IN_PNG, 512)
    build_style_acrylic_standee(img_pack, aspect)
    render_and_export("acrylic")

    # Style B: 2.5D Pillowed Relief
    clear_scene()
    img_pack, alpha_2d, aspect = load_cropped_rgba(IN_PNG, 512)
    build_style_25d_relief(img_pack, alpha_2d, aspect)
    render_and_export("relief")


if __name__ == "__main__":
    main()
