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

Two-handed clips (shotgun.py) place the gun instead of the arms: "gun" is where the handle is,
"aim" its (yaw to his left, pitch up, roll), "rack" how far the pump is pulled back (0-1) and
"l_roll" how far the left hand turns around the pump. IK then brings both hands to it.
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
from rig_signal_mystic import islands  # noqa: E402

WEAPONS_DIR = os.path.join(os.path.dirname(MYSTIC_DIR), "weapons")
WEAPON = "signal_revolver"  # change with use_weapon()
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
    unknown = set(changes) - set(base)
    if unknown:
        raise KeyError(f"unknown pose entries: {sorted(unknown)}")
    return dict(base, **changes)


# --- the gun hands -----------------------------------------------------------------------

FINGER_R = 0.044                          # half a finger's thickness at its joints
FINGERS = ("Proximal", "Intermediate", "Distal")
INDEX_ALONG, INDEX_TRIGGER = (4.0, 3.0, 3.0), (18.0, 38.0, 42.0)
# where each thumb bone points in the rest pose (left hand): over the back of the frame, then
# forward along its inner side
THUMB_DIRS = {"Metacarpal": (-0.92, 0.10, -0.38), "Proximal": (-0.70, 0.10, -0.70), "Distal": (-0.10, 0.0, -1.0)}
PUMP_THUMB_DIRS = {"Metacarpal": (-0.80, 0.35, -0.30), "Proximal": (-0.95, 0.20, -0.15), "Distal": (-0.95, 0.0, 0.10)}
TWIST_SHARE = (0.4, 0.8)  # of the hand's twist, taken by the upper arm and forearm
MAX_WRIST = 60.0  # degrees between forearm and hand


def use_weapon(name):
    global WEAPON
    WEAPON = name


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


def _handle_at(sections, z):
    """(back, width, depth) of the handle at height z."""
    a, b = next((p, q) for p, q in zip(sections, sections[1:]) if z <= q[0] or q is sections[-1])
    t = (z - a[0]) / (b[0] - a[0])
    return [a[i] + (b[i] - a[i]) * t for i in (1, 2, 3)]


def grip_angles(rig, side):
    """{bone: local XYZ degrees} closing the right hand on the weapon's handle, or the left hand
    (all four fingers) on its pump."""
    if (WEAPON, side) in _grip:
        return _grip[WEAPON, side]
    bones = rig.data.bones
    spec = weapon_spec()
    sock = bones[f"Socket_{side}Hand"].head_local
    inward = -1.0 if side == "Left" else 1.0
    out = {}
    for finger in ("Middle", "Ring", "Little") if side == "Right" else ("Index", "Middle", "Ring", "Little"):
        chain = [bones[f"{side}{finger}{seg}"] for seg in FINGERS]
        k = chain[0].head_local
        if side == "Right":
            back, wide, deep = _handle_at(spec["grip_sections"], sock.y - (k.y + chain[1].tail_local.y) / 2)
        else:
            back, (wide, deep) = 0.0, spec["forend_wh"]
        centre = ((sock.x - k.x) * inward, k.z - sock.z - back)
        for bone, deg in zip(chain, wrap_angles([c.length for c in chain], centre, (wide + deep) / 4 + FINGER_R)):
            out[bone.name] = (deg, 0.0, 0.0)
    before = Matrix.Identity(3)
    for seg, d in (THUMB_DIRS if side == "Right" else PUMP_THUMB_DIRS).items():
        bone = bones[f"{side}Thumb{seg}"]
        rest = bone.matrix_local.to_3x3()
        want = Vector((d[0] * -inward, d[1], d[2])).normalized()
        turn = rest.col[1].rotation_difference(want).to_matrix()
        out[bone.name] = tuple(math.degrees(a) for a in (rest.inverted() @ before.inverted() @ turn @ rest).to_euler("XYZ"))
        before = turn
    _grip[WEAPON, side] = out
    return out


def hold_weapon(rig, side, trigger=0.0):
    for bone, deg in grip_angles(rig, side).items():
        ac.set_local_rot(rig, bone, deg)
    if side == "Right":
        for seg, a, b in zip(FINGERS, INDEX_ALONG, INDEX_TRIGGER):
            ac.set_local_rot(rig, f"RightIndex{seg}", (a + (b - a) * trigger, 0.0, 0.0))


