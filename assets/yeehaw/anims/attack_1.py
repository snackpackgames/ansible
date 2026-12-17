"""Model Y33-H4W — attack_1 full clip (Heavy Right-Gauntlet Haymaker, 36 frames @ 24 fps = 1.50 s).

Smooth eased in-betweens from the approved 5 key poses:
  f1..f10  Guard -> Wind-up (coil back onto rear leg, sight left arm, chamber right gauntlet)
  f10..f14 Wind-up -> Strike (snappy 4-frame lunge + explosive right cross straight along -Y)
  f14..f21 Strike -> Follow-through (heavy momentum sweep across centerline)
  f21..f36 Follow-through -> Guard (weighted recovery step back to guard)
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim_common as ac

CLIP_NAME = "attack_1"
START_FRAME = 1
END_FRAME = 37  # f37 == f1 clean recovery to guard (NLA strip 1..36)


def _key_dicts(joints):
    lx, ly, lz = joints["LeftFoot"]
    rx, ry, rz = joints["RightFoot"]
    guard = {
        "hip_off": (0.0, 0.0, -0.042),
        "hips": (4.0, 0.0, -10.0),
        "spine": (4.0, 0.0, 4.0),
        "chest": (4.0, 0.0, 6.0),
        "u_chest": (2.0, 0.0, 4.0),
        "neck": (-3.0, 0.0, -2.0),
        "head": (-5.0, 0.0, -4.0),
        "l_sh": (0.0, -6.0, 6.0),
        "l_up": (-34.0, -8.0, 16.0),
        "l_lo": 64.0,
        "l_grip": 0.85,
        "r_sh": (0.0, 6.0, -6.0),
        "r_up": (-24.0, 8.0, -14.0),
        "r_lo": 58.0,
        "r_grip": 0.90,
        "l_ank": (lx + 0.02, ly - 0.08, lz),
        "r_ank": (rx - 0.02, ry + 0.08, rz),
        "l_yaw": 10.0,
        "r_yaw": -12.0,
        "r_pitch": 0.0,
        "r_toe": 0.0,
    }
    windup = {
        "hip_off": (-0.055, 0.065, -0.070),
        "hips": (6.0, 4.0, -22.0),
        "spine": (4.0, 2.0, -12.0),
        "chest": (4.0, 2.0, -16.0),
        "u_chest": (2.0, 0.0, -14.0),
        "neck": (-2.0, 0.0, 14.0),
        "head": (-4.0, 0.0, 48.0),
        "l_sh": (0.0, -8.0, 14.0),
        "l_up": (-72.0, -10.0, 48.0),
        "l_lo": 26.0,
        "l_grip": 0.75,
        "r_sh": (0.0, 14.0, -16.0),
        "r_up": (34.0, 28.0, -12.0),
        "r_lo": 76.0,
        "r_grip": 1.0,
        "l_ank": (lx + 0.02, ly - 0.08, lz),
        "r_ank": (rx - 0.02, ry + 0.08, rz),
        "l_yaw": 10.0,
        "r_yaw": -15.0,
        "r_pitch": 0.0,
        "r_toe": 0.0,
    }
    strike = {
        "hip_off": (0.030, -0.145, -0.095),
        "hips": (10.0, -4.0, 16.0),
        "spine": (6.0, -2.0, 12.0),
        "chest": (6.0, -2.0, 14.0),
        "u_chest": (4.0, 0.0, 12.0),
        "neck": (-6.0, 0.0, -12.0),
        "head": (-10.0, 0.0, -38.0),
        "l_sh": (0.0, -6.0, -12.0),
        "l_up": (34.0, -16.0, 18.0),
        "l_lo": 84.0,
        "l_grip": 0.95,
        "r_sh": (0.0, 8.0, 12.0),
        "r_up": (-88.0, 4.0, -48.0),
        "r_lo": 12.0,
        "r_grip": 1.0,
        "l_ank": (lx + 0.03, ly - 0.24, lz),
        "r_ank": (rx - 0.02, ry + 0.08, rz + 0.042),
        "l_yaw": 6.0,
        "r_yaw": -8.0,
        "r_pitch": 18.0,
        "r_toe": 18.0,
    }
    follow = {
        "hip_off": (0.042, -0.160, -0.082),
        "hips": (11.0, -5.0, 20.0),
        "spine": (7.0, -3.0, 15.0),
        "chest": (7.0, -3.0, 16.0),
        "u_chest": (5.0, 0.0, 14.0),
        "neck": (-7.0, 0.0, -14.0),
        "head": (-11.0, 0.0, -44.0),
        "l_sh": (0.0, -5.0, -14.0),
        "l_up": (42.0, -14.0, 14.0),
        "l_lo": 88.0,
        "l_grip": 0.90,
        "r_sh": (0.0, 6.0, 14.0),
        "r_up": (-74.0, 4.0, -28.0),
        "r_lo": 24.0,
        "r_grip": 0.95,
        "l_ank": (lx + 0.03, ly - 0.24, lz),
        "r_ank": (rx - 0.02, ry + 0.08, rz + 0.036),
        "l_yaw": 6.0,
        "r_yaw": -8.0,
        "r_pitch": 15.0,
        "r_toe": 15.0,
    }
    return guard, windup, strike, follow


def build_attack_1(render_video=True):
    arm_ob, meshes = ac.get_rig_and_meshes()
    joints = ac.load_joints()
    act = ac.begin_action(arm_ob, CLIP_NAME)

    guard, windup, strike, follow = _key_dicts(joints)
    segments = [
        (1, 10, guard, windup, "smooth"),
        (10, 14, windup, strike, "snap"),
        (14, 21, strike, follow, "ease_out"),
        (21, 37, follow, guard, "smooth"),
    ]

    for fr in range(START_FRAME, END_FRAME + 1):
        d, seg_i, raw_t = ac.eval_segments(fr, segments)
        ac.reset_to_rest(arm_ob)

        ac.set_hips_world_offset(arm_ob, d["hip_off"])
        ac.set_world_rot(arm_ob, "Hips", d["hips"])
        ac.set_world_rot(arm_ob, "Spine", d["spine"])
        ac.set_world_rot(arm_ob, "Chest", d["chest"])
        ac.set_world_rot(arm_ob, "UpperChest", d["u_chest"])
        ac.set_world_rot(arm_ob, "Neck", d["neck"])
        ac.set_world_rot(arm_ob, "Head", d["head"])

        ac.set_world_rot(arm_ob, "LeftShoulder", d["l_sh"])
        ac.set_world_rot(arm_ob, "LeftUpperArm", d["l_up"])
        ac.set_local_rot(arm_ob, "LeftLowerArm", (d["l_lo"], 0.0, 0.0))
        ac.pose_hand_grip(arm_ob, "Left", amount=d["l_grip"])

        ac.set_world_rot(arm_ob, "RightShoulder", d["r_sh"])
        ac.set_world_rot(arm_ob, "RightUpperArm", d["r_up"])
        ac.set_local_rot(arm_ob, "RightLowerArm", (d["r_lo"], 0.0, 0.0))
        ac.pose_hand_grip(arm_ob, "Right", amount=d["r_grip"])

        # Add clean stepping arc lift to Left foot during lunge (seg 1) and return step (seg 3)
        l_ank = list(d["l_ank"])
        if seg_i == 1 and 0.0 < raw_t < 1.0:
            l_ank[2] += 0.055 * math.sin(math.pi * raw_t)
        elif seg_i == 3 and 0.15 < raw_t < 0.85:
            u_step = (raw_t - 0.15) / 0.70
            l_ank[2] += 0.050 * math.sin(math.pi * u_step)
        else:
            # Keep Left foot stationary during early/late recovery
            pass

        ac.solve_leg_ik(arm_ob, "Left", l_ank, foot_yaw_deg=d["l_yaw"], pole_yaw_deg=d["l_yaw"])
        ac.solve_leg_ik(
            arm_ob, "Right", d["r_ank"],
            foot_pitch_deg=d["r_pitch"], foot_yaw_deg=d["r_yaw"],
            toe_pitch_deg=d["r_toe"], pole_yaw_deg=d["r_yaw"],
        )

        ac.clamp_joint_limits(arm_ob)
        ac.keyframe_all_bones(arm_ob, act, fr, interpolation="LINEAR")

    ac.finish_action(arm_ob, act)

    # Planted checks: Left planted f1..f10 and f14..f21; Right flat f1..f10
    def is_planted(side, fr):
        if side == "Left":
            return (1 <= fr <= 10) or (14 <= fr <= 21)
        return 1 <= fr <= 10

    passed, metrics = ac.audit_clip(
        arm_ob, meshes, START_FRAME, END_FRAME, is_loop=True,
        planted_fn=is_planted, treadmill_vy=0.0,
    )
    ac.render_frame_sheet(
        arm_ob, meshes, [1, 10, 14, 21, 29, 37],
        os.path.join(ac.REFS_DIR, "attack_1_sheet.png"), passed=passed, ortho_scale=2.70,
    )
    if render_video:
        ac.render_clip_video(
            arm_ob, meshes, START_FRAME, END_FRAME,
            os.path.join(ac.REFS_DIR, "videos", "attack_1.mp4"), passed=passed, repeats=2, ortho_scale=2.75,
        )
    ac.push_to_nla(arm_ob, act, START_FRAME, END_FRAME - 1)
    ac.reset_to_rest(arm_ob)
    return passed, metrics


if __name__ == "__main__" or "__file__" in dir():
    build_attack_1()
