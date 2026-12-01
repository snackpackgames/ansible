class_name BattleSceneController
extends Node3D

## Orchestrates the Ansible PS1-era Final Fantasy Turn-Based Battle Vertical Slice:
## - Builds the Neon Spaghetti Western space-frontier canyon arena
## - Spawns 3v3 low-poly recolorable 3D Drifters & Outlaws in line-up formation
## - Directs cinematic camera angles, VFX plasma bolts/sparks, HUD, and Nakama/local sim
## - Supports keyboard, mouse/touch, godot-mcp-runtime, and --auto-playtest video capture

var _net: NakamaClientAdapter
var _cam_rig: BattleCameraRig
var _hud: CanvasLayer
var _proto_switcher: PrototypeSwitcherBar
var _playtest: AutoPlaytestDriver
var _capture_out_dir: String = ""

var _actors: Dictionary = {}
var _vfx_root: Node3D
var _palette_preset_idx: int = 0

enum InputPhase {
	NONE,
	SELECT_COMMAND,
	SELECT_TARGET,
}

var _selected_skill_id: String = ""
var _selected_target_id: String = ""
var _hovered_actor_id: String = ""
var _input_phase: InputPhase = InputPhase.NONE
var _input_unlocked: bool = false
var _busy: bool = false
var _stick_cooldown: float = 0.0

const PLAYER_SLOTS := [
	Vector3(-4.4, 0.0, -2.5),
	Vector3(-4.9, 0.0, 0.0),
	Vector3(-4.4, 0.0, 2.5),
]
const ENEMY_SLOTS := [
	Vector3(4.4, 0.0, -2.4),
	Vector3(4.9, 0.0, 0.0),
	Vector3(4.4, 0.0, 2.4),
]


func _ready() -> void:
	_vfx_root = Node3D.new()
	_vfx_root.name = "VFXRoot"
	add_child(_vfx_root)

	_build_frontier_arena()

	_net = NakamaClientAdapter.new()
	_net.name = "NakamaClientAdapter"
	add_child(_net)

	_cam_rig = BattleCameraRig.new()
	_cam_rig.name = "BattleCameraRig"
	add_child(_cam_rig)

	if OS.is_debug_build():
		var proto_hud := PrototypeHUDVariants.new()
		proto_hud.name = "PrototypeHUDVariants"
		_configure_prototype_cmdline(proto_hud)
		_hud = proto_hud
		add_child(_hud)

		_proto_switcher = PrototypeSwitcherBar.new()
		_proto_switcher.name = "PrototypeSwitcherBar"
		add_child(_proto_switcher)
		_proto_switcher.set_variant_key(proto_hud.active_variant)
		_proto_switcher.set_toggles(proto_hud.show_kit_drawer, proto_hud.force_modal_preview)
		_proto_switcher.variant_changed.connect(proto_hud.set_variant)
		_proto_switcher.kit_toggled.connect(proto_hud.toggle_kit_drawer)
		_proto_switcher.modal_toggled.connect(proto_hud.toggle_modal_preview)
		_proto_switcher.transition_replay_requested.connect(proto_hud.replay_transition_preview)
	else:
		_hud = NeonWesternHUD.new()
		_hud.name = "NeonWesternHUD"
		add_child(_hud)

	_playtest = AutoPlaytestDriver.new()
	_playtest.name = "AutoPlaytestDriver"
	_playtest.configure_from_cmdline()
	add_child(_playtest)

	_cam_rig.camera_mode_changed.connect(_hud.set_camera_label)
	_net.connection_mode_changed.connect(_hud.set_network_label)
	_hud.skill_selected.connect(_on_skill_selected)
	_hud.target_selected.connect(_on_target_selected)
	_hud.confirm_action_pressed.connect(_on_confirm_action)
	if _hud.has_signal("cancel_targeting_pressed"):
		_hud.cancel_targeting_pressed.connect(_on_cancel_targeting)
	_hud.recolor_squad_pressed.connect(_cycle_squad_palette)
	_hud.restart_battle_pressed.connect(_start_new_battle)

	_start_new_battle()


func _process(delta: float) -> void:
	if _hud != null and _cam_rig != null:
		_hud.update_enemy_plate_positions(_cam_rig.camera, _actors)

	if _stick_cooldown > 0.0:
		_stick_cooldown = maxf(0.0, _stick_cooldown - delta)

	if _input_unlocked and not _busy:
		_poll_gamepad_sticks()


func _poll_gamepad_sticks() -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
	var dev: int = pads[0]
	var lx := Input.get_joy_axis(dev, JOY_AXIS_LEFT_X)
	var ly := Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
	var lvec := Vector2(lx, ly)
	if lvec.length() >= 0.48:
		if _stick_cooldown <= 0.0:
			if _input_phase == InputPhase.SELECT_COMMAND:
				if absf(ly) >= 0.40:
					_cycle_skill(1 if ly > 0.0 else -1)
			elif _input_phase == InputPhase.SELECT_TARGET:
				_move_target_direction(lvec.normalized())
			_stick_cooldown = 0.22
	else:
		_stick_cooldown = 0.0


