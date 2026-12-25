class_name LandscapeGuard
extends CanvasLayer
## Starlight Ink orientation & resolution floor guard overlay.
## Activates whenever the viewport is portrait (width < height) or below 640x360 CSS px,
## and auto-dismisses once a valid landscape viewport is restored.

var _overlay: ColorRect
var _title_label: Label
var _message_label: Label


func _ready() -> void:
	layer = 100
	_build_guard_ui()
	var responsive := get_node_or_null("/root/ResponsiveLayout")
	if responsive != null and responsive.has_signal("guard_status_changed"):
		responsive.guard_status_changed.connect(_on_guard_status_changed)
		_on_guard_status_changed(responsive.is_guard_active, responsive.guard_reason)


func _exit_tree() -> void:
	var responsive := get_node_or_null("/root/ResponsiveLayout")
	if responsive != null and responsive.has_signal("guard_status_changed"):
		if responsive.guard_status_changed.is_connected(_on_guard_status_changed):
			responsive.guard_status_changed.disconnect(_on_guard_status_changed)


func _build_guard_ui() -> void:
	_overlay = ColorRect.new()
	_overlay.name = "GuardOverlay"
	_overlay.color = Color(0.055, 0.051, 0.067, 0.96)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	add_child(_overlay)

	var acc := get_node_or_null("/root/AccessibilitySettings")
	if acc != null and acc.ui_theme != null:
		_overlay.theme = acc.ui_theme

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)

	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.051, 0.067, 0.97)
	sb.border_color = Color("#38F0FF")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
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

	_title_label = Label.new()
	_title_label.name = "GuardTitle"
	_title_label.theme_type_variation = &"HeaderSlab"
	_title_label.text = "ROTATE DEVICE / WIDEN WINDOW"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_color_override("font_color", Color("#38F0FF"))
	vbox.add_child(_title_label)

	_message_label = Label.new()
	_message_label.name = "GuardMessage"
	_message_label.theme_type_variation = &"BodySans"
	_message_label.text = "Ansible requires landscape orientation (min 640x360px)."
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.add_theme_color_override("font_color", Color("#F2EBDC"))
	vbox.add_child(_message_label)


func is_guard_visible() -> bool:
	return _overlay != null and _overlay.visible


func get_guard_message() -> String:
	return _message_label.text if _message_label != null else ""


func _on_guard_status_changed(active: bool, reason: String) -> void:
	if _overlay != null:
		_overlay.visible = active
	if active and _message_label != null:
		if reason == "PORTRAIT_DETECTED":
			_message_label.text = "Please rotate your device to landscape mode."
		else:
			_message_label.text = "Viewport is below the 640x360px interactive floor."
