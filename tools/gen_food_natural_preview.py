"""
Ultra-Lightweight Natural Photo-Relief 3D Food Preview Generator (Blender 5.3 Headless)
Combines clean low-poly Blender vessels (bowls, pans, cups, racks, buckets) with
real store/reference photo-projected sculpted 3D food reliefs.
Target: ~2,000-4,000 tris & ~120-280 KB per .glb (60 FPS WebGL friendly, 100% natural look).
Outputs previews + test GLBs into scratch/ ONLY (does not overwrite assets/models/).
"""

import math
import os
import sys
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Euler

SCRATCH = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\scratch"
REF_RAMEN = r"C:\Users\Jin_simdol\.gemini\antigravity\brain\d7b2eac2-f0a7-4f3c-8d46-0a33a5558718\.user_uploaded\media_1795512904100_56acbc9e.jpg"
REF_CAFE = r"D:\godot-web-game\assets\outlet\booth_s5.jpg"
REF_POCHA = r"D:\godot-web-game\assets\outlet\booth_2.jpg"
REF_TTEOK = r"D:\godot-web-game\assets\outlet\booth_s4.jpg"
REF_BUNG = r"D:\godot-web-game\assets\outlet\booth_s3.jpg"
REF_FLOWER = r"D:\godot-web-game\assets\outlet\booth_s6.jpg"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def srgb(r, g, b, a=1.0):
    return (r ** 2.2, g ** 2.2, b ** 2.2, a)


def load_img_np(filepath):
    """Load image into top-down (H, W, 3) float32 array in Blender linear space."""
    img = bpy.data.images.load(filepath, check_existing=True)
    w, h = img.size[0], img.size[1]
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    arr = buf.reshape((h, w, 4))[..., :3]
    # Flip vertically so row 0 = top of photo (intuitive image coordinates)
    return np.flipud(arr).copy()


def sample_bilinear(arr, u, v):
    """Sample top-down (H, W, 3) image at normalized u in [0,1], v in [0,1] (v=0 top, v=1 bottom)."""
    h, w, _ = arr.shape
    x = np.clip(u, 0.0, 1.0) * (w - 1)
    y = np.clip(v, 0.0, 1.0) * (h - 1)
    x0 = np.floor(x).astype(np.int32)
    y0 = np.floor(y).astype(np.int32)
    x1 = np.minimum(x0 + 1, w - 1)
    y1 = np.minimum(y0 + 1, h - 1)
    fx = (x - x0)[..., None]
    fy = (y - y0)[..., None]
    top = arr[y0, x0] * (1.0 - fx) + arr[y0, x1] * fx
    bot = arr[y1, x0] * (1.0 - fx) + arr[y1, x1] * fx
    return top * (1.0 - fy) + bot * fy


def crop_ellipse_to_square(arr, cx, cy, rx, ry, out_size=512):
    """Unwarp an elliptical dish region in a photo into a clean circular texture (out_size x out_size)."""
    yy, xx = np.mgrid[0:out_size, 0:out_size].astype(np.float32) / (out_size - 1)
    # Map disk coords [-1, 1] -> photo ellipse coords
    dx = (xx - 0.5) * 2.0
    dy = (yy - 0.5) * 2.0
    # Clamp outside unit disk softly to edge so UV borders never show background
    rad = np.sqrt(dx * dx + dy * dy)
    scale = np.where(rad > 0.98, 0.98 / np.maximum(rad, 1e-6), 1.0)
    u = cx + dx * scale * rx
    v = cy + dy * scale * ry
    return sample_bilinear(arr, u, v)


def crop_rect(arr, x0, y0, x1, y1, out_size=512):
    yy, xx = np.mgrid[0:out_size, 0:out_size].astype(np.float32) / (out_size - 1)
    u = x0 + xx * (x1 - x0)
    v = y0 + yy * (y1 - y0)
    return sample_bilinear(arr, u, v)