func _unhandled_input(event: InputEvent) -> void:
	# Diegetic 3D mouse hover & click-to-target directly on combatants!
	if event is InputEventMouseMotion:
		if _input_unlocked and not _busy:
			_update_3d_hover((event as InputEventMouseMotion).position)
		else:
			_clear_3d_hover()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and _input_unlocked and not _busy:
			if mb.button_index == MOUSE_BUTTON_RIGHT and _input_phase == InputPhase.SELECT_TARGET:
				_on_cancel_targeting()
				get_viewport().set_input_as_handled()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				var hit_id := _pick_valid_actor_at_screen_pos(mb.position)
				if hit_id != "":
					_on_target_selected(hit_id)
					get_viewport().set_input_as_handled()
		return

	# Gamepad 2-step JRPG flow:
	#   SELECT_COMMAND: Left Stick / D-Pad Up-Down picks move, A locks move -> SELECT_TARGET
	#   SELECT_TARGET:  Left Stick / D-Pad aims diegetically across rows, A fires DRAW, B goes Back
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if not jb.pressed or not _input_unlocked or _busy:
			return
		match jb.button_index:
			JOY_BUTTON_DPAD_UP:
				if _input_phase == InputPhase.SELECT_COMMAND:
					_cycle_skill(-1)
				else:
					_move_target_direction(Vector2.UP)
			JOY_BUTTON_DPAD_DOWN:
				if _input_phase == InputPhase.SELECT_COMMAND:
					_cycle_skill(1)
				else:
					_move_target_direction(Vector2.DOWN)
			JOY_BUTTON_DPAD_LEFT:
				if _input_phase == InputPhase.SELECT_TARGET:
					_move_target_direction(Vector2.LEFT)
			JOY_BUTTON_DPAD_RIGHT:
				if _input_phase == InputPhase.SELECT_TARGET:
					_move_target_direction(Vector2.RIGHT)
			JOY_BUTTON_A:
				_on_primary_confirm()
			JOY_BUTTON_B:
				if _input_phase == InputPhase.SELECT_TARGET:
					_on_cancel_targeting()
		return

	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := event as InputEventKey
	if k.keycode == KEY_R:
		_cycle_squad_palette()
		return
	if k.keycode == KEY_F9:
		_playtest.enabled = not _playtest.enabled
		_hud.set_dispatch("AUTO-PLAYTEST %s" % ("ENABLED" if _playtest.enabled else "DISABLED"))
		if _playtest.enabled and _input_unlocked and not _busy:
			_run_auto_playtest_step()
		return

	if not _input_unlocked or _busy:
		return

	var engine := _net.get_engine()
	var active := engine.get_combatant(engine.get_active_combatant_id())
	if active.is_empty() or String(active["faction"]) != "player":
		return
	var skills: Array = active["skills"]

	# Keyboard 2-step JRPG flow (WASD + Arrow Keys + Enter/Space + Esc/Backspace)
	match k.keycode:
		KEY_1:
			if skills.size() > 0:
				_on_skill_selected(String(skills[0]["id"]))
		KEY_2:
			if skills.size() > 1:
				_on_skill_selected(String(skills[1]["id"]))
		KEY_3:
			if skills.size() > 2:
				_on_skill_selected(String(skills[2]["id"]))
		KEY_4:
			if skills.size() > 3:
				_on_skill_selected(String(skills[3]["id"]))
		KEY_W, KEY_UP:
			if _input_phase == InputPhase.SELECT_COMMAND:
				_cycle_skill(-1)
			else:
				_move_target_direction(Vector2.UP)
		KEY_S, KEY_DOWN:
			if _input_phase == InputPhase.SELECT_COMMAND:
				_cycle_skill(1)
			else:
				_move_target_direction(Vector2.DOWN)
		KEY_A, KEY_LEFT:
			if _input_phase == InputPhase.SELECT_TARGET:
				_move_target_direction(Vector2.LEFT)
		KEY_D, KEY_RIGHT:
			if _input_phase == InputPhase.SELECT_TARGET:
				_move_target_direction(Vector2.RIGHT)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_on_primary_confirm()
		KEY_ESCAPE, KEY_BACKSPACE:
			if _input_phase == InputPhase.SELECT_TARGET:
				_on_cancel_targeting()


func _start_new_battle() -> void:
	_busy = true
	_input_unlocked = false
	_hud.hide_battle_end()

	for child in _actors.values():
		if is_instance_valid(child):
			child.queue_free()
	_actors.clear()

	_net.start_battle("frontier_skirmish", 2026)
	var engine := _net.get_engine()

	for c in engine.state["combatants"]:
		var actor := DrifterActor3D.new()
		var slot: int = int(c["slot_index"])
		var pos: Vector3 = PLAYER_SLOTS[slot] if String(c["faction"]) == "player" else ENEMY_SLOTS[slot]
		var palette := DrifterRoster.get_palette_for(String(c["id"]), _palette_preset_idx)
		add_child(actor)
		actor.setup(c, palette, pos)
		_actors[String(c["id"])] = actor

	_hud.set_palette_label(DrifterRoster.get_preset_name(_palette_preset_idx))
	_hud.set_dispatch("★ OUTLAWS ON THE HORIZON — ANSIBLE SQUAD FORMING LINE-UP!")
	_cam_rig.set_mode_establishing()
	_hud.refresh_state(engine, "", "", false)

	# Let the classic PlayStation-era establishing sweep breathe before turn 1
	await get_tree().create_timer(0.35 if _capture_out_dir != "" else 2.1).timeout
	_busy = false
	_begin_current_turn()

	if _capture_out_dir != "" and _hud is PrototypeHUDVariants:
		_capture_prototype_variants()


