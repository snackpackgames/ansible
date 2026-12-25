"""Model Y33-H4W — Heavy Frontier Mech Walk cycle (32 frames @ 24 fps = 1.333 s).

In-place looping stride with IK-locked stance feet moving at exact constant treadmill velocity
(0.0 cm slide relative to ground travel, lowest vertex Z >= 0 on every frame), lifted swing foot,
opposite gauntlet arm swing, and subtle pelvis/chest counter-twist.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim_common as ac

CLIP_NAME = "walk"
START_FRAME = 1
END_FRAME = 33  # frame 33 == frame 1 for seamless 32-frame loop (NLA strip 1..32)

STRIDE_HALF = 0.24   # +/- 24 cm fore/aft -> 0.48 m per step, 0.96 m per 32-frame cycle
CYCLE_SEC = (END_FRAME - START_FRAME) / ac.FPS
# Foot stays flat in stance for half a cycle (u in [0.0, 0.5]), travelling from -STRIDE_HALF to +STRIDE_HALF
TREADMILL_VY = (2.0 * STRIDE_HALF) / (0.5 * CYCLE_SEC)  # 0.72 m/s


def _leg_cycle(u, base_x, base_y, base_z):
    """Evaluate foot ankle target, foot pitch, toe pitch, and planted flag for cycle phase u in [0, 1).
    u in [0.0, 0.5]: flat-foot stance, moving linearly from -STRIDE_HALF (front) to +STRIDE_HALF (back).
    u in (0.5, 1.0): swing phase, lifting cleanly off ground and swinging forward to -STRIDE_HALF.
    """
    u = u % 1.0
    if u <= 0.5:
        s = u / 0.5  # 0 -> 1 linearly across stance
        y = base_y - STRIDE_HALF + (2.0 * STRIDE_HALF) * s
        z = base_z
        return (base_x, y, z), 0.0, 0.0, True
    else:
        s = (u - 0.5) / 0.5  # 0 -> 1 across swing
        # Smooth cosine advance from +STRIDE_HALF back to -STRIDE_HALF
        y = base_y + STRIDE_HALF * math.cos(math.pi * s)
        # Clean foot lift arc (peaking +9.5 cm at mid-swing, safely above Z = 0)
        lift = 0.095 * (math.sin(math.pi * s) ** 1.25)
        # Subtle push-off plantar pitch early in swing, gentle dorsiflex before contact
        pitch = 16.0 * math.sin(2.0 * math.pi * s) * math.sin(math.pi * s)
        # Raise ankle slightly when toe tilts down so toe tip never dips below Z = 0
        z_guard = max(0.0, 0.035 * math.sin(math.pi * s))
        return (base_x, y, base_z + lift + z_guard), pitch, pitch * 0.5, False


def build_walk():
    arm_ob, meshes = ac.get_rig_and_meshes()
    joints = ac.load_joints()
    act = ac.begin_action(arm_ob, CLIP_NAME)

    lx, ly, lz = joints["LeftFoot"]
    rx, ry, rz = joints["RightFoot"]

    planted_table = {}
    for fr in range(START_FRAME, END_FRAME + 1):
        u_r = ((fr - START_FRAME) / (END_FRAME - START_FRAME)) % 1.0
        u_l = (u_r + 0.5) % 1.0
        phase = 2.0 * math.pi * u_r

        ac.reset_to_rest(arm_ob)

        # Heavy mech double-bounce hip trajectory (dips at contact/down, peaks at passing)
        hip_dx = -0.018 * math.sin(phase)
        hip_dz = -0.048 - 0.022 * math.cos(2.0 * phase - 0.45)
        ac.set_hips_world_offset(arm_ob, (hip_dx, 0.0, hip_dz))
        # Subtle forward lean + pelvis yaw toward leading leg + hip roll
        ac.set_world_rot(arm_ob, "Hips", (5.0, -2.5 * math.sin(phase), -6.5 * math.cos(phase)))

        # Counter-rotating heavy upper torso (keeps shoulders/head steady while hips drive stride)
        ac.set_world_rot(arm_ob, "Spine", (2.5, 1.0 * math.sin(phase), 3.0 * math.cos(phase)))
        ac.set_world_rot(arm_ob, "Chest", (2.0, 1.5 * math.sin(phase), 4.5 * math.cos(phase)))
        ac.set_world_rot(arm_ob, "UpperChest", (1.0, 0.0, 4.0 * math.cos(phase)))
        ac.set_world_rot(arm_ob, "Neck", (-3.5, 0.0, -2.0 * math.cos(phase)))
        ac.set_world_rot(arm_ob, "Head", (-4.5, 0.0, -3.5 * math.cos(phase)))

        # Opposite arm swing (when Right leg is forward at u_r=0, Left arm swings forward!)
        swing_l = -26.0 * math.cos(phase)   # -26 deg = forward (-Y) when u_r = 0
        swing_r = 26.0 * math.cos(phase)    # +26 deg = back (+Y) when u_r = 0
        ac.set_world_rot(arm_ob, "LeftShoulder", (0.0, -3.0, 3.0 * math.cos(phase)))
        ac.set_world_rot(arm_ob, "LeftUpperArm", (swing_l, -4.0, 4.0))
        ac.set_local_rot(arm_ob, "LeftLowerArm", (26.0 + 14.0 * math.cos(phase), 0.0, 0.0))
        ac.pose_hand_grip(arm_ob, "Left", amount=0.55)

        ac.set_world_rot(arm_ob, "RightShoulder", (0.0, 3.0, -3.0 * math.cos(phase)))
        ac.set_world_rot(arm_ob, "RightUpperArm", (swing_r, 4.0, -4.0))
        ac.set_local_rot(arm_ob, "RightLowerArm", (26.0 - 14.0 * math.cos(phase), 0.0, 0.0))
        ac.pose_hand_grip(arm_ob, "Right", amount=0.55)

        # Solve 2-bone IK for both legs
        l_tgt, l_pitch, l_toe, l_pl = _leg_cycle(u_l, lx, ly, lz)
        r_tgt, r_pitch, r_toe, r_pl = _leg_cycle(u_r, rx, ry, rz)
        planted_table[("Left", fr)] = l_pl
        planted_table[("Right", fr)] = r_pl

        ac.solve_leg_ik(arm_ob, "Left", l_tgt, foot_pitch_deg=l_pitch, toe_pitch_deg=l_toe)
        ac.solve_leg_ik(arm_ob, "Right", r_tgt, foot_pitch_deg=r_pitch, toe_pitch_deg=r_toe)

        ac.clamp_joint_limits(arm_ob)
        ac.keyframe_all_bones(arm_ob, act, fr, interpolation="LINEAR")

    ac.finish_action(arm_ob, act)
    passed, metrics = ac.audit_clip(
        arm_ob, meshes, START_FRAME, END_FRAME, is_loop=True,
        planted_fn=lambda side, fr: planted_table.get((side, fr), False),
        treadmill_vy=TREADMILL_VY,
    )
    ac.render_frame_sheet(
        arm_ob, meshes, [1, 5, 9, 13, 17, 21, 25, 29],
        os.path.join(ac.REFS_DIR, "walk_sheet.png"), passed=passed,
    )
    ac.render_clip_video(
        arm_ob, meshes, START_FRAME, END_FRAME,
        os.path.join(ac.REFS_DIR, "videos", "walk.mp4"), passed=passed, repeats=3, ortho_scale=2.65,
    )
    ac.push_to_nla(arm_ob, act, START_FRAME, END_FRAME - 1)
    ac.reset_to_rest(arm_ob)
    return passed, metrics


if __name__ == "__main__" or "__file__" in dir():
    build_walk()
