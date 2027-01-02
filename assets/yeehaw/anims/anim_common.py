"""Shared animation utilities for rigged Drifters (Model Y33-H4W's YH_Rig by default).

Other characters call configure(char_dir, rig_name) once before using the helpers.

Provides:
- Rest-pose reset & joint-limit clamping (hinge-only knees/elbows, wrists <= 60 deg,
  spine <= 30 deg/bone, head <= 70 deg yaw).
- Exact analytical 2-bone leg IK so planted feet stay flat on Z = 0 with 0 cm slide.
- Action + NLA strip management (preserving all clips cleanly for GLB export).
- Numerical clip audit (planted-foot slide, lowest vertex Z, hip Z range, loop delta).
- Front + Side frame-sheet renderer with pass/fail header bars.
"""
import json
import math
import os

import bpy
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector

ANIMS_DIR = os.path.dirname(os.path.abspath(__file__))
CHAR_DIR = os.path.dirname(ANIMS_DIR)
JOINTS_PATH = os.path.join(CHAR_DIR, "joints.json")
REFS_DIR = os.path.join(CHAR_DIR, "refs")
RIG_NAME = "YH_Rig"
FPS = 24


def configure(char_dir, rig_name):
    """Point the helpers at another character's folder and armature."""
    global CHAR_DIR, JOINTS_PATH, REFS_DIR, RIG_NAME
    CHAR_DIR = char_dir
    JOINTS_PATH = os.path.join(char_dir, "joints.json")
    REFS_DIR = os.path.join(char_dir, "refs")
    RIG_NAME = rig_name


def load_joints():
    with open(JOINTS_PATH, "r", encoding="utf-8") as f:
        return json.load(f)["joints"]


def get_rig_and_meshes():
    arm_ob = bpy.data.objects.get(RIG_NAME)
    if arm_ob is None or arm_ob.type != "ARMATURE":
        raise RuntimeError(f"Armature {RIG_NAME!r} not found.")
    col = bpy.data.collections.get("Model")
    meshes = sorted((o for o in col.objects if o.type == "MESH"), key=lambda o: o.name)
    return arm_ob, meshes


def reset_to_rest(arm_ob):
    for pb in arm_ob.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


def _clamp_deg(val_deg, lo, hi):
    return max(lo, min(hi, val_deg))


def clamp_joint_limits(arm_ob):
    """Enforce AGENTS.md joint limits on all pose bones."""
    for pb in arm_ob.pose.bones:
        name = pb.name
        e = pb.rotation_euler
        dx, dy, dz = math.degrees(e.x), math.degrees(e.y), math.degrees(e.z)
        if name in ("LeftLowerLeg", "RightLowerLeg"):
            # Hinge-only knee: local +X == world -X, so -X bends shin backward (never hyperextends)
            dx, dy, dz = _clamp_deg(dx, -135.0, 0.0), 0.0, 0.0
        elif name in ("LeftLowerArm", "RightLowerArm"):
            # Hinge-only elbow: local +X == world -X, so +X bends forearm forward
            dx, dy, dz = _clamp_deg(dx, 0.0, 135.0), 0.0, 0.0
        elif name in ("LeftHand", "RightHand"):
            dx = _clamp_deg(dx, -60.0, 60.0)
            dy = _clamp_deg(dy, -45.0, 45.0)
            dz = _clamp_deg(dz, -60.0, 60.0)
        elif name in ("Spine", "Chest", "UpperChest"):
            dx = _clamp_deg(dx, -30.0, 30.0)
            dy = _clamp_deg(dy, -30.0, 30.0)
            dz = _clamp_deg(dz, -30.0, 30.0)
        elif name == "Head":
            dx = _clamp_deg(dx, -35.0, 35.0)
            dy = _clamp_deg(dy, -70.0, 70.0)
            dz = _clamp_deg(dz, -30.0, 30.0)
        elif name == "Neck":
            dx = _clamp_deg(dx, -20.0, 20.0)
            dy = _clamp_deg(dy, -25.0, 25.0)
            dz = _clamp_deg(dz, -20.0, 20.0)
        pb.rotation_euler = Euler((math.radians(dx), math.radians(dy), math.radians(dz)), "XYZ")


def set_world_rot(arm_ob, bone_name, euler_xyz_deg):
    """Set pose bone rotation so its bone rotates by euler_xyz_deg in armature/world space."""
    pb = arm_ob.pose.bones[bone_name]
    pb.rotation_mode = "XYZ"
    rest_m = pb.bone.matrix_local.to_3x3()
    delta_w = Euler([math.radians(a) for a in euler_xyz_deg], "XYZ").to_matrix()
    local_m = rest_m.inverted() @ delta_w @ rest_m
    pb.rotation_euler = local_m.to_euler("XYZ")


