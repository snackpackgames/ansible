class_name SwarmArenaLayout
extends RefCounted
## Production staggered 2-row Chevron Amphitheater Terrace staging graduated from
## prototype/swarm-arena-staging (4ae0bb4, Ticket #68 / #95).
## Supports 3+1 Drifter Squad vs. 1–8 Enemies (Front shallow V-chevron + elevated +0.58m Back-Row
## sandstone mesa terrace with -0.55m half-slot Z-stagger, Boss/Elite scale hierarchy, and
## dynamic mid-battle slot spawning up to 8 living enemies).

const MAX_PLAYER_SLOTS: int = 4
const MAX_ENEMY_SLOTS: int = 8
const MAX_ROW_SLOTS: int = 4
const BACK_ROW_ELEVATION_Y: float = 0.58
const HALF_SLOT_Z_STAGGER: float = 0.55

const COL_AMBER_LANE := Color(1.0, 0.74, 0.22, 1.0)
const COL_MAGENTA_LIP := Color(1.0, 0.24, 0.64, 1.0)
const COL_TERRACE_MESA := Color(0.36, 0.16, 0.14, 1.0)


## Compute deterministic world positions, yaw overrides, Boss/Elite scales, and camera arena bounds
## for a 3+1 Drifter Squad and 1–8 enemies across Front/Back rows.
static func compute_formation_layout(players: Array, enemies: Array) -> Dictionary:
	var player_positions: Dictionary = {}
	var enemy_positions: Dictionary = {}
	var enemy_yaw_overrides: Dictionary = {}
	var enemy_scale_overrides: Dictionary = {}
	var enemy_rows: Dictionary = {}

	# Compact staggered crescent for 3+1 Drifter Squad (-X side)
	var p_count := mini(players.size(), MAX_PLAYER_SLOTS)
	var z_span := 4.8 if p_count <= 3 else 5.8
	for i in range(p_count):
		var p: Dictionary = players[i]
		var pid := String(p.get("id", "player_%d" % i))
		var t := 0.0 if p_count == 1 else (float(i) / float(p_count - 1) - 0.5)
		var z := t * z_span
		var arc_x := -0.55 * (1.0 - absf(t) * 2.0) # x in [-5.15, -4.60]
		player_positions[pid] = Vector3(-4.6 + arc_x, 0.0, z)

	# Partition enemies into Front and Back rows (up to 8 total, 4 per row)
	var front_list: Array[Dictionary] = []
	var back_list: Array[Dictionary] = []
	for idx in range(mini(enemies.size(), MAX_ENEMY_SLOTS)):
		var e: Dictionary = enemies[idx]
		var row := String(e.get("row", ""))
		if row.is_empty():
			var slot_idx := int(e.get("slot_index", idx))
			row = "back" if slot_idx >= MAX_ROW_SLOTS else "front"
		if row == "back" and back_list.size() < MAX_ROW_SLOTS:
			back_list.append(e)
		elif front_list.size() < MAX_ROW_SLOTS:
			front_list.append(e)
		elif back_list.size() < MAX_ROW_SLOTS:
			back_list.append(e)

	# Front Row: shallow V-chevron (y = 0.0, Z-step 2.05–2.15m)
	var f_count := front_list.size()
	var b_count := back_list.size()
	var f_step := 2.15 if f_count <= 3 else 2.05
	for i in range(f_count):
		var e := front_list[i]
		var eid := String(e.get("id", "enemy_f_%d" % i))
		var centered := float(i) - float(f_count - 1) * 0.5
		var z := centered * f_step
		var chevron_x := 3.65 + absf(centered) * 0.32
		enemy_positions[eid] = Vector3(chevron_x, 0.0, z)
		enemy_yaw_overrides[eid] = -PI * 0.5
		enemy_scale_overrides[eid] = _scale_for_enemy(e, false)
		enemy_rows[eid] = "front"

	# Back Row: elevated +0.58m sandstone mesa terrace + -0.55m half-slot Z-stagger when counts match
	var b_step := 2.25 if b_count <= 3 else 2.12
	var stagger_shift := HALF_SLOT_Z_STAGGER if (f_count == b_count and b_count > 1) else 0.0
	for i in range(b_count):
		var e := back_list[i]
		var eid := String(e.get("id", "enemy_b_%d" % i))
		var centered := float(i) - float(b_count - 1) * 0.5
		var z := centered * b_step - stagger_shift
		var chevron_x := 6.75 + absf(centered) * 0.30
		enemy_positions[eid] = Vector3(chevron_x, BACK_ROW_ELEVATION_Y, z)
		enemy_yaw_overrides[eid] = -PI * 0.5
		enemy_scale_overrides[eid] = _scale_for_enemy(e, true)
		enemy_rows[eid] = "back"

	var p_bounds := _compute_bounds(player_positions.values(), Vector3(-4.8, 1.0, 0.0))
	var e_bounds := _compute_bounds(enemy_positions.values(), Vector3(5.0, 1.0, 0.0))

	return {
		"player_positions": player_positions,
		"enemy_positions": enemy_positions,
		"enemy_yaw_overrides": enemy_yaw_overrides,
		"enemy_scale_overrides": enemy_scale_overrides,
		"enemy_rows": enemy_rows,
		"squad_center": p_bounds["center"],
		"squad_span_z": p_bounds["span_z"],
		"enemy_center": e_bounds["center"],
		"enemy_span_z": e_bounds["span_z"],
		"enemy_span_x": e_bounds["span_x"],
		"formation_label": "%dv%d" % [p_count, f_count + b_count],
	}


