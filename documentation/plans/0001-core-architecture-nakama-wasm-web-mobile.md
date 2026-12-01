# Plan 0001: Core Architecture — Nakama Go + Rust WASM Backend & Web/Mobile Pipeline

- **Originating Wayfinder Map:** [Map: Core Architecture, Nakama + Rust WASM Backend & Web/Mobile Pipeline](https://github.com/snackpackgames/ansible/issues/1)
- **Destination Type:** `afk-implementation`
- **Handoff Date:** 2026-12-01
- **Source Resolutions:**
  - [[Research] Nakama Go + Rust WASM (wazero/extism) runtime ABI and dev workflow](https://github.com/snackpackgames/ansible/issues/2) ([0002 resolution](../wayfinder/resolutions/0002-nakama-go-rust-wasm-abi.md))
  - [[Research] Godot 4 Compatibility renderer WebGL2 export & nakama-godot WebSocket auth on browser and mobile](https://github.com/snackpackgames/ansible/issues/3) ([0003 resolution](../wayfinder/resolutions/0003-godot4-webgl2-nakama-websocket-auth.md))
  - [[Grilling] Authoritative vs. optimistic client-server boundaries for offline-tolerant mobile play](https://github.com/snackpackgames/ansible/issues/4) ([0004 resolution](../wayfinder/resolutions/0004-authoritative-vs-optimistic-boundaries.md))
  - [[Task] Establish automated test suite (Rust cargo test, Godot GUT) and godot-mcp-runtime + ffmpeg playtest capture workflow](https://github.com/snackpackgames/ansible/issues/5) (already shipped on `master` via PR #38)
- **Architecture Decision Record:** [ADR-0001](../adr/0001-godot-nakama-rust-wasm-stack.md)

---

## 1. Architecture Summary

Ansible runs a **subway-tolerant online-authoritative** architecture across Browser (WebGL 2.0 single-threaded), iOS, and Android:

1. **Rust Sim Core (`wasm32-unknown-unknown`, zero WASI):** Single source of truth for deterministic **Turn Pipeline** combat, integer math, pinned `rand_chacha::ChaCha8Rng`, and **Shared Squad** daily-cap math. Outputs split `{ authoritative_state, client_view, events }` so server-private `seed` and `rng_state` never cross the wire, and auto-advances consecutive enemy AI turns + upkeep-death skips in one call (bounded by a safety cap).
2. **Nakama Go Runtime + `wazero` Pool:** Pure-Go `wazero` host (zero CGo) compiling `sim_core.wasm` once and serving concurrent players from a bounded `api.Module` pool with `WithMemoryLimitPages`, `WithCloseOnContextDone(true)`, per-RPC timeouts, compilation caching, and instance discard on trap/OOM/oversized memory growth. Reproducible Docker builds pin `Cargo.lock` (`--locked`) and drop runtime `go mod tidy`.
3. **Authoritative Nakama RPCs & Storage Isolation:** All progression-bearing state transitions (`PermissionWrite: 0`) are server-computed. Hidden-information collections (`ansible_battles`, active `ansible_expeditions`) enforce `PermissionRead: 0` (readable only through `ansible_*` RPCs returning redacted `client_view`). Mutating RPCs require `{ request_id (UUID v4), expected_seq }`, persisting `last_request_id` + `last_response` atomically on the Storage record inside the same conditional `StorageWrite` so dropped mobile responses replay cleanly and multi-device version races return `CONFLICT` + current snapshot. Active checkpoints persist indefinitely with no auto-forfeit timeout.
4. **Godot 4 Compatibility Client (`nakama-godot`):** Pure-GDScript `heroiclabs/nakama-godot` uses stateless HTTPS `client.rpc_async` for gameplay RPCs and a member-held `NakamaSocket` (`wss://`) for push notifications. Random UUID v4 device auth in `user://` (never `OS.get_unique_id()`), 2-token `NakamaSession.new(token, refresh_token)` restore + auto-refresh, Email/Social linking (for Safari 7-day ITP survival & cross-device sync), suspend/resume exponential backoff reconnect, an explicit production **Connection Required / Retry** boot gate, a bounded `user://` cache (≤1 pending mutation envelope flushed on pause), 3-tier UI feedback (instant pure-math previews, instant input lock + `~400ms` pending / Reconnecting overlay, zero optimistic RNG/damage prediction), and demotion of local GDScript `BattleEngine` to an opt-in dev/CI/playtest fixture harness.
5. **Single-Threaded WebGL2 Export:** `gl_compatibility` on desktop and mobile, `thread_support=false`, `extensions_support=false`, explicit `import_s3tc_bptc=true` + `import_etc2_astc=true`, WebAudio `Sample` mode + first-gesture unlock, `TIME` precision wrapping in shaders, and automated CI Web export checks.

---

## 2. Testing Seams

| Seam | Verification Strategy |
| :--- | :--- |
| **Rust ↔ WASM Parity Seam** | Go `SimCoreBridge` invokes compiled `sim_core.wasm` directly and asserts byte-for-byte JSON parity against native `cargo test` golden outputs on a full multi-turn battle, plus `go test -race` pool concurrency and trap/OOM/timeout fault injection. |
| **Nakama RPC Seam (`runtime.NakamaModule`)** | Real Go RPC handlers run against an in-memory `NakamaModule` test double enforcing auth context, `PermissionRead`/`PermissionWrite`, conditional `StorageWrite` version checks (`"*"` and optimistic version matching), and `WalletUpdate`, paired with a Docker `plugin.Open` CI load check. |
| **Godot Client Transport Seam (`NakamaClientAdapter`)** | Real Godot boot gate, session lifecycle, `user://` cache, and battle controller run in headless GUT tests with only the underlying HTTP/WebSocket transport swapped for a stubbed responder (deterministically testing offline, `>400ms` latency, tunnel drop mid-click + `request_id` replay, app pause/relaunch, and `CONFLICT` resync). |
| **Godot WebGL2 Export Seam** | CI executes headless Godot Web export (`godot --headless --export-release "Web"`) to verify clean `index.html`, `index.js`, `index.wasm`, and `index.pck` generation with vendored `nakama-godot`. |

---

## 3. Implementation Roadmap (`ready-for-agent` Issues)

```mermaid
flowchart LR
    T47["#47 Rust Sim Core ABI, Schema & Redacted Projection"] --> T49["#49 wazero Pool, Limits & Docker Build"]
    T47 --> T51["#51 Authoritative Nakama Battle & Shared Squad RPCs"]
    T49 --> T51
    T48["#48 nakama-godot Auth, Reconnect & Boot Gate"] --> T50["#50 WebGL2 Export, WebAudio Unlock & CI Check"]
    T48 --> T53["#53 Authoritative Battle Flow, Cache & 3-Tier UI"]
    T51 --> T53
```

| Wave | Issue | Blocked By | Scope |
| :--- | :--- | :--- | :--- |
| **Wave 1 (Frontier)** | [Harden Rust Sim Core WASM ABI, deterministic schema, and redacted battle projection](https://github.com/snackpackgames/ansible/issues/47) (`#47`) | None | Fix `pack_output`/`dealloc` UB + `panic = "abort"`, `serde_json` errors, `schema_version`/`seq`/stringified `u64`/`u32` indices, `ChaCha8Rng`, redacted `client_view` projection, single-call enemy-turn auto-advance, and native-vs-WASM parity test. |
| **Wave 1 (Frontier)** | [Vendor nakama-godot, UUID device auth, session refresh, socket reconnect, and production boot gate](https://github.com/snackpackgames/ansible/issues/48) (`#48`) | None | Vendor pure-GDScript `nakama-godot`, HTTPS RPC + member-held `NakamaSocket`, UUID v4 device auth, 2-token session restore/refresh, Email/Social linking hook, suspend/resume exponential backoff, production Connection Required boot gate, and GUT transport-seam tests. |
| **Wave 2** | [Harden wazero module pool, resource limits, and reproducible Nakama Docker/plugin builds](https://github.com/snackpackgames/ansible/issues/49) (`#49`) | `#47` | Bounded `api.Module` pool over one `CompileModule`, memory/timeout/cache config, trap/OOM discard hygiene, pinned `Cargo.lock` + `-mod=readonly` Docker build, `-race` + fault-injection tests, and CI `plugin.Open` load check. |
| **Wave 2** | [Harden Godot 4 Compatibility WebGL2 export, first-gesture WebAudio unlock, and CI Web export verification](https://github.com/snackpackgames/ansible/issues/50) (`#50`) | `#48` | Explicit `import_s3tc_bptc=true` + `import_etc2_astc=true`, shader `TIME` precision wrapping, WebAudio first-gesture unlock, 2D WebP/Lossless import hygiene, and CI headless Web export job. |
| **Wave 3** | [Authoritative Nakama Battle and Shared Squad RPCs with atomic idempotency, PermissionRead: 0, and conflict handling](https://github.com/snackpackgames/ansible/issues/51) (`#51`) | `#47`, `#49` | `PermissionRead: 0` / `PermissionWrite: 0` battle persistence, redacted RPC responses + resume RPC, atomic `request_id` + `expected_seq` idempotency and `CONFLICT` resync, checked `StorageWrite`/JSON errors, server-derived Shared Squad power tier + `Version: "*"` + `nk.WalletUpdate`, and mocked `NakamaModule` tests. |
| **Wave 4 (Integration)** | [Wire authoritative battle RPC flow, bounded user:// checkpoint cache, and 3-tier subway-tolerant UI](https://github.com/snackpackgames/ansible/issues/53) (`#53`) | `#48`, `#51` | Live battle controller wired to authoritative RPCs, bounded `user://` cache (≤1 pending mutation flushed on pause), 3-tier UI feedback, idempotent retry playback, `CONFLICT` resync, demoted dev/CI GDScript `BattleEngine`, and full GUT + `record_playtest.sh` verification. |

---

## 4. Explicitly Out of Scope (Deferred)

- **Production hosting & `snackpack.games` deployment (Cloudflare / AWS / server hosting + TLS/WSS proxy):** Deferred to a dedicated Deployment & LiveOps Wayfinder map building on `#50`'s Web export artifact.
- **Concrete mobile asset download size budgets (Basis Universal / stripped Web templates):** Deferred to asset production under [Map #11](https://github.com/snackpackgames/ansible/issues/11) and [Map #30](https://github.com/snackpackgames/ansible/issues/30).
- **Telemetry, crash reporting, and production live-player save-schema migration pipelines:** Deferred to Pre-Launch / LiveOps (`schema_version` envelope hook is established in `#47`).
- **Unattended AFK agent runner loop & factory ops:** Tracked independently (repo automation landed via `#52`).
- **Real-time twitch/physics synchronization and native desktop-only shaders / GDExtension plugins.**
