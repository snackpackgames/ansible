"""Render Front and Side orthographic views of Model Y33-H4W with a 5 cm grid
and joint dots from joints.json for user approval before building bones.

Run headless:
  blender -b assets/yeehaw/model_y33_h4w.blend --python assets/yeehaw/refs/render_joints_preview.py
"""
import json
import math
import os

import bpy
import numpy as np

BASE_DIR = os.path.dirname(os.path.abspath(__file__)) if "__file__" in dir() else os.path.join(
    os.path.dirname(bpy.data.filepath), "refs"
)
CHAR_DIR = os.path.dirname(BASE_DIR)
JOINTS_PATH = os.path.join(CHAR_DIR, "joints.json")
OUT_PATH = os.path.join(BASE_DIR, "joints_preview.png")

# Framing in metres: Z from -0.10 to 2.25 (height 2.35 m), horizontal span +/- 0.85 m (width 1.70 m)
Z_MIN, Z_MAX = -0.10, 2.25
H_HALF = 0.85
PPM = 360  # pixels per metre -> 612 x 846 per tile (18 px per 5 cm grid cell)
W_PX = int(round(2 * H_HALF * PPM))
H_PX = int(round((Z_MAX - Z_MIN) * PPM))


def _load_rgba(path):
    im = bpy.data.images.load(path, check_existing=False)
    w, h = im.size
    px = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    bpy.data.images.remove(im)
    return px.reshape(h, w, 4)  # bottom-up (row 0 = Z_MIN)


def _draw_line(img, x0, y0, x1, y1, color, thickness=2):
    h, w = img.shape[:2]
    steps = max(int(math.hypot(x1 - x0, y1 - y0) * 2), 1)
    xs = np.linspace(x0, x1, steps)
    ys = np.linspace(y0, y1, steps)
    r = thickness // 2
    for dx in range(-r, r + 1):
        for dy in range(-r, r + 1):
            ix = np.clip(np.round(xs + dx).astype(int), 0, w - 1)
            iy = np.clip(np.round(ys + dy).astype(int), 0, h - 1)
            img[iy, ix, :3] = color


def _draw_dot(img, cx, cy, radius, fill, outline=(0.05, 0.05, 0.05)):
    h, w = img.shape[:2]
    y0, y1 = max(int(cy - radius - 2), 0), min(int(cy + radius + 3), h)
    x0, x1 = max(int(cx - radius - 2), 0), min(int(cx + radius + 3), w)
    yy, xx = np.mgrid[y0:y1, x0:x1]
    d2 = (xx - cx) ** 2 + (yy - cy) ** 2
    out_m = d2 <= (radius + 1.6) ** 2
    in_m = d2 <= radius ** 2
    img[y0:y1, x0:x1, :3][out_m] = outline
    img[y0:y1, x0:x1, :3][in_m] = fill


def _draw_diamond(img, cx, cy, radius, fill, outline=(0.05, 0.05, 0.05)):
    h, w = img.shape[:2]
    y0, y1 = max(int(cy - radius - 2), 0), min(int(cy + radius + 3), h)
    x0, x1 = max(int(cx - radius - 2), 0), min(int(cx + radius + 3), w)
    yy, xx = np.mgrid[y0:y1, x0:x1]
    md = np.abs(xx - cx) + np.abs(yy - cy)
    img[y0:y1, x0:x1, :3][md <= radius + 2.0] = outline
    img[y0:y1, x0:x1, :3][md <= radius] = fill


def _world_to_px(view, pt):
    x, y, z = pt
    u = x if view == "front" else y
    px = (u + H_HALF) * PPM
    py = (z - Z_MIN) * PPM
    return px, py


def _add_grid(bg):
    h, w = bg.shape[:2]
    # 5 cm minor grid, 25 cm major grid, bold 0 axes
    for k in range(-20, 21):
        m = k * 0.05
        if abs(m) > H_HALF + 1e-6:
            continue
        ix = int(round((m + H_HALF) * PPM))
        if 0 <= ix < w:
            if k == 0:
                bg[:, max(ix - 1, 0):min(ix + 2, w), :3] = (0.34, 0.36, 0.40)
            elif k % 5 == 0:
                bg[:, ix, :3] = (0.24, 0.25, 0.28)
            else:
                bg[:, ix, :3] = (0.17, 0.18, 0.20)
    for k in range(-2, 50):
        z = k * 0.05
        if z < Z_MIN - 1e-6 or z > Z_MAX + 1e-6:
            continue
        iy = int(round((z - Z_MIN) * PPM))
        if 0 <= iy < h:
            if k == 0:
                bg[max(iy - 1, 0):min(iy + 2, h), :, :3] = (0.45, 0.32, 0.28)
            elif k % 5 == 0:
                bg[iy, :, :3] = (0.24, 0.25, 0.28)
            else:
                bg[iy, :, :3] = (0.17, 0.18, 0.20)
    # 25 cm ruler tick marks along left edge (bright bars every 0.25 m, double at 0.0, 1.0, 2.0 m)
    for k in range(0, 10):
        z = k * 0.25
        iy = int(round((z - Z_MIN) * PPM))
        if 1 <= iy < h - 1:
            tw = 18 if (k % 4 == 0) else 10
            col = (0.85, 0.85, 0.85) if (k % 4 == 0) else (0.55, 0.55, 0.55)
            bg[iy - 1:iy + 2, 0:tw, :3] = col


