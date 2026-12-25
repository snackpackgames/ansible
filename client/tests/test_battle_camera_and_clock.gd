extends GutTest
## TestBattleCameraAndClock: Headless GUT suite for BattleArena.tscn, SwarmArenaLayout
## (Chevron Amphitheater Terrace 3v3 / 4v6 / 4v8 + dynamic slot spawning), BattlePlaybackClock
## (1x / 2x / FAST / hit-stop / Reduced Camera Motion with Engine.time_scale == 1.0 invariant),
## and graduated Variant A — PS1 Hybrid Cuts BattleCameraRig (#95).


func before_each() -> void:
	Engine.time_scale = 1.0
	AccessibilitySettings.reduced_motion = false
	AccessibilitySettings.camera_shake = true


func after_each() -> void:
	Engine.time_scale = 1.0
	AccessibilitySettings.reduced_motion = false
	AccessibilitySettings.camera_shake = true


func _mk_player(id: String, slot: int) -> Dictionary:
	return {
		"id": id,
		"name": id.capitalize(),
		"faction": "player",
		"species": "human",
		"slot_index": slot,
		"hp": 120,
		"max_hp": 120,
		"skills": [],
		"statuses": [],
	}


func _mk_enemy(id: String, row: String, slot: int, ai_policy: String = "Opportunist") -> Dictionary:
	return {
		"id": id,
		"name": id.capitalize(),
		"faction": "enemy",
		"species": "outlaw_bot",
		"row": row,
		"row_slot": slot,
		"slot_index": slot + (4 if row == "back" else 0),
		"ai_policy": ai_policy,
		"hp": 100,
		"max_hp": 100,
		"skills": [],
		"statuses": [],
	}


func test_swarm_arena_staging_3v3_4v6_4v8_and_dynamic_spawn() -> void:
	# 3v3 formation: 3 Drifters (4.8m Z-span) vs 2 front + 1 back
	var p3 := [_mk_player("drifter_vega", 0), _mk_player("drifter_krix", 1), _mk_player("drifter_syl", 2)]
	var e3 := [
		_mk_enemy("e1", "front", 0),
		_mk_enemy("e2", "front", 1, "Boss"),
		_mk_enemy("e3", "back", 0),
	]
	var l3 := SwarmArenaLayout.compute_formation_layout(p3, e3)
	assert_eq(l3["formation_label"], "3v3")
	assert_almost_eq(float(l3["squad_span_z"]), 4.8, 0.05, "3-core Drifter squad spans 4.8m Z")
	assert_almost_eq((l3["enemy_positions"]["e1"] as Vector3).y, 0.0, 0.001, "Front row sits at y = 0.0")
	assert_almost_eq((l3["enemy_positions"]["e3"] as Vector3).y, 0.58, 0.001, "Back row elevates +0.58m on sandstone terrace")
	assert_almost_eq(float(l3["enemy_scale_overrides"]["e2"]), 1.12, 0.01, "Front-row Boss scales 1.12x")

	# 4v6 formation: 3+1 Drifter Squad (5.8m Z-span) vs 3 Front + 3 Back (matching counts -> -0.55m Z-stagger)
	var p4 := p3 + [_mk_player("drifter_guest", 3)]
	var e6 := [
		_mk_enemy("f0", "front", 0), _mk_enemy("f1", "front", 1), _mk_enemy("f2", "front", 2),
		_mk_enemy("b0", "back", 0), _mk_enemy("b1", "back", 1, "Boss"), _mk_enemy("b2", "back", 2),
	]
	var l6 := SwarmArenaLayout.compute_formation_layout(p4, e6)
	assert_eq(l6["formation_label"], "4v6")
	assert_almost_eq(float(l6["squad_span_z"]), 5.8, 0.05, "3+1 Guest Drifter squad spans 5.8m Z")
	assert_almost_eq((l6["enemy_positions"]["b1"] as Vector3).z, -0.55, 0.01, "Equal-count Back row applies -0.55m half-slot Z-stagger")
	assert_almost_eq(float(l6["enemy_scale_overrides"]["b1"]), 1.16, 0.01, "Back-row Boss scales 1.16x")

	# 4v8 full swarm stress test: 4 Front + 4 Back
	var e8 := [
		_mk_enemy("f0", "front", 0), _mk_enemy("f1", "front", 1), _mk_enemy("f2", "front", 2), _mk_enemy("f3", "front", 3),
		_mk_enemy("b0", "back", 0), _mk_enemy("b1", "back", 1, "Boss"), _mk_enemy("b2", "back", 2), _mk_enemy("b3", "back", 3),
	]
	var l8 := SwarmArenaLayout.compute_formation_layout(p4, e8)
	assert_eq(l8["formation_label"], "4v8")
	assert_eq((l8["enemy_positions"] as Dictionary).size(), 8)
	assert_true(SwarmArenaLayout.find_vacant_enemy_slot(e8, "front").is_empty(), "Full 8-enemy swarm has no vacant slot")

	# Dynamic slot spawning from 6 -> 7 -> 8 -> capped at 8
	var vacant7 := SwarmArenaLayout.find_vacant_enemy_slot(e6, "back")
	assert_eq(vacant7["row"], "back")
	assert_eq(int(vacant7["row_slot"]), 3)


