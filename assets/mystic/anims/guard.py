"""Signal Mystic: guard loop (48 frames, 2.0 s). Heavy sleeves crossed in front of the CRT."""
import math

from mystic_anim import GUARD, build_clip

FRAMES = 48


def brace(frame, d):
    s = math.sin(2.0 * math.pi * (frame - 1) / FRAMES)
    d = dict(d)
    d["hip"] = (d["hip"][0], d["hip"][1], d["hip"][2] + 0.006 * s)
    d["upper"] = (d["upper"][0] - 1.0 * s, 0.0, d["upper"][2])
    d["coat_back"] += 1.5 * s
    return d


def build():
    return build_clip("guard", [(1, GUARD, "linear"), (FRAMES + 1, GUARD, "linear")], loop=True,
                      wobble=brace, sheet=[1, 13, 25, 37, 49])
