extends Node
## AccessibilitySettings: Centralized per-device UI accessibility, 4-role SIL OFL typography
## Theme builder, gettext localization (tr / tr_n + --pseudo-loc), and WCAG-verified accent presets.

signal settings_changed
signal theme_updated

const CONFIG_PATH := "user://settings.cfg"
const SECTION_ACCESSIBILITY := "accessibility"

# 4-Role SIL OFL Typography Stack paths
const FONT_RYE_PATH := "res://assets/fonts/Rye-Regular.ttf"
const FONT_ZILLA_SEMIBOLD_PATH := "res://assets/fonts/ZillaSlab-SemiBold.ttf"
const FONT_ZILLA_BOLD_PATH := "res://assets/fonts/ZillaSlab-Bold.ttf"
const FONT_ATKINSON_VARIABLE_PATH := "res://assets/fonts/AtkinsonHyperlegibleNext-Variable.ttf"
const FONT_MONO_MEDIUM_PATH := "res://assets/fonts/IBMPlexMono-Medium.ttf"
const FONT_MONO_SEMIBOLD_PATH := "res://assets/fonts/IBMPlexMono-SemiBold.ttf"
const FONT_SYMBOLS_PATH := "res://assets/fonts/AnsibleSymbols-Regular.ttf"

# OpenType 'wght' axis tag (0x77676874 = 2003265652)
const OPENTYPE_TAG_WGHT := 2003265652

# Baseline 100% font sizes (sp) per semantic role
const BASE_FONT_SIZES := {
	"DisplayBanner": 32,
	"HeaderSlab": 20,
	"BodySans": 16,
	"MonoTelemetry": 15,
	"MicroChrome": 14,
	"CombatPopupMSDF": 24,
}

const COMPACT_MIN_FONT_SIZES := {
	"DisplayBanner": 28,
	"HeaderSlab": 16,
	"BodySans": 16,
	"MonoTelemetry": 13,
	"MicroChrome": 14,
	"CombatPopupMSDF": 20,
}

const VALID_TEXT_SCALES: Array[float] = [1.0, 1.15, 1.30]
const COMPACT_WIDTH_THRESHOLD: float = 900.0
const COMPACT_HEIGHT_THRESHOLD: float = 500.0

# Settings state (persisted per-device in user://settings.cfg; never cloud-synced)
var reduced_motion: bool = false : set = set_reduced_motion
var camera_shake: bool = true : set = set_camera_shake
var opaque_high_contrast_panels: bool = false : set = set_opaque_high_contrast_panels
var accent_preset: int = 0 : set = set_accent_preset
var text_scale: float = 1.0 : set = set_text_scale
var pseudo_loc: bool = false : set = set_pseudo_loc
var is_compact_viewport: bool = false : set = set_compact_viewport

# Live semantic Theme updated in place (zero scene reload)
var ui_theme: Theme = Theme.new()

# Cached font resources
var _font_rye: FontFile
var _font_zilla_semibold: FontFile
var _font_zilla_bold: FontFile
var _font_atkinson_base: FontFile
var _font_atkinson_regular: FontVariation
var _font_atkinson_semibold: FontVariation
var _font_atkinson_bold: FontVariation
var _font_mono_medium: FontFile
var _font_mono_semibold: FontFile
var _font_combat_popup_msdf: FontFile
var _fallback_fonts: Array[Font] = []

var _loading: bool = false
var _compact_override_active: bool = false

