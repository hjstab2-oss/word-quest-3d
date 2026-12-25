"""
Word Quest 3D — Phase I-1: 3-Tier Automated Blender CLI Car Factory
Runs headlessly inside Blender 4.x / 5.x:
  blender --background --python tools/car_3d_pipeline/blender_car_factory.py -- \
      --catalog assets/data/iraqi_cars.json \
      --raw-dir raw_models \
      --out-dir tools/car_3d_pipeline/intermediate

Coordinate Standard (glTF export_yup=True):
  - Blender +Y -> glTF -Z (Car FRONT / headlights pointing away from chase camera)
  - Blender -Y -> glTF +Z (Car REAR / brake lights facing the chase camera)
  - Blender +Z -> glTF +Y (UP, bottom of all 4 tires resting strictly on Z=0 -> Y=0)
  - Centered at X=0, Y=0 (glTF X=0, Z=0)
  - Named wheels: wheel_fl, wheel_fr, wheel_rl, wheel_rr (pivots centered on wheel axles)
  - Named emissive materials: brake_lights, headlights
"""

import argparse
import json
import math
import os
import re
import sys
import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


# ---------------------------------------------------------------------------
# Per-Car Iraqi Vehicle Blueprints (Exact proportions, colors, signature trim)
# ---------------------------------------------------------------------------
CAR_BLUEPRINTS = {
    "car_qq": {
        "style": "hatchback",
        "length": 3.05,
        "width": 1.49,
        "height": 1.62,
        "wheel_r": 0.25,
        "wheel_w": 0.16,
        "ground_clear": 0.15,
        "color": "#98CEDC",
        "metallic": 0.30,
        "roughness": 0.22,
        "round_headlights": True,
        "dual_exhaust": False,
        "is_npc": False,
    },
    "car_elantra_2005": {
        "style": "modern_sedan",
        "length": 4.52,
        "width": 1.74,
        "height": 1.43,
        "wheel_r": 0.31,
        "wheel_w": 0.20,
        "ground_clear": 0.16,
        "color": "#A6323B",
        "metallic": 0.55,
        "roughness": 0.20,
        "black_trim_strip": True,
        "dual_exhaust": False,
        "is_npc": False,
    },
    "car_volvo_240": {
        "style": "boxy_sedan",
        "length": 4.79,
        "width": 1.72,
        "height": 1.44,
        "wheel_r": 0.31,
        "wheel_w": 0.20,
        "ground_clear": 0.17,
        "color": "#9C9688",
        "metallic": 0.65,
        "roughness": 0.24,
        "heavy_black_bumpers": True,
        "multiblock_taillights": True,
        "black_trim_strip": True,
        "dual_exhaust": False,
        "is_npc": False,
    },
    "car_sunny": {
        "style": "modern_sedan",
        "length": 4.47,
        "width": 1.71,
        "height": 1.45,
        "wheel_r": 0.30,
        "wheel_w": 0.19,
        "ground_clear": 0.16,
        "color": "#E2DFD5",
        "metallic": 0.35,
        "roughness": 0.18,
        "chrome_trunk_garnish": True,
        "dual_exhaust": False,
        "is_npc": False,
    },
    "car_optra": {
        "style": "modern_sedan",
        "length": 4.51,
        "width": 1.73,
        "height": 1.45,
        "wheel_r": 0.31,
        "wheel_w": 0.20,
        "ground_clear": 0.16,
        "color": "#2B69B5",
        "metallic": 0.65,
        "roughness": 0.18,
        "dual_exhaust": False,
        "is_npc": False,
    },
    "car_sonata": {
        "style": "modern_sedan",
        "length": 4.85,
        "width": 1.85,
        "height": 1.45,
        "wheel_r": 0.33,
        "wheel_w": 0.22,
        "ground_clear": 0.15,
        "color": "#6CA6CD",
        "metallic": 0.68,
        "roughness": 0.16,
        "sleek_roof": True,
        "chrome_trunk_garnish": True,
        "dual_exhaust": True,
        "is_npc": False,
    },
    "car_cherokee": {
        "style": "boxy_suv",
        "length": 4.28,
        "width": 1.77,
        "height": 1.66,
        "wheel_r": 0.36,
        "wheel_w": 0.23,
        "ground_clear": 0.23,
        "color": "#5C6B32",
        "metallic": 0.38,
        "roughness": 0.28,
        "roof_rack": True,
        "heavy_black_bumpers": True,
        "vertical_taillights": True,
        "jeep_grille": True,
        "dual_exhaust": False,
        "is_npc": False,
    },
    "car_tucson_2016": {
        "style": "crossover_suv",
        "length": 4.48,
        "width": 1.85,
        "height": 1.65,
        "wheel_r": 0.35,
        "wheel_w": 0.23,
        "ground_clear": 0.20,
        "color": "#F2F4F7",
        "metallic": 0.30,
        "roughness": 0.17,
        "black_cladding": True,
        "roof_rails": True,
        "rear_spoiler_top": True,
        "dual_exhaust": True,
        "is_npc": False,
    },
    "car_hilux": {
        "style": "pickup_truck",
        "length": 5.32,
        "width": 1.86,
        "height": 1.81,
        "wheel_r": 0.39,
        "wheel_w": 0.25,
        "ground_clear": 0.27,
        "color": "#F7F7F7",
        "metallic": 0.25,
        "roughness": 0.20,
        "roll_bar": True,
        "hilux_stripes": True,
        "chrome_rear_bumper": True,
        "vertical_taillights": True,
        "dual_exhaust": False,
        "is_npc": False,
    },
    "car_sorento": {
        "style": "crossover_suv",
        "length": 4.78,
        "width": 1.89,
        "height": 1.69,
        "wheel_r": 0.36,
        "wheel_w": 0.24,
        "ground_clear": 0.21,
        "color": "#1E2126",
        "metallic": 0.72,
        "roughness": 0.14,
        "roof_rails": True,
        "skid_plates": True,
        "vertical_taillights": True,
        "rear_spoiler_top": True,
        "dual_exhaust": True,
        "is_npc": False,
    },
    "car_charger": {
        "style": "muscle_sport",
        "length": 5.04,
        "width": 1.91,
        "height": 1.46,
        "wheel_r": 0.34,
        "wheel_w": 0.25,
        "ground_clear": 0.14,
        "color": "#E02828",
        "metallic": 0.62,
        "roughness": 0.15,
        "racing_stripes": True,
        "trunk_spoiler": True,
        "fullwidth_taillight": True,
        "dark_rims": True,
        "dual_exhaust": True,
        "is_npc": False,
    },
    "car_byd_seal": {
        "style": "fastback_ev",
        "length": 4.80,
        "width": 1.88,
        "height": 1.46,
        "wheel_r": 0.34,
        "wheel_w": 0.23,
        "ground_clear": 0.14,
        "color": "#4BC0E8",
        "metallic": 0.70,
        "roughness": 0.14,
        "panoramic_roof": True,
        "rear_diffuser": True,
        "thin_lightbar": True,
        "is_ev": True,
        "dual_exhaust": False,
        "is_npc": False,
    },
    "car_land_cruiser": {
        "style": "fullsize_suv",
        "length": 4.99,
        "width": 1.98,
        "height": 1.91,
        "wheel_r": 0.40,
        "wheel_w": 0.27,
        "ground_clear": 0.25,
        "color": "#F5F2EA",
        "metallic": 0.38,
        "roughness": 0.16,
        "roof_rails": True,
        "side_steps": True,
        "chrome_trunk_garnish": True,
        "chrome_grille": True,
        "rear_spoiler_top": True,
        "dual_exhaust": False,
        "is_npc": False,
    },
    # 4 Iraqi NPC Traffic Cars
    "npc_elantra_taxi": {
        "style": "iraqi_taxi",
        "length": 4.52,
        "width": 1.74,
        "height": 1.44,
        "wheel_r": 0.31,
        "wheel_w": 0.19,
        "ground_clear": 0.16,
        "color": "#F5B818",
        "secondary_color": "#FFFFFF",
        "metallic": 0.30,
        "roughness": 0.22,
        "taxi_beacon": True,
        "dual_exhaust": False,
        "is_npc": True,
    },
    "npc_saipa": {
        "style": "boxy_sedan",
        "length": 3.95,
        "width": 1.61,
        "height": 1.45,
        "wheel_r": 0.28,
        "wheel_w": 0.17,
        "ground_clear": 0.16,
        "color": "#F4F4F4",
        "metallic": 0.18,
        "roughness": 0.25,
        "black_trim_strip": True,
        "heavy_black_bumpers": True,
        "multiblock_taillights": True,
        "dual_exhaust": False,
        "is_npc": True,
    },
    "npc_peugeot_405": {
        "style": "boxy_sedan",
        "length": 4.41,
        "width": 1.70,
        "height": 1.41,
        "wheel_r": 0.30,
        "wheel_w": 0.19,
        "ground_clear": 0.16,
        "color": "#B8B2A4",
        "metallic": 0.55,
        "roughness": 0.24,
        "black_trim_strip": True,
        "wide_taillights": True,
        "dual_exhaust": False,
        "is_npc": True,
    },
    "npc_sportage": {
        "style": "crossover_suv",
        "length": 4.48,
        "width": 1.85,
        "height": 1.64,
        "wheel_r": 0.35,
        "wheel_w": 0.22,
        "ground_clear": 0.20,
        "color": "#E06A24",
        "metallic": 0.62,
        "roughness": 0.18,
        "black_cladding": True,
        "skid_plates": True,
        "roof_rails": True,
        "thin_lightbar": True,
        "dual_exhaust": True,
        "is_npc": True,
    },
}


# ---------------------------------------------------------------------------
# Material & Color Helpers (Compatible with Blender 3.6, 4.x & 5.3)
# ---------------------------------------------------------------------------
def hex_to_linear_rgba(hex_color, alpha=1.0):
    h = hex_color.lstrip("#")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0

    def srgb_to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return (srgb_to_lin(r), srgb_to_lin(g), srgb_to_lin(b), alpha)


def set_bsdf(bsdf, names, value):
    for n in names:
        if n in bsdf.inputs:
            bsdf.inputs[n].default_value = value
            return


def make_pbr_mat(
    name,
    hex_color,
    metallic=0.0,
    roughness=0.5,
    coat=0.0,
    emission_hex=None,
    emission_strength=0.0,
    alpha=1.0,
):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    set_bsdf(bsdf, ["Base Color"], hex_to_linear_rgba(hex_color, 1.0))
    set_bsdf(bsdf, ["Metallic"], metallic)
    set_bsdf(bsdf, ["Roughness"], roughness)
    if coat > 0:
        set_bsdf(bsdf, ["Coat Weight", "Clearcoat"], coat)
        set_bsdf(bsdf, ["Coat Roughness", "Clearcoat Roughness"], 0.08)
    if emission_hex and emission_strength > 0:
        set_bsdf(bsdf, ["Emission Color", "Emission"], hex_to_linear_rgba(emission_hex, 1.0))
        set_bsdf(bsdf, ["Emission Strength"], emission_strength)
    if alpha < 1.0:
        set_bsdf(bsdf, ["Alpha"], alpha)
        if hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
    return mat


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def set_smooth_shading(obj):
    if obj.type != "MESH":
        return
    mesh = obj.data
    for poly in mesh.polygons:
        poly.use_smooth = True


def count_scene_triangles():
    total = 0
    deps = bpy.context.evaluated_depsgraph_get()
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            eval_obj = obj.evaluated_get(deps)
            mesh = eval_obj.to_mesh()
            mesh.calc_loop_triangles()
            total += len(mesh.loop_triangles)
            eval_obj.to_mesh_clear()
    return total


def add_beveled_box(name, size_xyz, loc_xyz, mat, bevel_width=0.03, segments=2, rot_xyz=(0, 0, 0)):
    sx, sy, sz = size_xyz
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    if bevel_width > 0:
        max_b = min(sx, sy, sz) * 0.35
        bw = min(bevel_width, max_b)
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=bw,
            segments=segments,
            affect="EDGES",
            clamp_overlap=True,
        )
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector(loc_xyz)
    obj.rotation_euler = Euler(rot_xyz, "XYZ")
    obj.data.materials.append(mat)
    set_smooth_shading(obj)
    return obj


def add_sculpted_profile(name, half_width, profile_yz, mat, bevel_width=0.04, segments=2, top_taper_x=0.92):
    """
    Creates a smooth sculpted car hull or greenhouse from a 2D side silhouette
    profile_yz = [(y0, z0), (y1, z1), ...] extruded across [-half_width, +half_width]
    with subtle upper tumblehome taper and rounded bevels.
    """
    bm = bmesh.new()
    z_min = min(p[1] for p in profile_yz)
    z_max = max(p[1] for p in profile_yz)
    z_span = max(0.001, z_max - z_min)

    left_verts = []
    right_verts = []
    for y, z in profile_yz:
        z_frac = (z - z_min) / z_span
        taper = 1.0 - (1.0 - top_taper_x) * (z_frac ** 1.4)
        hw = half_width * taper
        left_verts.append(bm.verts.new((-hw, y, z)))
        right_verts.append(bm.verts.new((hw, y, z)))

    bm.verts.ensure_lookup_table()
    # Side caps
    bm.faces.new(left_verts)
    bm.faces.new(list(reversed(right_verts)))
    # Perimeter ribbon
    n = len(profile_yz)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([left_verts[i], right_verts[i], right_verts[j], left_verts[j]])

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    if bevel_width > 0:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=bevel_width,
            segments=segments,
            affect="EDGES",
            clamp_overlap=True,
        )

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    set_smooth_shading(obj)
    return obj


