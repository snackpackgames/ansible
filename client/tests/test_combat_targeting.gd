extends GutTest
## Targeting on a 4v8 formation: who each kind of move hits, enemy warnings, and the live battle scene
## driven by taps, drags and keys.

const Step := StarlightInkCombatHUD.Step


func before_each() -> void:
	AccessibilitySettings.reduced_motion = false
	AccessibilitySettings.pseudo_loc = false
	ResponsiveLayout.evaluate_viewport(Vector2(1280, 720))


func after_all() -> void:
	ResponsiveLayout.evaluate_viewport(Vector2(1280, 720))


func _foe(id: String, row: String, slot: int) -> Dictionary:
	return {"id": id, "name": "Outlaw " + id, "species": "cyborg", "faction": "enemy", "row": row, "slot_index": slot, "hp": 60, "max_hp": 60, "shield": 0, "alive": true, "statuses": []}


func _foes() -> Array:
	var out := []
	for i in range(8):
		out.append(_foe("e%d" % i, "front" if i < 4 else "back", i))
	return out


func _hits(mode: String, target: String, foes: Array = _foes()) -> Dictionary:
	return CombatTargeting.compute_preview({"target_mode": mode}, target, foes)


func _winds_up(foe: Dictionary, locked: Array, interruptible: bool = true) -> void:
	foe["pending_intent"] = {"active": true, "skill_name": "Volley", "locked_target_ids": locked, "interruptible": interruptible}


func test_who_each_kind_of_move_hits() -> void:
	assert_eq(_hits("single_enemy", "e1")["primary"], ["e1"])
	assert_eq(_hits("splash", "e1")["secondary"], ["e0", "e2"], "Both neighbours")
	assert_eq(_hits("splash", "e3")["secondary"], ["e2"], "Splash doesn't jump to the back row")
	assert_eq(_hits("row", "e5")["primary"], ["e4", "e5", "e6", "e7"], "The row of the target")
	assert_eq(_hits("all_enemies", "e0")["primary"].size(), 8)
	assert_eq(_hits("ricochet", "e0")["bounce_odds"], 13)
	assert_eq(_hits("single_downed_ally", "drifter_syl")["primary"], ["drifter_syl"])
	var foes := _foes()
	foes[2]["alive"] = false
	assert_eq(_hits("splash", "e1", foes)["secondary"], ["e0", "e3"], "The dead leave the line")


func test_break_needs_an_interrupt_on_an_open_target() -> void:
	var foe := _foe("e0", "front", 0)
	var preview := _hits("single_enemy", "e0")
	var interrupt := {"is_interrupt": true}
	assert_eq(CombatTargeting.intent_state(foe, interrupt, preview), "")
	_winds_up(foe, ["drifter_vega"])
	assert_eq(CombatTargeting.intent_state(foe, interrupt, preview), "breakable")
	assert_eq(CombatTargeting.intent_state(foe, {}, preview), "winding_up", "Not an interrupt move")
	assert_eq(CombatTargeting.intent_state(foe, interrupt, _hits("single_enemy", "e1")), "winding_up", "Aimed elsewhere")
	foe["statuses"] = [{"kind": "steady", "turns_remaining": 2}]
	assert_eq(CombatTargeting.intent_state(foe, interrupt, preview), "winding_up", "Steady can't be broken")
	foe["statuses"] = []
	foe["pending_intent"]["interruptible"] = false
	assert_eq(CombatTargeting.intent_state(foe, interrupt, preview), "unstoppable")


func test_threats_prefer_being_singled_out() -> void:
	var foes := _foes()
	_winds_up(foes[0], ["a"])
	_winds_up(foes[1], ["a", "b"])
	assert_eq(CombatTargeting.squad_threats(foes), {"a": "single", "b": "all"})
	foes[0]["alive"] = false
	assert_eq(CombatTargeting.squad_threats(foes), {"a": "all", "b": "all"})


