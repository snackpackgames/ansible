"""Signal Mystic — PS1 low-poly body build (proportions, details, rig-ready hands).

Measurements come from mystic/signal_mystic_turnaround.jfif (2.30 m tall,
1 px = 1.77 mm on the full sheet). Character faces -Y, +X is the character's left.
Symmetric parts are modelled on +X and mirrored. Re-running rebuilds the
"Model" collection from scratch, so tweak the numbers in P and run again.
To keep hand edits on other parts, strip the final build() call and run
build(only={"SM_Coat", ...}) to rebuild just the named objects in place.
Rebuilt parts come back unrigged: run anims/build_all.py afterwards to rig and animate them.

Run inside Blender: exec(open(path).read()).
"""
import math
import os

import bmesh
import numpy as np
import bpy
from mathutils import Matrix, Vector

P = {
    # CRT head
    "head_size": (0.414, 0.378, 0.414),  # w, d, h (pass-1 size shrunk 10%)
    "head_center": (0.0, -0.05, 2.027),    # base of the CRT kept at z 1.82
    "head_tilt_deg": 6.0,              # leans forward in the side view
    "screen_inset": 0.035,
    # neck / scarf
    "neck_r": 0.17, "neck_z": (1.58, 1.70),   # hidden inside the shirt, under the bandana wrap
    # coat body: open-front shell (z, width, depth, y-offset, chamfer, front gap)
    "coat_sections": [
        (0.54, 1.04, 0.80, 0.07, 0.30, 0.46),  # hem (flared)
        (0.85, 0.92, 0.70, 0.05, 0.32, 0.30),
        (1.15, 0.80, 0.58, 0.03, 0.35, 0.36),  # belt line
        (1.45, 0.86, 0.62, 0.03, 0.35, 0.51),  # chest (lapel roll point)
        (1.60, 0.92, 0.62, 0.035, 0.365, 0.47),  # lapel
        (1.74, 0.98, 0.62, 0.04, 0.38, 0.44),  # upper chest
        (1.88, 0.84, 0.58, 0.03, 0.30, 0.54),  # shoulder top (gap clears the head)
        (1.94, 0.62, 0.50, -0.03, 0.20, 0.48),  # neckline: the coat shell ends here
    ],
    # keep gap/2 < width/2 * (1 - chamfer) in every ring, or its front corners fold outward
    # folded collar: one closed solid (SM_Collar) swept around the neckline, so the coat
    # shell never folds back over itself. Profile rings, same tuple layout as above:
    "collar_rings": [
        (1.94, 0.62, 0.50, -0.03, 0.20, 0.48),   # A: sits on the coat neckline
        (2.03, 0.68, 0.56, -0.03, 0.20, 0.52),   # B: fold line (top of the stand)
        (1.985, 0.92, 0.72, 0.0, 0.25, 0.62),    # C: outer edge of the fold, over the shoulder
        (2.005, 0.76, 0.62, -0.015, 0.22, 0.56), # D: underside, lifted so straps pass beneath
    ],
    "coat_thickness": 0.018,
    # lapels: part of SM_Coat, the coat's front edge folded back over the chest. One width
    # per coat section (measured along the coat surface from the front edge; 0 = no lapel),
    # so the lapel starts at the roll point mid-chest and tucks under the collar. The fold
    # sits ~2 cm inside the coat's front gap, which is widened to make room for it.
    "lapel_width": [0.0, 0.0, 0.0, 0.0, 0.055, 0.11, 0.07, 0.0],
    "lapel_fold": 0.006,   # radius of the U where the edge turns back (gap = 2x this)
    # undershirt + trousers seen through the open coat (closed lofts)
    "shirt_sections": [
        (0.95, 0.60, 0.42, 0.04, 0.35), (1.15, 0.62, 0.44, 0.04, 0.35),
        (1.45, 0.66, 0.50, 0.03, 0.35), (1.74, 0.62, 0.48, 0.04, 0.38),  # flat top: the
    ],                                                                    # bandana sits on it
    "hips_sections": [(0.62, 0.62, 0.40, 0.04, 0.30), (0.98, 0.62, 0.42, 0.04, 0.30)],
    # bandana (SM_Bandana): a padded wrap bunched round the neck under the CRT, plus a drape
    # of stacked V-folds down the chest ending in a point, as in the reference.
    # wrap rings (z, w, d, y-offset, chamfer), bottom resting on the shirt top
    "bandana_wrap": [(1.745, 0.50, 0.56, -0.02, 0.40), (1.768, 0.52, 0.57, -0.015, 0.42),
                     (1.79, 0.44, 0.46, 0.0, 0.45)],
    # drape folds, top (front) to bottom (back): (top z, tip z, half-width, top-edge dip,
    # side drop, distance in front of the shirt, centre bulge, sideways shift of the tip).
    # Each fold overlaps the one below it and sits in front of it; the tips wander a little
    # off-centre so the cloth reads as draped rather than stamped.
    "bandana_folds": [(1.74, 1.58, 0.19, 0.02, 0.09, 0.062, 0.02, 0.015),
                      (1.67, 1.47, 0.175, 0.02, 0.08, 0.036, 0.02, -0.02),
                      (1.56, 1.34, 0.13, 0.01, 0.06, 0.018, 0.02, 0.01)],
    "bandana_thick": 0.012,
    "bandana_seat_gap": 0.003,  # the wrap's top ring follows the CRT base, this far below it
    "belt": (0.46, 0.06, 0.07, 1.15),       # w, d, h, z
    "buckle": (0.10, 0.02, 0.08),
    # harness straps (right side, mirrored): one continuous ribbon per side, laid onto
    # the coat (and lapels) surface; the guide points are projected onto it
    "strap_width": 0.075, "strap_thick": 0.02,
    "strap_spacing": 0.10,  # ribbon station spacing along the path
    "strap_lift": 0.012,    # minimum gap between the coat/lapels and the strap's underside
    # Guide path for the +X strap; the -X strap is its mirror. Pack top -> over the shoulder
    # (under the collar) -> down the chest beside the lapel -> under the armpit -> around
    # the back -> under the pack. (x, y, z) points are laid onto the coat, x from the body
    # centre. (x, y, z, normal) points are free, placed as given, and their x is measured
    # from the PACK centre (the pack sits off to one side): the strap rises out of the
    # pack top, and at the bottom leaves the coat, wraps flat under the pack base and
    # tucks up into it.
    "strap_loop": [(0.10, 0.40, 1.83, (0, 1, 0.2)),           # tucked inside the pack top
                   (0.10, 0.36, 1.885, (0, 0.6, 0.8)),        # rising out of the pack top
                   (0.20, 0.32, 1.91), (0.345, 0.29, 1.91), (0.40, 0.14, 1.92),
                   (0.39, -0.17, 1.89), (0.41, -0.25, 1.72), (0.40, -0.25, 1.50),
                   (0.40, -0.24, 1.36), (0.41, -0.22, 1.18), (0.42, -0.10, 1.12), (0.42, 0.16, 1.12),
                   (0.41, 0.29, 1.17), (0.28, 0.335, 1.23), (0.15, 0.345, 1.27),
                   (0.10, 0.365, 1.300, (0, 0.6, -0.8)),      # leaving the coat
                   (0.10, 0.41, 1.318, (0, 0.1, -1)),         # flat under the pack base
                   (0.10, 0.47, 1.318, (0, 0, -1)),
                   (0.10, 0.51, 1.345, (0, -0.3, -1))],       # tucked up into the pack
    # sleeves (right side +X, mirrored)
    "shoulder_inner": (0.30, 0.06, 1.74),  # hidden start inside the coat, sunk into the shirt
    "shoulder": (0.50, 0.06, 1.74),
    "elbow": (0.66, 0.06, 1.34),
    "cuff": (0.69, 0.02, 0.96),
    "sleeve_r": (0.12, 0.24, 0.23, 0.21),  # inner, shoulder, elbow, cuff
    # extra rings so the shoulder and elbow can bend (five each, counting the joint's own):
    # fractions along inner-shoulder, shoulder-elbow and elbow-cuff
    "sleeve_loops": [(0.35, 0.68), (0.13, 0.28, 0.70, 0.85), (0.17, 0.33)],
    # chunky turn-back cuff, top to bottom (centre, radius): centred on the glove, whose rim it
    # must hold when the wrist bends, with a loop at the wrist to bend on
    "cuff_rings": [((0.690, 0.015, 1.080), 0.240), ((0.695, 0.000, 0.950), 0.255),
                   ((0.700, -0.015, 0.835), 0.255)],
    # open hands, rig rest pose (right hand at +X, palm toward the body, fingers down).
    # Each digit is one continuous tube with edge loops at knuckle + both joints.
    "palm": ((0.70, -0.02, 0.70), (0.17, 0.34, 0.24)),    # centre, size (x thick, y wide, z)
    "finger_x": 0.705,
    "finger_y": (-0.126, -0.042, 0.042, 0.126),  # index (front) .. pinky (back)
    "finger_len": (0.20, 0.22, 0.205, 0.165),
    "finger_spread": (-0.06, -0.02, 0.02, 0.06), # y lean per unit length
    "finger_seg": (0.42, 0.32, 0.26),            # proximal, middle, distal share
    "finger_w": 0.076, "finger_t": 0.085,         # across (y), thickness (x)
    "finger_root": 0.03,                          # how far the tube starts inside the palm
    "thumb_knuckle": (0.65, -0.19, 0.69), "thumb_dir": (-0.25, -0.50, -0.83),
    "thumb_len": 0.19, "thumb_w": 0.08, "thumb_t": 0.075,
    "glove_cuff": ((0.70, -0.02, 0.80), (0.70, -0.02, 0.905), 0.18, 0.18),  # a, b, r_a, r_b
    "wrist": ((0.70, -0.01, 0.88), (0.69, 0.01, 0.97), 0.12),
    # legs + boots (right boot at +X, mirrored)
    "leg_x": 0.27, "leg_r": 0.13, "leg_z": (0.40, 0.78),
    "knee_z": 0.56, "knee_loops": 0.05,  # knee ring, and one this far above and below it
    "leg_front_tuck": 0.0622,  # front corner of the bottom ring pulled back (+Y) inside the boot
    # shaft: rings (z, w, d, y-offset, chamfer) narrow at the ankle, flaring at the top
    "boot_shaft": [(0.14, 0.26, 0.30, 0.05, 0.35), (0.30, 0.27, 0.29, 0.05, 0.35),
                   (0.42, 0.32, 0.33, 0.05, 0.35), (0.48, 0.35, 0.36, 0.05, 0.35),
                   (0.495, 0.31, 0.32, 0.05, 0.35)],
    # foot: rings across Y (y, w, h, bottom z, chamfer) from heel to a tapered round toe
    "boot_foot": [(0.21, 0.25, 0.16, 0.035, 0.40), (0.05, 0.29, 0.21, 0.035, 0.35),
                  (-0.08, 0.30, 0.14, 0.035, 0.40), (-0.16, 0.27, 0.10, 0.035, 0.50),
                  (-0.21, 0.19, 0.075, 0.035, 0.55), (-0.228, 0.12, 0.045, 0.04, 0.6)],  # rounded toe tip
    # sole: (y, w, chamfer) at fixed thickness, slightly proud of the foot all round
    "boot_sole": [(0.235, 0.27, 0.40), (0.05, 0.31, 0.30), (-0.10, 0.33, 0.35),
                  (-0.19, 0.29, 0.50), (-0.235, 0.20, 0.55)],
    "boot_sole_h": 0.04,
    # backpack radio
    "pack_size": (0.40, 0.18, 0.54),
    "pack_center": (0.0, 0.44, 1.60),     # centred on the back, as in the reference
    "pack_bevel": (0.03, 2),              # softened edges: width, segments
    "antenna": ((-0.13, 0.44, 1.86), (-0.13, 0.46, 2.38), 0.012),
    # assembly checks (report): every part rests on the part it's attached to, back down to
    # the ground. (part, rests on, max gap in m); "ground" = lowest point at z 0.
    "attach_gap": 0.005,
    "attach": [("SM_Boots", "ground"), ("SM_Legs", "SM_Boots"), ("SM_Trousers", "SM_Legs"),
               ("SM_Shirt", "SM_Trousers"), ("SM_Neck", "SM_Shirt"), ("SM_Bandana", "SM_Shirt"),
               ("SM_Head", "SM_Bandana"),           # the CRT sits on the neck wrap
               ("SM_Sleeves", "SM_Shirt"),          # shoulders join the torso
               ("SM_Hands", "SM_Sleeves"), ("SM_Coat", "SM_Sleeves"), ("SM_Collar", "SM_Coat"),
               ("SM_Straps", "SM_Coat", 0.014),     # lifted by strap_lift on purpose
               ("SM_Pack", "SM_Straps")],
    # overall height (setup preset), measured to the top of this part: (part, m, tolerance)
    "height": ("SM_Head", 2.30, 0.10),
    # --- Pass 3 textures: one code-painted atlas (albedo + emission) for every part, plus
    # a separate screen texture. Painted from 3D position, so noise and trim run across seams.
    "tex_size": 512, "screen_size": 64, "tex_dir": "textures",
    "palette": {
        "coat": "d6d3c6", "grime": "8e8a7a", "magenta": "c77ddb", "cyan": "7fe3dc",
        "shirt": "3f4a3c", "scarf": "2f3b3a", "strap": "55604a", "glove": "8a8a86",
        "boot": "6b6a5e", "sole": "2f302b", "pants": "4b5243", "belt": "2e2b27",
        "metal": "7d7f80", "dark_metal": "2b2d2e", "buckle": "9a9c9a",
        "screen": "0f3436", "glow": "4fe0d6", "led_red": "e0485a", "led_green": "5be37a",
    },
    "trim": (0.018, 0.013),       # coat edge trim: magenta band at the edge, cyan band inside
    # The trim and the pocket slits are lines about as thin as an atlas pixel, so painting them
    # gives staircases. A trim map holds the distance to them instead (R = trimmed edge, G =
    # slit; 1 = trim_range metres or more) and character_palette.gdshader draws them smoothly.
    "trim_map_size": 1024, "trim_range": 0.08, "slit": 0.007,
    "pocket": ((0.25, 1.10), (0.29, 0.96)),  # (x, z) ends of the hip pocket slit (+X side)
    "emit_strength": 0.8,
    # recolourable palette regions, in ID order (the region map stores the ID per texel):
    # (name, palette entry giving its reference colour). 0 = fixed: never recoloured.
    # "screen" is applied to the whole CRT screen material rather than painted.
    "regions": [("fixed", None), ("coat", "coat"), ("trim_outer", "magenta"), ("trim_inner", "cyan"),
                ("shirt", "shirt"), ("pants", "pants"), ("bandana", "scarf"), ("straps", "strap"),
                ("belt", "belt"), ("gloves", "glove"), ("boots", "boot"), ("metal", "metal"),
                ("screen", "glow")],
    "material_regions": {"MS_Screen": "screen"},
    # CRT faces (emoticons), in screen UV (0-1, v up). Each is a list of glowing shapes:
    #   ("eyes",)                         the shared square eyes, P["face_eyes"]
    #   ("eyes", x offset, v, half-w, half-h)   eyes of a different shape (a squint)
    #   ("rect", cx, cy, half-w, half-h)
    #   ("arc", cx, cy, radius, half-thickness, v min, v max)   ring cut to a v band
    #   ("disc", cx, cy, radius, v min, v max)                   filled, cut to a v band
    #   ("line", x0, y0, x1, y1, half-thickness)
    # "eyes" and "line" (brows) shapes make up the eyes feature, the rest the mouth; the
    # client's CRT face shader squashes and stretches the two separately. "smile" is the
    # default face baked into T_SignalMystic_Screen; every face is also written as a mask,
    # T_SignalMystic_FaceMask_<name>.png (R = eyes, G = mouth), for the animated screen.
    "face_eyes": (0.195, 0.719, 0.0585, 0.0845),  # x offset from centre, v, half-w, half-h
    "faces": {
        "smile": [("eyes",), ("arc", 0.5, 0.708, 0.403, 0.0455, -1, 0.526)],        # :)
        "grin": [("eyes",), ("disc", 0.5, 0.58, 0.32, -1, 0.58)],                    # :D
        "sad": [("eyes",), ("arc", 0.5, -0.02, 0.42, 0.0455, 0.30, 2)],             # :(
        "angry": [("eyes", 0.195, 0.69, 0.0585, 0.05),                              # >:|
                  ("line", 0.17, 0.86, 0.38, 0.79, 0.032),
                  ("line", 0.83, 0.86, 0.62, 0.79, 0.032), ("rect", 0.5, 0.38, 0.22, 0.04)],
        "surprised": [("eyes",), ("arc", 0.5, 0.36, 0.11, 0.04, -1, 2)],             # :o
        "neutral": [("eyes",), ("rect", 0.5, 0.40, 0.14, 0.04)],                     # :l
        "cat": [("eyes",), ("arc", 0.385, 0.50, 0.115, 0.042, -1, 0.50),            # :3
                ("arc", 0.615, 0.50, 0.115, 0.042, -1, 0.50)],
    },
}

