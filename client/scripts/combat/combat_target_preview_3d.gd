class_name CombatTargetPreview3D
extends Node3D

## Graduated 3D Target Previews & Enemy-Side Intent Telegraphs (Map #6, Issue #96).
## Implements live 3D visual indicators for all 5 enemy target modes (SingleEnemy, Splash,
## Row, AllEnemies, Ricochet) plus ally / SingleDownedAlly revive modes, and enemy-side-only
## Pending Intent telegraphs (warning diamonds, enemy hazard rings, steady/unstoppable suppression).
## All geometry uses StandardMaterial3D with unshaded rendering for zero WebGL2 shader warnings.

const COL_CYAN := Color(0.22, 0.94, 1.0, 1.0) # Electric Cyan (#38F0FF)
const COL_ORANGE := Color(1.0, 0.48, 0.18, 1.0) # Orange (#FF7A2E)
const COL_MAGENTA := Color(1.0, 0.24, 0.64, 1.0)
const COL_CRIMSON := Color(1.0, 0.22, 0.28, 1.0) # Crimson (#FF3848)
const COL_GOLD := Color(1.0, 0.90, 0.34, 1.0)
const COL_AMBER := Color(1.0, 0.74, 0.22, 1.0)

var _preview_root: Node3D
var _intent_root: Node3D
var _pulsing_nodes: Array[Node3D] = []
var _spinning_reticles: Array[Node3D] = []
var _ricochet_beams: Array[MeshInstance3D] = []

var _anim_time: float = 0.0
var active_mode: String = "single_enemy"
var active_primary_ids: Array = []
var active_secondary_ids: Array = []
var show_intents: bool = true


func _ready() -> void:
	_preview_root = Node3D.new()
	_preview_root.name = "TargetPreviewRoot"
	add_child(_preview_root)

	_intent_root = Node3D.new()
	_intent_root.name = "IntentTelegraphRoot"
	add_child(_intent_root)


func _process(delta: float) -> void:
	_anim_time += delta

	# Animate pulsing rings and warning diamonds
	var pulse_s := 1.0 + sin(_anim_time * 5.0) * 0.08
	for node in _pulsing_nodes:
		if is_instance_valid(node):
			node.scale = Vector3(pulse_s, 1.0 if node is MeshInstance3D and (node as MeshInstance3D).mesh is TorusMesh else pulse_s, pulse_s)

	# Animate spinning reticles
	for reticle in _spinning_reticles:
		if is_instance_valid(reticle):
			reticle.rotation.y -= delta * 2.8
			reticle.position.y = 1.35 + sin(_anim_time * 5.5) * 0.10

	# Animate ricochet gold plasma bounce web
	if not _ricochet_beams.is_empty():
		var flash := 0.75 + sin(_anim_time * 8.0) * 0.25
		for beam in _ricochet_beams:
			if is_instance_valid(beam) and beam.material_override is StandardMaterial3D:
				var mat: StandardMaterial3D = beam.material_override
				mat.albedo_color = Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, flash)


func clear_all() -> void:
	_clear_node(_preview_root)
	_clear_node(_intent_root)
	_pulsing_nodes.clear()
	_spinning_reticles.clear()
	_ricochet_beams.clear()
	active_primary_ids.clear()
	active_secondary_ids.clear()