def pack_linear_rgb(name, rgb_topdown):
    """Pack top-down sRGB float32 (H, W, 3) into Blender linear pixel buffer for rich true-to-photo color."""
    h, w, _ = rgb_topdown.shape
    img = bpy.data.images.new(name=name, width=w, height=h, alpha=False)
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :3] = np.power(np.clip(rgb_topdown, 0.0, 1.0), 2.2)
    img.pixels.foreach_set(np.flipud(rgba).ravel())
    img.pack()
    return img


def make_mat(name, img=None, color=(0.8, 0.8, 0.8, 1.0), roughness=0.28, metallic=0.0, coat=0.25):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
    if img is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.location = (-320, 260)
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = color
    return mat


def set_smooth(obj):
    if obj.type != "MESH":
        return
    n = len(obj.data.polygons)
    if n > 0:
        obj.data.polygons.foreach_set("use_smooth", [True] * n)
    obj.data.update()


def build_lathe(name, profile, segs=36, mat=None, location=(0, 0, 0)):
    bm = bmesh.new()
    rings = []
    for rv, zv in profile:
        if rv < 1e-5:
            rings.append([bm.verts.new((0, 0, zv))])
        else:
            rings.append([bm.verts.new((rv * math.cos(2*math.pi*s/segs), rv * math.sin(2*math.pi*s/segs), zv)) for s in range(segs)])
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for i in range(len(profile) - 1):
        r0, r1 = rings[i], rings[i + 1]
        v0, v1 = i / float(len(profile) - 1), (i + 1) / float(len(profile) - 1)
        if len(r0) == 1:
            for s in range(segs):
                sn = (s + 1) % segs
                f = bm.faces.new((r0[0], r1[sn], r1[s]))
                for lp, uv in zip(f.loops, ((s/segs, v0), ((s+1)/segs, v1), (s/segs, v1))):
                    lp[uv_layer].uv = uv
        elif len(r1) == 1:
            for s in range(segs):
                sn = (s + 1) % segs
                f = bm.faces.new((r0[s], r0[sn], r1[0]))
                for lp, uv in zip(f.loops, ((s/segs, v0), ((s+1)/segs, v0), (s/segs, v1))):
                    lp[uv_layer].uv = uv
        else:
            for s in range(segs):
                sn = (s + 1) % segs
                f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                for lp, uv in zip(f.loops, ((s/segs, v0), ((s+1)/segs, v0), ((s+1)/segs, v1), (s/segs, v1))):
                    lp[uv_layer].uv = uv
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = bpy.data.meshes.new(name)
    bm.to_mesh(m)
    bm.free()
    obj = bpy.data.objects.new(name, m)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    if mat:
        obj.data.materials.append(mat)
    set_smooth(obj)
    return obj


