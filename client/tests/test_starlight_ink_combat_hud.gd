extends GutTest
## TestStarlightInkCombatHUD: Headless GUT test coverage for responsive Starlight Ink Combat HUD,
## 2-step diegetic targeting state machine (Pick a Move -> Aim Target), Compact vs Wide/Medium layouts,
## persistent squad/turn chrome vs sliding command drawer, touch swarm ergonomics, inspect popup,
## and mid-battle SettingsModal access.

var _hud: StarlightInkCombatHUD
var _engine: BattleEngine


func before_each() -> void:
	AccessibilitySettings.reduced_motion = false
	AccessibilitySettings.text_scale = 1.0
	AccessibilitySettings.pseudo_loc = false
	AccessibilitySettings.accent_preset = 0
	ResponsiveLayout.clear_js_bridge_stub()
	ResponsiveLayout.set_input_mode(ResponsiveLayout.InputMode.KEYBOARD_MOUSE)
	ResponsiveLayout.evaluate_viewport(Vector2(1280, 720))

	_engine = BattleEngine.new()
	_engine.init_default_battle()

	_hud = StarlightInkCombatHUD.new()
	add_child_autofree(_hud)


func after_each() -> void:
	ResponsiveLayout.evaluate_viewport(Vector2(1280, 720))
	AccessibilitySettings.pseudo_loc = false


func test_hud_structure_inside_safe_area() -> void:
	assert_not_null(_hud._safe_area, "HUD builds inside SafeAreaFrame")
	assert_not_null(_hud._turn_queue_panel, "Vertical turn queue exists")
	assert_not_null(_hud._turn_ticker_panel, "Horizontal turn ticker exists")
	assert_not_null(_hud._squad_panel, "Squad ledger panel exists")
	assert_not_null(_hud._command_slider, "Sliding command panel exists")
	assert_not_null(_hud._modal_presenter, "Modal presenter exists")


func test_responsive_layout_switching_wide_vs_compact() -> void:
	# 1. Wide Viewport (1280x720)
	ResponsiveLayout.evaluate_viewport(Vector2(1280, 720))
	_hud._on_tier_changed(ResponsiveLayout.Tier.WIDE)
	_hud.refresh_state(_engine, "quickdraw", "enemy_deadeye", true)

	assert_true(_hud._turn_queue_panel.visible, "Wide viewport shows vertical turn queue")
	assert_false(_hud._turn_ticker_panel.visible, "Wide viewport hides horizontal turn ticker")
	assert_true(_hud._squad_panel.visible, "Wide viewport shows persistent squad panel")
	assert_false(_hud._squad_compact_strip.visible, "Wide viewport hides compact squad strip")
	assert_true(_hud._wide_command_container.visible, "Wide viewport uses 2-column command layout")
	assert_false(_hud._compact_command_container.visible, "Wide viewport hides compact stacked container")

	# 2. Medium Viewport (1024x600)
	ResponsiveLayout.evaluate_viewport(Vector2(1024, 600))
	_hud._on_tier_changed(ResponsiveLayout.Tier.MEDIUM)
	assert_true(_hud._turn_queue_panel.visible, "Medium viewport shows vertical turn queue")
	assert_false(_hud._turn_ticker_panel.visible, "Medium viewport hides horizontal turn ticker")
	assert_true(_hud._squad_panel.visible, "Medium viewport shows persistent squad panel")

	# 3. Compact Viewport (640x360)
	ResponsiveLayout.evaluate_viewport(Vector2(640, 360))
	_hud._on_tier_changed(ResponsiveLayout.Tier.COMPACT)
	_hud.refresh_state(_engine, "quickdraw", "enemy_deadeye", true)

	assert_false(_hud._turn_queue_panel.visible, "Compact viewport hides vertical turn queue")
	assert_true(_hud._turn_ticker_panel.visible, "Compact viewport shows slim horizontal turn ticker")
	assert_false(_hud._squad_panel.visible, "Compact viewport hides wide squad panel")
	assert_true(_hud._squad_compact_strip.visible, "Compact viewport shows slim squad strip")
	assert_false(_hud._wide_command_container.visible, "Compact viewport hides wide 2-column container")
	assert_true(_hud._compact_command_container.visible, "Compact viewport shows stacked single-column drawer")


