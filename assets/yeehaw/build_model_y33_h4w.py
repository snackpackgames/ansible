"""Model Y33-H4W — PS1 low-poly body build (proportions, details, assembly checks).

Measurements come from yeehaw/model-y33-h4w-turnaround.jpeg (2.10 m tall to horn tips,
1 px = 1.502 mm on the 2752x1536 sheet). Character faces -Y, +X is the character's left.
Symmetric parts are modelled on +X and mirrored; YH_Pack is unmirrored for its asymmetric
side pod and vents. Re-running rebuilds the "Model" collection from scratch.
To keep hand edits on other parts, call build(only={"YH_Head", ...}).

Run inside Blender: exec(open(path).read()).
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

P = {
    "tri_budget": (1000, 3500),
    # --- Head & horns ---
    # 10-vert contoured helmet rings: (z, scale_x, front_y, back_y, eye_z_lift_outer, cheek_flare_x)
    # Perimeter (per side +X, mirrored -X) has dedicated nose-bridge, vertical-slit, and
    # wrap-around eye-slot columns so the visor cavity is true indented manifold geometry.
    "helmet_rings": [
        (1.720, 0.38, -0.176, -0.042, 0.000, 0.000),  # 0: narrow angular chin
        (1.772, 0.66, -0.200, 0.002, 0.000, 0.004),   # 1: tapered jaw / bottom of vertical slits
        (1.830, 0.98, -0.208, 0.034, 0.022, 0.020),   # 2: pronounced faceted cheekbone crest
        (1.856, 0.96, -0.213, 0.042, 0.028, 0.004),   # 3: overhanging scowl brow / top of eye slot
        (1.920, 0.94, -0.194, 0.044, 0.006, 0.000),   # 4: forehead
        (1.964, 0.72, -0.162, 0.036, 0.000, 0.000),   # 5: upper dome
        (1.988, 0.45, -0.122, 0.014, 0.000, 0.000),   # 6: crown
    ],
    # Half-profile fractions at scale_x=1 (x, y_frac from front_y=0 to back_y=1):
    # [nose_edge, slit_outer, eye_outer/cheekbone, temple, back_corner]
    "helmet_half_profile": [
        (0.016, 0.00),  # 0: nose bridge edge
        (0.031, 0.03),  # 1: outer edge of vertical slit / inner eye
        (0.082, 0.19),  # 2: outer eye corner / cheekbone ridge (wraps onto side view)
        (0.092, 0.45),  # 3: temple widest point
        (0.058, 0.96),  # 4: back chamfer corner
    ],
    "visor_recess_depth": 0.028,
    # Inset green optic orb nestled deeply inside each recessed eye socket (+X, mirrored -X):
    # (x, y, z, rx, ry, rz, yaw_deg, roll_deg) — +yaw wraps back around cheek (+Y), -roll tilts outer end up (+Z)
    "eye_orb": (0.047, -0.172, 1.856, 0.019, 0.013, 0.011, 30.0, -16.0),
    # Bull horn centerline stations on +X (mirrored inside YH_Head): (x, y, z, radius)
    "horn_stations": [
        (0.068, -0.055, 1.875, 0.050),
        (0.150, -0.036, 1.888, 0.047),
        (0.216, -0.008, 1.935, 0.039),
        (0.244, 0.020, 2.000, 0.027),
        (0.218, 0.032, 2.060, 0.015),
        (0.172, 0.034, 2.100, 0.004),
    ],
    "horn_segs": 6,
    # --- Neck ---
    "neck_center": (0.0, -0.062),
    "neck_z": (1.60, 1.745),
    "neck_r": 0.060,
    # --- Collar (wide sloped gorget ring + integral front sensor housing) ---
    "collar_center": (0.0, -0.055, 1.715),
    "collar_tilt_deg": 24.0,   # +X rot dips front (-Y) down and raises back (+Y) up
    "collar_rx": 0.168,        # mid-ring X radius (clears head & shoulders cleanly)
    "collar_ry": 0.155,        # mid-ring Y radius (clears pack cleanly)
    "collar_thick": 0.042,     # radial thickness
    "collar_height": 0.084,    # ring band height
    "collar_segs": 12,
    # Front sensor is extruded seamlessly off the front collar segment (zero self-hit)
    "collar_sensor_ext": 0.065,
    "collar_sensor_scale": (0.88, 0.85),  # taper width, height of front face
    # --- Torso (chest cuirass + ribbed waist) ---
    # Chest cuirass sections: (z, width, depth, y-offset, chamfer)
    "chest_sections": [
        (1.375, 0.220, 0.205, -0.055, 0.36),  # lower arch base
        (1.445, 0.370, 0.305, -0.070, 0.34),  # lower chest
        (1.545, 0.455, 0.360, -0.065, 0.32),  # mid chest
        (1.640, 0.440, 0.335, -0.050, 0.34),  # upper chest
        (1.695, 0.345, 0.280, -0.040, 0.36),  # top deck under collar (clears head)
    ],
    "chest_port_pos": (0.115, -0.220, 1.480),
    "chest_port_r": 0.036,
    # Ribbed waist/abdomen (V-taper into hips)
    "waist_z": (1.135, 1.415),
    "waist_w": (0.138, 0.220),
    "waist_d": (0.140, 0.200),
    "waist_y": (-0.012, -0.060),
    "waist_ribs": 5,
    # --- Backpack (unmirrored: asymmetric +X side pod) ---
    "pack_sections": [
        (1.330, 0.265, 0.130, 0.195, 0.30),  # sharp tapered bottom
        (1.425, 0.355, 0.220, 0.230, 0.26),  # lower body
        (1.705, 0.365, 0.228, 0.228, 0.26),  # upper body
        (1.775, 0.310, 0.180, 0.212, 0.30),  # beveled top cap
    ],
    "pack_vent": ((0.0, 0.336, 1.455), (0.125, 0.026, 0.110)),
    "pack_side_pod": ((0.190, 0.252, 1.595), (0.046, 0.105, 0.155)),  # +X side only
    # --- Ribbed chest-to-pack hoses (+X, mirrored) ---
    "hose_pts": [
        (0.115, -0.215, 1.480),  # inside chest port
        (0.155, -0.185, 1.405),
        (0.198, -0.095, 1.352),
        (0.208, 0.015, 1.345),
        (0.192, 0.125, 1.378),
        (0.160, 0.205, 1.435),
        (0.130, 0.235, 1.470),   # tucked into lower pack
    ],
    "hose_r": (0.025, 0.019),
    "hose_segs": 6,
    "hose_ribs": 6,
    # --- Shoulders (+X, mirrored) ---
    # Curved orange pauldron arch in YZ plane (wraps front -> top -> back over X-axis shoulder drum)
    # Stations: (y, z, x_in, x_out, outer_z_drop, thick)
    "pauldron_arch": [
        (-0.128, 1.555, 0.215, 0.378, 0.032, 0.044),  # front rim
        (-0.095, 1.658, 0.208, 0.386, 0.044, 0.048),  # front-upper
        (-0.004, 1.702, 0.205, 0.390, 0.048, 0.050),  # top crown
        (0.088, 1.658, 0.208, 0.386, 0.044, 0.048),   # back-upper
        (0.118, 1.555, 0.215, 0.378, 0.032, 0.044),   # back rim
    ],
    "pauldron_center_yz": (-0.004, 1.555),
    # Inner orange shoulder drum along X axis (faces outward into shoulder)
    "shoulder_drum": ((0.205, 0.002, 1.555), (0.358, 0.002, 1.555), 0.084, 0.074),
    # --- Arms (+X, mirrored) ---
    "arm_shoulder": (0.305, 0.005, 1.535),
    "arm_elbow": (0.388, 0.032, 1.235),
    "arm_wrist": (0.505, -0.058, 0.875),
    "upper_arm_r": (0.046, 0.038),
    "upper_arm_ribs": 5,
    "elbow_drum_r": 0.055,
    "elbow_drum_w": 0.092,
    # Forearm gauntlet stations along elbow->wrist axis (t, w, d, chamfer)
    "gauntlet_stations": [
        (-0.07, 0.140, 0.142, 0.34),  # top bevel rim
        (-0.01, 0.162, 0.162, 0.32),  # elbow cuff top
        (0.15, 0.168, 0.168, 0.32),   # elbow cuff step
        (0.21, 0.190, 0.190, 0.30),   # main forearm start
        (0.88, 0.222, 0.215, 0.30),   # flared lower forearm
        (0.98, 0.225, 0.218, 0.32),   # wrist cuff lip
        (1.03, 0.192, 0.188, 0.35),   # recessed wrist opening
    ],
    "gauntlet_plate": (0.58, 0.030, 0.112, 0.220),  # t_center, thickness, y-width, length
    # --- Hands (+X, mirrored, rig-ready mechanical 4-finger + thumb) ---
    "wrist_peg": ((0.505, -0.058, 0.890), (0.514, -0.064, 0.835), 0.042),
    "palm_center": (0.516, -0.066, 0.782),
    "palm_size": (0.086, 0.132, 0.115),
    "hand_plate": ((0.562, -0.066, 0.790), (0.026, 0.118, 0.102)),
    "finger_x": 0.518,
    "finger_y": (-0.114, -0.082, -0.050, -0.018),  # index .. pinky
    "finger_len": (0.128, 0.142, 0.132, 0.104),
    "finger_curl": (-0.26, -0.26, -0.26, -0.24),   # relaxed inward robot grip curve
    "finger_w": 0.028,
    "finger_t": 0.030,
    "thumb_knuckle": (0.484, -0.128, 0.778),
    "thumb_dir": (-0.28, -0.62, -0.73),
    "thumb_len": 0.088,
    "thumb_w": 0.028,
    "thumb_t": 0.028,
    # --- Hips / pelvis ---
    "pelvis_sections": [
        (0.995, 0.088, 0.140, 0.000, 0.38),  # crotch bottom
        (1.055, 0.205, 0.208, 0.000, 0.36),  # lower pelvis
        (1.120, 0.262, 0.228, -0.005, 0.34), # hip flare
        (1.175, 0.208, 0.188, -0.010, 0.36), # waist junction
    ],
    "hip_drum": ((0.142, 0.000, 1.062), 0.062, 0.072),
    # --- Thighs (+X, mirrored) ---
    "thigh_top": (0.142, 0.000, 1.050),
    "thigh_knee": (0.184, 0.012, 0.655),
    "thigh_r": (0.047, 0.039),
    "thigh_ribs": 6,
    "knee_drum_r": 0.056,
    "knee_drum_w": 0.104,
    # --- Shins / greaves + pointed knee guard (+X, mirrored) ---
    # Shin sections: (z, x, width, depth, y-offset, chamfer)
    "shin_sections": [
        (0.185, 0.218, 0.118, 0.130, 0.016, 0.32),  # ankle base
        (0.325, 0.206, 0.130, 0.150, 0.024, 0.32),  # lower shin
        (0.515, 0.192, 0.150, 0.178, 0.026, 0.30),  # curved calf swell
        (0.620, 0.186, 0.134, 0.132, 0.022, 0.34),  # tucked under knee
    ],
    "knee_guard_x": 0.186,
    "knee_guard_sections": [
        (0.545, 0.040, 0.040, -0.064, 0.40),  # lower point
        (0.618, 0.118, 0.084, -0.068, 0.34),  # lower wide
        (0.688, 0.124, 0.092, -0.072, 0.34),  # mid shield
        (0.748, 0.085, 0.068, -0.066, 0.38),  # upper taper
        (0.792, 0.030, 0.030, -0.054, 0.42),  # top point
    ],
    "ankle_boss": ((0.274, 0.016, 0.195), 0.050, 0.038),
    # --- Boots (+X, mirrored) ---
    "boot_x": 0.218,
    "boot_upper": [
        (0.125, 0.134, 0.148, 0.036, 0.32),  # heel back
        (0.025, 0.148, 0.172, 0.036, 0.30),  # ankle center
        (-0.095, 0.148, 0.112, 0.036, 0.32), # instep slope
        (-0.205, 0.142, 0.080, 0.036, 0.35), # chunky toe box
        (-0.242, 0.114, 0.050, 0.038, 0.42), # beveled toe tip
    ],
    "boot_sole_h": 0.038,
    "boot_sole_heel": [(0.132, 0.142, 0.32), (0.025, 0.148, 0.30)],
    "boot_sole_front": [(-0.020, 0.154, 0.30), (-0.245, 0.128, 0.40)],
    "boot_sole_arch_z": 0.016,
    # --- Assembly checks ---
    "attach_gap": 0.005,
    "attach": [
        ("YH_Boots", "ground"),
        ("YH_Shins", "YH_Boots"),
        ("YH_Thighs", "YH_Shins"),
        ("YH_Hips", "YH_Thighs"),
        ("YH_Torso", "YH_Hips"),
        ("YH_Pack", "YH_Torso"),
        ("YH_Hoses", "YH_Torso"),
        ("YH_Collar", "YH_Torso"),
        ("YH_Neck", "YH_Torso"),
        ("YH_Head", "YH_Neck"),
        ("YH_Shoulders", "YH_Torso"),
        ("YH_Arms", "YH_Shoulders"),
        ("YH_Hands", "YH_Arms"),
    ],
    "height": ("YH_Head", 2.10, 0.03),
    # --- Pass 3 textures: single 512x512 PS1 atlas (albedo + emission + region ID map) ---
    "tex_size": 512,
    "tex_dir": "textures",
    "emit_strength": 1.2,
    "palette": {
        "armor": "e6720c",
        "horn": "ee8414",
        "grime": "522306",
        "dust": "88623e",
        "trim": "6e7578",
        "joint": "484d52",
        "hand": "52575c",
        "dark": "181a1c",
        "eye": "5ee892",
        "midsole": "d6560e",
    },
    # Recolourable palette regions in ID order (0 = fixed, never recoloured)
    "regions": [
        ("fixed", None),
        ("armor", "armor"),
        ("helmet", "armor"),
        ("horns", "horn"),
        ("pack", "armor"),
        ("boots", "armor"),
        ("trim", "trim"),
        ("joints", "joint"),
        ("hands", "hand"),
        ("optics", "eye"),
    ],
    "material_regions": {},
}

COLORS = {
    "YH_Armor": (0.95, 0.46, 0.06, 1.0),
    "YH_Trim": (0.44, 0.47, 0.48, 1.0),
    "YH_Joint": (0.28, 0.30, 0.31, 1.0),
    "YH_Dark": (0.09, 0.10, 0.11, 1.0),
    "YH_Eye": (0.42, 0.86, 0.56, 1.0),
}


def mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    col = COLORS[name]
    m.diffuse_color = col
    bsdf = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if m.node_tree else None
    if bsdf:
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Roughness"].default_value = 0.35 if name == "YH_Eye" else (0.78 if name == "YH_Armor" else 0.88)
        if name == "YH_Eye" and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = col
            bsdf.inputs["Emission Strength"].default_value = 0.85
    return m


def collection(only=None):
    root = next((c for c in bpy.data.collections if c.name.startswith("Ansible_Model")), None)
    col = bpy.data.collections.get("Model")
    if col is None:
        col = bpy.data.collections.new("Model")
        (root.children if root else bpy.context.scene.collection.children).link(col)
    blk = bpy.data.collections.get("Blockout")
    if blk:
        blk.hide_viewport = True
        blk.hide_render = True
    for ob in list(col.objects):
        if ob.type != "MESH":
            continue
        if only is not None and ob.name not in only:
            continue
        data = ob.data
        bpy.data.objects.remove(ob)
        if data and data.users == 0:
            bpy.data.meshes.remove(data)
    return col


_ONLY = None


def new_obj(name, bm, col, mats, mirror=False, closed=True):
    if _ONLY is not None and name not in _ONLY:
        bm.free()
        return bpy.data.objects.get(name)
    me = bpy.data.meshes.new(name)
    if closed:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    for m in mats:
        me.materials.append(mat(m))
    if mirror:
        md = ob.modifiers.new("Mirror", "MIRROR")
        md.use_axis[0] = True
    return ob


def _tag_verts_faces(verts, mat_idx):
    for f in {f for v in verts for f in v.link_faces}:
        f.material_index = mat_idx


def box(bm, center, size, rot=None, bevel=0.0, mat_idx=0):
    before = set(bm.faces)
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    m = Matrix.Diagonal((*size, 1.0))
    if rot:
        m = rot.to_4x4() @ m
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ m, verts=verts)
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    if mat_idx:
        for f in set(bm.faces) - before:
            f.material_index = mat_idx
    return verts


def ring(cx, cy, z, w, d, ch):
    """8-vert chamfered rectangle in XY plane."""
    hw, hd = w / 2, d / 2
    cw, cd = hw * ch, hd * ch
    pts = [
        (hw - cw, -hd), (hw, -hd + cd), (hw, hd - cd), (hw - cw, hd),
        (-hw + cw, hd), (-hw, hd - cd), (-hw, -hd + cd), (-hw + cw, -hd),
    ]
    return [Vector((cx + x, cy + y, z)) for x, y in pts]


def ring_xz(cx, y, zb, w, h, ch):
    """8-vert chamfered rectangle in XZ plane, bottom at zb."""
    hw, hh = w / 2, h / 2
    cw, chh = hw * ch, hh * ch
    cz = zb + hh
    pts = [
        (hw - cw, -hh), (hw, -hh + chh), (hw, hh - chh), (hw - cw, hh),
        (-hw + cw, hh), (-hw, hh - chh), (-hw, -hh + chh), (-hw + cw, -hh),
    ]
    return [Vector((cx + x, y, cz + z)) for x, z in pts]


def closed_loft(bm, rings_xyz, mat_idx=0):
    """Bridge closed rings and cap both ends."""
    rings = [[bm.verts.new(v) for v in r] for r in rings_xyz]
    n = len(rings[0])
    created = []
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            created.append(bm.faces.new((a[i], a[j], b[j], b[i])))
    created.append(bm.faces.new(list(reversed(rings[0]))))
    created.append(bm.faces.new(rings[-1]))
    if mat_idx:
        for f in created:
            f.material_index = mat_idx


def cylinder(bm, a, b, ra, rb=None, segs=6, mat_idx=0):
    """Low-poly cylinder/frustum between points a and b."""
    rb = ra if rb is None else rb
    pa, pb = Vector(a), Vector(b)
    axis = pb - pa
    if axis.length < 1e-5:
        return
    z = axis.normalized()
    ref = Vector((1, 0, 0)) if abs(z.x) < 0.9 else Vector((0, 1, 0))
    x = z.cross(ref).normalized()
    y = z.cross(x).normalized()
    rings = []
    for p, r in ((pa, ra), (pb, rb)):
        rings.append([
            p + (x * math.cos(2 * math.pi * k / segs) + y * math.sin(2 * math.pi * k / segs)) * r
            for k in range(segs)
        ])
    closed_loft(bm, rings, mat_idx=mat_idx)


def ribbed_tube(bm, a, b, r_outer, r_inner, ribs, segs=6, mat_idx=0):
    """Alternating rib/groove tube along segment a -> b."""
    pa, pb = Vector(a), Vector(b)
    axis = pb - pa
    z = axis.normalized()
    ref = Vector((1, 0, 0)) if abs(z.x) < 0.9 else Vector((0, 1, 0))
    x = z.cross(ref).normalized()
    y = z.cross(x).normalized()
    steps = ribs * 2 + 1
    rings = []
    for s in range(steps):
        t = s / (steps - 1)
        p = pa.lerp(pb, t)
        r = r_outer if (s % 2 == 1) else r_inner
        rings.append([
            p + (x * math.cos(2 * math.pi * k / segs) + y * math.sin(2 * math.pi * k / segs)) * r
            for k in range(segs)
        ])
    closed_loft(bm, rings, mat_idx=mat_idx)


def _catmull_rom(pts, samples_per_seg=4):
    P_ = [Vector(p) for p in pts]
    ext = [P_[0] + (P_[0] - P_[1])] + P_ + [P_[-1] + (P_[-1] - P_[-2])]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        n = samples_per_seg
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            q = 0.5 * (
                (2 * p1)
                + (-p0 + p2) * t
                + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                + (-p0 + 3 * p1 - 3 * p2 + p3) * t3
            )
            out.append(q)
    out.append(P_[-1])
    return out


def _sweep_frames(pts):
    tangents = []
    for i in range(len(pts)):
        if i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = (pts[i + 1] - pts[i - 1]).normalized()
        tangents.append(t)
    t0 = tangents[0]
    ref = Vector((0, 0, 1)) if abs(t0.z) < 0.9 else Vector((1, 0, 0))
    u = (ref - t0 * ref.dot(t0)).normalized()
    v = t0.cross(u).normalized()
    frames = [(u, v)]
    for i in range(1, len(pts)):
        rot = tangents[i - 1].rotation_difference(tangents[i])
        u = (rot @ u).normalized()
        u = (u - tangents[i] * u.dot(tangents[i])).normalized()
        v = tangents[i].cross(u).normalized()
        frames.append((u, v))
    return frames


def swept_tube(bm, pts, radii, segs=6, mat_idx=0):
    frames = _sweep_frames(pts)
    rings = []
    for p, r, (u, v) in zip(pts, radii, frames):
        rings.append([
            p + (u * math.cos(2 * math.pi * k / segs) + v * math.sin(2 * math.pi * k / segs)) * r
            for k in range(segs)
        ])
    closed_loft(bm, rings, mat_idx=mat_idx)


def digit(bm, knuckle, direction, length, w, t, root=0.014, segs=(0.45, 0.30, 0.25),
          thick_axis=(1, 0, 0), mat_idx=0):
    """Rig-ready finger: continuous box tube with loops at root/knuckle, 2 joints, tip."""
    d = Vector(direction).normalized()
    side = d.cross(Vector(thick_axis)).normalized()
    tk = side.cross(d).normalized()
    k = Vector(knuckle)
    stations = [
        (-root, 1.0),
        (length * segs[0], 1.02),
        (length * (segs[0] + segs[1]), 0.92),
        (length, 0.76),
    ]
    rings = []
    for s_, f in stations:
        c = k + d * s_
        hw, ht = w / 2 * f, t / 2 * f
        rings.append([
            c + side * sx * hw + tk * sz * ht
            for sx, sz in ((1, 1), (-1, 1), (-1, -1), (1, -1))
        ])
    closed_loft(bm, rings, mat_idx=mat_idx)


def build(only=None, paint=True):
    global _ONLY
    _ONLY = set(only) if only is not None else None
    try:
        col = collection(_ONLY)
        _build_parts(col)
    finally:
        _ONLY = None
    if paint:
        texture(col)
    report(col)


def _build_parts(col):
    # --- 1. Boots (mirrored, flat on Z = 0) ---
    bm = bmesh.new()
    bx = P["boot_x"]
    closed_loft(bm, [ring_xz(bx, y, zb, w, h, ch) for y, w, h, zb, ch in P["boot_upper"]], mat_idx=0)
    sh = P["boot_sole_h"]
    closed_loft(bm, [ring_xz(bx, y, 0.0, w, sh, ch) for y, w, ch in P["boot_sole_heel"]], mat_idx=1)
    closed_loft(bm, [ring_xz(bx, y, 0.0, w, sh, ch) for y, w, ch in P["boot_sole_front"]], mat_idx=1)
    az = P["boot_sole_arch_z"]
    closed_loft(bm, [
        ring_xz(bx, 0.030, az, 0.132, sh - az + 0.008, 0.30),
        ring_xz(bx, -0.025, az, 0.136, sh - az + 0.008, 0.30),
    ], mat_idx=1)
    new_obj("YH_Boots", bm, col, ["YH_Armor", "YH_Dark"], mirror=True)

    # --- 2. Shins + pointed knee guard + outer ankle boss (mirrored) ---
    bm = bmesh.new()
    closed_loft(bm, [ring(x, yo, z, w, d, ch) for z, x, w, d, yo, ch in P["shin_sections"]], mat_idx=0)
    kx = P["knee_guard_x"]
    closed_loft(bm, [ring(kx, yo, z, w, d, ch) for z, w, d, yo, ch in P["knee_guard_sections"]], mat_idx=0)
    (ac, ar, aw) = P["ankle_boss"]
    cylinder(bm, (ac[0] - aw / 2, ac[1], ac[2]), (ac[0] + aw / 2, ac[1], ac[2]), ar, ar * 0.85, segs=6, mat_idx=0)
    cylinder(bm, (ac[0] - 0.115, ac[1], ac[2]), (ac[0] - 0.085, ac[1], ac[2]), ar * 0.62, ar * 0.62, segs=6, mat_idx=1)
    new_obj("YH_Shins", bm, col, ["YH_Armor", "YH_Joint"], mirror=True)

    # --- 3. Thighs + knee hinge drum (mirrored) ---
    bm = bmesh.new()
    ribbed_tube(bm, P["thigh_top"], P["thigh_knee"], P["thigh_r"][0], P["thigh_r"][1], P["thigh_ribs"], segs=6)
    kn = Vector(P["thigh_knee"])
    kw = P["knee_drum_w"] / 2
    cylinder(bm, (kn.x - kw, kn.y + 0.006, kn.z), (kn.x + kw, kn.y + 0.006, kn.z), P["knee_drum_r"], segs=6)
    new_obj("YH_Thighs", bm, col, ["YH_Joint"], mirror=True)

    # --- 4. Hips / pelvis ---
    bm = bmesh.new()
    closed_loft(bm, [ring(0.0, yo, z, w, d, ch) for z, w, d, yo, ch in P["pelvis_sections"]], mat_idx=0)
    (hc, hr, hw) = P["hip_drum"]
    for sx in (1.0, -1.0):
        cylinder(bm, (sx * (hc[0] - hw / 2), hc[1], hc[2]),
                 (sx * (hc[0] + hw / 2), hc[1], hc[2]), hr, hr * 0.88, segs=8, mat_idx=0)
    new_obj("YH_Hips", bm, col, ["YH_Armor"])

    # --- 5. Torso (chest cuirass + ribbed waist) ---
    bm = bmesh.new()
    closed_loft(bm, [ring(0.0, yo, z, w, d, ch) for z, w, d, yo, ch in P["chest_sections"]], mat_idx=0)
    pc = P["chest_port_pos"]
    pr = P["chest_port_r"]
    for sx in (1.0, -1.0):
        cylinder(bm, (sx * pc[0], pc[1] + 0.04, pc[2]), (sx * pc[0], pc[1] - 0.015, pc[2]), pr, pr * 0.85, segs=6, mat_idx=0)
    wz0, wz1 = P["waist_z"]
    ww0, ww1 = P["waist_w"]
    wd0, wd1 = P["waist_d"]
    wy0, wy1 = P["waist_y"]
    n_ribs = P["waist_ribs"]
    w_rings = []
    steps = n_ribs * 2 + 1
    for s in range(steps):
        t = s / (steps - 1)
        scale = 1.05 if (s % 2 == 1) else 0.90
        z = wz0 + (wz1 - wz0) * t
        w = (ww0 + (ww1 - ww0) * t) * scale
        d = (wd0 + (wd1 - wd0) * t) * scale
        yo = wy0 + (wy1 - wy0) * t
        w_rings.append(ring(0.0, yo, z, w, d, 0.38))
    closed_loft(bm, w_rings, mat_idx=1)
    new_obj("YH_Torso", bm, col, ["YH_Armor", "YH_Joint"])

    # --- 6. Backpack (unmirrored) ---
    bm = bmesh.new()
    closed_loft(bm, [ring(0.0, yo, z, w, d, ch) for z, w, d, yo, ch in P["pack_sections"]], mat_idx=0)
    vc, vs = P["pack_vent"]
    box(bm, vc, vs, mat_idx=2)
    sc, ss = P["pack_side_pod"]
    box(bm, sc, ss, bevel=0.006, mat_idx=1)
    new_obj("YH_Pack", bm, col, ["YH_Armor", "YH_Trim", "YH_Dark"])

    # --- 7. Ribbed chest-to-pack hoses (mirrored) ---
    bm = bmesh.new()
    curve = _catmull_rom(P["hose_pts"], samples_per_seg=4)
    dists = [0.0]
    for a, b in zip(curve, curve[1:]):
        dists.append(dists[-1] + (b - a).length)
    total = dists[-1]
    n_pts = P["hose_ribs"] * 2 + 1
    sampled = []
    for k in range(n_pts):
        target = total * k / (n_pts - 1)
        for i in range(len(dists) - 1):
            if dists[i] <= target <= dists[i + 1] or i == len(dists) - 2:
                span = max(dists[i + 1] - dists[i], 1e-6)
                u = (target - dists[i]) / span
                sampled.append(curve[i].lerp(curve[i + 1], u))
                break
    r_out, r_in = P["hose_r"]
    radii = [r_out if (k % 2 == 1) else r_in for k in range(n_pts)]
    swept_tube(bm, sampled, radii, segs=P["hose_segs"])
    new_obj("YH_Hoses", bm, col, ["YH_Joint"], mirror=True)

    # --- 8. Collar (single manifold sloped ring + integral extruded front sensor) ---
    bm = bmesh.new()
    cc = Vector(P["collar_center"])
    tilt = Matrix.Rotation(math.radians(P["collar_tilt_deg"]), 3, "X")
    rx, ry = P["collar_rx"], P["collar_ry"]
    ct, ch = P["collar_thick"] / 2, P["collar_height"] / 2
    segs = P["collar_segs"]
    # Offset angles by half-segment so segment 0 straddles -Y (front center) symmetrically!
    c_rings = []
    for k in range(segs):
        a = -math.pi / 2 + (k - 0.5) * (2 * math.pi / segs)
        ca, sa = math.cos(a), math.sin(a)
        mid = Vector((rx * ca, ry * sa, 0.0))
        rad = Vector((ca, sa, 0.0)).normalized()
        up = Vector((0.0, 0.0, 1.0))
        pts_local = [
            mid - rad * ct - up * ch,
            mid + rad * ct - up * (ch * 0.90),
            mid + rad * ct + up * (ch * 0.90),
            mid - rad * ct + up * ch,
        ]
        c_rings.append([bm.verts.new(cc + (tilt @ p)) for p in pts_local])
    front_outer_face = None
    for k in range(segs):
        a, b = c_rings[k], c_rings[(k + 1) % segs]
        for i in range(4):
            j = (i + 1) % 4
            f = bm.faces.new((a[i], a[j], b[j], b[i]))
            if k == 0 and i == 1:  # outer face of front-center segment (-Y)
                front_outer_face = f
    # Extrude front sensor block seamlessly off the front outer face (no self-intersection)
    if front_outer_face is not None:
        ext = bmesh.ops.extrude_face_region(bm, geom=[front_outer_face])
        ext_verts = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
        ext_face = next(e for e in ext["geom"] if isinstance(e, bmesh.types.BMFace))
        bm.faces.remove(front_outer_face)
        fwd = tilt @ Vector((0.0, -1.0, 0.0))
        # Push forward and taper slightly into trapezoidal sensor block
        fc = sum((v.co for v in ext_verts), Vector()) / len(ext_verts)
        sx_, sz_ = P["collar_sensor_scale"]
        for v in ext_verts:
            d = v.co - fc
            v.co = fc + Vector((d.x * sx_, d.y, d.z * sz_)) + fwd * P["collar_sensor_ext"]
        # Inset dark aperture on the front face of the sensor housing
        res_in = bmesh.ops.inset_individual(bm, faces=[ext_face], thickness=0.018, depth=-0.014)
        ext_face.material_index = 1
        for f in res_in["faces"]:
            f.material_index = 1
    new_obj("YH_Collar", bm, col, ["YH_Trim", "YH_Dark"])

    # --- 9. Neck (simple 6-sided column inside collar) ---
    bm = bmesh.new()
    nx, ny = P["neck_center"]
    nz0, nz1 = P["neck_z"]
    cylinder(bm, (nx, ny, nz0), (nx, ny, nz1), P["neck_r"], P["neck_r"] * 0.92, segs=6)
    new_obj("YH_Neck", bm, col, ["YH_Joint"])

    # --- 10. Head (contoured helmet with true recessed visor slits & inset green orbs) + bull horns ---
    bm = bmesh.new()
    prof = P["helmet_half_profile"]
    h_rings = []
    for z, sx_f, fy, by, lift, flare in P["helmet_rings"]:
        # Build 10-vert CCW perimeter: +X (0..4) then -X mirrored in reverse (5..9)
        pts = []
        for idx, (px, yf) in enumerate(prof):
            # Exaggerate cheekbone flare at outer eye / cheek corner (idx 2) & slightly at temple (idx 3)
            x_val = px * sx_f + (flare if idx == 2 else (flare * 0.45 if idx == 3 else 0.0))
            y_val = fy + (by - fy) * yf - (flare * 0.35 if idx == 2 else 0.0)
            z_val = z + (lift if idx == 2 else (lift * 0.65 if idx >= 3 else (lift * 0.20 if idx == 1 else 0.0)))
            pts.append(Vector((x_val, y_val, z_val)))
        for idx in range(len(prof) - 1, -1, -1):
            p = pts[idx]
            pts.append(Vector((-p.x, p.y, p.z)))
        h_rings.append([bm.verts.new(p) for p in pts])
    # Bridge rings and track the 6 visor-cavity faces (3 per side: vertical slit + inner eye + outer eye)
    n_p = len(h_rings[0])
    recess_faces = {1.0: [], -1.0: []}
    for r_i, (a, b) in enumerate(zip(h_rings, h_rings[1:])):
        for i in range(n_p):
            j = (i + 1) % n_p
            f = bm.faces.new((a[i], a[j], b[j], b[i]))
            if r_i == 1 and i == 0:              # +X vertical slit (row 1->2, edge 0->1)
                recess_faces[1.0].append(f)
            elif r_i == 2 and i in (0, 1):       # +X upper eye slot (row 2->3, edges 0->1, 1->2)
                recess_faces[1.0].append(f)
            elif r_i == 1 and i == 8:            # -X vertical slit (row 1->2, edge 8->9)
                recess_faces[-1.0].append(f)
            elif r_i == 2 and i in (7, 8):       # -X upper eye slot (row 2->3, edges 7->8, 8->9)
                recess_faces[-1.0].append(f)
    bm.faces.new(list(reversed(h_rings[0])))
    bm.faces.new(h_rings[-1])
    # Extrude each side's L-shaped visor cavity inward into the helmet shell (watertight, dark interior)
    depth = P["visor_recess_depth"]
    for sx in (1.0, -1.0):
        faces_side = recess_faces[sx]
        ext = bmesh.ops.extrude_face_region(bm, geom=faces_side)
        ext_verts = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
        ext_faces = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMFace)]
        for f in faces_side:
            bm.faces.remove(f)
        for e in list(bm.edges):
            if not e.link_faces:
                bm.edges.remove(e)
        for v in ext_verts:
            # Push nose-bridge vertices straight back (+Y) so the nose stays thick; angle outer corner inward
            inward_x = -sx * 0.28 if abs(v.co.x) > 0.025 else 0.0
            v.co += Vector((inward_x, 0.96, 0.0)).normalized() * depth
        for f in ext_faces:
            f.material_index = 1
    # Inset green optic orbs nestled inside each recessed upper eye slot
    ox, oy, oz, orx, ory, orz, oyaw, oroll = P["eye_orb"]
    for sx in (1.0, -1.0):
        res = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
        rot_o = (
            Matrix.Rotation(math.radians(oyaw * sx), 3, "Z")
            @ Matrix.Rotation(math.radians(oroll * sx), 3, "Y")
        )
        m_orb = Matrix.Translation((sx * ox, oy, oz)) @ rot_o.to_4x4() @ Matrix.Diagonal((orx, ory, orz, 1.0))
        bmesh.ops.transform(bm, matrix=m_orb, verts=res["verts"])
        _tag_verts_faces(res["verts"], 2)
    # Bull horns (mat_idx=3 so horns get their own palette region & root seam)
    for sx in (1.0, -1.0):
        h_pts = [Vector((sx * x, y, z)) for x, y, z, _ in P["horn_stations"]]
        h_rad = [r for _, _, _, r in P["horn_stations"]]
        swept_tube(bm, h_pts, h_rad, segs=P["horn_segs"], mat_idx=3)
    new_obj("YH_Head", bm, col, ["YH_Armor", "YH_Dark", "YH_Eye", "YH_Armor"])

    # --- 11. Shoulders (YZ-arched orange pauldron + X-axis orange shoulder drum, mirrored) ---
    bm = bmesh.new()
    arch = P["pauldron_arch"]
    cy, cz = P["pauldron_center_yz"]
    p_rings = []
    for i, (y, z, xin, xout, drop, th) in enumerate(arch):
        if i == 0:
            t = Vector((0.0, arch[1][0] - y, arch[1][1] - z)).normalized()
        elif i == len(arch) - 1:
            t = Vector((0.0, y - arch[i - 1][0], z - arch[i - 1][1])).normalized()
        else:
            t = Vector((0.0, arch[i + 1][0] - arch[i - 1][0], arch[i + 1][1] - arch[i - 1][1])).normalized()
        # Outward radial normal in YZ plane (away from shoulder joint center)
        n = Vector((0.0, -t.z, t.y)).normalized()
        if n.y * (y - cy) + n.z * (z - cz) < 0:
            n = -n
        p_in = Vector((xin, y, z))
        p_out = Vector((xout, y, z - drop))
        x_dir = (p_out - p_in).normalized()
        bev = 0.022
        # 8-vert beveled shell cross-section spanning inner torso edge -> outer shoulder overhang
        p_rings.append([
            p_in - n * (th * 0.50) + x_dir * bev,
            p_in - n * (th * 0.25),
            p_in + n * (th * 0.30),
            p_in + n * (th * 0.50) + x_dir * bev,
            p_out + n * (th * 0.50) - x_dir * bev,
            p_out + n * (th * 0.25),
            p_out - n * (th * 0.30),
            p_out - n * (th * 0.50) - x_dir * bev,
        ])
    closed_loft(bm, p_rings, mat_idx=0)
    da, db, dra, drb = P["shoulder_drum"]
    cylinder(bm, da, db, dra, drb, segs=8, mat_idx=1)
    new_obj("YH_Shoulders", bm, col, ["YH_Armor", "YH_Armor"], mirror=True)

    # --- 12. Arms (ribbed upper arm + flared orange gauntlet + outer grey plate, mirrored) ---
    bm = bmesh.new()
    sh = Vector(P["arm_shoulder"])
    el = Vector(P["arm_elbow"])
    wr = Vector(P["arm_wrist"])
    ribbed_tube(bm, sh, el, P["upper_arm_r"][0], P["upper_arm_r"][1], P["upper_arm_ribs"], segs=6, mat_idx=0)
    ew = P["elbow_drum_w"] / 2
    cylinder(bm, (el.x - ew, el.y, el.z), (el.x + ew, el.y, el.z), P["elbow_drum_r"], segs=6, mat_idx=0)
    ax = (wr - el).normalized()
    loc_x = Vector((1, 0, 0))
    loc_x = (loc_x - ax * loc_x.dot(ax)).normalized()
    loc_y = ax.cross(loc_x).normalized()
    if loc_y.y < 0:
        loc_y = -loc_y
    arm_len = (wr - el).length
    g_rings = []
    for t, w, d, ch in P["gauntlet_stations"]:
        c = el + ax * (t * arm_len)
        hw, hd = w / 2, d / 2
        cw, cd = hw * ch, hd * ch
        pts2d = [
            (hw - cw, -hd), (hw, -hd + cd), (hw, hd - cd), (hw - cw, hd),
            (-hw + cw, hd), (-hw, hd - cd), (-hw, -hd + cd), (-hw + cw, -hd),
        ]
        g_rings.append([c + loc_x * px + loc_y * py for px, py in pts2d])
    closed_loft(bm, g_rings, mat_idx=1)
    pt, pth, pw, plen = P["gauntlet_plate"]
    plate_c = el + ax * (pt * arm_len) + loc_x * 0.108
    rot_arm = Matrix((loc_x, loc_y, ax)).transposed()
    box(bm, plate_c, (pth, pw, plen), rot=rot_arm, bevel=0.006, mat_idx=2)
    new_obj("YH_Arms", bm, col, ["YH_Joint", "YH_Armor", "YH_Trim"], mirror=True)

    # --- 13. Hands (mirrored, rig-ready mechanical 4-finger + thumb) ---
    bm = bmesh.new()
    wa, wb, wr_r = P["wrist_peg"]
    cylinder(bm, wa, wb, wr_r, wr_r * 0.92, segs=6, mat_idx=0)
    box(bm, P["palm_center"], P["palm_size"])
    hp_c, hp_s = P["hand_plate"]
    box(bm, hp_c, hp_s, mat_idx=1)
    kz = P["palm_center"][2] - P["palm_size"][2] * 0.45
    for fy, flen, curl in zip(P["finger_y"], P["finger_len"], P["finger_curl"]):
        digit(bm, (P["finger_x"], fy, kz), (curl, 0.0, -1.0), flen, P["finger_w"], P["finger_t"],
              root=0.014, thick_axis=(1, 0, 0), mat_idx=0)
    digit(bm, P["thumb_knuckle"], P["thumb_dir"], P["thumb_len"], P["thumb_w"], P["thumb_t"],
          root=0.016, thick_axis=(0, 1, 0), mat_idx=0)
    new_obj("YH_Hands", bm, col, ["YH_Joint", "YH_Armor"], mirror=True)


# ---------------------------------------------------------------------------------------
# Pass 3: PS1 textures + CharacterPalette region map (512x512 shared atlas)
# ---------------------------------------------------------------------------------------

def _hex(h):
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float64)


def _pal(name):
    return _hex(P["palette"][name])


def _region(name):
    return next(i for i, (n, _) in enumerate(P["regions"]) if n == name)


def _smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _vnoise(p, seed):
    i = np.floor(p)
    f = p - i
    f = f * f * (3.0 - 2.0 * f)

    def h(dx, dy, dz):
        q = (i[:, 0] + dx) * 127.1 + (i[:, 1] + dy) * 311.7 + (i[:, 2] + dz) * 74.7 + seed * 19.19
        return np.modf(np.abs(np.sin(q) * 43758.5453))[0]

    x00 = h(0, 0, 0) * (1 - f[:, 0]) + h(1, 0, 0) * f[:, 0]
    x10 = h(0, 1, 0) * (1 - f[:, 0]) + h(1, 1, 0) * f[:, 0]
    x01 = h(0, 0, 1) * (1 - f[:, 0]) + h(1, 0, 1) * f[:, 0]
    x11 = h(0, 1, 1) * (1 - f[:, 0]) + h(1, 1, 1) * f[:, 0]
    y0 = x00 * (1 - f[:, 1]) + x10 * f[:, 1]
    y1 = x01 * (1 - f[:, 1]) + x11 * f[:, 1]
    return y0 * (1 - f[:, 2]) + y1 * f[:, 2]


def _fbm(p, scale, seed, octaves=3):
    out, amp, tot = 0.0, 1.0, 0.0
    for o in range(octaves):
        out = out + _vnoise(p * scale * (2 ** o), seed + o) * amp
        tot += amp
        amp *= 0.5
    return out / tot


def _mix(a, b, t):
    t = np.asarray(t, float)[..., None] if np.ndim(t) else t
    return a * (1.0 - t) + b * t


def _corrugated(u, n_ribs):
    """1.0 on rib crests, 0.0 in grooves — matches ribbed_tube/waist/hose geometry."""
    return np.sin(np.clip(u, 0.0, 1.0) * n_ribs * math.pi) ** 2


def _curve_param(p, pts):
    """Normalized arc-length parameter u in [0, 1] of nearest point on polyline pts."""
    pts = np.asarray(pts, dtype=np.float64)
    a, b = pts[:-1], pts[1:]
    ab = b - a
    seg_len = np.linalg.norm(ab, axis=1)
    ll = np.maximum(seg_len * seg_len, 1e-12)
    cum = np.concatenate([[0.0], np.cumsum(seg_len)])
    tot = max(cum[-1], 1e-9)
    out_u = np.empty(len(p), dtype=np.float64)
    chunk = 4096
    for s in range(0, len(p), chunk):
        q = p[s:s + chunk, None, :] - a[None]
        t = np.clip((q * ab[None]).sum(-1) / ll[None], 0.0, 1.0)
        d2 = ((q - t[..., None] * ab[None]) ** 2).sum(-1)
        idx = np.argmin(d2, axis=1)
        rows = np.arange(len(idx))
        out_u[s:s + chunk] = (cum[idx] + t[rows, idx] * seg_len[idx]) / tot
    return out_u


def _shade_armor(p, n, base, grime_amt=0.85, dust_amt=0.0):
    """Baked PS1 directional bevel shading + subtle industrial grime & frontier dust."""
    top = 0.5 + 0.5 * np.clip(0.82 * n[:, 2] - 0.30 * n[:, 1], -1.0, 1.0)
    up_boost = 1.0 + 0.10 * _smooth(0.35, 0.90, n[:, 2])
    shade = (0.68 + 0.36 * top) * up_boost
    blot = _smooth(0.56, 0.80, _fbm(p, 7.5, 1)) * 0.34
    speck = (_fbm(p, 44.0, 2) > 0.72) * 0.24
    g = np.clip((blot + speck) * grime_amt, 0.0, 0.45)
    col = _mix(base, _pal("grime"), g) * shade[:, None]
    if dust_amt > 0.0:
        d = _smooth(0.46, 0.02, p[:, 2]) * (0.35 + 0.65 * _fbm(p, 11.0, 3)) * 0.38 * dust_amt
        col = _mix(col, _pal("dust"), np.clip(d, 0.0, 0.45))
    return col


def _shade_metal(p, n, base, grime_amt=0.75, seed=4):
    """Weathered industrial gunmetal/steel with directional shading and fine wear."""
    top = 0.5 + 0.5 * np.clip(0.80 * n[:, 2] - 0.32 * n[:, 1], -1.0, 1.0)
    shade = 0.68 + 0.46 * top
    wear = _fbm(p, 16.0, seed) * 0.26 + (_fbm(p, 46.0, seed + 1) > 0.73) * 0.18
    col = base * (1.0 - wear * grime_amt * 0.55)[:, None] * shade[:, None]
    return col


def unwrap_atlas(objs):
    """Smart-project all 13 parts together into one uniform-density 0-1 UV atlas."""
    vl = bpy.context.view_layer
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for o in vl.objects:
        o.select_set(False)
    for o in objs:
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
        o.select_set(True)
    vl.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.008, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.010, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in objs:
        o.select_set(False)


def _samples(ob, size):
    """Rasterise base-mesh UV triangles into atlas pixels with 3D pos, face normal, polygon idx."""
    me = ob.data
    me.calc_loop_triangles()
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * size
    co = np.array([tuple(ob.matrix_world @ v.co) for v in me.vertices])
    fn = np.array([tuple((ob.matrix_world.to_3x3() @ p.normal).normalized()) for p in me.polygons])
    pix, pos, face = [], [], []
    # Rasterise higher material indices last so small accent/optic islands stay crisp
    tris = sorted(me.loop_triangles, key=lambda t: t.material_index)
    for t in tris:
        L, V = list(t.loops), list(t.vertices)
        A, B, C = uv[L[0]], uv[L[1]], uv[L[2]]
        x0, x1 = int(np.floor(min(A[0], B[0], C[0]))), int(np.ceil(max(A[0], B[0], C[0])))
        y0, y1 = int(np.floor(min(A[1], B[1], C[1]))), int(np.ceil(max(A[1], B[1], C[1])))
        gx, gy = np.meshgrid(np.arange(max(x0, 0), min(x1, size)), np.arange(max(y0, 0), min(y1, size)))
        pts = np.stack([gx.ravel() + 0.5, gy.ravel() + 0.5], 1)
        v0, v1, v2 = B - A, C - A, pts - A
        den = v0[0] * v1[1] - v1[0] * v0[1]
        if abs(den) < 1e-12:
            continue
        w1 = (v2[:, 0] * v1[1] - v1[0] * v2[:, 1]) / den
        w2 = (v0[0] * v2[:, 1] - v2[:, 0] * v0[1]) / den
        w0 = 1.0 - w1 - w2
        ins = (w0 >= -0.008) & (w1 >= -0.008) & (w2 >= -0.008)
        P3 = co[V]
        if ins.any():
            pos.append(w0[ins, None] * P3[0] + w1[ins, None] * P3[1] + w2[ins, None] * P3[2])
            pix.append((gy.ravel()[ins]) * size + gx.ravel()[ins])
            face.append(np.full(ins.sum(), t.polygon_index))
        else:
            # Tiny sliver triangle: still paint its centroid & corner texels so dilation can't steal them
            uv_pts = np.array([A, B, C, (A + B + C) / 3.0])
            p3_pts = np.array([P3[0], P3[1], P3[2], P3.mean(axis=0)])
            ix = np.clip(np.floor(uv_pts[:, 0]).astype(int), 0, size - 1)
            iy = np.clip(np.floor(uv_pts[:, 1]).astype(int), 0, size - 1)
            pos.append(p3_pts)
            pix.append(iy * size + ix)
            face.append(np.full(4, t.polygon_index))
    if not pix:
        return None
    face = np.concatenate(face)
    return np.concatenate(pix), np.concatenate(pos), fn[face], face


def paint_part(ob, p, n, face):
    """Albedo, emission, and palette-region ID for each rasterised sample of one part."""
    name = ob.name
    N = len(p)
    emit = np.zeros((N, 3), dtype=np.float64)
    reg = np.full(N, _region("armor"), dtype=np.int32)
    mi = np.array([pg.material_index for pg in ob.data.polygons], dtype=np.int32)[face]
    ax = np.abs(p[:, 0])

    if name == "YH_Head":
        rgb = _shade_armor(p, n, _pal("armor"), grime_amt=0.65)
        reg[:] = _region("helmet")
        # Subtle forehead center ridge highlight & nose-bridge edge definition
        ridge = (mi == 0) & (ax < 0.017) & (n[:, 1] < -0.45) & (p[:, 2] > 1.855)
        rgb[ridge] *= 1.12
        # Subtle panel seam across crown-back
        seam = (mi == 0) & (np.abs(p[:, 2] - 1.920) < 0.004) & (n[:, 1] > 0.25)
        rgb[seam] *= 0.62
        # Dark recessed visor slits (fixed)
        visor = mi == 1
        if visor.any():
            rgb[visor] = _pal("dark") * (0.72 + 0.35 * (0.5 + 0.5 * n[visor, 2]))[:, None]
            reg[visor] = _region("fixed")
        # Glowing emerald green optic orbs (optics region, emissive)
        eye = mi == 2
        if eye.any():
            glow = 0.88 + 0.32 * np.clip(-n[eye, 1], 0.0, 1.0)
            rgb[eye] = _pal("eye") * glow[:, None]
            emit[eye] = _pal("eye") * glow[:, None]
            reg[eye] = _region("optics")
        # Bull horns (horns region: dark root collar + sunlit bright tips)
        horn = mi == 3
        if horn.any():
            h_pts = [(x, y, z) for x, y, z, _ in P["horn_stations"]]
            hp = np.stack([ax[horn], p[horn, 1], p[horn, 2]], axis=1)
            u_h = _curve_param(hp, h_pts)
            h_col = _shade_armor(p[horn], n[horn], _pal("horn"), grime_amt=0.50)
            h_col *= (1.0 + 0.22 * _smooth(0.45, 0.95, u_h))[:, None]
            h_col[u_h < 0.08] *= 0.56
            rgb[horn] = h_col
            reg[horn] = _region("horns")

    elif name == "YH_Collar":
        rgb = _shade_metal(p, n, _pal("trim"), grime_amt=0.85, seed=10)
        reg[:] = _region("trim")
        cc = np.array(P["collar_center"])
        inv_tilt = np.array(Matrix.Rotation(math.radians(P["collar_tilt_deg"]), 3, "X").inverted())
        q = (p - cc) @ inv_tilt.T
        ch = P["collar_height"] / 2.0
        # Dark seam along bottom collar rim
        rim_seam = (mi == 0) & (np.abs(q[:, 2] + ch * 0.72) < 0.006)
        rgb[rim_seam] *= 0.58
        # Evenly spaced dark rivets around the upper/outer gorget flange
        ang = np.arctan2(q[:, 1], q[:, 0])
        rad_xy = np.hypot(q[:, 0] / P["collar_rx"], q[:, 1] / P["collar_ry"])
        rivet_angles = np.linspace(-math.pi, math.pi, 10, endpoint=False) + math.pi / 10
        d_ang = np.min(np.abs((ang[:, None] - rivet_angles[None] + math.pi) % (2 * math.pi) - math.pi), axis=1)
        rivet = (mi == 0) & (d_ang < 0.055) & (q[:, 2] > ch * 0.60) & (np.abs(rad_xy - 1.0) < 0.08)
        rgb[rivet] *= 0.45
        # Recessed front sensor aperture (fixed dark)
        ap = mi == 1
        if ap.any():
            rgb[ap] = _pal("dark") * 0.85
            reg[ap] = _region("fixed")

    elif name == "YH_Neck":
        rgb = _shade_metal(p, n, _pal("joint"), grime_amt=0.70, seed=12)
        nz0, nz1 = P["neck_z"]
        u = (p[:, 2] - nz0) / max(nz1 - nz0, 1e-6)
        rgb *= (0.62 + 0.48 * _corrugated(u, 3))[:, None]
        rgb *= (0.78 + 0.22 * _smooth(nz1, nz0, p[:, 2]))[:, None]
        reg[:] = _region("joints")

    elif name == "YH_Torso":
        rgb = _shade_armor(p, n, _pal("armor"), grime_amt=0.85)
        reg[:] = _region("armor")
        # Chest horizontal panel seam & under-collar shadow
        seam = (mi == 0) & (np.abs(p[:, 2] - 1.545) < 0.005) & (n[:, 1] < -0.35)
        rgb[seam] *= 0.60
        rgb[(mi == 0) & (p[:, 2] > 1.665)] *= 0.78
        # Dark collar ring around chest hose ports
        pc = np.array(P["chest_port_pos"])
        d_port = np.hypot(ax - pc[0], p[:, 2] - pc[2])
        port_ring = (mi == 0) & (n[:, 1] < -0.5) & (d_port > P["chest_port_r"] * 0.72) & (d_port < P["chest_port_r"] * 1.08)
        rgb[port_ring] *= 0.55
        # Ribbed waist/abdomen (joints region, corrugated ribs + subtle center spine)
        waist = mi == 1
        if waist.any():
            wz0, wz1 = P["waist_z"]
            u_w = (p[waist, 2] - wz0) / max(wz1 - wz0, 1e-6)
            w_col = _shade_metal(p[waist], n[waist], _pal("joint"), grime_amt=0.75, seed=14)
            w_col *= (0.54 + 0.68 * _corrugated(u_w, P["waist_ribs"]))[:, None]
            spine = (ax[waist] < 0.026) & (n[waist, 1] < -0.45)
            w_col[spine] *= 1.15
            rgb[waist] = w_col
            reg[waist] = _region("joints")

    elif name == "YH_Pack":
        rgb = _shade_armor(p, n, _pal("armor"), grime_amt=0.95)
        reg[:] = _region("pack")
        back = (mi == 0) & (n[:, 1] > 0.75)
        # Twin vertical dark vent slots on upper-left of back view (+X is left in back view)
        slots = (
            back
            & (p[:, 2] > 1.630) & (p[:, 2] < 1.695)
            & ((np.abs(p[:, 0] - 0.070) < 0.008) | (np.abs(p[:, 0] - 0.102) < 0.008))
        )
        rgb[slots] = _pal("dark")
        reg[slots] = _region("fixed")
        # Subtle back panel seam + 4 corner rivets
        rgb[back & (np.abs(p[:, 2] - 1.545) < 0.005)] *= 0.62
        for rx_, rz_ in ((0.125, 1.685), (-0.125, 1.685), (0.125, 1.445), (-0.125, 1.445)):
            riv = back & (np.hypot(p[:, 0] - rx_, p[:, 2] - rz_) < 0.008)
            rgb[riv] *= 0.48
        # Asymmetric +X grey side pod (trim region) with inset border & 2 fasteners
        pod = mi == 1
        if pod.any():
            sc, ss = np.array(P["pack_side_pod"][0]), np.array(P["pack_side_pod"][1])
            p_col = _shade_metal(p[pod], n[pod], _pal("trim"), grime_amt=0.80, seed=16)
            outer = n[pod, 0] > 0.75
            ly = np.abs(p[pod, 1] - sc[1])
            lz = np.abs(p[pod, 2] - sc[2])
            border = outer & ((ly > ss[1] * 0.34) | (lz > ss[2] * 0.36)) & (ly < ss[1] * 0.44) & (lz < ss[2] * 0.45)
            p_col[border] *= 0.58
            for dz_ in (-0.042, 0.042):
                dot = outer & (np.hypot(p[pod, 1] - sc[1], p[pod, 2] - (sc[2] + dz_)) < 0.009)
                p_col[dot] *= 0.42
            rgb[pod] = p_col
            reg[pod] = _region("trim")
        # Rear lower vent grille (fixed dark with crisp horizontal slats)
        vent = mi == 2
        if vent.any():
            v_col = np.tile(_pal("dark"), (vent.sum(), 1))
            v_back = n[vent, 1] > 0.70
            slat = v_back & (((p[vent, 2] - 1.40) * 100.0 % 2.1) < 1.05)
            v_col[slat] *= 0.50
            v_col[v_back & ~slat] *= 1.45
            rgb[vent] = v_col
            reg[vent] = _region("fixed")

    elif name == "YH_Hoses":
        rgb = _shade_metal(p, n, _pal("joint"), grime_amt=0.75, seed=18)
        curve = [tuple(v) for v in _catmull_rom(P["hose_pts"], samples_per_seg=4)]
        u_h = _curve_param(p, curve)
        rgb *= (0.52 + 0.72 * _corrugated(u_h, P["hose_ribs"]))[:, None]
        reg[:] = _region("joints")

    elif name == "YH_Shoulders":
        rgb = _shade_armor(p, n, _pal("armor"), grime_amt=0.85)
        reg[:] = _region("armor")
        # Subtle recessed border groove near front/back arch rims
        arch_rim = (mi == 0) & ((p[:, 1] < -0.105) | (p[:, 1] > 0.095)) & (p[:, 2] < 1.61)
        rgb[arch_rim] *= 0.74
        # Inner shoulder drum: shadowed beneath arch + concentric outer hub ring
        drum = mi == 1
        if drum.any():
            da, db, dra, drb = P["shoulder_drum"]
            rgb[drum] *= 0.84
            outer = drum & (n[:, 0] > 0.75)
            rad = np.hypot(p[:, 1] - db[1], p[:, 2] - db[2])
            rgb[outer & (rad > drb * 0.52) & (rad < drb * 0.70)] *= 0.56
            rgb[outer & (rad < drb * 0.25)] *= 0.62

    elif name == "YH_Arms":
        sh, el, wr = np.array(P["arm_shoulder"]), np.array(P["arm_elbow"]), np.array(P["arm_wrist"])
        rgb = _shade_armor(p, n, _pal("armor"), grime_amt=0.90)
        reg[:] = _region("armor")
        # Upper ribbed arm + elbow hinge drum (joints region)
        jnt = mi == 0
        if jnt.any():
            j_col = _shade_metal(p[jnt], n[jnt], _pal("joint"), grime_amt=0.75, seed=20)
            u_a = np.clip(((p[jnt] - sh) @ (el - sh)) / max(np.dot(el - sh, el - sh), 1e-9), 0.0, 1.0)
            is_upper = p[jnt, 2] >= el[2] + 0.042
            j_col[is_upper] *= (0.52 + 0.72 * _corrugated(u_a[is_upper], P["upper_arm_ribs"]))[:, None]
            # Concentric hub ring on elbow drum sides
            is_drum = (~is_upper) & (np.abs(n[jnt, 0]) > 0.70)
            rad = np.hypot(p[jnt, 1] - el[1], p[jnt, 2] - el[2])
            j_col[is_drum & (rad > 0.024) & (rad < 0.036)] *= 0.55
            rgb[jnt] = j_col
            reg[jnt] = _region("joints")
        # Forearm gauntlet cuff grooves & panel seams
        gaunt = mi == 1
        if gaunt.any():
            ax_v = (wr - el) / max(np.linalg.norm(wr - el), 1e-9)
            arm_len = np.linalg.norm(wr - el)
            t_g = ((p[gaunt] - el) @ ax_v) / max(arm_len, 1e-9)
            g_col = rgb[gaunt]
            g_col[(t_g > 0.145) & (t_g < 0.215)] *= 0.62  # upper cuff step groove
            g_col[(t_g > 0.895) & (t_g < 0.928)] *= 0.66  # wrist cuff seam
            g_col[t_g > 1.005] *= 0.45                    # recessed wrist opening
            rgb[gaunt] = g_col
        # Outer grey forearm armor plate (trim region) with inset frame & 4 corner rivets
        plt = mi == 2
        if plt.any():
            ax_v = Vector(wr - el).normalized()
            loc_x = Vector((1, 0, 0))
            loc_x = (loc_x - ax_v * loc_x.dot(ax_v)).normalized()
            loc_y = ax_v.cross(loc_x).normalized()
            if loc_y.y < 0:
                loc_y = -loc_y
            pt, pth, pw, plen = P["gauntlet_plate"]
            arm_len = (Vector(wr) - Vector(el)).length
            plate_c = np.array(Vector(el) + ax_v * (pt * arm_len) + loc_x * 0.108)
            lx_v, ly_v, lz_v = np.array(loc_x), np.array(loc_y), np.array(ax_v)
            dp = p[plt] - plate_c
            qy = dp @ ly_v
            qz = dp @ lz_v
            outer = (n[plt] @ lx_v) > 0.65
            p_col = _shade_metal(p[plt], n[plt], _pal("trim"), grime_amt=0.80, seed=22)
            frame = outer & (
                ((np.abs(qy) > pw * 0.36) & (np.abs(qy) < pw * 0.46) & (np.abs(qz) < plen * 0.46))
                | ((np.abs(qz) > plen * 0.40) & (np.abs(qz) < plen * 0.46) & (np.abs(qy) < pw * 0.46))
            )
            p_col[frame] *= 0.58
            for ry_, rz_ in ((pw * 0.28, plen * 0.34), (-pw * 0.28, plen * 0.34),
                             (pw * 0.28, -plen * 0.34), (-pw * 0.28, -plen * 0.34)):
                riv = outer & (np.hypot(qy - ry_, qz - rz_) < 0.008)
                p_col[riv] *= 0.42
            rgb[plt] = p_col
            reg[plt] = _region("trim")

    elif name == "YH_Hands":
        rgb = _shade_metal(p, n, _pal("hand"), grime_amt=0.80, seed=24)
        reg[:] = _region("hands")
        # Articulated finger knuckle crease bands
        f_seam = (mi == 0) & (
            (np.abs(p[:, 2] - 0.725) < 0.005)
            | (np.abs(p[:, 2] - 0.672) < 0.005)
            | (np.abs(p[:, 2] - 0.625) < 0.005)
        )
        rgb[f_seam] *= 0.56
        # Orange armored back-of-hand plate (armor region)
        hp = mi == 1
        if hp.any():
            hpc, hps = np.array(P["hand_plate"][0]), np.array(P["hand_plate"][1])
            h_col = _shade_armor(p[hp], n[hp], _pal("armor"), grime_amt=0.80)
            outer = n[hp, 0] > 0.70
            border = outer & (
                (np.abs(p[hp, 1] - hpc[1]) > hps[1] * 0.38)
                | (np.abs(p[hp, 2] - hpc[2]) > hps[2] * 0.38)
            )
            h_col[border] *= 0.68
            rgb[hp] = h_col
            reg[hp] = _region("armor")

    elif name == "YH_Hips":
        rgb = _shade_armor(p, n, _pal("armor"), grime_amt=0.85)
        reg[:] = _region("armor")
        rgb[p[:, 2] < 1.035] *= 0.76
        rgb[p[:, 2] > 1.158] *= 0.72
        hc, hr, hw = P["hip_drum"]
        hub = (ax > hc[0] + hw * 0.35) & (np.abs(n[:, 0]) > 0.70)
        rad = np.hypot(p[:, 1] - hc[1], p[:, 2] - hc[2])
        rgb[hub & (rad > hr * 0.45) & (rad < hr * 0.65)] *= 0.58

    elif name == "YH_Thighs":
        th0, th1 = np.array(P["thigh_top"]), np.array(P["thigh_knee"])
        rgb = _shade_metal(p, n, _pal("joint"), grime_amt=0.75, seed=26)
        u_t = np.clip(((p - th0) @ (th1 - th0)) / max(np.dot(th1 - th0, th1 - th0), 1e-9), 0.0, 1.0)
        is_tube = p[:, 2] > th1[2] + 0.044
        rgb[is_tube] *= (0.52 + 0.72 * _corrugated(u_t[is_tube], P["thigh_ribs"]))[:, None]
        is_knee = (~is_tube) & (np.abs(n[:, 0]) > 0.70)
        rad = np.hypot(p[:, 1] - (th1[1] + 0.006), p[:, 2] - th1[2])
        rgb[is_knee & (rad > 0.025) & (rad < 0.038)] *= 0.55
        reg[:] = _region("joints")

    elif name == "YH_Shins":
        rgb = _shade_armor(p, n, _pal("armor"), grime_amt=0.90, dust_amt=0.90)
        reg[:] = _region("armor")
        # Bright knee-guard shield with dark lower/side outline crease
        knee = (mi == 0) & (p[:, 1] < -0.022) & (p[:, 2] > 0.545)
        rgb[knee & (n[:, 1] < -0.45)] *= 1.10
        rgb[(mi == 0) & (np.abs(p[:, 2] - 0.585) < 0.005) & (p[:, 1] < -0.015)] *= 0.65
        # Outer ankle boss concentric metallic hub ring
        ac, ar, aw = P["ankle_boss"]
        boss = (mi == 0) & (n[:, 0] > 0.70) & (p[:, 2] < 0.255)
        rad = np.hypot(p[:, 1] - ac[1], p[:, 2] - ac[2])
        rgb[boss & (rad > ar * 0.42) & (rad < ar * 0.62)] *= 0.52
        rgb[boss & (rad < ar * 0.22)] *= 0.46
        # Inner ankle drum (joints region)
        jnt = mi == 1
        if jnt.any():
            rgb[jnt] = _shade_metal(p[jnt], n[jnt], _pal("joint"), grime_amt=0.75, seed=28)
            reg[jnt] = _region("joints")

    elif name == "YH_Boots":
        rgb = _shade_armor(p, n, _pal("armor"), grime_amt=0.90, dust_amt=1.20)
        reg[:] = _region("boots")
        # Toe-cap & heel-counter panel seams
        toe_seam = (mi == 0) & (np.abs(p[:, 1] + 0.108) < 0.005) & (n[:, 2] > 0.15)
        heel_seam = (mi == 0) & (np.abs(p[:, 1] - 0.042) < 0.005) & (p[:, 2] > 0.05)
        rgb[toe_seam | heel_seam] *= 0.62
        # Dark charcoal tread sole (fixed) + signature orange midsole accent stripe (boots)
        sole = mi == 1
        if sole.any():
            s_col = _pal("dark") * (0.78 + 0.32 * (0.5 + 0.5 * n[sole, 2]))[:, None]
            s_reg = np.full(sole.sum(), _region("fixed"), dtype=np.int32)
            stripe = (p[sole, 2] > 0.013) & (p[sole, 2] < 0.024) & (np.abs(n[sole, 2]) < 0.55)
            s_col[stripe] = _pal("midsole") * (0.85 + 0.25 * (0.5 - 0.5 * n[sole, 1][stripe]))[:, None]
            s_reg[stripe] = _region("boots")
            rgb[sole] = s_col
            reg[sole] = s_reg

    else:
        rgb = _shade_armor(p, n, _pal("armor"))

    return np.clip(rgb, 0.0, 1.0), np.clip(emit, 0.0, 1.0), reg


def _dilate(img, filled, steps=6):
    """Bleed painted pixels into UV gutters so edges never show dark seams."""
    for _ in range(steps):
        acc = np.zeros_like(img)
        cnt = np.zeros(filled.shape)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            sh = np.roll(np.roll(filled, dy, 0), dx, 1)
            acc += np.roll(np.roll(img * filled[..., None], dy, 0), dx, 1)
            cnt += sh
        grow = (~filled) & (cnt > 0)
        img[grow] = acc[grow] / cnt[grow][:, None]
        filled = filled | grow
    return img


def _dilate_ids(ids, filled, steps=6):
    """Bleed palette region IDs into UV gutters without ever blending two IDs."""
    for _ in range(steps):
        grow = np.zeros(filled.shape, bool)
        out = ids.copy()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            sh_f = np.roll(np.roll(filled, dy, 0), dx, 1)
            sh_i = np.roll(np.roll(ids, dy, 0), dx, 1)
            take = (~filled) & sh_f & ~grow
            out[take] = sh_i[take]
            grow |= take
        ids, filled = out, filled | grow
    return ids


def write_palette_tres(path):
    """Write reference Godot CharacterPalette .tres matching P['regions']."""
    names, cols = [], []
    for rname, key in P["regions"]:
        names.append(rname)
        cols.append(_pal(key) if key else np.ones(3))
    flat = ", ".join(f"{c[0]:.4f}, {c[1]:.4f}, {c[2]:.4f}, 1" for c in cols)
    quoted = ", ".join(f'"{n}"' for n in names)
    mats = ",\n".join(f'"{m}": "{r}"' for m, r in P["material_regions"].items())
    lines = [
        '[gd_resource type="Resource" script_class="CharacterPalette" load_steps=2 format=3]',
        "",
        '[ext_resource type="Script" path="res://scripts/visual/character_palette.gd" id="1_pal"]',
        "",
        "[resource]",
        'script = ExtResource("1_pal")',
        f"region_names = PackedStringArray({quoted})",
        f"reference = PackedColorArray({flat})",
        f"colors = PackedColorArray({flat})",
        "material_regions = {" + ("\n" + mats + "\n" if mats else "") + "}",
        "",
    ]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))


def _save_image(name, arr, path, data=False):
    h, w = arr.shape[:2]
    img = bpy.data.images.get(name)
    if img is not None and (tuple(img.size) != (w, h) or not img.has_data):
        bpy.data.images.remove(img)
        img = None
    if img is None:
        img = bpy.data.images.new(name, w, h, alpha=False)
    if data:
        try:
            img.colorspace_settings.name = "Non-Color"
        except TypeError:
            pass
    rgba = np.concatenate([arr, np.ones((h, w, 1))], axis=2).astype(np.float32)
    img.pixels.foreach_set(rgba.ravel())
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    if bpy.data.filepath:
        img.filepath = bpy.path.relpath(path)
    return img


def _image_node(nt, img, loc):
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"  # crisp PS1-style texels
    tex.location = loc
    return tex


def _textured_material(name, albedo, emission, strength):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for nd in [nd for nd in nt.nodes if nd.type == "TEX_IMAGE"]:
        nt.nodes.remove(nd)
    bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
    a = _image_node(nt, albedo, (-500, 300))
    e = _image_node(nt, emission, (-500, -100))
    nt.links.new(a.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(e.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = strength
    bsdf.inputs["Roughness"].default_value = 0.85
    m.diffuse_color = (0.85, 0.55, 0.25, 1.0)
    return m


def texture(col):
    objs = sorted((o for o in col.objects if o.type == "MESH"), key=lambda o: o.name)
    unwrap_atlas(objs)
    size = P["tex_size"]
    albedo = np.zeros((size * size, 3), dtype=np.float64)
    emit = np.zeros((size * size, 3), dtype=np.float64)
    filled = np.zeros(size * size, bool)
    regions = np.zeros(size * size, np.int32)
    area3d = area_uv = 0.0
    for ob in objs:
        smp = _samples(ob, size)
        if smp is None:
            continue
        pix, pos, nrm, face = smp
        rgb, em, reg = paint_part(ob, pos, nrm, face)
        albedo[pix], emit[pix], regions[pix], filled[pix] = rgb, em, reg, True
        area3d += sum(pg.area for pg in ob.data.polygons)
        area_uv += len(np.unique(pix))
    sq = (size, size)
    albedo = _dilate(albedo.reshape(*sq, 3), filled.reshape(sq), steps=3)
    emit = _dilate(emit.reshape(*sq, 3), filled.reshape(sq), steps=2)
    regions = _dilate_ids(regions.reshape(sq), filled.reshape(sq), steps=3)
    folder = os.path.join(os.path.dirname(bpy.data.filepath) or ".", P["tex_dir"])
    a_img = _save_image("T_ModelY33H4W_Albedo", albedo, os.path.join(folder, "T_ModelY33H4W_Albedo.png"))
    e_img = _save_image("T_ModelY33H4W_Emit", emit, os.path.join(folder, "T_ModelY33H4W_Emit.png"))
    _save_image(
        "T_ModelY33H4W_Regions",
        np.repeat(regions[..., None] / 255.0, 3, axis=2),
        os.path.join(folder, "T_ModelY33H4W_Regions.png"),
        data=True,
    )
    write_palette_tres(os.path.join(folder, "model_y33_h4w_palette.tres"))
    body = _textured_material("M_ModelY33H4W", a_img, e_img, P["emit_strength"])
    for ob in objs:
        for i in range(len(ob.data.materials)):
            ob.data.materials[i] = body
    print(f"textures: {size}px atlas, {math.sqrt(area_uv / max(area3d, 1e-9)) / 100:.2f} px/cm")


# ---------------------------------------------------------------------------------------
# Assembly checks (report): triangles, height, floating parts, intersections
# ---------------------------------------------------------------------------------------

def _inside(tr, q):
    hits, o = 0, q.copy()
    ray = Vector((0.5773, 0.5774, 0.5773))
    for _ in range(16):
        hit = tr.ray_cast(o, ray, 5.0)[0]
        if hit is None:
            break
        hits += 1
        o = hit + ray * 1e-4
    return hits % 2 == 1


def _tri_tree(ob, dg):
    from mathutils.bvhtree import BVHTree
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    me.calc_loop_triangles()
    vs = [ob.matrix_world @ v.co for v in me.vertices]
    ts = [tuple(t.vertices) for t in me.loop_triangles]
    ev.to_mesh_clear()
    keys = [{tuple(round(c, 4) for c in vs[k]) for k in t} for t in ts]
    return BVHTree.FromPolygons(vs, ts), ts, keys, vs


def _real_hits(a, b, same=False):
    (ta, _, ka, _), (tb, _, kb, _) = a, b
    return [(i, j) for i, j in ta.overlap(tb) if not (same and i >= j) and not (ka[i] & kb[j])]


def _gap(a, b):
    (ta, _, _, va), (tb, _, _, vb) = a, b
    if _real_hits(a, b) or _inside(tb, va[0]) or _inside(ta, vb[0]):
        return 0.0

    def samples(d):
        _, ts, _, vs = d
        pts = list(vs)
        for t in ts:
            p = [vs[k] for k in t]
            pts += [(p[0] + p[1]) / 2, (p[1] + p[2]) / 2, (p[2] + p[0]) / 2, (p[0] + p[1] + p[2]) / 3]
        return pts

    return min(
        min(tb.find_nearest(v)[3] for v in samples(a)),
        min(ta.find_nearest(v)[3] for v in samples(b)),
    )


def floating(data):
    out = []
    for entry in P["attach"]:
        part, on = entry[:2]
        tol = entry[2] if len(entry) > 2 else P["attach_gap"]
        if part not in data or (on != "ground" and on not in data):
            continue
        g = min(v.z for v in data[part][3]) if on == "ground" else _gap(data[part], data[on])
        if abs(g) > tol:
            out.append((part, on, round(g * 100, 1)))
    return out


def report(col):
    dg = bpy.context.evaluated_depsgraph_get()
    data = {ob.name: _tri_tree(ob, dg) for ob in col.objects if ob.type == "MESH"}
    tris = sum(len(d[1]) for d in data.values())
    check_pairs = [
        ("YH_Head", "YH_Collar"),
        ("YH_Head", "YH_Torso"),
        ("YH_Head", "YH_Pack"),
        ("YH_Head", "YH_Shoulders"),
        ("YH_Collar", "YH_Pack"),
        ("YH_Collar", "YH_Shoulders"),
        ("YH_Collar", "YH_Hoses"),
        ("YH_Collar", "YH_Neck"),
        ("YH_Shoulders", "YH_Pack"),
        ("YH_Shoulders", "YH_Hoses"),
        ("YH_Arms", "YH_Torso"),
        ("YH_Arms", "YH_Hoses"),
        ("YH_Arms", "YH_Pack"),
        ("YH_Arms", "YH_Hips"),
        ("YH_Hands", "YH_Hips"),
        ("YH_Hands", "YH_Thighs"),
    ]
    hits = []
    for a, b in check_pairs:
        if a in data and b in data:
            n = len(_real_hits(data[a], data[b]))
            if n:
                hits.append((a, b, n))
    for n in ("YH_Collar", "YH_Hoses"):
        if n in data:
            c = len(_real_hits(data[n], data[n], same=True))
            if c:
                hits.append((n, "itself", c))
    hp, h_spec, h_tol = P["height"]
    h = max(v.z for v in data[hp][3]) if hp in data else 0.0
    h_ok = "ok" if abs(h - h_spec) <= h_tol else "OFF"
    lo, hi = P["tri_budget"]
    t_ok = "ok" if lo <= tris <= hi else "OFF"
    print(
        "built", sorted(data),
        f"| tris {tris} ({lo}-{hi} {t_ok})",
        f"| height {h:.2f} m (spec {h_spec}±{h_tol}) {h_ok}",
        "| floating (part, on, cm)", floating(data) or "none",
        "| intersections", hits or "none",
    )


build()
