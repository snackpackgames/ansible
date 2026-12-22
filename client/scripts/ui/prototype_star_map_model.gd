class_name PrototypeStarMapModel
extends RefCounted
## THROWAWAY PROTOTYPE — Ticket #20 (Map #16)
## Pure in-memory Expedition Star Map state model implementing locked upstream rules
## from #17 (run lifecycle, 3-tier fog, Jump Budget, extraction/PONR) and #18
## (Ship classes, Scanner Bands 1-5, Long-Jump rings, Hard Locks vs Soft Hazards, Jury-Rigged).

signal state_changed

enum Visibility {
	UNCHARTED,
	DETECTED,
	SURVEYED,
}

const SCANNER_BAND_SU: Dictionary = {
	1: 1.2,
	2: 1.8,
	3: 2.4,
	4: 3.0,
	5: 3.6,
}

const CAPABILITIES: Dictionary = {
	"heavy_tow_winch": {
		"name": "Heavy Tow Winch",
		"short": "Tow Winch",
		"hard": true,
	},
	"signal_decoder": {
		"name": "Signal Decoder",
		"short": "Decoder",
		"hard": true,
	},
	"deep_core_drill": {
		"name": "Deep Core Drill",
		"short": "Core Drill",
		"hard": true,
	},
	"hazard_shielding": {
		"name": "Hazard Shielding",
		"short": "Shielding",
		"hard": false,
	},
	"grav_drive_stabilizer": {
		"name": "Grav-Drive Stabilizer",
		"short": "Grav-Drive",
		"hard": false,
	},
}

const SHIP_PRESETS: Array[Dictionary] = [
	{
		"id": "dustrunner_t1",
		"name": "Dustrunner",
		"tier": "T1 Starter",
		"jump_budget": 8,
		"scanner_band": 2,
		"long_jump_su": 0.0,
		"cargo_max": 52, # 40 Ship + 12 Squad Grit bonus
		"capabilities": ["heavy_tow_winch"],
		"passive": "Frontier Grit (-25% repair cost)",
	},
	{
		"id": "jackrabbit_t1",
		"name": "Jackrabbit",
		"tier": "T1 Recon",
		"jump_budget": 10,
		"scanner_band": 3,
		"long_jump_su": 2.4,
		"cargo_max": 42, # 30 Ship + 12 Squad Grit
		"capabilities": ["signal_decoder"],
		"passive": "Long-Haul Spool (Native 2.4 SU Long-Jump, +15% Intel)",
	},
	{
		"id": "longhorn_t1",
		"name": "Longhorn",
		"tier": "T1 Salvage Tug",
		"jump_budget": 6,
		"scanner_band": 1,
		"long_jump_su": 0.0,
		"cargo_max": 87, # 75 Ship + 12 Squad Grit
		"capabilities": ["deep_core_drill"],
		"passive": "Overpacked Bulkheads (-20% Heavy Salvage weight)",
	},
	{
		"id": "mirage_t2",
		"name": "Mirage",
		"tier": "T2 Flagship + 2 Rigs",
		"jump_budget": 12,
		"scanner_band": 4,
		"long_jump_su": 2.4,
		"cargo_max": 62, # 50 Ship + 12 Squad Grit
		"capabilities": ["grav_drive_stabilizer", "hazard_shielding", "heavy_tow_winch"],
		"passive": "Starlight Slipstream (2.4 SU Long-Jump + Hazard/Tow Rigs)",
	},
]

# Mutable Expedition state (in-memory only)
var sector_name: String = "Cinderbelt Frontier — Sector 2"
var ship_preset_index: int = 0
var jury_rigged: bool = false
var allow_long_jump_routing: bool = true

var nodes: Dictionary = {}        # id -> Dictionary
var node_order: Array[String] = []
var edges: Array[Array] = []      # [[id_a, id_b], ...]
var adjacency: Dictionary = {}    # id -> Array[String]

var current_node_id: String = "warp_in"
var selected_node_id: String = ""

var jumps_remaining: int = 8
var jumps_max: int = 8
var cycles_elapsed: int = 0
var threat_clock: int = 9
var cargo_used: int = 8
var cargo_max: int = 52
var intel_banked: int = 12
var scrap_carried: int = 35
var squad_hp_pct: int = 82
var last_event_log: String = "Arrived at Warp-In Beacon. Tap any Detected blip to preview route."

