# Ansible Wayfinder Maps Index

All major feature areas of Ansible are charted as Wayfinder Maps on GitHub Issues (`snackpackgames/ansible`) with destination type **`afk-implementation`**.

> **Note on GitHub labels & native sub-issues/dependencies:** Because the cloud GitHub App token restricts label creation and sub-issue/dependency API calls, run `bash scripts/wire_wayfinder_github.sh` once locally with your personal `gh` login to apply all `wayfinder:*` labels, native sub-issue links, and `blocked_by` edges.

## [Map: Core Architecture, Nakama + Rust WASM Backend & Web/Mobile Pipeline](https://github.com/snackpackgames/ansible/issues/1) (`#1`) — **Handed Off** ([Plan 0001](../plans/0001-core-architecture-nakama-wasm-web-mobile.md))

| Ticket | Type | Frontier / Dependencies |
| :--- | :--- | :--- |
| [[Research] Nakama Go + Rust WASM (wazero/extism) runtime ABI and dev workflow](https://github.com/snackpackgames/ansible/issues/2) (`#2`) | `wayfinder:research` | **Resolved** ([0002 resolution](resolutions/0002-nakama-go-rust-wasm-abi.md)) |
| [[Research] Godot 4 Compatibility renderer WebGL2 export & nakama-godot WebSocket auth on browser and mobile](https://github.com/snackpackgames/ansible/issues/3) (`#3`) | `wayfinder:research` | **Resolved** ([0003 resolution](resolutions/0003-godot4-webgl2-nakama-websocket-auth.md)) |
| [[Grilling] Authoritative vs. optimistic client-server boundaries for offline-tolerant mobile play](https://github.com/snackpackgames/ansible/issues/4) (`#4`) | `wayfinder:grilling` | **Resolved** ([0004 resolution](resolutions/0004-authoritative-vs-optimistic-boundaries.md)) |
| [[Task] Establish automated test suite (Rust cargo test, Godot GUT) and godot-mcp-runtime + ffmpeg playtest capture workflow](https://github.com/snackpackgames/ansible/issues/5) (`#5`) | `wayfinder:task` | **Resolved** ([PR #38](https://github.com/snackpackgames/ansible/pull/38), [playtesting guide](../playtesting.md)) |

> **Handoff `ready-for-agent` issues:** [#47](https://github.com/snackpackgames/ansible/issues/47), [#48](https://github.com/snackpackgames/ansible/issues/48), [#49](https://github.com/snackpackgames/ansible/issues/49), [#50](https://github.com/snackpackgames/ansible/issues/50), [#51](https://github.com/snackpackgames/ansible/issues/51), [#53](https://github.com/snackpackgames/ansible/issues/53).

## [Map: Turn-Based Squad Combat System (PS1-Era Cinematic Line-Up)](https://github.com/snackpackgames/ansible/issues/6) (`#6`) — **Handed Off** ([Plan 0002](../plans/0002-turn-based-squad-combat-system.md))

| Ticket | Type | Frontier / Dependencies |
| :--- | :--- | :--- |
| [[Grilling] Combat turn order model, action economy, and squad size](https://github.com/snackpackgames/ansible/issues/7) (`#7`) | `wayfinder:grilling` | **Resolved** ([0007 resolution](resolutions/0007-combat-turn-order-action-economy-squad-size.md)) |
| [[Grilling] Drifter battle classes, skill kits, and status/trigger taxonomy](https://github.com/snackpackgames/ansible/issues/8) (`#8`) | `wayfinder:grilling` | **Resolved** ([0008 resolution](resolutions/0008-drifter-battle-classes-skills-statuses-triggers.md)) |
| [[Prototype] PS1-era Final Fantasy cinematic battle camera choreography](https://github.com/snackpackgames/ansible/issues/9) (`#9`) | `wayfinder:prototype` | **Resolved** (`prototype/battle-camera-choreography`) |
| [[Grilling] Enemy factions, AI intent policies, retreat, and battle reward rules](https://github.com/snackpackgames/ansible/issues/10) (`#10`) | `wayfinder:grilling` | **Resolved** ([0010 resolution](resolutions/0010-enemy-factions-ai-intents-retreat-rewards.md)) |
| [[Prototype] Staggered 2-row swarm arena staging and touch target-selection ergonomics](https://github.com/snackpackgames/ansible/issues/68) (`#68`) | `wayfinder:prototype` | **Resolved** (`prototype/swarm-arena-staging`) |
| [[Grilling] Boss encounters, multi-phase enemies, and combat Situation modifiers](https://github.com/snackpackgames/ansible/issues/69) (`#69`) | `wayfinder:grilling` | **Resolved** ([0069 resolution](resolutions/0069-boss-encounters-multi-phase-combat-situations.md)) |
| [[Grilling] Battle consumables (Item menu), ammo/reload rules, and Drifter synergy combos](https://github.com/snackpackgames/ansible/issues/70) (`#70`) | `wayfinder:grilling` | **Resolved** ([0070 resolution](resolutions/0070-battle-consumables-ammo-crossfire-combos.md)) |
| [[Grilling] Combat playback pacing, speed-up toggles (1x/2x/skip), and mobile session flow](https://github.com/snackpackgames/ansible/issues/71) (`#71`) | `wayfinder:grilling` | **Resolved** ([0071 resolution](resolutions/0071-combat-playback-pacing-speed-auto-mobile-flow.md)) |

> **Handoff `ready-for-agent` issues:** [#89](https://github.com/snackpackgames/ansible/issues/89), [#92](https://github.com/snackpackgames/ansible/issues/92), [#93](https://github.com/snackpackgames/ansible/issues/93), [#94](https://github.com/snackpackgames/ansible/issues/94), [#95](https://github.com/snackpackgames/ansible/issues/95), [#96](https://github.com/snackpackgames/ansible/issues/96), [#97](https://github.com/snackpackgames/ansible/issues/97), [#98](https://github.com/snackpackgames/ansible/issues/98).

## [Map: Drifters, Roster & Low-Poly 3D Recolorable Character Pipeline](https://github.com/snackpackgames/ansible/issues/11) (`#11`)

| Ticket | Type | Frontier / Dependencies |
| :--- | :--- | :--- |
| [[Grilling] Drifter species (human & alien), base stats, traits, and vagrant arrival rules](https://github.com/snackpackgames/ansible/issues/12) (`#12`) | `wayfinder:grilling` | **Resolved** ([0012 resolution](resolutions/0012-drifter-origins-might-stats-traits-vagrant-arrival.md)) |
| [[Grilling] Multi-role drifter assignment (Builder, Researcher, Defender, Battle Class)](https://github.com/snackpackgames/ansible/issues/13) (`#13`) | `wayfinder:grilling` | **Resolved** ([0013 resolution](resolutions/0013-multi-role-assignment-tracks-retraining.md)) |
| [[Prototype] Low-poly 3D character rig and palette-mask recolorable shader for WebGL2](https://github.com/snackpackgames/ansible/issues/14) (`#14`) | `wayfinder:prototype` | **Resolved** ([0014 resolution](resolutions/0014-lowpoly-character-pipeline-and-palette-shader.md)) |
| [[Grilling] Archetype silhouettes, palette grammar & socketed futuristic-cowboy accessories](https://github.com/snackpackgames/ansible/issues/15) (`#15`) | `wayfinder:grilling` | **Frontier (unblocked)** |
| [[Prototype] Signal Mystic humanoid rig, WebGL2 4-bone skinning, mesh-join export & battle animation clips](https://github.com/snackpackgames/ansible/issues/100) (`#100`) | `wayfinder:prototype` | **Frontier (unblocked)** |
| [[Prototype] Cyber-Drifter scripted build, PS1 textures, humanoid rig & battle clips](https://github.com/snackpackgames/ansible/issues/124) (`#124`) | `wayfinder:prototype` | **Resolved** ([#124](https://github.com/snackpackgames/ansible/issues/124)) |
| [[Prototype] Indemnitor scripted build, PS1 textures, humanoid rig & battle clips](https://github.com/snackpackgames/ansible/issues/125) (`#125`) | `wayfinder:prototype` | **Frontier (unblocked)** |

## [Map: Roguelike Expeditions, Fog-of-War Star Map, Ships & Narrative Scenes](https://github.com/snackpackgames/ansible/issues/16) (`#16`)

| Ticket | Type | Frontier / Dependencies |
| :--- | :--- | :--- |
| [[Grilling] Expedition run lifecycle, fog-of-war reveal rules, and risk-reward extraction](https://github.com/snackpackgames/ansible/issues/17) (`#17`) | `wayfinder:grilling` | **Resolved** ([#17](https://github.com/snackpackgames/ansible/issues/17)) |
| [[Grilling] Ship classes, construction/collection, and POI capability gating](https://github.com/snackpackgames/ansible/issues/18) (`#18`) | `wayfinder:grilling` | **Resolved** ([#18](https://github.com/snackpackgames/ansible/issues/18)) |
| [[Grilling] Narrative scene structure, drifter stat/role checks, and combat handoffs](https://github.com/snackpackgames/ansible/issues/19) (`#19`) | `wayfinder:grilling` | **Resolved** ([#19](https://github.com/snackpackgames/ansible/issues/19)) |
| [[Prototype] Touch-friendly fog-of-war star map & path-plotting UI](https://github.com/snackpackgames/ansible/issues/20) (`#20`) | `wayfinder:prototype` | **Resolved** (`prototype/star-map-ui`) |
| [[Grilling] Expedition Cargo Hold grid inventory, Intel display, salvage identification & emergency jettison UX](https://github.com/snackpackgames/ansible/issues/139) (`#139`) | `wayfinder:grilling` | **Resolved** ([#139](https://github.com/snackpackgames/ansible/issues/139)) |
| [[Grilling] Multi-sector campaign progression & persistent Sector Unlock catalog](https://github.com/snackpackgames/ansible/issues/144) (`#144`) | `wayfinder:grilling` | **Frontier (unblocked)** |
| [[Grilling] Sector anomaly weather events & secret/legendary POIs](https://github.com/snackpackgames/ansible/issues/146) (`#146`) | `wayfinder:grilling` | Blocked by [#144](https://github.com/snackpackgames/ansible/issues/144) |

## [Map: Ansible Outpost Base Building, Research & Passage of Time](https://github.com/snackpackgames/ansible/issues/21) (`#21`)

| Ticket | Type | Frontier / Dependencies |
| :--- | :--- | :--- |
| [[Grilling] Passage-of-time model: how expedition steps advance the Ansible outpost](https://github.com/snackpackgames/ansible/issues/22) (`#22`) | `wayfinder:grilling` | **Resolved** ([#22](https://github.com/snackpackgames/ansible/issues/22)) |
| [[Grilling] Outpost buildings, resource economy, and exploration scaling levers](https://github.com/snackpackgames/ansible/issues/23) (`#23`) | `wayfinder:grilling` | **Resolved** ([#23](https://github.com/snackpackgames/ansible/issues/23)) |
| [[Grilling] Research tech tree & specialist drifter staffing mechanics](https://github.com/snackpackgames/ansible/issues/24) (`#24`) | `wayfinder:grilling` | **Frontier (unblocked)** |
| [[Grilling] Outpost defense threats and garrisoned defender drifters](https://github.com/snackpackgames/ansible/issues/25) (`#25`) | `wayfinder:grilling` | **Frontier (unblocked)** |
| [[Grilling] Dispatch types, Success Chance & Danger Level model, and Ship unlocks](https://github.com/snackpackgames/ansible/issues/131) (`#131`) | `wayfinder:grilling` | **Frontier (unblocked)** |

## [Map: Asynchronous Co-op Multiplayer & Shared Drifter Squads](https://github.com/snackpackgames/ansible/issues/26) (`#26`)

| Ticket | Type | Frontier / Dependencies |
| :--- | :--- | :--- |
| [[Grilling] Shared Drifter Squad contract: publishing, borrowing, and expedition usage](https://github.com/snackpackgames/ansible/issues/27) (`#27`) | `wayfinder:grilling` | **Frontier (unblocked)** |
| [[Grilling] Cooperation resource rewards, daily cap reset rules, and anti-abuse constraints](https://github.com/snackpackgames/ansible/issues/28) (`#28`) | `wayfinder:grilling` | Blocked by [#27](https://github.com/snackpackgames/ansible/issues/27) |
| [[Research] Nakama Storage, Friends/Groups, and RPC design for async squad discovery and daily caps](https://github.com/snackpackgames/ansible/issues/29) (`#29`) | `wayfinder:research` | Blocked by [#28](https://github.com/snackpackgames/ansible/issues/28) |

## [Map: Neon Spaghetti Western UI & Visual/Audio Design System](https://github.com/snackpackgames/ansible/issues/30) (`#30`) — **Handed Off** ([Plan 0002](../plans/0002-neon-spaghetti-western-ui-visual-audio-design-system.md))

| Ticket | Type | Frontier / Dependencies |
| :--- | :--- | :--- |
| [[Prototype] Neon Spaghetti Western UI theme, holographic saloon/wanted panels & glow shaders](https://github.com/snackpackgames/ansible/issues/31) (`#31`) | `wayfinder:prototype` | **Resolved** (`prototype/neon-western-ui-kit`) |
| [[Grilling] Mobile & browser responsive layout and touch ergonomics across all game screens](https://github.com/snackpackgames/ansible/issues/32) (`#32`) | `wayfinder:grilling` | **Resolved** ([0032 resolution](resolutions/0032-mobile-browser-responsive-layout-touch-ergonomics.md)) |
| [[Grilling] Typography pairing, localized text resilience, and UI accessibility](https://github.com/snackpackgames/ansible/issues/79) (`#79`) | `wayfinder:grilling` | **Resolved** ([0079 resolution](resolutions/0079-typography-localization-ui-accessibility.md)) |
| [[Grilling] Synth-spaghetti western audio direction, combat juice, and WebAudio constraints](https://github.com/snackpackgames/ansible/issues/33) (`#33`) | `wayfinder:grilling` | **Resolved** ([0033 resolution](resolutions/0033-synth-spaghetti-western-audio-combat-juice-webaudio.md)) |

> **Handoff `ready-for-agent` issues:** [#83](https://github.com/snackpackgames/ansible/issues/83), [#84](https://github.com/snackpackgames/ansible/issues/84), [#85](https://github.com/snackpackgames/ansible/issues/85), [#86](https://github.com/snackpackgames/ansible/issues/86), [#87](https://github.com/snackpackgames/ansible/issues/87), [#88](https://github.com/snackpackgames/ansible/issues/88), [#90](https://github.com/snackpackgames/ansible/issues/90).

## [Map: Ansible Deployment & Infrastructure (snackpack.games + Cloudflare + AWS)](https://github.com/snackpackgames/ansible/issues/55) (`#55`)

| Ticket | Type | Frontier / Dependencies |
| :--- | :--- | :--- |
| [[Research] Cloudflare Pages vs. R2 static hosting for Godot 4 WebGL2 exports, 25 MiB file limits, Brotli compression, and GitHub Actions PR previews](https://github.com/snackpackgames/ansible/issues/56) (`#56`) | `wayfinder:research` | **Resolved** ([#56](https://github.com/snackpackgames/ansible/issues/56)) |
| [[Research] Cloudflare proxied HTTPS/WSS (Full Strict, Tunnel vs. Origin CA + reverse proxy), WebSocket idle timeouts, and Nakama CORS](https://github.com/snackpackgames/ansible/issues/57) (`#57`) | `wayfinder:research` | **Resolved** ([#57](https://github.com/snackpackgames/ansible/issues/57)) |
| [[Research] Low-cost AWS single-node topology for Nakama 3.26 (Go + Rust WASM) and PostgreSQL: EC2 (Graviton/x86) vs. Lightsail, container registry, and backup costs](https://github.com/snackpackgames/ansible/issues/58) (`#58`) | `wayfinder:research` | **Resolved** ([#58](https://github.com/snackpackgames/ansible/issues/58)) |
| [[Grilling] WebGL2 frontend hosting, cache/compression policy, and PR preview backend wiring on ansible.snackpack.games](https://github.com/snackpackgames/ansible/issues/59) (`#59`) | `wayfinder:grilling` | **Resolved** ([#59](https://github.com/snackpackgames/ansible/issues/59)) |
| [[Grilling] AWS backend topology, container registry, IaC tooling, and PostgreSQL backup/restore policy for api.ansible.snackpack.games](https://github.com/snackpackgames/ansible/issues/60) (`#60`) | `wayfinder:grilling` | **Resolved** ([#60](https://github.com/snackpackgames/ansible/issues/60)) |
| [[Grilling] Cloudflare-to-AWS edge security, TLS/WSS proxy, CORS, secrets management, and private Admin Console access](https://github.com/snackpackgames/ansible/issues/61) (`#61`) | `wayfinder:grilling` | **Frontier (unblocked)** |
| [[Grilling] CI/CD release pipeline, GitHub Actions OIDC/tokens, deployment smoke tests, and human provisioning boundary](https://github.com/snackpackgames/ansible/issues/62) (`#62`) | `wayfinder:grilling` | Blocked by [#61](https://github.com/snackpackgames/ansible/issues/61) |

## [Map: Monetization, Live-Ops & Cross-Platform Commerce Strategy](https://github.com/snackpackgames/ansible/issues/107) (`#107`)

| Ticket | Type | Frontier / Dependencies |
| :--- | :--- | :--- |
| [[Grilling] Core business model & ethical-monetization charter (F2P / premium / hybrid, ads, red lines)](https://github.com/snackpackgames/ansible/issues/108) (`#108`) | `wayfinder:grilling` | **Resolved** ([0108 resolution](resolutions/0108-business-model-ethical-monetization-charter.md)) |
| [[Research] Store policy & regulatory compliance for paid randomized items, odds disclosure, age ratings, and web payments](https://github.com/snackpackgames/ansible/issues/109) (`#109`) | `wayfinder:research` | **Resolved** ([0109 resolution](resolutions/0109-store-policy-regulatory-compliance-monetization.md)) |
| [[Grilling] Drifter Beacon economy & gacha boundaries: earn vs. buy, odds, pity/no-dupe, caps, and Scar permadeath](https://github.com/snackpackgames/ansible/issues/110) (`#110`) | `wayfinder:grilling` | **Resolved** ([0110 resolution](resolutions/0110-drifter-beacon-economy.md)) |
| [[Grilling] Cosmetics catalog: CharacterPalette packs, BoneAttachment3D accessories & post-launch Origin pack policy](https://github.com/snackpackgames/ansible/issues/111) (`#111`) | `wayfinder:grilling` | **Resolved** ([0111 resolution](resolutions/0111-cosmetics-catalog-origin-packs.md)) |
| [[Research] Nakama cross-platform IAP validation, entitlement sync, wallet ledger & refund revocation](https://github.com/snackpackgames/ansible/issues/112) (`#112`) | `wayfinder:research` | **Resolved** ([0112 resolution](resolutions/0112-nakama-cross-platform-iap-entitlements-wallet.md)) |
| [[Grilling] Pricing, spend-health & entitlement UX](https://github.com/snackpackgames/ansible/issues/113) (`#113`) | `wayfinder:grilling` | **Resolved** ([0113 resolution](resolutions/0113-pricing-spend-health-entitlement-ux.md)) |
| [[Grilling] Live-ops cadence: UTC daily rollover, seasonal frontier events, Origin release cadence & casual-vs-grinder pacing](https://github.com/snackpackgames/ansible/issues/114) (`#114`) | `wayfinder:grilling` | **Resolved** ([0114 resolution](resolutions/0114-live-ops-cadence-seasons-pacing.md)) |
| [[Prototype] Saloon Beacon & Trading Post storefront UI: odds disclosure, pity counter, purchase confirm & cosmetic try-on](https://github.com/snackpackgames/ansible/issues/115) (`#115`) | `wayfinder:prototype` | **Resolved** ([prototype report](prototypes/115-storefront-starlight-ink.md)) |
