"""
Food-Replica / Boutique Quality 3D Flower Shop Buckets Generator (A-6 -> food_flower.glb)
Uses full PBR Albedo + Petal Vein Normal Maps + Galvanized Zinc Roughness/Normal Maps.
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
    roughness_map_from_2d, make_replica_mat, set_smooth, build_lathe,
    render_studio_preview, export_godot_glb,
)

OUT_GLB = r"D:\godot-web-game\assets\models\food_flower.glb"
PREVIEW_PNG = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\scratch\preview_flower.png"

random.seed(106)
np.random.seed(106)


def make_petal_mat(name, base_srgb, tip_srgb, seed=181):
    """Botanical petal material with soft base->tip gradient & delicate vertical vein normal map."""
    size = 128
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size
    veins = 0.5 + 0.5 * np.sin(x * 2 * np.pi * 18.0 + fbm_2d(size, 6, 2, seed=seed) * 1.5)
    n_f = fbm_2d(size, 12, 3, seed=seed + 5)
    t = np.clip(y, 0.0, 1.0)
    r = np.clip(base_srgb[0] * (1 - t) + tip_srgb[0] * t + (veins - 0.5) * 0.04, 0, 1)
    g = np.clip(base_srgb[1] * (1 - t) + tip_srgb[1] * t + (veins - 0.5) * 0.04, 0, 1)
    b = np.clip(base_srgb[2] * (1 - t) + tip_srgb[2] * t + (veins - 0.5) * 0.04, 0, 1)
    return make_replica_mat(
        name,
        albedo_img=make_image_srgb(f"Tex_{name}", np.stack([r, g, b], axis=-1)),
        normal_img=normal_map_from_height(f"Nrm_{name}", veins * 0.7 + n_f * 0.3, strength=1.8),
        roughness=0.34, coat=0.22, coat_roughness=0.18, normal_strength=0.55,
    )


def make_zinc_mat(size=256):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size
    n_sp = fbm_2d(size, 14, 4, seed=191)
    ribs = np.exp(-((y - 0.35) / 0.024) ** 2) * 0.25 + np.exp(-((y - 0.68) / 0.024) ** 2) * 0.25
    v = np.clip(0.56 + (n_sp - 0.5) * 0.28 - ribs * 0.35, 0.22, 0.88)
    return make_replica_mat(
        "Mat_ZincBucket",
        albedo_img=make_image_srgb("Tex_ZincBucket", np.stack([v * 0.96, v * 0.98, v], axis=-1)),
        normal_img=normal_map_from_height("Nrm_ZincBucket", n_sp * 0.5 + ribs * 0.5, strength=2.4),
        rough_img=roughness_map_from_2d("Rgh_ZincBucket", 0.26 + n_sp * 0.22),
        metallic=0.84, coat=0.15, normal_strength=0.65,
    )


def add_tulip(bm_p, uv_p, bm_s, base_pos, tip_pos, scale=1.0):
    v0, v1 = Vector(base_pos), Vector(tip_pos)
    vec = v1 - v0
    rm = Vector((0, 0, 1)).rotation_difference(vec.normalized()).to_matrix()
    res = bmesh.ops.create_cone(bm_s, cap_ends=True, cap_tris=False, segments=6, radius1=0.0020*scale, radius2=0.0017*scale, depth=vec.length)
    mid = (v0 + v1) * 0.5
    for v in res["verts"]:
        v.co = rm @ v.co + mid

    for p_idx in range(6):
        whorl = p_idx // 3
        ang = (p_idx % 3) * (2.0 * math.pi / 3.0) + whorl * (math.pi / 3.0)
        r_off = 0.0045 * scale if whorl == 0 else 0.0062 * scale
        rp = Euler((0, 0, ang), "XYZ").to_matrix()
        lv, mv, rv = [], [], []
        for k in range(6):
            t = k / 5.0
            z = t * 0.029 * scale
            cr = r_off + math.sin(t * math.pi * 0.88) * 0.0088 * scale
            w = math.sin(t * math.pi) * 0.0098 * scale
            mv.append(bm_p.verts.new(v1 + rm @ (rp @ Vector((cr + 0.0018*scale, 0, z)))))
            lv.append(bm_p.verts.new(v1 + rm @ (rp @ Vector((cr, -w, z)))))
            rv.append(bm_p.verts.new(v1 + rm @ (rp @ Vector((cr, w, z)))))
        for k in range(5):
            t0, t1 = k / 5.0, (k + 1) / 5.0
            f1 = bm_p.faces.new((lv[k], lv[k+1], mv[k+1], mv[k]))
            for lp, uv in zip(f1.loops, ((0, t0), (0, t1), (0.5, t1), (0.5, t0))):
                lp[uv_p].uv = uv
            f2 = bm_p.faces.new((mv[k], mv[k+1], rv[k+1], rv[k]))
            for lp, uv in zip(f2.loops, ((0.5, t0), (0.5, t1), (1, t1), (1, t0))):
                lp[uv_p].uv = uv


def add_rose(bm_p, uv_p, bm_s, base_pos, tip_pos, scale=1.0):
    v0, v1 = Vector(base_pos), Vector(tip_pos)
    vec = v1 - v0
    rm = Vector((0, 0, 1)).rotation_difference(vec.normalized()).to_matrix()
    res = bmesh.ops.create_cone(bm_s, cap_ends=True, cap_tris=False, segments=6, radius1=0.0020*scale, radius2=0.0017*scale, depth=vec.length)
    mid = (v0 + v1) * 0.5
    for v in res["verts"]:
        v.co = rm @ v.co + mid

    for count, rb, hp, fl in [(4, 0.0045, 0.015, 0.15), (6, 0.0095, 0.018, 0.44), (7, 0.0145, 0.020, 0.75)]:
        for i in range(count):
            ang = 2.0 * math.pi * i / count + rb * 40.0
            rp = Euler((0, 0, ang), "XYZ").to_matrix()
            lv, mv, rv = [], [], []
            for k in range(5):
                t = k / 4.0
                z = t * hp * scale
                rad = (rb + fl * (t ** 1.4) * 0.012) * scale
                w = (0.004 + math.sin(t * math.pi * 0.85) * 0.008) * scale
                mv.append(bm_p.verts.new(v1 + rm @ (rp @ Vector((rad + 0.0015*scale, 0, z)))))
                lv.append(bm_p.verts.new(v1 + rm @ (rp @ Vector((rad, -w, z)))))
                rv.append(bm_p.verts.new(v1 + rm @ (rp @ Vector((rad, w, z)))))
            for k in range(4):
                t0, t1 = k / 4.0, (k + 1) / 4.0
                f1 = bm_p.faces.new((lv[k], lv[k+1], mv[k+1], mv[k]))
                for lp, uv in zip(f1.loops, ((0, t0), (0, t1), (0.5, t1), (0.5, t0))):
                    lp[uv_p].uv = uv
                f2 = bm_p.faces.new((mv[k], mv[k+1], rv[k+1], rv[k]))
                for lp, uv in zip(f2.loops, ((0.5, t0), (0.5, t1), (1, t1), (1, t0))):
                    lp[uv_p].uv = uv


def add_leaves(bm_l, center, radius, z_base, count=14):
    for i in range(count):
        ang = 2.0 * math.pi * i / count + random.uniform(-0.2, 0.2)
        rz = Euler((0, 0, ang), "XYZ").to_matrix()
        tilt = random.uniform(0.28, 0.65)
        length = random.uniform(0.068, 0.095)
        width = random.uniform(0.010, 0.015)
        lv, mv, rv = [], [], []
        for k in range(7):
            t = k / 6.0
            ro = radius * 0.65 + t * length * math.sin(tilt) + (t ** 2) * 0.014
            z = z_base + t * length * math.cos(tilt) - (t ** 2.2) * 0.012
            w = math.sin(t * math.pi * 0.92) * width * 0.5
            mv.append(bm_l.verts.new(Vector(center) + rz @ Vector((ro, 0, z + 0.0015))))
            lv.append(bm_l.verts.new(Vector(center) + rz @ Vector((ro, -w, z))))
            rv.append(bm_l.verts.new(Vector(center) + rz @ Vector((ro, w, z))))
        for k in range(6):
            bm_l.faces.new((lv[k], lv[k+1], mv[k+1], mv[k]))
            bm_l.faces.new((mv[k], mv[k+1], rv[k+1], rv[k]))


def finalize(bm, name, mat):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = bpy.data.meshes.new(name)
    bm.to_mesh(m)
    bm.free()
    o = bpy.data.objects.new(name, m)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(mat)
    set_smooth(o)


def main():
    clear_scene()
    mat_zinc = make_zinc_mat(256)
    mat_stem = make_replica_mat("Mat_Stem", color=srgb(0.14, 0.42, 0.10), roughness=0.34, coat=0.25)
    mat_pink = make_petal_mat("TulipPink", (0.76, 0.14, 0.36), (0.98, 0.44, 0.64), seed=193)
    mat_yellow = make_petal_mat("TulipYellow", (0.88, 0.62, 0.02), (0.99, 0.88, 0.18), seed=197)
    mat_orange = make_petal_mat("TulipOrange", (0.86, 0.22, 0.04), (0.99, 0.52, 0.10), seed=199)
    mat_crimson = make_petal_mat("RoseCrimson", (0.48, 0.02, 0.06), (0.84, 0.08, 0.15), seed=211)
    mat_blush = make_petal_mat("RoseBlush", (0.84, 0.44, 0.54), (0.98, 0.78, 0.84), seed=223)
    mat_white = make_replica_mat("Mat_BabysBreath", color=srgb(0.97, 0.97, 0.94), roughness=0.40, coat=0.15)

    b_left, b_mid, b_right = (-0.072, -0.022, 0.0), (0.0, 0.044, 0.0), (0.072, -0.022, 0.0)
    for name, loc, sc in [("Bucket_L", b_left, 1.0), ("Bucket_M", b_mid, 1.08), ("Bucket_R", b_right, 1.0)]:
        prof = [(0, 0.003*sc), (0.036*sc, 0.003*sc), (0.048*sc, 0.095*sc), (0.052*sc, 0.098*sc), (0.053*sc, 0.094*sc), (0.049*sc, 0.088*sc), (0.038*sc, 0), (0, 0)]
        build_lathe(name, prof, segs=40, mat=mat_zinc, location=loc)

    bm_s = bmesh.new()
    bms = {}
    for k in ("pink", "yellow", "orange", "crimson", "blush"):
        bm = bmesh.new()
        bms[k] = (bm, bm.loops.layers.uv.new("UVMap"))
    bm_w = bmesh.new()

    add_leaves(bm_s, b_left, 0.036, 0.068, 14)
    for i in range(11):
        ang = 2 * math.pi * i / 11 + random.uniform(-0.18, 0.18)
        r = 0.012 if i < 3 else random.uniform(0.028, 0.048)
        h = random.uniform(0.135, 0.168) if i < 3 else random.uniform(0.115, 0.148)
        bm_t, uv_t = bms["pink" if i % 2 == 0 else "yellow"]
        add_tulip(bm_t, uv_t, bm_s, (b_left[0]+r*0.35*math.cos(ang), b_left[1]+r*0.35*math.sin(ang), 0.060), (b_left[0]+r*math.cos(ang), b_left[1]+r*math.sin(ang), h), random.uniform(0.92, 1.12))

    add_leaves(bm_s, b_mid, 0.040, 0.078, 16)
    for i in range(9):
        ang = 2 * math.pi * i / 9 + random.uniform(-0.15, 0.15)
        r = 0.012 if i < 2 else random.uniform(0.026, 0.050)
        h = random.uniform(0.155, 0.182) if i < 2 else random.uniform(0.132, 0.162)
        bm_r, uv_r = bms["crimson" if i % 2 == 0 else "blush"]
        add_rose(bm_r, uv_r, bm_s, (b_mid[0]+r*0.35*math.cos(ang), b_mid[1]+r*0.35*math.sin(ang), 0.068), (b_mid[0]+r*math.cos(ang), b_mid[1]+r*math.sin(ang), h), random.uniform(0.95, 1.15))

    add_leaves(bm_s, b_right, 0.036, 0.068, 14)
    for i in range(8):
        ang = 2 * math.pi * i / 8 + random.uniform(-0.18, 0.18)
        r = 0.014 if i < 2 else random.uniform(0.026, 0.044)
        h = random.uniform(0.132, 0.160) if i < 2 else random.uniform(0.115, 0.142)
        bm_o, uv_o = bms["orange"]
        add_tulip(bm_o, uv_o, bm_s, (b_right[0]+r*0.35*math.cos(ang), b_right[1]+r*0.35*math.sin(ang), 0.060), (b_right[0]+r*math.cos(ang), b_right[1]+r*math.sin(ang), h), random.uniform(0.92, 1.08))

    for _ in range(90):
        ang, r, h = random.uniform(0, 6.28), random.uniform(0.010, 0.058), random.uniform(0.112, 0.172)
        res = bmesh.ops.create_icosphere(bm_w, subdivisions=1, radius=random.uniform(0.0026, 0.0042))
        for v in res["verts"]:
            v.co += Vector((b_right[0]+r*math.cos(ang), b_right[1]+r*math.sin(ang), h))

    finalize(bm_s, "FlowerStems", mat_stem)
    for k, mat in [("pink", mat_pink), ("yellow", mat_yellow), ("orange", mat_orange), ("crimson", mat_crimson), ("blush", mat_blush)]:
        finalize(bms[k][0], f"Flowers_{k}", mat)
    finalize(bm_w, "BabysBreath", mat_white)

    render_studio_preview(PREVIEW_PNG, (0.0, -0.40, 0.28), (0.0, 0.0, 0.088), lens=50)
    kb = export_godot_glb(OUT_GLB)
    print(f"[OK] Replica food_flower.glb | size={kb:.1f}KB")


if __name__ == "__main__":
    main()
