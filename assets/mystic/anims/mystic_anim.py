"""Shared pose table and clip builder for Signal Mystic's battle clips (24 fps).

A clip is a list of (frame, pose, ease) keys. A pose is READY with some entries changed, so a
clip file only states what moves. Angles are degrees, offsets metres. Negative X swings a
hanging limb forward; negative Z turns the torso to the character's right. Elbow is a plain
bend, 0 = straight.

Feet are placed by IK from their rest position. The coat's cloth bones are posed as front and
back lift angles (positive = away from the legs).

The right hand always holds the sidearm: hold_weapon() wraps each finger around the handle, and
r_index only moves the index finger from lying along the frame (0) to the trigger (1). Clips are
audited with the gun mounted, so it counts for the ground, body-clash and frame-sheet checks.
"""
import importlib.util
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

MYSTIC_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.append(os.path.join(os.path.dirname(MYSTIC_DIR), "yeehaw", "anims"))  # last: it has clips of the same names
import anim_common as ac  # noqa: E402

WEAPONS_DIR = os.path.join(os.path.dirname(MYSTIC_DIR), "weapons")
WEAPON = "signal_revolver"
ac.configure(MYSTIC_DIR, "SM_Rig")
FOOT_YAW = 8.0  # toes out
VIDEO = False  # set by build_all.py --video

READY = {
    "hip": (0.0, 0.0, -0.035), "hips": (2.0, 0.0, -4.0),
    "spine": (2.0, 0.0, 1.0), "chest": (2.0, 0.0, 2.0), "upper": (1.0, 0.0, 1.0),
    "neck": (-1.0, 0.0, 0.0), "head": (-3.0, 0.0, 0.0),
    "l_shoulder": (0.0, 0.0, 0.0), "l_arm": (-14.0, -6.0, 6.0), "l_elbow": 26.0,
    "l_hand": (0.0, 0.0, 0.0), "l_grip": 0.40, "l_index": 0.40,
    "r_shoulder": (0.0, 0.0, 0.0), "r_arm": (-10.0, 6.0, -6.0), "r_elbow": 50.0,
    "r_hand": (0.0, 0.0, 0.0), "r_index": 0.0,
    "coat_front": 3.0, "coat_back": 3.0,
    # ankle offset from rest, and foot pitch (positive = heel up)
    "l_foot": (0.02, -0.06, 0.0), "l_pitch": 0.0, "r_foot": (-0.02, 0.06, 0.0), "r_pitch": 0.0,
}
GUARD = dict(
    READY, hip=(0.0, 0.03, -0.075), hips=(6.0, 0.0, 0.0), spine=(4.0, 0.0, 0.0), chest=(4.0, 0.0, 0.0),
    neck=(4.0, 0.0, 0.0), head=(6.0, 0.0, 0.0), coat_front=8.0, coat_back=5.0,
    l_shoulder=(0.0, 0.0, -10.0), l_arm=(-34.0, 0.0, -32.0), l_elbow=84.0, l_grip=1.0, l_index=1.0,
    r_arm=(4.0, 12.0, 0.0), r_elbow=84.0, r_index=1.0,
)


def pose(base=READY, **changes):
    unknown = set(changes) - set(READY)
    if unknown:
        raise KeyError(f"unknown pose entries: {sorted(unknown)}")
    return dict(base, **changes)


# --- the gun hand ------------------------------------------------------------------------

FINGER_R = 0.044                          # half a finger's thickness at its joints
FINGERS = ("Proximal", "Intermediate", "Distal")
INDEX_ALONG, INDEX_TRIGGER = (4.0, 3.0, 3.0), (18.0, 38.0, 42.0)
# where each thumb bone points in the rest pose (left hand): over the back of the frame, then
# forward along its inner side
THUMB_DIRS = {"Metacarpal": (-0.92, 0.10, -0.38), "Proximal": (-0.70, 0.10, -0.70), "Distal": (-0.10, 0.0, -1.0)}


def weapon_spec():
    """The weapon's own numbers, read from build_weapons.py without building anything."""
    spec = importlib.util.spec_from_file_location("build_weapons_spec", os.path.join(WEAPONS_DIR, "build_weapons.py"))
    mod = importlib.util.module_from_spec(spec)
    with open(spec.origin, encoding="utf-8") as f:
        src = f.read()
    mod.__file__ = spec.origin
    exec(compile(src[:src.index("# Material slot IDs")], spec.origin, "exec"), mod.__dict__)
    return mod.P[WEAPON]


