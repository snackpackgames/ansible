class_name TopRightUtilityCluster
extends Control

## Always-Interactive Top-Right Utility Cluster (#71 / #97).
## Sits to the right of the Turn Order strip:
## - [1x/2x/FAST] speed-mode cycling button (>= 44x44px)
## - [AUTO] client-side auto combat toggle button (>= 44x44px)
## - [⚙] settings modal button (>= 44x44px)
## - Remains clickable even while combat action playback is busy (_busy == true)
## - Handles non-conflicting desktop hotkeys:
##   'X' cycles speed, 'Tab' toggles AUTO, 'Space'/'Esc' fast-skips sweep/victory.

signal speed_cycled(mode: int)
signal auto_toggled(enabled: bool)
signal settings_requested()
signal skip_requested()

const MIN_TOUCH: float = 44.0

var _clock: BattlePlaybackClock
var _auto_controller: ClientAutoBattleController
var _lifecycle: CombatSessionLifecycle

var _speed_btn: Button
var _auto_btn: Button
var _settings_btn: Button


func _init() -> void:
	custom_minimum_size = Vector2(MIN_TOUCH * 3 + 12, MIN_TOUCH)
	_build_ui()


func bind_controllers(clock: BattlePlaybackClock, auto_ctrl: ClientAutoBattleController, lifecycle: CombatSessionLifecycle = null) -> void:
	_clock = clock
	_auto_controller = auto_ctrl
	_lifecycle = lifecycle

	if _clock != null:
		_clock.speed_mode_changed.connect(_on_clock_speed_changed)
		_update_speed_label(_clock.speed_mode)

	if _auto_controller != null:
		_auto_controller.auto_toggled.connect(_on_auto_state_changed)
		_update_auto_visual(_auto_controller.is_enabled)


func _build_ui() -> void:
	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 6)
	hbox.alignment = BoxContainer.ALIGNMENT_END

	# Speed button [1x/2x/FAST]
	_speed_btn = Button.new()
	_speed_btn.name = "SpeedButton"
	_speed_btn.custom_minimum_size = Vector2(MIN_TOUCH, MIN_TOUCH)
	_speed_btn.text = "1x"
	_style_button(_speed_btn, Color(0.20, 0.94, 1.0, 1.0))
	_speed_btn.pressed.connect(_on_speed_pressed)
	hbox.add_child(_speed_btn)

	# AUTO button [AUTO]
	_auto_btn = Button.new()
	_auto_btn.name = "AutoButton"
	_auto_btn.custom_minimum_size = Vector2(MIN_TOUCH + 10, MIN_TOUCH)
	_auto_btn.text = "AUTO"
	_style_button(_auto_btn, Color(0.60, 0.60, 0.65, 1.0))
	_auto_btn.pressed.connect(_on_auto_pressed)
	hbox.add_child(_auto_btn)

	# Settings button [⚙]
	_settings_btn = Button.new()
	_settings_btn.name = "SettingsButton"
	_settings_btn.custom_minimum_size = Vector2(MIN_TOUCH, MIN_TOUCH)
	_settings_btn.text = "⚙"
	_style_button(_settings_btn, Color(0.85, 0.75, 0.50, 1.0))
	_settings_btn.pressed.connect(_on_settings_pressed)
	hbox.add_child(_settings_btn)

	add_child(hbox)


func _style_button(btn: Button, accent: Color) -> void:
	btn.focus_mode = FOCUS_NONE # keep keyboard navigation clean for hotkeys
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.08, 0.15, 0.92)
	sb.border_color = accent
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)


func _on_speed_pressed() -> void:
	if _clock != null:
		var next_mode: int = (_clock.speed_mode + 1) % 3
		_clock.set_speed_mode(next_mode as BattlePlaybackClock.SpeedMode)
		speed_cycled.emit(next_mode)
	else:
		speed_cycled.emit(0)


func _on_auto_pressed() -> void:
	if _auto_controller != null:
		var enabled := _auto_controller.toggle()
		auto_toggled.emit(enabled)
	else:
		auto_toggled.emit(true)


func _on_settings_pressed() -> void:
	settings_requested.emit()


func _on_clock_speed_changed(mode: int) -> void:
	_update_speed_label(mode)


func _update_speed_label(mode: int) -> void:
	match mode:
		0:
			_speed_btn.text = "1x"
		1:
			_speed_btn.text = "2x"
		2:
			_speed_btn.text = "FAST"


func _on_auto_state_changed(enabled: bool) -> void:
	_update_auto_visual(enabled)


func _update_auto_visual(enabled: bool) -> void:
	if enabled:
		_auto_btn.text = "[AUTO]"
		_style_button(_auto_btn, Color(0.25, 0.95, 0.55, 1.0))
	else:
		_auto_btn.text = "AUTO"
		_style_button(_auto_btn, Color(0.60, 0.60, 0.65, 1.0))


## Handles desktop hotkeys:
## 'X' -> cycles speed
## 'Tab' -> toggles AUTO
## 'Space' / 'Esc' -> skip sequence
func handle_hotkey(event: InputEvent) -> bool:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return false

	var k := event as InputEventKey
	if k.keycode == KEY_X:
		_on_speed_pressed()
		return true
	elif k.keycode == KEY_TAB:
		_on_auto_pressed()
		return true
	elif k.keycode == KEY_SPACE or k.keycode == KEY_ESCAPE:
		if _lifecycle != null:
			if _lifecycle.request_fast_skip():
				skip_requested.emit()
				return true
		else:
			skip_requested.emit()
			return true
	return false