COLORS = {
    "MS_Coat": (0.78, 0.76, 0.70, 1),
    "MS_Shirt": (0.22, 0.25, 0.20, 1),
    "MS_Scarf": (0.15, 0.18, 0.17, 1),
    "MS_Metal": (0.42, 0.44, 0.44, 1),
    "MS_Glove": (0.48, 0.48, 0.46, 1),
    "MS_Boot": (0.38, 0.36, 0.32, 1),
    "MS_Pants": (0.24, 0.24, 0.20, 1),
    "MS_Screen": (0.0, 0.85, 0.85, 1),
}


def mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    col = COLORS[name]
    m.diffuse_color = col
    try:
        m.use_nodes = True
    except Exception:
        pass
    bsdf = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf:
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Roughness"].default_value = 0.9
        if name == "MS_Screen":
            bsdf.inputs["Emission Color"].default_value = col
            bsdf.inputs["Emission Strength"].default_value = 3.0
    return m


def collection(only=None):
    root = next((c for c in bpy.data.collections if c.name.startswith("Ansible_Signal")), None)
    col = bpy.data.collections.get("Model")
    if col is None:
        col = bpy.data.collections.new("Model")
        (root.children if root else bpy.context.scene.collection.children).link(col)
    for ob in list(col.objects):
        if ob.type != "MESH" or (only is not None and ob.name not in only):
            continue  # keep the armature: rig_signal_mystic.py rebuilds it
        data = ob.data
        bpy.data.objects.remove(ob)
        if data and data.users == 0:
            bpy.data.meshes.remove(data)
    return col


