# Resolution: [Grilling] Mobile & browser responsive layout and touch ergonomics across all game screens (#32)

- **Parent Map:** [Map: Neon Spaghetti Western UI & Visual/Audio Design System](https://github.com/snackpackgames/ansible/issues/30) (`#30`)
- **Ticket:** [[Grilling] Mobile & browser responsive layout and touch ergonomics across all game screens](https://github.com/snackpackgames/ansible/issues/32) (`#32`)

---

Locked the cross-platform responsive layout architecture, safe-area framing, touch/desktop ergonomics, and per-screen responsive contracts across phones, tablets, and desktop browsers (building directly on the Starlight Ink Scrim UI kit locked in [[Prototype] Neon Spaghetti Western UI theme, holographic saloon/wanted panels & glow shaders](https://github.com/snackpackgames/ansible/issues/31)).

### 1. Target Orientation & Minimum Viewport Guardrails
- **Landscape-Only Across All Screens:** Enforce native landscape orientation lock on iOS/Android builds. On browsers, enforce a minimum interactive landscape floor of **`640×360` CSS px**; any viewport in portrait (`width < height`) or narrower than `640px` displays a clean Starlight Ink **"Rotate device / Widen window"** guard overlay rather than allowing panels to collide.

### 2. Viewport Scaling & Centralized `ResponsiveLayout` Breakpoint Service
- **Viewport Stretch:** Keep `client/project.godot` at `1280×720` reference with `stretch/mode="canvas_items"` and `stretch/aspect="expand"` so the 3D scene always renders edge-to-edge with zero black letterboxing.
- **`ResponsiveLayout` Autoload / Service:** Computes active layout tier and DPI-aware UI density scale from logical CSS-px / dp viewport dimensions (using a short-edge phone guard so wide landscape phones like `932×430` are never misclassified as tablets):
  - **`Compact` (Phone Landscape):** `usable_height < 500dp` **OR** `usable_width < 900dp` — scales UI density to maintain `≥ 48dp` touch targets, `≥ 14sp` HUD micro-labels, and `≥ 16sp` buttons/prose.
  - **`Medium` (Tablet / Narrow Desktop):** `usable_height ≥ 500dp` **AND** `900dp ≤ usable_width < 1280dp`.
  - **`Wide` (Standard & Ultrawide Desktop):** `usable_height ≥ 500dp` **AND** `usable_width ≥ 1280dp`, clamping the outer HUD anchor container to a centered **`1440dp` max-width** on ultrawide monitors so corner panels stay close to the action.

### 3. Safe-Area Insets, Mobile Browser Chrome & Mobile Web Text Input
- **Full-Bleed 3D + `SafeAreaFrame` HUD Container:** The 3D viewport and dimmed full-screen modal backdrops render edge-to-edge, while every interactive HUD and menu root sits inside a shared **`SafeAreaFrame`** margin container:
  - **Native iOS/Android:** Reads `DisplayServer.get_display_safe_area()` combined with minimum edge breathing margins.
  - **Web Export:** Ships a custom HTML5 shell with `viewport-fit=cover`, `100dvh`, `touch-action: none`, and CSS `env(safe-area-inset-*)` bridged to Godot via `JavaScriptBridge`.
  - **Fullscreen / PWA Ergonomics:** Subtle fullscreen toggle button on desktop/Android browsers, plus an optional PWA "Add to Home Screen" hint on iOS Safari (also exempting `user://` IndexedDB from Safari's 7-day ITP eviction).
- **Mobile Web Text Input Bridge:** For occasional text fields (Email/Password account linking, Friend Codes, Drifter rename), use a lightweight Starlight Ink-styled HTML `<input>` overlay bridged via `JavaScriptBridge` on Mobile Web instead of Godot's `html/experimental_virtual_keyboard` (avoiding iOS Safari landscape canvas resize/clipping glitches). Native iOS/Android uses Godot's OS keyboard with `SafeAreaFrame` scroll-into-view.

### 4. Cross-Input Ergonomics & Hover-Free Touch Grammar
- **Touch Target Floor:** All interactive elements guarantee **`≥ 48×48dp` physical hit area** on touch devices with **`≥ 8dp` spacing** between adjacent commit/cancel/destructive buttons (desktop/mouse may stay visually crisp at `36–40px` rows while touch expands invisible hit-slop to `48dp`).
- **Tap-to-Preview + Confirm:** Touch uses **1st tap to select/preview** (updating inline descriptions + live CTB `Action Value (AV)` turn-strip preview) and **2nd tap or `AIM`/`COMMIT`** to confirm.
- **Inspect Interaction Split (Desktop Hover vs. Mobile Long-Press):** Desktop supports **mouse hover** for inspecting enemy `Pending Intent`, cooldown pips, and status breakdowns; touch uses **long-press (`~350ms`) or an inline inspect icon** — zero mandatory information hidden behind hover-only interactions.
- **Automatic Input-Mode Glyph Switching:** Dynamically swaps prompts between Keyboard/Mouse (`[ENTER]`, `W/S`), Gamepad (`A`/`B`), and clean Touch chrome (no keycap labels) based on the most recent input device.

### 5. Screen-by-Screen Responsive Contracts
- **Combat HUD:** `Wide` & `Medium` keep the persistent `3+1` **Squad** bottom-left, vertical `NEXT UP` CTB Turn Queue top-right, and sliding two-column **Interactive Command Panel** bottom-right; `Compact` flattens CTB into a slim horizontal top ticker, compresses Squad to a `~135–150dp` bottom-left strip, collapses the Command Panel to a `~280–320dp` stacked single-column drawer, and adds `< Prev` / `Next >` swarm steppers + expanded touch hit-slop.
- **Fog-of-War Star Map:** Full-bleed pan/pinch canvas + slim Expedition top bar + 2-step POI selection with auto-pan and right-side POI Inspector drawer (`PLOT JUMP` `48dp` CTA).
- **Narrative Scene Dialog:** Asymmetric side-by-side split (`~54–58%` left prose card capped at `~65ch` on `Wide`; `~42–46%` right scrollable `≥48dp` choice rows with Drifter check badges + Squad strip).
- **Ansible Outpost Hub & Modals:** Persistent top Resource Bar + collapsible Navigation Rail (`~180px` → `56dp` icon-only on `Compact`); Master-Detail (`~38% / 62%`) on `Wide`/`Medium` switching to two-screen List→Detail drill-down on `Compact`; strict max-1-modal depth and `≤ 88%` `SafeAreaFrame` modal height cap with internal scroll.