func _configure_prototype_cmdline(proto_hud: PrototypeHUDVariants) -> void:
	var all_args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	for i in range(all_args.size()):
		var a := String(all_args[i])
		if a.begins_with("--variant="):
			proto_hud.active_variant = a.trim_prefix("--variant=").to_upper()
		elif a == "--variant" and i + 1 < all_args.size():
			proto_hud.active_variant = String(all_args[i + 1]).to_upper()
		elif a == "--kit":
			proto_hud.show_kit_drawer = true
		elif a == "--modal":
			proto_hud.force_modal_preview = true
		elif a.begins_with("--capture-out="):
			_capture_out_dir = a.trim_prefix("--capture-out=")


func _capture_prototype_variants() -> void:
	var proto_hud := _hud as PrototypeHUDVariants
	DirAccess.make_dir_recursive_absolute(_capture_out_dir)
	await get_tree().create_timer(0.45).timeout
	for v in ["A", "B", "C"]:
		proto_hud.show_kit_drawer = false
		proto_hud.force_modal_preview = false
		proto_hud.set_variant(v)
		if _proto_switcher != null:
			_proto_switcher.set_variant_key(v)
			_proto_switcher.set_toggles(false, false)
		await get_tree().create_timer(0.35).timeout
		var img := get_viewport().get_texture().get_image()
		img.save_png(_capture_out_dir.path_join("variant_%s_hud.png" % v))

		if v == "B":
			# Capture Step 1 (Pick Move), Step 2 (Target Aim), and Non-Interactive states!
			_enter_target_phase()
			await get_tree().create_timer(0.30).timeout
			var img_tgt := get_viewport().get_texture().get_image()
			img_tgt.save_png(_capture_out_dir.path_join("variant_B_targeting.png"))
			_on_cancel_targeting()
			await get_tree().create_timer(0.15).timeout
			proto_hud.refresh_state(_net.get_engine(), _selected_skill_id, _selected_target_id, false)
			await get_tree().create_timer(0.30).timeout
			var img_idle := get_viewport().get_texture().get_image()
			img_idle.save_png(_capture_out_dir.path_join("variant_B_no_interaction.png"))
			proto_hud.refresh_state(_net.get_engine(), _selected_skill_id, _selected_target_id, true)
			await get_tree().create_timer(0.35).timeout

		proto_hud.show_kit_drawer = true
		proto_hud.set_variant(v)
		if _proto_switcher != null:
			_proto_switcher.set_toggles(true, false)
		await get_tree().create_timer(0.35).timeout
		var img_kit := get_viewport().get_texture().get_image()
		img_kit.save_png(_capture_out_dir.path_join("variant_%s_kit.png" % v))

	get_tree().quit(0)


func _begin_current_turn() -> void:
	var engine := _net.get_engine()
	if String(engine.state.get("outcome", "ongoing")) != "ongoing":
		return

	var active_id := engine.get_active_combatant_id()
	var active := engine.get_combatant(active_id)
	if active.is_empty():
		return

	for cid in _actors.keys():
		var a: DrifterActor3D = _actors[cid]
		a.set_active_turn(cid == active_id)
		a.set_targeted(false)

	if String(active["faction"]) == "player":
		_selected_skill_id = String(active["skills"][0]["id"])
		_input_phase = InputPhase.SELECT_COMMAND
		_ensure_valid_target_for_skill(active, _selected_skill_id, false)
		_input_unlocked = true
		var actor_node: DrifterActor3D = _actors[active_id]
		var target_pos: Vector3 = (_actors[_selected_target_id] as DrifterActor3D).home_position if _actors.has(_selected_target_id) else Vector3(4.5, 1.0, 0.0)
		_cam_rig.set_mode_tactical_overview(actor_node.home_position, target_pos)
		_hud.set_dispatch("★ %s'S TURN — CHOOSE FRONTIER ACTION" % String(active["name"]).to_upper())
		_sync_hud_phase()
		_hud.refresh_state(engine, _selected_skill_id, _selected_target_id, true)

		if _playtest.enabled:
			_run_auto_playtest_step()
	else:
		_input_phase = InputPhase.NONE
		_input_unlocked = false
		_sync_hud_phase()
		_hud.refresh_state(engine, "", "", false)
		_hud.set_dispatch("☠ %s PREPARES TO STRIKE..." % String(active["name"]).to_upper())
		await get_tree().create_timer(0.65).timeout
		_execute_turn_action({})


func _run_auto_playtest_step() -> void:
	if _busy:
		return
	var engine := _net.get_engine()
	var active := engine.get_combatant(engine.get_active_combatant_id())
	if active.is_empty() or String(active["faction"]) != "player":
		return

	var demo := _playtest.choose_demo_action(engine, active)
	if demo.is_empty():
		return

	if _playtest.should_demo_recolor():
		await get_tree().create_timer(0.35).timeout
		_cycle_squad_palette()

	_on_skill_selected(String(demo["skill_id"]))
	if String(demo.get("target_id", "")) != "":
		_on_target_selected(String(demo["target_id"]))
	await get_tree().create_timer(0.85).timeout
	if _input_unlocked and not _busy:
		_on_confirm_action()


func _sync_hud_phase() -> void:
	if _hud != null and _hud.has_method("set_targeting_phase"):
		_hud.set_targeting_phase(_input_phase == InputPhase.SELECT_TARGET)


