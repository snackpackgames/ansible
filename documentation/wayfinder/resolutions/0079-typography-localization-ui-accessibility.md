# Resolution: [Grilling] Typography pairing, localized text resilience, and UI accessibility (#79)

- **Parent Map:** [Map: Neon Spaghetti Western UI & Visual/Audio Design System](https://github.com/snackpackgames/ansible/issues/30) (`#30`)
- **Ticket:** [[Grilling] Typography pairing, localized text resilience, and UI accessibility](https://github.com/snackpackgames/ansible/issues/79) (`#79`)

---

Locked the Neon Spaghetti Western typography stack, localization & overflow resilience contract, and UI accessibility architecture across `Compact`, `Medium`, and `Wide` layouts.

### 1. 4-Role SIL OFL Typography Stack & Godot 4 Rendering
All four roles use open-source (SIL OFL) Google Fonts with full Latin-Extended glyph coverage (`~350–450 KB` total compressed payload):

| Role | Font Family | Bundled Weights | Baseline (`100%`) | Usage |
| :--- | :--- | :--- | :--- | :--- |
| **Saloon Woodblock** | **Rye** | Regular (1) | `28–40sp` (`≥ 28sp` only) | Victory / Defeat / Bounty banners, Title & Expedition chapter stamps |
| **Frontier Slab** | **Zilla Slab** | SemiBold, Bold (2) | `18–24sp` (`16sp` min on `Compact`) | Panel headers, Drifter names, POI titles, modal headers |
| **Humanist Sans** | **Atkinson Hyperlegible Next** | Regular, SemiBold, Bold (3) | `16sp` body/buttons (`14sp` micro-labels) | Command List rows, Narrative prose, descriptions, Outpost menus, CTAs |
| **Monospace Telemetry** | **IBM Plex Mono** | Medium, SemiBold (2) | `14–16sp` (`13–14sp` micro-ticks) | HP / `Holo-Shield`, `Action Value (AV)` ticks, `Scrap` / `Intel`, stat `%`, status turn counters |

- **Godot 4 Rendering Split:** Dynamic DPI-aware oversampled rasterization for 2D UI Controls (preserving fallback font slots for future CJK/Cyrillic); **MSDF** enabled strictly for animated/scaled floating combat popups and ceremonial woodblock banners.

### 2. Localization Architecture & Tiered Overflow Resilience
- English at launch, architecturally i18n-ready for Latin-Extended languages (FIGS + PT-BR); CJK/Cyrillic deferred to post-launch font fallback slots.
- Godot gettext **`.po`** catalogs (`res://localization/`), `tr()` / `tr_n()` with named placeholders, no blind `.to_upper()` on localized prose/names, and a built-in **`--pseudo-loc`** dev toggle (`[⟪ … ⟫]`, Latin-Extended diacritics, `+35–40%` padding).
- Tiered overflow: tight chrome uses single-line shrink-to-fit (`-2sp` floor) + `OVERRUN_TRIM_ELLIPSIS` (full text on hover/long-press); interactive list rows wrap up to 2 lines (`AUTOWRAP_WORD_SMART`, `≥ 48dp` flexible height); prose wraps freely inside `ScrollContainer` (`~65ch` cap on `Wide`).

### 3. UI Accessibility Architecture
- **Unified `Reduced Motion` Toggle (`prefers-reduced-motion` boot seed) + Independent `Camera Shake` Toggle:** `0.10s` opacity-only panel cross-fades (`0px` translation), `0.08s` darkened-state CTA flash (no scale bounce), frozen shader motion (`motion_scale = 0.0`), anchored-fade combat popups, and suppressed whip-pans/zoom punches/camera shake.
- **`Opaque High-Contrast Panels` Toggle:** Raises Starlight Ink Scrim alpha `0.89 → 0.97`, flattens torn edges to crisp `1px` solid borders, and disables grain/scanlines.
- **Colorblind-Safe Visual Grammar, WCAG Contrast & Focus Visibility:** Icon+shape+text redundancy across all 11 combat statuses (4 buffs flat pill + `▲`; 7 debuffs notched pill + `▼`), diagonal-hatched `Holo-Shield` + `(+N)`, distinct friend/foe badges, `≥ 7:1` (AAA) primary / `≥ 4.5:1` (AA) secondary contrast, universal `2px` / solid-invert focus indicators, and 4 curated semantic UI accent presets (`Default Starlight Cyan`, `Red-Green Safe`, `Blue-Yellow Safe`, `High-Contrast Monochrome + Gold`).
- **Stepped Text Scale (`100%` / `115%` / `130%`):** Live updates via per-device `AccessibilitySettings` autoload (`user://settings.cfg` / Web IndexedDB, not cloud-synced), capping `MicroChrome` at `115%` on `Compact` battle HUD. Native Screen-Reader / AccessKit TTS narration is explicitly out of scope for this WebGL2-first milestone.
