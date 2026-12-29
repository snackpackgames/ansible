"""Signal Mystic: skill (36 frames, 1.5 s). Gathers the signal, then broadcasts it arms wide.

The arms open on frame 13 (0.50 s), matching the attack clip's release.
"""
from mystic_anim import READY, build_clip, pose

GATHER = pose(
    hip=(0.0, 0.03, -0.105), hips=(9.0, 0.0, 0.0), spine=(6.0, 0.0, 0.0), chest=(6.0, 0.0, 0.0),
    upper=(4.0, 0.0, 0.0), neck=(5.0, 0.0, 0.0), head=(10.0, 0.0, 0.0), coat_front=11.0, coat_back=4.0,
    l_arm=(-38.0, 0.0, -20.0), l_elbow=98.0, l_grip=0.9, l_index=0.9,
    r_arm=(-38.0, 0.0, 20.0), r_elbow=98.0, r_grip=0.9, r_index=0.9,
)
BROADCAST = pose(
    hip=(0.0, -0.02, -0.02), hips=(-3.0, 0.0, 0.0), spine=(-4.0, 0.0, 0.0), chest=(-5.0, 0.0, 0.0),
    upper=(-4.0, 0.0, 0.0), neck=(-4.0, 0.0, 0.0), head=(-12.0, 0.0, 0.0), coat_front=14.0, coat_back=16.0,
    l_shoulder=(0.0, -14.0, 0.0), l_arm=(-30.0, -58.0, 0.0), l_elbow=34.0, l_grip=0.0, l_index=0.0,
    r_shoulder=(0.0, 14.0, 0.0), r_arm=(-30.0, 58.0, 0.0), r_elbow=34.0, r_grip=0.0, r_index=0.0,
)
HOLD = pose(BROADCAST, hip=(0.0, -0.015, -0.03), head=(-9.0, 0.0, 0.0), l_arm=(-32.0, -62.0, 0.0),
            r_arm=(-32.0, 62.0, 0.0), coat_front=8.0, coat_back=9.0)


def build():
    return build_clip("skill", [(1, READY, ""), (9, GATHER, "smooth"), (13, BROADCAST, "snap"),
                                (24, HOLD, "ease_out"), (37, READY, "smooth")])
