"""
Food-Replica (식품 샘플) Quality 3D Bungeoppang Generator (A-5 -> food_bungeoppang.glb)
Uses full PBR Albedo + Deep Waffle/Scale Normal Map + Roughness Map + Golden Oil Sheen.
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
    render_studio_preview, export_godot_glb,
)

OUT_GLB = r"D:\godot-web-game\assets\models\food_bungeoppang.glb"
PREVIEW_PNG = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\scratch\preview_bungeoppang.png"

random.seed(105)
np.random.seed(105)


def make_bungeoppang_mat(size=512):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / size
    n_crust = fbm_2d(size, base_freq=10, octaves=4, seed=171)
    n_pores = fbm_2d(size, base_freq=48, octaves=3, seed=173)
    pores = np.clip((0.35 - n_pores) * 3.0, 0.0, 1.0)

    # Scalloped fish scales (mid-body xx in 0.28..0.73)
    in_scales = np.clip((xx - 0.27) * 14.0, 0, 1) * np.clip((0.74 - xx) * 14.0, 0, 1)
    sx = xx * 13.5
    sy = yy * 8.0 + 0.5 * (np.floor(sx) % 2)
    fx = sx - np.floor(sx) - 0.5
    fy = sy - np.floor(sy) - 0.5
    sc_rad = np.sqrt(fx * fx + fy * fy)
    scale_dome = np.clip(1.0 - (sc_rad / 0.48) ** 2, 0.0, 1.0) * in_scales
    scale_groove = np.exp(-((sc_rad - 0.44) / 0.09) ** 2) * in_scales

    # Tail fan rays
    in_tail = np.clip((xx - 0.72) * 12.0, 0, 1)
    tail_rays = (0.5 + 0.5 * np.sin((yy - 0.5) * 44.0)) * in_tail

    # Eye ring at upper head (yy=0.38 -> upper 62% after flipud)
    eye_d = np.sqrt(((xx - 0.18) / 0.052) ** 2 + ((yy - 0.38) / 0.082) ** 2)
    eye_ring = np.exp(-((eye_d - 0.85) / 0.20) ** 2)
    eye_dome = np.clip(1.0 - (eye_d / 0.80) ** 2, 0.0, 1.0)

    # Gill groove
    gill_x = 0.27 + 0.05 * np.sin((yy - 0.5) * math.pi)
    gill_groove = np.exp(-((xx - gill_x) / 0.014) ** 2) * np.clip(1.0 - np.abs(yy - 0.5) * 2.3, 0, 1)

    # Rich toasted golden-amber crust (matching booth_s3.jpg!)
    edge_toast = np.clip(np.abs(yy - 0.5) * 2.0 - 0.46, 0.0, 1.0) * 0.75
    toast = np.clip(
        scale_groove * 0.72 + tail_rays * 0.45 + eye_ring * 0.70
        + gill_groove * 0.75 + edge_toast + (n_crust - 0.5) * 0.35,
        0.0, 0.95,
    )

    # Warm golden-yellow batter -> deep crispy caramelized amber-brown ridges
    r = np.clip(0.94 * (1 - toast * 0.48) + 0.48 * (toast * 0.48) - pores * 0.10, 0.15, 0.98)
    g = np.clip(0.68 * (1 - toast * 0.66) + 0.20 * (toast * 0.66) - pores * 0.10, 0.06, 0.82)
    b = np.clip(0.14 * (1 - toast * 0.78) + 0.02 * (toast * 0.78) - pores * 0.05, 0.01, 0.36)

    # Heightmap for crispy embossed waffle normal map
    height = np.clip(
        0.45 + 0.35 * scale_dome + 0.20 * tail_rays + 0.25 * eye_dome
        - 0.22 * scale_groove - 0.25 * gill_groove - 0.18 * pores + (n_crust - 0.5) * 0.14,
        0.0, 1.0,
    )
    # Brushed butter/oil gloss on raised golden domes, matte in toasted crevices
    rough = np.clip(0.34 + 0.26 * toast + 0.16 * pores - 0.10 * scale_dome, 0.20, 0.78)
    return make_replica_mat(
        "Mat_Bungeoppang",
        albedo_img=make_image_srgb("Tex_Bungeoppang", np.stack([r, g, b], axis=-1)),
        normal_img=normal_map_from_height("Nrm_Bungeoppang", height, strength=5.8),
        rough_img=roughness_map_from_2d("Rgh_Bungeoppang", rough),
        coat=0.28, coat_roughness=0.22, normal_strength=1.0,
    )


def build_bungeoppang(name, loc, rot_eul, mat_bung, seed=0):
    nu, nv, length = 44, 24, 0.125

    def profile(u):
        if u < 0.70:
            t = u / 0.70
            body = math.sin(t * math.pi) ** 0.72
            dorsal = 0.008 * math.exp(-((u - 0.42) / 0.14) ** 2)
            ventral = 0.005 * math.exp(-((u - 0.36) / 0.12) ** 2)
            return (0.031*body + dorsal + 0.003, -(0.027*body + ventral + 0.003), 0.0155*(math.sin(t*math.pi)**0.65) + 0.0025)
        t = (u - 0.70) / 0.30
        flare = 0.011 + 0.025 * (t ** 0.85)
        return (flare*(1 - 0.08*(t**3)), -flare*(0.92 - 0.08*(t**3)), 0.0055*(1 - 0.55*t) + 0.0018)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    rings = []
    for iu in range(nu + 1):
        u = iu / float(nu)
        x = (u - 0.5) * length
        zt, zb, th = profile(u)
        zc = 0.5 * (zt + zb)
        zh = max(0.002, 0.5 * (zt - zb))
        if iu == 0 or iu == nu:
            rings.append([bm.verts.new((x, 0, zc))])
        else:
            ring = []
            for iv in range(nv):
                ang = 2.0 * math.pi * iv / nv
                cz, sy = math.cos(ang), math.sin(ang)
                z, y = zc + zh * cz, th * sy
                vv = 0.5 + 0.5 * cz
                sm = abs(sy) ** 0.8
                relief = 0.0
                if 0.28 < u < 0.72:
                    sx = u * 13.5
                    syg = vv * 8.0 + 0.5 * (math.floor(sx) % 2)
                    fx, fy = sx - math.floor(sx) - 0.5, syg - math.floor(syg) - 0.5
                    d = math.sqrt(fx*fx + fy*fy)
                    relief = 0.0018 * max(0.0, 1.0 - (d / 0.48) ** 2) * sm
                elif u >= 0.72:
                    relief = 0.0012 * math.sin((vv - 0.5) * 44.0) * sm
                y += math.copysign(relief, sy) if abs(sy) > 0.05 else 0.0
                ring.append(bm.verts.new((x, y, z)))
            rings.append(ring)

    def v_uv(v):
        return (float(np.clip((v.co.x / length) + 0.5, 0, 1)), float(np.clip((v.co.z / 0.078) + 0.5, 0, 1)))

    for iu in range(nu):
        r0, r1 = rings[iu], rings[iu + 1]
        if len(r0) == 1:
            for iv in range(nv):
                ivn = (iv + 1) % nv
                f = bm.faces.new((r0[0], r1[ivn], r1[iv]))
                for lp in f.loops:
                    lp[uv_layer].uv = v_uv(lp.vert)
        elif len(r1) == 1:
            for iv in range(nv):
                ivn = (iv + 1) % nv
                f = bm.faces.new((r0[iv], r0[ivn], r1[0]))
                for lp in f.loops:
                    lp[uv_layer].uv = v_uv(lp.vert)
        else:
            for iv in range(nv):
                ivn = (iv + 1) % nv
                f = bm.faces.new((r0[iv], r0[ivn], r1[ivn], r1[iv]))
                for lp in f.loops:
                    lp[uv_layer].uv = v_uv(lp.vert)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = bpy.data.meshes.new(name)
    bm.to_mesh(m)
    bm.free()
    obj = bpy.data.objects.new(name, m)
    bpy.context.collection.objects.link(obj)
    add_organic_jitter(obj, amp=0.0005, freq=80.0, seed=seed)
    obj.location = loc
    obj.rotation_euler = rot_eul
    obj.data.materials.append(mat_bung)
    set_smooth(obj)
    return obj


def build_wire_rack(mat_chrome):
    bm = bmesh.new()
    w, d, rf, rw, zt = 0.24, 0.19, 0.0024, 0.0013, 0.012

    def rod(p0, p1, rad):
        v0, v1 = Vector(p0), Vector(p1)
        vec = v1 - v0
        L = vec.length
        if L < 1e-6:
            return
        res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=8, radius1=rad, radius2=rad, depth=L)
        rm = Vector((0, 0, 1)).rotation_difference(vec.normalized()).to_matrix()
        mid = (v0 + v1) * 0.5
        for v in res["verts"]:
            v.co = rm @ v.co + mid

    rod((-w/2, -d/2, zt), (w/2, -d/2, zt), rf)
    rod((-w/2, d/2, zt), (w/2, d/2, zt), rf)
    rod((-w/2, -d/2, zt), (-w/2, d/2, zt), rf)
    rod((w/2, -d/2, zt), (w/2, d/2, zt), rf)
    for sx in (-1, 1):
        for sy in (-1, 1):
            rod((sx*(w/2-0.01), sy*(d/2-0.01), 0), (sx*(w/2-0.01), sy*(d/2-0.01), zt), rf)
    for i in range(11):
        x = -w/2 + (i + 0.5) * (w / 11.0)
        rod((x, -d/2, zt), (x, d/2, zt), rw)
    for j in range(4):
        y = -d/2 + (j + 1) * (d / 5.0)
        rod((-w/2, y, zt-0.0015), (w/2, y, zt-0.0015), rw)

    m = bpy.data.meshes.new("WireRack")
    bm.to_mesh(m)
    bm.free()
    o = bpy.data.objects.new("WireRack", m)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(mat_chrome)
    set_smooth(o)


def main():
    clear_scene()
    mat_bung = make_bungeoppang_mat(512)
    mat_chrome = make_replica_mat("Mat_ChromeRack", color=srgb(0.82, 0.84, 0.86), roughness=0.16, metallic=0.95)
    build_wire_rack(mat_chrome)

    for idx, (loc, rot) in enumerate([
        ((-0.048, -0.042, 0.043), Euler((math.radians(-16), math.radians(4), math.radians(10)), "XYZ")),
        ((0.056, -0.022, 0.043), Euler((math.radians(-18), math.radians(-3), math.radians(14)), "XYZ")),
        ((-0.056, 0.036, 0.044), Euler((math.radians(-14), math.radians(5), math.radians(8)), "XYZ")),
        ((0.048, 0.052, 0.044), Euler((math.radians(-16), math.radians(-2), math.radians(12)), "XYZ")),
    ]):
        build_bungeoppang(f"Bungeoppang_{idx}", loc, rot, mat_bung, seed=idx + 1)

    render_studio_preview(PREVIEW_PNG, (0.0, -0.36, 0.25), (0.0, 0.0, 0.036), lens=52)
    kb = export_godot_glb(OUT_GLB)
    print(f"[OK] Replica food_bungeoppang.glb | size={kb:.1f}KB")


if __name__ == "__main__":
    main()
