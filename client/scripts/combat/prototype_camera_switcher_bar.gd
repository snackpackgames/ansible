class_name PrototypeCameraSwitcherBar
extends CanvasLayer

## THROWAWAY PROTOTYPE — Ticket #9 (Map #6)
## Floating bottom-centre camera choreography variant switcher + director cue deck +
## widescreen cinema letterbox + crit flash overlay + live camera telemetry strip.
## Visually neutral stark pill so it is unmistakably a prototype evaluation tool.
## Hidden automatically in release/production builds.

signal variant_changed(variant: String)
signal cue_requested(cue_name: String)
signal formation_toggled()
signal hitstop_toggled(enabled: bool)
signal letterbox_cycled(mode: String)

const VARIANTS: Array[String] = ["A", "B", "C"]
const LETTERBOX_MODES: Array[String] = ["auto", "on", "off"]

var current_index: int = 0
var _letterbox_idx: int = 0
var _hitstop_on: bool = true
var _is_swarm_4v6: bool = false
var _show_cues: bool = false

var _top_bar: ColorRect
var _bot_bar: ColorRect
var _crit_flash: ColorRect
var _crit_flash_alpha: float = 0.0

var _variant_label: Label
var _telemetry_label: Label
var _cue_drawer: PanelContainer
var _cues_btn: Button
var _formation_btn: Button
var _hitstop_btn: Button
var _lb_btn: Button


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	layer = 100
	_build_ui()
	_refresh_labels()


func set_variant_key(key: String) -> void:
	var idx := VARIANTS.find(key.to_upper())
	if idx >= 0:
		current_index = idx
		_refresh_labels()


func set_formation_swarm(is_swarm: bool) -> void:
	_is_swarm_4v6 = is_swarm
	_refresh_labels()


func set_letterbox_amount(amount: float) -> void:
	var h := clampf(amount, 0.0, 1.0) * 56.0
	if _top_bar != null:
		_top_bar.offset_bottom = h
	if _bot_bar != null:
		_bot_bar.offset_top = -h


func trigger_crit_flash(intensity: float) -> void:
	_crit_flash_alpha = maxf(_crit_flash_alpha, clampf(intensity, 0.0, 0.85))


func update_telemetry(t: Dictionary) -> void:
	if _telemetry_label == null:
		return
	var ts_str := "%.2fx" % float(t.get("time_scale", 1.0))
	if float(t.get("time_scale", 1.0)) < 0.95:
		ts_str = "HIT-STOP " + ts_str
	_telemetry_label.text = "%s  ·  %s\nFOV %.1f°  |  ROLL %+.1f°  |  %s  |  %s" % [
		String(t.get("last_cut", "")),
		String(t.get("cut_style", "")),
		float(t.get("fov", 45.0)),
		float(t.get("roll_deg", 0.0)),
		ts_str,
		String(t.get("formation", "3v3")),
	]


func _process(delta: float) -> void:
	if _crit_flash != null and _crit_flash_alpha > 0.005:
		var raw_delta := delta / maxf(Engine.time_scale, 0.04)
		_crit_flash_alpha = maxf(0.0, _crit_flash_alpha - raw_delta * 3.8)
		_crit_flash.color = Color(1.0, 0.86, 0.42, _crit_flash_alpha * 0.42)
		_crit_flash.visible = _crit_flash_alpha > 0.005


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
		KEY_C:
			_toggle_cues()
			get_viewport().set_input_as_handled()
		KEY_H:
			_toggle_hitstop()
			get_viewport().set_input_as_handled()
		KEY_L:
			_cycle_letterbox()
			get_viewport().set_input_as_handled()
		KEY_F4:
			_toggle_formation()
			get_viewport().set_input_as_handled()


func _toggle_cues() -> void:
	_show_cues = not _show_cues
	if _cue_drawer != null:
		_cue_drawer.visible = _show_cues
	_refresh_labels()


