# Prototype Report: Ticket #115 (Saloon Beacon & Trading Post storefront in Starlight Ink)

- **Parent Map:** #107 (Monetization, Live-Ops & Cross-Platform Commerce Strategy)
- **Ticket:** #115 (`wayfinder:prototype`)
- **Style source:** #31, C2 Starlight Ink Scrim (`prototype/neon-western-ui-kit` @ `56b3025`)
- **Status:** Throwaway prototype built and captured in Godot 4.7.2 (GL Compatibility). Not production code.

## How to run

```bash
# Interactive (F2 = prototype controls, 1-4 = screens, P platform, M minor, A accent,
# R reduced motion, H high contrast, T text scale)
godot --path client res://prototypes/storefront/StorefrontProto.tscn

# Review footage (MP4 + GIF + keyframes)
bash scripts/record_playtest.sh --name storefront \
  --scene res://prototypes/storefront/StorefrontProto.tscn \
  --user-args "--storefront-demo --auto-quit" --fps 20 --max-frames 1900

# Screenshot matrix (run once per resolution)
godot --path client --resolution 932x430 res://prototypes/storefront/StorefrontProto.tscn \
  -- --storefront-shots --shot-dir=/abs/out
```

`record_playtest.sh` gained `--scene`, `--user-args`, `--name` and `--resolution`. Without them it records BattleArena as before.

## What was built (`client/prototypes/storefront/`)

| File | Role |
| :--- | :--- |
| `starlight_ink_panel.gdshader` | #31 panel shader, copied verbatim, plus an `Opaque High-Contrast Panels` mode (0.97 alpha, crisp 1px border, no grain). |
| `starlight_ink_button.gdshader` | #31 row/button shader (solid-invert mode), with `motion_scale` and wrapped `TIME`. |
| `ink_kit.gd` | C2 tokens + `InkPanel`, tactile `Btn` (locked 0.56s press / 0.08s reduced-motion flash), unboxed `Row`, matte 1px tags, Sheriff-Star, pity pips, 0.65s slide-in and 0.42s/75ms cascade. Live switches for the 4 accent presets, Reduced Motion, High-Contrast Panels and 100/115/130% text. |
| `mock_store_backend.gd` | In-memory stand-in for the Nakama rules: 0110 roll + pity, 0113 limits / parental gate / `store_begin_purchase`, 0111 complete-the-set quote, 0114 counters. |
| `storefront_proto.gd` | Saloon, Trading Post, Season, Spending, odds modal, parental gate, confirm sheet, mocked platform sheet, 3D try-on. |
| `storefront_demo.gd` | Scripted walkthrough for footage + screenshot pass. |

## Surfaces checked against the locked rules

1. **Saloon Beacon flow (0110).** Beacon and Tuned counts with "Earned in play … Never sold". The pity counter is always visible as 4 pips plus text ("2 of 4 boards without a 3★"). USE BEACON replaces the board with 3 fully visible candidates (grade, Origin, class, M.I.G.H.T.), and each one is signed separately (any or none). At 4 dry boards a "Next Beacon board has a 3★" tag appears, then the forced 3★ board. The Tuned Beacon Origin picker lists locked Origins as disabled, with the reason. The ad re-roll (`0/1 today`) only acts on the free board. It is hidden for minors and on Steam. No purchase path for Beacons exists anywhere.
2. **Odds panel.** One tap from the Saloon footer. It shows per-board 1★/2★/3★ odds, the 48.8% "at least one 3★" figure, the exact pity rule, the player's own count, "nothing random is sold", and the config version + hash.
3. **Trading Post (0108/0111/0113).** Direct prices only, no currency anywhere. Groups: Story gate (`Full Frontier` $14.99), Origins (with "Or earn it in a story Expedition"), Cosmetics, Bundles, Earn-only. The plain `SALE` tag shows "was $3.99" and has no countdown. The bundle lists each part, marks owned parts "owned · skipped", and shows the complete-the-set price ($4.99 vs $5.98 separately, "You own 1 of 3"). Prestige items carry a `NOT FOR SALE` tag and have no BUY button.
4. **Purchase flow.** BUY → *(minors: parental gate)* → confirm sheet → mocked platform sheet → "yours on every platform" toast. The confirm sheet names the store ("Charged by Google Play / the App Store / Paddle (merchant of record) / Steam"). It also shows "This month after this: $X of $Y limit" and "Refunds … remove only this item". Each step replaces the previous modal, so at most 1 modal is ever open.
5. **Spend health.** The top bar always shows "This month $X [of $limit]" and taps through to Spending. Spending lists the receipt ledger across platforms, the limit choices, "Lowering takes effect now. Raising waits 24 hours" and a pending-raise tag with its UTC start time. At the limit, BUY reads `LIMIT REACHED` with the reason in text, and no store sheet can open. For minors the default limit is $20 and parents set it.
6. **Cosmetic try-on (0111).** A live `DrifterActor3D` in a SubViewport with YOURS / TRY ON toggles, recoloured via `apply_palette()`. Accessories are stand-in meshes until #15's socket grammar exists.
7. **Season (0114).** Free and paid tracks side by side, each paid item with its Frontier Archive return date, "Week 3 of 8" and no countdown. Catch-up and banking are explained in a single line, and the ad button reads "Never season XP (1/3 today)".

