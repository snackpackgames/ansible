extends GutTest
## TestStarlightInkComponents: headless GUT coverage for the Starlight Ink kit: shader-backed
## panels and CTA buttons, the tactile press cadence, sliding panels, the Command List, the
## Revolver Cylinder AP gauge, the Sheriff-Star, status pills and the Holo-Shield bar, plus
## live response to AccessibilitySettings (accent presets, Reduced Motion, opaque panels).


func before_each() -> void:
	_reset_settings()


func after_each() -> void:
	_reset_settings()


func _reset_settings() -> void:
	AccessibilitySettings.reduced_motion = false
	AccessibilitySettings.opaque_high_contrast_panels = false
	AccessibilitySettings.accent_preset = 0
	AccessibilitySettings.pseudo_loc = false
	AccessibilitySettings.text_scale = 1.0


# ---------- Panel ----------

func test_panel_uses_ink_shader_and_tracks_settings() -> void:
	var panel := StarlightInkComponents.StarlightInkPanel.new()
	panel.size = Vector2(320, 160)
	add_child_autofree(panel)
	var mat := panel.material as ShaderMaterial
	assert_not_null(mat, "Panel draws through a ShaderMaterial")
	assert_eq(mat.shader, StarlightInkComponents.PANEL_SHADER)
	assert_false(mat.get_shader_parameter("opaque_mode"))
	assert_eq(mat.get_shader_parameter("motion_scale"), 1.0)

	AccessibilitySettings.opaque_high_contrast_panels = true
	assert_true(mat.get_shader_parameter("opaque_mode"), "Opaque High-Contrast Panels switches the shader live")
	assert_eq(mat.get_shader_parameter("motion_scale"), 0.0, "Grain stops in opaque mode")
	AccessibilitySettings.opaque_high_contrast_panels = false

	AccessibilitySettings.reduced_motion = true
	assert_eq(mat.get_shader_parameter("motion_scale"), 0.0, "Reduced Motion freezes shader motion")

	for idx in range(AccessibilitySettings.ACCENT_PRESETS.size()):
		AccessibilitySettings.accent_preset = idx
		assert_eq(mat.get_shader_parameter("accent_color"), AccessibilitySettings.ACCENT_PRESETS[idx]["primary"], "Hairline follows accent preset %d" % idx)


func test_panel_opaque_override_beats_setting() -> void:
	var panel := StarlightInkComponents.StarlightInkPanel.new()
	panel.opaque_override = true
	add_child_autofree(panel)
	panel.apply_settings()
	assert_true((panel.material as ShaderMaterial).get_shader_parameter("opaque_mode"))


func test_panel_size_reaches_shader() -> void:
	var panel := StarlightInkComponents.StarlightInkPanel.new()
	add_child_autofree(panel)
	panel.size = Vector2(400, 120)
	await wait_process_frames(1)
	assert_eq((panel.material as ShaderMaterial).get_shader_parameter("panel_size"), Vector2(400, 120))


# ---------- Button ----------

func test_button_touch_target_focus_and_shader() -> void:
	var btn := StarlightInkComponents.StarlightInkButton.new()
	btn.text = "AIM"
	add_child_autofree(btn)
	assert_gte(btn.custom_minimum_size.x, 48.0, "Tactile CTA width >= 48dp")
	assert_gte(btn.custom_minimum_size.y, 48.0, "Tactile CTA height >= 48dp")
	assert_eq(btn.focus_mode, Control.FOCUS_ALL)
	assert_eq(btn.shader_material.shader, StarlightInkComponents.BUTTON_SHADER)
	var focus := btn.get_theme_stylebox("focus") as StyleBoxFlat
	assert_not_null(focus, "Universal focus ring is a StyleBoxFlat")
	assert_eq(focus.border_width_left, 2)
	assert_eq(focus.border_color, AccessibilitySettings.get_current_palette()["primary"])


func test_button_active_inverts_text_and_follows_accent() -> void:
	var btn := StarlightInkComponents.StarlightInkButton.new()
	add_child_autofree(btn)
	var pal := AccessibilitySettings.get_current_palette()
	assert_eq(btn.get_theme_color("font_color"), pal["text_primary"], "Calm cream text at rest")
	btn.is_active = true
	assert_eq(btn.get_theme_color("font_color"), pal["text_inverted"], "Dark ink text on the solid accent")
	assert_eq(btn.shader_material.get_shader_parameter("selected_amount"), 1.0)
	AccessibilitySettings.accent_preset = 1
	assert_eq(btn.shader_material.get_shader_parameter("active_accent"), AccessibilitySettings.ACCENT_PRESETS[1]["primary"])


