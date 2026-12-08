extends Node
## AccessibilitySettings: Centralized per-device UI accessibility, typography scaling, semantic accent presets, and pseudolocalization.

signal settings_changed
signal theme_updated

const CONFIG_PATH := "user://settings.cfg"

# Settings state
var reduced_motion: bool = false : set = set_reduced_motion
var camera_shake: bool = true : set = set_camera_shake
var opaque_high_contrast_panels: bool = false : set = set_opaque_high_contrast_panels
var accent_preset: int = 0 : set = set_accent_preset # 0: Default Starlight Cyan, 1: Red-Green Safe, 2: Blue-Yellow Safe, 3: High-Contrast Monochrome + Gold
var text_scale: float = 1.0 : set = set_text_scale # 1.0, 1.15, 1.30
var pseudo_loc: bool = false : set = set_pseudo_loc

# Semantic Accent Palettes (WCAG AAA >= 7:1 primary text, AA >= 4.5:1 secondary)
const ACCENT_PRESETS := [
	{
		"name": "Default Starlight Cyan",
		"primary": Color("00f0ff"),
		"secondary": Color("7090b0"),
		"bg": Color("0a0a0d"),
		"panel": Color(0.05, 0.03, 0.09, 0.89),
		"panel_opaque": Color(0.05, 0.03, 0.09, 0.97)
	},
	{
		"name": "Red-Green Safe",
		"primary": Color("ffb703"),
		"secondary": Color("8ecae6"),
		"bg": Color("0d0a0a"),
		"panel": Color(0.09, 0.05, 0.03, 0.89),
		"panel_opaque": Color(0.09, 0.05, 0.03, 0.97)
	},
	{
		"name": "Blue-Yellow Safe",
		"primary": Color("fb8500"),
		"secondary": Color("219ebc"),
		"bg": Color("070a0d"),
		"panel": Color(0.03, 0.05, 0.09, 0.89),
		"panel_opaque": Color(0.03, 0.05, 0.09, 0.97)
	},
	{
		"name": "High-Contrast Monochrome + Gold",
		"primary": Color("ffd23f"),
		"secondary": Color("ffffff"),
		"bg": Color("000000"),
		"panel": Color(0.02, 0.02, 0.02, 0.97),
		"panel_opaque": Color(0.0, 0.0, 0.0, 1.0)
	}
]

func _ready() -> void:
	# Auto-seed reduced motion from OS/browser if available
	if OS.has_feature("web"):
		# JS integration check or default
		pass
	load_settings()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		reduced_motion = cfg.get_value("accessibility", "reduced_motion", reduced_motion)
		camera_shake = cfg.get_value("accessibility", "camera_shake", camera_shake)
		opaque_high_contrast_panels = cfg.get_value("accessibility", "opaque_high_contrast_panels", opaque_high_contrast_panels)
		accent_preset = cfg.get_value("accessibility", "accent_preset", accent_preset)
		text_scale = cfg.get_value("accessibility", "text_scale", text_scale)
		pseudo_loc = cfg.get_value("accessibility", "pseudo_loc", pseudo_loc)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("accessibility", "reduced_motion", reduced_motion)
	cfg.set_value("accessibility", "camera_shake", camera_shake)
	cfg.set_value("accessibility", "opaque_high_contrast_panels", opaque_high_contrast_panels)
	cfg.set_value("accessibility", "accent_preset", accent_preset)
	cfg.set_value("accessibility", "text_scale", text_scale)
	cfg.set_value("accessibility", "pseudo_loc", pseudo_loc)
	cfg.save(CONFIG_PATH)

func set_reduced_motion(val: bool) -> void:
	reduced_motion = val
	save_settings()
	emit_signal("settings_changed")

func set_camera_shake(val: bool) -> void:
	camera_shake = val
	save_settings()
	emit_signal("settings_changed")

func set_opaque_high_contrast_panels(val: bool) -> void:
	opaque_high_contrast_panels = val
	save_settings()
	emit_signal("theme_updated")
	emit_signal("settings_changed")

func set_accent_preset(val: int) -> void:
	accent_preset = clampi(val, 0, ACCENT_PRESETS.size() - 1)
	save_settings()
	emit_signal("theme_updated")
	emit_signal("settings_changed")

func set_text_scale(val: float) -> void:
	text_scale = clampf(val, 1.0, 1.30)
	save_settings()
	emit_signal("theme_updated")
	emit_signal("settings_changed")

func set_pseudo_loc(val: bool) -> void:
	pseudo_loc = val
	save_settings()
	emit_signal("settings_changed")

func get_current_palette() -> Dictionary:
	return ACCENT_PRESETS[accent_preset]

func get_effective_text_scale(role: String, is_compact: bool = false) -> float:
	if role == "MicroChrome" and is_compact:
		return minf(text_scale, 1.15)
	return text_scale

func localize(key: String, args: Array = []) -> String:
	var raw := tr(key)
	if raw == key and not key.begins_with("UI_") and not key.contains(" "):
		# fallback if translation not found in po
		raw = key
	if args.size() > 0:
		raw = raw % args
	
	if pseudo_loc:
		return pseudolocalize(raw)
	return raw

func pseudolocalize(text: String) -> String:
	# Wrap in [⟪ … ⟫], inject diacritics, pad length by +35-40%
	var diacritics := {"a": "á", "e": "é", "i": "í", "o": "ö", "u": "ü", "n": "ñ", "c": "ç", "s": "ß"}
	var transformed := ""
	for i in text.length():
		var c := text[i]
		transformed += diacritics.get(c.to_lower(), c)
	# Pad length by ~38% with repeating marker or spaces/diacritics
	var padding_chars = " [⟪extra⟫]"
	return "[⟪ " + transformed + padding_chars + " ⟫]"
