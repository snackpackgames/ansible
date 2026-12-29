"""Signal Mystic: humanoid rig, scripted weights, joint preview and pose test.

Joints come from joints.json (left side and centre; the right side is mirrored here). Bones
use Godot SkeletonProfileHumanoid names, plus:
  - Left/RightCoatFront/Back + Upper/Lower: duster skirt cloth bones, children of Hips
  - Socket_LeftHand, Socket_RightHand, Socket_Head, Socket_Back: zero-weight BoneAttachment3D sockets

Weights are set by rule, part by part, so nothing bleeds across parts. The 13 parts stay
separate objects here; assets/export_glb.py --join merges them at export.

anims/build_all.py runs this and every clip, then saves. To run the rig on its own:
  blender -b assets/mystic/signal_mystic.blend --python assets/mystic/rig_signal_mystic.py
"""
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.append(os.path.join(os.path.dirname(BASE_DIR), "yeehaw", "anims"))  # last: it has clips of the same names
import anim_common as ac  # noqa: E402

RIG_NAME = "SM_Rig"
ac.configure(BASE_DIR, RIG_NAME)
MAX_WEIGHTS = 4  # WebGL2 / Compatibility renderer
MAX_STRETCH = 2.5  # pose test: no edge may get this many times longer or shorter

# Torso weights by height, on the coat's and shirt's own rings, so the straps lying on the
# coat follow the same straight lines between rings that the coat's faces do.
BELT_Z, CHEST_Z = 1.15, 1.45          # below: Hips; above: UpperChest
SKIRT_Z, HEM_Z = 0.85, 0.54           # coat rings driven by the Upper / Lower cloth bones
SKIRT_HALF_X, SKIRT_HALF_Y, SKIRT_Y = 0.10, 0.35, 0.05
PACK_FRONT = (0.34, 1.25)             # strap points behind and above this ride with the pack


def lerp01(a, b, x):
    return max(0.0, min(1.0, (x - a) / (b - a)))


def smooth(a, b, x):
    t = lerp01(a, b, x)
    return t * t * (3.0 - 2.0 * t)


def blend(a, b, t):
    """{bone: weight} mix of two weight dicts."""
    out = {k: v * (1.0 - t) for k, v in a.items()}
    for k, v in b.items():
        out[k] = out.get(k, 0.0) + v * t
    return out


# --- joints and armature -----------------------------------------------------------------

def load_spec():
    """(joints, bones) from joints.json with the Right side mirrored from the Left."""
    with open(os.path.join(BASE_DIR, "joints.json"), encoding="utf-8") as f:
        spec = json.load(f)
    joints = dict(spec["joints"])
    for name, (x, y, z) in spec["joints"].items():
        if "Left" in name:
            joints[name.replace("Left", "Right")] = [-x, y, z]
    bones = list(spec["bones"])
    for b in spec["bones"]:
        if "Left" in b["name"]:
            bones.append({k: v.replace("Left", "Right") if isinstance(v, str) else v
                          for k, v in b.items()})
    return joints, bones


def roll_axis(name):
    """Direction of local +Z, chosen so local +X is the hinge: it curls fingers into the palm,
    bends elbows forward, and (as -X) bends knees back. Same convention as Model Y33-H4W."""
    sx = 1.0 if "Left" in name else -1.0
    if any(f in name for f in ("Index", "Middle", "Ring", "Little")):
        return Vector((-sx, 0.0, 0.0))
    if "Thumb" in name:
        return Vector((-sx * 0.85, 0.52, 0.0)).normalized()
    if any(k in name for k in ("Shoulder", "Foot", "Toes")):
        return Vector((0.0, 0.0, 1.0))
    return Vector((0.0, -1.0, 0.0))


def build_armature(col, joints, bones):
    old = bpy.data.objects.get(RIG_NAME)
    if old is not None:
        data = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        if data.users == 0:
            bpy.data.armatures.remove(data)
    arm = bpy.data.armatures.new(RIG_NAME)
    rig_ob = bpy.data.objects.new(RIG_NAME, arm)
    rig_ob.show_in_front = True
    col.objects.link(rig_ob)
    bpy.context.view_layer.objects.active = rig_ob
    bpy.ops.object.mode_set(mode="EDIT")
    for b in bones:
        eb = arm.edit_bones.new(b["name"])
        eb.head = Vector(joints[b["name"]])
        eb.tail = Vector(joints[b["tail"]]) if "tail" in b else eb.head + Vector(b["tail_offset"])
        eb.use_deform = b.get("deform", True)
        eb.align_roll(roll_axis(b["name"]))
    for b in bones:
        if b["parent"]:
            arm.edit_bones[b["name"]].parent = arm.edit_bones[b["parent"]]
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig_ob


