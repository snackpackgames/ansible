class_name BattlePlaybackClock
extends Node

## Decoupled Combat Playback Clock replacing global Engine.time_scale mutation.
## Drives combat beat timers, actor animation speed scales, VFX tweens, and camera beats.

enum SpeedMode { SPEED_1X, Speed_2X, FAST }

var speed_mode: SpeedMode = SpeedMode.SPEED_1X
var playback_scale: float = 1.0
var hit_stop_multiplier: float = 1.0
var is_paused: bool = false
var reduced_camera_motion: bool = false

var _hit_stop_timer: float = 0.0


func set_speed_mode(mode: SpeedMode) -> void:
	speed_mode = mode
	match mode:
		SpeedMode.SPEED_1X:
			playback_scale = 1.0
		SpeedMode.Speed_2X:
			playback_scale = 2.0
		SpeedMode.FAST:
			playback_scale = 2.5


func trigger_hit_stop(duration_override: float = -1.0, is_crit: bool = false) -> void:
	if duration_override > 0.0:
		_hit_stop_timer = duration_override
		hit_stop_multiplier = 0.06
		return

	match speed_mode:
		SpeedMode.SPEED_1X:
			_hit_stop_timer = 0.095 if is_crit else 0.052
			hit_stop_multiplier = 0.06
		SpeedMode.Speed_2X:
			_hit_stop_timer = 0.060 if is_crit else 0.032
			hit_stop_multiplier = 0.06
		SpeedMode.FAST:
			_hit_stop_timer = 0.035 if is_crit else 0.0
			hit_stop_multiplier = 0.0 if not is_crit else 0.06


func get_scaled_delta(delta: float) -> float:
	if is_paused:
		return 0.0
	var h_mult := 1.0
	if _hit_stop_timer > 0.0:
		h_mult = hit_stop_multiplier
	return delta * playback_scale * h_mult


func _process(delta: float) -> void:
	if _hit_stop_timer > 0.0:
		_hit_stop_timer = maxf(0.0, _hit_stop_timer - delta)
		if _hit_stop_timer <= 0.0:
			hit_stop_multiplier = 1.0