func test_battle_arena_scene_instantiates_terrace_and_stages_4v8() -> void:
	var arena_scene := load("res://scenes/BattleArena.tscn") as PackedScene
	assert_not_null(arena_scene, "BattleArena.tscn must load cleanly")
	var arena := arena_scene.instantiate() as BattleSceneController
	assert_not_null(arena)
	arena.auto_start_battle = false
	add_child_autofree(arena)

	assert_not_null(arena.get_node_or_null("ChevronTerraceArena"), "BattleArena builds Chevron Amphitheater Terrace")
	assert_not_null(arena.get_node_or_null("ChevronTerraceArena/BackRowSandstoneTerrace"), "Back-Row sandstone terrace exists")
	assert_not_null(arena.get_node_or_null("ChevronTerraceArena/FrontLaneAmberStrip"), "Amber front lane strip exists")
	assert_not_null(arena.get_node_or_null("ChevronTerraceArena/BackRowMagentaLip"), "Magenta terrace lip exists")
	assert_not_null(arena.get_playback_clock(), "BattleArena attaches BattlePlaybackClock")

	var p4 := [_mk_player("drifter_vega", 0), _mk_player("drifter_krix", 1), _mk_player("drifter_syl", 2), _mk_player("drifter_guest", 3)]
	var e6 := [
		_mk_enemy("f0", "front", 0), _mk_enemy("f1", "front", 1), _mk_enemy("f2", "front", 2),
		_mk_enemy("b0", "back", 0), _mk_enemy("b1", "back", 1, "Boss"), _mk_enemy("b2", "back", 2),
	]
	arena.stage_formation(p4, e6)
	assert_eq(arena.get_actors().size(), 10, "4v6 formation stages 10 actors")

	# Spawn 2 dynamic reinforcements up to 8 enemies, then verify 9th is rejected
	var s7 := arena.spawn_dynamic_enemy(_mk_enemy("spawn_7", "front", 3), "front")
	var s8 := arena.spawn_dynamic_enemy(_mk_enemy("spawn_8", "back", 3), "back")
	var s9 := arena.spawn_dynamic_enemy(_mk_enemy("spawn_9", "front", 0), "front")
	assert_not_null(s7, "7th enemy spawns into vacant front slot")
	assert_not_null(s8, "8th enemy spawns into vacant back slot")
	assert_null(s9, "9th enemy blocked at 8-enemy cap")
	assert_almost_eq(s8.home_position.y, 0.58, 0.001, "Spawned back-row enemy stands on +0.58m terrace")