def reach(rig, side, socket_world, pole):
    """Two-bone IK that puts the hand socket exactly on `socket_world` (position and rotation).
    Returns (metres out of reach, wrist bend in degrees)."""
    pb = rig.pose.bones
    upper, lower, hand = (pb[f"{side}{b}"] for b in ("UpperArm", "LowerArm", "Hand"))
    hand_world = socket_world @ pb[f"Socket_{side}Hand"].bone.matrix_local.inverted() @ hand.bone.matrix_local
    wrist = hand_world.translation
    bpy.context.view_layer.update()
    shoulder = upper.head.copy()
    l1, l2 = upper.bone.length, lower.bone.length
    to = wrist - shoulder
    dist = min(to.length, l1 + l2 - 0.002)
    u = to.normalized()
    pole = Vector(pole)
    pole = (pole - u * pole.dot(u)).normalized()
    cos_a = max(-1.0, min(1.0, (l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist)))
    elbow = shoulder + u * (l1 * cos_a) + pole * (l1 * math.sqrt(1.0 - cos_a * cos_a))
    ac._set_bone_world_basis(upper, ac._orthonormal_basis_from_y_and_hint_z((elbow - shoulder).normalized(), -pole))
    bpy.context.view_layer.update()
    fore = (shoulder + u * dist - lower.head).normalized()
    # the arm turns with the hand, so the sleeve isn't wrung at the wrist
    bend = ac._orthonormal_basis_from_y_and_hint_z(fore, -pole)
    swing = hand_world.to_3x3().col[1].rotation_difference(fore).to_matrix()
    want = swing @ hand_world.to_3x3()
    twist = math.atan2(bend.col[0].cross(want.col[0]).dot(fore), bend.col[0].dot(want.col[0]))
    along = (elbow - shoulder).normalized()
    ac._set_bone_world_basis(upper, Matrix.Rotation(twist * TWIST_SHARE[0], 3, along)
                             @ ac._orthonormal_basis_from_y_and_hint_z(along, -pole))
    bpy.context.view_layer.update()
    ac._set_bone_world_basis(lower, Matrix.Rotation(twist * TWIST_SHARE[1], 3, fore) @ bend)
    bpy.context.view_layer.update()
    ac._set_bone_world_basis(hand, hand_world.to_3x3())
    bpy.context.view_layer.update()
    return max(0.0, to.length - dist), math.degrees(fore.angle(hand_world.to_3x3().col[1]))


def hold_two_handed(rig, d):
    """Place the gun by d["gun"], d["aim"] and bring both hands to it. Returns reach() per side."""
    yaw, pitch, roll = (math.radians(a) for a in d["aim"])
    gun = Matrix.Translation(d["gun"]) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(-pitch, 4, "X") @ Matrix.Rotation(roll, 4, "Y")
    spec = weapon_spec()
    x, y, z = spec["forend_rest_center"]
    # palm up under the pump, thumb side towards the muzzle
    left = gun @ Matrix.Translation((x, y + spec["forend_slide_back"] * d["rack"], z)) @ Matrix.Rotation(
        math.radians(90.0 + d["l_roll"]), 4, "Y") @ rig.data.bones["Socket_LeftHand"].matrix_local.to_3x3().to_4x4()
    return {"Right": reach(rig, "Right", gun @ ac.WEAPON_MOUNT_LOCAL.inverted(), (-0.75, 0.35, -0.55)),
            "Left": reach(rig, "Left", left, (0.80, 0.25, -0.55))}


