class_name BattleSceneController
extends Node3D

## THROWAWAY PROTOTYPE — Ticket #68 (Map #6)
## Hosts 3 structurally different Staggered 2-Row Swarm Arena Staging & Touch Target-Selection
## Ergonomics variants directly inside BattleArena.tscn, integrated with the locked Variant A
## PS1 Hybrid Cuts camera rig and PendingIntent telegraphs.
##
## Variants (switchable live via bottom bar, Left/Right, [ / ], or F1/F2/F3):
##   A · Chevron Terrace + 3D Tap (elevated +0.58m back ledge, generous 3D hit halos, 2-tap confirm)
##   B · Diagonal Echelon + Roster Dock (18° oblique flat fan, zero 3D plate clutter, 2-row dock)
##   C · Ambush Horseshoe + Drag Reticle (curved 2-arc semicircle, steady-cam drag reticle, scrub pad)

var _cam_rig: PrototypeVariantACamera
var _swarm: PrototypeSwarmVariants
var _hud: PrototypeSwarmHUD
var _switcher: PrototypeSwarmSwitcherBar
var _vfx_root: Node3D

var _actors: Dictionary = {}
var _players: Array = []
var _enemies: Array = []

var _active_variant: String = "A"
var _formation_idx: int = 4 # default "4v8" full swarm stress test!
var _viewport_idx: int = 0
var _intents_enabled: bool = true

var _selected_skill_idx: int = 1 # default Splash so primary + neighbor preview pops immediately
var _selected_enemy_id: String = ""
var _selected_row: String = "front"
var _is_dragging_aim: bool = false
var _busy: bool = false

# CLI capture / showcase flags
var _capture_keyframes_dir: String = ""
var _capture_prefix: String = "web"
var _showcase_mode: bool = false
var _full_demo_mode: bool = false
var _auto_quit: bool = false


func _ready() -> void:
	_parse_cmdline_args()

	_vfx_root = Node3D.new()
	_vfx_root.name = "VFXRoot"
	add_child(_vfx_root)

	_build_frontier_arena()

	_swarm = PrototypeSwarmVariants.new()
	add_child(_swarm)

	_cam_rig = PrototypeVariantACamera.new()
	_cam_rig.name = "BattleCameraRig"
	add_child(_cam_rig)

	_hud = PrototypeSwarmHUD.new()
	_hud.name = "PrototypeSwarmHUD"
	add_child(_hud)

	_switcher = PrototypeSwarmSwitcherBar.new()
	_switcher.name = "PrototypeSwarmSwitcherBar"
	add_child(_switcher)

	_cam_rig.camera_mode_changed.connect(_hud.set_camera_label)
	_cam_rig.letterbox_changed.connect(_switcher.set_letterbox_amount)
	_cam_rig.crit_flash_requested.connect(_switcher.trigger_crit_flash)

	_hud.skill_selected.connect(_on_skill_selected)
	_hud.target_selected.connect(_on_target_selected)
	_hud.row_selected.connect(_on_row_selected)
	_hud.confirm_action_pressed.connect(_on_fire_demo_action)
	_hud.cycle_target_requested.connect(_cycle_target)
	_hud.drag_aim_started.connect(_on_drag_aim_started)
	_hud.drag_aim_updated.connect(_on_drag_aim_updated)
	_hud.drag_aim_ended.connect(_on_drag_aim_ended)
	_hud.camera_nudge_requested.connect(_on_camera_nudge_requested)
	_hud.camera_high_angle_toggled.connect(_on_camera_high_angle_toggled)
	_hud.camera_nudge_reset_requested.connect(_on_camera_nudge_reset)

	_switcher.variant_changed.connect(_on_variant_changed)
	_switcher.formation_cycled.connect(_on_formation_cycled)
	_switcher.viewport_cycled.connect(_on_viewport_cycled)
	_switcher.intents_toggled.connect(_on_intents_toggled)

	_switcher.set_variant_key(_active_variant)
	_switcher.set_intents_enabled(_intents_enabled)
	_load_formation(PrototypeSwarmVariants.FORMATION_ORDER[_formation_idx], false)

	if _capture_keyframes_dir != "":
		_run_keyframe_capture_pipeline()
	elif _full_demo_mode:
		_run_full_3_variant_demo()
	elif _showcase_mode:
		_run_swarm_showcase()
	else:
		_apply_command_camera(false)


