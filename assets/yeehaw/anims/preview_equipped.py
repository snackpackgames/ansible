"""Mount plasma_revolver and coach_shotgun onto YH_Rig's Socket_RightHand in memory
(never modifying model_y33_h4w.blend's character mesh), measure hand-to-forend alignment,
and render equipped frame sheets + 3/4 + Side motion MP4s!

Run headless:
  blender -b assets/yeehaw/model_y33_h4w.blend --python assets/yeehaw/anims/preview_equipped.py
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import anim_common as ac

WEAPONS_DIR = os.path.join(os.path.dirname(ac.CHAR_DIR), "weapons")


def _append_weapon(blend_name, mesh_name, forend_name=None):
    blend_path = os.path.join(WEAPONS_DIR, blend_name)
    wanted = {mesh_name, "Muzzle"}
    if forend_name:
        wanted.add(forend_name)
    with bpy.data.libraries.load(blend_path, link=False) as (data_from, data_to):
        data_to.objects = [n for n in data_from.objects if n in wanted]
    col = bpy.data.collections.get("Model")
    mesh_ob = None
    forend_ob = None
    muzzle_ob = None
    for ob in data_to.objects:
        if ob is None:
            continue
        col.objects.link(ob)
        if ob.name.startswith(mesh_name) and (not forend_name or not ob.name.startswith(forend_name)):
            mesh_ob = ob
        elif forend_name and ob.name.startswith(forend_name):
            forend_ob = ob
        elif ob.name.startswith("Muzzle"):
            muzzle_ob = ob
    if muzzle_ob and mesh_ob:
        muzzle_ob.parent = mesh_ob
    if forend_ob and mesh_ob:
        forend_ob.parent = mesh_ob
        forend_ob.matrix_parent_inverse = Matrix.Identity(4)
    return mesh_ob, forend_ob, muzzle_ob


def sync_pump_forend(arm_ob, wp, forend_ob, rest_y=-0.365, slide_back=0.080, tube_z=0.052):
    """Mirror of Godot DrifterEquipment.sync_pump_forend():
    Projects Socket_LeftHand onto the shotgun's local Y rail; when the left hand is gripping
    the forend (perpendicular distance < 14 cm), slides forend_ob cleanly along [rest_y, rest_y + slide_back].
    """
    if forend_ob is None:
        return
    lhand_w = arm_ob.matrix_world @ arm_ob.pose.bones["Socket_LeftHand"].head
    lh_loc = wp.matrix_world.inverted() @ lhand_w
    perp = math.hypot(lh_loc.x, lh_loc.z - tube_z)
    if perp < 0.14:
        forend_ob.location.y = max(rest_y, min(rest_y + slide_back, lh_loc.y))
    else:
        forend_ob.location.y = rest_y


def mount_on_socket(arm_ob, weapon_ob, socket_name="Socket_RightHand", extra_rot_deg=(0.0, 0.0, 0.0)):
    """Parent weapon_ob to Socket_RightHand with exact grip-to-forearm alignment:
    At rest pose (arm hanging down -Z), weapon barrel (-Y) points -Z along forearm,
    top (+Z) points -Y (thumb side), so raising arm 90 deg forward aims barrel straight -Y!
    Uses ac.WEAPON_MOUNT_LOCAL directly so it is 100% independent of current animation frame.
    """
    pb = arm_ob.pose.bones[socket_name]
    extra_m = Euler([math.radians(a) for a in extra_rot_deg], "XYZ").to_matrix().to_4x4()
    rel_head = ac.WEAPON_MOUNT_LOCAL @ extra_m

    weapon_ob.parent = arm_ob
    weapon_ob.parent_type = "BONE"
    weapon_ob.parent_bone = socket_name
    # Blender BONE parent places child origin at bone TAIL; offset by -bone.length along bone +Y!
    bone_tail_local = Matrix.Translation((0.0, pb.bone.length, 0.0))
    weapon_ob.matrix_parent_inverse = Matrix.Identity(4)
    weapon_ob.matrix_basis = bone_tail_local.inverted() @ rel_head
    bpy.context.view_layer.update()

    loc = rel_head.to_translation()
    eul = [round(math.degrees(a), 2) for a in rel_head.to_euler("XYZ")]
    print(f"MOUNT [{weapon_ob.name} -> {socket_name}]: bone_local_pos={tuple(round(c,4) for c in loc)} bone_local_euler_deg={tuple(eul)}")


def run(render_video=True):
    arm_ob, base_meshes = ac.get_rig_and_meshes()
    ad = arm_ob.animation_data
    for tr in ad.nla_tracks:
        tr.mute = True

    for clip, blend_file, mesh_name, forend_name, frames, out_tag, scale in (
        ("shoot_revolver", "plasma_revolver.blend", "WP_PlasmaRevolver", None, [1, 9, 13, 16, 23, 37], "revolver_equipped", 2.75),
        ("shoot_shotgun", "coach_shotgun.blend", "WP_CoachShotgun", "WP_CoachShotgun_Forend", [1, 11, 19, 24, 27, 31, 45], "shotgun_equipped", 2.85),
    ):
        wp, fob, mz = _append_weapon(blend_file, mesh_name, forend_name)
        mount_on_socket(arm_ob, wp, "Socket_RightHand")
        meshes = base_meshes + [wp] + ([fob] if fob else [])

        act = bpy.data.actions[clip]
        ad.action = act
        f0, f1 = int(round(act.frame_range[0])), int(round(act.frame_range[1]))

        pre_fn = (lambda _fr, _a=arm_ob, _w=wp, _f=fob: sync_pump_forend(_a, _w, _f)) if fob else None

        # Probe muzzle direction, live sliding forend_y, and left-hand-to-forend distance
        print(f"=== EQUIPPED PROBE [{clip}] ===")
        for fr in frames[:-1]:
            bpy.context.scene.frame_set(fr)
            bpy.context.view_layer.update()
            if pre_fn:
                pre_fn(fr)
                bpy.context.view_layer.update()
            w_fwd = (wp.matrix_world.to_3x3() @ Vector((0, -1, 0))).normalized()
            w_up = (wp.matrix_world.to_3x3() @ Vector((0, 0, 1))).normalized()
            if clip == "shoot_shotgun" and fob is not None:
                forend_w = fob.matrix_world.translation
                lhand_w = arm_ob.matrix_world @ arm_ob.pose.bones["Socket_LeftHand"].head
                err = (lhand_w - forend_w)
                print(
                    f"  f{fr:2d}: barrel={tuple(round(c,2) for c in w_fwd)} up={tuple(round(c,2) for c in w_up)} "
                    f"| forend_y={fob.location.y:.3f}m | L_hand_to_forend={err.length*100:.1f} cm"
                )
            else:
                print(f"  f{fr:2d}: barrel={tuple(round(c,2) for c in w_fwd)} up={tuple(round(c,2) for c in w_up)}")

        ac.render_frame_sheet(
            arm_ob, meshes, frames,
            os.path.join(ac.REFS_DIR, f"{out_tag}_sheet.png"), passed=True, ortho_scale=scale,
            pre_frame_fn=pre_fn,
        )
        if render_video:
            ac.render_clip_video(
                arm_ob, meshes, f0, f1,
                os.path.join(ac.REFS_DIR, "videos", f"{out_tag}.mp4"), passed=True, repeats=2, ortho_scale=scale,
                pre_frame_fn=pre_fn,
            )

        # Clean up temporary weapon before next clip
        if mz:
            bpy.data.objects.remove(mz, do_unlink=True)
        if fob:
            bpy.data.objects.remove(fob, do_unlink=True)
        bpy.data.objects.remove(wp, do_unlink=True)


if __name__ == "__main__" or "__file__" in dir():
    run(render_video=("--video" in sys.argv))