var preview_route: Dictionary = {} # Output of compute_route()


func _init() -> void:
	reset_run()


func get_ship() -> Dictionary:
	return SHIP_PRESETS[ship_preset_index]


func get_effective_jump_max() -> int:
	var base_j := int(get_ship()["jump_budget"])
	if jury_rigged:
		return maxi(4, base_j - 2)
	return base_j


func get_effective_scanner_band() -> int:
	var base_b := int(get_ship()["scanner_band"])
	if jury_rigged:
		return maxi(1, base_b - 1)
	return base_b


func get_effective_scanner_su() -> float:
	return float(SCANNER_BAND_SU[get_effective_scanner_band()])


func get_effective_long_jump_su() -> float:
	if jury_rigged:
		return 0.0
	var lj := float(get_ship()["long_jump_su"])
	if lj <= 0.0 and has_capability("grav_drive_stabilizer"):
		return 1.8
	return lj


func has_capability(cap_id: String) -> bool:
	if cap_id.is_empty():
		return true
	var caps: Array = get_ship()["capabilities"]
	return caps.has(cap_id)


func set_ship_preset(idx: int) -> void:
	ship_preset_index = posmod(idx, SHIP_PRESETS.size())
	reset_run()


func cycle_ship_preset() -> void:
	set_ship_preset(ship_preset_index + 1)


func set_jury_rigged(enabled: bool) -> void:
	if jury_rigged == enabled:
		return
	jury_rigged = enabled
	var new_max := get_effective_jump_max()
	jumps_max = new_max
	jumps_remaining = mini(jumps_remaining, new_max)
	if jury_rigged:
		last_event_log = "JURY-RIGGED active: -2 Jump Budget (floor 4), -1 Scanner Band, Long-Jump disabled."
	else:
		jumps_remaining = new_max
		last_event_log = "Ship hull restored: full Jump Budget, Scanner Band, and Long-Jump online."
	_reveal_from_node(current_node_id, get_effective_scanner_su())
	if not selected_node_id.is_empty():
		preview_route = compute_route(selected_node_id)
	state_changed.emit()


func set_allow_long_jump_routing(enabled: bool) -> void:
	allow_long_jump_routing = enabled
	if not selected_node_id.is_empty():
		preview_route = compute_route(selected_node_id)
	state_changed.emit()


func reset_run() -> void:
	_build_constellation()
	var ship := get_ship()
	jumps_max = get_effective_jump_max()
	jumps_remaining = jumps_max
	cargo_max = int(ship["cargo_max"])
	cargo_used = 8
	cycles_elapsed = 0
	threat_clock = 9
	intel_banked = 12
	scrap_carried = 35
	squad_hp_pct = 82
	current_node_id = "warp_in"
	selected_node_id = ""
	preview_route = {}

	nodes["warp_in"]["visibility"] = Visibility.SURVEYED
	nodes["warp_in"]["cleared"] = true
	_reveal_from_node("warp_in", get_effective_scanner_su())
	last_event_log = "%s deployed (%d Jumps, Band %d · %.1f SU). Tap a POI to preview." % [
		ship["name"], jumps_remaining, get_effective_scanner_band(), get_effective_scanner_su()
	]
	state_changed.emit()