func test_battle_playback_clock_profiles_hitstop_and_engine_timescale_invariant() -> void:
	var clock := BattlePlaybackClock.new()
	add_child_autofree(clock)

	# 1x profile
	clock.set_speed_mode(BattlePlaybackClock.SpeedMode.SPEED_1X)
	assert_almost_eq(clock.playback_scale, 1.0, 0.001)
	assert_almost_eq(clock.get_hit_stop_duration(false), 0.052, 0.001)
	assert_almost_eq(clock.get_hit_stop_duration(true), 0.095, 0.001)
	assert_almost_eq(clock.get_aoe_stagger_sec(), 0.050, 0.001)
	assert_almost_eq(clock.get_ricochet_interval_sec(), 0.110, 0.001)
	assert_true(clock.allows_cutins())
	assert_true(clock.allows_letterbox())
	assert_true(clock.allows_idle_montage())

	# 2x profile
	clock.set_speed_mode(BattlePlaybackClock.SpeedMode.SPEED_2X)
	assert_almost_eq(clock.playback_scale, 2.0, 0.001)
	assert_almost_eq(clock.get_hit_stop_duration(false), 0.032, 0.001)
	assert_almost_eq(clock.get_hit_stop_duration(true), 0.060, 0.001)
	assert_almost_eq(clock.get_aoe_stagger_sec(), 0.025, 0.001)
	assert_almost_eq(clock.get_ricochet_interval_sec(), 0.060, 0.001)

	# Hit-stop applies 0.06 freeze multiplier while keeping Engine.time_scale == 1.0
	clock.trigger_hit_stop(-1.0, true)
	assert_true(clock.is_hit_stop_active())
	assert_almost_eq(clock.hit_stop_multiplier, 0.06, 0.001)
	assert_almost_eq(Engine.time_scale, 1.0, 0.0001, "Engine.time_scale must remain 1.0 during hit-stop")
	assert_almost_eq(clock.get_scaled_delta(1.0), 2.0 * 0.06, 0.001)
	clock.step(0.1)
	assert_false(clock.is_hit_stop_active(), "Hit-stop recovers cleanly")
	assert_almost_eq(clock.hit_stop_multiplier, 1.0, 0.001)

	# FAST profile (2.5x, cut-in-free, letterbox off, 0ms normal / 35ms CRIT hit-stop, idle paused)
	clock.set_speed_mode(BattlePlaybackClock.SpeedMode.FAST)
	assert_almost_eq(clock.playback_scale, 2.5, 0.001)
	assert_almost_eq(clock.get_hit_stop_duration(false), 0.0, 0.001)
	assert_almost_eq(clock.get_hit_stop_duration(true), 0.035, 0.001)
	assert_false(clock.allows_cutins())
	assert_false(clock.allows_letterbox())
	assert_false(clock.allows_idle_montage())

	# Pause/resume
	clock.set_paused(true)
	assert_almost_eq(clock.get_scaled_delta(0.5), 0.0, 0.0001)
	assert_almost_eq(clock.get_real_delta(0.5), 0.0, 0.0001)
	clock.set_paused(false)
	assert_almost_eq(clock.get_real_delta(0.5), 0.5, 0.0001)
	assert_almost_eq(Engine.time_scale, 1.0, 0.0001)


