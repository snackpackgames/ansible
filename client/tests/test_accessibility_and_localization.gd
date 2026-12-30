extends GutTest
## TestAccessibilityAndLocalization: Validates 4-role SIL OFL typography + MSDF split,
## gettext .po localization (tr / tr_n / msgctxt / --pseudo-loc), TextOverflow tiers,
## AccessibilitySettings persistence & WCAG contrast, live semantic Theme updates, and SettingsModal.

const TEST_CONFIG_PATH := "user://test_accessibility_settings.cfg"


func before_each() -> void:
	AccessibilitySettings.set_compact_viewport(false)
	AccessibilitySettings.reduced_motion = false
	AccessibilitySettings.camera_shake = true
	AccessibilitySettings.opaque_high_contrast_panels = false
	AccessibilitySettings.accent_preset = 0
	AccessibilitySettings.text_scale = 1.0
	AccessibilitySettings.pseudo_loc = false


func after_each() -> void:
	AccessibilitySettings.clear_compact_viewport_override()
	if FileAccess.file_exists(TEST_CONFIG_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CONFIG_PATH))


func test_four_role_sil_ofl_fonts_and_msdf_split() -> void:
	var rye := AccessibilitySettings.get_banner_msdf_font()
	var zilla_bold := AccessibilitySettings.get_role_font("HeaderSlab") as FontFile
	var zilla_semi := AccessibilitySettings.get_role_font("HeaderSlabSemiBold") as FontFile
	var atkinson_reg := AccessibilitySettings.get_role_font("BodySans") as FontVariation
	var atkinson_semi := AccessibilitySettings.get_role_font("BodySansSemiBold") as FontVariation
	var atkinson_bold := AccessibilitySettings.get_role_font("BodySansBold") as FontVariation
	var mono_med := AccessibilitySettings.get_role_font("MonoTelemetryMedium") as FontFile
	var mono_semi := AccessibilitySettings.get_role_font("MonoTelemetry") as FontFile
	var combat_msdf := AccessibilitySettings.get_combat_popup_msdf_font()

	assert_not_null(rye, "Rye Regular must load")
	assert_not_null(zilla_bold, "Zilla Slab Bold must load")
	assert_not_null(zilla_semi, "Zilla Slab SemiBold must load")
	assert_not_null(atkinson_reg, "Atkinson Hyperlegible Next Regular variation must load")
	assert_not_null(atkinson_semi, "Atkinson Hyperlegible Next SemiBold variation must load")
	assert_not_null(atkinson_bold, "Atkinson Hyperlegible Next Bold variation must load")
	assert_not_null(mono_med, "IBM Plex Mono Medium must load")
	assert_not_null(mono_semi, "IBM Plex Mono SemiBold must load")
	assert_not_null(combat_msdf, "Combat popup MSDF font must build cleanly")

	# MSDF strictly for ceremonial woodblock banners (Rye) and animated combat popups
	assert_true(rye.multichannel_signed_distance_field, "Rye banner font must use MSDF")
	assert_true(combat_msdf.multichannel_signed_distance_field, "Combat popup font must use MSDF")

	# Standard 2D UI fonts must stay on dynamic 2D rasterization (MSDF disabled)
	assert_false(zilla_bold.multichannel_signed_distance_field, "Zilla Slab Bold must use dynamic 2D rasterization")
	assert_false(zilla_semi.multichannel_signed_distance_field, "Zilla Slab SemiBold must use dynamic 2D rasterization")
	assert_false((atkinson_reg.base_font as FontFile).multichannel_signed_distance_field, "Atkinson must use dynamic 2D rasterization")
	assert_false(mono_med.multichannel_signed_distance_field, "IBM Plex Mono Medium must use dynamic 2D rasterization")
	assert_false(mono_semi.multichannel_signed_distance_field, "IBM Plex Mono SemiBold must use dynamic 2D rasterization")

	# Fallback font slot ready for CJK/Cyrillic drop-in
	var dummy_fallback := SystemFont.new()
	AccessibilitySettings.register_fallback_font(dummy_fallback)
	assert_true(zilla_bold.fallbacks.has(dummy_fallback), "Dynamic UI fonts must accept registered fallback fonts")


