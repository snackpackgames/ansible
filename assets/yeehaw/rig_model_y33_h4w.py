"""Model Y33-H4W — Godot SkeletonProfileHumanoid rig, scripted weights, and pose test.

Reads joint positions from joints.json (55 bones: Root, 22 body deform bones, 30 articulated
finger bones, 2 zero-weight BoneAttachment3D weapon sockets). Applies Mirror modifiers before
binding, enforces deterministic per-part weights (zero cross-part bleed, max 4 bones/vert),
runs the mandatory 4-pose stress test with edge-stretch metrics, and renders refs/pose_test.png.

Run inside Blender (on model_y33_h4w.blend):
  exec(open(r".../rig_model_y33_h4w.py").read())
"""
import json
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

BASE_DIR = os.path.dirname(os.path.abspath(__file__)) if "__file__" in dir() else (
    os.path.dirname(bpy.data.filepath) or "."
)
JOINTS_PATH = os.path.join(BASE_DIR, "joints.json")
POSE_SHEET_PATH = os.path.join(BASE_DIR, "refs", "pose_test.png")

RIG_NAME = "YH_Rig"
MAX_WEIGHTS = 4

# Exact finger geometry anchors from build_model_y33_h4w.py P
FINGER_SPECS = [
    ("Index", -0.114, 0.128, -0.26),
    ("Middle", -0.082, 0.142, -0.26),
    ("Ring", -0.050, 0.132, -0.26),
    ("Little", -0.018, 0.104, -0.24),
]
FINGER_X = 0.518
FINGER_KZ = 0.782 - 0.115 * 0.45
THUMB_KNUCKLE = Vector((0.484, -0.128, 0.778))
THUMB_DIR = Vector((-0.28, -0.62, -0.73)).normalized()
THUMB_LEN = 0.088