func _on_primary_confirm() -> void:
	if not _input_unlocked or _busy:
		return
	if _input_phase == InputPhase.SELECT_COMMAND:
		_enter_target_phase()
	elif _input_phase == InputPhase.SELECT_TARGET:
		_on_confirm_action()


func _enter_target_phase() -> void:
	var engine := _net.get_engine()
	var active := engine.get_combatant(engine.get_active_combatant_id())
	if active.is_empty():
		return
	var skill := _find_skill(active, _selected_skill_id)
	if skill.is_empty() or int(active["ap"]) < int(skill["ap_cost"]):
		return
	if _hud != null and _hud.has_method("play_primary_button_click"):
		_hud.play_primary_button_click()
		await get_tree().create_timer(0.50).timeout
		if not _input_unlocked or _busy:
			return
	_input_phase = InputPhase.SELECT_TARGET
	_ensure_valid_target_for_skill(active, _selected_skill_id, true)
	var active_id := engine.get_active_combatant_id()
	if _actors.has(active_id) and _actors.has(_selected_target_id):
		_cam_rig.set_mode_tactical_overview(
			(_actors[active_id] as DrifterActor3D).home_position,
			(_actors[_selected_target_id] as DrifterActor3D).home_position
		)
	_sync_hud_phase()
	_hud.refresh_state(engine, _selected_skill_id, _selected_target_id, true)


func _on_cancel_targeting() -> void:
	if not _input_unlocked or _busy:
		return
	if _hud != null and _hud.has_method("play_back_button_click"):
		_hud.play_back_button_click()
		await get_tree().create_timer(0.50).timeout
		if not _input_unlocked or _busy:
			return
	_input_phase = InputPhase.SELECT_COMMAND
	for a in _actors.values():
		(a as DrifterActor3D).set_targeted(false)
	_sync_hud_phase()
	_hud.refresh_state(_net.get_engine(), _selected_skill_id, _selected_target_id, true)


func _on_skill_selected(skill_id: String, enter_targeting: bool = true) -> void:
	if not _input_unlocked or _busy:
		return
	var engine := _net.get_engine()
	var active := engine.get_combatant(engine.get_active_combatant_id())
	if active.is_empty():
		return
	var skill := _find_skill(active, skill_id)
	if skill.is_empty() or int(active["ap"]) < int(skill["ap_cost"]):
		return
	_selected_skill_id = skill_id
	if enter_targeting:
		_enter_target_phase()
	else:
		_ensure_valid_target_for_skill(active, skill_id, false)
		_sync_hud_phase()
		_hud.refresh_state(engine, _selected_skill_id, _selected_target_id, true)


func _on_target_selected(target_id: String) -> void:
	if not _input_unlocked or _busy:
		return
	var valid_ids := _get_valid_target_ids()
	if not valid_ids.has(target_id):
		return
	_input_phase = InputPhase.SELECT_TARGET
	_selected_target_id = target_id
	var engine := _net.get_engine()
	for cid in _actors.keys():
		(_actors[cid] as DrifterActor3D).set_targeted(cid == _selected_target_id)
	var active_id := engine.get_active_combatant_id()
	if _actors.has(active_id) and _actors.has(_selected_target_id):
		_cam_rig.set_mode_tactical_overview(
			(_actors[active_id] as DrifterActor3D).home_position,
			(_actors[_selected_target_id] as DrifterActor3D).home_position
		)
	_sync_hud_phase()
	_hud.refresh_state(engine, _selected_skill_id, _selected_target_id, true)


func _get_valid_target_ids() -> Array[String]:
	var out: Array[String] = []
	var engine := _net.get_engine()
	var active := engine.get_combatant(engine.get_active_combatant_id())
	if active.is_empty():
		return out
	var skill := _find_skill(active, _selected_skill_id)
	var tmode := String(skill.get("target_mode", "single_enemy"))
	if tmode != "single_enemy" and tmode != "single_ally":
		return out
	var faction := "player" if tmode == "single_ally" else "enemy"
	for cand in engine.get_living_by_faction(faction):
		out.append(String(cand["id"]))
	return out


func _pick_valid_actor_at_screen_pos(screen_pos: Vector2) -> String:
	if _cam_rig == null or _cam_rig.camera == null:
		return ""
	var cam := _cam_rig.camera
	var ray_origin := cam.project_ray_origin(screen_pos)
	var ray_dir := cam.project_ray_normal(screen_pos)
	var best_id := ""
	var best_t := INF
	for cid in _get_valid_target_ids():
		if not _actors.has(cid):
			continue
		var actor: DrifterActor3D = _actors[cid]
		var center := actor.get_hit_center_world_position()
		var to_center := center - ray_origin
		var proj := to_center.dot(ray_dir)
		if proj <= 0.0:
			continue
		var closest := ray_origin + ray_dir * proj
		var dist := closest.distance_to(center)
		if dist <= 1.25 and proj < best_t:
			best_t = proj
			best_id = cid
	return best_id


func _update_3d_hover(screen_pos: Vector2) -> void:
	var hit_id := _pick_valid_actor_at_screen_pos(screen_pos)
	if hit_id == _hovered_actor_id:
		return
	_hovered_actor_id = hit_id
	for cid in _actors.keys():
		(_actors[cid] as DrifterActor3D).set_hovered(cid == _hovered_actor_id)


