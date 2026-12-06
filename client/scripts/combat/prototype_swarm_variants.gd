class_name PrototypeSwarmVariants
extends Node3D

## THROWAWAY PROTOTYPE — Ticket #68 (Map #6)
## Three structurally different staggered 2-row swarm arena staging & visual preview/intent variants
## inside BattleArena.tscn, paired with Variant A PS1 Hybrid Cuts camera rig.
##
## Plan: Compare (A) Chevron Amphitheater + Direct 3D Tap, (B) Diagonal Echelon + 2-Row Roster Dock,
## and (C) Ambush Horseshoe + Magnetic Drag-to-Aim Reticle across 1–8 enemy formations (3v1..4v8),
## all 5 enemy target modes (SingleEnemy, Splash, Row, AllEnemies, Ricochet), PendingIntent telegraphs,
## and Web 16:9 + Mobile Landscape/Portrait viewports.

const VARIANT_META := {
	"A": {
		"short": "A · Chevron Terrace + 3D Tap + Helper Pad",
		"staging": "CHEVRON +0.58m BACK LEDGE",
		"ergonomics": "3D TAP + HELPER PAD + CAM NUDGE",
		"summary": "Elevated back-row terrace + half-slot stagger, direct 3D tap (2-tap confirm), thumb Prev/Row/Next helper pad, and bounded camera angle nudge/high-view.",
	},
	"B": {
		"short": "B · Diagonal Echelon + Roster Dock",
		"staging": "18° OBLIQUE FLAT ECHELON",
		"ergonomics": "2-ROW TACTICAL ROSTER DOCK",
		"summary": "Camera-aligned oblique 2-row fan on flat mesa, zero floating 3D plate clutter, thumb-sized 2-row target dock + vertical 3D holo spotlights.",
	},
	"C": {
		"short": "C · Ambush Horseshoe + Drag Reticle",
		"staging": "CURVED 2-ARC HORSESHOE",
		"ergonomics": "DRAG-TO-AIM + THUMB SCRUB PAD",
		"summary": "Curved frontier ambush semicircle (+0.36m outer crescent), steady camera while dragging magnetic reticle, ground blast zones + laser intent beams.",
	},
}

const FORMATION_ORDER: Array[String] = ["3v1", "3v3", "4v5", "4v6", "4v8"]

const TARGET_SKILLS: Array[Dictionary] = [
	{
		"id": "deadeye_shot",
		"name": "Deadeye Shot",
		"ap_cost": 0,
		"target_mode": "single_enemy",
		"mode_label": "SingleEnemy",
		"is_signature": false,
		"is_interrupt": false,
		"description": "0 AP (+1 Cylinder) · Crisp single-target revolver burst. Brisk 3/4 punch, no cut-in fatigue.",
	},
	{
		"id": "coach_gun_blast",
		"name": "Coach-Gun Blast",
		"ap_cost": 1,
		"target_mode": "splash",
		"mode_label": "Splash",
		"is_signature": true,
		"is_interrupt": true,
		"description": "1 AP · Primary target + adjacent same-row neighbors (STUN breaks PendingIntent!).",
	},
	{
		"id": "frontier_sweeper",
		"name": "Frontier Sweeper",
		"ap_cost": 1,
		"target_mode": "row",
		"mode_label": "Row",
		"is_signature": true,
		"is_interrupt": false,
		"description": "1 AP · Sweeps entire Front OR Back enemy row. Tap any unit in a row or Row toggle.",
	},
	{
		"id": "thermite_barrage",
		"name": "Thermite Barrage",
		"ap_cost": 2,
		"target_mode": "all_enemies",
		"mode_label": "AllEnemies",
		"is_signature": true,
		"is_interrupt": false,
		"description": "2 AP · Demolitionist ordnance hitting every living enemy in the 2-row swarm + Burn.",
	},
	{
		"id": "trick_shot_ricochet",
		"name": "Trick-Shot Ricochet",
		"ap_cost": 1,
		"target_mode": "ricochet",
		"mode_label": "Ricochet",
		"is_signature": true,
		"is_interrupt": false,
		"description": "1 AP · 4 rapid plasma bounces jumping randomly across all living enemies.",
	},
]

const COL_AMBER := Color(1.0, 0.74, 0.22, 1.0)
const COL_ORANGE := Color(1.0, 0.48, 0.16, 1.0)
const COL_CYAN := Color(0.20, 0.96, 1.0, 1.0)
const COL_MAGENTA := Color(1.0, 0.24, 0.64, 1.0)
const COL_CRIMSON := Color(1.0, 0.22, 0.28, 1.0)
const COL_GOLD := Color(1.0, 0.90, 0.34, 1.0)

var active_variant: String = "A"
var show_intents: bool = true

var _terrace_root: Node3D
var _lane_guides_root: Node3D
var _preview_root: Node3D
var _intent_root: Node3D
var _ground_rings_root: Node3D

var _pulse_time: float = 0.0
var _ricochet_nodes: Array[Node3D] = []
var _pulsing_nodes: Array[Node3D] = []


func _ready() -> void:
	name = "PrototypeSwarmVariants"
	_terrace_root = Node3D.new()
	_terrace_root.name = "TerraceProps"
	add_child(_terrace_root)

	_lane_guides_root = Node3D.new()
	_lane_guides_root.name = "LaneGuides"
	add_child(_lane_guides_root)

	_ground_rings_root = Node3D.new()
	_ground_rings_root.name = "GroundDiegeticRings"
	add_child(_ground_rings_root)

	_preview_root = Node3D.new()
	_preview_root.name = "TargetPreviewVFX"
	add_child(_preview_root)

	_intent_root = Node3D.new()
	_intent_root.name = "PendingIntentVFX"
	add_child(_intent_root)


