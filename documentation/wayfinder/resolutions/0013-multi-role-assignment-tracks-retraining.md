# Resolution: [Grilling] Multi-role drifter assignment (Builder, Researcher, Defender, Battle Class) (#13)

- **Parent Map:** [Map: Drifters, Roster & Low-Poly 3D Recolorable Character Pipeline](https://github.com/snackpackgames/ansible/issues/11) (`#11`)
- **Ticket:** [[Grilling] Multi-role drifter assignment (Builder, Researcher, Defender, Battle Class)](https://github.com/snackpackgames/ansible/issues/13) (`#13`)
- **Resolved:** 2026-12-10

## Locked Decisions

### 1. Battle Class: one per Drifter, Origin-weighted on arrival, retrainable at the Ansible
- Every **Drifter** has exactly **one active Battle Class** (`Gunslinger`, `Vanguard`, `Shaman`, `Bounty Hunter`, `Demolitionist`).
- **Starting class is an Origin-weighted roll** at arrival: each **Origin** carries a class-weight table matching its **`M.I.G.H.T.`** lean (e.g. `Model Y33-H4W` favours `Vanguard`, `Signal Mystic` favours `Shaman`), but any class can roll. The weights are data on the Origin definition, rolled by the same deterministic generator as stats, Perks, Traits and Quirks.
- **Retraining** to a different Battle Class happens at the **Ansible** only, and costs **`Scrap` + a passive training period** during which the Drifter holds no other assignment. Exact cost and duration belong to Map `#21` (Outpost).
- **Old class progress is kept.** A Drifter's track for every class they have ever trained persists, so switching back resumes at that track's level.

### 2. Outpost Roles: any Drifter, stat-driven output
- **Any Drifter can fill any Outpost Role.** No Origin or Battle Class gates a role.
- Role output scales from that role's **role stats**:

| Outpost Role | Role stats |
| :--- | :--- |
| **Builder** | `Grit` + `Hustle` |
| **Researcher** | `Moxie` + `Tech` |
| **Defender** | `Ironsight` + `Grit` |

- Outpost **Traits** (`Busy-Hands`, `Signal-Archivist`, `Eagle-Eyed`), the **`Slacker`** Quirk and Origin Perks such as `Servo Workhorse` apply on top as multipliers. Battle Class gives no Outpost bonus, so retraining never changes Outpost output directly.
- What a unit of role output buys (build progress, research points, garrison strength) is Map `#21`'s to define (tickets `#23`–`#25`).

### 3. Assignment: one at a time, free swaps while home
- A Drifter's **Assignment** is exactly one of: **Squad** (on an Expedition), **one Outpost Role**, **Retraining**, **Recovering** (treating an **Injury** at the Medbay), or **Idle**.
- Swapping between Squad, Outpost Roles and Idle is **free and instant while the Drifter is at the Ansible**.
- A Drifter on an Expedition, Retraining or Recovering is **locked** until that ends. Their Outpost slot is empty meanwhile; it is not held for them.
- The `6`-slot starting roster (3 Squad + 3 Outpost) is the source of tension; no swap fees or ramp-up timers.

### 4. Progression: separate tracks per role and per class
- Each Drifter has **one track per Outpost Role** (`Builder`, `Researcher`, `Defender`) and **one track per Battle Class** they have trained, each with its own level and XP.
- **Class tracks** earn XP from battles and Expeditions while that class is active. **Role tracks** earn XP from time worked in that role (accrual rate tied to Map `#21`'s passage-of-time model, ticket `#22`).
- **Class track level** unlocks that class's 6-skill learnable pool and its `1 → 3` Passive slots (the "leveling" referenced in the `#8` resolution is the class track level). Retraining into a new class starts its track at level 1 with the starting skills and 1 Passive slot.
- **Role track level** raises that role's output.
- **Every track level-up also grants small `M.I.G.H.T.` gains** on its own stats: role tracks on their role stats (table above), class tracks on the class's primary stats (`#8` resolution, renamed to `M.I.G.H.T.`). Stat gains are permanent and survive retraining, so a Drifter's stat block records their history.
- **Bounty Grade** promotion (`#12`) stays a separate, orthogonal axis.

### Not decided here
- XP curves, level caps per track and per-level stat gain sizes: data-tunable balance numbers; role XP accrual needs Map `#21` ticket `#22` first.
- Retraining `Scrap` cost and duration: Map `#21`.
- Whether a borrowed **Guest Drifter** earns XP for its lender: Map `#26` (ticket `#27`).

## Domain Model & Downstream Impact

- **[GLOSSARY.md](../../../GLOSSARY.md):** adds **Outpost Role** (with role stats), **Assignment**, **Track**, and **Retraining**.
- **Sim Core / server contract:** the Drifter record gains `battle_class`, `class_tracks: Map<BattleClass, Track>`, `role_tracks: Map<OutpostRole, Track>` and `assignment`; `Origin` definitions gain `class_weights`. Combat still receives only the active combat snapshot (`#8`).
- **Map `#21`:** tickets `#23`–`#25` consume role output from role stats + role track level; `#22` sets role XP accrual and training periods.