def render():
    with open(JOINTS_PATH, "r", encoding="utf-8") as f:
        spec = json.load(f)
    joints = spec["joints"]
    bones = spec["bones"]

    scene = bpy.context.scene
    r = scene.render
    shading = scene.display.shading
    model_col = bpy.data.collections.get("Model")
    model_objs = set(model_col.objects) if model_col else set()

    for ob in scene.objects:
        if ob.type in {"MESH", "CURVE", "EMPTY"}:
            ob.hide_render = ob not in model_objs

    cam_data = bpy.data.cameras.new("_joint_cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(2 * H_HALF, Z_MAX - Z_MIN)
    cam = bpy.data.objects.new("_joint_cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    r.engine = "BLENDER_WORKBENCH"
    shading.light = "STUDIO"
    shading.color_type = "TEXTURE"
    shading.show_object_outline = True
    r.film_transparent = True
    r.resolution_x = W_PX
    r.resolution_y = H_PX
    r.resolution_percentage = 100
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGBA"

    tmp = os.path.join(BASE_DIR, "_joint_tmp.png")
    zc = (Z_MIN + Z_MAX) / 2.0
    tiles = []
    for view in ("front", "side"):
        if view == "front":
            cam.location = (0.0, -10.0, zc)
            cam.rotation_euler = (math.radians(90.0), 0.0, 0.0)
        else:
            cam.location = (10.0, 0.0, zc)
            cam.rotation_euler = (math.radians(90.0), 0.0, math.radians(90.0))
        r.filepath = tmp
        bpy.ops.render.render(write_still=True)
        mdl = _load_rgba(tmp)

        canvas = np.full((H_PX, W_PX, 4), (0.12, 0.13, 0.14, 1.0), dtype=np.float32)
        _add_grid(canvas)
        a = mdl[..., 3:4] * 0.85  # slight translucency so internal joints & 5cm grid read clearly
        canvas[..., :3] = canvas[..., :3] * (1.0 - a) + mdl[..., :3] * a

        # Draw bone segments
        for b in bones:
            if view == "side" and b["name"].startswith("Right"):
                continue  # avoid duplicate overlapping right-side lines in side view
            h_pt = joints[b["head"]]
            if "tail" in b:
                t_pt = joints[b["tail"]]
            else:
                off = b["tail_offset"]
                t_pt = [h_pt[0] + off[0], h_pt[1] + off[1], h_pt[2] + off[2]]
            x0, y0 = _world_to_px(view, h_pt)
            x1, y1 = _world_to_px(view, t_pt)
            if b["name"].startswith("Socket_"):
                col = (1.0, 0.88, 0.15)
            elif b["name"].startswith("Left"):
                col = (0.30, 0.98, 0.55)
            elif b["name"].startswith("Right"):
                col = (1.0, 0.38, 0.78)
            else:
                col = (0.25, 0.90, 1.0)
            _draw_line(canvas, x0, y0, x1, y1, col, thickness=3)

        # Draw joint dots
        for jname, pt in joints.items():
            if view == "side" and jname.startswith("Right"):
                continue
            cx, cy = _world_to_px(view, pt)
            if jname.startswith("Socket_"):
                _draw_diamond(canvas, cx, cy, 7.5, (1.0, 0.90, 0.10))
            elif jname.endswith("Tip"):
                _draw_dot(canvas, cx, cy, 4.0, (0.92, 0.92, 0.92))
            elif jname.startswith("Left"):
                _draw_dot(canvas, cx, cy, 6.0, (0.25, 1.0, 0.50))
            elif jname.startswith("Right"):
                _draw_dot(canvas, cx, cy, 6.0, (1.0, 0.35, 0.75))
            else:
                _draw_dot(canvas, cx, cy, 6.5, (0.20, 0.92, 1.0))

        tiles.append(canvas)

    if os.path.exists(tmp):
        os.remove(tmp)
    gap = np.full((H_PX, 6, 4), (0.85, 0.85, 0.85, 1.0), dtype=np.float32)
    sheet = np.concatenate([tiles[0], gap, tiles[1]], axis=1)
    H, W = sheet.shape[:2]
    out = bpy.data.images.new("_joints_out", W, H, alpha=False)
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = OUT_PATH
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    print(f"joints_preview written: {OUT_PATH} ({W}x{H}, 5 cm grid = {int(round(0.05 * PPM))} px)")


render()
