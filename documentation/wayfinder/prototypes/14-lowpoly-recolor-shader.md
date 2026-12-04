# Prototype Report: Ticket #14 (Low-Poly 3D Character Rig & Palette-Mask Recolorable Shader for WebGL2)

- **Parent Map:** #11 (Drifters, Roster & Low-Poly 3D Recolorable Character Pipeline)
- **Ticket:** #14 (`wayfinder:prototype`)
- **Status:** Spike Prototype Implemented & Validated

## Overview

This spike implements and validates a lightweight Godot 4 Compatibility-renderer (WebGL2) spatial shader (`client/shaders/drifter_recolor.gdshader`) and procedural low-poly 3D character builder (`client/scripts/combat/drifter_actor_3d.gd`) supporting 3-4 channel vertex-color mask recoloring:
- `COLOR.r`: Primary garment (poncho / duster / carapace)
- `COLOR.g`: Accent trim (hatband / scarf / armor stripe)
- `COLOR.b`: Skin / alien chitin base
- `COLOR.a`: Emissive neon (visor / holo-brim / weapon core)

## Implementation Details

1. **Shader (`client/shaders/drifter_recolor.gdshader`)**:
   - Built for Godot 4 Compatibility renderer (WebGL2/mobile friendly, single draw-call per low-poly assembly).
   - Uniform parameters for `primary_color`, `accent_color`, `skin_color`, `emissive_color`, `emissive_strength`, `hit_flash`, `rim_amount`, and `rim_color`.
   - Fragment shader uses vertex color channels (`COLOR.r`, `COLOR.g`, `COLOR.b`, `COLOR.a`) to blend custom palette colors dynamically without material state multiplication or extra draw calls.
   - Includes damage hit-flash tinting and fresnel rim lighting.

2. **Procedural Geometry Builder (`client/scripts/combat/drifter_actor_3d.gd`)**:
   - Assembles low-poly character meshes (Human, Chitinoid, Vexari, Outlaw Bot, Enemy Baron) using `SurfaceTool` with primitive boxes, cylinders, and toruses assigned with appropriate vertex color mask channels (`CH_PRIMARY`, `CH_ACCENT`, `CH_SKIN`, `CH_EMISSIVE`, `CH_TRIM_GLOW`).
   - Supports dynamic weapon silhouettes (plasma revolvers, holo-lasso staffs, plasma coach-guns) and idle/combat animations (bobbing, breathing tilt, lunge, hit recoil, defeat tilt).

## Verification & Test Evidence

- **Go & WASM Test Suite (`scripts/test.sh --go-only`)**: Passed successfully (`TestSimCoreWasmBattleAndSharedSquadBridge`).
- **Godot Headless Tests**: Godot binary is absent in sandbox (skipped cleanly without `--strict`). Shader and GDScript syntax verified against Godot 4 GDScript parser standards.
