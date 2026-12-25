class_name MockStoreBackend
extends RefCounted

## THROWAWAY PROTOTYPE (#115): in-memory stand-in for the Nakama RPCs and config the
## storefront UI talks to. It mirrors the locked rules so the UI can be judged on them:
##   0110: earn-only Beacons, 3 visible candidates, 80/20 odds, pity forces a 3★ at 4 dry boards
##   0113: no currency, direct prices, spend readout, self-set limits (raise waits 24h),
##         minors: parental gate + $20 default limit, store_begin_purchase gate
##   0111: owned-items "complete the set" bundle SKUs, prestige items not for sale
##   0114: ad counters (3/day store perks; 1/day Saloon re-roll), season tracks
## Nothing here is production code: the real rules live in Nakama + sim-core.

signal changed

const BEACON_CONFIG := {
	"version": "beacon_odds v2026.12.1",
	"hash": "a41f9c",
	"standard": {"1": 0.0, "2": 0.80, "3": 0.20},
	"tuned": {"1": 0.0, "2": 0.80, "3": 0.20},
	"pity_threshold": 4,
}

const ORIGINS := ["Cyber-Drifter", "Signal Mystic", "Model Y33-H4W", "Indemnitor"]
const PLATFORMS := ["Android", "iOS", "Web", "Steam"]
const STORE_NAMES := {
	"Android": "Google Play",
	"iOS": "the App Store",
	"Web": "Paddle (merchant of record)",
	"Steam": "Steam",
}
# Battle Classes and skill names from resolution 0008 / sim-core's roster.
const CLASSES := ["Gunslinger", "Vanguard", "Shaman", "Bounty Hunter", "Demolitionist"]
const CLASS_SKILLS := {
	"Gunslinger": ["Quickdraw", "Fan the Hammer", "Bounty Mark", "Tracer Tag"],
	"Vanguard": ["Aegis Stance", "Duster Guard", "Canyon Breaker", "Plasma Maul"],
	"Shaman": ["Ansible Mend", "Relay Surge", "Holo-Lasso", "Overclock"],
	"Bounty Hunter": ["Bounty Mark", "Holo-Lasso", "Tracer Tag", "Void Carbine"],
	"Demolitionist": ["Scatter Blast", "Cinder Barrage", "Neon Flare", "Overclock Surge"],
}
# Resolution 0012: 65-point Lv.1 M.I.G.H.T. baselines and 3-perk pools per Origin.
const MIGHT_KEYS := ["Moxie", "Ironsight", "Grit", "Hustle", "Tech"]
const ORIGIN_BASE := {
	"Cyber-Drifter": [13, 16, 10, 16, 10],
	"Signal Mystic": [15, 10, 11, 12, 17],
	"Model Y33-H4W": [10, 14, 17, 11, 13],
	"Indemnitor": [14, 10, 14, 12, 15],
}
const ORIGIN_PERKS := {
	"Cyber-Drifter": [["Hair-Trigger", "Acts sooner on turn 1"], ["Silver Tongue", "Edge in Narrative and Crossfire"], ["Wire-Reflex", "Small evasion and crit boost"]],
	"Signal Mystic": [["Harmonic Relay", "Stronger buffs and shields"], ["Deep-Band Telemetry", "More Intel from scanning"], ["Static Intuition", "Status resist and potency"]],
	"Model Y33-H4W": [["Reinforced Frame", "More HP and mitigation"], ["Servo Workhorse", "Better Builder and Defender"], ["Stampede Plating", "Stronger Guard and Taunt"]],
	"Indemnitor": [["Talisman Seal", "Resists statuses"], ["Void-Touched Reach", "Debuff and salvage edge"], ["Uncanny Aura", "Crossfire and Narrative oddities"]],
}
const TRAITS := [
	["Iron-Hide", "+2 Grit"], ["Dead-Eye", "+2 Ironsight"], ["Wire-Savvy", "+2 Tech"], ["Tall-Tale", "+2 Moxie"],
	["Quick-Spur", "+2 Hustle"], ["Quick-Draw", "Acts sooner on turn 1"], ["Last-Stand", "Crit and mitigation below 35% HP"],
	["Like-Kilkenny-Cats", "+15% Crossfire damage"], ["Resilient", "+20% status resist"], ["Busy-Hands", "+15% as Builder"],
	["Signal-Archivist", "+15% as Researcher"], ["Eagle-Eyed", "+15% as Defender"], ["Scrap-Hound", "+15% Scrap"],
	["Clued-In", "+15% Intel"], ["Smooth-Talker", "Bonus on parley checks"],
]
const QUIRKS := [
	["Glass-Jaw", "-2 Grit"], ["Shaky-Hands", "-2 Ironsight"], ["Static-Fingers", "-2 Tech"], ["Lone-Wolf", "-2 Moxie"],
	["Lead-Boots", "-2 Hustle"], ["Reckless", "-15% mitigation on Guard"], ["Weak-Constitution", "-20% status resist"],
	["Slacker", "-15% Outpost output"], ["Hoarder", "-10% Flee chance"], ["Outlaw", "Penalty on parley checks"],
]
const EXCLUSIVE := {"Iron-Hide": "Glass-Jaw", "Dead-Eye": "Shaky-Hands", "Wire-Savvy": "Static-Fingers",
	"Tall-Tale": "Lone-Wolf", "Quick-Spur": "Lead-Boots", "Resilient": "Weak-Constitution",
	"Smooth-Talker": "Outlaw", "Busy-Hands": "Slacker", "Signal-Archivist": "Slacker", "Eagle-Eyed": "Slacker"}
