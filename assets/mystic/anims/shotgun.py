"""Signal Mystic: the six battle clips again, two-handed, for the signal shotgun.

He stands side-on with the left foot and shoulder forward, so the left hand reaches the pump.
Poses place the gun and IK brings both hands to it; see mystic_anim.py. Clips are named
shotgun_<clip>, and each matches the length and timing of its one-handed counterpart, except that
the attack also racks the pump (36 frames, 1.5 s; the shot is on frame 13 like the revolver's).
"""
import math

from mystic_anim import READY, build_clip, pose

STANCE = dict(l_foot=(0.03, -0.10, 0.0), r_foot=(-0.04, 0.12, 0.0))
LOW_READY = dict(
    READY, hip=(0.0, 0.0, -0.05), hips=(3.0, 0.0, -14.0), spine=(2.0, 0.0, -6.0), chest=(2.0, 0.0, -7.0),
    upper=(1.0, 0.0, -6.0), head=(-3.0, 0.0, 22.0), coat_front=7.0, l_shoulder=(0.0, 0.0, -10.0), **STANCE,
    gun=(-0.25, -0.46, 1.03), aim=(25.0, -20.0, -2.0), rack=0.0, l_roll=0.0,
)
GUARD = pose(
    LOW_READY, hip=(0.0, 0.03, -0.09), hips=(6.0, 0.0, -10.0), spine=(4.0, 0.0, -4.0), chest=(4.0, 0.0, -4.0),
    neck=(3.0, 0.0, 0.0), head=(4.0, 0.0, 14.0), coat_front=16.0, coat_back=5.0,
    gun=(-0.26, -0.50, 1.02), aim=(41.0, 2.0, 4.0), l_roll=-5.0,
)
AIM = pose(
    LOW_READY, hip=(0.0, -0.03, -0.075), hips=(4.0, 0.0, -20.0), spine=(3.0, 0.0, -8.0), chest=(2.0, 0.0, -9.0),
    upper=(1.0, 0.0, -8.0), head=(-4.0, 0.0, 40.0), l_shoulder=(0.0, 0.0, -14.0),
    gun=(-0.24, -0.43, 1.09), aim=(0.0, 0.0, 0.0), r_index=1.0,
)
KICK = pose(
    AIM, hip=(0.0, 0.01, -0.085), hips=(-2.0, 0.0, -22.0), spine=(-3.0, 0.0, -9.0), chest=(-4.0, 0.0, -10.0),
    head=(2.0, 0.0, 40.0), coat_front=22.0, coat_back=2.0, gun=(-0.24, -0.36, 1.13), aim=(0.0, 17.0, 0.0),
)


def _sway(frames, height, pitch):
    def wobble(frame, d):
        ph = 2.0 * math.pi * (frame - 1) / frames
        up, lag = math.sin(ph), math.sin(ph - 0.7)
        d = dict(d)
        d["hip"] = (d["hip"][0], d["hip"][1], d["hip"][2] + height * up)
        d["upper"] = (d["upper"][0] - 1.2 * up, 0.0, d["upper"][2])
        d["head"] = (d["head"][0] + 1.2 * lag, d["head"][1], d["head"][2] + 3.0 * lag)
        d["gun"] = (d["gun"][0], d["gun"][1], d["gun"][2] + height * 1.3 * lag)
        d["aim"] = (d["aim"][0], d["aim"][1] + pitch * lag, d["aim"][2])
        d["coat_back"] += 2.0 * lag
        return d
    return wobble


def idle():
    return build_clip("shotgun_idle", [(1, LOW_READY, "linear"), (49, LOW_READY, "linear")], loop=True,
                      wobble=_sway(48, 0.010, 1.5), sheet=[1, 13, 25, 37, 49])


def guard():
    return build_clip("shotgun_guard", [(1, GUARD, "linear"), (49, GUARD, "linear")], loop=True,
                      wobble=_sway(48, 0.006, 0.8), sheet=[1, 13, 25, 37, 49])


def attack():
    racked = pose(AIM, rack=1.0, gun=(-0.24, -0.43, 1.08), aim=(4.0, 5.0, 0.0), r_index=0.0)
    return build_clip("shotgun_attack", [
        (1, LOW_READY, ""), (10, AIM, "smooth"), (13, AIM, "linear"), (15, KICK, "snap"), (20, AIM, "smooth"),
        (24, racked, "snap"), (28, pose(racked, rack=0.0), "snap"), (37, LOW_READY, "smooth")])