func _clear_3d_hover() -> void:
	if _hovered_actor_id == "":
		return
	_hovered_actor_id = ""
	for cid in _actors.keys():
		(_actors[cid] as DrifterActor3D).set_hovered(false)


func _cycle_skill(step: int) -> void:
	var engine := _net.get_engine()
	var active := engine.get_combatant(engine.get_active_combatant_id())
	if active.is_empty():
		return
	var skills: Array = active.get("skills", [])
	if skills.is_empty():
		return
	var idx := 0
	for i in range(skills.size()):
		if String(skills[i]["id"]) == _selected_skill_id:
			idx = i
			break
	for offset in range(1, skills.size() + 1):
		var next_idx := posmod(idx + step * offset, skills.size())
		var s: Dictionary = skills[next_idx]
		if int(active["ap"]) >= int(s["ap_cost"]):
			_on_skill_selected(String(s["id"]), false)
			return


func _move_target_direction(dir: Vector2) -> void:
	## Deterministic row/column combatant navigation for WASD, Arrows, D-Pad & Analog Stick.
	## Single-line formations step cleanly through every combatant in exact order (never
	## skipping diagonal perspective offsets like the center slot), while multi-row
	## formations (front/back ranks) let W/S step along a rank and A/D hop between ranks.
	var valid_ids := _get_valid_target_ids()
	if valid_ids.size() <= 1:
		return

	var valid_actors: Array[DrifterActor3D] = []
	var min_x := INF
	var max_x := -INF
	for cid in valid_ids:
		if _actors.has(cid):
			var a: DrifterActor3D = _actors[cid]
			valid_actors.append(a)
			min_x = minf(min_x, a.home_position.x)
			max_x = maxf(max_x, a.home_position.x)
	if valid_actors.size() <= 1:
		return

	# Check whether combatants form multiple distinct front/back ranks (world X spread >= 1.5m)
	var is_multi_rank := (max_x - min_x) >= 1.5
	var horizontal_dominant := absf(dir.x) >= absf(dir.y)

	if not is_multi_rank:
		# Single line-up: sort cleanly along world Z (matches top-left -> center -> bottom-right in 3/4 view)
		valid_actors.sort_custom(func(a: DrifterActor3D, b: DrifterActor3D) -> bool:
			return a.home_position.z < b.home_position.z
		)
		var ids: Array[String] = []
		for a in valid_actors:
			ids.append(a.combatant_id)
		var cur_idx := ids.find(_selected_target_id)
		if cur_idx < 0:
			_on_target_selected(ids[0])
			return
		var step := 1 if ((horizontal_dominant and dir.x > 0.0) or (not horizontal_dominant and dir.y > 0.0)) else -1
		_on_target_selected(ids[posmod(cur_idx + step, ids.size())])
		return

	# Multi-rank formation (e.g. 5-8 enemy swarms): partition into front/back ranks by world X
	var mid_x := (min_x + max_x) * 0.5
	var cur_actor: DrifterActor3D = _actors.get(_selected_target_id, valid_actors[0])
	var cur_in_back := cur_actor.home_position.x >= mid_x
	if horizontal_dominant:
		var want_back := dir.x > 0.0
		var target_rank: Array[DrifterActor3D] = []
		for a in valid_actors:
			if (a.home_position.x >= mid_x) == (want_back if want_back != cur_in_back else not cur_in_back):
				target_rank.append(a)
		if not target_rank.is_empty():
			target_rank.sort_custom(func(a: DrifterActor3D, b: DrifterActor3D) -> bool:
				return absf(a.home_position.z - cur_actor.home_position.z) < absf(b.home_position.z - cur_actor.home_position.z)
			)
			_on_target_selected(target_rank[0].combatant_id)
			return
	else:
		var same_rank: Array[DrifterActor3D] = []
		for a in valid_actors:
			if (a.home_position.x >= mid_x) == cur_in_back:
				same_rank.append(a)
		same_rank.sort_custom(func(a: DrifterActor3D, b: DrifterActor3D) -> bool:
			return a.home_position.z < b.home_position.z
		)
		var ids: Array[String] = []
		for a in same_rank:
			ids.append(a.combatant_id)
		var cur_idx := ids.find(_selected_target_id)
		var step := 1 if dir.y > 0.0 else -1
		_on_target_selected(ids[posmod(cur_idx + step, ids.size())])


func _ensure_valid_target_for_skill(active: Dictionary, skill_id: String, show_reticle: bool = true) -> void:
	var engine := _net.get_engine()
	var skill := _find_skill(active, skill_id)
	var tmode := String(skill.get("target_mode", "single_enemy"))
	for a in _actors.values():
		(a as DrifterActor3D).set_targeted(false)

	if tmode == "self_only":
		_selected_target_id = String(active["id"])
		if show_reticle and _actors.has(_selected_target_id):
			(_actors[_selected_target_id] as DrifterActor3D).set_targeted(true)
	elif tmode == "all_enemies":
		var enemies := engine.get_living_by_faction("enemy")
		_selected_target_id = String(enemies[0]["id"]) if not enemies.is_empty() else ""
		if show_reticle:
			for e in enemies:
				if _actors.has(String(e["id"])):
					(_actors[String(e["id"])] as DrifterActor3D).set_targeted(true)
	elif tmode == "single_ally":
		var allies := engine.get_living_by_faction("player")
		var valid := false
		for p in allies:
			if String(p["id"]) == _selected_target_id:
				valid = true
				break
		if not valid and not allies.is_empty():
			_selected_target_id = String(allies[0]["id"])
		if show_reticle and _actors.has(_selected_target_id):
			(_actors[_selected_target_id] as DrifterActor3D).set_targeted(true)
	else:
		var enemies := engine.get_living_by_faction("enemy")
		var valid := false
		for e in enemies:
			if String(e["id"]) == _selected_target_id:
				valid = true
				break
		if not valid and not enemies.is_empty():
			_selected_target_id = String(enemies[0]["id"])
		if show_reticle and _actors.has(_selected_target_id):
			(_actors[_selected_target_id] as DrifterActor3D).set_targeted(true)