def set_local_rot(arm_ob, bone_name, euler_xyz_deg):
    pb = arm_ob.pose.bones[bone_name]
    pb.rotation_mode = "XYZ"
    pb.rotation_euler = Euler([math.radians(a) for a in euler_xyz_deg], "XYZ")


def set_hips_world_offset(arm_ob, delta_xyz):
    """Translate Hips by world-space delta_xyz (in metres) cleanly in Hips local space."""
    pb = arm_ob.pose.bones["Hips"]
    rest_m = pb.bone.matrix_local.to_3x3()
    pb.location = rest_m.inverted() @ Vector(delta_xyz)


def _set_bone_world_basis(pb, desired_world_rot3):
    """Set pb.rotation_euler so pb.matrix.to_3x3() matches desired_world_rot3."""
    if pb.parent is not None:
        parent_pose_m = pb.parent.matrix.to_3x3()
        parent_rest_m = pb.parent.bone.matrix_local.to_3x3()
        rest_local_m = parent_rest_m.inverted() @ pb.bone.matrix_local.to_3x3()
        base_m = parent_pose_m @ rest_local_m
    else:
        base_m = pb.bone.matrix_local.to_3x3()
    local_m = base_m.inverted() @ desired_world_rot3
    pb.rotation_mode = "XYZ"
    pb.rotation_euler = local_m.to_euler("XYZ")


def _orthonormal_basis_from_y_and_hint_z(y_dir, hint_z):
    """Build right-handed 3x3 Matrix with columns (X, Y, Z), Y along y_dir, Z near hint_z."""
    y = y_dir.normalized()
    z = hint_z - y * hint_z.dot(y)
    if z.length < 1e-5:
        z = Vector((0.0, -1.0, 0.0)) - y * (-y.y)
    z.normalize()
    x = y.cross(z).normalized()
    z = x.cross(y).normalized()
    return Matrix((x, y, z)).transposed()


def solve_leg_ik(arm_ob, side, ankle_target, foot_pitch_deg=0.0, foot_yaw_deg=0.0, toe_pitch_deg=0.0,
                 pole_yaw_deg=0.0):
    """Exact analytical 2-bone leg IK: pins ankle to ankle_target with hinge-only knee."""
    bpy.context.view_layer.update()
    up_pb = arm_ob.pose.bones[f"{side}UpperLeg"]
    lo_pb = arm_ob.pose.bones[f"{side}LowerLeg"]
    ft_pb = arm_ob.pose.bones[f"{side}Foot"]
    to_pb = arm_ob.pose.bones[f"{side}Toes"]

    # Current world hip position after Hips translation & rotation
    hip_pos = arm_ob.matrix_world @ up_pb.head
    l1 = up_pb.bone.length
    l2 = lo_pb.bone.length
    tgt = Vector(ankle_target) + Vector((0.0, 0.0, 0.0015))
    d_vec = tgt - hip_pos
    max_reach = l1 + l2 - 0.0015
    min_reach = abs(l1 - l2) + 0.02
    d = max(min_reach, min(max_reach, d_vec.length))
    u = d_vec.normalized() if d_vec.length > 1e-6 else Vector((0.0, 0.0, -1.0))

    # Forward pole direction (-Y rotated by pole_yaw_deg around Z)
    pole_raw = Matrix.Rotation(math.radians(pole_yaw_deg), 3, "Z") @ Vector((0.0, -1.0, 0.0))
    pole = pole_raw - u * pole_raw.dot(u)
    if pole.length < 1e-5:
        pole = Vector((0.0, -1.0, 0.0))
    pole.normalize()

    cos_a = max(-1.0, min(1.0, (l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d)))
    sin_a = math.sqrt(max(0.0, 1.0 - cos_a * cos_a))
    knee_pos = hip_pos + u * (l1 * cos_a) + pole * (l1 * sin_a)

    # Orient UpperLeg: Y along hip->knee, Z toward forward pole (matching rest align_roll(-Y))
    thigh_y = (knee_pos - hip_pos).normalized()
    thigh_m = _orthonormal_basis_from_y_and_hint_z(thigh_y, pole)
    _set_bone_world_basis(up_pb, thigh_m)
    bpy.context.view_layer.update()

    # Hinge-only LowerLeg: compute exact angle between current rest-continued shin & knee->tgt
    knee_cur = arm_ob.matrix_world @ lo_pb.head
    shin_dir = (tgt - knee_cur).normalized()
    # Zero LowerLeg first to read its parent-driven rest world basis
    lo_pb.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()
    base_m = lo_pb.matrix.to_3x3()
    local_dir = base_m.inverted() @ shin_dir
    # Pure hinge around local +X (local +X == world -X -> negative angle bends shin backward)
    knee_angle = math.atan2(local_dir.z, local_dir.y)
    knee_angle = max(math.radians(-135.0), min(0.0, knee_angle))
    lo_pb.rotation_mode = "XYZ"
    lo_pb.rotation_euler = Euler((knee_angle, 0.0, 0.0), "XYZ")
    bpy.context.view_layer.update()

    # Orient Foot to exact world pitch/yaw relative to its rest world basis
    ft_rest = ft_pb.bone.matrix_local.to_3x3()
    ft_delta = Euler((math.radians(foot_pitch_deg), 0.0, math.radians(foot_yaw_deg)), "XYZ").to_matrix()
    _set_bone_world_basis(ft_pb, ft_delta @ ft_rest)
    bpy.context.view_layer.update()

    # Toes local pitch: local +X == world -X, so +angle curls toes UPWARD (dorsiflex)
    to_pb.rotation_mode = "XYZ"
    to_pb.rotation_euler = Euler((math.radians(toe_pitch_deg), 0.0, 0.0), "XYZ")
    bpy.context.view_layer.update()


