"""Model Y33-H4W — guard defensive loop (36 frames @ 24 fps = 1.50 s).

Deep hunkered vanguard brace for the 'guard' status / holo-shield dome:
  - Wide rooted knees & lowered hips (-10 cm), both boots IK-locked flat on Z = 0
  - Massive orange forearm gauntlets raised vertically in front of chest/visor like twin shields
  - Subtle tense breathing thrum (exact 0.00000 loop delta)
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim_common as ac

CLIP_NAME = "guard"
START_FRAME = 1
END_FRAME = 37  # f37 == f1 seamless 36-frame loop (NLA strip 1..36)


def build_guard(render_video=True):
    arm_ob, meshes = ac.get_rig_and_meshes()
    joints = ac.load_joints()
    act = ac.begin_action(arm_ob, CLIP_NAME)

    # Wide, deeply planted defensive footing
    l_ankle = (joints["LeftFoot"][0] + 0.055, joints["LeftFoot"][1] - 0.13, joints["LeftFoot"][2])
    r_ankle = (joints["RightFoot"][0] - 0.055, joints["RightFoot"][1] + 0.12, joints["RightFoot"][2])

    for fr in range(START_FRAME, END_FRAME + 1):
        phase = 2.0 * math.pi * (fr - START_FRAME) / (END_FRAME - START_FRAME)
        thrum = math.sin(phase)

        ac.reset_to_rest(arm_ob)

        # Low rooted hunkered center of gravity
        ac.set_hips_world_offset(arm_ob, (0.0, 0.012, -0.105 + 0.008 * thrum))
        ac.set_world_rot(arm_ob, "Hips", (8.0 + 0.8 * thrum, 0.0, -8.0))
        ac.set_world_rot(arm_ob, "Spine", (7.0 - 0.8 * thrum, 0.0, 3.0))
        ac.set_world_rot(arm_ob, "Chest", (8.0 - 1.0 * thrum, 0.0, 4.0))
        ac.set_world_rot(arm_ob, "UpperChest", (6.0 - 0.8 * thrum, 0.0, 2.0))
        # Head tucked low behind gauntlets, glaring straight forward
        ac.set_world_rot(arm_ob, "Neck", (-6.0, 0.0, -1.0))
        ac.set_world_rot(arm_ob, "Head", (-12.0 + 1.0 * thrum, 0.0, 0.0))

        # Both massive gauntlets raised inward in front of chest/chin like twin ballistic shields!
        ac.set_world_rot(arm_ob, "LeftShoulder", (0.0, -10.0 - 1.5 * thrum, -14.0))
        ac.set_world_rot(arm_ob, "LeftUpperArm", (-56.0 - 1.5 * thrum, 12.0, -28.0))
        ac.set_local_rot(arm_ob, "LeftLowerArm", (98.0 + 2.0 * thrum, 0.0, 0.0))
        ac.set_local_rot(arm_ob, "LeftHand", (0.0, 14.0, -10.0))
        ac.pose_hand_grip(arm_ob, "Left", amount=1.0)

        ac.set_world_rot(arm_ob, "RightShoulder", (0.0, 10.0 + 1.5 * thrum, 14.0))
        ac.set_world_rot(arm_ob, "RightUpperArm", (-52.0 - 1.5 * thrum, -12.0, 28.0))
        ac.set_local_rot(arm_ob, "RightLowerArm", (96.0 + 2.0 * thrum, 0.0, 0.0))
        ac.set_local_rot(arm_ob, "RightHand", (0.0, -14.0, 10.0))
        ac.pose_hand_grip(arm_ob, "Right", amount=1.0)

        ac.solve_leg_ik(arm_ob, "Left", l_ankle, foot_yaw_deg=14.0, pole_yaw_deg=14.0)
        ac.solve_leg_ik(arm_ob, "Right", r_ankle, foot_yaw_deg=-16.0, pole_yaw_deg=-16.0)

        ac.clamp_joint_limits(arm_ob)
        ac.keyframe_all_bones(arm_ob, act, fr, interpolation="LINEAR")

    ac.finish_action(arm_ob, act)
    passed, metrics = ac.audit_clip(
        arm_ob, meshes, START_FRAME, END_FRAME, is_loop=True,
        planted_fn=lambda side, fr: True, treadmill_vy=0.0,
    )
    ac.render_frame_sheet(
        arm_ob, meshes, [1, 10, 19, 28, 37],
        os.path.join(ac.REFS_DIR, "guard_sheet.png"), passed=passed, ortho_scale=2.60,
    )
    if render_video:
        ac.render_clip_video(
            arm_ob, meshes, START_FRAME, END_FRAME,
            os.path.join(ac.REFS_DIR, "videos", "guard.mp4"), passed=passed, repeats=2, ortho_scale=2.65,
        )
    ac.push_to_nla(arm_ob, act, START_FRAME, END_FRAME - 1)
    ac.reset_to_rest(arm_ob)
    return passed, metrics


if __name__ == "__main__" or "__file__" in dir():
    build_guard()
