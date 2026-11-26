"""
Shared Photorealistic Food-Replica (식품 샘플) PBR Engine for Blender 5.3 -> Godot 4.7 (.glb)
Provides:
- Fast vectorized multi-octave fBm organic noise (eliminates CG/sine-wave look)
- Heightmap -> Tangent-Space Normal Map generator (micro-bump for sauce, crust, meat, ceramic, petals)
- Roughness Map generator (wet glossy food-replica sheen vs matte surfaces)
- Organic vertex displacement (eliminates rigid CAD cylinders/spheres)
- Clean sRGB->Linear image packing & glTF 2.0 PBR material builder
"""

import math
import os
import random
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Euler


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def srgb(r, g, b, a=1.0):
    return (r ** 2.2, g ** 2.2, b ** 2.2, a)


def _smoothstep(t):
    return t * t * (3.0 - 2.0 * t)


def value_noise_2d(size, freq, seed=0):
    """Tileable 2D smooth value noise in [0, 1] of shape (size, size)."""
    rng = np.random.RandomState(seed)
    grid = rng.rand(freq, freq).astype(np.float32)
    y = np.linspace(0, freq, size, endpoint=False, dtype=np.float32)
    x = np.linspace(0, freq, size, endpoint=False, dtype=np.float32)
    yi = np.floor(y).astype(np.int32)
    xi = np.floor(x).astype(np.int32)
    yf = _smoothstep(y - yi)[:, None]
    xf = _smoothstep(x - xi)[None, :]

    y0 = yi % freq
    y1 = (yi + 1) % freq
    x0 = xi % freq
    x1 = (xi + 1) % freq

    v00 = grid[np.ix_(y0, x0)]
    v10 = grid[np.ix_(y0, x1)]
    v01 = grid[np.ix_(y1, x0)]
    v11 = grid[np.ix_(y1, x1)]

    top = v00 * (1.0 - xf) + v10 * xf
    bot = v01 * (1.0 - xf) + v11 * xf
    return top * (1.0 - yf) + bot * yf


def fbm_2d(size, base_freq=8, octaves=4, persistence=0.5, seed=42):
    """Multi-octave tileable fractal Brownian motion noise in [0, 1]."""
    total = np.zeros((size, size), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    freq = base_freq
    for o in range(octaves):
        total += value_noise_2d(size, min(size, freq), seed=seed + o * 31) * amp
        norm += amp
        amp *= persistence
        freq *= 2
    return total / max(norm, 1e-6)


def make_image_srgb(name, rgb_array):
    """rgb_array: (H, W, 3) sRGB float32 in [0, 1] -> packed Blender image."""
    h, w, _ = rgb_array.shape
    img = bpy.data.images.new(name=name, width=w, height=h, alpha=True)
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :3] = np.power(np.clip(rgb_array, 0.0, 1.0), 2.2)
    img.pixels.foreach_set(np.flipud(rgba).ravel())
    img.pack()
    return img