func _toggle_hitstop() -> void:
	_hitstop_on = not _hitstop_on
	_refresh_labels()
	hitstop_toggled.emit(_hitstop_on)


func _cycle_letterbox() -> void:
	_letterbox_idx = (_letterbox_idx + 1) % LETTERBOX_MODES.size()
	_refresh_labels()
	letterbox_cycled.emit(LETTERBOX_MODES[_letterbox_idx])


func _toggle_formation() -> void:
	_is_swarm_4v6 = not _is_swarm_4v6
	_refresh_labels()
	formation_toggled.emit()


func _build_ui() -> void:
	# Cinema letterbox & crit flash sit at layer 5 (BEHIND NeonWesternHUD layer 10)
	var cinema_layer := CanvasLayer.new()
	cinema_layer.name = "CameraCinemaOverlayLayer"
	cinema_layer.layer = 5
	add_child(cinema_layer)

	var cinema_root := Control.new()
	cinema_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	cinema_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cinema_layer.add_child(cinema_root)

	# Full-screen warm gold crit impact flash (non-blocking)
	_crit_flash = ColorRect.new()
	_crit_flash.name = "CritFlashOverlay"
	_crit_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crit_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crit_flash.color = Color(1.0, 0.86, 0.42, 0.0)
	_crit_flash.visible = false
	cinema_root.add_child(_crit_flash)

	# Widescreen 2.39:1 cinema letterbox bars framing the 3D scene behind HUD chrome
	_top_bar = ColorRect.new()
	_top_bar.name = "LetterboxTop"
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = 0.0
	_top_bar.color = Color(0.02, 0.01, 0.04, 0.96)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cinema_root.add_child(_top_bar)

	_bot_bar = ColorRect.new()
	_bot_bar.name = "LetterboxBottom"
	_bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bot_bar.offset_top = 0.0
	_bot_bar.color = Color(0.02, 0.01, 0.04, 0.96)
	_bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cinema_root.add_child(_bot_bar)

	var root := Control.new()
	root.name = "CameraProtoRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Compact Live Camera Telemetry Chip tucked cleanly in open top-right sky (below [R] SHADER)
	var tel_panel := PanelContainer.new()
	tel_panel.name = "CameraTelemetryChip"
	tel_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tel_panel.offset_left = -336
	tel_panel.offset_right = -18
	tel_panel.offset_top = 84
	tel_panel.offset_bottom = 122
	tel_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.07, 0.07, 0.09, 0.86)
	tsb.border_color = Color(0.55, 0.58, 0.66, 0.60)
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(8)
	tsb.content_margin_left = 10
	tsb.content_margin_right = 10
	tsb.content_margin_top = 4
	tsb.content_margin_bottom = 4
	tel_panel.add_theme_stylebox_override("panel", tsb)
	root.add_child(tel_panel)

	_telemetry_label = Label.new()
	_telemetry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_telemetry_label.add_theme_font_size_override("font_size", 11)
	_telemetry_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	_telemetry_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tel_panel.add_child(_telemetry_label)

	# Optional Director Cue Drawer (toggled via [C]) for 1-click choreography testing
	_cue_drawer = PanelContainer.new()
	_cue_drawer.name = "CameraCueDrawer"
	_cue_drawer.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_cue_drawer.offset_left = -390
	_cue_drawer.offset_right = 390
	_cue_drawer.offset_top = -84
	_cue_drawer.offset_bottom = -48
	_cue_drawer.visible = false
	var dsb := _make_pill_style()
	dsb.set_corner_radius_all(12)
	_cue_drawer.add_theme_stylebox_override("panel", dsb)
	root.add_child(_cue_drawer)

	var cue_hb := HBoxContainer.new()
	cue_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	cue_hb.add_theme_constant_override("separation", 6)
	_cue_drawer.add_child(cue_hb)

	var cues := [
		["Establish", "establish"],
		["Idle Pan", "idle"],
		["Command", "command"],
		["Target", "target"],
		["AoE Lock", "aoe"],
		["Basic", "basic_cutin"],
		["Skill Cut-In", "skill_cutin"],
		["CRIT!", "crit_cutin"],
		["Impact", "impact"],
		["Victory", "victory"],
	]
	for item in cues:
		var b := _make_pill_btn(String(item[0]))
		var cue_id := String(item[1])
		b.pressed.connect(func() -> void: cue_requested.emit(cue_id))
		cue_hb.add_child(b)

	# Floating Bottom-Centre Prototype Variant Switcher Pill
	var pill := PanelContainer.new()
	pill.name = "CameraProtoSwitcherPill"
	pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	pill.offset_left = -415
	pill.offset_right = 415
	pill.offset_top = -42
	pill.offset_bottom = -8
	pill.add_theme_stylebox_override("panel", _make_pill_style())
	root.add_child(pill)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 7)
	pill.add_child(hb)

	var tag := Label.new()
	tag.text = "CAM PROTO"
	tag.add_theme_color_override("font_color", Color(0.62, 0.64, 0.70))
	tag.add_theme_font_size_override("font_size", 10)
	hb.add_child(tag)

	var prev_btn := _make_pill_btn("◀")
	prev_btn.pressed.connect(func() -> void: _cycle(-1))
	hb.add_child(prev_btn)

	_variant_label = Label.new()
	_variant_label.custom_minimum_size = Vector2(238, 0)
	_variant_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_variant_label.add_theme_color_override("font_color", Color(0.98, 0.98, 0.99))
	_variant_label.add_theme_font_size_override("font_size", 12)
	hb.add_child(_variant_label)

	var next_btn := _make_pill_btn("▶")
	next_btn.pressed.connect(func() -> void: _cycle(1))
	hb.add_child(next_btn)

	hb.add_child(VSeparator.new())

	_cues_btn = _make_pill_btn("[C] Cues")
	_cues_btn.pressed.connect(_toggle_cues)
	hb.add_child(_cues_btn)

	_formation_btn = _make_pill_btn("[F4] 3v3")
	_formation_btn.pressed.connect(_toggle_formation)
	hb.add_child(_formation_btn)

	_hitstop_btn = _make_pill_btn("[H] HitStop ●")
	_hitstop_btn.pressed.connect(_toggle_hitstop)
	hb.add_child(_hitstop_btn)

	_lb_btn = _make_pill_btn("[L] Bars:AUTO")
	_lb_btn.pressed.connect(_cycle_letterbox)
	hb.add_child(_lb_btn)