func _parse_cmdline_args() -> void:
	for raw in OS.get_cmdline_user_args():
		var arg := String(raw)
		if arg.begins_with("--swarm-variant="):
			var v := arg.substr("--swarm-variant=".length()).to_upper()
			if PrototypeSwarmVariants.VARIANT_META.has(v):
				_active_variant = v
		elif arg.begins_with("--formation="):
			var f := arg.substr("--formation=".length())
			var idx := PrototypeSwarmVariants.FORMATION_ORDER.find(f)
			if idx >= 0:
				_formation_idx = idx
		elif arg.begins_with("--target-mode="):
			var tm := arg.substr("--target-mode=".length())
			for i in range(PrototypeSwarmVariants.TARGET_SKILLS.size()):
				if String(PrototypeSwarmVariants.TARGET_SKILLS[i]["target_mode"]) == tm:
					_selected_skill_idx = i
		elif arg.begins_with("--capture-keyframes="):
			_capture_keyframes_dir = arg.substr("--capture-keyframes=".length())
		elif arg.begins_with("--capture-prefix="):
			_capture_prefix = arg.substr("--capture-prefix=".length())
		elif arg == "--swarm-showcase":
			_showcase_mode = true
		elif arg == "--swarm-full-demo":
			_full_demo_mode = true
		elif arg == "--auto-quit":
			_auto_quit = true


func _process(_delta: float) -> void:
	if _hud != null and _cam_rig != null and _switcher != null:
		var metrics := _hud.update_projections(_cam_rig.camera, _actors)
		var sk: Dictionary = PrototypeSwarmVariants.TARGET_SKILLS[_selected_skill_idx]
		_switcher.update_telemetry(
			_active_variant,
			String(sk["mode_label"]),
			float(metrics.get("min_sep_px", 0.0)),
			int(metrics.get("overlap_pairs", 0)),
			_cam_rig.get_telemetry()
		)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo or _busy:
		return
	var k := event as InputEventKey
	match k.keycode:
		KEY_1:
			_select_skill_by_index(0)
		KEY_2:
			_select_skill_by_index(1)
		KEY_3:
			_select_skill_by_index(2)
		KEY_4:
			_select_skill_by_index(3)
		KEY_5:
			_select_skill_by_index(4)
		KEY_A:
			_cycle_target(-1)
		KEY_D:
			_cycle_target(1)
		KEY_W, KEY_S, KEY_TAB:
			_on_row_selected("back" if _selected_row == "front" else "front", false)
		KEY_Q:
			_on_camera_nudge_requested(-10.0, 0.0)
		KEY_E:
			_on_camera_nudge_requested(10.0, 0.0)
		KEY_T:
			_on_camera_high_angle_toggled()
		KEY_C:
			_on_camera_nudge_reset()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_on_fire_demo_action()


# ============================================================================
# Formation & Staging Setup
# ============================================================================

func _load_formation(formation_key: String, snap_cam: bool = true) -> void:
	for a in _actors.values():
		if is_instance_valid(a):
			a.queue_free()
	_actors.clear()

	var fdata := PrototypeSwarmVariants.build_formation_data(formation_key)
	_players = fdata["players"]
	_enemies = fdata["enemies"]
	_switcher.set_formation_label(formation_key)

	var layout := _swarm.compute_layout(_active_variant, _players, _enemies)
	var p_positions: Dictionary = layout["player_positions"]
	var e_positions: Dictionary = layout["enemy_positions"]
	var e_yaws: Dictionary = layout["enemy_yaw_overrides"]
	var e_scales: Dictionary = layout["enemy_scale_overrides"]

	for p in _players:
		var pid := String(p["id"])
		var actor := DrifterActor3D.new()
		var pal := DrifterRoster.get_palette_for(pid if pid != "drifter_guest" else "drifter_vega", 1 if pid == "drifter_guest" else 0)
		add_child(actor)
		actor.setup(p, pal, p_positions[pid])
		actor.set_active_turn(pid == "drifter_vega")
		_actors[pid] = actor

	for e in _enemies:
		var eid := String(e["id"])
		var actor := DrifterActor3D.new()
		var pal := PrototypeSwarmVariants.get_enemy_palette(e)
		add_child(actor)
		actor.setup(e, pal, e_positions[eid])
		var yaw_override := float(e_yaws.get(eid, -PI * 0.5))
		actor.rotation.y = yaw_override - (-PI * 0.5)
		var sc := float(e_scales.get(eid, 1.0))
		actor.scale = Vector3.ONE * sc
		_actors[eid] = actor

	_cam_rig.set_arena_bounds(
		layout["squad_center"],
		float(layout["squad_span_z"]),
		layout["enemy_center"],
		float(layout["enemy_span_z"]),
		float(layout["enemy_span_x"]),
		formation_key
	)

	# Pick a good default front-center enemy so Splash clearly shows 2 neighbors!
	_selected_enemy_id = _pick_default_enemy_id()
	_selected_row = "front"
	_refresh_preview_and_hud()
	if snap_cam:
		_apply_preview_camera(false)


