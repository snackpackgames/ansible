# Resolution: [Research] Nakama cross-platform IAP validation, entitlement sync, wallet ledger & refund revocation (#112)

- **Parent Map:** [Map: Monetization, Live-Ops & Cross-Platform Commerce Strategy](https://github.com/snackpackgames/ansible/issues/107) (`#107`)
- **Ticket:** [[Research] Nakama cross-platform IAP validation, entitlement sync, wallet ledger & refund revocation](https://github.com/snackpackgames/ansible/issues/112) (`#112`)
- **Resolved:** 2026-12-12
- **Formal blocker still open:** [[Grilling] Core business model & ethical-monetization charter](https://github.com/snackpackgames/ansible/issues/108) (`#108`). The business model and launch platforms are not chosen yet, so this document covers **every candidate platform** (Web/HTML5, iOS, Android, Desktop incl. Steam and itch.io) and offers options instead of assuming a model. Nothing here decides what real money may buy. That belongs to `#108`, `#110` (Beacons), `#111` (cosmetics) and `#113` (currency).

---

## Executive Summary

| Area | Finding | Consequence for Ansible |
|---|---|---|
| **Pinned stack** | Live repo pins Nakama **`3.26.0`** (`server/Dockerfile:9,17`), `nakama-common v1.36.0`, `go 1.24` (`server/go.mod:3,6`). Latest is Nakama **`3.42.0`** (2026-11-03) with `nakama-common v1.49.0`, Go 1.27.3 ([CHANGELOG](https://github.com/heroiclabs/nakama/blob/master/CHANGELOG.md), [`v3.42.0/go.mod`](https://raw.githubusercontent.com/heroiclabs/nakama/v3.42.0/go.mod)). | **Upgrade before any IAP work.** On 3.26, Apple validation only uses the deprecated `verifyReceipt` endpoint (read in source: `iap/iap.go:39-40` @ v3.26.0). It cannot validate StoreKit 2 JWS transactions, has no Google one-time-refund RTDN handling and no custom IAP providers. |
| **Apple (iOS)** | Since 3.37.0, `PurchaseValidateApple` accepts a **StoreKit 2 JWS** (`Transaction.jwsRepresentation`) and checks its x5c chain and ECDSA signature against the Apple root. The legacy receipt path remains as a fallback. App Store Server Notifications v2 are received at `/v2/console/apple/notifications/<id>` on the **console port**. | Use JWS plus Server Notifications v2. **Gap:** Nakama does not check `bundleId` and has no Apple bundle config (read in source: `server/config.go:1426-1429`, `server/core_purchase.go:47-130` @ v3.42.0). Our RPC must decode the verified payload and check `bundleId`, `appAccountToken == user_id` and `environment` itself. |
| **Google (Android)** | `PurchaseValidateGoogle` calls the Android Publisher API. RTDN handling (Pub/Sub push) covers subscriptions and, since 3.35/3.42, `voidedPurchaseNotification` for one-time products. It maps users through `obfuscatedExternalAccountId`. Nakama never **acknowledges or consumes** purchases. | The client must call `set_obfuscated_account_id(<nakama user_id>)` before purchase, and consume or acknowledge only after the server grant succeeds. Google refunds any purchase that is not acknowledged within 3 days. |
| **Refund hooks** | `RegisterPurchaseNotificationApple/Google` and the provider-agnostic `RegisterIAPPurchaseNotification` (v1.49) fire on refunds. If an **Apple** hook returns an error, Nakama still answers **HTTP 200**, so Apple does not retry (read in source: `server/core_subscription.go:1404-1407` @ v3.42.0). A Google one-time-refund hook error returns 500, which causes a retry (`:1868-1871`). | The refund hook must first write a durable `ansible_iap_refund_queue` row (idempotent, keyed by transaction ID), then try the clawback. A reconciler retries anything left in the queue. Never rely on the store re-sending. |
| **Web & Desktop** | 3.42 adds **`RegisterIAPProvider`** (custom Go providers with their own `ValidatePurchase` / `HandleNotification`) that persist into Nakama's own `purchase` table. Stripe, Steam (`ISteamMicroTxn`) and itch.io (`download_keys`) can all be wrapped this way. | Stripe Checkout (`ui_mode: embedded_page` overlay, or hosted redirect) with webhook signature verification and an `event.id` dedupe. Steam: `InitTxn` → overlay auth → `FinalizeTxn` → daily `GetReport` reconciliation. itch.io suits only one-off premium unlocks, not consumables. |
| **Godot plugins** | Android: official **`godot-sdk-integrations/godot-google-play-billing` 3.3.0** bundles `billing-ktx:9.1.0` (Godot 4.2+). iOS: no first-party StoreKit 2 plugin. The candidates are **`hyochan/godot-iap` 1.2.x** (OpenIAP; StoreKit 2 + Play Billing 8.x, Godot 4.3+), `migueldeicaza/GodotApplePlugins` (StoreKit 2, iOS 17+) and small community plugins. | Use the official Billing plugin on Android. On iOS, choose between `godot-iap` and GodotApplePlugins in a `#115` spike. Both are partly unverified (see §3). The vendored `nakama-godot` already has `validate_purchase_*`, `link_apple/google/steam`, but no generic custom-provider validation. |
| **Wallet** | Nakama Wallet is a per-user `map[string]int64` JSON column. Updates take a row lock, **reject negative results** (`WalletNegativeError`) and can write a `wallet_ledger` row with metadata. `MultiUpdate` makes storage writes and wallet updates **one Postgres transaction**. | Use one `MultiUpdate` per grant: a create-only receipt marker (`Version: "*"`), the entitlement record, the wallet delta and the ledger metadata. Keep **paid and earned balances under separate wallet keys**. Track clawback debt in a separate non-negative `*_debt` key, because the wallet cannot go negative. |
| **Entitlements & identity** | Nakama does **not** merge accounts. Linking an identity that already belongs to another account fails. Apple `appAccountToken` and Google `obfuscatedAccountId` can carry the Nakama `user_id`. Stripe uses `client_reference_id`. | One server-owned `ansible_entitlements/<user_id>` record, rebuilt from the `ansible_iap_receipts` ledger. Prompt players to link before their first purchase. A support-only "transfer purchases" RPC handles orphaned device accounts (Safari ITP wipes, `0003`). |
| **Ops** | Apple Sandbox and test notifications, Google license testers and RTDN test messages, Stripe test mode and `stripe listen`, Steam `ISteamMicroTxnSandbox`. Built-in store webhooks land on console port `7351`, which docker-compose already publishes (`docker-compose.yml:35`). | Add a `dev` `IAPProvider` behind an environment flag for hermetic local and CI tests. For production, publish only the `/v2/console/*/notifications/*` paths through the reverse proxy. Record a seed, pity state and result for every paid roll so odds can be audited. |

---

## 0. Repo Grounding (what exists today)

| Concern | Live state | Note |
|---|---|---|
| Nakama + plugin builder | `heroiclabs/nakama-pluginbuilder:3.26.0` and `heroiclabs/nakama:3.26.0` (`server/Dockerfile:9,17`). `go mod tidy` runs inside the build (`server/Dockerfile:15`). | The Go plugin must be built with the exact matching pluginbuilder tag. An upgrade moves `go.mod` to `go 1.27.x` and `nakama-common v1.49.0`. That requirement was already noted in [0002 §1](0002-nakama-go-rust-wasm-abi.md). |
| Runtime module | `InitModule` registers four RPCs (`server/main.go:36-47`). Every state object is written with `PermissionWrite: 0` (`server/main.go:78-85`). The daily cap uses a UTC `dayKey` (`server/main.go:181`). | There are no wallet, purchase, hook or HTTP-handler registrations yet. [0002](0002-nakama-go-rust-wasm-abi.md) flagged that `StorageWrite` errors are ignored (`server/main.go:133,220`). IAP code must **never** copy that pattern. |
| Sim core bridge | 5 exports (`wasm_battle_new/step`, `wasm_shared_squad_reward`, alloc/dealloc), JSON ABI (`server/wasm_bridge.go:94-123`). Seeds are already string-safe (`sim-core/src/lib.rs:358-366`). | A future `wasm_beacon_roll` export fits this ABI. Seeds must stay strings, per [0002 §2.3](0002-nakama-go-rust-wasm-abi.md). |
| Client adapter | `NakamaClientAdapter` handles device auth, session restore and `link_email` (`client/scripts/net/nakama_client_adapter.gd:312-332`), and all RPCs go through a transport seam (`:536-541`). | No Apple/Google/Steam linking is wired yet. The vendored SDK already has `link_apple_async` / `link_google_async` / `link_steam_async` (`client/addons/com.heroiclabs.nakama/client/NakamaClient.gd:482,565,574`) and `validate_purchase_apple/google/huawei_async`, `validate_subscription_*` (`:969,979,990,1002,1014`). |
| Export presets | Only a `Web` preset exists (`client/export_presets.cfg:1-4`). | There is no iOS, Android or desktop preset yet. Store plugins are added together with those presets. |
| Authority boundary | [0004 §2](0004-authoritative-vs-optimistic-boundaries.md): "Scrap/currency wallets" and Drifter recruitment rolls are strictly server-side. [0004 §5](0004-authoritative-vs-optimistic-boundaries.md): every mutating RPC carries a `request_id` UUID v4 and is replay-cached. | Every IAP RPC below follows the same `request_id` contract. Currency deltas are never shown optimistically (0004 §7). |
| Identity | [0003 §2](0003-godot4-webgl2-nakama-websocket-auth.md): device UUID auth first, then prompt for email/social linking because of Safari's 7-day ITP storage wipe. | Purchases make linking much more important. A device-only Web buyer can lose a paid balance. See §5. |

**Design target:** Nakama **`3.42.0` / `nakama-common v1.49.0`**, or the newest 3.4x at implementation time. The `[Unreleased]` section of the changelog already includes "Support multiple subscriptions in the IAP provider subscription validation reply". Everything marked "@ v3.26.0" below describes the current pin and why it is not enough.

---

## 1. Nakama Built-ins: Validation, Storage, Notifications

### 1.1 Validation APIs (server-side Go, `runtime.NakamaModule`)

| Function (v1.49.0) | Since | Input | Notes |
|---|---|---|---|
| `PurchaseValidateApple(ctx, userID, receipt, persist, passwordOverride...)` | old | Base64 app receipt **or** StoreKit 2 JWS | JWS path added in 3.37.0 ("Support Apple JWS receipts") and fixed in 3.39/3.40 ([CHANGELOG](https://github.com/heroiclabs/nakama/blob/master/CHANGELOG.md)). If the receipt is not a 3-segment JWS, Nakama falls back to `verifyReceipt` (`server/core_purchase.go:48-52` @ v3.42.0). The JWS path rejects subscription transactions (`:68-71`). |
| `PurchaseValidateGoogle(ctx, userID, receipt, persist, overrides...)` | old | JSON `{packageName, productId, purchaseToken}`, with or without a Unity `{"json":...}` wrapper (`iap/iap.go` `decodeReceiptGoogle`) | Calls `androidpublisher/v3/.../purchases/products/{id}/tokens/{token}`. It rejects pending or cancelled purchases. It does not acknowledge or consume. |
| `PurchaseValidateHuawei`, `PurchaseValidateFacebookInstant`, `PurchaseValidateSamsung` (3.40) | — | — | Not relevant unless `#108` chooses those stores. |
| `PurchaseValidate(ctx, provider, userID, payload map[string]any, persist, overrides...)` | **3.42.0** | Free-form payload | Dispatches to a provider registered with `initializer.RegisterIAPProvider(IAPProvider)`. The interface has `Name()`, `NotificationEndpointId()`, `Code()`, `ValidatePurchase`, `ValidateSubscription`, `HandleNotification(body, headers, query)` (`runtime/runtime.go:1176-1222` @ nakama-common v1.49.0). |
| `SubscriptionValidateApple/Google`, `SubscriptionValidate(provider,...)`, `SubscriptionsList`, `SubscriptionGetByProductId` | old / 3.42 | — | Only matters if `#108` adds a supporter tier (listed under "Not yet specified" on `#107`). Google uses the Subscriptions v2 API since 3.32.0. |
| `PurchasesList(userID, limit, cursor)`, `PurchaseGetByTransactionId(txID)` | old | — | Nakama's own `purchase` table. Useful for support and reconciliation. |

**What `persist=true` stores:** a row in Nakama's `purchase` table, unique on `transaction_id`. `ON CONFLICT (transaction_id)` updates only `refund_time`/`update_time` and **keeps the original `user_id`** (`server/core_purchase.go:1039-1065` @ v3.42.0). The response marks re-submissions with `SeenBefore=true`. The JWS path, however, sets `UserId` to the **caller's** ID, not the stored owner's (`:115-121`). Since 2023, Nakama no longer returns an error when user IDs mismatch (CHANGELOG: "If In-App Purchase validation contain mismatching user IDs, do not return an error"). **So `SeenBefore` alone is not an ownership check.** Ansible keeps its own receipt ledger (§7.2) with a create-only write per `(store, transaction_id)` and the original owner recorded.

**Gaps our wrapper must close (read in v3.42.0 source; not exercised against a live server):**
1. **Apple `bundleId` / `appAccountToken` are not checked** on the JWS path (`server/core_purchase.go:47-130`; `IAPAppleConfig` holds only `shared_password` and `notifications_endpoint_id`, `server/config.go:1426-1429`). Any validly Apple-signed transaction JWS from *any* app would pass. After `PurchaseValidateApple` succeeds, decode segment 2 of the JWS and require `bundleId == ANSIBLE_IOS_BUNDLE_ID`, `appAccountToken == userID` (when set), `environment` matching the server's mode, and `type` in {`Consumable`, `Non-Consumable`}.
2. **`ProviderResponse` is blank for JWS** (`:127`), so keep the raw JWS in our own ledger for audit.
3. `RefundTime` is returned as `timestamppb.New(time.Unix(0,0))` when there is no refund. Test `RefundTime.GetSeconds() > 0`, not `!= nil`.

### 1.2 Notification webhooks (refunds & revocation)

| Store | Endpoint (built-in) | What Nakama does (v3.42.0) | Our hook |
|---|---|---|---|
| **Apple ASSN v2** | `/v2/console/apple/notifications/<iap.apple.notifications_endpoint_id>` (plus the legacy `/subscriptions/` alias), **console port** (`server/console.go:224-231`) | Verifies the `signedPayload` JWS (`server/core_subscription.go:1419`), upserts the purchase or subscription and invokes the hook for `REFUND` (`:1264`) and for subscription state changes. It maps the user through `appAccountToken`, falling back to a prior validated transaction. | `RegisterPurchaseNotificationApple(fn(ctx,…, notificationType, *api.ValidatedPurchase, *AppleNotificationData))` **or** the generic `RegisterIAPPurchaseNotification(provider, type, purchase, payload)`. |
| **Google RTDN** | `/v2/console/google/notifications/<iap.google.notifications_endpoint_id>`, console port (`server/console.go:234-241`) | Decodes the Pub/Sub push, **re-fetches** state from the Publisher API (so a forged push cannot invent a refund), and handles `subscriptionNotification` plus `voidedPurchaseNotification` for one-time products (`server/core_subscription.go:1658-1871`). Pub/Sub OIDC push auth is **not** checked; the endpoint ID acts as a shared secret. `refund_check_period_min` polling is now marked `[DEPRECATED]` (`server/config.go:1445`). | `RegisterPurchaseNotificationGoogle(fn(…, type, purchase, *PurchaseV2GoogleResponse))` or the generic hook. |
| **Custom provider** (Stripe/Steam/itch/dev) | `/v2/console/<provider>/notifications/<id>`, console port (CHANGELOG 3.42.0; `server/console.go:249`) | Calls `IAPProvider.HandleNotification(body, headers, query)`, which must authenticate the request (e.g. check the Stripe signature), and stores the updates it returns. | `RegisterIAPPurchaseNotification`. |

**Apple notification types to handle.** Some are outside Nakama's built-in handling, so subscribe to all of them and log:
- `REFUND`: built in. Clawback.
- `REFUND_REVERSED` (added March 2024, [ASSN changelog](https://developer.apple.com/documentation/appstoreservernotifications/app-store-server-notifications-changelog.md)): **no matching case found** in v3.42.0 source. Re-grant or forgive debt through a custom path. Unverified whether Nakama clears `refund_time`.
- `CONSUMPTION_REQUEST`: Apple asks us to [send consumption information](https://developer.apple.com/documentation/appstoreserverapi/send-consumption-information.md) when a refund request starts. Nakama has no support. This is optional and needs a separate App Store Server API key. Note that developers report `REFUND` arriving without a prior `CONSUMPTION_REQUEST` ([forum](https://developer.apple.com/forums/thread/785315)).
- `REVOKE` (Family Sharing): Nakama's switch matches the string `"REVOKED"` (`server/core_subscription.go:1140`), while Apple's documented type is `REVOKE` ([notificationType](https://developer.apple.com/tutorials/data/documentation/appstoreservernotifications/notification_type.md)). This **looks like a mismatch but has not been tested**. Irrelevant if every Ansible product is a non-shareable consumable or non-consumable with Family Sharing off.

**Failure semantics (important):** if the Apple hook returns an error, Nakama logs it and returns **200** (`server/core_subscription.go:1133-1137, 1404-1407`), so Apple will not retry. The Google one-time-refund hook returns **500**, so Pub/Sub retries (`:1868-1871`). The hook therefore has to be **durable before it is clever**:

```
on refund(provider, purchase):
  1. MultiUpdate([create ansible_iap_refund_queue/<store>:<txid> (Version "*")])  // idempotent: if it already exists, return nil
  2. try applyClawback(txid)   // §4.3; marks the queue row done in the same MultiUpdate
  3. return nil                // even if step 2 failed; a reconciler retries open queue rows
```

**Console-port exposure:** every built-in and custom-provider notification URL sits under `/v2/console/...` on port `7351`. Production should **not** expose the console. Publish only `location ~ ^/v2/console/[a-z_]+/notifications/` through the reverse proxy and keep everything else on `7351` private. An alternative is `initializer.RegisterHttp(path, handler)` on the **client API port** `7350`, which v1.36.0 already supports (`runtime/runtime.go:883-884` @ v1.36.0). It is mounted with **no Nakama auth** (read in source: `server/api.go:236-245` @ v3.26.0), so the handler must verify signatures itself. Use `RegisterHttp` only for providers without a built-in path, or if the console must stay fully closed.

---

## 2. Web & Desktop Payments

### 2.1 Stripe (Web/HTML5 and optionally Desktop)

**Recommended flow (server-authoritative, works with 0004's `request_id`):**

1. Client → RPC `ansible_store_checkout_create {request_id, sku}`. The server looks up `sku` in a server-side catalog (never trust client prices) and calls Stripe `POST /v1/checkout/sessions` with:
   - `mode=payment`, `line_items[0][price]=<stripe price id>`, `client_reference_id=<nakama user_id>`, `metadata[user_id]`, `metadata[sku]`, `metadata[order_id]=<our ULID>`.
   - **`Idempotency-Key: <request_id>`** so a retried RPC never creates two Sessions ([idempotent requests](https://docs.stripe.com/api/idempotent_requests)).
   - Either `ui_mode=embedded_page` (current name; `cancel_url` is not allowed in that mode, per the [Create Session reference](https://docs.stripe.com/api/checkout/sessions/create?lang=curl)) returning `client_secret`, or hosted mode with `success_url=https://<game>/?checkout={CHECKOUT_SESSION_ID}`.
   - Write `ansible_store_orders/<order_id>` (`status: "open"`, user, sku, stripe session id), `PermissionRead: 1`, `PermissionWrite: 0`.
2. Payment happens on Stripe.
3. **Fulfilment comes only from the webhook.** Stripe states the redirect is for UX and webhooks are what guarantee fulfilment ([Fulfill orders](https://docs.stripe.com/checkout/fulfillment)). Handle `checkout.session.completed` (fulfil only if `payment_status == "paid"`), `checkout.session.async_payment_succeeded` / `_failed`, `charge.refunded` / `refund.created`, and `charge.dispute.created` / `charge.dispute.closed`.
4. Client polls `ansible_store_order_status {order_id}`, or receives a Nakama socket notification (`nk.NotificationSend`) and refreshes the wallet.

**Webhook verification and replay protection:**
- Verify `Stripe-Signature` against the **raw body** (`t=<ts>,v1=<HMAC-SHA256(secret, "<ts>.<body>")>`), with the SDK default tolerance of **300 s** ([signatures](https://docs.stripe.com/webhooks/signatures?locale=en-GB), [`stripe-go/webhook`](https://pkg.go.dev/github.com/stripe/stripe-go/v82/webhook)). Multiple `v1=` entries occur during secret rotation.
- Stripe retries and can deliver duplicates or out of order. Dedupe on **`event.id`** with a create-only marker `ansible_iap_webhook_events/stripe:<evt_id>`, and make fulfilment idempotent on **`order_id` / `payment_intent`** (create-only receipt key `stripe:<payment_intent>`). Exact retry window not verified; Stripe docs could not be fetched from this session.
- **Hosting choice:** (a) a custom `IAPProvider{Name:"stripe"}` on 3.42, whose `HandleNotification` checks the signature and returns `IAPProviderNotification{Type: IAPNotificationRefunded,...}` for refunds. Purchases then appear in Nakama's console purchase list with a provider filter. Or (b) `RegisterHttp("/webhooks/stripe", ...)` on port 7350 plus our own ledger. (a) is tidier but means Stripe posts to the console-port path. Either way, fulfilment runs our own `grant()` (§7.3).
- **Go dependency risk:** `stripe-go` inside a `-buildmode=plugin` module adds transitive modules that must match Nakama's vendored versions ([0002 §1](0002-nakama-go-rust-wasm-abi.md) pitfall). The low-risk option is hand-rolled HMAC verification plus `net/http` + `encoding/json` against two endpoints (create session, retrieve session), with no SDK.

**Godot HTML5 hand-off:**
- **Embedded (preferred):** with `JavaScriptBridge`, inject `https://js.stripe.com/v3` once, create a full-screen `<div>` overlay above the canvas, `stripe.initEmbeddedCheckout({clientSecret})`, `mount('#ansible-checkout')`. On completion (`onComplete` callback via `JavaScriptBridge.create_callback`) remove the overlay and poll the order. The Godot page never navigates away, so the WASM state and IndexedDB session survive. Pause input with `process_mode` while the overlay is up. Text inputs then render in the DOM, which sidesteps the virtual-keyboard issues in [0003](0003-godot4-webgl2-nakama-websocket-auth.md).
- **Hosted redirect (fallback):** `JavaScriptBridge.eval("window.location.assign(url)")`, same tab, called inside the click handler so it counts as a user gesture. A `window.open` popup gets blocked unless it runs synchronously within the gesture. On return, Godot reboots from scratch. `NakamaClientAdapter` restores the session (`client/scripts/net/nakama_client_adapter.gd:234-266`), reads `location.search` for `checkout=`, calls `ansible_store_order_status` and strips the parameter with `history.replaceState`.
- **Safari ITP caveat:** a device-only account can be wiped by ITP after a purchase (0003). Ask for an email/social link before checkout. Stripe receipts carry an email, which gives support a recovery key.
- **Mobile web inside store apps:** any rule letting native iOS/Android builds link out to Stripe is a `#109` legal/policy question (US anti-steering rulings, region-specific). It is **not** assumed here.

### 2.2 Steam (if Desktop ships on Steam)

- **Flow** ([implementation guide](https://partner.steamgames.com/doc/features/microtransactions/implementation), [`ISteamMicroTxn`](https://partner.steamgames.com/doc/webapi/ISteamMicroTxn)): client → RPC `ansible_steam_txn_init {request_id, sku}` → server calls `ISteamMicroTxn/InitTxn/v3` (publisher Web API key, `orderid` = our 64-bit order ID, `steamid` from the **linked** Steam identity, never from the client payload) → Steam overlay prompts the user → client receives `MicroTxnAuthorizationResponse_t` (GodotSteam signal) → RPC `ansible_steam_txn_finalize {order_id}` → server calls `FinalizeTxn/v2` → on success, `grant()`.
- **Refunds and chargebacks have no webhook.** Poll `GetReport/v5` (`type=GAMESALES|CHARGEBACK|...`) at least daily, since Steam catches most fraud within 48 h ([microtransactions overview](https://partner.steamgames.com/doc/features/microtransactions)). Run this as a Go goroutine started in `InitModule` (cluster-safe via a storage lease), or wrap it as an `IAPProvider` whose `ValidatePurchase` performs `FinalizeTxn`/`QueryTxn`.
- **Identity:** Nakama `AuthenticateSteam`/`LinkSteam` (client `link_steam_async`, `NakamaClient.gd:574`) need `social.steam.publisher_key` + `app_id` config.
- **Sandbox:** `ISteamMicroTxnSandbox` mirrors the API ([docs](https://partner.steamgames.com/doc/webapi/ISteamMicroTxnSandbox)).
- **Policy (unverified, for `#109`):** Steam is generally understood to require in-game purchases in a Steam build to use Steam's wallet, which would rule out a Stripe button in the Steam client.

### 2.3 itch.io

- itch.io has **no in-game microtransaction API**. The server-side API offers [`download_keys`](https://itch.io/docs/api/serverside) lookup by `download_key`, `user_id` or `email` to confirm someone owns a game or a reward-tier key.
- **Fit:** only a premium "Founder's Pack" style **one-time entitlement** claimed through an `ansible_itch_claim {download_key}` RPC (create-only receipt key `itch:<download_key>`). Consumables and Beacons cannot be sold through itch. Refunds are not pushed, so revocation means re-checking `download_keys` periodically (key revoked → "invalid download key"). API scope behaviour is reported inconsistently on the forums (unverified).

### 2.4 Idempotency summary (all stores)

| Layer | Key | Mechanism |
|---|---|---|
| Client → RPC retry | `request_id` (UUID v4) | 0004 §5 cached-response envelope on `ansible_store_orders/<order_id>` / receipt record |
| Server → store API | `Idempotency-Key: request_id` (Stripe); `orderid` (Steam InitTxn is unique per order) | provider-side dedupe |
| Store → server webhook | `stripe:<evt_id>`, Apple `notificationUUID`, Pub/Sub `messageId` | create-only `ansible_iap_webhook_events` marker (TTL-pruned after 30 d) |
| Grant | `<store>:<transaction_id>` (Apple `transactionId`, Google `orderId` / `purchaseToken`, Stripe `payment_intent`, Steam `orderid`, itch `download_key`) | create-only `ansible_iap_receipts` object with `Version: "*"` inside the same `MultiUpdate` as the wallet delta → **exactly-once grant** |

---

## 3. Godot Client Side

### 3.1 Plugins (state as of 2026-12)

| Platform | Plugin | Billing / StoreKit | Status | Server hand-off fields |
|---|---|---|---|---|
| Android | **[`godot-sdk-integrations/godot-google-play-billing`](https://github.com/godot-sdk-integrations/godot-google-play-billing)** (official Godot org) | **`billing-ktx:9.1.0`** in `godot-google-play-billing/build.gradle.kts` (master). Releases: 3.0.0 (PBL 8.0.0, Godot 4.5), 3.2.0 (PBL 8.3.0), **3.3.0 (PBL 9.1.0)**, plus 1.4.0 for Godot 3.6 ([releases](https://github.com/godot-sdk-integrations/godot-google-play-billing/releases); years inferred, not shown on page) | Maintained. v2 Android plugin for Godot 4.2+ | `purchase(product_id, ...)`, **`set_obfuscated_account_id(account_id)`**, `set_obfuscated_profile_id`, `consume_purchase(token)`, `acknowledge_purchase(token)`, `query_purchases` (from repo `docs/api/methods.md`) |
| Android + iOS | [`hyochan/godot-iap`](https://github.com/hyochan/godot-iap) (OpenIAP spec) | StoreKit 2 via `openiap-apple` (SwiftGodot GDExtension); Play Billing **8.x** via `openiap-google` (README) | Active; latest 1.2.9 (year not shown on releases page; 1.2.0 to 1.2.9 span Jan to Mar). Godot 4.3+ | Exact JWS / `appAccountToken` field names **unverified** (docs host unreachable from this session) |
| iOS/macOS | [`migueldeicaza/GodotApplePlugins`](https://github.com/migueldeicaza/GodotApplePlugins) | StoreKit 2 (iOS 17+ / macOS 14+) | Active repo, release cadence unknown | JWS exposure **unverified** |
| iOS | `godot-sdk-integrations/godot-ios-plugins` `inappstore`; small community plugins (e.g. asset-library "Godot iOS plugin for In-App purchase" 0.4.0 for Godot 4.6, 2026-06) | Historically StoreKit 1 | Treat as legacy | Base64 app receipt → only Nakama's deprecated `verifyReceipt` path |

**Google Play Billing timeline** ([deprecation FAQ](https://developer.android.com/google/play/billing/deprecation-faq.html), [release notes](https://developer.android.com/google/play/billing/release-notes?hl=en)): PBL 7's new-app/update deadline was 2026-08-31 (extension 2026-11-01), so **new Ansible uploads need PBL ≥ 8**. PBL 8's deadline is 2027-08-31. PBL 9.0.0 shipped 2026-05-19, latest 9.2.1 on 2026-12-08. The official plugin's **9.1.0** covers this. `godot-iap`'s 8.x is fine until 2027-08 but needs watching.

**Apple:** `verifyReceipt` has been deprecated since 2023-06-05 with no published shutdown date ([forum](https://developer.apple.com/forums/thread/731550), [docs](https://developer.apple.com/documentation/appstorereceipts/verify-receipt.md)). Design for **StoreKit 2 JWS only**. Choose the iOS plugin in a `#115` spike against three criteria: (1) exposes `Transaction.jwsRepresentation`, (2) accepts `appAccountToken: UUID` at purchase, (3) exposes `finish()` and the `Transaction.updates` / unfinished-transaction stream.

### 3.2 Receipt hand-off protocol (native)

```
1. ensure session; link prompt if account is device-only (§5)
2. iOS:     purchase(product, appAccountToken = nakama_user_id)        // UUID, so Nakama's ASSN handler can map it
   Android: set_obfuscated_account_id(nakama_user_id); purchase(product)
3. on success: rpc ansible_iap_redeem {request_id, store, payload}
      apple:  payload = {jws: transaction.jwsRepresentation}
      google: payload = {packageName, productId, purchaseToken}        // exactly what decodeReceiptGoogle expects
4. server: validate → bundle/package/user checks → MultiUpdate grant → returns {granted, wallet, entitlements}
5. ONLY after step 4 returns ok (or "already_granted"):
      iOS: transaction.finish()   Android: consume_purchase(token) (consumable) / acknowledge_purchase(token) (non-consumable)
6. on boot/resume: replay unfinished transactions (StoreKit Transaction.unfinished / query_purchases) through step 3.
   The create-only receipt key makes replays safe.
```

Do **not** let the client call the built-in `validate_purchase_*_async` directly (`NakamaClient.gd:969-995`). Register `RegisterBeforeValidatePurchaseApple/Google` hooks that return an error, so every grant goes through `ansible_iap_redeem`, which validates and grants atomically. An `After*` hook cannot block the response or tie a grant to it. **Server-side Google acknowledge** (`purchases.products.acknowledge`) is a possible safety net if a client crashes between steps 4 and 5. Nakama does not provide it, so it would be a direct Publisher API call (unverified effort).

### 3.3 HTML5/WebGL2

See §2.1. The IAP plugins are native-only and not loaded in the Web export. The `extensions_support=false` web constraint from 0003 is unaffected, because the SwiftGodot GDExtension exists only on iOS.

---

## 4. Wallet & Ledger

### 4.1 Nakama Wallet vs custom Storage ledger

| | Nakama Wallet (`WalletUpdate`/`WalletsUpdate`/`MultiUpdate`, `WalletLedgerList/Update`) | Custom Storage-Engine ledger |
|---|---|---|
| Atomicity | `SELECT … FOR UPDATE` on the user row; `MultiUpdate` wraps storage + wallet in one `ExecuteInTxPgx` (`server/core_multi.go:36-59`, both v3.26.0 and v3.42.0) | Optimistic `Version` checks per object; multi-object atomicity also needs `MultiUpdate` |
| Negative balances | **Rejected** per key (`WalletNegativeError`, `server/core_wallet.go` `newValue < 0`) | Whatever we code |
| Ledger | `wallet_ledger` rows (`changeset`, `metadata` JSON, timestamps) when `updateLedger=true`; `WalletLedgerUpdate` can append metadata later (`metadata \|\| $2`) | Must build listing, indexing and pagination ourselves |
| Tooling | Console wallet + ledger views with filters (3.33.0) | `RegisterStorageIndex` for support search |
| Shape | Flat `map[string]int64` | Arbitrary JSON |

**Recommendation:** use the **Nakama Wallet for balances** (fungible counts: Scrap, Intel, Beacons, any premium currency) and **Storage objects for receipts, entitlements, roll audit and debt detail**, always written together in one `MultiUpdate(..., walletUpdates, updateLedger=true)`. Every ledger row's metadata carries `{reason, source, store, txid, order_id, request_id, sku, roll_id?}`.

### 4.2 Paid vs earned separation

The wallet is flat, so segregate by key. Example names; the currency itself is `#113`'s decision:

```
wallet = {
  "scrap": 1200, "intel": 40,                // earned-only soft currencies (0004: server-authoritative)
  "beacon_earned": 3, "beacon_paid": 10,     // if Beacons are purchasable (#110)
  "premium_paid": 0, "premium_bonus": 0,     // only if #113 picks a premium currency
  "beacon_paid_debt": 0, "premium_paid_debt": 0   // clawback debt, always >= 0 (§4.3)
}
```

- **Spend order** is a `#113` policy choice and affects refunds. *Earned-first* keeps paid units unspent longer, which makes refund clawback easy and reduces debt. *Paid-first* matches some consumer-protection expectations around outstanding prepaid balances (jurisdiction-specific, e.g. JP prepaid-instrument rules; **unverified, for `#109`**). Record the split on every spend (`changeset: {beacon_earned:-1}` vs `{beacon_paid:-1}`) so refunds and odds reports can tell paid pulls from earned ones.
- **Per-platform paid balances** (if store rules require them) would add a key suffix such as `premium_paid@apple`. Per [`#113` Q4](https://github.com/snackpackgames/ansible/issues/113) this is open. Technically it costs only a key naming convention plus a spend-routing rule.

### 4.3 Refund clawback & negative-balance policy options

When a refund arrives for `N` paid units:

```
take = min(N, wallet["beacon_paid"])           // remove unspent paid units first
debt = N - take
MultiUpdate(
  wallet: {beacon_paid: -take, beacon_paid_debt: +debt},
  storage: receipts/<store>:<txid>.status = "refunded", refund_queue/<..>.done = true,
  ledger metadata: {reason:"refund_clawback", txid, taken:take, debt:debt}
)
```

Options for the **debt** (already-spent paid units), for `#108`/`#113`:

| Option | Mechanic | Pros | Cons |
|---|---|---|---|
| **A. Forgive** | Record debt in the ledger only, no gameplay effect | Kindest; zero support load | Refund-after-spend abuse is free |
| **B. Debt key (recommended default)** | `*_debt` wallet key; future paid **and** earned grants of that unit pay the debt first (one `MultiUpdate` per grant) | Never negative; transparent ("Outstanding: 3 Beacons"); no item removal | Must be explained in UI; earned income feels taxed |
| **C. Store lock** | While any debt > 0 the storefront is disabled (play continues) | Stops repeat abuse cheaply | Can be combined with B |
| **D. Revoke derived goods** | Remove Drifters or cosmetics obtained with refunded units | Strong deterrent | **Conflicts with Scar/permadeath attachment (`#10`)** and roster integrity; Drifters may have run Expeditions or be lent as Shared Squads. Not recommended for Drifters. Acceptable for **cosmetic entitlements** bought directly |
| **E. Escalation** | N refunds in M days → flag for support or ban | Handles fraud rings | Policy and legal review needed |

Direct non-consumable purchases (cosmetics, Origin packs) are easier: set `entitlements.items[x].revoked_at` and fall back to defaults. That is `#111`'s policy for socketed accessories and palettes.

### 4.4 Determinism with `sim_core.wasm` (Beacon rolls & grants)

- Rolls run **only on the server** ([0004 §2](0004-authoritative-vs-optimistic-boundaries.md)). The Go RPC draws a 64-bit seed from `crypto/rand` and calls a future `wasm_beacon_roll({seed: "<u64 string>", pool_version, pity_state, origin_unlocks})`. Rust returns `{result, new_pity_state}` deterministically. Wallet debit, roster add and the audit row commit in **one `MultiUpdate`**.
- Store `ansible_beacon_rolls/<roll_id>` = `{seed, pool_version, input_pity, output, spent: {beacon_paid|beacon_earned}, request_id, ts}` with `PermissionRead: 0` (seed hidden, as in 0004 §8). Support and odds audits can then replay any roll byte-for-byte against the pinned `sim_core.wasm` build hash (store `sim_build` too).
- **Retry safety:** the roll is keyed by `request_id`, and a retried request returns the cached result (0004 §5). Never re-roll on retry, or players could reroll by dropping the connection.
- Odds disclosure tables (`#109`/`#110`) should be **generated from the same `pool_version` data file** the Rust core embeds, so the published odds cannot drift from the code.

---

## 5. Entitlements & Account Linking

### 5.1 Single platform-agnostic entitlement record

`ansible_entitlements/<"profile">`, owner `user_id`, `PermissionRead: 1`, `PermissionWrite: 0`:

```json
{
  "schema_version": 1,
  "origins":   { "indemnitor": { "source": "apple:2000000123", "granted_at": "2026-12-12T10:00:00Z", "revoked_at": null } },
  "cosmetics": { "palette.dust_neon": { "source": "stripe:pi_3Q...", "granted_at": "...", "revoked_at": null } },
  "packs":     { "founders_pack": { "source": "itch:XXXX-KEY", "granted_at": "...", "revoked_at": null } },
  "flags":     { "supporter_until": null, "store_locked": false },
  "rebuilt_from_receipts_at": "2026-12-12T10:00:00Z"
}
```

- **Source of truth** is the append-only `ansible_iap_receipts` ledger (§7.2). The entitlement record is a **materialized view**. `ansible_admin_rebuild_entitlements(user_id)` recomputes it from receipts, refunds and earned grants, which covers support cases and migrations.
- Earned unlocks (e.g. Indemnitor unlocked in play, per `#12`) write the same structure with `source: "earned:<event>"`, so client code never branches on how an item was obtained.
- Loadout writes ([0004 §2](0004-authoritative-vs-optimistic-boundaries.md)) are validated against this record.

### 5.2 Account linking

- **Mapping store accounts to the Nakama user:** Apple `appAccountToken` = Nakama `user_id` (UUID), which Nakama's ASSN handler uses directly. Google `obfuscatedAccountId` = `user_id`, which Nakama's RTDN handler tries first. Stripe `client_reference_id` + `metadata.user_id`. Steam `steamid` from `LinkSteam`. itch `user_id` from OAuth or the key.
- **Linking UX:** device auth stays frictionless (0003). **Before the first purchase**, require (or strongly prompt) `link_apple` (iOS), `link_google` (Android), `link_email` (Web; already in `nakama_client_adapter.gd:328`), or `link_steam`. A paid balance on a device-only account cannot be recovered after an uninstall or Safari wipe.
- **No auto-merge:** linking an identity already attached to another account returns an error. Options: (1) offer "switch to the other account" (switching loses the current device account's progress); (2) support-mediated **`ansible_admin_transfer_purchases(from, to)`**, which re-points receipts in our ledger, rebuilds both entitlement records and moves paid wallet keys in one `MultiUpdate`. Nakama's `purchase` table keeps the original `user_id`, so record the transfer in our ledger and treat ours as authoritative. Self-service merging is a fraud vector; keep it support-only.
- **Restore purchases:** for non-consumables, a client "Restore" replays StoreKit `Transaction.currentEntitlements` / `query_purchases` through `ansible_iap_redeem`. Receipts that already exist return `already_granted` and ensure the entitlement is set. If `owner != caller`, return `owned_by_other_account` and offer support contact. Never grant twice.
- **Account deletion** (store requirement): `AccountDeleteId(userID, recorded=true)` in our deletion RPC. Keep anonymized receipt rows for tax and chargeback disputes (retention period is a legal question, **unverified**).

---

## 6. Ops: Sandboxes, Local Testing, Audit

| Store | Sandbox / test path | Local-dev notes |
|---|---|---|
| Apple | Sandbox Apple Accounts; App Store Server Notifications have **separate Production and Sandbox URLs**; App Store Server API "Request a Test Notification" | Xcode **StoreKit Configuration** files sign transactions with a local Xcode certificate, **not the Apple root**, so Nakama's JWS validation will reject them (inferred from root pinning; verify in spike). Use Sandbox for server integration and `.storekit` only for UI work |
| Google | License testers + internal testing track; test instruments; RTDN "Send test notification" in Play Console | Pub/Sub push needs a public HTTPS URL, e.g. a tunnel to `localhost:7351/v2/console/google/notifications/<id>` |
| Stripe | Test mode / Sandboxes, test cards; `stripe listen --forward-to localhost:7350/webhooks/stripe` (or the console path); `stripe trigger checkout.session.completed` | Fully local-friendly |
| Steam | `ISteamMicroTxnSandbox` | Needs a Steam client + app ID |
| itch | No sandbox; use a test project's own keys | — |

**docker-compose story:**
- Pass IAP config via a mounted `nakama.yml` (or flags) on the existing `nakama` service (`docker-compose.yml:22-31`): `iap.apple.notifications_endpoint_id`, `iap.google.client_email` / `private_key` / `notifications_endpoint_id`, plus `runtime.env` entries such as `ANSIBLE_IOS_BUNDLE_ID`, `ANSIBLE_ANDROID_PACKAGE`, `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `ANSIBLE_IAP_MODE=sandbox|production|dev`. Secrets go in an ignored `.env`, never committed.
- Add a **`dev` `IAPProvider`**, registered only when `ANSIBLE_IAP_MODE=dev`, that accepts `{sku, txid, refund?}` payloads. GUT tests (via the adapter transport seam, `nakama_client_adapter.gd:84-91`) and Go tests can then exercise redeem → grant → refund → debt without any store. Reject `dev` receipts in production builds, at both registration and grant time.
- Go unit tests: table-driven tests over `grant()` / `applyClawback()` against a fake `NakamaModule`, as [0002 §2](0002-nakama-go-rust-wasm-abi.md) already recommends.

**Audit logging (odds disclosure & support):**
- `wallet_ledger` (automatic) + `ansible_iap_receipts` + `ansible_beacon_rolls` + `ansible_iap_refund_queue` + `ansible_admin_actions` (every support grant or transfer, with operator ID and reason).
- `RegisterStorageIndex("iap_receipts_by_user", "ansible_iap_receipts", "", ["user_id","store","status"], ["purchased_at"], ...)` for support lookup.
- `nk.Event(...)` for analytics funnels (purchase_started/completed/refunded, roll_paid/earned). Where events go is `#107` "Not yet specified".
- Aggregate paid-roll outcomes per `pool_version` for **observed-odds reports** (some jurisdictions and stores expect published odds to match reality; details are `#109`).

---

## 7. Proposed Nakama Storage Collections & RPC Sketch

### 7.1 Collections

| Collection / key | Owner | Read / Write perm | Purpose |
|---|---|---|---|
| `ansible_iap_receipts` / `<store>:<txid>` | **system** (`UserID: ""`) so the key is globally unique | 0 / 0 | Create-only (`Version:"*"`) exactly-once grant marker + audit: `{user_id, store, txid, sku, units:{beacon_paid:10}, entitlements:[...], env, raw (jws/token/event), status: granted\|refunded\|reversed\|transferred, refund:{at, taken, debt}, request_id}` |
| `ansible_iap_receipts_user` / `<store>:<txid>` | user | 1 / 0 | User-visible purchase history (spend-health display for `#113` Q5) |
| `ansible_entitlements` / `profile` | user | 1 / 0 | §5.1 materialized view |
| `ansible_store_orders` / `<order_id>` | user | 1 / 0 | Stripe/Steam pending orders + 0004 `request_id` response cache |
| `ansible_iap_webhook_events` / `<provider>:<event_id>` | system | 0 / 0 | Webhook replay dedupe (prune > 30 d) |
| `ansible_iap_refund_queue` / `<store>:<txid>` | system | 0 / 0 | Durable refund intake; reconciler retries `done=false` |
| `ansible_beacon_rolls` / `<roll_id>` | user | **0** / 0 | Seeded roll audit (§4.4) |
| `ansible_admin_actions` / `<ulid>` | system | 0 / 0 | Support actions |
| `ansible_store_catalog` / `v<n>` | system | 2 / 0 | Server-authoritative SKU → {store product IDs, units, entitlements, price display} |

### 7.2 RPCs & hooks

| ID | Caller | Payload → Response | Notes |
|---|---|---|---|
| `ansible_store_catalog` | client | `{}` → catalog + per-store product IDs | Client fetches store-localized prices from StoreKit/Play for display |
| `ansible_iap_redeem` | client | `{request_id, store:"apple"\|"google", payload}` → `{status: granted\|already_granted\|owned_by_other_account\|rejected, wallet, entitlements}` | Validate → extra checks (§1.1) → `grant()` |
| `ansible_store_checkout_create` | client (Web) | `{request_id, sku}` → `{order_id, client_secret \| url}` | Stripe |
| `ansible_store_order_status` | client | `{order_id}` → `{status, wallet?, entitlements?}` | Poll after checkout |
| `ansible_steam_txn_init` / `_finalize` | client (Steam) | `{request_id, sku}` / `{order_id}` | §2.2 |
| `ansible_itch_claim` | client | `{request_id, download_key}` | §2.3 |
| `ansible_wallet_get` | client | `{}` → wallet incl. debt keys + recent ledger page | `WalletLedgerList` |
| `ansible_beacon_roll` | client | `{request_id, origin_filter?}` → roll result | Spend + roll + roster add, one `MultiUpdate` |
| `ansible_admin_*` (rebuild, transfer, grant, forgive_debt) | server-to-server / console (http_key) | — | Logged to `ansible_admin_actions` |
| `RegisterBeforeValidatePurchaseApple/Google` | hook | reject | Forces use of `ansible_iap_redeem` |
| `RegisterIAPPurchaseNotification` (+ Apple/Google-specific if richer payload needed) | hook | — | Durable enqueue → `applyClawback` (§1.2) |
| `RegisterIAPProvider(stripe\|steam\|itch\|dev)` | init | — | 3.42+ |
| Reconciler goroutine | init | — | Retries refund queue, Steam `GetReport`, itch re-checks; single-runner via storage lease |

### 7.3 `grant()` core (pseudo-Go against nakama-common v1.49.0)

```go
func grant(ctx context.Context, nk runtime.NakamaModule, userID string, r Receipt, sku CatalogSKU) (GrantResult, error) {
    receipt := &runtime.StorageWrite{Collection: "ansible_iap_receipts", Key: r.Store + ":" + r.TxID,
        UserID: "", Value: mustJSON(r.WithOwner(userID, sku)), Version: "*", // create-only => exactly once
        PermissionRead: 0, PermissionWrite: 0}
    ent, entVersion := loadEntitlements(ctx, nk, userID)        // read with version
    ent.Apply(sku.Entitlements, r.Source())
    debtPay, credit := settleDebtFirst(walletOf(ctx, nk, userID), sku.Units) // option B
    _, _, err := nk.MultiUpdate(ctx, nil,
        []*runtime.StorageWrite{receipt, userHistory(userID, r), ent.Write(userID, entVersion)}, nil,
        []*runtime.WalletUpdate{{UserID: userID, Changeset: merge(credit, debtPay),
            Metadata: map[string]any{"reason": "iap_grant", "store": r.Store, "txid": r.TxID, "sku": sku.ID, "request_id": r.RequestID}}},
        true)
    if isVersionConflictOn(err, receipt) { return lookupExisting(ctx, nk, r, userID) } // already_granted / owned_by_other_account
    return GrantResult{Status: "granted"}, err   // NEVER swallow err (contrast server/main.go:133,220)
}
```

---

## Decisions This Unblocks / Options for #108, #113

**Unblocked technical decisions (independent of the business model):**
1. **Upgrade Nakama 3.26.0 → 3.42.x and `nakama-common` 1.36.0 → 1.49.0** (Go 1.27.x pluginbuilder) before monetization implementation. This is required for StoreKit 2 JWS, Google one-time-refund RTDN, `RegisterIAPProvider` and the generic notification hook. `RegisterPurchaseNotificationApple/Google` signatures changed between those versions (now take `NotificationType` and typed payloads).
2. **The server owns every grant** through `ansible_iap_redeem` plus create-only receipt keys inside `MultiUpdate`. Direct client validation APIs are blocked by before-hooks.
3. **Balances live in the wallet, with paid and earned in separate keys.** Receipts, entitlements and roll audits live in storage.
4. **Refund intake is durable** (queue first, then clawback) because Nakama acknowledges Apple refunds even when our hook fails.
5. **Store accounts map to Nakama users through IDs set at purchase time** (`appAccountToken` / `obfuscatedAccountId` / `client_reference_id`).
6. **Plugin choice:** the official `GodotGooglePlayBilling` ≥ 3.3.0 on Android. A `#115` spike picks the iOS StoreKit 2 plugin against the three criteria in §3.1.

**Options to put to `#108` (business model & platforms):**

| Model | IAP surface needed | Complexity |
|---|---|---|
| Premium (paid up front) on Steam/itch/stores, no IAP | Entitlement = owning the game; maybe Steam/itch ownership check only | Lowest; most of this doc is dormant |
| Premium + cosmetic/Origin DLC | Non-consumables only: Apple/Google non-consumable, Stripe one-off, Steam DLC or MicroTxn, itch reward keys | Low: no wallet debt, revocation = `revoked_at` |
| F2P + direct-price cosmetics/Origins (no premium currency) | Non-consumables + maybe Beacon bundles priced directly | Medium |
| F2P + premium currency | Consumables, paid/earned wallet split, debt policy, per-platform balance question | Highest; triggers `#109` odds and prepaid-balance questions |
| Supporter subscription (`#107` "Not yet specified") | `SubscriptionValidate*` + renewal notifications + daily-cap interaction | Adds a subscription state machine |

**Options to put to `#113` (currency & wallet):**
- **Q1/Q2 (premium currency?):** without a premium currency, refunds map 1:1 to SKUs and the debt problem shrinks to Beacon bundles. With one, the paid/bonus/earned split above becomes mandatory.
- **Q4 (cross-platform balance):** **one shared wallet** is technically trivial (single `user_id` wallet). **Per-platform paid balances** need key suffixes plus spend routing (§4.2). Which one store rules require is `#109`'s call.
- **Spend order** (earned-first vs paid-first) and the **debt policy** (A–E in §4.3) must be chosen together.
- **Q5 (spend health):** `ansible_iap_receipts_user` already supports a monthly spend total. Self-set limits are a pre-check in `ansible_iap_redeem`/`checkout_create`, but a pre-check cannot block a purchase already completed in StoreKit/Play. True limits must be enforced **before** calling the store purchase UI (client asks `ansible_store_can_purchase`).

**Open uncertainties (verify during implementation):**
- Whether Nakama 3.42's Apple `REVOKE` vs `"REVOKED"` string mismatch and missing `REFUND_REVERSED` case are real bugs (source reading only).
- Exact JWS/`appAccountToken` API of `godot-iap` and GodotApplePlugins (docs hosts unreachable from this session).
- Stripe's current retry window and the exact `embedded_page` return/redirect parameters (docs.stripe.com unreachable; facts taken from search-result excerpts).
- Steam's rule on non-Steam payment in Steam builds; itch API key scopes; legal retention periods for receipts. These are `#109` items.
- `heroiclabs/nakama-pluginbuilder:3.42.0` image availability was not checked against Docker Hub.

---

## Primary Sources

- Nakama source read locally: module zips for `github.com/heroiclabs/nakama/v3@v3.26.0` and `@v3.42.0` and `github.com/heroiclabs/nakama-common@v1.36.0` / `@v1.49.0`, fetched from `proxy.golang.org`. File:line references above point into those trees.
- [Nakama CHANGELOG](https://github.com/heroiclabs/nakama/blob/master/CHANGELOG.md) (3.32.0 → 3.42.0 IAP entries)
- Apple: [verifyReceipt (deprecated)](https://developer.apple.com/documentation/appstorereceipts/verify-receipt.md), [ASSN changelog](https://developer.apple.com/documentation/appstoreservernotifications/app-store-server-notifications-changelog.md), [notificationType](https://developer.apple.com/tutorials/data/documentation/appstoreservernotifications/notification_type.md), [Send consumption information](https://developer.apple.com/documentation/appstoreserverapi/send-consumption-information.md), [Handling refund notifications](https://developer.apple.com/documentation/storekit/handling-refund-notifications.md)
- Google: [Billing deprecation FAQ](https://developer.android.com/google/play/billing/deprecation-faq.html), [Billing release notes](https://developer.android.com/google/play/billing/release-notes?hl=en), [PBL 9 migration](https://developer.android.com/google/play/billing/migrate-gpblv9)
- Godot plugins: [godot-google-play-billing](https://github.com/godot-sdk-integrations/godot-google-play-billing) (+ [releases](https://github.com/godot-sdk-integrations/godot-google-play-billing/releases)), [hyochan/godot-iap](https://github.com/hyochan/godot-iap), [GodotApplePlugins](https://github.com/migueldeicaza/GodotApplePlugins)
- Stripe: [Webhooks](https://docs.stripe.com/webhooks), [Signatures](https://docs.stripe.com/webhooks/signatures?locale=en-GB), [Fulfill orders](https://docs.stripe.com/checkout/fulfillment), [Embedded quickstart](https://docs.stripe.com/checkout/embedded/quickstart), [Create Checkout Session](https://docs.stripe.com/api/checkout/sessions/create?lang=curl), [Idempotent requests](https://docs.stripe.com/api/idempotent_requests)
- Steam: [ISteamMicroTxn](https://partner.steamgames.com/doc/webapi/ISteamMicroTxn), [Implementation](https://partner.steamgames.com/doc/features/microtransactions/implementation), [Overview](https://partner.steamgames.com/doc/features/microtransactions), [Sandbox](https://partner.steamgames.com/doc/webapi/ISteamMicroTxnSandbox)
- itch.io: [Server-side API](https://itch.io/docs/api/serverside)