func _make_pill_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.11, 0.13, 0.96)
	sb.border_color = Color(0.88, 0.88, 0.92, 0.90)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	sb.shadow_size = 10
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


func _make_pill_btn(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color(0.95, 0.95, 0.97))
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.20, 0.21, 0.24, 1.0)
	n.set_corner_radius_all(8)
	n.content_margin_left = 8
	n.content_margin_right = 8
	n.content_margin_top = 2
	n.content_margin_bottom = 2
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.34, 0.35, 0.40, 1.0)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	return b


func _refresh_labels() -> void:
	if _variant_label == null:
		return
	var key := VARIANTS[current_index]
	var meta: Dictionary = PrototypeCameraVariants.VARIANT_META.get(key, {})
	_variant_label.text = String(meta.get("short", key))
	if _cues_btn != null:
		_cues_btn.text = "[C] Cues ●" if _show_cues else "[C] Cues"
	if _formation_btn != null:
		_formation_btn.text = "[F4] 4v6 Swarm ●" if _is_swarm_4v6 else "[F4] 3v3 Classic"
	if _hitstop_btn != null:
		_hitstop_btn.text = "[H] HitStop ●" if _hitstop_on else "[H] HitStop ○"
	if _lb_btn != null:
		_lb_btn.text = "[L] Bars:" + LETTERBOX_MODES[_letterbox_idx].to_upper()