def create_wheel(name, center_xyz, radius, width, tire_mat, rim_mat, brake_disc_mat, is_npc=False):
    """
    Builds a single named wheel object (wheel_fl, wheel_fr, wheel_rl, wheel_rr)
    with its origin strictly centered on the axle so Three.js spins it cleanly!
    """
    bm = bmesh.new()
    seg = 16 if is_npc else 24

    # 1. Outer tire cylinder (material index 0)
    ret_tire = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=seg,
        radius1=radius,
        radius2=radius,
        depth=width,
        matrix=Matrix.Rotation(math.pi / 2.0, 4, "Y"),
    )
    tire_verts = ret_tire["verts"]
    tire_edges = list({e for v in tire_verts for e in v.link_edges})
    # Bevel tire shoulders for plump realistic rubber profile
    bmesh.ops.bevel(
        bm,
        geom=tire_edges,
        offset=min(width * 0.22, radius * 0.14),
        segments=2,
        affect="EDGES",
        clamp_overlap=True,
    )
    for f in bm.faces:
        f.material_index = 0

    # 2. Inner recessed alloy rim drum (material index 1)
    rim_r = radius * 0.64
    ret_rim = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=seg,
        radius1=rim_r,
        radius2=rim_r,
        depth=width * 1.03,
        matrix=Matrix.Rotation(math.pi / 2.0, 4, "Y"),
    )
    rim_vset = set(ret_rim["verts"])
    for f in bm.faces:
        if all(v in rim_vset for v in f.verts):
            f.material_index = 1

    # 3. 5-Spoke sculpted alloy spokes + center hub cap
    spoke_count = 5
    for i in range(spoke_count):
        ang = (2.0 * math.pi * i) / spoke_count
        rot_m = Matrix.Rotation(ang, 4, "X")
        spoke_m = rot_m @ Matrix.Translation((0.0, 0.0, rim_r * 0.48))
        ret_sp = bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(
            bm,
            vec=(width * 1.08, rim_r * 0.17, rim_r * 0.88),
            verts=ret_sp["verts"],
        )
        bmesh.ops.transform(bm, matrix=spoke_m, verts=ret_sp["verts"])
        sp_set = set(ret_sp["verts"])
        for f in bm.faces:
            if all(v in sp_set for v in f.verts):
                f.material_index = 1

    # Center hub cap (material index 2)
    ret_hub = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=12,
        radius1=rim_r * 0.24,
        radius2=rim_r * 0.24,
        depth=width * 1.12,
        matrix=Matrix.Rotation(math.pi / 2.0, 4, "Y"),
    )
    hub_set = set(ret_hub["verts"])
    for f in bm.faces:
        if all(v in hub_set for v in f.verts):
            f.material_index = 2

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector(center_xyz)
    obj.data.materials.append(tire_mat)
    obj.data.materials.append(rim_mat)
    obj.data.materials.append(brake_disc_mat)
    set_smooth_shading(obj)
    return obj