func _build_constellation() -> void:
	nodes.clear()
	node_order.clear()
	edges.clear()
	adjacency.clear()

	# Hand-tuned 20-node procedural constellation (~6.4 x 4.0 SU, avg lane ~1.05 SU)
	# Exercises: Safe Beacons, Sector Boss ping, Sensor Relay, Waystation, Shop,
	# all 3 Hard Locks, both Soft Hazards, and cross-void Long-Jump shortcuts.
	var defs: Array[Dictionary] = [
		{
			"id": "warp_in", "name": "Warp-In Beacon", "pos": Vector2(-2.6, 0.05),
			"category": "beacon", "danger": 0, "safe_exit": true,
			"desc": "Entry extraction anchor. Safe extraction (0 Cycles, 100% haul).",
		},
		{
			"id": "dust_saloon", "name": "Derelict Saloon", "pos": Vector2(-1.75, -0.75),
			"category": "narrative", "danger": 1,
			"desc": "Flickering neon sign in vacuum. Narrative Scene with Moxie/Tech checks.",
			"loot_wu": 5, "loot_intel": 6, "loot_scrap": 20,
		},
		{
			"id": "scrap_drift", "name": "Scrap Nebula", "pos": Vector2(-1.7, 0.85),
			"category": "salvage", "danger": 1,
			"desc": "Tumbling freighter ribs rich in weighted Salvage.",
			"loot_wu": 11, "loot_intel": 4, "loot_scrap": 30,
		},
		{
			"id": "derelict_hulk", "name": "Drifting Ironclad Hulk", "pos": Vector2(-1.25, -1.45),
			"category": "derelict", "danger": 2,
			"hard_lock": "heavy_tow_winch",
			"desc": "Recoverable Derelict Hull. Claiming spends 1 Cycle (0 WU) to auto-tow to Hangar.",
			"loot_wu": 0, "loot_intel": 10, "loot_scrap": 15,
		},
		{
			"id": "static_gulch", "name": "Static Storm Gulch", "pos": Vector2(-1.05, -0.10),
			"category": "combat", "danger": 2,
			"soft_hazard": "hazard_shielding", "hazard_situation": "Static Storm",
			"desc": "Void Raider ambush pocket inside an ionized storm front.",
			"loot_wu": 8, "loot_intel": 9, "loot_scrap": 40,
		},
		{
			"id": "bandit_relay", "name": "Encrypted Bandit Relay", "pos": Vector2(-1.15, 1.30),
			"category": "vault", "danger": 2,
			"hard_lock": "signal_decoder",
			"desc": "Syndicate burst-transponder holding high-value Intel & Blueprints.",
			"loot_wu": 4, "loot_intel": 28, "loot_scrap": 35,
		},
		{
			"id": "sensor_spire", "name": "Old Frontier Relay", "pos": Vector2(-0.25, -1.15),
			"category": "sensor", "danger": 1,
			"desc": "Sensor Relay POI: reactivating clears a wide 2.6 SU fog patch.",
			"loot_wu": 3, "loot_intel": 14, "loot_scrap": 15,
		},
		{
			"id": "waystation_red", "name": "Red Mesa Waystation", "pos": Vector2(-0.15, 0.35),
			"category": "waystation", "danger": 0, "is_waystation": true,
			"desc": "Frontier Waystation & Shopkeeper. Rest heals 75% HP (1 Cycle) or trade Salvage.",
			"loot_wu": 0, "loot_intel": 5, "loot_scrap": 0,
		},
		{
			"id": "quantonium_vein", "name": "Sealed Quantonium Vein", "pos": Vector2(-0.10, 1.65),
			"category": "mining", "danger": 2,
			"hard_lock": "deep_core_drill",
			"desc": "Crystallized asteroid core. Rich Quantonium + heavy Salvage payload.",
			"loot_wu": 14, "loot_intel": 8, "loot_scrap": 60,
		},
		{
			"id": "gravity_well", "name": "Deadstar Gravity Well", "pos": Vector2(0.85, -0.70),
			"category": "combat", "danger": 2,
			"soft_hazard": "grav_drive_stabilizer", "hazard_situation": "Heavy Gravity",
			"desc": "Crushing tidal shear with Scrap Drone patrol wings.",
			"loot_wu": 9, "loot_intel": 12, "loot_scrap": 45,
		},
		{
			"id": "canyon_bazaar", "name": "Smuggler's Outpost", "pos": Vector2(1.05, 0.90),
			"category": "narrative", "danger": 1,
			"desc": "Neutral outlaw trade barge. Branching Narrative Scene & Supply Satchel restock.",
			"loot_wu": 4, "loot_intel": 10, "loot_scrap": 25,
		},
		{
			"id": "deep_beacon", "name": "Deep Extraction Beacon", "pos": Vector2(1.45, -1.55),
			"category": "beacon", "danger": 0, "safe_exit": true,
			"desc": "Unlocked Sector Extraction Beacon. Safe exit with 100% haul (0 Cycles).",
		},
		{
			"id": "corrosive_drift", "name": "Corrosive Fog Belt", "pos": Vector2(1.85, 0.05),
			"category": "combat", "danger": 3,
			"soft_hazard": "hazard_shielding", "hazard_situation": "Corrosive Fog",
			"desc": "Xenobeast nesting cloud. Acidic vapor degrades unshielded hulls.",
			"loot_wu": 10, "loot_intel": 16, "loot_scrap": 55,
		},
		{
			"id": "syndicate_vault", "name": "Syndicate Data Vault", "pos": Vector2(2.15, 1.35),
			"category": "vault", "danger": 3,
			"hard_lock": "signal_decoder",
			"desc": "Hard-encrypted corporate cache. High Intel + Ship Rig schematic.",
			"loot_wu": 6, "loot_intel": 34, "loot_scrap": 50,
		},
		{
			"id": "wreck_field", "name": "Galleon Graveyard", "pos": Vector2(2.35, -0.90),
			"category": "salvage", "danger": 2,
			"desc": "High-yield salvage field straddling the approach to the Boss citadel.",
			"loot_wu": 13, "loot_intel": 11, "loot_scrap": 50,
		},
		{
			"id": "iron_baron_citadel", "name": "Iron Baron's Citadel", "pos": Vector2(3.15, -0.15),
			"category": "boss", "danger": 4, "is_boss": true,
			"desc": "Sector Boss stronghold. Clearing unlocks Safe Extraction & Sector milestone.",
			"loot_wu": 12, "loot_intel": 45, "loot_scrap": 120,
		},
	]

	for d in defs:
		var n := d.duplicate(true)
		n["visibility"] = Visibility.UNCHARTED
		n["cleared"] = false
		n["rested"] = false
		if not n.has("hard_lock"):
			n["hard_lock"] = ""
		if not n.has("soft_hazard"):
			n["soft_hazard"] = ""
		if not n.has("hazard_situation"):
			n["hazard_situation"] = ""
		if not n.has("safe_exit"):
			n["safe_exit"] = false
		if not n.has("is_boss"):
			n["is_boss"] = false
		if not n.has("is_waystation"):
			n["is_waystation"] = false
		nodes[n["id"]] = n
		node_order.append(n["id"])
		adjacency[n["id"]] = []

	edges = [
		["warp_in", "dust_saloon"],
		["warp_in", "scrap_drift"],
		["dust_saloon", "derelict_hulk"],
		["dust_saloon", "static_gulch"],
		["scrap_drift", "static_gulch"],
		["scrap_drift", "bandit_relay"],
		["derelict_hulk", "sensor_spire"],
		["static_gulch", "sensor_spire"],
		["static_gulch", "waystation_red"],
		["bandit_relay", "waystation_red"],
		["bandit_relay", "quantonium_vein"],
		["sensor_spire", "gravity_well"],
		["waystation_red", "gravity_well"],
		["waystation_red", "canyon_bazaar"],
		["quantonium_vein", "canyon_bazaar"],
		["gravity_well", "deep_beacon"],
		["gravity_well", "corrosive_drift"],
		["canyon_bazaar", "corrosive_drift"],
		["canyon_bazaar", "syndicate_vault"],
		["deep_beacon", "wreck_field"],
		["corrosive_drift", "wreck_field"],
		["corrosive_drift", "iron_baron_citadel"],
		["syndicate_vault", "iron_baron_citadel"],
		["wreck_field", "iron_baron_citadel"],
	]

	for e in edges:
		var a: String = e[0]
		var b: String = e[1]
		(adjacency[a] as Array).append(b)
		(adjacency[b] as Array).append(a)