const NAMES := ["Vega Calloway", "Krix-of-Nine", "Syl Ombrel", "Juno Reyes", "Hale Dorsey", "Tamsin Vey",
	"Ox Barrow", "Ines Laffer", "Pike Ardent", "Rook Mallow", "Wren Okafor", "Silas Thorn"]

var rng := RandomNumberGenerator.new()

# --- account state -----------------------------------------------------------
var platform: String = "Android"
var age_band: String = "adult"  # adult | minor
var region: String = "US"
var scrap: int = 1240
var intel: int = 86
var beacons: int = 3
var beacons_tuned: int = 1
var pity: int = 2
var free_arrivals_left: int = 4
var saloon_ad_rerolls_today: int = 0
var store_ads_today: int = 1
var unlocked_origins: Array = ["Cyber-Drifter", "Signal Mystic", "Model Y33-H4W"]
var owned: Dictionary = {"pack_dustcoat": true}
var board: Array = []
var board_kind: String = "free"
var refresh_min: int = 192  # mock clock: minutes until the board refreshes (cadence: #12 tuning)
var signed: Array = []

var ledger: Array = [
	{"date": "Dec 03", "item": "Dust-Coat Palettes", "store": "iOS · App Store", "usd": 1.99},
	{"date": "Dec 09", "item": "Ghost Rail season track (S2)", "store": "Android · Google Play", "usd": 4.99},
]
var limit_usd: float = -1.0  # -1 = no limit
var pending_limit_usd: float = -2.0  # -2 = none pending
var pending_limit_at: String = ""
var parental_ok_session: bool = false

const CATALOG := [
	{"id": "full_frontier", "kind": "unlock", "name": "Full Frontier", "usd": 14.99,
		"sub": "",
		"contents": ["All Frontier sectors and story Expeditions", "Outpost tiers 3–5", "Shared Squad lending"]},
	{"id": "origin_indemnitor", "kind": "origin", "name": "Indemnitor Origin", "usd": 4.99,
		"sub": "Also earned by clearing \"The Indemnitor's Debt\".",
		"contents": ["Indemnitor Origin (recruitable in the Saloon)", "Origin Perk: Collateral", "2 Indemnitor palettes"],
		"fits": true},
	{"id": "pack_dustcoat", "kind": "cosmetic", "name": "Dust-Coat Palettes", "usd": 1.99,
		"sub": "", "contents": ["Palette: Dust Ochre", "Palette: Rust Bandana", "Palette: Ash Ranger", "Palette: Midnight Duster"],
		"palette": "dust", "fits": true},
	{"id": "pack_brass", "kind": "cosmetic", "name": "Brass & Spurs", "usd": 2.99,
		"sub": "", "contents": ["Brass hat band", "Deputy badge", "Rowel spurs"],
		"palette": "brass", "accessory": true, "fits": true},
	{"id": "pack_neon_saloon", "kind": "cosmetic", "name": "Neon Saloon Theme", "usd": 3.99, "sale_usd": 2.99,
		"sub": "", "contents": ["Saloon sign: Last Signal", "Lamp set: Cyan Oil", "Piano skin: Starlight Upright"],
		"palette": "neon", "fits": true},
	{"id": "bundle_outfitter", "kind": "bundle", "name": "Frontier Outfitter Bundle",
		"parts": ["pack_dustcoat", "pack_brass", "pack_neon_saloon"],
		"skus": {"full": 6.99, "minus1": 4.99},
		"sub": "", "palette": "brass", "accessory": true},
	{"id": "prestige_marshal", "kind": "prestige", "name": "Marshal's Star Duster",
		"sub": "Earned by clearing a 3★ Bounty with no Scars.", "contents": ["Duster: Marshal's Star"],
		"palette": "marshal"},
]