def build_photo_relief_disk(name, radius, base_z, mat, height_fn, rings=18, segs=36, location=(0, 0, 0)):
    """
    Create a clean low-poly radial disk mesh with sculpted 3D height relief (height_fn(nx, ny))
    and direct top-down planar UV mapping (nx in [-1, 1], ny in [-1, 1], +Y = back/top of photo).
    Total tris = segs * (2*rings - 1) -> e.g. 36 * 35 = 1,260 tris!
    """
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    center_v = bm.verts.new((0.0, 0.0, base_z + height_fn(0.0, 0.0)))
    ring_verts = []
    for ir in range(1, rings + 1):
        rf = ir / float(rings)
        rv = rf * radius
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            nx = rf * math.cos(a)
            ny = rf * math.sin(a)
            z = base_z + height_fn(nx, ny)
            ring.append(bm.verts.new((rv * math.cos(a), rv * math.sin(a), z)))
        ring_verts.append(ring)

    def v_uv(v):
        nx = v.co.x / radius
        ny = v.co.y / radius
        # Blender UV: v=1 is top of image (+Y in world = back of bowl)
        return (0.5 + nx * 0.5, 0.5 + ny * 0.5)

    for s in range(segs):
        sn = (s + 1) % segs
        f = bm.faces.new((center_v, ring_verts[0][s], ring_verts[0][sn]))
        for lp in f.loops:
            lp[uv_layer].uv = v_uv(lp.vert)
    for ir in range(rings - 1):
        r0, r1 = ring_verts[ir], ring_verts[ir + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((r0[s], r1[s], r1[sn], r0[sn]))
            for lp in f.loops:
                lp[uv_layer].uv = v_uv(lp.vert)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = bpy.data.meshes.new(name)
    bm.to_mesh(m)
    bm.free()
    obj = bpy.data.objects.new(name, m)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    obj.data.materials.append(mat)
    set_smooth(obj)
    return obj


def count_tris():
    dg = bpy.context.evaluated_depsgraph_get()
    tot = 0
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            eo = o.evaluated_get(dg)
            m = eo.to_mesh()
            m.calc_loop_triangles()
            tot += len(m.loop_triangles)
            eo.to_mesh_clear()
    return tot


def render_and_export(tag, cam_loc, target_loc, lens=52):
    out_png = os.path.join(SCRATCH, f"nat_{tag}.png")
    out_glb = os.path.join(SCRATCH, f"nat_{tag}.glb")
    tris = count_tris()

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.render.filepath = out_png

    world = bpy.data.worlds.new("W")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.14, 0.11, 0.09, 1.0)
        bg.inputs["Strength"].default_value = 0.75

    kd = bpy.data.lights.new("K", type="AREA")
    kd.energy = 24.0
    kd.size = 0.40
    kd.color = (1.0, 0.95, 0.88)
    k = bpy.data.objects.new("K", kd)
    k.location = (0.28, -0.34, 0.46)
    k.rotation_euler = (Vector(target_loc) - k.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(k)

    fd = bpy.data.lights.new("F", type="AREA")
    fd.energy = 10.0
    fd.size = 0.55
    f = bpy.data.objects.new("F", fd)
    f.location = (-0.36, -0.24, 0.34)
    f.rotation_euler = (Vector(target_loc) - f.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(f)

    cd = bpy.data.cameras.new("C")
    cd.lens = lens
    c = bpy.data.objects.new("C", cd)
    c.location = cam_loc
    c.rotation_euler = (Vector(target_loc) - c.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(c)
    scene.camera = c

    bpy.ops.render.render(write_still=True)
    for o in (k, f, c):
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
        export_image_quality=85,
    )
    kb = os.path.getsize(out_glb) / 1024.0
    print(f"[NAT] {tag:12s} | tris={tris:5d} | size={kb:6.1f}KB | {out_png}")


# ---------------- 1. A-1 RAMEN ----------------
def gen_ramen():
    clear_scene()
    arr = load_img_np(REF_RAMEN)
    # Real ramen bowl interior from reference photo
    dish_rgb = crop_ellipse_to_square(arr, cx=0.505, cy=0.47, rx=0.39, ry=0.36, out_size=512)
    img_dish = pack_linear_rgb("Tex_NatRamen", dish_rgb)

    mat_bowl = make_mat("Mat_Bowl", color=srgb(0.11, 0.09, 0.08), roughness=0.26, coat=0.45)
    mat_food = make_mat("Mat_RamenPhoto", img=img_dish, roughness=0.22, coat=0.50)

    prof = [(0, 0.012), (0.042, 0.014), (0.068, 0.032), (0.092, 0.060), (0.108, 0.084), (0.114, 0.088), (0.118, 0.084), (0.104, 0.052), (0.078, 0.024), (0.050, 0.008), (0.048, 0), (0.042, 0), (0, 0.006)]
    build_lathe("RamenBowl", prof, segs=36, mat=mat_bowl)

    def ramen_h(nx, ny):
        r2 = nx * nx + ny * ny
        edge_fade = max(0.0, 1.0 - (r2 ** 2.2))
        # Tall natural green onion mountain (center-back: nx~0, ny~0.28)
        scallion = 0.058 * math.exp(-((nx - 0.0) ** 2 / 0.22 + (ny - 0.26) ** 2 / 0.24))
        # 3 chashu slices gently raised on front-left (nx~-0.48, ny~-0.25)
        chashu = 0.015 * math.exp(-((nx + 0.48) ** 2 / 0.14 + (ny + 0.22) ** 2 / 0.18))
        # 2 soft-boiled egg domes on front-right (nx~0.48, ny~-0.32)
        egg1 = 0.018 * math.exp(-((nx - 0.38) ** 2 / 0.06 + (ny + 0.42) ** 2 / 0.06))
        egg2 = 0.018 * math.exp(-((nx - 0.58) ** 2 / 0.06 + (ny + 0.22) ** 2 / 0.06))
        # Subtle noodle fullness
        noodle = 0.006 * math.exp(-((nx + 0.05) ** 2 / 0.20 + (ny + 0.48) ** 2 / 0.12))
        return (scallion + chashu + egg1 + egg2 + noodle) * edge_fade

    build_photo_relief_disk("RamenFood", 0.102, 0.068, mat_food, ramen_h, rings=18, segs=36)
    render_and_export("ramen", (0.0, -0.30, 0.26), (0.0, 0.0, 0.068), lens=54)


# ---------------- 2. A-2 CAFE ----------------
def gen_cafe():
    clear_scene()
    arr = load_img_np(REF_CAFE)
    # Real rosetta latte art from booth_s5.jpg
    latte_rgb = crop_ellipse_to_square(arr, cx=0.355, cy=0.712, rx=0.092, ry=0.046, out_size=512)
    # Real chunky artisan chocolate-chip cookie from booth_s5.jpg
    cookie_rgb = crop_ellipse_to_square(arr, cx=0.618, cy=0.818, rx=0.065, ry=0.055, out_size=256)

    mat_cer = make_mat("Mat_SpeckledCer", color=srgb(0.90, 0.87, 0.81), roughness=0.22, coat=0.45)
    mat_latte = make_mat("Mat_LattePhoto", img=pack_linear_rgb("Tex_NatLatte", latte_rgb), roughness=0.18, coat=0.45)
    mat_cookie = make_mat("Mat_CookiePhoto", img=pack_linear_rgb("Tex_NatCookie", cookie_rgb), roughness=0.58, coat=0.08)

    # Left: Speckled cream latte cup + saucer + handle
    cl = (-0.068, 0.0, 0.0)
    build_lathe("LatteSaucer", [(0, 0.005), (0.032, 0.005), (0.066, 0.015), (0.068, 0.013), (0.036, 0.001), (0, 0)], segs=36, mat=mat_cer, location=cl)
    cup_loc = (cl[0], cl[1], 0.006)
    build_lathe("LatteCup", [(0, 0.005), (0.028, 0.006), (0.044, 0.022), (0.048, 0.056), (0.051, 0.058), (0.053, 0.055), (0.048, 0.018), (0.030, 0), (0, 0)], segs=36, mat=mat_cer, location=cup_loc)
    # Handle
    cd = bpy.data.curves.new("H", type="CURVE")
    cd.dimensions = "3D"
    cd.bevel_depth = 0.0042
    cd.bevel_resolution = 3
    sp = cd.splines.new("BEZIER")
    pts = [(0.048, 0, 0.048), (0.070, 0, 0.046), (0.070, 0, 0.020), (0.044, 0, 0.016)]
    sp.bezier_points.add(3)
    for i, p in enumerate(pts):
        sp.bezier_points[i].co = Vector(p)
        sp.bezier_points[i].handle_left_type = "AUTO"
        sp.bezier_points[i].handle_right_type = "AUTO"
    ho = bpy.data.objects.new("LatteHandle", cd)
    bpy.context.collection.objects.link(ho)
    ho.location = cup_loc
    bpy.ops.object.select_all(action="DESELECT")
    ho.select_set(True)
    bpy.context.view_layer.objects.active = ho
    bpy.ops.object.convert(target="MESH")
    ho = bpy.context.active_object
    ho.data.materials.append(mat_cer)
    set_smooth(ho)

    build_photo_relief_disk("LatteFoam", 0.0475, 0.058, mat_latte, lambda nx, ny: 0.0025 * max(0, 1 - (nx*nx+ny*ny)), rings=8, segs=32, location=(cl[0], cl[1], 0.0))

    # Right: Ceramic cookie plate + 2 real-photo-textured plump cookies leaning naturally (matching booth_s5.jpg!)
    pl = (0.072, -0.008, 0.0)
    build_lathe("CookiePlate", [(0, 0.005), (0.046, 0.005), (0.068, 0.014), (0.070, 0.012), (0.048, 0.001), (0, 0)], segs=36, mat=mat_cer, location=pl)

    for idx, (dx, dy, dz, rx, ry, rz) in enumerate([
        (-0.022, -0.006, 0.006, 0.04, 0.02, 0.2),
        (0.020, 0.004, 0.015, 0.22, -0.35, -0.4),
    ]):
        ck = build_photo_relief_disk(f"Cookie_{idx}", 0.032, 0.0, mat_cookie, lambda nx, ny: 0.012 * math.sqrt(max(0.0, 1.0 - min(1.0, nx*nx+ny*ny))), rings=10, segs=24, location=(pl[0]+dx, pl[1]+dy, pl[2]+dz))
        ck.rotation_euler = Euler((rx, ry, rz), "XYZ")

    render_and_export("cafe", (0.0, -0.34, 0.24), (0.0, 0.0, 0.032), lens=54)


# ---------------- 3. A-3 POCHA ----------------
def gen_pocha():
    clear_scene()
    arr = load_img_np(REF_POCHA)
    pot_rgb = crop_ellipse_to_square(arr, cx=0.700, cy=0.718, rx=0.140, ry=0.064, out_size=512)
    tteok_rgb = crop_ellipse_to_square(arr, cx=0.300, cy=0.848, rx=0.172, ry=0.105, out_size=512)

    mat_pot = make_mat("Mat_Yangeun", color=srgb(0.84, 0.64, 0.22), roughness=0.26, metallic=0.88)
    mat_steel = make_mat("Mat_Steel", color=srgb(0.76, 0.78, 0.80), roughness=0.22, metallic=0.92)
    mat_trivet = make_mat("Mat_Trivet", color=srgb(0.64, 0.48, 0.24), roughness=0.78, coat=0.0)
    mat_plate = make_mat("Mat_Enamel", color=srgb(0.93, 0.93, 0.90), roughness=0.18, coat=0.45)
    mat_danmuji = make_mat("Mat_Danmuji", color=srgb(0.95, 0.80, 0.10), roughness=0.20, coat=0.45)
    mat_pot_food = make_mat("Mat_PotFood", img=pack_linear_rgb("Tex_NatPochaPot", pot_rgb), roughness=0.16, coat=0.65)
    mat_tteok_food = make_mat("Mat_TteokFood", img=pack_linear_rgb("Tex_NatPochaTteok", tteok_rgb), roughness=0.14, coat=0.70)

    # Right: Golden yang-eun ramen pot on trivet
    loc = (0.080, -0.015, 0.0)
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.076, depth=0.008, location=(loc[0], loc[1], 0.004))
    t = bpy.context.active_object
    t.data.materials.append(mat_trivet)
    set_smooth(t)
    build_lathe("YangeunPot", [(0, 0.003), (0.058, 0.003), (0.068, 0.052), (0.076, 0.056), (0.077, 0.052), (0.066, 0.008), (0.058, 0), (0, 0)], segs=36, mat=mat_pot, location=(loc[0], loc[1], 0.008))
    build_photo_relief_disk("PotFood", 0.066, 0.048, mat_pot_food, lambda nx, ny: 0.010 * math.exp(-(nx*nx + ny*ny) / 0.45), rings=12, segs=32, location=(loc[0], loc[1], 0.0))

    # Left: Street-food tteokbokki plate
    pl = (-0.084, -0.022, 0.0)
    build_lathe("TteokPlate", [(0, 0.004), (0.050, 0.005), (0.076, 0.015), (0.078, 0.012), (0.054, 0.002), (0, 0)], segs=36, mat=mat_plate, location=pl)
    build_photo_relief_disk("PochaTteok", 0.068, 0.008, mat_tteok_food, lambda nx, ny: 0.018 * math.exp(-(nx*nx + ny*ny) / 0.42), rings=14, segs=32, location=pl)

    # Back-center: Danmuji dish + steel cup
    ld = (-0.014, 0.072, 0.0)
    build_lathe("DanmujiDish", [(0, 0.003), (0.026, 0.004), (0.038, 0.014), (0.040, 0.012), (0.026, 0), (0, 0)], segs=28, mat=mat_plate, location=ld)
    for i in range(3):
        bpy.ops.mesh.primitive_cylinder_add(vertices=18, radius=0.015, depth=0.003, location=(ld[0]+(i-1)*0.005, ld[1], 0.009+i*0.0025))
        s = bpy.context.active_object
        s.rotation_euler = Euler((0.14, 0.10, i*0.5), "XYZ")
        s.data.materials.append(mat_danmuji)
        set_smooth(s)
    build_lathe("SteelCup", [(0, 0.003), (0.022, 0.003), (0.028, 0.056), (0.030, 0.055), (0.024, 0), (0, 0)], segs=28, mat=mat_steel, location=(-0.090, 0.076, 0.0))

    render_and_export("pocha", (0.0, -0.40, 0.32), (0.0, 0.0, 0.032), lens=50)


# ---------------- 4. A-4 TTEOKBOKKI ----------------
def gen_tteokbokki():
    clear_scene()
    arr = load_img_np(REF_TTEOK)
    pan_rgb = crop_ellipse_to_square(arr, cx=0.472, cy=0.585, rx=0.415, ry=0.355, out_size=512)

    mat_steel = make_mat("Mat_PanSteel", color=srgb(0.68, 0.70, 0.72), roughness=0.26, metallic=0.90)
    mat_red = make_mat("Mat_RedHandle", color=srgb(0.58, 0.07, 0.04), roughness=0.16, coat=0.75)
    mat_food = make_mat("Mat_TteokPhoto", img=pack_linear_rgb("Tex_NatTteok", pan_rgb), roughness=0.14, coat=0.75)

    build_lathe("TteokPan", [(0, 0.004), (0.088, 0.004), (0.104, 0.016), (0.114, 0.044), (0.118, 0.046), (0.120, 0.042), (0.108, 0.014), (0.090, 0), (0, 0)], segs=40, mat=mat_steel)
    for side in (-1, 1):
        cd = bpy.data.curves.new(f"RH_{side}", type="CURVE")
        cd.dimensions = "3D"
        cd.bevel_depth = 0.0046
        cd.bevel_resolution = 3
        sp = cd.splines.new("BEZIER")
        pts = [(side*0.112, -0.026, 0.034), (side*0.144, -0.018, 0.042), (side*0.144, 0.018, 0.042), (side*0.112, 0.026, 0.034)]
        sp.bezier_points.add(3)
        for i, p in enumerate(pts):
            sp.bezier_points[i].co = Vector(p)
            sp.bezier_points[i].handle_left_type = "AUTO"
            sp.bezier_points[i].handle_right_type = "AUTO"
        ho = bpy.data.objects.new(f"RH_{side}", cd)
        bpy.context.collection.objects.link(ho)
        bpy.ops.object.select_all(action="DESELECT")
        ho.select_set(True)
        bpy.context.view_layer.objects.active = ho
        bpy.ops.object.convert(target="MESH")
        ho = bpy.context.active_object
        ho.data.materials.append(mat_red)
        set_smooth(ho)

    def tteok_h(nx, ny):
        r2 = nx * nx + ny * ny
        fade = max(0.0, 1.0 - (r2 ** 2.4))
        mound = 0.018 * math.exp(-((nx + 0.05) ** 2 / 0.45 + ny * ny / 0.45))
        eggs = 0.016 * math.exp(-((nx - 0.58) ** 2 / 0.09 + (ny - 0.04) ** 2 / 0.14))
        return (mound + eggs) * fade

    build_photo_relief_disk("TteokFood", 0.108, 0.024, mat_food, tteok_h, rings=16, segs=36)
    render_and_export("tteokbokki", (0.0, -0.34, 0.30), (0.0, 0.0, 0.026), lens=52)


# ---------------- 5. A-5 BUNGEOPPANG ----------------
def gen_bungeoppang():
    clear_scene()
    arr = load_img_np(REF_BUNG)
    # Real foreground golden crispy bungeoppang cropped tightly from booth_s3.jpg
    bung_rgb = crop_rect(arr, x0=0.145, y0=0.405, x1=0.795, y1=0.995, out_size=512)
    mat_bung = make_mat("Mat_BungPhoto", img=pack_linear_rgb("Tex_NatBung", bung_rgb), roughness=0.46, coat=0.14)
    mat_chrome = make_mat("Mat_Chrome", color=srgb(0.82, 0.84, 0.86), roughness=0.18, metallic=0.95)

    # Lightweight chrome wire rack
    bm = bmesh.new()
    w, d, zt = 0.24, 0.18, 0.010

    def rod(p0, p1, rad):
        v0, v1 = Vector(p0), Vector(p1)
        vec = v1 - v0
        res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=6, radius1=rad, radius2=rad, depth=vec.length)
        rm = Vector((0, 0, 1)).rotation_difference(vec.normalized()).to_matrix()
        mid = (v0 + v1) * 0.5
        for v in res["verts"]:
            v.co = rm @ v.co + mid

    rod((-w/2, -d/2, zt), (w/2, -d/2, zt), 0.0022)
    rod((-w/2, d/2, zt), (w/2, d/2, zt), 0.0022)
    rod((-w/2, -d/2, zt), (-w/2, d/2, zt), 0.0022)
    rod((w/2, -d/2, zt), (w/2, d/2, zt), 0.0022)
    for i in range(9):
        x = -w/2 + (i + 0.5) * (w / 9.0)
        rod((x, -d/2, zt), (x, d/2, zt), 0.0012)
    m = bpy.data.meshes.new("WireRack")
    bm.to_mesh(m)
    bm.free()
    ro = bpy.data.objects.new("WireRack", m)
    bpy.context.collection.objects.link(ro)
    ro.data.materials.append(mat_chrome)
    set_smooth(ro)

    # 3 plump fish-shaped bungeoppang textured directly with real crispy golden photo!
    def build_fish(name, loc, rot):
        nu, nv, L = 28, 16, 0.125
        bm = bmesh.new()
        uvl = bm.loops.layers.uv.new("UVMap")
        rings = []
        for iu in range(nu + 1):
            u = iu / float(nu)
            x = (u - 0.5) * L
            if u < 0.70:
                t = u / 0.70
                bd = math.sin(t * math.pi) ** 0.72
                zt_p = 0.032 * bd + 0.006 * math.exp(-((u - 0.42) / 0.15) ** 2) + 0.003
                zb_p = -(0.028 * bd + 0.003)
                th = 0.0155 * (math.sin(t * math.pi) ** 0.65) + 0.0025
            else:
                t = (u - 0.70) / 0.30
                fl = 0.011 + 0.025 * (t ** 0.85)
                zt_p, zb_p, th = fl, -fl * 0.92, 0.005 * (1 - 0.5 * t) + 0.0018
            zc, zh = 0.5 * (zt_p + zb_p), max(0.002, 0.5 * (zt_p - zb_p))
            if iu == 0 or iu == nu:
                rings.append([bm.verts.new((x, 0, zc))])
            else:
                rings.append([bm.verts.new((x, th * math.sin(2*math.pi*iv/nv), zc + zh * math.cos(2*math.pi*iv/nv))) for iv in range(nv)])

        def fuv(v):
            return (float(np.clip((v.co.x / L) + 0.5, 0.02, 0.98)), float(np.clip((v.co.z / 0.076) + 0.5, 0.02, 0.98)))

        for iu in range(nu):
            r0, r1 = rings[iu], rings[iu + 1]
            if len(r0) == 1:
                for iv in range(nv):
                    f = bm.faces.new((r0[0], r1[(iv+1)%nv], r1[iv]))
                    for lp in f.loops:
                        lp[uvl].uv = fuv(lp.vert)
            elif len(r1) == 1:
                for iv in range(nv):
                    f = bm.faces.new((r0[iv], r0[(iv+1)%nv], r1[0]))
                    for lp in f.loops:
                        lp[uvl].uv = fuv(lp.vert)
            else:
                for iv in range(nv):
                    f = bm.faces.new((r0[iv], r0[(iv+1)%nv], r1[(iv+1)%nv], r1[iv]))
                    for lp in f.loops:
                        lp[uvl].uv = fuv(lp.vert)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        fm = bpy.data.meshes.new(name)
        bm.to_mesh(fm)
        bm.free()
        fo = bpy.data.objects.new(name, fm)
        bpy.context.collection.objects.link(fo)
        fo.location = loc
        fo.rotation_euler = rot
        fo.data.materials.append(mat_bung)
        set_smooth(fo)

    for idx, (loc, rot) in enumerate([
        ((-0.045, -0.032, 0.042), Euler((math.radians(-16), math.radians(4), math.radians(8)), "XYZ")),
        ((0.052, -0.010, 0.042), Euler((math.radians(-18), math.radians(-3), math.radians(12)), "XYZ")),
        ((-0.015, 0.042, 0.043), Euler((math.radians(-14), math.radians(2), math.radians(10)), "XYZ")),
    ]):
        build_fish(f"Bung_{idx}", loc, rot)

    render_and_export("bungeoppang", (0.0, -0.34, 0.23), (0.0, 0.0, 0.036), lens=52)


