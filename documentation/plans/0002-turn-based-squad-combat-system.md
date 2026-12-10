# Plan 0002: Turn-Based Squad Combat System (PS1-Era Cinematic Line-Up)

- **Originating Wayfinder Map:** [Map: Turn-Based Squad Combat System (PS1-Era Cinematic Line-Up)](https://github.com/snackpackgames/ansible/issues/6)
- **Destination Type:** `afk-implementation`
- **Handoff Date:** 2026-12-08
- **Source Resolutions & Prototypes:**
  - [[Grilling] Combat turn order model, action economy, and squad size](https://github.com/snackpackgames/ansible/issues/7) ([0007 resolution](../wayfinder/resolutions/0007-combat-turn-order-action-economy-squad-size.md))
  - [[Grilling] Drifter battle classes, skill kits, and status/trigger taxonomy](https://github.com/snackpackgames/ansible/issues/8) ([0008 resolution](../wayfinder/resolutions/0008-drifter-battle-classes-skills-statuses-triggers.md))
  - [[Prototype] PS1-era Final Fantasy cinematic battle camera choreography](https://github.com/snackpackgames/ansible/issues/9) (`prototype/battle-camera-choreography` @ `d81b941` + `91c135c`)
  - [[Grilling] Enemy factions, AI intent policies, retreat, and battle reward rules](https://github.com/snackpackgames/ansible/issues/10) ([0010 resolution](../wayfinder/resolutions/0010-enemy-factions-ai-intents-retreat-rewards.md))
  - [[Prototype] Staggered 2-row swarm arena staging and touch target-selection ergonomics](https://github.com/snackpackgames/ansible/issues/68) (`prototype/swarm-arena-staging` @ `4ae0bb4`)
  - [[Grilling] Boss encounters, multi-phase enemies, and combat Situation modifiers](https://github.com/snackpackgames/ansible/issues/69) ([0069 resolution](../wayfinder/resolutions/0069-boss-encounters-multi-phase-combat-situations.md))
  - [[Grilling] Battle consumables (Item menu), ammo/reload rules, and Drifter synergy combos](https://github.com/snackpackgames/ansible/issues/70) ([0070 resolution](../wayfinder/resolutions/0070-battle-consumables-ammo-crossfire-combos.md))
  - [[Grilling] Combat playback pacing, speed-up toggles (1x/2x/skip), and mobile session flow](https://github.com/snackpackgames/ansible/issues/71) ([0071 resolution](../wayfinder/resolutions/0071-combat-playback-pacing-speed-auto-mobile-flow.md))
- **Architecture Decision Record:** [ADR-0001](../adr/0001-godot-nakama-rust-wasm-stack.md)

---

## 1. Architecture Summary

Ansible delivers deterministic PlayStation-era *Final Fantasy* cinematic squad-vs-squad line-up combat across WebGL 2.0, iOS, and Android, split cleanly between authoritative Rust **Sim Core** (`sim-core/`) and Godot 4 Compatibility presentation (`client/`):

1. **Dynamic CTB Timeline, Shared Cylinder AP & Depth-2 Turn Pipeline (`sim-core/`):**
   - Integer **Action Value (AV)** timeline (`base_av = 10000 / hustle`, `75%`/`100%`/`125%` recovery weights, live preview in `client_view`, deterministic `hustle → Player → slot_index` tie-break).
   - Shared Squad 5-chamber **Cylinder AP** (`3/5` solo, `4/5` with a player-controlled 4th borrowed Guest **Drifter**; basic `Attack` and universal `Guard` generate `+1`, signature skills spend `1–2`, **Crossfire** spends `3`).
   - `3+1` **Drifter** **Squad** vs. `1–8` two-row enemies across 5 enemy target modes (`SingleEnemy`, `Splash`, `Row`, `AllEnemies`, `Ricochet`) and 4 ally modes (`SelfOnly`, `SingleAlly`, `AllAllies`, `SingleDownedAlly`).
   - Canonical 7-stage **Turn Pipeline** (`Upkeep → PreExecValidation → PreExecTriggers → ExecuteAction → PostExecValidation → PostExecTriggers → EndTurn`) with a bounded **Depth-2 FIFO** reactive trigger queue across 6 hooks (max `1` proc per passive per primary action) and all **11 canonical statuses** (`Burn`/`Shock` `3x` stacking; buffs/stances decrement at `StartOfNextTurn`, debuffs at `EndTurn`) plus numeric **Holo-Shield**.
2. **Launch Classes, Factions, Hybrid Utility AI, Retreat, Trauma & Rewards (`sim-core/`):**
   - Clean domain split across 5 launch **Battle Classes** (`Gunslinger`, `Vanguard`, `Shaman`, `Bounty Hunter`, `Demolitionist` — swappable 3-of-6 **Skill Loadout** + 1→3-of-6 **Passive Tree**, no player cooldowns), **Outpost Roles**, and 4 **Enemy Factions** (`Void Raiders`, `Scrap Drones`, `Xenobeasts`, `Frontier Syndicate`) with per-enemy cooldowns.
   - Hybrid deterministic integer Utility-Scoring AI across 5 policy profiles (`0..=10` seeded jitter, `Taunt` single-target override, `Stun` interrupting active **`Pending Intent`** wind-ups) emitting redacted `PendingIntent` telegraphs.
   - Speed-RNG `Flee` (`25%–85%`, `+15%`/fail pity, disabled on Boss/No-Retreat), two-layer **`Injury`** (`-20%` Max HP) + persistent **`Scar`** (`-10%` stat debuff, `0%→15%→35%→60%→75%` escalating permadeath curve rolled at `BattleEnded`; borrowed Guests immune), and data-driven `BattleRewards` (`Scrap` + `Intel` + salvage + `100%`/`50%` XP with `0%` Guest tax + `50%` Black-Box **Intel** Wipe floor).
3. **Expedition Supply Satchel (`Item`) & 15-Pair `Crossfire` Combos (`sim-core/`):**
   - Squad-shared **Expedition Supply Satchel** (`4` base slots, `0` net AP, `75%` Quick CTB, usable while `Shock`ed, usable by Guests, `%` Max HP heals/shields & fixed `SureHit` ordnance) with 10 launch `ItemDef`s including 2-tier revives (`Smelling Salts` setting `Scarred` trauma to avoid permadeath on Victory/Retreat vs. `Lazarus Injector` clearing downing trauma).
   - All **15** Battle-Class **Crossfire** pairs (including Twin & Guest pairs) nested in `Skills` as partner-bound entries (`3 Cylinder AP`, Actor `125%` CTB + Partner `+50% base_av`, atomic Depth-0 `SureHit`, dual-Drifter `CameraCue`).
4. **Multi-Phase Bosses, Destructible Sub-Parts & Unbounded `Combat Situations` (`sim-core/` + `client/`):**
   - Strictly 1 CTB slot per combatant + optional **Destructible Sub-Parts** (`parent_boss_id`, real enemy slots in `1–8` with Part-Break effects, auto-destroyed on Parent Boss defeat).
   - `2–3` phase transitions checked once in `PostExecValidation` (soft overflow default, optional `clamp_at_phase_gate: true`), preserving non-CC debuffs while executing data-driven Phase Entry Payloads (AI/skill/stat shifts, Holo-Shield, adds, mid-battle **`Combat Situation`** add/remove, telegraphed Phase 2 `Pending Intent`).
   - Anti-Lockout Boss CC guardrails (no blanket status immunity; `2`-turn visible **`Steady`** post-Stun immunity; `50%` `AV Delay`; Boss `Shock` silences normal skills while Phase Transitions & locked wind-ups still resolve; rare `interruptible: false` `⚠ UNSTOPPABLE`).
   - Vacant-slot `≤ 8` add-spawning (`100% base_av` entry, `summoned: true` zero loot/XP & auto-rout on Boss defeat).
   - Unbounded **`Combat Situations`** (`Vec<ActiveSituation>`, `0–2` typical, `5+` supported; additive clamped buckets + optional neutral **Timed CTB Hazards**; 8 launch POI/Boss presets).
5. **PS1 Hybrid Cuts Camera, 2-Row Swarm Ergonomics, `BattlePlaybackClock` & Mobile Session Flow (`client/`):**
   - **Variant A — PS1 Hybrid Cuts** (`~0.18s` snap-ease planning, hard cuts for 1–2 AP Dutch close-ups, Leone CRIT visors, Crossfire dual cuts, reverse impacts, `5.0s` FF7 idle montage; brisk 3/4 basics; grounded elliptical Victory Orbit; behind-HUD `CanvasLayer 5` letterbox; bounded targeting nudges resetting on `COMMIT`).
   - **Chevron Amphitheater Terrace** (`+0.58m` elevated Back Row with half-slot Z-stagger, `≥ 64px` Mobile Portrait separation) + Hybrid Direct 3D Tap (`≥ 88px` halos, 2-tap confirm, floating Row pills, smart auto-collapsing plates) + Thumb Aim Helper Pad + Target Telemetry Ribbon + enemy-side-only 3D `Pending Intent` telegraphs.
   - Dedicated **`BattlePlaybackClock`** (keeping `Engine.time_scale = 1.0` untouched) driving live-switchable `1x`/`2x`/`FAST` + Reduced Camera Motion, sub-linear hit-stop (`52/95ms`, `32/60ms`, `0/35ms`), micro-staggered AoE cascades & `Ricochet` hops, pitch-locked `1.0x` audio, client-side `AUTO` (never `Item`/`Flee`, resets `OFF`, auto-pauses on core downing/reconnect), always-active Top-Right Utility Cluster (`[1x/2x/FAST]`, `[AUTO]`, `[⚙]`), top-center Boss HP bar, adaptive `0` / `1–2` pill / `3+` collapsible `⚡ N CONDITIONS ▾` **Combat Situations** drawer, mobile pause freeze, cold-boot Command resume, and device-local `user://preferences.cfg`.

---

## 2. Testing Seams

| Seam | Verification Strategy |
| :--- | :--- |
| **Rust Sim Core & WASM Parity Seam** | Native `cargo test` + Go `server/wasm_bridge_test.go` invoking compiled `sim_core.wasm` on scripted multi-turn encounters (CTB preview, Cylinder AP, 5 classes, 11 statuses, Depth-2 FIFO triggers, Utility AI + `PendingIntent`, Supply Satchel + Crossfires, multi-phase Bosses/Sub-Parts + `5+` stacked **Combat Situations**, Retreat/Trauma/Rewards) and asserting byte-for-byte native-vs-WASM JSON parity. |
| **Godot Headless Combat Presentation Seam (GUT)** | Headless GUT suites driving `BattleArena.tscn`, `BattleCameraRig`, `BattlePlaybackClock`, targeting controller, `AUTO` priority controller, and Starlight Ink HUD widgets against deterministic `client_view` + `BattleEvent` fixtures across Web 16:9 and Mobile Portrait viewports. |
| **Deterministic Playtest Capture Seam** | `bash scripts/record_playtest.sh` (Godot MovieWriter `--fixed-fps 24` + `ffmpeg`) running automated `3v3`, `4v8` swarm, `Crossfire`+`Item`, and Boss + `5+` **Combat Situations** battles, verifying zero GDScript errors, zero WebGL2 shader warnings, and readable framing. |

---

## 3. Implementation Roadmap (`ready-for-agent` Issues)

```mermaid
flowchart LR
    I66["#66 Sim Core client_view & Auto-Advance (Map #1)"] --> T89["#89 CTB, Cylinder AP, 11 Statuses & Depth-2 Pipeline"]
    T89 --> T92["#92 5 Classes, 4 Enemy Factions, Utility AI, Retreat & Trauma"]
    T92 --> T93["#93 Supply Satchel Items & 15-Pair Crossfire Combos"]
    T93 --> T94["#94 Multi-Phase Bosses, Sub-Parts, Adds & Combat Situations"]

    T95["#95 Variant A Camera Rig, BattlePlaybackClock & 2-Row Swarm Arena"] --> T96["#96 3D Tap Targeting, Aim Pad, 5 Target Previews & PendingIntent VFX"]
    T95 --> T97["#97 Combat HUD Deck, Boss Bar, Situations Drawer, Speed/AUTO & Mobile Flow"]
    I86["#86 Starlight Ink UI Kit (Map #30)"] --> T96
    I86 --> T97

    T94 --> T98["#98 E2E Combat Event Playback & Automated Playtest Verification"]
    T96 --> T98
    T97 --> T98
    I53["#53 Authoritative Battle RPC & Cache (Map #1)"] --> T98
```

| Wave | Issue | Blocked By | Scope |
| :--- | :--- | :--- | :--- |
| **Wave 1 (Frontier)** | [Godot 3D: Graduate Variant A PS1 Hybrid Cuts camera rig, BattlePlaybackClock, and staggered 2-row swarm arena](https://github.com/snackpackgames/ansible/issues/95) (`#95`) | None *(starts immediately)* | Production `BattleArena.tscn` 2-row Chevron Amphitheater Terrace (`1–8` enemies + `3+1` Squad), Variant A PS1 Hybrid Cuts `BattleCameraRig` (incl. `91c135c` Victory Orbit & bounded targeting nudges), and dedicated `BattlePlaybackClock` (`1x`/`2x`/`FAST`, Reduced Camera Motion, `Engine.time_scale = 1.0`). |
| **Wave 1 (Queued on Map #1)** | [Sim Core: Dynamic CTB Action-Value timeline, 5-chamber Cylinder AP, 11 statuses, Holo-Shield, and Depth-2 Turn Pipeline](https://github.com/snackpackgames/ansible/issues/89) (`#89`) | `#66` | Integer CTB AV timeline + live preview, shared 5-chamber Cylinder AP (`3/5` / `4/5` Guest), `3+1` vs. `1–8` rows, 4-stat scaling + bounded Hit/Evasion, 11 statuses + Holo-Shield + expiry fix, 5 enemy + 3 ally target modes, and Depth-2 FIFO triggers. |
| **Wave 2** | [Sim Core: 5 launch Battle Classes, 4 Enemy Factions, Hybrid Utility AI, PendingIntent, Retreat, Injury/Scar, and BattleRewards](https://github.com/snackpackgames/ansible/issues/92) (`#92`) | `#89` | `BattleClass` / `OutpostRole` / `EnemyFaction` split, 5 class kits + universal `Guard`, 4 enemy factions + 5 Utility AI policies + `PendingIntent`, Speed-RNG `Flee`, `Injury`/`Scar` permadeath triage (Guest immune), and `Scrap`/`Intel` `BattleRewards`. |
| **Wave 2** | [Godot 3D & Touch Ergonomics: Direct 3D tap targeting, Aim Helper Pad, 5 target-mode previews, and PendingIntent telegraphs](https://github.com/snackpackgames/ansible/issues/96) (`#96`) | `#95`, `#86` | `≥ 88px` 3D tap halos + 2-tap confirm, floating Row pills, Aim Helper Pad, Target Telemetry Ribbon (`!Steady && interruptible`), smart auto-collapsing plates, 5 target-mode + `SingleDownedAlly` previews, and enemy-side-only `PendingIntent` telegraphs + Squad threat pills. |
| **Wave 2** | [Godot Battle HUD & Session Flow: Full Command Deck, Boss HP bar, Combat Situations drawer, 1x/2x/FAST, client AUTO, and mobile lifecycle](https://github.com/snackpackgames/ansible/issues/97) (`#97`) | `#95`, `#86` | 5-command deck (incl. partner-bound `Crossfire` & `Item` Satchel), live CTB strip + Timed Hazard pips, Boss HP bar, adaptive `0`/`1–2`/`3+` collapsible **Combat Situations** drawer + atmosphere layering, Top-Right Utility Cluster, client-side `AUTO`, mobile pause freeze, cold-boot resume, and `user://preferences.cfg`. |
| **Wave 3** | [Sim Core: Expedition Supply Satchel (Item command), 2-tier revives, and 15-pair Crossfire synergy combos](https://github.com/snackpackgames/ansible/issues/93) (`#93`) | `#92` | Squad-shared **Expedition Supply Satchel** (`0` AP, `75%` CTB, usable while `Shock`ed, 10 launch `ItemDef`s, `Smelling Salts` & `Lazarus Injector` `downed_trauma` triage) and all 15 Battle-Class **Crossfire** pairs (`3 AP`, dual CTB shift, atomic `SureHit`). |
| **Wave 4** | [Sim Core: Multi-phase Boss encounters, Destructible Sub-Parts, add-spawning, and unbounded Combat Situations](https://github.com/snackpackgames/ansible/issues/94) (`#94`) | `#93` | `EncounterConfig`, 1-slot Boss CTB + Destructible Sub-Parts, `2–3` phase transitions in `PostExecValidation`, Boss CC guardrails (`Steady`, `50%` AV Delay, `Shock` scope, `Unstoppable`), `≤ 8` add-spawning, unbounded `Vec<ActiveSituation>` + Timed CTB Hazards + 8 launch presets, and WASM parity tests. |
| **Wave 5 (Integration)** | [Integration: End-to-end Map #6 combat BattleEvent playback, audio pacing hooks, and automated playtest verification](https://github.com/snackpackgames/ansible/issues/98) (`#98`) | `#94`, `#96`, `#97`, `#53` | Full `BattleSceneController` sequencing of all Map `#6` `BattleEvent`s through `BattlePlaybackClock` & `BattleCameraRig`, pitch-locked `1.0x` audio pacing compliance, and automated `3v3` / `4v8` / Boss + `5+` **Combat Situations** GUT + `record_playtest.sh` verification. |

---

## 4. Explicitly Out of Scope (Deferred)

- **Real-time action combat or free-roaming grid movement** (combat uses cinematic line-up staging).
- **Synchronous PvP arena battles** (multiplayer focus is async Shared Squads under [Map #26](https://github.com/snackpackgames/ansible/issues/26)).
- **Separate per-Drifter weapon ammo counters and reload turns** (shared **Cylinder AP** is the sole chamber resource; see [0070 resolution](../wayfinder/resolutions/0070-battle-consumables-ammo-crossfire-combos.md)).
- **Drifter skill/passive tree unlock curves, loadout editing UI, and bond bonuses** (scoped to [Map #11](https://github.com/snackpackgames/ansible/issues/11) and [Map #21](https://github.com/snackpackgames/ansible/issues/21)).
- **Consumable crafting/pricing, Satchel slot expansion upgrades, Medbay Scar removal research, and POI/Narrative encounter generation** (scoped to [Map #16](https://github.com/snackpackgames/ansible/issues/16) and [Map #21](https://github.com/snackpackgames/ansible/issues/21)).
- **Full Synth-Western audio asset authoring & global cross-screen responsive shell** (handled under [Map #30](https://github.com/snackpackgames/ansible/issues/30) issues `#84` and `#85`).