_ONLY = None  # set by build(only=...): objects outside it are left as they are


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


def box(bm, center, size, rot=None):
    res = bmesh.ops.create_cube(bm, size=1.0)
    m = Matrix.Diagonal((*size, 1.0))
    if rot:
        m = rot.to_4x4() @ m
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ m, verts=res["verts"])
    return res["verts"]


def ring(cx, cy, z, w, d, ch):
    """8-vert chamfered rectangle (PS1 friendly)."""
    hw, hd = w / 2, d / 2
    cw, cd = hw * ch, hd * ch
    pts = [(hw - cw, -hd), (hw, -hd + cd), (hw, hd - cd), (hw - cw, hd),
           (-hw + cw, hd), (-hw, hd - cd), (-hw, -hd + cd), (-hw + cw, -hd)]
    return [Vector((cx + x, cy + y, z)) for x, y in pts]


def loft(bm, sections, cx=0.0):
    rings = [[bm.verts.new(v) for v in ring(cx, yo, z, w, d, ch)] for z, w, d, yo, ch in sections]
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def ring_xz(cx, y, zb, w, h, ch):
    """8-vert chamfered rectangle in the XZ plane (for lofting along Y), bottom at zb."""
    hw, hh = w / 2, h / 2
    cw, chh = hw * ch, hh * ch
    cz = zb + hh
    pts = [(hw - cw, -hh), (hw, -hh + chh), (hw, hh - chh), (hw - cw, hh),
           (-hw + cw, hh), (-hw, hh - chh), (-hw, -hh + chh), (-hw + cw, -hh)]
    return [Vector((cx + x, y, cz + z)) for x, z in pts]


def closed_loft(bm, rings_xyz):
    """Bridge closed rings and cap both ends. Normals are fixed up by new_obj."""
    rings = [[bm.verts.new(v) for v in r] for r in rings_xyz]
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def digit(bm, knuckle, direction, length, segs, w, t, root, thick_axis=(1, 0, 0)):
    """One rig-ready finger: continuous box tube with loops at root, knuckle, 2 joints, tip."""
    d = Vector(direction).normalized()
    side = d.cross(Vector(thick_axis)).normalized()
    tk = side.cross(d).normalized()
    k = Vector(knuckle)
    stations = [(-root, 1.0), (0.0, 1.06), (length * segs[0], 1.05),
                (length * (segs[0] + segs[1]), 1.0), (length, 0.82)]
    rings = []
    for s_, f in stations:
        c = k + d * s_
        hw, ht = w / 2 * f, t / 2 * f
        rings.append([c + side * sx * hw + tk * sz * ht for sx, sz in ((1, 1), (-1, 1), (-1, -1), (1, -1))])
    closed_loft(bm, rings)


def open_ring(cx, cy, w, d, ch, gap):
    """10-vert chamfered rectangle with an opening at the front (-Y), CCW from the right edge."""
    hw, hd = w / 2, d / 2
    cw, cd = hw * ch, hd * ch
    g = gap / 2
    return [(g, -hd), (hw - cw, -hd), (hw, -hd + cd), (hw, hd - cd), (hw - cw, hd),
            (-hw + cw, hd), (-hw, hd - cd), (-hw, -hd + cd), (-hw + cw, -hd), (-g, -hd)], cx, cy


def open_loft(bm, rings_xyz):
    """Bridge open rings (lists of xyz) without closing the seam or capping."""
    rings = [[bm.verts.new(v) for v in r] for r in rings_xyz]
    for a, b in zip(rings, rings[1:]):
        for i in range(len(a) - 1):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))


def lapel_points(ring, lw, r):
    """Apex, middle and tip of the lapel fold-back at one coat ring (+X side).

    The coat's front edge turns back through a small U (radius r) and lies 2r off the
    coat surface, following it round the chest for `lw`. The middle point sits on the
    ring's corner when the lapel wraps past it, so the lapel never cuts the corner."""
    z = ring[0].z
    poly = [p.xy for p in ring[:5]]  # front edge, then round the +X side

    def seg(i):
        t = (poly[i + 1] - poly[i]).normalized()
        return t, Vector((t.y, -t.x))  # tangent, outward normal

    def at(s):
        for i in range(len(poly) - 1):
            L = (poly[i + 1] - poly[i]).length
            if s <= L or i == len(poly) - 2:
                t, n = seg(i)
                return poly[i] + t * s, n
            s -= L

    t0, n0 = seg(0)
    corner = (poly[1] - poly[0]).length
    if lw * 0.15 < corner < lw * 0.85:
        mid, mn = poly[1], (n0 + seg(1)[1]).normalized()
    else:
        mid, mn = at(lw / 2)
    tip, tn = at(lw)
    # semicircular U in 60-degree steps (one sharp step makes Solidify's even offset spike)
    u = [poly[0] + n0 * r * (1 - math.cos(a)) - t0 * r * math.sin(a)
         for a in (math.pi / 3, 2 * math.pi / 3, math.pi)]
    return [Vector((p.x, p.y, z)) for p in (*u, mid + mn * 2 * r, tip + tn * 2 * r)]


def coat_loft(bm, rings, widths, r):
    """Open coat loft with the lapels folded back from both front edges. The small U of
    the fold runs the full length of the opening (a rolled front edge); on rings with no
    lapel its middle and tip collapse onto the U's apex, giving the lapel pointed ends.
    (Collapsing onto the edge vertex itself would make a hairpin that Solidify spikes.)"""
    rows = []
    for ring, lw in zip(rings, widths):
        vs = [bm.verts.new(p) for p in ring]
        pts = lapel_points(ring, max(lw, 1e-3), r)
        if lw <= 0:
            pts = pts[:3] + [pts[2]] * 2
        R, L = [], []
        for k, p in enumerate(pts):  # collapsed points reuse the U's last vertex
            new = k < 3 or lw > 0
            R.append(bm.verts.new(p) if new else R[2])
            L.append(bm.verts.new((-p.x, p.y, p.z)) if new else L[2])
        rows.append(R[::-1] + vs + L)
    for a, b in zip(rows, rows[1:]):
        for i in range(len(a) - 1):
            face = []
            for v in (a[i], a[i + 1], b[i + 1], b[i]):
                if v not in face:
                    face.append(v)
            if len(face) >= 3:
                bm.faces.new(face)


def coat_front_y(z):
    """Coat front surface y at height z (linear between coat sections)."""
    secs = [(s[0], s[3] - s[2] / 2) for s in P["coat_sections"]]
    for (z0, y0), (z1, y1) in zip(secs, secs[1:]):
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0)
            return y0 + (y1 - y0) * t
    return secs[0][1] if z < secs[0][0] else secs[-1][1]


def slab(bm, outline, thickness, direction):
    """Planar ngon from xyz outline, extruded by thickness along direction."""
    verts = [bm.verts.new(v) for v in outline]
    face = bm.faces.new(verts)
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    moved = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=Vector(direction) * thickness, verts=moved)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])


