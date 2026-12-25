# Resolution: [Grilling] Drifter Beacon economy & gacha boundaries: earn vs. buy, odds, pity/no-dupe, caps, and Scar permadeath (#110)

- **Parent Map:** [Map: Monetization, Live-Ops & Cross-Platform Commerce Strategy](https://github.com/snackpackgames/ansible/issues/107) (`#107`)
- **Ticket:** [[Grilling] Drifter Beacon economy & gacha boundaries: earn vs. buy, odds, pity/no-dupe, caps, and Scar permadeath](https://github.com/snackpackgames/ansible/issues/110) (`#110`)
- **Resolved:** 2026-12-14
- **Constraints inherited:** [0108 charter](0108-business-model-ethical-monetization-charter.md) (Beacons are **earn-only**; no paid randomness; rewarded-ad Saloon re-roll allowed, capped per UTC day, never for minors), `#12` resolution §5 (Saloon board of `3` candidates signed for `Scrap`; `6` free arrivals per 24h; emergency Greenhorns when `< 3` living; Beacons bypass the cap and draw `2★–3★`-weighted candidates from unlocked Origins), `#10` Scar permadeath.

---

## Executive Summary

| Area | Locked Decision |
| :--- | :--- |
| **Money** | None. Beacons are earn-only (`#108`). This ticket defines the free economy only. |
| **What a Beacon does** | Instantly fills the Saloon with a **fresh board of `3` visible candidates**. Sign any or none for the normal `Scrap` bounty. Unsigned candidates leave at the next refresh. |
| **Grade odds** | Each Beacon candidate is **`2★` 80% / `3★` 20%** (≈ 49% chance a board holds at least one `3★`). Beacon boards never contain `1★`. |
| **Pity** | After **`4` consecutive Beacon boards with no `3★`**, the next Beacon board is **guaranteed** at least one `3★`. The counter is visible, persisted on Nakama, and only resets when a Beacon board shows a `3★`. |
| **Origin targeting** | **Standard Beacon:** even weights across all unlocked Origins. **Tuned Beacon** (rarer): the whole board is from one chosen unlocked Origin. |
| **Earn sources** | Expedition milestones, Outpost production, weekly objectives, Shared Squad co-op. |
| **Earn rate** | Target **≈ `3` standard Beacons per week** for a typical free player, all sources combined. |
| **Stockpile** | **No cap.** |
| **Ad re-roll** | Replaces the **free-arrival** board with `3` new candidates at free-arrival odds, **without consuming** any of the `6`/24h free arrivals. Max `1` per UTC day; mobile/web only; hidden for minors and unknown ages. Never touches Beacon boards or pity. |
| **Scar permadeath** | **No interaction.** Beacons are never granted as compensation. The `#12` safety nets (emergency Greenhorns, Drifter Codex memorial) are unchanged. |

---

## 1. Beacon Yield: a Scouting Board, not a Slot Machine

- Using a Beacon replaces the current Saloon board with **`3` new candidates**, each fully visible (Origin, Bounty Grade, M.I.G.H.T. rolls, Origin Perk, Traits, Quirk) **before** any commitment.
- The player may sign **any number of them, including none**, paying the normal `#12` `Scrap` signing bounty (scaled by Grade/level). Roster capacity still applies.
- Unsigned Beacon candidates stay until the next board refresh (free-arrival cycle, Expedition return, or another Beacon), then leave.
- A Beacon **bypasses the 24h free-arrival cap** (`#12`) and does not consume free arrivals.
- **Duplicates are a non-issue:** every Drifter rolls unique stats, perks, Traits and Quirks, so two of the same Origin are different characters. No dupe conversion is needed.

## 2. Odds & Pity

| Board type | `1★` | `2★` | `3★` | Origin weighting |
| :--- | :---: | :---: | :---: | :--- |
| Free arrival (incl. ad re-roll) | per `#12` / tuning | per `#12` / tuning | per `#12` / tuning | Even across unlocked Origins |
| **Standard Beacon** | 0% | **80%** | **20%** | Even across unlocked Origins |
| **Tuned Beacon** | 0% | **80%** | **20%** | 100% the chosen Origin |

- Each candidate is rolled independently. P(at least one `3★` on a board) = 1 − 0.8³ ≈ **48.8%**.
- **Pity:** a per-account `beacon_pity` counter counts consecutive Beacon boards (standard **and** tuned) with no `3★`. When the counter reaches `4`, the next Beacon board has one candidate forced to `3★` (the other two are rolled normally). The counter resets to `0` whenever a Beacon board shows any `3★`. It never decays or resets on time.
- **Worst case:** a `3★` Beacon candidate is guaranteed within **5** Beacons (≈ 12 days at the target earn rate).
- **Disclosure (voluntary, per `#108` §3.7):** the odds table and the live pity counter are shown in-game (a Saloon "Odds" panel, prototyped in `#115`). The displayed values are read from the **same Nakama config** the server roll uses (recommendation from `#109`).

## 3. Origin Targeting: Tuned Beacons

- A **Tuned Beacon** lets the player choose any **unlocked** Origin when it is used; the whole board is from that Origin.
- Tuned Beacons are a separate, rarer item. They are **not** produced by the weekly objective or the general Outpost trickle.
- **Sources:**
  - Origin-themed story milestones (e.g., first clear of an Origin's story Expedition grants a Tuned Beacon for it).
  - A late-tier Outpost research node that converts standard Beacons to a Tuned Beacon (e.g., `3` → `1`, tuned in `#23`/`#24`).
- A Tuned Beacon **cannot unlock** an Origin; locked Origins (e.g., `Indemnitor` before its unlock, post-launch Origins not yet earned or bought) can't be chosen.
- Tuned Beacons count toward the same pity counter.

## 4. Earn Sources & Rate (target ≈ 3 standard Beacons/week)

| Source | Rule | Typical weekly yield |
| :--- | :--- | :---: |
| **Weekly objectives** | A small objective set resets on the UTC weekly rollover; completing it grants `1` Beacon. Weekly, not daily, to avoid a login obligation. | `1` |
| **Expedition milestones** | First clears of sectors, boss defeats, and deep-extraction bonuses. Repeatable deep-extraction rewards keep this source alive after first clears are spent. | ≈ `1` |
| **Outpost production** | A late-tier building (working name: **Signal Tower**) slowly crafts Beacons from `Scrap` + `Intel`, about `1` per `10` days at base. | ≈ `0.7` |
| **Shared Squad co-op** | Lending your squad (`#26`/`#28`) has a chance to award a Beacon, **at most `1` per week** from this source, and only from borrows that count inside the `#28` daily cap. | ≈ `0.3` |

- **Free portion:** Beacons are earnable before the `Full Frontier` unlock (`#108`), but some milestone sources only exist in post-unlock content.
- Exact numbers are tuning values held in Nakama server config and revisited in `#114`.

## 5. Stockpile

- **No cap** on unused standard or Tuned Beacons.
- **Accepted risk:** veterans can stockpile and spend many Beacons when a new Origin launches. This is acceptable because new Origins are also earned via their own story Expedition, and Bounty Grade promotion parity (`#12`) means a stockpile buys convenience, not power. `#114` should watch this at Origin launches.

## 6. Rewarded-Ad Saloon Re-roll

- Replaces the current **free-arrival** board with `3` new candidates rolled at **free-arrival odds**.
- Does **not** consume any of the `6`/24h free arrivals, and does **not** affect Beacon boards or the pity counter.
- Limited to `1` per UTC day, on mobile and web only, and hidden for minors and unknown ages (`#108` §4).
- Granted by Nakama only after server-side reward verification from the ad network.
- **`#108` follow-up answered:** this gives choice among free candidates, never extra Beacon-grade odds, so it does not monetize recruitment in spirit. Revisit if playtests show it feels coercive.

## 7. Scar Permadeath

- **No interaction.** Losing a Drifter never grants a Beacon, a Tuned Beacon, or pity progress, so there is no incentive to throw Drifters away.
- Unchanged safety nets from `#12`: free emergency Greenhorns whenever living Drifters drop below `3`, and the Drifter Codex memorial.
- Because no money touches Beacons (`#108`), "I paid for a Drifter who died" cannot happen.

## 8. Server Authority & Data Sketch (for handoff)

All rolls and grants happen on Nakama via `sim_core.wasm` (per `#4`). The client only displays results.

| Item | Proposed storage |
| :--- | :--- |
| Standard Beacon balance | Nakama Wallet key `beacon` (earned-only; no paid wallet exists per `#108`). |
| Tuned Beacon balance | Nakama Wallet key `beacon_tuned`. Origin is chosen at use time, so no per-Origin keys. |
| Pity counter | Storage `recruitment/pity` (owner-only read, server write): `{ beacon_pity: int }`. |
| Odds config | Storage `config/recruitment_odds` (public read): grade weights, pity threshold. Used by both the roll and the in-game Odds panel. |
| Roll audit log | Storage `recruitment/rolls` (append, server write): board id, board type, seed, rolled candidates, pity before/after. Supports disclosure audits and support tickets. |
| Co-op Beacon weekly cap | Storage `recruitment/coop_beacon_week`: UTC ISO week + count. |
| Ad re-roll daily cap | Storage `recruitment/ad_reroll_day`: UTC date + count. |

- **RPCs (sketch):** `recruitment_use_beacon { tuned_origin?: OriginId }` returns the new board; `recruitment_ad_reroll { ssv_token }` returns the new free board. Both are idempotent per request id and validate balances, caps, roster capacity and the minor flag on the server.
- The Wallet update, pity write and audit-log append happen in one `MultiUpdate` so a Beacon is never consumed without a board (per [0112](0112-nakama-cross-platform-iap-entitlements-wallet.md) §4).

## 9. Domain Terms for Handoff (GLOSSARY)

- **Drifter Beacon:** an earn-only item that instantly fills the Saloon with a board of `3` visible `2★–3★` candidates from unlocked Origins, bypassing the 24h free-arrival cap.
- **Tuned Beacon:** a rarer Drifter Beacon whose whole board comes from one chosen unlocked Origin.
- **Beacon Pity:** the per-account count of consecutive Beacon boards without a `3★`; at `4`, the next Beacon board guarantees one.
- **Signal Tower** (working name): the Outpost building that slowly produces Drifter Beacons.

## 10. Downstream Impact

| Ticket | Effect |
| :--- | :--- |
| `#114` Live-ops | Weekly objective reset (UTC weekly) grants 1 Beacon; watch uncapped stockpiles at Origin launches; tune earn rates in server config. |
| `#115` Storefront/Saloon prototype | Saloon "Odds" panel (table above), visible pity counter, Beacon and Tuned Beacon counts, Origin picker for Tuned Beacons, ad re-roll button (hidden for minors). No purchase screen for Beacons. |
| `#111` Cosmetics & Origins | Each new Origin's story Expedition should grant a Tuned Beacon for it on first clear. |
| Map `#21` (`#23`/`#24`) | Signal Tower building and the Tuned Beacon conversion research node. |
| Map `#26` (`#28`) | Co-op Beacon chance, at most 1/week, only from borrows that count inside the daily cap. |