func _process(delta: float) -> void:
	_pulse_time += delta
	for n in _pulsing_nodes:
		if is_instance_valid(n):
			var s := 1.0 + sin(_pulse_time * 5.6) * 0.08
			n.scale = Vector3(s, 1.0, s)
	for i in range(_ricochet_nodes.size()):
		var rn := _ricochet_nodes[i]
		if is_instance_valid(rn):
			var phase := fmod(_pulse_time * 2.8 - float(i) * 0.28, 1.4)
			var bright := phase >= 0.0 and phase < 0.42
			rn.scale = Vector3(1.0, 1.65 if bright else 0.75, 1.0)


# ============================================================================
# Formation Builders (1–8 Enemies + 3+1 Drifter Squad)
# ============================================================================

static func build_formation_data(formation_key: String) -> Dictionary:
	var players: Array[Dictionary] = [
		{
			"id": "drifter_vega",
			"name": "Vega Vance",
			"short": "VEGA",
			"species": "human",
			"battle_class": "Gunslinger",
			"faction": "player",
			"hp": 118,
			"max_hp": 130,
			"shield": 0,
			"slot_index": 0,
			"is_guest": false,
			"statuses": ["OVERCLOCK"],
		},
		{
			"id": "drifter_krix",
			"name": "Krix Ironclad",
			"short": "KRIX",
			"species": "chitinoid",
			"battle_class": "Vanguard",
			"faction": "player",
			"hp": 152,
			"max_hp": 175,
			"shield": 38,
			"slot_index": 1,
			"is_guest": false,
			"statuses": ["TAUNT"],
		},
		{
			"id": "drifter_syl",
			"name": "Syl-9",
			"short": "SYL-9",
			"species": "vexari",
			"battle_class": "Shaman",
			"faction": "player",
			"hp": 106,
			"max_hp": 120,
			"shield": 20,
			"slot_index": 2,
			"is_guest": false,
			"statuses": ["HASTE"],
		},
	]

	if formation_key in ["4v5", "4v6", "4v8"]:
		players.append({
			"id": "drifter_guest",
			"name": "Rico Calder (Guest)",
			"short": "RICO★",
			"species": "human",
			"battle_class": "Demolitionist",
			"faction": "player",
			"hp": 132,
			"max_hp": 132,
			"shield": 0,
			"slot_index": 3,
			"is_guest": true,
			"statuses": [],
		})

	var enemy_specs: Array[Dictionary] = []
	match formation_key:
		"3v1":
			enemy_specs = [
				_mk_enemy("enemy_baron", "Iron Baron Vex", "BARON", "human", "Frontier Syndicate", "Boss", "front", 0, 420, 460, 60, ["SHRED"], true, "Orbital Deadeye", "single_ally", ["drifter_vega"]),
			]
		"3v3":
			enemy_specs = [
				_mk_enemy("enemy_raider_1", "Dust Viper", "VIPER", "human", "Void Raiders", "Opportunist", "front", 0, 96, 110, 0, ["MARKED"], false, "", "", []),
				_mk_enemy("enemy_baron", "Iron Baron", "BARON", "human", "Void Raiders", "Bruiser", "front", 1, 148, 165, 24, [], true, "Rail-Fan Barrage", "single_ally", ["drifter_krix"]),
				_mk_enemy("enemy_hound_1", "Scrap-Hound", "HOUND", "outlaw_bot", "Scrap Drones", "Swarm", "back", 0, 88, 95, 18, ["SHOCK"], false, "", "", []),
			]
		"4v5":
			enemy_specs = [
				_mk_enemy("enemy_riot_1", "Riot Trooper A", "RIOT-A", "chitinoid", "Frontier Syndicate", "Bruiser", "front", 0, 128, 140, 34, ["TAUNT"], false, "", "", []),
				_mk_enemy("enemy_baron", "Claim Captain", "CAPTAIN", "human", "Frontier Syndicate", "Opportunist", "front", 1, 152, 175, 22, ["MARKED"], true, "High-Noon Execution", "single_ally", ["drifter_vega"]),
				_mk_enemy("enemy_hound_1", "Prowler Bot", "PROWLER", "outlaw_bot", "Scrap Drones", "Swarm", "front", 2, 82, 92, 0, ["BURN x2"], false, "", "", []),
				_mk_enemy("enemy_sniper_1", "Rail Marksman", "SNIPER", "vexari", "Frontier Syndicate", "Disruptor", "back", 0, 94, 100, 16, [], false, "", "", []),
				_mk_enemy("enemy_arty_1", "Relay Mortar", "MORTAR", "outlaw_bot", "Scrap Drones", "Support", "back", 1, 112, 118, 30, ["OVERCLOCK"], true, "Plasma Salvo (Row)", "all_allies", ["drifter_vega", "drifter_krix", "drifter_syl", "drifter_guest"]),
			]
		"4v6":
			enemy_specs = [
				_mk_enemy("enemy_hound_1", "Scrap-Hound 1", "HOUND-1", "outlaw_bot", "Scrap Drones", "Swarm", "front", 0, 84, 95, 14, ["BURN"], false, "", "", []),
				_mk_enemy("enemy_riot_1", "Syndicate Enforcer", "ENFORCER", "chitinoid", "Frontier Syndicate", "Bruiser", "front", 1, 140, 155, 36, [], true, "Breach Slam", "single_ally", ["drifter_krix"]),
				_mk_enemy("enemy_hound_2", "Scrap-Hound 2", "HOUND-2", "outlaw_bot", "Scrap Drones", "Swarm", "front", 2, 76, 95, 0, ["SHOCK"], false, "", "", []),
				_mk_enemy("enemy_raider_1", "Void Deadeye", "DEADEYE", "human", "Void Raiders", "Opportunist", "back", 0, 98, 105, 0, ["MARKED"], false, "", "", []),
				_mk_enemy("enemy_baron", "Outlaw Marshal", "MARSHAL", "human", "Void Raiders", "Bruiser", "back", 1, 164, 180, 28, [], true, "Orbital Barrage", "all_allies", ["drifter_vega", "drifter_krix", "drifter_syl", "drifter_guest"]),
				_mk_enemy("enemy_sniper_1", "Hex Disruptor", "HEX-9", "vexari", "Frontier Syndicate", "Disruptor", "back", 2, 92, 100, 20, [], false, "", "", []),
			]
		_: # "4v8" — Full 8-enemy 2-row swarm stress test (4 Front + 4 Back)
			enemy_specs = [
				_mk_enemy("enemy_hound_1", "Scrap-Hound 1", "HOUND-1", "outlaw_bot", "Scrap Drones", "Swarm", "front", 0, 74, 90, 12, ["BURN"], false, "", "", []),
				_mk_enemy("enemy_riot_1", "Riot Guard α", "RIOT-α", "chitinoid", "Frontier Syndicate", "Bruiser", "front", 1, 136, 150, 40, [], true, "Seismic Charge", "single_ally", ["drifter_vega"]),
				_mk_enemy("enemy_raider_1", "Dust Gunner", "GUNNER", "human", "Void Raiders", "Opportunist", "front", 2, 92, 105, 0, ["MARKED"], false, "", "", []),
				_mk_enemy("enemy_hound_2", "Scrap-Hound 2", "HOUND-2", "outlaw_bot", "Scrap Drones", "Swarm", "front", 3, 68, 90, 0, ["SHOCK x2"], false, "", "", []),
				_mk_enemy("enemy_sniper_1", "Rail Sniper", "SNIPER", "vexari", "Frontier Syndicate", "Disruptor", "back", 0, 88, 95, 16, [], false, "", "", []),
				_mk_enemy("enemy_baron", "Iron Baron Vex", "BARON", "human", "Void Raiders", "Boss", "back", 1, 178, 195, 32, ["OVERCLOCK"], true, "Solar Orbital Drop", "all_allies", ["drifter_vega", "drifter_krix", "drifter_syl", "drifter_guest"]),
				_mk_enemy("enemy_drone_1", "Shield Drone", "SHIELD-D", "outlaw_bot", "Scrap Drones", "Support", "back", 2, 82, 88, 35, [], false, "", "", []),
				_mk_enemy("enemy_raider_2", "Pyro Outlaw", "PYRO", "chitinoid", "Void Raiders", "Disruptor", "back", 3, 98, 110, 0, ["SLOW"], false, "", "", []),
			]

	return {
		"formation": formation_key,
		"players": players,
		"enemies": enemy_specs,
	}


