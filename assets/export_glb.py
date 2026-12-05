"""Export a model collection to GLB for the Godot client, then verify the file.

Run headless from the repo root:
  blender -b assets/mystic/signal_mystic.blend --python assets/export_glb.py --
      --out client/assets/characters/signal_mystic/signal_mystic.glb [--collection Model]
      [--copy assets/mystic/textures/T_SignalMystic_Regions.png ...]
  (one command; wrapped here for reading)

The export applies modifiers (Mirror, Solidify), keeps object names, embeds the textures
and keeps their nearest-neighbour sampling. The GLB is then re-imported into an empty
scene and checked: height, triangle count, objects, materials and texture filtering.
Exits non-zero if the export or any check fails, so it can gate CI or a pre-PR step.
--copy puts extra files the game needs beside the GLB (the palette region map and the
reference palette resource), keeping their names.
"""
import argparse
import os
import shutil
import sys

import bpy


def parse():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", required=True, help="GLB path to write")
    ap.add_argument("--collection", default="Model", help="collection holding the parts")
    ap.add_argument("--copy", nargs="*", default=[], help="extra files to copy beside the GLB")
    return ap.parse_args(argv)


def stats():
    """Height, triangles, objects and materials of every mesh in the current scene."""
    dg = bpy.context.evaluated_depsgraph_get()
    zs, tris, objs, mats = [], 0, [], set()
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH":
            continue
        ev = ob.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        zs += [(ob.matrix_world @ v.co).z for v in me.vertices]
        mats.update(m.name for m in me.materials if m)
        ev.to_mesh_clear()
        objs.append(ob.name)
    return {"height": max(zs) - min(zs) if zs else 0.0, "tris": tris,
            "objects": sorted(objs), "materials": sorted(mats)}


def texture_filters():
    """Interpolation of every image texture node: Closest = nearest-neighbour in Godot."""
    return sorted({(n.image.name if n.image else "?", n.interpolation)
                   for m in bpy.data.materials if m.node_tree
                   for n in m.node_tree.nodes if n.type == "TEX_IMAGE"})


def main():
    args = parse()
    out = os.path.abspath(args.out)
    col = bpy.data.collections.get(args.collection)
    if col is None:
        sys.exit(f"export_glb: no collection named {args.collection!r}")

    # select exactly the collection's meshes
    for ob in bpy.context.view_layer.objects:
        ob.select_set(False)
    parts = [ob for ob in col.all_objects if ob.type == "MESH"]
    for ob in parts:
        ob.hide_set(False)
        ob.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    names = sorted(o.name for o in parts)  # objects die when the empty scene loads
    before = stats_for(parts)

    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True,
                              export_materials="EXPORT", export_image_format="AUTO")

    # verify: re-import into an empty scene and compare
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

    problems = []
    if abs(after["height"] - before["height"]) > 0.005:
        problems.append("height changed")
    if after["tris"] != before["tris"]:
        problems.append("triangle count changed")
    if after["objects"] != names:
        problems.append("object names changed")
    if any(interp != "Closest" for _, interp in filters):
        problems.append("a texture lost nearest-neighbour filtering")
    if problems:
        sys.exit("export_glb: FAILED: " + "; ".join(problems))
    for src in args.copy:
        dst = os.path.join(os.path.dirname(out), os.path.basename(src))
        shutil.copyfile(src, dst)
        print(f"export_glb: copied {src} -> {dst}")
    print("export_glb: ok")


def stats_for(parts):
    """stats() restricted to the parts being exported (modifiers applied, as exported)."""
    dg = bpy.context.evaluated_depsgraph_get()
    zs, tris = [], 0
    for ob in parts:
        ev = ob.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        zs += [(ob.matrix_world @ v.co).z for v in me.vertices]
        ev.to_mesh_clear()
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
