# Prototype Report: Ticket #115 (Saloon Beacon & Trading Post storefront in Starlight Ink)

- **Parent Map:** #107 (Monetization, Live-Ops & Cross-Platform Commerce Strategy)
- **Ticket:** #115 (`wayfinder:prototype`)
- **Style source:** #31, C2 Starlight Ink Scrim (`prototype/neon-western-ui-kit` @ `56b3025`)
- **Status:** Resolved 2026-12-25. Throwaway prototype built and captured in Godot 4.7.2 (GL Compatibility). Not production code. Rulings below.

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
| `ink_kit.gd` | C2 tokens + `InkPanel`, tactile `Btn` (locked 0.56s press / 0.08s reduced-motion flash), unboxed `Row`, matte 1px tags, Sheriff-Star, stat bars, carousel dots, 0.65s slide-in and 0.42s/75ms cascade. Live switches for the 4 accent presets, Reduced Motion, High-Contrast Panels and 100/115/130% text. |
| `mock_store_backend.gd` | In-memory stand-in for the Nakama rules: 0110 roll + pity, 0113 limits / parental gate / `store_begin_purchase`, 0111 complete-the-set quote, 0114 counters. |
| `storefront_proto.gd` | Saloon, Trading Post, Season, Spending, odds modal, parental gate, confirm sheet, mocked platform sheet, 3D try-on. |
| `storefront_demo.gd` | Scripted walkthrough for footage + screenshot pass. |

## Surfaces checked against the locked rules

1. **Saloon (0110).** One mental model: the Saloon holds **one board of 3 drifters**. The board's header says where it came from and when it changes ("Free arrivals · New arrivals in 3h 12m", or "Beacon board · Leaves in 3h 12m"). The board is a **carousel**: one drifter per slide, the 3D model as the centrepiece, M.I.G.H.T. bars on one side and gear (3-skill Loadout, Origin Perk, Traits, Quirk, per #12/#8) on the other. ‹ › chevrons, a swipe on the slide, or the arrow keys page through it; dots plus "2 / 3" show the position. The footer has two buttons: **SIGN** (the drifter on show) and **NEW DRIFTERS**. NEW DRIFTERS opens one bottom sheet with every way to replace the board, each row saying what you get and how many you have: *Beacon ×2* (3 drifters, 2★ or better; "3★ guaranteed within N", or "Next one: guaranteed 3★" in the accent colour), *Tuned Beacon ×1* (PICK ORIGIN opens the Origin list inline; locked Origins show `LOCKED`), and *Watch an ad* (3 new free arrivals, `1 left today`; free-arrival boards only, hidden for minors and on Steam). If the board still has unsigned drifters, any refresh (Beacon, Tuned Beacon or ad) first asks "Refresh available drifters? The current set will disappear." with BACK (to the sheet) and REFRESH. On REFRESH the whole carousel fades out (0.35s), holds empty for 0.15s, and the new board fades in on drifter 1 (0.65s, the panel cadence); Reduced Motion uses a 0.10s fade each way. ODDS sits in the sheet's footer and BACK from the odds returns to the sheet. No purchase path for Beacons exists anywhere.
2. **Odds panel.** One tap from the NEW DRIFTERS sheet: per-board 1★/2★/3★ odds, "At least one 3★ per Beacon board: 48.8%", the pity rule with the player's own count, and the config version + hash.
3. **Trading Post (0108/0111/0113).** Direct prices only, no currency anywhere. Groups: Story gate (`Full Frontier` $14.99), Origins, Cosmetics, Bundles, Earn-only. List rows show only name, price and tags. A `SALE` item shows its old price struck through, with no countdown. The bundle breakdown lists each part. An owned part shows its price struck through plus "skipped", and the bundle price sits next to the struck total of the missing parts ($4.99 vs ~~$5.98~~). Prestige items carry `NOT FOR SALE` and the one-line earn condition, with no BUY button. The Origin keeps one line saying it can also be earned (charter rule, not decoration).
4. **Purchase flow.** BUY → *(minors: parental gate)* → confirm sheet → mocked platform sheet → "*Item* purchased" toast. The confirm sheet shows "You get: …", "Charged by Google Play / the App Store / Paddle (merchant of record) / Steam" and "This month after: $X of $Y". Each step replaces the previous modal, so at most 1 modal is ever open.
5. **Spend health.** The top bar always shows "This month $X [of $limit]" and taps through to Spending. Spending lists the receipt ledger across platforms and the limit choices, with a pending-raise tag and its UTC start time once a raise is requested. At the limit, BUY reads `LIMIT REACHED` and no store sheet can open. For minors the limit rows are locked with "Set by a parent" (default $20).
6. **Cosmetic try-on (0111).** A live `DrifterActor3D` in a SubViewport with YOURS / TRY ON toggles, recoloured via `apply_palette()`. Accessories are stand-in meshes until #15's socket grammar exists.
7. **Season (0114).** Free and paid tracks side by side, each paid item with "Returns Dec 2027", "Week 3 of 8 · Tier 9 of 30" and no countdown. The ad button reads "AD · +SCRAP (1/3 today)".

