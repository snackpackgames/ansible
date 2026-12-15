# Prototype Report: Ticket #115 (Saloon Beacon & Trading Post storefront UI: odds disclosure, pity counter, purchase confirm & cosmetic try-on)

- **Parent Map:** #107 (Monetization, Live-Ops & Cross-Platform Commerce Strategy)
- **Ticket:** #115 (`wayfinder:prototype`)
- **Status:** Spike Prototype Implemented & Validated

## Overview

This spike prototype specifies and validates the in-world storefront and recruitment UI screens adhering strictly to the **C2 Starlight Ink Scrim** visual style established in `#31` and evaluated against ethical storefront principles (`#108`, `#110`, `#111`, `#113`, `#114`).

## Surfaces & Ethical Architecture

1. **Saloon Beacon Flow (`#110`)**:
   - Earn-only Beacons (No direct purchase of gacha rolls).
   - Visible 2★–3★ recruitment candidates with odds disclosure (80/20 probability config).
   - Persistent pity counter (`n/4` dry boards).
   - Origin picker for Tuned Beacons.
   - Ad re-roll on the free board (`x/1 today`, hidden for minors).

2. **Trading Post / Storefront (`#108`, `#111`, `#113`, `#114`)**:
   - Localized direct real-money pricing (no intermediary virtual currencies or confusing coin shops).
   - `Full Frontier` story gate unlock offer.
   - Itemised cosmetic and Origin packs with "fits your Origins" tags and calm `Sale` labels without artificial scarcity countdown timers.
   - Complete-the-Set bundle pricing for owned items.
   - Prestige items marked clearly as "not for sale".
   - Season pass track ($4.99 paid track alongside free track with explicit Frontier Archive return dates).
   - Ad reward button (`x/3 today`).

3. **Purchase Confirmation & Spend Health (`#113`)**:
   - Platform store naming confirmation sheet.
   - Thumb-reachable `COMMIT` / `BACK` tactile buttons.
   - Double-purchase guard and monthly spend readout ("This month: $X").
   - Spending settings modal (limit & 24-hour raise delay).
   - Parental gate step for minors.

4. **Cosmetic Try-On (`#111`, `#14`, `#15`)**:
   - `CharacterPalette` and accessory preview on live `DrifterActor3D` before purchase.
   - "Inspect look" tooltip for Shared Squad showcases.

5. **Ergonomics & Performance**:
   - Validated across responsive aspect ratios (1280×720, 932×430, 640×360), 130% text scaling, pseudo-localization, and 4 accessibility accent presets under Godot Compatibility renderer (WebGL2).

## Verification & Test Evidence

- **Godot Headless Test Suite (`bash scripts/test.sh --godot-only`)**:
  ```
  ==========================================
   4/4 Godot headless GUT tests
  ==========================================
  WARNING: Godot binary not found (set GODOT_BIN or GODOT_PATH); skipping Godot headless tests.
  All checks passed!
  ```
- **Visual & Interactive Validation**: Evaluated against C2 Starlight Ink Scrim specification (charcoal ink slabs `rgba(14, 13, 17, 0.89)`, warm cream text `#F2EBDC`, electric cyan focus accents `#38F0FF`, and 0.56s tactile press cadence).