func _find_skill(actor: Dictionary, skill_id: String) -> Dictionary:
	for s in actor.get("skills", []):
		if String(s["id"]) == skill_id:
			return s
	return {}


func _on_confirm_action() -> void:
	if not _input_unlocked or _busy:
		return
	_input_unlocked = false
	if _hud != null and _hud.has_method("play_primary_button_click"):
		_hud.play_primary_button_click()
		await get_tree().create_timer(0.60).timeout
		if _busy:
			return
	var engine := _net.get_engine()
	var active_id := engine.get_active_combatant_id()
	_execute_turn_action({
		"actor_id": active_id,
		"skill_id": _selected_skill_id,
		"target_id": _selected_target_id,
	})


func _execute_turn_action(action: Dictionary) -> void:
	_busy = true
	_input_unlocked = false
	_clear_3d_hover()
	var engine := _net.get_engine()
	var acting_id := engine.get_active_combatant_id()
	var result := _net.submit_action(action)
	if not bool(result.get("ok", false)):
		_hud.set_dispatch("INVALID ACTION: " + String(result.get("error", "")))
		_busy = false
		_input_unlocked = true
		return

	_hud.refresh_state(engine, _selected_skill_id, _selected_target_id, false)
	var events: Array = result.get("events", [])
	await _play_event_sequence(acting_id, events)

	# Sync guard domes after turn finishes
	for c in engine.state["combatants"]:
		var cid := String(c["id"])
		if _actors.has(cid):
			var guarding := false
			for st in c.get("statuses", []):
				if String(st["kind"]) == "guard" and int(st["turns_remaining"]) > 0:
					guarding = true
			(_actors[cid] as DrifterActor3D).set_guarding(guarding)

	_busy = false
	var outcome := String(engine.state.get("outcome", "ongoing"))
	if outcome == "ongoing":
		_begin_current_turn()
	elif _playtest.enabled and _playtest.auto_quit_on_finish:
		await get_tree().create_timer(2.6).timeout
		get_tree().quit(0)


