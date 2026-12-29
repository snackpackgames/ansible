"""Signal Mystic: attack (30 frames, 1.25 s). A finger-gun signal shot from the right hand.

The arm is fully extended on frame 13 (0.50 s), just before the battle scene fires the bolt.
"""
from mystic_anim import READY, build_clip, pose

WINDUP = pose(
    hip=(0.0, 0.05, -0.065), hips=(0.0, 0.0, -14.0), spine=(-2.0, 0.0, -6.0), chest=(-2.0, 0.0, -8.0),
    upper=(0.0, 0.0, -6.0), neck=(0.0, 0.0, 10.0), head=(0.0, 0.0, 18.0), coat_front=6.0, coat_back=2.0,
    r_shoulder=(0.0, 0.0, -10.0), r_arm=(14.0, 10.0, -4.0), r_elbow=95.0, r_grip=1.0, r_index=0.3,
    l_arm=(-36.0, -8.0, 0.0), l_elbow=40.0,
)
STRIKE = pose(
    hip=(0.0, -0.07, -0.075), hips=(5.0, 0.0, 12.0), spine=(4.0, 0.0, 6.0), chest=(3.0, 0.0, 8.0),
    upper=(2.0, 0.0, 6.0), neck=(-3.0, 0.0, -10.0), head=(-6.0, 0.0, -18.0), coat_front=2.0, coat_back=16.0,
    r_shoulder=(0.0, 0.0, 12.0), r_arm=(-84.0, 0.0, -30.0), r_elbow=6.0, r_grip=1.0, r_index=0.0,
    l_arm=(18.0, -12.0, 0.0), l_elbow=45.0, l_grip=0.8, l_index=0.8,
)
KICK = pose(STRIKE, hip=(0.0, -0.045, -0.07), r_arm=(-92.0, 0.0, -28.0), r_elbow=16.0, upper=(-1.0, 0.0, 4.0),
            head=(-3.0, 0.0, -14.0), coat_back=9.0)


def build():
    return build_clip("attack", [(1, READY, ""), (8, WINDUP, "smooth"), (13, STRIKE, "snap"),
                                 (15, KICK, "ease_out"), (20, STRIKE, "smooth"), (31, READY, "smooth")])
