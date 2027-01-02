extends Node
## ResponsiveLayout (Autoload): Centralized viewport tier classification, DPI-aware scaling,
## safe-area inset aggregation (native DisplayServer + Web CSS env()), landscape/640x360 guard,
## fullscreen/PWA helpers, and cross-input ergonomics (Keyboard/Mouse, Gamepad, Touch).

signal tier_changed(tier: int)
signal insets_changed(insets: Rect2i)
signal safe_margins_changed(margins: Dictionary)
signal input_mode_changed(mode: int)
signal guard_status_changed(active: bool, reason: String)

enum Tier { COMPACT, MEDIUM, WIDE }
enum InputMode { KEYBOARD_MOUSE, GAMEPAD, TOUCH }

const MIN_WIDTH: float = 640.0
const MIN_HEIGHT: float = 360.0
const COMPACT_MAX_HEIGHT: float = 500.0
const COMPACT_MAX_WIDTH: float = 900.0
const WIDE_MIN_WIDTH: float = 1280.0
const MAX_WIDE_HUD_WIDTH: float = 1440.0

const MIN_TOUCH_TARGET_DP: float = 48.0
const MIN_BUTTON_SPACING_DP: float = 8.0
const LONG_PRESS_DURATION_SEC: float = 0.35
const SAFE_EDGE_BREATHING_PX: int = 8

var current_tier: int = Tier.WIDE
var current_input_mode: int = InputMode.KEYBOARD_MOUSE
var safe_area_insets: Rect2i = Rect2i(0, 0, 1280, 720)
var safe_area_margins: Dictionary = {"left": 0, "top": 0, "right": 0, "bottom": 0}
var logical_viewport_size: Vector2 = Vector2(1280.0, 720.0)
var usable_viewport_size: Vector2 = Vector2(1280.0, 720.0)
var ui_density_scale: float = 1.0
var is_portrait: bool = false
var is_below_floor: bool = false
var is_guard_active: bool = false
var guard_reason: String = ""

var _last_viewport_size: Vector2 = Vector2.ZERO
var _last_margins: Dictionary = {}
var _js_eval_override: Callable = Callable()
var _web_feature_override: int = -1 # -1 = real OS.has_feature("web"), 0 = false, 1 = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_size_changed)
	call_deferred("_update_layout")


func _on_viewport_size_changed() -> void:
	_update_layout()


func _is_web_platform() -> bool:
	if _web_feature_override == 0:
		return false
	if _web_feature_override == 1:
		return true
	return OS.has_feature("web")


func _eval_js(code: String) -> Variant:
	if _js_eval_override.is_valid():
		return _js_eval_override.call(code)
	if _is_web_platform() and Engine.has_singleton("JavaScriptBridge"):
		return JavaScriptBridge.eval(code)
	return null


## Test seam: inject a JS-bridge evaluator stub and optional web feature flag.
func set_js_bridge_stub(evaluator: Callable, force_web: bool = true) -> void:
	_js_eval_override = evaluator
	_web_feature_override = 1 if force_web else 0


func clear_js_bridge_stub() -> void:
	_js_eval_override = Callable()
	_web_feature_override = -1


## Pure breakpoint classifier matching the locked Issue #32 / #84 contract:
## - Compact: usable_height < 500dp OR usable_width < 900dp (keeps 932x430 landscape phones Compact)
## - Medium:  usable_height >= 500dp AND 900dp <= usable_width < 1280dp
## - Wide:    usable_height >= 500dp AND usable_width >= 1280dp
static func classify_tier(usable_width: float, usable_height: float) -> int:
	if usable_height < COMPACT_MAX_HEIGHT or usable_width < COMPACT_MAX_WIDTH:
		return Tier.COMPACT
	if usable_width < WIDE_MIN_WIDTH:
		return Tier.MEDIUM
	return Tier.WIDE


## Canvas size for a window. Up to 1280x720 dp one canvas unit is one dp, so phones really get the
## Compact tier at a readable size; larger windows scale the 1280x720 design up.
static func content_scale_base(window_px: Vector2, screen_scale: float) -> Vector2i:
	var dp := window_px / maxf(1.0, screen_scale)
	return Vector2i(dp.round()).clamp(Vector2i.ONE, Vector2i(1280, 720))


func _update_layout() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	if vp is Window:
		var base := content_scale_base(Vector2((vp as Window).size), DisplayServer.screen_get_scale())
		if (vp as Window).content_scale_size != base:
			(vp as Window).content_scale_size = base
	var vp_size := vp.get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return

	var margins := _read_platform_safe_margins(vp_size)
	evaluate_viewport(vp_size, margins, 1.0)


