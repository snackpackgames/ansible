"""Model Y33-H4W — shoot_shotgun clip (Two-Handed Heavy Frontier Shotgun Blast + Pump, 44 frames @ 24 fps).

Heavy Vanguard two-handed coach-gun / pump-shotgun stance (weapon attaches to Socket_RightHand):
  f1..f11  Guard -> Two-Handed Brace (right hand pockets stock, left hand reaches forward under forend)
  f11..f15 Brace Hold (lean forward into stock)
  f15..f19 Fire / Heavy Recoil Kickback (full torso + dual-arm blast recoil!)
  f19..f24 Recoil Recovery (weight drives back forward into stance)
  f24..f27 Pump Rack Back (left hand pulls forend back cleanly toward chest)
  f27..f31 Pump Rack Forward (left hand snaps forend forward ready)
  f31..f45 Settle -> Guard (clean return to guard; both feet deeply planted flat on Z = 0)
"""
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim_common as ac

CLIP_NAME = "shoot_shotgun"
START_FRAME = 1
END_FRAME = 45  # f45 == f1 clean return to guard (NLA strip 1..44)


def _key_dicts():
    guard = {
        "hip_off": (0.0, 0.0, -0.044),
        "hips": (4.0, 0.0, -10.0),
        "spine": (4.0, 0.0, 4.0),
        "chest": (4.0, 0.0, 5.0),
        "u_chest": (2.0, 0.0, 3.0),
        "neck": (-3.0, 0.0, -2.0),
        "head": (-5.0, 0.0, -2.0),
        "l_sh": (0.0, -5.0, 6.0),
        "l_up": (-30.0, -6.0, 16.0),
        "l_lo": 56.0,
        "l_hand": (0.0, 12.0, 0.0),
        "l_grip": 0.75,
        "l_ik": 0.0,
        "forend_y": -0.365,
        "r_sh": (0.0, 5.0, -6.0),
        "r_up": (-22.0, 6.0, -12.0),
        "r_lo": 54.0,
        "r_hand": (0.0, -8.0, 0.0),
        "r_grip": 0.88,
    }
    # Two-handed heavy shotgun aim: torso angled right so left shoulder leads & right pockets stock;
    # right arm levels the barrel dead straight along -Y, left hand IK-locks onto ribbed pump forend!
    aim = {
        "hip_off": (-0.015, -0.030, -0.064),
        "hips": (6.0, 2.0, -14.0),
        "spine": (5.0, 1.0, -6.0),
        "chest": (5.0, 1.0, -8.0),
        "u_chest": (3.0, 0.0, -6.0),
        "neck": (-4.0, 0.0, 8.0),
        "head": (-8.0, 0.0, 26.0),     # eyes sighted straight down -Y barrel!
        # Left support shoulder rotated slightly forward for comfortable reach to locked-forward forend
        "l_sh": (0.0, -4.0, -18.0),
        "l_up": (-58.0, 14.0, -32.0),  # FK fallback for smooth guard->aim blend
        "l_lo": 34.0,
        "l_hand": (6.0, 30.0, -10.0),  # palm cradled upward under shotgun forend
        "l_grip": 0.85,
        "l_ik": 1.0,
        "forend_y": -0.365,            # exact locked-forward center of WP_CoachShotgun_Forend
        # Right trigger/stock hand tucked near right chest/shoulder with barrel upright & dead level along -Y
        "r_sh": (0.0, 6.0, 8.0),
        "r_up": (-34.0, 6.0, 6.0),
        "r_lo": 88.0,
        "r_hand": (2.0, 36.0, 0.0),
        "r_grip": 0.95,
    }
    aim_hold = dict(aim)
    aim_hold["hip_off"] = (-0.015, -0.036, -0.068)

    # Heavy shotgun blast recoil: torso jolts back, stock stays pocketed at chest, muzzle kicks ~25 deg up!
    recoil = {
        "hip_off": (-0.025, 0.032, -0.086),
        "hips": (2.0, 3.0, -16.0),
        "spine": (-2.0, 1.0, -8.0),
        "chest": (-4.0, 1.0, -9.0),
        "u_chest": (-4.0, 0.0, -7.0),
        "neck": (3.0, 0.0, 10.0),
        "head": (-2.0, 0.0, 30.0),
        "l_sh": (0.0, -6.0, -16.0),
        "l_up": (-66.0, 14.0, -30.0),
        "l_lo": 42.0,
        "l_hand": (12.0, 30.0, -10.0),
        "l_grip": 0.95,
        "l_ik": 1.0,
        "forend_y": -0.365,
        # Right stock hand stays pocketed at right chest while wrist/forearm kick muzzle ~25 deg upward
        "r_sh": (0.0, 8.0, 5.0),
        "r_up": (-32.0, 8.0, 5.0),
        "r_lo": 86.0,
        "r_hand": (16.0, 36.0, 0.0),
        "r_grip": 1.0,
    }
    # Left-hand pump rack BACK (slides WP_CoachShotgun_Forend full 8.0 cm back to -0.285 m stop!)
    pump_back = dict(aim)
    pump_back["hip_off"] = (-0.018, -0.022, -0.062)
    pump_back["l_grip"] = 0.95
    pump_back["forend_y"] = -0.260
    pump_back["r_up"] = (-36.0, 6.0, 6.0)
    pump_back["r_lo"] = 90.0

    # Left-hand pump rack FORWARD (snaps WP_CoachShotgun_Forend forward back to battery -0.365 m!)
    pump_fwd = dict(aim)
    pump_fwd["hip_off"] = (-0.014, -0.034, -0.066)
    pump_fwd["forend_y"] = -0.365
    return guard, aim, aim_hold, recoil, pump_back, pump_fwd


