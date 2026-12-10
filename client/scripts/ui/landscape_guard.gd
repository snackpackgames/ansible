class_name LandscapeGuard
extends CanvasLayer

## Starlight Ink orientation & resolution floor guard overlay.
## Displays a warning banner when viewport is portrait or below 640x360.

var _overlay: ColorRect
var _label: Label


func _ready() -> void:
	layer = 100
	_build_guard_ui()
	var responsive := get_node_or_null("/root/ResponsiveLayout")
	if responsive and responsive.has_signal("guard_status_changed"):
		responsive.guard_status_changed.connect(_on_guard_status_changed)
		_on_guard_status_changed(responsive.is_guard_active, responsive.guard_reason)


func _build_guard_ui() -> void:
	_overlay = ColorRect.new()
	_overlay.color = Color(0.04, 0.02, 0.08, 0.96)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	add_child(_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)

	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.04, 0.14, 0.98)
	sb.border_color = Color(1.0, 0.72, 0.26, 1.0) # Amber neon western border
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	sb.corner_detail = 1
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "⚠️ ROTATE DEVICE / WIDEN WINDOW"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.72, 0.26, 1.0))
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	_label = Label.new()
	_label.text = "Ansible requires landscape orientation (min 640×360px)."
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.86, 1.0))
	_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_label)


func _on_guard_status_changed(active: bool, reason: String) -> void:
	if _overlay:
		_overlay.visible = active
	if active:
		if reason == "PORTRAIT_DETECTED":
			_label.text = "Please rotate your device to landscape mode."
		else:
			_label.text = "Viewport is below the 640×360px interactive floor."