def _smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def _connected_islands(me):
    """Return list of (set_of_vert_indices, centroid_Vector, mat_indices_set) per connected mesh island."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    visited = set()
    islands = []
    for v in bm.verts:
        if v.index in visited:
            continue
        stack = [v]
        comp = set()
        mats = set()
        while stack:
            cur = stack.pop()
            if cur.index in comp:
                continue
            comp.add(cur.index)
            visited.add(cur.index)
            for f in cur.link_faces:
                mats.add(f.material_index)
            for e in cur.link_edges:
                other = e.other_vert(cur)
                if other.index not in comp:
                    stack.append(other)
        c = sum((bm.verts[i].co for i in comp), Vector()) / len(comp)
        islands.append((comp, c, mats))
    bm.free()
    return islands


def _set_weights(ob, vert_weights):
    """Assign normalized weights (clamped to MAX_WEIGHTS=4) to ob vertex groups."""
    ob.vertex_groups.clear()
    vg_cache = {}

    def get_vg(name):
        vg = vg_cache.get(name)
        if vg is None:
            vg = ob.vertex_groups.new(name=name)
            vg_cache[name] = vg
        return vg

    for vi, wdict in vert_weights.items():
        items = [(k, float(v)) for k, v in wdict.items() if v > 1e-4]
        items.sort(key=lambda kv: kv[1], reverse=True)
        items = items[:MAX_WEIGHTS]
        tot = sum(v for _, v in items)
        if tot <= 1e-6:
            raise RuntimeError(f"Zero total weight on {ob.name} vert {vi}")
        for bname, w in items:
            get_vg(bname).add([vi], w / tot, "REPLACE")


def build_armature(col, spec):
    """Create or rebuild YH_Rig at origin with identity transforms from joints.json."""
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")

    old = bpy.data.objects.get(RIG_NAME)
    if old is not None:
        old_data = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        if old_data and old_data.users == 0:
            bpy.data.armatures.remove(old_data)

    arm_data = bpy.data.armatures.new(RIG_NAME)
    arm_data.display_type = "OCTAHEDRAL"
    arm_ob = bpy.data.objects.new(RIG_NAME, arm_data)
    arm_ob.location = (0.0, 0.0, 0.0)
    arm_ob.rotation_euler = (0.0, 0.0, 0.0)
    arm_ob.scale = (1.0, 1.0, 1.0)
    arm_ob.show_in_front = True
    col.objects.link(arm_ob)

    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    arm_ob.select_set(True)
    bpy.context.view_layer.objects.active = arm_ob
    bpy.ops.object.mode_set(mode="EDIT")

    joints = spec["joints"]
    ebones = {}
    for b in spec["bones"]:
        eb = arm_data.edit_bones.new(b["name"])
        h = Vector(joints[b["head"]])
        if "tail" in b:
            t = Vector(joints[b["tail"]])
        else:
            t = h + Vector(b["tail_offset"])
        eb.head = h
        eb.tail = t
        eb.use_deform = bool(b.get("deform", True))
        ebones[b["name"]] = eb

    # Parent and align bone rolls consistently so local +X is the primary pitch/curl hinge
    for b in spec["bones"]:
        name = b["name"]
        eb = ebones[name]
        parent_name = b.get("parent")
        if parent_name:
            eb.parent = ebones[parent_name]
            eb.use_connect = (eb.head - eb.parent.tail).length < 1e-4
        sx = 1.0 if name.startswith("Left") or "Left" in name else (-1.0 if "Right" in name else 0.0)
        if any(f in name for f in ("Index", "Middle", "Ring", "Little")):
            # Local +Z points inward toward palm (-sx) -> local +X curls finger inward cleanly
            eb.align_roll(Vector((-sx, 0.0, 0.0)))
        elif "Thumb" in name:
            eb.align_roll(Vector((-sx * 0.85, 0.52, 0.0)).normalized())
        elif "UpperArm" in name or "LowerArm" in name or "Hand" in name:
            # Local +Z points forward (-Y) so elbows bend cleanly forward around local X
            eb.align_roll(Vector((0.0, -1.0, 0.0)))
        elif "Shoulder" in name:
            eb.align_roll(Vector((0.0, 0.0, 1.0)))
        elif "UpperLeg" in name or "LowerLeg" in name:
            eb.align_roll(Vector((0.0, -1.0, 0.0)))
        elif "Foot" in name or "Toes" in name:
            eb.align_roll(Vector((0.0, 0.0, 1.0)))
        else:
            eb.align_roll(Vector((0.0, -1.0, 0.0)))

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_ob


def prepare_meshes(col, arm_ob):
    """Apply Mirror modifiers (preserving UVs & materials), verify identity transforms, parent to YH_Rig."""
    meshes = sorted((o for o in col.objects if o.type == "MESH"), key=lambda o: o.name)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for ob in meshes:
        ob.hide_set(False)
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        # Apply Mirror modifiers before rigging so Left* and Right* vertex groups are independent
        for md in list(ob.modifiers):
            if md.type == "MIRROR":
                bpy.ops.object.modifier_apply(modifier=md.name)
            elif md.type == "ARMATURE":
                ob.modifiers.remove(md)
        # Ensure clean identity transforms before binding
        if (ob.location.length > 1e-5
                or Vector(ob.rotation_euler).length > 1e-5
                or (Vector(ob.scale) - Vector((1, 1, 1))).length > 1e-5):
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        ob.parent = arm_ob
        ob.parent_type = "OBJECT"
        ob.matrix_parent_inverse = Matrix.Identity(4)
        amd = ob.modifiers.new("Armature", "ARMATURE")
        amd.object = arm_ob
        amd.use_vertex_groups = True
        ob.select_set(False)
    return meshes


def assign_weights(meshes):
    """Deterministic per-part scripted weights (zero cross-part bleed, WebGL2 max-4 clamp)."""
    for ob in meshes:
        me = ob.data
        name = ob.name
        vw = {}

        if name == "YH_Head":
            for v in me.vertices:
                vw[v.index] = {"Head": 1.0}

        elif name in ("YH_Collar", "YH_Pack", "YH_Hoses"):
            for v in me.vertices:
                vw[v.index] = {"UpperChest": 1.0}

        elif name == "YH_Hips":
            for v in me.vertices:
                vw[v.index] = {"Hips": 1.0}

        elif name == "YH_Neck":
            for v in me.vertices:
                z = v.co.z
                if z <= 1.640:
                    w_n = _smoothstep(1.600, 1.640, z)
                    vw[v.index] = {"UpperChest": 1.0 - w_n, "Neck": w_n}
                else:
                    w_h = _smoothstep(1.685, 1.740, z)
                    vw[v.index] = {"Neck": 1.0 - w_h, "Head": w_h}

        elif name == "YH_Torso":
            # Separate cuirass (mat_idx=0) from ribbed waist (mat_idx=1) by connected island
            for comp, _, mats in _connected_islands(me):
                if 1 in mats and 0 not in mats:
                    # Ribbed waist: smooth flex Hips -> Spine -> Chest -> UpperChest
                    for vi in comp:
                        z = me.vertices[vi].co.z
                        if z <= 1.195:
                            t = _smoothstep(1.135, 1.195, z)
                            vw[vi] = {"Hips": 1.0 - t, "Spine": t}
                        elif z <= 1.320:
                            t = _smoothstep(1.205, 1.320, z)
                            vw[vi] = {"Spine": 1.0 - t, "Chest": t}
                        else:
                            t = _smoothstep(1.335, 1.405, z)
                            vw[vi] = {"Chest": 1.0 - t, "UpperChest": t}
                else:
                    for vi in comp:
                        vw[vi] = {"UpperChest": 1.0}

        elif name == "YH_Shoulders":
            for comp, c, mats in _connected_islands(me):
                side = "Left" if c.x >= 0.0 else "Right"
                # Pauldron arch (mat_idx=0) -> Shoulder; inner drum (mat_idx=1) -> UpperArm
                bname = f"{side}UpperArm" if (1 in mats and 0 not in mats) else f"{side}Shoulder"
                for vi in comp:
                    vw[vi] = {bname: 1.0}

        elif name == "YH_Arms":
            sh_ref = Vector((0.305, 0.005, 1.535))
            el_ref = Vector((0.388, 0.032, 1.235))
            for comp, c, mats in _connected_islands(me):
                side = "Left" if c.x >= 0.0 else "Right"
                sx = 1.0 if side == "Left" else -1.0
                if 1 in mats or 2 in mats:
                    # Forearm gauntlet + outer grey plate -> 100% rigid LowerArm
                    for vi in comp:
                        vw[vi] = {f"{side}LowerArm": 1.0}
                elif c.z < el_ref.z + 0.06:
                    # Elbow hinge drum -> 100% rigid LowerArm (spins cleanly around elbow axis)
                    for vi in comp:
                        vw[vi] = {f"{side}LowerArm": 1.0}
                else:
                    # Ribbed upper arm -> UpperArm, with subtle bottom-ring flex into LowerArm
                    sh = Vector((sx * sh_ref.x, sh_ref.y, sh_ref.z))
                    el = Vector((sx * el_ref.x, el_ref.y, el_ref.z))
                    ax = el - sh
                    ll = ax.dot(ax)
                    for vi in comp:
                        t = max(0.0, min(1.0, (me.vertices[vi].co - sh).dot(ax) / ll))
                        w_lo = 0.50 * _smoothstep(0.86, 1.00, t)
                        vw[vi] = {f"{side}UpperArm": 1.0 - w_lo, f"{side}LowerArm": w_lo}

        elif name == "YH_Hands":
            for comp, c, mats in _connected_islands(me):
                side = "Left" if c.x >= 0.0 else "Right"
                sx = 1.0 if side == "Left" else -1.0
                hand_b = f"{side}Hand"
                # Hand plate, wrist peg, and palm stay 100% on Hand
                if 1 in mats or c.z > 0.745:
                    # Distinguish thumb island (y < -0.130) from palm/wrist/plate (y around -0.066)
                    if 1 not in mats and c.y < -0.130:
                        tk = Vector((sx * THUMB_KNUCKLE.x, THUMB_KNUCKLE.y, THUMB_KNUCKLE.z))
                        td = Vector((sx * THUMB_DIR.x, THUMB_DIR.y, THUMB_DIR.z))
                        b0, b1, b2 = f"{side}ThumbMetacarpal", f"{side}ThumbProximal", f"{side}ThumbDistal"
                        for vi in comp:
                            s = (me.vertices[vi].co - tk).dot(td) / THUMB_LEN
                            if s < 0.25:
                                vw[vi] = {b0: 1.0}
                            elif s < 0.60:
                                vw[vi] = {b0: 0.5, b1: 0.5}
                            elif s < 0.88:
                                vw[vi] = {b1: 0.5, b2: 0.5}
                            else:
                                vw[vi] = {b2: 1.0}
                    else:
                        for vi in comp:
                            vw[vi] = {hand_b: 1.0}
                else:
                    # Articulated finger island: match to Index / Middle / Ring / Little by Y
                    fname, fy, flen, curl = min(FINGER_SPECS, key=lambda sp: abs(c.y - sp[1]))
                    kn = Vector((sx * FINGER_X, fy, FINGER_KZ))
                    fd = Vector((sx * curl, 0.0, -1.0)).normalized()
                    b0 = f"{side}{fname}Proximal"
                    b1 = f"{side}{fname}Intermediate"
                    b2 = f"{side}{fname}Distal"
                    for vi in comp:
                        s = (me.vertices[vi].co - kn).dot(fd) / flen
                        if s < 0.25:
                            vw[vi] = {b0: 1.0}
                        elif s < 0.60:
                            vw[vi] = {b0: 0.5, b1: 0.5}
                        elif s < 0.88:
                            vw[vi] = {b1: 0.5, b2: 0.5}
                        else:
                            vw[vi] = {b2: 1.0}

        elif name == "YH_Thighs":
            top_ref = Vector((0.142, 0.000, 1.050))
            kn_ref = Vector((0.184, 0.012, 0.655))
            for comp, c, _ in _connected_islands(me):
                side = "Left" if c.x >= 0.0 else "Right"
                sx = 1.0 if side == "Left" else -1.0
                if c.z < kn_ref.z + 0.06:
                    # Knee hinge drum -> 100% rigid LowerLeg
                    for vi in comp:
                        vw[vi] = {f"{side}LowerLeg": 1.0}
                else:
                    # Ribbed thigh -> UpperLeg with bottom groove flex into LowerLeg
                    ta = Vector((sx * top_ref.x, top_ref.y, top_ref.z))
                    tb = Vector((sx * kn_ref.x, kn_ref.y, kn_ref.z))
                    ax = tb - ta
                    ll = ax.dot(ax)
                    for vi in comp:
                        t = max(0.0, min(1.0, (me.vertices[vi].co - ta).dot(ax) / ll))
                        w_lo = 0.50 * _smoothstep(0.88, 1.00, t)
                        vw[vi] = {f"{side}UpperLeg": 1.0 - w_lo, f"{side}LowerLeg": w_lo}

        elif name == "YH_Shins":
            for comp, c, _ in _connected_islands(me):
                side = "Left" if c.x >= 0.0 else "Right"
                for vi in comp:
                    vw[vi] = {f"{side}LowerLeg": 1.0}

        elif name == "YH_Boots":
            for comp, c, _ in _connected_islands(me):
                side = "Left" if c.x >= 0.0 else "Right"
                for vi in comp:
                    y = me.vertices[vi].co.y
                    w_toe = _smoothstep(-0.090, -0.120, y)
                    vw[vi] = {f"{side}Foot": 1.0 - w_toe, f"{side}Toes": w_toe}

        _set_weights(ob, vw)


def audit_weights(arm_ob, meshes):
    """Verify WebGL2 4-bone limit, normalization, zero unweighted verts, and zero socket weights."""
    non_deform = {b.name for b in arm_ob.data.bones if not b.use_deform}
    max_groups = 0
    unweighted = 0
    bad_norm = 0
    bad_nondef = 0
    total_verts = 0
    for ob in meshes:
        vg_names = [vg.name for vg in ob.vertex_groups]
        for v in ob.data.vertices:
            total_verts += 1
            gs = [(vg_names[g.group], g.weight) for g in v.groups if g.weight > 1e-4]
            if not gs:
                unweighted += 1
                continue
            max_groups = max(max_groups, len(gs))
            if abs(sum(w for _, w in gs) - 1.0) > 1e-3:
                bad_norm += 1
            if any(n in non_deform for n, _ in gs):
                bad_nondef += 1
    print(
        f"weight audit: {total_verts} verts | max_bones_per_vert={max_groups} (limit 4) | "
        f"unweighted={unweighted} | bad_norm={bad_norm} | non_deform_hits={bad_nondef}"
    )
    if unweighted or max_groups > MAX_WEIGHTS or bad_norm or bad_nondef:
        raise RuntimeError("Weight audit failed!")


def reset_pose(arm_ob):
    for pb in arm_ob.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


def _apply_world_rot(arm_ob, bone_name, euler_xyz_deg):
    """Rotate pose bone by a world-space XYZ Euler delta (in degrees) cleanly."""
    pb = arm_ob.pose.bones[bone_name]
    pb.rotation_mode = "XYZ"
    rest_m = pb.bone.matrix_local.to_3x3()
    delta_w = Euler([math.radians(a) for a in euler_xyz_deg], "XYZ").to_matrix()
    # local rotation matrix that achieves delta_w in armature/world space:
    local_m = rest_m.inverted() @ delta_w @ rest_m
    pb.rotation_euler = local_m.to_euler("XYZ")


def _pose_definitions():
    def _curl_hand(side):
        d = {}
        for fname in ("Index", "Middle", "Ring", "Little"):
            d[f"{side}{fname}Proximal"] = ("local", (65.0, 0.0, 0.0))
            d[f"{side}{fname}Intermediate"] = ("local", (70.0, 0.0, 0.0))
            d[f"{side}{fname}Distal"] = ("local", (45.0, 0.0, 0.0))
        d[f"{side}ThumbMetacarpal"] = ("local", (28.0, 0.0, 0.0))
        d[f"{side}ThumbProximal"] = ("local", (45.0, 0.0, 0.0))
        d[f"{side}ThumbDistal"] = ("local", (35.0, 0.0, 0.0))
        return d

    arms_fwd = {
        "LeftUpperArm": ("world", (-60.0, 0.0, 0.0)),
        "RightUpperArm": ("world", (-60.0, 0.0, 0.0)),
        "LeftLowerArm": ("world", (-50.0, 0.0, 0.0)),
        "RightLowerArm": ("world", (-50.0, 0.0, 0.0)),
    }
    arms_fwd.update(_curl_hand("Left"))
    arms_fwd.update(_curl_hand("Right"))

    return [
        ("arms_up_90", {
            "LeftShoulder": ("world", (0.0, -18.0, 0.0)),
            "RightShoulder": ("world", (0.0, 18.0, 0.0)),
            "LeftUpperArm": ("world", (0.0, -72.0, 0.0)),
            "RightUpperArm": ("world", (0.0, 72.0, 0.0)),
        }),
        ("arms_fwd_60_fist", arms_fwd),
        ("stride_step", {
            "LeftUpperLeg": ("world", (-35.0, 0.0, 0.0)),
            "LeftLowerLeg": ("world", (25.0, 0.0, 0.0)),
            "LeftFoot": ("world", (10.0, 0.0, 0.0)),
            "LeftToes": ("world", (-18.0, 0.0, 0.0)),
            "RightUpperLeg": ("world", (25.0, 0.0, 0.0)),
            "RightLowerLeg": ("world", (35.0, 0.0, 0.0)),
            "RightFoot": ("world", (-15.0, 0.0, 0.0)),
            "RightToes": ("world", (20.0, 0.0, 0.0)),
            "LeftUpperArm": ("world", (22.0, 0.0, 0.0)),
            "RightUpperArm": ("world", (-25.0, 0.0, 0.0)),
        }),
        ("head_turn_60", {
            "Spine": ("world", (0.0, 0.0, 10.0)),
            "Chest": ("world", (0.0, 0.0, 10.0)),
            "Neck": ("world", (0.0, 0.0, 12.0)),
            "Head": ("world", (0.0, 0.0, 48.0)),
        }),
    ]


def _apply_pose(arm_ob, pose_dict):
    reset_pose(arm_ob)
    for bname, (space, degs) in pose_dict.items():
        if space == "local":
            pb = arm_ob.pose.bones[bname]
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = Euler([math.radians(a) for a in degs], "XYZ")
        else:
            _apply_world_rot(arm_ob, bname, degs)
    bpy.context.view_layer.update()


def _rest_edges(meshes):
    out = {}
    for ob in meshes:
        me = ob.data
        vs = [ob.matrix_world @ v.co for v in me.vertices]
        edges = [(e.vertices[0], e.vertices[1], (vs[e.vertices[0]] - vs[e.vertices[1]]).length) for e in me.edges]
        out[ob.name] = edges
    return out


def _measure_stretch(meshes, rest_edges):
    dg = bpy.context.evaluated_depsgraph_get()
    worst_edge = (1.0, "", -1, -1)
    vert_scores = {}
    for ob in meshes:
        ev = ob.evaluated_get(dg)
        me = ev.to_mesh()
        vs = [ob.matrix_world @ v.co for v in me.vertices]
        for i0, i1, l0 in rest_edges[ob.name]:
            if l0 < 1e-4:
                continue
            l1 = (vs[i0] - vs[i1]).length
            ratio = max(l1 / l0, l0 / max(l1, 1e-6))
            if ratio > worst_edge[0]:
                worst_edge = (ratio, ob.name, i0, i1)
            for vi in (i0, i1):
                key = (ob.name, vi)
                if ratio > vert_scores.get(key, 1.0):
                    vert_scores[key] = ratio
        ev.to_mesh_clear()
    top10 = sorted(vert_scores.items(), key=lambda kv: kv[1], reverse=True)[:10]
    details = []
    for (oname, vi), ratio in top10:
        ob = bpy.data.objects[oname]
        vg_names = [vg.name for vg in ob.vertex_groups]
        bones = [(vg_names[g.group], round(g.weight, 2)) for g in ob.data.vertices[vi].groups if g.weight > 1e-3]
        details.append((oname, vi, round(ratio, 3), bones))
    return worst_edge, details


def run_pose_tests(arm_ob, meshes, render_sheet=True):
    """Run all 4 AGENTS.md pose tests, print edge-stretch telemetry, and render pose_test.png."""
    reset_pose(arm_ob)
    bpy.context.view_layer.update()
    rest_edges = _rest_edges(meshes)

    scene = bpy.context.scene
    r = scene.render
    shading = scene.display.shading
    saved = dict(
        engine=r.engine, rx=r.resolution_x, ry=r.resolution_y, pct=r.resolution_percentage,
        film=r.film_transparent, fp=r.filepath, cam=scene.camera,
        fmt=r.image_settings.file_format, cm=r.image_settings.color_mode,
        sh=(shading.light, shading.color_type, shading.show_object_outline),
    )
    hidden = []
    model_set = set(meshes)
    if render_sheet:
        for ob in scene.objects:
            if ob.type in {"MESH", "CURVE", "EMPTY"} and ob not in model_set and not ob.hide_render:
                ob.hide_render = True
                hidden.append(ob)
        cam_data = bpy.data.cameras.new("_pose_cam")
        cam_data.type = "ORTHO"
        cam_data.ortho_scale = 2.65
        cam = bpy.data.objects.new("_pose_cam", cam_data)
        scene.collection.objects.link(cam)
        scene.camera = cam
        r.engine = "BLENDER_WORKBENCH"
        shading.light = "STUDIO"
        shading.color_type = "TEXTURE"
        shading.show_object_outline = True
        r.film_transparent = True
        r.resolution_x, r.resolution_y, r.resolution_percentage = 420, 420, 100
        r.image_settings.file_format = "PNG"
        r.image_settings.color_mode = "RGBA"

    tmp = os.path.join(BASE_DIR, "refs", "_pose_tmp.png")
    rows = []
    try:
        for pname, pdict in _pose_definitions():
            _apply_pose(arm_ob, pdict)
            worst_e, top10 = _measure_stretch(meshes, rest_edges)
            print(f"POSE [{pname}]: max_edge_ratio={worst_e[0]:.3f} ({worst_e[1]} e={worst_e[2]}-{worst_e[3]})")
            for oname, vi, ratio, bones in top10:
                print(f"  worst {oname}[{vi}]: ratio={ratio:.3f} bones={bones}")

            if render_sheet:
                tiles = []
                for view in ("front", "side"):
                    if view == "front":
                        cam.location = (0.0, -8.0, 1.08)
                        cam.rotation_euler = (math.radians(90.0), 0.0, 0.0)
                    else:
                        cam.location = (8.0, 0.0, 1.08)
                        cam.rotation_euler = (math.radians(90.0), 0.0, math.radians(90.0))
                    r.filepath = tmp
                    bpy.ops.render.render(write_still=True)
                    im = bpy.data.images.load(tmp, check_existing=False)
                    w, h = im.size
                    px = np.empty(w * h * 4, dtype=np.float32)
                    im.pixels.foreach_get(px)
                    bpy.data.images.remove(im)
                    mdl = px.reshape(h, w, 4)
                    bg = np.full_like(mdl, (0.14, 0.15, 0.16, 1.0))
                    bg[..., :3] = bg[..., :3] * (1.0 - mdl[..., 3:4]) + mdl[..., :3] * mdl[..., 3:4]
                    bg[..., 3] = 1.0
                    tiles.append(bg)
                gap = np.full((tiles[0].shape[0], 4, 4), (0.8, 0.8, 0.8, 1.0), dtype=np.float32)
                rows.append(np.concatenate([tiles[0], gap, tiles[1]], axis=1))
    finally:
        reset_pose(arm_ob)
        bpy.context.view_layer.update()
        if render_sheet:
            r.engine = saved["engine"]
            r.resolution_x, r.resolution_y, r.resolution_percentage = saved["rx"], saved["ry"], saved["pct"]
            r.film_transparent, r.filepath, scene.camera = saved["film"], saved["fp"], saved["cam"]
            r.image_settings.file_format, r.image_settings.color_mode = saved["fmt"], saved["cm"]
            shading.light, shading.color_type, shading.show_object_outline = saved["sh"]
            for ob in hidden:
                ob.hide_render = False
            bpy.data.objects.remove(cam)
            bpy.data.cameras.remove(cam_data)
            if os.path.exists(tmp):
                os.remove(tmp)

    if render_sheet and rows:
        # Stack 2x2 grid of (Front+Side) pose pairs so sheet stays compact & readable
        hgap = np.full((6, rows[0].shape[1], 4), (0.8, 0.8, 0.8, 1.0), dtype=np.float32)
        vgap = np.full((rows[0].shape[0] * 2 + 6, 8, 4), (0.95, 0.95, 0.95, 1.0), dtype=np.float32)
        left_col = np.concatenate([rows[2], hgap, rows[0]], axis=0)   # bottom: stride, top: arms_up
        right_col = np.concatenate([rows[3], hgap, rows[1]], axis=0)  # bottom: head_turn, top: arms_fwd
        sheet = np.concatenate([left_col, vgap, right_col], axis=1)
        H, W = sheet.shape[:2]
        out = bpy.data.images.new("_pose_out", W, H, alpha=False)
        out.pixels.foreach_set(sheet.ravel())
        os.makedirs(os.path.dirname(POSE_SHEET_PATH), exist_ok=True)
        out.filepath_raw = POSE_SHEET_PATH
        out.file_format = "PNG"
        out.save()
        bpy.data.images.remove(out)
        print(f"pose_test sheet written: {POSE_SHEET_PATH} ({W}x{H})")


def rig(run_tests=True):
    col = bpy.data.collections.get("Model")
    if col is None:
        raise RuntimeError("No 'Model' collection found — open model_y33_h4w.blend first.")
    with open(JOINTS_PATH, "r", encoding="utf-8") as f:
        spec = json.load(f)
    arm_ob = build_armature(col, spec)
    meshes = prepare_meshes(col, arm_ob)
    assign_weights(meshes)
    audit_weights(arm_ob, meshes)
    print(f"rigged {len(meshes)} meshes onto {RIG_NAME} ({len(arm_ob.data.bones)} bones, "
          f"{sum(1 for b in arm_ob.data.bones if b.use_deform)} deform, "
          f"{sum(1 for b in arm_ob.data.bones if not b.use_deform)} helper/socket)")
    if run_tests:
        run_pose_tests(arm_ob, meshes, render_sheet=True)
    return arm_ob


rig()