func _restage_current_variant(snap_cam: bool = false) -> void:
	var layout := _swarm.compute_layout(_active_variant, _players, _enemies)
	var p_positions: Dictionary = layout["player_positions"]
	var e_positions: Dictionary = layout["enemy_positions"]
	var e_yaws: Dictionary = layout["enemy_yaw_overrides"]
	var e_scales: Dictionary = layout["enemy_scale_overrides"]

	for p in _players:
		var pid := String(p["id"])
		if _actors.has(pid):
			var actor: DrifterActor3D = _actors[pid]
			actor.home_position = p_positions[pid]
			actor.global_position = p_positions[pid]

	for e in _enemies:
		var eid := String(e["id"])
		if _actors.has(eid):
			var actor: DrifterActor3D = _actors[eid]
			actor.home_position = e_positions[eid]
			actor.global_position = e_positions[eid]
			var yaw_override := float(e_yaws.get(eid, -PI * 0.5))
			actor.rotation.y = yaw_override - (-PI * 0.5)
			actor.scale = Vector3.ONE * float(e_scales.get(eid, 1.0))

	_cam_rig.set_arena_bounds(
		layout["squad_center"],
		float(layout["squad_span_z"]),
		layout["enemy_center"],
		float(layout["enemy_span_z"]),
		float(layout["enemy_span_x"]),
		PrototypeSwarmVariants.FORMATION_ORDER[_formation_idx]
	)
	_refresh_preview_and_hud()
	_apply_preview_camera(snap_cam)


func _pick_default_enemy_id() -> String:
	var front: Array[Dictionary] = []
	for e in _enemies:
		if bool(e.get("alive", true)) and String(e.get("row", "front")) == "front":
			front.append(e)
	if not front.is_empty():
		return String(front[front.size() / 2]["id"])
	return String(_enemies[0]["id"]) if not _enemies.is_empty() else ""


func _refresh_preview_and_hud() -> void:
	var sk: Dictionary = PrototypeSwarmVariants.TARGET_SKILLS[_selected_skill_idx]
	var tmode := String(sk["target_mode"])
	var preview := PrototypeSwarmVariants.resolve_target_preview(tmode, _selected_enemy_id, _selected_row, _enemies)
	_selected_row = String(preview.get("row", _selected_row))

	var primary_ids: Array = preview.get("primary", [])
	for e in _enemies:
		var eid := String(e["id"])
		if _actors.has(eid):
			var actor: DrifterActor3D = _actors[eid]
			# Show classic spinning bounty crosshairs on primary targets in Variant A (and single-lock in C)
			var show_ret := primary_ids.has(eid) and (_active_variant == "A" or (_active_variant == "C" and tmode == "single_enemy"))
			actor.set_targeted(show_ret)

	_swarm.show_intents = _intents_enabled
	_swarm.rebuild_overlays(_active_variant, preview, _enemies, _actors, sk)
	_hud.refresh_ui(
		_active_variant,
		PrototypeSwarmVariants.FORMATION_ORDER[_formation_idx],
		_players,
		_enemies,
		sk,
		preview,
		_intents_enabled
	)


func _apply_command_camera(instant: bool = false) -> void:
	var vega: DrifterActor3D = _actors.get("drifter_vega", null)
	var actor_pos := vega.home_position if vega != null else Vector3(-4.6, 0.0, -2.5)
	_cam_rig.set_mode_command_over_shoulder(actor_pos, _cam_rig.enemy_center)
	if instant:
		_cam_rig.force_snap_to_desired()


func _apply_preview_camera(instant: bool = false) -> void:
	var sk: Dictionary = PrototypeSwarmVariants.TARGET_SKILLS[_selected_skill_idx]
	var tmode := String(sk["target_mode"])
	var vega: DrifterActor3D = _actors.get("drifter_vega", null)
	var actor_pos := vega.home_position if vega != null else Vector3(-4.6, 0.0, -2.5)

	# Automatically lift camera slightly (+0.90m) whenever targeting a Back Row unit or Back Row sweep!
	_cam_rig.set_back_row_focus(_selected_row == "back")

	# Variant C holds the wide 3/4 view steady while actively dragging so enemies never jump under the thumb!
	if _is_dragging_aim:
		var t_pos := (_actors[_selected_enemy_id] as DrifterActor3D).home_position if _actors.has(_selected_enemy_id) else _cam_rig.enemy_center
		_cam_rig.set_mode_target_lock_ex(actor_pos, t_pos, false, true)
		if instant:
			_cam_rig.force_snap_to_desired()
		return

	if tmode in ["row", "all_enemies", "ricochet"]:
		_cam_rig.set_mode_target_lock_ex(actor_pos, _cam_rig.enemy_center, true, false)
	elif tmode == "splash":
		# Splash spans 2-3 adjacent enemies, so frame the 3/4 wide command view slightly nudged to keep neighbors visible!
		_cam_rig.set_mode_command_over_shoulder(actor_pos, _cam_rig.enemy_center)
	else:
		# SingleEnemy: Variant A outside-flank 2-shot lock (or wide view for B's Roster Dock comparison)
		if _actors.has(_selected_enemy_id):
			var t_pos := (_actors[_selected_enemy_id] as DrifterActor3D).home_position
			_cam_rig.set_mode_target_lock_ex(actor_pos, t_pos, false, false)
		else:
			_cam_rig.set_mode_command_over_shoulder(actor_pos, _cam_rig.enemy_center)

	if instant:
		_cam_rig.force_snap_to_desired()


