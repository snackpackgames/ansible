# Ansible — Domain Context & Ubiquitous Language

> Canonical glossary for `snackpackgames/ansible`. Issues, plans, code symbols, and tests must use these terms consistently.

## Core Domain Terms

| Term | Definition | Avoid Synonyms |
| :--- | :--- | :--- |
| **Ansible** | The player's lonely frontier space outpost at the edge of uncharted space. Houses structures, research labs, defenses, and a roster of drifters. Advances as time passes during expeditions. | base, fortress, town (as primary noun) |
| **Drifter** | A recruitable human or alien vagrant who arrives at the Ansible. Has species, base stats (`grit`, `aim`, `tech`, `speed`), traits, a recolorable futuristic-western visual kit, and can be assigned to outpost roles or expedition battle classes. | hero, unit, colonist, pawn |
| **Role** | A Drifter's functional assignment — separated into an **Outpost Role** (`Builder`, `Researcher`, `Defender`) and an expedition **Battle Class** (`Gunslinger`, `Vanguard`, `Shaman`, `Bounty Hunter`, `Demolitionist`). Enemy archetypes are modeled separately under **Enemy Faction**. | job, profession, TechShaman, Tech-Shaman, Bounty-Sniper |
| **Enemy Faction** | One of the four launch hostile frontier factions (`Void Raiders`, `Scrap Drones`, `Xenobeasts`, `Frontier Syndicate`), each fielding distinct enemy archetypes with per-enemy skill cooldowns and AI policies. | enemy class, mob type, star-beasts, Void-Bandits |
| **Pending Intent** | A locked, telegraphed signature wind-up broadcast by an enemy (skill name plus target or row lock) ahead of its next turn, opening a tactical counterplay window (`Guard`, `Stun`, `AV Delay`, `Holo-Shield`). | cast bar, telegraph buff |
| **Combat Situation** | An encounter-level environmental hazard or battlefield condition (typically linked to a Star Map **POI** or Boss arena) that modifies combat rules via Turn Pipeline hooks or acts as a timed neutral hazard on the CTB **Action Value** timeline; any number may be active simultaneously. | biome effect, terrain buff, battlefield aura, bare "situation" |
| **Injury** | A temporary acute wound (`-20%` Max HP) inflicted when a core Drifter is downed in battle; persists until treated at the Ansible Medbay between Expeditions. | wound, fatigue |
| **Scar** | A persistent combat trauma stamped on a core Drifter after surviving a downing; applies a lingering `-10%` stat debuff from a typed Scar pool and escalates permadeath risk on future downings until cleared via late-game Ansible Medbay research and recovery time. Borrowed Guest Drifters are immune. | permanent wound, trauma |
| **Intel** | Secondary frontier research and telemetry resource salvaged from combat and Expeditions alongside **Scrap**; `50%` of carried Expedition Intel is preserved via Black-Box beacon transmission on a Squad Wipe. | Holo-Data, telemetry |
| **Expedition Cargo Hold** | The Ship's at-risk resource hold storing **Scrap**, **Intel**, and faction salvage collected during an active Expedition until safely extracted to the Ansible. | run bag, loot chest |
| **Expedition Supply Satchel** | The Squad's shared Expedition-scoped pack of consumable battle items brought from the Ansible (distinct from the **Expedition Cargo Hold**); usable by any living Drifter (including a borrowed Guest) via the `Item` command, and forfeited on Squad Wipe. | item bag, belt, inventory pouch |
| **Crossfire** | An active paired-Drifter combo attack unlocked by a Battle Class pair (including pairs with a borrowed Guest Drifter) that spends shared **Cylinder AP** and both Drifters' CTB tempo for a single atomic dual-Drifter showstopper. | Dual-Tech, Tandem, team-up, limit break |
| **Squad** | A combat-ready formation of 3 core Drifters plus an optional 4th borrowed guest Drifter slot (3+1) deployed on an Expedition. | party, team |
| **Action Value (AV)** | A combatant's countdown timer on the dynamic CTB turn queue (`base_av = 10000 / speed`); the lowest AV acts next, then resets using `speed` and the executed skill's recovery weight (`recovery_pct`). | initiative roll, ATB bar |
| **Cylinder AP** | The Squad's shared 5-chamber holographic action pool (starts at `3/5` solo or `4/5` when a borrowed Guest Drifter is deployed); basic `Attack` and universal `Guard` generate `+1`, while signature skills spend `1–2`. | mana, energy, MP |
| **Skill Loadout** | A Drifter's swappable combat kit of 3 equipped active skills (from a 6-skill learnable class pool) paired with the universal core commands (`Attack`, `Skills`, `Guard`, `Item`, `Flee`). | deck, moveset |
| **Passive Tree** | A 6-node class tree from which a Drifter equips 1→3 swappable passives (unlocked by leveling) that hook into the bounded depth-2 reactive trigger queue. | talent tree, perks |
| **Holo-Shield** | A numeric barrier buffer (`shield_hp`) overlaid on a combatant's HP bar that absorbs incoming damage before HP. | temp HP, armor bar |
| **Expedition** | A roguelike run departing from the Ansible into uncharted space. Players plot routes across a fog-of-war Star Map, resolve Narrative Scenes and Turn-Based Battles, and extract resources back to the Ansible. | dungeon, mission, raid |
| **Star Map** | The fog-of-war node graph of Points of Interest (POIs) explored during an Expedition. | world map, overworld |
| **POI (Point of Interest)** | A selectable node on the Star Map (e.g., Derelict Saloon, Scrap Nebula, Bandit Relay, Ancient Beacon). Access and visibility are gated by Ship capabilities and Ansible upgrades. | tile, encounter node |
| **Ship** | A collectible/buildable vessel assigned to an Expedition that determines Star Map jump range, scanner radius, cargo hold, and which specialized POIs can be selected. | vehicle, craft |
| **Shared Squad** | A snapshot of a player's Drifter Squad published to Nakama so friends or fellow frontier players can borrow it on Expeditions, awarding cooperation resources to the lender up to a server-enforced daily cap. | mercs, support team, clan loan |
| **Turn Pipeline** | The deterministic combat resolution sequence inherited from `ansible-text-specifications`: `Upkeep → PreExecValidation → PreExecTriggers → ExecuteAction → PostExecValidation → PostExecTriggers → EndTurn`. | combat loop |
| **Sim Core** | The deterministic Rust crate (`sim-core/`) compiled to `wasm32-unknown-unknown` and executed by the Nakama Go runtime (`wazero`) as the single source of truth for authoritative gameplay rules. | engine logic, backend rules |