def wrap_angles(lengths, centre, radius):
    """Bend of each finger joint, in degrees, that lays all three bones against a round handle.
    `centre` is the handle axis from the knuckle (towards the palm side, along the finger)."""
    reach = math.hypot(*centre)
    first = math.acos(min(1.0, radius / reach)) - math.atan2(centre[1], centre[0])
    along = math.sqrt(max(0.0, reach ** 2 - radius ** 2))
    out = [first]
    for length in lengths[:2]:
        rest = max(0.0, length - along)
        out.append(2.0 * math.atan(rest / radius))
        along = rest
    return [math.degrees(a) for a in out]


_grip = {}


def grip_angles(rig, side):
    """{bone: local XYZ degrees} closing `side`'s hand on the weapon mounted on its socket."""
    if side in _grip:
        return _grip[side]
    bones = rig.data.bones
    sections = weapon_spec()["grip_sections"]
    sock = bones[f"Socket_{side}Hand"].head_local
    inward = -1.0 if side == "Left" else 1.0
    out = {}
    for finger in ("Middle", "Ring", "Little"):
        chain = [bones[f"{side}{finger}{seg}"] for seg in FINGERS]
        z = sock.y - (chain[0].head_local.y + chain[1].tail_local.y) / 2  # height up the handle
        a, b = next((p, q) for p, q in zip(sections, sections[1:]) if z <= q[0] or q is sections[-1])
        t = (z - a[0]) / (b[0] - a[0])
        back, wide, deep = (a[i] + (b[i] - a[i]) * t for i in (1, 2, 3))
        k = chain[0].head_local
        centre = ((sock.x - k.x) * inward, k.z - sock.z - back)
        for bone, deg in zip(chain, wrap_angles([c.length for c in chain], centre, (wide + deep) / 4 + FINGER_R)):
            out[bone.name] = (deg, 0.0, 0.0)
    before = Matrix.Identity(3)
    for seg, d in THUMB_DIRS.items():
        bone = bones[f"{side}Thumb{seg}"]
        rest = bone.matrix_local.to_3x3()
        want = Vector((d[0] * -inward, d[1], d[2])).normalized()
        turn = rest.col[1].rotation_difference(want).to_matrix()
        out[bone.name] = tuple(math.degrees(a) for a in (rest.inverted() @ before.inverted() @ turn @ rest).to_euler("XYZ"))
        before = turn
    _grip[side] = out
    return out


def hold_weapon(rig, side, trigger):
    for bone, deg in grip_angles(rig, side).items():
        ac.set_local_rot(rig, bone, deg)
    for seg, a, b in zip(FINGERS, INDEX_ALONG, INDEX_TRIGGER):
        ac.set_local_rot(rig, f"{side}Index{seg}", (a + (b - a) * trigger, 0.0, 0.0))


def mount_weapon(rig, side="Right"):
    """Link the weapon onto the hand socket for checks and renders; returns (mesh, undo)."""
    kinds = ("objects", "meshes", "materials", "images", "libraries")
    before = {k: set(getattr(bpy.data, k)) for k in kinds}
    name = weapon_spec()["mesh_name"]
    with bpy.data.libraries.load(os.path.join(WEAPONS_DIR, f"{WEAPON}.blend"), link=False) as (_, dst):
        dst.objects = [name]
    gun = dst.objects[0]
    bpy.context.scene.collection.objects.link(gun)
    bone = rig.data.bones[f"Socket_{side}Hand"]
    gun.parent, gun.parent_type, gun.parent_bone = rig, "BONE", bone.name
    gun.matrix_parent_inverse = Matrix.Identity(4)
    gun.matrix_basis = Matrix.Translation((0.0, -bone.length, 0.0)) @ ac.WEAPON_MOUNT_LOCAL
    bpy.context.view_layer.update()

    def undo():
        for k in kinds:
            bpy.data.batch_remove([d for d in getattr(bpy.data, k) if d not in before[k]])
    return gun, undo


def _faces(ob, keep=lambda poly: True):
    me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    return [ob.matrix_world @ v.co for v in me.vertices], [tuple(p.vertices) for p in me.polygons if keep(p)]


def _main_bone(ob):
    """Index -> name of the heaviest bone on each vertex."""
    names = [g.name for g in ob.vertex_groups]
    return [names[max(v.groups, key=lambda g: g.weight).group] for v in ob.data.vertices]


MAX_GAP, MAX_DEPTH = 0.010, 0.016


