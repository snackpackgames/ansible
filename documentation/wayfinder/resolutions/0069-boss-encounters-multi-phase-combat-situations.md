# Resolution: [Grilling] Boss encounters, multi-phase enemies, and combat Situation modifiers (#69)

- **Parent Map:** [Map: Turn-Based Squad Combat System (PS1-Era Cinematic Line-Up)](https://github.com/snackpackgames/ansible/issues/6)
- **Ticket:** [[Grilling] Boss encounters, multi-phase enemies, and combat Situation modifiers](https://github.com/snackpackgames/ansible/issues/69)
- **Resolved:** 2026-12-07

## Locked Decisions

### 1. Boss CTB Action Economy & Destructible Sub-Parts
- **1-to-1 CTB Timeline Integrity:** Every Boss occupies strictly **1** slot on the dynamic **Action Value (AV)** timeline (no hidden multi-pip actors), preserving live turn-strip preview readability, `Pending Intent` telegraphs, and deterministic Rust **Sim Core** state.
- **Boss Tempo Levers:** Bosses keep pace against a `3+1` **Drifter** **Squad** through elevated `speed`, `75%` Quick setup skills, escorts/adds, **Phase Transitions**, and optional **Destructible Sub-Parts**.
- **Destructible Sub-Parts (`parent_boss_id`):** Modular boss components (e.g., *Shield Generator*, *Mortar Turret*) are modeled as real enemy combatants occupying slots inside the `1–8` staggered two-row formation (`#68`), so `SingleEnemy`, `Splash`, `Row`, `AllEnemies`, and `Ricochet` interact with them naturally:
  - Defeating a Sub-Part fires a data-driven **Part-Break Effect** on its parent Boss (e.g., stripping **Holo-Shield**, disabling a linked Boss skill, or inflicting `Shred` / `AV Delay`) and emits `PartBroken`.
  - Defeating the Parent Boss immediately destroys/routs all remaining linked Sub-Parts so the encounter ends cleanly.

### 2. Multi-Phase Boss Transitions (`PostExecValidation`)
- **Segmented Continuous HP Bar (`2–3` Phases):** Bosses display a single continuous HP bar marked with visible phase threshold notches (`2` phases typical for sector bosses, up to `3` for apex bosses).
- **Pipeline Timing & Overflow Policy:** Phase transitions check and fire **once** per threshold during `PostExecValidation` (after the triggering primary action and Depth `1–2` triggers resolve, before advancing CTB):
  - **Default (`clamp_at_phase_gate: false`):** Overflow damage carries through normally (rewarding massive `Crossfire` / CRIT setups; lethal hits kill cleanly).
  - **Apex Opt-In (`clamp_at_phase_gate: true`):** Rare story/apex bosses can clamp damage at a phase boundary when a visual/mechanical form change must play.
- **Debuff Retention (Anti-Feel-Bad):** Crossing a phase threshold **preserves** non-CC player debuffs (`Burn`, `Shred`, `Marked`, `Blind`, `Slow`) and clears only active `Stun` plus any stale Phase 1 **`Pending Intent`** (unless a specific `PhaseDef` explicitly sets `cleanse_all_debuffs: true`).
- **Data-Driven Phase Entry Payload:** A `PhaseDef` transition can trigger any combination of:
  1. Swapping/unlocking `ai_policy`, phase `skills`, and optional stat scaling (`speed`, `tech`, `aim`),
  2. Granting a phase **Holo-Shield** burst,
  3. Spawning reinforcements (obeying the `≤ 8` vacant-slot cap and `100% base_av` rule),
  4. **Injecting or removing a `Combat Situation` mid-battle** (e.g., Phase 2 opens *Thermal Surge* or *Overcharged Grid*),
  5. Immediately locking a telegraphed Phase 2 **`Pending Intent`** wind-up (giving the Squad a fair counterplay window rather than firing an unavoidable surprise attack mid-player-turn).

### 3. Boss Status & Crowd-Control Resilience (Anti-Lockout Model)
Bosses are **never blanket-immune** to the 11 canonical statuses (`#8`), preserving every **Battle Class**'s tactical kit under four transparent guardrails:
1. **`Steady` (Post-Stun Immunity):** **`Stun`** still interrupts any interruptible **`Pending Intent`** wind-up (putting that signature skill on cooldown per `#10`), then automatically grants **`Steady`** (`2` Boss turns of `Stun` immunity) displayed visibly on the Boss status bar. While `Steady` is active, target telemetry suppresses `⚡ BREAK` and client-side `AUTO` (`#71`) skips wasting `Stun` skills.
2. **Halved Timeline Disruption:** Direct **`AV Delay`** effects apply at **`50%`** strength against Bosses (alongside Boss `grit` status-resistance scaling).
3. **Boss `Shock` Scope:** **`Shock`** deals full `Tech`-scaled EMP Upkeep DoT and silences normal Boss cooldown skills (forcing basic attacks), while **Phase Transitions** and **already-locked `Pending Intent` wind-ups** still resolve (keeping `Stun` as the dedicated wind-up breaker while `Shock` still disrupts buffs, summons, and cooldown kits).
4. **Rare `Unstoppable` Wind-Ups:** `PendingIntent` carries `interruptible: bool` (default `true`). Rare apex Boss ultimates may set `interruptible: false`, displaying a distinct `⚠ UNSTOPPABLE` telegraph so players brace with `Guard`, **Holo-Shield**, or `Item` instead of attempting a `Stun`.

### 4. Add-Spawning Within `1–8` Enemy Slots & Boss Victory Cleanup
- **Vacant-Slot Cap (`≤ 8`):** Summoned adds spawn into an open slot in their preferred row (`Front` or `Back`), falling back to any vacant slot up to the hard `8`-living-enemy arena ceiling (`#68`). If all `8` slots are full, the summon converts into a fallback self-buff (e.g., `Overclock` or **Holo-Shield**).
- **Entry Tempo:** Newly spawned adds enter the CTB timeline at **`100% base_av`** (never acting on the exact turn they spawn), guaranteeing a fair **Squad** response window.
- **Anti-Farming & Auto-Rout:** Spawned adds carry `summoned: true` (`0` extra loot/XP to prevent add-farming). Defeating the Boss immediately routs/destroys all `summoned: true` adds (while non-summoned bodyguards/co-bosses must still be defeated).

### 5. Unbounded `Combat Situation` System (Hybrid Rule Modifiers + Timed CTB Hazards)
- **Canonical Term (`Combat Situation`):** Added to [GLOSSARY.md](../../../GLOSSARY.md). Represents an encounter-level environmental hazard or battlefield condition linked to a Star Map **POI** or Boss arena.
- **Unbounded Count (`Vec<ActiveSituation>`):** **No hard cap** on simultaneous active **Combat Situations** (`0–2` typical; `5+` fully supported for extreme/boss/chaos encounters). Evaluated in deterministic array order across Turn Pipeline hooks (`OnBattleStart`, `OnTurnStart`, `OnDamageCalc`, `OnStatusApplied`, `OnEndTurn`).
- **Additive Clamped Stacking:** Percentage modifiers in the same bucket stack **additively** and clamp to safe deterministic bounds (e.g., damage/mitigation `-50%..+150%`, hit/crit deltas `-40%..+40%`, CTB recovery `50%..175%`) so `5+` stacked situations remain dramatic without broken zero-damage or infinite-loop math.
- **Timed CTB Hazards (Hybrid Option B):** Situations flagged as Timed Hazards own a neutral `current_av` (`base_av = 10000 / hazard_speed`), appear as distinct amber hazard pips on the CTB turn strip, tie-break strictly **after** Players and Enemies on identical `AV == 0`, cannot be targeted or `Stun`ned, and execute telegraphed arena/row effects countered by `Guard`, **Holo-Shield**, or `Item`.
- **Dynamic Mid-Battle Mutation:** Boss phases or encounter triggers may add or remove **Combat Situations** mid-battle (`SituationAdded` / `SituationRemoved`).
- **Adaptive HUD & WebGL2 Visual Layering:**
  - `0` active → hidden.
  - `1–2` active → compact tappable **Situation Pills** tucked under the left side of the Turn Order strip (clear of the Top-Right Utility Cluster `[1x/2x/FAST][AUTO][⚙]` from `#71`).
  - `3+` active (including `5+` chaos encounters) → auto-collapses into a single **`⚡ N CONDITIONS ▾`** badge opening a scrollable **Starlight Ink** overlay drawer listing every active **Combat Situation**, its rule text, and any Timed Hazard AV countdown.
  - **WebGL2 Atmosphere Precedence:** Highest-priority biome situation drives base arena lighting/skybox, while up to `2` secondary hazards layer lightweight particle/ambient accents.

#### Launch Catalog of 8 Data-Driven `Combat Situation` Presets
| Situation ID | Typical POI / Source | Mode | Mechanical Effect |
| :--- | :--- | :--- | :--- |
| **`Static Storm`** | Scrap Nebula | Timed CTB Hazard + Rule | `+20%` `Tech` potency; periodic lightning hazard deals light EMP damage + `Shock` chance to unshielded combatants. |
| **`Thermal Surge`** | Solar Flare / Reactor | Timed CTB Hazard + Rule | `Burn` DoT deals `+35%` damage; periodic solar flare scorches all un-`Guard`ed combatants with light damage + `1` `Burn`. |
| **`Close Quarters`** | Derelict Saloon | Passive Rule | `+20%` Crit Chance and `-15%` Evasion for all combatants. |
| **`Heavy Gravity`** | High-Gravity Mesa | CTB / Mitigation Rule | Heavy `125%` CTB skills incur `+15%` extra recovery (`140%`); all combatants gain `+15%` `Grit` mitigation. |
| **`Jamming Field`** | Bandit Relay | Accuracy Rule | `-15%` base Hit chance on non-`SureHit` attacks unless target is `Marked`. |
| **`Zero-G Drift`** | Void Anomaly | Timeline / Bounce Rule | `AV Delay` & `AV Advance` effects are `+50%` stronger; `Ricochet` gains `+1` extra bounce. |
| **`Corrosive Fog`** | Acidic Badlands | Armor Rule | `-20%` effective `Grit` mitigation for all combatants; `Shred` lasts `+1` turn. |
| **`Overcharged Grid`** | Ansible Facility / Boss Core | Resource Rule | Squad starts with `+1` bonus **Cylinder AP** (capped at `5`); `Overclock` buffs grant `+45%` instead of `+30%` for both sides. |

### 6. `EncounterConfig`, Boss HUD Bar, `BattleEvent` Extensions & Reward Integration
- **`EncounterConfig` Contract on `BattleState`:**
  - `encounter_tier`: `Standard` | `Elite` | `Boss`
  - `retreat_allowed: bool` + `retreat_lock_reason: Option<String>` (defaults `false` for `Boss` encounters and flagged `No-Retreat` ambushes, showing a greyed-out `Flee` button with badge like `"BOSS LOCK"` / `"AMBUSHED"`)
  - `initiative_bias`: `Neutral` | `SquadAmbush` (`-25%` initial Squad AV) | `EnemyAmbush` (`-25%` initial Enemy AV)
  - `situations: Vec<SituationId>` (unbounded ordered list)
  - `boss_drop_table_id: Option<String>` (plugs into `#10`'s `BattleRewards` alongside the `Boss` tier multiplier; routes salvage into **Expedition Cargo Hold** unless Map `#16` handles post-Boss extraction)
- **Boss HUD Bar:** Boss-flagged enemies render a prominent top-center **Starlight Ink** nameplate/HP bar (phase threshold notches, **Holo-Shield** overlay, `Steady` + debuff icons, and active **`Pending Intent`** callout; stacked slim bars for co-bosses), while adds and Sub-Parts use standard overhead plates.
- **`BattleEvent` Stream Extensions (Deterministic Playback Across `1x`/`2x`/`FAST` + Reduced Camera Motion):**
  - `BossPhaseChanged { boss_id, from_phase, to_phase, phase_name, banner_text }`
  - `CombatantSpawned { combatant, slot_index, row, source_id }`
  - `PartBroken { part_id, parent_boss_id, break_effect }`
  - `SituationAdded { situation_id, source }` / `SituationRemoved { situation_id }`
  - `HazardTriggered { situation_id, affected_ids }`

## Domain Model & Downstream Impact

- **Updated [GLOSSARY.md](../../../GLOSSARY.md):** Added canonical term **Combat Situation** (retiring vague bare `Situation` and synonyms like `biome effect` / `terrain buff`).
- **Downstream Cross-Map Handoffs (No new Map `#6` tickets required):**
  - [Map: Roguelike Expeditions, Fog-of-War Star Map, Ships & Narrative Scenes](https://github.com/snackpackgames/ansible/issues/16): POI and Narrative Scene combat handoffs populate `EncounterConfig` (`encounter_tier`, `retreat_allowed`, `initiative_bias`, and `0..N` **Combat Situation** IDs) and determine whether an Expedition Boss victory triggers immediate Extraction.
  - [[Grilling] Mobile & browser responsive layout and touch ergonomics across all game screens](https://github.com/snackpackgames/ansible/issues/32) (Map `#30`): Reserve the top-center Boss HP bar (phase notches + `Steady` badge) and adaptive left-side **Combat Situation** pill / `⚡ N CONDITIONS ▾` drawer in the C2 **Starlight Ink** HUD layout.
- **Map `#6` Status:** All 8 charted tickets under [Map: Turn-Based Squad Combat System (PS1-Era Cinematic Line-Up)](https://github.com/snackpackgames/ansible/issues/6) are now resolved and ready for `/wayfinder-handoff`.