def mount_weapon(rig, side="Right"):
    """Link the weapon onto the hand socket for checks and renders; returns (parts, undo). The
    pump, if it has one, is the second part and slides on its local Y."""
    kinds = ("actions", "objects", "meshes", "materials", "images", "libraries")
    before = {k: set(getattr(bpy.data, k)) for k in kinds}
    spec = weapon_spec()
    names = [spec[k] for k in ("mesh_name", "forend_mesh_name") if k in spec]
    with bpy.data.libraries.load(os.path.join(WEAPONS_DIR, f"{WEAPON}.blend"), link=False) as (_, dst):
        dst.objects = list(names)
    parts = list(dst.objects)
    for ob in parts:
        bpy.context.scene.collection.objects.link(ob)
    gun, bone = parts[0], rig.data.bones[f"Socket_{side}Hand"]
    gun.parent, gun.parent_type, gun.parent_bone = rig, "BONE", bone.name
    gun.matrix_parent_inverse = Matrix.Identity(4)
    gun.matrix_basis = Matrix.Translation((0.0, -bone.length, 0.0)) @ ac.WEAPON_MOUNT_LOCAL
    bpy.context.view_layer.update()

    def undo(keep=()):
        for k in kinds:
            bpy.data.batch_remove([d for d in getattr(bpy.data, k) if d not in before[k] and d not in keep])
    return parts, undo


def _faces(ob, keep=lambda poly: True):
    me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    return [ob.matrix_world @ v.co for v in me.vertices], [tuple(p.vertices) for p in me.polygons if keep(p)]


def _main_bone(ob):
    """Index -> name of the heaviest bone on each vertex."""
    names = [g.name for g in ob.vertex_groups]
    return [names[max(v.groups, key=lambda g: g.weight).group] for v in ob.data.vertices]


def _tree(obs):
    co, polys = [], []
    for ob in obs:
        c, p = _faces(ob)
        polys += [tuple(i + len(co) for i in q) for q in p]
        co += c
    return BVHTree.FromPolygons(co, polys)


MAX_GAP, MAX_DEPTH = 0.010, 0.016


def audit_grip(rig, parts, base=READY):
    """Every finger must touch the weapon without sinking into it: gap <= 1.0 cm, depth <= 1.6 cm."""
    apply_pose(rig, dict(base, r_index=1.0))
    bpy.context.view_layer.update()
    hands = bpy.data.objects["SM_Hands"]
    main = _main_bone(hands)
    ok = True
    digits = ("Thumb", "Index", "Middle", "Ring", "Little")
    for side, digit in [(s, d) for s in ("Right", "Left")[:len(parts)] for d in digits]:
        tree = _tree(parts[:1] if side == "Right" else parts[1:])
        co, polys = _faces(hands, lambda p: all(main[i].startswith(f"{side}{digit}") for i in p.vertices))
        gap, depth = 9.0, 0.0
        for poly in polys:
            a, b, c, d = (co[i] for i in (poly * 2)[:4])
            for i in range(9):
                for j in range(9):
                    p = a.lerp(b, i / 8).lerp(d.lerp(c, i / 8), j / 8)
                    hit, normal, _, dist = tree.find_nearest(p)
                    inside = _inside(tree, p)
                    gap = min(gap, 0.0 if inside else dist)
                    depth = max(depth, dist if inside else 0.0)
        good = gap <= MAX_GAP and depth <= MAX_DEPTH
        ok &= good
        print(f"GRIP {WEAPON} {side} {digit}: gap {gap * 100:.1f} cm | sunk {depth * 100:.1f} cm {'ok' if good else 'OFF'}")
    ac.reset_to_rest(rig)
    return ok


RAYS = [Vector(v).normalized() for v in ((0.31, 0.52, 0.79), (-0.67, 0.23, 0.41), (0.19, -0.83, -0.37))]


def _inside(tree, p):
    """Best of three rays, since one that grazes an edge miscounts."""
    votes = 0
    for d in RAYS:
        at, count = p, 0
        while count < 40:
            hit, _, _, _ = tree.ray_cast(at, d)
            if hit is None:
                break
            at, count = hit + d * 1e-4, count + 1
        votes += count % 2
    return votes >= 2


def audit_clash(meshes, parts, first, last):
    """Frames where the weapon cuts through anything but the hands that hold it."""
    bad = {}
    mains = {o.name: _main_bone(o) for o in meshes}
    own = tuple(f"{s}{p}" for s in ("Right", "Left")[:len(parts)]
                for p in ("Hand", "Thumb", "Index", "Middle", "Ring", "Little"))
    for frame in range(first, last + 1):
        bpy.context.scene.frame_set(frame)
        tree = _tree(parts)
        for ob in meshes:
            m = mains[ob.name]
            co, polys = _faces(ob, lambda p: not all(m[i].startswith(own) for i in p.vertices))
            if polys and tree.overlap(BVHTree.FromPolygons(co, polys)):
                bad.setdefault(ob.name, []).append(frame)
    print("WEAPON CLASH: " + ("; ".join(f"{k} f{v[0]}-{v[-1]} ({len(v)})" for k, v in bad.items()) or "none"))
    return not bad


