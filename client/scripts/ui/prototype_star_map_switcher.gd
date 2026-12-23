class_name PrototypeStarMapSwitcher
extends CanvasLayer
## THROWAWAY PROTOTYPE — Ticket #20 (Map #16)
## Floating bottom-centre neutral prototype switcher bar (per prototype/UI.md).
## Hidden automatically in release/production builds.

signal variant_changed(variant: String)
signal ship_cycle_requested
signal jury_rigged_toggled
signal viewport_mode_toggled
signal reset_requested

const VARIANTS: Array[String] = ["A", "B", "C", "D"]
const VARIANT_NAMES: Dictionary = {
	"A": "A · Chart & Drawer",
	"B": "B · Thumb-Arc Deck",
	"C": "C · Tactical Radar Split",
	"D": "D · Hybrid Frontier",
}

var current_index: int = 3
var _label: Label
var _ship_btn: Button
var _jury_btn: Button
var _vp_btn: Button

var _ship_name: String = "Dustrunner"
var _jury_on: bool = false
var _phone_mode: bool = false


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	layer = 100
	_build_bar()
	_refresh()


func set_state(variant_key: String, ship_name: String, jury_on: bool, phone_mode: bool) -> void:
	var idx := VARIANTS.find(variant_key.to_upper())
	if idx >= 0:
		current_index = idx
	_ship_name = ship_name
	_jury_on = jury_on
	_phone_mode = phone_mode
	_refresh()


func _cycle(step: int) -> void:
	current_index = posmod(current_index + step, VARIANTS.size())
	_refresh()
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
		KEY_S:
			ship_cycle_requested.emit()
			get_viewport().set_input_as_handled()
		KEY_J:
			jury_rigged_toggled.emit()
			get_viewport().set_input_as_handled()
		KEY_V:
			viewport_mode_toggled.emit()
			get_viewport().set_input_as_handled()
		KEY_R:
			reset_requested.emit()
			get_viewport().set_input_as_handled()


func _build_bar() -> void:
	var root := Control.new()
	root.name = "PrototypeSwitcherRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var anchor := HBoxContainer.new()
	anchor.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	anchor.offset_top = -44
	anchor.offset_bottom = -8
	anchor.alignment = BoxContainer.ALIGNMENT_CENTER
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(anchor)

	var pill := PanelContainer.new()
	pill.name = "PrototypeSwitcherPill"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.11, 0.13, 0.96)
	sb.border_color = Color(0.86, 0.86, 0.90, 0.90)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	sb.shadow_size = 10
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", sb)
	anchor.add_child(pill)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 6)
	pill.add_child(hb)

	var tag := Label.new()
	tag.text = "PROTO #20"
	tag.add_theme_color_override("font_color", Color(0.62, 0.62, 0.68))
	tag.add_theme_font_size_override("font_size", 10)
	hb.add_child(tag)

	var prev_btn := _make_pill_btn("◀")
	prev_btn.pressed.connect(func() -> void: _cycle(-1))
	hb.add_child(prev_btn)

	_label = Label.new()
	_label.custom_minimum_size = Vector2(180, 0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_color_override("font_color", Color(0.98, 0.98, 0.99))
	_label.add_theme_font_size_override("font_size", 12)
	hb.add_child(_label)

	var next_btn := _make_pill_btn("▶")
	next_btn.pressed.connect(func() -> void: _cycle(1))
	hb.add_child(next_btn)

	hb.add_child(VSeparator.new())

	_ship_btn = _make_pill_btn("[S] Ship")
	_ship_btn.pressed.connect(func() -> void: ship_cycle_requested.emit())
	hb.add_child(_ship_btn)

	_jury_btn = _make_pill_btn("[J] Jury-Rig")
	_jury_btn.pressed.connect(func() -> void: jury_rigged_toggled.emit())
	hb.add_child(_jury_btn)

	_vp_btn = _make_pill_btn("[V] Wide 1280")
	_vp_btn.pressed.connect(func() -> void: viewport_mode_toggled.emit())
	hb.add_child(_vp_btn)

	var reset_btn := _make_pill_btn("[R] Reset")
	reset_btn.pressed.connect(func() -> void: reset_requested.emit())
	hb.add_child(reset_btn)


func _make_pill_btn(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color(0.95, 0.95, 0.97))
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.20, 0.20, 0.23, 1.0)
	n.set_corner_radius_all(8)
	n.content_margin_left = 8
	n.content_margin_right = 8
	n.content_margin_top = 3
	n.content_margin_bottom = 3
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.32, 0.32, 0.38, 1.0)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	return b


func _refresh() -> void:
	if _label == null:
		return
	var key := VARIANTS[current_index]
	_label.text = String(VARIANT_NAMES.get(key, key))
	_ship_btn.text = "[S] %s" % _ship_name
	_jury_btn.text = "[J] Jury-Rig ●" if _jury_on else "[J] Jury-Rig"
	_vp_btn.text = "[V] Phone 844×390" if _phone_mode else "[V] Wide 1280"