const SEASON := {
	"name": "Season 3 · Ghost Rail",
	"week": 3, "weeks": 8, "tier": 9, "tiers": 30,
	"free": [
		{"tier": 2, "item": "Palette: Rail Grey", "back": "—"},
		{"tier": 6, "item": "Drifter Beacon", "back": "—"},
		{"tier": 10, "item": "Saloon lamp: Signal Red", "back": "—"},
		{"tier": 18, "item": "Origin debut: Lantern Saint (free)", "back": "—"},
		{"tier": 30, "item": "Palette: Ghost Rail", "back": "—"},
	],
	"paid": [
		{"tier": 4, "item": "Accessory: Rail Conductor cap", "back": "Frontier Archive · Dec 2027"},
		{"tier": 8, "item": "Palette: Ember Line", "back": "Frontier Archive · Dec 2027"},
		{"tier": 14, "item": "Saloon theme: Night Train", "back": "Frontier Archive · Dec 2027"},
		{"tier": 22, "item": "Accessory: Lantern holster", "back": "Frontier Archive · Dec 2027"},
		{"tier": 30, "item": "Duster: Ghost Rail Long Coat", "back": "Frontier Archive · Dec 2027"},
	],
	"paid_usd": 4.99,
}


func _init(seed: int = 115) -> void:
	rng.seed = seed
	board = _roll_free_board()


# --- Saloon ------------------------------------------------------------------
func refresh_text() -> String:
	return "%dh %02dm" % [refresh_min / 60, refresh_min % 60]


func _candidate(grade: int, origin: String) -> Dictionary:
	# 0012: Origin baseline, ±2 roll per stat, +5 / +10 total at 2★ / 3★.
	var base: Array = ORIGIN_BASE[origin]
	var stats := []
	for i in range(5):
		stats.append(int(base[i]) + rng.randi_range(-2, 2) + (grade - 1))
	var cls: String = CLASSES[rng.randi_range(0, CLASSES.size() - 1)]
	var pool: Array = (CLASS_SKILLS[cls] as Array).duplicate()
	var loadout := []
	for i in range(3):
		loadout.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	var traits := []
	while traits.size() < (1 if grade == 1 else 2):
		var t: Array = TRAITS[rng.randi_range(0, TRAITS.size() - 1)]
		if not traits.has(t):
			traits.append(t)
	var quirk: Array = []
	while quirk.is_empty():
		var q: Array = QUIRKS[rng.randi_range(0, QUIRKS.size() - 1)]
		var clash := false
		for t in traits:
			if EXCLUSIVE.get(t[0], "") == q[0]:
				clash = true
		if not clash:
			quirk = q
	return {
		"name": NAMES[rng.randi_range(0, NAMES.size() - 1)],
		"grade": grade,
		"origin": origin,
		"class": cls,
		"might": stats,
		"perk": ORIGIN_PERKS[origin][rng.randi_range(0, 2)],
		"traits": traits,
		"quirk": quirk,
		"loadout": loadout,
		"look": rng.randi_range(0, 2),
		"bounty": [0, 40, 120, 300][grade],
		"signed": false,
	}


func _roll_free_board() -> Array:
	var out := []
	for i in range(3):
		var r := rng.randf()
		var g := 1 if r < 0.62 else (2 if r < 0.95 else 3)
		out.append(_candidate(g, unlocked_origins[rng.randi_range(0, unlocked_origins.size() - 1)]))
	board_kind = "free"
	return out


## RPC saloon_use_beacon { tuned, origin }. Server-side roll + pity, per 0110 §2.
func use_beacon(tuned: bool, origin: String = "", force_dry: bool = false) -> Dictionary:
	if tuned:
		if beacons_tuned <= 0 or not unlocked_origins.has(origin):
			return {"ok": false, "reason": "no_tuned_beacon"}
		beacons_tuned -= 1
	else:
		if beacons <= 0:
			return {"ok": false, "reason": "no_beacon"}
		beacons -= 1
	var forced := pity >= int(BEACON_CONFIG["pity_threshold"])
	var out := []
	var any3 := false
	for i in range(3):
		var g := 3 if rng.randf() < 0.20 else 2
		if force_dry:
			g = 2
		if forced and i == 0:
			g = 3
		any3 = any3 or g == 3
		var o: String = origin if tuned else unlocked_origins[rng.randi_range(0, unlocked_origins.size() - 1)]
		out.append(_candidate(g, o))
	if forced:
		out.shuffle()
	pity = 0 if any3 else pity + 1
	board = out
	board_kind = "tuned" if tuned else "beacon"
	changed.emit()
	return {"ok": true, "forced": forced, "board": out}


