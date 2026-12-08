# Plan 0002: Neon Spaghetti Western UI, Visual & Audio Design System

- **Originating Wayfinder Map:** [Map: Neon Spaghetti Western UI & Visual/Audio Design System](https://github.com/snackpackgames/ansible/issues/30)
- **Destination Type:** `afk-implementation`
- **Handoff Date:** 2026-12-07
- **Source Resolutions:**
  - [[Prototype] Neon Spaghetti Western UI theme, holographic saloon/wanted panels & glow shaders](https://github.com/snackpackgames/ansible/issues/31) (`prototype/neon-western-ui-kit` @ `56b3025`)
  - [[Grilling] Mobile & browser responsive layout and touch ergonomics across all game screens](https://github.com/snackpackgames/ansible/issues/32) ([0032 resolution](../wayfinder/resolutions/0032-mobile-browser-responsive-layout-touch-ergonomics.md))
  - [[Grilling] Typography pairing, localized text resilience, and UI accessibility](https://github.com/snackpackgames/ansible/issues/79) ([0079 resolution](../wayfinder/resolutions/0079-typography-localization-ui-accessibility.md))
  - [[Grilling] Synth-spaghetti western audio direction, combat juice, and WebAudio constraints](https://github.com/snackpackgames/ansible/issues/33) ([0033 resolution](../wayfinder/resolutions/0033-synth-spaghetti-western-audio-combat-juice-webaudio.md))
- **Related Plans & ADRs:** [Plan 0001](0001-core-architecture-nakama-wasm-web-mobile.md), [ADR-0001](../adr/0001-godot-nakama-rust-wasm-stack.md)

---

## 1. Design System Architecture Summary

Ansible's cross-platform presentation layer unifies the **Starlight Ink Scrim (C2)** visual kit, landscape-only responsive layout shells, SIL OFL typography + i18n/accessibility foundation, and offline-mastered synth-spaghetti western audio & combat juice across Browser (single-threaded WebGL 2.0), iOS, and Android:

1. **Starlight Ink Scrim Visual Language & WebGL2 Shaders (`#31`):** Calm matte charcoal ink slabs (`rgba(14, 13, 17, 0.89)`) with straight top edges (`1px` hairline) and analytical SDF torn left/right/bottom edges (zero `hint_screen_texture`, mobile `mediump`-safe `TIME` wrapping). ~90% warm-cream-on-dark restraint with **solid inverted electric-cyan (`#38F0FF`) highlights** reserved for active focus, loaded **Revolver Cylinder AP** brass cartridges, and 3D diegetic targeting reticles. Tactile `AIM` → `COMMIT` / `BACK` press cadence (`0.56s` press-and-hold) and horizontal slide-in/out contextual Command Panels (`0.65s`/`0.55s`) paired with persistent `Squad` and `NEXT UP` CTB Turn Queue chrome.
2. **Landscape-Only Responsive Layout & Safe-Area Ergonomics (`#32`):** `canvas_items` + `expand` (`1280×720` reference) with full-bleed 3D canvas and a shared `SafeAreaFrame` (native `DisplayServer.get_display_safe_area()` + custom HTML5 Web shell with `viewport-fit=cover`, `100dvh`, `touch-action: none`, CSS `env(safe-area-inset-*)`, fullscreen toggle, iOS PWA hint, and Starlight Ink HTML `<input>` bridge). `ResponsiveLayout` classifies `Compact` (`<500dp` height OR `<900dp` width), `Medium`, and `Wide` (`1440dp` centered HUD cap), enforces a `640×360` CSS px landscape guard, guarantees `≥48×48dp` touch targets + `≥8dp` spacing + desktop hover / mobile `~350ms` long-press inspect, and defines responsive screen shells for Combat (`Compact` horizontal CTB ticker + stacked Command drawer + `< Prev`/`Next >` swarm steppers), Star Map (pan/pinch + 2-step POI Inspector drawer), Narrative Scene (asymmetric `55%/45%` split), Outpost Hub (collapsible `180px`→`56dp` nav rail + `Compact` List→Detail drill-down), and `≤88%` height-capped max-1-modal dialogs.
3. **Typography, Localization & UI Accessibility (`#79`):** Four SIL OFL Google Fonts (*Rye* `≥28sp` banners, *Zilla Slab* headers, *Atkinson Hyperlegible Next* body/CTAs, *IBM Plex Mono* telemetry; `~350–450 KB` compressed) using dynamic 2D rasterization + MSDF strictly for floating combat popups and woodblock banners. Gettext `.po` catalogs (`res://localization/`), `tr()`/`tr_n()` with named placeholders, `--pseudo-loc` (`+35–40%` Latin-Extended expansion), and tiered overflow rules. Per-device `AccessibilitySettings` (`user://settings.cfg` / IndexedDB) driving live `Reduced Motion` (`prefers-reduced-motion` boot seed, `0.10s` opacity cross-fades, `0.08s` CTA flash, frozen shader motion), independent `Camera Shake`, `Opaque High-Contrast Panels` (`0.97` alpha, flat `1px` borders), 4 WCAG AA+/AAA curated semantic UI accent presets, live `100%/115%/130%` text scaling (`115%` cap on `Compact` `MicroChrome`), universal focus rings, and icon+shape+text redundancy across all 11 combat statuses + diagonal-hatched `Holo-Shield`.
4. **Synth-Spaghetti Western Audio, Combat Juice & WebAudio Constraints (`#33`):** Morricone/Leone reverb-guitar + warm neon analog synth + plasma/revolver foley + 7 reusable Drifter Voice Archetype Packs (2 masc + 2 fem human, 3 alien vocoded, `<1.0s` language-neutral callouts) + compact Enemy Faction grunts. Web-safe `AudioManager` autoload (logical channel gain avoiding Web `Sample` multi-bus bugs, silent first-gesture `AudioContext` unlock + corner unmute pill fallback, `visibilitychange` / `NOTIFICATION_APPLICATION_PAUSED` pause + iOS Safari `AudioContext.resume()`, `0.4s` screen-level BGM crossfades + Victory/Defeat stingers, `8`-SFX cap, `65ms` cooldown, `±5%` pitch jitter, `1`-voice global cap / `1.5s` Drifter cooldown, `1.0x` pitch immunity to `Engine.time_scale` and `2x` speed). Typed `AudioCueDB` + deterministic offline `scripts/generate_placeholder_audio.py` baking `-16 LUFS` music / `-10 LUFS` SFX (`-1 dBTP`) Ogg/WAV placeholders within `≤10 MB` (`≤1.5 MB` voices) for 1:1 DAW drop-in replacement. 4-tier impact juice (`0/52/75/95ms` hit-stop once per volley, BGM ducking, MSDF vertical-lane popups, shader `hit_flash`, edge-only photosensitivity-safe vignettes, toggleable mobile haptics).

---

## 2. Testing Seams

| Seam | Verification Strategy |
| :--- | :--- |
| **Viewport & Responsive Layout Seam (`ResponsiveLayout` + `SafeAreaFrame`)** | Drive real layout containers inside headless GUT across canonical viewport/inset matrices (`1920×1080`, `1280×720` `Wide`, `1024×600` `Medium`, `932×430` wide-phone `Compact`, `640×360` floor `Compact`, `390×844` portrait guard) asserting tier classification, `1440dp` HUD cap, `≥48dp` touch minimums, `Compact` drawer/drill-down collapse, and guard activation. |
| **Accessibility, i18n & Theme Seam (`AccessibilitySettings` + `.po` + `--pseudo-loc`)** | Live-toggle `Reduced Motion`, `Camera Shake`, `Opaque High-Contrast Panels`, all 4 semantic UI accent presets, `100%/115%/130%` text scaling (`115%` cap on `Compact` chrome), and `--pseudo-loc` (`+35–40%` expansion) in GUT with zero scene reload, verifying `user://settings.cfg` persistence and shader uniform updates (`motion_scale = 0.0`). |
| **Web-Safe Audio & Asset Budget Seam (`AudioManager` + `AudioCueDB` + Generator)** | Exercise real `AudioManager` channel gain, first-gesture unlock + suspend/resume state machine (thin JS-bridge stub on non-Web), `8`-SFX polyphony cap, `65ms` cooldown, `1`-voice / `1.5s` Drifter cooldown, BGM ducking, and `1.0x` pitch lock under `Engine.time_scale = 0.06` in GUT, plus an automated check asserting generated placeholder audio stays `≤ 10 MB` (`≤ 1.5 MB` voices) in Ogg/WAV. |
| **Live Combat HUD & Juice Capture Seam (`BattleArena.tscn` + `record_playtest.sh`)** | Headless GUT assertions for 2-step `AIM`→`COMMIT` diegetic targeting, 4-tier single-volley hit-stop capping, and vertical-lane popup de-overlap, paired with deterministic MovieWriter / screenshot captures at `1280×720` and `640×360` (normal + `Reduced Motion` + `--pseudo-loc`). |

---

## 3. Implementation Roadmap (`ready-for-agent` Issues)

```mermaid
flowchart LR
    T83["#83 Typography, .po i18n & AccessibilitySettings"] --> T86["#86 Starlight Ink UI Kit, Shaders & Status Grammar"]
    T84["#84 ResponsiveLayout, SafeAreaFrame & Web Shell"] --> T86
    T85["#85 AudioManager, AudioCueDB & Placeholder Synth"] --> T87["#87 Responsive Combat HUD & 2-Step Targeting"]
    T85 --> T88["#88 Outpost, Star Map & Narrative UI Shells"]
    T85 --> T90["#90 4-Tier Combat Juice, Popups, Voices & Haptics"]
    T86 --> T87
    T86 --> T88
    T87 --> T90
```

| Wave | Issue | Blocked By | Scope |
| :--- | :--- | :--- | :--- |
| **Wave 1 (Frontier)** | [Bundle 4-role SIL OFL typography, .po localization (--pseudo-loc), and AccessibilitySettings with live Settings modal](https://github.com/snackpackgames/ansible/issues/83) (`#83`) | None | Bundle *Rye* / *Zilla Slab* / *Atkinson Hyperlegible Next* / *IBM Plex Mono* (2D dynamic + MSDF popups/banners), `.po` catalogs + `--pseudo-loc` + overflow helpers, per-device `AccessibilitySettings` (`Reduced Motion`, `Camera Shake`, `Opaque High-Contrast Panels`, 4 accent presets, `100%/115%/130%` text scaling), and live Settings modal + GUT tests. |
| **Wave 1 (Frontier)** | [Implement ResponsiveLayout, SafeAreaFrame, 640x360 landscape guard, and custom Mobile Web HTML shell + input bridge](https://github.com/snackpackgames/ansible/issues/84) (`#84`) | None | `ResponsiveLayout` (`Compact`/`Medium`/`Wide`, `<500dp` guard, `1440dp` cap), `SafeAreaFrame` + custom HTML5 shell (`viewport-fit=cover`, `100dvh`, `safe-area-inset-*`, fullscreen + iOS PWA hint), `640×360` landscape guard, Mobile Web HTML `<input>` bridge, KB/M ↔ Gamepad ↔ Touch glyph switcher, and viewport-matrix GUT tests. |
| **Wave 1 (Frontier)** | [Build Web-safe synth-western AudioManager, AudioCueDB, offline placeholder synth pipeline, and WebAudio lifecycle](https://github.com/snackpackgames/ansible/issues/85) (`#85`) | None | Web-safe `AudioManager` (logical channel gain, silent first-gesture unlock + corner unmute pill, suspend/resume + iOS Safari `AudioContext.resume()`, `0.4s` screen BGM crossfades, `8`-SFX cap, `65ms` cooldown, `1`-voice / `1.5s` cooldown, `1.0x` time-scale immunity), `AudioCueDB`, `scripts/generate_placeholder_audio.py` (`≤10 MB` Ogg/WAV, 7 Drifter voice packs + enemy grunts), per-device mix settings, and GUT + budget tests. |
| **Wave 2 (Core Kit)** | [Graduate Starlight Ink Scrim UI component kit, torn-edge WebGL2 shaders, Revolver Cylinder AP, and colorblind-safe status grammar](https://github.com/snackpackgames/ansible/issues/86) (`#86`) | `#83`, `#84` | Productionize `prototype/neon-western-ui-kit` (`56b3025`) SDF torn-edge & invert button shaders (`motion_scale`, `Opaque High-Contrast Panels`), tactile CTA buttons, sliding panel wrapper, Command List, fluted 5-chamber Revolver Cylinder AP, Sheriff-Star emblem, universal focus rings, and all 11 icon+shape+text Status Tags + diagonal-hatched `Holo-Shield` overlay. |
| **Wave 3 (Screens)** | [Ship responsive Starlight Ink Combat HUD, 2-step diegetic 3D targeting, UI foley, and Compact swarm ergonomics](https://github.com/snackpackgames/ansible/issues/87) (`#87`) | `#85`, `#86` | Replace prototype `NeonWesternHUD` with responsive Starlight Ink Combat HUD (`Wide`/`Medium` vs. `Compact` top CTB ticker, slim Squad strip, stacked Command drawer, `< Prev`/`Next >` swarm steppers), 2-step `AIM`→`COMMIT` diegetic 3D targeting, hover/long-press inspect, wired UI/Cylinder AP foley, and GUT + `record_playtest.sh` verification at `1280×720` and `640×360`. |
| **Wave 3 (Screens)** | [Build reusable responsive Starlight Ink layout shells for Star Map, Narrative Scene, Outpost Hub, and height-capped modals](https://github.com/snackpackgames/ansible/issues/88) (`#88`) | `#85`, `#86` | Reusable pan/pinch Star Map shell + 2-step POI Inspector drawer, asymmetric `55%/45%` Narrative Scene split (`~65ch` cap + check rows), Ansible Outpost top bar + collapsible `180px`/`56dp` nav rail + `Compact` List→Detail drill-down, max-1-modal `≤88%` modal presenter, Star Map/Narrative/Outpost foley, and responsive GUT tests. |
| **Wave 4 (Juice)** | [Integrate 4-tier combat impact juice, MSDF vertical-lane popups, Drifter voices, edge vignettes, and mobile haptics](https://github.com/snackpackgames/ansible/issues/90) (`#90`) | `#85`, `#87` | Wire 4-tier impact hierarchy (`0/52/75/95ms` hit-stop once per volley, `1.0x` audio pitch, BGM ducking), semantic MSDF vertical-lane popups (with shield-break split & `Reduced Motion` fade), actor `hit_flash`, edge-only photosensitivity-safe vignettes, weapon/status SFX + 7 Drifter voice archetypes, mobile haptics, and `Reduced Motion`/`Camera Shake`/`2x` boundary GUT + capture tests. |

---

## 4. Explicitly Out of Scope (Deferred)

- **Platform-specific native OS UI wrappers:** All UI renders consistently inside Godot across browser, iOS, and Android.
- **Native Screen-Reader / AccessKit TTS narration:** Deferred beyond this WebGL2-first milestone (noted in `#79`).
- **Full expanded OST & dynamic multi-stem combat-to-outpost adaptive audio transitions:** Deferred beyond this milestone's screen-level loop, stinger, and crossfade architecture (noted in `#33`).
- **CJK / Cyrillic font bundling:** Launch bundles Latin-Extended SIL OFL fonts only; fallback font slots remain ready for post-launch locales (`#79`).