func _read_platform_safe_margins(vp_size: Vector2) -> Dictionary:
	if _is_web_platform():
		return read_web_safe_area_margins()

	var win_size := Vector2(DisplayServer.window_get_size())
	if win_size.x <= 0.0 or win_size.y <= 0.0:
		win_size = vp_size
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return {"left": 0, "top": 0, "right": 0, "bottom": 0}

	# Window pixels to canvas units
	var to_canvas := vp_size / win_size
	var left_px := maxi(0, ceili(safe.position.x * to_canvas.x))
	var top_px := maxi(0, ceili(safe.position.y * to_canvas.y))
	var right_px := maxi(0, ceili((win_size.x - safe.end.x) * to_canvas.x))
	var bottom_px := maxi(0, ceili((win_size.y - safe.end.y) * to_canvas.y))
	if left_px > 0:
		left_px += SAFE_EDGE_BREATHING_PX
	if right_px > 0:
		right_px += SAFE_EDGE_BREATHING_PX
	if top_px > 0:
		top_px += SAFE_EDGE_BREATHING_PX
	if bottom_px > 0:
		bottom_px += SAFE_EDGE_BREATHING_PX
	return {"left": left_px, "top": top_px, "right": right_px, "bottom": bottom_px}


## Query CSS env(safe-area-inset-*) bridged by client/web/shell.html.
func read_web_safe_area_margins() -> Dictionary:
	var raw: Variant = _eval_js(
		"(window.AnsibleWebShell && window.AnsibleWebShell.getSafeAreaInsetsJson) ? window.AnsibleWebShell.getSafeAreaInsetsJson() : ''"
	)
	if raw is String and not raw.is_empty():
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			return {
				"left": maxi(0, int(roundf(float(parsed.get("left", 0))))),
				"top": maxi(0, int(roundf(float(parsed.get("top", 0))))),
				"right": maxi(0, int(roundf(float(parsed.get("right", 0))))),
				"bottom": maxi(0, int(roundf(float(parsed.get("bottom", 0))))),
			}
	return {"left": 0, "top": 0, "right": 0, "bottom": 0}


## Deterministic viewport/inset evaluation entrypoint (used both live and in headless GUT matrix tests).
func evaluate_viewport(
	viewport_size: Vector2,
	margins: Dictionary = {"left": 0, "top": 0, "right": 0, "bottom": 0},
	dpi_scale: float = 1.0
) -> void:
	var safe_scale := maxf(1.0, dpi_scale)
	var logical := viewport_size / safe_scale
	var m_left := maxi(0, int(margins.get("left", 0)))
	var m_top := maxi(0, int(margins.get("top", 0)))
	var m_right := maxi(0, int(margins.get("right", 0)))
	var m_bottom := maxi(0, int(margins.get("bottom", 0)))
	var normalized_margins := {"left": m_left, "top": m_top, "right": m_right, "bottom": m_bottom}

	logical_viewport_size = logical
	usable_viewport_size = Vector2(
		maxf(0.0, logical.x - float(m_left + m_right)),
		maxf(0.0, logical.y - float(m_top + m_bottom))
	)
	ui_density_scale = safe_scale

	var new_safe_rect := Rect2i(
		m_left,
		m_top,
		maxi(0, int(roundf(usable_viewport_size.x))),
		maxi(0, int(roundf(usable_viewport_size.y)))
	)
	var margins_changed := (normalized_margins != _last_margins)
	if margins_changed or new_safe_rect != safe_area_insets:
		safe_area_margins = normalized_margins
		safe_area_insets = new_safe_rect
		_last_margins = normalized_margins.duplicate()
		insets_changed.emit(safe_area_insets)
		safe_margins_changed.emit(safe_area_margins.duplicate())

	# Orientation & 640x360 interactive floor guard
	is_portrait = logical.x < logical.y
	is_below_floor = (logical.x < MIN_WIDTH or logical.y < MIN_HEIGHT)
	var new_guard_active := is_portrait or is_below_floor
	var new_reason := ""
	if is_portrait:
		new_reason = "PORTRAIT_DETECTED"
	elif is_below_floor:
		new_reason = "BELOW_MIN_RESOLUTION"

	if new_guard_active != is_guard_active or new_reason != guard_reason:
		is_guard_active = new_guard_active
		guard_reason = new_reason
		guard_status_changed.emit(is_guard_active, guard_reason)

	# Breakpoint tier with short-edge phone guard
	var new_tier := classify_tier(usable_viewport_size.x, usable_viewport_size.y)
	if new_tier != current_tier or viewport_size != _last_viewport_size:
		var tier_did_change := (new_tier != current_tier)
		current_tier = new_tier
		_last_viewport_size = viewport_size
		_sync_accessibility_compact_mode()
		if tier_did_change:
			tier_changed.emit(current_tier)