## Desktop hides a missing glyph by borrowing a system font; web builds show an empty box.
func test_bundled_fonts_cover_every_character_the_ui_uses() -> void:
	var chars := {}
	_collect_non_ascii("res://scripts", chars)
	_collect_non_ascii("res://scenes", chars)
	_collect_non_ascii("res://localization", chars)
	assert_true(chars.has("★"), "The scan should find the HUD's symbols")
	var fonts := {"engine default": ThemeDB.fallback_font}
	for role in [
		"DisplayBanner", "HeaderSlab", "HeaderSlabSemiBold", "BodySans", "BodySansSemiBold", "BodySansBold",
		"MonoTelemetry", "MonoTelemetryMedium", "MicroChrome", "CombatPopupMSDF",
	]:
		fonts[role] = AccessibilitySettings.get_role_font(role)
	var symbols: Font = load(AccessibilitySettings.FONT_SYMBOLS_PATH)
	for font_name in fonts:
		var font: Font = fonts[font_name]
		var missing := ""
		for c: String in chars:
			if not font.has_char(c.unicode_at(0)):
				missing += "%s (U+%04X, %s) " % [c, c.unicode_at(0), chars[c]]
		assert_eq(missing, "", "%s has no glyph for these; see scripts/build_symbol_font.py" % font_name)
		# A line takes the height of its tallest font, so a taller symbol font would stretch the UI panels
		assert_gt(font.get_ascent(100), symbols.get_ascent(100), "Symbols must not make %s lines taller" % font_name)
		assert_gt(font.get_descent(100), symbols.get_descent(100), "Symbols must not make %s lines deeper" % font_name)


func _collect_non_ascii(dir_path: String, into: Dictionary) -> void:
	for sub in DirAccess.get_directories_at(dir_path):
		_collect_non_ascii(dir_path.path_join(sub), into)
	for file in DirAccess.get_files_at(dir_path):
		if not file.get_extension() in ["gd", "tscn", "po"]:
			continue
		for line in FileAccess.get_file_as_string(dir_path.path_join(file)).split("\n"):
			if line.strip_edges().begins_with("#"):
				continue
			for c in line:
				if c.unicode_at(0) > 126:
					into[c] = file


func test_gettext_po_catalog_and_plurals() -> void:
	TranslationServer.set_locale("en")
	assert_eq(
		AccessibilitySettings.localize("OUTPOST_TITLE"),
		"Ansible Frontier Outpost",
		"en.po should resolve OUTPOST_TITLE"
	)
	assert_eq(
		AccessibilitySettings.localize("UI_SETTINGS_PREVIEW_LABEL", {"drifter": "Vex", "ap": 4}),
		"Live Preview: Vex ready with 4 AP.",
		"Named format placeholders should substitute cleanly"
	)
	assert_eq(
		AccessibilitySettings.localize_n("UI_TURNS_REMAINING", "UI_TURNS_REMAINING_PLURAL", 1),
		"1 turn remaining",
		"tr_n singular form should resolve"
	)
	assert_eq(
		AccessibilitySettings.localize_n("UI_TURNS_REMAINING", "UI_TURNS_REMAINING_PLURAL", 3),
		"3 turns remaining",
		"tr_n plural form should resolve"
	)
	assert_eq(
		AccessibilitySettings.localize("STATUS_GUARD", null, "combat_status"),
		"Guard",
		"msgctxt translation should resolve"
	)


func test_pseudolocalization_expansion_diacritics_and_cli_flag() -> void:
	assert_true(AccessibilitySettings.has_pseudo_loc_cli_flag(PackedStringArray(["--pseudo-loc"])))
	assert_false(AccessibilitySettings.has_pseudo_loc_cli_flag(PackedStringArray(["--headless"])))

	var sample := "Ansible Frontier Outpost is ready for {count} Drifters"
	var pseudo := AccessibilitySettings.pseudolocalize(sample)
	assert_true(pseudo.begins_with("[⟪ "), "Pseudo-loc wraps with [⟪ ")
	assert_true(pseudo.ends_with(" ⟫]"), "Pseudo-loc ends with  ⟫]")
	assert_true(pseudo.contains("{count}"), "Pseudo-loc preserves named placeholders")
	assert_true(pseudo.contains("Á") or pseudo.contains("á") or pseudo.contains("ö"), "Pseudo-loc injects Latin-Extended diacritics")

	var expansion := float(pseudo.length() - sample.length()) / float(sample.length())
	assert_between(expansion, 0.35, 0.42, "Pseudo-loc expands length by ~35-40%")

	AccessibilitySettings.pseudo_loc = true
	var localized := AccessibilitySettings.localize("OUTPOST_TITLE")
	assert_true(localized.begins_with("[⟪ "))
	assert_true(localized.ends_with(" ⟫]"))