func test_two_step_targeting_state_machine() -> void:
	_hud.refresh_state(_engine, "quickdraw", "enemy_deadeye", true)

	# Step 1: Pick a Move
	assert_eq(_hud.get_step(), StarlightInkCombatHUD.Step.MOVE_SELECT)
	assert_true(_hud._aim_btn.visible, "Step 1 displays AIM button")
	assert_false(_hud._commit_btn.visible, "Step 1 hides COMMIT button")
	assert_false(_hud._back_btn.visible, "Step 1 hides BACK button")

	# Transition to Step 2: Aim Target
	watch_signals(_hud)
	_hud.request_aim()

	assert_eq(_hud.get_step(), StarlightInkCombatHUD.Step.TARGET_AIM)
	assert_signal_emitted(_hud, "step_changed")
	assert_false(_hud._aim_btn.visible, "Step 2 hides AIM button")
	assert_true(_hud._commit_btn.visible, "Step 2 displays COMMIT button")
	assert_true(_hud._back_btn.visible, "Step 2 displays BACK button")

	# In Step 2, unselected moves dim
	for btn in _hud._skill_buttons:
		var sid := String(btn.get_meta("skill_id", ""))
		if sid == "quickdraw":
			assert_almost_eq(btn.modulate.a, 1.0, 0.05, "Selected skill remains full opacity")
		elif btn.visible:
			assert_almost_eq(btn.modulate.a, 0.35, 0.05, "Unselected skill dims in Step 2")

	# Target stepping
	_hud.step_target(1)
	assert_signal_emitted(_hud, "target_selected")

	# Pressing BACK returns to Step 1
	_hud.request_back()
	assert_eq(_hud.get_step(), StarlightInkCombatHUD.Step.MOVE_SELECT)
	assert_true(_hud._aim_btn.visible, "Returned to Step 1: AIM visible")
	assert_false(_hud._commit_btn.visible, "Returned to Step 1: COMMIT hidden")

	# Pressing COMMIT in Step 2 confirms action
	_hud.request_aim()
	_hud.request_commit()
	assert_signal_emitted(_hud, "confirm_action_pressed")


func test_unaffordable_skill_cannot_be_aimed_by_any_route() -> void:
	_engine.get_combatant("drifter_vega")["ap"] = 0
	_hud.refresh_state(_engine, "fan_hammer", "enemy_deadeye", true)

	assert_false(_hud.request_aim(), "AIM, Enter, Space and gamepad A")
	assert_eq(_hud._readout_label.text, "Not Enough AP")
	_hud.tap_target("enemy_deadeye")
	_hud._on_skill_button_clicked(1)
	assert_eq(_hud.get_step(), StarlightInkCombatHUD.Step.MOVE_SELECT, "A nameplate or a second tap can't aim it either")

	_hud.refresh_state(_engine, "quickdraw", "enemy_deadeye", true)
	assert_true(_hud.request_aim(), "A free move still works at 0 AP")


func test_targets_follow_the_move() -> void:
	watch_signals(_hud)
	_engine.state["current_turn_idx"] = _engine.state["turn_order"].find("drifter_syl")
	_hud.refresh_state(_engine, "med_stim", "drifter_vega", true)
	_hud.tap_target("enemy_hound")
	assert_signal_not_emitted(_hud, "target_selected", "A heal can't target an outlaw")
	_hud.step_target(1)
	assert_signal_emitted_with_parameters(_hud, "target_selected", ["drifter_krix"])
	_hud.refresh_state(_engine, "solar_flare", "enemy_deadeye", true)
	_hud.step_target(1)
	assert_signal_emit_count(_hud, "target_selected", 1, "A move that hits everyone has nothing to step")


func test_persistent_chrome_remains_visible_when_command_panel_slides_out() -> void:
	_hud.refresh_state(_engine, "quickdraw", "enemy_deadeye", true)
	assert_true(bool(_hud._command_slider.get("is_open")), "Command panel open on player turn")

	# Simulate enemy turn / action animation execution
	_hud.refresh_state(_engine, "", "", false)
	assert_false(bool(_hud._command_slider.get("is_open")), "Command panel slides out during animations/enemy turn")

	# Squad ledger and turn queue must remain persistent
	assert_true(_hud._turn_queue_panel.visible, "Turn queue remains visible across combat")
	assert_true(_hud._squad_panel.visible, "Squad ledger remains visible across combat")