# 4 Curated Semantic UI Accent Presets (Zero WebGL2 post-process passes)
# WCAG Contrast Floors:
#   - >= 7:1 (AAA) for text_primary on bg, and text_inverted on primary solid-invert highlight
#   - >= 4.5:1 (AA) for text_secondary on bg, and secondary accent on bg
const ACCENT_PRESETS := [
	{
		"id": "default_starlight_cyan",
		"name_key": "UI_ACCENT_DEFAULT_CYAN",
		"name": "Default Starlight Cyan",
		"primary": Color("#38F0FF"),
		"secondary": Color("#FFB84D"),
		"danger": Color("#FF6B8A"),
		"buff": Color("#4AF2A1"),
		"bg": Color("#0E0D11"),
		"panel": Color(0.055, 0.051, 0.067, 0.89),
		"panel_opaque": Color(0.055, 0.051, 0.067, 0.97),
		"text_primary": Color("#F2EBDC"),
		"text_secondary": Color("#A39E99"),
		"text_inverted": Color("#0E0D11"),
	},
	{
		"id": "red_green_safe",
		"name_key": "UI_ACCENT_RED_GREEN_SAFE",
		"name": "Red-Green Safe",
		"primary": Color("#FFB703"),
		"secondary": Color("#56B4E9"),
		"danger": Color("#E69F00"),
		"buff": Color("#56B4E9"),
		"bg": Color("#0E0D11"),
		"panel": Color(0.055, 0.051, 0.067, 0.89),
		"panel_opaque": Color(0.055, 0.051, 0.067, 0.97),
		"text_primary": Color("#F2EBDC"),
		"text_secondary": Color("#B0ABA5"),
		"text_inverted": Color("#0E0D11"),
	},
	{
		"id": "blue_yellow_safe",
		"name_key": "UI_ACCENT_BLUE_YELLOW_SAFE",
		"name": "Blue-Yellow Safe",
		"primary": Color("#5CE1E6"),
		"secondary": Color("#FF80A8"),
		"danger": Color("#FF80A8"),
		"buff": Color("#5CE1E6"),
		"bg": Color("#0B0C10"),
		"panel": Color(0.043, 0.047, 0.063, 0.89),
		"panel_opaque": Color(0.043, 0.047, 0.063, 0.97),
		"text_primary": Color("#F2EBDC"),
		"text_secondary": Color("#ABA8B2"),
		"text_inverted": Color("#0B0C10"),
	},
	{
		"id": "high_contrast_monochrome_gold",
		"name_key": "UI_ACCENT_HIGH_CONTRAST_GOLD",
		"name": "High-Contrast Monochrome + Gold",
		"primary": Color("#FFD23F"),
		"secondary": Color("#FFFFFF"),
		"danger": Color("#FFD23F"),
		"buff": Color("#FFFFFF"),
		"bg": Color("#0A0A0D"),
		"panel": Color(0.039, 0.039, 0.051, 0.97),
		"panel_opaque": Color(0.039, 0.039, 0.051, 1.0),
		"text_primary": Color("#FFFFFF"),
		"text_secondary": Color("#D6D6DC"),
		"text_inverted": Color("#0A0A0D"),
	},
]


func _ready() -> void:
	_load_font_stack()
	_sync_compact_from_viewport()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_size_changed)
	load_settings()
	if has_pseudo_loc_cli_flag():
		_loading = true
		pseudo_loc = true
		_loading = false
	_rebuild_theme()


func _load_font_stack() -> void:
	_font_rye = load(FONT_RYE_PATH) as FontFile
	_font_zilla_semibold = load(FONT_ZILLA_SEMIBOLD_PATH) as FontFile
	_font_zilla_bold = load(FONT_ZILLA_BOLD_PATH) as FontFile
	_font_atkinson_base = load(FONT_ATKINSON_VARIABLE_PATH) as FontFile
	_font_mono_medium = load(FONT_MONO_MEDIUM_PATH) as FontFile
	_font_mono_semibold = load(FONT_MONO_SEMIBOLD_PATH) as FontFile

	if _font_atkinson_base != null:
		_font_atkinson_regular = _make_weight_variation(_font_atkinson_base, 400)
		_font_atkinson_semibold = _make_weight_variation(_font_atkinson_base, 600)
		_font_atkinson_bold = _make_weight_variation(_font_atkinson_base, 700)

	_font_combat_popup_msdf = _build_combat_popup_msdf_font()
	# Web builds have no system fonts, so symbols such as ★ and ◆ must come from a bundled one
	register_fallback_font(load(FONT_SYMBOLS_PATH) as FontFile)


func _make_weight_variation(base_font: FontFile, weight: int) -> FontVariation:
	var variation := FontVariation.new()
	variation.base_font = base_font
	variation.variation_opentype = {OPENTYPE_TAG_WGHT: weight}
	return variation


func _build_combat_popup_msdf_font() -> FontFile:
	var raw_bytes := FileAccess.get_file_as_bytes(FONT_MONO_SEMIBOLD_PATH)
	if raw_bytes.is_empty():
		return null
	var msdf := FontFile.new()
	msdf.data = raw_bytes
	msdf.multichannel_signed_distance_field = true
	msdf.msdf_pixel_range = 8
	msdf.msdf_size = 48
	msdf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return msdf


