class_name PrototypeSwarmSwitcherBar
extends CanvasLayer

## THROWAWAY PROTOTYPE — Ticket #68 (Map #6)
## Floating bottom-centre variant switcher pill (A / B / C) + Formation cycler (3v1..4v8) +
## Viewport aspect cycler (Web 16:9 / Mobile Landscape / Mobile Portrait) + PendingIntent toggle +
## live ergonomics telemetry (min screen-space enemy separation px, overlap count, camera mode).
## Also manages behind-HUD AUTO widescreen letterbox bars (layer = 5) and CRIT flash.
## Hidden automatically in release/production builds.

signal variant_changed(variant: String)
signal formation_cycled()
signal viewport_cycled()
signal intents_toggled()

const VARIANTS: Array[String] = ["A", "B", "C"]
const VIEWPORTS: Array[Dictionary] = [
	{"id": "web", "label": "WEB 16:9", "size": Vector2i(1280, 720)},
	{"id": "mobile_land", "label": "MOB 19.5:9", "size": Vector2i(960, 440)},
	{"id": "mobile_port", "label": "MOB 9:16", "size": Vector2i(460, 840)},
]

var current_index: int = 0
var viewport_index: int = 0
var formation_label: String = "4v8"
var intents_enabled: bool = true

var _letterbox_layer: CanvasLayer
var _top_bar: ColorRect
var _bot_bar: ColorRect
var _crit_flash: ColorRect
var _crit_flash_alpha: float = 0.0

var _variant_label: Label
var _form_btn: Button
var _vp_btn: Button
var _intent_btn: Button
var _telemetry_label: Label


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	layer = 100
	_build_letterbox_layer()
	_build_switcher_ui()
	_refresh_labels()


func _build_letterbox_layer() -> void:
	# Dedicated CanvasLayer behind PrototypeSwarmHUD (layer = 10) per Ticket #9 locked spec!
	_letterbox_layer = CanvasLayer.new()
	_letterbox_layer.name = "CinemaLetterboxLayer"
	_letterbox_layer.layer = 5
	add_child(_letterbox_layer)

	_top_bar = ColorRect.new()
	_top_bar.color = Color(0.02, 0.01, 0.04, 1.0)
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = 0.0
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letterbox_layer.add_child(_top_bar)

	_bot_bar = ColorRect.new()
	_bot_bar.color = Color(0.02, 0.01, 0.04, 1.0)
	_bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bot_bar.offset_top = 0.0
	_bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letterbox_layer.add_child(_bot_bar)

	_crit_flash = ColorRect.new()
	_crit_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crit_flash.color = Color(1.0, 0.86, 0.42, 0.0)
	_crit_flash.visible = false
	_crit_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letterbox_layer.add_child(_crit_flash)


func set_letterbox_amount(amount: float) -> void:
	var h := clampf(amount, 0.0, 1.0) * 52.0
	if _top_bar != null:
		_top_bar.offset_bottom = h
	if _bot_bar != null:
		_bot_bar.offset_top = -h


func trigger_crit_flash(intensity: float) -> void:
	_crit_flash_alpha = maxf(_crit_flash_alpha, clampf(intensity, 0.0, 0.85))


func _process(delta: float) -> void:
	if _crit_flash != null and _crit_flash_alpha > 0.005:
		var raw_delta := delta / maxf(Engine.time_scale, 0.04)
		_crit_flash_alpha = maxf(0.0, _crit_flash_alpha - raw_delta * 3.8)
		_crit_flash.color = Color(1.0, 0.86, 0.42, _crit_flash_alpha * 0.42)
		_crit_flash.visible = _crit_flash_alpha > 0.005


func _make_pill_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 6
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


func _style_pill_btn(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _make_pill_style(Color(0.16, 0.17, 0.22, 0.96), Color(0.45, 0.48, 0.56)))
	btn.add_theme_stylebox_override("hover", _make_pill_style(Color(0.24, 0.26, 0.34, 0.98), Color(0.95, 0.96, 1.0)))
	btn.add_theme_stylebox_override("pressed", _make_pill_style(Color(0.30, 0.34, 0.44, 1.0), Color(0.35, 0.95, 1.0)))
	btn.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	btn.add_theme_font_size_override("font_size", 11)