## Rebuild 3D visual preview highlights and enemy-side intent telegraphs.
func rebuild_overlays(
	preview: Dictionary,
	enemies: Array,
	players: Array,
	actors: Dictionary,
	selected_skill: Dictionary,
	intents_enabled: bool = true
) -> void:
	clear_all()
	show_intents = intents_enabled

	var mode := String(preview.get("mode", "single_enemy"))
	active_mode = mode
	var primary_ids: Array = preview.get("primary", [])
	var secondary_ids: Array = preview.get("secondary", [])
	active_primary_ids = primary_ids.duplicate()
	active_secondary_ids = secondary_ids.duplicate()

	var is_interrupt := bool(selected_skill.get("is_interrupt", false))

	# 1. Target Mode Visual Previews
	match mode:
		"single_enemy":
			for pid in primary_ids:
				var spid := String(pid)
				if actors.has(spid):
					var pos: Vector3 = _get_actor_home_pos(actors[spid])
					_spawn_single_enemy_preview(pos)

		"splash":
			var primary_pos := Vector3.ZERO
			for pid in primary_ids:
				var spid := String(pid)
				if actors.has(spid):
					primary_pos = _get_actor_home_pos(actors[spid])
					_spawn_ground_ring(primary_pos, 0.88, 1.04, COL_CYAN, 0.95, true)
					_spawn_filled_disc(primary_pos, 2.45, COL_ORANGE, 0.18)
					_spawn_ground_ring(primary_pos, 2.38, 2.50, COL_ORANGE, 0.85, false)

			for sid in secondary_ids:
				var ssid := String(sid)
				if actors.has(ssid):
					var sec_pos: Vector3 = _get_actor_home_pos(actors[ssid])
					_spawn_ground_ring(sec_pos, 0.70, 0.84, COL_ORANGE, 0.85, true)
					_spawn_filled_disc(sec_pos, 0.72, COL_ORANGE, 0.22)
					if primary_pos != Vector3.ZERO:
						_spawn_arched_splash_tether(primary_pos, sec_pos)

		"row":
			var row_positions: Array[Vector3] = []
			for pid in primary_ids:
				var spid := String(pid)
				if actors.has(spid):
					var p := _get_actor_home_pos(actors[spid])
					row_positions.append(p)
					_spawn_ground_ring(p, 0.78, 0.92, COL_MAGENTA, 0.88, true)
			if not row_positions.is_empty():
				_spawn_row_zone_carpet(row_positions, String(preview.get("row", "front")))

		"all_enemies":
			var all_pos: Array[Vector3] = []
			for pid in primary_ids:
				var spid := String(pid)
				if actors.has(spid):
					var p := _get_actor_home_pos(actors[spid])
					all_pos.append(p)
					_spawn_ground_ring(p, 0.76, 0.90, COL_MAGENTA, 0.85, true)
			if not all_pos.is_empty():
				_spawn_all_enemies_frame(all_pos)

		"ricochet":
			var ricochet_pts: Array[Vector3] = []
			for pid in primary_ids:
				var spid := String(pid)
				if actors.has(spid):
					var p := _get_actor_home_pos(actors[spid])
					ricochet_pts.append(p)
					_spawn_ground_ring(p, 0.74, 0.88, COL_GOLD, 0.88, false)
			if ricochet_pts.size() >= 2:
				_spawn_ricochet_bounce_web(ricochet_pts)
			elif ricochet_pts.size() == 1:
				_spawn_ground_ring(ricochet_pts[0], 1.20, 1.38, COL_GOLD, 0.92, true)

		"single_ally", "single_downed_ally":
			var is_revive := (mode == "single_downed_ally")
			var highlight_col := COL_GOLD if is_revive else COL_CYAN
			for pid in primary_ids:
				var spid := String(pid)
				if actors.has(spid):
					var pos: Vector3 = _get_actor_home_pos(actors[spid])
					_spawn_ground_ring(pos, 0.82, 0.98, highlight_col, 0.95, true)
					_spawn_filled_disc(pos, 0.80, highlight_col, 0.24)

	# 2. Enemy-Side-Only Pending Intent Telegraphs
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
			var e_pos: Vector3 = _get_actor_home_pos(actors[eid])
			var is_targeted := primary_ids.has(eid) or secondary_ids.has(eid)

			var has_steady := _combatant_has_steady(e)
			var interruptible := bool(intent.get("interruptible", true))
			var is_breakable := is_interrupt and is_targeted and interruptible and not has_steady

			_spawn_enemy_intent_telegraph(e_pos, is_breakable, is_targeted, interruptible)


func _get_actor_home_pos(actor: Node) -> Vector3:
	if actor != null and "home_position" in actor:
		return actor.home_position
	elif actor != null and actor is Node3D:
		return (actor as Node3D).global_position
	return Vector3.ZERO