# ============================================================================
# Interactive Callbacks
# ============================================================================

func _on_variant_changed(v: String) -> void:
	_active_variant = v
	_restage_current_variant(false)
	var meta: Dictionary = PrototypeSwarmVariants.VARIANT_META.get(v, {})
	_hud.set_dispatch("VARIANT %s · %s — %s" % [v, String(meta.get("staging", "")), String(meta.get("ergonomics", ""))])


func _on_formation_cycled() -> void:
	_formation_idx = (_formation_idx + 1) % PrototypeSwarmVariants.FORMATION_ORDER.size()
	var fkey := PrototypeSwarmVariants.FORMATION_ORDER[_formation_idx]
	_load_formation(fkey, true)
	_hud.set_dispatch("FORMATION SWITCHED -> %s (%d ENEMIES)" % [fkey.to_upper(), _enemies.size()])


func _on_viewport_cycled() -> void:
	_viewport_idx = (_viewport_idx + 1) % PrototypeSwarmSwitcherBar.VIEWPORTS.size()
	_switcher.set_viewport_index(_viewport_idx)
	var vp_cfg: Dictionary = PrototypeSwarmSwitcherBar.VIEWPORTS[_viewport_idx]
	var sz: Vector2i = vp_cfg["size"]
	DisplayServer.window_set_size(sz)
	_hud.set_dispatch("VIEWPORT -> %s (%dx%d)" % [String(vp_cfg["label"]), sz.x, sz.y])


func _on_intents_toggled() -> void:
	_intents_enabled = not _intents_enabled
	_switcher.set_intents_enabled(_intents_enabled)
	_refresh_preview_and_hud()
	_hud.set_dispatch("PENDING INTENT TELEGRAPHS: %s" % ("ENABLED" if _intents_enabled else "HIDDEN"))


func _select_skill_by_index(idx: int) -> void:
	if idx < 0 or idx >= PrototypeSwarmVariants.TARGET_SKILLS.size():
		return
	_selected_skill_idx = idx
	var sk: Dictionary = PrototypeSwarmVariants.TARGET_SKILLS[idx]
	_refresh_preview_and_hud()
	_apply_preview_camera(false)
	_hud.set_dispatch("TARGET MODE -> %s (%s)" % [String(sk["mode_label"]).to_upper(), String(sk["name"])])


func _on_skill_selected(skill_id: String) -> void:
	if _busy:
		return
	for i in range(PrototypeSwarmVariants.TARGET_SKILLS.size()):
		if String(PrototypeSwarmVariants.TARGET_SKILLS[i]["id"]) == skill_id:
			_select_skill_by_index(i)
			return


func _on_target_selected(enemy_id: String, confirm_if_same: bool) -> void:
	if _busy:
		return
	if confirm_if_same and enemy_id == _selected_enemy_id:
		_on_fire_demo_action()
		return
	_selected_enemy_id = enemy_id
	for e in _enemies:
		if String(e["id"]) == enemy_id:
			_selected_row = String(e.get("row", "front"))
			_hud.set_dispatch("LOCKED TARGET -> %s (%s ROW)%s" % [
				String(e["name"]).to_upper(),
				_selected_row.to_upper(),
				" · TAP AGAIN TO FIRE!" if confirm_if_same else "",
			])
			break
	_refresh_preview_and_hud()
	_apply_preview_camera(false)


func _on_row_selected(row_name: String, confirm_if_same: bool) -> void:
	if _busy:
		return
	var sk: Dictionary = PrototypeSwarmVariants.TARGET_SKILLS[_selected_skill_idx]
	if confirm_if_same and String(sk["target_mode"]) == "row" and row_name == _selected_row:
		_on_fire_demo_action()
		return
	_selected_row = row_name
	# Also snap selected_enemy_id to a living enemy in that row
	for e in _enemies:
		if bool(e.get("alive", true)) and String(e.get("row", "front")) == row_name:
			_selected_enemy_id = String(e["id"])
			break
	_refresh_preview_and_hud()
	_apply_preview_camera(false)
	_hud.set_dispatch("LOCKED ROW -> %s ROW" % row_name.to_upper())


func _cycle_target(step: int) -> void:
	if _busy or _enemies.is_empty():
		return
	var sk: Dictionary = PrototypeSwarmVariants.TARGET_SKILLS[_selected_skill_idx]
	if String(sk["target_mode"]) == "row":
		_on_row_selected("back" if _selected_row == "front" else "front", false)
		return
	var idx := 0
	for i in range(_enemies.size()):
		if String(_enemies[i]["id"]) == _selected_enemy_id:
			idx = i
			break
	idx = posmod(idx + step, _enemies.size())
	_on_target_selected(String(_enemies[idx]["id"]), false)