static func _mk_enemy(
	id: String,
	ename: String,
	short_name: String,
	sp: String,
	efaction: String,
	ai_policy: String,
	row: String,
	row_slot: int,
	hp: int,
	max_hp: int,
	shield: int,
	statuses: Array,
	has_intent: bool,
	intent_skill: String,
	intent_mode: String,
	intent_targets: Array
) -> Dictionary:
	return {
		"id": id,
		"name": ename,
		"short": short_name,
		"species": sp,
		"enemy_faction": efaction,
		"ai_policy": ai_policy,
		"faction": "enemy",
		"row": row, # "front" or "back"
		"row_slot": row_slot,
		"slot_index": row_slot + (4 if row == "back" else 0),
		"hp": hp,
		"max_hp": max_hp,
		"shield": shield,
		"statuses": statuses,
		"alive": true,
		"pending_intent": {
			"active": has_intent,
			"skill_name": intent_skill,
			"target_mode": intent_mode,
			"locked_target_ids": intent_targets,
		},
	}


static func get_enemy_palette(e: Dictionary) -> Dictionary:
	match String(e.get("enemy_faction", "Void Raiders")):
		"Scrap Drones":
			return {
				"primary": Color(0.28, 0.34, 0.42),
				"accent": Color(0.95, 0.62, 0.16),
				"skin": Color(0.42, 0.46, 0.54),
				"emissive": Color(0.22, 0.96, 1.0),
			}
		"Frontier Syndicate":
			return {
				"primary": Color(0.18, 0.14, 0.28),
				"accent": Color(0.94, 0.80, 0.28),
				"skin": Color(0.64, 0.56, 0.68),
				"emissive": Color(1.0, 0.26, 0.62),
			}
		_: # Void Raiders
			return {
				"primary": Color(0.46, 0.12, 0.18),
				"accent": Color(0.98, 0.48, 0.18),
				"skin": Color(0.76, 0.56, 0.44),
				"emissive": Color(1.0, 0.24, 0.32),
			}


# ============================================================================
# Variant-Specific 3D Staging Geometry (Structurally Distinct!)
# ============================================================================

