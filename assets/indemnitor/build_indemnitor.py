"""Indemnitor Origin — PS1 low-poly body build (proportions, details, rig-ready parts).

Measurements come from indemnitor/indemnitor-turnaround.jfif (1.98 m tall unlockable origin).
Character faces -Y, +X is the character's left. Symmetric parts are modelled on +X and mirrored.
Re-running rebuilds the "Model" collection from scratch, so tweak the numbers in P and run again.

Run inside Blender: exec(open(path).read()).
"""
import math
import os

import bmesh
import numpy as np
import bpy
from mathutils import Matrix, Vector

P = {
    "tri_budget": (1000, 3500),
    "height": ("ID_Head", 1.98, 0.10),
    "attach_gap": 0.005,
    # Prototype parameter set for Indemnitor Origin (#12)
    "head_size": (0.38, 0.36, 0.38),
    "head_center": (0.0, 0.0, 1.80),
    "attach": [
        ("ID_Boots", "ground"),
        ("ID_Legs", "ID_Boots"),
        ("ID_Torso", "ID_Legs"),
        ("ID_Head", "ID_Torso"),
    ],
}

def build():
    # Fail loudly until there is geometry to check: report() must measure a real build.
    raise NotImplementedError("Indemnitor has no geometry yet, only the numbers in P (#125)")


if __name__ == "__main__":
    build()
