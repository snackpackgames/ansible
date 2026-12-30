"""Cyber-Drifter — PS1 low-poly body build specification & prototype scaffold.

Measurements come from drifter/drifter-turnaround.jfif (1.82 m tall, character faces -Y,
+X is the character's left). Part of Wayfinder #12 (Ansible Outpost Base Building,
Research & Passage of Time) / #124.

This script specifies the geometry, poncho proportions, region color map (CharacterPalette),
humanoid rig joint positions, and attachment points for Cyber-Drifter in Blender.
"""

import math

P = {
    "tri_budget": (1000, 3500),
    "character_name": "cyber_drifter",
    "height_m": 1.82,
    # Poncho / lean silhouette profile rings (z, width, depth, y_offset, chamfer, front_gap)
    "poncho_sections": [
        (0.60, 0.46, 0.32, 0.02, 0.25, 0.20),  # hem
        (0.90, 0.44, 0.30, 0.02, 0.25, 0.22),  # waist
        (1.20, 0.46, 0.28, 0.02, 0.28, 0.25),  # chest
        (1.50, 0.52, 0.30, 0.03, 0.30, 0.28),  # shoulders
        (1.70, 0.42, 0.26, 0.00, 0.20, 0.22),  # collar
    ],
    "head_size": (0.22, 0.24, 0.26),
    "head_center": (0.0, -0.02, 1.69),
    # Character palette regions for character_palette.gdshader
    "regions": [
        ("fixed", 0),
        ("poncho", 1),
        ("under suit", 2),
        ("boots", 3),
        ("gloves", 4),
        ("accents", 5),
    ],
    "attach": {
        "Socket_LeftHand": ("LeftHand", (0.0, -0.08, 0.0)),
        "Socket_RightHand": ("RightHand", (0.0, -0.08, 0.0)),
    }
}

def build():
    # Fail loudly until there is geometry to check: report() must measure a real build.
    raise NotImplementedError("Cyber-Drifter has no geometry yet, only the numbers in P (#124)")


if __name__ == "__main__":
    build()