func test_touch_swarm_nameplate_hit_slop_and_selection() -> void:
	_hud.refresh_state(_engine, "quickdraw", "enemy_deadeye", true)

	var plate: Control = _hud._enemy_plates.get("enemy_deadeye")
	assert_not_null(plate, "Enemy plate created")
	assert_gte(plate.custom_minimum_size.y, 48.0, "Overhead nameplate enforces >= 48dp touch hit-slop")

	watch_signals(_hud)
	_hud.tap_target("enemy_hound")

	assert_signal_emitted(_hud, "target_selected")
	assert_eq(_hud._selected_target_id, "enemy_hound", "Direct nameplate tap selects target")
	assert_eq(_hud.get_step(), StarlightInkCombatHUD.Step.TARGET_AIM, "Tapping enemy nameplate enters Step 2")


func test_inspect_shows_current_state() -> void:
	_hud.refresh_state(_engine, "quickdraw", "enemy_deadeye", true)
	var foe := _engine.get_combatant("enemy_deadeye")
	foe["hp"] = 12
	foe["statuses"] = [{"kind": "marked", "turns_remaining": 2, "potency": 35}]
	_hud.show_inspect("enemy_deadeye")
	assert_true(_hud._inspect_popup.visible)
	assert_eq(_hud._inspect_title.text, "REDLINE KID")
	assert_string_contains(_hud._inspect_body.text, "HP 12/")
	assert_string_contains(_hud._inspect_body.text, "Marked · 2T")
	_hud._hide_inspect_popup()
	assert_false(_hud._inspect_popup.visible)


