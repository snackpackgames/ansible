"""Model Y33-H4W — hit recoil clip (20 frames @ 24 fps = 0.83 s one-shot).

Sharp impact stagger triggered on damage_dealt / upkeep_status_tick:
  f1..f4   Guard -> Impact Snap (chest & head whip back, hips jolt back, arms flinch wide)
  f4..f9   Secondary Settle (weight catches heavily in boots)
  f9..f21  Recover -> Guard (both boots IK-locked flat on Z = 0, 0 cm slide)
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim_common as ac

CLIP_NAME = "hit"
START_FRAME = 1
END_FRAME = 21  # f21 == f1 clean recovery to guard (NLA strip 1..20)


def _key_dicts():
    guard = {
        "hip_off": (0.0, 0.0, -0.040),
        "hips": (3.0, 0.0, -8.0),
        "spine": (3.0, 0.0, 3.0),
        "chest": (3.0, 0.0, 4.0),
        "u_chest": (2.0, 0.0, 3.0),
        "neck": (-2.0, 0.0, -1.0),
        "head": (-4.0, 0.0, -2.0),
        "l_sh": (0.0, -5.0, 5.0),
        "l_up": (-28.0, -6.0, 14.0),
        "l_lo": 54.0,
        "l_grip": 0.78,
        "r_sh": (0.0, 5.0, -5.0),
        "r_up": (-22.0, 6.0, -12.0),
        "r_lo": 50.0,
        "r_grip": 0.82,
    }
    # Sharp 3-frame armored hit stagger: torso jolts back firmly (~22 deg total), gauntlets flare
    impact = {
        "hip_off": (-0.015, 0.068, -0.064),
        "hips": (-3.0, 3.0, -14.0),
        "spine": (-6.0, 2.0, -5.0),
        "chest": (-7.0, 2.0, -6.0),
        "u_chest": (-6.0, 0.0, -5.0),
        "neck": (-6.0, 0.0, 5.0),
        "head": (-12.0, 3.0, 14.0),
        "l_sh": (0.0, -10.0, -10.0),
        "l_up": (-12.0, -28.0, 20.0),
        "l_lo": 38.0,
        "l_grip": 0.30,
        "r_sh": (0.0, 12.0, -10.0),
        "r_up": (10.0, 30.0, -20.0),
        "r_lo": 42.0,
        "r_grip": 0.35,
    }
    # Secondary catch: weight drops forward slightly as mech regains footing
    catch = {
        "hip_off": (-0.008, 0.032, -0.062),
        "hips": (2.0, 1.0, -11.0),
        "spine": (6.0, 0.0, 0.0),
        "chest": (7.0, 0.0, 2.0),
        "u_chest": (5.0, 0.0, 2.0),
        "neck": (4.0, 0.0, -2.0),
        "head": (8.0, 0.0, -4.0),
        "l_sh": (0.0, -8.0, 2.0),
        "l_up": (-22.0, -14.0, 18.0),
        "l_lo": 62.0,
        "l_grip": 0.65,
        "r_sh": (0.0, 8.0, -4.0),
        "r_up": (-16.0, 14.0, -16.0),
        "r_lo": 58.0,
        "r_grip": 0.70,
    }
    return guard, impact, catch


def build_hit(render_video=True):
    arm_ob, meshes = ac.get_rig_and_meshes()
    joints = ac.load_joints()
    act = ac.begin_action(arm_ob, CLIP_NAME)

    guard, impact, catch = _key_dicts()
    segments = [
        (1, 4, guard, impact, "snap"),
        (4, 10, impact, catch, "ease_out"),
        (10, 21, catch, guard, "smooth"),
    ]

    l_ankle = (joints["LeftFoot"][0] + 0.025, joints["LeftFoot"][1] - 0.07, joints["LeftFoot"][2])
    r_ankle = (joints["RightFoot"][0] - 0.025, joints["RightFoot"][1] + 0.07, joints["RightFoot"][2])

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
        ac.pose_hand_grip(arm_ob, "Left", amount=d["l_grip"])

        ac.set_world_rot(arm_ob, "RightShoulder", d["r_sh"])
        ac.set_world_rot(arm_ob, "RightUpperArm", d["r_up"])
        ac.set_local_rot(arm_ob, "RightLowerArm", (d["r_lo"], 0.0, 0.0))
        ac.pose_hand_grip(arm_ob, "Right", amount=d["r_grip"])

        ac.solve_leg_ik(arm_ob, "Left", l_ankle, foot_yaw_deg=8.0, pole_yaw_deg=8.0)
        ac.solve_leg_ik(arm_ob, "Right", r_ankle, foot_yaw_deg=-10.0, pole_yaw_deg=-10.0)

        ac.clamp_joint_limits(arm_ob)
        ac.keyframe_all_bones(arm_ob, act, fr, interpolation="LINEAR")

    ac.finish_action(arm_ob, act)
    passed, metrics = ac.audit_clip(
        arm_ob, meshes, START_FRAME, END_FRAME, is_loop=True,
        planted_fn=lambda side, fr: True, treadmill_vy=0.0,
    )
    ac.render_frame_sheet(
        arm_ob, meshes, [1, 4, 7, 10, 15, 21],
        os.path.join(ac.REFS_DIR, "hit_sheet.png"), passed=passed, ortho_scale=2.65,
    )
    if render_video:
        ac.render_clip_video(
            arm_ob, meshes, START_FRAME, END_FRAME,
            os.path.join(ac.REFS_DIR, "videos", "hit.mp4"), passed=passed, repeats=3, ortho_scale=2.70,
        )
    ac.push_to_nla(arm_ob, act, START_FRAME, END_FRAME - 1)
    ac.reset_to_rest(arm_ob)
    return passed, metrics


if __name__ == "__main__" or "__file__" in dir():
    build_hit()
