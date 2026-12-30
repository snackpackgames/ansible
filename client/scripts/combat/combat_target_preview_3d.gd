class_name CombatTargetPreview3D
extends Node3D

## Ground previews of who a move hits, and warnings over enemies that are winding up.
## A single locked target is marked by the actor itself (reticle and lock ring), so nothing is drawn for it here.
## Everything is unshaded StandardMaterial3D, which WebGL2 handles without warnings.

const COL_CYAN := Color(0.22, 0.94, 1.0, 1.0) # Electric Cyan (#38F0FF)
const COL_ORANGE := Color(1.0, 0.48, 0.18, 1.0) # Orange (#FF7A2E)
const COL_MAGENTA := Color(1.0, 0.24, 0.64, 1.0)
const COL_CRIMSON := Color(1.0, 0.22, 0.28, 1.0) # Crimson (#FF3848)
const COL_GOLD := Color(1.0, 0.90, 0.34, 1.0)
const COL_AMBER := Color(1.0, 0.74, 0.22, 1.0)

var _preview_root := Node3D.new()
var _intent_root := Node3D.new()
var _pulsing_nodes: Array[Node3D] = []
var _ricochet_mat: StandardMaterial3D = null
var _anim_time: float = 0.0


func _init() -> void:
	_preview_root.name = "TargetPreviewRoot"
	add_child(_preview_root)
	_intent_root.name = "IntentTelegraphRoot"
	add_child(_intent_root)


func _process(delta: float) -> void:
	if AccessibilitySettings.reduced_motion:
		return
	_anim_time += delta
	var pulse := 1.0 + sin(_anim_time * 5.0) * 0.08
	for node in _pulsing_nodes:
		node.scale = Vector3(pulse, 1.0, pulse)
	if _ricochet_mat != null:
		_ricochet_mat.albedo_color.a = 0.75 + sin(_anim_time * 8.0) * 0.25


func clear_all() -> void:
	_pulsing_nodes.clear()
	_ricochet_mat = null
	for root in [_preview_root, _intent_root]:
		for c in root.get_children():
			root.remove_child(c)
			c.queue_free()


func rebuild(preview: Dictionary, combatants: Array, actors: Dictionary, skill: Dictionary) -> void:
	clear_all()
	var hit := _positions(preview["primary"], actors)
	match String(preview["mode"]):
		"splash":
			for center in hit:
				_spawn_filled_disc(center, 0.80, COL_CYAN, 0.20)
				for beside in _positions(preview["secondary"], actors):
					_spawn_ground_ring(beside, 0.70, 0.84, COL_ORANGE, 0.85, true)
					_spawn_filled_disc(beside, 0.72, COL_ORANGE, 0.22)
					_spawn_arched_splash_tether(center, beside)
		"row":
			_spawn_rings(hit, COL_MAGENTA)
			if not hit.is_empty():
				_spawn_row_zone_carpet(hit, String(preview["row"]))
		"all_enemies":
			_spawn_rings(hit, COL_MAGENTA)
			if not hit.is_empty():
				_spawn_all_enemies_frame(hit)
		"ricochet":
			_spawn_rings(hit, COL_GOLD)
			if hit.size() > 1:
				_spawn_ricochet_bounce_web(hit, int(preview["bounces"]))
		"single_ally", "single_downed_ally":
			for pos in hit:
				_spawn_filled_disc(pos, 0.80, COL_GOLD if preview["mode"] == "single_downed_ally" else COL_CYAN, 0.24)
				if preview["mode"] == "single_downed_ally":
					_spawn_ground_ring(pos, 0.82, 0.98, COL_GOLD, 0.95, true)

	for c in combatants:
		if String(c["faction"]) == "enemy" and actors.has(String(c["id"])):
			var intent := CombatTargeting.intent_state(c, skill, preview)
			if intent != "":
				_spawn_enemy_intent_telegraph(_get_actor_home_pos(actors[String(c["id"])]), COL_CYAN if intent == "breakable" else COL_CRIMSON)


func _positions(ids: Array, actors: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for id in ids:
		if actors.has(id):
			out.append(_get_actor_home_pos(actors[id]))
	return out


func _spawn_rings(positions: Array[Vector3], col: Color) -> void:
	for pos in positions:
		_spawn_ground_ring(pos, 0.76, 0.90, col, 0.88, true)


func _get_actor_home_pos(actor: Node) -> Vector3:
	if actor != null and "home_position" in actor:
		return actor.home_position
	elif actor != null and actor is Node3D:
		return (actor as Node3D).global_position
	return Vector3.ZERO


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
	var mat := _make_unshaded_mat(COL_ORANGE, 0.90)
	var prev := a + Vector3(0.0, 1.15, 0.0)
	for i in range(1, 9):
		var t := i / 8.0
		var next := a.lerp(b, t) + Vector3(0.0, 1.15 + sin(t * PI) * 0.75, 0.0)
		_spawn_beam(prev, next, 0.055, mat)
		prev = next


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


func _spawn_ricochet_bounce_web(positions: Array[Vector3], bounces: int) -> void:
	_ricochet_mat = _make_unshaded_mat(COL_GOLD, 0.88)
	var n := positions.size()
	var cur := 0
	for _i in range(bounces):
		var next := (cur + 2) % n if n > 2 else 1 - cur
		if _i % 3 == 2 and n > 3:
			next = (cur + 1) % n  # reach the odd places too
		_spawn_beam(positions[cur] + Vector3(0.0, 1.25, 0.0), positions[next] + Vector3(0.0, 1.25, 0.0), 0.065, _ricochet_mat)
		cur = next


func _spawn_beam(a: Vector3, b: Vector3, thickness: float, mat: Material) -> void:
	if a.is_equal_approx(b):
		return
	var beam := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(thickness, thickness, a.distance_to(b))
	beam.mesh = box
	beam.material_override = mat
	var up := Vector3.RIGHT if absf((b - a).normalized().y) > 0.99 else Vector3.UP
	beam.transform = Transform3D(Basis.looking_at(b - a, up), (a + b) * 0.5)
	_preview_root.add_child(beam)


## Stays on the enemy's side: no rings under Drifters and no lines across the arena.
func _spawn_enemy_intent_telegraph(enemy_pos: Vector3, col: Color) -> void:
	var diamond := MeshInstance3D.new()
	diamond.name = "IntentWarningDiamond"
	var box := BoxMesh.new()
	box.size = Vector3(0.32, 0.32, 0.32)
	diamond.mesh = box
	diamond.material_override = _make_unshaded_mat(col, 0.96)
	diamond.rotation_degrees = Vector3(45.0, 45.0, 45.0)
	var holder := Node3D.new()
	holder.position = enemy_pos + Vector3(0.0, 2.75, 0.0)
	holder.add_child(diamond)
	_intent_root.add_child(holder)
	_pulsing_nodes.append(holder)

	var hazard := _spawn_ground_ring(enemy_pos, 1.04, 1.16, col, 0.85, false)
	hazard.name = "IntentHazardRing"
	hazard.reparent(_intent_root, false)