func _combatant_has_steady(c: Dictionary) -> bool:
	for s in c.get("statuses", []):
		var kind: String = ""
		if s is Dictionary:
			kind = String(s.get("kind", s.get("id", s.get("name", ""))))
		elif s is String:
			kind = s
		if kind.to_lower() == "steady":
			return true
	return false


# ============================================================================
# Visual Component Builders (Unshaded StandardMaterial3D on WebGL2)
# ============================================================================

func _make_unshaded_mat(col: Color, alpha: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(col.r, col.g, col.b, alpha)
	if alpha < 0.999:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _spawn_single_enemy_preview(pos: Vector3) -> void:
	# Electric Cyan pulsing ground ring
	var ring := _spawn_ground_ring(pos, 0.84, 1.02, COL_CYAN, 0.95, true)
	_spawn_filled_disc(pos, 0.82, COL_CYAN, 0.20)

	# Spinning 3D western bounty reticle at target chest height (1.35m)
	var reticle := Node3D.new()
	reticle.name = "SpinningBountyReticle"
	reticle.position = pos + Vector3(0.0, 1.35, 0.0)
	_preview_root.add_child(reticle)
	_spinning_reticles.append(reticle)

	var ret_mat := _make_unshaded_mat(COL_CYAN, 0.95)
	var ret_mesh := TorusMesh.new()
	ret_mesh.inner_radius = 0.80
	ret_mesh.outer_radius = 0.90
	ret_mesh.rings = 14
	ret_mesh.ring_segments = 6
	var ret_inst := MeshInstance3D.new()
	ret_inst.mesh = ret_mesh
	ret_inst.material_override = ret_mat
	ret_inst.rotation.x = PI * 0.5
	reticle.add_child(ret_inst)

	for i in range(4):
		var prong := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(0.08, 0.30, 0.08)
		prong.mesh = pbox
		prong.material_override = ret_mat
		var a := float(i) * PI * 0.5
		prong.position = Vector3(cos(a) * 0.95, sin(a) * 0.95, 0.0)
		prong.rotation.z = a + PI * 0.5
		reticle.add_child(prong)


func _spawn_ground_ring(pos: Vector3, r_in: float, r_out: float, col: Color, alpha: float, pulse: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = 18
	tm.ring_segments = 6
	mi.mesh = tm
	mi.material_override = _make_unshaded_mat(col, alpha)
	mi.position = pos + Vector3(0.0, 0.05, 0.0)
	_preview_root.add_child(mi)
	if pulse:
		_pulsing_nodes.append(mi)
	return mi


func _spawn_filled_disc(pos: Vector3, radius: float, col: Color, alpha: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.02
	cm.radial_segments = 20
	mi.mesh = cm
	mi.material_override = _make_unshaded_mat(col, alpha)
	mi.position = pos + Vector3(0.0, 0.03, 0.0)
	_preview_root.add_child(mi)
	return mi


func _spawn_arched_splash_tether(a: Vector3, b: Vector3) -> void:
	var mid := (a + b) * 0.5
	var dist := a.distance_to(b)
	var steps := 8
	var prev := a + Vector3(0.0, 1.15, 0.0)
	var mat := _make_unshaded_mat(COL_ORANGE, 0.90)

	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var pt := a.lerp(b, t)
		var h := sin(t * PI) * 0.75 # Arched apex height
		var curr := pt + Vector3(0.0, 1.15 + h, 0.0)

		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var seg_len := prev.distance_to(curr)
		bm.size = Vector3(0.055, 0.055, seg_len)
		seg.mesh = bm
		seg.material_override = mat
		seg.position = (prev + curr) * 0.5
		seg.look_at(curr, Vector3.UP)
		_preview_root.add_child(seg)
		prev = curr


func _spawn_row_zone_carpet(positions: Array[Vector3], row_name: String) -> void:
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

	# Holographic carpet
	var carpet := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(wx, 0.04, wz)
	carpet.mesh = pm
	carpet.material_override = _make_unshaded_mat(col, 0.22)
	carpet.position = Vector3(cx, avg_y + 0.03, cz)
	_preview_root.add_child(carpet)

	# Perimeter rail spanning terrace
	for side_x in [-wx * 0.5, wx * 0.5]:
		var rail := MeshInstance3D.new()
		var rbm := BoxMesh.new()
		rbm.size = Vector3(0.09, 0.06, wz)
		rail.mesh = rbm
		rail.material_override = _make_unshaded_mat(col, 0.92)
		rail.position = Vector3(cx + side_x, avg_y + 0.05, cz)
		_preview_root.add_child(rail)


func _spawn_all_enemies_frame(positions: Array[Vector3]) -> void:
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
	zone.material_override = _make_unshaded_mat(COL_MAGENTA, 0.18)
	zone.position = Vector3(cx, 0.035, cz)
	_preview_root.add_child(zone)

	# Perimeter boundary frame
	for side_z in [-wz * 0.5, wz * 0.5]:
		var bar := MeshInstance3D.new()
		var bbm := BoxMesh.new()
		bbm.size = Vector3(wx, 0.05, 0.08)
		bar.mesh = bbm
		bar.material_override = _make_unshaded_mat(COL_MAGENTA, 0.90)
		bar.position = Vector3(cx, 0.05, cz + side_z)
		_preview_root.add_child(bar)


func _spawn_ricochet_bounce_web(positions: Array[Vector3]) -> void:
	var n := positions.size()
	var order: Array[int] = [0]
	var cur := 0
	for step in range(mini(4, n + 1)):
		var nxt := (cur + 2) % n if n > 2 else (1 - cur)
		if nxt == cur:
			nxt = (cur + 1) % n
		order.append(nxt)
		cur = nxt

	for k in range(order.size() - 1):
		var a := positions[order[k]] + Vector3(0.0, 1.25, 0.0)
		var b := positions[order[k + 1]] + Vector3(0.0, 1.25, 0.0)
		var seg := _spawn_beam_segment(a, b, 0.065, COL_GOLD, 0.88)
		_ricochet_beams.append(seg)


func _spawn_beam_segment(a: Vector3, b: Vector3, thickness: float, col: Color, alpha: float) -> MeshInstance3D:
	var seg := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var seg_len := a.distance_to(b)
	bm.size = Vector3(thickness, thickness, seg_len)
	seg.mesh = bm
	seg.material_override = _make_unshaded_mat(col, alpha)
	seg.position = (a + b) * 0.5
	if seg_len > 0.001:
		seg.look_at(b, Vector3.UP)
	_preview_root.add_child(seg)
	return seg


func _spawn_enemy_intent_telegraph(
	enemy_pos: Vector3,
	is_breakable: bool,
	is_targeted: bool,
	_interruptible: bool
) -> void:
	# PendingIntent telegraphs stay strictly on the ENEMY side (zero player-side rings or cross-arena arcs/lasers)
	var col := COL_CYAN if is_breakable else COL_CRIMSON
	var alpha := 0.60 if is_targeted else 0.92

	# Pulsing warning diamond floating above the winding-up enemy
	var diamond := MeshInstance3D.new()
	diamond.name = "IntentWarningDiamond"
	var om := BoxMesh.new()
	om.size = Vector3(0.32, 0.32, 0.32)
	diamond.mesh = om
	diamond.material_override = _make_unshaded_mat(col, 0.96)
	diamond.position = enemy_pos + Vector3(0.0, 2.75, 0.0)
	diamond.rotation_degrees = Vector3(45.0, 45.0, 45.0)
	_intent_root.add_child(diamond)
	_pulsing_nodes.append(diamond)

	# Enemy-side ground hazard reticle under the winding-up enemy only
	var hazard := MeshInstance3D.new()
	hazard.name = "IntentHazardRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 1.04
	tm.outer_radius = 1.16
	tm.rings = 18
	tm.ring_segments = 6
	hazard.mesh = tm
	hazard.material_override = _make_unshaded_mat(col, alpha)
	hazard.position = enemy_pos + Vector3(0.0, 0.08, 0.0)
	_intent_root.add_child(hazard)


func _clear_node(node: Node) -> void:
	if node == null:
		return
	for c in node.get_children():
		c.queue_free()