func test_tiered_overflow_helpers() -> void:
	# Tier 1: Tight chrome single-line shrink (-2sp floor) + ellipsis + inspect metadata
	var chip := Label.new()
	chip.text = "Overclocked Frontier Vanguard"
	add_child_autofree(chip)
	var fitted_size := TextOverflow.configure_tight_chrome(chip, 14, 40.0, 2)
	assert_eq(fitted_size, 12, "Tight chrome shrinks gently to -2sp floor when constrained")
	assert_eq(chip.autowrap_mode, TextServer.AUTOWRAP_OFF)
	assert_eq(chip.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS)
	assert_eq(chip.tooltip_text, "Overclocked Frontier Vanguard")
	assert_eq(chip.get_meta("full_unclipped_text"), "Overclocked Frontier Vanguard")

	# Tier 2: Interactive list row (2-line AUTOWRAP_WORD_SMART + >= 48dp height)
	var row := Label.new()
	row.text = "Fan the Hammer — Unload all cylinders at the selected target."
	add_child_autofree(row)
	TextOverflow.configure_list_row(row)
	assert_eq(row.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART)
	assert_eq(row.max_lines_visible, 2)
	assert_gte(row.custom_minimum_size.y, 48.0, "List rows enforce >= 48dp touch height")

	# Tier 3: Prose (~65ch measure cap on Wide)
	var prose := Label.new()
	prose.text = "A weathered transponder hums beneath the sandstone mesa."
	add_child_autofree(prose)
	var wide_measure := TextOverflow.configure_prose(prose, true, 16, 65)
	assert_eq(prose.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART)
	assert_eq(prose.max_lines_visible, -1)
	assert_gt(wide_measure, 400.0, "Wide prose computes a ~65ch measure cap")


func test_accessibility_settings_persistence_preserves_other_sections() -> void:
	# Seed a sibling [audio] section to ensure save_settings() never clobbers it
	var seed_cfg := ConfigFile.new()
	seed_cfg.set_value("audio", "master_volume", 0.75)
	assert_eq(seed_cfg.save(TEST_CONFIG_PATH), OK)

	AccessibilitySettings.reduced_motion = true
	AccessibilitySettings.camera_shake = false
	AccessibilitySettings.opaque_high_contrast_panels = true
	AccessibilitySettings.accent_preset = 2
	AccessibilitySettings.text_scale = 1.30
	AccessibilitySettings.pseudo_loc = true
	AccessibilitySettings.save_settings(TEST_CONFIG_PATH)

	# Reset in memory and reload from isolated test path
	AccessibilitySettings.reduced_motion = false
	AccessibilitySettings.camera_shake = true
	AccessibilitySettings.opaque_high_contrast_panels = false
	AccessibilitySettings.accent_preset = 0
	AccessibilitySettings.text_scale = 1.0
	AccessibilitySettings.pseudo_loc = false

	AccessibilitySettings.load_settings(TEST_CONFIG_PATH)
	assert_true(AccessibilitySettings.reduced_motion)
	assert_false(AccessibilitySettings.camera_shake)
	assert_true(AccessibilitySettings.opaque_high_contrast_panels)
	assert_eq(AccessibilitySettings.accent_preset, 2)
	assert_almost_eq(AccessibilitySettings.text_scale, 1.30, 0.001)
	assert_true(AccessibilitySettings.pseudo_loc)

	var verify_cfg := ConfigFile.new()
	assert_eq(verify_cfg.load(TEST_CONFIG_PATH), OK)
	assert_almost_eq(float(verify_cfg.get_value("audio", "master_volume", 0.0)), 0.75, 0.001)

	# Verify prefers-reduced-motion auto-seeding when no saved value exists vs explicit override
	assert_true(AccessibilitySettings.resolve_initial_reduced_motion(false, false, true))
	assert_false(AccessibilitySettings.resolve_initial_reduced_motion(true, false, true))
	assert_true(AccessibilitySettings.resolve_initial_reduced_motion(true, true, false))


func test_accent_presets_uphold_wcag_contrast_floors() -> void:
	assert_eq(AccessibilitySettings.ACCENT_PRESETS.size(), 4, "Must ship 4 curated semantic UI accent presets")
	for i in AccessibilitySettings.ACCENT_PRESETS.size():
		AccessibilitySettings.accent_preset = i
		var palette := AccessibilitySettings.get_current_palette()
		var bg: Color = palette["bg"]
		var primary_ratio := AccessibilitySettings.compute_contrast_ratio(palette["text_primary"], bg)
		var invert_ratio := AccessibilitySettings.compute_contrast_ratio(palette["text_inverted"], palette["primary"])
		var secondary_ratio := AccessibilitySettings.compute_contrast_ratio(palette["text_secondary"], bg)
		assert_gte(primary_ratio, 7.0, "Preset %s text_primary must meet WCAG AAA (>= 7:1)" % palette["name"])
		assert_gte(invert_ratio, 7.0, "Preset %s inverted highlight must meet WCAG AAA (>= 7:1)" % palette["name"])
		assert_gte(secondary_ratio, 4.5, "Preset %s text_secondary must meet WCAG AA (>= 4.5:1)" % palette["name"])