func is_node_hard_locked(node_id: String) -> bool:
	var n: Dictionary = nodes[node_id]
	var req: String = n["hard_lock"]
	return not req.is_empty() and not has_capability(req)


func is_node_soft_hazard_active(node_id: String) -> bool:
	var n: Dictionary = nodes[node_id]
	var req: String = n["soft_hazard"]
	return not req.is_empty() and not has_capability(req)


func is_node_safe_exit(node_id: String) -> bool:
	var n: Dictionary = nodes[node_id]
	if bool(n["safe_exit"]):
		return true
	if bool(n["is_boss"]) and bool(n["cleared"]):
		return true
	return false


func distance_su(a_id: String, b_id: String) -> float:
	var pa: Vector2 = nodes[a_id]["pos"]
	var pb: Vector2 = nodes[b_id]["pos"]
	return pa.distance_to(pb)


func _reveal_from_node(origin_id: String, radius_su: float) -> void:
	var origin_pos: Vector2 = nodes[origin_id]["pos"]
	var direct_neighbors: Array = adjacency[origin_id]
	for nid in node_order:
		var n: Dictionary = nodes[nid]
		if int(n["visibility"]) == Visibility.SURVEYED:
			continue
		var dist := origin_pos.distance_to(n["pos"])
		if dist <= radius_su or direct_neighbors.has(nid):
			n["visibility"] = Visibility.DETECTED


