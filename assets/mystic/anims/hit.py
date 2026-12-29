"""Signal Mystic: hit reaction (16 frames, 0.67 s). Rocked back from the chest, then recovers."""
from mystic_anim import READY, build_clip, pose

ROCKED = pose(
    hip=(0.0, 0.07, -0.06), hips=(-6.0, 0.0, 6.0), spine=(-6.0, 0.0, 4.0), chest=(-7.0, 0.0, 5.0),
    upper=(-5.0, 0.0, 3.0), neck=(-8.0, 0.0, 4.0), head=(-16.0, 8.0, 12.0), coat_front=16.0, coat_back=2.0,
    l_arm=(-40.0, -26.0, 0.0), l_elbow=40.0, l_grip=0.1, l_index=0.1,
    r_arm=(-34.0, 26.0, 0.0), r_elbow=36.0, r_grip=0.1, r_index=0.1,
)
REBOUND = pose(hip=(0.0, 0.0, -0.075), hips=(7.0, 0.0, -2.0), spine=(5.0, 0.0, 0.0), neck=(4.0, 0.0, 0.0),
               head=(8.0, -3.0, -4.0), coat_front=1.0, coat_back=9.0)


def build():
    return build_clip("hit", [(1, READY, ""), (4, ROCKED, "ease_out"), (10, REBOUND, "smooth"),
                              (17, READY, "smooth")])
