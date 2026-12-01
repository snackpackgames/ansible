class_name PrototypeSwitcherBar
extends CanvasLayer

## THROWAWAY PROTOTYPE — Ticket #31 (Map #30)
## Floating bottom-centre prototype variant switcher bar (per prototype/UI.md).
## Visually neutral high-contrast pill so it is unmistakably a prototype tool,
## not part of the Neon Spaghetti Western UI being evaluated.
## Hidden automatically in release/production builds.

signal variant_changed(variant: String)
signal kit_toggled()
signal modal_toggled()
signal transition_replay_requested()

const VARIANTS: Array[String] = ["A", "B", "C"]

var current_index: int = 0
var _label: Label
var _kit_btn: Button
var _modal_btn: Button
var _kit_on: bool = false
var _modal_on: bool = false


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	layer = 100
	_build_bar()
	_refresh_label()


func set_variant_key(key: String) -> void:
	var idx := VARIANTS.find(key.to_upper())
	if idx >= 0:
		current_index = idx
		_refresh_label()


func set_toggles(kit_on: bool, modal_on: bool) -> void:
	_kit_on = kit_on
	_modal_on = modal_on
	_refresh_label()


func _cycle(step: int) -> void:
	current_index = posmod(current_index + step, VARIANTS.size())
	_refresh_label()
	variant_changed.emit(VARIANTS[current_index])


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	# Never intercept keys while typing in a text input
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		return
	var k := event as InputEventKey
	match k.keycode:
		KEY_BRACKETLEFT:
			_cycle(-1)
			get_viewport().set_input_as_handled()
		KEY_BRACKETRIGHT:
			_cycle(1)
			get_viewport().set_input_as_handled()
		KEY_K:
			_kit_on = not _kit_on
			_refresh_label()
			kit_toggled.emit()
			get_viewport().set_input_as_handled()
		KEY_M:
			_modal_on = not _modal_on
			_refresh_label()
			modal_toggled.emit()
			get_viewport().set_input_as_handled()
		KEY_T:
			transition_replay_requested.emit()
			get_viewport().set_input_as_handled()


func _build_bar() -> void:
	var root := Control.new()
	root.name = "PrototypeSwitcherRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var pill := PanelContainer.new()
	pill.name = "PrototypeSwitcherPill"
	pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	pill.offset_left = -315
	pill.offset_right = 315
	pill.offset_top = -42
	pill.offset_bottom = -8

	# Neutral stark monochrome pill so it clearly separates from the neon western UI
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.11, 0.12, 0.96)
	sb.border_color = Color(0.88, 0.88, 0.90, 0.92)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	sb.shadow_size = 10
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", sb)
	root.add_child(pill)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 8)
	pill.add_child(hb)

	var tag := Label.new()
	tag.text = "PROTO"
	tag.add_theme_color_override("font_color", Color(0.62, 0.62, 0.66))
	tag.add_theme_font_size_override("font_size", 10)
	hb.add_child(tag)

	var prev_btn := _make_pill_btn("◀")
	prev_btn.pressed.connect(func() -> void: _cycle(-1))
	hb.add_child(prev_btn)

	_label = Label.new()
	_label.custom_minimum_size = Vector2(212, 0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_color_override("font_color", Color(0.98, 0.98, 0.99))
	_label.add_theme_font_size_override("font_size", 12)
	hb.add_child(_label)

	var next_btn := _make_pill_btn("▶")
	next_btn.pressed.connect(func() -> void: _cycle(1))
	hb.add_child(next_btn)

	var sep := VSeparator.new()
	hb.add_child(sep)

	_kit_btn = _make_pill_btn("[K] Kit")
	_kit_btn.pressed.connect(func() -> void:
		_kit_on = not _kit_on
		_refresh_label()
		kit_toggled.emit()
	)
	hb.add_child(_kit_btn)

	_modal_btn = _make_pill_btn("[M] Modal")
	_modal_btn.pressed.connect(func() -> void:
		_modal_on = not _modal_on
		_refresh_label()
		modal_toggled.emit()
	)
	hb.add_child(_modal_btn)

	var tween_btn := _make_pill_btn("[T] Tween")
	tween_btn.pressed.connect(func() -> void: transition_replay_requested.emit())
	hb.add_child(tween_btn)


func _make_pill_btn(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color(0.95, 0.95, 0.97))
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.20, 0.20, 0.22, 1.0)
	n.set_corner_radius_all(8)
	n.content_margin_left = 8
	n.content_margin_right = 8
	n.content_margin_top = 2
	n.content_margin_bottom = 2
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.32, 0.32, 0.36, 1.0)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	return b


func _refresh_label() -> void:
	if _label == null:
		return
	var key := VARIANTS[current_index]
	var meta: Dictionary = PrototypeUIThemeKit.VARIANT_META.get(key, {})
	_label.text = String(meta.get("short", key))
	if _kit_btn != null:
		_kit_btn.text = "[K] Kit ●" if _kit_on else "[K] Kit"
	if _modal_btn != null:
		_modal_btn.text = "[M] Modal ●" if _modal_on else "[M] Modal"