func select_node(node_id: String) -> void:
	if node_id.is_empty() or not nodes.has(node_id):
		selected_node_id = ""
		preview_route = {}
		state_changed.emit()
		return
	var n: Dictionary = nodes[node_id]
	if int(n["visibility"]) == Visibility.UNCHARTED:
		return
	selected_node_id = node_id
	if node_id == current_node_id:
		preview_route = {}
	else:
		preview_route = compute_route(node_id)
	state_changed.emit()


func compute_route(target_id: String) -> Dictionary:
	return _dijkstra_route(current_node_id, target_id, true)


func _dijkstra_route(start_id: String, target_id: String, compute_ponr: bool) -> Dictionary:
	if start_id == target_id:
		return {"reachable": false, "reason": "Current position.", "hops": []}
	if not nodes.has(target_id):
		return {"reachable": false, "reason": "Unknown node.", "hops": []}
	var target_node: Dictionary = nodes[target_id]
	if int(target_node["visibility"]) == Visibility.UNCHARTED:
		return {"reachable": false, "reason": "Uncharted space.", "hops": []}
	if is_node_hard_locked(target_id):
		var req: String = target_node["hard_lock"]
		var cap_name: String = CAPABILITIES[req]["name"]
		return {
			"reachable": false,
			"hard_locked": true,
			"missing_capability": req,
			"reason": "HARD LOCKED — Requires %s (innate or mounted Ship Rig)." % cap_name,
			"hops": [],
		}

	var lj_radius := get_effective_long_jump_su() if allow_long_jump_routing else 0.0

	# Dijkstra minimizing (jumps * 100 + cycles)
	var dist_score: Dictionary = {}
	var prev_hop: Dictionary = {}
	var unvisited: Array[String] = []
	for nid in node_order:
		if int(nodes[nid]["visibility"]) == Visibility.UNCHARTED:
			continue
		if nid != start_id and is_node_hard_locked(nid):
			continue
		dist_score[nid] = 1_000_000
		unvisited.append(nid)
	dist_score[start_id] = 0

	while not unvisited.is_empty():
		var u := unvisited[0]
		var best_s: int = dist_score[u]
		for cand in unvisited:
			if int(dist_score[cand]) < best_s:
				best_s = int(dist_score[cand])
				u = cand
		unvisited.erase(u)
		if best_s >= 1_000_000 or u == target_id:
			break

		# Candidate 1: Standard constellation jump lanes (1 Jump, 1 Cycle + hazard surcharge)
		for v in adjacency[u]:
			if not dist_score.has(v):
				continue
			var haz_active := is_node_soft_hazard_active(v)
			var j_cost := 1
			var c_cost := 1 + (1 if haz_active else 0)
			var score := best_s + j_cost * 100 + c_cost
			if score < int(dist_score[v]):
				dist_score[v] = score
				prev_hop[v] = {
					"from": u,
					"to": v,
					"is_long_jump": false,
					"jumps": j_cost,
					"cycles": c_cost,
					"hazard_uncountered": haz_active,
					"hazard_situation": String(nodes[v]["hazard_situation"]) if haz_active else "",
					"dist_su": distance_su(u, v),
				}

		# Candidate 2: Cross-void Long-Jump (2 Jumps, 2 Cycles + hazard surcharge) to any revealed node in ring
		if lj_radius > 0.0:
			for v in dist_score.keys():
				if v == u:
					continue
				if (adjacency[u] as Array).has(v):
					continue
				var d_su := distance_su(u, v)
				if d_su <= lj_radius:
					var haz_active := is_node_soft_hazard_active(v)
					var j_cost := 2
					var c_cost := 2 + (1 if haz_active else 0)
					var score := best_s + j_cost * 100 + c_cost
					if score < int(dist_score[v]):
						dist_score[v] = score
						prev_hop[v] = {
							"from": u,
							"to": v,
							"is_long_jump": true,
							"jumps": j_cost,
							"cycles": c_cost,
							"hazard_uncountered": haz_active,
							"hazard_situation": String(nodes[v]["hazard_situation"]) if haz_active else "",
							"dist_su": d_su,
						}

	if not prev_hop.has(target_id):
		return {
			"reachable": false,
			"reason": "No charted lane or Long-Jump path available.",
			"hops": [],
		}

	var hops: Array[Dictionary] = []
	var cur := target_id
	while cur != start_id:
		var hop: Dictionary = prev_hop[cur]
		hops.push_front(hop)
		cur = String(hop["from"])

	var total_jumps := 0
	var total_cycles := 0
	var hazards: Array[String] = []
	var uses_long_jump := false
	for h in hops:
		total_jumps += int(h["jumps"])
		total_cycles += int(h["cycles"])
		if bool(h["is_long_jump"]):
			uses_long_jump = true
		if bool(h["hazard_uncountered"]):
			var sit: String = h["hazard_situation"]
			if not hazards.has(sit):
				hazards.append(sit)

	var jumps_after := jumps_remaining - total_jumps
	var can_afford := jumps_after >= 0
	var threat_after := threat_clock - total_cycles
	var triggers_distress := threat_after <= 1

	var ponr := false
	var ponr_reason := ""
	if compute_ponr and can_afford:
		if not is_node_safe_exit(target_id):
			if jumps_after == 0:
				ponr = true
				ponr_reason = "Leaves 0 Jumps off a Safe Exit — triggers Emergency Jettison Abort (50% Salvage/Scrap loss)!"
			else:
				var min_exit_jumps := _min_jumps_to_known_exit(target_id)
				if min_exit_jumps > jumps_after:
					ponr = true
					ponr_reason = "Point of No Return: %d Jump(s) left, nearest known Extraction Beacon needs %d." % [jumps_after, min_exit_jumps]

	return {
		"reachable": true,
		"can_afford": can_afford,
		"target_id": target_id,
		"hops": hops,
		"total_jumps": total_jumps,
		"total_cycles": total_cycles,
		"jumps_after": jumps_after,
		"threat_after": threat_after,
		"triggers_distress": triggers_distress,
		"uses_long_jump": uses_long_jump,
		"hazards": hazards,
		"point_of_no_return": ponr,
		"ponr_reason": ponr_reason,
		"reason": "" if can_afford else "Insufficient Jump Budget (%d needed, %d left)." % [total_jumps, jumps_remaining],
	}


