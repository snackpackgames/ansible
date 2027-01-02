# Resolution: [Grilling] Pricing, spend-health & entitlement UX (#113)

- **Parent Map:** [Map: Monetization, Live-Ops & Cross-Platform Commerce Strategy](https://github.com/snackpackgames/ansible/issues/107) (`#107`)
- **Ticket:** [[Grilling] Pricing, spend-health & entitlement UX](https://github.com/snackpackgames/ansible/issues/113) (`#113`). Original title: *Currency & wallet model: premium vs. soft currency, paid/earned segregation, price ladder & spend health*. Retitled because [0108](0108-business-model-ethical-monetization-charter.md) §5 already ruled out a premium currency.
- **Resolved:** 2026-12-14
- **Constraints inherited:** [0108 charter](0108-business-model-ethical-monetization-charter.md) (no premium currency, direct real-money prices only, no FOMO, spend visibility and limits, refund-friendly), [0110](0110-drifter-beacon-economy.md) (Beacons are earn-only), [0111](0111-cosmetics-catalog-origin-packs.md) (honest bundles with an owned-items discount, paid season track is cosmetics only), [0109](0109-store-policy-regulatory-compliance-monetization.md) (EU CPC real-price principles, Apple 3.1.x, minors' parental gates), [0112](0112-nakama-cross-platform-iap-entitlements-wallet.md) (receipt ledger, entitlement record, Nakama 3.42+).

---

## Executive Summary

| Area | Locked Decision |
| :--- | :--- |
| **Currency** | **None to sell.** Every product has a direct store price. The Nakama Wallet holds earned resources only (`Scrap`, `Intel`, `beacon`, `beacon_tuned`). The paid-vs-earned wallet split and `*_debt` keys from `0112` §4.2–4.3 are **not built**. |
| **Price anchor** | `Full Frontier` unlock **US $14.99**. |
| **Price ladder** | Post-launch Origin **$4.99**, cosmetic packs **$1.99–$4.99**, paid season track **$4.99**, curated bundles **$6.99–$9.99**. |
| **Bundle owned-items discount** | **Pre-made "complete the set" SKUs:** each bundle has a few tier-priced variants (full, minus 1 part, minus 2 parts). The server picks the variant that matches what the player owns. Same on every store. |
| **Regional pricing** | **Store regional tiers** (Apple/Google/Steam auto-equalization). Web (Stripe merchant of record) **matches** the player's local mobile-store price. No platform is the cheap one. |
| **Sales** | **Platform seasonal sales and launch-week pricing only**, with a plain "Sale" label. No in-game countdowns, no first-purchase bonus, no personalized offers, no pop-up offers. |
| **Spend readout** | Monthly spend (UTC calendar month, all platforms) in the store, computed from the Nakama receipt ledger. |
| **Self-set limits** | **Server-side soft block on every platform:** at the limit, Nakama turns off purchase buttons **before** any store sheet opens. Lowering a limit is immediate; raising one takes effect after **24h**. |
| **Minors & unknown ages** | Every purchase is behind a **parental gate**. Default monthly limit **$20** (the parent can change it). No web link-out offers on iOS. Adults have no default limit but can set one. |
| **Cross-platform** | One platform-agnostic entitlement record (`0112` §5). Bought anywhere, owned everywhere once the account is linked. No per-platform balances exist. |

---

## 1. No Currency: What the Wallet Holds

- `#108` §5 removes premium currency. Questions 1, 2 and 4 of the original ticket (premium vs. soft, no-conversion red lines, cross-platform balances) are answered by that:
  - Real money buys **entitlements** only (unlock, Origins, cosmetics, season-track pass). Each is a non-consumable record in `ansible_entitlements/<user_id>`, rebuilt from the `ansible_iap_receipts` ledger (`0112` §5, §7).
  - `Scrap`, `Intel`, `beacon` and `beacon_tuned` are earn-only Wallet keys. No purchase, bundle or refund ever touches them.
  - **Refunds** revoke the single refunded entitlement (`0108` §3.5). Because nothing consumable is sold, there is never negative balance or debt to recover.
- Apple 3.1.1 "currency may not expire" (`0109` #8) does not apply; restore purchases must still exist (it is the entitlement sync).

## 2. Price Ladder (US anchor; store-local tiers elsewhere)

| Product | Type | US price | Notes |
| :--- | :--- | :---: | :--- |
| `Full Frontier` unlock | Non-consumable | **$14.99** | One price tier on every store (`#108` §1). |
| Post-launch Origin | Non-consumable | **$4.99** | Always also earnable (story Expedition, `#111`). About a third of the unlock. |
| Cosmetic pack (palettes / accessories / Saloon themes) | Non-consumable | **$1.99–$4.99** | Price by item count; one paid pack never costs more than an Origin. |
| Paid season track | Non-consumable per season | **$4.99** | Cosmetics only; items return later (`#111` §7). |
| Curated bundle | Non-consumable | **$6.99–$9.99** | Contents also sold separately; the individual total is shown next to it (`#111` §8). |

- All prices are **tuning values in Nakama config** (`config/store_catalog`, public read) mapped to store product IDs. The client shows the localized price returned by the store SDK (StoreKit / Play Billing / Steam / Stripe), never a hard-coded number.
- No "leftover currency" issue can arise, because there are no currency packs.

## 3. Bundle Owned-Items Discount via "Complete the Set" SKUs

- Each bundle `B` with parts `p1…pn` is registered on every store as a small family of SKUs: `B.full`, `B.minus1`, `B.minus2` (more only for large bundles). Each variant sits on the store tier closest **at or below** the sum of the remaining parts' individual prices, minus the bundle saving.
- The server RPC `store_quote_bundle { bundle_id }` reads the player's entitlements, counts owned parts and returns the SKU to sell. If the player owns all but one part, the bundle is hidden and the single remaining item is offered at its individual price instead.
- The grant always gives **only the missing parts** (owned parts are skipped; nothing is granted twice).
- The UI shows: bundle contents, which parts are already owned, the individual total of the missing parts, and the bundle price. This matches `#111` §8 on every store, at the cost of a slightly larger SKU list.

## 4. Regional Pricing & Cross-Platform Parity

- Apple, Google and Steam: use each store's **regional price tiers** (auto-equalized from the US tier, purchasing-power aware on Steam and Google). Manual overrides only where a region's auto price is clearly out of line.
- Web (Stripe merchant of record, `0109` §3): Stripe prices are set per currency to **match** the matching mobile-store regional tier for that country. Web is not discounted, so no platform needs to steer players to another (avoids `0109` anti-steering issues).
- The same entitlement is owned everywhere, so buying on the cheapest store gains nothing beyond normal regional pricing.

## 5. Sales & Offers (anti-FOMO rules)

Allowed:
- Participation in **platform seasonal sales** (Steam, App Store / Play promotions) and a **launch-week price**.
- A plain **"Sale"** label and the regular price shown struck through.

Not allowed (`#108` §3.3):
- In-game countdown timers, "ends soon" pop-ups, or offers that appear on login or after a loss / permadeath.
- First-purchase bonuses, starter packs, or "just for you" personalized prices.
- Offers targeted by spend history.

Sale prices are set in the store consoles (and Stripe) and also recorded in `config/store_catalog` so the store page and the spend readout stay accurate.

## 6. Spend Health

### 6.1 Monthly spend readout
- Shown on the store page: "This month: $X.XX" (UTC calendar month, all platforms combined) plus a link to the full purchase history.
- Computed on Nakama from validated receipts in `ansible_iap_receipts` (gross store price in the player's currency; refunds subtract).

### 6.2 Self-set monthly limit
- Optional for adults, set in Settings → Spending.
- Stored at `spend/limits` (owner read, server write): `{ monthly_limit_minor_units, currency, pending_raise_at? }`.
- **Enforcement (soft block):** every purchase begins with the RPC `store_begin_purchase { sku }`. It checks the limit, the parental gate state and entitlement ownership, then returns a purchase token (Apple `appAccountToken`, Google `obfuscatedAccountId`, Stripe `client_reference_id`, per `0112`). The client opens the store sheet only after an OK. Store purchases made outside the game (e.g. a Steam web storefront) cannot be blocked; they still count toward the readout.
- Lowering a limit is immediate. **Raising** or removing one is applied **24h** later (`pending_raise_at`), and the player can cancel during that time.

### 6.3 Minors and unknown ages
- The age band comes from the account age gate (`#108` §4) and, where available, platform age signals (Apple / Google age APIs, Texas SB 2420; `0109` §2.2).
- **Under-18 and unknown:** every purchase requires the parental gate (platform Ask-to-Buy / Family Link where available, otherwise an in-game parental challenge before `store_begin_purchase` succeeds). Default monthly limit **$20** (local equivalent); the parent can change it behind the same gate.
- **iOS minors:** no link-out or alternative-payment offers at all (`0109` §3: parental gate required, under-13 none).
- Ads remain off for these players (`#108` §4).

## 7. Server Authority & Data Sketch (for handoff)

| Item | Storage / RPC |
| :--- | :--- |
| Catalog & prices (SKU families, bundle parts, sale flags) | `config/store_catalog` (public read) |
| Entitlements | `ansible_entitlements/<user_id>` (`0112` §5) |
| Receipt ledger | `ansible_iap_receipts` (create-only, `0112` §7) |
| Spend limit | `spend/limits` (owner read, server write) |
| Month spend cache | `spend/month/<YYYY-MM>` (server write; rebuildable from receipts) |
| RPCs | `store_catalog_get`, `store_quote_bundle`, `store_begin_purchase`, `spend_limit_set`, `spend_summary_get` |

- All checks run on Nakama (`#4`). `store_begin_purchase` is idempotent per request id and refuses SKUs the player already owns.

## 8. Domain Terms for Handoff (GLOSSARY)

- **Full Frontier:** the one-time unlock for everything after the first Star Map sector (from `#108`).
- **Complete-the-Set SKU:** a tier-priced bundle variant matching the parts a player does not yet own.
- **Spend Limit:** a player- or parent-set monthly cap enforced by Nakama before any store sheet opens.
- **Parental Gate:** the check required before any purchase by an under-18 or unknown-age account.

## 9. Downstream Impact

| Ticket | Effect |
| :--- | :--- |
| `#115` Storefront prototype | **Now unblocked.** Store page with localized direct prices, "This month: $X" readout, Spending settings (limit, 24h raise delay), bundle page showing owned parts and the matching Complete-the-Set price, purchase confirmation naming the platform store, parental-gate step for minors, plain "Sale" label. No currency screens. |
| `#114` Live-ops | Season track price $4.99; seasonal sales follow platform events only; no countdown offers in event comms. |
| `#112` handoff | Skip paid wallet keys and `*_debt`; add `store_begin_purchase` pre-check and the spend-limit storage. |
| Map `#107` handoff | Pricing ADR + catalog / spend-health plan; SKU-family naming convention per store. |

## 10. Open Follow-ups (not blocking)

- Final regional overrides after soft-launch data.
- Exact parental-challenge mechanism on web/desktop where no platform family controls exist (privacy-light, per `0109` §2.2).
- Whether Steam's own wallet/web store purchases can be pre-checked (likely not; readout only).
