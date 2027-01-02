# 3D modeling (Blender)

PS1-style low-poly assets for the Godot client: characters, environments for battles and
expedition story scenes (frontier buildings, streets, outposts), and spaceships. Blender 5.3
lives at `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`. The user watches live
through the blender MCP, which allows one agent session connected at a time.
In a cloud session there is no Blender window: follow [Cloud sessions](#cloud-sessions-headless).

Every asset is built by a script, and the script is the source of truth. All geometry comes
from its `P` parameter dict, so a hand edit the user makes in Blender gets baked back into `P`
before the next rebuild. Characters get one folder each: the turnaround sheet,
`build_<name>.py`, `refs/` (flat front/side/back crops plus `compare_views.py`) and the
`.blend`.

## Scene conventions & budgets

- **Coordinates**: units in metres, origin at base centre `(0, 0, 0)` (feet on `Z = 0`),
  forward is `-Y` in Blender (exports to `-Z` in Godot with glTF `+Y Up`), and `+X` is the
  character's left (symmetric parts are modelled on `+X` and mirrored).
- **Triangle budgets** (PS1 WebGL2/mobile defaults; override per asset in `P["tri_budget"]`):
  hero characters 1,000–3,500 tris (Signal Mystic is ~3,150; crowd/LOD copy ≤ 800),
  props/weapons 100–500 (hero props ≤ 1,000), buildings/ships 500–3,000, battle scene
  total ≤ 15,000.
- **Session hygiene**: for multi-part assets, start a fresh agent session per major part
  so renders don't pile up in context (the script + `P` is the source of truth). Run batch
  prop or building variants headless with `blender -b`.

## Cloud sessions (headless)

`bash scripts/setup_blender.sh` installs the official `bpy` 5.3.1 wheel from PyPI and a `blender`
command that runs it. Every `blender -b ...` command in this guide works as written. Differences
from the desktop app:

- **No MCP**: the `blender` MCP tools need an open Blender window, so they can't connect. Run
  scripts with `blender -b <file>.blend --python <script>` instead.
- **Look** (step 4 of the loop) with `assets/look.py`, then open the PNG:
  `blender -b assets/<name>/<name>.blend --python assets/look.py -- --out <scratchpad>/look.png --view front side`.
  Add `--objects` to frame a part and `--shading solid` to judge shape without textures.
- **Save** by ending the script with `bpy.ops.wm.save_mainfile()`; nothing persists between
  commands otherwise. The user can't watch, so send them the PNG at the review step.
- **Renders** run on the CPU: Workbench and Cycles are quick, EEVEE takes several seconds a frame.
- **Sculpting**: brush strokes need a viewport. Shape high-poly meshes with voxel remesh,
  modifiers and numpy displacement; QuadriFlow, Decimate and Cycles baking all work.
- Rebuilding repacks the UV atlas and can move islands by a texel, so textures change even when
  `P` doesn't. Test rebuilds on a copy of the character's folder, not just the `.blend`.

## Where each shape comes from

- **Code**: anything you could measure with a ruler. That covers the PS1 blocky look:
  coats, CRT heads, packs, buildings, props, ship hulls. Long shapes like fences, buses,
  hull plating and street runs always go in code, because image-to-3D returns near-square
  blobs. For curved flat-profile silhouettes (rifle stocks, hat brims, ship fins, poncho
  hems), threshold an orthographic `side.png`, trace the contour, simplify to ~30 points,
  extrude to spec width, and bevel.
- **Sculpt, retopo, bake** (free): organic characters and creatures, whose shape comes from
  curves rather than measurements. The sculpt script and its `P` are the source of truth.
  1. **Sculpt** high-poly, ignoring topology and the triangle budget: block out with blobs, voxel
     remesh into one skin, subdivide, then add detail. Settle silhouette and character against
     the reference views here, and get the user's OK before retopo.
  2. **Retopo** to `P["tri_budget"]` in quads, planned for the rig: place rings by script at the
     joints and project them onto the sculpt, following the joint-loop rule below. QuadriFlow
     can fill areas that don't bend, but it doesn't know where joints are.
  3. **Bake** the sculpt's shading (ambient occlusion, creases) and paint it into the 512 px
     albedo. `character_palette.gdshader` has no normal-map input, so don't bake normal maps.
- **Generator** (`generate_3d`): organic shapes when the user prefers a generated base to a
  sculpt, such as alien faces, creatures or rock formations. It costs the user a credit, so ask first. Pay only for base
  generation—do retopology and rigging free in Blender, and skip paid PBR textures when
  hand-painting PS1 textures or palette-region maps. Do not use Hunyuan3D 2.0 for
  commercial assets (its license excludes the EU, UK and South Korea).
  - **Character sheets for generation**: orthographic front, right side and back at the
    same height, A-pose with arms away from the body and legs apart, **empty hands** (held
    props melt into hands—model weapons separately). Send only true views (never mirror
    left/right on asymmetric characters), map each view to its matching multiview slot
    (leave unauthored slots empty), and render front + back right after generation to
    confirm where the face is before cleanup.
  - **Pre-rig cleanup script**: before adding any bone, (1) orient to `-Y` forward (Tripo
    GLBs arrive facing `+X`), feet on `Z = 0`, target height, and apply transforms;
    (2) merge vertices by distance (unmerged UV-seam verts split open under skinning) and
    print loose-part count; (3) recalculate normals and list flipped faces, non-manifold
    holes and zero-length normals (black triangles / white discs in-engine); (4) decimate a
    copy to `P["tri_budget"]`, preserving UVs and baking base colour (and normal map if
    needed) from the original.
- **The user**: which version, and when it's done.

## Joint loops

Every joint where one skin bends (elbow, knee, shoulder, neck, creature limbs) needs **at least
three rings**: one on the joint and one on each side, close enough to share the bend. One ring
pinches the limb flat. Parts about as wide as the bones are long, like Signal Mystic's sleeves,
need five. Build them in before rigging, count them on the evaluated mesh, and cut them along
the existing surface so the silhouette stays put (`cut_loop` in
`mystic/build_signal_mystic.py`). Exempt: rigid parts that turn on a hinge or drum (Y33-H4W's
limbs), and finger joints, where one ring is enough at this size.

Decimating a generated mesh leaves no planned loops, so retopologise the areas that bend.

## Loop for every change

1. **Spec**: for a new part, write its numbers into `P` before any geometry: size in metres,
   position, material, and what it rests on (`P["attach"]`). Read them off flat
   orthographic references, and scale from one known size: the character's height, or a
   door at 2 m. Show the numbers and wait for the user's OK.
2. **Build** with `build(only={...})`. It rebuilds only the named objects, so hand edits
   elsewhere survive.
3. **Check by numbers**: read the `report()` line. It must say `floating none` and
   `intersections none`, the height must be `ok`, and the triangle count must stay within
   budget.
4. **Look**: take a `look` at no more than 768 px from the same angle as the matching
   reference view. List what still differs, in cm.
5. **Round**: fix and repeat steps 2–4. After three rounds on one request, stop and show the
   user what you have, what is still off, and what you tried.
6. **Save** with `bpy.ops.wm.save_mainfile()`. The MCP runs arbitrary Python and Blender has
   crashed or reverted before, so also save before the first change of a session.
7. **Review**: show the user and wait. Their feedback starts the next loop.

Before calling a request done, run the full rebuild test: copy the `.blend` to the
scratchpad, run the whole script with `blender.exe -b <copy> --python-expr "exec(open(r'<script>').read())"`,
check the report line, then delete the copy.

## Assembly checks (`report()`)

Every build script ends with a report line covering triangles, height against spec,
floating parts and intersections. `P["attach"]` lists `(part, rests on[, max gap m])` in a
chain back to `"ground"`. A part is floating when its closest distance to its support
exceeds the gap. The default gap is `P["attach_gap"]`, 5 mm, and a larger per-entry gap
records a deliberate lift, such as straps riding over a coat. Copy `_tri_tree`,
`_real_hits`, `_gap`, `floating` and `report` from `mystic/build_signal_mystic.py` into new
scripts.

## Environments

- **Generators, not one-offs**: one function per type (house, shop, tower, hangar), taking
  width, depth, floors, roof type and colour as parameters. Place windows and doors by
  rule. Build variants from seeds and render the row for review.
- **Layouts compose generators**: `street.py` places buildings along both sides with no two
  neighbours the same, plus kerbs, lamps and props at fixed spacing; a district puts
  streets on a grid. Render the review shot from eye height.
- **Battle scenes** are built for the battle camera: model what the line-up shot sees,
  and keep the floor where the combatants stand flat and clear.

## Spaceships

Hard-surface, part by part. Spec every part with its size, position and what it attaches
to, then build one part per change from primitives and modifiers: bevel the hard edges,
mirror what's symmetric, array what repeats. Check the assembly by numbers. An exploded
view (parts moved outward along their assembly axis with even gaps, camera fixed) makes a
good review render.

## Gotchas this project has hit

- **Solidify** spikes where a surface turns back sharply (a hairpin, or a fold collapsing
  onto one vertex). Make turns in steps of 60° or less. Keep `use_even_offset` and
  `use_quality_normals` on.
- A BVH built from a bmesh has zero normals until you call `bm.normal_update()`.
- For a round bevel, call `bmesh.ops.bevel` with `profile=0.5`.
- Give `look` object targets for close views. Focus empties produce clipped frames.
- Mirrored halves can triangulate differently. A clash on one side only usually means a
  non-planar quad, so add clearance.
- Booleans that leave holes: use the Exact solver, cut first, then bevel.

## Later passes

- **Textures**: low-res, hand-painted PS1 image textures with flat colours and painted
  grime. Procedural materials are for presentation renders only.
- **Recolouring**: alongside the atlas, paint a region map (one palette-region ID per
  texel, 0 = fixed) and write a reference `CharacterPalette` `.tres`; the client's
  `character_palette.gdshader` recolours any region at runtime and keeps the painted
  shading. Signal Mystic's build script (`P["regions"]`) is the worked example. Copy both
  files beside the GLB with `export_glb.py --copy`, and keep the region map's import
  lossless with no mipmaps and `detect_3d/compress_to=0`, or the IDs get corrupted. On
  generated meshes, face part tags can also drive these region IDs.
- **Thin lines** (trim, seams): a line about an atlas pixel wide turns into a staircase. Bake the
  distance to it into a trim map (`bake_trim_map` in Signal Mystic's build script) and let
  `character_palette.gdshader` draw it: R = trimmed edge, G = dark line, same lossless import as
  the region map. The palette's `trim_widths` sets the widths, and its `trim_outer` and
  `trim_inner` regions the colours. `smooth_region` names one region, such as grimy cloth, to
  filter smoothly; everything else keeps crisp texels.
- **Animated screens** (CRT faces): describe each face as shapes in `P["faces"]` and
  write it as a mask (R = eyes and brows, G = mouth, one texel per screen pixel, same
  lossless import). `CrtFace` puts `crt_face.gdshader` on the screen surface, which
  scrolls the scanlines and squash-and-stretches between faces. Copy the masks beside
  the GLB with `--copy`.
- **Rig** (characters):
  - **Part tags**: on fused/generated meshes, tag every face by part using **both** colour
    and 3D position (colour alone mis-tags dark patches and tears holes), and split edges
    where distinct parts only touch (hand on coat, coat on leg).
  - **Joints**: render front and side orthographic views with a 5 cm grid, write joint
    positions in metres to `joints.json` (or `P["joints"]`), draw them as dots on the
    renders, and wait for user OK before building bones. Use Godot `SkeletonProfileHumanoid`-
    compatible (or Mixamo) bone names so clips retarget across Drifter rigs.
  - **Scripted weights**: bind with Automatic Weights (if it fails on a holed mesh, bind a
    voxel-remeshed copy and transfer weights back), then enforce rules in a rerunnable
    script: torso/collar/scarf/outer coat get `0.0` on all arm bones; rigid parts (CRT
    head, hat, belt, pouches, holsters) get `100%` on one bone (`Head` or `Hips`); hands
    `100%` on their hand bone; tight sleeves/trousers follow the limb under them, while
    long coat/duster skirts below the hips get dedicated front/back cloth bones (children of
    `Hips`). **Never smooth weights across part boundaries** (leaks arm/hand weights into
    coats and pulls spikes)—smooth only inside one part at shoulders, elbows and knees.
    Clamp to **max 4 bones per vertex** and normalize (WebGL2 limit).
  - **Pose test**: test arms up 90°, arms forward 60°, a step per leg, and head turned 60°
    (keep shoulder turns conservative on meshes without armpit edge loops). Render front
    and side, print the longest stretched edge ratio vs. rest pose and the 10 worst
    vertices with their bones, then fix and rerun (max 3 rounds).
- **Animation clips** (characters):
  - Store one rest pose per armature and start every clip script (`idle.py`, `walk.py`,
    `attack_1.py`) from it—never copy clips across different rest poses. Clamp joint limits
    (hinge-only knees/elbows, wrists ≤ 60°, spine ≤ 30°/bone, head ≤ 70° yaw).
  - Parent weapons/props to hand/forearm bones or zero-weight socket bones rather than
    baking them into the character mesh.
  - For combat clips, author key poses first (guard, wind-up, strike, follow-through,
    guard), render front and side, and wait for user OK before adding in-betweens.
  - **Check every clip by numbers**: print planted-foot slide in cm (lock planted feet with
    IK), lowest vertex `Z` (must stay ≥ 0), hip height range, and first-vs-last frame delta
    on loops, alongside a rendered frame sheet flagging failures.
- **Export for Godot**: run `assets/export_glb.py` from the repo root (it exports the
  `Model` collection as **GLB**—not FBX—with modifiers applied and names kept, re-imports
  it into an empty scene and fails if the height, triangles, object names or
  nearest-neighbour filtering changed):
  `blender -b assets/<name>/<name>.blend --python assets/export_glb.py -- --out client/assets/characters/<name>/<name>.glb`
  Check in the `.blend`, the build script, its textures and the GLB together. For rigged
  meshes, apply object transforms *before* rigging (not via an export-time transform
  toggle), keep armature root at `(0, 0, 0)` with rotation `0` and scale `1`, preserve
  zero-weight helper/socket bones for `BoneAttachment3D`, and once rigged also verify the
  bone count and animation list (playing every clip) after re-import.
  Add `--join <Name>` for rigged characters: it merges the parts into one skinned mesh in the
  GLB only (at most two surfaces, so two draw calls) and leaves the `.blend`'s parts separate.
  Clips that loop also need `settings/loop_mode: 1` in the GLB's `.import` file.
- **Worked example**: Signal Mystic. `mystic/joints.json` lists the left side and centre,
  `mystic/rig_signal_mystic.py` mirrors it, sets the weights and runs the pose test, and
  `mystic/anims/build_all.py` runs that plus every clip and saves only if all checks pass. In
  battle, `client/scripts/visual/drifter_model.gd` wraps the GLB; add a character to its
  `MODELS` and map combatants to it in `DrifterRoster.CHARACTER_MODELS`.
- **Weapons fit one hand size**: size the handle to the fist and put `Socket_*Hand` on the
  handle's axis, inside the curled fingers. Signal Mystic's palm is 34 cm wide against Y33-H4W's
  13 cm, so it has its own `signal_revolver` and `signal_shotgun`; `plasma_revolver` and
  `coach_shotgun` don't fit it. `mystic_anim.py` wraps the fingers around the handle, and
  `build_all.py` fails if a finger misses it or the gun cuts through the body.
- **Two-handed clips**: pose the gun, not the arms (`mystic/anims/shotgun.py`); IK brings both
  hands to it and the build fails if one can't reach or a wrist bends past 60°. A two-handed
  weapon needs a full clip set, named by its `clip_prefix` in `DrifterEquipment.STARTER_WEAPONS`.
- **Sleeve cuffs**: sleeve end, cuff and glove rim share one forearm-to-hand blend (`wrist()` in
  the rig script), so they bend together. Share hand twist up the arm (`TWIST_SHARE`), or it
  wrings the cuff. The build fails if a hand cuts through a cuff in any frame.
- **Equipment picks the weapon**: a combatant's `equipment.weapon` (or
  `DrifterRoster.STARTING_EQUIPMENT`) names a generic weapon. List each one a body can hold, with
  the model made for its hands, in that body's `weapon_fits` in `DrifterModel.MODELS`.
- **Review renders** (optional): an Eevee turntable, 360° over 240 frames at 30 fps, with the
  camera fixed. Approve Eevee previews before any Cycles render.
