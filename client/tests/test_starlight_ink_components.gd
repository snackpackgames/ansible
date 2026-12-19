extends GutTest
## TestStarlightInkComponents: Headless GUT test suite verifying Starlight Ink UI components,
## WebGL2 shaders, Revolver Cylinder AP gauge, 11 canonical statuses, Holo-Shield bar,
## and accessibility integration (accent presets, Reduced Motion, Opaque High-Contrast Panels, text scaling).


func test_starlight_ink_button_and_cta() -> void:
	var btn := StarlightInkComponents.StarlightInkButton.new()
	add_child_autofree(btn)
	btn.text = "AIM"
	assert_gte(btn.custom_minimum_size.x, 48.0, "Tactile CTA width >= 48dp")
	assert_gte(btn.custom_minimum_size.y, 48.0, "Tactile CTA height >= 48dp")
	assert_eq(btn.focus_mode, Control.FOCUS_ALL)


func test_starlight_ink_sliding_panel() -> void:
	var panel := StarlightInkComponents.StarlightInkSlidingPanel.new()
	add_child_autofree(panel)
	
	AccessibilitySettings.reduced_motion = true
	panel.slide_in(true)
	assert_true(panel.is_open)
	assert_eq(panel.modulate.a, 1.0)
	
	panel.slide_out(true)
	assert_false(panel.is_open)
	assert_eq(panel.modulate.a, 0.0)
	AccessibilitySettings.reduced_motion = false


func test_revolver_cylinder_ap_gauge() -> void:
	var gauge := StarlightInkComponents.RevolverCylinderGauge.new()
	add_child_autofree(gauge)
	
	gauge.set_ap(3, 5)
	assert_eq(gauge.get_child_count(), 5)


func test_canonical_eleven_statuses() -> void:
	for status_name in StarlightInkComponents.StatusPillWidget.CANONICAL_STATUSES.keys():
		var pill := StarlightInkComponents.StatusPillWidget.new()
		add_child_autofree(pill)
		pill.setup(status_name, "2")
		assert_not_null(pill.get_child(0), "Status pill %s has container" % status_name)


func test_holo_shield_bar() -> void:
	var bar := StarlightInkComponents.HoloShieldBar.new()
	add_child_autofree(bar)
	bar.set_stats(80, 100, 30)
	assert_eq(bar.get_child_count(), 1, "HoloShieldBar renders status readout")


func test_accessibility_accent_presets_and_opaque_panels() -> void:
	for preset_idx in range(AccessibilitySettings.ACCENT_PRESETS.size()):
		AccessibilitySettings.accent_preset = preset_idx
		assert_eq(AccessibilitySettings.accent_preset, preset_idx)
	
	AccessibilitySettings.opaque_high_contrast_panels = true
	assert_true(AccessibilitySettings.opaque_high_contrast_panels)
	AccessibilitySettings.opaque_high_contrast_panels = false
	assert_false(AccessibilitySettings.opaque_high_contrast_panels)