## Register a fallback font (symbols, or a future CJK/Cyrillic one) on every text font,
## including the engine's default, which controls without our theme use.
func register_fallback_font(fallback: Font) -> void:
	if fallback == null or _fallback_fonts.has(fallback):
		return
	_fallback_fonts.append(fallback)
	for f in [
		_font_rye, _font_zilla_semibold, _font_zilla_bold, _font_atkinson_base,
		_font_mono_medium, _font_mono_semibold, _font_combat_popup_msdf, ThemeDB.fallback_font,
	]:
		if f != null:
			var arr: Array[Font] = f.fallbacks.duplicate()
			if not arr.has(fallback):
				arr.append(fallback)
				f.fallbacks = arr


func get_role_font(role: String) -> Font:
	match role:
		"DisplayBanner":
			return _font_rye
		"HeaderSlab":
			return _font_zilla_bold if _font_zilla_bold != null else _font_zilla_semibold
		"HeaderSlabSemiBold":
			return _font_zilla_semibold
		"BodySans":
			return _font_atkinson_regular if _font_atkinson_regular != null else _font_atkinson_base
		"BodySansSemiBold":
			return _font_atkinson_semibold if _font_atkinson_semibold != null else _font_atkinson_base
		"BodySansBold":
			return _font_atkinson_bold if _font_atkinson_bold != null else _font_atkinson_base
		"MonoTelemetry":
			return _font_mono_semibold if _font_mono_semibold != null else _font_mono_medium
		"MonoTelemetryMedium":
			return _font_mono_medium
		"MicroChrome":
			return _font_atkinson_semibold if _font_atkinson_semibold != null else _font_atkinson_base
		"CombatPopupMSDF":
			return get_combat_popup_msdf_font()
	return _font_atkinson_regular if _font_atkinson_regular != null else ThemeDB.fallback_font


func get_combat_popup_msdf_font() -> FontFile:
	if _font_combat_popup_msdf == null:
		_font_combat_popup_msdf = _build_combat_popup_msdf_font()
	return _font_combat_popup_msdf


func get_banner_msdf_font() -> FontFile:
	return _font_rye


func has_pseudo_loc_cli_flag(args: PackedStringArray = PackedStringArray()) -> bool:
	var check_args: PackedStringArray = args
	if check_args.is_empty():
		check_args = OS.get_cmdline_args()
		check_args.append_array(OS.get_cmdline_user_args())
	for arg in check_args:
		if arg == "--pseudo-loc":
			return true
	return false


func detect_os_reduced_motion() -> bool:
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var res: Variant = JavaScriptBridge.eval(
			"(typeof window !== 'undefined' && window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) ? true : false"
		)
		return bool(res)
	if DisplayServer.has_method("accessibility_should_reduce_animation"):
		return bool(DisplayServer.call("accessibility_should_reduce_animation"))
	return false


static func resolve_initial_reduced_motion(
	has_saved_value: bool,
	saved_value: bool,
	os_prefers_reduced: bool
) -> bool:
	if has_saved_value:
		return saved_value
	return os_prefers_reduced


func load_settings(config_path: String = CONFIG_PATH) -> void:
	_loading = true
	var cfg := ConfigFile.new()
	var loaded_ok := (cfg.load(config_path) == OK)
	var has_saved_rm := loaded_ok and cfg.has_section_key(SECTION_ACCESSIBILITY, "reduced_motion")
	var saved_rm := bool(cfg.get_value(SECTION_ACCESSIBILITY, "reduced_motion", false)) if has_saved_rm else false
	reduced_motion = resolve_initial_reduced_motion(has_saved_rm, saved_rm, detect_os_reduced_motion())

	if loaded_ok:
		camera_shake = bool(cfg.get_value(SECTION_ACCESSIBILITY, "camera_shake", camera_shake))
		opaque_high_contrast_panels = bool(
			cfg.get_value(SECTION_ACCESSIBILITY, "opaque_high_contrast_panels", opaque_high_contrast_panels)
		)
		accent_preset = int(cfg.get_value(SECTION_ACCESSIBILITY, "accent_preset", accent_preset))
		text_scale = _snap_text_scale(float(cfg.get_value(SECTION_ACCESSIBILITY, "text_scale", text_scale)))
		pseudo_loc = bool(cfg.get_value(SECTION_ACCESSIBILITY, "pseudo_loc", pseudo_loc))
	_loading = false
	_rebuild_theme()


