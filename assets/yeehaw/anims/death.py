"""Model Y33-H4W — death collapse clip (42 frames @ 24 fps = 1.75 s one-shot, holds collapsed).

Heavy industrial mech power-down & collapse on combatant_defeated:
  f1..f7   Guard -> Fatal Shock (stagger back, knees buckle, arms splay open)
  f7..f18  Buckle to Knees (drops heavily onto knees, torso pitches forward)
  f18..f32 Heavy Collapse (topples onto chest/side on the dust floor, gauntlets & head slump)
  f32..f42 Power-down Settle (subtle final settle, holds motionless on Z >= 0 with zero floor clip!)
"""
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim_common as ac

CLIP_NAME = "death"
START_FRAME = 1
END_FRAME = 42  # one-shot (does NOT loop back to guard)


def _min_mesh_z(meshes):
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    mz = 999.0
    for ob in meshes:
        ev = ob.evaluated_get(dg)
        me = ev.to_mesh()
        if len(me.vertices):
            fz = min((ob.matrix_world @ v.co).z for v in me.vertices)
            if fz < mz:
                mz = fz
        ev.to_mesh_clear()
    return mz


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
        "l_grip": 0.75,
        "r_sh": (0.0, 5.0, -4.0),
        "r_up": (-20.0, 6.0, -10.0),
        "r_lo": 48.0,
        "r_grip": 0.80,
        # Direct leg angles for collapse (no IK once legs buckle to floor)
        "l_ul": (-18.0, -2.0, 6.0),
        "l_ll": -32.0,
        "l_ft": (12.0, 0.0, 6.0),
        "l_to": 0.0,
        "r_ul": (-12.0, 2.0, -6.0),
        "r_ll": -28.0,
        "r_ft": (10.0, 0.0, -6.0),
        "r_to": 0.0,
    }
    shock = {
        "hip_off": (0.015, 0.068, -0.088),
        "hips": (-4.0, -3.0, -12.0),
        "spine": (-6.0, -2.0, -5.0),
        "chest": (-7.0, -2.0, -6.0),
        "u_chest": (-6.0, 0.0, -5.0),
        "neck": (-6.0, 0.0, 5.0),
        "head": (-14.0, 6.0, 14.0),
        "l_sh": (0.0, -10.0, -10.0),
        "l_up": (-14.0, -30.0, 18.0),
        "l_lo": 32.0,
        "l_grip": 0.20,
        "r_sh": (0.0, 12.0, -8.0),
        "r_up": (10.0, 32.0, -18.0),
        "r_lo": 30.0,
        "r_grip": 0.20,
        "l_ul": (-26.0, -4.0, 8.0),
        "l_ll": -48.0,
        "l_ft": (18.0, 0.0, 8.0),
        "l_to": 14.0,
        "r_ul": (-22.0, 4.0, -8.0),
        "r_ll": -44.0,
        "r_ft": (16.0, 0.0, -8.0),
        "r_to": 14.0,
    }
    # Drops heavily onto both knees, torso pitching forward, arms going limp
    knees = {
        "hip_off": (0.020, 0.050, -0.505),
        "hips": (28.0, -6.0, -8.0),
        "spine": (12.0, -2.0, -3.0),
        "chest": (14.0, -2.0, -3.0),
        "u_chest": (12.0, 0.0, -2.0),
        "neck": (10.0, 0.0, 4.0),
        "head": (18.0, -8.0, 14.0),
        "l_sh": (0.0, 6.0, -4.0),
        "l_up": (-36.0, -22.0, 12.0),
        "l_lo": 24.0,
        "l_grip": 0.15,
        "r_sh": (0.0, -6.0, 4.0),
        "r_up": (-32.0, 24.0, -12.0),
        "r_lo": 26.0,
        "r_grip": 0.15,
        "l_ul": (-24.0, -6.0, 8.0),
        "l_ll": -118.0,
        "l_ft": (40.0, 0.0, 6.0),
        "l_to": 28.0,
        "r_ul": (-18.0, 6.0, -8.0),
        "r_ll": -114.0,
        "r_ft": (38.0, 0.0, -6.0),
        "r_to": 28.0,
    }
    # Heavy FORWARD collapse from the knees — chest, gauntlets, knees & boots ALL rest FLAT on Z = 0!
    collapsed = {
        "hip_off": (0.015, -0.260, -0.920),
        "hips": (89.0, 0.0, -8.0),
        "spine": (2.0, 0.0, -2.0),
        "chest": (2.0, 0.0, -2.0),
        "u_chest": (1.0, 0.0, -2.0),
        "neck": (-2.0, 0.0, 8.0),
        "head": (-6.0, 8.0, 58.0),     # helmet rests sideways on cheek, bull horns clear floor cleanly
        "l_sh": (0.0, -6.0, 0.0),
        "l_up": (6.0, -48.0, 6.0),     # left arm sprawled FLAT sideways/back along the ground!
        "l_lo": 10.0,
        "l_grip": 0.15,
        "r_sh": (0.0, 6.0, 0.0),
        "r_up": (6.0, 44.0, -6.0),     # right arm sprawled FLAT sideways/back along the ground!
        "r_lo": 12.0,
        "r_grip": 0.15,
        # Legs trail flat along the dust floor behind the hips
        "l_ul": (4.0, -6.0, 4.0),
        "l_ll": -8.0,
        "l_ft": (46.0, 0.0, 6.0),
        "l_to": 0.0,
        "r_ul": (3.0, 6.0, -4.0),
        "r_ll": -6.0,
        "r_ft": (48.0, 0.0, -6.0),
        "r_to": 0.0,
    }
    settled = dict(collapsed)
    settled["hip_off"] = (0.018, -0.275, -0.925)
    settled["head"] = (-8.0, 10.0, 62.0)
    settled["l_up"] = (8.0, -52.0, 8.0)
    settled["r_up"] = (8.0, 48.0, -8.0)
    return guard, shock, knees, collapsed, settled


