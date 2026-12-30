"""Export a model collection to GLB for the Godot client, then verify the file.

Run headless from the repo root:
  blender -b assets/mystic/signal_mystic.blend --python assets/export_glb.py --
      --out client/assets/characters/signal_mystic/signal_mystic.glb [--collection Model]
      [--join SignalMystic] [--copy assets/mystic/textures/T_SignalMystic_Regions.png ...]
  (one command; wrapped here for reading)

For static characters, applies modifiers (Mirror, Solidify); for rigged characters (an
Armature inside the collection), exports the Armature + skinned meshes with zero-weight
helper/socket bones preserved (export_def_bones=False) and all NLA animation clips.
--join NAME merges the parts into one mesh called NAME, in this process only (the .blend
keeps its separate parts), so the character costs one draw call per material.
Re-imports the GLB into an empty scene and checks height, triangle count, object names,
nearest-neighbour texture filtering, and (when rigged) bone count, zero-weight socket bones,
the 4-bones-per-vertex WebGL2 limit, and every animation clip by playing it back. A joined
mesh may have at most MAX_JOINED_SURFACES surfaces. Exits non-zero if any check fails.
--copy puts extra files the game needs beside the GLB (the palette region map and the
reference palette resource), keeping their names.
"""
import argparse
import json
import os
import shutil
import struct
import sys

import bpy
from mathutils import Vector

MAX_BONES_PER_VERTEX = 4
MAX_JOINED_SURFACES = 2  # the atlas, plus one special surface such as a CRT screen


def parse():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", required=True, help="GLB path to write")
    ap.add_argument("--collection", default="Model", help="collection holding the parts")
    ap.add_argument("--copy", nargs="*", default=[], help="extra files to copy beside the GLB")
    ap.add_argument("--join", metavar="NAME", help="merge all parts into one mesh called NAME")
    return ap.parse_args(argv)


def join_parts(parts, name):
    """Merge the parts into one object. Their UV layers must share a name, or UVs are lost."""
    uv_names = {tuple(layer.name for layer in ob.data.uv_layers) for ob in parts}
    if len(uv_names) != 1:
        sys.exit(f"export_glb: --join needs the same UV layers on every part, got {sorted(uv_names)}")
    unapplied = sorted({f"{ob.name}:{md.type}" for ob in parts for md in ob.modifiers if md.type != "ARMATURE"})
    if unapplied:
        sys.exit(f"export_glb: --join needs these modifiers applied first: {unapplied}")
    for ob in bpy.context.view_layer.objects:
        ob.select_set(ob in parts)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    parts[0].name = parts[0].data.name = name
    return [parts[0]]


def glb_primitives(path):
    """Every mesh primitive (= one draw call in Godot) in a GLB, as its glTF JSON."""
    with open(path, "rb") as f:
        f.seek(12)
        size = struct.unpack("<I", f.read(8)[:4])[0]
        gltf = json.loads(f.read(size))
    return [prim for mesh in gltf["meshes"] for prim in mesh["primitives"]]


def skin_problems(sockets):
    """Imported vertices with no bone or more than the limit, and weights on helper bones."""
    unskinned = over = 0
    on_sockets = set()
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH" or any(c.name == "glTF_not_exported" for c in ob.users_collection):
            continue
        names = [g.name for g in ob.vertex_groups]
        for v in ob.data.vertices:
            bones = [names[g.group] for g in v.groups if g.weight > 1e-4]
            unskinned += not bones
            over += len(bones) > MAX_BONES_PER_VERTEX
            on_sockets.update(sockets.intersection(bones))
    out = []
    if unskinned:
        out.append(f"{unskinned} vertices have no bone")
    if over:
        out.append(f"{over} vertices have more than {MAX_BONES_PER_VERTEX} bones")
    if on_sockets:
        out.append(f"helper bones carry weight: {sorted(on_sockets)}")
    return out


