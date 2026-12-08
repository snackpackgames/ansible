# Resolution: [Prototype] Low-poly 3D character rig and palette-mask recolorable shader for WebGL2 (#14)

- **Parent Map:** [Map: Drifters, Roster & Low-Poly 3D Recolorable Character Pipeline](https://github.com/snackpackgames/ansible/issues/11) (`#11`)
- **Ticket:** [[Prototype] Low-poly 3D character rig and palette-mask recolorable shader for WebGL2](https://github.com/snackpackgames/ansible/issues/14) (`#14`)
- **Primary Sources (merged on `master`):**
  - `PR #73` / `PR #81` — Canonical Blender 5.3 + `blender-mcp` 3D workflow (`assets/AGENTS.md`)
  - `PR #76` — Signal Mystic script-built model & GLB verification export (`assets/mystic/build_signal_mystic.py`, `assets/export_glb.py`, `client/assets/characters/signal_mystic/signal_mystic.glb`)
  - `PR #77` — Palette-index region-map recoloring & Signal Mystic CRT faces (`client/shaders/character_palette.gdshader`, `client/scripts/visual/character_palette.gd`, `client/shaders/crt_face.gdshader`, `client/scripts/visual/crt_face.gd`, 14 passing Godot 4.5.1 GUT tests)
  - Superseded earlier spike: `PR #75` (`documentation/wayfinder/prototypes/14-lowpoly-recolor-shader.md`, `client/shaders/drifter_recolor.gdshader`)
- **Resolved:** 2026-12-08

## Locked Decisions

### 1. Canonical Recoloring Pipeline (`character_palette.gdshader` + `CharacterPalette`)
- **Palette-index region-map recoloring** is locked as the sole canonical production shader for Drifters in Godot 4 Compatibility renderer (WebGL2), superseding the untextured 4-channel vertex-color spike (`client/shaders/drifter_recolor.gdshader` and procedural primitives in `DrifterActor3D`, which remain temporary battle placeholder scaffolding until rigged GLBs integrate).
- **Shader & Resource Contract:**
  - `client/shaders/character_palette.gdshader` supports up to `MAX_REGIONS = 16` named regions per character (region `0` = fixed/unrecolored details such as soles, buckles, dials, LEDs), with `region_override` for whole-surface materials plus battle feedback uniforms (`hit_flash`, `rim_amount`).
  - Brightness-preserving hue remapping (`recolor()`) shifts each region's hue to the target palette while retaining code-painted shading and grime; setting `colors == reference` reproduces the painted texture 1:1. Emission (`emission_tex`) follows the same region recoloring so glowing trims/accents recolor cleanly.
  - Each character ships a **512×512 code-painted albedo atlas**, **emission atlas**, **lossless no-mipmap region map** (`detect_3d/compress_to=0`, `filter_nearest`), and a reference `CharacterPalette` `.tres` resource (`client/scripts/visual/character_palette.gd`).
  - Runtime procedural variety uses `CharacterPalette.variant({...})` and saved `.tres` presets (e.g., `dust_storm.tres`, `night_rider.tres`) with zero extra texture memory.
- **Scope Boundary for `CrtFace`:** `client/shaders/crt_face.gdshader`, `client/scripts/visual/crt_face.gd`, and the 64×64 binary emoticon face masks (`smile`, `grin`, `sad`, `angry`, `surprised`, `neutral`, `cat`) are verified and shipped for Signal Mystic, and are **unique to Signal Mystic only** — *not* a canonical shared system across Drifters.

### 2. Character Variety Model: Bespoke Archetype Chassis + Palette Swaps + Socketed Accessories
- Pivots Map `#11` away from full mix-and-match torso/coat swapping across a uniform body proportion toward:
  - **Bespoke hero chassis per species/archetype** (e.g., Signal Mystic at 2.25 m to CRT top / 2.38 m with antenna, plus downstream turnaround concepts in `assets/`: `cyber_drifter`, `indemnitor`, `model_y33_h4w`)
  - **Runtime `CharacterPalette` swaps** for visual variety across recruited vagrants
  - **Socketed accessories & weapons** attached via zero-weight `BoneAttachment3D` sockets (hats, packs, emblems, weapons)
- Reframed [[Grilling] Archetype silhouettes, palette grammar & socketed futuristic-cowboy accessories](https://github.com/snackpackgames/ansible/issues/15) (now unblocked) to lock the archetype silhouette grammar, shared palette region conventions, and socket standards.

### 3. WebGL2 Draw-Call & Mesh-Join Standard
- **In Blender (`.blend` / build script):** Keep character parts as separate named objects inside the `Model` collection so `build(only={...})` partial rebuilds preserve hand edits and `report()` accurately tests per-part gaps and intersections.
- **At Rig/GLB Export Time:** Merge character geometry into a **single skinned mesh** (1–2 material surfaces / draw calls per Drifter: the shared 512×512 character atlas plus at most one special-purpose surface like Signal Mystic's `MS_Screen`) to keep WebGL2 mobile battles lightweight.

### 4. Canonical 3D Asset Production Workflow (`assets/AGENTS.md`)
- Adopts `assets/AGENTS.md` verbatim as Map `#11`'s canonical 3D character production pipeline:
  - Turnaround sheet -> flat orthographic `refs/` crops (`compare_views.py`) -> Python build script (`P` parameter dict) as single source of truth.
  - Iterative live review loop via `blender-mcp` (spec numbers in `P` -> `build(only=...)` -> numeric `report()` gate requiring `floating none`, `intersections none`, spec height, and tri budget -> `look` <= 768 px -> max 3 rounds -> save -> user review -> headless full-rebuild verification).
  - **Budgets & Fidelity:** Hero characters **1,000–3,500 tris** (Signal Mystic = 2,892 tris; crowd/LOD <= 800), **512×512 code-painted PS1-inspired textures** painted in 3D space across UV seams with nearest-neighbour filtering.
  - **Export Gate:** `assets/export_glb.py --copy` exports the `Model` collection to GLB, copies region map & palette beside it, and re-imports into an empty scene to fail on height/tri/object-name/filter drift. Check in `.blend`, build script, textures, and `.glb` together.

### 5. Rigging & Animation Split into Dedicated Frontier Ticket
- Signal Mystic's current `signal_mystic.glb` is 13 unrigged, rig-ready meshes (open articulated fingers, untwisted sleeves).
- Rigging, WebGL2 4-bone skinning, export-time mesh-joining, cloth/socket bones, combat clip authoring, and `DrifterActor3D` GLB integration are split into a new unblocked sibling ticket: [[Prototype] Signal Mystic humanoid rig, WebGL2 4-bone skinning, mesh-join export & battle animation clips](https://github.com/snackpackgames/ansible/issues/100).

## Verification Evidence

- **Model & Export Gate:** `assets/mystic/build_signal_mystic.py` reports 2,892 tris, 2.25 m head height (2.38 m with antenna), `floating none`, `intersections none`; `assets/export_glb.py --copy` passes re-import verification cleanly.
- **Godot Client Tests:** All 14 GUT tests pass in Godot 4.5.1 (`client/tests/test_character_palette.gd` and `client/tests/test_crt_face.gd`), plus rendered multi-palette verification frames (`reference`, `dust_storm`, `night_rider`) and animated CRT face GIFs.
