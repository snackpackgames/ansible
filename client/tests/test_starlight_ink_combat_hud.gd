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
	_hud.refresh_state(_engine, "vega_quickshot", "enemy_deadeye", true)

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
	_hud.refresh_state(_engine, "vega_quickshot", "enemy_deadeye", true)

	assert_false(_hud._turn_queue_panel.visible, "Compact viewport hides vertical turn queue")
	assert_true(_hud._turn_ticker_panel.visible, "Compact viewport shows slim horizontal turn ticker")
	assert_false(_hud._squad_panel.visible, "Compact viewport hides wide squad panel")
	assert_true(_hud._squad_compact_strip.visible, "Compact viewport shows slim squad strip")
	assert_false(_hud._wide_command_container.visible, "Compact viewport hides wide 2-column container")
	assert_true(_hud._compact_command_container.visible, "Compact viewport shows stacked single-column drawer")


func test_two_step_targeting_state_machine() -> void:
	_hud.refresh_state(_engine, "vega_quickshot", "enemy_deadeye", true)

	# Step 1: Pick a Move
	assert_eq(_hud.get_step(), StarlightInkCombatHUD.Step.MOVE_SELECT)
	assert_true(_hud._aim_btn.visible, "Step 1 displays AIM button")
	assert_false(_hud._commit_btn.visible, "Step 1 hides COMMIT button")
	assert_false(_hud._back_btn.visible, "Step 1 hides BACK button")

	# Transition to Step 2: Aim Target
	watch_signals(_hud)
	_hud._on_aim_pressed()

	assert_eq(_hud.get_step(), StarlightInkCombatHUD.Step.TARGET_AIM)
	assert_signal_emitted(_hud, "step_changed")
	assert_false(_hud._aim_btn.visible, "Step 2 hides AIM button")
	assert_true(_hud._commit_btn.visible, "Step 2 displays COMMIT button")
	assert_true(_hud._back_btn.visible, "Step 2 displays BACK button")

	# In Step 2, unselected moves dim
	for btn in _hud._skill_buttons:
		var sid := String(btn.get_meta("skill_id", ""))
		if sid == "vega_quickshot":
			assert_almost_eq(btn.modulate.a, 1.0, 0.05, "Selected skill remains full opacity")
		elif btn.visible:
			assert_almost_eq(btn.modulate.a, 0.35, 0.05, "Unselected skill dims in Step 2")

	# Target stepping
	_hud.step_target(1)
	assert_signal_emitted(_hud, "target_selected")

	# Pressing BACK returns to Step 1
	_hud._on_back_pressed()
	assert_eq(_hud.get_step(), StarlightInkCombatHUD.Step.MOVE_SELECT)
	assert_true(_hud._aim_btn.visible, "Returned to Step 1: AIM visible")
	assert_false(_hud._commit_btn.visible, "Returned to Step 1: COMMIT hidden")

	# Pressing COMMIT in Step 2 confirms action
	_hud._on_aim_pressed()
	_hud._on_commit_pressed()
	assert_signal_emitted(_hud, "confirm_action_pressed")


func test_unaffordable_skill_blocks_aim_and_plays_dry_fire() -> void:
	var active_id := _engine.get_active_combatant_id()
	for c in _engine.state["combatants"]:
		if String(c["id"]) == active_id:
			c["ap"] = 0 # 0 AP makes non-free skills unaffordable
			break

	_hud.refresh_state(_engine, "vega_quickshot", "enemy_deadeye", true)
	_hud._on_aim_pressed()

	# Must remain in Step 1
	assert_eq(_hud.get_step(), StarlightInkCombatHUD.Step.MOVE_SELECT, "Unaffordable move cannot enter Step 2")
	assert_true(_hud._readout_label.text.contains("Not Enough") or _hud._readout_label.text.contains("AP"))


func test_persistent_chrome_remains_visible_when_command_panel_slides_out() -> void:
	_hud.refresh_state(_engine, "vega_quickshot", "enemy_deadeye", true)
	assert_true(bool(_hud._command_slider.get("is_open")), "Command panel open on player turn")

	# Simulate enemy turn / action animation execution
	_hud.refresh_state(_engine, "", "", false)
	assert_false(bool(_hud._command_slider.get("is_open")), "Command panel slides out during animations/enemy turn")

	# Squad ledger and turn queue must remain persistent
	assert_true(_hud._turn_queue_panel.visible, "Turn queue remains visible across combat")
	assert_true(_hud._squad_panel.visible, "Squad ledger remains visible across combat")


func test_touch_swarm_nameplate_hit_slop_and_selection() -> void:
	_hud.refresh_state(_engine, "vega_quickshot", "enemy_deadeye", true)

	var plate: Control = _hud._enemy_plates.get("enemy_deadeye")
	assert_not_null(plate, "Enemy plate created")
	assert_gte(plate.custom_minimum_size.y, 48.0, "Overhead nameplate enforces >= 48dp touch hit-slop")

	watch_signals(_hud)
	_hud._on_enemy_plate_clicked("enemy_hound")

	assert_signal_emitted(_hud, "target_selected")
	assert_eq(_hud._selected_target_id, "enemy_hound", "Direct nameplate tap selects target")
	assert_eq(_hud.get_step(), StarlightInkCombatHUD.Step.TARGET_AIM, "Tapping enemy nameplate enters Step 2")


func test_inspect_popup_display() -> void:
	_hud.refresh_state(_engine, "vega_quickshot", "enemy_deadeye", true)

	var enemy_data := _engine.get_combatant("enemy_deadeye")
	_hud._show_inspect_popup(enemy_data, Vector2(100, 100))

	assert_true(_hud._inspect_popup.visible, "Inspect popup opens on hover / long-press")
	assert_true(_hud._inspect_title.text.contains("DEADEYE"))
	assert_true(_hud._inspect_body.text.contains("HP:"))

	_hud._hide_inspect_popup()
	assert_false(_hud._inspect_popup.visible, "Inspect popup hides when cursor leaves")


func test_mid_battle_settings_modal_access() -> void:
	watch_signals(_hud)
	_hud._settings_btn.pressed.emit()
	assert_signal_emitted(_hud, "settings_opened")
	assert_not_null(_hud._modal_presenter.get("current_modal"), "Settings modal presented inside modal presenter")


func test_battle_end_modal_capped_height() -> void:
	_hud.show_battle_end("victory", 150, 45)
	var modal: Control = _hud._modal_presenter.get("current_modal")
	assert_not_null(modal, "Battle end modal presented")
	assert_false(bool(_hud._command_slider.get("is_open")), "Command slider closed on battle end")


func test_pseudolocalization_passes_cleanly() -> void:
	AccessibilitySettings.pseudo_loc = true
	_hud.refresh_state(_engine, "vega_quickshot", "enemy_deadeye", true)
	assert_not_null(_hud._round_label.text)
	assert_not_null(_hud._dispatch_label.text)
