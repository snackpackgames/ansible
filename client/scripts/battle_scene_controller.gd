class_name BattleSceneController
extends Node3D

## Orchestrates the Ansible PS1-era Final Fantasy Turn-Based Battle Vertical Slice:
## - Builds the Neon Spaghetti Western space-frontier canyon arena
## - Spawns 3v3 low-poly recolorable 3D Drifters & Outlaws in line-up formation
## - Directs cinematic camera angles, VFX plasma bolts/sparks, HUD, and Nakama/local sim
## - Supports keyboard, mouse/touch, godot-mcp-runtime, and --auto-playtest video capture

var _net: NakamaClientAdapter
var _cam_rig: BattleCameraRig
var _proto_cam: PrototypeCameraVariants
var _cam_switcher: PrototypeCameraSwitcherBar
var _hud: NeonWesternHUD
var _playtest: AutoPlaytestDriver

var _actors: Dictionary = {}
var _swarm_extras: Array[DrifterActor3D] = []
var _is_swarm_4v6: bool = false
var _cam_showcase_mode: bool = false
var _capture_keyframes_dir: String = ""
var _vfx_root: Node3D
var _palette_preset_idx: int = 0

var _selected_skill_id: String = ""
var _selected_target_id: String = ""
var _input_unlocked: bool = false
var _busy: bool = false

const PLAYER_SLOTS := [
	Vector3(-4.4, 0.0, -2.5),
	Vector3(-4.9, 0.0, 0.0),
	Vector3(-4.4, 0.0, 2.5),
]
const GUEST_PLAYER_SLOT := Vector3(-6.2, 0.0, 1.35)
const ENEMY_SLOTS := [
	Vector3(4.4, 0.0, -2.4),
	Vector3(4.9, 0.0, 0.0),
	Vector3(4.4, 0.0, 2.4),
]
const SWARM_ENEMY_SLOTS := [
	Vector3(6.6, 0.0, -3.5),
	Vector3(7.1, 0.0, -1.1),
	Vector3(6.8, 0.0, 1.4),
	Vector3(6.4, 0.0, 3.6),
]


func _ready() -> void:
	_vfx_root = Node3D.new()
	_vfx_root.name = "VFXRoot"
	add_child(_vfx_root)

	_build_frontier_arena()

	_net = NakamaClientAdapter.new()
	_net.name = "NakamaClientAdapter"
	add_child(_net)

	if OS.is_debug_build():
		_proto_cam = PrototypeCameraVariants.new()
		_proto_cam.name = "PrototypeCameraVariants"
		_cam_rig = _proto_cam
	else:
		_cam_rig = BattleCameraRig.new()
		_cam_rig.name = "BattleCameraRig"
	add_child(_cam_rig)

	_hud = NeonWesternHUD.new()
	_hud.name = "NeonWesternHUD"
	add_child(_hud)

	if _proto_cam != null:
		_configure_cam_proto_cmdline()
		_cam_switcher = PrototypeCameraSwitcherBar.new()
		_cam_switcher.name = "PrototypeCameraSwitcherBar"
		add_child(_cam_switcher)
		_cam_switcher.set_variant_key(_proto_cam.active_variant)
		_cam_switcher.set_formation_swarm(_is_swarm_4v6)
		_cam_switcher.variant_changed.connect(_on_cam_variant_changed)
		_cam_switcher.cue_requested.connect(_on_cam_cue_requested)
		_cam_switcher.formation_toggled.connect(_toggle_swarm_formation)
		_cam_switcher.hitstop_toggled.connect(func(on: bool) -> void: _proto_cam.hitstop_enabled = on)
		_cam_switcher.letterbox_cycled.connect(func(m: String) -> void: _proto_cam.letterbox_mode = m)
		_proto_cam.letterbox_changed.connect(_cam_switcher.set_letterbox_amount)
		_proto_cam.crit_flash_requested.connect(_cam_switcher.trigger_crit_flash)

	_playtest = AutoPlaytestDriver.new()
	_playtest.name = "AutoPlaytestDriver"
	_playtest.configure_from_cmdline()
	add_child(_playtest)

	_cam_rig.camera_mode_changed.connect(_hud.set_camera_label)
	_net.connection_mode_changed.connect(_hud.set_network_label)
	_hud.skill_selected.connect(_on_skill_selected)
	_hud.target_selected.connect(_on_target_selected)
	_hud.confirm_action_pressed.connect(_on_confirm_action)
	_hud.recolor_squad_pressed.connect(_cycle_squad_palette)
	_hud.restart_battle_pressed.connect(_start_new_battle)

	_start_new_battle()


