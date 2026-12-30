extends GutTest
## TestResponsiveLayout: Headless GUT test suite for ResponsiveLayout, SafeAreaFrame,
## LandscapeGuard, WebTextInputBridge, custom HTML5 shell contract, and cross-input ergonomics.


func before_each() -> void:
	ResponsiveLayout.clear_js_bridge_stub()
	ResponsiveLayout.set_input_mode(ResponsiveLayout.InputMode.KEYBOARD_MOUSE)
	ResponsiveLayout.evaluate_viewport(Vector2(1280, 720), {"left": 0, "top": 0, "right": 0, "bottom": 0})


func after_each() -> void:
	ResponsiveLayout.clear_js_bridge_stub()
	ResponsiveLayout.evaluate_viewport(Vector2(1280, 720), {"left": 0, "top": 0, "right": 0, "bottom": 0})


func test_canonical_viewport_matrix_and_ultrawide_clamping() -> void:
	# 1920x1080 Desktop / Ultrawide -> Wide, HUD clamped to 1440dp
	ResponsiveLayout.evaluate_viewport(Vector2(1920, 1080))
	assert_eq(ResponsiveLayout.current_tier, ResponsiveLayout.Tier.WIDE)
	assert_eq(ResponsiveLayout.get_tier_name(), "Wide")
	assert_false(ResponsiveLayout.is_guard_active)
	assert_almost_eq(ResponsiveLayout.get_clamped_hud_width(1920.0), 1440.0, 0.01)
	assert_almost_eq(ResponsiveLayout.get_wide_hud_horizontal_padding(1920.0), 240.0, 0.01)

	# 1280x720 Standard Wide -> Wide, not clamped
	ResponsiveLayout.evaluate_viewport(Vector2(1280, 720))
	assert_eq(ResponsiveLayout.current_tier, ResponsiveLayout.Tier.WIDE)
	assert_almost_eq(ResponsiveLayout.get_clamped_hud_width(1280.0), 1280.0, 0.01)

	# 1024x600 Tablet / Narrow Desktop -> Medium
	ResponsiveLayout.evaluate_viewport(Vector2(1024, 600))
	assert_eq(ResponsiveLayout.current_tier, ResponsiveLayout.Tier.MEDIUM)
	assert_eq(ResponsiveLayout.get_tier_name(), "Medium")
	assert_false(ResponsiveLayout.is_guard_active)

	# 932x430 Wide Landscape Phone -> Compact (short-edge phone guard: height < 500dp)
	ResponsiveLayout.evaluate_viewport(Vector2(932, 430))
	assert_eq(ResponsiveLayout.current_tier, ResponsiveLayout.Tier.COMPACT, "932x430 wide phone must stay Compact")
	assert_false(ResponsiveLayout.is_guard_active)
	assert_true(ResponsiveLayout.is_touch_optimized())

	# 640x360 Interactive Floor -> Compact, guard NOT active at exact floor
	ResponsiveLayout.evaluate_viewport(Vector2(640, 360))
	assert_eq(ResponsiveLayout.current_tier, ResponsiveLayout.Tier.COMPACT)
	assert_false(ResponsiveLayout.is_guard_active, "Exact 640x360 floor is valid landscape")


func test_landscape_guard_portrait_floor_and_auto_dismiss() -> void:
	var guard := LandscapeGuard.new()
	add_child_autofree(guard)

	# Start valid 1280x720 -> guard hidden
	assert_false(guard.is_guard_visible())

	# 390x844 Portrait -> guard activates with portrait reason
	ResponsiveLayout.evaluate_viewport(Vector2(390, 844))
	assert_true(ResponsiveLayout.is_portrait)
	assert_true(ResponsiveLayout.is_guard_active)
	assert_eq(ResponsiveLayout.guard_reason, "PORTRAIT_DETECTED")
	assert_true(guard.is_guard_visible())
	assert_true(guard.get_guard_message().contains("landscape"))

	# 580x320 Below 640x360 floor -> guard stays active with floor reason
	ResponsiveLayout.evaluate_viewport(Vector2(580, 320))
	assert_false(ResponsiveLayout.is_portrait)
	assert_true(ResponsiveLayout.is_below_floor)
	assert_true(ResponsiveLayout.is_guard_active)
	assert_eq(ResponsiveLayout.guard_reason, "BELOW_MIN_RESOLUTION")
	assert_true(guard.is_guard_visible())
	assert_true(guard.get_guard_message().contains("640x360"))

	# Restore valid landscape 932x430 -> guard auto-dismisses
	ResponsiveLayout.evaluate_viewport(Vector2(932, 430))
	assert_false(ResponsiveLayout.is_guard_active)
	assert_false(guard.is_guard_visible())


