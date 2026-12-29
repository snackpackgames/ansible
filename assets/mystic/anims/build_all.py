"""Rig Signal Mystic, build and audit every battle clip, and save the .blend.

  blender -b assets/mystic/signal_mystic.blend --python assets/mystic/anims/build_all.py
      [-- [--no-save] [--video] [clip ...]]

Names after `--` rebuild only those clips on the existing rig. --video also writes
refs/videos/<clip>.mp4 (ignored by git). Exits non-zero, without saving, if a check fails.
"""
import importlib
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
CLIPS = ("idle", "attack", "skill", "guard", "hit", "defeat")


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = [a for a in args if not a.startswith("--")]
    if set(only) - set(CLIPS):
        sys.exit(f"build_all: unknown clip in {only}, pick from {CLIPS}")
    if not only:
        import rig_signal_mystic
        for act in list(bpy.data.actions):
            bpy.data.actions.remove(act)
        rig_signal_mystic.rig()
    import mystic_anim
    mystic_anim.VIDEO = "--video" in args
    rig_ob, _ = mystic_anim.ac.get_rig_and_meshes()
    gun, unmount = mystic_anim.mount_weapon(rig_ob)
    grip_ok = mystic_anim.audit_grip(rig_ob, gun)
    unmount()
    failed = [] if grip_ok else ["grip"]
    failed += [c for c in only or CLIPS if not importlib.import_module(c).build()]
    if failed:
        sys.exit(f"build_all: audit failed: {failed}")
    if "--no-save" not in args:
        bpy.ops.wm.save_mainfile()
    print("build_all: ok")


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception:  # Blender exits 0 on an uncaught error; make it fail
        import traceback
        traceback.print_exc()
        sys.exit(1)
