# Resolution: [Grilling] Battle consumables (Item menu), ammo/reload rules, and Drifter synergy combos (#70)

- **Parent Map:** [Map: Turn-Based Squad Combat System (PS1-Era Cinematic Line-Up)](https://github.com/snackpackgames/ansible/issues/6)
- **Ticket:** [[Grilling] Battle consumables (Item menu), ammo/reload rules, and Drifter synergy combos](https://github.com/snackpackgames/ansible/issues/70)
- **Resolved:** 2026-12-07

## Locked Decisions

### 1. Weapon Ammo / Reload Rules — Ruled Out of Scope
- Separate per-Drifter weapon ammo counters and reload turns are **ruled out of scope** on [Map: Turn-Based Squad Combat System (PS1-Era Cinematic Line-Up)](https://github.com/snackpackgames/ansible/issues/6).
- The Squad's shared 5-chamber **Cylinder AP** pool remains the sole spaghetti-western chamber resource (individual Battle Classes may still theme skills/passives around Cylinder AP without introducing a separate per-weapon magazine counter).

### 2. `Item` Core Command & **Expedition Supply Satchel**
- **Inventory Ownership & Scope:** Battle consumables live in a Squad-shared **Expedition Supply Satchel** (distinct from the at-risk **Expedition Cargo Hold** storing Scrap, Intel, and faction salvage). Packed from the **Ansible** stockpile before Expedition departure and usable in combat by **any living Drifter, including the 4th borrowed Guest Drifter**.
- **Capacity & Persistence:**
  - Base capacity: **`4` distinct item slots** (expandable via Ship and Ansible upgrades on downstream maps).
  - Tiered per-item stack caps (`3` common / `2` tactical & Smelling Salts / `1` Cylinder Loader & Lazarus Injector).
  - **Consumption & Loss Rules:** Used items are consumed immediately and permanently. Unused items in the **Expedition Supply Satchel** return safely on **Extraction** or **Retreat**, and are **forfeited on Squad Wipe** (anything left stored back at the **Ansible** stash remains safe).
- **Action Economy & Status Interaction:**
  - Consumes the acting Drifter's turn.
  - **`0` net Cylinder AP** (neither spends nor generates AP).
  - **`75%` Quick CTB recovery** (`recovery_pct = 75`).
  - **Usable while `Shock`ed** (items are not special skills, providing a tactical relief valve when silenced or AP-starved).
- **Potency Scaling & Turn Pipeline Integration:**
  - Heals and `Holo-Shield` items scale by **percentage of target Max HP**; thrown Frontier Ordnance uses **fixed tier power + fixed status durations** (no user-stat scaling, keeping items relevant from Level 1 to endgame without allowing low-`tech` Drifters to out-heal Shamans).
  - Thrown Frontier Ordnance is **`SureHit`** (bypasses evasion).
  - Routes through the canonical 7-stage **Turn Pipeline** as a primary `ExecuteAction` emitting `ItemUsed { actor_id, item_id, remaining_stack }` + `CameraCue`, participating normally in Depth `1 → 2` reactive triggers (`OnStatusOrThreshold`, `OnCritOrKill`, etc.).

#### Launch `ItemDef` Catalog (`10` Data-Driven Items)
Adds `SingleDownedAlly` target mode alongside existing ally/enemy target modes:

| Category | Item Name | `max_stack` | Target Mode | Effect |
| :--- | :--- | :---: | :--- | :--- |
| **Med-Stims & Tonics** | **Stimpak** | `3` | `SingleAlly` | Restores `35%` Max HP |
| **Med-Stims & Tonics** | **Tonic** | `3` | `SingleAlly` | Cleanses all debuffs + restores `15%` Max HP |
| **Field Tech Boosters** | **Holo-Cell** | `2` | `SingleAlly` | Grants `30%` Max HP `Holo-Shield` |
| **Field Tech Boosters** | **Overdrive Amp** | `2` | `SingleAlly` | Applies `Overclock` + `Haste` (`2` turns) |
| **Frontier Ordnance (`SureHit`)** | **Thermite Canister** | `3` | `Splash` | Fixed tier damage + `Burn` |
| **Frontier Ordnance (`SureHit`)** | **EMP Charge** | `2` | `Row` | Fixed tier damage + `Shock` |
| **Frontier Ordnance (`SureHit`)** | **Flash Grenade** | `2` | `Row` | Fixed tier damage + `Blind` + `Shred` |
| **AP Utility** | **Cylinder Loader** | `1` | `SelfOnly` | Immediately grants `+2 Cylinder AP` (clamped to `5`) |
| **Mid-Battle Revives** | **Smelling Salts** | `2` | `SingleDownedAlly` | Revives downed Drifter at `35%` Max HP (`Scarred` trauma) |
| **Mid-Battle Revives** | **Lazarus Injector** | `1` | `SingleDownedAlly` | Revives downed Drifter at `100%` Max HP (clears downing trauma) |

#### Mid-Battle Revive & `Injury`/`Scar` Triage Contract
Refines the downing triage rule from [[Grilling] Enemy factions, AI intent policies, retreat, and battle reward rules](https://github.com/snackpackgames/ansible/issues/10):
- `Sim Core` tracks a per-battle `downed_trauma` state per core Drifter:
  - `None` (default)
  - `FatalRisk` (set whenever the Drifter drops to `0 HP`)
  - `Scarred` (set when a downed Drifter is revived mid-battle via **Smelling Salts**)
  - Reset back to `None` when revived mid-battle via **Lazarus Injector** (unless downed *again* later in the same battle)
- **On Mid-Battle Revive:** Clears active debuffs and re-inserts the revived Drifter into the CTB timeline at `100% base_av`. Borrowed Guest Drifters can also be revived mid-battle and remain immune to `Injury`, `Scar`, and permadeath.
- **On `BattleEnded` (Victory, Retreat, or Squad Wipe):**
  - `downed_trauma == None`: No trauma, no permadeath roll.
  - `downed_trauma == Scarred` (revived by **Smelling Salts** and still alive when the battle ends in Victory or Retreat): **Avoids the permadeath roll**, still receives **`Injury` + `+1 Scar`** (capped at `1 Injury` + `1 Scar` per battle even if downed and revived via **Smelling Salts** multiple times).
  - `downed_trauma == FatalRisk` (still at `0 HP` at `BattleEnded` — including being downed again after an earlier revive): Normal `BattleEnded` permadeath curve (`0% → 15% → 35% → 60% → 75%`) plus `Injury` + `+1 Scar` on survival.

### 3. **Crossfire** — Active Paired-Drifter Synergy Combos
- **Unlock Model (`15` Battle-Class Pairs):** All **`15`** unique pairs of the 5 launch Battle Classes (`10` cross-class pairs + `5` same-class Twin pairs) are defined via data-driven `CrossfireDef` records and are **available immediately at Level 1** whenever two qualifying living Drifters are deployed together — **including pairs formed with the 4th borrowed Guest Drifter**.
- **Menu Placement & Partner Selection:**
  - Nested inside the acting Drifter's **`Skills`** submenu (preserving the 5-item core menu: `Attack` / `Skills` / `Guard` / `Item` / `Flee`).
  - Lists **one explicit partner-bound entry per living squadmate** (max `2` rows in a 3-Drifter Squad, max `3` rows in a `3+1` Squad — e.g., `Crossfire: <Name> [w/ Vega]`), passing `(actor_id, partner_id, crossfire_id)` directly to `Sim Core`. Eliminates ambiguity when two squadmates share a Battle Class and makes the partner's CTB delay preview exact.
  - **Partner Readiness Prerequisite:** Partner must be **alive**, **not `Stun`ned**, and **not `Shock`ed** (unavailable entries show greyed-out reason badges).
- **Resource & CTB Tempo Cost:**
  - **`3 Cylinder AP`** from the shared Squad pool.
  - **Actor CTB Cost:** Resets at **`125%` Heavy CTB recovery**.
  - **Partner CTB Cost:** Adds **`+50% base_av` CTB delay** (both shifts previewed live on the CTB turn strip before committing).
  - No arbitrary per-battle hard cap (paced naturally by `3 Cylinder AP` + dual CTB tempo commitment).
- **Turn Pipeline, Effect Variety, & Camera Choreography:**
  - Executes as a single atomic **Depth `0`** action inside `ExecuteAction` (`PreExecValidation` verifies `3 Cylinder AP` plus Actor & Partner readiness).
  - Emits `CrossfireExecuted { actor_id, partner_id, crossfire_id }` paired with a dedicated **Dual-Drifter PS1 Hard-Cut `CameraCue`** compatible with [[Prototype] PS1-era Final Fantasy cinematic battle camera choreography](https://github.com/snackpackgames/ansible/issues/9)'s Variant A Hybrid Cuts.
  - **`SureHit = true`** by default (3-AP showstoppers bypass normal evasion).
  - **Stat Scaling & Buffs:** Uses combined Actor + Partner scaling stats declared on `CrossfireDef`; `Overclock` boosts output once (`+30%`, non-stacking) if *either* partner holds `Overclock`.
  - **Effect Variety:** Reuses `SkillDef` effect primitives (`SingleEnemy`, `Splash`, `Row`, `AllEnemies`, `Ricochet`, `AllAllies`, statuses, `Holo-Shield`, heals, `av_shift_pct`) so the 15 pairs span offensive finishers, crowd control, and defensive/utility showstoppers.
  - **Depth-2 Reactive Triggers:** Both partners' passives may trigger at Depth `1 → 2` under the existing `1 proc/passive/action` cap; enemy counter-triggers (`OnDamagedOrDodged`) target the initiating **Actor**.

## Domain Model & Downstream Impact

- **Updated [GLOSSARY.md](../../../GLOSSARY.md):** Added canonical terms **Expedition Supply Satchel** and **Crossfire**.
- **Updated [Map: Turn-Based Squad Combat System (PS1-Era Cinematic Line-Up)](https://github.com/snackpackgames/ansible/issues/6) `Out of scope`:** Ruled separate per-Drifter weapon ammo counters and reload turns out of scope.
- **Downstream Cross-Map Handoffs (No new Map `#6` tickets required):**
  - [Map: Ansible Outpost Base Building, Research & Passage of Time](https://github.com/snackpackgames/ansible/issues/21) & [Map: Roguelike Expeditions, Fog-of-War Star Map, Ships & Narrative Scenes](https://github.com/snackpackgames/ansible/issues/16): Consumable crafting/pricing, **Expedition Supply Satchel** slot expansion upgrades (`4` base slots), and loot/rarity tuning for **Smelling Salts** and ultra-rare **Lazarus Injectors**.
  - [Map: Drifters, Roster & Low-Poly 3D Recolorable Character Pipeline](https://github.com/snackpackgames/ansible/issues/11): Optional future Drifter relationship/bond bonuses layered atop the Level-1 Battle-Class **Crossfire** matrix.