# ---------------------------------------------------------------------------
# Tier C: High-Craft Procedural Iraqi Car Builder
# ---------------------------------------------------------------------------
def build_procedural_car(car_id, bp):
    clear_scene()
    L = bp["length"]
    W = bp["width"]
    H = bp["height"]
    half_L = L * 0.5
    half_W = W * 0.5
    wheel_r = bp["wheel_r"]
    wheel_w = bp["wheel_w"]
    g_clear = bp["ground_clear"]
    style = bp["style"]
    is_npc = bp.get("is_npc", False)

    # Shared PBR Materials
    paint_mat = make_pbr_mat(
        f"paint_{car_id}",
        bp["color"],
        metallic=bp.get("metallic", 0.5),
        roughness=bp.get("roughness", 0.20),
        coat=0.85,
    )
    secondary_paint_mat = (
        make_pbr_mat(
            f"paint_secondary_{car_id}",
            bp["secondary_color"],
            metallic=0.25,
            roughness=0.22,
            coat=0.75,
        )
        if "secondary_color" in bp
        else paint_mat
    )
    glass_mat = make_pbr_mat("tinted_glass", "#0E1726", metallic=0.15, roughness=0.05, coat=1.0)
    dark_trim_mat = make_pbr_mat("dark_trim", "#1B1E24", metallic=0.10, roughness=0.55)
    matte_black_mat = make_pbr_mat("matte_black", "#121418", metallic=0.05, roughness=0.72)
    chrome_mat = make_pbr_mat("chrome_metal", "#E6ECF2", metallic=0.95, roughness=0.10)
    silver_skid_mat = make_pbr_mat("silver_skid", "#B4BEC8", metallic=0.75, roughness=0.28)
    tire_mat = make_pbr_mat("tire_rubber", "#181A1E", metallic=0.0, roughness=0.82)
    rim_mat = (
        make_pbr_mat("rim_dark", "#252930", metallic=0.85, roughness=0.22)
        if bp.get("dark_rims")
        else make_pbr_mat("rim_alloy", "#CFD6DF", metallic=0.88, roughness=0.18)
    )
    # Named emissive materials required by Three.js runtime!
    brake_mat = make_pbr_mat(
        "brake_lights",
        "#C80E0E",
        metallic=0.1,
        roughness=0.12,
        coat=0.8,
        emission_hex="#FF1414",
        emission_strength=2.2,
    )
    amber_light_mat = make_pbr_mat(
        "amber_signal",
        "#E69500",
        metallic=0.1,
        roughness=0.15,
        emission_hex="#FFA500",
        emission_strength=1.2,
    )
    headlight_mat = make_pbr_mat(
        "headlights",
        "#FFFDF0",
        metallic=0.1,
        roughness=0.06,
        coat=1.0,
        emission_hex="#FFF8D6",
        emission_strength=2.8,
    )
    plate_mat = make_pbr_mat("iraq_plate", "#F5F7FA", metallic=0.05, roughness=0.35)
    plate_blue_mat = make_pbr_mat("iraq_plate_blue", "#1B56B5", metallic=0.1, roughness=0.3)

    body_parts = []
    belt_z = g_clear + (H - g_clear) * (0.50 if "suv" in style or style == "pickup_truck" else 0.54)
    hood_z = belt_z - 0.04
    roof_z = H

    # ------------------------------------------------------------------
    # 1. Sculpted Main Body & Cabin Silhouette per Vehicle Archetype
    # ------------------------------------------------------------------
    if style == "hatchback":
        # Cute rounded Chery QQ 5-door hatchback
        lower_prof = [
            (-half_L * 0.96, g_clear + 0.03),
            (half_L * 0.94, g_clear + 0.02),
            (half_L * 1.00, g_clear + 0.22),
            (half_L * 0.95, hood_z - 0.06),
            (half_L * 0.52, belt_z),
            (-half_L * 0.90, belt_z + 0.04),
            (-half_L * 0.99, g_clear + 0.26),
        ]
        cabin_prof = [
            (-half_L * 0.88, belt_z - 0.02),
            (half_L * 0.48, belt_z - 0.02),
            (half_L * 0.14, roof_z),
            (-half_L * 0.68, roof_z),
        ]
        body_parts.append(add_sculpted_profile("body_lower", half_W, lower_prof, paint_mat, 0.08, 3, 0.95))
        body_parts.append(add_sculpted_profile("cabin_shell", half_W * 0.87, cabin_prof, paint_mat, 0.07, 3, 0.82))
        # Glass greenhouse inset slightly wider on sides, slightly narrower top
        glass_prof = [
            (-half_L * 0.84, belt_z + 0.03),
            (half_L * 0.44, belt_z + 0.03),
            (half_L * 0.12, roof_z - 0.07),
            (-half_L * 0.64, roof_z - 0.07),
        ]
        body_parts.append(add_sculpted_profile("cabin_glass", half_W * 0.885, glass_prof, glass_mat, 0.02, 1, 0.84))

    elif style in ("modern_sedan", "boxy_sedan", "muscle_sport", "iraqi_taxi"):
        is_boxy = style == "boxy_sedan"
        is_muscle = style == "muscle_sport"
        bevel_b = 0.035 if is_boxy else (0.055 if is_muscle else 0.065)
        front_slope = 0.96 if is_boxy else 0.90
        trunk_y = -half_L * (0.64 if is_boxy else 0.60)
        windshield_base_y = half_L * (0.36 if is_boxy else 0.34)
        roof_front_y = half_L * (0.14 if is_boxy else 0.06)
        roof_rear_y = -half_L * (0.48 if is_boxy else 0.40)

        lower_prof = [
            (-half_L * 0.97, g_clear + 0.03),
            (half_L * 0.95, g_clear + 0.02),
            (half_L * 1.00, g_clear + 0.24),
            (half_L * front_slope, hood_z),
            (windshield_base_y, belt_z),
            (trunk_y, belt_z + 0.01),
            (-half_L * 0.97, belt_z - 0.03),
            (-half_L * 1.00, g_clear + 0.26),
        ]
        cabin_prof = [
            (trunk_y - 0.04, belt_z - 0.02),
            (windshield_base_y + 0.02, belt_z - 0.02),
            (roof_front_y, roof_z),
            (roof_rear_y, roof_z),
        ]
        body_parts.append(add_sculpted_profile("body_lower", half_W, lower_prof, paint_mat, bevel_b, 2, 0.96))
        body_parts.append(add_sculpted_profile("cabin_shell", half_W * 0.86, cabin_prof, paint_mat, 0.045, 2, 0.82))

        glass_prof = [
            (trunk_y + 0.01, belt_z + 0.03),
            (windshield_base_y - 0.02, belt_z + 0.03),
            (roof_front_y - 0.04, roof_z - 0.065),
            (roof_rear_y + 0.04, roof_z - 0.065),
        ]
        body_parts.append(add_sculpted_profile("cabin_glass", half_W * 0.875, glass_prof, glass_mat, 0.015, 1, 0.84))

        # Iraqi Taxi two-tone white doors/sides
        if style == "iraqi_taxi":
            door_len = L * 0.44
            door_h = (belt_z - g_clear) * 0.72
            door_z = g_clear + door_h * 0.5 + 0.06
            for side in (-1.0, 1.0):
                body_parts.append(
                    add_beveled_box(
                        f"taxi_white_side_{'L' if side < 0 else 'R'}",
                        (0.05, door_len, door_h),
                        (side * (half_W - 0.005), -0.06, door_z),
                        secondary_paint_mat,
                        0.015,
                        1,
                    )
                )

    elif style == "fastback_ev":
        # BYD Seal ultra-sleek fastback electric sedan
        lower_prof = [
            (-half_L * 0.96, g_clear + 0.05),
            (half_L * 0.93, g_clear + 0.02),
            (half_L * 1.00, g_clear + 0.22),
            (half_L * 0.86, hood_z - 0.06),
            (half_L * 0.36, belt_z),
            (-half_L * 0.86, belt_z + 0.05),
            (-half_L * 0.99, g_clear + 0.30),
        ]
        cabin_prof = [
            (-half_L * 0.82, belt_z - 0.01),
            (half_L * 0.40, belt_z - 0.01),
            (half_L * 0.04, roof_z),
            (-half_L * 0.34, roof_z - 0.01),
        ]
        body_parts.append(add_sculpted_profile("body_lower", half_W, lower_prof, paint_mat, 0.075, 3, 0.94))
        body_parts.append(add_sculpted_profile("cabin_shell", half_W * 0.85, cabin_prof, paint_mat, 0.055, 2, 0.80))
        glass_prof = [
            (-half_L * 0.78, belt_z + 0.03),
            (half_L * 0.36, belt_z + 0.03),
            (half_L * 0.02, roof_z - 0.035),
            (-half_L * 0.33, roof_z - 0.04),
        ]
        body_parts.append(add_sculpted_profile("cabin_glass", half_W * 0.865, glass_prof, glass_mat, 0.02, 1, 0.82))
        # Panoramic dark glass roof panel
        body_parts.append(
            add_beveled_box(
                "panoramic_roof",
                (W * 0.62, L * 0.34, 0.04),
                (0.0, -L * 0.05, roof_z - 0.01),
                glass_mat,
                0.015,
                1,
            )
        )

    elif style in ("boxy_suv", "crossover_suv", "fullsize_suv"):
        is_boxy = style == "boxy_suv"
        is_full = style == "fullsize_suv"
        bev = 0.04 if is_boxy else 0.065
        windshield_base_y = half_L * (0.34 if is_boxy else 0.32)
        roof_front_y = half_L * (0.16 if is_boxy else 0.08)
        roof_rear_y = -half_L * (0.86 if is_boxy else (0.82 if is_full else 0.76))

        lower_prof = [
            (-half_L * 0.97, g_clear + 0.03),
            (half_L * 0.96, g_clear + 0.03),
            (half_L * 1.00, g_clear + 0.28),
            (half_L * (0.97 if is_boxy else 0.92), hood_z),
            (windshield_base_y, belt_z),
            (-half_L * 0.96, belt_z + 0.02),
            (-half_L * 1.00, g_clear + 0.28),
        ]
        cabin_prof = [
            (-half_L * 0.93, belt_z - 0.02),
            (windshield_base_y + 0.02, belt_z - 0.02),
            (roof_front_y, roof_z),
            (roof_rear_y, roof_z),
        ]
        body_parts.append(add_sculpted_profile("body_lower", half_W, lower_prof, paint_mat, bev, 2, 0.97))
        body_parts.append(add_sculpted_profile("cabin_shell", half_W * 0.90, cabin_prof, paint_mat, 0.045, 2, 0.87))
        glass_prof = [
            (-half_L * 0.89, belt_z + 0.04),
            (windshield_base_y - 0.02, belt_z + 0.04),
            (roof_front_y - 0.04, roof_z - 0.07),
            (roof_rear_y + 0.04, roof_z - 0.07),
        ]
        body_parts.append(add_sculpted_profile("cabin_glass", half_W * 0.915, glass_prof, glass_mat, 0.015, 1, 0.89))

    elif style == "pickup_truck":
        # Toyota Hilux Double-Cab Pickup with recessed open dark cargo bed
        bed_front_y = -half_L * 0.14
        windshield_base_y = half_L * 0.42
        lower_prof = [
            (-half_L * 0.98, g_clear + 0.03),
            (half_L * 0.95, g_clear + 0.03),
            (half_L * 1.00, g_clear + 0.30),
            (half_L * 0.94, hood_z),
            (windshield_base_y, belt_z),
            (-half_L * 0.97, belt_z + 0.02),
            (-half_L * 1.00, g_clear + 0.30),
        ]
        cab_prof = [
            (bed_front_y, belt_z - 0.02),
            (windshield_base_y + 0.02, belt_z - 0.02),
            (half_L * 0.20, roof_z),
            (bed_front_y + 0.06, roof_z),
        ]
        body_parts.append(add_sculpted_profile("body_lower", half_W, lower_prof, paint_mat, 0.055, 2, 0.97))
        body_parts.append(add_sculpted_profile("cabin_shell", half_W * 0.90, cab_prof, paint_mat, 0.05, 2, 0.87))
        glass_prof = [
            (bed_front_y + 0.04, belt_z + 0.04),
            (windshield_base_y - 0.02, belt_z + 0.04),
            (half_L * 0.16, roof_z - 0.07),
            (bed_front_y + 0.10, roof_z - 0.07),
        ]
        body_parts.append(add_sculpted_profile("cabin_glass", half_W * 0.915, glass_prof, glass_mat, 0.015, 1, 0.89))

        # Open black-lined cargo bed deck + inner walls
        bed_len = (bed_front_y - (-half_L * 0.93))
        bed_center_y = (bed_front_y + (-half_L * 0.93)) * 0.5
        body_parts.append(
            add_beveled_box(
                "cargo_bed_liner",
                (W * 0.80, bed_len * 0.92, 0.08),
                (0.0, bed_center_y, belt_z + 0.01),
                matte_black_mat,
                0.01,
                1,
            )
        )

    # ------------------------------------------------------------------
    # 2. Wheel Arch Wells, Side Mirrors & Door Pillars
    # ------------------------------------------------------------------
    wheelbase_front_y = half_L * (0.60 if style != "hatchback" else 0.62)
    wheelbase_rear_y = -half_L * (0.60 if style != "hatchback" else 0.62)
    wheel_x = half_W - wheel_w * 0.34

    # Dark wheel-arch inner liners & crisp fender arches
    for wy in (wheelbase_front_y, wheelbase_rear_y):
        for side in (-1.0, 1.0):
            body_parts.append(
                add_beveled_box(
                    f"arch_liner_{wy:.1f}_{side:.0f}",
                    (0.07, wheel_r * 2.15, wheel_r * 1.15),
                    (side * (half_W - 0.015), wy, wheel_r + 0.04),
                    matte_black_mat,
                    0.025,
                    1,
                )
            )

    # Side Mirrors
    mirror_y = half_L * 0.24
    mirror_z = belt_z + 0.06
    for side in (-1.0, 1.0):
        body_parts.append(
            add_beveled_box(
                f"mirror_{'L' if side < 0 else 'R'}",
                (0.16, 0.11, 0.09),
                (side * (half_W + 0.06), mirror_y, mirror_z),
                paint_mat if not bp.get("heavy_black_bumpers") else dark_trim_mat,
                0.025,
                2,
            )
        )

    # ------------------------------------------------------------------
    # 3. Front Grille, Bumpers, Headlights, Taillights & License Plates
    # ------------------------------------------------------------------
    bumper_mat = dark_trim_mat if bp.get("heavy_black_bumpers") else paint_mat
    front_bumper_y = half_L * 0.99
    rear_bumper_y = -half_L * 0.99
    bumper_z = g_clear + 0.16

    # Front & Rear Bumpers
    body_parts.append(
        add_beveled_box("front_bumper", (W * 0.98, 0.16, 0.22), (0.0, front_bumper_y, bumper_z), bumper_mat, 0.04, 2)
    )
    rear_b_mat = chrome_mat if bp.get("chrome_rear_bumper") else bumper_mat
    body_parts.append(
        add_beveled_box("rear_bumper", (W * 0.98, 0.16, 0.22), (0.0, rear_bumper_y, bumper_z), rear_b_mat, 0.04, 2)
    )

    # Front Grille (unless EV smooth nose)
    if not bp.get("is_ev"):
        grille_mat = chrome_mat if bp.get("chrome_grille") else matte_black_mat
        grille_h = 0.24 if ("suv" in style or style == "pickup_truck") else 0.16
        body_parts.append(
            add_beveled_box(
                "front_grille",
                (W * 0.46, 0.06, grille_h),
                (0.0, half_L * 0.99, bumper_z + 0.22),
                grille_mat,
                0.015,
                1,
            )
        )
        if bp.get("jeep_grille"):
            for slot in range(-3, 4):
                body_parts.append(
                    add_beveled_box(
                        f"jeep_slot_{slot}",
                        (0.04, 0.08, grille_h * 0.82),
                        (slot * (W * 0.062), half_L * 1.00, bumper_z + 0.22),
                        paint_mat,
                        0.006,
                        1,
                    )
                )

    # Headlights (named material: headlights)
    hl_z = bumper_z + 0.24
    hl_w = W * 0.18
    hl_h = 0.15 if bp.get("round_headlights") else 0.12
    for side in (-1.0, 1.0):
        body_parts.append(
            add_beveled_box(
                f"headlight_{'L' if side < 0 else 'R'}",
                (hl_w, 0.08, hl_h),
                (side * (half_W * 0.68), half_L * 0.98, hl_z),
                headlight_mat,
                0.035 if bp.get("round_headlights") else 0.02,
                2,
            )
        )

    # Rear Taillights (named material: brake_lights — dynamically glows in Three.js!)
    tl_z = bumper_z + (0.28 if ("suv" in style or style == "pickup_truck") else 0.25)
    if bp.get("fullwidth_taillight"):
        # Dodge Charger continuous racetrack LED taillight bar
        body_parts.append(
            add_beveled_box(
                "taillight_housing",
                (W * 0.90, 0.06, 0.17),
                (0.0, -half_L * 0.985, tl_z),
                matte_black_mat,
                0.015,
                1,
            )
        )
        body_parts.append(
            add_beveled_box(
                "taillight_racetrack_led",
                (W * 0.86, 0.08, 0.11),
                (0.0, -half_L * 0.995, tl_z),
                brake_mat,
                0.02,
                2,
            )
        )
    elif bp.get("thin_lightbar"):
        # BYD Seal / Kia Sportage sleek continuous LED lightbar
        body_parts.append(
            add_beveled_box(
                "taillight_lightbar",
                (W * 0.88, 0.07, 0.075),
                (0.0, -half_L * 0.995, tl_z + 0.02),
                brake_mat,
                0.015,
                2,
            )
        )
    elif bp.get("vertical_taillights"):
        # Cherokee / Hilux / Sorento vertical rear light pods
        for side in (-1.0, 1.0):
            body_parts.append(
                add_beveled_box(
                    f"taillight_vert_{'L' if side < 0 else 'R'}",
                    (W * 0.11, 0.08, 0.30),
                    (side * (half_W * 0.84), -half_L * 0.985, tl_z + 0.06),
                    brake_mat,
                    0.018,
                    2,
                )
            )
    else:
        # Classic / Modern horizontal taillights (+ amber blinker strip for Volvo/Saipa)
        tl_w = W * (0.27 if bp.get("wide_taillights") else 0.22)
        tl_h = 0.16 if bp.get("multiblock_taillights") else 0.13
        for side in (-1.0, 1.0):
            body_parts.append(
                add_beveled_box(
                    f"taillight_{'L' if side < 0 else 'R'}",
                    (tl_w, 0.08, tl_h),
                    (side * (half_W * 0.68), -half_L * 0.985, tl_z),
                    brake_mat,
                    0.016,
                    2,
                )
            )
            if bp.get("multiblock_taillights"):
                body_parts.append(
                    add_beveled_box(
                        f"amber_block_{'L' if side < 0 else 'R'}",
                        (tl_w * 0.34, 0.085, tl_h * 0.48),
                        (side * (half_W * 0.78), -half_L * 0.99, tl_z + tl_h * 0.26),
                        amber_light_mat,
                        0.008,
                        1,
                    )
                )

    # Rear Iraqi License Plate
    body_parts.append(
        add_beveled_box("rear_plate", (0.44, 0.04, 0.12), (0.0, -half_L * 1.00, bumper_z + 0.12), plate_mat, 0.008, 1)
    )
    body_parts.append(
        add_beveled_box("rear_plate_stripe", (0.08, 0.045, 0.12), (-0.18, -half_L * 1.003, bumper_z + 0.12), plate_blue_mat, 0.005, 1)
    )

    # ------------------------------------------------------------------
    # 4. Signature Iraqi Car Trim, Stripes, Spoilers, Roof Racks & Beacons
    # ------------------------------------------------------------------
    if bp.get("black_trim_strip"):
        for side in (-1.0, 1.0):
            body_parts.append(
                add_beveled_box(
                    f"side_trim_{'L' if side < 0 else 'R'}",
                    (0.04, L * 0.64, 0.055),
                    (side * (half_W + 0.005), 0.0, g_clear + 0.28),
                    dark_trim_mat,
                    0.008,
                    1,
                )
            )

    if bp.get("black_cladding"):
        for side in (-1.0, 1.0):
            body_parts.append(
                add_beveled_box(
                    f"cladding_{'L' if side < 0 else 'R'}",
                    (0.05, L * 0.78, 0.11),
                    (side * (half_W + 0.005), 0.0, g_clear + 0.08),
                    matte_black_mat,
                    0.015,
                    1,
                )
            )

    if bp.get("chrome_trunk_garnish"):
        body_parts.append(
            add_beveled_box(
                "chrome_garnish",
                (W * 0.48, 0.045, 0.04),
                (0.0, -half_L * 0.995, bumper_z + 0.26),
                chrome_mat,
                0.008,
                1,
            )
        )

    if bp.get("skid_plates"):
        body_parts.append(
            add_beveled_box("rear_skid", (W * 0.56, 0.09, 0.11), (0.0, -half_L * 1.00, g_clear + 0.06), silver_skid_mat, 0.015, 1)
        )
        body_parts.append(
            add_beveled_box("front_skid", (W * 0.56, 0.09, 0.11), (0.0, half_L * 1.00, g_clear + 0.06), silver_skid_mat, 0.015, 1)
        )

    if bp.get("rear_diffuser"):
        body_parts.append(
            add_beveled_box("rear_diffuser", (W * 0.72, 0.12, 0.13), (0.0, -half_L * 0.99, g_clear + 0.07), matte_black_mat, 0.02, 1)
        )

    if bp.get("roof_rails"):
        for side in (-1.0, 1.0):
            body_parts.append(
                add_beveled_box(
                    f"roof_rail_{'L' if side < 0 else 'R'}",
                    (0.05, L * 0.42, 0.055),
                    (side * (half_W * 0.68), -L * 0.14, roof_z + 0.025),
                    dark_trim_mat,
                    0.012,
                    1,
                )
            )

    if bp.get("roof_rack"):
        # Jeep Cherokee XJ full black roof rack
        for side in (-1.0, 1.0):
            body_parts.append(
                add_beveled_box(
                    f"rack_rail_{'L' if side < 0 else 'R'}",
                    (0.05, L * 0.48, 0.06),
                    (side * (half_W * 0.70), -L * 0.14, roof_z + 0.04),
                    matte_black_mat,
                    0.01,
                    1,
                )
            )
        for cy in (-L * 0.34, -L * 0.14, L * 0.06):
            body_parts.append(
                add_beveled_box(
                    f"rack_bar_{cy:.2f}",
                    (W * 0.70, 0.05, 0.04),
                    (0.0, cy, roof_z + 0.05),
                    matte_black_mat,
                    0.008,
                    1,
                )
            )

    if bp.get("side_steps"):
        for side in (-1.0, 1.0):
            body_parts.append(
                add_beveled_box(
                    f"side_step_{'L' if side < 0 else 'R'}",
                    (0.14, L * 0.44, 0.05),
                    (side * (half_W + 0.05), 0.0, g_clear + 0.04),
                    dark_trim_mat,
                    0.01,
                    1,
                )
            )

    if bp.get("rear_spoiler_top"):
        body_parts.append(
            add_beveled_box(
                "roof_spoiler",
                (W * 0.78, 0.18, 0.06),
                (0.0, -half_L * 0.86, roof_z - 0.02),
                paint_mat,
                0.018,
                1,
            )
        )

    if bp.get("trunk_spoiler"):
        # Dodge Charger matte-black trunk spoiler
        body_parts.append(
            add_beveled_box(
                "charger_spoiler_wing",
                (W * 0.84, 0.18, 0.05),
                (0.0, -half_L * 0.92, belt_z + 0.09),
                matte_black_mat,
                0.012,
                1,
            )
        )
        for side in (-1.0, 1.0):
            body_parts.append(
                add_beveled_box(
                    f"spoiler_strut_{'L' if side < 0 else 'R'}",
                    (0.06, 0.12, 0.09),
                    (side * (half_W * 0.56), -half_L * 0.91, belt_z + 0.04),
                    matte_black_mat,
                    0.008,
                    1,
                )
            )

    if bp.get("racing_stripes"):
        # Twin matte-black racing stripes over hood, roof, and trunk
        for side in (-1.0, 1.0):
            sx = side * 0.21
            body_parts.append(
                add_beveled_box(
                    f"stripe_hood_{side:.0f}",
                    (0.18, L * 0.30, 0.015),
                    (sx, half_L * 0.62, hood_z + 0.025),
                    matte_black_mat,
                    0.003,
                    1,
                    rot_xyz=(-0.05, 0.0, 0.0),
                )
            )
            body_parts.append(
                add_beveled_box(
                    f"stripe_roof_{side:.0f}",
                    (0.18, L * 0.24, 0.015),
                    (sx, -half_L * 0.17, roof_z + 0.006),
                    matte_black_mat,
                    0.003,
                    1,
                )
            )
            body_parts.append(
                add_beveled_box(
                    f"stripe_trunk_{side:.0f}",
                    (0.18, L * 0.20, 0.015),
                    (sx, -half_L * 0.78, belt_z + 0.015),
                    matte_black_mat,
                    0.003,
                    1,
                )
            )

    if bp.get("roll_bar"):
        # Toyota Hilux black sports roll bar behind cab
        rb_y = -half_L * 0.18
        for side in (-1.0, 1.0):
            body_parts.append(
                add_beveled_box(
                    f"rollbar_leg_{side:.0f}",
                    (0.07, 0.07, roof_z - belt_z),
                    (side * (half_W * 0.78), rb_y, (roof_z + belt_z) * 0.5),
                    matte_black_mat,
                    0.02,
                    1,
                )
            )
            body_parts.append(
                add_beveled_box(
                    f"rollbar_brace_{side:.0f}",
                    (0.06, 0.56, 0.06),
                    (side * (half_W * 0.78), rb_y - 0.26, belt_z + (roof_z - belt_z) * 0.45),
                    matte_black_mat,
                    0.015,
                    1,
                    rot_xyz=(0.72, 0.0, 0.0),
                )
            )
        body_parts.append(
            add_beveled_box(
                "rollbar_top",
                (W * 0.80, 0.07, 0.07),
                (0.0, rb_y, roof_z - 0.03),
                matte_black_mat,
                0.02,
                1,
            )
        )

    if bp.get("hilux_stripes"):
        red_stripe_mat = make_pbr_mat("hilux_red", "#D62828", metallic=0.2, roughness=0.28)
        grey_stripe_mat = make_pbr_mat("hilux_grey", "#6B7280", metallic=0.3, roughness=0.32)
        for side in (-1.0, 1.0):
            body_parts.append(
                add_beveled_box(
                    f"hilux_stripe_red_{side:.0f}",
                    (0.03, L * 0.66, 0.065),
                    (side * (half_W + 0.005), -0.10, belt_z - 0.16),
                    red_stripe_mat,
                    0.006,
                    1,
                )
            )
            body_parts.append(
                add_beveled_box(
                    f"hilux_stripe_grey_{side:.0f}",
                    (0.03, L * 0.62, 0.045),
                    (side * (half_W + 0.004), -0.10, belt_z - 0.23),
                    grey_stripe_mat,
                    0.005,
                    1,
                )
            )

    if bp.get("taxi_beacon"):
        # Glowing yellow & white Iraqi TAXI roof sign
        beacon_mat = make_pbr_mat(
            "taxi_beacon_glow",
            "#FFE047",
            metallic=0.05,
            roughness=0.18,
            emission_hex="#FFD52E",
            emission_strength=2.4,
        )
        body_parts.append(
            add_beveled_box("taxi_beacon_base", (0.42, 0.18, 0.04), (0.0, -0.05, roof_z + 0.02), dark_trim_mat, 0.01, 1)
        )
        body_parts.append(
            add_beveled_box("taxi_beacon_lamp", (0.38, 0.14, 0.11), (0.0, -0.05, roof_z + 0.085), beacon_mat, 0.025, 2)
        )

    # Exhaust Tips (Skip for BYD Seal EV)
    if not bp.get("is_ev"):
        exhaust_xs = (-half_W * 0.56, half_W * 0.56) if bp.get("dual_exhaust") else (half_W * 0.54,)
        for idx, ex in enumerate(exhaust_xs):
            body_parts.append(
                add_beveled_box(
                    f"exhaust_{idx}",
                    (0.09, 0.16, 0.07),
                    (ex, -half_L * 1.01, g_clear + 0.05),
                    chrome_mat,
                    0.02,
                    1,
                )
            )

    # Join all static body/trim parts into a single clean 'car_body' mesh (preserving multi-materials!)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in body_parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = body_parts[0]
    bpy.ops.object.join()
    body_obj = bpy.context.view_layer.objects.active
    body_obj.name = "car_body"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # ------------------------------------------------------------------
    # 5. Build 4 Separate Named Axle-Centered Wheels (wheel_fl/fr/rl/rr)
    # ------------------------------------------------------------------
    # In Blender (+Y forward, +X right, +Z up):
    #   wheel_fl = (-X, +Y), wheel_fr = (+X, +Y), wheel_rl = (-X, -Y), wheel_rr = (+X, -Y)
    wheel_specs = [
        ("wheel_fl", (-wheel_x, wheelbase_front_y, wheel_r)),
        ("wheel_fr", (wheel_x, wheelbase_front_y, wheel_r)),
        ("wheel_rl", (-wheel_x, wheelbase_rear_y, wheel_r)),
        ("wheel_rr", (wheel_x, wheelbase_rear_y, wheel_r)),
    ]
    for w_name, w_loc in wheel_specs:
        create_wheel(w_name, w_loc, wheel_r, wheel_w, tire_mat, rim_mat, dark_trim_mat, is_npc=is_npc)

    # Verify tire contact strictly on Z = 0
    enforce_ground_and_center(target_length=None, preserve_wheels=True)