func _process(_delta: float) -> void:
	if _hud != null and _cam_rig != null:
		_hud.update_enemy_plate_positions(_cam_rig.camera, _actors)
	if _proto_cam != null and _cam_switcher != null:
		_cam_switcher.update_telemetry(_proto_cam.get_telemetry())


func _unhandled_input(event: InputEvent) -> void:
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
		KEY_LEFT, KEY_A:
			_cycle_target(-1)
		KEY_RIGHT, KEY_D:
			_cycle_target(1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_on_confirm_action()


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
	_sync_swarm_formation_actors()
	_cam_rig.set_mode_establishing()
	_hud.refresh_state(engine, "", "", false)

	if _capture_keyframes_dir != "" and _proto_cam != null:
		await _run_keyframe_capture()
		return

	if _cam_showcase_mode and _proto_cam != null:
		await _run_camera_choreography_showcase()
		return

	# Let the classic PlayStation-era establishing sweep breathe before turn 1
	await get_tree().create_timer(2.1).timeout
	_busy = false
	_begin_current_turn()


func _configure_cam_proto_cmdline() -> void:
	var all_args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	for i in range(all_args.size()):
		var a := String(all_args[i])
		if a.begins_with("--cam-variant="):
			_proto_cam.active_variant = a.trim_prefix("--cam-variant=").to_upper()
		elif a == "--cam-variant" and i + 1 < all_args.size():
			_proto_cam.active_variant = String(all_args[i + 1]).to_upper()
		elif a.begins_with("--formation="):
			_is_swarm_4v6 = a.trim_prefix("--formation=").to_lower() == "4v6"
		elif a == "--cam-showcase":
			_cam_showcase_mode = true
		elif a.begins_with("--capture-keyframes="):
			_capture_keyframes_dir = a.trim_prefix("--capture-keyframes=")


func _on_cam_variant_changed(v: String) -> void:
	if _proto_cam == null:
		return
	_proto_cam.set_variant(v)
	var meta: Dictionary = PrototypeCameraVariants.VARIANT_META.get(v, {})
	_hud.set_dispatch("🎥 CAM VARIANT %s — %s" % [v, String(meta.get("summary", ""))])


func _toggle_swarm_formation() -> void:
	_is_swarm_4v6 = not _is_swarm_4v6
	_sync_swarm_formation_actors()
	if _proto_cam != null:
		_proto_cam.set_variant(_proto_cam.active_variant)
	_hud.set_dispatch("★ FORMATION TEST -> %s" % ("4v6 (3+1 GUEST DRIFTER vs 6 OUTLAW PACK)" if _is_swarm_4v6 else "3v3 CLASSIC SKIRMISH"))


func _sync_swarm_formation_actors() -> void:
	for extra in _swarm_extras:
		if is_instance_valid(extra):
			extra.queue_free()
	_swarm_extras.clear()

	if _is_swarm_4v6:
		# Spawn 4th borrowed Guest Drifter (3+1 Shared Squad slot)
		var guest := DrifterActor3D.new()
		var guest_data := {
			"id": "drifter_guest_juno",
			"species": "vexari",
			"faction": "player",
			"slot_index": 3,
		}
		var guest_pal := {
			"primary": Color(0.16, 0.56, 0.54),
			"accent": Color(1.0, 0.80, 0.28),
			"skin": Color(0.54, 0.88, 0.84),
			"emissive": Color(0.28, 1.0, 0.86),
		}
		add_child(guest)
		guest.setup(guest_data, guest_pal, GUEST_PLAYER_SLOT)
		_swarm_extras.append(guest)

		# Spawn 3 extra staggered rear-row outlaws (total 6 enemies)
		var extra_specs := [
			["enemy_swarm_1", "void_raider", SWARM_ENEMY_SLOTS[0], "enemy_deadeye"],
			["enemy_swarm_2", "outlaw_bot", SWARM_ENEMY_SLOTS[1], "enemy_hound"],
			["enemy_swarm_3", "void_raider", SWARM_ENEMY_SLOTS[3], "enemy_baron"],
		]
		for idx in range(extra_specs.size()):
			var spec: Array = extra_specs[idx]
			var e_actor := DrifterActor3D.new()
			var e_data := {
				"id": String(spec[0]),
				"species": String(spec[1]),
				"faction": "enemy",
				"slot_index": 3 + idx,
			}
			add_child(e_actor)
			e_actor.setup(e_data, DrifterRoster.get_palette_for(String(spec[3]), _palette_preset_idx), spec[2])
			_swarm_extras.append(e_actor)

	if _proto_cam != null:
		if _is_swarm_4v6:
			_proto_cam.set_arena_bounds(Vector3(-4.9, 1.2, 0.3), 5.6, Vector3(5.6, 1.2, 0.0), 7.2, "4v6 SWARM")
		else:
			_proto_cam.set_arena_bounds(Vector3(-4.6, 1.2, 0.0), 5.0, Vector3(4.6, 1.2, 0.0), 4.8, "3v3")


func _on_cam_cue_requested(cue_name: String) -> void:
	if _proto_cam == null:
		return
	var vega: DrifterActor3D = _actors.get("drifter_vega", null)
	var deadeye: DrifterActor3D = _actors.get("enemy_deadeye", null)
	var baron: DrifterActor3D = _actors.get("enemy_baron", null)
	var a_pos := vega.home_position if vega != null else Vector3(-4.4, 0.0, -2.5)
	var t_pos := deadeye.home_position if deadeye != null else Vector3(4.4, 0.0, -2.4)
	var e_center := _proto_cam.enemy_center

	match cue_name:
		"establish":
			_proto_cam.set_mode_establishing()
			_hud.set_dispatch("🎥 CUE: ESTABLISHING SWEEP")
		"idle":
			_proto_cam.set_mode_idle_orbit()
			_hud.set_dispatch("🎥 CUE: DYNAMIC IDLE PAN")
		"command":
			_proto_cam.set_mode_command_over_shoulder(a_pos, e_center)
			_hud.set_dispatch("🎥 CUE: COMMAND FRAMING")
		"target":
			if deadeye != null:
				deadeye.set_targeted(true)
			_proto_cam.set_mode_target_lock_ex(a_pos, t_pos, false)
			_hud.set_dispatch("🎥 CUE: SINGLE-TARGET LOCK")
		"aoe":
			for cid in _actors.keys():
				var act: DrifterActor3D = _actors[cid]
				act.set_targeted(not act.is_player)
			_proto_cam.set_mode_target_lock_ex(a_pos, e_center, true)
			_hud.set_dispatch("🎥 CUE: ALL-ENEMIES AoE LOCK")
		"basic_cutin":
			_proto_cam.set_mode_action_cutin_ex(a_pos, t_pos, true, false, false)
			if vega != null:
				vega.play_attack_lunge()
				_spawn_muzzle_flash(vega.get_muzzle_world_position(), Color(0.24, 0.96, 1.0))
			_hud.set_dispatch("🎥 CUE: 0-AP BASIC ATTACK FRAMING")
		"skill_cutin":
			_proto_cam.set_mode_action_cutin_ex(a_pos, t_pos, true, true, false)
			if vega != null:
				vega.play_attack_lunge()
				_spawn_muzzle_flash(vega.get_muzzle_world_position(), Color(1.0, 0.72, 0.24))
			_hud.set_dispatch("🎥 CUE: SIGNATURE SKILL DUTCH CUT-IN")
		"crit_cutin":
			_trigger_demo_crit_sequence(vega, baron if baron != null else deadeye)
		"impact":
			_proto_cam.set_mode_impact_focus_ex(t_pos, a_pos, false)
			if deadeye != null:
				deadeye.play_hit_recoil(false)
				_spawn_impact_sparks(t_pos + Vector3(0.0, 1.25, 0.0), Color(0.24, 0.96, 1.0))
			_proto_cam.trigger_impact_feedback(false, t_pos - a_pos)
			_hud.set_dispatch("🎥 CUE: IMPACT FOCUS + HIT-STOP + SHAKE")
		"victory":
			_proto_cam.set_mode_victory_orbit(_proto_cam.squad_center)
			_hud.set_dispatch("🎥 CUE: VICTORY SWEEP")


func _trigger_demo_crit_sequence(attacker: DrifterActor3D, target: DrifterActor3D) -> void:
	if _proto_cam == null or attacker == null or target == null:
		return
	_hud.set_dispatch("★ CRIT CUT-IN — DEADEYE OVERDRIVE!")
	_proto_cam.set_mode_action_cutin_ex(attacker.home_position, target.home_position, true, true, true)
	attacker.play_attack_lunge()
	_spawn_muzzle_flash(attacker.get_muzzle_world_position(), Color(1.0, 0.82, 0.24))
	await get_tree().create_timer(0.55, true, false, true).timeout
	await _spawn_plasma_bolt(attacker.get_muzzle_world_position(), target.home_position + Vector3(0.0, 1.25, 0.0), Color(1.0, 0.82, 0.20))
	_proto_cam.set_mode_impact_focus_ex(target.home_position, attacker.home_position, true)
	target.play_hit_recoil(true)
	_proto_cam.trigger_impact_feedback(true, target.home_position - attacker.home_position)
	_spawn_impact_sparks(target.home_position + Vector3(0.0, 1.25, 0.0), Color(1.0, 0.84, 0.22))
	_hud.spawn_floating_popup(_cam_rig.camera, target.get_head_world_position(), "CRIT! -64 [MARK]", Color(1.0, 0.84, 0.20))


func _run_camera_choreography_showcase() -> void:
	# Deterministic ~13s director showcase covering every Ticket #9 beat for MovieWriter capture
	var engine := _net.get_engine()
	var vega: DrifterActor3D = _actors["drifter_vega"]
	var deadeye: DrifterActor3D = _actors["enemy_deadeye"]
	var baron: DrifterActor3D = _actors["enemy_baron"]
	vega.set_active_turn(true)

	# 1. Establishing Sweep (2.1s)
	_hud.set_dispatch("🎥 [%s] 1/7 ESTABLISHING SWEEP" % _proto_cam.active_variant)
	_proto_cam.set_mode_establishing()
	await get_tree().create_timer(2.1, true, false, true).timeout

	# 2. Dynamic Idle Pan (2.4s)
	_hud.set_dispatch("🎥 [%s] 2/7 DYNAMIC IDLE PAN" % _proto_cam.active_variant)
	_proto_cam.set_mode_idle_orbit()
	await get_tree().create_timer(2.4, true, false, true).timeout

	# 3. Command Framing (1.6s)
	_hud.set_dispatch("🎥 [%s] 3/7 COMMAND FRAMING (VEGA'S TURN)" % _proto_cam.active_variant)
	_hud.refresh_state(engine, "quickdraw", "enemy_deadeye", true)
	deadeye.set_targeted(true)
	_proto_cam.set_mode_command_over_shoulder(vega.home_position, _proto_cam.enemy_center)
	await get_tree().create_timer(1.6, true, false, true).timeout

	# 4. Target Lock + Basic Attack (1.8s)
	_hud.set_dispatch("🎥 [%s] 4/7 TARGET LOCK → 0-AP QUICKDRAW" % _proto_cam.active_variant)
	_proto_cam.set_mode_target_lock_ex(vega.home_position, deadeye.home_position, false)
	await get_tree().create_timer(0.85, true, false, true).timeout
	_hud.refresh_state(engine, "", "", false)
	_proto_cam.set_mode_action_cutin_ex(vega.home_position, deadeye.home_position, true, false, false)
	vega.play_attack_lunge()
	_spawn_muzzle_flash(vega.get_muzzle_world_position(), Color(0.24, 0.96, 1.0))
	await get_tree().create_timer(0.35, true, false, true).timeout
	await _spawn_plasma_bolt(vega.get_muzzle_world_position(), deadeye.home_position + Vector3(0.0, 1.25, 0.0), Color(0.24, 0.96, 1.0))
	_proto_cam.set_mode_impact_focus_ex(deadeye.home_position, vega.home_position, false)
	deadeye.play_hit_recoil(false)
	_proto_cam.trigger_impact_feedback(false, deadeye.home_position - vega.home_position)
	_spawn_impact_sparks(deadeye.home_position + Vector3(0.0, 1.25, 0.0), Color(0.24, 0.96, 1.0))
	_hud.spawn_floating_popup(_cam_rig.camera, deadeye.get_head_world_position(), "-29", Color(1.0, 0.32, 0.36))
	await get_tree().create_timer(0.75, true, false, true).timeout

	# 5. Signature Skill Dutch Cut-In + CRIT Impact + Hit-Stop (2.4s)
	deadeye.set_targeted(false)
	baron.set_targeted(true)
	_hud.set_dispatch("🎥 [%s] 5/7 SIGNATURE SKILL → CRIT CUT-IN + HIT-STOP" % _proto_cam.active_variant)
	_proto_cam.set_mode_action_cutin_ex(vega.home_position, baron.home_position, true, true, false)
	await get_tree().create_timer(0.75, true, false, true).timeout
	await _trigger_demo_crit_sequence(vega, baron)
	await get_tree().create_timer(1.1, true, false, true).timeout

	# 6. 4v6 Swarm Command Framing Preview (1.6s)
	_is_swarm_4v6 = true
	if _cam_switcher != null:
		_cam_switcher.set_formation_swarm(true)
	_sync_swarm_formation_actors()
	_hud.refresh_state(engine, "fan_hammer", "enemy_deadeye", true)
	_hud.set_dispatch("🎥 [%s] 6/7 4v6 SWARM FRAMING (3+1 DRIFTERS vs 6 OUTLAWS)" % _proto_cam.active_variant)
	_proto_cam.set_mode_command_over_shoulder(vega.home_position, _proto_cam.enemy_center)
	await get_tree().create_timer(1.6, true, false, true).timeout

	# 7. Victory Sweep (2.2s)
	_hud.refresh_state(engine, "", "", false)
	_hud.set_dispatch("🎥 [%s] 7/7 VICTORY SWEEP" % _proto_cam.active_variant)
	_proto_cam.set_mode_victory_orbit(_proto_cam.squad_center)
	await get_tree().create_timer(2.2, true, false, true).timeout

	if _playtest.auto_quit_on_finish:
		get_tree().quit(0)


func _run_keyframe_capture() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_keyframes_dir)
	var engine := _net.get_engine()
	var vega: DrifterActor3D = _actors["drifter_vega"]
	var deadeye: DrifterActor3D = _actors["enemy_deadeye"]
	var baron: DrifterActor3D = _actors["enemy_baron"]
	vega.set_active_turn(true)
	deadeye.set_targeted(true)
	_hud.refresh_state(engine, "quickdraw", "enemy_deadeye", true)

	for v in ["A", "B", "C"]:
		_is_swarm_4v6 = false
		_sync_swarm_formation_actors()
		if _cam_switcher != null:
			_cam_switcher.set_variant_key(v)
			_cam_switcher.set_formation_swarm(false)
		_proto_cam.set_variant(v)

		# Command 3v3
		_hud.refresh_state(engine, "quickdraw", "enemy_deadeye", true)
		_hud.set_dispatch("🎥 [%s] COMMAND FRAMING (3v3)" % v)
		_proto_cam.set_mode_command_over_shoulder(vega.home_position, _proto_cam.enemy_center)
		await _wait_frames_and_save(16, "variant_%s_01_command_3v3.png" % v)

		# Target Lock
		_hud.set_dispatch("🎥 [%s] TARGET LOCK (VEGA → REDLINE KID)" % v)
		_proto_cam.set_mode_target_lock_ex(vega.home_position, deadeye.home_position, false)
		await _wait_frames_and_save(16, "variant_%s_02_target_lock.png" % v)

		# CRIT Cut-In (command deck hidden during action playback)
		_hud.refresh_state(engine, "", "", false)
		_hud.set_dispatch("★ [%s] CRIT CUT-IN — DEADEYE OVERDRIVE!" % v)
		_proto_cam.set_mode_action_cutin_ex(vega.home_position, baron.home_position, true, true, true)
		await _wait_frames_and_save(14, "variant_%s_03_crit_cutin.png" % v)

		# Impact Focus
		_hud.set_dispatch("★ [%s] CRIT IMPACT + HIT-STOP + SHAKE!" % v)
		_proto_cam.set_mode_impact_focus_ex(baron.home_position, vega.home_position, true)
		baron.play_hit_recoil(true)
		_spawn_impact_sparks(baron.home_position + Vector3(0.0, 1.25, 0.0), Color(1.0, 0.84, 0.22))
		await _wait_frames_and_save(14, "variant_%s_04_impact.png" % v)

		# 4v6 Swarm Command
		_is_swarm_4v6 = true
		_sync_swarm_formation_actors()
		if _cam_switcher != null:
			_cam_switcher.set_formation_swarm(true)
		_hud.refresh_state(engine, "fan_hammer", "enemy_deadeye", true)
		_hud.set_dispatch("🎥 [%s] 4v6 SWARM FRAMING (3+1 DRIFTERS vs 6 OUTLAWS)" % v)
		_proto_cam.set_mode_command_over_shoulder(vega.home_position, _proto_cam.enemy_center)
		await _wait_frames_and_save(18, "variant_%s_05_swarm_4v6.png" % v)

		# Victory Sweep (command deck hidden)
		_hud.refresh_state(engine, "", "", false)
		_hud.set_dispatch("★ [%s] VICTORY SWEEP!" % v)
		_proto_cam.set_mode_victory_orbit(_proto_cam.squad_center)
		await _wait_frames_and_save(30, "variant_%s_06_victory.png" % v)

	get_tree().quit(0)