def prepare_meshes(col, rig_ob):
    """Apply Mirror/Solidify (left and right need their own weights) and bind to the rig."""
    meshes = sorted((o for o in col.objects if o.type == "MESH"), key=lambda o: o.name)
    for ob in meshes:
        bpy.context.view_layer.objects.active = ob
        for md in list(ob.modifiers):
            if md.type == "ARMATURE":
                ob.modifiers.remove(md)
            else:
                bpy.ops.object.modifier_apply(modifier=md.name)
        if ob.matrix_basis != Matrix.Identity(4):
            raise RuntimeError(f"{ob.name}: transform must be applied before rigging")
        ob.parent = rig_ob
        ob.matrix_parent_inverse = Matrix.Identity(4)
        ob.modifiers.new("Armature", "ARMATURE").object = rig_ob
    return meshes


# --- weights: one rule per part, position in, {bone: weight} out -------------------------

def islands(me):
    """Connected pieces of a mesh, as lists of vertex indices."""
    root = list(range(len(me.vertices)))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i

    for e in me.edges:
        root[find(e.vertices[0])] = find(e.vertices[1])
    out = {}
    for i in range(len(root)):
        out.setdefault(find(i), []).append(i)
    return list(out.values())


def skirt(p, part):
    """Front/back/left/right share of the duster's cloth bones around the skirt."""
    back = lerp01(-SKIRT_HALF_Y, SKIRT_HALF_Y, p.y - SKIRT_Y)
    left = lerp01(-SKIRT_HALF_X, SKIRT_HALF_X, p.x)
    out = {}
    for side, ws in (("Left", left), ("Right", 1.0 - left)):
        for face, wf in (("Front", 1.0 - back), ("Back", back)):
            if ws * wf > 0.0:
                out[f"{side}Coat{face}{part}"] = ws * wf
    return out


def torso(p):
    if p.z >= BELT_Z:
        return blend({"Hips": 1.0}, {"UpperChest": 1.0}, lerp01(BELT_Z, CHEST_Z, p.z))
    if p.z >= SKIRT_Z:
        return blend(skirt(p, "Upper"), {"Hips": 1.0}, lerp01(SKIRT_Z, BELT_Z, p.z))
    return blend(skirt(p, "Lower"), skirt(p, "Upper"), lerp01(HEM_Z, SKIRT_Z, p.z))


def shirt(p):
    return torso(p) if p.z >= BELT_Z else {"Hips": 1.0}


def straps(p):
    return {"UpperChest": 1.0} if p.y > PACK_FRONT[0] and p.z > PACK_FRONT[1] else torso(p)


def neck(p):
    return blend({"UpperChest": 1.0}, {"Neck": 1.0}, smooth(1.58, 1.71, p.z))


def side_of(p):
    return "Left" if p.x > 0 else "Right"


def across_joint(p, joints, a, j, b, reach):
    """0..1 share of the bone after joint j, measured from the plane that halves its bend
    (where the build script cut the joint's own ring), so the ring itself gets exactly half."""
    pa, pj, pb = (Vector(joints[n]) for n in (a, j, b))
    n = ((pj - pa).normalized() + (pb - pj).normalized()).normalized()
    return smooth(-reach, reach, (p - pj).dot(n))


def sleeve(p, joints):
    s = side_of(p)
    sh, up, lo, hd = f"{s}Shoulder", f"{s}UpperArm", f"{s}LowerArm", f"{s}Hand"
    # as wide as the sleeve is thick: any narrower pinches the armpit when the arm lifts
    w = blend({sh: 1.0}, {up: 1.0}, across_joint(p, joints, sh, up, lo, 0.24))
    w = blend(w, {lo: 1.0}, across_joint(p, joints, up, lo, hd, 0.15))
    return blend(w, {hd: 1.0}, wrist(p, joints, s))


def wrist(p, joints, s):
    """0..1 share of the hand. The sleeve end, its cuff and the glove's rim all use it, so they
    bend and stretch together and the glove stays inside the cuff."""
    return across_joint(p, joints, f"{s}LowerArm", f"{s}Hand", f"{s}HandTip", 0.12)