func _build_switcher_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Stark neutral telemetry badge in top-right below TopBar so it's unmistakably prototype tooling
	var telem_p := PanelContainer.new()
	telem_p.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	telem_p.offset_right = -14
	telem_p.offset_left = -310
	telem_p.offset_top = 60
	telem_p.offset_bottom = 112
	telem_p.add_theme_stylebox_override("panel", _make_pill_style(Color(0.08, 0.09, 0.12, 0.90), Color(0.60, 0.64, 0.72)))
	telem_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(telem_p)

	_telemetry_label = Label.new()
	_telemetry_label.text = "PROTOTYPE TELEMETRY"
	_telemetry_label.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	_telemetry_label.add_theme_font_size_override("font_size", 10)
	telem_p.add_child(_telemetry_label)

	# Floating bottom-centre prototype switcher pill
	var bar_wrap := CenterContainer.new()
	bar_wrap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar_wrap.offset_top = -46
	bar_wrap.offset_bottom = -6
	bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_wrap)

	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", _make_pill_style(Color(0.09, 0.10, 0.13, 0.96), Color(0.85, 0.88, 0.94)))
	bar_wrap.add_child(pill)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	pill.add_child(hb)

	var prev_b := Button.new()
	prev_b.text = "◀"
	prev_b.custom_minimum_size = Vector2(30, 26)
	_style_pill_btn(prev_b)
	prev_b.pressed.connect(func() -> void: _cycle(-1))
	hb.add_child(prev_b)

	_variant_label = Label.new()
	_variant_label.text = "A · Chevron Terrace + 3D Tap"
	_variant_label.add_theme_color_override("font_color", Color(1.0, 0.98, 0.90))
	_variant_label.add_theme_font_size_override("font_size", 11)
	hb.add_child(_variant_label)

	var next_b := Button.new()
	next_b.text = "▶"
	next_b.custom_minimum_size = Vector2(30, 26)
	_style_pill_btn(next_b)
	next_b.pressed.connect(func() -> void: _cycle(1))
	hb.add_child(next_b)

	var sep := VSeparator.new()
	hb.add_child(sep)

	_form_btn = Button.new()
	_form_btn.text = "[F4] 4v8"
	_style_pill_btn(_form_btn)
	_form_btn.pressed.connect(func() -> void: formation_cycled.emit())
	hb.add_child(_form_btn)

	_vp_btn = Button.new()
	_vp_btn.text = "[F5] WEB 16:9"
	_style_pill_btn(_vp_btn)
	_vp_btn.pressed.connect(func() -> void: viewport_cycled.emit())
	hb.add_child(_vp_btn)

	_intent_btn = Button.new()
	_intent_btn.text = "[F6] INTENTS: ON"
	_style_pill_btn(_intent_btn)
	_intent_btn.pressed.connect(func() -> void: intents_toggled.emit())
	hb.add_child(_intent_btn)


func set_variant_key(key: String) -> void:
	var idx := VARIANTS.find(key.to_upper())
	if idx >= 0:
		current_index = idx
		_refresh_labels()


func set_formation_label(lbl: String) -> void:
	formation_label = lbl
	_refresh_labels()


func set_viewport_index(idx: int) -> void:
	viewport_index = posmod(idx, VIEWPORTS.size())
	_refresh_labels()


func set_intents_enabled(on: bool) -> void:
	intents_enabled = on
	_refresh_labels()


func update_telemetry(variant: String, mode_label: String, min_sep_px: float, overlap_pairs: int, cam_t: Dictionary) -> void:
	if _telemetry_label == null:
		return
	var meta: Dictionary = PrototypeSwarmVariants.VARIANT_META.get(variant, {})
	var sep_str := "N/A" if min_sep_px > 900.0 else ("%dpx" % int(round(min_sep_px)))
	var status_ok := "CLEAR" if overlap_pairs == 0 else ("%d CLOSE" % overlap_pairs)
	_telemetry_label.text = "PROTO #%s · %s\nMIN ENEMY SEP: %s (%s) | MODE: %s\nCAM: %s · FOV %.0f°" % [
		variant,
		String(meta.get("ergonomics", "")),
		sep_str,
		status_ok,
		mode_label.to_upper(),
		String(cam_t.get("last_cut", "")),
		float(cam_t.get("fov", 46.0)),
	]


func _refresh_labels() -> void:
	var v := VARIANTS[current_index]
	var meta: Dictionary = PrototypeSwarmVariants.VARIANT_META.get(v, {})
	if _variant_label != null:
		_variant_label.text = String(meta.get("short", v))
	if _form_btn != null:
		_form_btn.text = "[F4] " + formation_label.to_upper()
	if _vp_btn != null:
		_vp_btn.text = "[F5] " + String(VIEWPORTS[viewport_index]["label"])
	if _intent_btn != null:
		_intent_btn.text = "[F6] INTENTS: " + ("ON" if intents_enabled else "OFF")


func _cycle(step: int) -> void:
	current_index = posmod(current_index + step, VARIANTS.size())
	_refresh_labels()
	variant_changed.emit(VARIANTS[current_index])


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		return
	var k := event as InputEventKey
	match k.keycode:
		KEY_LEFT, KEY_BRACKETLEFT:
			_cycle(-1)
			get_viewport().set_input_as_handled()
		KEY_RIGHT, KEY_BRACKETRIGHT:
			_cycle(1)
			get_viewport().set_input_as_handled()
		KEY_F1:
			set_variant_key("A")
			variant_changed.emit("A")
			get_viewport().set_input_as_handled()
		KEY_F2:
			set_variant_key("B")
			variant_changed.emit("B")
			get_viewport().set_input_as_handled()
		KEY_F3:
			set_variant_key("C")
			variant_changed.emit("C")
			get_viewport().set_input_as_handled()
		KEY_F4:
			formation_cycled.emit()
			get_viewport().set_input_as_handled()
		KEY_F5:
			viewport_cycled.emit()
			get_viewport().set_input_as_handled()
		KEY_F6:
			intents_toggled.emit()
			get_viewport().set_input_as_handled()