func _play_event_sequence(acting_id: String, events: Array) -> void:
	var engine := _net.get_engine()
	var actor_node: DrifterActor3D = _actors.get(acting_id, null)

	for ev in events:
		var ev_type := String(ev.get("type", ""))
		match ev_type:
			"upkeep_status_tick":
				var tid := String(ev["actor_id"])
				if _actors.has(tid):
					var node: DrifterActor3D = _actors[tid]
					node.play_hit_recoil(false)
					_hud.spawn_floating_popup(_cam_rig.camera, node.get_head_world_position(), "BURN %d" % int(ev["delta_hp"]), Color(1.0, 0.45, 0.16))
					_hud.set_dispatch("🔥 %s TAKES %d BURN DAMAGE!" % [String(engine.get_combatant(tid)["name"]).to_upper(), abs(int(ev["delta_hp"]))])
					await get_tree().create_timer(0.45).timeout
			"trigger_fired":
				_hud.set_dispatch("⚡ TRIGGER: %s (%s)" % [String(ev["trigger_name"]).to_upper(), String(ev["detail"])])
				await get_tree().create_timer(0.30).timeout
			"camera_cue":
				var cue := String(ev.get("cue", ""))
				if cue == "action_cut_in" and actor_node != null:
					var tid := String(ev.get("target_id", ""))
					var t_pos := (_actors[tid] as DrifterActor3D).home_position if _actors.has(tid) else Vector3.ZERO
					_cam_rig.set_mode_action_cutin(actor_node.home_position, t_pos, actor_node.is_player)
				elif cue == "victory_orbit":
					_cam_rig.set_mode_victory_orbit(Vector3(-4.5, 0.2, 0.0))
			"skill_executed":
				var sname := String(ev["skill_name"])
				var cname := String(engine.get_combatant(acting_id).get("name", acting_id))
				_hud.set_dispatch("★ %s USES %s!" % [cname.to_upper(), sname.to_upper()])
				if actor_node != null:
					actor_node.play_attack_lunge()
					_spawn_muzzle_flash(actor_node.get_muzzle_world_position(), Color(0.24, 0.96, 1.0) if actor_node.is_player else Color(1.0, 0.28, 0.35))
				await get_tree().create_timer(0.55).timeout
			"damage_dealt":
				var tid := String(ev["target_id"])
				var amt := int(ev["amount"])
				var is_crit := bool(ev["is_crit"])
				if _actors.has(tid) and actor_node != null:
					var tnode: DrifterActor3D = _actors[tid]
					_cam_rig.set_mode_impact_focus(tnode.home_position, actor_node.home_position)
					await _spawn_plasma_bolt(actor_node.get_muzzle_world_position(), tnode.home_position + Vector3(0.0, 1.25, 0.0), Color(1.0, 0.72, 0.24) if actor_node.is_player else Color(1.0, 0.22, 0.42))
					tnode.play_hit_recoil(is_crit)
					_cam_rig.trigger_shake(0.45 if is_crit else 0.24)
					_spawn_impact_sparks(tnode.home_position + Vector3(0.0, 1.25, 0.0), Color(1.0, 0.80, 0.24) if is_crit else Color(0.24, 0.96, 1.0))
					var tag := ("CRIT! -%d" % amt) if is_crit else ("-%d" % amt)
					if bool(ev["marked_bonus"]):
						tag += " [MARK]"
					if bool(ev["guarded"]):
						tag += " [GUARD]"
					_hud.spawn_floating_popup(_cam_rig.camera, tnode.get_head_world_position(), tag, Color(1.0, 0.82, 0.20) if is_crit else Color(1.0, 0.32, 0.36))
					_hud.refresh_state(engine, _selected_skill_id, _selected_target_id, false)
					await get_tree().create_timer(0.42).timeout
			"healing_applied":
				var tid := String(ev["target_id"])
				if _actors.has(tid):
					var tnode: DrifterActor3D = _actors[tid]
					_spawn_impact_sparks(tnode.home_position + Vector3(0.0, 1.25, 0.0), Color(0.30, 1.0, 0.65))
					_hud.spawn_floating_popup(_cam_rig.camera, tnode.get_head_world_position(), "+%d HP" % int(ev["amount"]), Color(0.30, 1.0, 0.65))
					_hud.refresh_state(engine, _selected_skill_id, _selected_target_id, false)
					await get_tree().create_timer(0.42).timeout
			"status_applied":
				var tid := String(ev["target_id"])
				if _actors.has(tid):
					var tnode: DrifterActor3D = _actors[tid]
					var st_name := String(ev["status"]).to_upper()
					_hud.spawn_floating_popup(_cam_rig.camera, tnode.get_head_world_position() + Vector3(0.0, 0.35, 0.0), "+%s" % st_name, Color(1.0, 0.28, 0.68))
					await get_tree().create_timer(0.22).timeout
			"combatant_defeated":
				var cid := String(ev["combatant_id"])
				if _actors.has(cid):
					(_actors[cid] as DrifterActor3D).set_defeated()
					_hud.set_dispatch("☠ %s IS DOWN!" % String(ev["name"]).to_upper())
					await get_tree().create_timer(0.50).timeout
			"battle_ended":
				_hud.refresh_state(engine, "", "", false)
				_hud.show_battle_end(String(ev["outcome"]), int(ev["scrap_reward"]), int(ev["holo_data_reward"]))
				_hud.set_dispatch("★ SKIRMISH COMPLETE — RETURNING TELEMETRY TO ANSIBLE")


func _cycle_squad_palette() -> void:
	_palette_preset_idx = (_palette_preset_idx + 1) % DrifterRoster.PALETTE_PRESETS.size()
	var preset_name := DrifterRoster.get_preset_name(_palette_preset_idx)
	for cid in ["drifter_vega", "drifter_krix", "drifter_syl"]:
		if _actors.has(cid):
			(_actors[cid] as DrifterActor3D).apply_palette(DrifterRoster.get_palette_for(cid, _palette_preset_idx))
	_hud.set_palette_label(preset_name)
	_hud.set_dispatch("🎨 RECOLORABLE DRIFTER SHADER -> %s" % preset_name.to_upper())


# ============================================================================
# VFX Helpers (Plasma Bolts, Muzzle Flashes, Neon Impact Sparks)
# ============================================================================

func _spawn_muzzle_flash(pos: Vector3, col: Color) -> void:
	var flash := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	flash.mesh = sm
	flash.material_override = mat
	_vfx_root.add_child(flash)
	flash.global_position = pos
	var tw := create_tween()
	tw.tween_property(flash, "scale", Vector3(2.2, 2.2, 2.2), 0.14)
	tw.tween_callback(flash.queue_free)


func _spawn_plasma_bolt(from_pos: Vector3, to_pos: Vector3, col: Color) -> void:
	var bolt := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.14, 1.15)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	bolt.mesh = bm
	bolt.material_override = mat
	_vfx_root.add_child(bolt)
	bolt.look_at_from_position(from_pos, to_pos, Vector3.UP)

	var tw := create_tween()
	tw.tween_property(bolt, "global_position", to_pos, 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	bolt.queue_free()


func _spawn_impact_sparks(pos: Vector3, col: Color) -> void:
	for i in range(7):
		var spark := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.12, 0.12)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col
		spark.mesh = bm
		spark.material_override = mat
		_vfx_root.add_child(spark)
		spark.global_position = pos

		var angle := float(i) * (TAU / 7.0)
		var dest := pos + Vector3(cos(angle) * 1.15, 0.65 + (i % 3) * 0.25, sin(angle) * 1.15)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(spark, "global_position", dest, 0.32).set_ease(Tween.EASE_OUT)
		tw.tween_property(spark, "scale", Vector3.ONE * 0.05, 0.32)
		tw.chain().tween_callback(spark.queue_free)


# ============================================================================
# Neon Spaghetti Western Frontier Mesa Arena
# ============================================================================