def strap_ribbon(bm, pts, width, thick, surf, spacing, lift, iters=40, max_push=0.05):
    """One continuous strap: a single closed rectangular band swept along a guide path.

    Guide points are (x, y, z) to lay onto the coat surface, or (x, y, z, normal) for
    free points placed exactly as given with that outward normal (the strap leaving
    the coat, wrapping under the pack, its ends tucked inside the pack). The path is
    resampled every `spacing`; samples between two free points stay free, the rest are
    projected onto the surface (`surf.project`) and lifted off it. A clearance pass
    then pushes projected samples outward wherever any point of the strap's underside
    (centre or edges, at samples or between them) comes closer than `lift` to a
    surface, so it bridges creases and lapel edges like a real strap.
    """
    guide = [(Vector(p[:3]), Vector(p[3]).normalized() if len(p) > 3 else None) for p in pts]
    samples = []  # (point, given normal or None)
    for (a, na), (b, nb) in zip(guide, guide[1:]):
        n = max(1, math.ceil((b - a).length / spacing))
        for k in range(n):
            f = k / n
            free = na is not None and (nb is not None or k == 0)
            samples.append((a.lerp(b, f), na.lerp(nb, f).normalized() if free and nb is not None
                            else (na if free else None)))
    samples.append(guide[-1])
    last = len(samples) - 1
    free = [n is not None for _, n in samples]
    locs, nrms = [], []
    for p, n in samples:
        if n is not None:
            locs.append(p)
            nrms.append(n)
        else:
            loc, nrm = surf.project(p)
            locs.append(loc)
            nrms.append(nrm)
    # smooth normals across the coat's flat-shaded creases so the strap doesn't kink
    nrms = [n if free[i] else (nrms[max(i - 1, 0)] + n * 2 + nrms[min(i + 1, last)]).normalized()
            for i, n in enumerate(nrms)]
    under = lift + thick / 2  # centre-to-surface distance the underside needs
    cen = [loc if free[i] else loc + n * under for i, (loc, n) in enumerate(zip(locs, nrms))]
    # straps run taut: relax the laid-on samples toward their neighbours so the band
    # doesn't wobble over every crease it crosses (the clearance pass re-lifts it after)
    for _ in range(3):
        cen = [c if free[i] or i in (0, last) else c.lerp((cen[i - 1] + cen[i + 1]) / 2, 0.5)
               for i, c in enumerate(cen)]
    nrms = [n if free[i] else (nrms[max(i - 2, 0)] + nrms[max(i - 1, 0)] + n + nrms[min(i + 1, last)]
                               + nrms[min(i + 2, last)]).normalized() for i, n in enumerate(nrms)]

    def frames():
        out = []
        for i, n in enumerate(nrms):
            t = (cen[min(i + 1, last)] - cen[max(i - 1, 0)]).normalized()
            side = t.cross(n).normalized()
            out.append((side, side.cross(t).normalized()))
        return out

    moved = [0.0] * len(cen)
    for _ in range(iters):
        fr = frames()
        push = [0.0] * len(cen)
        for i in range(last):
            for f in (0.0, 0.25, 0.5, 0.75):
                c = cen[i].lerp(cen[i + 1], f)
                side = fr[i][0].lerp(fr[i + 1][0], f)
                up = fr[i][1].lerp(fr[i + 1][1], f)
                for sx in (-1, 0, 1):
                    q = c + side * (sx * width / 2) - up * (thick / 2)  # underside point
                    gap = surf.clearance(q)
                    if gap < lift * 0.75:
                        need = lift - gap
                        for j, wgt in ((i, 1 - f), (i + 1, f)):
                            if not free[j]:
                                push[j] = max(push[j], need * (0.5 + wgt))
        push = [min(d, max_push - m) for d, m in zip(push, moved)]  # never fly off
        if max(push) <= 1e-6:
            break
        moved = [m + d for m, d in zip(moved, push)]
        cen = [c + n * d for c, n, d in zip(cen, nrms, push)]
    fr = frames()
    hw, ht = width / 2, thick / 2
    rings = [[c + side * sx * hw + up * sz * ht for sx, sz in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
             for c, (side, up) in zip(cen, fr)]
    closed_loft(bm, rings)


class SurfaceSet:
    """Coat surface (bmeshes) plus closed objects lying on it (lapels).

    project(p)   -> (location, outward normal) on the outermost surface near p
    clearance(q) -> signed distance from q to the nearest surface (negative = inside)
    """

    def __init__(self, bm_list, outer_objects=(), obstacles=()):
        from mathutils.bvhtree import BVHTree
        for b in bm_list:
            b.normal_update()  # BVH normals come from the faces: zero until computed
        self.base = [BVHTree.FromBMesh(b) for b in bm_list]
        dg = bpy.context.evaluated_depsgraph_get()
        self.outer = [BVHTree.FromObject(o, dg) for o in outer_objects]
        # closed solids to keep clear of, but never laid onto (the sleeves)
        self.solids = self.outer + [BVHTree.FromObject(o, dg) for o in obstacles]

    @staticmethod
    def _out(p, nrm):
        """Orient a coat-shell normal away from the body's axis."""
        return nrm if nrm.dot(p - Vector((0.0, 0.05, min(p.z, 1.75)))) >= 0 else -nrm

    def project(self, p):
        best = None
        for tr in self.base:
            loc, nrm, _, dist = tr.find_nearest(p)
            if loc is not None and (best is None or dist < best[2]):
                best = (loc, nrm, dist)
        loc, nrm = best[0], self._out(p, best[1])
        for tr in self.outer:
            hit, hn, _, _ = tr.ray_cast(loc + nrm * 0.12, -nrm, 0.12)
            if hit is not None:
                loc, nrm = hit, (hn if hn.dot(nrm) >= 0 else -hn)
        return loc, nrm

    def clearance(self, q, reach=0.15):
        gap = reach
        for tr in self.base:
            loc, nrm, _, _ = tr.find_nearest(q, reach)
            if loc is not None:
                gap = min(gap, (q - loc).dot(self._out(loc, nrm)))
        for tr in self.solids:  # closed solids: inside/outside by ray parity, not by
            loc, _, _, d = tr.find_nearest(q, reach)  # face normal (wrong near edges)
            if loc is not None:
                gap = min(gap, -d if self._inside(tr, q) else d)
        return gap

    @staticmethod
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


def crt_base_z(x, y):
    """Height of the (tilted) CRT head's bottom face above the point (x, y)."""
    tilt = Matrix.Rotation(math.radians(P["head_tilt_deg"]), 3, "X")
    c = Vector(P["head_center"]) + tilt @ Vector((0.0, 0.0, -P["head_size"][2] / 2))
    n = tilt @ Vector((0.0, 0.0, -1.0))
    return c.z - (n.x * (x - c.x) + n.y * (y - c.y)) / n.z


def shirt_front_y(z):
    """Shirt front surface y at height z (linear between shirt sections, clamped)."""
    secs = [(s[0], s[3] - s[2] / 2) for s in P["shirt_sections"]]
    for (z0, y0), (z1, y1) in zip(secs, secs[1:]):
        if z0 <= z <= z1:
            return y0 + (y1 - y0) * (z - z0) / (z1 - z0)
    return secs[0][1] if z < secs[0][0] else secs[-1][1]


def bandana_fold(bm, z_top, z_tip, hw, dip, side_drop, fwd, bulge, shift, thick):
    """One V-fold of the bandana drape: a thick cloth panel, 5 columns x 3 rows.

    Its top edge dips slightly in the middle, its bottom edge is a V down to z_tip, and
    the middle bows forward by `bulge` like hanging cloth. It sits `fwd` in front of the
    shirt; thickness goes back toward the body.
    """
    xs = (-1.0, -0.5, 0.0, 0.5, 1.0)
    grid = []
    for row in (0.0, 0.5, 1.0):  # top, middle, bottom
        verts = []
        for u in xs:
            a = 1.0 - abs(u)  # 1 at the centre, 0 at the sides
            z_t = z_top - dip * a
            z_b = (z_top - side_drop) + (z_tip - (z_top - side_drop)) * a
            z = z_t + (z_b - z_t) * row
            sag = bulge * a * (0.6 + 0.4 * math.sin(math.pi * row))  # fullest mid-fold
            x = u * hw * (1.0 - 0.15 * row * a) + shift * row * a
            verts.append(bm.verts.new((x, shirt_front_y(z) - fwd - sag, z)))
        grid.append(verts)
    faces = [bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]))
             for r in range(2) for c in range(4)]
    ext = bmesh.ops.extrude_face_region(bm, geom=faces)
    moved = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=Vector((0.0, thick, 0.0)), verts=moved)


def tube(bm, pts, radii, sides=6, ref=(0, 1, 0)):
    """Tapered low-poly tube through a list of points, capped.

    Every ring is oriented from the same reference axis (projected off the
    tangent), so ring vertices line up along the tube with no built-in twist:
    vertex k of each ring stays on the same side of the limb, which keeps
    edges straight for skinning.
    """
    pts = [Vector(p) for p in pts]
    ref = Vector(ref)
    rings = []
    for i, (p, r) in enumerate(zip(pts, radii)):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == len(pts) - 1:
            t = pts[-1] - pts[-2]
        else:
            t = (pts[i + 1] - pts[i] ).normalized() + (pts[i] - pts[i - 1]).normalized()
        t.normalize()
        u = (ref - t * ref.dot(t)).normalized()
        v = t.cross(u)
        rings.append([bm.verts.new(p + u * (r * math.cos(a)) + v * (r * math.sin(a)))
                      for a in (2 * math.pi * k / sides + math.pi / sides for k in range(sides))])
    for a, b in zip(rings, rings[1:]):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return rings


def ring_normals(pts):
    """Direction each of tube()'s rings faces: along the end segments, halfway round each bend."""
    d = [(b - a).normalized() for a, b in zip(pts, pts[1:])]
    return [d[0], *((a + b).normalized() for a, b in zip(d, d[1:])), d[-1]]


def cut_loop(bm, point, normal):
    """Add an edge loop where a plane crosses the mesh, without changing its shape."""
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                           plane_co=point, plane_no=normal)


