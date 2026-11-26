"""
Food-Replica (식품 샘플) Quality 3D Ramen Generator (A-1 -> food_ramen.glb)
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

OUT_GLB = r"D:\godot-web-game\assets\models\food_ramen.glb"
PREVIEW_PNG = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\scratch\preview_ramen.png"

random.seed(42)
np.random.seed(42)


def make_bowl_mats(size=512):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size
    n_coarse = fbm_2d(size, base_freq=8, octaves=4, seed=11)
    n_fine = fbm_2d(size, base_freq=32, octaves=3, seed=17)
    # Subtle pottery wheel horizontal throwing rings + vertical kiln glaze drips
    wheel = 0.5 + 0.5 * np.sin(y * 2 * np.pi * 28.0 + n_coarse * 2.5)
    drips = 0.5 + 0.5 * np.sin(x * 2 * np.pi * 16.0 + n_coarse * 4.0)
    rim_band = np.exp(-((y - 0.88) / 0.12) ** 2) * 0.42
    specks = (np.random.rand(size, size) > 0.965).astype(np.float32) * 0.25

    r = np.clip(0.07 + 0.14 * drips + rim_band * 0.72 + n_fine * 0.08 + specks, 0.02, 0.55)
    g = np.clip(0.06 + 0.10 * drips + rim_band * 0.54 + n_fine * 0.06 + specks * 0.8, 0.02, 0.44)
    b = np.clip(0.055 + 0.06 * drips + rim_band * 0.34 + n_fine * 0.05 + specks * 0.5, 0.02, 0.32)

    height = np.clip(0.4 * wheel + 0.35 * n_fine + 0.25 * drips, 0.0, 1.0)
    rough = np.clip(0.18 + 0.22 * rim_band + 0.14 * n_fine, 0.12, 0.55)
    return make_replica_mat(
        "Mat_RamenBowl",
        albedo_img=make_image_srgb("Tex_RamenBowl", np.stack([r, g, b], axis=-1)),
        normal_img=normal_map_from_height("Nrm_RamenBowl", height, strength=2.6),
        rough_img=roughness_map_from_2d("Rgh_RamenBowl", rough),
        coat=0.55, coat_roughness=0.10, normal_strength=0.75,
    )


def make_broth_mat(size=512):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / size
    cx, cy = xx - 0.5, yy - 0.5
    rad = np.sqrt(cx * cx + cy * cy) * 2.0
    n_swirl = fbm_2d(size, base_freq=6, octaves=4, seed=21)
    n_micro = fbm_2d(size, base_freq=28, octaves=3, seed=27)

    # Deep glossy spicy red-brown broth
    r = 0.52 - 0.15 * np.clip(rad, 0, 1) + 0.16 * n_swirl
    g = 0.12 - 0.05 * np.clip(rad, 0, 1) + 0.08 * n_swirl
    b = 0.025 + 0.02 * n_swirl
    oil_h = n_micro * 0.35

    # 130 glistening golden-red chili oil globules with raised meniscus height
    for _ in range(130):
        ox, oy = random.uniform(0.10, 0.90), random.uniform(0.10, 0.90)
        if (ox - 0.5) ** 2 + (oy - 0.5) ** 2 > 0.22:
            continue
        orad = random.uniform(0.006, 0.024)
        d = np.sqrt((xx - ox) ** 2 + (yy - oy) ** 2)
        mask = np.clip(1.0 - (d / orad) ** 2, 0.0, 1.0)
        r = r * (1 - mask * 0.65) + 0.94 * (mask * 0.65)
        g = g * (1 - mask * 0.65) + 0.30 * (mask * 0.65)
        b = b * (1 - mask * 0.65) + 0.03 * (mask * 0.65)
        oil_h = np.maximum(oil_h, mask * 0.85)

    flakes = (np.random.rand(size, size) > 0.988).astype(np.float32)
    r = np.clip(r + flakes * 0.22, 0.02, 0.98)
    g = np.clip(g - flakes * 0.08, 0.01, 0.55)
    b = np.clip(b, 0.01, 0.20)
    rough = np.clip(0.10 - oil_h * 0.06, 0.04, 0.16)
    return make_replica_mat(
        "Mat_RamenBroth",
        albedo_img=make_image_srgb("Tex_RamenBroth", np.stack([r, g, b], axis=-1)),
        normal_img=normal_map_from_height("Nrm_RamenBroth", oil_h, strength=1.8),
        rough_img=roughness_map_from_2d("Rgh_RamenBroth", rough),
        coat=0.92, coat_roughness=0.04, normal_strength=0.55,
    )


def make_chashu_mat(size=512):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size
    n_org = fbm_2d(size, base_freq=6, octaves=4, seed=31)
    n_fib = fbm_2d(size, base_freq=24, octaves=3, seed=37)
    ly = y + (n_org - 0.5) * 0.16

    # Marbled pork belly fat layers
    fat = np.clip(
        np.exp(-((ly - 0.30) / 0.075) ** 2)
        + np.exp(-((ly - 0.66) / 0.060) ** 2) * 0.85
        + np.clip(n_org - 0.62, 0, 1) * 1.1,
        0.0, 1.0,
    )
    # Rich soy-braised pork lean
    r = 0.44 + 0.14 * n_fib
    g = 0.20 + 0.08 * n_fib
    b = 0.12 + 0.05 * n_fib

    # Warm translucent-looking braised fat marbling
    r = r * (1 - fat) + 0.84 * fat
    g = g * (1 - fat) + 0.68 * fat
    b = b * (1 - fat) + 0.50 * fat

    # Deep torched/seared caramelized edge & grill marks
    edge_d = np.minimum(np.minimum(y, 1.0 - y), np.minimum(x, 1.0 - x) * 1.3)
    char = np.clip(1.0 - edge_d / 0.16, 0.0, 1.0) ** 1.4
    sear = np.clip(n_org - 0.52, 0, 1) * 1.4 * np.clip(1.0 - edge_d / 0.34, 0, 1)
    burn = np.clip(char * 0.85 + sear, 0.0, 0.94)

    r = np.clip(r * (1 - burn) + 0.12 * burn, 0.03, 0.95)
    g = np.clip(g * (1 - burn) + 0.05 * burn, 0.02, 0.82)
    b = np.clip(b * (1 - burn) + 0.025 * burn, 0.01, 0.68)

    height = np.clip(0.55 * n_fib + 0.25 * fat + 0.20 * burn, 0.0, 1.0)
    rough = np.clip(0.38 - 0.22 * fat + 0.12 * burn, 0.12, 0.55)
    return make_replica_mat(
        "Mat_Chashu",
        albedo_img=make_image_srgb("Tex_Chashu", np.stack([r, g, b], axis=-1)),
        normal_img=normal_map_from_height("Nrm_Chashu", height, strength=4.2),
        rough_img=roughness_map_from_2d("Rgh_Chashu", rough),
        coat=0.65, coat_roughness=0.10, normal_strength=0.90,
    )


def make_egg_mats(size=256):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / size
    d = np.sqrt((xx - 0.5) ** 2 + (yy - 0.5) ** 2) * 2.0
    n_f = fbm_2d(size, base_freq=16, octaves=3, seed=41)

    # Marinated soy-sauce ajitama egg white
    rim = np.clip((d - 0.72) / 0.28, 0.0, 1.0)
    rw = np.clip(0.95 - 0.18 * rim + (n_f - 0.5) * 0.04, 0.1, 1.0)
    gw = np.clip(0.92 - 0.30 * rim + (n_f - 0.5) * 0.04, 0.1, 1.0)
    bw = np.clip(0.86 - 0.42 * rim + (n_f - 0.5) * 0.04, 0.1, 1.0)
    specks = ((np.random.rand(size, size) > 0.990) & (d > 0.45) & (d < 0.88)).astype(np.float32)
    rw = np.clip(rw - specks * 0.20, 0, 1)
    gw = np.clip(gw - specks * 0.68, 0, 1)
    bw = np.clip(bw - specks * 0.74, 0, 1)
    mat_w = make_replica_mat(
        "Mat_EggWhite",
        albedo_img=make_image_srgb("Tex_EggWhite", np.stack([rw, gw, bw], axis=-1)),
        normal_img=normal_map_from_height("Nrm_EggWhite", n_f, strength=0.9),
        roughness=0.18, coat=0.55, coat_roughness=0.08, normal_strength=0.35,
    )

    # Deep glossy jammy orange-amber soft-boiled yolk
    core = np.clip(1.0 - d, 0.0, 1.0)
    ry = np.clip(0.98 - 0.04 * core + (n_f - 0.5) * 0.05, 0.1, 1.0)
    gy = np.clip(0.64 - 0.24 * (core ** 1.15) + (n_f - 0.5) * 0.04, 0.05, 0.95)
    by = np.clip(0.06 - 0.04 * core, 0.01, 0.30)
    mat_y = make_replica_mat(
        "Mat_EggYolk",
        albedo_img=make_image_srgb("Tex_EggYolk", np.stack([ry, gy, by], axis=-1)),
        normal_img=normal_map_from_height("Nrm_EggYolk", n_f, strength=1.2),
        roughness=0.07, coat=0.92, coat_roughness=0.04, normal_strength=0.40,
    )
    return mat_w, mat_y


def make_noodle_and_scallion_mats(size=256):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size
    n_f = fbm_2d(size, base_freq=16, octaves=3, seed=51)
    # Broth-coated golden wavy noodles
    rn = np.clip(0.92 + (n_f - 0.5) * 0.12, 0.2, 1.0)
    gn = np.clip(0.68 + (n_f - 0.5) * 0.14, 0.15, 0.92)
    bn = np.clip(0.28 + (n_f - 0.5) * 0.10, 0.05, 0.60)
    mat_n = make_replica_mat(
        "Mat_RamenNoodle",
        albedo_img=make_image_srgb("Tex_Noodle", np.stack([rn, gn, bn], axis=-1)),
        normal_img=normal_map_from_height("Nrm_Noodle", n_f, strength=1.8),
        roughness=0.16, coat=0.65, coat_roughness=0.08, normal_strength=0.55,
    )

    # Fresh veined crisp green onion (vibrant green outer -> pale crisp white-green inner)
    veins = 0.5 + 0.5 * np.sin(x * 2 * np.pi * 28.0)
    grad = np.clip(y, 0.0, 1.0)
    rs = np.clip(0.68 * (1 - grad) + 0.14 * grad + (veins - 0.5) * 0.06, 0.04, 0.95)
    gs = np.clip(0.86 * (1 - grad) + 0.48 * grad + (veins - 0.5) * 0.08, 0.12, 0.98)
    bs = np.clip(0.42 * (1 - grad) + 0.07 * grad + (veins - 0.5) * 0.04, 0.02, 0.78)
    mat_sc_b = make_replica_mat(
        "Mat_ScallionBright",
        albedo_img=make_image_srgb("Tex_Scallion", np.stack([rs, gs, bs], axis=-1)),
        normal_img=normal_map_from_height("Nrm_Scallion", veins * 0.7 + n_f * 0.3, strength=2.2),
        roughness=0.22, coat=0.45, coat_roughness=0.12, normal_strength=0.65,
    )
    mat_sc_d = make_replica_mat("Mat_ScallionDeep", color=srgb(0.11, 0.32, 0.06), roughness=0.28, coat=0.35)
    mat_ses = make_replica_mat("Mat_Sesame", color=srgb(0.92, 0.76, 0.42), roughness=0.36, coat=0.15)
    return mat_n, mat_sc_b, mat_sc_d, mat_ses


def main():
    clear_scene()

    mat_bowl = make_bowl_mats(512)
    mat_broth = make_broth_mat(512)
    mat_chashu = make_chashu_mat(512)
    mat_egg_w, mat_egg_y = make_egg_mats(256)
    mat_noodle, mat_sc_b, mat_sc_d, mat_ses = make_noodle_and_scallion_mats(256)

    # 1. Hand-thrown ceramic bowl
    bowl_prof = [
        (0.000, 0.012), (0.036, 0.013), (0.056, 0.022), (0.076, 0.040),
        (0.095, 0.064), (0.108, 0.084), (0.111, 0.089), (0.116, 0.090),
        (0.119, 0.086), (0.114, 0.074), (0.101, 0.052), (0.082, 0.029),
        (0.056, 0.013), (0.052, 0.009), (0.050, 0.000), (0.044, 0.000),
        (0.042, 0.006), (0.000, 0.006),
    ]
    bowl = build_lathe("RamenBowl", bowl_prof, segs=64, mat=mat_bowl)
    add_organic_jitter(bowl, amp=0.0005, freq=26.0, seed=1)

    # 2. Glossy spicy broth
    bpy.ops.mesh.primitive_cylinder_add(vertices=56, radius=0.0975, depth=0.008, location=(0, 0, 0.065))
    broth = bpy.context.active_object
    broth.name = "RamenBroth"
    uv = broth.data.uv_layers.active
    for poly in broth.data.polygons:
        for li in poly.loop_indices:
            v = broth.data.vertices[broth.data.loops[li].vertex_index].co
            uv.data[li].uv = (0.5 + v.x / 0.20, 0.5 + v.y / 0.20)
    broth.data.materials.append(mat_broth)
    set_smooth(broth)

    # 3. 48 silky NURBS wavy noodles
    c_data = bpy.data.curves.new("RamenNoodlesCurve", type="CURVE")
    c_data.dimensions = "3D"
    c_data.bevel_depth = 0.0021
    c_data.bevel_resolution = 1
    c_data.resolution_u = 3
    for i in range(48):
        sp = c_data.splines.new("NURBS")
        if i < 26:
            base_ang = random.uniform(-math.pi * 0.72, -math.pi * 0.24)
            base_r = random.uniform(0.032, 0.085)
            arc_len = random.uniform(0.35, 0.76)
            z_base = random.uniform(0.0688, 0.0725)
        else:
            base_ang = random.uniform(0, 2 * math.pi)
            base_r = random.uniform(0.048, 0.086)
            arc_len = random.uniform(0.30, 0.65)
            z_base = random.uniform(0.0678, 0.0715)
        n_pts = 16
        wf = random.uniform(3.0, 4.8)
        ph = random.uniform(0, 6.28)
        sp.points.add(n_pts - 1)
        for k in range(n_pts):
            t = k / float(n_pts - 1)
            a = base_ang + (t - 0.5) * arc_len
            r = min(0.090, max(0.015, base_r + math.sin(t * math.pi * wf + ph) * 0.0055))
            z = z_base + math.sin(t * math.pi) * 0.0036 - 0.0018
            sp.points[k].co = (r * math.cos(a), r * math.sin(a), z, 1.0)
        sp.use_endpoint_u = True
        sp.order_u = 4
    n_obj = bpy.data.objects.new("RamenNoodles", c_data)
    bpy.context.collection.objects.link(n_obj)
    bpy.ops.object.select_all(action="DESELECT")
    n_obj.select_set(True)
    bpy.context.view_layer.objects.active = n_obj
    bpy.ops.object.convert(target="MESH")
    n_obj = bpy.context.active_object
    n_obj.data.materials.append(mat_noodle)
    set_smooth(n_obj)

    # 4. 3 organic thick seared chashu slices (left)
    for idx, (px, py, pz, rx, ry, rz, sc) in enumerate([
        (-0.062, -0.004, 0.078, 0.34, 0.38, 0.42, (0.032, 0.018, 0.0050)),
        (-0.052, -0.028, 0.077, 0.38, 0.30, 0.68, (0.034, 0.019, 0.0052)),
        (-0.036, -0.048, 0.076, 0.42, 0.22, 0.95, (0.032, 0.018, 0.0050)),
    ]):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=28, ring_count=14, radius=1.0)
        ch = bpy.context.active_object
        ch.name = f"Chashu_{idx}"
        uv = ch.data.uv_layers.active
        for v in ch.data.vertices:
            vx, vy, vz = v.co.x, v.co.y, v.co.z
            vy_c = vy + 0.18 * (vx * vx - 0.3)
            vz_c = vz * 0.85 + 0.14 * math.sin(vx * 2.8 + idx)
            v.co = Vector((vx * sc[0], vy_c * sc[1], vz_c * sc[2]))
        add_organic_jitter(ch, amp=0.0009, freq=95.0, seed=10 + idx)
        for poly in ch.data.polygons:
            for li in poly.loop_indices:
                v = ch.data.vertices[ch.data.loops[li].vertex_index].co
                uv.data[li].uv = (min(1, max(0, 0.5 + v.x / (sc[0] * 2.1))), min(1, max(0, 0.5 + v.y / (sc[1] * 2.1))))
        ch.location = (px, py, pz)
        ch.rotation_euler = Euler((rx, ry, rz), "XYZ")
        ch.data.materials.append(mat_chashu)
        set_smooth(ch)

    # 5. 2 glossy soft-boiled eggs (right)
    for idx, (px, py, pz, rx, ry, rz) in enumerate([
        (0.036, -0.044, 0.074, 0.22, -0.20, -0.35),
        (0.062, -0.018, 0.076, 0.28, -0.32, -0.58),
    ]):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=28, ring_count=16, radius=1.0)
        ew = bpy.context.active_object
        uv = ew.data.uv_layers.active
        for v in ew.data.vertices:
            vx, vy, vz = v.co.x, v.co.y, v.co.z
            if vz > 0.0:
                vz = 0.05 * vz
            taper = 1.0 - 0.14 * max(0.0, vy)
            v.co = Vector((vx * 0.020 * taper, vy * 0.026, vz * 0.017))
        for poly in ew.data.polygons:
            for li in poly.loop_indices:
                v = ew.data.vertices[ew.data.loops[li].vertex_index].co
                uv.data[li].uv = (0.5 + v.x / 0.044, 0.5 + v.y / 0.056)
        ew.location = (px, py, pz)
        ew.rotation_euler = Euler((rx, ry, rz), "XYZ")
        ew.data.materials.append(mat_egg_w)
        set_smooth(ew)

        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.0)
        ey = bpy.context.active_object
        yuv = ey.data.uv_layers.active
        for v in ey.data.vertices:
            v.co = Vector((v.co.x * 0.0125, v.co.y * 0.0145, v.co.z * 0.0045))
        for poly in ey.data.polygons:
            for li in poly.loop_indices:
                v = ey.data.vertices[ey.data.loops[li].vertex_index].co
                yuv.data[li].uv = (0.5 + v.x / 0.027, 0.5 + v.y / 0.031)
        rm = Euler((rx, ry, rz), "XYZ").to_matrix()
        ey.location = Vector((px, py, pz)) + rm @ Vector((0.0, -0.002, 0.0018))
        ey.rotation_euler = Euler((rx, ry, rz), "XYZ")
        ey.data.materials.append(mat_egg_y)
        set_smooth(ey)

    # 6. Tall green onion ring & julienne mountain + sesame
    cx, cy, bz, mh, br = -0.002, 0.012, 0.070, 0.076, 0.054
    bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=12, radius=1.0)
    core = bpy.context.active_object
    for v in core.data.vertices:
        z01 = max(0.0, (v.co.z + 1.0) * 0.5)
        rs = br * 0.64 * (1.0 - 0.72 * (z01 ** 1.25))
        v.co = Vector((v.co.x * rs, v.co.y * rs, z01 * mh * 0.70))
    core.location = (cx, cy, bz - 0.004)
    core.data.materials.append(mat_sc_d)
    set_smooth(core)

    bm_b, bm_d = bmesh.new(), bmesh.new()
    uv_b, uv_d = bm_b.loops.layers.uv.new("UVMap"), bm_d.loops.layers.uv.new("UVMap")

    def add_ring(bm, uvl, pos, rot_e, ro, th, h, segs=10):
        ri = max(ro * 0.58, ro - th)
        rm = rot_e.to_matrix()
        to, bo, ti, bi = [], [], [], []
        for s in range(segs):
            a = 2 * math.pi * s / segs
            ca, sa = math.cos(a), math.sin(a)
            to.append(bm.verts.new(pos + rm @ Vector((ro * ca, ro * 1.12 * sa, h * 0.5))))
            bo.append(bm.verts.new(pos + rm @ Vector((ro * ca, ro * 1.12 * sa, -h * 0.5))))
            ti.append(bm.verts.new(pos + rm @ Vector((ri * ca, ri * 1.12 * sa, h * 0.5))))
            bi.append(bm.verts.new(pos + rm @ Vector((ri * ca, ri * 1.12 * sa, -h * 0.5))))
        for s in range(segs):
            sn = (s + 1) % segs
            u0, u1 = s / segs, (s + 1) / segs
            for verts, vs in [
                ((bo[s], bo[sn], to[sn], to[s]), (0.88, 0.88, 0.88, 0.88)),
                ((ti[s], ti[sn], bi[sn], bi[s]), (0.14, 0.14, 0.14, 0.14)),
                ((to[s], to[sn], ti[sn], ti[s]), (0.78, 0.78, 0.12, 0.12)),
                ((bi[s], bi[sn], bo[sn], bo[s]), (0.12, 0.12, 0.78, 0.78)),
            ]:
                f = bm.faces.new(verts)
                for lp, u, vv in zip(f.loops, (u0, u1, u1, u0), vs):
                    lp[uvl].uv = (u, vv)

    def add_strip(bm, uvl, pos, rot_e, length, width, arch):
        rm = rot_e.to_matrix()
        lv, rv = [], []
        for k in range(6):
            t = k / 5.0
            lx = (t - 0.5) * length
            lz = math.sin(t * math.pi) * arch
            lw = width * 0.5 * (1.0 - 0.35 * abs(t - 0.5) * 2.0)
            lv.append(bm.verts.new(pos + rm @ Vector((lx, -lw, lz))))
            rv.append(bm.verts.new(pos + rm @ Vector((lx, lw, lz))))
        for k in range(5):
            f = bm.faces.new((lv[k], lv[k + 1], rv[k + 1], rv[k]))
            vc = random.uniform(0.25, 0.92)
            for lp in f.loops:
                lp[uvl].uv = (k / 5.0, vc)

    for i in range(190):
        hf = random.random() ** 0.85
        rs = br * (1.0 - 0.78 * (hf ** 1.15)) * random.uniform(0.84, 1.08)
        ang = random.uniform(0, 6.28)
        pos = Vector((cx + rs * math.cos(ang), cy + rs * math.sin(ang), bz + hf * mh))
        re = Euler((random.uniform(-1.3, 1.3), random.uniform(-1.3, 1.3), random.uniform(0, 6.28)), "XYZ")
        if i % 3 == 0:
            add_ring(bm_d, uv_d, pos, re, random.uniform(0.0045, 0.0105), random.uniform(0.0014, 0.0024), random.uniform(0.0022, 0.0042))
        else:
            add_ring(bm_b, uv_b, pos, re, random.uniform(0.0045, 0.0105), random.uniform(0.0014, 0.0024), random.uniform(0.0022, 0.0042))

    for i in range(135):
        hf = random.random() ** 0.9
        rs = br * (1.0 - 0.76 * (hf ** 1.1)) * random.uniform(0.82, 1.08)
        ang = random.uniform(0, 6.28)
        pos = Vector((cx + rs * math.cos(ang), cy + rs * math.sin(ang), bz + hf * mh))
        re = Euler((random.uniform(-1.2, 1.2), random.uniform(-1.2, 1.2), random.uniform(0, 6.28)), "XYZ")
        if i % 2 == 0:
            add_strip(bm_b, uv_b, pos, re, random.uniform(0.018, 0.036), random.uniform(0.0018, 0.0032), random.uniform(0.004, 0.011))
        else:
            add_strip(bm_d, uv_d, pos, re, random.uniform(0.018, 0.036), random.uniform(0.0018, 0.0032), random.uniform(0.004, 0.011))

    for bm, name, mat in [(bm_b, "ScallionBright", mat_sc_b), (bm_d, "ScallionDeep", mat_sc_d)]:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        m = bpy.data.meshes.new(name)
        bm.to_mesh(m)
        bm.free()
        o = bpy.data.objects.new(name, m)
        bpy.context.collection.objects.link(o)
        o.data.materials.append(mat)
        set_smooth(o)

    bm_ses = bmesh.new()
    for _ in range(100):
        hf = random.uniform(0.18, 1.0)
        rs = br * (1.0 - 0.78 * (hf ** 1.15)) * random.uniform(0.95, 1.12)
        ang = random.uniform(0, 6.28)
        pos = Vector((cx + rs * math.cos(ang), cy + rs * math.sin(ang), bz + hf * mh + 0.004))
        res = bmesh.ops.create_icosphere(bm_ses, subdivisions=1, radius=0.0014)
        rm = Euler((random.uniform(0, 6.28), random.uniform(0, 6.28), random.uniform(0, 6.28)), "XYZ").to_matrix()
        for v in res["verts"]:
            v.co = rm @ Vector((v.co.x * 1.45, v.co.y * 0.85, v.co.z * 0.55)) + pos
    ms = bpy.data.meshes.new("SesameSeeds")
    bm_ses.to_mesh(ms)
    bm_ses.free()
    os_o = bpy.data.objects.new("SesameSeeds", ms)
    bpy.context.collection.objects.link(os_o)
    os_o.data.materials.append(mat_ses)
    set_smooth(os_o)

    render_studio_preview(PREVIEW_PNG, (0.0, -0.31, 0.27), (0.0, 0.0, 0.068), lens=55)
    kb = export_godot_glb(OUT_GLB)
    print(f"[OK] Replica food_ramen.glb | size={kb:.1f}KB")


if __name__ == "__main__":
    main()
