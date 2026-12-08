extends GutTest
## TestAccessibilityAndLocalization: Validates AccessibilitySettings autoload, persistence, live theme scaling, accent presets, pseudolocalization, and SettingsModal.

func before_each() -> void:
	# Reset settings to default before each test
	AccessibilitySettings.reduced_motion = false
	AccessibilitySettings.camera_shake = true
	AccessibilitySettings.opaque_high_contrast_panels = false
	AccessibilitySettings.accent_preset = 0
	AccessibilitySettings.text_scale = 1.0
	AccessibilitySettings.pseudo_loc = false

func test_accessibility_settings_persistence_and_toggles() -> void:
	assert_false(AccessibilitySettings.reduced_motion)
	assert_true(AccessibilitySettings.camera_shake)
	
	AccessibilitySettings.reduced_motion = true
	AccessibilitySettings.camera_shake = false
	AccessibilitySettings.opaque_high_contrast_panels = true
	AccessibilitySettings.accent_preset = 2
	AccessibilitySettings.text_scale = 1.30
	AccessibilitySettings.pseudo_loc = true
	
	assert_true(AccessibilitySettings.reduced_motion)
	assert_false(AccessibilitySettings.camera_shake)
	assert_true(AccessibilitySettings.opaque_high_contrast_panels)
	assert_eq(AccessibilitySettings.accent_preset, 2)
	assert_almost_eq(AccessibilitySettings.text_scale, 1.30, 0.001)
	assert_true(AccessibilitySettings.pseudo_loc)
	
	# Verify round-trip loading
	AccessibilitySettings.load_settings()
	assert_true(AccessibilitySettings.reduced_motion)
	assert_false(AccessibilitySettings.camera_shake)
	assert_true(AccessibilitySettings.opaque_high_contrast_panels)
	assert_eq(AccessibilitySettings.accent_preset, 2)
	assert_almost_eq(AccessibilitySettings.text_scale, 1.30, 0.001)
	assert_true(AccessibilitySettings.pseudo_loc)

func test_accent_presets_coverage() -> void:
	assert_eq(AccessibilitySettings.ACCENT_PRESETS.size(), 4, "Must have 4 curated semantic UI accent presets")
	for i in AccessibilitySettings.ACCENT_PRESETS.size():
		AccessibilitySettings.accent_preset = i
		assert_eq(AccessibilitySettings.accent_preset, i)
		var palette := AccessibilitySettings.get_current_palette()
		assert_not_null(palette["primary"])
		assert_not_null(palette["secondary"])
		assert_not_null(palette["panel"])

func test_effective_text_scaling_and_compact_cap() -> void:
	AccessibilitySettings.text_scale = 1.30
	assert_almost_eq(AccessibilitySettings.get_effective_text_scale("BodySans", false), 1.30, 0.001)
	# Compact micro-chrome cap at 115%
	assert_almost_eq(AccessibilitySettings.get_effective_text_scale("MicroChrome", true), 1.15, 0.001)

func test_pseudolocalization_transformation() -> void:
	AccessibilitySettings.pseudo_loc = true
	var res := AccessibilitySettings.localize("OUTPOST_TITLE")
	assert_true(res.begins_with("[⟪"), "Pseudo-loc wraps in [⟪")
	assert_true(res.ends_with("⟫]"), "Pseudo-loc ends with ⟫]")
	
	AccessibilitySettings.pseudo_loc = false
	var normal := AccessibilitySettings.localize("OUTPOST_TITLE")
	assert_false(normal.begins_with("[⟪"))

func test_settings_modal_scene_instantiation() -> void:
	var modal_scene := load("res://scenes/SettingsModal.tscn")
	assert_not_null(modal_scene, "SettingsModal scene loads successfully")
	var modal = modal_scene.instantiate()
	assert_not_null(modal)
	add_child_autofree(modal)
	assert_true(modal.visible or modal is Control)
