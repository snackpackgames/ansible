"""Model Y33-H4W — victory celebration loop (48 frames @ 24 fps = 2.00 s).

Heroic frontier-mech victory stance for the 'victory_orbit' camera cue:
  - Right heavy gauntlet raised high in a triumphant fist-pump rhythm
  - Left hand planted proudly on left hip/belt
  - Chest puffed proud, confident slow head nod & canyon scan
  - Both boots planted wide & IK-locked flat on Z = 0, seamless 0.00000 loop
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim_common as ac

CLIP_NAME = "victory"
START_FRAME = 1
END_FRAME = 49  # f49 == f1 seamless 48-frame loop (NLA strip 1..48)


def build_victory(render_video=True):
    arm_ob, meshes = ac.get_rig_and_meshes()
    joints = ac.load_joints()
    act = ac.begin_action(arm_ob, CLIP_NAME)

    # Proud wide frontier stance
    l_ankle = (joints["LeftFoot"][0] + 0.045, joints["LeftFoot"][1] - 0.04, joints["LeftFoot"][2])
    r_ankle = (joints["RightFoot"][0] - 0.045, joints["RightFoot"][1] + 0.04, joints["RightFoot"][2])

    for fr in range(START_FRAME, END_FRAME + 1):
        phase = 2.0 * math.pi * (fr - START_FRAME) / (END_FRAME - START_FRAME)
        pump = math.sin(2.0 * phase)          # 2 celebratory fist pumps per 2-second loop!
        sway = math.sin(phase)

        ac.reset_to_rest(arm_ob)

        # Tall proud posture with rhythmic bounce
        ac.set_hips_world_offset(arm_ob, (0.015 * sway, -0.010, -0.032 + 0.014 * pump))
        ac.set_world_rot(arm_ob, "Hips", (-2.0, -3.0 + 1.5 * sway, 8.0))
        ac.set_world_rot(arm_ob, "Spine", (-2.0 - 1.0 * pump, 1.5, -2.0))
        ac.set_world_rot(arm_ob, "Chest", (-3.0 - 1.5 * pump, 2.0, -3.0))
        ac.set_world_rot(arm_ob, "UpperChest", (-2.0 - 1.0 * pump, 1.5, -2.0))
        # Confident head tilt & proud scan
        ac.set_world_rot(arm_ob, "Neck", (2.0, 0.0, 2.0))
        ac.set_world_rot(arm_ob, "Head", (-4.0 + 3.0 * pump, 0.0, 10.0 * sway))

        # Left arm planted proudly on left hip (akimbo cowboy hero!)
        ac.set_world_rot(arm_ob, "LeftShoulder", (0.0, -6.0, 4.0))
        ac.set_world_rot(arm_ob, "LeftUpperArm", (10.0, -34.0, -14.0))
        ac.set_local_rot(arm_ob, "LeftLowerArm", (86.0, 0.0, 0.0))
        ac.set_local_rot(arm_ob, "LeftHand", (0.0, 10.0, -14.0))
        ac.pose_hand_grip(arm_ob, "Left", amount=0.90)

        # Right heavy gauntlet raised high in triumphant skyward fist-pump!
        ac.set_world_rot(arm_ob, "RightShoulder", (0.0, 18.0 + 3.0 * pump, -6.0))
        ac.set_world_rot(arm_ob, "RightUpperArm", (-128.0 - 10.0 * pump, 26.0, -12.0))
        ac.set_local_rot(arm_ob, "RightLowerArm", (26.0 - 12.0 * pump, 0.0, 0.0))
        ac.set_local_rot(arm_ob, "RightHand", (8.0, 0.0, 0.0))
        ac.pose_hand_grip(arm_ob, "Right", amount=1.0)

        ac.solve_leg_ik(arm_ob, "Left", l_ankle, foot_yaw_deg=12.0, pole_yaw_deg=12.0)
        ac.solve_leg_ik(arm_ob, "Right", r_ankle, foot_yaw_deg=-12.0, pole_yaw_deg=-12.0)

        ac.clamp_joint_limits(arm_ob)
        ac.keyframe_all_bones(arm_ob, act, fr, interpolation="LINEAR")

    ac.finish_action(arm_ob, act)
    passed, metrics = ac.audit_clip(
        arm_ob, meshes, START_FRAME, END_FRAME, is_loop=True,
        planted_fn=lambda side, fr: True, treadmill_vy=0.0,
    )
    ac.render_frame_sheet(
        arm_ob, meshes, [1, 13, 25, 37, 49],
        os.path.join(ac.REFS_DIR, "victory_sheet.png"), passed=passed, ortho_scale=2.95,
    )
    if render_video:
        ac.render_clip_video(
            arm_ob, meshes, START_FRAME, END_FRAME,
            os.path.join(ac.REFS_DIR, "videos", "victory.mp4"), passed=passed, repeats=2, ortho_scale=3.00,
        )
    ac.push_to_nla(arm_ob, act, START_FRAME, END_FRAME - 1)
    ac.reset_to_rest(arm_ob)
    return passed, metrics


if __name__ == "__main__" or "__file__" in dir():
    build_victory()