func test_safe_area_frame_notch_insets_web_bridge_and_ultrawide_clamp() -> void:
	var frame := SafeAreaFrame.new()
	add_child_autofree(frame)

	# Simulate Web CSS env(safe-area-inset-*) bridge with iPhone landscape notch
	ResponsiveLayout.set_js_bridge_stub(func(code: String) -> Variant:
		if code.contains("getSafeAreaInsetsJson"):
			return '{"left":59,"top":0,"right":59,"bottom":21}'
		if code.contains("canToggleFullscreen"):
			return false
		if code.contains("shouldShowPwaHint"):
			return true
		return null
	, true)

	var web_margins := ResponsiveLayout.read_web_safe_area_margins()
	assert_eq(web_margins["left"], 59)
	assert_eq(web_margins["right"], 59)
	assert_eq(web_margins["bottom"], 21)
	assert_false(ResponsiveLayout.can_toggle_fullscreen(), "iOS Safari disables fullscreen toggle")
	assert_true(ResponsiveLayout.should_show_ios_pwa_hint(), "iOS Safari non-standalone shows PWA hint")

	# Apply simulated notch margins on 932x430 Compact phone -> SafeAreaFrame updates live
	ResponsiveLayout.evaluate_viewport(Vector2(932, 430), web_margins)
	assert_almost_eq(frame.offset_left, 59.0, 0.01)
	assert_almost_eq(frame.offset_right, -59.0, 0.01)
	assert_almost_eq(frame.offset_bottom, -21.0, 0.01)

	# Ultrawide 1920x1080 with 0 notch insets -> centers HUD inside 1440dp (+240px each side)
	ResponsiveLayout.evaluate_viewport(Vector2(1920, 1080), {"left": 0, "top": 0, "right": 0, "bottom": 0})
	assert_almost_eq(frame.offset_left, 240.0, 0.01)
	assert_almost_eq(frame.offset_right, -240.0, 0.01)


func test_input_mode_glyph_switching_and_touch_helpers() -> void:
	watch_signals(ResponsiveLayout)

	# Keyboard/Mouse glyphs
	ResponsiveLayout.set_input_mode(ResponsiveLayout.InputMode.KEYBOARD_MOUSE)
	assert_eq(ResponsiveLayout.get_action_glyph("confirm"), "[ENTER]")
	assert_eq(ResponsiveLayout.get_action_glyph("inspect"), "Hover")

	# Gamepad glyphs
	var joy_event := InputEventJoypadButton.new()
	joy_event.button_index = JOY_BUTTON_A
	ResponsiveLayout._input(joy_event)
	assert_eq(ResponsiveLayout.current_input_mode, ResponsiveLayout.InputMode.GAMEPAD)
	assert_signal_emitted(ResponsiveLayout, "input_mode_changed")
	assert_eq(ResponsiveLayout.get_action_glyph("confirm"), "(A)")
	assert_eq(ResponsiveLayout.get_action_glyph("cancel"), "(B)")

	# Touch chrome (no keycap labels, Hold inspect, >= 48x48dp hit target & >= 8dp spacing)
	var touch_event := InputEventScreenTouch.new()
	touch_event.pressed = true
	ResponsiveLayout._input(touch_event)
	assert_eq(ResponsiveLayout.current_input_mode, ResponsiveLayout.InputMode.TOUCH)
	assert_eq(ResponsiveLayout.get_action_glyph("confirm"), "", "Touch hides keycap labels")
	assert_eq(ResponsiveLayout.get_action_glyph("inspect"), "Hold")
	assert_true(ResponsiveLayout.is_touch_optimized())

	var btn := Button.new()
	add_child_autofree(btn)
	ResponsiveLayout.enforce_touch_target(btn)
	assert_gte(btn.custom_minimum_size.x, 48.0, "Touch target width >= 48dp")
	assert_gte(btn.custom_minimum_size.y, 48.0, "Touch target height >= 48dp")

	var box := HBoxContainer.new()
	add_child_autofree(box)
	ResponsiveLayout.enforce_action_spacing(box)
	assert_gte(box.get_theme_constant("separation"), 8, "Adjacent action spacing >= 8dp")