func save_settings(config_path: String = CONFIG_PATH) -> void:
	if _loading:
		return
	var cfg := ConfigFile.new()
	# Load existing file first so sibling sections (e.g. [audio]) are preserved.
	cfg.load(config_path)
	cfg.set_value(SECTION_ACCESSIBILITY, "reduced_motion", reduced_motion)
	cfg.set_value(SECTION_ACCESSIBILITY, "camera_shake", camera_shake)
	cfg.set_value(SECTION_ACCESSIBILITY, "opaque_high_contrast_panels", opaque_high_contrast_panels)
	cfg.set_value(SECTION_ACCESSIBILITY, "accent_preset", accent_preset)
	cfg.set_value(SECTION_ACCESSIBILITY, "text_scale", text_scale)
	cfg.set_value(SECTION_ACCESSIBILITY, "pseudo_loc", pseudo_loc)
	cfg.save(config_path)


func _snap_text_scale(val: float) -> float:
	var best: float = VALID_TEXT_SCALES[0]
	var best_dist: float = absf(val - best)
	for step in VALID_TEXT_SCALES:
		var dist := absf(val - step)
		if dist < best_dist:
			best = step
			best_dist = dist
	return best


func set_reduced_motion(val: bool) -> void:
	reduced_motion = val
	if _loading:
		return
	save_settings()
	_rebuild_theme()
	theme_updated.emit()
	settings_changed.emit()


func set_camera_shake(val: bool) -> void:
	camera_shake = val
	if _loading:
		return
	save_settings()
	settings_changed.emit()


func set_opaque_high_contrast_panels(val: bool) -> void:
	opaque_high_contrast_panels = val
	if _loading:
		return
	save_settings()
	_rebuild_theme()
	theme_updated.emit()
	settings_changed.emit()


func set_accent_preset(val: int) -> void:
	accent_preset = clampi(val, 0, ACCENT_PRESETS.size() - 1)
	if _loading:
		return
	save_settings()
	_rebuild_theme()
	theme_updated.emit()
	settings_changed.emit()


func set_text_scale(val: float) -> void:
	text_scale = _snap_text_scale(val)
	if _loading:
		return
	save_settings()
	_rebuild_theme()
	theme_updated.emit()
	settings_changed.emit()


func set_pseudo_loc(val: bool) -> void:
	pseudo_loc = val
	if _loading:
		return
	save_settings()
	settings_changed.emit()


func set_compact_viewport(val: bool) -> void:
	_compact_override_active = true
	if is_compact_viewport == val:
		return
	is_compact_viewport = val
	_rebuild_theme()
	theme_updated.emit()


func clear_compact_viewport_override() -> void:
	_compact_override_active = false
	_sync_compact_from_viewport()
	_rebuild_theme()
	theme_updated.emit()


func _on_viewport_size_changed() -> void:
	if _compact_override_active:
		return
	var prev := is_compact_viewport
	_sync_compact_from_viewport()
	if prev != is_compact_viewport:
		_rebuild_theme()
		theme_updated.emit()


func _sync_compact_from_viewport() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var sz := vp.get_visible_rect().size
	if sz.x <= 0.0 or sz.y <= 0.0:
		return
	is_compact_viewport = (sz.x < COMPACT_WIDTH_THRESHOLD or sz.y < COMPACT_HEIGHT_THRESHOLD)


func get_current_palette() -> Dictionary:
	return ACCENT_PRESETS[accent_preset]


func get_active_panel_color() -> Color:
	var palette := get_current_palette()
	return palette["panel_opaque"] if opaque_high_contrast_panels else palette["panel"]


func get_motion_scale() -> float:
	return 0.0 if reduced_motion else 1.0


func get_panel_transition_duration() -> float:
	return 0.10 if reduced_motion else 0.60


func get_cta_press_duration() -> float:
	return 0.08 if reduced_motion else 0.56


func is_grain_and_scanlines_enabled() -> bool:
	return (not reduced_motion) and (not opaque_high_contrast_panels)