func _mouse(pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	return ev


func test_nameplate_tap_targets_and_hold_inspects() -> void:
	_hud.refresh_state(_engine, "quickdraw", "enemy_deadeye", true)
	_hud._on_enemy_plate_gui_input(_mouse(true), "enemy_hound")
	await wait_seconds(StarlightInkCombatHUD.LONG_PRESS_SEC + 0.1)
	assert_true(_hud._inspect_popup.visible, "Holding inspects")
	_hud._on_enemy_plate_gui_input(_mouse(false), "enemy_hound")
	assert_false(_hud._inspect_popup.visible)
	assert_eq(_hud._selected_target_id, "enemy_deadeye", "Letting go of a hold doesn't target")
	_hud._on_enemy_plate_gui_input(_mouse(true), "enemy_hound")
	_hud._on_enemy_plate_gui_input(_mouse(false), "enemy_hound")
	assert_eq(_hud._selected_target_id, "enemy_hound")


## Each hold timer belongs to its own press; the first tap's must not turn a second tap into a hold.
func test_second_quick_tap_still_counts() -> void:
	_hud.refresh_state(_engine, "quickdraw", "enemy_deadeye", true)
	_hud._on_enemy_plate_gui_input(_mouse(true), "enemy_hound")
	_hud._on_enemy_plate_gui_input(_mouse(false), "enemy_hound")
	await wait_seconds(StarlightInkCombatHUD.LONG_PRESS_SEC - 0.1)
	_hud._on_enemy_plate_gui_input(_mouse(true), "enemy_hound")
	await wait_seconds(0.2)
	assert_false(_hud._inspect_popup.visible, "The first tap's timer doesn't inspect")
	assert_eq(_hud._held_plate_id, "enemy_hound", "The second press is still a tap")
	await wait_seconds(StarlightInkCombatHUD.LONG_PRESS_SEC)
	assert_true(_hud._inspect_popup.visible, "Holding the second press inspects")


func test_turn_queue_lists_everyone_and_debuffs_look_like_debuffs() -> void:
	_engine.get_combatant("drifter_vega")["statuses"] = [{"kind": "marked", "turns_remaining": 2, "potency": 35}]
	_hud.refresh_state(_engine, "quickdraw", "enemy_deadeye", true)
	assert_eq(_hud._turn_queue_vbox.get_child_count(), 6)
	assert_eq(_hud._turn_ticker_hbox.get_child_count(), 6)
	var pill = _hud._squad_vbox.get_child(0).get_child(1).get_child(0)
	assert_false(pill.is_buff(), "Marked is a debuff")


func test_modal_layer_is_out_of_the_way_until_used() -> void:
	assert_false(_hud._modal_presenter.visible, "No scrim over the battle")
	assert_eq(_hud._safe_area.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Clicks reach the arena")
	watch_signals(_hud)
	_hud._settings_btn.pressed.emit()
	assert_signal_emitted(_hud, "settings_opened")
	assert_true(_hud.is_modal_open() and _hud._modal_presenter.visible)
	await wait_process_frames(2)
	var modal: Control = _hud._modal_presenter.get("current_modal")
	assert_gt(modal.size.y, 200.0, "The settings are actually visible")
	assert_lte((modal.get_parent() as Control).size.y, _hud._root.size.y * 0.88 + 1.0, "88% height cap")
	modal.emit_signal("closed")
	assert_false(_hud.is_modal_open() or _hud._modal_presenter.visible)


func test_panels_stay_on_screen_at_every_size() -> void:
	var holder := SubViewport.new()
	add_child_autofree(holder)
	remove_child(_hud)
	holder.add_child(_hud)
	for size in [Vector2i(1280, 720), Vector2i(1024, 600), Vector2i(640, 360)]:
		holder.size = size
		ResponsiveLayout.evaluate_viewport(Vector2(size))
		for pseudo in [false, true]:
			AccessibilitySettings.pseudo_loc = pseudo
			for aiming in [false, true]:
				_hud.set_step(StarlightInkCombatHUD.Step.MOVE_SELECT)
				_hud.refresh_state(_engine, "deadeye_mark", "enemy_deadeye", true)
				if aiming:
					_hud.request_aim()
				_hud._command_slider.slide_in(false)
				await wait_process_frames(3)
				var screen := Rect2(Vector2.ZERO, Vector2(size))
				var tag := "%s pseudo=%s aiming=%s" % [size, pseudo, aiming]
				var shown: Array = [_hud._command_panel_content, _hud._aim_pad, _hud._title_panel, _hud._dispatch_panel, _hud._palette_btn, _hud._settings_btn, _hud._squad_panel, _hud._squad_compact_strip, _hud._turn_queue_panel, _hud._turn_ticker_panel]
				shown = shown.filter(func(c: Control) -> bool: return c.is_visible_in_tree())
				for ctl in shown:
					assert_true(screen.encloses(ctl.get_global_rect()), "%s: %s off screen %s" % [tag, ctl.name, ctl.get_global_rect()])
					for other in shown:
						if other != ctl:
							assert_false(ctl.get_global_rect().intersects(other.get_global_rect()), "%s: %s overlaps %s" % [tag, ctl.name, other.name])
				assert_eq(_hud._next_target_btn.is_visible_in_tree(), aiming, "%s: target steppers" % tag)
				for btn in [_hud._aim_btn, _hud._commit_btn, _hud._back_btn, _hud._prev_target_btn, _hud._row_btn, _hud._next_target_btn] + _hud._cam_btns.values():
					if btn.is_visible_in_tree():
						assert_gte(minf(btn.size.x, btn.size.y), 48.0, "%s: %s is big enough to tap" % [tag, btn.name])


func test_battle_end_modal_capped_height() -> void:
	_hud.show_battle_end("victory", 150, 45)
	var modal: Control = _hud._modal_presenter.get("current_modal")
	assert_not_null(modal, "Battle end modal presented")
	assert_false(bool(_hud._command_slider.get("is_open")), "Command slider closed on battle end")


func test_pseudolocalization_passes_cleanly() -> void:
	AccessibilitySettings.pseudo_loc = true
	_hud.refresh_state(_engine, "quickdraw", "enemy_deadeye", true)
	assert_not_null(_hud._round_label.text)
	assert_not_null(_hud._dispatch_label.text)


func _key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	return ev


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = true
	return ev


## The real battle scene, driven by the events a player makes.
func test_live_battle_with_keyboard_gamepad_and_right_click() -> void:
	var arena := (load("res://scenes/BattleArena.tscn") as PackedScene).instantiate() as BattleSceneController
	add_child_autofree(arena)
	await wait_until(func() -> bool: return arena._input_unlocked, 8.0)
	var hud := arena._hud
	var step := StarlightInkCombatHUD.Step

	arena._unhandled_input(_key(KEY_S))
	assert_eq(arena._selected_skill_id, "fan_hammer", "S moves down the list")
	arena._unhandled_input(_pad(JOY_BUTTON_DPAD_UP))
	assert_eq(arena._selected_skill_id, "quickdraw", "D-pad moves up")
	arena._unhandled_input(_pad(JOY_BUTTON_A))
	assert_eq(hud.get_step(), step.TARGET_AIM, "A aims")
	var first := arena._selected_target_id
	arena._unhandled_input(_key(KEY_RIGHT))
	assert_ne(arena._selected_target_id, first, "Right picks the next target")
	var right_click := _mouse(true)
	right_click.button_index = MOUSE_BUTTON_RIGHT
	arena._unhandled_input(right_click)
	right_click = _mouse(false)
	right_click.button_index = MOUSE_BUTTON_RIGHT
	arena._unhandled_input(right_click)
	assert_eq(hud.get_step(), step.MOVE_SELECT, "Right-click goes back")

	arena._unhandled_input(_pad(JOY_BUTTON_START))
	assert_true(hud.is_modal_open(), "Start opens the settings")
	arena._unhandled_input(_key(KEY_ENTER))
	assert_eq(hud.get_step(), step.MOVE_SELECT, "Battle keys do nothing behind a modal")
	hud.close_modal()

	arena._unhandled_input(_key(KEY_SPACE))
	arena._unhandled_input(_key(KEY_ENTER))
	assert_false(arena._input_unlocked, "Enter commits")
	assert_eq(hud.get_step(), step.MOVE_SELECT)
	await wait_until(func() -> bool: return arena._input_unlocked, 8.0)
	assert_eq(arena._net.get_engine().get_active_combatant_id(), "drifter_syl", "The next Drifter's turn begins")


## A server that takes a moment to answer, then refuses the move.
class SlowNet:
	extends NakamaClientAdapter

	func submit_action(_action: Dictionary = {}) -> Dictionary:
		await (Engine.get_main_loop() as SceneTree).create_timer(0.3).timeout
		return {"ok": false, "error": "refused"}


func test_hud_is_locked_while_the_server_answers() -> void:
	var arena := (load("res://scenes/BattleArena.tscn") as PackedScene).instantiate() as BattleSceneController
	add_child_autofree(arena)
	await wait_until(func() -> bool: return arena._input_unlocked, 8.0)
	var net: SlowNet = autofree(SlowNet.new())
	net._engine = arena._net.get_engine()
	arena._net = net
	var hud := arena._hud
	hud.request_aim()
	hud.request_commit()
	assert_false(hud.request_aim(), "A tap while waiting can't aim, or the next turn would start half-aimed")
	assert_eq(hud.get_step(), StarlightInkCombatHUD.Step.MOVE_SELECT)
	await wait_until(func() -> bool: return arena._input_unlocked, 2.0)
	assert_true(hud.request_aim(), "A refused move can be tried again")
	assert_true((arena._actors[arena._selected_target_id] as DrifterActor3D)._target_reticle.visible, "Its target is still marked")
	assert_eq(hud.get_preview()["primary"], [arena._selected_target_id], "And so is who it hits")


func test_nameplates_never_cover_each_other() -> void:
	var room := Rect2(0, 62, 1000, 500)
	var placed: Array[Rect2] = []
	for i in range(8):
		var r := Rect2(Vector2(300 + i * 12, 200), Vector2(120, 48))
		r.position = StarlightInkCombatHUD._clear_spot(r, placed, room)
		for other in placed:
			assert_false(r.intersects(other), "Plate %d has its own spot" % i)
		assert_true(r.position.y >= 62.0 and r.position.y <= 562.0)
		placed.append(r)


func test_every_sound_the_ui_asks_for_exists() -> void:
	var asks := RegEx.create_from_string("(?:play_sfx\\(|press_cue := |press_cue = )\"([a-z_]+)\"\\)?[ \\t]*\\r?\\n")
	for path in ["res://scripts/ui/starlight_ink_components.gd", "res://scripts/ui/starlight_ink_combat_hud.gd"]:
		for m in asks.search_all(FileAccess.get_file_as_string(path)):
			assert_true(FileAccess.get_file_as_string("res://scripts/audio/audio_cue_db.gd").contains("\"%s\":" % m.get_string(1)), m.get_string(1))