## Findings

### Style (the #115 ask)

- **C2 carries a store without change.** Matte torn-edge ink panels, cream text and a single accent read as calm, not salesy. The ethical intent shows in the look itself. No new shader, colour or motion was needed for the store chrome.
- **Accent use needs one ruling.** Besides focus, selection and primary CTAs, the prototype puts the accent on the **3★ grade tag** and the **carousel position dot and the "Next one: guaranteed 3★" line**, by analogy with #31's accent on loaded Cylinder AP rounds. Recommendation: allow the accent for "earned progress / top grade" markers, always paired with text, and keep it off prices and sale tags. Prices and `SALE` stay cream on purpose.
- **Copy rule: no explainer that restates the layout.** A first pass carried a muted sentence under most blocks ("you only pay for what you don't own", "one-time purchase, no currency", "lowering takes effect now…"). They cluttered every screen and were redundant: the struck-through prices, `skipped`, tags, button states and the top-bar spend already say it. Removing them made the screens much easier to scan. Rule for #86/#88: a muted line stays only if it carries a fact the layout can't show (store name, spend after purchase, return date, earn condition, odds and pity). Anything else belongs in the Odds panel or help, not on the surface.
- **No new colour tokens needed.** The limit state is carried by the `LIMIT REACHED` button and the top-bar "of $20", so the earlier warn-orange reason line is gone.
- **Modal dim vs. ink panels.** Superseded: see "Modals: recede the screen, don't dim it" below. Any black dim layer under an ink modal hides its torn silhouette (55% nearly erased it; 35% still left it dark on dark).
- **The platform payment sheet is not ours.** It is drawn as a neutral grey placeholder. The visual break from Starlight Ink is expected and actually helps: it signals that real money is now handled by the store.

### Touch & layout (feeds #84 / #88)

