"""Model Y33-H4W — cast / skill activation clip (36 frames @ 24 fps = 1.50 s).

Frontier Tech / Overclock / Ansible Mend surge animation:
  f1..f10  Guard -> Charge (sink hips, draw gauntlets inward to chest core, clench fists)
  f10..f16 Charge -> Surge Release (chest expands upward, arms thrust wide-forward, fingers splay open!)
  f16..f23 Surge Hold (channeling energy pulse)
  f23..f37 Settle -> Guard (both boots IK-locked flat on Z = 0 throughout)
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim_common as ac

CLIP_NAME = "cast"
START_FRAME = 1
END_FRAME = 37  # f37 == f1 clean return to guard (NLA strip 1..36)


def _key_dicts():
    guard = {
        "hip_off": (0.0, 0.0, -0.040),
        "hips": (3.0, 0.0, -6.0),
        "spine": (3.0, 0.0, 2.0),
        "chest": (3.0, 0.0, 3.0),
        "u_chest": (2.0, 0.0, 2.0),
        "neck": (-2.0, 0.0, -1.0),
        "head": (-4.0, 0.0, -2.0),
        "l_sh": (0.0, -5.0, 4.0),
        "l_up": (-26.0, -6.0, 12.0),
        "l_lo": 50.0,
        "l_hand": (0.0, 6.0, -4.0),
        "l_grip": 0.72,
        "r_sh": (0.0, 5.0, -4.0),
        "r_up": (-20.0, 6.0, -10.0),
        "r_lo": 48.0,
        "r_hand": (0.0, -6.0, 4.0),
        "r_grip": 0.78,
    }
    # Charge-up: sink weight, draw both gauntlets tightly in to chest ports, head bows slightly
    charge = {
        "hip_off": (0.0, 0.015, -0.095),
        "hips": (8.0, 0.0, 0.0),
        "spine": (8.0, 0.0, 0.0),
        "chest": (10.0, 0.0, 0.0),
        "u_chest": (8.0, 0.0, 0.0),
        "neck": (6.0, 0.0, 0.0),
        "head": (10.0, 0.0, 0.0),
        "l_sh": (0.0, -6.0, -12.0),
        "l_up": (-36.0, 12.0, -26.0),
        "l_lo": 102.0,
        "l_hand": (0.0, 20.0, -12.0),
        "l_grip": 1.0,
        "r_sh": (0.0, 6.0, 12.0),
        "r_up": (-36.0, -12.0, 26.0),
        "r_lo": 102.0,
        "r_hand": (0.0, -20.0, 12.0),
        "r_grip": 1.0,
    }
    # Explosive Surge Release: rise upward, chest flares back, both arms thrust forward-wide with splayed fingers!
    surge = {
        "hip_off": (0.0, -0.025, -0.025),
        "hips": (-3.0, 0.0, 0.0),
        "spine": (-5.0, 0.0, 0.0),
        "chest": (-7.0, 0.0, 0.0),
        "u_chest": (-6.0, 0.0, 0.0),
        "neck": (-4.0, 0.0, 0.0),
        "head": (-12.0, 0.0, 0.0),
        "l_sh": (0.0, -14.0, 14.0),
        "l_up": (-76.0, -26.0, 24.0),
        "l_lo": 18.0,
        "l_hand": (24.0, 12.0, 0.0),
        "l_grip": 0.05,   # wide open mechanical hands channeling surge
        "r_sh": (0.0, 14.0, -14.0),
        "r_up": (-76.0, 26.0, -24.0),
        "r_lo": 18.0,
        "r_hand": (24.0, -12.0, 0.0),
        "r_grip": 0.05,
    }
    surge_hold = dict(surge)
    surge_hold["hip_off"] = (0.0, -0.020, -0.032)
    surge_hold["l_up"] = (-72.0, -30.0, 28.0)
    surge_hold["r_up"] = (-72.0, 30.0, -28.0)
    return guard, charge, surge, surge_hold


def build_cast(render_video=True):
    arm_ob, meshes = ac.get_rig_and_meshes()
    joints = ac.load_joints()
    act = ac.begin_action(arm_ob, CLIP_NAME)

    guard, charge, surge, surge_hold = _key_dicts()
    segments = [
        (1, 10, guard, charge, "smooth"),
        (10, 15, charge, surge, "snap"),
        (15, 23, surge, surge_hold, "ease_out"),
        (23, 37, surge_hold, guard, "smooth"),
    ]

    l_ankle = (joints["LeftFoot"][0] + 0.035, joints["LeftFoot"][1] - 0.05, joints["LeftFoot"][2])
    r_ankle = (joints["RightFoot"][0] - 0.035, joints["RightFoot"][1] + 0.05, joints["RightFoot"][2])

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
        ac.pose_hand_grip(arm_ob, "Right", amount=d["r_grip"])

        ac.solve_leg_ik(arm_ob, "Left", l_ankle, foot_yaw_deg=10.0, pole_yaw_deg=10.0)
        ac.solve_leg_ik(arm_ob, "Right", r_ankle, foot_yaw_deg=-10.0, pole_yaw_deg=-10.0)

        ac.clamp_joint_limits(arm_ob)
        ac.keyframe_all_bones(arm_ob, act, fr, interpolation="LINEAR")

    ac.finish_action(arm_ob, act)
    passed, metrics = ac.audit_clip(
        arm_ob, meshes, START_FRAME, END_FRAME, is_loop=True,
        planted_fn=lambda side, fr: True, treadmill_vy=0.0,
    )
    ac.render_frame_sheet(
        arm_ob, meshes, [1, 10, 15, 23, 30, 37],
        os.path.join(ac.REFS_DIR, "cast_sheet.png"), passed=passed, ortho_scale=2.70,
    )
    if render_video:
        ac.render_clip_video(
            arm_ob, meshes, START_FRAME, END_FRAME,
            os.path.join(ac.REFS_DIR, "videos", "cast.mp4"), passed=passed, repeats=2, ortho_scale=2.75,
        )
    ac.push_to_nla(arm_ob, act, START_FRAME, END_FRAME - 1)
    ac.reset_to_rest(arm_ob)
    return passed, metrics


if __name__ == "__main__" or "__file__" in dir():
    build_cast()
