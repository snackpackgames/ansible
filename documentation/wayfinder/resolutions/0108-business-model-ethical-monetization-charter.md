# Resolution: [Grilling] Core business model & ethical-monetization charter (F2P / premium / hybrid, ads, red lines) (#108)

- **Parent Map:** [Map: Monetization, Live-Ops & Cross-Platform Commerce Strategy](https://github.com/snackpackgames/ansible/issues/107) (`#107`)
- **Ticket:** [[Grilling] Core business model & ethical-monetization charter (F2P / premium / hybrid, ads, red lines)](https://github.com/snackpackgames/ansible/issues/108) (`#108`)
- **Resolved:** 2026-12-14
- **Inputs:** [0109 store policy & compliance research](0109-store-policy-regulatory-compliance-monetization.md), [0112 Nakama IAP / entitlements / wallet research](0112-nakama-cross-platform-iap-entitlements-wallet.md)

---

## Executive Summary

| Area | Locked Decision |
| :--- | :--- |
| **Business model** | **Free start + one-time `Full Frontier` unlock**, identical on Web, iOS, Android and Desktop. Optional direct-purchase **cosmetics** and **Origins** after that. |
| **Free gate** | **Story gate:** the first Star Map sector/Act is free (Outpost basics, 3 starter Origins, several Expeditions). The unlock opens the rest of the map, the `Indemnitor` unlock path, and the full Outpost tiers. One price tier everywhere; buy once on any store, honored on every platform. |
| **Drifter Beacons** | **Earn-only.** Real money never buys, refreshes or re-rolls a Beacon or a Drifter. |
| **What money may touch** | **Allowed:** the `Full Frontier` unlock, cosmetics (`CharacterPalette`, `BoneAttachment3D` accessories, UI/Saloon themes), post-launch Origins (direct buy, always also earnable), and an optional **paid cosmetic season track**. **Denied:** power, stats, Bounty Grades/promotion, Scar cures, revives, Expedition/battle outcomes, time skips, cap bypasses, extra arrival or Expedition slots, randomized paid items. |
| **Currency** | **No premium currency.** Everything has a direct real-money price per store. In-game currencies (`Scrap`, `Intel`, earned Beacons) are earn-only and never sold. |
| **Ads** | **Rewarded, opt-in only**, on mobile and web. Small soft perks, capped per UTC day. Never for minors or unknown ages. No interstitials. |
| **Season track** | Free track for everyone. An **optional paid track of cosmetics only**; its items return in later seasons. |
| **Success metric** | **Retention + conversion:** free-to-unlock conversion rate and D30/D90 retention of unlock owners. Spend per user (ARPPU/LTV) is explicitly **not** a target. |

---

## 1. Business Model

**Chosen: hybrid premium, "free start + one-time unlock".**

- **Free:** first Star Map sector/Act. Includes the Outpost core loop, Saloon arrivals (the `#12` 24h cap and emergency Greenhorns apply unchanged), the three starter Origins (`Cyber-Drifter`, `Signal Mystic`, `Model Y33-H4W`), Shared Squad borrowing, and several Expeditions. It is long enough (target: several hours) to judge the game, including permadeath stakes.
- **`Full Frontier` unlock (one-time, non-consumable):** the rest of the Star Map, the `Indemnitor` unlock path, and the full Outpost/research tiers. There are no further paywalls on core progression after this.
- **Same product everywhere.** Web/HTML5, iOS, Android and Desktop share the gate, the content and the price tier (store-local price points). The unlock is a platform-agnostic Nakama **entitlement**: bought on any store, honored on every platform once the account is linked (per [0112 §5](0112-nakama-cross-platform-iap-entitlements-wallet.md)). Per [0109](0109-store-policy-regulatory-compliance-monetization.md) Apple 3.1.3(b), the unlock is also sold as an iOS in-app purchase.
- **Why:** predictable revenue without monetizing randomness or progression; keeps the Shared Squad player base whole across platforms; and avoids the loot-box rating, region-blocking and minor-ban burden found in #109.

**Rejected:** F2P + IAP (pressure to monetize recruitment); buy-to-play everywhere (weak fit for web/mobile discovery); per-platform split (pricing-parity and entitlement complexity); web demo with paid stores (fragments the player base).

## 2. What Real Money May Touch (allow / deny list)

| Category | Verdict | Notes |
| :--- | :---: | :--- |
| `Full Frontier` unlock | ✅ | One-time, non-consumable entitlement. |
| Cosmetics (palettes, accessories, UI/Saloon themes) | ✅ | No gameplay effect. Catalog policy in `#111`. |
| Post-launch Origins | ✅ | **Buy or earn.** Every Origin is earnable in play (story Expedition or milestone, like `Indemnitor`); buying only skips the wait. No Origin is paid-exclusive. |
| Paid cosmetic season track | ✅ | Cosmetics only; items return in later seasons. Cadence in `#114`. |
| Drifter Beacons, summons, Saloon refresh/re-roll | ❌ | Earn-only (an ad may grant one free-pool re-roll, see §4). Economy in `#110`. |
| Drifters, Bounty Grades, promotion materials | ❌ | Keeps the `#12` promotion-parity promise. |
| Stats, gear power, Expedition/battle outcomes | ❌ | |
| Scar cures, revives, permadeath protection | ❌ | Red line, see §3. |
| Time skips, Outpost speed-ups, extra arrival/Expedition slots, cap bypasses | ❌ | Avoids pay-to-progress (the proposed EU DFA target for minors, per #109). |
| Premium currency, `Scrap`/`Intel` for money | ❌ | Direct prices only (see §5). |

## 3. Player-Protection Charter (binding red lines)

1. **No pay-to-skip-permadeath.** Money can never prevent, reverse or soften a Scar or a permadeath, or change an Expedition or battle outcome.
2. **No paid randomness.** No real-money purchase yields a randomized result. (Corollary: no "Includes Random Items" purchase label; no Belgium or minor loot-box blocking needed for paid items.)
3. **No fake scarcity or FOMO.** No countdown-pressure offers. Limited event and season cosmetics **return later**. Prices are always shown in real money.
4. **Spend visibility & limits.** A monthly spend readout in the store, optional self-set spending limits, and a parental gate with lower default limits for under-18s.
5. **Refund-friendly.** Platform refunds are honored without penalty (no bans for refunds). Only the refunded item is revoked; nothing else is clawed back, and **never a Drifter**.
6. **No data-for-rewards with minors.** Ad SDKs are disabled for minors and unknown ages (see §4).
7. **Transparency even where not required.** Earned Beacon odds are published in-game anyway (recommended in #109; detail in `#110`/`#115`).
8. **Non-transferable.** No player trading of Drifters, cosmetics or entitlements (consistent with `#26`).

## 4. Advertising

- **Rewarded opt-in only**, on **mobile and web**; none on Desktop/Steam. No interstitials or banners.
- **What an ad may grant:** small soft perks, **capped per UTC day** (starting value 3; tuned in `#114`): a minor amount of `Scrap`/`Intel`, or **one re-roll of the free Saloon arrival pool**.
- **What an ad may never grant:** Beacons or Beacon fragments, Drifters, revives, Scar cures, unlock content or cosmetics.
- **Minors:** ad SDKs are **off** for under-18s and unknown ages (age gate at account creation). Those players simply don't see the option.
- **Unlock owners:** ads stay available but optional. Buying the unlock does not grant the ad perks automatically (avoids making ads a soft pressure to pay).
- **Server authority:** ad rewards are granted by Nakama after server-side reward verification (SSV callback from the ad network) and counted against the UTC daily cap, never trusted from the client.

## 5. Currency

- **No premium currency.** The unlock, Origins, cosmetics and the paid season track each have a direct store price.
- Earned resources (`Scrap`, `Intel`, earned Beacons) are never sold and cannot be bought indirectly.
- **Consequence:** the paid-vs-earned wallet split, refund debt, pack-size and EU CPC currency-display concerns from #109/#112 **mostly fall away**. Monetization on Nakama becomes **entitlements + receipt ledger + refund revocation**. The Nakama Wallet carries earned resources only.

## 6. Success Metric

- **North star:** free-to-unlock **conversion rate** and **D30/D90 retention of unlock owners**.
- **Secondary:** cosmetic/Origin/season-track revenue.
- **Explicit non-goals:** ARPPU, whale LTV, spend depth. Live-ops (`#114`) and pricing are tuned for retention and conversion, never for extracting high spenders.

---

## 7. What This Means for Downstream Tickets

| Ticket | Constraint from this charter |
| :--- | :--- |
| `#110` Drifter Beacon economy | Beacons are **earn-only**. Scope narrows to earn rates, free-player pacing, odds/pity (published voluntarily), caps, and the ad-granted free-pool re-roll. The "paid Drifter dies to permadeath" problem is removed. |
| `#111` Cosmetics & Origins | Cosmetics and Origins are direct-purchase. Every Origin is also earnable. Decide the earn-only prestige items, account-wide vs. per-Drifter ownership, and the paid season-track item rules. |
| `#112` (resolved) Nakama IAP | Still upgrade Nakama to 3.42+. Product types are **non-consumable** (unlock, Origins, cosmetics) plus the season track; **no consumables**. The paid/earned wallet and refund-debt design is **not needed**; refunds revoke one entitlement. Add ad-network SSV reward verification. |
| `#113` Currency & wallet | **Largely settled: no premium currency.** Remaining scope: store price ladder for the unlock and the catalog, regional pricing, spend readout and self-set limits, and the under-18 defaults. Consider re-scoping it to "Pricing, spend-health & entitlement UX". |
| `#114` Live-ops | Seasons with a free track plus an optional **paid cosmetic-only track**; items return later. Rewarded-ad daily cap on the UTC rollover. Tune for retention and conversion, never ARPPU. |
| `#115` Storefront prototype | Show the unlock offer at the story gate, direct real-money prices, the season track, spend readout and limits, and the opt-in ad button (hidden for minors). The earned-Beacon odds/pity view remains. No currency-pack screen. |
| Age rating (from #109) | No paid random items, so **no PEGI 16 / AU M loot-box uplift** and no "Includes Random Items" label expected. "In-Game Purchases" labels and ad/privacy disclosures still apply. Confirm with counsel and in the IARC questionnaire. |

## 8. Open Follow-ups (not blocking)

- The exact story-gate boundary and the unlock price point (with the `#16`/`#17` Expedition structure, and `#113`).
- Whether the ad-granted free-pool re-roll counts as monetizing recruitment in spirit. Revisit in `#110` if it feels coercive in playtests.
- An age-gate approach that satisfies COPPA, GDPR-K and the UK Children's Code without collecting more data than needed.
