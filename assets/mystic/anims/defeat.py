"""Signal Mystic: defeat (44 frames, 1.83 s, holds its last frame). Drops to both knees and
powers down, slumped forward with the arms hanging."""
from mystic_anim import READY, build_clip, pose

STAGGER = pose(
    hip=(0.0, 0.06, -0.07), hips=(-7.0, 0.0, 5.0), spine=(-6.0, 0.0, 3.0), chest=(-7.0, 0.0, 3.0),
    neck=(-6.0, 0.0, 0.0), head=(-18.0, 6.0, 10.0), coat_front=12.0, coat_back=2.0,
    l_arm=(-34.0, -24.0, 0.0), l_elbow=34.0, l_grip=0.1, l_index=0.1,
    r_arm=(-28.0, 24.0, 0.0), r_elbow=30.0, r_grip=0.1, r_index=0.1,
)
# Kneeling: shins back, up on the toes, feet drawn in under the coat
KNEES = dict(l_foot=(-0.07, 0.32, 0.20), l_pitch=62.0, r_foot=(0.07, 0.32, 0.20), r_pitch=62.0)
DROP = pose(
    hip=(0.0, 0.0, -0.43), hips=(4.0, 0.0, 0.0), spine=(4.0, 0.0, 0.0), chest=(4.0, 0.0, 0.0),
    neck=(4.0, 0.0, 0.0), head=(4.0, 0.0, 0.0), coat_front=26.0, coat_back=40.0,
    l_arm=(-26.0, -30.0, 0.0), l_elbow=50.0, r_arm=(-26.0, 30.0, 0.0), r_elbow=50.0, **KNEES,
)
# Halfway down, heels already up so the toes clear the ground
BUCKLE = pose(DROP, hip=(0.0, 0.03, -0.24), coat_front=20.0, coat_back=22.0, l_foot=(-0.03, 0.16, 0.16),
              l_pitch=34.0, r_foot=(0.03, 0.16, 0.16), r_pitch=34.0)
SLUMP = pose(
    DROP, hips=(14.0, 0.0, 0.0), spine=(9.0, 0.0, 3.0), chest=(9.0, 0.0, 3.0), upper=(5.0, 0.0, 0.0),
    neck=(12.0, 0.0, 0.0), head=(24.0, 6.0, 0.0), coat_front=34.0, coat_back=32.0,
    l_arm=(-40.0, -14.0, 0.0), l_elbow=58.0, r_arm=(-40.0, 14.0, 0.0), r_elbow=58.0,
)
SETTLE = pose(SLUMP, head=(29.0, 9.0, 0.0), coat_back=30.0)


def build():
    return build_clip("defeat", [(1, READY, ""), (7, STAGGER, "ease_out"), (13, BUCKLE, "ease_in"), (18, DROP, "linear"),
                                 (30, SLUMP, "smooth"), (44, SETTLE, "ease_out")],
                      planted=lambda f: f <= 7 or f >= 18)