def audit_grip(rig, gun):
    """Every finger must touch the weapon without sinking into it: gap <= 1.0 cm, depth <= 1.6 cm."""
    apply_pose(rig, dict(READY, r_index=1.0))
    bpy.context.view_layer.update()
    hands = bpy.data.objects["SM_Hands"]
    main = _main_bone(hands)
    tree = BVHTree.FromPolygons(*_faces(gun))
    ok = True
    for digit in ("Thumb", "Index", "Middle", "Ring", "Little"):
        co, polys = _faces(hands, lambda p: all(main[i].startswith(f"Right{digit}") for i in p.vertices))
        gap, depth = 9.0, 0.0
        for poly in polys:
            a, b, c, d = (co[i] for i in (poly * 2)[:4])
            for i in range(9):
                for j in range(9):
                    p = a.lerp(b, i / 8).lerp(d.lerp(c, i / 8), j / 8)
                    hit, normal, _, dist = tree.find_nearest(p)
                    inside = sum(1 for _ in _crossings(tree, p)) % 2 == 1
                    gap = min(gap, 0.0 if inside else dist)
                    depth = max(depth, dist if inside else 0.0)
        good = gap <= MAX_GAP and depth <= MAX_DEPTH
        ok &= good
        print(f"GRIP {digit}: gap {gap * 100:.1f} cm | sunk {depth * 100:.1f} cm {'ok' if good else 'OFF'}")
    ac.reset_to_rest(rig)
    return ok


def _crossings(tree, p, d=Vector((0.31, 0.52, 0.79)).normalized()):
    for _ in range(40):
        hit, _, _, _ = tree.ray_cast(p, d)
        if hit is None:
            return
        yield hit
        p = hit + d * 1e-4


def audit_clash(meshes, gun, first, last):
    """Frames where the weapon cuts through anything but the hand that holds it."""
    bad = {}
    mains = {o.name: _main_bone(o) for o in meshes}
    own = ("RightHand", "RightThumb", "RightIndex", "RightMiddle", "RightRing", "RightLittle")
    for frame in range(first, last + 1):
        bpy.context.scene.frame_set(frame)
        tree = BVHTree.FromPolygons(*_faces(gun))
        for ob in meshes:
            m = mains[ob.name]
            co, polys = _faces(ob, lambda p: not all(m[i].startswith(own) for i in p.vertices))
            if polys and tree.overlap(BVHTree.FromPolygons(co, polys)):
                bad.setdefault(ob.name, []).append(frame)
    print("WEAPON CLASH: " + ("; ".join(f"{k} f{v[0]}-{v[-1]} ({len(v)})" for k, v in bad.items()) or "none"))
    return not bad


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
        if side == "Right":
            hold_weapon(rig, side, d["r_index"])
        else:
            ac.pose_hand_grip(rig, side, d["l_grip"])
            for seg, deg in zip(FINGERS, (65.0, 72.0, 48.0)):
                ac.set_local_rot(rig, f"{side}Index{seg}", (deg * d["l_index"], 0.0, 0.0))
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
    gun, unmount = mount_weapon(rig)
    act = ac.begin_action(rig, name)
    first, last = keys[0][0], keys[-1][0]
    segments = [(a[0], b[0], a[1], b[1], b[2]) for a, b in zip(keys, keys[1:])]
    for frame in range(first, last + 1):
        d, _, _ = ac.eval_segments(frame, segments)
        apply_pose(rig, wobble(frame, d) if wobble else d)
        ac.keyframe_all_bones(rig, act, frame, interpolation="LINEAR")
    ac.finish_action(rig, act)
    ok, _ = ac.audit_clip(rig, meshes + [gun], first, last, is_loop=loop,
                          planted_fn=(lambda _side, f: planted(f)) if planted else None)
    ok &= audit_clash(meshes, gun, first, last)
    ac.render_frame_sheet(rig, meshes + [gun], sheet or [k[0] for k in keys],
                          os.path.join(ac.REFS_DIR, f"{name}_sheet.png"), passed=ok, ortho_scale=2.70)
    if VIDEO:
        ac.render_clip_video(rig, meshes + [gun], first, last + 1, os.path.join(ac.REFS_DIR, "videos", f"{name}.mp4"),
                             passed=ok, ortho_scale=2.75)
    ac.push_to_nla(rig, act, first, last - 1 if loop else last)
    rig.animation_data.action = None
    ac.reset_to_rest(rig)
    unmount()
    return ok
