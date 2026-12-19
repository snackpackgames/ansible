extends GutTest
## TestStarlightInkShowcase: instantiates the component showcase at 1280x720 and walks the full
## settings matrix: 4 accent presets x Opaque High-Contrast Panels x Reduced Motion x
## 100/115/130% text scale x --pseudo-loc. For every combination it checks shader uniforms,
## token assignment, touch targets and that nothing overflows the screen or clips text.

const SHOWCASE := preload("res://scenes/ui/StarlightInkShowcase.tscn")
const SCREEN := Vector2(1280, 720)


func before_each() -> void:
	_reset()


func after_each() -> void:
	_reset()


func _reset() -> void:
	AccessibilitySettings.reduced_motion = false
	AccessibilitySettings.opaque_high_contrast_panels = false
	AccessibilitySettings.accent_preset = 0
	AccessibilitySettings.text_scale = 1.0
	AccessibilitySettings.pseudo_loc = false


func _luminance(c: Color) -> float:
	var ch := func(v: float) -> float:
		return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * ch.call(c.r) + 0.7152 * ch.call(c.g) + 0.0722 * ch.call(c.b)


func _contrast(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func _spawn() -> Control:
	var host := Control.new()
	host.size = SCREEN
	add_child_autofree(host)
	var showcase: Control = SHOWCASE.instantiate()
	host.add_child(showcase)
	return showcase


func test_wcag_token_floors_for_every_preset() -> void:
	for idx in range(AccessibilitySettings.ACCENT_PRESETS.size()):
		var p: Dictionary = AccessibilitySettings.ACCENT_PRESETS[idx]
		assert_gte(_contrast(p["text_primary"], p["bg"]), 7.0, "%s: text_primary on bg is AAA" % p["id"])
		assert_gte(_contrast(p["text_secondary"], p["bg"]), 4.5, "%s: text_secondary on bg is AA" % p["id"])
		assert_gte(_contrast(p["text_inverted"], p["primary"]), 7.0, "%s: inverted text on accent is AAA" % p["id"])
		assert_gte(_contrast(p["secondary"], p["bg"]), 4.5, "%s: secondary accent on bg is AA" % p["id"])


func test_showcase_builds_every_component() -> void:
	var s := _spawn()
	await wait_process_frames(2)
	assert_eq(s.pills.size(), 11, "All 11 canonical statuses")
	assert_eq(s.buttons.size(), 3)
	assert_eq(s.command_list.rows.size(), 5)
	assert_eq(s.friend_bars.size() + s.foe_bars.size(), 4)
	assert_not_null(s.cylinder)
	assert_not_null(s.star)
	assert_eq(s.panels.size(), 4, "Commands, Squad, Status and the foes panel")


func test_settings_matrix() -> void:
	var s := _spawn()
	await wait_process_frames(2)
	var combos := 0
	for preset in range(AccessibilitySettings.ACCENT_PRESETS.size()):
		for opaque in [false, true]:
			for reduced in [false, true]:
				for scale in AccessibilitySettings.VALID_TEXT_SCALES:
					for pseudo in [false, true]:
						AccessibilitySettings.accent_preset = preset
						AccessibilitySettings.opaque_high_contrast_panels = opaque
						AccessibilitySettings.reduced_motion = reduced
						AccessibilitySettings.text_scale = scale
						AccessibilitySettings.pseudo_loc = pseudo
						await wait_process_frames(2)
						_check(s, "preset=%d opaque=%s reduced=%s scale=%.2f pseudo=%s" % [preset, opaque, reduced, scale, pseudo])
						combos += 1
	assert_eq(combos, 96, "4 presets x 2 x 2 x 3 scales x 2")


func _check(s: Control, tag: String) -> void:
	var pal := AccessibilitySettings.get_current_palette()
	var grain_on := not AccessibilitySettings.reduced_motion and not AccessibilitySettings.opaque_high_contrast_panels
	for panel in s.panels:
		var mat := panel.material as ShaderMaterial
		if mat.get_shader_parameter("accent_color") != pal["primary"] \
				or mat.get_shader_parameter("opaque_mode") != AccessibilitySettings.opaque_high_contrast_panels \
				or mat.get_shader_parameter("motion_scale") != (1.0 if grain_on else 0.0):
			fail_test("%s: panel uniforms out of sync" % tag)
			return
	for b in s.buttons:
		if b.shader_material.get_shader_parameter("active_accent") != pal["primary"]:
			fail_test("%s: button accent out of sync" % tag)
			return
	var sel = s.command_list.rows[s.command_list.selected_index]
	if sel._bg.color != pal["primary"] or sel.title_label.get_theme_color("font_color") != pal["text_inverted"]:
		fail_test("%s: selected command row is not solid invert" % tag)
		return
	for t in s.touch_targets():
		if t.size.x < 48.0 or t.size.y < 48.0:
			fail_test("%s: %s is smaller than 48x48 (%s)" % [tag, t.name, t.size])
			return
	var screen := Rect2(Vector2.ZERO, SCREEN)
	var boxes: Array = []
	boxes.append_array(s.panels)
	boxes.append_array(s.buttons)
	for c in boxes:
		var r := (c as Control).get_global_rect()
		if not screen.encloses(r.grow(-0.5)):
			fail_test("%s: %s runs off the 1280x720 screen (%s)" % [tag, c.name, r])
			return
	for lbl in s.all_text_labels():
		if not lbl.is_visible_in_tree() or lbl.text == "":
			continue
		var designed_trim: bool = lbl.clip_text or lbl.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING
		if not designed_trim and lbl.get_minimum_size().x > lbl.size.x + 1.0:
			fail_test("%s: label '%s' overflows (%s > %s)" % [tag, lbl.text, lbl.get_minimum_size().x, lbl.size.x])
			return
	pass_test(tag)
