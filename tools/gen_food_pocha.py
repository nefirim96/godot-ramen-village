"""
Food-Replica (식품 샘플) Quality 3D Pocha Set Generator (A-3 -> food_pocha.glb)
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

OUT_GLB = r"D:\godot-web-game\assets\models\food_pocha.glb"
PREVIEW_PNG = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\scratch\preview_pocha.png"

random.seed(103)
np.random.seed(103)


def make_spicy_glaze_mat(name, size=256, dark=False, seed=101):
    n_sw = fbm_2d(size, base_freq=8, octaves=4, seed=seed)
    n_fl = fbm_2d(size, base_freq=32, octaves=3, seed=seed + 7)
    flakes = (np.random.rand(size, size) > 0.980).astype(np.float32)
    br = 0.56 if dark else 0.72
    bg = 0.09 if dark else 0.11
    bb = 0.02 if dark else 0.025
    r = np.clip(br + (n_sw - 0.5) * 0.22 + flakes * 0.20, 0.04, 0.96)
    g = np.clip(bg + (n_sw - 0.5) * 0.08 - flakes * 0.05, 0.01, 0.45)
    b = np.clip(bb + (n_sw - 0.5) * 0.03, 0.01, 0.18)
    rough = np.clip(0.08 + n_fl * 0.07, 0.04, 0.18)
    return make_replica_mat(
        name,
        albedo_img=make_image_srgb(f"Tex_{name}", np.stack([r, g, b], axis=-1)),
        normal_img=normal_map_from_height(f"Nrm_{name}", n_sw * 0.5 + n_fl * 0.5 + flakes * 0.3, strength=2.4),
        rough_img=roughness_map_from_2d(f"Rgh_{name}", rough),
        coat=0.92, coat_roughness=0.04, normal_strength=0.65,
    )


def make_pocha_mats():
    # Brushed hammered aluminum yang-eun gold pot
    n_met = fbm_2d(256, base_freq=18, octaves=4, seed=111)
    mat_pot = make_replica_mat(
        "Mat_YangeunGold", color=srgb(0.84, 0.64, 0.22),
        normal_img=normal_map_from_height("Nrm_Yangeun", n_met, strength=1.4),
        rough_img=roughness_map_from_2d("Rgh_Yangeun", 0.20 + n_met * 0.18),
        metallic=0.90, coat=0.25, normal_strength=0.45,
    )
    mat_steel = make_replica_mat(
        "Mat_SteelCup", color=srgb(0.76, 0.78, 0.80),
        normal_img=normal_map_from_height("Nrm_Steel", n_met, strength=0.8),
        roughness=0.22, metallic=0.92, normal_strength=0.30,
    )

    # Woven straw trivet with deep braid Normal Map
    yy, xx = np.mgrid[0:256, 0:256].astype(np.float32) / 256.0
    cx, cy = xx - 0.5, yy - 0.5
    rad = np.sqrt(cx * cx + cy * cy) * 2.0
    ang = np.arctan2(cy, cx)
    braid = 0.5 + 0.5 * np.sin(rad * 42.0 + np.sin(ang * 24.0) * 1.4)
    n_st = fbm_2d(256, 20, 3, seed=113)
    tr_rgb = np.stack([
        np.clip(0.56 + 0.22 * braid + (n_st - 0.5) * 0.12, 0.15, 0.90),
        np.clip(0.40 + 0.18 * braid + (n_st - 0.5) * 0.10, 0.10, 0.76),
        np.clip(0.18 + 0.10 * braid + (n_st - 0.5) * 0.06, 0.05, 0.48),
    ], axis=-1)
    mat_trivet = make_replica_mat(
        "Mat_StrawTrivet",
        albedo_img=make_image_srgb("Tex_StrawTrivet", tr_rgb),
        normal_img=normal_map_from_height("Nrm_StrawTrivet", braid * 0.7 + n_st * 0.3, strength=4.5),
        roughness=0.76, coat=0.0, normal_strength=0.95,
    )

    # Classic blue-rimmed white enamel plate
    y, x = np.mgrid[0:256, 0:256].astype(np.float32) / 256.0
    band = np.exp(-((y - 0.52) / 0.042) ** 2)
    pl_rgb = np.stack([
        np.clip(0.95 * (1 - band) + 0.14 * band, 0, 1),
        np.clip(0.94 * (1 - band) + 0.26 * band, 0, 1),
        np.clip(0.91 * (1 - band) + 0.58 * band, 0, 1),
    ], axis=-1)
    mat_plate = make_replica_mat("Mat_BlueRimPlate", albedo_img=make_image_srgb("Tex_BlueRimPlate", pl_rgb), roughness=0.14, coat=0.72)

    mat_broth = make_spicy_glaze_mat("PochaBroth", 256, dark=True, seed=121)
    mat_sauce = make_spicy_glaze_mat("PochaSauce", 256, dark=False, seed=127)
    mat_tteok = make_spicy_glaze_mat("PochaTteok", 256, dark=False, seed=131)

    n_eo = fbm_2d(256, 16, 4, seed=137)
    eo_rgb = np.stack([
        np.clip(0.76 + (n_eo - 0.5) * 0.16, 0.2, 0.92),
        np.clip(0.24 + (n_eo - 0.5) * 0.12, 0.06, 0.55),
        np.clip(0.05 + (n_eo - 0.5) * 0.04, 0.01, 0.20),
    ], axis=-1)
    mat_eomuk = make_replica_mat(
        "Mat_PochaEomuk",
        albedo_img=make_image_srgb("Tex_PochaEomuk", eo_rgb),
        normal_img=normal_map_from_height("Nrm_PochaEomuk", n_eo, strength=3.4),
        roughness=0.18, coat=0.75, normal_strength=0.80,
    )
    mat_noodle = make_replica_mat("Mat_PochaNoodle", color=srgb(0.92, 0.70, 0.30), roughness=0.16, coat=0.65)
    mat_egg_w = make_replica_mat("Mat_PochaEggW", color=srgb(0.96, 0.94, 0.89), roughness=0.18, coat=0.55)
    mat_yolk = make_replica_mat("Mat_PochaYolk", color=srgb(0.96, 0.54, 0.04), roughness=0.07, coat=0.90)
    mat_scallion = make_replica_mat("Mat_PochaScallion", color=srgb(0.18, 0.52, 0.10), roughness=0.22, coat=0.45)
    mat_danmuji = make_replica_mat("Mat_Danmuji", color=srgb(0.96, 0.80, 0.08), roughness=0.16, coat=0.65)
    mat_sesame = make_replica_mat("Mat_PochaSesame", color=srgb(0.94, 0.80, 0.46), roughness=0.35, coat=0.15)
    return (mat_pot, mat_steel, mat_trivet, mat_plate, mat_broth, mat_sauce, mat_tteok,
            mat_eomuk, mat_noodle, mat_egg_w, mat_yolk, mat_scallion, mat_danmuji, mat_sesame)


def main():
    clear_scene()
    (mat_pot, mat_steel, mat_trivet, mat_plate, mat_broth, mat_sauce, mat_tteok,
     mat_eomuk, mat_noodle, mat_egg_w, mat_yolk, mat_scallion, mat_danmuji, mat_sesame) = make_pocha_mats()

    # 1. Right: Golden Yang-eun Ramen Pot on Straw Trivet
    loc = (0.082, -0.015, 0.0)
    bpy.ops.mesh.primitive_cylinder_add(vertices=44, radius=0.078, depth=0.009, location=(loc[0], loc[1], 0.0045))
    tr = bpy.context.active_object
    uv = tr.data.uv_layers.active
    for poly in tr.data.polygons:
        for li in poly.loop_indices:
            v = tr.data.vertices[tr.data.loops[li].vertex_index].co
            uv.data[li].uv = (0.5 + v.x / 0.16, 0.5 + v.y / 0.16)
    tr.data.materials.append(mat_trivet)
    set_smooth(tr)

    z0 = 0.009
    pot_loc = (loc[0], loc[1], z0)
    pot_prof = [(0, 0.003), (0.058, 0.003), (0.064, 0.010), (0.068, 0.046), (0.072, 0.056), (0.077, 0.058), (0.078, 0.054), (0.071, 0.044), (0.066, 0.008), (0.058, 0), (0, 0)]
    build_lathe("YangeunPot", pot_prof, segs=52, mat=mat_pot, location=pot_loc)

    for side in (-1, 1):
        c_data = bpy.data.curves.new(f"PotHandle_{side}", type="CURVE")
        c_data.dimensions = "3D"
        c_data.bevel_depth = 0.0032
        c_data.bevel_resolution = 3
        sp = c_data.splines.new("BEZIER")
        pts = [(side*0.069, -0.018, 0.044), (side*0.094, -0.012, 0.055), (side*0.094, 0.012, 0.055), (side*0.069, 0.018, 0.044)]
        sp.bezier_points.add(len(pts)-1)
        for i, p in enumerate(pts):
            sp.bezier_points[i].co = Vector(p)
            sp.bezier_points[i].handle_left_type = "AUTO"
            sp.bezier_points[i].handle_right_type = "AUTO"
        ho = bpy.data.objects.new(f"PotHandle_{side}", c_data)
        bpy.context.collection.objects.link(ho)
        ho.location = pot_loc
        bpy.ops.object.select_all(action="DESELECT")
        ho.select_set(True)
        bpy.context.view_layer.objects.active = ho
        bpy.ops.object.convert(target="MESH")
        ho = bpy.context.active_object
        ho.data.materials.append(mat_pot)
        set_smooth(ho)

    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.0675, depth=0.006, location=(loc[0], loc[1], z0+0.039))
    br = bpy.context.active_object
    uv = br.data.uv_layers.active
    for poly in br.data.polygons:
        for li in poly.loop_indices:
            v = br.data.vertices[br.data.loops[li].vertex_index].co
            uv.data[li].uv = (0.5 + v.x / 0.14, 0.5 + v.y / 0.14)
    br.data.materials.append(mat_broth)
    set_smooth(br)

    c_data = bpy.data.curves.new("PotNoodles", type="CURVE")
    c_data.dimensions = "3D"
    c_data.bevel_depth = 0.0019
    c_data.bevel_resolution = 1
    c_data.resolution_u = 3
    for _ in range(34):
        sp = c_data.splines.new("NURBS")
        ang0, r0, arc, ph = random.uniform(0, 6.28), random.uniform(0.015, 0.056), random.uniform(0.5, 1.1), random.uniform(0, 6.28)
        sp.points.add(13)
        for k in range(14):
            t = k / 13.0
            a = ang0 + (t - 0.5) * arc
            r = min(0.061, max(0.010, r0 + math.sin(t * math.pi * 4.0 + ph) * 0.005))
            z = z0 + 0.042 + math.sin(t * math.pi) * 0.0028 - 0.001
            sp.points[k].co = (loc[0] + r * math.cos(a), loc[1] + r * math.sin(a), z, 1.0)
        sp.use_endpoint_u = True
        sp.order_u = 4
    no = bpy.data.objects.new("PotNoodles", c_data)
    bpy.context.collection.objects.link(no)
    bpy.ops.object.select_all(action="DESELECT")
    no.select_set(True)
    bpy.context.view_layer.objects.active = no
    bpy.ops.object.convert(target="MESH")
    no = bpy.context.active_object
    no.data.materials.append(mat_noodle)
    set_smooth(no)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.0, location=(loc[0]+0.008, loc[1]+0.004, z0+0.044))
    ew = bpy.context.active_object
    ew.scale = (0.024, 0.020, 0.0035)
    bpy.ops.object.transform_apply(scale=True)
    add_organic_jitter(ew, amp=0.0008, freq=120.0, seed=2)
    ew.data.materials.append(mat_egg_w)
    set_smooth(ew)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=1.0, location=(loc[0]+0.010, loc[1]+0.004, z0+0.047))
    ey = bpy.context.active_object
    ey.scale = (0.011, 0.011, 0.0052)
    bpy.ops.object.transform_apply(scale=True)
    ey.data.materials.append(mat_yolk)
    set_smooth(ey)

    bm_s = bmesh.new()
    for _ in range(32):
        px, py, pz = loc[0]-0.010+random.uniform(-0.022, 0.018), loc[1]-0.004+random.uniform(-0.016, 0.016), z0+0.046+random.uniform(0, 0.004)
        res = bmesh.ops.create_cone(bm_s, cap_ends=True, cap_tris=False, segments=8, radius1=0.0038, radius2=0.0038, depth=0.0022)
        rm = Euler((random.uniform(-0.5, 0.5), random.uniform(-0.5, 0.5), random.uniform(0, 6.28)), "XYZ").to_matrix()
        for v in res["verts"]:
            v.co = rm @ v.co + Vector((px, py, pz))
    ms = bpy.data.meshes.new("PotScallions")
    bm_s.to_mesh(ms)
    bm_s.free()
    oso = bpy.data.objects.new("PotScallions", ms)
    bpy.context.collection.objects.link(oso)
    oso.data.materials.append(mat_scallion)
    set_smooth(oso)

    # 2. Left: Blue-rimmed street-food tteokbokki plate
    pl = (-0.086, -0.025, 0.0)
    pl_prof = [(0, 0.004), (0.048, 0.005), (0.072, 0.014), (0.076, 0.015), (0.078, 0.012), (0.056, 0.003), (0.044, 0), (0, 0)]
    build_lathe("TteokPlate", pl_prof, segs=48, mat=mat_plate, location=pl)

    bpy.ops.mesh.primitive_cylinder_add(vertices=44, radius=0.062, depth=0.004, location=(pl[0], pl[1], 0.009))
    sp = bpy.context.active_object
    uv = sp.data.uv_layers.active
    for poly in sp.data.polygons:
        for li in poly.loop_indices:
            v = sp.data.vertices[sp.data.loops[li].vertex_index].co
            uv.data[li].uv = (0.5 + v.x / 0.13, 0.5 + v.y / 0.13)
    sp.data.materials.append(mat_sauce)
    set_smooth(sp)

    for idx, (dx, dy, dz, rz) in enumerate([
        (-0.025, -0.022, 0.015, 0.35), (0.005, -0.026, 0.015, -0.25), (0.030, -0.015, 0.016, 0.85),
        (-0.032, 0.004, 0.016, 1.15), (-0.006, -0.002, 0.019, 0.45), (0.018, 0.008, 0.018, -0.60),
        (-0.018, 0.024, 0.016, 0.15), (0.012, 0.026, 0.015, 0.95), (-0.004, 0.012, 0.023, -0.35),
        (0.026, -0.004, 0.021, 0.20), (-0.020, -0.008, 0.021, 1.35),
    ]):
        bpy.ops.mesh.primitive_cylinder_add(vertices=18, radius=0.0068, depth=0.034, location=(pl[0]+dx, pl[1]+dy, dz))
        tk = bpy.context.active_object
        tk.rotation_euler = Euler((math.radians(82 + random.uniform(-10, 10)), 0, rz), "XYZ")
        bev = tk.modifiers.new("Bevel", type="BEVEL")
        bev.width = 0.0024
        bev.segments = 3
        bpy.ops.object.modifier_apply(modifier=bev.name)
        add_organic_jitter(tk, amp=0.0005, freq=140.0, seed=idx + 20)
        tk.data.materials.append(mat_tteok)
        set_smooth(tk)

    for idx, (dx, dy, dz, rz) in enumerate([(-0.012, -0.016, 0.017, 0.5), (0.022, 0.016, 0.017, -0.8), (-0.026, 0.014, 0.018, 1.2), (0.004, 0.004, 0.022, 0.2)]):
        bpy.ops.mesh.primitive_cylinder_add(vertices=3, radius=0.016, depth=0.004, location=(pl[0]+dx, pl[1]+dy, dz))
        eo = bpy.context.active_object
        eo.scale = (1.1, 0.85, 1.0)
        eo.rotation_euler = Euler((0.18, -0.14, rz), "XYZ")
        bpy.ops.object.transform_apply(scale=True)
        add_organic_jitter(eo, amp=0.0006, freq=120.0, seed=idx + 50)
        eo.data.materials.append(mat_eomuk)
        set_smooth(eo)

    bm_ses = bmesh.new()
    for _ in range(50):
        px, py, pz = pl[0]+random.uniform(-0.032, 0.032), pl[1]+random.uniform(-0.028, 0.028), 0.026+random.uniform(0, 0.004)
        res = bmesh.ops.create_icosphere(bm_ses, subdivisions=1, radius=0.0012)
        for v in res["verts"]:
            v.co = Vector((v.co.x*1.4, v.co.y*0.8, v.co.z*0.5)) + Vector((px, py, pz))
    ms = bpy.data.meshes.new("TteokSesame")
    bm_ses.to_mesh(ms)
    bm_ses.free()
    oso = bpy.data.objects.new("TteokSesame", ms)
    bpy.context.collection.objects.link(oso)
    oso.data.materials.append(mat_sesame)
    set_smooth(oso)

    # 3. Back-center: Danmuji dish + Stainless cup
    ld = (-0.016, 0.072, 0.0)
    build_lathe("DanmujiDish", [(0, 0.003), (0.026, 0.004), (0.038, 0.014), (0.040, 0.014), (0.030, 0.003), (0.024, 0), (0, 0)], segs=36, mat=mat_plate, location=ld)
    for idx, (dx, dy, rz) in enumerate([(-0.006, 0.002, 0.3), (0.004, -0.002, -0.2), (0.008, 0.005, 0.7), (-0.002, -0.006, -0.5)]):
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.016, depth=0.0035, location=(ld[0]+dx, ld[1]+dy, 0.009+idx*0.0028))
        sl = bpy.context.active_object
        sl.rotation_euler = Euler((0.15, 0.12, rz), "XYZ")
        sl.data.materials.append(mat_danmuji)
        set_smooth(sl)

    build_lathe("SteelCup", [(0, 0.003), (0.022, 0.003), (0.027, 0.056), (0.029, 0.058), (0.030, 0.055), (0.024, 0.002), (0.022, 0), (0, 0)], segs=40, mat=mat_steel, location=(-0.092, 0.078, 0.0))

    render_studio_preview(PREVIEW_PNG, (0.0, -0.42, 0.34), (0.0, 0.0, 0.032), lens=50)
    kb = export_godot_glb(OUT_GLB)
    print(f"[OK] Replica food_pocha.glb | size={kb:.1f}KB")


if __name__ == "__main__":
    main()