func _min_jumps_to_known_exit(from_id: String) -> int:
	if is_node_safe_exit(from_id):
		return 0
	var best := 999
	for nid in node_order:
		if int(nodes[nid]["visibility"]) == Visibility.UNCHARTED:
			continue
		if is_node_safe_exit(nid):
			var r := _dijkstra_route(from_id, nid, false)
			if bool(r.get("reachable", false)):
				best = mini(best, int(r["total_jumps"]))
	return best


func execute_next_hop() -> bool:
	if preview_route.is_empty() or not bool(preview_route.get("reachable", false)):
		return false
	var hops: Array = preview_route["hops"]
	if hops.is_empty():
		return false
	var hop: Dictionary = hops[0]
	var j_cost := int(hop["jumps"])
	if jumps_remaining < j_cost:
		last_event_log = "Not enough Jumps left for this hop!"
		state_changed.emit()
		return false

	var dest_id: String = hop["to"]
	var dest: Dictionary = nodes[dest_id]
	var c_cost := int(hop["cycles"])

	jumps_remaining -= j_cost
	cycles_elapsed += c_cost
	threat_clock = maxi(0, threat_clock - c_cost)
	current_node_id = dest_id

	var first_visit := not bool(dest["cleared"])
	dest["visibility"] = Visibility.SURVEYED
	dest["cleared"] = true

	var reveal_r := get_effective_scanner_su()
	if String(dest["category"]) == "sensor":
		reveal_r = maxf(reveal_r, 2.6)
	_reveal_from_node(dest_id, reveal_r)

	var loot_note := ""
	if first_visit:
		var wu := int(dest.get("loot_wu", 0))
		var intel := int(dest.get("loot_intel", 0))
		var scrap := int(dest.get("loot_scrap", 0))
		if wu > 0:
			cargo_used = mini(cargo_max, cargo_used + wu)
		intel_banked += intel
		scrap_carried += scrap
		if wu > 0 or intel > 0 or scrap > 0:
			loot_note = " (+%d WU, +%d Intel, +%d Scrap)" % [wu, intel, scrap]

	var hop_kind := "LONG-JUMP" if bool(hop["is_long_jump"]) else "Jump"
	var haz_note := ""
	if bool(hop["hazard_uncountered"]):
		haz_note = " [⚠ %s +1 Cyc]" % String(hop["hazard_situation"])
	var extra_note := ""
	if String(dest["category"]) == "sensor" and first_visit:
		extra_note = " · Sensor Relay pulsed 2.6 SU!"
	elif bool(dest["is_boss"]) and first_visit:
		extra_note = " · Boss cleared! Safe Extraction unlocked here."
	elif jumps_remaining == 0 and not is_node_safe_exit(dest_id):
		extra_note = " · 0 JUMPS OFF BEACON → Emergency Jettison Abort triggered!"

	last_event_log = "%s → %s (-%dJ, -%dC)%s%s%s" % [
		hop_kind, dest["name"], j_cost, c_cost, haz_note, loot_note, extra_note
	]

	if selected_node_id == current_node_id:
		preview_route = {}
	elif not selected_node_id.is_empty():
		preview_route = compute_route(selected_node_id)

	state_changed.emit()
	return true