func get_effective_text_scale(role: String, is_compact: bool = false) -> float:
	if role == "MicroChrome" and is_compact:
		return minf(text_scale, 1.15)
	return text_scale


func get_scaled_font_size(role: String, is_compact: bool = false) -> int:
	var base: int = int(BASE_FONT_SIZES.get(role, 16))
	var eff_scale: float = get_effective_text_scale(role, is_compact)
	var scaled: int = int(roundf(float(base) * eff_scale))
	var floor_sp: int = int(COMPACT_MIN_FONT_SIZES.get(role, 14))
	return maxi(floor_sp, scaled)


func _rebuild_theme() -> void:
	if ui_theme == null:
		ui_theme = Theme.new()

	var palette := get_current_palette()
	var panel_color: Color = get_active_panel_color()
	var primary: Color = palette["primary"]
	var text_primary: Color = palette["text_primary"]
	var text_secondary: Color = palette["text_secondary"]
	var text_inverted: Color = palette["text_inverted"]

	var body_font: Font = get_role_font("BodySans")
	var body_semibold: Font = get_role_font("BodySansSemiBold")
	var body_size: int = get_scaled_font_size("BodySans", is_compact_viewport)

	if body_font != null:
		ui_theme.default_font = body_font
	ui_theme.default_font_size = body_size

	# Base control defaults
	for ctl in ["Label", "RichTextLabel", "CheckBox", "OptionButton", "Button"]:
		var ctl_font := body_semibold if ctl in ["Button", "OptionButton"] else body_font
		if ctl_font != null:
			ui_theme.set_font("font", ctl, ctl_font)
		ui_theme.set_font_size("font_size", ctl, body_size)
		ui_theme.set_color("font_color", ctl, text_primary)

	# PanelContainer Starlight Ink Scrim style
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = panel_color
	panel_sb.border_color = primary if opaque_high_contrast_panels else primary.darkened(0.25)
	var border_w: int = 1 if opaque_high_contrast_panels else 2
	panel_sb.set_border_width_all(border_w)
	panel_sb.set_corner_radius_all(0 if opaque_high_contrast_panels else 4)
	panel_sb.set_content_margin_all(16)
	ui_theme.set_stylebox("panel", "PanelContainer", panel_sb)

	# Focus / normal / hover / pressed StyleBoxes with >= 7:1 solid-invert contrast
	var focus_sb := StyleBoxFlat.new()
	focus_sb.bg_color = Color(0, 0, 0, 0)
	focus_sb.border_color = primary
	focus_sb.set_border_width_all(2)
	focus_sb.set_corner_radius_all(2)

	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = panel_color
	btn_normal.border_color = text_secondary
	btn_normal.set_border_width_all(1)
	btn_normal.set_content_margin_all(8)

	var btn_hover := StyleBoxFlat.new()
	btn_hover.bg_color = primary
	btn_hover.border_color = primary
	btn_hover.set_border_width_all(2)
	btn_hover.set_content_margin_all(8)

	for ctl in ["Button", "OptionButton", "CheckBox"]:
		ui_theme.set_stylebox("focus", ctl, focus_sb)
		ui_theme.set_color("font_focus_color", ctl, primary)
		ui_theme.set_color("font_hover_color", ctl, text_inverted)
		ui_theme.set_color("font_pressed_color", ctl, text_inverted)

	for ctl in ["Button", "OptionButton"]:
		ui_theme.set_stylebox("normal", ctl, btn_normal)
		ui_theme.set_stylebox("hover", ctl, btn_hover)
		ui_theme.set_stylebox("pressed", ctl, btn_hover)

	# Semantic type variations (live-updated on scale / compact / preset change)
	_apply_type_variation("DisplayBanner", "Label", get_role_font("DisplayBanner"), get_scaled_font_size("DisplayBanner", is_compact_viewport), primary)
	_apply_type_variation("HeaderSlab", "Label", get_role_font("HeaderSlab"), get_scaled_font_size("HeaderSlab", is_compact_viewport), text_primary)
	_apply_type_variation("BodySans", "Label", body_font, body_size, text_primary)
	_apply_type_variation("MonoTelemetry", "Label", get_role_font("MonoTelemetry"), get_scaled_font_size("MonoTelemetry", is_compact_viewport), text_primary)
	_apply_type_variation("MicroChrome", "Label", get_role_font("MicroChrome"), get_scaled_font_size("MicroChrome", is_compact_viewport), text_secondary)
	_apply_type_variation("CombatPopupMSDF", "Label", get_combat_popup_msdf_font(), get_scaled_font_size("CombatPopupMSDF", is_compact_viewport), primary)