func _on_drag_aim_started() -> void:
	if _busy:
		return
	_is_dragging_aim = true
	_apply_preview_camera(false)
	_hud.set_dispatch("DRAG-TO-AIM ACTIVE — CAMERA STEADY WHILE SCRUBBING")


func _on_drag_aim_updated(enemy_id: String, row_name: String) -> void:
	if _busy:
		return
	_selected_enemy_id = enemy_id
	_selected_row = row_name
	_refresh_preview_and_hud()


func _on_drag_aim_ended() -> void:
	if _busy:
		return
	_is_dragging_aim = false
	_apply_preview_camera(false)
	_hud.set_dispatch("TARGET LOCKED — RELEASED INTO VARIANT A CAMERA")


func _on_camera_nudge_requested(delta_yaw_deg: float, delta_elev: float) -> void:
	_cam_rig.nudge_targeting_camera(delta_yaw_deg, delta_elev)
	_hud.set_dispatch("TARGETING CAM ADJUSTED -> YAW %+.0f° | LIFT +%.1fm" % [_cam_rig.target_cam_yaw_deg, _cam_rig.target_cam_elev])


func _on_camera_high_angle_toggled() -> void:
	var next := not _cam_rig.high_angle_mode
	_cam_rig.set_high_angle_mode(next)
	_hud.set_high_angle_indicator(next)
	_hud.set_dispatch("TARGETING VIEW -> %s" % ("HIGH TACTICAL ANGLE (+2.1m LIFT FOR BACK ROW)" if next else "STANDARD 3/4 WIDE"))


func _on_camera_nudge_reset() -> void:
	_cam_rig.reset_targeting_nudge()
	_hud.set_high_angle_indicator(false)
	_hud.set_dispatch("TARGETING CAMERA ANGLE RESET")


# ============================================================================
# Live Fire Demo (Tests Variant A Camera Transitions + Multi-Hit VFX!)
# ============================================================================

func _on_fire_demo_action() -> void:
	if _busy:
		return
	_busy = true
	# Reset manual targeting camera nudge when firing so PS1 Hybrid Cuts stay razor-crisp!
	_cam_rig.reset_targeting_nudge()
	_hud.set_high_angle_indicator(false)
	var sk: Dictionary = PrototypeSwarmVariants.TARGET_SKILLS[_selected_skill_idx]
	var tmode := String(sk["target_mode"])
	var is_sig := bool(sk["is_signature"])
	var is_aoe := tmode in ["row", "all_enemies", "ricochet"]
	var preview := PrototypeSwarmVariants.resolve_target_preview(tmode, _selected_enemy_id, _selected_row, _enemies)

	var vega: DrifterActor3D = _actors.get("drifter_vega", null)
	var actor_pos := vega.home_position if vega != null else Vector3(-4.6, 0.0, -2.5)
	var primary_ids: Array = preview.get("primary", [])
	var secondary_ids: Array = preview.get("secondary", [])
	var first_tpos := _cam_rig.enemy_center
	if not primary_ids.is_empty() and _actors.has(primary_ids[0]):
		first_tpos = (_actors[primary_ids[0]] as DrifterActor3D).home_position

	_hud.set_dispatch("★ VEGA USES %s (%s)!" % [String(sk["name"]).to_upper(), String(sk["mode_label"]).to_upper()])

	# Beat 1: Variant A Selective Cut-In (0-AP brisk 3/4 punch vs 1-2 AP Dutch close-up)
	_cam_rig.set_mode_action_cutin_ex(actor_pos, first_tpos, true, is_sig, tmode == "all_enemies")
	if vega != null:
		vega.play_attack_lunge()
	await get_tree().create_timer(0.45 if is_sig else 0.24).timeout

	# Beat 2: Impact Focus + Plasma Bolts / Ricochet Bounces
	_cam_rig.set_mode_impact_focus_ex(first_tpos, actor_pos, tmode == "all_enemies", is_aoe or tmode == "splash")
	var muzzle := vega.get_muzzle_world_position() if vega != null else actor_pos + Vector3(0.5, 1.25, 0.0)

	if tmode == "ricochet" and not primary_ids.is_empty():
		var prev_p := muzzle
		for bounce in range(4):
			var tid := String(primary_ids[(bounce * 2) % primary_ids.size()])
			var tnode: DrifterActor3D = _actors[tid]
			var hit_p := tnode.home_position + Vector3(0.0, 1.25, 0.0)
			await _spawn_bolt(prev_p, hit_p, PrototypeSwarmVariants.COL_GOLD, 0.11)
			tnode.play_hit_recoil(bounce == 3)
			_hud.spawn_floating_popup(_cam_rig.camera, tnode.get_head_world_position(), "BOUNCE -%d" % (24 + bounce * 6), PrototypeSwarmVariants.COL_GOLD)
			prev_p = hit_p
	else:
		var all_hits: Array = []
		for pid in primary_ids:
			all_hits.append({"id": pid, "primary": true})
		for sid in secondary_ids:
			all_hits.append({"id": sid, "primary": false})
		if not all_hits.is_empty():
			var lead_node: DrifterActor3D = _actors[String(all_hits[0]["id"])]
			await _spawn_bolt(muzzle, lead_node.home_position + Vector3(0.0, 1.25, 0.0), PrototypeSwarmVariants.COL_AMBER, 0.15)
		for h in all_hits:
			var tnode: DrifterActor3D = _actors[String(h["id"])]
			var is_p := bool(h["primary"])
			tnode.play_hit_recoil(is_p and is_sig)
			var dmg := 48 if is_p else 26
			var tag := ("-%d" % dmg) if is_p else ("SPLASH -%d" % dmg)
			if bool(sk["is_interrupt"]):
				tag += " [BREAK]"
			_hud.spawn_floating_popup(
				_cam_rig.camera,
				tnode.get_head_world_position(),
				tag,
				PrototypeSwarmVariants.COL_AMBER if is_p else PrototypeSwarmVariants.COL_ORANGE
			)
		await get_tree().create_timer(0.48).timeout

	_busy = false
	_apply_preview_camera(false)
	_hud.set_dispatch("READY · TEST ANOTHER MODE [1–5] OR SWITCH VARIANT [◀ / ▶]")


