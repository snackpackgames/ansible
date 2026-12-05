# Resolution: [Grilling] Enemy factions, AI intent policies, retreat, and battle reward rules (#10)

- **Parent Map:** [Map: Turn-Based Squad Combat System (PS1-Era Cinematic Line-Up)](https://github.com/snackpackgames/ansible/issues/6) (`#6`)
- **Ticket:** [[Grilling] Enemy factions, AI intent policies, retreat, and battle reward rules](https://github.com/snackpackgames/ansible/issues/10) (`#10`)
- **Resolved:** 2026-12-01

## Locked Decisions

### 1. Four Launch `EnemyFaction`s & Archetype Taxonomy
Enemies are modeled with a dedicated **`EnemyFaction` + `EnemyArchetype`** taxonomy (retiring prototype `DrifterRole::Raider` and keeping enemy kits separate from Drifter `BattleClass` and `OutpostRole`). Four factions ship at launch, each built around distinct mechanical niches over our 11 statuses and `Holo-Shield`:

| Enemy Faction | Mechanical Niche | Typical `1–8` Formation |
| :--- | :--- | :--- |
| **Void Raiders** | Outlaw gunfighters: `Marked` setups, high-crit bursts, `Burn` incendiary rounds, `Opportunist` focus-fire | Balanced 2–5 outlaw posses |
| **Scrap Drones** | Autonomous salvage/security bots: `Holo-Shield` barriers, `Shock` chains, `Overclock` buffs, `Support` repair/shield loops | Shielded 3–6 bot clusters |
| **Xenobeasts** | Uncharted alien predators: high `speed`, pack `Swarm` aggression, `Burn`/acid DoTs, `Slow` pounces, low tech / high mobility | Large 4–8 staggered swarms or apex packs |
| **Frontier Syndicate** | Disciplined rival-corp claim-jumpers warring over Ansible infrastructure: frontline `Taunt` riot troopers, `Shred` armor-breakers, `Blind` flashbangs, telegraphed orbital/artillery wind-ups | Structured 2-row tactical squads |

- **Worldbuilding Split:** Narrative lore explaining corporate territorial conflict over Ansible infrastructure and the sought-after uncharted frontier resource driving it is separated out onto [Map: Ansible Outpost Base Building, Research & Passage of Time](https://github.com/snackpackgames/ansible/issues/21) rather than blocking combat specs.

### 2. Hybrid Deterministic Utility-Scoring AI & Tiered Intent Telegraphs (`Sim Core`)
Enemies use **per-enemy skill cooldowns** (no shared AP pool) driven by a **Hybrid Utility-Scoring AI** paired with flagged 1-turn **Signature Wind-Ups**:
- **5 Reusable AI Policy Profiles:**
  - `Opportunist` — prioritizes `Marked` and low-HP targets
  - `Bruiser` — prioritizes high-damage strikes and frontline cleave
  - `Disruptor` — prioritizes applying missing debuffs (`Blind`, `Shock`, `Shred`, `Slow`)
  - `Support` — heals/shields wounded allies or applies `Overclock` to top damage dealers
  - `Swarm` — cheap, fast pressure and pack-synergy attacks
- **Deterministic Integer Scoring + Small Seeded Jitter:** Legal `(skill, target)` candidates are scored in integer points against live battle state (`Marked`, HP%, `Holo-Shield`, `Guard`, AoE count, debuff coverage, cooldown readiness), adding a small deterministic `rng_state` jitter (`0..=10` pts) before deterministic `slot_index` tie-break so encounters feel organic while staying 100% replay-deterministic in Nakama WASM.
- **Hard Combat Overrides:**
  - Active **`Taunt`** strictly restricts enemy single-target offensive skills to the taunting Drifter (AoE, Row, and Support skills continue scoring normally).
  - **`Stun`** skips the enemy's turn and **interrupts any active Signature Wind-Up**, putting that signature skill onto cooldown.
- **Tiered Intent Telegraphs & Redacted `client_view` Contract:**
  - **Normal turns:** Compact role/posture indicator plus inspectable per-enemy skill cooldown pips.
  - **Signature Wind-Ups:** On Turn A, the enemy locks a `PendingIntent { skill_id, skill_name, target_mode, locked_target_ids, locked_row }` (exposed directly in redacted `client_view` for battlefield target/row reticles and CTB strip warnings). On Turn B, it unleashes the move; if a locked single target died before Turn B, the AI deterministically re-targets via its scorer rather than whiffing.

### 3. Retreat (`Flee`) Speed-RNG Formula & Punishing Expedition Penalties
- **Availability:** Disabled (`0%`, greyed out with reason badge) in flagged Boss or No-Retreat ambush encounters; available on any core or borrowed Guest Drifter's turn in standard encounters.
- **Deterministic Speed-RNG Formula:**
  ```text
  escape_chance = clamp(50 + (actor_speed - avg_living_enemy_speed) * 3 + failed_flee_attempts * 15, 25, 85)
  ```
  Rolled deterministically via `Sim Core`'s `rng_state`.
- **On Failure:** Consumes the acting Drifter's turn (`100%` CTB recovery, `+0` Cylinder AP), exposing the Squad to enemy turns while adding `+15%` cumulative pity bonus to subsequent attempts in the same battle.
- **On Success (`BattleOutcome::Retreated`):**
  1. Forfeits **100%** of battle loot and XP from that fight.
  2. Preserves all HP and status attrition taken so far.
  3. Leaves the **POI unexplored/uncleared** and pulls the Squad back (random nodes can be retried/rerolled; fixed fights must be routed around or retried).
  4. Costs **`1` extra Expedition time/step** (no cargo jettison tax).

### 4. Acute `Injury` vs. Persistent `Scar` Escalating Permadeath Model & Guest Immunity
Replaces the legacy 2016 GDD's flat permadeath with a punishing-but-fair two-layer trauma system:
- **Temporary `Injury` (Acute Wound):** Inflicted whenever a core Drifter is downed (`0 HP`); imposes **`-20%` Max HP** until rested/treated at the **Ansible** Medbay between Expeditions. Downed Drifters sit out the rest of that battle; if the Squad wins, surviving downed Drifters stabilize at `1 HP` (still Injured) if the Expedition continues.
- **Persistent `Scar` (Lingering Stat Debuff + Escalating Permadeath Risk):** Each surviving downing stamps **`+1 Scar`** immediately at `BattleEnded`, rolling deterministically from a 4-trait data-driven pool (`-10% Max HP`, `-10% Speed`, `-10% Aim`, `-10% Tech`). Each Scar both weakens the Drifter and increments their lifetime permadeath risk (displayed transparently as **Mortality Risk %** before departure):
  - **`0 Scars` (first time downed):** **`0%` permadeath** *(guaranteed survival + fair warning — gains `Injury` + 1st `Scar`)*
  - **`1 Scar`:** **`15%` permadeath**
  - **`2 Scars`:** **`35%` permadeath**
  - **`3 Scars`:** **`60%` permadeath**
  - **`4+ Scars`:** **`75%` cap**
- **Deterministic Roll Timing:** Rolled once per downed core Drifter during `BattleEnded` triage via `rng_state` (emitting `DrifterInjured`, `ScarInflicted`, or `DrifterKilled` events).
- **Medbay Scar Removal:** Scars can be cleared at the **Ansible** Medbay once sufficient tech research is unlocked and dedicated recovery time is spent *(recorded on [Map: Ansible Outpost Base Building, Research & Passage of Time](https://github.com/snackpackgames/ansible/issues/21))*.
- **Borrowed 4th Guest Drifter (`Shared Squad`) Protection:** Strictly **immune to Injuries, Scars, and permadeath** — if downed, they are evacuated for the battle without affecting the lender's roster.

### 5. Data-Driven `BattleRewards`, Split Custody, `Scrap` + `Intel` & Squad Wipe Rules
- **Data-Driven `BattleRewards` Schema:** Replaces prototype hardcoded `scrap_reward` / `holo_data_reward` with a data-driven payload containing:
  - `resources: Vec<{ resource_id, amount, black_box_protected }>` (canonical combat resources: **`Scrap`** and **`Intel`**, retiring prototype placeholder `Holo-Data`, decoupled so Outpost economy tickets can add or refine resources without breaking combat)
  - Faction salvage table rolls (from each defeated enemy's `reward_profile` × encounter tier multiplier via `rng_state`)
  - Per-Drifter XP grants
  - `guest_co_op_eligible: bool`
- **Victory Custody & XP Split:**
  - Surviving core Drifters earn **`100%` battle XP** (banked immediately).
  - Downed-but-surviving core Drifters earn **`50%` battle XP** (killed Drifters earn none).
  - Borrowed 4th Guest Drifter imposes **`0%` XP tax** on core Drifters and sets `guest_co_op_eligible: true` so Nakama triggers lender async co-op credit under [Map: Asynchronous Co-op Multiplayer & Shared Drifter Squads](https://github.com/snackpackgames/ansible/issues/26).
  - `Scrap`, `Intel`, and faction salvage drops route into the at-risk **Expedition Cargo Hold** (requiring Extraction to bank at the Ansible).
- **Squad Wipe (`BattleOutcome::Defeat`):**
  - `0` battle loot and `0` battle XP from the lost fight.
  - Emergency tow beacon returns the surviving core Squad to the **Ansible** after `BattleEnded` Scar mortality triage.
  - Forfeits **`100%` of un-extracted `Scrap` and faction salvage** in the **Expedition Cargo Hold**.
  - Preserves a **`50%` Black-Box `Intel` recovery floor** of carried Expedition `Intel` transmitted by the emergency beacon.

## Domain Model & Downstream Impact

- **Updated [GLOSSARY.md](../../../GLOSSARY.md):** Added canonical terms **Enemy Faction**, **Pending Intent**, **Injury**, **Scar**, **Intel** (retiring prototype `Holo-Data`), and **Expedition Cargo Hold**.
- **Cross-Map Notes Recorded on [Map: Ansible Outpost Base Building, Research & Passage of Time](https://github.com/snackpackgames/ansible/issues/21):**
  - High-tier **Ansible** Medbay research + recovery time can surgically clear Drifter **Scars**.
  - Corporate territorial conflict over Ansible infrastructure (`Frontier Syndicate` & rival corps) and the sought-after uncharted frontier resource driving it (alongside finalizing broader Outpost resources with `Scrap` and `Intel`).
- **Map #6 Frontier Status:** All four originally charted tickets under [Map: Turn-Based Squad Combat System (PS1-Era Cinematic Line-Up)](https://github.com/snackpackgames/ansible/issues/6) are now resolved.
