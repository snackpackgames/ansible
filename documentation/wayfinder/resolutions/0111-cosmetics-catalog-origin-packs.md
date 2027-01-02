# Resolution: [Grilling] Cosmetics catalog: CharacterPalette packs, BoneAttachment3D accessories & post-launch Origin pack policy (#111)

- **Parent Map:** [Map: Monetization, Live-Ops & Cross-Platform Commerce Strategy](https://github.com/snackpackgames/ansible/issues/107) (`#107`)
- **Ticket:** [[Grilling] Cosmetics catalog: CharacterPalette packs, BoneAttachment3D accessories & post-launch Origin pack policy](https://github.com/snackpackgames/ansible/issues/111) (`#111`)
- **Resolved:** 2026-12-14
- **Constraints inherited:** [0108 charter](0108-business-model-ethical-monetization-charter.md) (direct-purchase cosmetics; Origins buy-or-earn and never paid-exclusive; paid season track cosmetics-only; no FOMO; no premium currency), [0110 Beacon economy](0110-drifter-beacon-economy.md) (Tuned Beacon on an Origin's story first clear), [0014 palette pipeline](0014-lowpoly-character-pipeline-and-palette-shader.md) (`CharacterPalette` region-map recoloring, up to `16` regions; `BoneAttachment3D` sockets).

---

## Executive Summary

| Area | Locked Decision |
| :--- | :--- |
| **Catalog tiers** | **1) Earnable set** from play; **2) paid curated packs** (themed palette + accessory sets); **3) earn-only prestige items**, never sold. |
| **Ownership** | **Account-wide** unlocks, equipped per Drifter as a loadout. Permadeath never removes an owned cosmetic; the Drifter Codex records the fallen Drifter's last look. |
| **Compatibility** | **Universal palettes** via a shared semantic region grammar (`#15`). **Accessories fit by socket** wherever a chassis has that socket; Origin-exclusive items are labeled. |
| **Shared Squad showcase** | Borrowers see your published looks. An "inspect look" tooltip names each item and how to earn or buy it. No equipping, copying, or purchase prompts from that view or in battle. |
| **Post-launch Origins** | Each new Origin **debuts as a season's centerpiece, earnable on the free season track**, then stays **evergreen**: earnable forever via its story Expedition and also sold as a direct purchase. The paid track carries only that Origin's cosmetic bundle. |
| **Prestige rewards** | Legend milestones, Expedition feats, Survivor marks, Co-op renown. |
| **Paid season track** | Cosmetics only (palettes, accessories, UI/Saloon themes). Every item returns later; prestige items never appear; a late buyer can still finish the track. |
| **Bundles** | **Honest bundles:** only items also sold individually, individual total shown, fair discount, price drops for parts you already own, no gameplay items, no mystery bundles. |

---

## 1. Catalog Tiers

| Tier | Contents | How obtained |
| :--- | :--- | :--- |
| **Earnable set** | A generous base of palettes and accessories, plus each Origin's `2–3` base palettes. | Expeditions, Bounty Grade milestones, Outpost research, free season track, events. |
| **Paid curated packs** | Themed sets (e.g., a "Dust Devil" palette + matching hat and duster emblem). | Direct real-money purchase in the store, or the paid season track. Every paid item returns to sale later (no FOMO, per `#108`). |
| **Prestige (earn-only)** | Distinctive items that signal achievement (§5). | Only by the feat itself. **Never sold**, bundled, or placed on any season track. |

- The free player's wardrobe must stay varied enough that nobody "looks free". Target: the earnable set is at least as large as the launch paid catalog.

## 2. Ownership & Permadeath

- Every cosmetic is an **account-wide unlock**. Equipping is a per-Drifter **loadout** (palette + one item per socket).
- When a Drifter falls permanently (Scar permadeath, `#10`) or is dismissed, their items return to the collection. Nothing owned is ever destroyed.
- The **Drifter Codex** memorial (`#12`) stores a snapshot of the fallen Drifter's last loadout for display.
- **Exception:** **Survivor marks** (§5) are earned *by a specific Drifter* and are only wearable by that Drifter. They are memorialized in the Codex on death, never lost from the record.
- Refunds (`#108` §3.5) revoke only the refunded item; any Drifter wearing it falls back to the default for that slot.

## 3. Compatibility: Universal Palettes, Socket-Fit Accessories

- **Palettes are universal.** `#15` must lock a **shared semantic region grammar** within the `16` `CharacterPalette` regions (working set: `primary`, `secondary`, `trim`, `glow/emission`, `metal`, `leather/cloth`, `skin/plating`, `accent`; region `0` stays fixed). Every Origin maps its region map onto that grammar, so one paid palette fits every current and future Origin.
- **Accessories fit by socket.** Standard `BoneAttachment3D` socket names (`#15`; working set: `head`, `back`, `hip_l`, `hip_r`, `chest_emblem`, `shoulder`) are shared across chassis. An accessory works on any Origin that exposes its socket.
- Where a chassis can't support a socket (e.g., Signal Mystic's CRT head, Model Y33-H4W's horns), items for that socket are hidden for that Origin. **Origin-exclusive items** (e.g., CRT-face screen skins) are clearly labeled in the store and pack contents.
- **Store rule:** a pack's page lists which owned Origins each item fits, so nobody buys an item they can't use.
- **`#15` dependency:** this ticket fixes the *policy*. `#15` (Map `#11`) owns the exact region names and socket list.