# ---------------------------------------------------------------------------
# Tier A & Tier B Importers (Sketchfab Textured GLB / Untextured AI GLB)
# ---------------------------------------------------------------------------
JUNK_MESH_RE = re.compile(
    r"(^icosphere$|^uvsphere$|^sphere$|^plane$|^cube$|shadowcaster|_shadow$|"
    r"\bshadow\b|collision|collider|ground_plane|backdrop|skybox|floor_plane)",
    re.IGNORECASE,
)


def cleanup_imported_scene():
    for obj in list(bpy.context.scene.objects):
        if obj.type in ("CAMERA", "LIGHT", "SPEAKER", "LIGHT_PROBE"):
            bpy.data.objects.remove(obj, do_unlink=True)
            continue
        if obj.type == "MESH":
            nm = obj.name.lower()
            mat_names = " ".join(m.name for m in obj.data.materials if m).lower()
            # Strip giant flat ground planes, shadow/collision boxes, and untextured helper spheres (e.g. Cherokee Icosphere)
            dims = obj.dimensions
            is_ground = (dims.x > 12 or dims.y > 12) and dims.z < 0.08
            is_junk = bool(JUNK_MESH_RE.search(nm) or JUNK_MESH_RE.search(mat_names))
            is_empty_prim = (len(obj.data.materials) == 0 and any(k in nm for k in ("icosphere", "sphere", "cube", "plane")))
            if is_ground or is_junk or is_empty_prim:
                print(f"  [CLEANUP] Removed helper/junk mesh '{obj.name}'")
                bpy.data.objects.remove(obj, do_unlink=True)

    # Remove detached floating hubcaps sitting far outside any tire/wheel (e.g. BeamNG export glitch)
    bpy.context.view_layer.update()
    tire_ctrs = []
    hubcaps = []
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH" or not obj.data.vertices:
            continue
        nm = obj.name.lower()
        if "tire" in nm or "tyre" in nm:
            mn, mx = get_object_world_bounds(obj)
            tire_ctrs.append((mn + mx) * 0.5)
        elif "hubcap" in nm:
            hubcaps.append(obj)
    if tire_ctrs and hubcaps:
        for hc in hubcaps:
            mn, mx = get_object_world_bounds(hc)
            ctr = (mn + mx) * 0.5
            min_dist = min((ctr - tc).length for tc in tire_ctrs)
            if min_dist > 0.35:
                print(f"  [CLEANUP] Removed detached floating hubcap '{hc.name}' (dist={min_dist:.2f}m from nearest tire)")
                bpy.data.objects.remove(hc, do_unlink=True)


def flatten_all_scene_transforms():
    """
    Clears all parent hierarchy (keep_transform=True) and bakes world rotation/scale/location
    directly into mesh vertices so ZERO inherited Sketchfab parent node rotations or 0.01x scales remain,
    and removes leftover EMPTY hierarchy nodes.
    """
    bpy.context.view_layer.update()
    meshes = [o for o in list(bpy.context.scene.objects) if o.type == "MESH" and o.data.vertices]
    # Snapshot world matrices first before breaking any parent links
    saved_mw = {o: o.matrix_world.copy() for o in meshes}
    for o in meshes:
        mw = saved_mw[o]
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        o.data = o.data.copy()
        o.data.transform(mw)
        o.data.update()
    # Clean up unused empty parent containers
    for o in list(bpy.context.scene.objects):
        if o.type == "EMPTY":
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.update()


def compute_scene_bounds():
    bpy.context.view_layer.update()
    min_v = Vector((1e9, 1e9, 1e9))
    max_v = Vector((-1e9, -1e9, -1e9))
    found = False
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH" or not obj.data.vertices:
            continue
        found = True
        for corner in obj.bound_box:
            wc = obj.matrix_world @ Vector(corner)
            min_v.x = min(min_v.x, wc.x)
            min_v.y = min(min_v.y, wc.y)
            min_v.z = min(min_v.z, wc.z)
            max_v.x = max(max_v.x, wc.x)
            max_v.y = max(max_v.y, wc.y)
            max_v.z = max(max_v.z, wc.z)
    if not found:
        return Vector((0, 0, 0)), Vector((0, 0, 0))
    return min_v, max_v


def rotate_scene_yaw(yaw_deg):
    """Rotates all root objects around Blender's Z axis (up) by yaw_deg cleanly."""
    if abs(yaw_deg) < 1e-4:
        return
    bpy.context.view_layer.update()
    root_empty = bpy.data.objects.new("_yaw_root", None)
    bpy.context.collection.objects.link(root_empty)
    roots = [obj for obj in list(bpy.context.scene.objects) if obj != root_empty and obj.parent is None]
    for obj in roots:
        obj.parent = root_empty
    root_empty.rotation_euler = Euler((0.0, 0.0, math.radians(yaw_deg)), "XYZ")
    bpy.context.view_layer.update()

    # Clear parent while preserving exact world transforms
    saved_mw = {obj: obj.matrix_world.copy() for obj in roots}
    for obj in roots:
        obj.parent = None
        obj.matrix_world = saved_mw[obj]
    bpy.data.objects.remove(root_empty, do_unlink=True)
    bpy.context.view_layer.update()


def enforce_ground_and_center(
    target_length=None,
    preserve_wheels=False,
    yaw_deg=None,
    scale_mul=1.0,
):
    bpy.context.view_layer.update()
    min_v, max_v = compute_scene_bounds()
    dims = max_v - min_v
    if dims.length < 1e-4:
        return

    # 1. Apply explicit yaw_deg override BEFORE bounds normalization (and before Tier B masks),
    #    OR auto-detect sideways imported cars (X-width > Y-length) and rotate 90 deg.
    if yaw_deg is not None:
        rotate_scene_yaw(float(yaw_deg))
        min_v, max_v = compute_scene_bounds()
        dims = max_v - min_v
    elif target_length is not None and dims.x > dims.y * 1.10:
        rotate_scene_yaw(90.0)
        min_v, max_v = compute_scene_bounds()
        dims = max_v - min_v

    # 2. Scale proportionally to real-world car length * scale_mul, center X=0, Y=0, rest strictly on Z=0 (glTF Y=0)
    scale = ((target_length * scale_mul) / max(0.01, dims.y)) if target_length is not None else scale_mul
    center_x = (min_v.x + max_v.x) * 0.5
    center_y = (min_v.y + max_v.y) * 0.5
    bottom_z = min_v.z

    root_empty = bpy.data.objects.new("_norm_root", None)
    bpy.context.collection.objects.link(root_empty)
    roots = [obj for obj in list(bpy.context.scene.objects) if obj != root_empty and obj.parent is None]
    for obj in roots:
        obj.parent = root_empty
    bpy.context.view_layer.update()

    root_empty.scale = Vector((scale, scale, scale))
    root_empty.location = Vector((-center_x * scale, -center_y * scale, -bottom_z * scale))
    bpy.context.view_layer.update()

    saved_mw = {obj: obj.matrix_world.copy() for obj in roots}
    for obj in roots:
        obj.parent = None
        obj.matrix_world = saved_mw[obj]
    bpy.data.objects.remove(root_empty, do_unlink=True)
    bpy.context.view_layer.update()

    # For single-mesh/non-wheel-pivot imports, bake scale/rotation safely when single-level
    if not preserve_wheels:
        for obj in list(bpy.context.scene.objects):
            if obj.type == "MESH" and obj.parent is None:
                bpy.ops.object.select_all(action="DESELECT")
                obj.select_set(True)
                bpy.context.view_layer.objects.active = obj
                try:
                    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
                except Exception:
                    pass
                obj.select_set(False)
        bpy.context.view_layer.update()


def get_object_world_bounds(obj):
    min_v = Vector((1e9, 1e9, 1e9))
    max_v = Vector((-1e9, -1e9, -1e9))
    mw = obj.matrix_world
    if not obj.data or not obj.data.vertices:
        return Vector((0, 0, 0)), Vector((0, 0, 0))
    for corner in obj.bound_box:
        wc = mw @ Vector(corner)
        min_v.x = min(min_v.x, wc.x)
        min_v.y = min(min_v.y, wc.y)
        min_v.z = min(min_v.z, wc.z)
        max_v.x = max(max_v.x, wc.x)
        max_v.y = max(max_v.y, wc.y)
        max_v.z = max(max_v.z, wc.z)
    return min_v, max_v


def bake_mesh_world_transform(obj):
    """Detaches from parent and bakes world rotation/scale/location into mesh vertices cleanly."""
    if obj.parent is None and (obj.matrix_world - Matrix.Identity(4)).median_scale < 1e-6:
        # Fast no-op when already flattened at world identity (avoids O(N^2) view_layer updates on 1000+ mesh cars!)
        if obj.location.length < 1e-6 and sum(abs(a) for a in obj.rotation_euler) < 1e-6 and (obj.scale - Vector((1, 1, 1))).length < 1e-6:
            return
    bpy.context.view_layer.update()
    mw = obj.matrix_world.copy()
    obj.parent = None
    obj.matrix_world = mw
    obj.data = obj.data.copy()
    obj.data.transform(mw)
    obj.matrix_world = Matrix.Identity(4)
    bpy.context.view_layer.update()


def set_wheel_pivot_to_axle_center(obj):
    """Sets wheel mesh origin strictly to its exact bounding-box center (axle center) with identity rot/scale."""
    bake_mesh_world_transform(obj)
    verts = obj.data.vertices
    if not verts:
        return
    min_x = min(v.co.x for v in verts)
    max_x = max(v.co.x for v in verts)
    min_y = min(v.co.y for v in verts)
    max_y = max(v.co.y for v in verts)
    min_z = min(v.co.z for v in verts)
    max_z = max(v.co.z for v in verts)
    cx = (min_x + max_x) * 0.5
    cy = (min_y + max_y) * 0.5
    cz = (min_z + max_z) * 0.5
    shift = Vector((-cx, -cy, -cz))
    for v in verts:
        v.co += shift
    obj.data.update()
    obj.location = Vector((cx, cy, cz))
    obj.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
    obj.scale = Vector((1.0, 1.0, 1.0))
    bpy.context.view_layer.update()


HIDDEN_MECH_RE = re.compile(
    r"(disc_brake|brake_disc|brakedisk|brake_disk|change_brake|caliper|rotor|burrinho_freio|"
    r"engine|radiator|suspension|strut|coil|driveshaft|differential|underbody|"
    r"exhaust_pipe|muffler|fuel_tank|pedal|steering_column|brake_hub|brakepad|"
    r"halfshaft|swaybar|transmission|\bbreaks\b)",
    re.IGNORECASE,
)