def leg(p, joints):
    s = side_of(p)
    t = across_joint(p, joints, f"{s}UpperLeg", f"{s}LowerLeg", f"{s}Foot", 0.07)
    return blend({f"{s}UpperLeg": 1.0}, {f"{s}LowerLeg": 1.0}, t)


def trousers(p):
    """Seat stays on the hips; the hem follows each thigh so a step doesn't pierce it."""
    return blend({f"{side_of(p)}UpperLeg": 0.65, "Hips": 0.35}, {"Hips": 1.0}, lerp01(0.62, 0.98, p.z))


def boot(p, center):
    s = side_of(p)
    if center.z > 0.25:  # shaft
        return {f"{s}LowerLeg": 1.0}
    return blend({f"{s}Foot": 1.0}, {f"{s}Toes": 1.0}, lerp01(-0.05, -0.15, p.y))


DIGITS = {"Thumb": ("Metacarpal", "Proximal", "Distal"),
          **{f: ("Proximal", "Intermediate", "Distal") for f in ("Index", "Middle", "Ring", "Little")}}


def digit_weights(p, s, digit, joints):
    """Finger rings: root on the hand, then half and half at each joint, tip on the last bone."""
    chain = [f"{s}{digit}{seg}" for seg in DIGITS[digit]] + [f"{s}{digit}Tip"]
    pts = [Vector(joints[n]) for n in chain]
    axis = (pts[-1] - pts[0]).normalized()
    at = [(q - pts[0]).dot(axis) for q in pts]
    d = (p - pts[0]).dot(axis)
    k = min(range(4), key=lambda i: abs(d - at[i]))
    if d < -0.015:
        return {f"{s}Hand": 1.0}
    if k == 3:
        return {chain[2]: 1.0}
    return {f"{s}Hand" if k == 0 else chain[k - 1]: 0.5, chain[k]: 0.5}


def hand_island(center, verts, joints):
    """Digit name for a finger tube, or None for the palm, glove cuff and wrist."""
    if len(verts) != 20:  # digit() makes five rings of four
        return None
    s = side_of(center)

    def off(digit):
        a, b = (Vector(joints[f"{s}{digit}{e}"]) for e in (DIGITS[digit][0], "Tip"))
        return (center - (a + b) / 2).length
    return min(DIGITS, key=off)


def assign_weights(meshes, joints):
    rigid = {"SM_Head": "Head", "SM_Collar": "UpperChest", "SM_Bandana": "UpperChest", "SM_Pack": "UpperChest"}
    simple = {"SM_Coat": torso, "SM_Shirt": shirt, "SM_Straps": straps, "SM_Neck": neck,
              "SM_Sleeves": lambda p: sleeve(p, joints), "SM_Legs": lambda p: leg(p, joints)}
    for ob in meshes:
        me = ob.data
        weights = {}
        if ob.name in rigid:
            weights = {v.index: {rigid[ob.name]: 1.0} for v in me.vertices}
        elif ob.name in simple:
            weights = {v.index: simple[ob.name](v.co) for v in me.vertices}
        else:
            for comp in islands(me):
                co = [me.vertices[i].co for i in comp]
                c = sum(co, Vector()) / len(co)
                digit = hand_island(c, comp, joints) if ob.name == "SM_Hands" else None
                for i in comp:
                    p = me.vertices[i].co
                    if digit:
                        weights[i] = digit_weights(p, side_of(c), digit, joints)
                    elif ob.name == "SM_Hands":
                        s = side_of(c)
                        weights[i] = blend({f"{s}LowerArm": 1.0}, {f"{s}Hand": 1.0}, wrist(p, joints, s))
                    elif ob.name == "SM_Boots":
                        weights[i] = boot(p, c)
                    elif ob.name == "SM_Trousers":  # belt and buckle: rigid on the hips
                        weights[i] = {"Hips": 1.0} if c.z > 1.0 else trousers(p)
                    else:
                        raise RuntimeError(f"no weight rule for part {ob.name}")
        ob.vertex_groups.clear()
        for i, ws in weights.items():
            ws = sorted(((b, w) for b, w in ws.items() if w > 1e-4), key=lambda bw: -bw[1])[:MAX_WEIGHTS]
            total = sum(w for _, w in ws)
            for bone, w in ws:
                vg = ob.vertex_groups.get(bone) or ob.vertex_groups.new(name=bone)
                vg.add([i], w / total, "REPLACE")


