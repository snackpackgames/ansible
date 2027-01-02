"""Signal Mystic: idle loop (48 frames, 2.0 s). Slow breathing, a drifting CRT, coat sway."""
import math

from mystic_anim import READY, build_clip

FRAMES = 48


def breathe(frame, d):
    ph = 2.0 * math.pi * (frame - 1) / FRAMES
    up, lag = math.sin(ph), math.sin(ph - 0.7)
    d = dict(d)
    d["hip"] = (0.006 * lag, 0.0, d["hip"][2] + 0.010 * up)
    d["upper"] = (d["upper"][0] - 1.5 * up, 0.0, d["upper"][2])
    d["head"] = (d["head"][0] + 1.5 * lag, 2.0 * lag, 6.0 * math.sin(ph - 0.3))
    for s in "lr":
        x, y, z = d[f"{s}_arm"]
        d[f"{s}_arm"] = (x - 2.0 * lag, y, z)
        d[f"{s}_elbow"] += 3.0 * lag
    d["coat_front"] += 1.5 * lag
    d["coat_back"] += 2.5 * lag
    return d


def build():
    return build_clip("idle", [(1, READY, "linear"), (FRAMES + 1, READY, "linear")], loop=True,
                      wobble=breathe, sheet=[1, 13, 25, 37, 49])
