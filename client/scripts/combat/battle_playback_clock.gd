class_name BattlePlaybackClock
extends Node
## Decoupled Combat Playback Clock replacing global Engine.time_scale mutation (#95 / 0071).
## Drives combat beat timers, 3D actor AnimationPlayer.speed_scale, VFX tweens, and camera beats
## while leaving Engine.time_scale == 1.0 untouched at all times.

signal speed_mode_changed(mode: int)
signal paused_changed(paused: bool)
signal reduced_camera_motion_changed(enabled: bool)

enum SpeedMode { SPEED_1X, SPEED_2X, FAST }

const HIT_STOP_FREEZE_MULTIPLIER: float = 0.06

var speed_mode: SpeedMode = SpeedMode.SPEED_1X
var playback_scale: float = 1.0
var hit_stop_multiplier: float = 1.0
var is_paused: bool = false
var reduced_camera_motion: bool = false

var _hit_stop_timer: float = 0.0


func _ready() -> void:
	var acc := get_node_or_null("/root/AccessibilitySettings")
	if acc != null:
		reduced_camera_motion = bool(acc.get("reduced_motion"))
		if acc.has_signal("settings_changed") and not acc.settings_changed.is_connected(_on_accessibility_changed):
			acc.settings_changed.connect(_on_accessibility_changed)


func _exit_tree() -> void:
	var acc := get_node_or_null("/root/AccessibilitySettings")
	if acc != null and acc.has_signal("settings_changed") and acc.settings_changed.is_connected(_on_accessibility_changed):
		acc.settings_changed.disconnect(_on_accessibility_changed)


func _on_accessibility_changed() -> void:
	var acc := get_node_or_null("/root/AccessibilitySettings")
	if acc != null:
		set_reduced_camera_motion(bool(acc.get("reduced_motion")))


func set_speed_mode(mode: SpeedMode) -> void:
	if speed_mode == mode and not is_zero_approx(playback_scale):
		return
	speed_mode = mode
	match mode:
		SpeedMode.SPEED_1X:
			playback_scale = 1.0
		SpeedMode.SPEED_2X:
			playback_scale = 2.0
		SpeedMode.FAST:
			playback_scale = 2.5
	speed_mode_changed.emit(speed_mode)


func set_paused(paused: bool) -> void:
	if is_paused == paused:
		return
	is_paused = paused
	paused_changed.emit(is_paused)


func set_reduced_camera_motion(enabled: bool) -> void:
	if reduced_camera_motion == enabled:
		return
	reduced_camera_motion = enabled
	reduced_camera_motion_changed.emit(reduced_camera_motion)


func get_hit_stop_duration(is_crit: bool = false) -> float:
	match speed_mode:
		SpeedMode.SPEED_1X:
			return 0.095 if is_crit else 0.052
		SpeedMode.SPEED_2X:
			return 0.060 if is_crit else 0.032
		SpeedMode.FAST:
			return 0.035 if is_crit else 0.0
	return 0.052


func get_aoe_stagger_sec() -> float:
	match speed_mode:
		SpeedMode.SPEED_1X:
			return 0.050
		SpeedMode.SPEED_2X:
			return 0.025
		SpeedMode.FAST:
			return 0.0
	return 0.050


func get_ricochet_interval_sec() -> float:
	match speed_mode:
		SpeedMode.SPEED_1X:
			return 0.110
		SpeedMode.SPEED_2X:
			return 0.060
		SpeedMode.FAST:
			return 0.045
	return 0.110


func allows_cutins() -> bool:
	return (speed_mode != SpeedMode.FAST) and (not reduced_camera_motion)


func allows_letterbox() -> bool:
	return (speed_mode != SpeedMode.FAST) and (not reduced_camera_motion)


func allows_idle_montage() -> bool:
	return (speed_mode != SpeedMode.FAST) and (not reduced_camera_motion)


func is_hit_stop_active() -> bool:
	return _hit_stop_timer > 0.0


func trigger_hit_stop(duration_override: float = -1.0, is_crit: bool = false) -> float:
	var dur := duration_override if duration_override >= 0.0 else get_hit_stop_duration(is_crit)
	if dur <= 0.0:
		return 0.0
	_hit_stop_timer = maxf(_hit_stop_timer, dur)
	hit_stop_multiplier = HIT_STOP_FREEZE_MULTIPLIER
	return dur


## Scaled combat delta for combat beats, actor motion, VFX, and camera transitions.
func get_scaled_delta(delta: float) -> float:
	if is_paused:
		return 0.0
	var h_mult := hit_stop_multiplier if _hit_stop_timer > 0.0 else 1.0
	return delta * playback_scale * h_mult


## Real-time delta (honors pause, ignores 2x playback_scale so 5.0s FF7 idle montage stays 5.0s real-time).
func get_real_delta(delta: float) -> float:
	if is_paused:
		return 0.0
	return delta


func get_animation_speed_scale() -> float:
	if is_paused:
		return 0.0
	var h_mult := hit_stop_multiplier if _hit_stop_timer > 0.0 else 1.0
	return playback_scale * h_mult


func scale_duration(base_seconds: float) -> float:
	return base_seconds / maxf(playback_scale, 0.25)


func step(delta: float) -> void:
	if is_paused:
		return
	if _hit_stop_timer > 0.0:
		_hit_stop_timer = maxf(0.0, _hit_stop_timer - delta)
		if _hit_stop_timer <= 0.0:
			hit_stop_multiplier = 1.0


func _process(delta: float) -> void:
	step(delta)
