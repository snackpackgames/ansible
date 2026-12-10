class_name ResponsiveLayout
extends Node

## Centralized Responsive Layout, Safe Area, Orientation/Floor Guard,
## and Cross-Input Ergonomics manager (Autoload).

signal tier_changed(tier: int)
signal insets_changed(insets: Rect2i)
signal input_mode_changed(mode: int)
signal guard_status_changed(active: bool, reason: String)

enum Tier { COMPACT, MEDIUM, WIDE }
enum InputMode { KEYBOARD_MOUSE, GAMEPAD, TOUCH }

const MIN_WIDTH := 640
const MIN_HEIGHT := 360
const MAX_WIDE_WIDTH := 1440.0

var current_tier: int = Tier.WIDE
var current_input_mode: int = InputMode.KEYBOARD_MOUSE
var safe_area_insets: Rect2i = Rect2i(0, 0, 0, 0)
var is_portrait: bool = false
var is_below_floor: bool = false
var is_guard_active: bool = false
var guard_reason: String = ""

var _last_viewport_size: Vector2 = Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	call_deferred("_update_layout")


func _process(_delta: float) -> void:
	_check_input_events()


func _on_viewport_size_changed() -> void:
	_update_layout()


func _update_layout() -> void:
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size == _last_viewport_size:
		return
	_last_viewport_size = vp_size

	# Check orientation and floor guard
	is_portrait = vp_size.x < vp_size.y
	is_below_floor = vp_size.x < MIN_WIDTH or vp_size.y < MIN_HEIGHT

	var new_guard_active := false
	var new_guard_reason := ""
	if is_portrait:
		new_guard_active = true
		new_guard_reason = "PORTRAIT_DETECTED"
	elif is_below_floor:
		new_guard_active = true
		new_guard_reason = "BELOW_FLOOR_640x360"

	if new_guard_active != is_guard_active or new_guard_reason != guard_reason:
		is_guard_active = new_guard_active
		guard_reason = new_guard_reason
		guard_status_changed.emit(is_guard_active, guard_reason)

	# Compute tier
	var usable_width := vp_size.x
	var usable_height := vp_size.y

	var new_tier := Tier.WIDE
	if usable_height < 500.0 or usable_width < 900.0:
		new_tier = Tier.COMPACT
	elif usable_width < 1280.0:
		new_tier = Tier.MEDIUM
	else:
		new_tier = Tier.WIDE

	if new_tier != current_tier:
		current_tier = new_tier
		tier_changed.emit(current_tier)

	# Get safe area insets
	var insets := DisplayServer.get_display_safe_area()
	if insets != safe_area_insets:
		safe_area_insets = insets
		insets_changed.emit(safe_area_insets)


func get_tier_name(tier: int) -> String:
	match tier:
		Tier.COMPACT:
			return "Compact"
		Tier.MEDIUM:
			return "Medium"
		Tier.WIDE:
			return "Wide"
	return "Unknown"


func is_touch_optimized() -> bool:
	return current_tier == Tier.COMPACT or current_input_mode == InputMode.TOUCH


func get_clamped_hud_width(total_width: float) -> float:
	if current_tier == Tier.WIDE and total_width > MAX_WIDE_WIDTH:
		return MAX_WIDE_WIDTH
	return total_width


func _check_input_events() -> void:
	# Basic input mode switching heuristic based on last input event
	# Handled via input notifications or unhandled input
	pass


func _input(event: InputEvent) -> void:
	var new_mode := current_input_mode
	if event is InputEventKey or event is InputEventMouse:
		new_mode = InputMode.KEYBOARD_MOUSE
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		new_mode = InputMode.GAMEPAD
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		new_mode = InputMode.TOUCH

	if new_mode != current_input_mode:
		current_input_mode = new_mode
		input_mode_changed.emit(current_input_mode)


## Helper for web JS bridge safe area & input overlay
func bridge_web_safe_areas() -> void:
	if OS.has_feature("web"):
		# JavaScriptBridge calls if available
		pass