def audit_weights(rig_ob, meshes):
    """Raise unless every vertex has 1-4 deform bones that sum to 1, and arms stay off the body."""
    deform = {b.name for b in rig_ob.data.bones if b.use_deform}
    arm_bones = {b.name for s in ("Left", "Right") for b in [rig_ob.data.bones[f"{s}UpperArm"]]
                 + rig_ob.data.bones[f"{s}UpperArm"].children_recursive}
    count = most = 0
    bad = []
    for ob in meshes:
        names = [g.name for g in ob.vertex_groups]
        for v in ob.data.vertices:
            ws = {names[g.group]: g.weight for g in v.groups}
            count, most = count + 1, max(most, len(ws))
            if not 1 <= len(ws) <= MAX_WEIGHTS or abs(sum(ws.values()) - 1.0) > 1e-3:
                bad.append(f"{ob.name}[{v.index}] weights {ws}")
            if not set(ws) <= deform:
                bad.append(f"{ob.name}[{v.index}] weighted to a non-deform bone")
            if ob.name not in ("SM_Sleeves", "SM_Hands") and set(ws) & arm_bones:
                bad.append(f"{ob.name}[{v.index}] weighted to an arm bone")
    print(f"weight audit: {count} verts | most bones on a vertex {most} (limit {MAX_WEIGHTS}) | problems {len(bad)}")
    if bad:
        raise RuntimeError("weight audit failed: " + "; ".join(bad[:5]))


# --- joint preview and pose test ---------------------------------------------------------

def _sheet_pixels(path):
    im = bpy.data.images.load(path, check_existing=False)
    w, h = im.size
    px = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    bpy.data.images.remove(im)
    return px.reshape(h, w, 4)


def joints_preview(rig_ob, meshes, joints, path):
    """Front and side views at rest with a 5 cm grid and every joint as a dot."""
    size, scale, cz, up = 320, 2.70, 1.08, 3
    ac.render_frame_sheet(rig_ob, meshes, [1], path, ortho_scale=scale)
    sheet = _sheet_pixels(path)  # bottom-up: side tile, 6 px gap, front tile, 10 px bar
    tiles = []
    for y0, axis in ((size + 6, 0), (0, 1)):
        tile = np.repeat(np.repeat(sheet[y0:y0 + size, :size], up, 0), up, 1)
        n = size * up
        to_px = lambda u, z: (int((u / scale + 0.5) * n), int(((z - cz) / scale + 0.5) * n))  # noqa: E731
        for k in range(-27, 50):
            gx, gy = to_px(k * 0.05, k * 0.05)
            tint = 0.22 if k % 5 == 0 else 0.09
            if 0 <= gx < n:
                tile[:, gx, :3] += tint * (1 - tile[:, gx, :3])
            if 0 <= gy < n:
                tile[gy, :, :3] += tint * (1 - tile[gy, :, :3])
        yy, xx = np.mgrid[0:n, 0:n]
        for name, p in joints.items():
            gx, gy = to_px(p[axis], p[2])
            col = (1.0, 0.85, 0.2) if "Socket" in name else (0.3, 1.0, 0.95) if "Coat" in name else (1.0, 0.25, 0.4)
            r2 = (xx - gx) ** 2 + (yy - gy) ** 2
            tile[r2 <= 30, :3] = 0.03
            tile[r2 <= 14, :3] = col
        tiles.append(tile)
    out = np.concatenate(tiles, axis=1)
    im = bpy.data.images.new("_joints", out.shape[1], out.shape[0], alpha=False)
    im.pixels.foreach_set(out.ravel())
    im.filepath_raw, im.file_format = path, "PNG"
    im.save()
    bpy.data.images.remove(im)