func sign(idx: int) -> bool:
	var c: Dictionary = board[idx]
	if c["signed"] or scrap < int(c["bounty"]):
		return false
	scrap -= int(c["bounty"])
	c["signed"] = true
	signed.append(c)
	changed.emit()
	return true


func ad_reroll_free_board() -> bool:
	if age_band != "adult" or saloon_ad_rerolls_today >= 1 or board_kind != "free":
		return false
	saloon_ad_rerolls_today += 1
	board = _roll_free_board()
	changed.emit()
	return true


# --- Store -------------------------------------------------------------------
func item(id: String) -> Dictionary:
	for c in CATALOG:
		if c["id"] == id:
			return c
	return {}


func store_name() -> String:
	return STORE_NAMES[platform]


func spend_this_month() -> float:
	var t := 0.0
	for r in ledger:
		t += float(r["usd"])
	return t


func effective_limit() -> float:
	return limit_usd


## store_quote_bundle (0113 §3): pick the complete-the-set SKU for what is owned.
func quote_bundle(b: Dictionary) -> Dictionary:
	var missing := []
	var missing_total := 0.0
	for p in b["parts"]:
		if not owned.has(p):
			missing.append(p)
			var it := item(p)
			missing_total += float(it.get("sale_usd", it["usd"]))
	var owned_n: int = b["parts"].size() - missing.size()
	if missing.size() == 0:
		return {"state": "owned"}
	if missing.size() == 1:
		return {"state": "single", "id": missing[0]}
	var sku := "full" if owned_n == 0 else "minus%d" % owned_n
	return {"state": "bundle", "sku": "%s.%s" % [b["id"], sku], "usd": float(b["skus"][sku]),
		"missing": missing, "missing_total": missing_total, "owned_n": owned_n}


func price_of(it: Dictionary) -> float:
	if it["kind"] == "bundle":
		var q := quote_bundle(it)
		return float(q.get("usd", 0.0))
	return float(it.get("sale_usd", it.get("usd", 0.0)))


## store_begin_purchase { sku } (0113 §6.2). Checked BEFORE any store sheet opens.
func begin_purchase(id: String) -> Dictionary:
	var it := item(id)
	if it.is_empty() or it["kind"] == "prestige":
		return {"ok": false, "reason": "not_for_sale"}
	if owned.has(id):
		return {"ok": false, "reason": "owned"}
	var p := price_of(it)
	var lim := effective_limit()
	if lim >= 0.0 and spend_this_month() + p > lim + 0.001:
		return {"ok": false, "reason": "limit", "limit": lim}
	if age_band != "adult" and not parental_ok_session:
		return {"ok": false, "reason": "parental_gate"}
	return {"ok": true, "token": "aat-%06d" % rng.randi_range(0, 999999), "usd": p}


func complete_purchase(id: String) -> void:
	var it := item(id)
	var p := price_of(it)
	if it["kind"] == "bundle":
		for part in quote_bundle(it).get("missing", []):
			owned[part] = true
	owned[id] = true
	if id == "origin_indemnitor":
		unlocked_origins.append("Indemnitor")
	ledger.append({"date": "Dec 14", "item": it["name"], "store": "%s · %s" % [platform, store_name().split(" (")[0]], "usd": p})
	changed.emit()


func would_block(id: String) -> String:
	var it := item(id)
	var lim := effective_limit()
	if lim >= 0.0 and spend_this_month() + price_of(it) > lim + 0.001:
		return "limit"
	return ""


## Lowering is immediate; raising (or removing) waits 24h (0113 §6.2).
func request_limit(v: float) -> String:
	var cur := limit_usd
	var raising := (cur >= 0.0) and (v < 0.0 or v > cur)
	if raising:
		pending_limit_usd = v
		pending_limit_at = "Dec 15 · 11:52 UTC"
		changed.emit()
		return "pending"
	limit_usd = v
	pending_limit_usd = -2.0
	changed.emit()
	return "now"


func set_age_band(b: String) -> void:
	age_band = b
	parental_ok_session = false
	if b == "minor":
		limit_usd = 20.0
	else:
		limit_usd = -1.0
	pending_limit_usd = -2.0
	changed.emit()


static func usd(v: float) -> String:
	return "$%.2f" % v
