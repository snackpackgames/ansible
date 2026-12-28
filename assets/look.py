"""Render the open model to a PNG for review: the headless stand-in for blender-mcp's `look`.

Run from the repo root (never saves the .blend):
  blender -b assets/<name>/<name>.blend --python assets/look.py -- --out <file>.png
      [--view front side back three_quarter] [--objects SM_Head SM_Neck]
      [--shading texture|solid] [--size 768]
Views are orthographic and share one scale, side by side in the order given. The model faces -Y
and `side` looks at its left (+X), like the reference sheets. --objects frames and shows only
those parts. `solid` drops textures to judge shape and topology.
"""
import argparse
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Euler, Vector

VIEWS = {"front": (90, 0), "side": (90, 90), "back": (90, 180), "three_quarter": (75, 35)}


def parse():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", required=True)
    ap.add_argument("--view", nargs="+", choices=list(VIEWS), default=["front", "side"])
    ap.add_argument("--objects", nargs="+", default=[])
    ap.add_argument("--collection", default="Model")
    ap.add_argument("--shading", choices=("texture", "solid"), default="texture")
    ap.add_argument("--size", type=int, default=768, help="pixels per view")
    return ap.parse_args(argv)


def main():
    a = parse()
    if a.collection not in bpy.data.collections:
        sys.exit(f"look: no collection {a.collection!r}")
    parts = [o for o in bpy.data.collections[a.collection].all_objects if o.type == "MESH"]
    missing = set(a.objects) - {o.name for o in parts}
    if missing:
        sys.exit(f"look: not in {a.collection}: {sorted(missing)}; have {sorted(o.name for o in parts)}")
    shown = [o for o in parts if not a.objects or o.name in a.objects]
    if not shown:
        sys.exit("look: nothing to render")

    scene, r = bpy.context.scene, bpy.context.scene.render
    for o in scene.objects:
        o.hide_render = o not in shown
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in shown:
        ev = o.evaluated_get(dg)
        pts += [ev.matrix_world @ v.co for v in ev.to_mesh().vertices]
        ev.to_mesh_clear()
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    centre, reach = (lo + hi) / 2, (hi - lo).length

    cam = bpy.data.objects.new("_look", bpy.data.cameras.new("_look"))
    cam.data.type, cam.data.clip_end = "ORTHO", reach * 4 + 10
    scene.collection.objects.link(cam)
    scene.camera = cam
    turns = [Euler((math.radians(VIEWS[v][0]), 0, math.radians(VIEWS[v][1]))) for v in a.view]
    # widest half-extent over the chosen views, so every tile has the same scale
    half = max(abs(c) for t in turns for p in pts
               for c in (t.to_matrix().transposed() @ (p - centre)).xy)
    cam.data.ortho_scale = half * 2 * 1.06

    r.engine = "BLENDER_WORKBENCH"
    sh = scene.display.shading
    sh.light, sh.show_object_outline, sh.show_cavity = "STUDIO", True, a.shading == "solid"
    sh.color_type = "TEXTURE" if a.shading == "texture" else "SINGLE"
    r.film_transparent = False
    r.resolution_x = r.resolution_y = a.size
    r.resolution_percentage = 100
    r.image_settings.file_format, r.image_settings.color_mode = "PNG", "RGBA"
    tiles = []
    with tempfile.TemporaryDirectory() as tmp:
        for i, t in enumerate(turns):
            cam.rotation_euler = t
            cam.location = centre + t.to_matrix() @ Vector((0, 0, reach + 2))
            r.filepath = os.path.join(tmp, f"{i}.png")
            bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(r.filepath)
            px = np.empty(a.size * a.size * 4, dtype=np.float32)
            im.pixels.foreach_get(px)
            tiles.append(px.reshape(a.size, a.size, 4))
    sheet = np.concatenate(tiles, axis=1)
    out = bpy.data.images.new("_sheet", sheet.shape[1], a.size, alpha=True)
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw, out.file_format = os.path.abspath(a.out), "PNG"
    os.makedirs(os.path.dirname(out.filepath_raw), exist_ok=True)
    out.save()
    print(f"look: {out.filepath_raw} | {' '.join(a.view)} | {cam.data.ortho_scale / a.size * 100:.2f} cm/px")


main()
