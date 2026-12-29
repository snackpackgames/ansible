"""Shared pose table and clip builder for Signal Mystic's battle clips (24 fps).

A clip is a list of (frame, pose, ease) keys. A pose is READY with some entries changed, so a
clip file only states what moves. Angles are degrees, offsets metres. Negative X swings a
hanging limb forward; negative Z turns the torso to the character's right. Elbow is a plain
bend, 0 = straight.

Feet are placed by IK from their rest position. The coat's cloth bones are posed as front and
back lift angles (positive = away from the legs).
"""
import os
import sys

MYSTIC_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.append(os.path.join(os.path.dirname(MYSTIC_DIR), "yeehaw", "anims"))  # last: it has clips of the same names
import anim_common as ac  # noqa: E402

ac.configure(MYSTIC_DIR, "SM_Rig")
FOOT_YAW = 8.0  # toes out
VIDEO = False  # set by build_all.py --video

READY = {
    "hip": (0.0, 0.0, -0.035), "hips": (2.0, 0.0, -4.0),
    "spine": (2.0, 0.0, 1.0), "chest": (2.0, 0.0, 2.0), "upper": (1.0, 0.0, 1.0),
    "neck": (-1.0, 0.0, 0.0), "head": (-3.0, 0.0, 0.0),
    "l_shoulder": (0.0, 0.0, 0.0), "l_arm": (-14.0, -6.0, 6.0), "l_elbow": 26.0,
    "l_hand": (0.0, 0.0, 0.0), "l_grip": 0.40, "l_index": 0.40,
    "r_shoulder": (0.0, 0.0, 0.0), "r_arm": (-10.0, 6.0, -6.0), "r_elbow": 30.0,
    "r_hand": (0.0, 0.0, 0.0), "r_grip": 0.45, "r_index": 0.45,
    "coat_front": 3.0, "coat_back": 3.0,
    # ankle offset from rest, and foot pitch (positive = heel up)
    "l_foot": (0.02, -0.06, 0.0), "l_pitch": 0.0, "r_foot": (-0.02, 0.06, 0.0), "r_pitch": 0.0,
}
GUARD = dict(
    READY, hip=(0.0, 0.03, -0.075), hips=(6.0, 0.0, 0.0), spine=(4.0, 0.0, 0.0), chest=(4.0, 0.0, 0.0),
    neck=(4.0, 0.0, 0.0), head=(6.0, 0.0, 0.0), coat_front=8.0, coat_back=5.0,
    l_shoulder=(0.0, 0.0, -10.0), l_arm=(-62.0, 0.0, -24.0), l_elbow=88.0, l_grip=1.0, l_index=1.0,
    r_shoulder=(0.0, 0.0, 10.0), r_arm=(-52.0, 0.0, 24.0), r_elbow=88.0, r_grip=1.0, r_index=1.0,
)


def pose(base=READY, **changes):
    unknown = set(changes) - set(READY)
    if unknown:
        raise KeyError(f"unknown pose entries: {sorted(unknown)}")
    return dict(base, **changes)


def apply_pose(rig, d):
    ac.reset_to_rest(rig)
    ac.set_hips_world_offset(rig, d["hip"])
    for key, bone in (("hips", "Hips"), ("spine", "Spine"), ("chest", "Chest"), ("upper", "UpperChest"),
                      ("neck", "Neck"), ("head", "Head")):
        ac.set_world_rot(rig, bone, d[key])
    for s, side in (("l", "Left"), ("r", "Right")):
        ac.set_world_rot(rig, f"{side}Shoulder", d[f"{s}_shoulder"])
        ac.set_world_rot(rig, f"{side}UpperArm", d[f"{s}_arm"])
        ac.set_local_rot(rig, f"{side}LowerArm", (d[f"{s}_elbow"], 0.0, 0.0))
        ac.set_local_rot(rig, f"{side}Hand", d[f"{s}_hand"])
        ac.pose_hand_grip(rig, side, d[f"{s}_grip"])
        for seg, deg in (("Proximal", 65.0), ("Intermediate", 72.0), ("Distal", 48.0)):
            ac.set_local_rot(rig, f"{side}Index{seg}", (deg * d[f"{s}_index"], 0.0, 0.0))
        for face, sign in (("Front", -1.0), ("Back", 1.0)):
            lift = sign * d[f"coat_{face.lower()}"]
            ac.set_world_rot(rig, f"{side}Coat{face}Upper", (lift, 0.0, 0.0))
            ac.set_world_rot(rig, f"{side}Coat{face}Lower", (lift * 0.35, 0.0, 0.0))
        rest = rig.data.bones[f"{side}Foot"].head_local
        yaw = FOOT_YAW if side == "Left" else -FOOT_YAW
        ankle = [rest[i] + d[f"{s}_foot"][i] for i in range(3)]
        ac.solve_leg_ik(rig, side, ankle, foot_pitch_deg=d[f"{s}_pitch"], foot_yaw_deg=yaw,
                        pole_yaw_deg=yaw)
    ac.clamp_joint_limits(rig)


def build_clip(name, keys, loop=False, sheet=None, planted=None, wobble=None):
    """Bake a clip on every frame, audit it, render refs/<name>_sheet.png, store it as an NLA
    strip. `loop` clips must end on their first pose; the last frame is then dropped from the
    strip. `planted(frame)` says when the feet must not move (default: always). `wobble(frame,
    pose)` adds small procedural motion. Returns True when the audit passes."""
    rig, meshes = ac.get_rig_and_meshes()
    act = ac.begin_action(rig, name)
    first, last = keys[0][0], keys[-1][0]
    segments = [(a[0], b[0], a[1], b[1], b[2]) for a, b in zip(keys, keys[1:])]
    for frame in range(first, last + 1):
        d, _, _ = ac.eval_segments(frame, segments)
        apply_pose(rig, wobble(frame, d) if wobble else d)
        ac.keyframe_all_bones(rig, act, frame, interpolation="LINEAR")
    ac.finish_action(rig, act)
    ok, _ = ac.audit_clip(rig, meshes, first, last, is_loop=loop,
                          planted_fn=(lambda _side, f: planted(f)) if planted else None)
    ac.render_frame_sheet(rig, meshes, sheet or [k[0] for k in keys],
                          os.path.join(ac.REFS_DIR, f"{name}_sheet.png"), passed=ok, ortho_scale=2.70)
    if VIDEO:
        ac.render_clip_video(rig, meshes, first, last + 1, os.path.join(ac.REFS_DIR, "videos", f"{name}.mp4"),
                             passed=ok, ortho_scale=2.75)
    ac.push_to_nla(rig, act, first, last - 1 if loop else last)
    rig.animation_data.action = None
    ac.reset_to_rest(rig)
    return ok