func field_rest() -> void:
	var cur: Dictionary = nodes[current_node_id]
	if bool(cur["is_waystation"]):
		cycles_elapsed += 1
		threat_clock = maxi(0, threat_clock - 1)
		squad_hp_pct = mini(100, squad_hp_pct + 75)
		last_event_log = "Waystation Rest (0 Jumps, 1 Cycle): Squad healed +75% HP (now %d%%)." % squad_hp_pct
	else:
		if bool(cur["rested"]):
			last_event_log = "Already took a Field Rest at %s." % cur["name"]
		else:
			cur["rested"] = true
			cycles_elapsed += 1
			threat_clock = maxi(0, threat_clock - 1)
			squad_hp_pct = mini(100, squad_hp_pct + 35)
			last_event_log = "Field Rest at %s (0 Jumps, 1 Cycle): Squad healed +35% HP (now %d%%)." % [cur["name"], squad_hp_pct]
	if not selected_node_id.is_empty() and selected_node_id != current_node_id:
		preview_route = compute_route(selected_node_id)
	state_changed.emit()


func extract_or_abort() -> void:
	if is_node_safe_exit(current_node_id):
		last_event_log = "SAFE EXTRACTION from %s! Banked 100%% Haul (%d WU Salvage, %d Scrap, %d Intel)." % [
			nodes[current_node_id]["name"], cargo_used, scrap_carried, intel_banked
		]
	else:
		var kept_scrap := int(floor(scrap_carried * 0.5))
		var kept_wu := int(floor(cargo_used * 0.5))
		last_event_log = "EMERGENCY ABORT! Timed Jettison dumps 50%% Salvage/Scrap (kept %d WU, %d Scrap, 100%% %d Intel)." % [
			kept_wu, kept_scrap, intel_banked
		]
	state_changed.emit()


func get_classified_contacts() -> Dictionary:
	## Used by Variant C (Tactical Radar Split) to group all Detected/Surveyed POIs cleanly.
	var groups := {
		"direct": [] as Array[Dictionary],
		"long_jump": [] as Array[Dictionary],
		"multi_hop": [] as Array[Dictionary],
		"locked": [] as Array[Dictionary],
	}
	var direct_neighbors: Array = adjacency[current_node_id]
	var lj_radius := get_effective_long_jump_su()

	for nid in node_order:
		if nid == current_node_id:
			continue
		var n: Dictionary = nodes[nid]
		if int(n["visibility"]) == Visibility.UNCHARTED:
			continue
		if is_node_hard_locked(nid):
			groups["locked"].append({"id": nid, "node": n, "route": compute_route(nid)})
			continue
		var route := compute_route(nid)
		if not bool(route.get("reachable", false)):
			groups["locked"].append({"id": nid, "node": n, "route": route})
		elif direct_neighbors.has(nid):
			groups["direct"].append({"id": nid, "node": n, "route": route})
		elif lj_radius > 0.0 and distance_su(current_node_id, nid) <= lj_radius:
			groups["long_jump"].append({"id": nid, "node": n, "route": route})
		else:
			groups["multi_hop"].append({"id": nid, "node": n, "route": route})
	return groups