func compute_layout(variant: String, players: Array, enemies: Array) -> Dictionary:
	active_variant = variant
	var player_positions: Dictionary = {}
	var enemy_positions: Dictionary = {}
	var enemy_yaw_overrides: Dictionary = {}
	var enemy_scale_overrides: Dictionary = {}

	# Player Squad (3+1) on left side (-X)
	var p_count := players.size()
	for i in range(p_count):
		var p: Dictionary = players[i]
		var pid := String(p["id"])
		var t := 0.0 if p_count == 1 else (float(i) / float(p_count - 1) - 0.5)
		var z_span := 4.8 if p_count <= 3 else 5.8
		var z := t * z_span
		var arc_x := -0.55 * (1.0 - absf(t) * 2.0) # gentle forward-flank crescent
		player_positions[pid] = Vector3(-4.6 + arc_x, 0.0, z)

	# Partition enemies into Front and Back rows
	var front_list: Array[Dictionary] = []
	var back_list: Array[Dictionary] = []
	for e in enemies:
		if String(e.get("row", "front")) == "back":
			back_list.append(e)
		else:
			front_list.append(e)

	match variant:
		"A":
			# VARIANT A: Chevron Amphitheater + Elevated +0.58m Back-Row Sandstone Terrace
			# Front row forms shallow V; Back row elevates +0.58m and half-slot Z-staggers through gaps
			var f_count := front_list.size()
			var b_count := back_list.size()
			var z_step := 2.15 if f_count <= 3 else 2.05
			for i in range(f_count):
				var e := front_list[i]
				var centered := float(i) - float(f_count - 1) * 0.5
				var z := centered * z_step
				var chevron_x := 3.65 + absf(centered) * 0.32
				enemy_positions[String(e["id"])] = Vector3(chevron_x, 0.0, z)
				enemy_yaw_overrides[String(e["id"])] = -PI * 0.5
				enemy_scale_overrides[String(e["id"])] = 1.12 if String(e["ai_policy"]) == "Boss" else 1.0

			var b_step := 2.25 if b_count <= 3 else 2.12
			var stagger_shift := 0.55 if (f_count == b_count and b_count > 1) else 0.0
			for i in range(b_count):
				var e := back_list[i]
				var centered := float(i) - float(b_count - 1) * 0.5
				var z := centered * b_step - stagger_shift
				var chevron_x := 6.75 + absf(centered) * 0.30
				enemy_positions[String(e["id"])] = Vector3(chevron_x, 0.58, z)
				enemy_yaw_overrides[String(e["id"])] = -PI * 0.5
				enemy_scale_overrides[String(e["id"])] = 1.16 if String(e["ai_policy"]) == "Boss" else 1.0

		"B":
			# VARIANT B: Camera-Aligned 18° Oblique Diagonal Echelon (Flat Mesa, Wide Perspective Lanes)
			# Camera sits at (-X, +Y, +Z), so fanning Back row toward (+X, -Z) opens clean unobstructed lanes!
			var f_count := front_list.size()
			var b_count := back_list.size()
			var f_step := 2.35 if f_count <= 3 else 2.22
			for i in range(f_count):
				var e := front_list[i]
				var centered := float(i) - float(f_count - 1) * 0.5
				var z := centered * f_step + 0.55
				var oblique_x := 3.55 + centered * 0.62
				enemy_positions[String(e["id"])] = Vector3(oblique_x, 0.0, z)
				enemy_yaw_overrides[String(e["id"])] = -PI * 0.5 - 0.16
				enemy_scale_overrides[String(e["id"])] = 1.12 if String(e["ai_policy"]) == "Boss" else 1.0

			var b_step := 2.45 if b_count <= 3 else 2.38
			for i in range(b_count):
				var e := back_list[i]
				var centered := float(i) - float(b_count - 1) * 0.5
				var z := centered * b_step - 1.45
				var oblique_x := 7.65 + centered * 0.75
				enemy_positions[String(e["id"])] = Vector3(oblique_x, 0.0, z)
				enemy_yaw_overrides[String(e["id"])] = -PI * 0.5 - 0.18
				enemy_scale_overrides[String(e["id"])] = 1.15 if String(e["ai_policy"]) == "Boss" else 1.0

		"C":
			# VARIANT C: Curved Ambush Horseshoe Semicircle (+0.36m outer crescent, inward wing aim)
			var anchor := Vector3(1.2, 0.0, 0.0)
			var f_count := front_list.size()
			var b_count := back_list.size()
			var f_radius := 3.45 if f_count <= 3 else 3.75
			for i in range(f_count):
				var e := front_list[i]
				var t := 0.0 if f_count == 1 else (float(i) / float(f_count - 1) - 0.5)
				var ang := t * 1.48 # ~85° inner ambush arc
				var pos := anchor + Vector3(cos(ang) * f_radius, 0.0, sin(ang) * (f_radius + 1.05))
				enemy_positions[String(e["id"])] = pos
				enemy_yaw_overrides[String(e["id"])] = -PI * 0.5 + ang * 0.38
				var sc := 1.14 if String(e["ai_policy"]) == "Boss" else (0.94 if absf(t) > 0.35 else 1.04)
				enemy_scale_overrides[String(e["id"])] = sc

			var b_radius := 6.45 if b_count <= 3 else 6.85
			for i in range(b_count):
				var e := back_list[i]
				var t := 0.0 if b_count == 1 else (float(i) / float(b_count - 1) - 0.5)
				var ang := t * 1.62 - (0.09 if f_count == b_count else 0.0)
				var pos := anchor + Vector3(cos(ang) * b_radius, 0.36, sin(ang) * (b_radius * 0.76))
				enemy_positions[String(e["id"])] = pos
				enemy_yaw_overrides[String(e["id"])] = -PI * 0.5 + ang * 0.35
				var sc := 1.18 if String(e["ai_policy"]) == "Boss" else (0.96 if absf(t) > 0.35 else 1.06)
				enemy_scale_overrides[String(e["id"])] = sc

	# Compute arena bounds for Variant A camera rig
	var p_bounds := _compute_bounds(player_positions.values(), Vector3(-4.6, 1.0, 0.0))
	var e_bounds := _compute_bounds(enemy_positions.values(), Vector3(5.0, 1.0, 0.0))

	_rebuild_arena_staging_props(variant, front_list, back_list, enemy_positions)

	return {
		"player_positions": player_positions,
		"enemy_positions": enemy_positions,
		"enemy_yaw_overrides": enemy_yaw_overrides,
		"enemy_scale_overrides": enemy_scale_overrides,
		"squad_center": p_bounds["center"],
		"squad_span_z": p_bounds["span_z"],
		"enemy_center": e_bounds["center"],
		"enemy_span_z": e_bounds["span_z"],
		"enemy_span_x": e_bounds["span_x"],
	}