def audit_cuffs(meshes, first, last):
    """Frames where a hand cuts through the side of its sleeve cuff."""
    sleeves, hands = (next(o for o in meshes if o.name == n) for n in ("SM_Sleeves", "SM_Hands"))
    rest = sleeves.data.vertices
    cuff = {i for c in islands(sleeves.data) if min(rest[i].co.z for i in c) < 0.9 for i in c}
    assert cuff, "no sleeve cuffs found"

    def side(poly):
        z = [rest[i].co.z for i in poly.vertices]
        return cuff.issuperset(poly.vertices) and max(z) - min(z) > 0.05

    bad = []
    for frame in range(first, last + 1):
        bpy.context.scene.frame_set(frame)
        if BVHTree.FromPolygons(*_faces(sleeves, side)).overlap(BVHTree.FromPolygons(*_faces(hands))):
            bad.append(frame)
    print("HAND THROUGH CUFF: " + (f"f{bad[0]}-{bad[-1]} ({len(bad)})" if bad else "none"))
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
        elif "gun" in d:
            hold_weapon(rig, side)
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
    return hold_two_handed(rig, d) if "gun" in d else {}


def build_clip(name, keys, loop=False, sheet=None, planted=None, wobble=None):
    """Bake a clip on every frame, audit it, render refs/<name>_sheet.png, store it as an NLA
    strip. `loop` clips must end on their first pose; the last frame is then dropped from the
    strip. `planted(frame)` says when the feet must not move (default: always). `wobble(frame,
    pose)` adds small procedural motion. Returns True when the audit passes."""
    rig, meshes = ac.get_rig_and_meshes()
    parts, unmount = mount_weapon(rig)
    shown = meshes + parts
    far = bend = 0.0
    act = ac.begin_action(rig, name)
    first, last = keys[0][0], keys[-1][0]
    segments = [(a[0], b[0], a[1], b[1], b[2]) for a, b in zip(keys, keys[1:])]
    for frame in range(first, last + 1):
        d, _, _ = ac.eval_segments(frame, segments)
        d = wobble(frame, d) if wobble else d
        for over, wrist in apply_pose(rig, d).values():
            far, bend = max(far, over), max(bend, wrist)
        if "rack" in d:
            parts[1].location.y = weapon_spec()["forend_rest_center"][1] + weapon_spec()["forend_slide_back"] * d["rack"]
            parts[1].keyframe_insert("location", index=1, frame=frame)
        ac.keyframe_all_bones(rig, act, frame, interpolation="LINEAR")
    ac.finish_action(rig, act)
    ok, _ = ac.audit_clip(rig, shown, first, last, is_loop=loop,
                          planted_fn=(lambda _side, f: planted(f)) if planted else None)
    ok &= audit_clash(meshes, parts, first, last)
    ok &= audit_cuffs(meshes, first, last)
    if "gun" in keys[0][1]:
        held = far < 0.005 and bend <= MAX_WRIST
        ok &= held
        print(f"TWO HANDS: out of reach {far * 100:.1f} cm | wrist bend {bend:.0f} deg (limit {MAX_WRIST:.0f}) {'ok' if held else 'OFF'}")
    ac.render_frame_sheet(rig, shown, sheet or [k[0] for k in keys],
                          os.path.join(ac.REFS_DIR, f"{name}_sheet.png"), passed=ok, ortho_scale=2.70)
    if VIDEO:
        ac.render_clip_video(rig, shown, first, last + 1, os.path.join(ac.REFS_DIR, "videos", f"{name}.mp4"),
                             passed=ok, ortho_scale=2.75)
    ac.push_to_nla(rig, act, first, last - 1 if loop else last)
    rig.animation_data.action = None
    ac.reset_to_rest(rig)
    unmount(keep=(act,))
    return ok
