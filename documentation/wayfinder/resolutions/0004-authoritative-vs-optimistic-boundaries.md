# Resolution: [Grilling] Authoritative vs. optimistic client-server boundaries for offline-tolerant mobile play (#4)

- **Parent Map:** [Map: Core Architecture, Nakama + Rust WASM Backend & Web/Mobile Pipeline](https://github.com/snackpackgames/ansible/issues/1) (`#1`)
- **Ticket:** [[Grilling] Authoritative vs. optimistic client-server boundaries for offline-tolerant mobile play](https://github.com/snackpackgames/ansible/issues/4) (`#4`)
- **Resolved:** 2026-11-30

---

## Locked Client-Server & Offline-Tolerance Boundaries

1. **Offline Tolerance Posture — Subway-Tolerant Online-Authoritative (Checkpoint Resume):**
   - Every progression-bearing state transition (**Turn Pipeline** combat, **Star Map** **POI** movement, Narrative Scene checks, **Expedition** extraction, **Ansible** outpost progression) executes exclusively in Nakama + Rust **Sim Core** over stateless HTTPS RPCs (`client.rpc_async`).
   - When cellular signal drops or the mobile OS / browser suspends or kills the client, the client retains the last authoritative redacted snapshot in `user://` (allowing offline inspection of **Squad**/stats/revealed **Star Map**) and resumes cleanly from the exact server checkpoint once connectivity returns — zero offline simulation of unrevealed RNG, combat, or progression.

2. **Strict Server-Authoritative Scope (`PermissionWrite: 0`):**
   - Strictly server-computed and persisted in Nakama + **Sim Core**:
     - **Turn Pipeline** combat resolution and enemy AI
     - **Star Map** fog-of-war reveals, **POI** eligibility checks (against **Ship** capabilities), and Narrative Scene stat/**Role** RNG checks
     - **Expedition** outcomes, loot extraction, and **Ansible** passage-of-time advancement
     - **Drifter** vagrant arrivals, recruitment rolls, **Role** assignments, and **Ansible** construction, research, and defense progression
     - **Shared Squad** publishing (verified against owned roster), borrowing, Scrap/currency wallets, and daily co-op caps
   - Client-authored writes are limited strictly to **local device preferences** (audio/UI/camera settings) and **server-validated cosmetic/loadout choices** (e.g., **Drifter** palette/wardrobe selections and **Squad** slot arrangements validated server-side against owned unlocks).

3. **Cross-Device & Concurrent Session Conflict Policy — Authoritative Server Version Wins:**
   - Every mutating write enforces Nakama conditional `StorageWrite` optimistic version checks.
   - If a player switches between Desktop Web, Mobile Web, iOS, and Android on a linked account, any stale device receives a conflict error (`CONFLICT` / `ABORTED`) and cleanly re-fetches the latest authoritative snapshot — never merging client state and never hard-locking/kicking logins.

4. **Production Disconnected Boot Gate vs. Dev Sandbox:**
   - Production Web/Mobile builds gate entry behind an explicit **Connection Required / Retry** screen rather than silently falling back to an unsaved local simulation.
   - Offline `LOCAL SIM` mode is strictly opt-in behind an explicit dev/CI/demo build flag.

5. **Idempotency & In-Flight Drop Recovery:**
   - Every mutating gameplay RPC requires a client-generated **`request_id` (UUID v4)** and monotonic **`expected_seq`**.
   - Nakama persists `last_request_id` + `last_response` atomically on the entity's Storage record inside the same conditional `StorageWrite`:
     - Retrying the same `request_id` after a dropped HTTP response returns the cached response envelope (allowing clean playback of missed `BattleEvent` animations without double-execution).
     - Sending a stale `expected_seq` returns `CONFLICT` plus the current authoritative snapshot for clean resync.

6. **Single-RPC Auto-Advance Through Consecutive Enemy Turns:**
   - `ansible_battle_start` and `ansible_battle_step` auto-advance all consecutive enemy AI turns (and upkeep-death skips) inside a **single RPC call** (bounded by a server safety cap on max auto-steps per call) until the next living player **Drifter** requires input or the battle ends, returning the complete ordered `BattleEvent` stream in one response.

7. **Three-Tier Optimistic UI & Preview Boundary:**
   - **Instant pure-math previews & local drafts (no RPC until commit):** Live CTB **Action Value (AV)** turn-strip reorder on skill hover, **Cylinder AP** gain/spend chamber preview, valid-target highlighting, jump-range/path preview across already-revealed **Star Map** **POIs**, and local draft editing of **Drifter** cosmetics/**Squad** loadouts (committed via explicit Save/Depart RPC).
   - **Instant input lock + cosmetic wind-up (no outcome prediction):** Immediately lock duplicate inputs on tap, play holo-click SFX and subtle ready/aim wind-up, show a subtle "Transmitting…" indicator only after `~400ms`, and escalate to a "Reconnecting — Retrying…" overlay (with manual Retry / Return to Title) if offline.
   - **Strictly wait for server (zero optimistic prediction):** Damage, crits, misses, status procs, reactive triggers, enemy actions, HP/**Cylinder AP** mutations, **Star Map** fog-of-war reveals, Narrative Scene checks, loot drops, **Drifter** rolls, and currency deltas.

8. **Server-Private State Redaction & `PermissionRead: 0`:**
   - **Sim Core** splits persisted `authoritative_state` from a redacted **`client_view` + `events`** projection.
   - Hidden-information Nakama Storage collections (`ansible_battles`, active `ansible_expeditions`) use **`PermissionRead: 0`** (readable only via `ansible_*` RPCs) so `seed`, `rng_state`, unrevealed **Star Map** **POI** payloads, and unrolled loot tables never reach the client.

9. **Local `user://` Cache Scope & Flush Lifecycle:**
   - Flushed on `NOTIFICATION_APPLICATION_PAUSED` (per [0003 resolution](0003-godot4-webgl2-nakama-websocket-auth.md)) and never treated as authoritative on reconnect.
   - Strictly limited to: (a) auth credentials (`device_uuid`, `auth_token`, `refresh_token`), (b) last received redacted server snapshot + `seq`/`version`, (c) at most **one pending in-flight mutation envelope** (`{ rpc_id, request_id, expected_seq, payload }`), and (d) local device preferences.

10. **Demotion of Local GDScript `BattleEngine`:**
    - `client/scripts/battle/battle_engine.gd` is retained strictly as a lightweight dev/CI/playtest-capture stub — explicitly dropping any requirement to maintain permanent GDScript↔Rust gameplay parity as **Drifter** classes, triggers, and AI expand (refining [ADR-0001](../../adr/0001-godot-nakama-rust-wasm-stack.md)).
    - Live HUD turn-strip previews use `client_view` preview hints (or a minimal pure CTB formula); frontend GUT and `record_playtest.sh` visual tests run against stubbed or recorded `BattleEvent` streams.

11. **Long-Disconnect Checkpoint Persistence & Shared Squad Run Snapshot:**
    - **No auto-forfeit timeout:** Active **Expedition** and **Battle** checkpoints persist indefinitely on Nakama until completed or explicitly ended via a player-initiated Retreat/Abandon RPC.
    - **Immutable run snapshot at departure:** Borrowing a **Shared Squad** snapshots the guest **Drifter** immutably into the server-side **Expedition** state at departure so lender edits or multi-day disconnects never mutate or break an active run; all co-op reward / daily-cap wallet commits execute strictly server-side (exact reward timing and daily-cap rules remain owned by [[Grilling] Cooperation resource rewards, daily cap reset rules, and anti-abuse constraints](https://github.com/snackpackgames/ansible/issues/28)).

---

## Domain Model & Downstream Impact

- **Glossary ([GLOSSARY.md](../../../GLOSSARY.md)):** No changes required (all settled concepts are architecture/protocol boundaries rather than new game-domain nouns).
- **ADR Refinement ([ADR-0001](../../adr/0001-godot-nakama-rust-wasm-stack.md)):** Updated tradeoff note reflecting demotion of GDScript `BattleEngine` to an opt-in dev/CI/playtest harness.
- **Map #1 Handoff:** Completed all charted tickets on Map `#1`, unlocking [Plan 0001](../../plans/0001-core-architecture-nakama-wasm-web-mobile.md) and `ready-for-agent` issues `#47`, `#48`, `#49`, `#50`, `#51`, and `#53`.