func _compute_bounds(points: Array, fallback_center: Vector3) -> Dictionary:
	if points.is_empty():
		return {"center": fallback_center, "span_z": 4.0, "span_x": 2.0}
	var min_x := 999.0
	var max_x := -999.0
	var min_z := 999.0
	var max_z := -999.0
	var avg := Vector3.ZERO
	for v in points:
		var p := v as Vector3
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
		avg += p
	avg /= float(points.size())
	avg.y = 1.05
	return {
		"center": avg,
		"span_z": maxf(3.2, max_z - min_z + 1.8),
		"span_x": maxf(1.6, max_x - min_x + 1.2),
	}


# ============================================================================
# 5 Enemy Target Modes Resolution (Matches Ticket #8 Locked Rules)
# ============================================================================

static func resolve_target_preview(
	target_mode: String,
	primary_id: String,
	selected_row: String,
	enemies: Array
) -> Dictionary:
	var living: Array[Dictionary] = []
	for e in enemies:
		if bool(e.get("alive", true)):
			living.append(e)

	var primary_ids: Array[String] = []
	var secondary_ids: Array[String] = []
	var active_row := selected_row

	if living.is_empty():
		return {"mode": target_mode, "primary": primary_ids, "secondary": secondary_ids, "row": active_row}

	var primary_enemy: Dictionary = living[0]
	for e in living:
		if String(e["id"]) == primary_id:
			primary_enemy = e
			break

	match target_mode:
		"single_enemy":
			primary_ids.append(String(primary_enemy["id"]))
			active_row = String(primary_enemy.get("row", "front"))
		"splash":
			var pid := String(primary_enemy["id"])
			var prow := String(primary_enemy.get("row", "front"))
			var pslot := int(primary_enemy.get("row_slot", 0))
			active_row = prow
			primary_ids.append(pid)
			# Immediate adjacent neighbors in the same row (row_slot ± 1)
			for e in living:
				if String(e["id"]) == pid:
					continue
				if String(e.get("row", "front")) == prow and absi(int(e.get("row_slot", 0)) - pslot) == 1:
					secondary_ids.append(String(e["id"]))
		"row":
			# If selected_row has no living enemies, fall back to the row of primary_enemy
			var row_matches: Array[String] = []
			for e in living:
				if String(e.get("row", "front")) == active_row:
					row_matches.append(String(e["id"]))
			if row_matches.is_empty():
				active_row = String(primary_enemy.get("row", "front"))
				for e in living:
					if String(e.get("row", "front")) == active_row:
						row_matches.append(String(e["id"]))
			primary_ids = row_matches
		"all_enemies":
			for e in living:
				primary_ids.append(String(e["id"]))
			active_row = "all"
		"ricochet":
			# Primary bounces across all living enemies (4 hits stochastic)
			for e in living:
				primary_ids.append(String(e["id"]))
			active_row = "ricochet"

	return {
		"mode": target_mode,
		"primary": primary_ids,
		"secondary": secondary_ids,
		"row": active_row,
	}


# ============================================================================
# Rebuild 3D Staging Props (Terraces, Row Lanes)
# ============================================================================

func _clear_node(root: Node3D) -> void:
	for c in root.get_children():
		c.queue_free()


