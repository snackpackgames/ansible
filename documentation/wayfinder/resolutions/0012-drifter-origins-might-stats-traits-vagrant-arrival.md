# Resolution: [Grilling] Drifter species (human & alien), base stats, traits, and vagrant arrival rules (#12)

- **Parent Map:** [Map: Drifters, Roster & Low-Poly 3D Recolorable Character Pipeline](https://github.com/snackpackgames/ansible/issues/11) (`#11`)
- **Ticket:** [[Grilling] Drifter species (human & alien), base stats, traits, and vagrant arrival rules](https://github.com/snackpackgames/ansible/issues/12) (`#12`)
- **Resolved:** 2026-12-09

## Locked Decisions

### 1. Canonical Term (`Origin`) & 4 Launch Playable Origins
Retires legacy placeholder `Species` naming (`Vexari`, `Chitinoid`, `OutlawBot`, `VoidRaider`) in favor of canonical **`Origin`** — representing a **Drifter**'s lineage and bespoke 3D archetype chassis (matching the four established turnaround sheets in `assets/` and [[Prototype] Low-poly 3D character rig and palette-mask recolorable shader for WebGL2](https://github.com/snackpackgames/ansible/issues/14), while remaining cleanly extensible for future alien and human Origins to support a hero-collector roster):

- **Starter Origins (3, unlocked Day 1):**
  1. **`Cyber-Drifter`** (`assets/drifter/`) — Augmented frontier human gunslinger.
  2. **`Signal Mystic`** (`assets/mystic/`) — CRT-headed robed synth/mystic.
  3. **`Model Y33-H4W`** (`assets/yeehaw/`) — Horned industrial frontier mecha-bot.
- **Unlockable Launch Origin (1):**
  4. **`Indemnitor`** (`assets/indemnitor/`) — Talisman-sealed void-touched spacesuit entity; discovered and unlocked into the Saloon recruitment pool via Expedition encounters / Outpost progression milestones.

#### Balanced `65`-Point Lv.1 (`1★`) Origin Stat Profiles & 3-Perk Per-Origin Pools
Every arriving **Drifter** starts from their **Origin**'s balanced `65`-point Lv.1 **`M.I.G.H.T.`** baseline (readable `8–18` per-stat scale) with **`±2` individual roll variance** per stat, plus **`1` permanent `Origin Perk`** rolled randomly from their **Origin**'s 3-perk pool so individual Drifters of the same Origin feel mechanically distinct:

| Launch Origin | Unlock | `M`oxie | `I`ronsight | `G`rit | `H`ustle | `T`ech | Total | Per-Origin Perk Pool (rolls `1` of `3`, permanent) |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **Cyber-Drifter** | **Starter** | 13 | 16 | 10 | 16 | 10 | 65 | *Hair-Trigger* (turn-1 AV head start), *Silver Tongue* (Narrative/Crossfire edge), *Wire-Reflex* (evasion/crit nudge) |
| **Signal Mystic** | **Starter** | 15 | 10 | 11 | 12 | 17 | 65 | *Harmonic Relay* (buff/shield boost), *Deep-Band Telemetry* (+Intel/scanner edge), *Static Intuition* (status resist/potency) |
| **Model Y33-H4W** | **Starter** | 10 | 14 | 17 | 11 | 13 | 65 | *Reinforced Frame* (HP/mitigation bump), *Servo Workhorse* (Outpost Builder/Defender boost), *Stampede Plating* (Guard/Taunt edge) |
| **Indemnitor** | **Unlockable** | 14 | 10 | 14 | 12 | 15 | 65 | *Talisman Seal* (status/Combat Situation resist), *Void-Touched Reach* (debuff/salvage edge), *Uncanny Aura* (Crossfire/Narrative weirdness) |

### 2. Canonical 5-Stat Block: `M.I.G.H.T.`
Expands the legacy 4-stat block into the canonical 5-stat frontier acronym **`M.I.G.H.T.`** (retiring `aim` → **`ironsight`** and `speed` → **`hustle`**, and adding **`moxie`** with active combat, narrative, and outpost hooks):

| Stat | Mechanical Scope |
| :--- | :--- |
| **`M`oxie** | **Crossfire** combo power, support/buff skill potency in battle, Narrative social/parley/bluff checks, and Outpost leadership/morale hooks. |
| **`I`ronsight** | Ballistic/weapon skill power, Crit Chance, and Hit Accuracy *(replaces `aim`)*. |
| **`G`rit** | Max HP, diminishing-returns incoming damage mitigation, status resistance, and Vanguard bash/shield power. |
| **`H`ustle** | Dynamic CTB **Action Value** (`base_av = 10000 / hustle`), Evasion, and Outpost/Expedition work pace *(replaces `speed`)*. |
| **`T`ech** | Shamanic/gadget/explosive skill power, Healing & **Holo-Shield** strength, and Status/DoT potency (`Burn`, `Shock`). |

> **Cross-Map Schema Sync Note (Map `#6`):** Unimplemented Map `#6` `Sim Core` handoff issues (`#89`, `#92`, `#93`) should adopt the canonical `M.I.G.H.T.` field names (`moxie`, `ironsight`, `grit`, `hustle`, `tech`) and wire `moxie` into **Crossfire** and buff-scaling formulas.

### 3. Promote-able `Bounty Grades` (`1★`–`3★`) with Full Parity
Vagrants arrive at one of three promote-able **`Bounty Grades`**, creating hero-collector excitement when high-grade vagrants appear while ensuring early starters are never permanently obsolete:

| Bounty Grade | Bonus Base Stats (vs. `1★`) | Origin Perk | Positive Traits | Permanent Quirks |
| :--- | :---: | :---: | :---: | :---: |
| **`1★` Greenhorn** | `+0` (`65` base) | `1` | `1` | `1` |
| **`2★` Ace** | `+5` | `1` | `2` | `1` |
| **`3★` Legend** | `+10` | `1` | `2` (**`+50%` Legend Mastery scaling**) | `1` |

- **`3★` Legend Mastery Scaling:** Reaching `3★` Legend (rolled on arrival or promoted at the **Ansible**) applies a uniform **`+50%` Legend Mastery multiplier** to both equipped Positive Traits (e.g., `+2` stat → `+3`, `+15%` effect → `+22%`, `+20%` → `+30%`) without authoring duplicate trait IDs.
- **Full Promotion Parity:** Any `1★` or `2★` Drifter can be promoted at the **Ansible** via in-game resources/Expedition deeds (exact costs scoped to Map `#21`) to gain the identical `+5` stat bump, 2nd Positive Trait slot, and `3★` Legend Mastery scaling.

### 4. Innate Launch Catalog: `15` Positive Traits + `10` Permanent Pure-Negative Quirks
Both starting **Traits** and starting **Quirks** (alongside the **Origin Perk**) are **permanent innate identity stamps** rolled at arrival. Unlike battle **Injuries** and **Scars**, starting **Quirks** cannot be removed or cured, and all `10` Quirks are **purely negative** (no hybrid trade-offs).

#### 15 Launch Positive Traits
- **5 Stat-Boost Traits (`+2` base stat; `+3` at `3★` Legend):**
  1. **`Iron-Hide`** (`+Grit`)
  2. **`Dead-Eye`** (`+Ironsight`)
  3. **`Wire-Savvy`** (`+Tech`)
  4. **`Tall-Tale`** (`+Moxie`)
  5. **`Quick-Spur`** (`+Hustle`)
- **4 Combat Interaction Traits:**
  6. **`Quick-Draw`** — Starts battle with `-15%` initial **Action Value** (earlier Turn 1).
  7. **`Last-Stand`** — Below `35%` HP, gains `+15%` Crit Chance and `+15%` damage mitigation.
  8. **`Like-Kilkenny-Cats`** — `+15%` **Crossfire** combo damage when acting as initiator or partner.
  9. **`Resilient`** — `+20%` Status resistance (`Burn`, `Shock`, `Stun`, `Blind`, `Slow`, `Shred`).
- **3 Outpost Role Traits:**
  10. **`Busy-Hands`** — `+15%` work output when assigned as an Outpost **Builder**.
  11. **`Signal-Archivist`** — `+15%` research output when assigned as an Outpost **Researcher**.
  12. **`Eagle-Eyed`** — `+15%` garrison effectiveness when assigned as an Outpost **Defender**.
- **3 Expedition & Narrative Traits:**
  13. **`Scrap-Hound`** — `+15%` bonus **Scrap** from battles & salvage POIs when in the Squad.
  14. **`Clued-In`** — `+15%` bonus **Intel** from battles & scanning POIs when in the Squad.
  15. **`Smooth-Talker`** — Bonus on Narrative social/barter/parley checks (plus smooth-talker dialogue tags).

#### 10 Launch Permanent Quirks (Purely Negative)
- **5 Stat-Penalty Quirks (`-2` base stat):**
  1. **`Glass-Jaw`** (`-Grit`)
  2. **`Shaky-Hands`** (`-Ironsight`)
  3. **`Static-Fingers`** (`-Tech`)
  4. **`Lone-Wolf`** (`-Moxie`)
  5. **`Lead-Boots`** (`-Hustle`)
- **5 Mechanical & Narrative Quirks:**
  6. **`Reckless`** — `-15%` damage mitigation when using `Guard`.
  7. **`Weak-Constitution`** — `-20%` Status resistance against DoTs/debuffs.
  8. **`Slacker`** — `-15%` Outpost work output across Outpost roles.
  9. **`Hoarder`** — `-10%` Squad `Flee` escape chance when in the Expedition Squad.
  10. **`Outlaw`** — Penalty on peaceful Narrative parley/diplomacy checks, plus **`Outlaw` narrative tags** for encounter flavor.

#### Mutual-Exclusion Roll Guard
Deterministic generation enforces:
- No duplicate Positive Traits on `2★`/`3★` Drifters.
- No matching `+Stat` Trait paired with its opposite `-Stat` Quirk (`Iron-Hide`/`Glass-Jaw`, `Dead-Eye`/`Shaky-Hands`, `Wire-Savvy`/`Static-Fingers`, `Tall-Tale`/`Lone-Wolf`, `Quick-Spur`/`Lead-Boots`).
- No contradictory mechanical pairs: `Resilient` vs. `Weak-Constitution`, `Smooth-Talker` vs. `Outlaw`, and Outpost traits (`Busy-Hands`, `Signal-Archivist`, `Eagle-Eyed`) vs. `Slacker`.

### 5. Vagrant Arrival, Server-Enforced 24h Cap, `Drifter Beacon` & `Drifter Codex`
- **Starting Roster:** New players start with **`3` starter `1★` Drifters** — one each of **`Cyber-Drifter`**, **`Signal Mystic`**, and **`Model Y33-H4W`** — immediately fielding a full 3-Drifter Squad and showcasing all three starter silhouettes.
- **Roster Capacity & Dismissal:** Starts at **`6` Drifter slots** (3 active on an Expedition + 3 staffing Outpost roles concurrently), expandable via Ansible Bunkhouse/Outpost upgrades up to **`24` slots** at launch. Players may freely dismiss/retire Drifters anytime.
- **Saloon / Beacon Recruitment Board:** Displays **`3` visible candidate vagrants** at base (expandable to `5` via Outpost upgrades) and refreshes automatically upon Expedition return / passage-of-time arrival cycles. Recruiting costs a modest **`Scrap` signing bounty** scaling with recruit Grade/level.
- **Server-Enforced 24-Hour Free Arrival Cap:** Nakama enforces a daily cap of **`6` free vagrant arrivals per 24h** at base (2 full refreshes/day, preventing grinder-vs-casual runaway disparity; expandable to `12–15`/24h via Outpost upgrades, resetting on Nakama's UTC daily rollover alongside Shared Squad daily caps).
- **Hard Cap Exemptions:**
  - **Anti-Soft-Lock Emergency Floor:** Whenever living Drifters drop below `3`, the Saloon guarantees enough **free `0-Scrap` emergency Greenhorns** bypassing the 24h cap so Scar permadeath can never soft-lock a player.
  - **`Drifter Beacon` Bypass:** Consuming a **`Drifter Beacon`** (earned via milestones/Expeditions or future monetization hooks) bypasses the 24h cap to immediately summon fresh, **`2★–3★`-weighted** candidates drawn from unlocked Origins.
- **`Drifter Codex` (Collection + Memorial Archive):** Persistent ledger tracking discovered Origins and allowing players to pin/archive favorite living, retired, or fallen Drifters (auto-logging fallen Drifters' visuals, traits, deeds, Scars, and fate for posterity).

## Domain Model & Downstream Impact

- **Updated [GLOSSARY.md](../../../GLOSSARY.md):** Replaced `Species` with canonical **`Origin`**, added **`M.I.G.H.T.`** (`moxie`, `ironsight`, `grit`, `hustle`, `tech`; retiring `aim` and `speed`), **`Bounty Grade`**, **`Origin Perk`**, **`Trait`**, **`Quirk`** (innate, permanent, purely negative), **`Drifter Codex`**, and **`Drifter Beacon`**, and updated **Action Value (AV)** to `10000 / hustle`.
- **Map `#11` Scope Refinement:** Updated Map `#11` **Out of scope** to defer final monetization model, pricing, and `Drifter Beacon` purchase flows to a dedicated future **Monetization & Live-Ops** Wayfinder Map while keeping `Drifter Beacon` and palette hooks cleanly extensible. Kept dynamic post-Expedition trait mutations, morale, and interpersonal bonds in **Not yet specified** fog.
- **Unblocked Frontier Ticket:**
  - [[Grilling] Multi-role drifter assignment (Builder, Researcher, Defender, Battle Class)](https://github.com/snackpackgames/ansible/issues/13) (`#13`)