def build(only=None):
    """Rebuild the Model collection. `only` = set of object names to rebuild in place,
    leaving every other object (and any hand edits on it) untouched."""
    global _ONLY
    _ONLY = set(only) if only is not None else None
    col = collection(_ONLY)

    old = bpy.data.objects.get("Signal_Mystic_Blockout")
    if old:
        old.hide_set(True)
        old.hide_render = True

    # --- CRT head with recessed screen ---
    bm = bmesh.new()
    w, d, h = P["head_size"]
    box(bm, (0, 0, 0), (w, d, h))
    front = next(f for f in bm.faces if f.normal.y < -0.9)
    inset = bmesh.ops.inset_individual(bm, faces=[front], thickness=0.06)
    bmesh.ops.translate(bm, vec=(0, P["screen_inset"], 0), verts=front.verts)
    front.material_index = 1
    tilt = Matrix.Rotation(math.radians(P["head_tilt_deg"]), 3, "X")
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=tilt, verts=bm.verts)
    bmesh.ops.translate(bm, vec=P["head_center"], verts=bm.verts)
    new_obj("SM_Head", bm, col, ["MS_Metal", "MS_Screen"])

    # --- neck / scarf ---
    bm = bmesh.new()
    z0, z1 = P["neck_z"]
    tube(bm, [(0, 0.0, z0), (0, -0.02, z1)], [P["neck_r"], P["neck_r"] * 0.9], sides=8)
    new_obj("SM_Neck", bm, col, ["MS_Shirt"])

    # --- coat body: open-front shell ending at the neckline ---
    bm = bmesh.new()
    rings = []
    for z, w, d, yo, ch, gap in P["coat_sections"]:
        pts, cx, cy = open_ring(0.0, yo, w, d, ch, gap)
        rings.append([Vector((cx + x, cy + y, z)) for x, y in pts])
    open_loft(bm, rings)
    coat_surface = bm  # straps are laid onto this (the lapels are ray-cast on SM_Coat)
    bm = bmesh.new()
    coat_loft(bm, rings, P["lapel_width"], P["lapel_fold"])
    coat = new_obj("SM_Coat", bm, col, ["MS_Coat"], closed=False)
    if not coat.modifiers.get("Thickness"):
        sol = coat.modifiers.new("Thickness", "SOLIDIFY")
        sol.thickness = P["coat_thickness"]
        sol.offset = -1.0
        sol.use_even_offset = True      # without these the inner shell crosses itself
        sol.use_quality_normals = True  # where the shoulder slope turns in to the neckline

    # --- folded collar: closed solid swept around the neckline (profile A-B-C-D) ---
    bm = bmesh.new()
    rings = []
    for z, w, d, yo, ch, gap in P["collar_rings"]:
        pts, cx, cy = open_ring(0.0, yo, w, d, ch, gap)
        rings.append([bm.verts.new((cx + x, cy + y, z)) for x, y in pts])
    for a, b in zip(rings, rings[1:] + rings[:1]):
        for i in range(len(a) - 1):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    bm.faces.new([r[0] for r in rings])
    bm.faces.new([r[-1] for r in rings])
    new_obj("SM_Collar", bm, col, ["MS_Coat"])

    # --- undershirt, trousers, scarf, belt ---
    bm = bmesh.new()
    loft(bm, P["shirt_sections"])
    new_obj("SM_Shirt", bm, col, ["MS_Shirt"])

    # --- bandana: neck wrap + layered drape ---
    bm = bmesh.new()
    rings = [ring(0.0, yo, z, w, d, ch) for z, w, d, yo, ch in P["bandana_wrap"]]
    for v in rings[-1]:  # top ring follows the tilted CRT base so the head sits on it
        v.z = crt_base_z(v.x, v.y) - P["bandana_seat_gap"]
    closed_loft(bm, rings)
    for fold in P["bandana_folds"]:
        bandana_fold(bm, *fold, P["bandana_thick"])
    new_obj("SM_Bandana", bm, col, ["MS_Scarf"])

    bm = bmesh.new()
    loft(bm, P["hips_sections"])
    bw, bd, bh, bz = P["belt"]
    shirt_front = min(s[3] - s[2] / 2 for s in P["shirt_sections"] if abs(s[0] - bz) < 0.01)
    box(bm, (0, shirt_front + bd / 2 - 0.035, bz), (bw, bd, bh))
    kw, kd, kh = P["buckle"]
    box(bm, (0, shirt_front - 0.04 - kd / 2, bz), (kw, kd, kh))
    new_obj("SM_Trousers", bm, col, ["MS_Pants"])

    # --- sleeves + cuffs (mirrored) ---
    bm = bmesh.new()
    path = [Vector(P[k]) for k in ("shoulder_inner", "shoulder", "elbow", "cuff")]
    tube(bm, path, P["sleeve_r"], sides=6)
    facing = ring_normals(path)
    for i, cuts in enumerate(P["sleeve_loops"]):  # before the cuff ring, so it stays uncut
        for t in cuts:  # tilted between the rings either side, so cuts never cross them
            cut_loop(bm, path[i].lerp(path[i + 1], t), facing[i].lerp(facing[i + 1], t))
    for (c, _), ring_verts in zip(P["cuff_rings"], tube(bm, *zip(*P["cuff_rings"]), sides=6)):
        for v in ring_verts:
            v.co.z = c[2]  # level rings, so the trim runs straight
    new_obj("SM_Sleeves", bm, col, ["MS_Coat"], mirror=True)

    # --- backpack radio + antenna ---
    bm = bmesh.new()
    v = box(bm, P["pack_center"], P["pack_size"])
    bw, bs = P["pack_bevel"]
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges if all(x in v for x in e.verts)],
                    offset=bw, segments=bs, profile=0.5, affect="EDGES", clamp_overlap=True)
    a0, a1, ar = P["antenna"]
    tube(bm, [a0, a1], [ar, ar], sides=4)
    new_obj("SM_Pack", bm, col, ["MS_Metal"])

    # --- harness straps (mirrored) ---
    bm = bmesh.new()
    bpy.context.view_layer.update()
    solids = [o for o in (bpy.data.objects.get("SM_Sleeves"), bpy.data.objects.get("SM_Pack")) if o]
    surf = SurfaceSet([coat_surface], [coat], solids)  # coat solid: lapels included
    pack_x = P["pack_center"][0]
    for sign in (1, -1):  # built per side: the ends follow the off-centre pack, not the spine
        guide = []
        for g in P["strap_loop"]:
            if len(g) > 3:
                nx, ny, nz = g[3]
                guide.append((pack_x + sign * g[0], g[1], g[2], (sign * nx, ny, nz)))
            else:
                guide.append((sign * g[0], g[1], g[2]))
        strap_ribbon(bm, guide, P["strap_width"], P["strap_thick"], surf,
                     P["strap_spacing"], P["strap_lift"])
    coat_surface.free()
    new_obj("SM_Straps", bm, col, ["MS_Pants"])

    # --- hands (mirrored): palm, four 3-joint fingers, 3-joint thumb, glove cuff ---
    bm = bmesh.new()
    pc, ps = P["palm"]
    v = box(bm, pc, ps)
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges if all(x in v for x in e.verts)],
                    offset=0.02, segments=1, affect="EDGES")
    kz = pc[2] - ps[2] / 2
    for y, L, spread in zip(P["finger_y"], P["finger_len"], P["finger_spread"]):
        digit(bm, (P["finger_x"], pc[1] + y, kz), (0.0, spread, -1.0), L, P["finger_seg"],
              P["finger_w"], P["finger_t"], P["finger_root"])
    digit(bm, P["thumb_knuckle"], P["thumb_dir"], P["thumb_len"], P["finger_seg"],
          P["thumb_w"], P["thumb_t"], P["finger_root"])
    ga, gb, ra, rb = P["glove_cuff"]
    tube(bm, [ga, gb], [ra, rb], sides=8)
    wa, wb, wr = P["wrist"]
    tube(bm, [wa, wb], [wr, wr], sides=6, ref=(1, 0, 0))
    new_obj("SM_Hands", bm, col, ["MS_Glove"], mirror=True)

    # --- legs (mirrored) ---
    bm = bmesh.new()
    lx = P["leg_x"]
    z0, z1 = P["leg_z"]
    rings = tube(bm, [(lx, 0, z0), (lx, 0, z1)], [P["leg_r"], P["leg_r"] * 1.1], sides=6,
                 ref=(1, 0, 0))
    min(rings[0], key=lambda v: v.co.y).co.y += P["leg_front_tuck"]
    for dz in (-P["knee_loops"], 0.0, P["knee_loops"]):
        cut_loop(bm, (lx, 0, P["knee_z"] + dz), (0, 0, 1))
    new_obj("SM_Legs", bm, col, ["MS_Pants"], mirror=True)

    # --- boots (mirrored): flared shaft, tapered foot, sole ---
    bm = bmesh.new()
    closed_loft(bm, [ring(lx, yo, z, w, d, ch) for z, w, d, yo, ch in P["boot_shaft"]])
    closed_loft(bm, [ring_xz(lx, y, zb, w, h, ch) for y, w, h, zb, ch in P["boot_foot"]])
    sole_start = len(bm.faces)
    closed_loft(bm, [ring_xz(lx, y, 0.0, w, P["boot_sole_h"], ch) for y, w, ch in P["boot_sole"]])
    bm.faces.ensure_lookup_table()
    for f in bm.faces[sole_start:]:
        f.material_index = 1
    new_obj("SM_Boots", bm, col, ["MS_Boot", "MS_Pants"], mirror=True)


    texture(col)
    report(col)


# ---------------------------------------------------------------------------------------
# Pass 3: textures. Every part is unwrapped into one atlas (uniform texel density), then
# each atlas pixel is painted from the 3D point it maps to: base colour, grime noise,
# painted shading, and details (coat-edge trim, pockets, buttons, belt, dials, LEDs).
# A matching emission atlas makes the trim and LEDs glow. The CRT screen face gets its
# own small texture so expressions can be swapped later.
# ---------------------------------------------------------------------------------------

def _hex(h):
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


def _pal(name):
    return _hex(P["palette"][name])


def _smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _vnoise(p, seed):
    """Smooth 3D value noise in [0, 1] (vectorised)."""
    i = np.floor(p)
    f = p - i
    f = f * f * (3 - 2 * f)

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


