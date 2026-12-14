# Resolution: [Grilling] Live-ops cadence: UTC daily rollover, seasonal frontier events, Origin release cadence & casual-vs-grinder pacing (#114)

- **Parent Map:** [Map: Monetization, Live-Ops & Cross-Platform Commerce Strategy](https://github.com/snackpackgames/ansible/issues/107) (`#107`)
- **Ticket:** [[Grilling] Live-ops cadence: UTC daily rollover, seasonal frontier events, Origin release cadence & casual-vs-grinder pacing](https://github.com/snackpackgames/ansible/issues/114) (`#114`)
- **Resolved:** 2026-12-14
- **Constraints inherited:** [0108 charter](0108-business-model-ethical-monetization-charter.md) (free track + optional paid cosmetic-only track; no FOMO; limited items return later; rewarded ads capped per UTC day, off for minors; tuned for retention, not ARPPU), [0110](0110-drifter-beacon-economy.md) (weekly objectives on the UTC weekly rollover grant `1` Beacon; ad re-roll max `1`/UTC day), [0111](0111-cosmetics-catalog-origin-packs.md) (new Origins debut on a season's free track, then stay evergreen; late paid-track buyers must be able to finish), [0113](0113-pricing-spend-health-entitlement-ux.md) (paid track $4.99; platform seasonal sales only; no countdown offers), `#12` (Saloon `6`/24h free-arrival cap), `#28` (Shared Squad daily co-op cap on the UTC rollover), `#4` (server authority).

---

## Executive Summary

| Area | Locked Decision |
| :--- | :--- |
| **Shared clock** | One Nakama **UTC** clock: daily rollover at 00:00 UTC, weekly rollover Monday 00:00 UTC (ISO week). Saloon free arrivals keep their own rolling 24h cap (`#12`). |
| **Daily reset** | Daily caps (Shared Squad co-op rewards, rewarded ads) **plus 3 Daily Bounties** that grant Scrap/Intel **and season XP**. No login streaks or streak bonuses. |
| **Bounty banking** | Unclaimed Daily Bounties **bank for up to 7 days**. A once-a-week player earns the same season XP as a daily player. |
| **Weekly reset** | Weekly objectives (grant `1` Beacon, `0110`) and the co-op Beacon cap (≤1/week). |
| **Season length** | **8 weeks** (about 6 seasons per year). Free and paid tracks are paced so a casual player finishes both by about **week 6**. |
| **Casual target** | **3–4 sessions × ~15 min per week** finishes the free track by week 6. No bonus for long sessions. |
| **Catch-up** | **Behind-pace XP boost** (×2 season XP while below the expected pace for the current week) and an **Outpost idle cap** (production accumulates while away, up to 48h). |
| **Item return** | Limited season/event cosmetics come back in a yearly **Frontier Archive** season. The return date is shown on the season page. |
| **Origin cadence** | A new Origin **every other season** (about 3 per year). The seasons in between are a themed sector, boss or cosmetic set. |
| **Power creep** | **Sidegrade budget:** every new Origin uses the same **65-point M.I.G.H.T.** budget and adds a role or mechanic, not higher stats; a sim-core balance check runs before release. |
| **Ads** | Stays at **3 per UTC day** (the Saloon ad re-roll counts toward it). Ads **never grant season XP**. |
| **Ops & comms** | Seasons and events are **data in Nakama** (`config/liveops`, start and end times in UTC, checked by the server). In-world **Telegraph** board. Maintenance announced **48h** ahead; no season starts during maintenance. |

---

## 1. The UTC Clock: What Resets When

| Rhythm | Resets | Source |
| :--- | :--- | :--- |
| **Rolling 24h** (per player) | Saloon free arrivals (`6`/24h base; `< 3` living Drifters exempt via emergency Greenhorns) | `#12` |
| **Daily** (00:00 UTC) | Shared Squad co-op reward cap; rewarded-ad cap (`3`, includes the `1` Saloon re-roll); **3 new Daily Bounties** added to the bank | `#28`, `0108` §4, `0110` §6, this ticket |
| **Weekly** (Mon 00:00 UTC) | Weekly objective set (`1` Beacon); co-op Beacon cap (≤1); weekly expected season pace | `0110` §5, this ticket |
| **Season** (8 weeks) | Season track, season XP, season theme/sector/boss | this ticket |
| **Yearly** | Frontier Archive season (returning items) | this ticket |

- Every reset is computed on Nakama from server time (`#4`); the client only displays the next reset time.
- There are **no login streaks, check-in calendars or "come back tomorrow" rewards**.

## 2. Daily Bounties

- Each daily rollover adds **3 Daily Bounties** to the player's bank (e.g. "Complete an Expedition leg", "Win 2 battles", "Lend your Shared Squad"). They are written to be done in normal play, never "log in".
- Rewards: a small amount of `Scrap`/`Intel` and **season XP**. Daily Bounties **never** grant Beacons, Tuned Beacons, Drifters or cosmetics directly (Beacon rates stay as in `0110`).
- **Banking:** up to **7 days** (21 bounties) are kept. Older ones drop off, oldest first. A player who plays once a week can clear the whole week's bank in one sitting, so daily play gives **no XP advantage** over weekly play.
- The bank is shown as a count ("12 bounties waiting"), never as a countdown.

## 3. Seasons (Seasonal Frontier Events)

- **Length:** 8 weeks, back to back, about 6 per year. A season has a theme, usually a themed Star Map sector and an event boss, plus a free track and an optional paid cosmetic track (`0108`, `0111`, $4.99 per `0113`).
- **Pacing:**
  - The tracks are tuned so the **3–4 × 15 min/week** casual player finishes the free track by about **week 6**. That leaves 2 weeks of slack for a late paid-track buyer (`0111` §7) or a missed week.
  - Season XP comes from Daily Bounties, weekly objectives, Expedition progress and battles. **Not from ads** (§7), and not from purchases.
  - Heavy players ("grinders") are not capped. Once both tracks are done, extra XP goes into a repeatable **free** reward (small Scrap/Intel caches) with no extra paid content.
- **Season types** (alternating, §5): an **Origin season** whose centerpiece is a new Origin, earnable on the free track (`0111` §6), and a **frontier season** (themed sector, boss or cosmetic set).
- **Season end:** unclaimed track rewards that the player has already earned are **granted automatically** at the end. No "claim before it's gone" prompts.

## 4. Catch-up & Absence-Friendly Design

- **Behind-pace XP boost:** the server knows the expected track position for each season week. A player below it earns **×2 season XP** until they reach it. This covers mid-season joiners and players returning after a break. The boost is shown as "Catching up: ×2 XP", with no timer.
- **Outpost idle cap:** Outpost production keeps accumulating while the player is away, up to **48h**. Players have no reason to log in just to collect, and short absences cost nothing.
- **Rejected:** a welcome-back cache sized to the time away (not picked; idle cap + XP boost are enough).
- Time keeps passing at the Outpost (core design); nothing at the Outpost decays or is lost while the player is away.

## 5. New Origin Release Cadence & Power Creep

- **Cadence:** a new Origin **every other season**, about **3 per year**. This matches art, rig and balance workload and limits roster growth.
- **Introduction:** debut on the free track of its Origin season, then evergreen: a story Expedition (first clear grants a Tuned Beacon, `0110`) or a $4.99 direct purchase (`0111`, `0113`). Never time-limited or paid-exclusive.
- **Sidegrade budget (guardrail):**
  - Every new Origin uses the same **65-point M.I.G.H.T.** baseline as the launch Origins.
  - It must bring a **new role, mechanic or synergy**, not higher stats.
  - Before release, it passes a **sim-core balance check** (deterministic battle simulations against the launch Origins and the current enemy set). It is not shipped if its win rate is an outlier.
  - Launch Origins (`Cyber-Drifter`, `Signal Mystic`, `Model Y33-H4W`, `Indemnitor`) must stay competitive indefinitely; balance changes for them are buffs or reworks, never stat inflation of new Origins.
- **Beacon stockpiles at launch:** Beacons have no stockpile cap (`0110`), so many Beacons may be spent at an Origin launch. This is accepted; watch it (§8).

## 6. Limited Items Return: Frontier Archive

- Limited **season and event cosmetics** (free or paid track) return in a yearly **Frontier Archive** season, whose track carries a rotating selection of past items, and in the direct store after it.
- Each season page states, plainly, "These items return in the Frontier Archive (year N)".
- **Not affected:** Origins (always evergreen, §5) and prestige items (earn-only by the feat, never on any track, `0111` §5).
- Charter fit (`0108` §3.3): items are never gone for good; the cost is a wait of up to a year, which is disclosed upfront.

## 7. Rewarded Ads in the Live-ops Loop

- The cap **stays at 3 per UTC day** (`0108` §4). The Saloon ad re-roll (max `1`/day, `0110` §6) counts toward the 3.
- Ads give small Scrap/Intel or the Saloon re-roll only. **Never season XP**, so the free track never requires ads, and minors and unknown ages (who get no ads) progress at the same speed.

## 8. Ops, Remote Config & Comms

- **Remote config:** seasons, events, Daily Bounty pools, XP curves, the pace table, Frontier Archive contents and the ad cap are stored in Nakama (`config/liveops`, public read, server write). Each season has `starts_at`/`ends_at` in UTC; the server decides what is active. Turning an event on or off needs **no client release**; only new art/assets need one, shipped ahead of time and enabled by config.
- **Telegraph board:** an in-world board at the Outpost lists the current season, upcoming events, the next reset times and each item's return date. No "ends soon" banners, no offer placements (`0113` §5).
- **Maintenance:** announced on the Telegraph board **48h** ahead; no season starts or ends inside a maintenance window. If downtime falls inside a season, the season end may be extended by the length of the downtime, never shortened.
- **Push notifications:** none for live-ops in this decision (not picked).
- **Monitor (inputs to analytics, map fog):** track completion rate by week, the share of players using catch-up, bounty bank sizes, Beacon spend spikes at Origin launches, and new-Origin win rates.

## 9. Data Sketch (for handoff)

| Item | Storage / RPC |
| :--- | :--- |
| Live-ops schedule & tuning | `config/liveops` (public read): seasons, events, bounty pools, XP curves, pace table, ad cap |
| Player season progress | `liveops/season/<season_id>` (owner read, server write): XP, claimed tiers, paid-track flag (from entitlement) |
| Daily Bounty bank | `liveops/bounties` (owner read, server write): up to 21 entries with issue date |
| Outpost idle accumulator | existing Outpost state + `last_collected_at`, capped at 48h |
| RPCs | `liveops_state_get`, `bounty_complete { bounty_id }` (server-verified from game events), `season_claim { tier }`, end-of-season auto-grant job |

- XP from Daily Bounties is granted only when the server verifies the matching game event (Expedition, battle or lend result).

## 10. Domain Terms for Handoff (GLOSSARY)

- **Season:** an 8-week live-ops period with a theme, a free track and an optional paid cosmetic track.
- **Origin Season / Frontier Season:** a season that debuts a new Origin / a season built on a themed sector, boss or cosmetic set.
- **Daily Bounty:** one of 3 small tasks added each UTC day, banked up to 7 days, granting Scrap/Intel and season XP.
- **Catch-up Boost:** ×2 season XP while a player is below the expected pace for the season week.
- **Frontier Archive:** the yearly season where past limited cosmetics return.
- **Telegraph:** the in-world Outpost board for live-ops news, reset times and item return dates.
- **Sidegrade Budget:** the rule that new Origins use the 65-point M.I.G.H.T. baseline and add roles or mechanics, not stats.

## 11. Downstream Impact

| Ticket | Effect |
| :--- | :--- |
| `#115` Storefront prototype | The season page shows the paid track ($4.99) next to the free track with each item's return date (Frontier Archive), with no countdown. The ad button shows "x/3 today". Optional: a Telegraph board mock-up. |
| Map `#26` (`#28`) | "Lend your Shared Squad" appears as a Daily Bounty type; only lends inside the daily cap count. |
| sim-core | Add a balance-check harness for new Origins (batch deterministic battles vs. launch Origins). |
| Map `#107` handoff | Live-ops ADR + plan for `config/liveops`, bounty bank, season progress, catch-up boost, auto-grant job; GLOSSARY terms above. |
| Map `#107` fog | Telemetry for live-ops health (§8 "Monitor" list) is still not yet specified. |

## 12. Open Follow-ups (not blocking)

- Exact XP curve and pace table after soft-launch data.
- Daily Bounty pool content per season.
- Which past items each Frontier Archive season carries, and whether the Archive track also has a free and paid split.
