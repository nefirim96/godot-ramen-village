"""
Finish Hunyuan3D 2.1 sculpted ramen mesh -> Ultra-clean, lightweight (~280KB, ~6,500 tris)
photorealistic ramen inside a sleek smooth dark ceramic bowl!
"""

import math
import os
import bpy
import bmesh
import numpy as np
from mathutils import Vector

IN_GLB = r"D:\ComfyUI\ComfyUI_windows_portable\ComfyUI\output\3d\hy3d_ramen_v2_00001_.glb"
REF_IMG = r"D:\ComfyUI\ComfyUI_windows_portable\ComfyUI\input\ref3d_food_ramen.png"
OUT_GLB = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\scratch\hy3d_ramen_final.glb"
PREV_FRONT = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\scratch\hy3d_ramen_front.png"
PREV_SIDE = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\scratch\hy3d_ramen_side.png"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def srgb(r, g, b, a=1.0):
    return (r ** 2.2, g ** 2.2, b ** 2.2, a)


def build_clean_bowl(mat_bowl):
    """Sleek smooth 48-seg dark Japanese ceramic bowl wrapping cleanly around the food interior."""
    prof = [
        (0.000, 0.010), (0.044, 0.012), (0.072, 0.030), (0.096, 0.056),
        (0.105, 0.076), (0.107, 0.083), (0.114, 0.085), (0.119, 0.081),
        (0.112, 0.062), (0.094, 0.036), (0.070, 0.016), (0.052, 0.007),
        (0.050, 0.000), (0.044, 0.000), (0.042, 0.005), (0.000, 0.005),
    ]
    segs = 48
    bm = bmesh.new()
    rings = []
    for rv, zv in prof:
        if rv < 1e-5:
            rings.append([bm.verts.new((0, 0, zv))])
        else:
            rings.append([bm.verts.new((rv * math.cos(2*math.pi*s/segs), rv * math.sin(2*math.pi*s/segs), zv)) for s in range(segs)])
    for i in range(len(prof) - 1):
        r0, r1 = rings[i], rings[i + 1]
        if len(r0) == 1:
            for s in range(segs):
                bm.faces.new((r0[0], r1[(s+1)%segs], r1[s]))
        elif len(r1) == 1:
            for s in range(segs):
                bm.faces.new((r0[s], r0[(s+1)%segs], r1[0]))
        else:
            for s in range(segs):
                bm.faces.new((r0[s], r0[(s+1)%segs], r1[(s+1)%segs], r1[s]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = bpy.data.meshes.new("CleanCeramicBowl")
    bm.to_mesh(m)
    bm.free()
    o = bpy.data.objects.new("CleanCeramicBowl", m)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(mat_bowl)
    o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
    o.data.update()
    return o


def main():
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=IN_GLB)
    obj = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    obj.name = "HunyuanRamenFood"

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    for o in list(bpy.context.scene.objects):
        if o != obj:
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Normalize to 0.23m bowl width, bottom at Z=0, lift food +0.014m inside clean ceramic bowl
    bb = [Vector(c) for c in obj.bound_box]
    mn = Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
    mx = Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
    cx, cy = 0.5 * (mn.x + mx.x), 0.5 * (mn.y + mx.y)
    sc = 0.228 / max(mx.x - mn.x, mx.y - mn.y, 1e-6)
    obj.location = Vector((-cx * sc, -cy * sc, -mn.z * sc + 0.012))
    obj.scale = Vector((sc, sc, sc))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # 1. Clear corrupted imported split normals + Voxel Remesh (watertight clean manifold, zero spiky stars!)
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
    rm = obj.modifiers.new("VoxelRemesh", type="REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = 0.0028
    rm.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rm.name)

    # Delete outer/bottom bowl faces (keep sculpted food interior r <= 0.103 and z >= 0.056)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    to_del = []
    for f in bm.faces:
        c = f.calc_center_median()
        r_xy = math.sqrt(c.x * c.x + c.y * c.y)
        if r_xy > 0.103 or c.z < 0.054:
            to_del.append(f)
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()

    # 2. Gentle smooth + Decimate cleanly to ~5,500 tris (~220 KB GLB!)
    sm = obj.modifiers.new("Smooth", type="SMOOTH")
    sm.factor = 0.5
    sm.iterations = 2
    bpy.ops.object.modifier_apply(modifier=sm.name)

    obj.data.calc_loop_triangles()
    cur_tris = len(obj.data.loop_triangles)
    target_tris = 5500
    if cur_tris > target_tris:
        dm = obj.modifiers.new("Decimate", type="DECIMATE")
        dm.decimate_type = "COLLAPSE"
        dm.ratio = max(0.005, target_tris / float(cur_tris))
        dm.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dm.name)

    mesh = obj.data
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()

    # Load ref3d_food_ramen.png, crop tightly to the ramen interior (inset slightly to exclude bowl rim!)
    img_raw = bpy.data.images.load(REF_IMG)
    w, h = img_raw.size[0], img_raw.size[1]
    buf = np.empty(w * h * 4, dtype=np.float32)
    img_raw.pixels.foreach_get(buf)
    arr = buf.reshape((h, w, 4))  # bottom-up
    non_white = (arr[..., 0] < 0.94) | (arr[..., 1] < 0.94) | (arr[..., 2] < 0.94)
    ys, xs = np.where(non_white)
    # Inset by 6% horizontally and 8% at bottom so we map pure food (zero white BG or outer rim)
    x0 = int(xs.min() + (xs.max() - xs.min()) * 0.06)
    x1 = int(xs.max() - (xs.max() - xs.min()) * 0.06)
    y0 = int(ys.min() + (ys.max() - ys.min()) * 0.14)
    y1 = int(ys.max() - (ys.max() - ys.min()) * 0.02)

    yy = np.linspace(y0, y1, 512).astype(np.int32)
    xx = np.linspace(x0, x1, 512).astype(np.int32)
    cropped = arr[np.ix_(yy, xx)].copy()
    cropped[..., :3] = np.power(np.clip(cropped[..., :3], 0.0, 1.0), 2.2)
    cropped[..., 3] = 1.0
    img_pack = bpy.data.images.new("Tex_Hy3DRamen", width=512, height=512, alpha=False)
    img_pack.pixels.foreach_set(cropped.ravel())
    img_pack.pack()

    # Materials (keep food roughness matte-satin 0.58 & coat=0 so photo's own natural highlights shine without white plastic glare!)
    mat_food = bpy.data.materials.new("Mat_Hy3DFood")
    mat_food.use_nodes = True
    nt = mat_food.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.58
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.25
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = 0.0
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img_pack
    tex.extension = "EXTEND"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    mat_bowl = bpy.data.materials.new("Mat_CeramicBowl")
    mat_bowl.use_nodes = True
    bsdf_b = mat_bowl.node_tree.nodes.get("Principled BSDF")
    bsdf_b.inputs["Base Color"].default_value = srgb(0.11, 0.085, 0.07)
    bsdf_b.inputs["Roughness"].default_value = 0.24
    if "Coat Weight" in bsdf_b.inputs:
        bsdf_b.inputs["Coat Weight"].default_value = 0.50

    mesh.materials.clear()
    mesh.materials.append(mat_food)

    # Project UVs from front-34° elevation directly onto the sculpted 3D food interior
    elev = math.radians(34.0)
    ce, se = math.cos(elev), math.sin(elev)
    proj_x = [v.co.x for v in mesh.vertices]
    proj_y = [v.co.y * se + v.co.z * ce for v in mesh.vertices]
    px0, px1 = min(proj_x), max(proj_x)
    py0, py1 = min(proj_y), max(proj_y)

    uv_layer = mesh.uv_layers.new(name="UVMap") if not mesh.uv_layers else mesh.uv_layers.active
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            v = mesh.vertices[mesh.loops[li].vertex_index].co
            u = (v.x - px0) / max(px1 - px0, 1e-6)
            vv = ((v.y * se + v.z * ce) - py0) / max(py1 - py0, 1e-6)
            uv_layer.data[li].uv = (float(np.clip(u, 0.01, 0.99)), float(np.clip(vv, 0.01, 0.99)))

    # Add sleek smooth ceramic bowl around the sculpted food!
    build_clean_bowl(mat_bowl)

    # Count total tris
    tot_tris = 0
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            o.data.calc_loop_triangles()
            tot_tris += len(o.data.loop_triangles)

    # Render Front & Side 3/4 Previews
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    world = bpy.data.worlds.new("W")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.14, 0.11, 0.09, 1.0)
        bg.inputs["Strength"].default_value = 0.85

    kd = bpy.data.lights.new("K", type="AREA")
    kd.energy = 24.0
    kd.size = 0.45
    k = bpy.data.objects.new("K", kd)
    k.location = (0.26, -0.34, 0.44)
    k.rotation_euler = (Vector((0, 0, 0.06)) - k.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(k)

    fd = bpy.data.lights.new("F", type="AREA")
    fd.energy = 10.0
    fd.size = 0.55
    f = bpy.data.objects.new("F", fd)
    f.location = (-0.34, -0.22, 0.32)
    f.rotation_euler = (Vector((0, 0, 0.06)) - f.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(f)

    cd = bpy.data.cameras.new("C")
    cd.lens = 54
    cam = bpy.data.objects.new("C", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam

    cam.location = (0.0, -0.31, 0.25)
    cam.rotation_euler = (Vector((0, 0, 0.062)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = PREV_FRONT
    bpy.ops.render.render(write_still=True)

    cam.location = (0.23, -0.23, 0.21)
    cam.rotation_euler = (Vector((0, 0, 0.062)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = PREV_SIDE
    bpy.ops.render.render(write_still=True)

    for o in (k, f, cam):
        bpy.data.objects.remove(o, do_unlink=True)

    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="WEBP",
        export_image_quality=88,
    )
    kb = os.path.getsize(OUT_GLB) / 1024.0
    print(f"[OK] hy3d_ramen_final.glb | total_tris={tot_tris} | size={kb:.1f}KB")


if __name__ == "__main__":
    main()
