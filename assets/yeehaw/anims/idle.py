"""Model Y33-H4W — Battle Ready Idle loop (48 frames @ 24 fps = 2.0 s).

Weighty frontier-mech stance with IK-locked feet (0 cm slide, Z >= 0), steady breathing bob,
subtle forearm/shoulder counter-lag, gentle head scan, and relaxed mechanical fist grip.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim_common as ac

CLIP_NAME = "idle"
START_FRAME = 1
END_FRAME = 49  # frame 49 == frame 1 for seamless 48-frame loop (NLA strip 1..48)


def build_idle():
    arm_ob, meshes = ac.get_rig_and_meshes()
    joints = ac.load_joints()
    act = ac.begin_action(arm_ob, CLIP_NAME)

    # Planted stance ankle targets (slightly wider heroic frontier footing, dead flat on Z = 0)
    l_ankle = (joints["LeftFoot"][0] + 0.018, joints["LeftFoot"][1] - 0.035, joints["LeftFoot"][2])
    r_ankle = (joints["RightFoot"][0] - 0.018, joints["RightFoot"][1] + 0.035, joints["RightFoot"][2])

    for fr in range(START_FRAME, END_FRAME + 1):
        phase = 2.0 * math.pi * (fr - START_FRAME) / (END_FRAME - START_FRAME)
        breath = math.sin(phase)                 # primary breathing cycle
        lag = math.sin(phase - 0.55)             # secondary forearm/shoulder lag
        scan = math.sin(phase * 1.0 - 0.3)       # slow vigilant head scan

        ac.reset_to_rest(arm_ob)

        # Lowered combat center of gravity + subtle breathing bob & weight shift
        hip_dx = 0.008 * math.sin(phase)
        hip_dy = -0.006 * math.cos(phase)
        hip_dz = -0.034 + 0.014 * breath
        ac.set_hips_world_offset(arm_ob, (hip_dx, hip_dy, hip_dz))
        ac.set_world_rot(arm_ob, "Hips", (2.0 + 1.0 * breath, 0.0, -5.0))

        # Torso squared toward target with steady mechanical breathing expansion
        ac.set_world_rot(arm_ob, "Spine", (3.0 - 1.4 * breath, 0.0, 2.5))
        ac.set_world_rot(arm_ob, "Chest", (2.5 - 1.6 * breath, 0.0, 3.0))
        ac.set_world_rot(arm_ob, "UpperChest", (1.5 - 1.2 * breath, 0.0, 2.5))

        # Head counter-stabilized forward with vigilant slow scan
        ac.set_world_rot(arm_ob, "Neck", (-2.0 + 1.0 * breath, 0.0, -1.5))
        ac.set_world_rot(arm_ob, "Head", (-3.5 + 1.5 * breath, 0.0, -3.0 + 7.5 * scan))

        # Frontier brawler guard arms (heavy gauntlets raised slightly, counter-lagging breath)
        ac.set_world_rot(arm_ob, "LeftShoulder", (0.0, -4.0 - 2.0 * lag, 2.0))
        ac.set_world_rot(arm_ob, "LeftUpperArm", (-24.0 - 2.5 * lag, -6.0, 12.0))
        ac.set_local_rot(arm_ob, "LeftLowerArm", (46.0 + 3.5 * lag, 0.0, 0.0))
        ac.set_local_rot(arm_ob, "LeftHand", (0.0, 8.0, -6.0))
        ac.pose_hand_grip(arm_ob, "Left", amount=0.68 + 0.04 * lag)

        ac.set_world_rot(arm_ob, "RightShoulder", (0.0, 4.0 + 2.0 * lag, -2.0))
        ac.set_world_rot(arm_ob, "RightUpperArm", (-18.0 - 2.0 * lag, 8.0, -10.0))
        ac.set_local_rot(arm_ob, "RightLowerArm", (40.0 + 3.0 * lag, 0.0, 0.0))
        ac.set_local_rot(arm_ob, "RightHand", (0.0, -8.0, 6.0))
        ac.pose_hand_grip(arm_ob, "Right", amount=0.72 + 0.04 * lag)

        # Lock both feet flat on Z = 0 with exact 2-bone IK
        ac.solve_leg_ik(arm_ob, "Left", l_ankle, foot_pitch_deg=0.0, foot_yaw_deg=6.0, pole_yaw_deg=6.0)
        ac.solve_leg_ik(arm_ob, "Right", r_ankle, foot_pitch_deg=0.0, foot_yaw_deg=-6.0, pole_yaw_deg=-6.0)

        ac.clamp_joint_limits(arm_ob)
        ac.keyframe_all_bones(arm_ob, act, fr, interpolation="LINEAR")

    ac.finish_action(arm_ob, act)
    passed, metrics = ac.audit_clip(
        arm_ob, meshes, START_FRAME, END_FRAME, is_loop=True,
        planted_fn=lambda side, fr: True, treadmill_vy=0.0,
    )
    ac.render_frame_sheet(
        arm_ob, meshes, [1, 13, 25, 37, 49],
        os.path.join(ac.REFS_DIR, "idle_sheet.png"), passed=passed,
    )
    ac.render_clip_video(
        arm_ob, meshes, START_FRAME, END_FRAME,
        os.path.join(ac.REFS_DIR, "videos", "idle.mp4"), passed=passed, repeats=2, ortho_scale=2.60,
    )
    ac.push_to_nla(arm_ob, act, START_FRAME, END_FRAME - 1)
    ac.reset_to_rest(arm_ob)
    return passed, metrics


if __name__ == "__main__" or "__file__" in dir():
    build_idle()