def _seg_dist(p, a, b, chunk=8192):
    """Distance from each point to the nearest of the segments a[k]-b[k]."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    ab = b - a
    ll = np.maximum((ab * ab).sum(-1), 1e-12)
    out = np.empty(len(p))
    for s in range(0, len(p), chunk):
        q = p[s:s + chunk, None, :] - a[None]
        t = np.clip((q * ab[None]).sum(-1) / ll, 0.0, 1.0)
        out[s:s + chunk] = np.linalg.norm(q - t[..., None] * ab[None], axis=-1).min(1)
    return out


def _mix(a, b, t):
    t = np.asarray(t, float)[..., None] if np.ndim(t) else t
    return a * (1 - t) + b * t


def unwrap_atlas(objs):
    """Smart-project every part together and pack them into one 0-1 atlas."""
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
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004,
                             scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.006, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in objs:
        o.select_set(False)


def _samples(ob, size, spill=0.0):
    """Rasterise the object's UV triangles: atlas pixel index, 3D point, face normal and
    polygon index for every covered pixel (screen faces skipped: they have their own map).
    `spill` also covers that many pixels around each triangle, continuing its plane; pixels
    then come nearest triangle last, so plain assignment keeps the nearest."""
    me = ob.data
    me.calc_loop_triangles()
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * size
    co = np.array([tuple(ob.matrix_world @ v.co) for v in me.vertices])
    fn = np.array([tuple((ob.matrix_world.to_3x3() @ p.normal).normalized()) for p in me.polygons])
    skip = {i for i, s in enumerate(me.materials) if s and s.name == "MS_Screen"}
    pix, pos, face, out = [], [], [], []
    for t in me.loop_triangles:
        if t.material_index in skip:
            continue
        L, V = list(t.loops), list(t.vertices)
        A, B, C = uv[L[0]], uv[L[1]], uv[L[2]]
        x0, x1 = int(np.floor(min(A[0], B[0], C[0]) - spill)), int(np.ceil(max(A[0], B[0], C[0]) + spill))
        y0, y1 = int(np.floor(min(A[1], B[1], C[1]) - spill)), int(np.ceil(max(A[1], B[1], C[1]) + spill))
        gx, gy = np.meshgrid(np.arange(max(x0, 0), min(x1, size)), np.arange(max(y0, 0), min(y1, size)))
        pts = np.stack([gx.ravel() + 0.5, gy.ravel() + 0.5], 1)
        v0, v1, v2 = B - A, C - A, pts - A
        den = v0[0] * v1[1] - v1[0] * v0[1]
        if abs(den) < 1e-12:
            continue
        w1 = (v2[:, 0] * v1[1] - v1[0] * v2[:, 1]) / den
        w2 = (v0[0] * v2[:, 1] - v2[:, 0] * v0[1]) / den
        w0 = 1 - w1 - w2
        if spill:  # pixels outside the triangle: weight times height over each edge
            over = np.max([-w * abs(den) / np.linalg.norm(e) for w, e in
                           ((w0, C - B), (w1, C - A), (w2, B - A))], axis=0)
            ins = over <= spill
            out.append(np.maximum(over[ins], 0.0))
        else:
            ins = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        P3 = co[V]
        pos.append(w0[ins, None] * P3[0] + w1[ins, None] * P3[1] + w2[ins, None] * P3[2])
        pix.append((gy.ravel()[ins]) * size + gx.ravel()[ins])
        face.append(np.full(ins.sum(), t.polygon_index))
    if not pix:
        return None
    pix, pos, face = np.concatenate(pix), np.concatenate(pos), np.concatenate(face)
    if spill:
        order = np.argsort(-np.concatenate(out), kind="stable")
        pix, pos, face = pix[order], pos[order], face[order]
    return pix, pos, fn[face], face


def _shade(rgb, n, k=0.16):
    """Painted soft light from above, so the PS1 look holds up under flat engine lighting."""
    return rgb * (1 - k + k * (0.5 + 0.5 * n[:, 2]))[:, None]


def _grimy(p, n, base, amount=1.0):
    """Dusty coat cloth: blotches, specks, and dirt rising from the hem."""
    blot = _smooth(0.55, 0.78, _fbm(p, 5.0, 1)) * 0.5
    speck = (_fbm(p, 38.0, 2) > 0.70) * 0.35
    hem = np.clip((1.0 - p[:, 2]) / 0.45, 0.0, 1.0)
    g = np.clip((blot * (0.6 + hem) + speck * 0.6 + hem * 0.35 * _fbm(p, 9.0, 3)) * amount, 0, 0.8)
    return _shade(_mix(base, _pal("grime"), g), n)


def _bands(d):
    """Magenta at the edge, cyan just inside it: returns (magenta mask, cyan mask)."""
    m, c = P["trim"]
    return d < m, (d >= m) & (d < m + c)


def trim_distance(ob, p, n, face):
    """Metres from each sample to the nearest trimmed edge and pocket slit; None if no trim."""
    far = np.full(len(p), P["trim_range"])
    if ob.name == "SM_Coat":
        (x0, z0), (x1, z1) = P["pocket"]
        pa = [(x0, coat_front_y(z0), z0), (-x0, coat_front_y(z0), z0)]
        pb = [(x1, coat_front_y(z1), z1), (-x1, coat_front_y(z1), z1)]
        slit = np.where(n[:, 1] < -0.3, _seg_dist(p, pa, pb), far)
        return _seg_dist(p, *_boundary_segments(ob, lambda i, j: max(i.z, j.z) < 1.93)), slit
    if ob.name == "SM_Collar":
        z, w, d, yo, ch, gap = P["collar_rings"][2]  # C: the folded edge
        pts, cx, cy = open_ring(0.0, yo, w, d, ch, gap)
        ring_c = np.array([(cx + x, cy + y, z) for x, y in pts])
        return _seg_dist(p, ring_c[:-1], ring_c[1:]), far
    if ob.name == "SM_Sleeves":
        levels = {round(c[2], 3) for c, _ in P["cuff_rings"]}
        me = ob.data
        zs = lambda pg: {round(me.vertices[v].co.z, 3) for v in pg.vertices}
        cuff = _face_tag(ob, lambda pg: len(zs(pg)) == 2 and zs(pg) <= levels)[face]  # sides
        d = np.minimum(np.abs(p[:, 2] - max(levels)), np.abs(p[:, 2] - min(levels)))
        return np.where(cuff, d, far), far
    return None


def bake_trim_map(objs, size):
    """size x size x 3 array: distances as in P["trim_map_size"], continued a little past each UV
    island so linear filtering stays true up to the hem."""
    out = np.ones((size * size, 3))
    out[:, 2] = 0.0
    for ob in objs:
        smp = _samples(ob, size, spill=2.0)
        if smp is None:
            continue
        pix, pos, nrm, face = smp
        d = trim_distance(ob, pos, nrm, face)
        if d is not None:
            out[pix, :2] = np.clip(np.stack(d, 1) / P["trim_range"], 0, 1)
    return out.reshape(size, size, 3)


def _apply_trim(rgb, emit, d):
    """Paint the trim, for Blender's preview only."""
    for mask, name in zip(_bands(d), ("magenta", "cyan")):
        rgb[mask] = _pal(name)
        emit[mask] = _pal(name)


def _region(name):
    """Palette-region ID (index into P["regions"]); 0 = fixed colour."""
    return next(i for i, (n, _) in enumerate(P["regions"]) if n == name)


# which palette region each part paints into before its details override it
PART_REGION = {"SM_Coat": "coat", "SM_Collar": "coat", "SM_Sleeves": "coat", "SM_Shirt": "shirt",
               "SM_Neck": "shirt", "SM_Bandana": "bandana", "SM_Straps": "straps",
               "SM_Hands": "gloves", "SM_Boots": "boots", "SM_Trousers": "pants", "SM_Legs": "pants",
               "SM_Head": "metal", "SM_Pack": "metal"}


def _boundary_segments(ob, keep):
    me = ob.data
    count = {}
    for pgon in me.polygons:
        for ek in pgon.edge_keys:
            count[ek] = count.get(ek, 0) + 1
    a, b = [], []
    for (i, j), c in count.items():
        if c == 1:
            pi, pj = ob.matrix_world @ me.vertices[i].co, ob.matrix_world @ me.vertices[j].co
            if keep(pi, pj):
                a.append(tuple(pi))
                b.append(tuple(pj))
    return np.array(a), np.array(b)


def _face_tag(ob, test):
    return np.array([test(pg) for pg in ob.data.polygons])