func test_variant_a_camera_beats_idle_cadence_victory_orbit_and_nudges() -> void:
	var clock := BattlePlaybackClock.new()
	add_child_autofree(clock)
	var rig := BattleCameraRig.new()
	add_child_autofree(rig)
	rig.bind_playback_clock(clock)

	# Letterbox sits on CanvasLayer 5 (strictly behind HUD layer 10) with zero anchor warnings
	assert_eq(rig.letterbox_layer.layer, 5)
	assert_eq(rig.current_mode, BattleCameraRig.Mode.ESTABLISHING_SWEEP)

	# 0-AP basic attack: 42 deg FOV, no letterbox
	rig.set_mode_action_cutin(Vector3(-4.6, 0.0, 0.0), Vector3(4.0, 0.0, 0.0), true, false, false)
	assert_almost_eq(float(rig.get_telemetry()["desired_fov"]), 42.0, 0.01)
	assert_almost_eq(float(rig.get_telemetry()["letterbox"]), 0.0, 0.01)

	# 1-2 AP signature Dutch cut-in: 33 deg FOV, +/-7.5 deg roll, letterbox on
	rig.set_mode_action_cutin(Vector3(-4.6, 0.0, 0.0), Vector3(4.0, 0.0, 0.0), true, true, false)
	assert_almost_eq(float(rig.get_telemetry()["desired_fov"]), 33.0, 0.01)
	assert_almost_eq(absf(float(rig.get_telemetry()["desired_roll_deg"])), 7.5, 0.01)
	assert_almost_eq(float(rig.get_telemetry()["letterbox"]), 1.0, 0.01)

	# Sergio Leone CRIT visor snap: 27.5 deg FOV, +/-9.5 deg roll
	watch_signals(rig)
	rig.set_mode_action_cutin(Vector3(-4.6, 0.0, 0.0), Vector3(4.0, 0.0, 0.0), true, true, true)
	assert_almost_eq(float(rig.get_telemetry()["desired_fov"]), 27.5, 0.01)
	assert_almost_eq(absf(float(rig.get_telemetry()["desired_roll_deg"])), 9.5, 0.01)
	assert_signal_emitted(rig, "crit_flash_requested")

	# Dual-Drifter Crossfire cut-in
	rig.set_mode_crossfire_cutin(Vector3(-4.6, 0.0, -2.0), Vector3(-4.6, 0.0, 2.0), Vector3(4.0, 0.0, 0.0))
	assert_eq(rig.current_mode, BattleCameraRig.Mode.CROSSFIRE_CUTIN)

	# Reverse over-target impact + clock hit-stop (Engine.time_scale stays 1.0!)
	rig.set_mode_impact_focus(Vector3(4.0, 0.0, 0.0), Vector3(-4.6, 0.0, 0.0), true, false)
	assert_almost_eq(float(rig.get_telemetry()["desired_roll_deg"]), 6.2, 0.01)
	assert_true(clock.is_hit_stop_active())
	assert_almost_eq(Engine.time_scale, 1.0, 0.0001)
	clock.step(0.2)

	# 5.0s real-time FF7 idle montage cadence stays 5.0s even at 2x speed!
	clock.set_speed_mode(BattlePlaybackClock.SpeedMode.SPEED_2X)
	rig.set_mode_idle_orbit()
	assert_eq(rig.get_idle_montage_index(), 0)
	rig.step_camera(2.6) # At 2x, scaled_delta is 5.2s, but real_delta is 2.6s -> must NOT cut early!
	assert_eq(rig.get_idle_montage_index(), 0, "Idle montage must use 5.0s real-time cadence at 2x speed")
	rig.step_camera(2.5) # Total real-time 5.1s -> advances to angle 1
	assert_eq(rig.get_idle_montage_index(), 1, "Idle montage advances after 5.0s real-time")

	# Bounded targeting nudges: automatic +0.90m Back-Row lift, HIGH +2.15m, clamped +/-24 deg yaw & 0..2.8m elev, reset on COMMIT
	rig.set_mode_target_lock(Vector3(-4.6, 0.0, 0.0), Vector3(6.75, 0.58, 0.0), true, false)
	assert_almost_eq(rig.back_row_focus_lift, 0.90, 0.01)
	rig.set_high_angle_mode(true)
	rig.nudge_targeting_camera(60.0, 9.0)
	assert_almost_eq(rig.target_cam_yaw_deg, 24.0, 0.01, "Yaw clamped at +24 deg")
	assert_almost_eq(rig.target_cam_elev, 2.8, 0.01, "Elevation clamped at +2.8m")
	rig.nudge_targeting_camera(-100.0, -5.0)
	assert_almost_eq(rig.target_cam_yaw_deg, -24.0, 0.01, "Yaw clamped at -24 deg")
	assert_almost_eq(rig.target_cam_elev, 0.0, 0.01, "Elevation clamped at 0.0m")
	rig.reset_targeting_nudge()
	assert_almost_eq(rig.target_cam_yaw_deg, 0.0, 0.01)
	assert_almost_eq(rig.target_cam_elev, 0.0, 0.01)
	assert_false(rig.high_angle_mode)
	assert_almost_eq(rig.back_row_focus_lift, 0.0, 0.01)

	# Grounded elliptical Victory Orbit (91c135c: base_center.y = 0.0)
	rig.set_mode_victory_orbit(Vector3(-4.6, 1.5, 0.0))
	assert_almost_eq(rig.get_victory_base_center().y, 0.0, 0.001, "Victory orbit base_center grounded at y = 0.0")

	# Live mid-beat Reduced Camera Motion switch suppresses letterbox and enters steady wide framing
	clock.set_reduced_camera_motion(true)
	assert_true(rig.reduced_motion)
	assert_almost_eq(float(rig.get_telemetry()["letterbox"]), 0.0, 0.01)
	assert_eq(rig.get_mode_label(), "CAM // REDUCED MOTION WIDE")