func test_web_text_input_bridge_web_and_native_fallback() -> void:
	var bridge := WebTextInputBridge.new()
	add_child_autofree(bridge)
	watch_signals(bridge)

	# Non-Web fallback returns false (use native Godot input) and emits submitted on fallback
	bridge.set_js_bridge_stub(Callable(), false)
	assert_false(bridge.open_input("drifter_rename", "Rename Drifter", "Vex"))
	assert_true(bridge.is_open)
	bridge.submit_fallback("Y33-H4W")
	assert_false(bridge.is_open)
	assert_signal_emitted_with_parameters(bridge, "submitted", ["Y33-H4W"])

	# Web JS-bridge stub opens HTML overlay and polls submitted result
	var poll_state := {"ready": false}
	bridge.set_js_bridge_stub(func(code: String) -> Variant:
		if code.contains("openTextInput"):
			poll_state["ready"] = true
			return true
		if code.contains("pollTextInputJson") and poll_state["ready"]:
			poll_state["ready"] = false
			return '{"status":"submitted","value":"FRIEND-9942"}'
		return ""
	, true)

	assert_true(bridge.open_input("friend_code", "Friend Code", "", "text", 16))
	assert_true(bridge.poll_web_result())
	assert_false(bridge.is_open)
	assert_eq(bridge.current_value, "FRIEND-9942")


func test_custom_html5_shell_and_export_preset_contract() -> void:
	assert_true(FileAccess.file_exists("res://web/shell.html"), "Custom HTML5 shell must exist")
	var html := FileAccess.get_file_as_string("res://web/shell.html")
	assert_true(html.contains("viewport-fit=cover"), "Shell must set viewport-fit=cover")
	assert_true(html.contains("100dvh"), "Shell must use 100dvh full-bleed viewport")
	assert_true(html.contains("touch-action: none"), "Shell must set touch-action: none")
	assert_true(html.contains("env(safe-area-inset-top"), "Shell must read CSS env(safe-area-inset-*)")
	assert_true(html.contains("AnsibleWebShell"), "Shell must expose window.AnsibleWebShell bridge")
	assert_true(html.contains("openTextInput"), "Shell must include HTML <input> overlay bridge")
	assert_true(html.contains("$GODOT_CONFIG"), "Shell must preserve Godot export placeholders")

	var preset := FileAccess.get_file_as_string("res://export_presets.cfg")
	assert_true(preset.contains('variant/thread_support=false'), "Web export must stay single-threaded")
	assert_true(preset.contains('variant/extensions_support=false'), "Web export must keep extensions_support=false")
	assert_true(preset.contains('html/custom_html_shell="res://web/shell.html"'), "Web export must use custom HTML5 shell")
	assert_true(preset.contains('html/experimental_virtual_keyboard=false'), "Avoid Godot experimental virtual keyboard")
	assert_true(preset.contains('export_path="export/web/index.html"'), "Preserve index.html export basename")


## The canvas follows the window, so real phones reach the Compact tier.
func test_canvas_size_gives_each_device_its_tier() -> void:
	var cases := [
		[Vector2(2532, 1170), 3.0, Vector2i(844, 390), ResponsiveLayout.Tier.COMPACT],
		[Vector2(1024, 600), 1.0, Vector2i(1024, 600), ResponsiveLayout.Tier.MEDIUM],
		[Vector2(1280, 720), 1.0, Vector2i(1280, 720), ResponsiveLayout.Tier.WIDE],
		[Vector2(3840, 2160), 2.0, Vector2i(1280, 720), ResponsiveLayout.Tier.WIDE],
	]
	for c in cases:
		var base: Vector2i = ResponsiveLayout.content_scale_base(c[0], c[1])
		assert_eq(base, c[2], str(c[0]))
		assert_eq(ResponsiveLayout.classify_tier(base.x, base.y), c[3], str(c[0]))