func _wait_frames_and_save(frame_count: int, filename: String) -> void:
	for _i in range(frame_count):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(_capture_keyframes_dir.path_join(filename))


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
		_ensure_valid_target_for_skill(active, _selected_skill_id)
		_input_unlocked = true
		var actor_node: DrifterActor3D = _actors[active_id]
		_cam_rig.set_mode_command_over_shoulder(actor_node.home_position, Vector3(4.5, 1.3, 0.0))
		_hud.set_dispatch("★ %s'S TURN — CHOOSE FRONTIER ACTION" % String(active["name"]).to_upper())
		_hud.refresh_state(engine, _selected_skill_id, _selected_target_id, true)

		if _playtest.enabled:
			_run_auto_playtest_step()
	else:
		_input_unlocked = false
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


func _on_skill_selected(skill_id: String) -> void:
	if not _input_unlocked or _busy:
		return
	var engine := _net.get_engine()
	var active := engine.get_combatant(engine.get_active_combatant_id())
	if active.is_empty():
		return
	_selected_skill_id = skill_id
	_ensure_valid_target_for_skill(active, skill_id)
	if _proto_cam != null:
		var skill := _find_skill(active, skill_id)
		var tmode := String(skill.get("target_mode", "single_enemy"))
		var active_id := String(active["id"])
		if _actors.has(active_id):
			var a_pos := (_actors[active_id] as DrifterActor3D).home_position
			if tmode == "all_enemies":
				_proto_cam.set_mode_target_lock_ex(a_pos, _proto_cam.enemy_center, true)
			elif _actors.has(_selected_target_id) and active_id != _selected_target_id:
				_proto_cam.set_mode_target_lock_ex(a_pos, (_actors[_selected_target_id] as DrifterActor3D).home_position, false)
	_hud.refresh_state(engine, _selected_skill_id, _selected_target_id, true)