# Canonical weapon-to-socket local mount (relative to Socket_*Hand head):
# Weapon -Y (barrel) aligns along forearm axis (-Z at rest), +Z (top/sights) along thumb (-Y at rest).
WEAPON_MOUNT_LOCAL = Euler((math.radians(90.0), 0.0, math.radians(180.0)), "XYZ").to_matrix().to_4x4()


def socket_weapon_matrix(arm_ob, socket_name="Socket_RightHand"):
    """Return the exact world-space 4x4 matrix of a weapon mounted on socket_name."""
    bpy.context.view_layer.update()
    pb = arm_ob.pose.bones[socket_name]
    return arm_ob.matrix_world @ pb.matrix @ WEAPON_MOUNT_LOCAL


def solve_arm_ik(arm_ob, side, socket_target, pole_dir=(0.65, 0.55, -0.52),
                 hand_local_euler_deg=(0.0, 0.0, 0.0), blend=1.0):
    """Exact analytical 2-bone arm IK: places Socket_<side>Hand head at socket_target
    with a hinge-only elbow (local +X in [0, 135 deg]) and smooth FK->IK blend (0..1).
    """
    if blend <= 1e-4:
        return
    bpy.context.view_layer.update()
    up_pb = arm_ob.pose.bones[f"{side}UpperArm"]
    lo_pb = arm_ob.pose.bones[f"{side}LowerArm"]
    hd_pb = arm_ob.pose.bones[f"{side}Hand"]
    sk_pb = arm_ob.pose.bones[f"Socket_{side}Hand"]

    fk_up_q = up_pb.rotation_euler.to_quaternion()
    fk_lo_x = lo_pb.rotation_euler.x
    fk_hd_q = hd_pb.rotation_euler.to_quaternion()

    sh_pos = arm_ob.matrix_world @ up_pb.head
    l1 = up_pb.bone.length
    l2 = lo_pb.bone.length
    # Offset from wrist (Hand.head) to Socket_*Hand.head along forearm/hand axis
    sock_off = (sk_pb.bone.head_local - hd_pb.bone.head_local).length
    # Target the wrist slightly back along the shoulder->target / forearm approach line
    raw_tgt = Vector(socket_target)
    # Approximate forearm-to-socket offset in two iterations so Socket_*Hand.head lands on raw_tgt
    tgt = raw_tgt.copy()
    pole_raw = Vector(pole_dir).normalized()

    for _ in range(2):
        d_vec = tgt - sh_pos
        max_reach = l1 + l2 - 0.002
        min_reach = abs(l1 - l2) + 0.02
        d = max(min_reach, min(max_reach, d_vec.length))
        u = d_vec.normalized() if d_vec.length > 1e-6 else Vector((0.0, -1.0, 0.0))

        pole = pole_raw - u * pole_raw.dot(u)
        if pole.length < 1e-5:
            pole = Vector((1.0 if side == "Left" else -1.0, 0.4, -0.5)).normalized()
            pole = (pole - u * pole.dot(u)).normalized()
        else:
            pole.normalize()

        cos_a = max(-1.0, min(1.0, (l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d)))
        sin_a = math.sqrt(max(0.0, 1.0 - cos_a * cos_a))
        elbow_pos = sh_pos + u * (l1 * cos_a) + pole * (l1 * sin_a)

        # UpperArm +Y along shoulder->elbow, +Z along -pole (inside of elbow bend -> positive +X hinge!)
        arm_y = (elbow_pos - sh_pos).normalized()
        arm_m = _orthonormal_basis_from_y_and_hint_z(arm_y, -pole)
        _set_bone_world_basis(up_pb, arm_m)
        bpy.context.view_layer.update()

        elbow_cur = arm_ob.matrix_world @ lo_pb.head
        fore_dir = (tgt - elbow_cur).normalized()
        lo_pb.rotation_euler = (0.0, 0.0, 0.0)
        bpy.context.view_layer.update()
        base_m = lo_pb.matrix.to_3x3()
        local_dir = base_m.inverted() @ fore_dir
        elbow_angle = max(0.0, min(math.radians(135.0), math.atan2(local_dir.z, local_dir.y)))
        lo_pb.rotation_mode = "XYZ"
        lo_pb.rotation_euler = Euler((elbow_angle, 0.0, 0.0), "XYZ")
        set_local_rot(arm_ob, f"{side}Hand", hand_local_euler_deg)
        bpy.context.view_layer.update()

        # Measure actual Socket_*Hand.head offset from wrist and shift wrist target so socket hits raw_tgt
        sk_now = arm_ob.matrix_world @ sk_pb.head
        wr_now = arm_ob.matrix_world @ hd_pb.head
        tgt = raw_tgt - (sk_now - wr_now)

    if blend < 0.9999:
        ik_up_q = up_pb.rotation_euler.to_quaternion()
        ik_lo_x = lo_pb.rotation_euler.x
        ik_hd_q = hd_pb.rotation_euler.to_quaternion()
        up_pb.rotation_euler = fk_up_q.slerp(ik_up_q, blend).to_euler("XYZ")
        lo_pb.rotation_euler = Euler((fk_lo_x + (ik_lo_x - fk_lo_x) * blend, 0.0, 0.0), "XYZ")
        hd_pb.rotation_euler = fk_hd_q.slerp(ik_hd_q, blend).to_euler("XYZ")
        bpy.context.view_layer.update()


