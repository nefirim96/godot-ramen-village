"""
Food-Replica (식품 샘플) Quality 3D Cafe Set Generator (A-2 -> food_cafe.glb)
Uses full PBR Albedo + Tangent-Space Normal Map + Roughness Map + Clearcoat + Organic Sculpting.
"""

import math
import os
import random
import sys
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pbr_food_lib import (
    clear_scene, srgb, fbm_2d, make_image_srgb, normal_map_from_height,
    roughness_map_from_2d, make_replica_mat, set_smooth, add_organic_jitter,
    build_lathe, render_studio_preview, export_godot_glb,
)

OUT_GLB = r"D:\godot-web-game\assets\models\food_cafe.glb"
PREVIEW_PNG = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\scratch\preview_cafe.png"

random.seed(77)
np.random.seed(77)


def make_latte_mat(size=512):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / size
    cx = (xx - 0.5) * 2.0
    cy = -(yy - 0.5) * 2.0
    rad = np.sqrt(cx * cx + cy * cy)
    n_foam = fbm_2d(size, base_freq=24, octaves=4, seed=61)

    r = 0.52 - 0.16 * np.clip(rad, 0, 1) + (n_foam - 0.5) * 0.06
    g = 0.30 - 0.12 * np.clip(rad, 0, 1) + (n_foam - 0.5) * 0.05
    b = 0.14 - 0.06 * np.clip(rad, 0, 1) + (n_foam - 0.5) * 0.03

    hx, hy = cx / 0.52, (cy + 0.06) / 0.52
    outer = np.clip(-((hx * hx + hy * hy - 0.72) ** 3 - (hx * hx) * (hy ** 3)) * 3.8, 0, 1)
    hx2, hy2 = cx / 0.34, (cy + 0.04) / 0.34
    cut = np.clip(-((hx2 * hx2 + hy2 * hy2 - 0.72) ** 3 - (hx2 * hx2) * (hy2 ** 3)) * 4.5, 0, 1)
    hx3, hy3 = cx / 0.21, (cy + 0.02) / 0.21
    inner = np.clip(-((hx3 * hx3 + hy3 * hy3 - 0.72) ** 3 - (hx3 * hx3) * (hy3 ** 3)) * 5.0, 0, 1)
    foam = np.clip(outer - cut * 0.65 + inner * 0.90, 0, 1) * np.clip((0.86 - rad) * 6.0, 0, 1)

    r = np.clip(r * (1 - foam) + 0.96 * foam, 0.04, 0.98)
    g = np.clip(g * (1 - foam) + 0.91 * foam, 0.02, 0.95)
    b = np.clip(b * (1 - foam) + 0.82 * foam, 0.01, 0.88)

    rough = np.clip(0.14 + 0.18 * foam + (n_foam - 0.5) * 0.08, 0.08, 0.42)
    return make_replica_mat(
        "Mat_LatteArt",
        albedo_img=make_image_srgb("Tex_LatteArt", np.stack([r, g, b], axis=-1)),
        normal_img=normal_map_from_height("Nrm_LatteArt", n_foam * 0.6 + foam * 0.4, strength=1.5),
        rough_img=roughness_map_from_2d("Rgh_LatteArt", rough),
        coat=0.65, coat_roughness=0.08, normal_strength=0.45,
    )


def make_gelato_mat(size=256):
    n_sc = fbm_2d(size, base_freq=10, octaves=4, seed=67)
    specks = (np.random.rand(size, size) > 0.992).astype(np.float32)
    r = np.clip(0.96 + (n_sc - 0.5) * 0.06 - specks * 0.65, 0.1, 1.0)
    g = np.clip(0.93 + (n_sc - 0.5) * 0.06 - specks * 0.68, 0.1, 1.0)
    b = np.clip(0.84 + (n_sc - 0.5) * 0.06 - specks * 0.62, 0.1, 1.0)
    return make_replica_mat(
        "Mat_VanillaGelato",
        albedo_img=make_image_srgb("Tex_VanillaGelato", np.stack([r, g, b], axis=-1)),
        normal_img=normal_map_from_height("Nrm_VanillaGelato", n_sc, strength=3.6),
        roughness=0.28, coat=0.35, coat_roughness=0.14, normal_strength=0.80,
    )