func _on_target_selected(target_id: String) -> void:
	if not _input_unlocked or _busy:
		return
	_selected_target_id = target_id
	var engine := _net.get_engine()
	for cid in _actors.keys():
		(_actors[cid] as DrifterActor3D).set_targeted(cid == _selected_target_id)
	var active_id := engine.get_active_combatant_id()
	if _actors.has(active_id) and _actors.has(_selected_target_id) and active_id != _selected_target_id:
		if _proto_cam != null:
			_proto_cam.set_mode_target_lock_ex(
				(_actors[active_id] as DrifterActor3D).home_position,
				(_actors[_selected_target_id] as DrifterActor3D).home_position,
				false
			)
		else:
			_cam_rig.set_mode_target_lock(
				(_actors[active_id] as DrifterActor3D).home_position,
				(_actors[_selected_target_id] as DrifterActor3D).home_position
			)
	_hud.refresh_state(engine, _selected_skill_id, _selected_target_id, true)


func _cycle_target(step: int) -> void:
	var engine := _net.get_engine()
	var active := engine.get_combatant(engine.get_active_combatant_id())
	if active.is_empty():
		return
	var skill := _find_skill(active, _selected_skill_id)
	var tmode := String(skill.get("target_mode", "single_enemy"))
	if tmode != "single_enemy" and tmode != "single_ally":
		return
	var faction := "player" if tmode == "single_ally" else "enemy"
	var candidates := engine.get_living_by_faction(faction)
	if candidates.is_empty():
		return
	var idx := 0
	for i in range(candidates.size()):
		if String(candidates[i]["id"]) == _selected_target_id:
			idx = i
			break
	idx = posmod(idx + step, candidates.size())
	_on_target_selected(String(candidates[idx]["id"]))