func test_button_press_cadence() -> void:
	var btn := StarlightInkComponents.StarlightInkButton.new()
	btn.size = Vector2(120, 48)
	add_child_autofree(btn)
	var tween := btn.play_tactile_press()
	assert_not_null(tween)
	await wait_seconds(0.15)
	assert_almost_eq(btn.scale.x, StarlightInkComponents.PRESS_SCALE, 0.01, "Held at 0.86 during the 0.28s plateau")
	assert_almost_eq(float(btn.shader_material.get_shader_parameter("pressed_amount")), 1.0, 0.01)
	await wait_seconds(0.5)
	assert_almost_eq(btn.scale.x, 1.0, 0.01, "Released by 0.56s")
	assert_almost_eq(float(btn.shader_material.get_shader_parameter("pressed_amount")), 0.0, 0.01)


func test_button_press_reduced_motion_is_flash_without_scale() -> void:
	AccessibilitySettings.reduced_motion = true
	var btn := StarlightInkComponents.StarlightInkButton.new()
	add_child_autofree(btn)
	btn.play_tactile_press()
	await wait_seconds(0.03)
	assert_eq(btn.scale, Vector2.ONE, "No scale bounce under Reduced Motion")
	assert_gt(float(btn.shader_material.get_shader_parameter("pressed_amount")), 0.0, "Darkened flash is visible")
	await wait_seconds(0.1)
	assert_almost_eq(float(btn.shader_material.get_shader_parameter("pressed_amount")), 0.0, 0.01, "Flash ends by 0.08s")


func test_button_pressed_signal_runs_without_errors() -> void:
	var btn := StarlightInkComponents.StarlightInkButton.new()
	add_child_autofree(btn)
	btn.pressed.emit()
	assert_not_null(btn.press_tween, "Pressing plays the tactile press (and the UI tick through AudioManager)")


# ---------- Sliding panel ----------

func test_sliding_panel_standard_motion() -> void:
	var panel := StarlightInkComponents.StarlightInkSlidingPanel.new()
	add_child_autofree(panel)
	panel.position.x = 100.0
	panel.slide_in(true)
	assert_true(panel.is_open)
	assert_eq(panel.position.x, 60.0, "Starts 40px left of rest")
	assert_eq(panel.modulate.a, 0.0)
	await wait_seconds(StarlightInkComponents.PANEL_IN_SEC + 0.1)
	assert_almost_eq(panel.position.x, 100.0, 0.5)
	assert_almost_eq(panel.modulate.a, 1.0, 0.01)
	panel.slide_out(true)
	await wait_seconds(StarlightInkComponents.PANEL_OUT_SEC + 0.1)
	assert_false(panel.visible)
	assert_eq(panel.position.x, 100.0, "Returns to rest once hidden")


func test_sliding_panel_reduced_motion_crossfade() -> void:
	AccessibilitySettings.reduced_motion = true
	var panel := StarlightInkComponents.StarlightInkSlidingPanel.new()
	add_child_autofree(panel)
	panel.position.x = 100.0
	panel.slide_in(true)
	assert_true(panel.is_open)
	assert_eq(panel.position.x, 100.0, "No translation under Reduced Motion")
	await wait_seconds(StarlightInkComponents.REDUCED_FADE_SEC + 0.05)
	assert_almost_eq(panel.modulate.a, 1.0, 0.01, "0.10s opacity cross-fade in")
	panel.slide_out(true)
	assert_false(panel.is_open)
	await wait_seconds(StarlightInkComponents.REDUCED_FADE_SEC + 0.05)
	assert_almost_eq(panel.modulate.a, 0.0, 0.01, "0.10s opacity cross-fade out")
	assert_false(panel.visible)


func test_sliding_panel_unanimated_is_instant() -> void:
	var panel := StarlightInkComponents.StarlightInkSlidingPanel.new()
	add_child_autofree(panel)
	panel.slide_in(false)
	assert_eq(panel.modulate.a, 1.0)
	panel.slide_out(false)
	assert_false(panel.visible)


# ---------- Command List ----------

func _commands() -> Array:
	return [
		{"label": "Attack", "cost": "+1"},
		{"label": "Fan the Hammer", "cost": "••"},
		{"label": "Guard", "cost": "•"},
		{"label": "Retreat", "cost": "•••", "disabled": true},
	]


