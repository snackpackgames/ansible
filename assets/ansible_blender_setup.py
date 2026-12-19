"""
Ansible — Blender PS1 Low-Poly Character Setup & Blockout Script
Compatible with Blender 3.6+ and 4.x.

Usage inside Blender:
  1. Open Blender -> Scripting workspace -> Open this file.
  2. Set `ACTIVE_CHARACTER` and `TURNAROUND_IMAGE_PATH` in the CONFIG section below.
  3. Click "Run Script".

Usage from CLI:
  blender --python ansible_blender_setup.py -- --character indemnitor --sheet /path/to/turnaround.jpg
"""

import argparse
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

# ==============================================================================
# CONFIG — Edit these when running inside Blender's Scripting tab
# ==============================================================================
ACTIVE_CHARACTER = "signal_mystic"  # Options: signal_mystic, cyber_drifter, indemnitor, model_y33_h4w
TURNAROUND_IMAGE_PATH = ""          # Path to your 16:9 Front/Side/Back turnaround sheet (optional)
CLEAR_DEFAULT_SCENE = True          # Removes default Cube/Light/Camera before building setup
ADD_TURNTABLE_LIGHTING = True       # Adds 4:3 PS1 camera + neon cyan/magenta rim lights

# Approximate character heights (meters) and proportional blockout dimensions
CHARACTER_PRESETS = {
    "signal_mystic": {
        "display_name": "Signal_Mystic",
        "height": 2.30,
        "head_size": (0.48, 0.42, 0.42),   # CRT TV head
        "torso_size": (0.95, 0.56, 0.85),  # Hulk-shaped broad shoulders
        "hips_size": (0.68, 0.44, 0.30),
        "arm_radius": 0.16,
        "leg_radius": 0.17,
        "a_pose_angle": 28.0,
        "has_backpack": True,
        "backpack_size": (0.44, 0.26, 0.52),
        "accent_color": (0.0, 0.94, 1.0, 1.0),   # Neon Cyan
    },
    "cyber_drifter": {
        "display_name": "Cyber_Drifter",
        "height": 1.82,
        "head_size": (0.22, 0.24, 0.26),
        "torso_size": (0.46, 0.28, 0.58),  # Lean + poncho silhouette
        "hips_size": (0.34, 0.24, 0.22),
        "arm_radius": 0.065,
        "leg_radius": 0.075,
        "a_pose_angle": 32.0,
        "has_backpack": False,
        "backpack_size": (0.0, 0.0, 0.0),
        "accent_color": (1.0, 0.17, 0.84, 1.0),  # Neon Magenta
    },
    "indemnitor": {
        "display_name": "Indemnitor",
        "height": 1.98,
        "head_size": (0.34, 0.34, 0.34),   # Bubble helmet
        "torso_size": (0.42, 0.26, 0.56),  # Thin, lanky
        "hips_size": (0.32, 0.22, 0.22),
        "arm_radius": 0.055,               # Extra-long thin arms
        "leg_radius": 0.07,
        "a_pose_angle": 24.0,
        "has_backpack": True,
        "backpack_size": (0.34, 0.34, 0.64),  # Barrel tank
        "accent_color": (0.25, 0.95, 0.45, 1.0),  # Tank emblem green
    },
    "model_y33_h4w": {
        "display_name": "Model_Y33_H4W",
        "height": 2.10,
        "head_size": (0.24, 0.24, 0.28),   # Horned head
        "torso_size": (0.52, 0.32, 0.62),  # Tall, slender, narrow-waisted
        "hips_size": (0.34, 0.24, 0.22),
        "arm_radius": 0.085,
        "leg_radius": 0.09,
        "a_pose_angle": 30.0,
        "has_backpack": True,
        "backpack_size": (0.32, 0.20, 0.38),
        "accent_color": (1.0, 0.58, 0.08, 1.0),  # Safety Orange
    },
}


def parse_cli_args():
    """Parse optional `-- --character ... --sheet ...` args when launched from CLI."""
    if "--" not in sys.argv:
        return ACTIVE_CHARACTER, TURNAROUND_IMAGE_PATH

    idx = sys.argv.index("--") + 1
    parser = argparse.ArgumentParser(description="Ansible Blender Setup")
    parser.add_argument("--character", default=ACTIVE_CHARACTER, choices=CHARACTER_PRESETS.keys())
    parser.add_argument("--sheet", default=TURNAROUND_IMAGE_PATH)
    args, _ = parser.parse_known_args(sys.argv[idx:])
    return args.character, args.sheet


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def get_or_create_collection(name, parent=None):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    if parent is None:
        bpy.context.scene.collection.children.link(col)
    else:
        parent.children.link(col)
    return col


