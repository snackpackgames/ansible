class_name SafeAreaFrame
extends Control

## Container that keeps interactive UI inside safe-area insets
## while allowing background/3D elements to remain edge-to-edge.

@export var apply_left: bool = true
@export var apply_right: bool = true
@export var apply_top: bool = true
@export var apply_bottom: bool = true


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	# Connect to ResponsiveLayout if present
	var responsive := get_node_or_null("/root/ResponsiveLayout")
	if responsive and responsive.has_signal("insets_changed"):
		responsive.insets_changed.connect(_on_insets_changed)
	_update_margins()


func _on_insets_changed(_insets: Rect2i) -> void:
	_update_margins()


func _update_margins() -> void:
	var insets := DisplayServer.get_display_safe_area()
	# Apply breathing room margins or anchor adjustments
	var l := insets.position.x if apply_left else 0
	var t := insets.position.y if apply_top else 0
	var r := max(0, DisplayServer.window_get_size().x - (insets.position.x + insets.size.x)) if apply_right else 0
	var b := max(0, DisplayServer.window_get_size().y - (insets.position.y + insets.size.y)) if apply_bottom else 0

	offset_left = l
	offset_top = t
	offset_right = -r
	offset_bottom = -b