def build_death(render_video=True):
    arm_ob, meshes = ac.get_rig_and_meshes()
    joints = ac.load_joints()
    act = ac.begin_action(arm_ob, CLIP_NAME)

    guard, shock, knees, collapsed, settled = _key_dicts()
    segments = [
        (1, 7, guard, shock, "snap"),
        (7, 17, shock, knees, "ease_in"),
        (17, 32, knees, collapsed, "ease_in"),
        (32, 42, collapsed, settled, "ease_out"),
    ]

    l_ankle = (joints["LeftFoot"][0] + 0.025, joints["LeftFoot"][1] - 0.05, joints["LeftFoot"][2])
    r_ankle = (joints["RightFoot"][0] - 0.025, joints["RightFoot"][1] + 0.05, joints["RightFoot"][2])

    for fr in range(START_FRAME, END_FRAME + 1):
        d, seg_i, _ = ac.eval_segments(fr, segments)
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

        if fr <= 7:
            # Keep boots locked flat during initial hit-shock stagger
            ac.solve_leg_ik(arm_ob, "Left", l_ankle, foot_yaw_deg=6.0, pole_yaw_deg=6.0)
            ac.solve_leg_ik(arm_ob, "Right", r_ankle, foot_yaw_deg=-6.0, pole_yaw_deg=-6.0)
        else:
            ac.set_world_rot(arm_ob, "LeftUpperLeg", d["l_ul"])
            ac.set_local_rot(arm_ob, "LeftLowerLeg", (d["l_ll"], 0.0, 0.0))
            ac.set_world_rot(arm_ob, "LeftFoot", d["l_ft"])
            ac.set_local_rot(arm_ob, "LeftToes", (d["l_to"], 0.0, 0.0))

            ac.set_world_rot(arm_ob, "RightUpperLeg", d["r_ul"])
            ac.set_local_rot(arm_ob, "RightLowerLeg", (d["r_ll"], 0.0, 0.0))
            ac.set_world_rot(arm_ob, "RightFoot", d["r_ft"])
            ac.set_local_rot(arm_ob, "RightToes", (d["r_to"], 0.0, 0.0))

        ac.clamp_joint_limits(arm_ob)

        # Ground-plane collision clamp: ensure zero vertices dip below Z = 0.000 m on any frame
        mz = _min_mesh_z(meshes)
        if mz < 0.001:
            hip_cur = list(d["hip_off"])
            hip_cur[2] += (0.002 - mz)
            ac.set_hips_world_offset(arm_ob, hip_cur)

        ac.keyframe_all_bones(arm_ob, act, fr, interpolation="LINEAR")

    ac.finish_action(arm_ob, act)
    passed, metrics = ac.audit_clip(
        arm_ob, meshes, START_FRAME, END_FRAME, is_loop=False,
        planted_fn=lambda side, fr: (1 <= fr <= 7), treadmill_vy=0.0,
    )
    ac.render_frame_sheet(
        arm_ob, meshes, [1, 7, 17, 25, 32, 42],
        os.path.join(ac.REFS_DIR, "death_sheet.png"), passed=passed, ortho_scale=2.85,
    )
    if render_video:
        ac.render_clip_video(
            arm_ob, meshes, START_FRAME, END_FRAME,
            os.path.join(ac.REFS_DIR, "videos", "death.mp4"), passed=passed, repeats=2, ortho_scale=2.90,
        )
    ac.push_to_nla(arm_ob, act, START_FRAME, END_FRAME)
    ac.reset_to_rest(arm_ob)
    return passed, metrics


if __name__ == "__main__" or "__file__" in dir():
    build_death()