func _spawn_bolt(from_pos: Vector3, to_pos: Vector3, col: Color, dur: float) -> void:
	var bolt := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.14, 1.05)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	bolt.mesh = bm
	bolt.material_override = mat
	_vfx_root.add_child(bolt)
	bolt.look_at_from_position(from_pos, to_pos, Vector3.UP)
	var tw := create_tween()
	tw.tween_property(bolt, "global_position", to_pos, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	bolt.queue_free()


# ============================================================================
# Deterministic Keyframe Capture & Showcase Reel Pipelines
# ============================================================================

func _run_keyframe_capture_pipeline() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_keyframes_dir)
	await get_tree().process_frame
	await get_tree().process_frame

	# Capture 5 crisp comparison shots for each Variant (A, B, C):
	# 01: 4v8 Splash (shows Front/Back silhouette spacing + Primary/Neighbor highlight + PendingIntents)
	# 02: 4v8 Row (shows Row sweep preview & row selection affordance)
	# 03: 4v8 Ricochet (shows Ricochet multi-bounce web preview)
	# 04: 4v8 SingleEnemy (shows Variant A outside-flank 2-shot lock with 8-enemy swarm!)
	# 05: 4v8 AllEnemies (shows full-swarm AoE lock)
	var beats := [
		{"tag": "01_4v8_splash", "formation": "4v8", "skill_idx": 1},
		{"tag": "02_4v8_row", "formation": "4v8", "skill_idx": 2},
		{"tag": "03_4v8_ricochet", "formation": "4v8", "skill_idx": 4},
		{"tag": "04_4v8_single_lock", "formation": "4v8", "skill_idx": 0},
		{"tag": "05_4v8_all_aoe", "formation": "4v8", "skill_idx": 3},
	]

	for v in ["A", "B", "C"]:
		_active_variant = v
		_switcher.set_variant_key(v)
		for b in beats:
			_formation_idx = PrototypeSwarmVariants.FORMATION_ORDER.find(String(b["formation"]))
			_selected_skill_idx = int(b["skill_idx"])
			_load_formation(String(b["formation"]), true)
			_apply_preview_camera(true)
			# Let UI layout & 3D->2D projections settle cleanly across 3 rendered frames
			for _f in range(4):
				await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			var fname := "%s_variant_%s_%s.png" % [_capture_prefix, v, String(b["tag"])]
			img.save_png(_capture_keyframes_dir.path_join(fname))
			print("[SWARM PROTO] Saved keyframe: ", fname)

	get_tree().quit(0)


func _run_swarm_showcase() -> void:
	# Deterministic ~12s showcase for MovieWriter MP4/GIF capture of the active variant
	_formation_idx = PrototypeSwarmVariants.FORMATION_ORDER.find("4v8")
	_selected_skill_idx = 1 # Splash
	_load_formation("4v8", true)
	_apply_command_camera(true)
	await get_tree().create_timer(1.2).timeout

	# Cycle through Splash -> Row (Front then Back) -> AllEnemies -> Ricochet -> Single Lock + Fire!
	_select_skill_by_index(1) # Splash
	await get_tree().create_timer(1.6).timeout
	_select_skill_by_index(2) # Row Front
	await get_tree().create_timer(1.3).timeout
	_on_row_selected("back", false) # Row Back
	await get_tree().create_timer(1.3).timeout
	_select_skill_by_index(3) # AllEnemies
	await get_tree().create_timer(1.3).timeout
	_select_skill_by_index(4) # Ricochet
	await get_tree().create_timer(1.5).timeout
	await _on_fire_demo_action()
	await get_tree().create_timer(0.8).timeout
	_select_skill_by_index(0) # SingleEnemy outside-flank lock
	await get_tree().create_timer(1.6).timeout

	if _auto_quit:
		get_tree().quit(0)