def stats():
    """Height, triangles, mesh objects, materials, armatures, bones, and actions in scene."""
    armatures = [ob for ob in bpy.context.scene.objects if ob.type == "ARMATURE"]
    # Measure geometry at rest pose (glTF import activates clip 0 by default)
    saved_pose_pos = {arm: arm.data.pose_position for arm in armatures}
    for arm in armatures:
        arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    zs, tris, objs, mats = [], 0, [], set()
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH":
            continue
        # Blender's glTF importer creates synthetic custom bone-shape meshes (e.g. Icosphere)
        # inside the 'glTF_not_exported' collection; exclude those from mesh verification.
        if any(c.name == "glTF_not_exported" for c in ob.users_collection):
            continue
        ev = ob.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        zs += [(ob.matrix_world @ v.co).z for v in me.vertices]
        mats.update(m.name for m in me.materials if m)
        ev.to_mesh_clear()
        objs.append(ob.name)
    for arm, pp in saved_pose_pos.items():
        arm.data.pose_position = pp
    bpy.context.view_layer.update()
    bones = sorted(b.name for arm in armatures for b in arm.data.bones)
    empties = sorted(
        ob.name for ob in bpy.context.scene.objects
        if ob.type == "EMPTY" and not any(c.name == "glTF_not_exported" for c in ob.users_collection)
    )
    return {
        "height": max(zs) - min(zs) if zs else 0.0,
        "tris": tris,
        "objects": sorted(objs),
        "empties": empties,
        "materials": sorted(mats),
        "armatures": armatures,
        "bones": bones,
        "actions": sorted(a.name for a in bpy.data.actions),
    }


def texture_filters():
    """Interpolation of every image texture node: Closest = nearest-neighbour in Godot."""
    return sorted({(n.image.name if n.image else "?", n.interpolation)
                   for m in bpy.data.materials if m.node_tree
                   for n in m.node_tree.nodes if n.type == "TEX_IMAGE"})


def _verify_clips_playable(arm_ob, expected_clips):
    """Play every imported animation clip on arm_ob across start/mid/end frames and check motion."""
    scene = bpy.context.scene
    if arm_ob.animation_data is None:
        arm_ob.animation_data_create()
    # Mute any NLA tracks on imported armature so each action plays in isolation
    for tr in arm_ob.animation_data.nla_tracks:
        tr.mute = True
    by_name = {a.name: a for a in bpy.data.actions}
    missing = []
    static_clips = []
    for cname in expected_clips:
        act = by_name.get(cname)
        if act is None:
            missing.append(cname)
            continue
        arm_ob.animation_data.action = act
        f0, f1 = act.frame_range
        f_mid = 0.5 * (f0 + f1)
        samples = []
        for fr in (int(round(f0)), int(round(f_mid)), int(round(f1))):
            scene.frame_set(fr)
            bpy.context.view_layer.update()
            samples.append([pb.matrix.translation.copy() for pb in arm_ob.pose.bones])
        max_move = 0.0
        for s_a in samples:
            for s_b in samples:
                for pa, pb in zip(s_a, s_b):
                    d = (pa - pb).length
                    if d > max_move:
                        max_move = d
        if max_move < 1e-4:
            static_clips.append(cname)
    return missing, static_clips