def make_image_data(name, rgb_array):
    """Non-color data image (Normal map / Roughness map) in linear space [0, 1]."""
    h, w, _ = rgb_array.shape
    img = bpy.data.images.new(name=name, width=w, height=h, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(rgb_array, 0.0, 1.0)
    img.pixels.foreach_set(np.flipud(rgba).ravel())
    img.pack()
    return img


def normal_map_from_height(name, height_2d, strength=3.0):
    """Convert 2D heightfield [0, 1] to packed tangent-space Normal Map image."""
    h = height_2d.astype(np.float32)
    # Central finite differences (tileable via np.roll)
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = dy  # OpenGL (+Y up) convention for glTF / Godot
    nz = np.ones_like(h)
    length = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    rgb = np.stack([
        (nx / length) * 0.5 + 0.5,
        (ny / length) * 0.5 + 0.5,
        (nz / length) * 0.5 + 0.5,
    ], axis=-1)
    return make_image_data(name, rgb)


def roughness_map_from_2d(name, rough_2d):
    """Pack scalar roughness [0, 1] into Non-Color image."""
    r = np.clip(rough_2d, 0.04, 0.98).astype(np.float32)
    rgb = np.stack([r, r, r], axis=-1)
    return make_image_data(name, rgb)


def make_replica_mat(
    name,
    albedo_img=None,
    normal_img=None,
    rough_img=None,
    color=(0.8, 0.8, 0.8, 1.0),
    roughness=0.28,
    metallic=0.0,
    coat=0.35,
    coat_roughness=0.08,
    normal_strength=1.0,
):
    """
    Create a full PBR Principled BSDF material with Albedo + Normal + Roughness + Clearcoat
    tailored for realistic restaurant food replicas (식품 샘플) in glTF 2.0 / Godot 4.
    """
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
    if "Coat Roughness" in bsdf.inputs:
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness

    if albedo_img is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = albedo_img
        tex.location = (-380, 300)
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = color

    if rough_img is not None:
        rtex = nt.nodes.new("ShaderNodeTexImage")
        rtex.image = rough_img
        rtex.location = (-380, 20)
        nt.links.new(rtex.outputs["Color"], bsdf.inputs["Roughness"])

    if normal_img is not None:
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = normal_img
        ntex.location = (-560, -240)
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = normal_strength
        nmap.location = (-260, -240)
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    return mat


def set_smooth(obj):
    if obj.type != "MESH":
        return
    n = len(obj.data.polygons)
    if n > 0:
        obj.data.polygons.foreach_set("use_smooth", [True] * n)
    obj.data.update()


def add_organic_jitter(obj, amp=0.0012, freq=45.0, seed=0):
    """Apply subtle deterministic organic surface wobble so food never looks CAD-perfect."""
    if obj.type != "MESH":
        return
    for v in obj.data.vertices:
        p = v.co
        dx = math.sin(p.y * freq + seed * 1.7) * math.cos(p.z * freq * 1.3 + seed)
        dy = math.sin(p.z * freq + seed * 2.3) * math.cos(p.x * freq * 1.1 + seed)
        dz = math.sin(p.x * freq + seed * 3.1) * math.cos(p.y * freq * 1.2 + seed)
        v.co += Vector((dx * amp, dy * amp, dz * amp))
    obj.data.update()


def build_lathe(name, profile, segs=56, mat=None, location=(0, 0, 0)):
    bm = bmesh.new()
    rings = []
    for r_val, z_val in profile:
        if r_val < 1e-5:
            rings.append([bm.verts.new((0.0, 0.0, z_val))])
        else:
            ring = []
            for s in range(segs):
                a = 2.0 * math.pi * s / segs
                ring.append(bm.verts.new((r_val * math.cos(a), r_val * math.sin(a), z_val)))
            rings.append(ring)
    uv_layer = bm.loops.layers.uv.new("UVMap")
    n_prof = len(profile)
    for i in range(n_prof - 1):
        r0, r1 = rings[i], rings[i + 1]
        v0, v1 = i / float(n_prof - 1), (i + 1) / float(n_prof - 1)
        if len(r0) == 1 and len(r1) == segs:
            for s in range(segs):
                sn = (s + 1) % segs
                f = bm.faces.new((r0[0], r1[sn], r1[s]))
                for lp, uv in zip(f.loops, ((s/segs, v0), ((s+1)/segs, v1), (s/segs, v1))):
                    lp[uv_layer].uv = uv
        elif len(r0) == segs and len(r1) == 1:
            for s in range(segs):
                sn = (s + 1) % segs
                f = bm.faces.new((r0[s], r0[sn], r1[0]))
                for lp, uv in zip(f.loops, ((s/segs, v0), ((s+1)/segs, v0), (s/segs, v1))):
                    lp[uv_layer].uv = uv
        elif len(r0) == segs and len(r1) == segs:
            for s in range(segs):
                sn = (s + 1) % segs
                f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                for lp, uv in zip(f.loops, ((s/segs, v0), ((s+1)/segs, v0), ((s+1)/segs, v1), (s/segs, v1))):
                    lp[uv_layer].uv = uv
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    if mat:
        obj.data.materials.append(mat)
    set_smooth(obj)
    return obj


def render_studio_preview(out_png, cam_loc, target_loc, lens=52):
    """High-contrast warm restaurant showcase lighting preview render."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 768
    scene.render.resolution_y = 768
    scene.render.filepath = out_png

    world = bpy.data.worlds.new("ShowcaseWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.08, 0.06, 0.05, 1.0)
        bg.inputs["Strength"].default_value = 0.55

    # Warm overhead restaurant spotlight + soft side fill + crisp rim light
    key_d = bpy.data.lights.new("KeySpot", type="AREA")
    key_d.energy = 28.0
    key_d.size = 0.32
    key_d.color = (1.0, 0.93, 0.82)
    key = bpy.data.objects.new("KeySpot", key_d)
    key.location = (0.28, -0.34, 0.48)
    key.rotation_euler = (Vector(target_loc) - key.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(key)

    fill_d = bpy.data.lights.new("FillSoft", type="AREA")
    fill_d.energy = 8.0
    fill_d.size = 0.55
    fill_d.color = (0.85, 0.90, 1.0)
    fill = bpy.data.objects.new("FillSoft", fill_d)
    fill.location = (-0.38, -0.22, 0.30)
    fill.rotation_euler = (Vector(target_loc) - fill.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(fill)

    rim_d = bpy.data.lights.new("RimLight", type="AREA")
    rim_d.energy = 16.0
    rim_d.size = 0.25
    rim_d.color = (1.0, 0.86, 0.68)
    rim = bpy.data.objects.new("RimLight", rim_d)
    rim.location = (-0.08, 0.38, 0.34)
    rim.rotation_euler = (Vector(target_loc) - rim.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(rim)

    cam_d = bpy.data.cameras.new("PreviewCam")
    cam_d.lens = lens
    cam = bpy.data.objects.new("PreviewCam", cam_d)
    cam.location = cam_loc
    cam.rotation_euler = (Vector(target_loc) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam

    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    bpy.ops.render.render(write_still=True)

    for o in [key, fill, rim, cam]:
        bpy.data.objects.remove(o, do_unlink=True)


def export_godot_glb(out_glb):
    os.makedirs(os.path.dirname(out_glb), exist_ok=True)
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
    return os.path.getsize(out_glb) / 1024.0