WHEEL_MATCH_RE = re.compile(
    r"(wheel|tire|tyre|rim|sidewall|hub|alloy|spoke|kolo|gn6)",
    re.IGNORECASE,
)

WHEEL_EXCLUDE_RE = re.compile(
    r"(steering_wheel|steering|caliper|brake_disc|disc_brake|brakedisk|brake_disk|"
    r"change_brake|rotor|burrinho_freio|brake_hub|brakepad|strut|suspension|"
    r"wheelwell|wheelhouse|fender|bumper|mudflap|door|hood|trunk|roof|seat|"
    r"headlight|taillight|light|lamp|glass|window|grill|grille|licenseplate|licplate|_plate\b|\bplate\b|mirror|"
    r"aerial|carpaint|car_paint|car_body_paint|\bbody\b|skin_0|\bbreaks\b)",
    re.IGNORECASE,
)


def strip_hidden_mechanical_meshes(max_tris):
    """For high-poly Tier A models (>10 meshes and above budget), remove hidden mechanical/underbody parts safely."""
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and o.data.vertices]
    if len(meshes) <= 10 or count_scene_triangles() <= max_tris:
        return

    full_min, full_max = compute_scene_bounds()
    full_dims = full_max - full_min
    full_vol = max(1e-6, full_dims.x * full_dims.y * full_dims.z)

    candidates = []
    keepers = []
    for o in meshes:
        mat_names = " ".join(m.name for m in o.data.materials if m)
        is_mech = bool(HIDDEN_MECH_RE.search(o.name) or HIDDEN_MECH_RE.search(mat_names))
        if is_mech:
            candidates.append(o)
        else:
            keepers.append(o)

    if not candidates or not keepers:
        return

    # Safety guard: remaining meshes must cover >= 40% of exterior bounding box
    k_min = Vector((1e9, 1e9, 1e9))
    k_max = Vector((-1e9, -1e9, -1e9))
    for o in keepers:
        mn, mx = get_object_world_bounds(o)
        k_min.x, k_min.y, k_min.z = min(k_min.x, mn.x), min(k_min.y, mn.y), min(k_min.z, mn.z)
        k_max.x, k_max.y, k_max.z = max(k_max.x, mx.x), max(k_max.y, mx.y), max(k_max.z, mx.z)
    k_dims = k_max - k_min
    k_vol = max(0.0, k_dims.x * k_dims.y * k_dims.z)
    if k_vol / full_vol < 0.40:
        return

    removed_tris = 0
    for o in candidates:
        removed_tris += sum(max(0, len(p.vertices) - 2) for p in o.data.polygons)
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.update()
    print(f"  [MECH-STRIP] Removed {len(candidates)} hidden mechanical meshes ({removed_tris} tris)")


def _split_wheel_islands_bmesh(obj, min_v, W, L, H, half_w, half_l, is_kw, corner_boxes=None):
    """
    Lightning-fast O(V) in-memory bmesh spatial connected-component splitter.
    Groups faces connected via shared or welded (5mm) vertices so un-welded UV seams
    never explode into thousands of loose Blender objects!
    Returns dict: corner_name -> list of newly created Mesh objects for wheel islands removed from `obj`.
    """
    bake_mesh_world_transform(obj)
    mesh = obj.data
    if not mesh.polygons:
        return {}

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    # Build spatial vertex buckets (5mm cell) to bridge UV-split / un-welded vertices on rims & tires
    cell_to_faces = {}
    face_cells = []
    inv_cell = 1.0 / 0.006  # 6mm weld tolerance
    for fi, f in enumerate(bm.faces):
        fcells = set()
        for v in f.verts:
            co = v.co
            key = (int(round(co.x * inv_cell)), int(round(co.y * inv_cell)), int(round(co.z * inv_cell)))
            fcells.add(key)
            if key in cell_to_faces:
                cell_to_faces[key].append(fi)
            else:
                cell_to_faces[key] = [fi]
        face_cells.append(fcells)

    n_faces = len(bm.faces)
    visited = [False] * n_faces
    corner_face_indices = {
        "wheel_fl": [],
        "wheel_fr": [],
        "wheel_rl": [],
        "wheel_rr": [],
    }

    def corner_for_xy(cx, cy):
        if cx < 0 and cy > 0:
            return "wheel_fl"
        if cx >= 0 and cy > 0:
            return "wheel_fr"
        if cx < 0 and cy <= 0:
            return "wheel_rl"
        return "wheel_rr"

    for start_f in range(n_faces):
        if visited[start_f]:
            continue
        comp = []
        stack = [start_f]
        visited[start_f] = True
        min_x = min_y = min_z = 1e9
        max_x = max_y = max_z = -1e9
        while stack:
            fi = stack.pop()
            comp.append(fi)
            f = bm.faces[fi]
            for v in f.verts:
                co = v.co
                if co.x < min_x: min_x = co.x
                if co.y < min_y: min_y = co.y
                if co.z < min_z: min_z = co.z
                if co.x > max_x: max_x = co.x
                if co.y > max_y: max_y = co.y
                if co.z > max_z: max_z = co.z
            for key in face_cells[fi]:
                for nfi in cell_to_faces[key]:
                    if not visited[nfi]:
                        visited[nfi] = True
                        stack.append(nfi)

        sx = max_x - min_x
        sy = max_y - min_y
        sz = max_z - min_z
        cx = (min_x + max_x) * 0.5
        cy = (min_y + max_y) * 0.5
        cz = (min_z + max_z) * 0.5
        y_min_g = min_z - min_v.z
        y_max_g = max_z - min_v.z

        # Reject huge body / underbody / fender panels
        if sx > 0.38 * W or sy > 0.32 * L or sz > 0.56 * H:
            continue
        if max(sy, sz) < 0.06 * H and corner_boxes is None:
            continue

        # Never grab body-paint material faces into wheels
        comp_mats = {
            mesh.materials[bm.faces[fi].material_index].name
            for fi in comp
            if bm.faces[fi].material_index < len(mesh.materials) and mesh.materials[bm.faces[fi].material_index]
        }
        if comp_mats and all(WHEEL_EXCLUDE_RE.search(mn) for mn in comp_mats):
            continue

        cname = corner_for_xy(cx, cy)

        matched = False
        if corner_boxes is not None and cname in corner_boxes:
            # Secondary pass: grab ONLY nested rim/hub/spoke islands strictly inside the corner's tire cylinder
            bmn, bmx = corner_boxes[cname]
            tire_cy = (bmn.y + bmx.y) * 0.5
            tire_cz = (bmn.z + bmx.z) * 0.5
            tire_r = max(bmx.y - bmn.y, bmx.z - bmn.z) * 0.5
            isl_r = max(sy, sz) * 0.5
            radial_dist = math.hypot(cy - tire_cy, cz - tire_cz)
            if (
                min_x >= bmn.x - 0.03
                and max_x <= bmx.x + 0.03
                and (radial_dist + isl_r) <= tire_r * 1.08
                and radial_dist <= tire_r * 0.55
            ):
                matched = True
        else:
            # Primary pass: tall-SUV friendly outer lower wheel-well bounds + circular side-profile check
            max_y_lim = 0.56 * H
            min_y_lim = 0.26 * H if is_kw else 0.18 * H
            side_aspect = min(sy, sz) / max(1e-4, max(sy, sz))
            min_aspect = 0.45 if is_kw else 0.62
            if (
                y_max_g <= max_y_lim
                and y_min_g <= min_y_lim
                and side_aspect >= min_aspect
                and abs(cx) >= 0.24 * half_w
                and (0.15 * half_l <= abs(cy) <= 0.86 * half_l)
            ):
                matched = True

        if matched:
            corner_face_indices[cname].extend(comp)

    extracted_total = sum(len(v) for v in corner_face_indices.values())
    if extracted_total == 0:
        bm.free()
        return {}

    result_objs = {}
    all_remove = set()
    for cname, f_list in corner_face_indices.items():
        if not f_list:
            continue
        keep_set = set(f_list)
        all_remove.update(keep_set)

        # Duplicate mesh & keep only this corner's faces (100% preserves UVs, materials, normals!)
        new_mesh = mesh.copy()
        w_bm = bmesh.new()
        w_bm.from_mesh(new_mesh)
        w_bm.faces.ensure_lookup_table()
        del_faces = [f for i, f in enumerate(w_bm.faces) if i not in keep_set]
        if del_faces:
            bmesh.ops.delete(w_bm, geom=del_faces, context="FACES")
        w_bm.to_mesh(new_mesh)
        w_bm.free()

        w_obj = bpy.data.objects.new(f"_{cname}_part", new_mesh)
        bpy.context.collection.objects.link(w_obj)
        result_objs[cname] = [w_obj]

    # Remove extracted wheel faces from the source body mesh (or delete object if 100% extracted)
    if len(all_remove) >= n_faces:
        bm.free()
        bpy.data.objects.remove(obj, do_unlink=True)
    else:
        del_src = [bm.faces[i] for i in all_remove]
        bmesh.ops.delete(bm, geom=del_src, context="FACES")
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()

    return result_objs