func _ensure_valid_target_for_skill(active: Dictionary, skill_id: String) -> void:
	var engine := _net.get_engine()
	var skill := _find_skill(active, skill_id)
	var tmode := String(skill.get("target_mode", "single_enemy"))
	for a in _actors.values():
		(a as DrifterActor3D).set_targeted(false)

	if tmode == "self_only":
		_selected_target_id = String(active["id"])
	elif tmode == "all_enemies":
		var enemies := engine.get_living_by_faction("enemy")
		_selected_target_id = String(enemies[0]["id"]) if not enemies.is_empty() else ""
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
		if _actors.has(_selected_target_id):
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
		if _actors.has(_selected_target_id):
			(_actors[_selected_target_id] as DrifterActor3D).set_targeted(true)


func _find_skill(actor: Dictionary, skill_id: String) -> Dictionary:
	for s in actor.get("skills", []):
		if String(s["id"]) == skill_id:
			return s
	return {}


func _on_confirm_action() -> void:
	if not _input_unlocked or _busy:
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

	# Peek ahead in the deterministic event batch so the cut-in camera knows if this skill is
	# a signature 1-2 AP skill or a Critical Hit (matches Ticket #7's ordered BattleEvent stream!)
	var batch_is_signature := false
	var batch_has_crit := false
	for peek_ev in events:
		var pt := String(peek_ev.get("type", ""))
		if pt == "skill_executed" and int(peek_ev.get("ap_spent", 0)) > 0:
			batch_is_signature = true
		elif pt == "damage_dealt" and bool(peek_ev.get("is_crit", false)):
			batch_has_crit = true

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
					await get_tree().create_timer(0.45, true, false, true).timeout
			"trigger_fired":
				_hud.set_dispatch("⚡ TRIGGER: %s (%s)" % [String(ev["trigger_name"]).to_upper(), String(ev["detail"])])
				await get_tree().create_timer(0.30, true, false, true).timeout
			"camera_cue":
				var cue := String(ev.get("cue", ""))
				if cue == "action_cut_in" and actor_node != null:
					var tid := String(ev.get("target_id", ""))
					var t_pos := (_actors[tid] as DrifterActor3D).home_position if _actors.has(tid) else Vector3.ZERO
					if _proto_cam != null:
						_proto_cam.set_mode_action_cutin_ex(actor_node.home_position, t_pos, actor_node.is_player, batch_is_signature, batch_has_crit)
					else:
						_cam_rig.set_mode_action_cutin(actor_node.home_position, t_pos, actor_node.is_player)
				elif cue == "victory_orbit":
					var v_center := _proto_cam.squad_center if _proto_cam != null else Vector3(-4.5, 0.2, 0.0)
					_cam_rig.set_mode_victory_orbit(v_center)
			"skill_executed":
				var sname := String(ev["skill_name"])
				var cname := String(engine.get_combatant(acting_id).get("name", acting_id))
				_hud.set_dispatch("★ %s USES %s!" % [cname.to_upper(), sname.to_upper()])
				if actor_node != null:
					actor_node.play_attack_lunge()
					_spawn_muzzle_flash(actor_node.get_muzzle_world_position(), Color(0.24, 0.96, 1.0) if actor_node.is_player else Color(1.0, 0.28, 0.35))
				var cut_hold := 0.26 if (_proto_cam != null and (_proto_cam.active_variant == "C" or _proto_cam.active_variant == "A") and not batch_is_signature and not batch_has_crit) else 0.55
				await get_tree().create_timer(cut_hold, true, false, true).timeout
			"damage_dealt":
				var tid := String(ev["target_id"])
				var amt := int(ev["amount"])
				var is_crit := bool(ev["is_crit"])
				if _actors.has(tid) and actor_node != null:
					var tnode: DrifterActor3D = _actors[tid]
					if _proto_cam != null and _proto_cam.active_variant != "B":
						_proto_cam.set_mode_impact_focus_ex(tnode.home_position, actor_node.home_position, is_crit)
					elif _proto_cam == null:
						_cam_rig.set_mode_impact_focus(tnode.home_position, actor_node.home_position)
					await _spawn_plasma_bolt(actor_node.get_muzzle_world_position(), tnode.home_position + Vector3(0.0, 1.25, 0.0), Color(1.0, 0.72, 0.24) if actor_node.is_player else Color(1.0, 0.22, 0.42))
					if _proto_cam != null and _proto_cam.active_variant == "B":
						_proto_cam.set_mode_impact_focus_ex(tnode.home_position, actor_node.home_position, is_crit)
					tnode.play_hit_recoil(is_crit)
					if _proto_cam != null:
						_proto_cam.trigger_impact_feedback(is_crit, tnode.home_position - actor_node.home_position)
					else:
						_cam_rig.trigger_shake(0.45 if is_crit else 0.24)
					_spawn_impact_sparks(tnode.home_position + Vector3(0.0, 1.25, 0.0), Color(1.0, 0.80, 0.24) if is_crit else Color(0.24, 0.96, 1.0))
					var tag := ("CRIT! -%d" % amt) if is_crit else ("-%d" % amt)
					if bool(ev["marked_bonus"]):
						tag += " [MARK]"
					if bool(ev["guarded"]):
						tag += " [GUARD]"
					_hud.spawn_floating_popup(_cam_rig.camera, tnode.get_head_world_position(), tag, Color(1.0, 0.82, 0.20) if is_crit else Color(1.0, 0.32, 0.36))
					_hud.refresh_state(engine, _selected_skill_id, _selected_target_id, false)
					await get_tree().create_timer(0.42, true, false, true).timeout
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

	var flight_time := 0.28 if (_proto_cam != null and _proto_cam.active_variant == "B") else 0.17
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		var p := from_pos.lerp(to_pos, t)
		bolt.global_position = p
		if _proto_cam != null:
			_proto_cam.notify_projectile_position(p)
	, 0.0, 1.0, flight_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if _proto_cam != null:
		_proto_cam.clear_projectile_tracking()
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