func _build_frontier_arena() -> void:
	# Twilight space-western sky & atmospheric environment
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
	env.ambient_light_color = Color(0.34, 0.22, 0.38)
	env.ambient_light_energy = 0.85
	env.fog_enabled = true
	env.fog_light_color = Color(0.30, 0.11, 0.22)
	env.fog_density = 0.011

	var world_env := WorldEnvironment.new()
	world_env.name = "FrontierEnvironment"
	world_env.environment = env
	add_child(world_env)

	# Warm golden-hour sunset sun + cool cyan rim fill
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.78, 0.54)
	sun.light_energy = 1.65
	sun.rotation_degrees = Vector3(-34.0, -35.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)

	var cyan_fill := OmniLight3D.new()
	cyan_fill.light_color = Color(0.20, 0.92, 1.0)
	cyan_fill.light_energy = 2.6
	cyan_fill.omni_range = 24.0
	cyan_fill.position = Vector3(-6.5, 4.5, 4.5)
	add_child(cyan_fill)

	var magenta_fill := OmniLight3D.new()
	magenta_fill.light_color = Color(1.0, 0.22, 0.58)
	magenta_fill.light_energy = 2.6
	magenta_fill.omni_range = 24.0
	magenta_fill.position = Vector3(6.5, 4.5, -4.0)
	add_child(magenta_fill)

	# Red-rock desert mesa combat floor
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(72.0, 72.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.30, 0.15, 0.14)
	floor_mat.roughness = 0.94
	floor_mesh.mesh = plane
	floor_mesh.material_override = floor_mat
	add_child(floor_mesh)

	# Glowing neon holographic duel-lane strip down the center of the frontier arena
	var line_mat := StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.albedo_color = Color(1.0, 0.68, 0.22)
	for z_off in [-3.8, 3.8]:
		var rail := MeshInstance3D.new()
		var rbox := BoxMesh.new()
		rbox.size = Vector3(13.0, 0.04, 0.08)
		rail.mesh = rbox
		rail.material_override = line_mat
		rail.position = Vector3(0.0, 0.03, z_off)
		add_child(rail)

	var center_mark := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(0.08, 0.04, 7.6)
	var cyan_mat := StandardMaterial3D.new()
	cyan_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cyan_mat.albedo_color = Color(0.20, 0.96, 1.0)
	center_mark.mesh = cbox
	center_mark.material_override = cyan_mat
	center_mark.position = Vector3(0.0, 0.03, 0.0)
	add_child(center_mark)

	# Distant Red-Rock Canyon Mesas & Silhouette Spires
	var mesa_mat := StandardMaterial3D.new()
	mesa_mat.albedo_color = Color(0.22, 0.09, 0.14)
	mesa_mat.roughness = 0.95
	var mesa_specs := [
		[Vector3(-14.0, 3.2, -16.0), Vector3(8.5, 6.4, 5.2)],
		[Vector3(-2.5, 2.2, -20.0), Vector3(10.0, 4.4, 5.0)],
		[Vector3(12.5, 3.8, -15.5), Vector3(9.0, 7.6, 5.5)],
		[Vector3(18.0, 2.5, -5.0), Vector3(5.5, 5.0, 9.0)],
		[Vector3(-18.5, 2.6, -4.0), Vector3(5.5, 5.2, 8.5)],
	]
	for spec in mesa_specs:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[1]
		m.mesh = bm
		m.material_override = mesa_mat
		m.position = spec[0]
		add_child(m)

	# Distant Neon Ansible Relay Pylons & Saloon Arch Silhouette
	var pylon_mat := StandardMaterial3D.new()
	pylon_mat.albedo_color = Color(0.12, 0.08, 0.18)
	var magenta_neon := StandardMaterial3D.new()
	magenta_neon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	magenta_neon.albedo_color = Color(1.0, 0.24, 0.62)

	for px in [-7.5, 7.5]:
		var pylon := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.65, 6.2, 0.65)
		pylon.mesh = pm
		pylon.material_override = pylon_mat
		pylon.position = Vector3(px, 3.1, -9.2)
		add_child(pylon)

		var beacon := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(0.82, 0.28, 0.82)
		beacon.mesh = bmesh
		beacon.material_override = cyan_mat if px < 0 else magenta_neon
		beacon.position = Vector3(px, 5.8, -9.2)
		add_child(beacon)

	# Western saloon crossbeam neon sign in the distance
	var beam := MeshInstance3D.new()
	var beam_m := BoxMesh.new()
	beam_m.size = Vector3(15.6, 0.34, 0.34)
	beam.mesh = beam_m
	beam.material_override = line_mat
	beam.position = Vector3(0.0, 5.4, -9.2)
	add_child(beam)

	# Huge Ringed Gas Giant looming over the dusty horizon!
	var planet := MeshInstance3D.new()
	var psphere := SphereMesh.new()
	psphere.radius = 9.5
	psphere.height = 19.0
	psphere.radial_segments = 24
	psphere.rings = 14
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
	rtorus.rings = 32
	rtorus.ring_segments = 6
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(1.0, 0.68, 0.30)
	ring.mesh = rtorus
	ring.material_override = rmat
	ring.position = planet.position
	ring.scale = Vector3(1.0, 0.16, 1.0)
	ring.rotation_degrees = Vector3(22.0, 0.0, -18.0)
	add_child(ring)
