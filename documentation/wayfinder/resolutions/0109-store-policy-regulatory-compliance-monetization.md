# Resolution: [Research] Store policy & regulatory compliance for paid randomized items, odds disclosure, age ratings, and web payments (#109)

- **Parent Map:** [Map: Monetization, Live-Ops & Cross-Platform Commerce Strategy](https://github.com/snackpackgames/ansible/issues/107) (`#107`)
- **Ticket:** [[Research] Store policy & regulatory compliance for paid randomized items, odds disclosure, age ratings, and web payments](https://github.com/snackpackgames/ansible/issues/109) (`#109`)
- **Resolved:** 2026-12-12

> **Not legal advice.** This is an engineering and design research summary to frame `#107` grilling decisions. Before launch, have counsel confirm it for each launch market.

**How sure each claim is.** Every claim carries one of three tags.

| Tag | Meaning |
|---|---|
| **[P]** | Read directly from the primary source during this research (for example `developer.apple.com`). |
| **[S]** | Confirmed through search results that quote or summarize the primary source (regulator, court, or official newsroom pages, or reputable law-firm and trade-press reporting). The primary page could not be fetched from this sandbox because `support.google.com`, `play.google.com`, `apple.com`, `commission.europa.eu`, and several press hosts were blocked by network policy. |
| **[U]** | Unverified, or sources conflict. Do not rely on it without checking. |

---

## Executive Summary

| Area | Finding | Changed 2024–2026? | Ansible implication |
|---|---|---|---|
| **Store odds disclosure** | Apple 3.1.1 and Google Play Payments policy both require odds for paid randomized items to be shown **before purchase**. | No (Apple 2017, Google 2019) | Show odds for every Beacon type, on every platform including Web/Desktop. |
| **Paid random items reclassified upward** | **PEGI**: paid random items now default to **PEGI 16**, for new submissions from June 2026 and for existing digital titles re-rated through Oct 2026. **Australia**: paid chance-based purchases mean a minimum **M** rating (since 22 Sep 2024). **Apple**: questionnaire answer "Loot boxes" means a minimum **9+**, and **16+ in Australia**. | **Yes** | Purchasable randomized Beacons put a **PEGI 16** floor on Ansible in Europe (via IARC on Google Play too). That likely raises the rating above what the content alone would earn. |
| **Bans for minors** | **Brazil** (Law 15.211/2025 "ECA Digital", in force 17 Mar 2026; sanctions from about Nov 2026): no loot boxes in games likely to be accessed by minors, unless an age gate or a loot-box-free version exists. **EU Digital Fairness Act** proposal (11 Nov 2026): **ban paid loot boxes and pay-to-win/pay-to-progress for minors**, require odds and an off switch for adults, and require real-money value for virtual currency. Still a proposal. | **Yes** | Design paid Beacons so they can be **turned off per user (minor) and per region** without breaking progression. |
| **Outright paid loot-box ban** | **Belgium** (Gaming Commission, 2018) treats paid loot boxes as illegal games of chance, with no cash-out needed. Enforcement is uneven but the risk is real. | No (2025 court activity [U]) | Geo-disable *purchasing* Beacons (directly or with paid currency) for BE. |
| **Odds-law jurisdictions** | **China** (odds disclosure since 2017; Dec 2023 draft restrictions pulled Jan 2024). **South Korea** (statutory odds disclosure since **22 Mar 2024**; **punitive damages up to 3×** and burden-of-proof shift since **1 Aug 2025**). **Japan** (*kompu gacha* banned since 1 Jul 2012). | **Yes** (KR) | Server-authoritative published odds that match the RNG exactly. Never use "collect-the-set" rewards that are themselves gated on paid draws. |
| **US enforcement** | **FTC v. HoYoverse** (Jan 2025, $20M): no loot boxes to under-16s without parental consent, honest odds, real-money cost, a direct-purchase option. **NY AG v. Valve** (filed 25 Feb 2026): loot boxes plus tradeable/cash-out items treated as illegal gambling. | **Yes** | Ansible has no trading (`#26`), which removes the "prize of value" leg in most of the US, UK, and NL. Still copy the FTC order's disclosures as the baseline. |
| **Age assurance & kids privacy** | COPPA amended (effective 23 Jun 2025, compliance **22 Apr 2026**). UK Children's Code. GDPR Art 8 sets parental-consent ages of 13–16. Texas SB 2420 app-store age law: enjoined 23 Dec 2025, then the injunction was stayed by the 5th Cir. [S]. Apple **Declared Age Range** API. | **Yes** | Do not target under-13s. Get an age signal at account creation. Ship a "minor mode" with no paid random items. |
| **Web/Desktop payments** | Merchant-of-record (MoR) options: **Stripe Managed Payments** (+3.5% on top of Stripe processing), **Paddle** (5% + 50¢), **Xsolla** (from 5% + processing), Lemon Squeezy (Stripe-owned). **Steam** requires Steam Wallet / MicroTxn for in-game purchases in the Steam build. | Yes (Stripe MoR is new) | Web uses an MoR. A Steam build must use Steam MicroTxn. Nakama is the ledger for all of them. |
| **Cross-platform consumption** | Apple 3.1.3(b): items bought elsewhere (including **consumables**) may be used on iOS **only if they are also sold as IAP** in the app. Google Play allows multi-platform access similarly [S]. | No | A single Nakama wallet works, but every purchasable SKU must also exist as native IAP on iOS and Android. |
| **Anti-steering (US)** | Apple: since **1 May 2025**, US-storefront apps may include buttons/links to web purchase with no entitlement (court order). 9th Cir. upheld contempt but allowed some commission on remand. **SCOTUS granted cert 30 Jun 2026**; commission level unresolved. Google US: external links/alt billing allowed since Oct 2025; **service fees started 1 Oct 2026** [S]; rates and download fees conflict [U]. | **Yes, volatile** | Build web-checkout link-outs behind a per-storefront config flag. Do not hard-code fee assumptions. |
| **Anti-steering (EU DMA)** | Apple's single EU terms (signed from 18 Aug 2026, **effective 1 Oct 2026**): IAP 26%/15%, alternative processing 20%/10%, link-out 15%/10% (7-day attribution). **Parental gate for under-18s** on alternative payments and link-outs. **No link-outs for under-13s**. | **Yes** | EU link-out is allowed but must be age-gated. Under-13 users must not see web purchase links. |
| **EU consumer law** | CPC Network **Key Principles on in-game virtual currencies (21 Mar 2025)**: show real-money prices, no obscuring through currency layering or forced leftover bundles, protect minors. CRD Art 16(m): right of withdrawal is lost only with express consent plus acknowledgment. | **Yes** (2025) | Always show the € price next to currency prices. Sell currency packs that match item prices. Capture withdrawal-waiver consent at checkout. |

---

## 1. Randomized Paid Items & Odds Disclosure

### 1.1 Store rules

- **Apple App Store Review Guideline 3.1.1 [P]:** *"Apps offering 'loot boxes' or other mechanisms that provide randomized virtual items for purchase must disclose the odds of receiving each type of item to customers prior to purchase."* ([App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)). Related 3.1.1 text [P]:
  - Unlocking in-game currency or content **must use IAP**. "Apps may not use their own mechanisms to unlock content", which bans redeem codes, QR codes, and similar.
  - *"Any credits or in-game currencies purchased via in-app purchase may not expire."*
  - Gifts *"may only be refunded to the original purchaser and may not be exchanged."*
- **Google Play Payments policy [S]:** *"Apps offering mechanisms to receive randomized virtual items from a purchase (i.e. 'loot boxes') must clearly disclose the odds of receiving those items in advance of purchase."* Added May 2019 ([Fenwick summary](https://fenwick.com/insights/publications/google-play-now-requires-disclosure-of-loot-box-odds); live policy at [support.google.com/…/9858738](https://support.google.com/googleplay/android-developer/answer/9858738) could not be fetched here).
- **Steam [U]:** No Steamworks rule requiring odds disclosure was found. Valve's legal exposure is the NY AG suit (§1.3).
- **Comparable platform precedent [S]:** Xbox Game Studios and Roblox both require numerical odds per item category ([Roblox paid random items policy](https://create.roblox.com/docs/en-us/production/monetization/paid-random-items)).

**Scope question for `#110`.** The store rules say "randomized virtual items for purchase". A Drifter Beacon bought with real money, or with currency bought with real money, is plainly in scope. An **earned-only** Beacon (never sold, not buyable with paid currency) is outside the store rules and outside most statutes. That holds only if earned and paid stock are truly separate. Nakama should keep separate ledger entries, or adopt a "taint" rule where any Beacon ever acquired with paid value counts as paid.

### 1.2 Jurisdictional rules

| Jurisdiction | Rule | Status / date | Tag |
|---|---|---|---|
| **Belgium** | The Gaming Commission (Apr 2018) found paid loot boxes are games of chance under the Gambling Act. Operating them without a licence risks fines and prison. Cash-out is **not** required. Publishers (EA, Blizzard, Valve, Nintendo) withdrew or changed products. Research found most top-grossing iOS games still sold loot boxes in BE, so enforcement is weak. | In force since 2018. A Jan 2025 Antwerp court matter involving Apple was reported. | [S] ([Taylor Wessing, Mar 2025](https://www.taylorwessing.com/en/insights-and-events/insights/2025/03/an-iphone-a-gambling-problem-and-the-loot-box-debate)); 2025 case details [U] |
| **Netherlands** | The Ksa enforced against loot boxes with **transferable/cash-out** items (2018). The Raad van State (Council of State, Mar 2022) overturned the EA FIFA penalty and held those packs were not a separate game of chance. The Dutch government has since pushed for EU-level restrictions. | No national ban today. | [S] ([PC Gamer](https://pcgamer.com/the-netherlands-moves-toward-an-outright-loot-box-ban)); exact 2025–26 bill status [U] |
| **China** | Odds disclosure for paid random draws has been required since 2017 (Ministry of Culture rules). The Dec 2023 NPPA *draft* online-game measures (minors' draw ban, direct-purchase option, spending caps) were removed from the NPPA site on 23 Jan 2024. | Odds rule in force. Draft withdrawn. Pity caps and draw caps are not confirmed as law. | [S] ([Xiao, compliance study](https://durham-repository.worktribe.com/output/1238986/gaming-the-system-suboptimal-compliance-with-loot-box-probability-disclosure-regulations-in-china); [GamesRadar on withdrawal](https://www.gamesradar.com/china-seemingly-drops-proposed-gaming-restrictions-that-could-have-had-worldwide-implications-for-loot-boxes-microtransactions-and-daily-log-in-bonuses)); pity-cap mandate [U] |
| **South Korea** | The Game Industry Promotion Act amendment makes probability disclosure of paid random items **statutory from 22 Mar 2024**. Odds must be shown in-game, on the website, and in ads. A Jan 2025 amendment, **effective 1 Aug 2025**, shifts the burden of proof to the company and allows **up to 3× punitive damages** for intentional violations. A bill for revenue-based fines (up to 3% of sales, capped at ₩1bn) was introduced 23 Sep 2025. | In force. Fine bill pending [U]. | [S] ([Asiae, Jan 2025](https://www.asiae.co.kr/en/article/2025012111373991578); [Legal500 / Yoon & Yang](https://www.legal500.com/developments/thought-leadership/punitive-damages-and-other-special-legal-provisions-for-litigation-concerning-probability-based-game-items/); [Inven Global](https://www.invenglobal.com/articles/20244/loot-box-crackdown-south-korea-eyes-revenue-penalties-for-probability-disclosure-breaches)) |
| **Japan** | The Consumer Affairs Agency declared *kompu gacha* ("complete gacha": a reward for collecting a set of paid random draws) illegal under the Act against Unjustifiable Premiums and Misleading Representations, effective **1 Jul 2012**. Ordinary gacha is legal, with industry self-regulatory odds disclosure (JOGA guidelines). | In force. JOGA text not verified. | [S] ([Bloomberg 2012](https://www.bloomberg.com/news/articles/2012-05-18/japan-consumer-agency-says-complete-gacha-game-feature-illegal); [Monolith Law](https://monolith.law/en/general-corporate/game-random-complete-illegal)) |
| **UK** | No gambling-law change (DCMS 2022 response). The industry-led **Ukie / DCMS Technical Working Group principles (18 Jul 2023)** set out: odds disclosure, parental-control controls, and no loot-box purchases for under-18s without parental consent. DCMS commissioned independent research (PUBLIC, 2024) into whether they work. Findings and next steps were not located. | Voluntary, under review. | [S] ([GOV.UK update](https://www.gov.uk/guidance/loot-boxes-in-video-games-update-on-improvements-to-industry-led-protections); [GOV.UK research](https://www.gov.uk/guidance/loot-boxes-independent-research-into-industry-led-principles)); evaluation outcome [U] |
| **EU (current)** | No EU gambling harmonisation. Consumer law (UCPD, CRD) applies. See §5 for the CPC Key Principles. | — | [S] |
| **EU (proposed DFA)** | The **Digital Fairness Act** proposal (COM(2026) 1100, **11 Nov 2026**) would make several changes. *Paid variable reward systems* (paid randomized rewards) must disclose item types and odds and give adults an effective off switch. They are **prohibited for minors**, as are **pay-to-win / pay-to-progress** mechanics. Paid virtual currency must show monetary value, and for products likely used by minors it is disabled by default and needs parental approval. Reported to apply **12 months after entry into force**. | **Proposal only.** Parliament and Council not started or unknown. | [S] ([Pinsent Masons](https://www.pinsentmasons.com/out-law/analysis/digital-fairness-act-proposal-puts-video-game-monetisation-models-in-focus); [Chambers](https://chambers.com/articles/the-proposed-digital-fairness-act-what-video-game-companies-should-watch-out-for); [Game Developer](https://www.gamedeveloper.com/business/european-union-proposes-digital-fairness-act-which-could-have-major-effects-on-game-development)); article numbering [U] |
| **Brazil** | **Law 15.211/2025 ("ECA Digital")**, signed Sep 2025, **in force 17 Mar 2026**, regulated by Decree 12.880/2026 (18 Mar 2026). Loot boxes are prohibited in games aimed at, or likely to be accessed by, children and adolescents. Compliance paths: effective age verification that blocks minors, a loot-box-free version for minors, or loot boxes disabled by default (which waives age verification). Administrative sanctions from about Nov 2026. Formal enforcement from Jan 2027. | **In force.** | [S] ([Baker McKenzie, Mar 2026](https://www.bakermckenzie.com/en/insight/publications/2026/03/brazil-regulates-the-children-and-adolescents-online-safety-act); [Mayer Brown, Apr 2026](https://www.mayerbrown.com/en/insights/publications/2026/04/enforcement-of-brazils-eca-digital-introduces-new-obligations-for-companies); [IAPP](https://iapp.org/news/a/brazil-s-digital-eca-rethinking-monetization-and-design-in-games)) |
| **Australia** | From **22 Sep 2024**, games with "in-game purchases linked to elements of chance" (paid loot boxes) get a **mandatory minimum M** classification. Games with **simulated gambling** (casino-style) get a minimum **R18+**. This applies to games classified from that date, including IARC-rated digital games. A 2026 parliamentary-inquiry submission urges R18+ for loot boxes. That is not enacted. | **In force.** | [S] ([Classification.gov.au](https://www.classification.gov.au/classification-ratings/new-classifications-for-gambling-content-video-games); [factsheet PDF](https://classification.gov.au/sites/default/files/documents/factsheet-new-mandatory-classifications-for-gambling-like-content-in-video-games.pdf)) |

### 1.3 US enforcement signals (no federal loot-box statute)

- **FTC v. Cognosphere/HoYoverse (Genshin Impact), Jan 2025 [S].** $20M settlement covering COPPA plus deceptive loot-box practices. The order:
  - bars selling loot boxes to **under-16s without parental consent**;
  - requires disclosure of odds and **real-money exchange rates** for virtual currency;
  - requires a **direct cash purchase option** for loot-box content.

  The FTC said currency layering "obscure[s] the true amount of money that players are spending". ([FTC business blog](https://ftc.gov/business-guidance/blog/2025/01/level-tips-businesses-ftcs-settlement-genshin-impact-developer-hoyoverse)). Court entry of the order was not confirmed [U].
- **New York AG v. Valve, filed 25 Feb 2026 [S].** Alleges that loot boxes in CS2, Dota 2, and TF2, combined with **tradeable, cash-convertible items**, are illegal gambling under the NY constitution and penal law ([NY AG press release](https://ag.ny.gov/press-release/2026/attorney-general-james-sues-game-developer-promoting-illegal-gambling-through)). Ansible already rules out trading (`#26`). Most US, UK, and Dutch gambling tests need a "prize of value", so keeping Drifters non-transferable and non-cashable is a major legal moat. Belgium is the exception.

---

## 2. Age Ratings, Labels & Minors

### 2.1 Rating-system labels

| System | Paid random items treatment | Tag |
|---|---|---|
| **ESRB** (US/CA) | Interactive element **"In-Game Purchases (Includes Random Items)"** (Apr 2020). It covers loot boxes, gacha, and packs bought with real money **or with in-game currency purchasable with real money**. It replaces the plain "In-Game Purchases" label even when other purchases exist. It does not by itself raise the age category. ([ESRB](https://www.esrb.org/news/in-game-purchases-includes-random-items/)) | [S] |
| **IARC** (Google Play, Microsoft Store, Nintendo eShop digital, and others) | Uses the same descriptor, mapped to each regional board (ESRB, PEGI, USK, ClassInd, ACB). A 2023 study found many Google Play loot-box games lacked the label because only titles rated after Feb 2022 needed it ([Royal Society Open Science](https://eprints.whiterose.ac.uk/198224/1/rsos.230270.pdf)). | [S] |
| **PEGI** (Europe) | **Changed 2026.** Criteria announced 12 Mar 2026, applying to new submissions from **June 2026**. **Paid random items default to PEGI 16, with PEGI 18 possible.** Time- or quantity-limited offers mean at least PEGI 12. Existing digital titles were re-rated to "PEGI 16 – Paid random items" progressively through Oct 2026, across both Classic and IARC routes. ([PocketGamer.biz](https://www.pocketgamer.biz/games-with-loot-boxes-receive-updated-pegi-16-rating-for-paid-random-items/); [Wikipedia: PEGI](https://en.wikipedia.org/wiki/PEGI)) | [S]; exact June vs July date and "default vs mandatory" wording [U] |
| **Australia (ACB/IARC)** | Minimum **M** for chance-based purchases since 22 Sep 2024 (§1.2). | [S] |
| **Apple App Store** | New tiers **4+/9+/13+/16+/18+** (announced 24 Jul 2025; questionnaire responses required by **31 Jan 2026**). Under "Chance-Based Activities": **Loot boxes means 9+** (**16+ in Australia**). Simulated gambling: infrequent means 13+, frequent means 18+ (Australia R18+). Contests: frequent means 13+. New "In-App Controls" questions cover parental controls and age assurance. Further descriptors arrived on 16 Nov 2026 (e.g. Shared Location). A Social Media descriptor (minimum 13+) was added Jul–Sep 2026. ([Apple news](https://developer.apple.com/news/?id=ks775ehf); [Age ratings values & definitions](https://developer.apple.com/help/app-store-connect/reference/age-ratings-values-and-definitions); [Nov 2026 descriptors](https://developer.apple.com/news/?id=yxkh08us)) | [P] (tiers, loot-box mapping); Nov 2026 list [S] |

**Shared Squad and the social descriptors.** Shared Squad publishing and friends features may trigger Apple's Social Media descriptor. That descriptor carries a 13+ floor if Ansible has user-to-user communication or profiles. Its exact criteria were not verified [U].

### 2.2 Minors, privacy & parental consent

- **COPPA (US, under 13) [S].** The amended Rule took effect **23 Jun 2025**, with compliance by **22 Apr 2026** ([Federal Register](https://www.federalregister.gov/documents/2025/04/22/2025-05904/childrens-online-privacy-protection-rule)). Changes include separate verifiable parental consent for third-party disclosure (e.g., ad SDKs), data-retention policies, and a broader definition of "personal information". An FTC policy statement (25 Feb 2026) eases enforcement for data collected solely for age verification [S]. A Western, PEGI-16-leaning game is unlikely to be "directed to children". The FTC's "mixed audience" doctrine still applies if the art style or marketing appeals to kids.
- **GDPR Art 8 (EU) [S].** The age of digital consent for information-society services ranges from 13 to 16 depending on the member state. Below it, processing that relies on consent needs parental authorization.
- **UK Age-Appropriate Design Code (Children's Code) [S].** Applies to services *likely to be accessed* by under-18s. Requires high-privacy defaults, no nudge techniques, and data minimisation. The UK Online Safety Act's child-safety and age-assurance duties have been in force since **25 Jul 2025** and apply to user-to-user features. Whether Shared Squad counts as "user-to-user content" depends on whether free-text (names, bios, chat) is shared [U].
- **US state app-store age laws [S].** **Texas SB 2420** (App Store Accountability Act) requires app stores to verify age and get parental consent for minors' downloads and **purchases**. Developers must use the store's age/consent signals. It was preliminarily **enjoined 23 Dec 2025**, then the **5th Circuit stayed the injunction**, so the law is in effect per MoFo (updated 10 Jun 2026) ([MoFo](https://www.mofo.com/resources/insights/251111-texas-targets-app-stores-with-new-accountability-law)). Utah and Louisiana have similar laws [U]. Apple ships the **Declared Age Range** API, and Google has a Play Age Signals API [U], as the compliance hooks.
- **Store payment flows for minors [P/S].** Apple's EU terms require a **parental gate for under-18s** before alternative-payment or link-out purchases, and **ban link-outs for under-13s** (§4.3). Apple Kids-category apps cannot show purchases or links outside a parental gate (Guideline 1.3 [P]). Ansible should **not** enter the Kids category or Google Play Families.

---

## 3. Web & Desktop Payments

### 3.1 Merchant-of-record vs payment processor

A **payment processor** (plain Stripe, Adyen) leaves Snack Pack Games as the seller of record. Snack Pack Games then registers and remits for VAT/GST in the EU (via OSS), UK, AU, NO, and others, handles US state sales tax on digital goods where nexus exists, and owns chargebacks, consumer-law notices, and refunds. A **merchant of record (MoR)** resells to the consumer and takes on tax registration, filing, and much of the compliance burden, for a higher fee. For a small studio selling worldwide from launch, an MoR is the default recommendation.

| Option | Model | Headline fee | Notes | Tag |
|---|---|---|---|---|
| **Stripe (Checkout + Stripe Tax)** | Processor | Standard card fees plus Stripe Tax | You remain the seller. Stripe Tax calculates; you register and file. | [S] |
| **Stripe Managed Payments** | **MoR** | **+3.5%** per transaction on top of standard Stripe processing | Tax in 80+ countries, fraud, disputes. **Checkout / Payment Links only**. No Connect. Launch date not verified. ([Stripe pricing](https://stripe.com/managed-payments/pricing); [docs](https://docs.stripe.com/payments/managed-payments)) | [S]; launch date [U] |
| **Lemon Squeezy** | MoR | ~5% + 50¢ | Acquired by Stripe (2024). Overlaps with Managed Payments; long-term roadmap unclear. | [U] |
| **Paddle** | MoR | **5% + 50¢**, $20 per chargeback, monthly payout | SaaS-centric. Has a web-to-app / mobile web-shop push. Check its acceptable-use policy on virtual currency and gacha before signing. ([Paddle pricing](https://paddle.com/pricing)) | [S]; AUP on gacha [U] |
| **Xsolla** | MoR (games-specialist) | "From 5%" plus processing | Web Shop for mobile, iOS buy buttons / link-outs, 1,000+ local payment methods, 200+ geographies, built for game currency and catalog SKUs ([Xsolla Web Shop](https://xsolla.com/solution/web-shop-for-mobile-games); [Xsolla MoR](https://xsolla.com/merchant-of-record)) | [S]; rate card [U] |
| **itch.io** | Marketplace (default "itch collects" acts as seller for tax) | Open revenue share (developer-set, default 10%) | Fits paid Desktop/Web builds. It is **not** an in-game microtransaction or currency platform. | [U] (not re-verified) |
| **Steam** | Storefront plus **Steam Wallet / MicroTxn** | Revenue share 30% (25%/20% at higher tiers) | Official docs: for in-game purchases *"you'll need to use the microtransaction API so Steam customers can only make purchases from the Steam Wallet"* ([Steamworks Microtransactions](https://partner.steamgames.com/doc/features/microtransactions)). Review rule (forum-quoted): product "must use Steam Wallet for any in-game transactions". Valve onboarding also bars content that breaches payment-processor or card-network rules [S]. | [S] |

**Tax and payment-rule notes**

- **EU/UK VAT on in-game currency:** destination-based VAT. An MoR or app store remits it. With a processor you need EU OSS and UK VAT registrations from the first sale. There is no small-seller threshold for non-EU sellers.
- **App stores are the MoR** for IAP on iOS and Google Play, so tax there is handled.
- **Steam build:** if a Desktop build ships on Steam, Beacons and cosmetics in that build must go through Steam MicroTxn. A Nakama wallet can still be the source of truth, with Steam as just another receipt source. The Steam client must not link to the web shop [S; exact review text U].

---

## 4. Cross-Platform Purchase Rules & Anti-Steering

### 4.1 Consuming value bought elsewhere

- **Apple 3.1.3(b) Multiplatform Services [P].** *"Apps that operate across multiple platforms may allow users to access content, subscriptions, or features they have acquired in your app on other platforms or your web site, **including consumable items in multi-platform games, provided those items are also available as in-app purchases within the app**."* So a Nakama wallet holding Scrip/Beacons bought on Web, Steam, or Android can be spent on iOS, **provided** the same items (or currency packs) are also sold as iOS IAP.
- **Apple 3.1.3 intro [P].** Outside the US storefront and the 3.1.1(a)/3.1.3(a) exceptions, apps *"cannot, within the app, encourage users to use a purchasing method other than in-app purchase"*. Out-of-app communications (email, website) are always allowed.
- **Google Play [S].** Payments policy requires Play Billing for in-app digital purchases. Content bought elsewhere may be consumed in-app. Steering is governed by the US, EEA, and other alternative-billing programs. Not fetched here [U for exact text].

### 4.2 United States

- **Apple [P/S].** After the **30 Apr 2025** Epic v. Apple contempt order, Apple updated the guidelines on **1 May 2025**. On the **US storefront** there is no prohibition on *"buttons, external links, or other calls to action"*, and no entitlement is needed ([Guidelines 3.1.1(a)](https://developer.apple.com/app-store/review/guidelines/) [P]; [9to5Mac](https://9to5mac.com/2025/05/01/apple-app-store-guidelines-external-links/) [S]). The court barred commission on link-outs. The **9th Circuit affirmed the contempt finding but reversed the zero-commission bar** as punitive and remanded the commission question ([Cravath](https://www.cravath.com/news-insights/epic-games-ninth-circuit-win-affirming-civil-contempt-finding.html) [S]; decision date reported as Dec 2025 [U]). The **Supreme Court granted certiorari on 30 Jun 2026** (No. 25-1311) ([IPWatchdog](https://ipwatchdog.com/2026/06/30/high-court-grants-cert-in-apples-challenge-to-ninth-circuit-contempt-ruling-in-app-store-dispute/) [S]). Argument is reported for Jan 2027 [U]. **Current state:** US link-outs are allowed. Any future commission on them is unresolved.
- **Google [S].** The Epic v. Google injunction took effect after SCOTUS denied a stay on 6 Oct 2025. US developers may link out and use alternative billing. A Nov 2025 Epic–Google settlement proposed 9%/20% caps. Google announced a new fee structure for US/EEA/UK in Mar 2026 (reported as 20% IAP / 10% subscriptions, plus 5% for Play Billing). Epic and Google later withdrew the injunction-modification motion (Jul 2026). Google's **22 Jul 2026** notice required enrolled US developers to **report and pay service fees on external-link and alternative-billing transactions from 1 Oct 2026**. Reported per-install fees for external-content links ($3.65 per game install) and their start date (1 Dec 2026 vs 1 Feb 2027) **conflict [U]**. ([Play Console help 15582165](https://support.google.com/googleplay/android-developer/answer/15582165); [Neonpay](https://www.neonpay.com/blog/google-plays-new-u.s.-billing-linking-policies-what-game-developers-need-to-know); [Stash](https://www.stash.gg/blog/googles-lower-fees-announcement-june-2026-whats-really-going-on-and-what-us-developers-should-do)). **Treat Google US economics as volatile and recheck at implementation time.**

### 4.3 European Union (DMA)

**Apple's single EU business terms** (DPLA Attachment 14, published **18 Aug 2026**, **effective 1 Oct 2026**) replace the Alternative Terms Addendum and the EU External Purchase Link addendum [P] ([Apple: DMA and apps in the EU](https://developer.apple.com/support/dma-and-apps-in-the-eu/)).

- **Commission rates:**
  - IAP: **26%**, or 15% for Small Business Program members and subscriptions after year 1.
  - In-app alternative processing: **20%** (10%).
  - Out-of-app offers with an actionable link: **15%** (10%) on sales **within 7 days** of the tap.
- **Fees removed and replaced:** the Core Technology Fee, Initial Acquisition Fee, and Store Services Fee are gone. A **5% Core Technology Commission** applies to apps distributed outside the App Store.
- **12-month lock:** payment-option choices must be kept for 12 months.
- **Minors:**
  - Under 13: **no out-of-app offers**, and alternative payments sit behind a parental gate.
  - 13–17: alternative payments **and** link-outs must sit behind a parental gate.
  - Where a storefront's consent age is above 13 (e.g. 16), the same protections apply at that age.
- **Developer duties:** with alternative processing, the developer collects and remits tax and reports monthly.

**Google EEA [U].** User-choice and alternative billing and external offers programs exist under the DMA. Current rates were not re-verified.

### 4.4 What "buy on web, use on iOS" may look like

1. **Always allowed (all storefronts):** a web shop exists. The player logs into the same Nakama account. Purchased currency or entitlements appear in-app. The app says nothing about the web shop outside the US and EU programs. Email/marketing outside the app is OK. The same SKUs must also be sold via IAP (3.1.3(b)).
2. **US storefront:** an in-app button or link to the web shop is allowed with no entitlement. Commission status is pending SCOTUS and remand. Kids-category restrictions still apply.
3. **EU storefront:** an actionable link-out is allowed under the Oct 2026 terms. 15%/10% commission applies on 7-day-attributed sales. Parental gate under 18. **Hidden under 13** (or the higher national consent age).
4. **Elsewhere:** no in-app steering, unless a specific StoreKit External Purchase Link entitlement applies for that storefront (e.g., KR, NL dating, JP under the MSCA [U]).

---

## 5. Consumer Law: Virtual Currencies, Pricing & Refunds

### 5.1 EU CPC Network Key Principles on in-game virtual currencies (21 Mar 2025) [S]

The ticket said "2024". The Key Principles were actually adopted **21 March 2025**, after the CPC action against Star Stable and a BEUC complaint (Sep 2024). The Commission held follow-up stakeholder talks in Jun 2025. They are **non-binding** but state how national authorities will enforce the UCPD, CRD, and UCTD ([Linklaters](https://techinsights.linklaters.com/post/102k6t4/game-changer-eu-introduces-consumer-protection-guidance-for-in-game-virtual-curr); [Bird & Bird](https://twobirds.com/en/insights/2025/european-move-towards-protecting-users-from-harmful-practices-in-video-games-eu-consumer-protection); [Arthur Cox](https://www.arthurcox.com/insights/eu-consumer-protection-new-principles-for-virtual-currencies-in-video-games/)). Summarised:

1. **Price transparency:** show the real-money price (in the consumer's currency) of items priced in virtual currency, alongside the currency price.
2. **No obscuring cost:** avoid intermediate currencies or multi-currency layering that disguises spend. Avoid forcing purchase of more currency than needed ("leftover" or forced bundles). Currency is a purchase of a product, not a mere payment step.
3. **Pre-contract information:** CRD information applies to currency purchases.
4. **No unfair practices:** no aggressive or pressuring design (fake scarcity, countdowns, exploiting biases).
5. **Vulnerability, especially minors:** design must account for minors and vulnerable users. Do not directly exhort children to buy.
6. **Withdrawal rights:** respect them and inform properly.
7. **Clear terms:** no unfair terms (e.g., unilateral currency devaluation or expiry).

Exact numbering and wording come from secondary summaries [U]. The underlying law (UCPD Annex I No. 28 "direct exhortation to children", CRD, UCTD) is binding.

### 5.2 Right of withdrawal & refunds

- **EU Consumer Rights Directive 2011/83/EU, Art 16(m)** (as amended by 2019/2161) [S]. For digital content not on a tangible medium, the 14-day withdrawal right is lost only if:
  - (i) performance started with the consumer's **prior express consent**;
  - (ii) the consumer **acknowledged** losing the right;
  - (iii) the trader gave a **confirmation** on a durable medium.

  Without this, the consumer can withdraw and owes nothing. The UK equivalent is the Consumer Contracts Regulations 2013 reg 37 [S]. Digital Content Directive 2019/770 conformity remedies also apply (e.g., items lost to a bug).
- **App stores** run their own refund flows (Apple via reportaproblem; Google Play automatic within about 48h, then developer discretion). Nakama must handle **refund/revocation notifications** (Apple App Store Server Notifications `REFUND`; Google voided purchases) and claw back or flag consumed value.
- **Web MoR:** the MoR usually handles the withdrawal-waiver checkbox and refunds, but Nakama still has to handle revocation webhooks.

---

## 6. What this means for Ansible

| # | Finding | Constrains | Recommended constraint |
|---|---|---|---|
| 1 | Odds disclosure is required by Apple, Google, China, and Korea statute (3× damages), plus FTC, UK, and DFA expectations. | `#110`, `#115`, `#112` | **Show odds everywhere** (iOS, Android, Web, Desktop, Steam) for every purchasable Beacon variant, per Bounty Grade (`1★/2★/3★`) and per Origin. Disclose before purchase, reachable in ≤1 tap from the buy button. Odds come from the **same Nakama config** the server RNG uses (a single source of truth with a version hash). Log each roll with config version for audit. Disclose any pity or guarantee rules exactly. Show odds in ads too (KR). |
| 2 | Japan bans *kompu gacha*. | `#110`, `#114` | No live-ops reward that requires collecting a set of items obtainable **only** through paid random draws (e.g., "collect all 3★ Signal Mystics to unlock X"). |
| 3 | PEGI 16 default (2026), Australia M, Apple 9+/AU 16+, ESRB "Includes Random Items" all trigger if Beacons are purchasable directly or with paid currency. | `#108`, `#110`, `#111` | **Charter decision for `#108`:** either (A) accept a **PEGI 16 / AU M / "Includes Random Items"** label as the cost of paid Beacons, or (B) keep Beacons **earn-only** and monetise through direct-purchase cosmetics (`#111`), convenience, or a supporter tier. Option B keeps the content-driven rating (likely PEGI 12 / ESRB T) and avoids most rules below. If A, budget for re-rating and parent-facing copy. |
| 4 | Belgium: paid loot boxes are illegal games of chance regardless of cash-out. | `#110`, `#112`, `#113`, `#115` | **Geo-handling:** for Belgian users (store country / billing country / IP, using the strongest signal available), **disable buying Beacons** with money or paid currency. Show a direct-purchase alternative or hide the SKU. Earned Beacons stay. Enforce the region gate **server-side in Nakama**. |
| 5 | Brazil ECA Digital (in force Mar 2026) bans loot boxes for minors unless age-gated. The EU DFA (proposal) would ban paid loot boxes and pay-to-progress for minors EU-wide. | `#108`, `#110`, `#112`, `#113` | Build a **per-account `paid_random_items_enabled` flag** that defaults to **off** for unknown-age or minor accounts and for BR minors. It flips on only after an adult age signal (store age-range API or verified DOB). Progression must stay fully viable without paid Beacons (already backed by free daily vagrants and promotion parity from `#12`). Paid Beacons that are *needed* to progress would trip the DFA's pay-to-progress ban. |
| 6 | US FTC Genshin order: honest odds, real-money cost, direct-purchase option, under-16 parental consent. | `#110`, `#113`, `#115` | Show the **real-money equivalent** of every currency-priced Beacon. Offer **direct-$ purchase of a Beacon pull** (not only via currency). Block paid random items for under-16s without parental consent (this coincides with #5). |
| 7 | No trading (`#26`) removes the "prize of value" leg (NY v Valve, NL Ksa 2018). | `#110`, `#113` | Keep Drifters, Beacons, and currency **non-transferable and non-cashable** forever. No gifting of Beacon *results*. Gifting currency or SKUs (allowed by Apple 3.1.1) should be its own review item for `#114`. |
| 8 | Apple 3.1.1: IAP currency may not expire, restore must exist, no unlock codes in-app. | `#113`, `#112` | Paid currency **never expires**. Promo codes redeemed only via store offer codes or out-of-app web. Nakama ledger keeps **paid vs earned** balances separately (needed for #4, #5, refunds, and EU withdrawal). |
| 9 | Apple 3.1.3(b): cross-platform consumables OK only if also sold as IAP. Google similar. | `#112`, `#113`, `#115` | One **Nakama-authoritative wallet and entitlement ledger** across platforms. Every web, Steam, or Android SKU must have an iOS IAP twin (and vice versa for Play). Receipt-validation adapters per source: Apple ASSN v2, Google RTDN, Steam MicroTxn, MoR webhook. |
| 10 | US link-outs allowed on iOS (commission pending SCOTUS); Google US fees from Oct 2026 (volatile); EU link-out 15%/10% with under-18 parental gate and **no link-out under 13**. | `#112`, `#115` | Web-checkout link-outs behind a **server-driven per-storefront feature flag** (`US`, `EU`, `off`), with age-band gating (EU: hide under 13, parental gate under 18). Do not encode fee assumptions in pricing. Keep a 12-month option lock for the EU. |
| 11 | Steam requires Steam Wallet / MicroTxn in-game. | `#112`, `#115` | If Desktop ships on Steam: Steam build sells via MicroTxn only, never links to the web shop, and is credited to the same Nakama ledger. A non-Steam desktop/web build uses an MoR. |
| 12 | MoR vs processor: VAT/GST from the first sale worldwide. | `#108`, `#112` | Web and standalone desktop use an **MoR** (Xsolla as games-specialist, or Stripe Managed Payments / Paddle). Before contracting, confirm the MoR's acceptable-use policy allows randomized paid items. Do not run a bare Stripe processor until there is a tax function. |
| 13 | CPC Key Principles (Mar 2025) and the DFA proposal on virtual currency. | `#113`, `#115`, `#114` | Show the **€/local price next to every currency price**. Sell currency packs that **match item prices** (no forced leftovers). Use **one premium currency** at most (no layering). No fake countdowns or scarcity. PEGI also bumps time-limited offers to 12+. Keep live-ops offers honest, with real end dates. No "buy now" exhortation directed at children. |
| 14 | EU/UK withdrawal right is lost only with express consent, acknowledgment, and confirmation. | `#112`, `#115` | The web checkout captures the waiver checkbox and sends a confirmation email (the MoR may provide this). Nakama processes refund/revocation webhooks from every source and claws back **unspent** paid currency. Policy for already-consumed Beacon results goes to `#112` and the fraud ticket. |
| 15 | COPPA 2025, GDPR Art 8, UK Children's Code, Texas SB 2420, store age APIs. | `#108`, `#112`, `#115` | Do not target under-13s. Stay out of the Kids category and Play Families. Use a neutral age screen or store age signal at signup. Minimise data for unknown-age users. Integrate **Apple Declared Age Range** and the Play age-signals API where Texas-type laws apply. Gate all purchases for minors behind store parental consent. |
| 16 | Social/Shared Squad features may trigger Apple's Social Media descriptor (13+) and UK OSA duties. | `#108`, `#114` | Keep Shared Squad snapshots free of free-text, or moderate and age-gate free-text fields. Confirm the descriptor answer during store submission. |

### Open uncertainties to recheck before `/wayfinder-handoff`

- **Google Play US:** final service-fee rates and the external-link download-fee start date (1 Dec 2026 vs 1 Feb 2027). Current Google Play loot-box policy text (not fetched).
- **Apple US link-out commission:** remand outcome and SCOTUS decision in *Apple v. Epic* (No. 25-1311), expected 2027.
- **EU Digital Fairness Act:** legislative progress, final scope of the "minors" test, the "pay-to-progress" definition, and the application date.
- **PEGI 2026:** whether paid random items are a hard minimum of 16 or a default with exceptions, and the exact effective month.
- **Belgium:** whether the 2025 Antwerp court matter changed enforcement posture.
- **Netherlands:** current bill status.
- **China:** pity/draw-cap rules; only relevant if a China release is ever considered (requires an ISBN licence anyway).
- **Steam:** exact review-rule wording on in-game purchases and external links. Whether Steam has any odds-disclosure rule.
- **MoR acceptable-use policies** (Paddle, Stripe Managed Payments) for gacha-style paid random items.
- **Apple's full Nov 2026 age-rating descriptor list.**

---

## 7. Primary Sources Cited

### Platform policies
- Apple, *App Store Review Guidelines* (3.1.1, 3.1.1(a), 3.1.3, 3.1.3(b), 1.3, 2.3.6): https://developer.apple.com/app-store/review/guidelines/
- Apple, *Updated age ratings in App Store Connect* (24 Jul 2025): https://developer.apple.com/news/?id=ks775ehf
- Apple, *Age ratings values and definitions*: https://developer.apple.com/help/app-store-connect/reference/age-ratings-values-and-definitions
- Apple, *Upcoming: New age rating content descriptors* (Nov 2026): https://developer.apple.com/news/?id=yxkh08us
- Apple, *DMA and apps in the EU* (terms effective 1 Oct 2026): https://developer.apple.com/support/dma-and-apps-in-the-eu/
- Google Play, *Payments policy*: https://support.google.com/googleplay/android-developer/answer/9858738 (not fetched); *US programs notice*: https://support.google.com/googleplay/android-developer/answer/15582165
- Valve, *Steamworks Microtransactions*: https://partner.steamgames.com/doc/features/microtransactions
- Stripe, *Managed Payments*: https://stripe.com/managed-payments/pricing, https://docs.stripe.com/payments/managed-payments
- Paddle pricing: https://paddle.com/pricing; Xsolla MoR / Web Shop: https://xsolla.com/merchant-of-record, https://xsolla.com/solution/web-shop-for-mobile-games
- Roblox, *Paid random items policy*: https://create.roblox.com/docs/en-us/production/monetization/paid-random-items

### Ratings bodies
- ESRB, *In-Game Purchases (Includes Random Items)*: https://www.esrb.org/news/in-game-purchases-includes-random-items/
- PEGI 2026 paid-random-items changes (press): https://www.pocketgamer.biz/games-with-loot-boxes-receive-updated-pegi-16-rating-for-paid-random-items/
- Australian Classification, *New classifications for gambling content in video games*: https://www.classification.gov.au/classification-ratings/new-classifications-for-gambling-content-video-games

### Regulators, statutes, courts
- FTC, *Genshin Impact / HoYoverse settlement guidance* (Jan 2025): https://ftc.gov/business-guidance/blog/2025/01/level-tips-businesses-ftcs-settlement-genshin-impact-developer-hoyoverse
- FTC, *Amended COPPA Rule* (Fed. Reg. 22 Apr 2025): https://www.federalregister.gov/documents/2025/04/22/2025-05904/childrens-online-privacy-protection-rule
- NY Attorney General v. Valve (25 Feb 2026): https://ag.ny.gov/press-release/2026/attorney-general-james-sues-game-developer-promoting-illegal-gambling-through
- UK DCMS, loot box principles and independent research: https://www.gov.uk/guidance/loot-boxes-in-video-games-update-on-improvements-to-industry-led-protections, https://www.gov.uk/guidance/loot-boxes-independent-research-into-industry-led-principles
- Brazil ECA Digital (Law 15.211/2025, Decree 12.880/2026): https://www.bakermckenzie.com/en/insight/publications/2026/03/brazil-regulates-the-children-and-adolescents-online-safety-act, https://www.mayerbrown.com/en/insights/publications/2026/04/enforcement-of-brazils-eca-digital-introduces-new-obligations-for-companies
- South Korea GIPA probability disclosure and punitive damages: https://www.asiae.co.kr/en/article/2025012111373991578, https://www.legal500.com/developments/thought-leadership/punitive-damages-and-other-special-legal-provisions-for-litigation-concerning-probability-based-game-items/
- EU CPC Key Principles on in-game virtual currencies (21 Mar 2025), summaries: https://techinsights.linklaters.com/post/102k6t4/game-changer-eu-introduces-consumer-protection-guidance-for-in-game-virtual-curr, https://www.arthurcox.com/insights/eu-consumer-protection-new-principles-for-virtual-currencies-in-video-games/
- EU Digital Fairness Act proposal (11 Nov 2026), analyses: https://www.pinsentmasons.com/out-law/analysis/digital-fairness-act-proposal-puts-video-game-monetisation-models-in-focus, https://chambers.com/articles/the-proposed-digital-fairness-act-what-video-game-companies-should-watch-out-for
- Epic v. Apple (contempt, 9th Cir., SCOTUS cert): https://www.cravath.com/news-insights/epic-games-ninth-circuit-win-affirming-civil-contempt-finding.html, https://ipwatchdog.com/2026/06/30/high-court-grants-cert-in-apples-challenge-to-ninth-circuit-contempt-ruling-in-app-store-dispute/
- Texas SB 2420 status: https://www.mofo.com/resources/insights/251111-texas-targets-app-stores-with-new-accountability-law
- Japan *kompu gacha*: https://www.bloomberg.com/news/articles/2012-05-18/japan-consumer-agency-says-complete-gacha-game-feature-illegal
- China odds-disclosure compliance study: https://durham-repository.worktribe.com/output/1238986/gaming-the-system-suboptimal-compliance-with-loot-box-probability-disclosure-regulations-in-china