def make_cookie_and_brownie_mats(size=256):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / size
    rad = np.sqrt((xx - 0.5) ** 2 + (yy - 0.5) ** 2) * 2.0
    n_cr = fbm_2d(size, base_freq=10, octaves=4, seed=71)
    crisp = np.clip((rad - 0.52) / 0.48, 0, 1)
    # Cracks where fBm dips low
    cracks = np.clip((0.36 - n_cr) * 3.5, 0, 1)

    r = np.clip(0.76 - 0.22 * crisp - 0.22 * cracks + (n_cr - 0.5) * 0.14, 0.12, 0.92)
    g = np.clip(0.50 - 0.22 * crisp - 0.18 * cracks + (n_cr - 0.5) * 0.10, 0.06, 0.78)
    b = np.clip(0.22 - 0.12 * crisp - 0.10 * cracks + (n_cr - 0.5) * 0.06, 0.03, 0.52)
    mat_c = make_replica_mat(
        "Mat_Cookie",
        albedo_img=make_image_srgb("Tex_Cookie", np.stack([r, g, b], axis=-1)),
        normal_img=normal_map_from_height("Nrm_Cookie", n_cr - cracks * 0.4, strength=5.0),
        roughness=0.58, coat=0.12, normal_strength=1.0,
    )

    n_br = fbm_2d(size, base_freq=14, octaves=4, seed=73)
    rb = np.clip(0.18 + (n_br - 0.5) * 0.08, 0.05, 0.35)
    gb = np.clip(0.085 + (n_br - 0.5) * 0.04, 0.02, 0.20)
    bb = np.clip(0.045 + (n_br - 0.5) * 0.02, 0.01, 0.12)
    mat_b = make_replica_mat(
        "Mat_Brownie",
        albedo_img=make_image_srgb("Tex_Brownie", np.stack([rb, gb, bb], axis=-1)),
        normal_img=normal_map_from_height("Nrm_Brownie", n_br, strength=4.0),
        roughness=0.34, coat=0.35, coat_roughness=0.14, normal_strength=0.85,
    )
    return mat_c, mat_b


def build_cup(prefix, loc, scale, mat_cer, mat_coffee, saucer_mat):
    cup_prof = [
        (0.000, 0.006*scale), (0.022*scale, 0.006*scale), (0.032*scale, 0.016*scale),
        (0.038*scale, 0.038*scale), (0.041*scale, 0.058*scale), (0.043*scale, 0.060*scale),
        (0.045*scale, 0.057*scale), (0.042*scale, 0.034*scale), (0.035*scale, 0.012*scale),
        (0.024*scale, 0.002*scale), (0.022*scale, 0.000), (0.000, 0.000),
    ]
    z_lift = 0.007 * scale
    cup_loc = (loc[0], loc[1], loc[2] + z_lift)
    build_lathe(f"{prefix}_Cup", cup_prof, segs=48, mat=mat_cer, location=cup_loc)

    c_data = bpy.data.curves.new(f"{prefix}_Handle", type="CURVE")
    c_data.dimensions = "3D"
    c_data.bevel_depth = 0.0040 * scale
    c_data.bevel_resolution = 4
    sp = c_data.splines.new("BEZIER")
    pts = [(0.040*scale, 0, 0.050*scale), (0.061*scale, 0, 0.048*scale), (0.061*scale, 0, 0.022*scale), (0.036*scale, 0, 0.018*scale)]
    sp.bezier_points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.bezier_points[i].co = Vector(p)
        sp.bezier_points[i].handle_left_type = "AUTO"
        sp.bezier_points[i].handle_right_type = "AUTO"
    ho = bpy.data.objects.new(f"{prefix}_Handle", c_data)
    bpy.context.collection.objects.link(ho)
    ho.location = cup_loc
    bpy.ops.object.select_all(action="DESELECT")
    ho.select_set(True)
    bpy.context.view_layer.objects.active = ho
    bpy.ops.object.convert(target="MESH")
    ho = bpy.context.active_object
    ho.data.materials.append(mat_cer)
    set_smooth(ho)

    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.0405*scale, depth=0.004*scale, location=(cup_loc[0], cup_loc[1], cup_loc[2]+0.051*scale))
    cf = bpy.context.active_object
    uv = cf.data.uv_layers.active
    for poly in cf.data.polygons:
        for li in poly.loop_indices:
            v = cf.data.vertices[cf.data.loops[li].vertex_index].co
            uv.data[li].uv = (0.5 + v.x / (0.082*scale), 0.5 + v.y / (0.082*scale))
    cf.data.materials.append(mat_coffee)
    set_smooth(cf)

    s_prof = [
        (0.000, 0.006*scale), (0.028*scale, 0.006*scale), (0.052*scale, 0.011*scale),
        (0.064*scale, 0.016*scale), (0.066*scale, 0.014*scale), (0.054*scale, 0.007*scale),
        (0.032*scale, 0.001*scale), (0.028*scale, 0.000), (0.000, 0.000),
    ]
    build_lathe(f"{prefix}_Saucer", s_prof, segs=48, mat=saucer_mat, location=loc)