func _make_unshaded_mat(col: Color, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _rebuild_arena_staging_props(
	variant: String,
	front_list: Array[Dictionary],
	back_list: Array[Dictionary],
	enemy_positions: Dictionary
) -> void:
	_clear_node(_terrace_root)
	_clear_node(_lane_guides_root)

	var has_back := not back_list.is_empty()

	if variant == "A" and has_back:
		# Physical sandstone mesa step for the elevated Back Row (+0.58m)!
		var rock_mat := StandardMaterial3D.new()
		rock_mat.albedo_color = Color(0.27, 0.12, 0.13)
		rock_mat.roughness = 0.94
		var ledge := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.2, 0.58, 10.6)
		ledge.mesh = bm
		ledge.material_override = rock_mat
		ledge.position = Vector3(7.4, 0.29, -0.35)
		_terrace_root.add_child(ledge)

		# Neon amber terrace lip trim so Front vs Back separation reads in 1 glance
		var lip := MeshInstance3D.new()
		var lbm := BoxMesh.new()
		lbm.size = Vector3(0.10, 0.08, 10.6)
		lip.mesh = lbm
		lip.material_override = _make_unshaded_mat(COL_MAGENTA, 0.85)
		lip.position = Vector3(5.82, 0.57, -0.35)
		_terrace_root.add_child(lip)

		# Front-row floor guide strip
		var f_strip := MeshInstance3D.new()
		var fbm := BoxMesh.new()
		fbm.size = Vector3(0.08, 0.03, 9.6)
		f_strip.mesh = fbm
		f_strip.material_override = _make_unshaded_mat(COL_AMBER, 0.55)
		f_strip.position = Vector3(2.85, 0.025, 0.0)
		_lane_guides_root.add_child(f_strip)

	elif variant == "B":
		# Oblique 18° diagonal row divider lanes painted across the flat mesa
		var front_line := MeshInstance3D.new()
		var flm := BoxMesh.new()
		flm.size = Vector3(0.08, 0.03, 10.8)
		front_line.mesh = flm
		front_line.material_override = _make_unshaded_mat(COL_AMBER, 0.45)
		front_line.position = Vector3(2.85, 0.025, 0.45)
		front_line.rotation.y = -0.24
		_lane_guides_root.add_child(front_line)

		if has_back:
			var mid_line := MeshInstance3D.new()
			var mlm := BoxMesh.new()
			mlm.size = Vector3(0.08, 0.03, 11.4)
			mid_line.mesh = mlm
			mid_line.material_override = _make_unshaded_mat(COL_MAGENTA, 0.55)
			mid_line.position = Vector3(5.45, 0.025, -0.20)
			mid_line.rotation.y = -0.26
			_lane_guides_root.add_child(mid_line)

	elif variant == "C":
		# Curved ambush semicircle arcs on the mesa floor + subtle outer crescent rim
		_add_floor_arc(_lane_guides_root, Vector3(1.2, 0.025, 0.0), 3.45, 4.45, -0.82, 0.82, 16, COL_AMBER, 0.48)
		if has_back:
			# Subtle raised outer sandstone crescent platform (+0.36m)
			var rock_mat := StandardMaterial3D.new()
			rock_mat.albedo_color = Color(0.25, 0.11, 0.13)
			rock_mat.roughness = 0.94
			for e in back_list:
				var p: Vector3 = enemy_positions[String(e["id"])]
				var pad := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 1.28
				cm.bottom_radius = 1.48
				cm.height = 0.36
				cm.radial_segments = 10
				pad.mesh = cm
				pad.material_override = rock_mat
				pad.position = Vector3(p.x, 0.18, p.z)
				_terrace_root.add_child(pad)
			_add_floor_arc(_lane_guides_root, Vector3(1.2, 0.03, 0.0), 5.35, 4.85, -0.88, 0.88, 18, COL_MAGENTA, 0.52)


func _add_floor_arc(
	parent: Node3D,
	center: Vector3,
	rx: float,
	rz: float,
	a_start: float,
	a_end: float,
	segs: int,
	col: Color,
	alpha: float
) -> void:
	var mat := _make_unshaded_mat(col, alpha)
	for i in range(segs):
		var t0 := lerpf(a_start, a_end, float(i) / float(segs))
		var t1 := lerpf(a_start, a_end, float(i + 1) / float(segs))
		var p0 := center + Vector3(cos(t0) * rx, 0.0, sin(t0) * rz)
		var p1 := center + Vector3(cos(t1) * rx, 0.0, sin(t1) * rz)
		_add_beam_segment(parent, p0, p1, 0.075, mat)


# ============================================================================
# Rebuild Live 3D Target Previews, Diegetic Ground Rings, and PendingIntents
# ============================================================================