func test_live_theme_scaling_compact_cap_and_high_contrast_panels() -> void:
	var theme := AccessibilitySettings.ui_theme
	assert_not_null(theme, "Live semantic Theme must exist")

	# Wide viewport at 130%: both BodySans and MicroChrome scale to 130%
	AccessibilitySettings.set_compact_viewport(false)
	AccessibilitySettings.text_scale = 1.30
	assert_almost_eq(AccessibilitySettings.get_effective_text_scale("BodySans", false), 1.30, 0.001)
	assert_almost_eq(AccessibilitySettings.get_effective_text_scale("MicroChrome", false), 1.30, 0.001)
	assert_eq(theme.get_font_size("font_size", "BodySans"), 21)
	assert_eq(theme.get_font_size("font_size", "MicroChrome"), 18)

	# Compact viewport at 130%: MicroChrome caps safely at 115% (16sp), BodySans stays 130% (21sp)
	AccessibilitySettings.set_compact_viewport(true)
	assert_almost_eq(AccessibilitySettings.get_effective_text_scale("MicroChrome", true), 1.15, 0.001)
	assert_eq(theme.get_font_size("font_size", "MicroChrome"), 16)
	assert_eq(theme.get_font_size("font_size", "BodySans"), 21)
	assert_gte(theme.get_font_size("font_size", "DisplayBanner"), 28, "DisplayBanner strictly >= 28sp")

	# Opaque High-Contrast Panels raises alpha 0.89 -> 0.97 and disables grain/scanlines
	AccessibilitySettings.opaque_high_contrast_panels = false
	var sb_default := theme.get_stylebox("panel", "PanelContainer") as StyleBoxFlat
	assert_almost_eq(sb_default.bg_color.a, 0.89, 0.01)
	assert_true(AccessibilitySettings.is_grain_and_scanlines_enabled())

	AccessibilitySettings.opaque_high_contrast_panels = true
	var sb_opaque := theme.get_stylebox("panel", "PanelContainer") as StyleBoxFlat
	assert_almost_eq(sb_opaque.bg_color.a, 0.97, 0.01)
	assert_eq(sb_opaque.border_width_left, 1, "Opaque mode flattens border to crisp 1px")
	assert_false(AccessibilitySettings.is_grain_and_scanlines_enabled())

	# Reduced motion timing overrides
	AccessibilitySettings.reduced_motion = true
	assert_almost_eq(AccessibilitySettings.get_motion_scale(), 0.0, 0.001)
	assert_almost_eq(AccessibilitySettings.get_panel_transition_duration(), 0.10, 0.001)
	assert_almost_eq(AccessibilitySettings.get_cta_press_duration(), 0.08, 0.001)


func test_settings_modal_live_updates_and_interactions() -> void:
	var modal_scene := load("res://scenes/SettingsModal.tscn") as PackedScene
	assert_not_null(modal_scene, "SettingsModal scene loads successfully")
	var modal := modal_scene.instantiate()
	assert_not_null(modal)
	add_child_autofree(modal)

	assert_eq(modal.theme, AccessibilitySettings.ui_theme, "Modal binds to live AccessibilitySettings.ui_theme")
	assert_not_null(modal.audio_haptics_slot, "Modal exposes audio/haptics slot container")

	# Drive UI controls directly and verify live updates with zero scene reload
	modal.reduced_motion_check.button_pressed = true
	assert_true(AccessibilitySettings.reduced_motion)

	modal.opaque_panels_check.button_pressed = true
	assert_true(AccessibilitySettings.opaque_high_contrast_panels)

	modal.accent_option.item_selected.emit(3)
	assert_eq(AccessibilitySettings.accent_preset, 3)

	modal.text_scale_option.item_selected.emit(2)
	assert_almost_eq(AccessibilitySettings.text_scale, 1.30, 0.001)

	modal.pseudo_loc_check.button_pressed = true
	assert_true(AccessibilitySettings.pseudo_loc)
	assert_true(modal.preview_label.text.begins_with("[⟪ "), "Live preview text updates on pseudo-loc toggle")
	assert_true(modal.title_label.text.begins_with("[⟪ "), "Modal title updates live without reload")

	watch_signals(modal)
	modal.close_button.pressed.emit()
	assert_signal_emitted(modal, "closed")