static func _scale_for_enemy(enemy: Dictionary, is_back_row: bool) -> float:
	var policy := String(enemy.get("ai_policy", "")).to_lower()
	var tier := String(enemy.get("tier", "")).to_lower()
	if policy == "boss" or tier == "boss" or bool(enemy.get("is_boss", false)):
		return 1.16 if is_back_row else 1.12
	if policy == "elite" or tier == "elite" or bool(enemy.get("is_elite", false)):
		return 1.14 if is_back_row else 1.12
	return 1.0


## Find the next vacant Front/Back enemy slot for mid-battle CombatantSpawned (up to 8 living enemies).
## Returns empty Dictionary if all 8 slots are occupied.
static func find_vacant_enemy_slot(living_enemies: Array, preferred_row: String = "front") -> Dictionary:
	if living_enemies.size() >= MAX_ENEMY_SLOTS:
		return {}
	var used_front := {}
	var used_back := {}
	for e in living_enemies:
		var r := String(e.get("row", "front"))
		var rs := int(e.get("row_slot", int(e.get("slot_index", 0)) % MAX_ROW_SLOTS))
		if r == "back":
			used_back[rs] = true
		else:
			used_front[rs] = true

	var row_order: Array = ["back", "front"] if preferred_row == "back" else ["front", "back"]
	for row_item in row_order:
		var row_name := String(row_item)
		var used_map: Dictionary = used_back if row_name == "back" else used_front
		for s in range(MAX_ROW_SLOTS):
			if not used_map.has(s):
				return {
					"row": row_name,
					"row_slot": s,
					"slot_index": s + (MAX_ROW_SLOTS if row_name == "back" else 0),
				}
	return {}


## Build the visual Chevron Amphitheater Terrace props (amber front lane strip,
## +0.58m sandstone mesa Back-Row terrace, and magenta terrace lip) inside BattleArena.
static func build_terrace_geometry(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "ChevronTerraceArena"
	parent.add_child(root)

	# Amber front lane strip
	var front_strip := MeshInstance3D.new()
	front_strip.name = "FrontLaneAmberStrip"
	var front_box := BoxMesh.new()
	front_box.size = Vector3(0.28, 0.04, 8.8)
	var front_mat := StandardMaterial3D.new()
	front_mat.albedo_color = COL_AMBER_LANE
	front_mat.emission_enabled = true
	front_mat.emission = COL_AMBER_LANE
	front_mat.emission_energy_multiplier = 1.4
	front_strip.mesh = front_box
	front_strip.material_override = front_mat
	front_strip.position = Vector3(3.15, 0.02, 0.0)
	root.add_child(front_strip)

	# Elevated +0.58m sandstone mesa Back-Row terrace
	var terrace := MeshInstance3D.new()
	terrace.name = "BackRowSandstoneTerrace"
	var terrace_box := BoxMesh.new()
	terrace_box.size = Vector3(3.4, BACK_ROW_ELEVATION_Y, 9.8)
	var terrace_mat := StandardMaterial3D.new()
	terrace_mat.albedo_color = COL_TERRACE_MESA
	terrace_mat.roughness = 0.92
	terrace.mesh = terrace_box
	terrace.material_override = terrace_mat
	terrace.position = Vector3(7.15, BACK_ROW_ELEVATION_Y * 0.5, -0.25)
	root.add_child(terrace)

	# Magenta terrace lip along leading edge of Back-Row ledge
	var lip := MeshInstance3D.new()
	lip.name = "BackRowMagentaLip"
	var lip_box := BoxMesh.new()
	lip_box.size = Vector3(0.18, 0.06, 9.85)
	var lip_mat := StandardMaterial3D.new()
	lip_mat.albedo_color = COL_MAGENTA_LIP
	lip_mat.emission_enabled = true
	lip_mat.emission = COL_MAGENTA_LIP
	lip_mat.emission_energy_multiplier = 1.6
	lip.mesh = lip_box
	lip.material_override = lip_mat
	lip.position = Vector3(5.48, BACK_ROW_ELEVATION_Y + 0.02, -0.25)
	root.add_child(lip)

	return root


static func _compute_bounds(positions: Array, fallback_center: Vector3) -> Dictionary:
	if positions.is_empty():
		return {"center": fallback_center, "span_z": 4.0, "span_x": 2.0}
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	var sum := Vector3.ZERO
	for v in positions:
		var p: Vector3 = v
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
		sum += p
	var center := sum / float(positions.size())
	center.y = maxf(center.y, 0.95)
	return {
		"center": center,
		"span_z": maxf(max_z - min_z, 3.0),
		"span_x": maxf(max_x - min_x, 1.5),
	}