- **Stretch-mode bug for phones.** `project.godot` uses `canvas_items` stretch from a 1280×720 base, so a 932×430 phone gets a 1560×720 canvas. The Compact tier never triggers, and 48dp targets render at about 29 physical px. The prototype disables content scaling and treats window px as dp. **#84 `ResponsiveLayout` must pick its tier, and its scale, from the physical size or DPI, not the stretched canvas.**
- **Sticky action footers are required at Compact.** At 932×430 with 130% text, and at 640×360, USE BEACON, BUY and the modal COMMIT/BACK fell below the fold. All three now sit in a footer outside the scroll. Recommend this as a rule in #88's shells: primary actions never scroll.
- **Saloon as a place.** The Saloon screen is a lit 3D room (`saloon_scene.gd`, primitives only): a bar with brass rail, bottle shelves and a neon SALOON sign, three round tables with hanging lamps, a piano, a dusk window and swinging doors. Locals sit at the tables and a bartender works the bar. The board's 3 candidates stand at fixed spots (at the bar, by the piano table, by the window), each with the cyan selection ring when on show. The carousel **pans the camera** to the candidate (0.65s cubic arc that pulls back mid-move so the room reads as a space; Reduced Motion cuts). Their info flanks them: identity + M.I.G.H.T. in a left scrim, gear in a right scrim, the board header floating above the gap, chevrons at the flanks' inner edges, SIGN + NEW DRIFTERS in a footer. Wide flanks size to their content so the room shows below them; Compact flanks are full-height and scroll. A board refresh fades the panels and dims the room, swaps the candidates while dark, and brings both back. The room is also the "lit world" the scrims need. Stand-in rigs per Origin until #15: Cyber-Drifter → human, Signal Mystic → vexari, Model Y33-H4W → chitinoid, Indemnitor → void raider. No sitting pose exists yet, so locals are sunk behind their tables (#15 should add sit/lean idles). **Prototype models:** Model Y33-H4W candidates always use the rigged "Yeehaw" model (#120, brought over from its branch: palette-recoloured, looping `idle`, plays `victory` when the camera lands on them), and Signal Mystic candidates always use the Signal Mystic model (#76/#77: palette + animated CRT face, grins when on show; no rig in the repo yet, so it breathes and sways). `C`, the prototype controls, or `--new-models` swaps the whole room (bartender, regulars, every candidate) onto the two new models with varied palettes, to preview the saloon as the roster fills with real characters. *Finding for #120:* recolouring the Yeehaw toward warm hues loses the red channel (a red palette renders dark green, cream renders mint, silver renders cyan; blue is fine), so the saloon crowd only uses hues that survive. The Yeehaw palette pipeline should be checked against warm targets.
- **Beacon controls moved into a sheet.** The first pass had a permanent Beacon panel beside the board: two counts, pity pips, "0 of 4 boards without a 3★", a Tuned dropdown, "Free arrivals today: 4 of 6 left" and an ad button. In review it did not explain how the board refreshes or what the labels meant. The rework drops the panel: the board header carries the refresh timing, and every way to replace the board is one row in the NEW DRIFTERS sheet, saying what you get. Pity reads as a countdown ("3★ guaranteed within 3") instead of a dry-board count. Dropping the panel also gives the carousel the full width, which fixes the 640×360 / 130% text clipping.
- **Scrims need a lit world behind them.** The C2 Starlight Ink Scrim panel (straight top with a 1px hairline, organic torn-paper left/right/bottom edges) only reads as a torn slab against something brighter than the ink, like #31's battle arena. The first storefront backdrop was near-black, the same value as the ink, so every panel looked like a plain rectangle. The prototype now draws a neon-western dusk (violet-to-amber sky, low sun, mesa silhouettes) behind the menus. **#86 should require that every non-battle screen has a lit scene behind its scrims, never a flat dark fill.**
- **Modals: recede the screen, don't dim it.** A black dim layer put ink over dimmed ink, which hid the modal's torn edges just as badly. Opening a modal now fades the screen's own panels to 15% (0.32s), so the modal floats over the dusk the way #31's modal floats over the arena; closing restores them (0.22s). A transparent input blocker replaces the dim. Modals keep the standard 0.89 scrim.
- **Double-purchase guard.** The locked tactile press delays `tapped` by about 0.34s, so a fast double tap could fire twice. COMMIT therefore locks on the raw `pressed` signal, and BACK locks with it. Make this the rule for every money button in #86.
- Toasts sit at the top, under the top bar, in every layout: with sticky footers everywhere, a bottom toast covered SIGN and USE BEACON.

### Rules that read well / need a decision

- The odds panel shows 1★/2★/3★ odds for free arrivals, but those numbers are **placeholders** until #12 tuning is set (no longer labelled in the UI, to keep it uncluttered).
- **Free-arrival cadence needs a number.** The header's "New arrivals in 3h 12m" is a mock clock. #12 fixes 6 free arrivals per 24h but not how they reach the board (a full board of 3 every 12h, or one drifter at a time). The sheet design works either way, but the header copy depends on it.
- **"Fits your Origins"** only means something once #15 socket fit exists. For now it's static.
- Minors on Steam / Web need their own wording for the parental gate. The prototype has a line for each platform, which needs legal review.

## Maintainer rulings (2026-12-25, closing #115)