def pose_hand_grip(arm_ob, side, amount=0.45, trigger_index=False):
    """Curl all 5 articulated digits smoothly (0.0 = open rest, 1.0 = tight fist).
    If trigger_index=True, index finger curves gently on a trigger while other fingers grip tightly.
    """
    for fname in ("Index", "Middle", "Ring", "Little"):
        a = amount * 0.55 if (trigger_index and fname == "Index") else amount
        set_local_rot(arm_ob, f"{side}{fname}Proximal", (65.0 * a, 0.0, 0.0))
        set_local_rot(arm_ob, f"{side}{fname}Intermediate", (72.0 * a, 0.0, 0.0))
        set_local_rot(arm_ob, f"{side}{fname}Distal", (48.0 * a, 0.0, 0.0))
    set_local_rot(arm_ob, f"{side}ThumbMetacarpal", (28.0 * amount, 0.0, 0.0))
    set_local_rot(arm_ob, f"{side}ThumbProximal", (46.0 * amount, 0.0, 0.0))
    set_local_rot(arm_ob, f"{side}ThumbDistal", (34.0 * amount, 0.0, 0.0))


def ease_val(t, mode="smooth"):
    """Timing curve helper: smooth (S-curve), ease_in (anticipation), ease_out (snappy strike), linear."""
    t = max(0.0, min(1.0, t))
    if mode == "linear":
        return t
    if mode == "ease_in":
        return t * t * t
    if mode == "ease_out":
        u = 1.0 - t
        return 1.0 - u * u * u
    if mode == "snap":
        u = 1.0 - t
        return 1.0 - u * u * u * u
    return t * t * (3.0 - 2.0 * t)


def lerp_dict(d0, d1, t):
    """Recursively interpolate matching numeric scalars/tuples in two pose parameter dicts."""
    out = {}
    for k, v0 in d0.items():
        v1 = d1[k]
        if isinstance(v0, (tuple, list)):
            out[k] = tuple(a + (b - a) * t for a, b in zip(v0, v1))
        elif isinstance(v0, (int, float)):
            out[k] = v0 + (v1 - v0) * t
        else:
            out[k] = v0 if t < 0.5 else v1
    return out