func _run_full_3_variant_demo() -> void:
	# Continuous ~30s unified demo showing all 3 variants (A -> B -> C) live inside BattleArena.tscn!
	# --- OPTION A: Chevron Terrace (+0.58m Back Ledge) + Direct 3D Tap ---
	_active_variant = "A"
	_switcher.set_variant_key("A")
	_formation_idx = PrototypeSwarmVariants.FORMATION_ORDER.find("4v8")
	_selected_skill_idx = 1 # Splash
	_load_formation("4v8", true)
	_apply_command_camera(true)
	_hud.set_dispatch("OPTION A · CHEVRON TERRACE (+0.58m BACK LEDGE) + DIRECT 3D TAP (4v8)")
	await get_tree().create_timer(1.8).timeout

	_select_skill_by_index(2) # Row Front
	_hud.set_dispatch("OPTION A · ROW MODE (FRONT ROW CARPET + FLOATING ROW PILLS)")
	await get_tree().create_timer(1.3).timeout
	_on_row_selected("back", false) # Row Back
	_hud.set_dispatch("OPTION A · BACK ROW ELEVATED TERRACE SWEEP")
	await get_tree().create_timer(1.3).timeout
	_select_skill_by_index(4) # Ricochet
	_hud.set_dispatch("OPTION A · RICOCHET ZIGZAG PREVIEW + LIVE FIRE DEMO")
	await get_tree().create_timer(1.2).timeout
	await _on_fire_demo_action()
	await get_tree().create_timer(0.6).timeout
	_select_skill_by_index(0) # SingleEnemy outside-flank lock
	_hud.set_dispatch("OPTION A · SINGLE-ENEMY OUTSIDE-FLANK 2-SHOT LOCK")
	await get_tree().create_timer(1.5).timeout

	# --- OPTION B: 18° Oblique Diagonal Echelon + 2-Row Tactical Target Roster Dock ---
	_switcher.set_variant_key("B")
	_on_variant_changed("B")
	_select_skill_by_index(1) # Splash
	_hud.set_dispatch("OPTION B · 18° DIAGONAL ECHELON + 2-ROW ROSTER DOCK (ZERO 3D PLATE CLUTTER)")
	await get_tree().create_timer(1.8).timeout

	_select_skill_by_index(2) # Row Front
	_hud.set_dispatch("OPTION B · ROW MODE (FRONT COLUMN + VERTICAL HOLO SPOTLIGHTS)")
	await get_tree().create_timer(1.3).timeout
	_on_row_selected("back", false) # Row Back
	await get_tree().create_timer(1.2).timeout
	_select_skill_by_index(3) # AllEnemies
	_hud.set_dispatch("OPTION B · ALL-ENEMIES SWARM LOCK (4v8)")
	await get_tree().create_timer(1.3).timeout
	_select_skill_by_index(1) # Splash live fire demo!
	_hud.set_dispatch("OPTION B · SPLASH + BREAKABLE PENDING INTENT LIVE FIRE")
	await get_tree().create_timer(0.9).timeout
	await _on_fire_demo_action()
	await get_tree().create_timer(0.6).timeout

	# --- OPTION C: Curved Ambush Horseshoe + Magnetic Drag-to-Aim Reticle & Scrub Pad ---
	_switcher.set_variant_key("C")
	_on_variant_changed("C")
	_select_skill_by_index(1) # Splash
	_hud.set_dispatch("OPTION C · CURVED AMBUSH HORSESHOE + DRAG-TO-AIM RETICLE & SCRUB PAD")
	await get_tree().create_timer(1.6).timeout

	# Simulate steady-camera magnetic drag across 3 targets (Front -> Back -> Front)
	_on_drag_aim_started()
	for demo_id in ["enemy_riot_1", "enemy_baron", "enemy_raider_1"]:
		_hud.set_demo_drag_reticle(demo_id)
		_on_drag_aim_updated(demo_id, "back" if demo_id == "enemy_baron" else "front")
		_hud.set_dispatch("OPTION C · STEADY-CAM MAGNETIC DRAG RETICLE -> %s" % demo_id.to_upper())
		await get_tree().create_timer(0.85).timeout
	_hud.clear_demo_drag_reticle()
	_on_drag_aim_ended()
	await get_tree().create_timer(1.0).timeout

	_select_skill_by_index(2) # Row
	_hud.set_dispatch("OPTION C · ROW SWEEP + LASER INTENT BEAMS + TELEMETRY RIBBON")
	await get_tree().create_timer(1.3).timeout
	_select_skill_by_index(4) # Ricochet
	_hud.set_dispatch("OPTION C · RICOCHET CONSTELLATION + LIVE FIRE DEMO")
	await get_tree().create_timer(1.0).timeout
	await _on_fire_demo_action()
	await get_tree().create_timer(0.8).timeout
	_select_skill_by_index(0) # Single Lock finale
	_hud.set_dispatch("ALL 3 OPTIONS COMPLETE · A (TERRACE) | B (ROSTER DOCK) | C (HORSESHOE DRAG)")
	await get_tree().create_timer(1.5).timeout

	if _auto_quit:
		get_tree().quit(0)