func rebuild_overlays(
	variant: String,
	preview: Dictionary,
	enemies: Array,
	actors: Dictionary,
	selected_skill: Dictionary
) -> void:
	active_variant = variant
	_clear_node(_preview_root)
	_clear_node(_intent_root)
	_clear_node(_ground_rings_root)
	_pulsing_nodes.clear()
	_ricochet_nodes.clear()

	var mode := String(preview.get("mode", "single_enemy"))
	var primary_ids: Array = preview.get("primary", [])
	var secondary_ids: Array = preview.get("secondary", [])
	var is_interrupt := bool(selected_skill.get("is_interrupt", false))

	# 1. Variant B diegetic ground HP/Shield ring indicators (since Variant B hides floating 3D plates!)
	if variant == "B":
		for e in enemies:
			if not bool(e.get("alive", true)):
				continue
			var eid := String(e["id"])
			if not actors.has(eid):
				continue
			var pos: Vector3 = (actors[eid] as DrifterActor3D).home_position
			var hp_pct := float(e["hp"]) / maxf(1.0, float(e["max_hp"]))
			var ring_col := COL_CRIMSON if hp_pct < 0.45 else Color(0.95, 0.45, 0.25)
			_add_ground_ring(_ground_rings_root, pos + Vector3(0.0, 0.04, 0.0), 0.72, 0.84, ring_col, 0.72)
			if int(e.get("shield", 0)) > 0:
				_add_ground_ring(_ground_rings_root, pos + Vector3(0.0, 0.05, 0.0), 0.90, 0.98, COL_CYAN, 0.85)

	# 2. Target-Mode Preview Highlights (Structurally Distinct Per Variant!)
	match mode:
		"single_enemy":
			for pid in primary_ids:
				if actors.has(pid):
					_spawn_target_highlight(variant, (actors[pid] as DrifterActor3D).home_position, COL_CYAN, true, false)

		"splash":
			var p_pos := Vector3.ZERO
			for pid in primary_ids:
				if actors.has(pid):
					p_pos = (actors[pid] as DrifterActor3D).home_position
					_spawn_target_highlight(variant, p_pos, COL_CYAN, true, false)
					if variant == "C":
						# Ground blast radius circle under primary!
						_add_filled_disc(_preview_root, p_pos + Vector3(0.0, 0.04, 0.0), 2.55, COL_ORANGE, 0.20)
						_add_ground_ring(_preview_root, p_pos + Vector3(0.0, 0.05, 0.0), 2.45, 2.58, COL_ORANGE, 0.88)
			for sid in secondary_ids:
				if actors.has(sid):
					var s_pos := (actors[sid] as DrifterActor3D).home_position
					_spawn_target_highlight(variant, s_pos, COL_ORANGE, false, true)
					# Connecting splash arc from Primary -> Neighbor
					_add_arched_tether(_preview_root, p_pos + Vector3(0.0, 1.15, 0.0), s_pos + Vector3(0.0, 1.15, 0.0), 0.75, 0.055, COL_ORANGE, 0.90)

		"row":
			var row_positions: Array[Vector3] = []
			for pid in primary_ids:
				if actors.has(pid):
					var p := (actors[pid] as DrifterActor3D).home_position
					row_positions.append(p)
					_spawn_target_highlight(variant, p, COL_MAGENTA, true, false)
			if not row_positions.is_empty():
				_spawn_row_zone_banner(variant, row_positions, String(preview.get("row", "front")))

		"all_enemies":
			var all_pos: Array[Vector3] = []
			for pid in primary_ids:
				if actors.has(pid):
					var p := (actors[pid] as DrifterActor3D).home_position
					all_pos.append(p)
					_spawn_target_highlight(variant, p, COL_MAGENTA, true, false)
			if not all_pos.is_empty():
				_spawn_all_zone_frame(variant, all_pos)

		"ricochet":
			var bounce_pts: Array[Vector3] = []
			for pid in primary_ids:
				if actors.has(pid):
					var p := (actors[pid] as DrifterActor3D).home_position
					bounce_pts.append(p)
					_spawn_target_highlight(variant, p, COL_GOLD, false, false)
			# Draw glowing zigzag bounce web across living enemies!
			if bounce_pts.size() >= 2:
				var order := _build_ricochet_order(bounce_pts.size())
				for k in range(order.size() - 1):
					var a := bounce_pts[order[k]] + Vector3(0.0, 1.25, 0.0)
					var b := bounce_pts[order[k + 1]] + Vector3(0.0, 1.25, 0.0)
					var seg := _add_beam_segment(_preview_root, a, b, 0.065, _make_unshaded_mat(COL_GOLD, 0.88))
					_ricochet_nodes.append(seg)
			elif bounce_pts.size() == 1:
				_add_ground_ring(_preview_root, bounce_pts[0] + Vector3(0.0, 0.06, 0.0), 1.25, 1.42, COL_GOLD, 0.92)

	# 3. PendingIntent Telegraph Reticles & Threat Lines
	if show_intents:
		for e in enemies:
			if not bool(e.get("alive", true)):
				continue
			var intent: Dictionary = e.get("pending_intent", {})
			if not bool(intent.get("active", false)):
				continue
			var eid := String(e["id"])
			if not actors.has(eid):
				continue
			var e_pos := (actors[eid] as DrifterActor3D).home_position
			var is_e_targeted := primary_ids.has(eid) or secondary_ids.has(eid)
			var locked_targets: Array = intent.get("locked_target_ids", [])
			var breakable := is_interrupt and is_e_targeted
			_spawn_pending_intent_vfx(variant, e_pos, locked_targets, actors, is_e_targeted, breakable)


func _spawn_target_highlight(variant: String, pos: Vector3, col: Color, is_primary: bool, is_secondary: bool) -> void:
	match variant:
		"A":
			# Variant A: Crisp ground pulse ring + elevated corner bracket diamond
			var r_in := 0.84 if is_primary else 0.70
			var r_out := 1.00 if is_primary else 0.82
			var ring := _add_ground_ring(_preview_root, pos + Vector3(0.0, 0.05, 0.0), r_in, r_out, col, 0.95 if is_primary else 0.78)
			_pulsing_nodes.append(ring)
			if is_secondary:
				_add_filled_disc(_preview_root, pos + Vector3(0.0, 0.03, 0.0), 0.76, col, 0.24)
		"B":
			# Variant B: Tall translucent vertical neon holo-spotlight column!
			var cyl := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.74 if is_primary else 0.56
			cm.bottom_radius = 0.96 if is_primary else 0.72
			cm.height = 3.2 if is_primary else 2.2
			cm.radial_segments = 14
			cyl.mesh = cm
			cyl.material_override = _make_unshaded_mat(col, 0.22 if is_primary else 0.14)
			cyl.position = pos + Vector3(0.0, cm.height * 0.5, 0.0)
			_preview_root.add_child(cyl)
			var ring := _add_ground_ring(_preview_root, pos + Vector3(0.0, 0.06, 0.0), 0.88, 1.04, col, 0.96)
			_pulsing_nodes.append(ring)
		"C":
			# Variant C: High-contrast tactical floor bullseye + filled ground target pad
			_add_filled_disc(_preview_root, pos + Vector3(0.0, 0.035, 0.0), 0.98 if is_primary else 0.78, col, 0.26 if is_primary else 0.16)
			var ring := _add_ground_ring(_preview_root, pos + Vector3(0.0, 0.055, 0.0), 0.92 if is_primary else 0.72, 1.08 if is_primary else 0.84, col, 0.98)
			_pulsing_nodes.append(ring)