# ---------------- 6. A-6 FLOWER ----------------
def gen_flower():
    clear_scene()
    arr = load_img_np(REF_FLOWER)
    # 3 real floral bouquet regions cropped from booth_s6.jpg!
    pink_rgb = crop_ellipse_to_square(arr, cx=0.18, cy=0.14, rx=0.14, ry=0.13, out_size=256)
    rose_rgb = crop_ellipse_to_square(arr, cx=0.45, cy=0.14, rx=0.14, ry=0.13, out_size=256)
    orange_rgb = crop_ellipse_to_square(arr, cx=0.78, cy=0.48, rx=0.12, ry=0.13, out_size=256)

    mat_zinc = make_mat("Mat_Zinc", color=srgb(0.62, 0.64, 0.66), roughness=0.34, metallic=0.82)
    mat_b1 = make_mat("Mat_BouqPink", img=pack_linear_rgb("Tex_NatPink", pink_rgb), roughness=0.45, coat=0.10)
    mat_b2 = make_mat("Mat_BouqRose", img=pack_linear_rgb("Tex_NatRose", rose_rgb), roughness=0.45, coat=0.10)
    mat_b3 = make_mat("Mat_BouqOrange", img=pack_linear_rgb("Tex_NatOrange", orange_rgb), roughness=0.45, coat=0.10)

    def build_bouquet_bucket(name, loc, sc, mat_b):
        prof = [(0, 0.003*sc), (0.036*sc, 0.003*sc), (0.048*sc, 0.095*sc), (0.052*sc, 0.098*sc), (0.053*sc, 0.094*sc), (0.038*sc, 0), (0, 0)]
        build_lathe(f"Bucket_{name}", prof, segs=32, mat=mat_zinc, location=loc)
        # Lush sculpted floral bouquet dome mapped with real flower cluster photo
        build_photo_relief_disk(
            f"Bouquet_{name}", 0.068*sc, 0.085*sc, mat_b,
            lambda nx, ny: 0.062*sc * math.sqrt(max(0.0, 1.0 - min(1.0, (nx*nx+ny*ny)*0.88))) + 0.005*math.sin(nx*9)*math.cos(ny*9),
            rings=14, segs=28, location=loc,
        )

    build_bouquet_bucket("L", (-0.072, -0.020, 0.0), 1.0, mat_b1)
    build_bouquet_bucket("M", (0.0, 0.044, 0.0), 1.08, mat_b2)
    build_bouquet_bucket("R", (0.072, -0.020, 0.0), 1.0, mat_b3)

    render_and_export("flower", (0.0, -0.38, 0.28), (0.0, 0.0, 0.088), lens=50)


def main():
    gen_ramen()
    gen_cafe()
    gen_pocha()
    gen_tteokbokki()
    gen_bungeoppang()
    gen_flower()


if __name__ == "__main__":
    main()
