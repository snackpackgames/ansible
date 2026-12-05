"""Render the model through orthographic cameras that match the turnaround sheet
crops exactly, and composite them over the reference images for review.

Run inside Blender: exec(open(path).read()). Writes refs/compare.png.
Every scene setting it changes is restored afterwards.
"""
import math
import os

import bpy
import numpy as np

REF_DIR = os.path.dirname(os.path.abspath(__file__)) if "__file__" in dir() else None
REF_DIR = REF_DIR or os.path.join(os.path.dirname(bpy.data.filepath), "refs")  # exec'd: no __file__

# Sheet geometry (pixels in the original 2752x1536 sheet, rows top-down)
Y0, Y1 = 100, 1500
FEET, HEIGHT_PX, H_M = 1454, 1300, 2.30
MPP = H_M / HEIGHT_PX
SCALE = 0.5  # render at half the crop resolution
VIEWS = {  # name: (x0, x1, body-centre x, camera location fn, rotation deg)
    "front": (0, 1190, 634),
    "side": (1190, 1740, 1410),
    "back": (1720, 2752, 2201),
}
MODEL_COLLECTIONS = {"Blockout", "Model"}


def _load(path):
    im = bpy.data.images.load(path, check_existing=False)
    w, h = im.size
    px = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    bpy.data.images.remove(im)
    return px.reshape(h, w, 4)  # bottom-up


def _camera_for(view, cw, ch, x0, cx):
    horiz = (x0 + cw / 2 - cx) * MPP
    z = (FEET - (Y0 + ch / 2)) * MPP
    if view == "front":
        loc, rot = (horiz, -20.0, z), (90, 0, 0)
    elif view == "side":
        loc, rot = (20.0, horiz, z), (90, 0, 90)
    else:
        loc, rot = (-horiz, 20.0, z), (90, 0, 180)
    return loc, tuple(math.radians(a) for a in rot)


def run(alpha=0.6, out_name="compare.png"):
    scene = bpy.context.scene
    r = scene.render
    saved = dict(
        engine=r.engine, rx=r.resolution_x, ry=r.resolution_y, pct=r.resolution_percentage,
        film=r.film_transparent, fp=r.filepath, cam=scene.camera,
        fmt=r.image_settings.file_format, cm=r.image_settings.color_mode,
    )
    shading = scene.display.shading
    saved_shading = (shading.light, shading.color_type, shading.show_object_outline)
    hidden = []
    for ob in scene.objects:
        in_model = any(c.name in MODEL_COLLECTIONS for c in ob.users_collection)
        if ob.type in {"MESH", "CURVE", "EMPTY"} and not in_model and not ob.hide_render:
            ob.hide_render = True
            hidden.append(ob)

    cam_data = bpy.data.cameras.new("_cmp_cam")
    cam_data.type = "ORTHO"
    cam = bpy.data.objects.new("_cmp_cam", cam_data)
    scene.collection.objects.link(cam)
    tmp = os.path.join(REF_DIR, "_cmp_tmp.png")
    tiles_overlay, tiles_model = [], []
    try:
        try:
            r.engine = "BLENDER_WORKBENCH"
        except TypeError:
            pass
        shading.light = "STUDIO"
        shading.color_type = "MATERIAL"
        shading.show_object_outline = True
        r.film_transparent = True
        r.resolution_percentage = 100
        r.image_settings.file_format = "PNG"
        r.image_settings.color_mode = "RGBA"
        scene.camera = cam
        for view, (x0, x1, cx) in VIEWS.items():
            cw, ch = x1 - x0, Y1 - Y0
            ref = _load(os.path.join(REF_DIR, f"signal_mystic_ref_{view}.png"))
            rw, rh = int(cw * SCALE), int(ch * SCALE)
            # nearest-neighbour downscale of the reference
            ys = (np.arange(rh) / SCALE).astype(int)
            xs = (np.arange(rw) / SCALE).astype(int)
            ref = ref[ys][:, xs]
            r.resolution_x, r.resolution_y = rw, rh
            cam_data.ortho_scale = max(cw, ch) * MPP
            cam.location, cam.rotation_euler = _camera_for(view, cw, ch, x0, cx)
            r.filepath = tmp
            bpy.ops.render.render(write_still=True)
            mdl = _load(tmp)
            a = mdl[..., 3:4] * alpha
            over = ref.copy()
            over[..., :3] = ref[..., :3] * (1 - a) + mdl[..., :3] * a
            bg = np.full_like(mdl, 0.12)
            bg[..., :3] = bg[..., :3] * (1 - mdl[..., 3:4]) + mdl[..., :3] * mdl[..., 3:4]
            bg[..., 3] = 1
            over[..., 3] = 1
            tiles_overlay.append(over)
            tiles_model.append(bg)
    finally:
        r.engine = saved["engine"]
        r.resolution_x, r.resolution_y, r.resolution_percentage = saved["rx"], saved["ry"], saved["pct"]
        r.film_transparent, r.filepath, scene.camera = saved["film"], saved["fp"], saved["cam"]
        r.image_settings.file_format, r.image_settings.color_mode = saved["fmt"], saved["cm"]
        shading.light, shading.color_type, shading.show_object_outline = saved_shading
        for ob in hidden:
            ob.hide_render = False
        bpy.data.objects.remove(cam)
        bpy.data.cameras.remove(cam_data)
        if os.path.exists(tmp):
            os.remove(tmp)

    gap = np.full((tiles_overlay[0].shape[0], 6, 4), 1.0, dtype=np.float32)
    def row(tiles):
        parts = []
        for t in tiles:
            parts += [t, gap]
        return np.concatenate(parts[:-1], axis=1)
    top, bottom = row(tiles_overlay), row(tiles_model)
    hgap = np.full((6, top.shape[1], 4), 1.0, dtype=np.float32)
    sheet = np.concatenate([bottom, hgap, top], axis=0)  # bottom-up: overlay row on top
    H, W = sheet.shape[:2]
    out = bpy.data.images.new("_cmp_out", W, H, alpha=False)
    out.pixels.foreach_set(sheet.ravel())
    path = os.path.join(REF_DIR, out_name)
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    print("compare written:", path, W, H)
    return path


run()