def extract_tier_a_wheels():
    """
    Automatically detects and extracts the 4 wheels of a normalized Tier A car
    (-Z glTF = +Y Blender front, +Z glTF = -Y Blender rear, Y=0 glTF = Z=0 Blender ground)
    into dedicated named axle-centered objects: wheel_fl, wheel_fr, wheel_rl, wheel_rr.
    """
    bpy.context.view_layer.update()
    min_v, max_v = compute_scene_bounds()
    dims = max_v - min_v
    W = max(0.01, dims.x)
    L = max(0.01, dims.y)
    H = max(0.01, dims.z)
    half_w = W * 0.5
    half_l = L * 0.5

    def is_wheel_keyword(obj):
        if WHEEL_EXCLUDE_RE.search(obj.name):
            return False
        mat_names = " ".join(m.name for m in obj.data.materials if m)
        if WHEEL_EXCLUDE_RE.search(mat_names) and not WHEEL_MATCH_RE.search(obj.name):
            return False
        return bool(WHEEL_MATCH_RE.search(obj.name) or WHEEL_MATCH_RE.search(mat_names))

    def qualifies_as_wheel_part(obj, allow_nested_rim=False):
        if obj.type != "MESH" or not obj.data.vertices:
            return False
        if WHEEL_EXCLUDE_RE.search(obj.name):
            return False
        mat_names = " ".join(m.name for m in obj.data.materials if m)
        if mat_names and WHEEL_EXCLUDE_RE.search(mat_names) and not WHEEL_MATCH_RE.search(obj.name):
            return False
        mn, mx = get_object_world_bounds(obj)
        sz = mx - mn
        ctr = (mn + mx) * 0.5
        y_min_g = mn.z - min_v.z
        y_max_g = mx.z - min_v.z

        if sz.x > 0.38 * W or sz.y > 0.32 * L or sz.z > 0.56 * H:
            return False
        if max(sz.y, sz.z) < 0.08 * H:
            return False

        # Side-profile circularity check rejects stretched fenders, mudflaps, and body trim
        side_aspect = min(sz.y, sz.z) / max(1e-4, max(sz.y, sz.z))
        if not allow_nested_rim and side_aspect < 0.62:
            return False

        min_y_lim = 0.26 * H if allow_nested_rim else 0.18 * H
        if y_max_g > 0.56 * H or y_min_g > min_y_lim:
            return False
        if abs(ctr.x) < 0.24 * half_w:
            return False
        if not (0.15 * half_l <= abs(ctr.y) <= 0.86 * half_l):
            return False
        return True

    def corner_for_point(ctr):
        if ctr.x < 0 and ctr.y > 0:
            return "wheel_fl"
        if ctr.x >= 0 and ctr.y > 0:
            return "wheel_fr"
        if ctr.x < 0 and ctr.y <= 0:
            return "wheel_rl"
        return "wheel_rr"

    corners = {
        "wheel_fl": [],
        "wheel_fr": [],
        "wheel_rl": [],
        "wheel_rr": [],
    }
    corner_boxes = {}

    def record_wheel_obj(cname, o):
        corners[cname].append(o)
        mn, mx = get_object_world_bounds(o)
        if cname not in corner_boxes:
            corner_boxes[cname] = (mn.copy(), mx.copy())
        else:
            bmn, bmx = corner_boxes[cname]
            bmn.x, bmn.y, bmn.z = min(bmn.x, mn.x), min(bmn.y, mn.y), min(bmn.z, mn.z)
            bmx.x, bmx.y, bmx.z = max(bmx.x, mx.x), max(bmx.y, mx.y), max(bmx.z, mx.z)

    # 1. Claim already-separate single-corner wheel objects (tires/wheels first to anchor tight corner_boxes!)
    claimed = set()
    scene_objs = [o for o in list(bpy.context.scene.objects) if o.type == "MESH" and o.data.vertices]
    scene_objs.sort(key=lambda o: (0 if is_wheel_keyword(o) else 1))
    for o in scene_objs:
        kw = is_wheel_keyword(o)
        if qualifies_as_wheel_part(o, allow_nested_rim=kw):
            mn, mx = get_object_world_bounds(o)
            ctr = (mn + mx) * 0.5
            cname = corner_for_point(ctr)
            if kw:
                record_wheel_obj(cname, o)
                claimed.add(o)
            elif cname in corner_boxes:
                # Non-keyword separate part (e.g. rim/lugnuts): accept ONLY if strictly inside corner's tire cylinder!
                bmn, bmx = corner_boxes[cname]
                tire_cy = (bmn.y + bmx.y) * 0.5
                tire_cz = (bmn.z + bmx.z) * 0.5
                tire_r = max(bmx.y - bmn.y, bmx.z - bmn.z) * 0.5
                sz = mx - mn
                isl_r = max(sz.y, sz.z) * 0.5
                rdist = math.hypot(ctr.y - tire_cy, ctr.z - tire_cz)
                if (
                    mn.x >= bmn.x - 0.03
                    and mx.x <= bmx.x + 0.03
                    and (rdist + isl_r) <= tire_r * 1.08
                    and rdist <= tire_r * 0.55
                ):
                    corners[cname].append(o)
                    claimed.add(o)

    # 1b. If fewer than 4 corners found via keyword objects, allow non-keyword circular ground-touching wheel objects
    if len(corner_boxes) < 4:
        for o in scene_objs:
            if o in claimed:
                continue
            if qualifies_as_wheel_part(o, allow_nested_rim=False):
                mn, mx = get_object_world_bounds(o)
                ctr = (mn + mx) * 0.5
                cname = corner_for_point(ctr)
                if cname not in corner_boxes:
                    record_wheel_obj(cname, o)
                    claimed.add(o)

    # 2. If fewer than 4 corners were found as separate objects (e.g. combined tire/rim meshes),
    #    run fast in-memory bmesh spatial island extraction!
    if len(corner_boxes) < 4:
        candidates = []
        for o in list(bpy.context.scene.objects):
            if o in claimed or o.type != "MESH" or not o.data.vertices or WHEEL_EXCLUDE_RE.search(o.name):
                continue
            mn, mx = get_object_world_bounds(o)
            sz = mx - mn
            y_min_g = mn.z - min_v.z
            kw = is_wheel_keyword(o)
            if kw and (sz.x > 0.38 * W or sz.y > 0.32 * L):
                candidates.append((o, True))
            elif len(o.data.polygons) <= 60000 and y_min_g <= 0.20 * H and (sz.x > 0.38 * W or sz.y > 0.32 * L):
                candidates.append((o, False))

        candidates.sort(key=lambda item: (0 if item[1] else 1))
        for o, kw in candidates:
            if o.name not in bpy.data.objects:
                continue
            mat_names = " ".join(m.name for m in o.data.materials if m)
            if not kw and WHEEL_EXCLUDE_RE.search(mat_names):
                continue
            if not kw and len(corner_boxes) == 4:
                continue
            extracted = _split_wheel_islands_bmesh(o, min_v, W, L, H, half_w, half_l, kw, corner_boxes=None)
            for cname, parts in extracted.items():
                for part in parts:
                    record_wheel_obj(cname, part)
                    claimed.add(part)

    # Pass B: Grab any nested alloy rims/spokes/hubs strictly inside the detected 4 tire cylinders
    # (Runs even if tires were already separate objects, so combined rim meshes also spin with tires!)
    if corner_boxes:
        frozen_boxes = {k: (v[0].copy(), v[1].copy()) for k, v in corner_boxes.items()}
        for o in list(bpy.context.scene.objects):
            if o in claimed or o.type != "MESH" or not o.data.vertices or WHEEL_EXCLUDE_RE.search(o.name):
                continue
            mat_names = " ".join(m.name for m in o.data.materials if m)
            if WHEEL_EXCLUDE_RE.search(mat_names):
                continue
            mn, mx = get_object_world_bounds(o)
            sz = mx - mn
            # Single-object nested rim/hub inside a tire cylinder
            if sz.x <= 0.38 * W and sz.y <= 0.32 * L and sz.z <= 0.50 * H:
                ctr = (mn + mx) * 0.5
                cname = corner_for_point(ctr)
                if cname in frozen_boxes:
                    bmn, bmx = frozen_boxes[cname]
                    tire_cy = (bmn.y + bmx.y) * 0.5
                    tire_cz = (bmn.z + bmx.z) * 0.5
                    tire_r = max(bmx.y - bmn.y, bmx.z - bmn.z) * 0.5
                    isl_r = max(sz.y, sz.z) * 0.5
                    rdist = math.hypot(ctr.y - tire_cy, ctr.z - tire_cz)
                    if (
                        mn.x >= bmn.x - 0.03
                        and mx.x <= bmx.x + 0.03
                        and (rdist + isl_r) <= tire_r * 1.08
                        and rdist <= tire_r * 0.55
                    ):
                        corners[cname].append(o)
                        claimed.add(o)
                        continue
            # Combined multi-corner rim/spoke mesh (e.g. all 4 alloy rims in 1 mesh)
            if len(o.data.polygons) <= 60000 and (mn.z - min_v.z) <= 0.35 * H:
                # Fast AABB overlap reject against the 4 tire boxes (skips 99% of non-wheel meshes instantly!)
                overlaps_any = any(
                    mx.x >= bmn.x - 0.04 and mn.x <= bmx.x + 0.04
                    and mx.y >= bmn.y - 0.04 and mn.y <= bmx.y + 0.04
                    and mx.z >= bmn.z - 0.04 and mn.z <= bmx.z + 0.04
                    for bmn, bmx in frozen_boxes.values()
                )
                if not overlaps_any:
                    continue
                extracted = _split_wheel_islands_bmesh(o, min_v, W, L, H, half_w, half_l, False, corner_boxes=frozen_boxes)
                for cname, parts in extracted.items():
                    for part in parts:
                        corners[cname].append(part)
                        claimed.add(part)

    # 3. Join each corner's wheel parts into ONE clean multi-material object with exact axle-centered pivot
    extracted_count = 0
    for cname, objs in corners.items():
        valid_objs = [o for o in objs if o.name in bpy.data.objects and o.data.vertices]
        if not valid_objs:
            continue
        for o in valid_objs:
            bake_mesh_world_transform(o)
        bpy.ops.object.select_all(action="DESELECT")
        for o in valid_objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = valid_objs[0]
        if len(valid_objs) > 1:
            bpy.ops.object.join()
        w_obj = bpy.context.view_layer.objects.active
        w_obj.name = cname
        set_wheel_pivot_to_axle_center(w_obj)
        extracted_count += 1

    bpy.context.view_layer.update()
    print(f"  [WHEELS] Extracted {extracted_count}/4 axle-centered wheels: {[k for k, v in corners.items() if v]}")


def _get_mat_bsdf_and_image(mat):
    if not mat or not mat.use_nodes or not mat.node_tree:
        return None, None
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return None, None
    bc_in = bsdf.inputs.get("Base Color")
    img = None
    if bc_in and bc_in.is_linked:
        src = bc_in.links[0].from_node
        if src.type == "TEX_IMAGE" and src.image:
            img = src.image
    return bsdf, img


def _sample_image_cache(img):
    """Returns (width, height, pixels_list) cached-friendly for quick UV color sampling."""
    if not img or img.size[0] <= 0 or img.size[1] <= 0:
        return None
    return (int(img.size[0]), int(img.size[1]), list(img.pixels))


def _sample_uv_rgb(img_data, u, v):
    w, h, px = img_data
    x = min(w - 1, max(0, int((u % 1.0) * w)))
    y = min(h - 1, max(0, int((v % 1.0) * h)))
    idx = (y * w + x) * 4
    return (px[idx], px[idx + 1], px[idx + 2])


def normalize_tier_a_materials(car_id, default_hex):
    """
    Phase I-1.6 Unified Traffic-Racer Material Normalization:
      1. Identifies exterior body-paint material(s), renames/unifies them as 'car_body_paint',
         unlinks flat/baked solid diffuse textures on that slot, and applies consistent glossy
         clearcoat PBR (Metallic=0.30, Roughness=0.22, Coat=0.85, Base Color=default_hex).
      2. Normalizes glass/window materials to dark reflective tint (Roughness=0.08).
      3. Normalizes tire rubber materials to matte charcoal (Roughness=0.82).
    """
    paint_name_re = re.compile(
        r"(carpaint|car_paint|car_body_paint|mini_ev_base|pride_body|405_body|"
        r"1350010001_044|skin_0|base_color|\bbody\b|_body|body_|paint)",
        re.IGNORECASE,
    )
    exclude_mat_re = re.compile(
        r"(blackpaint|black_carp|underbody|glass|window|windshield|insulfilm|black|rubber|"
        r"tire|tyre|wheel|rim|sidewall|chrome|chrom|mirror|light|lamp|tail|brake|signal|"
        r"interior|inner|leather|leaather|carpet|seat|licenseplate|licplate|_plate\b|\bplate\b|aerial|susp|plastic|fabric|"
        r"chassis|shadow|collision|disc|rotor|exhaust|engine|headliner|dash|gauge|stitch|"
        r"speaker|badge|logo|grill|grille|metal|alumin|matte|pure_black|dark)",
        re.IGNORECASE,
    )
    glass_mat_re = re.compile(r"(glass|window|windshield|insulfilm|clearglass|iglass|d_glass)", re.IGNORECASE)
    glass_exclude_re = re.compile(r"(light_glass|glass_light|headlight|taillight|red_glass|redglass|orangeglass|orange_glass|signal|lamp)", re.IGNORECASE)
    tire_mat_re = re.compile(r"(tire|tyre|sidewall|rubber)", re.IGNORECASE)
    tire_exclude_re = re.compile(r"(tire_ring|tire_cover|tire_hub|tire_disk|tire_brake|hub|rim)", re.IGNORECASE)

    body_meshes = [
        o for o in bpy.context.scene.objects
        if o.type == "MESH" and o.data.vertices and not o.name.startswith("wheel_")
    ]
    if not body_meshes:
        return

    min_v, max_v = compute_scene_bounds()
    half_w = max(0.01, (max_v.x - min_v.x) * 0.5)
    half_l = max(0.01, (max_v.y - min_v.y) * 0.5)
    H = max(0.01, max_v.z - min_v.z)
    center = Vector(((min_v.x + max_v.x) * 0.5, (min_v.y + max_v.y) * 0.5, min_v.z + 0.45 * H))

    # Measure EXTERIOR outward-facing surface area per material on body panels (yg > 0.22 * H)
    mat_area = {}
    for o in body_meshes:
        mw = o.matrix_world
        rot3 = mw.to_3x3()
        mats = o.data.materials
        for p in o.data.polygons:
            if p.material_index >= len(mats):
                continue
            m = mats[p.material_index]
            if not m:
                continue
            wc = mw @ p.center
            yg = wc.z - min_v.z
            if yg < 0.20 * H:
                continue
            wn = (rot3 @ p.normal).normalized()
            rel = wc - center
            outward = rel.normalized().dot(wn) if rel.length > 1e-4 else 0.0
            on_envelope = (
                abs(wc.x) > 0.70 * half_w
                or abs(wc.y) > 0.70 * half_l
                or yg > 0.70 * H
            )
            if on_envelope and outward > 0.12:
                weight = 6.0
            elif outward > 0.08:
                weight = 1.0
            else:
                weight = 0.05
            mat_area[m] = mat_area.get(m, 0.0) + p.area * weight

    # 1. Prefer explicitly named exterior body-paint materials
    named_targets = sorted(
        [
            (mat_area[m], m)
            for m in mat_area.keys()
            if paint_name_re.search(m.name) and not exclude_mat_re.search(m.name)
        ],
        key=lambda kv: -kv[0],
    )
    # Keep primary + any secondary exterior body paint with >= 15% of primary's area
    targets = []
    if named_targets:
        top_area = named_targets[0][0]
        targets = [m for area, m in named_targets if area >= top_area * 0.15]

    # 2. Fallback: largest exterior-envelope opaque non-glass/non-rubber/non-chrome/non-black material
    if not targets:
        ranked = sorted(mat_area.items(), key=lambda kv: -kv[1])
        for m, area in ranked:
            if exclude_mat_re.search(m.name):
                continue
            bsdf, img = _get_mat_bsdf_and_image(m)
            if bsdf:
                alpha_in = bsdf.inputs.get("Alpha")
                if alpha_in and not alpha_in.is_linked and alpha_in.default_value < 0.85:
                    continue
                metal_in = bsdf.inputs.get("Metallic")
                rough_in = bsdf.inputs.get("Roughness")
                if (
                    metal_in and not metal_in.is_linked and metal_in.default_value > 0.85
                    and rough_in and not rough_in.is_linked and rough_in.default_value < 0.20
                ):
                    continue
                # Skip very dark flat charcoal/black trim materials when picking fallback body paint
                if img is None:
                    bc = bsdf.inputs.get("Base Color")
                    if bc:
                        r, g, b = bc.default_value[0], bc.default_value[1], bc.default_value[2]
                        if max(r, g, b) < 0.03 and default_hex.upper() not in ("#1E2126", "#1A1D24"):
                            continue
            targets = [m]
            break

    # Absolute last-resort fallback: pick #1 largest exterior-envelope non-glass/non-wheel material
    if not targets and mat_area:
        ranked = sorted(mat_area.items(), key=lambda kv: -kv[1])
        for m, _ in ranked:
            if not glass_mat_re.search(m.name) and not tire_mat_re.search(m.name):
                targets = [m]
                break

    # Create or configure the single unified 'car_body_paint' material
    if "car_body_paint" in bpy.data.materials:
        bpy.data.materials["car_body_paint"].name = "_old_car_body_paint"
    unified_paint = make_pbr_mat(
        "car_body_paint",
        default_hex,
        metallic=0.30,
        roughness=0.22,
        coat=0.85,
    )

    recolored_names = []
    for mat in targets:
        bsdf, img = _get_mat_bsdf_and_image(mat)
        is_palette = bool(
            img is not None
            and (
                (img.size[0] <= 64 and img.size[1] <= 64)
                or "palette" in img.name.lower()
                or "palette" in mat.name.lower()
            )
        )

        if is_palette:
            img_data = _sample_image_cache(img)
            if not img_data:
                continue
            swapped = 0
            for o in body_meshes:
                mats = list(o.data.materials)
                if mat not in mats or not o.data.uv_layers.active:
                    continue
                mat_idx = mats.index(mat)
                uv_data = o.data.uv_layers.active.data
                paint_slot = mats.index(unified_paint) if unified_paint in mats else None
                for p in o.data.polygons:
                    if p.material_index != mat_idx:
                        continue
                    u = sum(uv_data[li].uv.x for li in p.loop_indices) / len(p.loop_indices)
                    v = sum(uv_data[li].uv.y for li in p.loop_indices) / len(p.loop_indices)
                    r, g, b = _sample_uv_rgb(img_data, u, v)
                    if r >= 0.80 and g >= 0.80 and b >= 0.80:
                        if paint_slot is None:
                            o.data.materials.append(unified_paint)
                            paint_slot = len(o.data.materials) - 1
                        p.material_index = paint_slot
                        swapped += 1
            recolored_names.append(f"{mat.name}->car_body_paint(palette:{swapped}p)")
        else:
            # Map this exterior body-paint material slot directly to 'car_body_paint' on all body meshes
            old_name = mat.name
            for o in body_meshes:
                for idx, m in enumerate(list(o.data.materials)):
                    if m == mat:
                        o.data.materials[idx] = unified_paint
            recolored_names.append(f"{old_name}->car_body_paint")

    # Normalize Glass & Tire Materials across the entire vehicle for a crisp unified Traffic-Racer finish
    glass_count = 0
    tire_count = 0
    dark_glass_rgba = hex_to_linear_rgba("#121A26", 1.0)
    dark_tire_rgba = hex_to_linear_rgba("#1C1F24", 1.0)
    for m in list(bpy.data.materials):
        if m == unified_paint or m.name == "brake_lights":
            continue
        bsdf, img = _get_mat_bsdf_and_image(m)
        if bsdf is None:
            continue
        if glass_mat_re.search(m.name) and not glass_exclude_re.search(m.name):
            bc_in = bsdf.inputs.get("Base Color")
            if bc_in and bc_in.is_linked:
                for link in list(bc_in.links):
                    m.node_tree.links.remove(link)
            set_bsdf(bsdf, ["Base Color"], dark_glass_rgba)
            set_bsdf(bsdf, ["Metallic"], 0.15)
            set_bsdf(bsdf, ["Roughness"], 0.08)
            set_bsdf(bsdf, ["Coat Weight", "Clearcoat"], 0.90)
            set_bsdf(bsdf, ["Alpha"], 0.88)
            glass_count += 1
        elif tire_mat_re.search(m.name) and not tire_exclude_re.search(m.name):
            set_bsdf(bsdf, ["Metallic"], 0.0)
            set_bsdf(bsdf, ["Roughness"], 0.82)
            set_bsdf(bsdf, ["Coat Weight", "Clearcoat"], 0.0)
            if img is None:
                set_bsdf(bsdf, ["Base Color"], dark_tire_rgba)
            tire_count += 1

    print(f"  [PAINT] Unified 'car_body_paint' ({default_hex}): {recolored_names} | glass={glass_count}, tires={tire_count}")