# ============================================================================
# Neon Spaghetti Western Frontier Mesa Arena (Shared Real Production Arena)
# ============================================================================

func _build_frontier_arena() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.05, 0.03, 0.14)
	sky_mat.sky_horizon_color = Color(0.46, 0.14, 0.28)
	sky_mat.ground_bottom_color = Color(0.10, 0.04, 0.06)
	sky_mat.ground_horizon_color = Color(0.32, 0.12, 0.18)
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.24, 0.40)
	env.ambient_light_energy = 0.88
	env.fog_enabled = true
	env.fog_light_color = Color(0.30, 0.11, 0.22)
	env.fog_density = 0.009

	var world_env := WorldEnvironment.new()
	world_env.name = "FrontierEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.78, 0.54)
	sun.light_energy = 1.65
	sun.rotation_degrees = Vector3(-34.0, -35.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)

	var cyan_fill := OmniLight3D.new()
	cyan_fill.light_color = Color(0.20, 0.92, 1.0)
	cyan_fill.light_energy = 2.6
	cyan_fill.omni_range = 28.0
	cyan_fill.position = Vector3(-6.5, 4.5, 4.5)
	add_child(cyan_fill)

	var magenta_fill := OmniLight3D.new()
	magenta_fill.light_color = Color(1.0, 0.22, 0.58)
	magenta_fill.light_energy = 2.6
	magenta_fill.omni_range = 28.0
	magenta_fill.position = Vector3(7.5, 5.0, -4.5)
	add_child(magenta_fill)

	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(84.0, 84.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.30, 0.15, 0.14)
	floor_mat.roughness = 0.94
	floor_mesh.mesh = plane
	floor_mesh.material_override = floor_mat
	add_child(floor_mesh)

	var line_mat := StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.albedo_color = Color(1.0, 0.68, 0.22)
	for z_off in [-4.8, 4.8]:
		var rail := MeshInstance3D.new()
		var rbox := BoxMesh.new()
		rbox.size = Vector3(17.5, 0.04, 0.08)
		rail.mesh = rbox
		rail.material_override = line_mat
		rail.position = Vector3(1.4, 0.03, z_off)
		add_child(rail)

	var center_mark := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(0.08, 0.04, 9.6)
	var cyan_mat := StandardMaterial3D.new()
	cyan_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cyan_mat.albedo_color = Color(0.20, 0.96, 1.0)
	center_mark.mesh = cbox
	center_mark.material_override = cyan_mat
	center_mark.position = Vector3(0.0, 0.03, 0.0)
	add_child(center_mark)

	# Distant Mesas & Neon Relay Pylons
	var mesa_mat := StandardMaterial3D.new()
	mesa_mat.albedo_color = Color(0.22, 0.09, 0.14)
	mesa_mat.roughness = 0.95
	var mesa_specs := [
		[Vector3(-15.0, 3.2, -17.0), Vector3(8.5, 6.4, 5.2)],
		[Vector3(-2.0, 2.2, -21.0), Vector3(10.0, 4.4, 5.0)],
		[Vector3(14.5, 3.8, -16.5), Vector3(9.0, 7.6, 5.5)],
		[Vector3(21.0, 2.5, -5.0), Vector3(5.5, 5.0, 9.0)],
	]
	for spec in mesa_specs:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[1]
		m.mesh = bm
		m.material_override = mesa_mat
		m.position = spec[0]
		add_child(m)

	var planet := MeshInstance3D.new()
	var psphere := SphereMesh.new()
	psphere.radius = 9.5
	psphere.height = 19.0
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.albedo_color = Color(0.62, 0.22, 0.42)
	planet.mesh = psphere
	planet.material_override = pmat
	planet.position = Vector3(5.0, 15.0, -56.0)
	add_child(planet)

	var ring := MeshInstance3D.new()
	var rtorus := TorusMesh.new()
	rtorus.inner_radius = 12.2
	rtorus.outer_radius = 15.6
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(1.0, 0.68, 0.30)
	ring.mesh = rtorus
	ring.material_override = rmat
	ring.position = planet.position
	ring.scale = Vector3(1.0, 0.16, 1.0)
	ring.rotation_degrees = Vector3(22.0, 0.0, -18.0)
	add_child(ring)