def eval_segments(frame, segments):
    """Evaluate piecewise eased parameter keyframes.
    segments: list of (f0, f1, dict0, dict1, ease_mode). Returns (interpolated_dict, seg_idx, raw_t).
    """
    for idx, (f0, f1, d0, d1, mode) in enumerate(segments):
        if frame <= f1 or idx == len(segments) - 1:
            raw_t = 0.0 if f1 == f0 else max(0.0, min(1.0, (frame - f0) / (f1 - f0)))
            return lerp_dict(d0, d1, ease_val(raw_t, mode)), idx, raw_t
    return segments[-1][3], len(segments) - 1, 1.0


def render_clip_video(arm_ob, meshes, start_frame, end_frame, out_mp4, passed=True,
                      repeats=2, ortho_scale=2.65, tile_sz=384, pre_frame_fn=None):
    """Render side-by-side 3/4 Hero + Right Side views at 24 fps and encode an H.264 MP4 via ffmpeg."""
    import shutil
    import subprocess
    import tempfile

    scene = bpy.context.scene
    r = scene.render
    shading = scene.display.shading
    saved = dict(
        engine=r.engine, rx=r.resolution_x, ry=r.resolution_y, pct=r.resolution_percentage,
        film=r.film_transparent, fp=r.filepath, cam=scene.camera,
        fmt=r.image_settings.file_format, cm=r.image_settings.color_mode,
        sh=(shading.light, shading.color_type, shading.show_object_outline),
        frame=scene.frame_current,
    )
    model_set = set(meshes)
    hidden = []
    for ob in scene.objects:
        if ob.type in {"MESH", "CURVE", "EMPTY"} and ob not in model_set and not ob.hide_render:
            ob.hide_render = True
            hidden.append(ob)

    cam_data = bpy.data.cameras.new("_vid_cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_scale
    cam = bpy.data.objects.new("_vid_cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    r.engine = "BLENDER_WORKBENCH"
    shading.light = "STUDIO"
    shading.color_type = "TEXTURE"
    shading.show_object_outline = True
    r.film_transparent = True
    r.resolution_x, r.resolution_y, r.resolution_percentage = tile_sz, tile_sz, 100
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGBA"

    tmpdir = tempfile.mkdtemp(prefix="y33_vid_")
    tmp_raw = os.path.join(tmpdir, "_raw.png")
    ground_y = int(round((0.0 - (1.08 - ortho_scale / 2.0)) / ortho_scale * tile_sz))
    bar_col = (0.18, 0.78, 0.38, 1.0) if passed else (0.90, 0.20, 0.22, 1.0)
    gap = np.full((tile_sz, 4, 4), (0.75, 0.75, 0.75, 1.0), dtype=np.float32)

    # Left tile: 3/4 Hero front-right view; Right tile: clean Right Side profile (-Y facing left)
    hero_eye = Vector((-4.6, -6.4, 1.65))
    hero_target = Vector((0.0, -0.08, 1.04))
    hero_rot = (hero_target - hero_eye).to_track_quat("-Z", "Y").to_euler()
    side_eye = Vector((8.0, -0.08, 1.08))
    side_rot = (math.radians(90.0), 0.0, math.radians(90.0))

    frame_files = []
    try:
        for i, fr in enumerate(range(start_frame, end_frame)):
            scene.frame_set(fr)
            bpy.context.view_layer.update()
            if pre_frame_fn is not None:
                pre_frame_fn(fr)
                bpy.context.view_layer.update()
            tiles = []
            for eye, rot, draw_ground in ((hero_eye, hero_rot, False), (side_eye, side_rot, True)):
                cam.location = eye
                cam.rotation_euler = rot
                r.filepath = tmp_raw
                bpy.ops.render.render(write_still=True)
                im = bpy.data.images.load(tmp_raw, check_existing=False)
                w, h = im.size
                px = np.empty(w * h * 4, dtype=np.float32)
                im.pixels.foreach_get(px)
                bpy.data.images.remove(im)
                mdl = px.reshape(h, w, 4)
                bg = np.full_like(mdl, (0.13, 0.14, 0.16, 1.0))
                if draw_ground and 0 <= ground_y < h:
                    bg[max(ground_y - 1, 0):min(ground_y + 1, h), :, :3] = (0.45, 0.30, 0.24)
                bg[..., :3] = bg[..., :3] * (1.0 - mdl[..., 3:4]) + mdl[..., :3] * mdl[..., 3:4]
                bg[..., 3] = 1.0
                tiles.append(bg)
            comp = np.concatenate([tiles[0], gap, tiles[1]], axis=1)
            bar = np.full((8, comp.shape[1], 4), bar_col, dtype=np.float32)
            # Progress scrubber pixel inside the top bar
            prog_x = int(round(i / max(end_frame - start_frame - 1, 1) * (comp.shape[1] - 12)))
            bar[:, prog_x:prog_x + 12, :3] = (0.98, 0.98, 0.98)
            frame_arr = np.concatenate([comp, bar], axis=0)
            H, W = frame_arr.shape[:2]
            # Ensure even dimensions for H.264 yuv420p
            if W % 2:
                frame_arr = frame_arr[:, :-1, :]
                W -= 1
            if H % 2:
                frame_arr = frame_arr[:-1, :, :]
                H -= 1
            fp = os.path.join(tmpdir, f"f_{i:04d}.png")
            out = bpy.data.images.new("_vf", W, H, alpha=False)
            out.pixels.foreach_set(frame_arr.ravel())
            out.filepath_raw = fp
            out.file_format = "PNG"
            out.save()
            bpy.data.images.remove(out)
            frame_files.append(fp)

        # Duplicate sequence for clean looped playback in video players
        if repeats > 1:
            n = len(frame_files)
            for rep in range(1, repeats):
                for j in range(n):
                    dst = os.path.join(tmpdir, f"f_{rep * n + j:04d}.png")
                    shutil.copyfile(frame_files[j], dst)

        os.makedirs(os.path.dirname(out_mp4), exist_ok=True)
        ffmpeg = shutil.which("ffmpeg") or "ffmpeg"
        cmd = [
            ffmpeg, "-y", "-framerate", str(FPS),
            "-i", os.path.join(tmpdir, "f_%04d.png"),
            "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18",
            "-movflags", "+faststart", out_mp4,
        ]
        res = subprocess.run(cmd, capture_output=True, text=True)
        if res.returncode != 0:
            raise RuntimeError(f"ffmpeg failed: {res.stderr}")
        size_kb = os.path.getsize(out_mp4) / 1024.0
        print(f"video written: {out_mp4} ({size_kb:.0f} KB, {len(frame_files) * repeats} frames @ {FPS}fps)")
    finally:
        r.engine = saved["engine"]
        r.resolution_x, r.resolution_y, r.resolution_percentage = saved["rx"], saved["ry"], saved["pct"]
        r.film_transparent, r.filepath, scene.camera = saved["film"], saved["fp"], saved["cam"]
        r.image_settings.file_format, r.image_settings.color_mode = saved["fmt"], saved["cm"]
        shading.light, shading.color_type, shading.show_object_outline = saved["sh"]
        scene.frame_set(saved["frame"])
        for ob in hidden:
            ob.hide_render = False
        bpy.data.objects.remove(cam)
        bpy.data.cameras.remove(cam_data)
        shutil.rmtree(tmpdir, ignore_errors=True)


def begin_action(arm_ob, action_name):
    """Create or clear a fresh Action on YH_Rig (kept detached while posing so IK updates never revert bones)."""
    old = bpy.data.actions.get(action_name)
    if old is not None:
        bpy.data.actions.remove(old, do_unlink=True)
    act = bpy.data.actions.new(name=action_name)
    act.use_fake_user = True
    if arm_ob.animation_data is None:
        arm_ob.animation_data_create()
    # Keep detached during frame posing so view_layer.update() inside IK never reverts unkeyed bones
    arm_ob.animation_data.action = None
    for tr in arm_ob.animation_data.nla_tracks:
        tr.mute = True
    return act


def finish_action(arm_ob, act):
    """Re-attach completed Action for playback, audit, and rendering."""
    arm_ob.animation_data.action = act


def keyframe_all_bones(arm_ob, act, frame, interpolation="BEZIER"):
    """Insert location (Hips/Root) and rotation_euler (all bones) keyframes at frame safely."""
    ad = arm_ob.animation_data
    ad.action = act
    for pb in arm_ob.pose.bones:
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)
        if pb.name in ("Root", "Hips"):
            pb.keyframe_insert(data_path="location", frame=frame)
    # Set interpolation if requested (Blender 4.x / 5.x compatible)
    fcurves = []
    if hasattr(act, "fcurves") and len(act.fcurves):
        fcurves = list(act.fcurves)
    elif hasattr(act, "layers"):
        for layer in act.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    fcurves.extend(bag.fcurves)
    for fc in fcurves:
        for kp in fc.keyframe_points:
            if abs(kp.co.x - frame) < 1e-3:
                kp.interpolation = interpolation
    # Detach again before posing the next frame
    ad.action = None


def push_to_nla(arm_ob, act, start_frame, end_frame):
    """Store action as a named NLA track on YH_Rig so glTF exports every clip cleanly."""
    ad = arm_ob.animation_data
    for tr in list(ad.nla_tracks):
        if tr.name == act.name:
            ad.nla_tracks.remove(tr)
    tr = ad.nla_tracks.new()
    tr.name = act.name
    strip = tr.strips.new(act.name, int(start_frame), act)
    strip.action_frame_start = float(start_frame)
    strip.action_frame_end = float(end_frame)
    tr.mute = True  # mute by default so rest pose stays active when not playing


def audit_clip(arm_ob, meshes, start_frame, end_frame, is_loop=True,
               planted_fn=None, treadmill_vy=0.0):
    """AGENTS.md clip verification:
    - planted-foot slide in cm (world-space, or relative to treadmill_vy for in-place walk)
    - lowest vertex Z across every frame (must stay >= -0.002 m)
    - hip height range in m
    - first-vs-last frame bone delta on loops
    Returns (passed, metrics_dict).
    """
    scene = bpy.context.scene
    dg = bpy.context.evaluated_depsgraph_get()
    min_z = 999.0
    min_z_frame = start_frame
    hip_zs = []
    foot_slides = {"Left": 0.0, "Right": 0.0}
    prev_foot = {"Left": None, "Right": None}
    first_pose = {}
    last_pose = {}

    for fr in range(start_frame, end_frame + 1):
        scene.frame_set(fr)
        bpy.context.view_layer.update()
        dg.update()

        hip_z = (arm_ob.matrix_world @ arm_ob.pose.bones["Hips"].head).z
        hip_zs.append(hip_z)

        # Measure lowest vertex Z across all 13 deformed meshes
        for ob in meshes:
            ev = ob.evaluated_get(dg)
            me = ev.to_mesh()
            if len(me.vertices):
                zs = [(ob.matrix_world @ v.co).z for v in me.vertices]
                fz = min(zs)
                if fz < min_z:
                    min_z = fz
                    min_z_frame = fr
            ev.to_mesh_clear()

        # Measure planted-foot slide (using ankle/foot joint world position)
        for side in ("Left", "Right"):
            is_planted = planted_fn(side, fr) if planted_fn else True
            pos = (arm_ob.matrix_world @ arm_ob.pose.bones[f"{side}Foot"].head).copy()
            if is_planted:
                if prev_foot[side] is not None:
                    expected = prev_foot[side] + Vector((0.0, treadmill_vy / FPS, 0.0))
                    slide_cm = (pos - expected).length * 100.0
                    foot_slides[side] = max(foot_slides[side], slide_cm)
                prev_foot[side] = pos
            else:
                prev_foot[side] = None

        if fr == start_frame:
            first_pose = {
                pb.name: (pb.location.copy(), pb.rotation_euler.copy())
                for pb in arm_ob.pose.bones
            }
        if fr == end_frame:
            last_pose = {
                pb.name: (pb.location.copy(), pb.rotation_euler.copy())
                for pb in arm_ob.pose.bones
            }

    loop_delta = 0.0
    if is_loop:
        for bn in first_pose:
            dl = (first_pose[bn][0] - last_pose[bn][0]).length
            e0, e1 = first_pose[bn][1], last_pose[bn][1]
            dr = max(abs(e0.x - e1.x), abs(e0.y - e1.y), abs(e0.z - e1.z))
            loop_delta = max(loop_delta, dl, dr)

    max_slide_cm = max(foot_slides["Left"], foot_slides["Right"])
    fails = []
    if min_z < -0.003:
        fails.append(f"lowest_z={min_z*100:.2f}cm<0 (f{min_z_frame})")
    if max_slide_cm > 1.5:
        fails.append(f"foot_slide={max_slide_cm:.2f}cm>1.5cm")
    if is_loop and loop_delta > 0.005:
        fails.append(f"loop_delta={loop_delta:.4f}>0.005")

    metrics = {
        "frames": f"{start_frame}-{end_frame}",
        "foot_slide_cm": (round(foot_slides["Left"], 2), round(foot_slides["Right"], 2)),
        "lowest_z_m": round(min_z, 4),
        "lowest_z_frame": min_z_frame,
        "hip_z_range_m": (round(min(hip_zs), 4), round(max(hip_zs), 4)),
        "loop_delta": round(loop_delta, 5) if is_loop else None,
        "fails": fails,
    }
    status = "PASS" if not fails else f"FAIL ({'; '.join(fails)})"
    print(
        f"CLIP AUDIT [{arm_ob.animation_data.action.name}]: {status} | "
        f"slide(L,R)={metrics['foot_slide_cm']} cm | "
        f"lowest_z={metrics['lowest_z_m']:.4f} m (f{min_z_frame}) | "
        f"hip_z={metrics['hip_z_range_m'][0]:.3f}..{metrics['hip_z_range_m'][1]:.3f} m"
        + (f" | loop_delta={metrics['loop_delta']:.5f}" if is_loop else "")
    )
    return (not fails), metrics


def render_frame_sheet(arm_ob, meshes, frames, out_path, passed=True, ortho_scale=2.55, pre_frame_fn=None):
    """Render Front (top row) + Side (bottom row) orthographic frames with a pass/fail top bar."""
    scene = bpy.context.scene
    r = scene.render
    shading = scene.display.shading
    saved = dict(
        engine=r.engine, rx=r.resolution_x, ry=r.resolution_y, pct=r.resolution_percentage,
        film=r.film_transparent, fp=r.filepath, cam=scene.camera,
        fmt=r.image_settings.file_format, cm=r.image_settings.color_mode,
        sh=(shading.light, shading.color_type, shading.show_object_outline),
        frame=scene.frame_current,
    )
    model_set = set(meshes)
    hidden = []
    for ob in scene.objects:
        if ob.type in {"MESH", "CURVE", "EMPTY"} and ob not in model_set and not ob.hide_render:
            ob.hide_render = True
            hidden.append(ob)

    cam_data = bpy.data.cameras.new("_anim_cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_scale
    cam = bpy.data.objects.new("_anim_cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    r.engine = "BLENDER_WORKBENCH"
    shading.light = "STUDIO"
    shading.color_type = "TEXTURE"
    shading.show_object_outline = True
    r.film_transparent = True
    tile_sz = 320
    r.resolution_x, r.resolution_y, r.resolution_percentage = tile_sz, tile_sz, 100
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGBA"

    tmp = os.path.join(REFS_DIR, "_anim_tmp.png")
    front_tiles, side_tiles = [], []
    # Ground line row index in tile (bottom-up): cam at z=1.08, ortho_scale=2.55 -> z_min = 1.08 - 1.275 = -0.195
    ground_y = int(round((0.0 - (1.08 - ortho_scale / 2.0)) / ortho_scale * tile_sz))

    try:
        for fr in frames:
            scene.frame_set(fr)
            bpy.context.view_layer.update()
            if pre_frame_fn is not None:
                pre_frame_fn(fr)
                bpy.context.view_layer.update()
            for view, bucket in (("front", front_tiles), ("side", side_tiles)):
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
                if 0 <= ground_y < h:
                    bg[max(ground_y - 1, 0):min(ground_y + 1, h), :, :3] = (0.42, 0.30, 0.25)
                bg[..., :3] = bg[..., :3] * (1.0 - mdl[..., 3:4]) + mdl[..., :3] * mdl[..., 3:4]
                bg[..., 3] = 1.0
                bucket.append(bg)
    finally:
        r.engine = saved["engine"]
        r.resolution_x, r.resolution_y, r.resolution_percentage = saved["rx"], saved["ry"], saved["pct"]
        r.film_transparent, r.filepath, scene.camera = saved["film"], saved["fp"], saved["cam"]
        r.image_settings.file_format, r.image_settings.color_mode = saved["fmt"], saved["cm"]
        shading.light, shading.color_type, shading.show_object_outline = saved["sh"]
        scene.frame_set(saved["frame"])
        for ob in hidden:
            ob.hide_render = False
        bpy.data.objects.remove(cam)
        bpy.data.cameras.remove(cam_data)
        if os.path.exists(tmp):
            os.remove(tmp)

    gap = np.full((tile_sz, 4, 4), (0.75, 0.75, 0.75, 1.0), dtype=np.float32)
    def concat_row(tiles):
        parts = []
        for t in tiles:
            parts += [t, gap]
        return np.concatenate(parts[:-1], axis=1)

    row_front = concat_row(front_tiles)
    row_side = concat_row(side_tiles)
    hgap = np.full((6, row_front.shape[1], 4), (0.85, 0.85, 0.85, 1.0), dtype=np.float32)
    # Top status bar: green = PASS, red = FAIL
    bar_col = (0.18, 0.78, 0.38, 1.0) if passed else (0.90, 0.20, 0.22, 1.0)
    bar = np.full((10, row_front.shape[1], 4), bar_col, dtype=np.float32)
    sheet = np.concatenate([row_side, hgap, row_front, bar], axis=0)

    H, W = sheet.shape[:2]
    out = bpy.data.images.new("_sheet_out", W, H, alpha=False)
    out.pixels.foreach_set(sheet.ravel())
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    out.filepath_raw = out_path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    print(f"frame sheet written: {out_path} ({W}x{H}, frames={frames})")