## 4. Shared Squad Showcase

- Published Shared Squad snapshots (`#26`/`#27`) include each Drifter's loadout, and borrowers see those looks in Expeditions and battle.
- An **"inspect look"** tooltip (outside battle) names each item and how to get it ("Earned: Expedition feat", "Store: Dust Devil pack", "Prestige: not for sale").
- No equipping, copying, gifting, or purchase buttons in the borrow view, and no commerce prompts during battle.

## 5. Prestige Cosmetics (earn-only)

| Kind | Example triggers | Scope |
| :--- | :--- | :--- |
| **Legend milestones** | First `3★` promotion; N Legends recruited or promoted; fielding an all-Legend squad. | Account-wide |
| **Expedition feats** | Deep-sector clears; boss defeats without a downing; flawless extractions. | Account-wide |
| **Survivor marks** | A Drifter survives N Expeditions, or carries Scars through M further Expeditions without falling. | **Bound to that Drifter** (§2) |
| **Co-op renown** | Your Shared Squad helps many other outposts, counting only borrows inside the `#28` daily cap. | Account-wide |

- Exact thresholds are tuning values in server config (`#114`).
- Prestige items are visually distinct (e.g., a holographic "wanted-poster" glow trim) so they read as earned.

## 6. Post-Launch Origins: Season Debut, Then Evergreen

1. **Debut:** each new Origin is the centerpiece of a season (`#114`) and is **earnable on the free season track**.
2. **Evergreen afterwards:** once the season ends, the Origin stays **earnable forever** through its **story Expedition** (first clear also grants a Tuned Beacon for it, per `#110`), and is **sold as a direct purchase** to skip the wait.
3. **Never paid-exclusive, never time-limited** (`#108`). The paid season track carries only that Origin's **cosmetic bundle**, never the Origin itself.
4. **Origin core** (what earning or buying unlocks): chassis, 3-perk Origin Perk pool, story Expedition, Saloon and Beacon eligibility, and `2–3` base palettes.
5. **Price:** the direct Origin purchase is priced well below the `Full Frontier` unlock (exact price in `#113`). An Origin requires the `Full Frontier` unlock, since its story Expedition lives in post-unlock content.

## 7. Paid Season Track Rules

- Cosmetics only: palettes, accessories, UI/Saloon themes. **Never** Beacons, Origins, `Scrap`/`Intel`, or anything with gameplay effect.
- Every paid-track item **returns later** in the direct store or a future track. Prestige items never appear on any track.
- A late buyer can still complete the whole track before the season ends; season length and XP pacing are set in `#114` to make that true for casual players.

## 8. Bundles

- Bundles contain only items also sold individually, and show the individual total next to the bundle price.
- **Owned-items discount:** the bundle price drops by the value of parts already owned (no paying twice).
- No gameplay items and no randomized or "mystery" bundles (`#108` §3.2).

## 9. Data & Entitlements Sketch (for handoff)

- Each cosmetic and Origin is a **catalog entry** in Nakama storage `config/catalog` (public read): `id`, `kind` (`palette` / `accessory` / `ui_theme` / `origin`), `tier` (`earnable` / `paid` / `prestige`), `socket?`, `origin_exclusive?`, store product IDs per platform, and how to earn it.
- Ownership is a per-account **entitlement record** (from [0112](0112-nakama-cross-platform-iap-entitlements-wallet.md) §5), with `source` = `purchase` / `earned` / `season_free` / `season_paid` / `prestige`. Survivor marks also store `drifter_id`.
- **Loadouts** are stored on the Drifter record. The server rejects equipping an item the account doesn't own, or one that doesn't fit the Drifter's Origin or socket.
- Bundle pricing (owned-items discount) is computed server-side. Platform stores need pre-made price tiers or web-only dynamic pricing; confirm feasibility in `#113`.

## 10. Downstream Impact

| Ticket / Map | Effect |
| :--- | :--- |
| `#15` (Map `#11`) | **Must** lock a shared semantic palette region grammar and a standard socket list across all Origins. |
| `#113` Pricing | Price the Origin direct purchase (well below the unlock), cosmetic packs and the paid season track; check whether owned-items bundle discounts work on Apple/Google price tiers. |
| `#114` Live-ops | Seasons are the launch vehicle for new Origins (free track); season length lets late paid-track buyers finish; prestige thresholds and the earnable-set size live in server config. |
| `#115` Storefront prototype | Pack pages with "fits your Origins", owned-items bundle pricing, cosmetic try-on, "inspect look" tooltip, prestige "not for sale" labels. |
| Map `#26` (`#27`) | Shared Squad snapshots include loadouts; the borrow view shows the inspect tooltip only. |