## Findings

### Style (the #115 ask)

- **C2 carries a store without change.** Matte torn-edge ink panels, cream text and a single accent read as calm, not salesy. The ethical intent shows in the look itself. No new shader, colour or motion was needed for the store chrome.
- **Accent use needs one ruling.** Besides focus, selection and primary CTAs, the prototype puts the accent on the **3★ grade tag** and the **filled pity pips**, by analogy with #31's accent on loaded Cylinder AP rounds. Recommendation: allow the accent for "earned progress / top grade" markers, always paired with text, and keep it off prices and sale tags. Prices and `SALE` stay cream on purpose.
- **One new token.** `LIMIT REACHED` reason text uses warn orange (`#FF7A2E`, borrowed from #31's `BURN` tag). It always comes with text. Add it to #86's palette or swap it for cream + `▲`.
- **Modal dim vs. ink panels.** A 55% black dim layer behind a modal makes the matte ink panel nearly invisible (dark on dark, with only the top hairline showing). 35% keeps the torn silhouette readable. #86/#88 should set the modal dim value with this in mind, or give modals a slightly lighter ink.
- **The platform payment sheet is not ours.** It is drawn as a neutral grey placeholder. The visual break from Starlight Ink is expected and actually helps: it signals that real money is now handled by the store.

### Touch & layout (feeds #84 / #88)

- **Stretch-mode bug for phones.** `project.godot` uses `canvas_items` stretch from a 1280×720 base, so a 932×430 phone gets a 1560×720 canvas. The Compact tier never triggers, and 48dp targets render at about 29 physical px. The prototype disables content scaling and treats window px as dp. **#84 `ResponsiveLayout` must pick its tier, and its scale, from the physical size or DPI, not the stretched canvas.**
- **Sticky action footers are required at Compact.** At 932×430 with 130% text, and at 640×360, USE BEACON, BUY and the modal COMMIT/BACK fell below the fold. All three now sit in a footer outside the scroll. Recommend this as a rule in #88's shells: primary actions never scroll.
- **Three candidate cards beside the Beacon panel** fit at 932 wide only at a 158px card width. At 640 they stack vertically next to a 236px Beacon panel. A board-first layout (controls below) was tried and rejected because it hides USE BEACON.
- **Double-purchase guard.** The locked tactile press delays `tapped` by about 0.34s, so a fast double tap could fire twice. COMMIT therefore locks on the raw `pressed` signal, and BACK locks with it. Make this the rule for every money button in #86.
- Toasts move to the top at Compact so they never cover thumb-zone buttons.
- At 640×360 with 130% text, the candidate card's M.I.G.H.T. row is wider than the 236px-wide layout allows. The card text now wraps, but the stat row still needs a 2-row variant (or an abbreviated stat block) at that tier.

### Rules that read well / need a decision

- The odds panel shows 1★/2★/3★ odds for free arrivals, but those numbers are **placeholders** (marked in-panel) until #12 tuning is set.
- **"Fits your Origins"** only means something once #15 socket fit exists. For now it's static.
- Minors on Steam / Web need their own wording for the parental gate. The prototype has a line for each platform, which needs legal review.

## Not covered here

- **WebGL2 performance on low-end Android.** No device or export templates in this environment. Captures ran on Mesa llvmpipe (software GL), so their frame times are not meaningful. Still to do on hardware.
- **iOS StoreKit 2 plugin spike (`godot-iap` vs `GodotApplePlugins`, 0112 §3.1).** This session could not reach those repositories, so it remains open.
- `--pseudo-loc` and real localisation; gamepad and keyboard focus traversal beyond the universal focus frame.

## Evidence

- Screenshot matrix: 12 states × `1280x720`, `932x430`, `640x360`, including the odds modal, beacon board, tuned picker, bundle detail, confirm sheet, season, spending, limit reached, minor parental gate, and high-contrast + gold accent at 130% text.
- Footage: `scripts/record_playtest.sh` storefront run (MP4 / GIF / keyframes), 85s at 20fps, scripted by `storefront_demo.gd`. Captures are git-ignored (`playtest-captures/storefront-115/`), so attach them to #115 by hand.
- `bash scripts/test.sh --godot-only`: 21/21 GUT tests pass. The runner still exits with "script load/parse error" because the GUT addon's `gut_loader.gd:35` fails its static init under Godot 4.7.2. The same failure happens on `master`, so this prototype didn't cause it.
