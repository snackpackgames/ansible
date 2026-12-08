# Resolution: [Grilling] Combat playback pacing, speed-up toggles (1x/2x/skip), and mobile session flow (#71)

- **Parent Map:** [Map: Turn-Based Squad Combat System (PS1-Era Cinematic Line-Up)](https://github.com/snackpackgames/ansible/issues/6)
- **Ticket:** [[Grilling] Combat playback pacing, speed-up toggles (1x/2x/skip), and mobile session flow](https://github.com/snackpackgames/ansible/issues/71)
- **Resolved:** 2026-12-07

## Locked Decisions

### 1. Three-State Playback Speed Toggle (`1x` / `2x` / `FAST`) & Variant A Camera Matrix
A single compact 3-state HUD toggle cycles **`1x` → `2x` → `FAST`** (keeping Mobile Portrait HUD uncluttered while giving 1-tap access to both fast cinema and cut-in-free farming):

| Behavior | `1x` (Full PS1 Cinema) | `2x` (Brisk Cinema) | `FAST` (Wide-Frame Turbo) |
| :--- | :--- | :--- | :--- |
| **Playback Clock Scale** | `1.0x` | `2.0x` | `2.5x` |
| **Variant A Cuts** (Dutch 1–2 AP close-ups, Leone CRIT visor snaps, dual-Drifter **Crossfire** hard cuts, reverse impacts) | Full | Full (holds & tweens at `2.0x`) | **Suppressed** — stays grounded in 3/4 wide framing (Boss phase banners still render cleanly on the wide shot) |
| **`AUTO` Behind-HUD Letterbox Bars** (`CanvasLayer` layer `5`) | On (1–2 AP, CRIT, Crossfire, Intro, Victory) | On (accelerated fade) | **Off** |
| **Deterministic Hit-Stop (Normal / CRIT)** | `52ms` / `95ms` | `32ms` / `60ms` (sub-linear to preserve tactile crunch) | `0ms` / `35ms` (CRIT-only micro-punch) |
| **FF7 Multi-Angle Idle Montage (`5.0s`/angle)** | `5.0s` real-time | `5.0s` **real-time** *(never sped up while player is thinking)* | **Paused** (holds steady 3/4 wide angle) |
| **AoE Cascade / `Ricochet` Hop Cadence** | `50ms` cascade / `110ms` hop | `25ms` cascade / `60ms` hop | `0ms` simultaneous / `45ms` hop |

- **Live Mid-Animation Switching:** Toggling `1x` / `2x` / `FAST` is always enabled—even while `_busy == true`—and updates `BattlePlaybackClock` immediately mid-stream (snapping cleanly back to 3/4 wide framing on the next beat when entering `FAST`).
- **Accidental-Tap Guard:** No hold-anywhere fast-forward gesture on the 3D arena during combat execution (preventing conflicts with [[Prototype] Staggered 2-row swarm arena staging and touch target-selection ergonomics](https://github.com/snackpackgames/ansible/issues/68)'s drag-to-orbit and direct 3D tap gestures). Tap-anywhere / `Space` / `Esc` fast-skip applies strictly to the `1.85s` **Establishing Sweep** (snapping into Turn 1 Command framing) and the post-battle **Victory Orbit / reward tally** (snapping straight to the full summary + `"CONTINUE"` button).

### 2. Dedicated `BattlePlaybackClock` & Multi-Turn Batch Pacing
- **Decoupled Combat Clock (Refining `#9`):** Replaces global `Engine.time_scale = 0.06` mutation from [[Prototype] PS1-era Final Fantasy cinematic battle camera choreography](https://github.com/snackpackgames/ansible/issues/9) with a dedicated **`BattlePlaybackClock`** (`playback_scale`, `0.06` hit-stop freeze multiplier, `is_paused`) driving combat event timers, 3D actor `AnimationPlayer.speed_scale`, projectile/VFX tweens, and action camera beat timers.
  - Keeps `Engine.time_scale = 1.0` untouched so HUD controls, floating damage readability, `5.0s` real-time idle montage, `1.0x` audio, mobile app-pause, and Godot MovieWriter `--fixed-fps` captures compose cleanly without fighting each other.
- **Single-RPC `BattleEvent` Stream Pacing:** Because `ansible_battle_step` returns the full ordered event stream (player action + Depth `1 → 2` reactive triggers + all consecutive enemy AI turns per [[Grilling] Authoritative vs. optimistic client-server boundaries for offline-tolerant mobile play](https://github.com/snackpackgames/ansible/issues/4)):
  - `Row`, `AllEnemies`, and `Splash` impacts resolve via the tight micro-staggered cascade volley (`50ms` / `25ms` / `0ms`) rather than sequential `~0.42s` per-target waits.
  - `Ricochet` preserves brisk sequential bounce hops (`110ms` / `60ms` / `45ms`).
  - Back-to-back enemy turns trim dead-air handoff pauses while preserving clear beats for **`Pending Intent`** wind-ups, Depth `1 → 2` reactive triggers, and **Drifter** downings.

### 3. Client-Side `AUTO` Battle Mode
- **Execution Architecture:** Runs strictly **client-side** from redacted `client_view` data, submitting standard `ansible_battle_step` RPCs one living player **Drifter** turn at a time (zero new server AI surface in **Sim Core**; instant clean cancellation between turns).
- **Hard Guardrails:** `AUTO` **never** consumes items from the **Expedition Supply Satchel** and **never** triggers `Flee`.
- **Tactical Priority Stack:**
  1. **Interrupt / Stun** an enemy currently telegraphing a **`Pending Intent`** (if the acting **Drifter** has an affordable interrupt/Stun skill).
  2. **Defensive `Guard`** if an enemy's active **`Pending Intent`** threatens the acting **Drifter** with a strong hit (single-target lock or squad-wide wind-up not interrupted in step 1), bracing for damage reduction and generating `+1 Cylinder AP`.
  3. **Emergency Ally Support** (heal or **Holo-Shield** class skill) if any living ally is `< 50%` HP and **Cylinder AP** allows.
  4. **Full-Cylinder `Crossfire` (`5/5` Cylinder AP):** When shared **Cylinder AP** is capped at `5/5` and at least one squadmate is ready (alive, not `Stun`ned, not `Shock`ed), fire a qualifying `3-AP` **Crossfire** combo (preferring AoE when `≥ 2` enemies are alive, tie-breaking toward the ready partner with the highest current **Action Value (AV)** to minimize turn-order disruption).
  5. **Class Skill (`1–2 Cylinder AP`)** when **Cylinder AP** `≥ 2` (favoring AoE on `≥ 2` targets or lowest-HP kill-confirm).
  6. **Basic `Attack` (`0 AP`, `+1 Cylinder AP`)** fallback (including when AP `< 2` or `Shock`ed).
- **Inter-Turn Handoff Beat:** Brief readable highlight (`0.35s` at `1x` / `0.18s` at `2x` / `0.10s` at `FAST`) flashing the selected skill & target before submitting `ansible_battle_step`.
- **Safety Auto-Pause & Cross-Battle Reset:**
  - `AUTO` **always starts `OFF` on battle entry** (never persisted to `user://`).
  - Tapping `AUTO` during playback toggles it `OFF` immediately and hands manual control back on the next player **Drifter** turn.
  - `AUTO` automatically flips `OFF` with a neon dispatch warning if: (a) any core **Drifter** drops to `0 HP` (protecting `Injury`/`Scar`/permadeath triage and manual **Smelling Salts** decisions), or (b) a network error / `"RECONNECTING…"` overlay triggers.

### 4. Synth-Western Audio Pacing Contract
- **BGM Completely Decoupled:** Music plays at `1.0x` tempo and pitch regardless of `1x`/`2x`/`FAST` speed or hit-stop.
- **Pitch-Locked SFX (`1.0x`):** Combat SFX never pitch-shift or chipmunk at `2x`/`FAST`. Accelerated readability and WebAudio cleanliness rely on tighter trigger spacing, voice-stealing / concurrency capping during AoE volleys, and concise envelopes at `2x`/`FAST`.

### 5. Mobile & Web Session Flow
- **App Background / Tab Hidden (`NOTIFICATION_APPLICATION_PAUSED` / browser `visibilitychange`):** Immediately freezes `BattlePlaybackClock` (no silent event catch-up while minimized) and resumes smoothly on foreground so players never miss why a **Drifter** was hit or downed.
- **Cold-Boot / OS Process-Kill Reconnect:** Fetches the authoritative `client_view` snapshot and enters directly into the active turn's Command framing with a brief `"RESUMED — TURN N"` dispatch banner (no replaying stale prior turns; only an unconfirmed in-flight `request_id` replays its single cached event stream per `#4`).
- **In-Flight Network Stall:** Honors `#4`'s lock-and-wait contract (input locked, `"TRANSMITTING…"` after `~400ms`, retryable `"RECONNECTING…"` overlay; `AUTO` pauses and never spins duplicate submissions).

### 6. Top-Right Utility Cluster, Hotkeys & Persisted Local Device Preferences (`user://`)
- **Always-Interactive Top-Right Utility Cluster (`≥ 44×44px` touch hitboxes):** Sits to the right of the Turn Order strip in **C2 — Starlight Ink Scrim** styling, holding **`[1x/2x/FAST]`**, **`[AUTO]`**, and **`[⚙]`** (audio/settings/reduced-motion drawer). Remains clickable even while the bottom Command Deck is disabled during action playback.
- **Non-Conflicting Desktop Hotkeys:** `X` cycles Playback Speed (`1x` / `2x` / `FAST`), `Tab` toggles `AUTO`, and `Space` / `Esc` fast-skips Establishing Sweep and Victory Orbit.
- **Local `user://preferences.cfg` (Never Synced to Nakama):** Persisted immediately on change and flushed on `NOTIFICATION_APPLICATION_PAUSED`:
  - **Playback Speed** (`1x` / `2x` / `FAST`)
  - **Reduced Camera Motion** (accessibility toggle: disables Dutch tilts, hard close-up cuts, idle montage cuts, and screen-shake recoil—reusing `FAST` mode's steady 3/4 wide-framing camera path at whichever speed tier the player chooses)
  - **Haptics** toggle
  - **Audio Mute / Volume** levels
  - *(Note: `AUTO` is explicitly excluded from persistence and resets to `OFF` every battle.)*

## Domain Model & Downstream Impact

- **Glossary ([GLOSSARY.md](../../../GLOSSARY.md)):** No changes required — all decisions are client playback, camera-clock, and UX contracts built on existing canonical terms (**Drifter**, **Squad**, **Cylinder AP**, **Action Value (AV)**, **Pending Intent**, **Expedition Supply Satchel**, **Crossfire**, **Holo-Shield**, **Sim Core**).
- **Camera Rig Refinement:** Refines [[Prototype] PS1-era Final Fantasy cinematic battle camera choreography](https://github.com/snackpackgames/ansible/issues/9)'s hit-stop mechanism from global `Engine.time_scale = 0.06` to the dedicated **`BattlePlaybackClock`**.
- **Downstream Cross-Map Handoffs (No new Map `#6` tickets required):**
  - [[Grilling] Synth-spaghetti western audio direction, combat juice, and WebAudio constraints](https://github.com/snackpackgames/ansible/issues/33) (Map `#30`): Design concise fast-mode SFX envelopes and WebAudio concurrency limits honoring the pitch-locked `1.0x` audio contract.
  - [[Grilling] Mobile & browser responsive layout and touch ergonomics across all game screens](https://github.com/snackpackgames/ansible/issues/32) (Map `#30`): Reserve the Top-Right Utility Cluster (`[1x/2x/FAST]`, `[AUTO]`, `[⚙]`, `≥ 44×44px`) in the C2 Starlight Ink HUD layout across Web 16:9, Mobile Landscape, and Mobile Portrait.