def main():
    clear_scene()

    n_cer = fbm_2d(256, base_freq=18, octaves=3, seed=63)
    nrm_cer = normal_map_from_height("Nrm_Ceramic", n_cer, strength=0.6)
    mat_white = make_replica_mat("Mat_WhiteCer", color=srgb(0.95, 0.94, 0.91), normal_img=nrm_cer, roughness=0.14, coat=0.75, normal_strength=0.25)
    mat_slate = make_replica_mat("Mat_SlateCer", color=srgb(0.30, 0.42, 0.50), normal_img=nrm_cer, roughness=0.20, coat=0.60, normal_strength=0.30)
    mat_plate = make_replica_mat("Mat_WarmPlate", color=srgb(0.92, 0.89, 0.84), normal_img=nrm_cer, roughness=0.18, coat=0.55, normal_strength=0.25)
    mat_latte = make_latte_mat(512)
    mat_esp = make_replica_mat("Mat_Espresso", color=srgb(0.20, 0.09, 0.03), roughness=0.05, coat=0.92, coat_roughness=0.04)
    mat_gel = make_gelato_mat(256)
    mat_mint = make_replica_mat("Mat_Mint", color=srgb(0.13, 0.44, 0.14), normal_img=normal_map_from_height("Nrm_Mint", fbm_2d(128, 12, 3, seed=79), strength=2.0), roughness=0.26, coat=0.35, normal_strength=0.6)
    mat_cookie, mat_brownie = make_cookie_and_brownie_mats(256)
    mat_choco = make_replica_mat("Mat_DarkChoco", color=srgb(0.14, 0.06, 0.03), roughness=0.18, coat=0.65)

    # 1. Latte Mug & Saucer (back-right)
    build_cup("Latte", (0.072, 0.056, 0.0), 1.05, mat_white, mat_latte, mat_white)
    # 2. Demitasse Cup on Slate Saucer (front-left)
    build_cup("Demitasse", (-0.070, -0.060, 0.0), 0.78, mat_white, mat_latte, mat_slate)

    # 3. Affogato Gelato Bowl (back-left)
    loc = (-0.072, 0.052, 0.0)
    b_prof = [(0, 0.007), (0.028, 0.008), (0.046, 0.018), (0.056, 0.032), (0.059, 0.034), (0.061, 0.031), (0.050, 0.014), (0.032, 0.003), (0.028, 0), (0, 0)]
    build_lathe("Affogato_Bowl", b_prof, segs=48, mat=mat_white, location=loc)
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=0.047, depth=0.004, location=(loc[0], loc[1], loc[2]+0.020))
    p = bpy.context.active_object
    p.data.materials.append(mat_esp)
    set_smooth(p)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=20, radius=0.024, location=(loc[0], loc[1], loc[2]+0.032))
    sc = bpy.context.active_object
    for v in sc.data.vertices:
        if v.co.z < -0.008:
            ang = math.atan2(v.co.y, v.co.x)
            v.co.x *= 1.0 + 0.08 * math.sin(ang * 7.0)
            v.co.y *= 1.0 + 0.08 * math.sin(ang * 7.0)
        v.co.z *= 0.88
    add_organic_jitter(sc, amp=0.0010, freq=120.0, seed=5)
    sc.data.materials.append(mat_gel)
    set_smooth(sc)

    for idx, (rz, tilt) in enumerate([(0.35, 0.45), (2.45, 0.55)]):
        bm = bmesh.new()
        lv, mv, rv = [], [], []
        for k in range(9):
            t = k / 8.0
            x = t * 0.028
            w = math.sin(t * math.pi) * 0.0095 * (1 - 0.2 * t)
            za = math.sin(t * math.pi) * 0.005
            mv.append(bm.verts.new((x, 0, za - 0.0012)))
            lv.append(bm.verts.new((x, -w, za)))
            rv.append(bm.verts.new((x, w, za)))
        for k in range(8):
            bm.faces.new((mv[k], mv[k+1], rv[k+1], rv[k]))
            bm.faces.new((lv[k], lv[k+1], mv[k+1], mv[k]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        m = bpy.data.meshes.new(f"Mint_{idx}")
        bm.to_mesh(m)
        bm.free()
        lf = bpy.data.objects.new(f"Mint_{idx}", m)
        bpy.context.collection.objects.link(lf)
        lf.location = (loc[0], loc[1], loc[2]+0.052)
        lf.rotation_euler = Euler((0, -tilt, rz), "XYZ")
        lf.data.materials.append(mat_mint)
        set_smooth(lf)

    # 4. Artisan Cookie & Brownie Plate (front-right)
    pl = (0.068, -0.062, 0.0)
    p_prof = [(0, 0.005), (0.036, 0.005), (0.050, 0.010), (0.052, 0.008), (0.038, 0.002), (0.034, 0), (0, 0)]
    build_lathe("Pastry_Plate", p_prof, segs=44, mat=mat_plate, location=pl)

    cl = (pl[0]-0.015, pl[1]-0.006, pl[2]+0.011)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1.0, location=cl)
    ck = bpy.context.active_object
    uv = ck.data.uv_layers.active
    for v in ck.data.vertices:
        ang = math.atan2(v.co.y, v.co.x)
        wb = 1.0 + 0.05 * math.sin(ang * 5.0) + 0.03 * math.cos(ang * 9.0)
        v.co = Vector((v.co.x * 0.024 * wb, v.co.y * 0.024 * wb, v.co.z * 0.0068))
    add_organic_jitter(ck, amp=0.0010, freq=140.0, seed=9)
    for poly in ck.data.polygons:
        for li in poly.loop_indices:
            v = ck.data.vertices[ck.data.loops[li].vertex_index].co
            uv.data[li].uv = (0.5 + v.x / 0.052, 0.5 + v.y / 0.052)
    ck.data.materials.append(mat_cookie)
    set_smooth(ck)

    for cx, cy in [(-0.009, 0.007), (0.006, 0.009), (0.012, -0.004), (-0.003, -0.009), (-0.013, -0.005), (0.002, 0.001), (0.009, 0.002), (-0.006, 0.012), (0.003, -0.012)]:
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.0032, location=(cl[0]+cx, cl[1]+cy, cl[2]+0.0055))
        ch = bpy.context.active_object
        ch.scale = (1.1, 0.9, 0.65)
        ch.data.materials.append(mat_choco)
        set_smooth(ch)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(pl[0]+0.020, pl[1]+0.008, pl[2]+0.016))
    br = bpy.context.active_object
    br.scale = (0.028, 0.028, 0.018)
    br.rotation_euler = Euler((0, 0, 0.32), "XYZ")
    bpy.ops.object.transform_apply(scale=True)
    bev = br.modifiers.new("Bevel", type="BEVEL")
    bev.width = 0.0025
    bev.segments = 3
    bpy.ops.object.modifier_apply(modifier=bev.name)
    add_organic_jitter(br, amp=0.0006, freq=120.0, seed=14)
    br.data.materials.append(mat_brownie)
    set_smooth(br)

    render_studio_preview(PREVIEW_PNG, (0.0, -0.34, 0.30), (0.0, 0.0, 0.032), lens=52)
    kb = export_godot_glb(OUT_GLB)
    print(f"[OK] Replica food_cafe.glb | size={kb:.1f}KB")


if __name__ == "__main__":
    main()