def main():
    args = parse()
    out = os.path.abspath(args.out)
    col = bpy.data.collections.get(args.collection)
    if col is None:
        sys.exit(f"export_glb: no collection named {args.collection!r}")

    # Select meshes, armatures, and helper empties (e.g. Muzzle) in the target collection
    for ob in bpy.context.view_layer.objects:
        ob.select_set(False)
    parts = [ob for ob in col.all_objects if ob.type == "MESH"]
    armatures = [ob for ob in col.all_objects if ob.type == "ARMATURE"]
    empties = [ob for ob in col.all_objects if ob.type == "EMPTY"]
    if not parts:
        sys.exit(f"export_glb: no meshes in collection {args.collection!r}")
    for ob in parts + armatures + empties:
        ob.hide_set(False)
    if args.join:
        parts = join_parts(parts, args.join)
    for ob in parts + armatures + empties:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = armatures[0] if armatures else parts[0]

    names = sorted(o.name for o in parts)
    expected_empties = sorted(o.name for o in empties)
    before = stats_for(parts, armatures)
    expected_bones = sorted(b.name for arm in armatures for b in arm.data.bones)
    sockets = {b.name for arm in armatures for b in arm.data.bones if not b.use_deform}
    expected_clips = []
    # Unmute NLA tracks on armatures so glTF exports every named NLA clip cleanly
    for arm in armatures:
        if arm.animation_data:
            arm.animation_data.action = None
            for tr in arm.animation_data.nla_tracks:
                tr.mute = False
                for st in tr.strips:
                    if st.name not in expected_clips:
                        expected_clips.append(st.name)
    expected_clips.sort()

    # images that only stand in for another one in Blender's viewport
    for node in (n for m in bpy.data.materials if m.node_tree for n in m.node_tree.nodes):
        if node.type == "TEX_IMAGE" and node.image and "export_as" in node.image:
            node.image = bpy.data.images[node.image["export_as"]]

    os.makedirs(os.path.dirname(out), exist_ok=True)
    export_kw = dict(
        filepath=out,
        export_format="GLB",
        use_selection=True,
        export_apply=(not armatures),
        export_yup=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    if armatures:
        export_kw.update(
            export_skins=True,
            export_def_bones=False,
            export_rest_position_armature=True,
            export_animations=bool(expected_clips),
            export_animation_mode="NLA_TRACKS",
            export_nla_strips=True,
            export_anim_slide_to_zero=True,
        )
    bpy.ops.export_scene.gltf(**export_kw)

    # Verify: re-import into an empty scene and compare
    bpy.ops.wm.read_homefile(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=out)
    after = stats()
    filters = texture_filters()
    size_kb = os.path.getsize(out) / 1024

    print(f"export_glb: wrote {out} ({size_kb:.0f} KB)")
    print(f"  height {after['height']:.3f} m (blend {before['height']:.3f}) | "
          f"tris {after['tris']} (blend {before['tris']}) | objects {len(after['objects'])}")
    print(f"  materials {after['materials']}")
    print(f"  textures {filters}")
    if expected_empties:
        print(f"  empties {after['empties']} (blend {expected_empties})")
    if expected_bones:
        print(f"  bones {len(after['bones'])} (blend {len(expected_bones)})")
    if expected_clips:
        print(f"  clips {len(after['actions'])}/{len(expected_clips)}: {after['actions']}")

    prims = glb_primitives(out)
    print(f"  surfaces {len(prims)} (draw calls)")

    problems = []
    if args.join and len(prims) > MAX_JOINED_SURFACES:
        problems.append(f"joined mesh has {len(prims)} surfaces, limit {MAX_JOINED_SURFACES}")
    if any("JOINTS_1" in prim["attributes"] for prim in prims):
        problems.append("a surface has a second bone set (more than 4 bones per vertex)")
    if abs(after["height"] - before["height"]) > 0.005:
        problems.append("height changed")
    if after["tris"] != before["tris"]:
        problems.append("triangle count changed")
    if after["objects"] != names:
        problems.append(f"object names changed: {after['objects']} vs {names}")
    if expected_empties:
        missing_e = set(expected_empties) - set(after["empties"])
        if missing_e:
            problems.append(f"missing empties: {sorted(missing_e)}")
    if any(interp != "Closest" for _, interp in filters):
        problems.append("a texture lost nearest-neighbour filtering")
    if expected_bones:
        problems += skin_problems(sockets)
        if len(after["bones"]) != len(expected_bones):
            problems.append(f"bone count changed ({len(after['bones'])} vs {len(expected_bones)})")
        missing_bones = set(expected_bones) - set(after["bones"])
        if missing_bones:
            problems.append(f"missing bones: {sorted(missing_bones)}")
    if expected_clips:
        if not after["armatures"]:
            problems.append("no armature imported for animation playback")
        else:
            missing_c, static_c = _verify_clips_playable(after["armatures"][0], expected_clips)
            if missing_c:
                problems.append(f"missing clips: {missing_c}")
            if static_c:
                problems.append(f"clips showed zero motion on playback: {static_c}")
    if problems:
        sys.exit("export_glb: FAILED: " + "; ".join(problems))
    for src in args.copy:
        dst = os.path.join(os.path.dirname(out), os.path.basename(src))
        shutil.copyfile(src, dst)
        print(f"export_glb: copied {src} -> {dst}")
    print("export_glb: ok")


def stats_for(parts, armatures=()):
    """stats() restricted to the parts being exported (modifiers applied, at rest pose if rigged)."""
    saved_pose_pos = {arm: arm.data.pose_position for arm in armatures}
    for arm in armatures:
        arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    zs, tris = [], 0
    for ob in parts:
        ev = ob.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        zs += [(ob.matrix_world @ v.co).z for v in me.vertices]
        ev.to_mesh_clear()
    for arm, pp in saved_pose_pos.items():
        arm.data.pose_position = pp
    bpy.context.view_layer.update()
    return {"height": max(zs) - min(zs), "tris": tris}


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception:  # Blender exits 0 on an uncaught error; make it fail
        import traceback
        traceback.print_exc()
        sys.exit(1)