def _attach_rear_brake_lens_strips(brake_mat, min_v, max_v):
    """
    Fallback for Sketchfab cars without a separate taillight slot:
    Samples the car's exact rear surface contour on the left & right lamp zones and mounts
    two sleek, flush-fitted 3D emissive red taillight lenses assigned 'brake_lights'.
    """
    half_w = max(0.01, (max_v.x - min_v.x) * 0.5)
    half_l = max(0.01, (max_v.y - min_v.y) * 0.5)
    H = max(0.01, max_v.z - min_v.z)

    # Sample actual rear-most surface Blender Y (most negative Y = glTF +Z) in the outer lamp height band
    body_meshes = [
        o for o in bpy.context.scene.objects
        if o.type == "MESH" and o.data.vertices and not o.name.startswith("wheel_")
    ]
    z_low = min_v.z + 0.36 * H
    z_high = min_v.z + 0.62 * H
    lamp_x_min = 0.42 * half_w
    lamp_x_max = 0.86 * half_w

    rear_ys = []
    rear_zs = []
    for o in body_meshes:
        mw = o.matrix_world
        for v in o.data.vertices:
            wc = mw @ v.co
            if (
                wc.y < -0.78 * half_l
                and (lamp_x_min <= abs(wc.x) <= lamp_x_max)
                and (z_low <= wc.z <= z_high)
            ):
                rear_ys.append(wc.y)
                rear_zs.append(wc.z)

    if rear_ys:
        rear_ys.sort()
        # Take near-extremum rear surface Y (5th percentile most negative Y) so strip sits flush outside body
        target_y = rear_ys[min(len(rear_ys) - 1, max(0, int(len(rear_ys) * 0.04)))] - 0.012
        target_z = min_v.z + 0.49 * H
    else:
        target_y = min_v.y - 0.01
        target_z = min_v.z + 0.48 * H

    lamp_w = half_w * 0.38
    lamp_h = max(0.09, H * 0.085)
    lamp_x = half_w * 0.66
    lenses = []
    for side, tag in ((-1.0, "L"), (1.0, "R")):
        lenses.append(
            add_beveled_box(
                f"brake_lens_{tag}",
                (lamp_w, 0.035, lamp_h),
                (side * lamp_x, target_y, target_z),
                brake_mat,
                0.012,
                1,
            )
        )
    return lenses


def tag_tier_a_brake_lights():
    """
    Phase I-1.6 Guaranteed 17/17 Rear Brake Lights (runs strictly AFTER orientation & flatten):
      - NEVER tags front grilles/emblems (strictly restricted to rear glTF zg > 0.65 * halfL).
      - Tier 1: Named red/tail/brake-light materials restricted to rear faces (zg > 0.65 * halfL).
      - Tier 2: Red-dominant UV/BSDF rear-facing faces (zg > 0.72 * halfL, nzg > 0.30).
      - Tier 3: Rear-facing lamp/light faces (zg > 0.88 * halfL, nzg > 0.40) OR flush-fitted rear lens strips.
    """
    tail_mat_re = re.compile(
        r"(taillight|tail_light|brake_light|brakelights|rear_light|stop_light|lamp_red|"
        r"red_glass|redglass|red_light|red_emiss|reflector_red|farol_2|_red$|\bred\b)",
        re.IGNORECASE,
    )
    tail_exclude_re = re.compile(
        r"(disc_brake|brake_disc|brakedisk|brake_disk|change_brake|caliper|brake_hub|brakepad|"
        r"handbrake|headlight|reverse|signal|orange|car_body_paint|body|paint|seat|leather|carpet|interior)",
        re.IGNORECASE,
    )
    generic_light_re = re.compile(r"(light|lamp|farol|lens)", re.IGNORECASE)

    brake_mat = bpy.data.materials.get("brake_lights")
    if brake_mat is None:
        brake_mat = make_pbr_mat(
            "brake_lights",
            "#C80E0E",
            metallic=0.10,
            roughness=0.12,
            coat=0.85,
            emission_hex="#FF1818",
            emission_strength=1.5,
        )

    min_v, max_v = compute_scene_bounds()
    half_w = max(0.01, (max_v.x - min_v.x) * 0.5)
    half_l = max(0.01, (max_v.y - min_v.y) * 0.5)
    H = max(0.01, max_v.z - min_v.z)

    body_meshes = [
        o for o in bpy.context.scene.objects
        if o.type == "MESH" and o.data.vertices and not o.name.startswith("wheel_")
    ]

    img_cache = {}
    tagged_polys = 0
    tagged_mats = set()

    # Tier 1 & Tier 2: Per-polygon scan STRICTLY at the REAR (zg > 0.65 * half_l) — zero front grille leaks!
    for o in body_meshes:
        mw = o.matrix_world
        rot3 = mw.to_3x3()
        mats = list(o.data.materials)
        uv_layer = o.data.uv_layers.active.data if o.data.uv_layers.active else None
        brake_slot = mats.index(brake_mat) if brake_mat in mats else None

        mat_info = []
        for m in mats:
            if not m or m == brake_mat or tail_exclude_re.search(m.name):
                mat_info.append((None, None, False, False))
                continue
            bsdf, img = _get_mat_bsdf_and_image(m)
            bc = tuple(bsdf.inputs["Base Color"].default_value[:3]) if (bsdf and "Base Color" in bsdf.inputs) else (0.5, 0.5, 0.5)
            is_tail_name = bool(tail_mat_re.search(m.name))
            is_gen_light = bool(generic_light_re.search(m.name))
            if img and img.name not in img_cache:
                img_cache[img.name] = _sample_image_cache(img)
            mat_info.append((bc, img_cache.get(img.name) if img else None, is_tail_name, is_gen_light))

        for p in o.data.polygons:
            if p.material_index >= len(mat_info):
                continue
            if brake_slot is not None and p.material_index == brake_slot:
                continue
            bc, img_data, is_tail_name, _ = mat_info[p.material_index]
            if bc is None:
                continue

            wc = mw @ p.center
            wn = (rot3 @ p.normal).normalized()
            yg = wc.z - min_v.z
            zg = -wc.y   # glTF +Z is REAR
            nzg = -wn.y  # glTF +Z normal faces REARWARD

            # Hard guard: NEVER tag anything forward of 65% rear half-length
            if zg <= 0.65 * half_l or yg < 0.18 * H or yg > 0.88 * H:
                continue

            matched = False
            if is_tail_name and nzg > -0.15:
                matched = True
            elif zg > 0.72 * half_l and nzg > 0.30:
                if img_data is not None and uv_layer is not None:
                    u = sum(uv_layer[li].uv.x for li in p.loop_indices) / len(p.loop_indices)
                    v = sum(uv_layer[li].uv.y for li in p.loop_indices) / len(p.loop_indices)
                    r, g, b = _sample_uv_rgb(img_data, u, v)
                    if r > 0.42 and r > g * 1.55 and r > b * 1.55:
                        matched = True
                else:
                    r, g, b = bc
                    if r > 0.35 and r > g * 1.65 and r > b * 1.65:
                        matched = True

            if matched:
                if brake_slot is None:
                    o.data.materials.append(brake_mat)
                    brake_slot = len(o.data.materials) - 1
                orig_m = mats[p.material_index] if p.material_index < len(mats) else None
                if orig_m:
                    tagged_mats.add(orig_m.name)
                p.material_index = brake_slot
                tagged_polys += 1

    # Tier 3a: If fewer than 8 polygons tagged, try rear-facing outer lamp/light faces at extreme rear
    if tagged_polys < 8:
        for o in body_meshes:
            mw = o.matrix_world
            rot3 = mw.to_3x3()
            mats = list(o.data.materials)
            brake_slot = mats.index(brake_mat) if brake_mat in mats else None
            for p in o.data.polygons:
                if p.material_index >= len(mats):
                    continue
                m = mats[p.material_index]
                if not m or m == brake_mat or tail_exclude_re.search(m.name):
                    continue
                if not generic_light_re.search(m.name):
                    continue
                wc = mw @ p.center
                wn = (rot3 @ p.normal).normalized()
                yg = wc.z - min_v.z
                zg = -wc.y
                nzg = -wn.y
                if (
                    zg > 0.86 * half_l
                    and nzg > 0.38
                    and (0.36 * half_w <= abs(wc.x) <= 0.94 * half_w)
                    and (0.32 * H <= yg <= 0.66 * H)
                ):
                    if brake_slot is None:
                        o.data.materials.append(brake_mat)
                        brake_slot = len(o.data.materials) - 1
                    p.material_index = brake_slot
                    tagged_mats.add(m.name)
                    tagged_polys += 1

    # Tier 3b: Guaranteed 17/17 fallback — mount sleek flush-fitted rear emissive taillight lens strips
    mode_tag = "detected"
    if tagged_polys < 6:
        lenses = _attach_rear_brake_lens_strips(brake_mat, min_v, max_v)
        tagged_polys += sum(len(l.data.polygons) for l in lenses)
        mode_tag = "fitted_rear_lens_strips"

    print(f"  [BRAKE] Tagged {tagged_polys} rear taillight polygons as 'brake_lights' ({mode_tag}, mats={sorted(tagged_mats)})")


def attach_iraqi_taxi_beacon():
    """
    Procedurally mounts a clean centered 3D glowing yellow-and-white TAXI roof beacon ('taxi_sign')
    flush on top of npc_elantra_taxi's roof.
    """
    min_v, max_v = compute_scene_bounds()
    half_w = max(0.01, (max_v.x - min_v.x) * 0.5)
    half_l = max(0.01, (max_v.y - min_v.y) * 0.5)

    # Measure exact roof-top Z right at the center crown of the roof
    roof_zs = []
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or not o.data.vertices or o.name.startswith("wheel_"):
            continue
        mw = o.matrix_world
        for v in o.data.vertices:
            wc = mw @ v.co
            if abs(wc.x) <= 0.28 * half_w and (-0.28 * half_l <= wc.y <= 0.22 * half_l):
                roof_zs.append(wc.z)
    roof_z = max(roof_zs) if roof_zs else max_v.z

    base_mat = make_pbr_mat("taxi_base_rubber", "#181B20", metallic=0.10, roughness=0.55)
    glow_mat = make_pbr_mat(
        "taxi_beacon_glow",
        "#FFE14D",
        metallic=0.05,
        roughness=0.14,
        coat=0.90,
        emission_hex="#FFD52E",
        emission_strength=2.6,
    )
    stripe_mat = make_pbr_mat(
        "taxi_beacon_white",
        "#FFFFFF",
        metallic=0.05,
        roughness=0.12,
        emission_hex="#FFFBE6",
        emission_strength=2.2,
    )

    # Center roof position: x=0, Blender y=-0.05 (glTF z=+0.05), resting flush on roof_z
    base = add_beveled_box("taxi_sign_base", (0.46, 0.17, 0.032), (0.0, -0.05, roof_z + 0.012), base_mat, 0.008, 1)
    lamp = add_beveled_box("taxi_sign_lamp", (0.42, 0.14, 0.115), (0.0, -0.05, roof_z + 0.082), glow_mat, 0.025, 2)
    face_f = add_beveled_box("taxi_sign_panel_f", (0.34, 0.016, 0.068), (0.0, -0.05 + 0.070, roof_z + 0.084), stripe_mat, 0.004, 1)
    face_r = add_beveled_box("taxi_sign_panel_r", (0.34, 0.016, 0.068), (0.0, -0.05 - 0.070, roof_z + 0.084), stripe_mat, 0.004, 1)

    bpy.ops.object.select_all(action="DESELECT")
    for part in (base, lamp, face_f, face_r):
        part.select_set(True)
    bpy.context.view_layer.objects.active = lamp
    bpy.ops.object.join()
    sign_obj = bpy.context.view_layer.objects.active
    sign_obj.name = "taxi_sign"
    bake_mesh_world_transform(sign_obj)
    print(f"  [TAXI] Mounted glowing 3D 'taxi_sign' roof beacon at roof_z={roof_z:.3f}m")