POSES = {  # world-space degrees per bone; negative X swings a hanging limb forward
    "arms_up_90": {"LeftShoulder": (0, -18, 0), "RightShoulder": (0, 18, 0),
                   "LeftUpperArm": (0, -50, 0), "RightUpperArm": (0, 50, 0)},
    "arms_forward_60": {"LeftUpperArm": (-60, 0, 0), "RightUpperArm": (-60, 0, 0),
                        "LeftLowerArm": (-30, 0, 0), "RightLowerArm": (-30, 0, 0)},
    "step_left": {"LeftUpperLeg": (-35, 0, 0), "LeftLowerLeg": (25, 0, 0), "RightUpperLeg": (20, 0, 0),
                  "LeftCoatFrontUpper": (-28, 0, 0), "RightCoatBackUpper": (16, 0, 0)},
    "step_right": {"RightUpperLeg": (-35, 0, 0), "RightLowerLeg": (25, 0, 0), "LeftUpperLeg": (20, 0, 0),
                   "RightCoatFrontUpper": (-28, 0, 0), "LeftCoatBackUpper": (16, 0, 0)},
    "head_turn_60": {"Neck": (0, 0, 12), "Head": (0, 0, 48)},
}


def _world_verts(meshes):
    dg = bpy.context.evaluated_depsgraph_get()
    out = {}
    for ob in meshes:
        me = ob.evaluated_get(dg).data
        co = np.empty(len(me.vertices) * 3, dtype=np.float32)
        me.vertices.foreach_get("co", co)
        out[ob.name] = co.reshape(-1, 3)
    return out


def pose_test(rig_ob, meshes, path):
    """Pose each entry of POSES, print the ten worst stretched vertices and render the sheet."""
    bpy.context.view_layer.update()
    rest = _world_verts(meshes)
    edges = {o.name: np.array([e.vertices for e in o.data.edges]) for o in meshes}
    act = ac.begin_action(rig_ob, "_pose_test")
    failed = []
    for frame, (name, pose) in enumerate(POSES.items(), 1):
        ac.reset_to_rest(rig_ob)
        for bone, rot in pose.items():
            ac.set_world_rot(rig_ob, bone, rot)
        bpy.context.view_layer.update()
        posed = _world_verts(meshes)
        worst = []
        for ob in meshes:
            e = edges[ob.name]
            l0 = np.linalg.norm(rest[ob.name][e[:, 0]] - rest[ob.name][e[:, 1]], axis=1)
            l1 = np.linalg.norm(posed[ob.name][e[:, 0]] - posed[ob.name][e[:, 1]], axis=1)
            keep = l0 > 0.01
            ratio = np.where(keep, np.maximum(l1 / np.maximum(l0, 1e-6), l0 / np.maximum(l1, 1e-6)), 1.0)
            worst += [(float(ratio[i]), ob, int(e[i, 0])) for i in np.argsort(-ratio)[:10]]
        worst.sort(key=lambda w: -w[0])
        print(f"POSE {name}: longest stretch {worst[0][0]:.2f}x")
        for ratio, ob, vi in worst[:10]:
            bones = {ob.vertex_groups[g.group].name: round(g.weight, 2) for g in ob.data.vertices[vi].groups}
            print(f"    {ratio:.2f}x {ob.name}[{vi}] {bones}")
        failed += [f"{name} {ratio:.2f}x on {ob.name}" for ratio, ob, _ in worst[:1] if ratio > MAX_STRETCH]
        ac.keyframe_all_bones(rig_ob, act, frame, interpolation="CONSTANT")
    ac.finish_action(rig_ob, act)
    ac.render_frame_sheet(rig_ob, meshes, list(range(1, len(POSES) + 1)), path, passed=not failed, ortho_scale=2.70)
    rig_ob.animation_data.action = None
    bpy.data.actions.remove(act)
    ac.reset_to_rest(rig_ob)
    if failed:
        raise RuntimeError(f"pose test failed (limit {MAX_STRETCH}x): " + "; ".join(failed))


def rig(render=True):
    col = bpy.data.collections["Model"]
    joints, bones = load_spec()
    rig_ob = build_armature(col, joints, bones)
    meshes = prepare_meshes(col, rig_ob)
    assign_weights(meshes, joints)
    audit_weights(rig_ob, meshes)
    print(f"rigged {len(meshes)} parts to {RIG_NAME}: {len(bones)} bones, "
          f"{sum(not b.get('deform', True) for b in bones)} of them non-deform (Root and sockets)")
    if render:
        joints_preview(rig_ob, meshes, joints, os.path.join(BASE_DIR, "refs", "joints_preview.png"))
        pose_test(rig_ob, meshes, os.path.join(BASE_DIR, "refs", "pose_test.png"))
    return rig_ob, meshes


if __name__ == "__main__":
    rig()
