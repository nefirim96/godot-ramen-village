"""
Food-Replica (식품 샘플) Quality 3D Tteokbokki Pan Generator (A-4 -> food_tteokbokki.glb)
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

OUT_GLB = r"D:\godot-web-game\assets\models\food_tteokbokki.glb"
PREVIEW_PNG = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\scratch\preview_tteokbokki.png"

random.seed(104)
np.random.seed(104)


def make_tteokbokki_mats():
    n_st = fbm_2d(256, 20, 3, seed=141)
    mat_steel = make_replica_mat(
        "Mat_PanSteel", color=srgb(0.68, 0.70, 0.72),
        normal_img=normal_map_from_height("Nrm_PanSteel", n_st, strength=1.1),
        rough_img=roughness_map_from_2d("Rgh_PanSteel", 0.22 + n_st * 0.14),
        metallic=0.90, coat=0.25, normal_strength=0.40,
    )
    mat_red = make_replica_mat("Mat_RedHandle", color=srgb(0.58, 0.06, 0.04), roughness=0.14, coat=0.85)

    # Thick glossy spicy gochujang sauce with chili oil & pepper flake micro-bump
    n_sw = fbm_2d(512, 8, 4, seed=143)
    n_fl = fbm_2d(512, 32, 3, seed=149)
    flk = (np.random.rand(512, 512) > 0.980).astype(np.float32)
    sr = np.clip(0.62 + (n_sw - 0.5) * 0.26 + flk * 0.22, 0.08, 0.96)
    sg = np.clip(0.08 + (n_sw - 0.5) * 0.08 - flk * 0.04, 0.01, 0.42)
    sb = np.clip(0.02 + (n_sw - 0.5) * 0.03, 0.01, 0.16)
    mat_sauce = make_replica_mat(
        "Mat_GochujangSauce",
        albedo_img=make_image_srgb("Tex_TteokSauce", np.stack([sr, sg, sb], axis=-1)),
        normal_img=normal_map_from_height("Nrm_TteokSauce", n_sw * 0.5 + n_fl * 0.5 + flk * 0.35, strength=2.6),
        rough_img=roughness_map_from_2d("Rgh_TteokSauce", 0.06 + n_fl * 0.06),
        coat=0.95, coat_roughness=0.04, normal_strength=0.70,
    )

    # Glossy red-glazed chewy rice cakes
    n_tk = fbm_2d(256, 12, 4, seed=151)
    flk2 = (np.random.rand(256, 256) > 0.982).astype(np.float32)
    tr = np.clip(0.82 + (n_tk - 0.5) * 0.16 - flk2 * 0.14, 0.15, 0.96)
    tg = np.clip(0.13 + (n_tk - 0.5) * 0.08 - flk2 * 0.08, 0.02, 0.42)
    tb = np.clip(0.025 + (n_tk - 0.5) * 0.03, 0.01, 0.15)
    mat_tteok = make_replica_mat(
        "Mat_RiceCake",
        albedo_img=make_image_srgb("Tex_RiceCake", np.stack([tr, tg, tb], axis=-1)),
        normal_img=normal_map_from_height("Nrm_RiceCake", n_tk + flk2 * 0.25, strength=2.2),
        rough_img=roughness_map_from_2d("Rgh_RiceCake", 0.09 + n_tk * 0.08),
        coat=0.90, coat_roughness=0.05, normal_strength=0.60,
    )

    # Spongy sauced fishcake (eomuk) with rich porous normal map
    n_eo = fbm_2d(256, 18, 4, seed=157)
    er = np.clip(0.80 + (n_eo - 0.5) * 0.18, 0.2, 0.95)
    eg = np.clip(0.24 + (n_eo - 0.5) * 0.14, 0.05, 0.58)
    eb = np.clip(0.05 + (n_eo - 0.5) * 0.05, 0.01, 0.20)
    mat_eomuk = make_replica_mat(
        "Mat_FishCake",
        albedo_img=make_image_srgb("Tex_FishCake", np.stack([er, eg, eb], axis=-1)),
        normal_img=normal_map_from_height("Nrm_FishCake", n_eo, strength=4.2),
        rough_img=roughness_map_from_2d("Rgh_FishCake", 0.14 + n_eo * 0.16),
        coat=0.80, coat_roughness=0.08, normal_strength=0.85,
    )

    n_yk = fbm_2d(256, 22, 4, seed=163)
    yr = np.clip(0.97 + (n_yk - 0.5) * 0.08, 0.5, 1.0)
    yg = np.clip(0.76 + (n_yk - 0.5) * 0.12, 0.35, 0.95)
    yb = np.clip(0.07 + (n_yk - 0.5) * 0.04, 0.02, 0.28)
    mat_egg_w = make_replica_mat("Mat_EggWhite", color=srgb(0.95, 0.91, 0.84), roughness=0.20, coat=0.50)
    mat_egg_y = make_replica_mat(
        "Mat_EggYolk",
        albedo_img=make_image_srgb("Tex_HardYolk", np.stack([yr, yg, yb], axis=-1)),
        normal_img=normal_map_from_height("Nrm_HardYolk", n_yk, strength=3.2),
        roughness=0.55, coat=0.10, normal_strength=0.75,
    )
    mat_sc = make_replica_mat("Mat_ScallionRing", color=srgb(0.18, 0.52, 0.10), roughness=0.22, coat=0.45)
    mat_ses = make_replica_mat("Mat_Sesame", color=srgb(0.94, 0.82, 0.50), roughness=0.35, coat=0.15)
    return mat_steel, mat_red, mat_sauce, mat_tteok, mat_eomuk, mat_egg_w, mat_egg_y, mat_sc, mat_ses


def main():
    clear_scene()
    mat_steel, mat_red, mat_sauce, mat_tteok, mat_eomuk, mat_egg_w, mat_egg_y, mat_sc, mat_ses = make_tteokbokki_mats()

    # Pan + red handles
    pan_prof = [(0, 0.004), (0.088, 0.004), (0.104, 0.016), (0.114, 0.044), (0.118, 0.046), (0.120, 0.043), (0.109, 0.014), (0.090, 0), (0, 0)]
    build_lathe("TteokbokkiPan", pan_prof, segs=64, mat=mat_steel)

    for side in (-1, 1):
        c_data = bpy.data.curves.new(f"RedHandle_{side}", type="CURVE")
        c_data.dimensions = "3D"
        c_data.bevel_depth = 0.0048
        c_data.bevel_resolution = 4
        sp = c_data.splines.new("BEZIER")
        pts = [(side*0.112, -0.026, 0.034), (side*0.146, -0.018, 0.042), (side*0.146, 0.018, 0.042), (side*0.112, 0.026, 0.034)]
        sp.bezier_points.add(len(pts)-1)
        for i, p in enumerate(pts):
            sp.bezier_points[i].co = Vector(p)
            sp.bezier_points[i].handle_left_type = "AUTO"
            sp.bezier_points[i].handle_right_type = "AUTO"
        ho = bpy.data.objects.new(f"RedHandle_{side}", c_data)
        bpy.context.collection.objects.link(ho)
        bpy.ops.object.select_all(action="DESELECT")
        ho.select_set(True)
        bpy.context.view_layer.objects.active = ho
        bpy.ops.object.convert(target="MESH")
        ho = bpy.context.active_object
        ho.data.materials.append(mat_red)
        set_smooth(ho)

    # Sauce pool
    bpy.ops.mesh.primitive_cylinder_add(vertices=52, radius=0.105, depth=0.008, location=(0, 0, 0.024))
    sc = bpy.context.active_object
    uv = sc.data.uv_layers.active
    for poly in sc.data.polygons:
        for li in poly.loop_indices:
            v = sc.data.vertices[sc.data.loops[li].vertex_index].co
            uv.data[li].uv = (0.5 + v.x / 0.21, 0.5 + v.y / 0.21)
    sc.data.materials.append(mat_sauce)
    set_smooth(sc)

    # 13 slightly bent organic plump rice cakes
    for idx, (dx, dy, dz, rz) in enumerate([
        (-0.072, -0.025, 0.030, 0.55), (-0.048, -0.048, 0.031, -0.45), (-0.015, -0.068, 0.029, 0.15),
        (-0.068, 0.028, 0.030, 0.90), (-0.044, 0.002, 0.032, 0.30), (-0.014, 0.006, 0.035, 0.72),
        (0.012, -0.056, 0.030, -0.35), (-0.010, 0.048, 0.031, 0.10), (0.028, 0.052, 0.030, -0.25),
        (-0.045, 0.052, 0.030, 0.40), (-0.030, -0.026, 0.033, -0.60), (0.018, 0.022, 0.032, 0.50),
        (-0.082, -0.002, 0.029, 1.25),
    ]):
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.0095, depth=0.052, location=(dx, dy, dz))
        tk = bpy.context.active_object
        tk.rotation_euler = Euler((math.radians(84 + random.uniform(-8, 8)), 0, rz), "XYZ")
        bev = tk.modifiers.new("Bevel", type="BEVEL")
        bev.width = 0.0032
        bev.segments = 3
        bpy.ops.object.modifier_apply(modifier=bev.name)
        add_organic_jitter(tk, amp=0.0007, freq=110.0, seed=idx + 3)
        tk.data.materials.append(mat_tteok)
        set_smooth(tk)

    # 6 rippled organic fishcakes (eomuk)
    for idx, (dx, dy, dz, rz) in enumerate([
        (0.002, -0.022, 0.034, 0.45), (0.038, -0.042, 0.033, -0.75),
        (-0.074, -0.005, 0.033, 0.95), (-0.026, 0.046, 0.034, -0.25),
        (0.036, 0.036, 0.033, 0.65), (0.026, 0.006, 0.034, -0.40),
    ]):
        bpy.ops.mesh.primitive_cylinder_add(vertices=3, radius=0.024, depth=0.0055, location=(dx, dy, dz))
        eo = bpy.context.active_object
        eo.scale = (1.15, 0.85, 1.0)
        eo.rotation_euler = Euler((0.14, -0.10, rz), "XYZ")
        bpy.ops.object.transform_apply(scale=True)
        bev = eo.modifiers.new("Bevel", type="BEVEL")
        bev.width = 0.0018
        bev.segments = 2
        bpy.ops.object.modifier_apply(modifier=bev.name)
        add_organic_jitter(eo, amp=0.0010, freq=95.0, seed=idx + 40)
        eo.data.materials.append(mat_eomuk)
        set_smooth(eo)

    # 2 hard-boiled egg halves on right
    for px, py, pz, rx, ry, rz in [(0.068, -0.016, 0.034, 0.16, -0.14, -0.25), (0.074, 0.024, 0.035, 0.18, -0.18, -0.45)]:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=26, ring_count=14, radius=1.0)
        ew = bpy.context.active_object
        for v in ew.data.vertices:
            vz = v.co.z * 0.06 if v.co.z > 0 else v.co.z
            v.co = Vector((v.co.x * 0.022, v.co.y * 0.027, vz * 0.018))
        ew.location = (px, py, pz)
        ew.rotation_euler = Euler((rx, ry, rz), "XYZ")
        ew.data.materials.append(mat_egg_w)
        set_smooth(ew)

        bpy.ops.mesh.primitive_uv_sphere_add(segments=22, ring_count=12, radius=1.0)
        ey = bpy.context.active_object
        for v in ey.data.vertices:
            v.co = Vector((v.co.x * 0.0135, v.co.y * 0.0155, v.co.z * 0.0038))
        rm = Euler((rx, ry, rz), "XYZ").to_matrix()
        ey.location = Vector((px, py, pz)) + rm @ Vector((0, -0.002, 0.0018))
        ey.rotation_euler = Euler((rx, ry, rz), "XYZ")
        ey.data.materials.append(mat_egg_y)
        set_smooth(ey)

    # Crisp green scallion rings + sesame
    bm_sc = bmesh.new()
    for _ in range(38):
        px, py, pz = random.uniform(-0.052, 0.038), random.uniform(-0.032, 0.042), 0.038 + random.uniform(0, 0.007)
        ro = random.uniform(0.0042, 0.0068)
        ri, h = ro * 0.58, 0.0032
        rm = Euler((random.uniform(-0.5, 0.5), random.uniform(-0.5, 0.5), random.uniform(0, 6.28)), "XYZ").to_matrix()
        to, bo, ti, bi = [], [], [], []
        for s in range(10):
            a = 2 * math.pi * s / 10
            ca, sa = math.cos(a), math.sin(a)
            to.append(bm_sc.verts.new(Vector((px, py, pz)) + rm @ Vector((ro*ca, ro*sa, h*0.5))))
            bo.append(bm_sc.verts.new(Vector((px, py, pz)) + rm @ Vector((ro*ca, ro*sa, -h*0.5))))
            ti.append(bm_sc.verts.new(Vector((px, py, pz)) + rm @ Vector((ri*ca, ri*sa, h*0.5))))
            bi.append(bm_sc.verts.new(Vector((px, py, pz)) + rm @ Vector((ri*ca, ri*sa, -h*0.5))))
        for s in range(10):
            sn = (s + 1) % 10
            bm_sc.faces.new((bo[s], bo[sn], to[sn], to[s]))
            bm_sc.faces.new((ti[s], ti[sn], bi[sn], bi[s]))
            bm_sc.faces.new((to[s], to[sn], ti[sn], ti[s]))
            bm_sc.faces.new((bi[s], bi[sn], bo[sn], bo[s]))
    bmesh.ops.recalc_face_normals(bm_sc, faces=bm_sc.faces)
    m = bpy.data.meshes.new("TteokScallions")
    bm_sc.to_mesh(m)
    bm_sc.free()
    o = bpy.data.objects.new("TteokScallions", m)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(mat_sc)
    set_smooth(o)

    bm_ses = bmesh.new()
    for _ in range(75):
        px, py, pz = random.uniform(-0.048, 0.045), random.uniform(-0.040, 0.042), 0.040 + random.uniform(0, 0.005)
        res = bmesh.ops.create_icosphere(bm_ses, subdivisions=1, radius=0.0013)
        for v in res["verts"]:
            v.co = Vector((v.co.x*1.4, v.co.y*0.8, v.co.z*0.5)) + Vector((px, py, pz))
    ms = bpy.data.meshes.new("TteokSesame")
    bm_ses.to_mesh(ms)
    bm_ses.free()
    oso = bpy.data.objects.new("TteokSesame", ms)
    bpy.context.collection.objects.link(oso)
    oso.data.materials.append(mat_ses)
    set_smooth(oso)

    render_studio_preview(PREVIEW_PNG, (0.0, -0.34, 0.30), (0.0, 0.0, 0.025), lens=52)
    kb = export_godot_glb(OUT_GLB)
    print(f"[OK] Replica food_tteokbokki.glb | size={kb:.1f}KB")


if __name__ == "__main__":
    main()
