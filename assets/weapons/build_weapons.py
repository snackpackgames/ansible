"""Ansible Starter Weapon Kit — PS1 low-poly weapons with 256x256 code-painted textures,
lossless region maps, and CharacterPalette .tres resources.

Builds the canonical frontier weapons under assets/weapons/:
  1. plasma_revolver.blend  (1-handed Gunslinger sidearm, ~300 tris)
  2. coach_shotgun.blend    (2-handed Vanguard heavy pump scattergun, ~400 tris)
  3. signal_revolver.blend  (Signal Mystic's sidearm: the revolver sized for a 34 cm palm)
  4. signal_shotgun.blend   (Signal Mystic's two-handed pump gun, with the revolver's handle)

Conventions (assets/AGENTS.md):
  - Origin (0, 0, 0) at center of right-hand grip (drops onto Socket_RightHand)
  - Barrel aims -Y in Blender (-Z in Godot with glTF +Y Up), top is +Z (+Y in Godot)
  - Muzzle empty sits at barrel tip inside 'Model' collection for VFX muzzle flash/bolts
  - 5 shared weapon palette regions (0: fixed, 1: body, 2: grip, 3: trim, 4: plasma)

Run headless:
  blender -b --python assets/weapons/build_weapons.py [-- weapon ...]
Named weapons are rebuilt alone and previewed in refs/<weapon>_preview.png.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
TEX_DIR = os.path.join(BASE_DIR, "textures")
REFS_DIR = os.path.join(BASE_DIR, "refs")

P = {
    "tri_budget": (100, 500),
    "tex_size": 256,
    "emit_strength": 1.6,
    # 5 shared weapon palette regions (0 = fixed, 1..4 recolourable via CharacterPalette)
    "palette": {
        "body": "4b5258",     # weathered dark gunmetal receiver & barrel
        "grip": "7d4b26",     # frontier worn walnut / leather grip & stock
        "trim": "d49332",     # frontier brass accents, bands, hammer, sights
        "plasma": "3ce8f5",   # glowing neon cyan plasma coils & vents
        "dark": "171a1d",     # bore, trigger, rubber recoil pad, recessed screws
        "grime": "282420",    # industrial soot / oil wear
    },
    "regions": [
        ("fixed", None),
        ("body", "body"),
        ("grip", "grip"),
        ("trim", "trim"),
        ("plasma", "plasma"),
    ],
    "material_regions": {},
    # --- 1. Frontier Plasma Revolver (0.42m x 0.09m x 0.24m) ---
    "plasma_revolver": {
        "mesh_name": "WP_PlasmaRevolver",
        "blend": "plasma_revolver.blend",
        "prefix": "T_PlasmaRevolver",
        "palette_tres": "plasma_revolver_palette.tres",
        "muzzle": (0.0, -0.360, 0.118),
        # Grip sections (z, y_center, w, d, chamfer) — centered around grip origin (0, 0, 0)
        "grip_sections": [
            (-0.072, 0.026, 0.044, 0.056, 0.36),  # pommel base
            (-0.048, 0.018, 0.042, 0.052, 0.36),
            (0.000,  0.000, 0.040, 0.048, 0.36),  # palm center (origin)
            (0.048, -0.016, 0.044, 0.054, 0.34),  # upper tang into frame
        ],
        "pommel_cap": (-0.078, 0.029, 0.048, 0.060, 0.012),
        # Main receiver body sections along Y: (y, z_bot, w, h, ch)
        "frame_sections": [
            (0.058,  0.042, 0.052, 0.095, 0.30),  # rear backstrap
            (0.018,  0.040, 0.064, 0.112, 0.28),  # hammer housing
            (-0.125, 0.040, 0.064, 0.112, 0.28),  # cylinder frame front
            (-0.155, 0.052, 0.056, 0.098, 0.30),  # barrel transition
        ],
        # Heavy octagonal barrel + underlug shroud along Y: (y, z_bot, w, h, ch)
        "barrel_sections": [
            (-0.148, 0.062, 0.056, 0.094, 0.32),
            (-0.285, 0.068, 0.052, 0.086, 0.32),
            (-0.352, 0.076, 0.048, 0.076, 0.34),
            (-0.360, 0.084, 0.038, 0.060, 0.38),  # beveled muzzle crown
        ],
        # Glowing plasma cylinder (y0, y1, z_center, radius, segs)
        "cylinder": (0.012, -0.108, 0.100, 0.043, 6),
        "cyl_caps": [(0.016, 0.006, 0.045), (-0.102, -0.114, 0.045)],
        # Hammer, trigger guard, trigger, front sight, plasma side rails
        "hammer": ((0.0, 0.056, 0.152), (0.016, 0.034, 0.020), -36.0),
        "trigger_guard_front": ((0.0, -0.100, 0.016), (0.022, 0.014, 0.052)),
        "trigger_guard_bot": ((0.0, -0.052, -0.006), (0.022, 0.104, 0.014)),
        "trigger": ((0.0, -0.056, 0.020), (0.012, 0.014, 0.038), 20.0),
        "front_sight": ((0.0, -0.335, 0.162), (0.012, 0.034, 0.026)),
        "top_rib": ((0.0, -0.242, 0.156), (0.024, 0.195, 0.014)),
        "side_rails": ((0.027, -0.245, 0.114), (0.009, 0.155, 0.022)),  # mirrored +/-X
    },
    # --- 3. Signal Revolver (0.70m x 0.14m x 0.57m), Signal Mystic only ---
    # Sized from the hand: three 8 cm fingers around the handle, the index in the guard, the
    # frame above the thumb. mystic_anim.hold_weapon() curls the fingers around this handle.
    "signal_revolver": {
        "mesh_name": "WP_SignalRevolver",
        "blend": "signal_revolver.blend",
        "prefix": "T_SignalRevolver",
        "palette_tres": "signal_revolver_palette.tres",
        "muzzle": (0.0, -0.590, 0.292),
        "bore_r": 0.030,
        "flute": 48.0,
        "grip_sections": [
            (-0.150, 0.030, 0.088, 0.096, 0.45),
            (-0.090, 0.015, 0.080, 0.084, 0.45),
            (0.000, 0.000, 0.080, 0.084, 0.45),
            (0.095, -0.004, 0.080, 0.084, 0.45),
            (0.215, -0.020, 0.084, 0.110, 0.40),
        ],
        "pommel_cap": (-0.158, 0.033, 0.098, 0.108, 0.024),
        "frame_sections": [
            (0.055, 0.235, 0.084, 0.100, 0.30),
            (0.020, 0.205, 0.104, 0.150, 0.28),
            (-0.200, 0.205, 0.104, 0.150, 0.28),
            (-0.245, 0.215, 0.092, 0.132, 0.30),
        ],
        "barrel_sections": [
            (-0.240, 0.228, 0.090, 0.118, 0.32),
            (-0.460, 0.237, 0.084, 0.106, 0.32),
            (-0.575, 0.244, 0.078, 0.096, 0.34),
            (-0.590, 0.255, 0.062, 0.074, 0.38),
        ],
        "cylinder": (0.005, -0.185, 0.290, 0.072, 6),
        "cyl_caps": [(0.012, -0.006, 0.076), (-0.176, -0.196, 0.076)],
        "hammer": ((0.0, 0.050, 0.342), (0.028, 0.066, 0.040), -36.0),
        "trigger_guard_front": ((0.0, -0.205, 0.168), (0.034, 0.020, 0.092)),
        "trigger_guard_bot": ((0.0, -0.125, 0.128), (0.034, 0.180, 0.012)),
        "trigger": ((0.0, -0.066, 0.178), (0.020, 0.022, 0.066), 20.0),
        "front_sight": ((0.0, -0.545, 0.360), (0.020, 0.050, 0.040)),
        "top_rib": ((0.0, -0.395, 0.348), (0.038, 0.290, 0.022)),
        "side_rails": ((0.043, -0.405, 0.290), (0.014, 0.230, 0.034)),
    },
    # --- 4. Signal Shotgun (1.0m x 0.14m x 0.60m), Signal Mystic only ---
    # Same handle, guard and trigger as the signal revolver, so the right hand grips both alike.
    # No stock: his forearm and cuff fill the space behind the handle.
    "signal_shotgun": {
        "mesh_name": "WP_SignalShotgun",
        "forend_mesh_name": "WP_SignalShotgun_Forend",
        "blend": "signal_shotgun.blend",
        "prefix": "T_SignalShotgun",
        "palette_tres": "signal_shotgun_palette.tres",
        "muzzle": (0.0, -0.900, 0.345),
        "bore_r": 0.036,
        "grip_sections": [
            (-0.150, 0.030, 0.088, 0.096, 0.45),
            (-0.090, 0.015, 0.080, 0.084, 0.45),
            (0.000, 0.000, 0.080, 0.084, 0.45),
            (0.095, -0.004, 0.080, 0.084, 0.45),
            (0.215, -0.020, 0.084, 0.110, 0.40),
        ],
        "pommel_cap": (-0.158, 0.033, 0.098, 0.108, 0.024),
        "receiver_sections": [
            (0.070, 0.265, 0.080, 0.110, 0.30),
            (0.020, 0.205, 0.104, 0.200, 0.26),
            (-0.185, 0.205, 0.112, 0.200, 0.26),
            (-0.212, 0.215, 0.100, 0.180, 0.28),
        ],
        "upper_barrel": (-0.200, -0.900, 0.345, 0.052, 6),
        "lower_tube": (-0.200, -0.800, 0.240, 0.030, 6),
        # the pump is as long as his left palm is wide
        "forend_y": (-0.310, -0.690),
        "forend_rest_center": (0.0, -0.500, 0.240),
        "forend_slide_back": 0.085,
        "forend_z": 0.240,
        "forend_wh": (0.086, 0.084),
        "forend_ribs": 5,
        "muzzle_clamp": ((0.0, -0.800, 0.300), (0.116, 0.045, 0.176)),
        "mid_band": ((0.0, -0.208, 0.310), (0.116, 0.026, 0.172)),
        "front_sight": ((0.0, -0.870, 0.405), (0.022, 0.050, 0.040)),
        "rear_sight": ((0.0, 0.000, 0.412), (0.060, 0.040, 0.026)),
        "plasma_cores": ((0.056, -0.075, 0.322), (0.018, 0.170, 0.052)),
        "barrel_rails": ((0.047, -0.500, 0.350), (0.016, 0.360, 0.032)),
        "trigger_guard_front": ((0.0, -0.205, 0.168), (0.034, 0.020, 0.092)),
        "trigger_guard_bot": ((0.0, -0.125, 0.128), (0.034, 0.180, 0.012)),
        "trigger": ((0.0, -0.066, 0.178), (0.020, 0.022, 0.066), 20.0),
    },
    # --- 2. Frontier Coach Shotgun (0.94m x 0.11m x 0.25m) ---
    "coach_shotgun": {
        "mesh_name": "WP_CoachShotgun",
        "forend_mesh_name": "WP_CoachShotgun_Forend",
        "blend": "coach_shotgun.blend",
        "prefix": "T_CoachShotgun",
        "palette_tres": "coach_shotgun_palette.tres",
        "muzzle": (0.0, -0.685, 0.108),
        # Angled pistol grip centered at (0, 0, 0)
        "grip_sections": [
            (-0.072, 0.026, 0.044, 0.056, 0.36),
            (0.000,  0.000, 0.042, 0.050, 0.36),
            (0.050, -0.016, 0.048, 0.060, 0.32),
        ],
        # Shoulder buttstock extending +Y behind grip into right shoulder pocket: (y, z_bot, w, h, ch)
        "stock_sections": [
            (0.032,  0.030, 0.054, 0.076, 0.32),
            (0.110,  0.015, 0.054, 0.095, 0.30),
            (0.255, -0.022, 0.060, 0.142, 0.28),
        ],
        "recoil_pad": ((0.0, 0.264, 0.049), (0.062, 0.022, 0.146)),
        # Heavy blocky scattergun receiver (trimmed at -0.195 so exposed pump rail has 8 cm clean travel)
        "receiver_sections": [
            (0.045,  0.030, 0.068, 0.102, 0.28),
            (-0.020, 0.028, 0.076, 0.116, 0.26),
            (-0.175, 0.028, 0.076, 0.116, 0.26),
            (-0.195, 0.036, 0.066, 0.102, 0.28),
        ],
        # Over-under barrels (y0, y1, z, r, segs)
        "upper_barrel": (-0.185, -0.680, 0.108, 0.029, 6),
        "lower_tube": (-0.185, -0.605, 0.052, 0.024, 6),
        # Sliding corrugated pump forend: locked-forward rest at y = -0.365 m (-0.295..-0.435),
        # racks back 8.0 cm to y = -0.285 m (-0.215..-0.355), clearing mid_band (-0.212) cleanly!
        "forend_y": (-0.295, -0.435),
        "forend_rest_center": (0.0, -0.365, 0.052),
        "forend_slide_back": 0.080,
        "forend_z": 0.052,
        "forend_wh": (0.082, 0.074),
        "forend_ribs": 4,
        # Clamp bands, sights, plasma side cores, trigger guard
        "muzzle_clamp": ((0.0, -0.585, 0.082), (0.066, 0.040, 0.096)),
        "mid_band": ((0.0, -0.200, 0.082), (0.074, 0.024, 0.100)),
        "front_sight": ((0.0, -0.660, 0.142), (0.014, 0.032, 0.024)),
        "rear_sight": ((0.0, -0.035, 0.150), (0.038, 0.024, 0.016)),
        "plasma_cores": ((0.038, -0.095, 0.096), (0.010, 0.105, 0.028)),  # mirrored +/-X on receiver
        "barrel_rails": ((0.028, -0.508, 0.108), (0.009, 0.102, 0.018)),  # mirrored +/-X on barrel
        "trigger_guard_front": ((0.0, -0.102, 0.008), (0.024, 0.014, 0.048)),
        "trigger_guard_bot": ((0.0, -0.052, -0.012), (0.024, 0.108, 0.014)),
        "trigger": ((0.0, -0.058, 0.014), (0.012, 0.014, 0.036), 18.0),
    },
}

# Material slot IDs (mapped directly to P['regions'] indices during texture painting!)
MAT_FIXED = 0
MAT_BODY = 1
MAT_GRIP = 2
MAT_TRIM = 3
MAT_PLASMA = 4


def _ring_xy(cx, cy, z, w, d, ch):
    hw, hd = w / 2, d / 2
    cw, cd = hw * ch, hd * ch
    pts = [
        (hw - cw, -hd), (hw, -hd + cd), (hw, hd - cd), (hw - cw, hd),
        (-hw + cw, hd), (-hw, hd - cd), (-hw, -hd + cd), (-hw + cw, -hd),
    ]
    return [Vector((cx + x, cy + y, z)) for x, y in pts]


def _ring_xz(cx, y, zb, w, h, ch):
    hw, hh = w / 2, h / 2
    cw, chh = hw * ch, hh * ch
    cz = zb + hh
    pts = [
        (hw - cw, -hh), (hw, -hh + chh), (hw, hh - chh), (hw - cw, hh),
        (-hw + cw, hh), (-hw, hh - chh), (-hw, -hh + chh), (-hw + cw, -hh),
    ]
    return [Vector((cx + x, y, cz + z)) for x, z in pts]


def _closed_loft(bm, rings_xyz, mat_idx):
    rings = [[bm.verts.new(v) for v in r] for r in rings_xyz]
    n = len(rings[0])
    created = []
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            created.append(bm.faces.new((a[i], a[j], b[j], b[i])))
    created.append(bm.faces.new(list(reversed(rings[0]))))
    created.append(bm.faces.new(rings[-1]))
    for f in created:
        f.material_index = mat_idx


def _box(bm, center, size, rot_x_deg=0.0, mat_idx=MAT_BODY):
    before = set(bm.faces)
    res = bmesh.ops.create_cube(bm, size=1.0)
    m = Matrix.Diagonal((*size, 1.0))
    if abs(rot_x_deg) > 1e-4:
        m = Matrix.Rotation(math.radians(rot_x_deg), 4, "X") @ m
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ m, verts=res["verts"])
    for f in set(bm.faces) - before:
        f.material_index = mat_idx


def _cyl_y(bm, y0, y1, zc, r, segs=6, mat_idx=MAT_BODY, r1=None):
    r1 = r if r1 is None else r1
    rings = []
    for y, rad in ((y0, r), (y1, r1)):
        rings.append([
            Vector((rad * math.cos(2 * math.pi * k / segs), y, zc + rad * math.sin(2 * math.pi * k / segs)))
            for k in range(segs)
        ])
    _closed_loft(bm, rings, mat_idx)


def _build_revolver_bm(spec_key="plasma_revolver"):
    s = P[spec_key]
    bm = bmesh.new()
    # Grip + brass pommel
    _closed_loft(bm, [_ring_xy(0.0, yc, z, w, d, ch) for z, yc, w, d, ch in s["grip_sections"]], MAT_GRIP)
    pz, py, pw, pd, ph = s["pommel_cap"]
    _box(bm, (0.0, py, pz), (pw, pd, ph), rot_x_deg=-18.0, mat_idx=MAT_TRIM)
    # Frame + heavy octagonal barrel
    _closed_loft(bm, [_ring_xz(0.0, y, zb, w, h, ch) for y, zb, w, h, ch in s["frame_sections"]], MAT_BODY)
    _closed_loft(bm, [_ring_xz(0.0, y, zb, w, h, ch) for y, zb, w, h, ch in s["barrel_sections"]], MAT_BODY)
    # Glowing plasma cylinder + brass caps
    cy0, cy1, cz, cr, csegs = s["cylinder"]
    _cyl_y(bm, cy0, cy1, cz, cr, segs=csegs, mat_idx=MAT_PLASMA)
    for y0, y1, rad in s["cyl_caps"]:
        _cyl_y(bm, y0, y1, cz, rad, segs=csegs, mat_idx=MAT_TRIM)
    # Hammer, top rib, front sight
    hc, hs, hrot = s["hammer"]
    _box(bm, hc, hs, rot_x_deg=hrot, mat_idx=MAT_TRIM)
    _box(bm, s["top_rib"][0], s["top_rib"][1], mat_idx=MAT_TRIM)
    _box(bm, s["front_sight"][0], s["front_sight"][1], mat_idx=MAT_TRIM)
    # Trigger guard & dark trigger
    _box(bm, s["trigger_guard_front"][0], s["trigger_guard_front"][1], mat_idx=MAT_BODY)
    _box(bm, s["trigger_guard_bot"][0], s["trigger_guard_bot"][1], mat_idx=MAT_BODY)
    tc, ts, trot = s["trigger"]
    _box(bm, tc, ts, rot_x_deg=trot, mat_idx=MAT_FIXED)
    # Glowing plasma side barrel rails (symmetric +/-X)
    rc, rs = s["side_rails"]
    for sx in (1.0, -1.0):
        _box(bm, (sx * rc[0], rc[1], rc[2]), rs, mat_idx=MAT_PLASMA)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    return bm


def _build_shotgun_bm(spec_key="coach_shotgun"):
    s = P[spec_key]
    bm = bmesh.new()
    # Grip, then either a shoulder stock with a dark rubber recoil pad or a brass pommel
    _closed_loft(bm, [_ring_xy(0.0, yc, z, w, d, ch) for z, yc, w, d, ch in s["grip_sections"]], MAT_GRIP)
    if "stock_sections" in s:
        _closed_loft(bm, [_ring_xz(0.0, y, zb, w, h, ch) for y, zb, w, h, ch in s["stock_sections"]], MAT_GRIP)
        _box(bm, s["recoil_pad"][0], s["recoil_pad"][1], mat_idx=MAT_FIXED)
    else:
        pz, py, pw, pd, ph = s["pommel_cap"]
        _box(bm, (0.0, py, pz), (pw, pd, ph), rot_x_deg=-18.0, mat_idx=MAT_TRIM)
    # Heavy receiver
    _closed_loft(bm, [_ring_xz(0.0, y, zb, w, h, ch) for y, zb, w, h, ch in s["receiver_sections"]], MAT_BODY)
    # Over-under barrels
    _cyl_y(bm, *s["upper_barrel"], mat_idx=MAT_BODY)
    _cyl_y(bm, *s["lower_tube"], mat_idx=MAT_BODY)
    # Brass clamp bands & sights
    _box(bm, s["muzzle_clamp"][0], s["muzzle_clamp"][1], mat_idx=MAT_TRIM)
    _box(bm, s["mid_band"][0], s["mid_band"][1], mat_idx=MAT_TRIM)
    _box(bm, s["front_sight"][0], s["front_sight"][1], mat_idx=MAT_TRIM)
    _box(bm, s["rear_sight"][0], s["rear_sight"][1], mat_idx=MAT_TRIM)
    # Trigger guard & dark trigger
    _box(bm, s["trigger_guard_front"][0], s["trigger_guard_front"][1], mat_idx=MAT_BODY)
    _box(bm, s["trigger_guard_bot"][0], s["trigger_guard_bot"][1], mat_idx=MAT_BODY)
    tc, ts, trot = s["trigger"]
    _box(bm, tc, ts, rot_x_deg=trot, mat_idx=MAT_FIXED)
    # Glowing plasma receiver cores & barrel vents (+/-X)
    for key in ("plasma_cores", "barrel_rails"):
        c, sz = s[key]
        for sx in (1.0, -1.0):
            _box(bm, (sx * c[0], c[1], c[2]), sz, mat_idx=MAT_PLASMA)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    return bm


def _build_shotgun_forend_bm(spec_key="coach_shotgun"):
    """Corrugated sliding pump forend built in local space centered at (0, 0, 0)."""
    s = P[spec_key]
    bm = bmesh.new()
    fy0, fy1 = s["forend_y"]
    cx, cy, cz = s["forend_rest_center"]
    fw, fh = s["forend_wh"]
    n_ribs = s["forend_ribs"]
    steps = n_ribs * 2 + 1
    f_rings = []
    for k in range(steps):
        t = k / (steps - 1)
        y = (fy0 + (fy1 - fy0) * t) - cy
        sc = 1.06 if (k % 2 == 1) else 0.92
        f_rings.append(_ring_xz(0.0, y, -fh * sc / 2.0, fw * sc, fh * sc, 0.34))
    _closed_loft(bm, f_rings, MAT_GRIP)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    return bm


# --- Pass 3 PS1 Textures + CharacterPalette Region Map (256x256, Closest) ---

def _hex(h):
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float64)


def _pal(name):
    return _hex(P["palette"][name])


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


def _dilate(img, filled, steps=3):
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


def _dilate_ids(ids, filled, steps=3):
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


def _save_image(name, arr, path, data=False):
    h, w = arr.shape[:2]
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
    return img


def _write_palette_tres(path):
    names, cols = [], []
    for rname, key in P["regions"]:
        names.append(rname)
        cols.append(_pal(key) if key else np.ones(3))
    flat = ", ".join(f"{c[0]:.4f}, {c[1]:.4f}, {c[2]:.4f}, 1" for c in cols)
    quoted = ", ".join(f'"{n}"' for n in names)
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
        "material_regions = {}",
        "",
    ]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))


def _paint_weapon(obs, spec_key):
    spec = P[spec_key]
    size = P["tex_size"]
    # Unwrap all parts of this weapon together into ONE shared 256x256 PS1 atlas
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for ob in obs:
        ob.select_set(True)
        if not ob.data.uv_layers:
            ob.data.uv_layers.new(name="UVMap")
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.012, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.014, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()

    albedo = np.zeros((size * size, 3), dtype=np.float64)
    emit = np.zeros((size * size, 3), dtype=np.float64)
    regions = np.zeros(size * size, dtype=np.int32)
    filled = np.zeros(size * size, bool)

    pix_l, pos_l, nrm_l, mi_l = [], [], [], []
    # Rasterize all meshes sorted by material index so emissive plasma stays crisp
    all_tris = []
    for ob in obs:
        me = ob.data
        me.calc_loop_triangles()
        uv = np.empty(len(me.loops) * 2)
        me.uv_layers.active.data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2) * size
        co = np.array([tuple(ob.matrix_world @ v.co) for v in me.vertices])
        rot3 = ob.matrix_world.to_3x3()
        fn = np.array([tuple((rot3 @ p.normal).normalized()) for p in me.polygons])
        poly_mi = np.array([p.material_index for p in me.polygons], dtype=np.int32)
        for t in me.loop_triangles:
            all_tris.append((t.material_index, t, uv, co, fn, poly_mi))
    all_tris.sort(key=lambda item: item[0])

    for _, t, uv, co, fn, poly_mi in all_tris:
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
        p_nrm = fn[t.polygon_index]
        p_mi = poly_mi[t.polygon_index]
        if ins.any():
            cnt = int(ins.sum())
            pos_l.append(w0[ins, None] * P3[0] + w1[ins, None] * P3[1] + w2[ins, None] * P3[2])
            pix_l.append((gy.ravel()[ins]) * size + gx.ravel()[ins])
            nrm_l.append(np.broadcast_to(p_nrm, (cnt, 3)).copy())
            mi_l.append(np.full(cnt, p_mi, dtype=np.int32))
        else:
            uv_pts = np.array([A, B, C, (A + B + C) / 3.0])
            p3_pts = np.array([P3[0], P3[1], P3[2], P3.mean(axis=0)])
            ix = np.clip(np.floor(uv_pts[:, 0]).astype(int), 0, size - 1)
            iy = np.clip(np.floor(uv_pts[:, 1]).astype(int), 0, size - 1)
            pos_l.append(p3_pts)
            pix_l.append(iy * size + ix)
            nrm_l.append(np.broadcast_to(p_nrm, (4, 3)).copy())
            mi_l.append(np.full(4, p_mi, dtype=np.int32))

    pix = np.concatenate(pix_l)
    p = np.concatenate(pos_l)
    n = np.concatenate(nrm_l)
    mi = np.concatenate(mi_l)

    # Painted directional PS1 shading + metallic/wood wear
    top = 0.5 + 0.5 * np.clip(0.82 * n[:, 2] - 0.25 * n[:, 1], -1.0, 1.0)
    shade = 0.70 + 0.44 * top
    wear = _fbm(p, 26.0, 3) * 0.28 + (_fbm(p, 70.0, 4) > 0.74) * 0.18
    wood_grain = _fbm(np.stack([p[:, 0] * 1.2, p[:, 1] * 0.4, p[:, 2] * 3.5], 1), 22.0, 7)

    rgb = np.zeros((len(p), 3), dtype=np.float64)
    em = np.zeros((len(p), 3), dtype=np.float64)
    reg = mi.copy()

    # 0: fixed dark metal/rubber
    m0 = mi == MAT_FIXED
    if m0.any():
        rgb[m0] = _pal("dark") * shade[m0, None]
    # 1: gunmetal body + recessed dark muzzle bore
    m1 = mi == MAT_BODY
    if m1.any():
        rgb[m1] = _pal("body") * (1.0 - wear[m1] * 0.45)[:, None] * shade[m1, None]
        # Dark recessed muzzle bore on front-most face (-Y normal at muzzle)
        mz = np.array(spec["muzzle"])
        bore = m1 & (n[:, 1] < -0.85) & (p[:, 1] < mz[1] + 0.025) & (np.hypot(p[:, 0], p[:, 2] - mz[2]) < spec.get("bore_r", 0.018))
        rgb[bore] = _pal("dark") * 0.5
        reg[bore] = MAT_FIXED
    # 2: frontier worn wood/leather grip & stock
    m2 = mi == MAT_GRIP
    if m2.any():
        rgb[m2] = _pal("grip") * (0.82 + 0.34 * wood_grain[m2])[:, None] * shade[m2, None]
        if "forend_y" in spec:
            # Darken grooves between pump forend ribs
            fy0, fy1 = spec["forend_y"]
            on_forend = m2 & (p[:, 1] < fy0 + 0.005) & (p[:, 1] > fy1 - 0.005)
            if on_forend.any():
                u_f = np.clip((p[on_forend, 1] - fy0) / (fy1 - fy0), 0.0, 1.0)
                rib = np.sin(u_f * spec["forend_ribs"] * math.pi) ** 2
                rgb[on_forend] *= (0.62 + 0.52 * rib)[:, None]
    # 3: frontier brass trim
    m3 = mi == MAT_TRIM
    if m3.any():
        rgb[m3] = _pal("trim") * (1.0 - wear[m3] * 0.35)[:, None] * (0.76 + 0.42 * top[m3])[:, None]
    # 4: glowing neon plasma coils & rails (emissive!)
    m4 = mi == MAT_PLASMA
    if m4.any():
        glow = 0.85 + 0.30 * np.abs(n[m4, 0])
        # Fluted vertical dark ribs on revolver plasma cylinder
        if "cylinder" in spec:
            flute = (np.abs(np.sin(p[m4, 1] * spec.get("flute", 95.0))) > 0.22).astype(float)
            glow = glow * (0.45 + 0.65 * flute)
        rgb[m4] = _pal("plasma") * glow[:, None]
        em[m4] = _pal("plasma") * glow[:, None]

    albedo[pix] = np.clip(rgb, 0.0, 1.0)
    emit[pix] = np.clip(em, 0.0, 1.0)
    regions[pix] = reg
    filled[pix] = True

    sq = (size, size)
    albedo = _dilate(albedo.reshape(*sq, 3), filled.reshape(sq), steps=3)
    emit = _dilate(emit.reshape(*sq, 3), filled.reshape(sq), steps=2)
    regions = _dilate_ids(regions.reshape(sq), filled.reshape(sq), steps=3)

    pref = spec["prefix"]
    a_img = _save_image(f"{pref}_Albedo", albedo, os.path.join(TEX_DIR, f"{pref}_Albedo.png"))
    e_img = _save_image(f"{pref}_Emit", emit, os.path.join(TEX_DIR, f"{pref}_Emit.png"))
    _save_image(
        f"{pref}_Regions",
        np.repeat(regions[..., None] / 255.0, 3, axis=2),
        os.path.join(TEX_DIR, f"{pref}_Regions.png"),
        data=True,
    )
    _write_palette_tres(os.path.join(TEX_DIR, spec["palette_tres"]))

    mat = bpy.data.materials.new(f"M_{spec_key}")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
    a_nd = nt.nodes.new("ShaderNodeTexImage")
    a_nd.image = a_img
    a_nd.interpolation = "Closest"
    a_nd.location = (-450, 260)
    e_nd = nt.nodes.new("ShaderNodeTexImage")
    e_nd.image = e_img
    e_nd.interpolation = "Closest"
    e_nd.location = (-450, -100)
    nt.links.new(a_nd.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(e_nd.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = P["emit_strength"]
    bsdf.inputs["Roughness"].default_value = 0.78
    for ob in obs:
        ob.data.materials.clear()
        ob.data.materials.append(mat)
        # Re-zero polygon material indices to 0 (single shared atlas material!)
        for pg in ob.data.polygons:
            pg.material_index = 0
    return a_img, e_img


def _render_weapon_tile(obs, out_path, ortho_scale):
    scene = bpy.context.scene
    r = scene.render
    shading = scene.display.shading
    cam_data = bpy.data.cameras.new("_wcam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_scale
    cam = bpy.data.objects.new("_wcam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    r.engine = "BLENDER_WORKBENCH"
    shading.light = "STUDIO"
    shading.color_type = "TEXTURE"
    shading.show_object_outline = True
    r.film_transparent = True
    r.resolution_x, r.resolution_y, r.resolution_percentage = 440, 300, 100
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGBA"

    bb = [ob.matrix_world @ Vector(c) for ob in obs for c in ob.bound_box]
    ctr = sum(bb, Vector()) / len(bb)
    views = [
        (ctr + Vector((2.5, 0.0, 0.0)), (math.radians(90), 0.0, math.radians(90))),  # side profile
        (ctr + Vector((1.8, -1.6, 0.7)), None),                                       # 3/4 hero
    ]
    tiles = []
    tmp = os.path.join(REFS_DIR, "_w_tmp.png")
    os.makedirs(REFS_DIR, exist_ok=True)
    for eye, rot in views:
        cam.location = eye
        if rot is None:
            cam.rotation_euler = (ctr - eye).to_track_quat("-Z", "Y").to_euler()
        else:
            cam.rotation_euler = rot
        r.filepath = tmp
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(tmp, check_existing=False)
        w, h = im.size
        px = np.empty(w * h * 4, dtype=np.float32)
        im.pixels.foreach_get(px)
        bpy.data.images.remove(im)
        mdl = px.reshape(h, w, 4)
        bg = np.full_like(mdl, (0.14, 0.15, 0.17, 1.0))
        bg[..., :3] = bg[..., :3] * (1.0 - mdl[..., 3:4]) + mdl[..., :3] * mdl[..., 3:4]
        bg[..., 3] = 1.0
        tiles.append(bg)
    if os.path.exists(tmp):
        os.remove(tmp)
    bpy.data.objects.remove(cam)
    bpy.data.cameras.remove(cam_data)
    gap = np.full((300, 4, 4), (0.8, 0.8, 0.8, 1.0), dtype=np.float32)
    return np.concatenate([tiles[0], gap, tiles[1]], axis=1)


def build_one(spec_key, bm_fn, ortho_scale, forend_bm_fn=None):
    spec = P[spec_key]
    bpy.ops.wm.read_homefile(use_empty=True)
    col = bpy.data.collections.new("Model")
    bpy.context.scene.collection.children.link(col)

    bm = bm_fn()
    me = bpy.data.meshes.new(spec["mesh_name"])
    bm.to_mesh(me)
    bm.free()
    for pg in me.polygons:
        pg.use_smooth = False
    ob = bpy.data.objects.new(spec["mesh_name"], me)
    col.objects.link(ob)
    obs = [ob]

    if forend_bm_fn is not None:
        fbm = forend_bm_fn()
        fme = bpy.data.meshes.new(spec["forend_mesh_name"])
        fbm.to_mesh(fme)
        fbm.free()
        for pg in fme.polygons:
            pg.use_smooth = False
        fob = bpy.data.objects.new(spec["forend_mesh_name"], fme)
        fob.parent = ob
        fob.location = spec["forend_rest_center"]
        col.objects.link(fob)
        obs.append(fob)

    # Muzzle empty at barrel tip
    mz = bpy.data.objects.new("Muzzle", None)
    mz.empty_display_type = "ARROWS"
    mz.empty_display_size = 0.04
    mz.location = spec["muzzle"]
    col.objects.link(mz)

    a_img, e_img = _paint_weapon(obs, spec_key)

    tris = 0
    for o in obs:
        o.data.calc_loop_triangles()
        tris += len(o.data.loop_triangles)
    bb_all = [o.matrix_world @ Vector(c) for o in obs for c in o.bound_box]
    dims = tuple(round(max(v[i] for v in bb_all) - min(v[i] for v in bb_all), 3) for i in range(3))
    lo, hi = P["tri_budget"]
    t_ok = "ok" if lo <= tris <= hi else "OFF"
    names_str = "+".join(o.name for o in obs)
    print(f"WEAPON [{spec_key}]: {names_str} | tris {tris} ({lo}-{hi} {t_ok}) | "
          f"size {dims[0]}x{dims[1]}x{dims[2]} m | muzzle {spec['muzzle']}")

    blend_path = os.path.join(BASE_DIR, spec["blend"])
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    # Make image paths relative to saved .blend so repo stays portable
    for img in (a_img, e_img):
        img.filepath = bpy.path.relpath(img.filepath_raw)
    bpy.ops.wm.save_mainfile()

    return _render_weapon_tile(obs, None, ortho_scale)


WEAPONS = {  # spec key: arguments for build_one, top row of the preview first
    "coach_shotgun": dict(bm_fn=_build_shotgun_bm, ortho_scale=1.08, forend_bm_fn=_build_shotgun_forend_bm),
    "plasma_revolver": dict(bm_fn=_build_revolver_bm, ortho_scale=0.52),
    "signal_revolver": dict(bm_fn=lambda: _build_revolver_bm("signal_revolver"), ortho_scale=0.90),
    "signal_shotgun": dict(bm_fn=lambda: _build_shotgun_bm("signal_shotgun"), ortho_scale=1.25,
                           forend_bm_fn=lambda: _build_shotgun_forend_bm("signal_shotgun")),
}


def main():
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if set(only) - set(WEAPONS):
        sys.exit(f"build_weapons: unknown weapon in {only}, pick from {list(WEAPONS)}")
    rows = []
    for key in only or WEAPONS:
        row = build_one(key, **WEAPONS[key])
        rows += [np.full((6, row.shape[1], 4), (0.85, 0.85, 0.85, 1.0), dtype=np.float32)] if rows else []
        rows.append(row)
    sheet = np.concatenate(rows, axis=0)
    H, W = sheet.shape[:2]
    out = bpy.data.images.new("_weapons_prev", W, H, alpha=False)
    out.pixels.foreach_set(sheet.ravel())
    out_path = os.path.join(REFS_DIR, f"{'_'.join(only) or 'weapons'}_preview.png")
    out.filepath_raw = out_path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    print(f"weapons preview written: {out_path} ({W}x{H})")


if __name__ == "__main__" or "__file__" in dir():
    main()