func test_pointer_tells_taps_from_drags() -> void:
	var pointer := ArenaPointer.new()
	watch_signals(pointer)
	pointer.handle(_press(Vector2(100, 100), true))
	pointer.handle(_move(Vector2(110, 100)))
	pointer.handle(_press(Vector2(110, 100), false))
	assert_signal_emit_count(pointer, "tapped", 1, "10 px is still a tap")
	pointer.handle(_press(Vector2(100, 100), true))
	pointer.handle(_move(Vector2(130, 100)))
	pointer.handle(_press(Vector2(130, 100), false))
	assert_signal_emit_count(pointer, "tapped", 1, "30 px is a drag")
	assert_signal_emitted_with_parameters(pointer, "dragged", [Vector2(30, 0)])
	pointer.handle(_press(Vector2(100, 100), true))
	pointer.cancel()
	pointer.handle(_press(Vector2(100, 100), false))
	assert_signal_emit_count(pointer, "tapped", 1, "A cancelled press does nothing")


func _press(at: Vector2, pressed: bool, button: int = MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.position = at
	ev.pressed = pressed
	return ev


func _move(at: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	return ev


# ---------- the live scene ----------

const MODES := ["single_enemy", "splash", "row", "all_enemies"]


## A real battle, restaged as 3 Drifters against 8, with one move of each kind.
func _arena(modes: Array = MODES) -> BattleSceneController:
	var arena := (load("res://scenes/BattleArena.tscn") as PackedScene).instantiate() as BattleSceneController
	add_child_autofree(arena)
	await wait_until(func() -> bool: return arena._input_unlocked, 8.0)
	var engine := arena._net.get_engine()
	var players := engine.get_living_by_faction("player")
	var hound := engine.get_combatant("enemy_hound")
	var all: Array = []
	all.append_array(players)
	for f in _foes():
		f.erase("row")  # the engine doesn't know rows; the formation decides them
		all.append(hound.merged(f, true))
	engine.state["combatants"] = all
	var shot: Dictionary = engine.get_combatant("drifter_vega")["skills"][0]
	var moves := []
	for mode in modes:
		moves.append(shot.merged({"id": mode, "name": mode, "target_mode": mode, "is_interrupt": true}, true))
	engine.get_combatant("drifter_vega")["skills"] = moves
	arena.stage_formation(players, all.slice(players.size()))
	arena._begin_current_turn()
	await wait_seconds(0.6)
	return arena


func _tap(arena: BattleSceneController, cid: String) -> void:
	var at := arena._cam_rig.camera.unproject_position(arena._actors[cid].global_position + Vector3(0.0, 1.1, 0.0))
	arena._unhandled_input(_press(at, true))
	arena._unhandled_input(_press(at, false))


func test_tap_an_enemy_twice_to_fire() -> void:
	var arena := await _arena()
	var hud := arena._hud
	watch_signals(hud)
	_tap(arena, "e3")
	assert_eq(arena._selected_target_id, "e3")
	assert_eq(hud.get_step(), Step.TARGET_AIM, "The first tap aims")
	assert_signal_not_emitted(hud, "confirm_action_pressed")
	await wait_seconds(0.8)
	_tap(arena, "e1")
	assert_eq(arena._selected_target_id, "e1", "Another enemy moves the aim")
	assert_signal_not_emitted(hud, "confirm_action_pressed")
	await wait_seconds(0.8)
	_tap(arena, "e1")
	assert_signal_emitted(hud, "confirm_action_pressed", "The second tap fires")


func test_drag_turns_the_camera_and_c_resets_it() -> void:
	var arena := await _arena()
	arena._hud.request_aim()
	var target := arena._selected_target_id
	arena._unhandled_input(_press(Vector2(600, 300), true))
	arena._unhandled_input(_move(Vector2(660, 300)))
	arena._unhandled_input(_press(Vector2(660, 300), false))
	assert_almost_eq(arena._cam_rig.target_cam_yaw_deg, -8.4, 0.01)
	assert_eq(arena._selected_target_id, target, "A drag never changes the target")
	arena._hud._cam_btns["cam_high"].pressed.emit()
	assert_true(arena._cam_rig.high_angle_mode and arena._hud._cam_btns["cam_high"].is_active)
	arena._unhandled_input(_key(KEY_C))
	assert_eq(arena._cam_rig.target_cam_yaw_deg, 0.0)
	assert_false(arena._hud._cam_btns["cam_high"].is_active)


func _key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	return ev


func test_rows_steppers_and_plates_follow_the_move() -> void:
	var arena := await _arena()
	var hud := arena._hud
	hud.request_aim()
	assert_eq(_full_plates(hud), ["e0"], "Single: only the target keeps its nameplate")
	hud._next_target_btn.pressed.emit()
	assert_eq(arena._selected_target_id, "e1")
	hud._row_btn.pressed.emit()
	assert_eq(arena._selected_target_id, "e5", "Same place in the back row")
	arena._unhandled_input(_key(KEY_UP))
	assert_eq(arena._selected_target_id, "e1", "Up and down switch rows too")

	hud.request_back()
	hud.select_skill_index(1)
	hud.request_aim()
	assert_eq(_full_plates(hud), ["e0", "e1", "e2"], "Splash: the target and its neighbours")
	assert_string_contains(hud._aim_readout.text, "splash hits 2 beside")

	hud.request_back()
	hud.select_skill_index(2)
	hud.request_aim()
	assert_eq(_full_plates(hud), [], "Row: all small")
	await wait_process_frames(2)
	assert_true(hud._row_pills["front"].visible and hud._row_pills["back"].visible)
	hud._row_pills["back"].pressed.emit()
	assert_eq(hud.get_preview()["primary"], ["e4", "e5", "e6", "e7"])
	hud.request_back()
	await wait_process_frames(2)
	assert_false(hud._row_pills["front"].visible)


func _full_plates(hud: StarlightInkCombatHUD) -> Array:
	return hud._enemy_plates.keys().filter(func(id: String) -> bool: return hud._enemy_plates[id].get_meta("alive") and hud._enemy_plates[id].get_meta("full") and id.length() == 2)


func test_warnings_show_on_the_enemy_and_the_squad() -> void:
	var arena := await _arena()
	var foes := arena._net.get_engine().get_living_by_faction("enemy")
	_winds_up(foes[0], ["drifter_vega"])
	_winds_up(foes[6], ["drifter_vega", "drifter_krix"], false)
	arena._refresh_targeting()
	arena._hud.request_aim()
	var text := func(id: String) -> String: return arena._hud._enemy_plates[id].find_child("PlateIntent", true, false).text
	assert_eq(text.call("e0"), "⚡ Break: Volley")
	assert_eq(text.call("e6"), "⚠ Unstoppable: Volley")
	assert_string_contains(arena._hud._aim_readout.text, "⚡ 1 breakable")
	var threats := arena._hud._squad_vbox.find_children("ThreatPill*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	assert_eq(threats, ["⚠ Targeted", "⚠ Area attack"])
	assert_eq(arena._target_preview._intent_root.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D).size(), 2, "Two rings, both under enemies")


func test_downed_drifter_can_be_targeted_for_a_revive() -> void:
	var arena := await _arena(["single_downed_ally"])
	assert_eq(arena._selected_target_id, "", "Nobody is down")
	var syl := arena._net.get_engine().get_combatant("drifter_syl")
	syl["alive"] = false
	syl["hp"] = 0
	arena._begin_current_turn()
	assert_eq(arena._selected_target_id, "drifter_syl")
	arena._hud.tap_target("e0")
	assert_eq(arena._hud.get_step(), Step.MOVE_SELECT, "Enemies aren't valid for a revive")


func test_every_preview_draws_and_clears() -> void:
	var arena := await _arena(["splash", "row", "all_enemies", "ricochet"])
	var root := arena._target_preview._preview_root
	for i in range(4):
		arena._hud.select_skill_index(i)
		assert_gt(root.get_child_count(), 3, arena._selected_skill_id)
		for mesh in root.find_children("*", "MeshInstance3D", true, false):
			assert_eq(mesh.material_override.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED)
	arena._hud.request_aim()
	arena._hud.request_commit()
	assert_eq(root.get_child_count(), 0, "Gone once the move is made")