func test_command_list_rows_selection_and_invert() -> void:
	var list := StarlightInkComponents.StarlightInkCommandList.new()
	add_child_autofree(list)
	list.set_commands(_commands())
	assert_eq(list.rows.size(), 4)
	assert_eq(list.selected_index, 0, "First enabled row starts selected")
	for row in list.rows:
		assert_gte(row.custom_minimum_size.y, 48.0, "Row is a >= 48dp touch target")
		assert_eq(row.focus_mode, Control.FOCUS_ALL)
	var pal := AccessibilitySettings.get_current_palette()
	list.select(2)
	assert_eq(list.selected_index, 2)
	assert_true(list.rows[2].selected)
	assert_false(list.rows[0].selected)
	assert_eq(list.rows[2].title_label.get_theme_color("font_color"), pal["text_inverted"], "Selected row is solid invert")
	assert_eq(list.rows[2].cursor_label.text, "▸")
	assert_eq(list.rows[1].cost_label.text, "••")
	list.select(3)
	assert_eq(list.selected_index, 2, "Disabled rows can't be selected")


func test_command_list_signals_and_wrapping() -> void:
	var list := StarlightInkComponents.StarlightInkCommandList.new()
	add_child_autofree(list)
	list.set_commands(_commands())
	watch_signals(list)
	list.rows[1].pressed.emit()
	assert_signal_emitted_with_parameters(list, "command_activated", [1])
	assert_eq(list.selected_index, 1)
	var title: Label = list.rows[0].title_label
	assert_eq(title.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART)
	assert_eq(title.max_lines_visible, 2)


func test_command_list_live_accent() -> void:
	var list := StarlightInkComponents.StarlightInkCommandList.new()
	add_child_autofree(list)
	list.set_commands(_commands())
	AccessibilitySettings.accent_preset = 3
	assert_eq(list.rows[0]._bg.color, AccessibilitySettings.ACCENT_PRESETS[3]["primary"], "Selected row fill follows the preset")


func test_command_list_cascade_and_nudge_honour_reduced_motion() -> void:
	var list := StarlightInkComponents.StarlightInkCommandList.new()
	add_child_autofree(list)
	list.set_commands(_commands())
	list.cascade_in()
	assert_eq(list.rows[3].modulate.a, 0.0, "Rows start hidden")
	await wait_seconds(StarlightInkComponents.ROW_CASCADE_SEC + StarlightInkComponents.ROW_STAGGER_SEC * 3 + 0.1)
	for row in list.rows:
		assert_almost_eq(row.modulate.a, 1.0, 0.01)
	assert_not_null(list.rows[1].play_nudge(), "Nudge plays normally")

	AccessibilitySettings.reduced_motion = true
	assert_null(list.rows[1].play_nudge(), "No nudge under Reduced Motion")
	list.cascade_in()
	await wait_seconds(StarlightInkComponents.REDUCED_FADE_SEC + 0.05)
	for row in list.rows:
		assert_almost_eq(row.modulate.a, 1.0, 0.01, "Single 0.10s fade under Reduced Motion")


# ---------- Revolver Cylinder & Sheriff-Star ----------

func test_revolver_cylinder_ap_gauge() -> void:
	var gauge := StarlightInkComponents.RevolverCylinderGauge.new()
	add_child_autofree(gauge)
	gauge.set_ap(3, 5)
	assert_eq(gauge.current_ap, 3)
	assert_eq(gauge.max_ap, 5)
	assert_eq(gauge.custom_minimum_size, Vector2(124, 48), "Drum plus five standing cartridges")
	gauge.set_ap(9, 5)
	assert_eq(gauge.current_ap, 5, "AP clamps to max")
	gauge.show_cartridges = false
	assert_eq(gauge.custom_minimum_size, Vector2(48, 48), "Drum-only fits the Compact squad strip")


func test_sheriff_star_active_uses_accent() -> void:
	var star := StarlightInkComponents.SheriffStar.new(24.0)
	add_child_autofree(star)
	assert_eq(star.star_color(), StarlightInkComponents.COL_BRASS)
	star.active = true
	assert_eq(star.star_color(), AccessibilitySettings.get_current_palette()["primary"])


# ---------- Status grammar & Holo-Shield ----------

func test_canonical_eleven_statuses_shape_and_pip() -> void:
	var statuses: Dictionary = StarlightInkComponents.StatusPillWidget.CANONICAL_STATUSES
	assert_eq(statuses.size(), 11)
	var buffs := 0
	for status_name in statuses.keys():
		var pill := StarlightInkComponents.StatusPillWidget.new()
		add_child_autofree(pill)
		pill.setup(status_name)
		await wait_process_frames(1)
		if pill.is_buff():
			buffs += 1
			assert_eq(pill.pip_label.text, "▲", "%s buff pip" % status_name)
			assert_eq(pill.pill_points().size(), 0, "%s buff is a rounded box" % status_name)
		else:
			assert_eq(pill.pip_label.text, "▼", "%s debuff pip" % status_name)
			var pts := pill.pill_points()
			assert_eq(pts.size(), 4, "%s debuff is a notched polygon" % status_name)
			assert_eq(pts[0].x, StarlightInkComponents.StatusPillWidget.NOTCH, "Angled leading edge")
		assert_eq(pill.name_label.text, status_name)
	assert_eq(buffs, 4, "Guard, Taunt, Overclock, Haste are the 4 buffs")