def decimate_if_over_budget(max_tris):
    tris = count_scene_triangles()
    if tris <= max_tris or tris == 0:
        return

    # 1. If individual extracted wheels are ultra-high-poly (e.g. 12k+ BeamNG wheels),
    #    decimate each wheel cleanly down to ~1,800 polys while preserving its axle-centered pivot.
    max_wheel_polys = 1800 if max_tris >= 30000 else 1000
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH" or not obj.name.startswith("wheel_"):
            continue
        pcount = len(obj.data.polygons)
        if pcount > max_wheel_polys:
            w_ratio = max(0.08, max_wheel_polys / float(pcount))
            mod = obj.modifiers.new(name="WheelBudgetDecimate", type="DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = w_ratio
            mod.use_collapse_triangulate = True
            bpy.context.view_layer.objects.active = obj
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception:
                obj.modifiers.remove(mod)

    # 2. Re-measure total triangles and decimate non-wheel meshes with >= 40 polygons
    tris = count_scene_triangles()
    if tris <= max_tris:
        return

    fixed_tris = 0
    decimatable = []
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        otris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
        if obj.name.startswith("wheel_") or obj.name in ("taxi_sign", "brake_lens_L", "brake_lens_R") or len(obj.data.polygons) < 40:
            fixed_tris += otris
        else:
            decimatable.append((obj, otris))

    dec_total = sum(t for _, t in decimatable)
    if dec_total <= 0:
        return

    target_dec = max(1500, int(max_tris * 0.92) - fixed_tris)
    ratio = max(0.04, min(0.98, target_dec / float(dec_total)))

    for obj, _ in decimatable:
        mod = obj.modifiers.new(name="BudgetDecimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = obj
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except Exception:
            obj.modifiers.remove(mod)


def apply_smart_pbr_to_untextured(car_id, bp, paint_hex_override=None):
    """
    Clean Tier B multi-material auto-coloring for untextured AI meshes (e.g. Hunyuan):
    Runs strictly AFTER yaw_deg + bounds normalization so glTF coords map cleanly:
      xg = wx,  yg = wz - min_z (0..H),  zg = -wy (-halfL front .. +halfL rear)
      nxg = wnx, nyg = wnz,              nzg = -wny
    """
    paint_hex = paint_hex_override or bp["color"]
    paint_mat = make_pbr_mat(
        f"paint_{car_id}",
        paint_hex,
        metallic=0.35,
        roughness=0.22,
        coat=0.80,
    )
    glass_mat = make_pbr_mat(
        "tinted_glass",
        "#0E1726",
        metallic=0.15,
        roughness=0.06,
        coat=1.0,
    )
    tire_mat = make_pbr_mat(
        "tire_rubber",
        "#181A1E",
        metallic=0.0,
        roughness=0.84,
    )
    brake_mat = make_pbr_mat(
        "brake_lights",
        "#C80E0E",
        metallic=0.1,
        roughness=0.12,
        coat=0.8,
        emission_hex="#FF1414",
        emission_strength=2.2,
    )
    headlight_mat = make_pbr_mat(
        "headlights",
        "#FFFDF0",
        metallic=0.1,
        roughness=0.06,
        coat=1.0,
        emission_hex="#FFF8D6",
        emission_strength=2.6,
    )

    min_v, max_v = compute_scene_bounds()
    half_w = max(0.01, (max_v.x - min_v.x) * 0.5)
    half_l = max(0.01, (max_v.y - min_v.y) * 0.5)
    H = max(0.01, max_v.z - min_v.z)

    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        mesh = obj.data
        mesh.materials.clear()
        for m in (paint_mat, glass_mat, tire_mat, brake_mat, headlight_mat):
            mesh.materials.append(m)

        mw = obj.matrix_world
        rot3 = mw.to_3x3()
        for poly in mesh.polygons:
            wc = mw @ poly.center
            wn = (rot3 @ poly.normal).normalized()

            # Exact glTF coordinate frame (Y up, -Z front, +Z rear)
            xg = wc.x
            yg = wc.z - min_v.z
            zg = -wc.y
            nxg = wn.x
            nyg = wn.z
            nzg = -wn.y
            abs_x = abs(xg)

            # 1. Compact left/right Rear Taillight clusters ONLY (brake_lights)
            if (
                zg > 0.94 * half_l
                and (0.36 * H <= yg <= 0.56 * H)
                and (0.42 * half_w <= abs_x <= 0.90 * half_w)
                and nzg > 0.55
            ):
                poly.material_index = 3  # brake_lights

            # 2. Compact left/right Front Headlight clusters ONLY (headlights)
            elif (
                zg < -0.94 * half_l
                and (0.36 * H <= yg <= 0.56 * H)
                and (0.45 * half_w <= abs_x <= 0.90 * half_w)
                and nzg < -0.55
            ):
                poly.material_index = 4  # headlights

            # 3. Tires & Lower Undercarriage ONLY (never side doors / upper fenders)
            elif yg < 0.26 * H or (
                yg < 0.33 * H
                and (0.42 * half_l <= abs(zg) <= 0.78 * half_l)
                and abs_x > 0.80 * half_w
                and nyg < 0.30
            ):
                poly.material_index = 2  # tire_rubber

            # 4. Tinted Windows (Strict Cabin Greenhouse inset from outer doors/fenders, excluding flat roof)
            elif (
                (0.54 * H <= yg <= 0.88 * H)
                and (abs_x < 0.86 * half_w)
                and (-0.38 * half_l <= zg <= 0.52 * half_l)
                and (abs(nzg) > 0.25 or abs(nxg) > 0.45)
                and (nyg <= 0.78)
            ):
                poly.material_index = 1  # tinted_glass

            # 5. Glossy Metallic Body Paint (Default)
            else:
                poly.material_index = 0  # paint

        set_smooth_shading(obj)


def resize_scene_images(max_dim):
    """Unlink empty/0x0 images and downscale valid textures proportionally to max_dim (512 player / 256 NPC)."""
    bad_images = []
    for img in list(bpy.data.images):
        try:
            w, h = int(img.size[0]), int(img.size[1])
            if w <= 0 or h <= 0:
                bad_images.append(img)
                continue
            if w > max_dim or h > max_dim:
                scale = float(max_dim) / float(max(w, h))
                nw = max(16, int(round(w * scale)))
                nh = max(16, int(round(h * scale)))
                img.scale(nw, nh)
                img.pack()
        except Exception as exc:
            print(f"[WARN] Could not scale image {img.name}: {exc}")
            bad_images.append(img)

    if bad_images:
        bad_set = set(bad_images)
        for mat in bpy.data.materials:
            if not mat.use_nodes or not mat.node_tree:
                continue
            for node in list(mat.node_tree.nodes):
                if node.type == "TEX_IMAGE" and node.image in bad_set:
                    node.image = None
                    for out in node.outputs:
                        for link in list(out.links):
                            mat.node_tree.links.remove(link)
        for img in bad_images:
            try:
                bpy.data.images.remove(img, do_unlink=True)
            except Exception:
                pass


def join_fragmented_body_meshes():
    """
    When a Sketchfab/SketchUp car has dozens or hundreds of tiny static body meshes (e.g. Hilux 1,190 meshes,
    Sorento 450 meshes), join all non-wheel body meshes into ONE clean multi-material 'car_body' mesh.
    This speeds up decimation/export by 100x AND cuts mobile GPU draw calls dramatically while keeping
    wheel_fl, wheel_fr, wheel_rl, wheel_rr completely separate!
    """
    body_meshes = [
        o for o in list(bpy.context.scene.objects)
        if o.type == "MESH" and o.data.vertices and not o.name.startswith("wheel_")
    ]
    if len(body_meshes) <= 25:
        return
    bpy.ops.object.select_all(action="DESELECT")
    for o in body_meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = body_meshes[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = "car_body"
    bpy.context.view_layer.update()
    print(f"  [JOIN] Merged {len(body_meshes)} fragmented static body meshes into 1 multi-material 'car_body'", flush=True)


def process_car(car_id, bp, raw_dir, out_dir, override=None):
    override = override or {}
    yaw_deg = override.get("yaw_deg", None)
    scale_mul = float(override.get("scale_mul", 1.0))
    paint_hex_override = override.get("paint_hex", None)

    max_tris = 20000 if bp.get("is_npc") else 45000
    max_tex = 256 if bp.get("is_npc") else 512
    sketchfab_path = os.path.join(raw_dir, "sketchfab", f"{car_id}.glb")
    untextured_path = os.path.join(raw_dir, "untextured", f"{car_id}.glb")

    if os.path.isfile(sketchfab_path):
        # Tier A (Phase I-1.6):
        # 1. Clean helper/shadow/collision/icosphere/floating-hubcap junk
        # 2. Apply yaw_deg + real-world scale + Y=0 grounding
        # 3. Flatten ALL Sketchfab parent hierarchy transforms into clean world axes (zero inherited rotation!)
        # 4. Strip hidden mechanicals (rotors/calipers/underbody) if high-poly
        # 5. Extract 4 clean axle-centered wheels (wheel_fl/fr/rl/rr)
        # 6. Normalize materials: unified 'car_body_paint' + dark tinted glass + matte charcoal tires
        # 7. Tag guaranteed rear-only 'brake_lights' (+ Iraqi TAXI roof beacon for npc_elantra_taxi)
        # 8. Decimate cleanly to triangle budget & resize valid images
        tier = "Sketchfab"
        clear_scene()
        bpy.ops.import_scene.gltf(filepath=sketchfab_path)
        cleanup_imported_scene()
        enforce_ground_and_center(
            target_length=bp["length"],
            preserve_wheels=True,
            yaw_deg=yaw_deg,
            scale_mul=scale_mul,
        )
        flatten_all_scene_transforms()
        strip_hidden_mechanical_meshes(max_tris)
        extract_tier_a_wheels()
        join_fragmented_body_meshes()
        default_hex = paint_hex_override or bp.get("color", "#3B82F6")
        normalize_tier_a_materials(car_id, default_hex)
        tag_tier_a_brake_lights()
        if override.get("taxi_beacon") or car_id == "npc_elantra_taxi":
            attach_iraqi_taxi_beacon()
        decimate_if_over_budget(max_tris)
        resize_scene_images(max_tex)
    elif os.path.isfile(untextured_path):
        # Tier B: Apply yaw_deg & normalize bounds BEFORE running strict face masks!
        tier = "Untextured"
        clear_scene()
        bpy.ops.import_scene.gltf(filepath=untextured_path)
        cleanup_imported_scene()
        enforce_ground_and_center(
            target_length=bp["length"],
            preserve_wheels=False,
            yaw_deg=yaw_deg,
            scale_mul=scale_mul,
        )
        decimate_if_over_budget(max_tris)
        apply_smart_pbr_to_untextured(car_id, bp, paint_hex_override=paint_hex_override)
    else:
        tier = "Procedural"
        bp_use = dict(bp)
        if paint_hex_override:
            bp_use["color"] = paint_hex_override
        build_procedural_car(car_id, bp_use)
        if yaw_deg is not None or abs(scale_mul - 1.0) > 1e-4:
            enforce_ground_and_center(
                target_length=None,
                preserve_wheels=True,
                yaw_deg=yaw_deg,
                scale_mul=scale_mul,
            )

    tris = count_scene_triangles()
    out_glb = os.path.join(out_dir, f"{car_id}.glb")
    os.makedirs(out_dir, exist_ok=True)

    # IMPORTANT: Always use AUTO (PNG/JPEG, NEVER WEBP) in Blender intermediate GLB so 1-channel textures
    # like disc_brake_m.001 never fail OpenImageIO WebP encoding. compress_cars.mjs handles WebP!
    export_kwargs = dict(
        filepath=out_glb,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_normals=True,
        export_texcoords=True,
        export_cameras=False,
        export_lights=False,
        export_animations=False,
    )
    gltf_props = bpy.ops.export_scene.gltf.get_rna_type().properties
    if "export_image_format" in gltf_props:
        export_kwargs["export_image_format"] = "AUTO"
    if "export_image_add_webp" in gltf_props:
        export_kwargs["export_image_add_webp"] = False

    bpy.ops.export_scene.gltf(**export_kwargs)

    size_kb = os.path.getsize(out_glb) / 1024.0
    print(f"[FACTORY] {car_id:18s} | Tier={tier:10s} | Yaw={str(yaw_deg if yaw_deg is not None else 'auto'):>4s} | Tris={tris:6d} | Raw={size_kb:6.1f} KB")
    return {
        "id": car_id,
        "tier": tier,
        "yaw_deg": yaw_deg if yaw_deg is not None else 0,
        "is_npc": bool(bp.get("is_npc", False)),
        "triangles_raw": tris,
        "raw_kb": round(size_kb, 1),
        "length_m": bp["length"],
        "color": paint_hex_override or bp["color"],
    }


def main():
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []

    parser = argparse.ArgumentParser(description="Word Quest 3D Blender CLI Car Factory")
    parser.add_argument("--catalog", default="assets/data/iraqi_cars.json")
    parser.add_argument("--raw-dir", default="raw_models")
    parser.add_argument("--out-dir", default="tools/car_3d_pipeline/intermediate")
    parser.add_argument("--overrides", default="tools/car_3d_pipeline/car_overrides.json")
    parser.add_argument("--only", default="", help="Optional comma-separated car IDs")
    args = parser.parse_args(argv)

    with open(args.catalog, "r", encoding="utf-8") as f:
        catalog = json.load(f)

    overrides = {}
    if args.overrides and os.path.isfile(args.overrides):
        with open(args.overrides, "r", encoding="utf-8") as f:
            raw_ov = json.load(f)
            if isinstance(raw_ov, dict):
                overrides = {k: v for k, v in raw_ov.items() if isinstance(v, dict)}

    ordered_ids = [c["id"] for c in catalog.get("cars", [])] + [
        n["id"] for n in catalog.get("npc_traffic", [])
    ]
    if args.only.strip():
        filter_set = {x.strip() for x in args.only.split(",") if x.strip()}
        ordered_ids = [cid for cid in ordered_ids if cid in filter_set]

    manifest = []
    for cid in ordered_ids:
        bp = CAR_BLUEPRINTS.get(cid)
        if bp is None:
            bp = {
                "style": "modern_sedan",
                "length": 4.5,
                "width": 1.78,
                "height": 1.46,
                "wheel_r": 0.31,
                "wheel_w": 0.20,
                "ground_clear": 0.16,
                "color": "#3B82F6",
                "is_npc": cid.startswith("npc_"),
            }
        manifest.append(
            process_car(cid, bp, args.raw_dir, args.out_dir, override=overrides.get(cid))
        )

    manifest_path = os.path.join(args.out_dir, "build_manifest.json")
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"[FACTORY] Completed {len(manifest)} cars -> {args.out_dir}")


if __name__ == "__main__":
    main()
