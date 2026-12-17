class_name SafeAreaFrame
extends Control
## SafeAreaFrame: Keeps interactive HUD and menu roots inside native or Web CSS
## env(safe-area-inset-*) margins and clamps outer HUD chrome to 1440dp on ultrawide displays,
## while 3D viewports and full-screen modal dimmers remain edge-to-edge.

@export var apply_left: bool = true
@export var apply_right: bool = true
@export var apply_top: bool = true
@export var apply_bottom: bool = true
@export var clamp_wide_hud: bool = true


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if Engine.is_editor_hint():
		return
	var responsive := get_node_or_null("/root/ResponsiveLayout")
	if responsive != null:
		if responsive.has_signal("safe_margins_changed"):
			responsive.safe_margins_changed.connect(_on_layout_changed)
		elif responsive.has_signal("insets_changed"):
			responsive.insets_changed.connect(_on_insets_changed)
		if responsive.has_signal("tier_changed"):
			responsive.tier_changed.connect(_on_tier_changed)
	update_margins()


func _exit_tree() -> void:
	var responsive := get_node_or_null("/root/ResponsiveLayout")
	if responsive == null:
		return
	if responsive.has_signal("safe_margins_changed") and responsive.safe_margins_changed.is_connected(_on_layout_changed):
		responsive.safe_margins_changed.disconnect(_on_layout_changed)
	if responsive.has_signal("insets_changed") and responsive.insets_changed.is_connected(_on_insets_changed):
		responsive.insets_changed.disconnect(_on_insets_changed)
	if responsive.has_signal("tier_changed") and responsive.tier_changed.is_connected(_on_tier_changed):
		responsive.tier_changed.disconnect(_on_tier_changed)


func _on_layout_changed(_margins: Dictionary) -> void:
	update_margins()


func _on_insets_changed(_insets: Rect2i) -> void:
	update_margins()


func _on_tier_changed(_tier: int) -> void:
	update_margins()


func update_margins() -> void:
	var responsive := get_node_or_null("/root/ResponsiveLayout")
	var margins: Dictionary = {"left": 0, "top": 0, "right": 0, "bottom": 0}
	var wide_pad: float = 0.0

	if responsive != null and responsive.has_method("get_safe_area_margins"):
		margins = responsive.call("get_safe_area_margins")
		if clamp_wide_hud and responsive.has_method("get_wide_hud_horizontal_padding"):
			wide_pad = float(responsive.call("get_wide_hud_horizontal_padding", responsive.usable_viewport_size.x))

	var l := float(margins.get("left", 0)) if apply_left else 0.0
	var t := float(margins.get("top", 0)) if apply_top else 0.0
	var r := float(margins.get("right", 0)) if apply_right else 0.0
	var b := float(margins.get("bottom", 0)) if apply_bottom else 0.0

	offset_left = l + wide_pad
	offset_top = t
	offset_right = -(r + wide_pad)
	offset_bottom = -b