func _sync_accessibility_compact_mode() -> void:
	var acc := get_node_or_null("/root/AccessibilitySettings")
	if acc != null and acc.has_method("set_compact_viewport"):
		acc.call("set_compact_viewport", current_tier == Tier.COMPACT)


func get_safe_area_margins() -> Dictionary:
	return safe_area_margins.duplicate()


func get_tier_name(tier: int = -1) -> String:
	var t := current_tier if tier < 0 else tier
	match t:
		Tier.COMPACT:
			return "Compact"
		Tier.MEDIUM:
			return "Medium"
		Tier.WIDE:
			return "Wide"
	return "Unknown"


func is_touch_optimized() -> bool:
	return current_tier == Tier.COMPACT or current_input_mode == InputMode.TOUCH


## Clamp outer HUD chrome to a centered 1440dp max-width on Wide/ultrawide displays.
func get_clamped_hud_width(total_width: float) -> float:
	if current_tier == Tier.WIDE and total_width > MAX_WIDE_HUD_WIDTH:
		return MAX_WIDE_HUD_WIDTH
	return total_width


## Returns horizontal extra centering inset needed on ultrawide displays (> 1440dp).
func get_wide_hud_horizontal_padding(usable_width: float) -> float:
	var clamped := get_clamped_hud_width(usable_width)
	return maxf(0.0, (usable_width - clamped) * 0.5)


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion:
		set_input_mode(InputMode.KEYBOARD_MOUSE)
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.25):
		set_input_mode(InputMode.GAMEPAD)
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		set_input_mode(InputMode.TOUCH)


func set_input_mode(new_mode: int) -> void:
	if new_mode == current_input_mode:
		return
	current_input_mode = new_mode
	input_mode_changed.emit(current_input_mode)


## Automatic Keyboard/Mouse <-> Gamepad <-> Touch glyph switcher.
## Returns empty string for keycap-style prompts on Touch for clean touch chrome.
func get_action_glyph(action: String) -> String:
	match current_input_mode:
		InputMode.KEYBOARD_MOUSE:
			match action:
				"confirm": return "[ENTER]"
				"cancel": return "[ESC]"
				"aim": return "[SPACE]"
				"prev_target": return "[Q]"
				"next_target": return "[E]"
				"inspect": return "Hover"
		InputMode.GAMEPAD:
			match action:
				"confirm": return "(A)"
				"cancel": return "(B)"
				"aim": return "(X)"
				"prev_target": return "[LB]"
				"next_target": return "[RB]"
				"inspect": return "(Y)"
		InputMode.TOUCH:
			match action:
				"prev_target": return "<"
				"next_target": return ">"
				"inspect": return "Hold"
				_: return ""
	return ""


## Enforce >= 48x48dp physical touch hit area on touch-optimized modes.
func enforce_touch_target(control: Control, desktop_min_height: float = 36.0) -> void:
	if control == null:
		return
	if is_touch_optimized():
		control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, MIN_TOUCH_TARGET_DP)
		control.custom_minimum_size.y = maxf(control.custom_minimum_size.y, MIN_TOUCH_TARGET_DP)
	else:
		control.custom_minimum_size.y = maxf(control.custom_minimum_size.y, desktop_min_height)


## Enforce >= 8dp separation between adjacent commit/cancel/destructive buttons.
func enforce_action_spacing(container: BoxContainer) -> void:
	if container == null:
		return
	var current_sep := container.get_theme_constant("separation")
	if current_sep < int(MIN_BUTTON_SPACING_DP):
		container.add_theme_constant_override("separation", int(MIN_BUTTON_SPACING_DP))


## Fullscreen toggle support (Desktop & Android browsers, plus native desktop).
func can_toggle_fullscreen() -> bool:
	if _is_web_platform():
		var res: Variant = _eval_js(
			"(window.AnsibleWebShell && window.AnsibleWebShell.canToggleFullscreen) ? window.AnsibleWebShell.canToggleFullscreen() : false"
		)
		return bool(res)
	return not OS.has_feature("ios") and not OS.has_feature("android")


func toggle_fullscreen() -> bool:
	if _is_web_platform():
		var res: Variant = _eval_js(
			"(window.AnsibleWebShell && window.AnsibleWebShell.toggleFullscreen) ? window.AnsibleWebShell.toggleFullscreen() : false"
		)
		return bool(res)
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		return false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	return true


## iOS Safari "Add to Home Screen" PWA hint (exempts user:// IndexedDB from 7-day ITP eviction).
func should_show_ios_pwa_hint() -> bool:
	if not _is_web_platform():
		return false
	var res: Variant = _eval_js(
		"(window.AnsibleWebShell && window.AnsibleWebShell.shouldShowPwaHint) ? window.AnsibleWebShell.shouldShowPwaHint() : false"
	)
	return bool(res)