def link_to_collection(obj, col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


def setup_ps1_render_settings():
    """Configure 4:3 low-res PS1-style viewport and render settings."""
    scene = bpy.context.scene
    scene.render.resolution_x = 640
    scene.render.resolution_y = 480
    scene.render.resolution_percentage = 100
    scene.render.filter_size = 0.01  # Crisp pixelated edges

    # Blender 4.2+ renamed BLENDER_EEVEE to BLENDER_EEVEE_NEXT
    available_engines = {
        e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items
    }
    if "BLENDER_EEVEE_NEXT" in available_engines:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    elif "BLENDER_EEVEE" in available_engines:
        scene.render.engine = "BLENDER_EEVEE"

    if hasattr(scene, "eevee"):
        if hasattr(scene.eevee, "taa_render_samples"):
            scene.eevee.taa_render_samples = 1
        if hasattr(scene.eevee, "taa_samples"):
            scene.eevee.taa_samples = 1

    # Neutral dark-gray background
    if scene.world is None:
        scene.world = bpy.data.worlds.new("Ansible_World")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.14, 0.14, 0.16, 1.0)
        bg.inputs[1].default_value = 1.0


def create_ps1_material(name, base_color=(0.55, 0.55, 0.58, 1.0), emission_color=None):
    """Create a PS1-ready material with Closest (nearest-neighbor) texture sampling."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()

    output = nodes.new("ShaderNodeOutputMaterial")
    output.location = (400, 0)

    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (100, 0)
    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Roughness"].default_value = 0.85

    if emission_color and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = emission_color
        bsdf.inputs["Emission Strength"].default_value = 1.8

    # Pre-wired Image Texture node set to Closest (nearest-neighbor) for PS1 pixel textures
    tex = nodes.new("ShaderNodeTexImage")
    tex.location = (-220, 120)
    tex.interpolation = "Closest"
    tex.label = "Drop_PS1_Pixel_Texture_Here"

    links.new(bsdf.outputs["BSDF"], output.inputs["Surface"])
    return mat


def add_reference_empties(image_path, height, ref_col):
    """
    Loads a 16:9 3-view turnaround sheet (Front | Side | Back) as three aligned
    orthographic reference empties. Adjust X offset if your views are spaced differently.
    """
    img = None
    if image_path and os.path.exists(image_path):
        img = bpy.data.images.load(image_path, check_existing=True)

    # For a 3-up 16:9 sheet, each character occupies roughly 1/3 of the width.
    # Scaling the empty so character height matches `height` (about 82% of image height).
    empty_size = height / 0.82
    third_offset = empty_size * (16.0 / 9.0) * 0.30

    views = [
        ("Ref_FRONT", (third_offset, 2.0, height * 0.5), (math.radians(90), 0.0, 0.0)),
        ("Ref_SIDE", (-2.0, 0.0, height * 0.5), (math.radians(90), 0.0, math.radians(90))),
        ("Ref_BACK", (third_offset, -2.0, height * 0.5), (math.radians(90), 0.0, math.radians(180))),
    ]

    for name, loc, rot in views:
        empty = bpy.data.objects.new(name, None)
        empty.empty_display_type = "IMAGE"
        empty.empty_display_size = empty_size
        empty.location = loc
        empty.rotation_euler = rot
        empty.use_empty_image_alpha = True
        empty.color[3] = 0.45
        empty.show_in_front = False
        if img:
            empty.data = img
        link_to_collection(empty, ref_col)


def _add_box(bm, center, size):
    mat = bpy.context.scene.cursor.matrix.copy()
    del mat
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    sx, sy, sz = size
    cx, cy, cz = center
    for v in verts:
        v.co.x = v.co.x * sx + cx
        v.co.y = v.co.y * sy + cy
        v.co.z = v.co.z * sz + cz


def _add_limb(bm, start, end, radius, segments=6):
    """Create a low-poly 6-sided PS1-style limb segment between two points."""
    p0 = Vector(start)
    p1 = Vector(end)
    vec = p1 - p0
    length = vec.length
    if length < 1e-4:
        return

    res = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=True,
        segments=segments,
        radius1=radius,
        radius2=radius * 0.82,
        depth=length,
    )
    rot_quat = Vector((0, 0, 1)).rotation_difference(vec.normalized())
    mid = (p0 + p1) * 0.5
    for v in res["verts"]:
        v.co.rotate(rot_quat)
        v.co += mid


def build_blockout_mesh(preset_key, preset, mesh_col):
    """Build a symmetric low-poly PS1 starter blockout (~180-260 tris) with Mirror modifier."""
    h = preset["height"]
    mesh = bpy.data.meshes.new(f"{preset['display_name']}_Blockout_Mesh")
    obj = bpy.data.objects.new(f"{preset['display_name']}_Blockout", mesh)
    link_to_collection(obj, mesh_col)

    bm = bmesh.new()

    # Proportions anchored to total height `h`
    hip_z = h * 0.46
    torso_z = h * 0.66
    head_z = h * 0.88
    shoulder_x = preset["torso_size"][0] * 0.52
    shoulder_z = h * 0.77
    hip_x = preset["hips_size"][0] * 0.30

    # Hips, Torso, Head (centered on X=0)
    _add_box(bm, (0.0, 0.0, hip_z), preset["hips_size"])
    _add_box(bm, (0.0, 0.0, torso_z), preset["torso_size"])
    _add_box(bm, (0.0, 0.0, head_z), preset["head_size"])

    if preset["has_backpack"]:
        bx, by, bz = preset["backpack_size"]
        _add_box(bm, (0.0, preset["torso_size"][1] * 0.5 + by * 0.45, torso_z + 0.06), (bx, by, bz))

    # Right-side limbs only (Mirror modifier generates +X/-X symmetry cleanly)
    angle_rad = math.radians(preset["a_pose_angle"])
    arm_len = h * 0.38 if preset_key != "indemnitor" else h * 0.46
    elbow = (
        shoulder_x + math.sin(angle_rad) * (arm_len * 0.48),
        0.0,
        shoulder_z - math.cos(angle_rad) * (arm_len * 0.48),
    )
    wrist = (
        shoulder_x + math.sin(angle_rad) * arm_len,
        -0.04,
        shoulder_z - math.cos(angle_rad) * arm_len,
    )
    _add_limb(bm, (shoulder_x, 0.0, shoulder_z), elbow, preset["arm_radius"], segments=6)
    _add_limb(bm, elbow, wrist, preset["arm_radius"] * 0.88, segments=6)

    # Leg + foot
    knee = (hip_x + 0.02, -0.02, h * 0.24)
    ankle = (hip_x + 0.03, 0.0, 0.06)
    _add_limb(bm, (hip_x, 0.0, hip_z - 0.06), knee, preset["leg_radius"], segments=6)
    _add_limb(bm, knee, ankle, preset["leg_radius"] * 0.82, segments=6)
    _add_box(bm, (hip_x + 0.03, -0.05, 0.03), (preset["leg_radius"] * 2.1, 0.24, 0.06))

    # Clip center verts to X >= 0 so Mirror modifier stays clean
    bm.to_mesh(mesh)
    bm.free()

    # Keep flat-shaded PS1 look by default
    for poly in mesh.polygons:
        poly.use_smooth = False

    # Mirror modifier on X
    mirror = obj.modifiers.new(name="Mirror", type="MIRROR")
    mirror.use_axis[0] = True
    mirror.use_clip = True
    mirror.use_bisect_axis[0] = True

    base_mat = create_ps1_material("PS1_Base_Mat")
    accent_mat = create_ps1_material(
        f"PS1_Accent_{preset['display_name']}",
        base_color=preset["accent_color"],
        emission_color=preset["accent_color"],
    )
    obj.data.materials.append(base_mat)
    obj.data.materials.append(accent_mat)
    return obj


def add_turntable_camera_and_lights(height, stage_col):
    """Add a 4:3 PS1 camera and neon cyan/magenta rim lighting."""
    # Camera
    cam_data = bpy.data.cameras.new("PS1_Camera")
    cam_data.lens = 50.0
    cam_obj = bpy.data.objects.new("PS1_Camera", cam_data)
    cam_obj.location = (0.0, -4.4, height * 0.54)
    cam_obj.rotation_euler = (math.radians(90), 0.0, 0.0)
    link_to_collection(cam_obj, stage_col)
    bpy.context.scene.camera = cam_obj

    # 3-Point Neon Spaghetti Western Lighting
    lights = [
        ("Key_Warm", "AREA", (2.6, -2.8, height * 1.15), 220.0, (1.0, 0.90, 0.78)),
        ("Rim_Cyan", "AREA", (-2.6, 2.2, height * 0.90), 180.0, (0.0, 0.90, 1.0)),
        ("Rim_Magenta", "AREA", (2.6, 2.2, height * 0.85), 180.0, (1.0, 0.15, 0.82)),
    ]
    for name, ltype, loc, energy, color in lights:
        ldata = bpy.data.lights.new(name=name, type=ltype)
        ldata.energy = energy
        ldata.color = color
        lobj = bpy.data.objects.new(name=name, object_data=ldata)
        lobj.location = loc
        direction = Vector((0.0, 0.0, height * 0.5)) - Vector(loc)
        lobj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        link_to_collection(lobj, stage_col)


def main():
    char_key, sheet_path = parse_cli_args()
    preset = CHARACTER_PRESETS[char_key]

    if CLEAR_DEFAULT_SCENE:
        clear_scene()

    setup_ps1_render_settings()

    root_col = get_or_create_collection(f"Ansible_{preset['display_name']}")
    ref_col = get_or_create_collection("References", root_col)
    mesh_col = get_or_create_collection("Blockout", root_col)
    stage_col = get_or_create_collection("Stage", root_col)

    add_reference_empties(sheet_path, preset["height"], ref_col)
    build_blockout_mesh(char_key, preset, mesh_col)

    if ADD_TURNTABLE_LIGHTING:
        add_turntable_camera_and_lights(preset["height"], stage_col)

    print(f"[Ansible] Setup complete for {preset['display_name']} (height={preset['height']}m).")


if __name__ == "__main__":
    main()