func _apply_type_variation(
	variation_name: String,
	base_type: String,
	font: Font,
	font_size: int,
	font_color: Color
) -> void:
	ui_theme.set_type_variation(variation_name, base_type)
	if font != null:
		ui_theme.set_font("font", variation_name, font)
	ui_theme.set_font_size("font_size", variation_name, font_size)
	ui_theme.set_color("font_color", variation_name, font_color)


## Translate a key via Godot gettext (.po) using named format placeholders (Dictionary)
## and apply --pseudo-loc transformation when active. Never calls .to_upper() on prose.
func localize(key: String, params: Variant = null, context: String = "") -> String:
	var raw: String = tr(key, context) if not context.is_empty() else tr(key)
	raw = _format_localized(raw, params)
	if pseudo_loc:
		return pseudolocalize(raw)
	return raw


## Translate a pluralizable key via Godot gettext tr_n() with named placeholders.
func localize_n(
	key: String,
	plural_key: String,
	count: int,
	params: Variant = null,
	context: String = ""
) -> String:
	var raw: String = tr_n(key, plural_key, count, context) if not context.is_empty() else tr_n(key, plural_key, count)
	var merged: Dictionary = {"count": count}
	if params is Dictionary:
		for k in params:
			merged[k] = params[k]
	raw = _format_localized(raw, merged)
	if pseudo_loc:
		return pseudolocalize(raw)
	return raw


func _format_localized(raw: String, params: Variant) -> String:
	if params == null:
		return raw
	if params is Dictionary and not params.is_empty():
		return raw.format(params)
	if params is Array and not params.is_empty():
		return raw % params
	return raw


## Wrap in [⟪ … ⟫], inject Latin-Extended diacritics (preserving {placeholders}),
## and expand total string length proportionally by +35–40%.
func pseudolocalize(text: String) -> String:
	const DIACRITICS := {
		"a": "á", "e": "é", "i": "í", "o": "ö", "u": "ü", "n": "ñ", "c": "ç", "s": "ß",
		"A": "Á", "E": "É", "I": "Í", "O": "Ö", "U": "Ü", "N": "Ñ", "C": "Ç",
	}
	var transformed := ""
	var in_placeholder := false
	for i in text.length():
		var ch: String = text[i]
		if ch == "{":
			in_placeholder = true
			transformed += ch
			continue
		if ch == "}":
			in_placeholder = false
			transformed += ch
			continue
		if in_placeholder:
			transformed += ch
		else:
			transformed += str(DIACRITICS.get(ch, ch))

	# Target +37.5% total expansion (midpoint of +35-40%), accounting for "[⟪ " + " ⟫]" (6 chars)
	const PAD_UNIT := "~áöñçß"
	var base_len := maxi(1, text.length())
	var target_total_extra := int(roundf(float(base_len) * 0.375))
	var pad_needed := maxi(0, target_total_extra - 6)
	var padding := ""
	if pad_needed > 0:
		padding = " "
		while padding.length() < pad_needed:
			padding += PAD_UNIT
		padding = padding.substr(0, pad_needed)

	return "[⟪ " + transformed + padding + " ⟫]"


## WCAG 2.1 relative luminance and contrast ratio calculator for automated palette audits.
static func compute_relative_luminance(color: Color) -> float:
	var r := _linearize_channel(color.r)
	var g := _linearize_channel(color.g)
	var b := _linearize_channel(color.b)
	return 0.2126 * r + 0.7152 * g + 0.0722 * b


static func _linearize_channel(c: float) -> float:
	if c <= 0.03928:
		return c / 12.92
	return pow((c + 0.055) / 1.055, 2.4)


static func compute_contrast_ratio(fg: Color, bg: Color) -> float:
	var l1 := compute_relative_luminance(fg)
	var l2 := compute_relative_luminance(bg)
	var lighter := maxf(l1, l2)
	var darker := minf(l1, l2)
	return (lighter + 0.05) / (darker + 0.05)