def paint_part(ob, p, n, face):
    """Albedo, emission and palette-region ID for each sample of one part."""
    name = ob.name
    N = len(p)
    emit = np.zeros((N, 3))
    reg = np.full(N, _region(PART_REGION.get(name, "fixed")))
    ax = np.abs(p[:, 0])
    if name == "SM_Coat":
        rgb = _grimy(p, n, _pal("coat"))
    elif name == "SM_Collar":
        rgb = _grimy(p, n, _pal("coat"), 0.7)
    elif name == "SM_Sleeves":
        elbow = np.array(P["elbow"])
        near = np.clip(1 - np.linalg.norm(np.c_[ax, p[:, 1:]] - elbow, axis=1) / 0.18, 0, 1)
        rgb = _grimy(p, n, _pal("coat"), 1.0 + near)
    elif name in ("SM_Shirt", "SM_Neck"):
        rgb = _shade(_mix(_pal("shirt"), _pal("shirt") * 0.7, _fbm(p, 6.0, 4) * 0.6), n)
        if name == "SM_Shirt":
            front = n[:, 1] < -0.5
            rgb[front & (ax < 0.007)] = _pal("shirt") * 0.55
            btn = front & (ax < 0.014) & (np.abs(((p[:, 2] - 1.25) % 0.11) - 0.055) < 0.008)
            rgb[btn & (p[:, 2] > 1.2) & (p[:, 2] < 1.7)] = _pal("shirt") * 1.5
        else:
            rgb *= 0.8
    elif name == "SM_Bandana":
        back = np.clip(n[:, 1], 0, 1)
        rgb = _shade(_mix(_pal("scarf"), _pal("scarf") * 0.6, back * 0.8 + _fbm(p, 10.0, 5) * 0.3), n, 0.3)
    elif name == "SM_Straps":
        me = ob.data
        side = _face_tag(ob, lambda pg: min((me.vertices[e[0]].co - me.vertices[e[1]].co).length
                                            for e in pg.edge_keys) < 0.03 and pg.area < 0.004)[face]
        rgb = _shade(_mix(_pal("strap"), _pal("strap") * 0.7, _fbm(p, 12.0, 6) * 0.5), n)
        rgb[side] *= 0.65
    elif name == "SM_Hands":
        rgb = _shade(_mix(_pal("glove"), _pal("glove") * 0.65, _fbm(p, 14.0, 7) * 0.5), n, 0.3)
    elif name == "SM_Boots":
        sole = np.array([pg.material_index == 1 for pg in ob.data.polygons])[face]
        scuff = (_fbm(p, 30.0, 8) > 0.68) * 0.25
        rgb = _shade(_mix(_pal("boot"), _pal("boot") * 1.35, scuff), n, 0.25)
        rgb[sole] = _pal("sole")
        reg[sole] = 0
    elif name in ("SM_Trousers", "SM_Legs"):
        rgb = _shade(_mix(_pal("pants"), _pal("pants") * 0.75, _fbm(p, 7.0, 9) * 0.6), n)
        if name == "SM_Trousers":
            bw, bd, bh, bz = P["belt"]
            kw, kd, kh = P["buckle"]
            sf = min(s[3] - s[2] / 2 for s in P["shirt_sections"] if abs(s[0] - bz) < 0.01)
            belt = p[:, 2] > 1.05
            rgb[belt] = _shade(np.tile(_pal("belt"), (belt.sum(), 1)), n[belt])
            reg[belt] = _region("belt")
            buckle = belt & (p[:, 1] < sf - 0.037) & (ax < kw / 2 + 1e-3)
            rgb[buckle] = _pal("buckle")
            reg[buckle] = 0
            inner = buckle & (ax < kw / 2 - 0.018) & (np.abs(p[:, 2] - bz) < kh / 2 - 0.018)
            rgb[inner] = _pal("dark_metal")
    elif name == "SM_Head":
        tilt = Matrix.Rotation(math.radians(P["head_tilt_deg"]), 3, "X")
        inv = np.array(tilt.inverted())
        q = (p - np.array(P["head_center"])) @ inv.T
        hw, hd, hh = (s / 2 for s in P["head_size"])
        edge = ((np.abs(q[:, 0]) > hw - 0.012).astype(int) + (np.abs(q[:, 1]) > hd - 0.012)
                + (np.abs(q[:, 2]) > hh - 0.012)) >= 2
        rgb = _shade(_mix(_pal("metal"), _pal("metal") * 0.8, _fbm(p, 16.0, 10) * 0.5), n, 0.25)
        rgb[edge] *= 0.7
        front = q[:, 1] < -hd + 0.01
        for cx_, name_ in ((0.105, "led_red"), (0.14, "led_green")):
            led = front & (np.abs(q[:, 0] - cx_) < 0.011) & (np.abs(q[:, 2] + 0.177) < 0.006)
            rgb[led] = _pal(name_)
            emit[led] = _pal(name_)
            reg[led] = 0
    elif name == "SM_Pack":
        pc, ps = np.array(P["pack_center"]), P["pack_size"]
        (a0, a1, ar) = P["antenna"]
        rgb = _shade(_mix(_pal("metal"), _pal("metal") * 0.75, _fbm(p, 12.0, 11) * 0.5), n, 0.25)
        ant = _seg_dist(p, [a0], [a1]) < ar * 2.5
        rgb[ant] = _pal("dark_metal")
        back = (n[:, 1] > 0.9) & (p[:, 1] > pc[1] + ps[1] / 2 - 0.01)
        lx, lz = p[:, 0] - pc[0], p[:, 2] - pc[2]
        grille = back & (np.abs(lx) < 0.14) & (lz > 0.04) & (lz < 0.22) & ((lz * 100 % 2.4) < 1.0)
        rgb[grille] = _pal("dark_metal")
        for dx in (-0.08, 0.08):
            r = np.hypot(lx - dx, lz + 0.11)
            rgb[back & (r < 0.05)] = _pal("dark_metal")
            rgb[back & (r < 0.038)] = _pal("metal") * 1.15
            rgb[back & (r < 0.038) & (np.abs(lx - dx) < 0.005) & (lz + 0.11 > 0)] = _pal("dark_metal")
        led = back & (np.abs(lx - 0.15) < 0.012) & (np.abs(lz + 0.11) < 0.012)
        rgb[led] = _pal("led_red")
        emit[led] = _pal("led_red")
        reg[led] = 0
    else:
        rgb = np.tile(_pal("metal"), (N, 1))
    return np.clip(rgb, 0, 1), emit, reg


def _dilate(img, filled, steps=6):
    """Bleed painted pixels into the gaps between UV islands (no seams at low mips)."""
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
    """Like _dilate for the region map: copy a neighbour's ID (never average two IDs)."""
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
    """Reference palette as a Godot CharacterPalette resource: region names, their
    reference colours (sRGB, as painted) and the material -> region overrides."""
    names, cols = [], []
    for name, key in P["regions"]:
        names.append(name)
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
        "trim_widths = Vector3({:.5f}, {:.5f}, {:.5f})".format(
            *(w / P["trim_range"] for w in (P["trim"][0], sum(P["trim"]), P["slit"]))),
        'smooth_region = "coat"',
        "material_regions = {",
        mats,
        "}",
        "",
    ]
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))


def _save_image(name, arr, path, data=False):
    h, w = arr.shape[:2]
    img = bpy.data.images.get(name) or bpy.data.images.new(name, w, h, alpha=False)
    if data:  # region IDs: written byte-for-byte, no colour transform
        try:
            img.colorspace_settings.name = "Non-Color"
        except TypeError:
            pass
    if tuple(img.size) != (w, h):
        img.scale(w, h)
    rgba = np.concatenate([arr, np.ones((h, w, 1))], axis=2).astype(np.float32)
    img.pixels.foreach_set(rgba.ravel())
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    if bpy.data.filepath:  # store it relative to the .blend so the repo works on any machine
        img.filepath = bpy.path.relpath(path)
    return img


def _preview_image(img, arr):
    """Copy of `img` with other pixels, stored in the .blend, that exports as `img`."""
    name = f"{img.name}_Preview"
    if name in bpy.data.images:
        bpy.data.images.remove(bpy.data.images[name])
    h, w = arr.shape[:2]
    out = bpy.data.images.new(name, w, h, alpha=False)
    out.pixels.foreach_set(np.concatenate([arr, np.ones((h, w, 1))], axis=2).astype(np.float32).ravel())
    out.pack()
    out["export_as"] = img.name
    img.use_fake_user = True  # no material uses it until export
    return out


def face_masks(name):
    """(eyes, mouth) 64x64 0/1 masks of a face from P["faces"], rows bottom-up (v up)."""
    s = P["screen_size"]
    y, x = np.mgrid[0:s, 0:s] + 0.5
    u, v = x / s, y / s
    eyes, mouth = np.zeros((s, s)), np.zeros((s, s))
    for shape in P["faces"][name]:
        kind, *a = shape
        if kind == "eyes":
            ex, ev, ew, eh = a or P["face_eyes"]
            hit = ((np.abs(u - (0.5 - ex)) < ew) | (np.abs(u - (0.5 + ex)) < ew)) & (np.abs(v - ev) < eh)
        elif kind == "rect":
            cx, cy, hw, hh = a
            hit = (np.abs(u - cx) < hw) & (np.abs(v - cy) < hh)
        elif kind == "arc":
            cx, cy, r, t, v0, v1 = a
            hit = (np.abs(np.hypot(u - cx, v - cy) - r) < t) & (v > v0) & (v < v1)
        elif kind == "disc":
            cx, cy, r, v0, v1 = a
            hit = (np.hypot(u - cx, v - cy) < r) & (v > v0) & (v < v1)
        elif kind == "line":
            x0, y0, x1, y1, t = a
            pts = np.stack([u, v, np.zeros_like(u)], -1).reshape(-1, 3)
            hit = (_seg_dist(pts, [(x0, y0, 0)], [(x1, y1, 0)]) < t).reshape(s, s)
        else:
            raise ValueError(f"unknown face shape {kind!r}")
        if kind in ("eyes", "line"):
            eyes = np.maximum(eyes, hit)
        else:
            mouth = np.maximum(mouth, hit)
    return eyes, mouth


