"""Model Y33-H4W — shoot_revolver clip (Single-Hand Frontier Quickdraw & Shot, 36 frames @ 24 fps).

Neon Spaghetti Western gunslinger silhouette (weapon attaches to Socket_RightHand in Godot):
  f1..f9   Guard -> Quickdraw Aim (right arm snaps level along -Y, index on trigger, left braced back)
  f9..f13  Aim Hold (high-noon lock-on)
  f13..f16 Fire / Recoil Peak (crisp muzzle flip + wrist kick + shoulder/chest shock)
  f16..f24 Recoil Recovery (heavy arm brings muzzle smoothly back on target)
  f24..f37 Settle -> Guard (clean return to guard; both feet IK-locked flat on Z = 0 throughout)
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim_common as ac

CLIP_NAME = "shoot_revolver"
START_FRAME = 1
END_FRAME = 37  # f37 == f1 clean return to guard (NLA strip 1..36)


def _key_dicts():
    guard = {
        "hip_off": (0.0, 0.0, -0.038),
        "hips": (3.0, 0.0, -8.0),
        "spine": (3.0, 0.0, 3.0),
        "chest": (3.0, 0.0, 4.0),
        "u_chest": (2.0, 0.0, 3.0),
        "neck": (-2.0, 0.0, -1.0),
        "head": (-4.0, 0.0, -2.0),
        "l_sh": (0.0, -5.0, 4.0),
        "l_up": (-26.0, -6.0, 12.0),
        "l_lo": 48.0,
        "l_hand": (0.0, 6.0, -4.0),
        "l_grip": 0.65,
        "r_sh": (0.0, 5.0, -4.0),
        "r_up": (-20.0, 6.0, -10.0),
        "r_lo": 46.0,
        "r_hand": (0.0, -6.0, 4.0),
        "r_grip": 0.85,
    }
    # Classic high-noon side-angled duelist stance: right arm level along -Y, left braced back/low
    aim = {
        "hip_off": (0.015, 0.010, -0.046),
        "hips": (3.0, -2.0, 10.0),
        "spine": (2.0, 0.0, 8.0),
        "chest": (2.0, 0.0, 8.0),
        "u_chest": (1.0, 0.0, 6.0),
        "neck": (-2.0, 0.0, -8.0),
        "head": (-5.0, 0.0, -24.0),   # eyes dead straight along -Y sightline
        # Left counterbalance arm swept back/low like a frontier duelist
        "l_sh": (0.0, -6.0, -10.0),
        "l_up": (22.0, -16.0, 14.0),
        "l_lo": 36.0,
        "l_hand": (10.0, 0.0, -8.0),
        "l_grip": 0.35,
        # Right shooting arm extended straight forward (-Y), compensating +32 deg torso twist
        "r_sh": (0.0, 4.0, 8.0),
        "r_up": (-86.0, 4.0, -34.0),
        "r_lo": 8.0,
        "r_hand": (-6.0, 0.0, 0.0),   # straight wrist along barrel axis
        "r_grip": 0.92,
    }
    aim_lock = dict(aim)
    aim_lock["hip_off"] = (0.015, 0.014, -0.049)
    aim_lock["r_up"] = (-87.5, 4.0, -34.0)

    # Crisp 3-frame revolver recoil: ~25 deg upward muzzle kick + wrist snap + torso jolt
    recoil = {
        "hip_off": (0.012, 0.032, -0.056),
        "hips": (1.0, -2.0, 7.0),
        "spine": (-2.0, 0.0, 6.0),
        "chest": (-3.0, 0.0, 6.0),
        "u_chest": (-3.0, 0.0, 4.0),
        "neck": (2.0, 0.0, -6.0),
        "head": (-3.0, 0.0, -18.0),
        "l_sh": (0.0, -8.0, -12.0),
        "l_up": (26.0, -18.0, 16.0),
        "l_lo": 42.0,
        "l_hand": (12.0, 0.0, -8.0),
        "l_grip": 0.45,
        "r_sh": (0.0, 10.0, 4.0),
        "r_up": (-98.0, 5.0, -30.0),   # crisp ~12 deg arm rise + 18 deg elbow/wrist = ~28 deg muzzle flip!
        "r_lo": 18.0,
        "r_hand": (20.0, 0.0, 0.0),    # tight upward wrist snap
        "r_grip": 1.0,
    }
    # Slight downward settle overshoot before returning to guard
    recover = dict(aim)
    recover["hip_off"] = (0.015, 0.012, -0.048)
    recover["r_up"] = (-82.0, 4.0, -33.0)
    recover["r_lo"] = 14.0
    recover["r_hand"] = (-10.0, 0.0, 0.0)
    return guard, aim, aim_lock, recoil, recover


def build_shoot_revolver(render_video=True):
    arm_ob, meshes = ac.get_rig_and_meshes()
    joints = ac.load_joints()
    act = ac.begin_action(arm_ob, CLIP_NAME)

    guard, aim, aim_lock, recoil, recover = _key_dicts()
    segments = [
        (1, 9, guard, aim, "ease_out"),
        (9, 13, aim, aim_lock, "smooth"),
        (13, 16, aim_lock, recoil, "snap"),
        (16, 23, recoil, recover, "ease_out"),
        (23, 37, recover, guard, "smooth"),
    ]

    # Both feet stay planted flat on Z = 0 throughout the entire quickdraw & shot (0.0 cm slide!)
    l_ankle = (joints["LeftFoot"][0] + 0.025, joints["LeftFoot"][1] - 0.10, joints["LeftFoot"][2])
    r_ankle = (joints["RightFoot"][0] - 0.025, joints["RightFoot"][1] + 0.09, joints["RightFoot"][2])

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

        ac.set_world_rot(arm_ob, "LeftShoulder", d["l_sh"])
        ac.set_world_rot(arm_ob, "LeftUpperArm", d["l_up"])
        ac.set_local_rot(arm_ob, "LeftLowerArm", (d["l_lo"], 0.0, 0.0))
        ac.set_local_rot(arm_ob, "LeftHand", d["l_hand"])
        ac.pose_hand_grip(arm_ob, "Left", amount=d["l_grip"])

        ac.set_world_rot(arm_ob, "RightShoulder", d["r_sh"])
        ac.set_world_rot(arm_ob, "RightUpperArm", d["r_up"])
        ac.set_local_rot(arm_ob, "RightLowerArm", (d["r_lo"], 0.0, 0.0))
        ac.set_local_rot(arm_ob, "RightHand", d["r_hand"])
        ac.pose_hand_grip(arm_ob, "Right", amount=d["r_grip"], trigger_index=True)

        ac.solve_leg_ik(arm_ob, "Left", l_ankle, foot_yaw_deg=12.0, pole_yaw_deg=12.0)
        ac.solve_leg_ik(arm_ob, "Right", r_ankle, foot_yaw_deg=-14.0, pole_yaw_deg=-14.0)

        ac.clamp_joint_limits(arm_ob)
        ac.keyframe_all_bones(arm_ob, act, fr, interpolation="LINEAR")

    ac.finish_action(arm_ob, act)
    passed, metrics = ac.audit_clip(
        arm_ob, meshes, START_FRAME, END_FRAME, is_loop=True,
        planted_fn=lambda side, fr: True, treadmill_vy=0.0,
    )
    ac.render_frame_sheet(
        arm_ob, meshes, [1, 9, 13, 16, 23, 37],
        os.path.join(ac.REFS_DIR, "shoot_revolver_sheet.png"), passed=passed, ortho_scale=2.65,
    )
    if render_video:
        ac.render_clip_video(
            arm_ob, meshes, START_FRAME, END_FRAME,
            os.path.join(ac.REFS_DIR, "videos", "shoot_revolver.mp4"), passed=passed, repeats=2, ortho_scale=2.70,
        )
    ac.push_to_nla(arm_ob, act, START_FRAME, END_FRAME - 1)
    ac.reset_to_rest(arm_ob)
    return passed, metrics


if __name__ == "__main__" or "__file__" in dir():
    build_shoot_revolver()