func test_status_stacks_and_turns() -> void:
	var burn := StarlightInkComponents.StatusPillWidget.new()
	add_child_autofree(burn)
	burn.setup("Burn")
	burn.set_stacks(5)
	assert_eq(burn.count_label.text, "x3", "Burn stacks cap at x3")
	burn.set_stacks(0)
	assert_eq(burn.count_label.text, "x1")
	var guard := StarlightInkComponents.StatusPillWidget.new()
	add_child_autofree(guard)
	guard.setup("Guard")
	guard.set_stacks(2)
	assert_false(guard.count_label.visible, "Non-stacking statuses ignore stacks")
	guard.set_turns(2)
	assert_eq(guard.count_label.text, "2T")
	assert_true(guard.count_label.visible)


func test_status_pill_live_colours_and_pseudo_loc() -> void:
	var pill := StarlightInkComponents.StatusPillWidget.new()
	add_child_autofree(pill)
	pill.setup("Shock")
	AccessibilitySettings.accent_preset = 1
	assert_eq(pill.pip_label.get_theme_color("font_color"), AccessibilitySettings.ACCENT_PRESETS[1]["danger"])
	AccessibilitySettings.pseudo_loc = true
	assert_ne(pill.name_label.text, "Shock", "Pseudo-loc reaches pill labels")
	AccessibilitySettings.pseudo_loc = false
	assert_eq(pill.name_label.text, "Shock")


func test_holo_shield_bar_readout_and_overlay() -> void:
	var bar := StarlightInkComponents.HoloShieldBar.new()
	bar.size = Vector2(240, 40)
	add_child_autofree(bar)
	bar.setup("Y33-H4W", false, true)
	bar.set_stats(80, 100, 30)
	await wait_process_frames(2)
	assert_eq(bar.readout_text(), "80/100 (+30)", "Monospace hp/max (+N) readout")
	assert_true(bar.track.overlay.visible, "Shield overlay is drawn")
	var r := bar.track.shield_rect()
	assert_almost_eq(r.size.x, bar.track.size.x * 0.30, 0.5, "Shield width is shield/max of the track")
	assert_lte(r.end.x, bar.track.size.x + 0.01, "Shield never runs past the track")
	assert_true(bar.faction_bar.visible, "Friend shows the brass faction bar")
	assert_true(bar.star.visible, "Active friend shows the Sheriff-Star")
	assert_false(bar.badge.visible)
	bar.set_stats(80, 100, 0)
	assert_false(bar.track.overlay.visible)
	assert_eq(bar.readout_text(), "80/100")


func test_holo_shield_bar_low_hp_turns_danger() -> void:
	var bar := StarlightInkComponents.HoloShieldBar.new()
	add_child_autofree(bar)
	bar.set_stats(25, 100, 0)
	assert_true(bar.track.is_low())
	bar.set_stats(26, 100, 0)
	assert_false(bar.track.is_low())


func test_holo_shield_bar_foe_intent_pulse_and_reduced_motion() -> void:
	var bar := StarlightInkComponents.HoloShieldBar.new()
	add_child_autofree(bar)
	bar.setup("Void Raider", true)
	bar.set_stats(140, 180, 0)
	bar.set_intent(true)
	assert_true(bar.badge.visible, "Foe shows the diamond badge")
	assert_false(bar.faction_bar.visible)
	assert_true(bar.intent_label.visible, "Pending Intent shows !")
	assert_not_null(bar.pulse_tween, "! pulses")
	AccessibilitySettings.reduced_motion = true
	assert_null(bar.pulse_tween, "Pulse stops under Reduced Motion")
	assert_eq(bar.intent_label.modulate.a, 1.0, "Steady and fully visible")
	bar.set_intent(false)
	assert_false(bar.intent_label.visible)


func test_accessibility_accent_presets_and_opaque_panels() -> void:
	for preset_idx in range(AccessibilitySettings.ACCENT_PRESETS.size()):
		AccessibilitySettings.accent_preset = preset_idx
		assert_eq(AccessibilitySettings.accent_preset, preset_idx)
	AccessibilitySettings.opaque_high_contrast_panels = true
	assert_true(AccessibilitySettings.opaque_high_contrast_panels)