func _spawn_row_zone_banner(variant: String, positions: Array[Vector3], row_name: String) -> void:
	var min_x := 999.0
	var max_x := -999.0
	var min_z := 999.0
	var max_z := -999.0
	var avg_y := 0.0
	for p in positions:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
		avg_y += p.y
	avg_y /= float(positions.size())

	var col := COL_AMBER if row_name == "front" else COL_MAGENTA
	var cx := (min_x + max_x) * 0.5
	var cz := (min_z + max_z) * 0.5
	var wx := maxf(2.1, (max_x - min_x) + 1.9)
	var wz := maxf(2.6, (max_z - min_z) + 2.2)

	var carpet := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(wx, 0.04, wz)
	carpet.mesh = pm
	carpet.material_override = _make_unshaded_mat(col, 0.22 if variant != "B" else 0.16)
	carpet.position = Vector3(cx, avg_y + 0.03, cz)
	if variant == "B":
		carpet.rotation.y = -0.25
	_preview_root.add_child(carpet)

	# Glowing perimeter border rail
	for side_x in [-wx * 0.5, wx * 0.5]:
		var rail := MeshInstance3D.new()
		var rbm := BoxMesh.new()
		rbm.size = Vector3(0.09, 0.06, wz)
		rail.mesh = rbm
		rail.material_override = _make_unshaded_mat(col, 0.92)
		rail.position = Vector3(cx + side_x, avg_y + 0.05, cz)
		if variant == "B":
			rail.rotation.y = -0.25
		_preview_root.add_child(rail)


func _spawn_all_zone_frame(variant: String, positions: Array[Vector3]) -> void:
	var min_x := 999.0
	var max_x := -999.0
	var min_z := 999.0
	var max_z := -999.0
	for p in positions:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
	var cx := (min_x + max_x) * 0.5
	var cz := (min_z + max_z) * 0.5
	var wx := maxf(3.0, (max_x - min_x) + 2.4)
	var wz := maxf(4.0, (max_z - min_z) + 2.5)

	var zone := MeshInstance3D.new()
	var zm := BoxMesh.new()
	zm.size = Vector3(wx, 0.03, wz)
	zone.mesh = zm
	zone.material_override = _make_unshaded_mat(COL_MAGENTA, 0.16 if variant != "C" else 0.22)
	zone.position = Vector3(cx, 0.035, cz)
	_preview_root.add_child(zone)


func _spawn_pending_intent_vfx(
	_variant: String,
	enemy_pos: Vector3,
	_locked_target_ids: Array,
	_actors: Dictionary,
	is_targeted: bool,
	is_breakable: bool
) -> void:
	# PendingIntent telegraphs stay strictly on the ENEMY side (no cross-arena clutter or player-side rings!)
	var col := COL_CYAN if is_breakable else COL_CRIMSON
	var alpha := 0.56 if is_targeted else 0.90

	# Pulsing warning diamond floating above the winding-up enemy
	var beacon := MeshInstance3D.new()
	var om := BoxMesh.new()
	om.size = Vector3(0.32, 0.32, 0.32)
	beacon.mesh = om
	beacon.material_override = _make_unshaded_mat(col, 0.96)
	beacon.position = enemy_pos + Vector3(0.0, 2.75, 0.0)
	beacon.rotation_degrees = Vector3(45.0, 45.0, 45.0)
	_intent_root.add_child(beacon)
	_pulsing_nodes.append(beacon)

	# Enemy-side ground hazard reticle under the winding-up enemy only
	_add_ground_ring(_intent_root, enemy_pos + Vector3(0.0, 0.08, 0.0), 1.04, 1.16, col, alpha)


func _build_ricochet_order(n: int) -> Array[int]:
	var out: Array[int] = [0]
	var cur := 0
	for step in range(min(4, n + 1)):
		var nxt := (cur + 2) % n if n > 2 else (1 - cur)
		if nxt == cur:
			nxt = (cur + 1) % n
		out.append(nxt)
		cur = nxt
	return out


# ============================================================================
# Low-Level 3D Primitive Helpers
# ============================================================================

func _add_ground_ring(parent: Node3D, pos: Vector3, r_in: float, r_out: float, col: Color, alpha: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = 18
	tm.ring_segments = 6
	mi.mesh = tm
	mi.material_override = _make_unshaded_mat(col, alpha)
	mi.position = pos
	parent.add_child(mi)
	return mi


func _add_filled_disc(parent: Node3D, pos: Vector3, radius: float, col: Color, alpha: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.02
	cm.radial_segments = 20
	mi.mesh = cm
	mi.material_override = _make_unshaded_mat(col, alpha)
	mi.position = pos
	parent.add_child(mi)
	return mi


func _add_beam_segment(parent: Node3D, a: Vector3, b: Vector3, thickness: float, mat: Material) -> MeshInstance3D:
	var dist := a.distance_to(b)
	if dist < 0.01:
		return MeshInstance3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(thickness, thickness, dist)
	mi.mesh = bm
	mi.material_override = mat
	parent.add_child(mi)
	var mid := (a + b) * 0.5
	var up := Vector3.UP if absf((b - a).normalized().y) < 0.98 else Vector3.RIGHT
	mi.look_at_from_position(mid, b, up)
	return mi


func _add_arched_tether(parent: Node3D, a: Vector3, b: Vector3, apex_h: float, thickness: float, col: Color, alpha: float) -> void:
	var mat := _make_unshaded_mat(col, alpha)
	var segs := 10
	var prev := a
	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var pt := a.lerp(b, t)
		pt.y += sin(t * PI) * apex_h
		_add_beam_segment(parent, prev, pt, thickness, mat)
		prev = pt