def skill():
    """Pulls the gun in tight, then thrusts it out high and racks the pump: a signal flare of a shot."""
    gather = pose(LOW_READY, hip=(0.0, 0.03, -0.12), hips=(8.0, 0.0, -10.0), spine=(5.0, 0.0, -4.0), chest=(5.0, 0.0, -4.0),
                  head=(8.0, 0.0, 14.0), coat_front=20.0, gun=(-0.28, -0.46, 0.99), aim=(39.0, 3.0, 0.0), l_roll=-4.0)
    raised = pose(LOW_READY, hip=(0.0, -0.02, -0.03), hips=(-3.0, 0.0, -16.0), spine=(-4.0, 0.0, -6.0),
                  chest=(-5.0, 0.0, -7.0), upper=(-4.0, 0.0, -6.0), head=(-14.0, 0.0, 26.0), coat_front=14.0,
                  coat_back=14.0, gun=(-0.27, -0.50, 1.33), aim=(10.0, 23.0, 0.0), r_index=1.0)
    return build_clip("shotgun_skill", [
        (1, LOW_READY, ""), (9, gather, "smooth"), (13, raised, "snap"), (18, pose(raised, rack=1.0), "snap"),
        (23, raised, "snap"), (37, LOW_READY, "smooth")])


def hit():
    rocked = pose(LOW_READY, hip=(0.0, 0.07, -0.07), hips=(-6.0, 0.0, -8.0), spine=(-6.0, 0.0, -3.0),
                  chest=(-7.0, 0.0, -3.0), upper=(-4.0, 0.0, -4.0), neck=(-6.0, 0.0, 4.0), head=(-14.0, 8.0, 24.0),
                  coat_front=16.0, coat_back=2.0, gun=(-0.28, -0.36, 1.10), aim=(31.0, 9.0, -1.0))
    rebound = pose(LOW_READY, hip=(0.0, 0.0, -0.085), hips=(8.0, 0.0, -14.0), head=(6.0, -3.0, 18.0),
                   coat_front=16.0, coat_back=9.0, gun=(-0.24, -0.44, 0.97))
    return build_clip("shotgun_hit", [(1, LOW_READY, ""), (4, rocked, "ease_out"), (10, rebound, "smooth"),
                                      (17, LOW_READY, "smooth")])


def defeat():
    """Drops to both knees and slumps over the gun, which ends up level across his lap."""
    knees = dict(l_foot=(-0.07, 0.32, 0.20), l_pitch=62.0, r_foot=(0.07, 0.32, 0.20), r_pitch=62.0)
    stagger = pose(LOW_READY, hip=(0.0, 0.06, -0.07), hips=(-7.0, 0.0, -8.0), spine=(-6.0, 0.0, -4.0),
                   chest=(-6.0, 0.0, -4.0), head=(-16.0, 6.0, 20.0), coat_front=12.0,
                   gun=(-0.27, -0.38, 1.07), aim=(31.0, 4.0, -2.0))
    drop = pose(LOW_READY, hip=(0.0, 0.0, -0.43), hips=(4.0, 0.0, -4.0), spine=(4.0, 0.0, -2.0), chest=(4.0, 0.0, -2.0),
                upper=(1.0, 0.0, 0.0), neck=(4.0, 0.0, 0.0), head=(4.0, 0.0, 6.0), coat_front=26.0, coat_back=40.0,
                gun=(-0.33, -0.54, 0.67), aim=(56.0, -7.0, 3.0), l_roll=-6.0, **knees)
    buckle = pose(drop, hip=(0.0, 0.03, -0.24), coat_front=20.0, coat_back=22.0, gun=(-0.32, -0.48, 0.86),
                  aim=(48.0, 0.0, 0.0), l_foot=(-0.03, 0.12, 0.16), l_pitch=34.0, r_foot=(0.03, 0.22, 0.16), r_pitch=34.0)
    slump = pose(drop, hips=(12.0, 0.0, 0.0), spine=(8.0, 0.0, 0.0), chest=(8.0, 0.0, 0.0), upper=(4.0, 0.0, 0.0),
                 neck=(12.0, 0.0, 0.0), head=(22.0, 6.0, 0.0), coat_front=34.0, coat_back=32.0,
                 gun=(-0.32, -0.64, 0.51), aim=(62.0, -14.0, 4.0))
    settle = pose(slump, head=(27.0, 9.0, 0.0), coat_back=30.0, gun=(-0.32, -0.63, 0.51))
    return build_clip("shotgun_defeat", [
        (1, LOW_READY, ""), (7, stagger, "ease_out"), (13, buckle, "ease_in"), (18, drop, "linear"),
        (30, slump, "smooth"), (44, settle, "ease_out")], planted=lambda f: f <= 7 or f >= 18)


CLIPS = {"shotgun_idle": idle, "shotgun_attack": attack, "shotgun_skill": skill,
         "shotgun_guard": guard, "shotgun_hit": hit, "shotgun_defeat": defeat}