1. **Accent rule widened.** Besides focus, selection and the primary CTA, the C2 accent may mark **earned progress and the top grade** (the 3★ tag, the carousel position dot, the "Next one: guaranteed 3★" pity line), always paired with text. Never on prices, `SALE` or other commerce tags. #86's component kit adopts this.
2. **Free-arrival cadence: a full board of 3 every 12h**, on the shared UTC clock. This matches 0012's "2 full refreshes/day" for the base cap of 6/24h. The Saloon header counts down to the next board ("New arrivals in 3h 12m"). Not decided here: how Outpost upgrades past 6/24h change the cadence.
3. **Device checks move to the handoff plan.** WebGL2 performance on a low-end Android device, and an iOS StoreKit sandbox purchase (JWS passes `PurchaseValidateApple`, `appAccountToken` round-trips), become acceptance steps in the plan's first client and iOS slices. They don't block #115.
4. **Parental-gate copy is a placeholder.** The per-platform minor wording (Steam, Web, app stores) needs legal review before launch. The plan flags it, and no new ticket is filed.
5. **The rest of the findings carry forward as proposed:** sticky action footers that never scroll; a lit scene behind every non-battle scrim; modals recede the screen instead of dimming it; money buttons lock on raw `pressed`; one modal at a time; top toasts; no explainer copy that restates the layout; `ResponsiveLayout` picks its tier from physical size/DPI (#84); GodotApplePlugins on iOS (spike below).

## Spike: iOS StoreKit 2 plugin (0112 §3.1)

Read from source, not run on a device (no Xcode or iOS hardware here). Checked against the three criteria in [0112 §3.1](../resolutions/0112-nakama-cross-platform-iap-entitlements-wallet.md).

| Criterion | `hyochan/godot-iap` 1.2.9 (`4c3a15d`, 2026-04-26, MIT) | `migueldeicaza/GodotApplePlugins` (`a66f619`, 2026-10-21, MIT) |
| :--- | :--- | :--- |
| 1. Exposes `Transaction.jwsRepresentation` | **Partly.** No JWS on the purchase itself. A separate `get_transaction_jws_ios(sku)` looks up the latest transaction for a SKU (`addons/godot-iap/godot_iap.gd:788`, `ios-gdextension/Sources/GodotIap/GodotIap.swift:992`). The docs pass `purchaseToken` as the JWS. | **Yes.** `StoreTransaction.jws_representation`, set from `verificationResult.jwsRepresentation` on purchase, `Transaction.updates` and entitlements (`Sources/GodotStoreKit/StoreTransaction.swift:26`, `StoreKitManager.swift:151,155,207`). |
| 2. Accepts `appAccountToken: UUID` at purchase | **No.** `RequestPurchaseIosProps.app_account_token` exists in GDScript, but on iOS `_request_purchase_raw` sends only the SKU (`godot_iap.gd:312-317`), and the native `requestPurchase(sku:)` builds `RequestPurchaseIosProps(sku: sku)` (`GodotIap.swift:203-219`). The token is dropped. | **Yes.** `StoreProductPurchaseOption.app_account_token(uuid)` → `Product.PurchaseOption.appAccountToken` (`StoreProduct.swift:46-50`), passed to `StoreKitManager.purchase_with_options(product, options)` (`StoreKitManager.swift:188`). |
| 3. `finish()` + `Transaction.updates` / unfinished stream | Yes: `finish_transaction`, `purchase_updated` signal, `get_available_purchases`. | Yes: `StoreTransaction.finish()` (`StoreTransaction.swift:46`), `transaction_updated` from `Transaction.updates`, `fetch_unfinished_transactions()` over `Transaction.unfinished` (`StoreKitManager.swift:88,272-275`). |

**Pick: `GodotApplePlugins` (StoreKit module only) on iOS.** It passes all three. godot-iap fails criterion 2, so Nakama's App Store Server Notification handler could not map a refund to the user through `appAccountToken`. That handler is the whole point of 0112 §1.2. Keep the official `godot-google-play-billing` on Android, as 0112 already says. Costs of the pick:

- **iOS 17 minimum** (`Package.swift`: `.iOS(.v17)`). Set the iOS export preset's minimum to 17.0.
- Ship only the `GodotStoreKit` library. The plugin is split per framework, so leave out ARKit, CoreMotion and the rest; Apple asks about their usage at review.
- Still unverified: a sandbox purchase on a device, checking that the JWS from `jws_representation` passes `PurchaseValidateApple` and that `appAccountToken` round-trips. Do this in the first iOS slice of the IAP plan.

## Not covered here

- **WebGL2 performance on low-end Android.** No device or export templates in this environment. Captures ran on Mesa llvmpipe (software GL), so their frame times are not meaningful. Still to do on hardware.
- `--pseudo-loc` and real localisation; gamepad and keyboard focus traversal beyond the universal focus frame.

## Evidence

- Screenshot matrix: 12 states × `1280x720`, `932x430`, `640x360`, including the odds modal, beacon board, tuned picker, bundle detail, confirm sheet, season, spending, limit reached, minor parental gate, and high-contrast + gold accent at 130% text.
- Footage: `scripts/record_playtest.sh` storefront run (MP4 / GIF / keyframes), 85s at 20fps, scripted by `storefront_demo.gd`. Captures are git-ignored (`playtest-captures/storefront-115/`), so attach them to #115 by hand.
- `bash scripts/test.sh --godot-only`: 21/21 GUT tests pass. The runner still exits with "script load/parse error" because the GUT addon's `gut_loader.gd:35` fails its static init under Godot 4.7.2. The same failure happens on `master`, so this prototype didn't cause it.