def build_shoot_shotgun(render_video=True):
    arm_ob, meshes = ac.get_rig_and_meshes()
    joints = ac.load_joints()
    act = ac.begin_action(arm_ob, CLIP_NAME)

    guard, aim, aim_hold, recoil, pump_back, pump_fwd = _key_dicts()
    segments = [
        (1, 11, guard, aim, "smooth"),
        (11, 15, aim, aim_hold, "smooth"),
        (15, 19, aim_hold, recoil, "snap"),
        (19, 24, recoil, aim, "ease_out"),
        (24, 27, aim, pump_back, "snap"),
        (27, 31, pump_back, pump_fwd, "snap"),
        (31, 45, pump_fwd, guard, "smooth"),
    ]

    # Wide, deeply braced anti-recoil footing — both boots IK-locked flat on Z = 0 throughout!
    l_ankle = (joints["LeftFoot"][0] + 0.04, joints["LeftFoot"][1] - 0.15, joints["LeftFoot"][2])
    r_ankle = (joints["RightFoot"][0] - 0.04, joints["RightFoot"][1] + 0.15, joints["RightFoot"][2])

    for fr in range(START_FRAME, END_FRAME + 1):
        d, _, _ = ac.eval_segments(fr, segments)
        ac.reset_to_rest(arm_ob)

        ac.set_hips_world_offset(arm_ob, d["hip_off"])
        ac.set_world_rot(arm_ob, "Hips", d["hips"])
        ac.set_world_rot(arm_ob, "Spine", d["spine"])
        ac.set_world_rot(arm_ob, "Chest", d["chest"])
        ac.set_world_rot(arm_ob, "UpperChest", d["u_chest"])
        ac.set_world_rot(arm_ob, "Neck", d["neck"])
        ac.set_world_rot(arm_ob, "Head", d["head"])

        # Pose right (trigger/stock) arm FIRST so we know exact world-space shotgun barrel & forend!
        ac.set_world_rot(arm_ob, "RightShoulder", d["r_sh"])
        ac.set_world_rot(arm_ob, "RightUpperArm", d["r_up"])
        ac.set_local_rot(arm_ob, "RightLowerArm", (d["r_lo"], 0.0, 0.0))
        ac.set_local_rot(arm_ob, "RightHand", d["r_hand"])
        ac.pose_hand_grip(arm_ob, "Right", amount=d["r_grip"], trigger_index=True)

        # Pose left (support/pump) arm: FK baseline + analytical 2-bone IK to shotgun forend!
        ac.set_world_rot(arm_ob, "LeftShoulder", d["l_sh"])
        ac.set_world_rot(arm_ob, "LeftUpperArm", d["l_up"])
        ac.set_local_rot(arm_ob, "LeftLowerArm", (d["l_lo"], 0.0, 0.0))
        ac.set_local_rot(arm_ob, "LeftHand", d["l_hand"])
        if d["l_ik"] > 1e-4:
            wp_w = ac.socket_weapon_matrix(arm_ob, "Socket_RightHand")
            forend_w = wp_w @ Vector((0.0, d["forend_y"], 0.044))
            ac.solve_arm_ik(
                arm_ob, "Left", forend_w,
                pole_dir=(0.70, 0.35, -0.62),
                hand_local_euler_deg=d["l_hand"],
                blend=d["l_ik"],
            )
        ac.pose_hand_grip(arm_ob, "Left", amount=d["l_grip"])

        ac.solve_leg_ik(arm_ob, "Left", l_ankle, foot_yaw_deg=12.0, pole_yaw_deg=12.0)
        ac.solve_leg_ik(arm_ob, "Right", r_ankle, foot_yaw_deg=-18.0, pole_yaw_deg=-18.0)

        ac.clamp_joint_limits(arm_ob)
        ac.keyframe_all_bones(arm_ob, act, fr, interpolation="LINEAR")

    ac.finish_action(arm_ob, act)
    passed, metrics = ac.audit_clip(
        arm_ob, meshes, START_FRAME, END_FRAME, is_loop=True,
        planted_fn=lambda side, fr: True, treadmill_vy=0.0,
    )
    ac.render_frame_sheet(
        arm_ob, meshes, [1, 11, 19, 24, 27, 31, 45],
        os.path.join(ac.REFS_DIR, "shoot_shotgun_sheet.png"), passed=passed, ortho_scale=2.70,
    )
    if render_video:
        ac.render_clip_video(
            arm_ob, meshes, START_FRAME, END_FRAME,
            os.path.join(ac.REFS_DIR, "videos", "shoot_shotgun.mp4"), passed=passed, repeats=2, ortho_scale=2.75,
        )
    ac.push_to_nla(arm_ob, act, START_FRAME, END_FRAME - 1)
    ac.reset_to_rest(arm_ob)
    return passed, metrics


if __name__ == "__main__":
    build_shoot_shotgun()