def paint_screen(name="smile"):
    """64x64 CRT face: dark teal glass, scanlines, a glowing emoticon with a soft halo.
    The client's crt_face.gdshader draws the same look live from the face masks."""
    s = P["screen_size"]
    y, x = np.mgrid[0:s, 0:s] + 0.5
    u, v = x / s, y / s
    vign = 1 - 0.5 * ((u - 0.5) ** 2 + (v - 0.5) ** 2) * 2
    img = _pal("screen")[None, None] * vign[..., None] * 1.3
    face = np.maximum(*face_masks(name))
    halo = np.zeros_like(face)
    for dy in range(-2, 3):
        for dx in range(-2, 3):
            halo = np.maximum(halo, np.roll(np.roll(face, dy, 0), dx, 1) * (1 - 0.3 * max(abs(dx), abs(dy))))
    img = _mix(img, _pal("glow") * 0.55, halo * 0.6)
    img = _mix(img, _pal("glow"), face)
    img[(np.arange(s) % 2 == 0)] *= 0.82  # scanlines
    return np.clip(img, 0, 1)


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
    m.diffuse_color = (0.8, 0.8, 0.8, 1)
    return m


def texture(col):
    objs = sorted((o for o in col.objects if o.type == "MESH"), key=lambda o: o.name)
    unwrap_atlas(objs)
    size = P["tex_size"]
    head = bpy.data.objects.get("SM_Head")
    if head:  # the screen face maps to the whole screen texture, not the atlas
        me = head.data
        tilt = Matrix.Rotation(math.radians(P["head_tilt_deg"]), 3, "X").inverted()
        sidx = next(i for i, s in enumerate(me.materials) if s.name == "MS_Screen")
        s = P["head_size"][0] / 2 - 0.06
        uvl = me.uv_layers.active.data
        for pg in me.polygons:
            if pg.material_index == sidx:
                for li in pg.loop_indices:
                    q = tilt @ (me.vertices[me.loops[li].vertex_index].co - Vector(P["head_center"]))
                    uvl[li].uv = ((q.x + s) / (2 * s), (q.z + s) / (2 * s))
    albedo = np.zeros((size * size, 3))
    emit = np.zeros((size * size, 3))
    filled = np.zeros(size * size, bool)
    regions = np.zeros(size * size, np.int32)
    trimmed, trim_emit = albedo.copy(), emit.copy()  # the same with the trim painted on
    area3d = area_uv = 0.0
    for ob in objs:
        smp = _samples(ob, size)
        if smp is None:
            continue
        pix, pos, nrm, face = smp
        rgb, em, reg = paint_part(ob, pos, nrm, face)
        albedo[pix], emit[pix], regions[pix], filled[pix] = rgb, em, reg, True
        dist = trim_distance(ob, pos, nrm, face)
        if dist is not None:
            rgb[dist[1] < P["slit"]] = _pal("grime") * 0.55
            _apply_trim(rgb, em, dist[0])
        trimmed[pix], trim_emit[pix] = rgb, em
        area3d += sum(pg.area for pg in ob.data.polygons)
        area_uv += len(np.unique(pix))
    sq = (size, size)
    albedo, emit, trimmed, trim_emit = (_dilate(im.reshape(*sq, 3), filled.reshape(sq))
                                        for im in (albedo, emit, trimmed, trim_emit))
    regions = _dilate_ids(regions.reshape(sq), filled.reshape(sq))
    folder = os.path.join(os.path.dirname(bpy.data.filepath) or ".", P["tex_dir"])
    a_img = _save_image("T_SignalMystic_Albedo", albedo, os.path.join(folder, "T_SignalMystic_Albedo.png"))
    e_img = _save_image("T_SignalMystic_Emit", emit, os.path.join(folder, "T_SignalMystic_Emit.png"))
    _save_image("T_SignalMystic_Regions", np.repeat(regions[..., None] / 255.0, 3, axis=2),
                os.path.join(folder, "T_SignalMystic_Regions.png"), data=True)
    _save_image("T_SignalMystic_Trim", bake_trim_map(objs, P["trim_map_size"]),
                os.path.join(folder, "T_SignalMystic_Trim.png"), data=True)
    write_palette_tres(os.path.join(folder, "signal_mystic_palette.tres"))
    scr = paint_screen("smile")
    s_img = _save_image("T_SignalMystic_Screen", scr, os.path.join(folder, "T_SignalMystic_Screen.png"))
    for face in P["faces"]:  # animated-screen masks (not used by the .blend's material)
        eyes, mouth = face_masks(face)
        _save_image(f"T_SignalMystic_FaceMask_{face}", np.stack([eyes, mouth, eyes * 0], -1),
                    os.path.join(folder, f"T_SignalMystic_FaceMask_{face}.png"), data=True)
    # Blender shows the painted trim; export_glb.py swaps in the clean textures
    body = _textured_material("M_SignalMystic", _preview_image(a_img, trimmed),
                              _preview_image(e_img, trim_emit), P["emit_strength"])
    screen = _textured_material("MS_Screen", s_img, s_img, 3.0)
    for ob in objs:
        for i, slot in enumerate(ob.data.materials):
            ob.data.materials[i] = screen if slot and slot.name == "MS_Screen" else body
    print(f"textures: {size}px atlas, {math.sqrt(area_uv / max(area3d, 1e-9)) / 100:.2f} px/cm")


def _tri_tree(ob, dg):
    """World-space triangles of the evaluated object (as rendered) and their BVH."""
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
    """Intersecting triangle pairs, ignoring pairs that only meet at a shared vertex
    or seam (neighbouring faces, or the collar sitting on the coat's neckline)."""
    (ta, _, ka, _), (tb, _, kb, _) = a, b
    return [(i, j) for i, j in ta.overlap(tb) if not (same and i >= j) and not (ka[i] & kb[j])]


def _gap(a, b):
    """Closest distance between two parts, sampled at vertices, edge midpoints and triangle
    centres against the other's surface, both ways (low-poly parts often come closest
    mid-edge); 0 when they intersect or one sits inside the other (closed meshes)."""
    (ta, _, _, va), (tb, _, _, vb) = a, b
    if _real_hits(a, b) or SurfaceSet._inside(tb, va[0]) or SurfaceSet._inside(ta, vb[0]):
        return 0.0

    def samples(d):
        _, ts, _, vs = d
        pts = list(vs)
        for t in ts:
            p = [vs[k] for k in t]
            pts += [(p[0] + p[1]) / 2, (p[1] + p[2]) / 2, (p[2] + p[0]) / 2, (p[0] + p[1] + p[2]) / 3]
        return pts

    return min(min(tb.find_nearest(v)[3] for v in samples(a)),
               min(ta.find_nearest(v)[3] for v in samples(b)))


def floating(data):
    """Parts further than their allowed gap from the part they rest on: [(part, on, cm)]."""
    out = []
    for entry in P["attach"]:
        part, on = entry[:2]
        tol = entry[2] if len(entry) > 2 else P["attach_gap"]
        if part not in data or (on != "ground" and on not in data):
            continue
        g = (min(v.z for v in data[part][3]) if on == "ground"
             else _gap(data[part], data[on]))
        if abs(g) > tol:
            out.append((part, on, round(g * 100, 1)))
    return out


def report(col):
    """Triangle count, overall height against the spec, floating parts (P["attach"]),
    and interpenetration checks: anything piercing the head, straps through
    coat/collar/sleeves, collar through coat/sleeves, the bandana through what's around
    it, and the coat (lapels included), collar, straps or bandana intersecting themselves."""
    dg = bpy.context.evaluated_depsgraph_get()
    data = {ob.name: _tri_tree(ob, dg) for ob in col.objects if ob.type == "MESH"}
    tris = sum(len(d[1]) for d in data.values())
    hits = [("SM_Head", n, len(_real_hits(data["SM_Head"], d)))
            for n, d in data.items() if n != "SM_Head"]
    for a, b in [("SM_Straps", "SM_Sleeves"), ("SM_Straps", "SM_Coat"), ("SM_Straps", "SM_Collar"),
                 ("SM_Collar", "SM_Coat"), ("SM_Collar", "SM_Sleeves"),
                 ("SM_Bandana", "SM_Shirt"), ("SM_Bandana", "SM_Coat"),
                 ("SM_Bandana", "SM_Neck"), ("SM_Bandana", "SM_Collar"), ("SM_Bandana", "SM_Straps"),
                 ("SM_Neck", "SM_Shirt")]:
        if a in data and b in data:
            hits.append((a, b, len(_real_hits(data[a], data[b]))))
    for n in ("SM_Coat", "SM_Collar", "SM_Straps", "SM_Bandana"):
        if n in data:
            hits.append((n, "itself", len(_real_hits(data[n], data[n], same=True))))
    hits = [h for h in hits if h[2]]
    hp, h_spec, h_tol = P["height"]
    h = max(v.z for v in data[hp][3]) if hp in data else 0.0
    h_ok = "ok" if abs(h - h_spec) <= h_tol else "OFF"
    print("built", sorted(data), "| tris", tris,
          f"| height {h:.2f} m (spec {h_spec}±{h_tol}) {h_ok}",
          "| floating (part, on, cm)", floating(data) or "none",
          "| intersections", hits or "none")

build()
