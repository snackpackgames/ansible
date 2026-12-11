class_name BattleCameraRig
extends Node3D

## PlayStation-era Final Fantasy cinematic battle camera rig (Variant A — PS1 Hybrid Cuts).
## Supports smooth crane sweeps, dramatic hard cuts, Dutch-angle close-ups,
## over-the-shoulder command framing, impact shake, victory orbits, letterbox bars,
## reduced camera motion, and bounded targeting camera nudges.

signal camera_mode_changed(mode_label: String)

enum Mode {
	ESTABLISHING_SWEEP,
	IDLE_ORBIT,
	COMMAND_OVER_SHOULDER,
	TARGET_LOCK,
	ACTION_CUTIN,
	IMPACT_FOCUS,
	VICTORY_ORBIT,
}

var camera: Camera3D
var letterbox_layer: CanvasLayer
var letterbox_top: ColorRect
var letterbox_bottom: ColorRect

var current_mode: Mode = Mode.ESTABLISHING_SWEEP
var reduced_motion: bool = false

var _desired_pos := Vector3(0.0, 5.2, 11.5)
var _desired_look := Vector3(0.0, 1.3, 0.0)
var _desired_fov: float = 48.0
var _desired_roll_deg: float = 0.0

var _current_look := Vector3(0.0, 1.3, 0.0)
var _current_roll_deg: float = 0.0
var _lerp_speed: float = 5.5
var _mode_time: float = 0.0

var _focus_actor_pos := Vector3(-4.2, 1.2, 0.0)
var _focus_target_pos := Vector3(4.2, 1.2, 0.0)
var _focus_actor_is_player := true

var _shake_intensity: float = 0.0
var _shake_decay: float = 4.2
var _rng := RandomNumberGenerator.new()

# Targeting nudges
var _target_nudge_elevation: float = 0.0
var _target_nudge_pullback: float = 0.0
var _manual_yaw_deg: float = 0.0
var _manual_elevation: float = 0.0


func _ready() -> void:
	_rng.seed = 9001
	camera = Camera3D.new()
	camera.name = "BattleCamera3D"
	camera.current = true
	camera.fov = 50.0
	camera.near = 0.1
	camera.far = 260.0
	add_child(camera)

	# Dedicated CanvasLayer 5 for widescreen cinema letterbox bars (strictly behind HUD layer 10)
	letterbox_layer = CanvasLayer.new()
	letterbox_layer.name = "LetterboxLayer"
	letterbox_layer.layer = 5
	add_child(letterbox_layer)

	letterbox_top = ColorRect.new()
	letterbox_top.color = Color.BLACK
	letterbox_top.anchor_right = 1.0
	letterbox_top.custom_minimum_size = Vector2(0, 0)
	letterbox_layer.add_child(letterbox_top)

	letterbox_bottom = ColorRect.new()
	letterbox_bottom.color = Color.BLACK
	letterbox_bottom.anchor_top = 1.0
	letterbox_bottom.anchor_right = 1.0
	letterbox_bottom.anchor_bottom = 1.0
	letterbox_layer.add_child(letterbox_bottom)

	set_letterbox_visible(false, 0.0)
	set_mode_establishing()


func set_letterbox_visible(visible: bool, _duration: float = 0.25) -> void:
	if letterbox_top == null or letterbox_bottom == null:
		return
	var h := 54.0 if visible and not reduced_motion else 0.0
	letterbox_top.size.y = h
	letterbox_bottom.custom_minimum_size.y = h
	letterbox_bottom.position.y = -h if visible else 0.0


func get_mode_label() -> String:
	if reduced_motion:
		return "CAM // REDUCED MOTION WIDE"
	match current_mode:
		Mode.ESTABLISHING_SWEEP:
			return "CAM // ESTABLISHING SWEEP"
		Mode.IDLE_ORBIT:
			return "CAM // FRONTIER DRIFT"
		Mode.COMMAND_OVER_SHOULDER:
			return "CAM // HIGH-NOON SHOULDER"
		Mode.TARGET_LOCK:
			return "CAM // DEADEYE LOCK"
		Mode.ACTION_CUTIN:
			return "CAM // PS1 ACTION CUT-IN"
		Mode.IMPACT_FOCUS:
			return "CAM // IMPACT ANGLE"
		Mode.VICTORY_ORBIT:
			return "CAM // VICTORY SWEEP"
	return "CAM // LIVE"


func set_mode_establishing() -> void:
	current_mode = Mode.ESTABLISHING_SWEEP
	_mode_time = 0.0
	_lerp_speed = 3.2
	_desired_roll_deg = -2.5 if not reduced_motion else 0.0
	_desired_fov = 50.0
	camera.global_position = Vector3(-9.5, 6.8, 12.2)
	_current_look = Vector3(0.6, 1.2, 0.0)
	set_letterbox_visible(true, 0.3)
	camera_mode_changed.emit(get_mode_label())


func set_mode_idle_orbit() -> void:
	current_mode = Mode.IDLE_ORBIT
	_mode_time = 0.0
	_lerp_speed = 2.8
	_desired_roll_deg = 0.0
	_desired_fov = 46.0
	set_letterbox_visible(false, 0.2)
	camera_mode_changed.emit(get_mode_label())


func set_mode_command_over_shoulder(actor_pos: Vector3, enemy_center: Vector3) -> void:
	current_mode = Mode.COMMAND_OVER_SHOULDER
	_mode_time = 0.0
	_focus_actor_pos = actor_pos
	_focus_target_pos = enemy_center
	_focus_actor_is_player = true
	_lerp_speed = 5.2
	_desired_fov = 45.0
	_desired_roll_deg = -1.8 if not reduced_motion else 0.0

	var side_z: float = 2.45 if actor_pos.z >= 0.0 else -2.45
	_desired_pos = actor_pos + Vector3(-3.8, 2.05 + _target_nudge_elevation, side_z + _target_nudge_pullback)
	_desired_look = enemy_center.lerp(actor_pos + Vector3(2.2, 1.35, 0.0), 0.25)
	set_letterbox_visible(true, 0.2)
	camera_mode_changed.emit(get_mode_label())


func set_mode_target_lock(actor_pos: Vector3, target_pos: Vector3, is_back_row: bool = false) -> void:
	current_mode = Mode.TARGET_LOCK
	_mode_time = 0.0
	_focus_actor_pos = actor_pos
	_focus_target_pos = target_pos
	_lerp_speed = 6.0
	_desired_fov = 41.0
	_desired_roll_deg = -2.4 if not reduced_motion else 0.0

	var row_lift := 0.90 if is_back_row else 0.0
	var dir := (target_pos - actor_pos).normalized()
	var side := Vector3(-dir.z, 0.0, dir.x) * 2.1
	_desired_pos = actor_pos - dir * 3.4 + side + Vector3(0.0, 1.9 + row_lift + _target_nudge_elevation, 0.0) + Vector3(0.0, 0.0, _target_nudge_pullback)
	_desired_look = target_pos + Vector3(0.0, 1.25, 0.0)
	set_letterbox_visible(true, 0.2)
	camera_mode_changed.emit(get_mode_label())


func set_mode_action_cutin(actor_pos: Vector3, target_pos: Vector3, is_player: bool, is_crit: bool = false) -> void:
	current_mode = Mode.ACTION_CUTIN
	_mode_time = 0.0
	_focus_actor_pos = actor_pos
	_focus_target_pos = target_pos
	_focus_actor_is_player = is_player

	if reduced_motion:
		# In reduced motion, stay in steady 3/4 wide framing instead of hard Dutch/Leone cuts
		set_mode_target_lock(actor_pos, target_pos)
		return

	_lerp_speed = 9.0
	_desired_fov = 27.5 if is_crit else 33.0
	_desired_roll_deg = (-9.5 if is_crit else -7.5) if is_player else (9.5 if is_crit else 7.5)

	var front_x: float = 2.55 if is_player else -2.55
	var side_z: float = 1.65 if is_player else -1.65
	var cut_pos := actor_pos + Vector3(front_x, 1.35, side_z)
	var cut_look := actor_pos + Vector3(0.0, 1.48, 0.0)
	_desired_pos = cut_pos
	_desired_look = cut_look

	camera.global_position = cut_pos
	_current_look = cut_look
	camera.fov = _desired_fov
	set_letterbox_visible(true, 0.1)
	camera_mode_changed.emit(get_mode_label())


func set_mode_impact_focus(target_pos: Vector3, attacker_pos: Vector3, is_crit: bool = false) -> void:
	current_mode = Mode.IMPACT_FOCUS
	_mode_time = 0.0
	_focus_target_pos = target_pos
	_focus_actor_pos = attacker_pos
	_lerp_speed = 8.5
	_desired_fov = 38.0 if is_crit else 40.0
	_desired_roll_deg = (6.2 if is_crit else 4.2) if not reduced_motion else 0.0

	var from_dir := (attacker_pos - target_pos).normalized()
	var side := Vector3(-from_dir.z, 0.0, from_dir.x) * 2.6
	_desired_pos = target_pos + from_dir * 3.8 + side + Vector3(0.0, 1.85, 0.0)
	_desired_look = target_pos + Vector3(0.0, 1.25, 0.0)
	set_letterbox_visible(true, 0.15)
	camera_mode_changed.emit(get_mode_label())


func set_mode_victory_orbit(squad_center: Vector3) -> void:
	current_mode = Mode.VICTORY_ORBIT
	_mode_time = 0.0
	_focus_actor_pos = squad_center
	_lerp_speed = 3.8
	_desired_fov = 44.0
	_desired_roll_deg = -2.0 if not reduced_motion else 0.0
	set_letterbox_visible(true, 0.4)
	camera_mode_changed.emit(get_mode_label())


func apply_targeting_nudge(elevation_delta: float, pullback_delta: float) -> void:
	_target_nudge_elevation = clampf(_target_nudge_elevation + elevation_delta, 0.0, 2.8)
	_target_nudge_pullback = clampf(_target_nudge_pullback + pullback_delta, -1.5, 2.0)


func apply_manual_orbit(yaw_delta: float, elevation_delta: float) -> void:
	_manual_yaw_deg = clampf(_manual_yaw_deg + yaw_delta, -24.0, 24.0)
	_manual_elevation = clampf(_manual_elevation + elevation_delta, 0.0, 2.8)


func reset_targeting_nudges() -> void:
	_target_nudge_elevation = 0.0
	_target_nudge_pullback = 0.0
	_manual_yaw_deg = 0.0
	_manual_elevation = 0.0


func trigger_shake(intensity: float = 0.35) -> void:
	if reduced_motion:
		return
	_shake_intensity = maxf(_shake_intensity, intensity)


func _process(delta: float) -> void:
	_mode_time += delta

	match current_mode:
		Mode.ESTABLISHING_SWEEP:
			var t := clampf(_mode_time / 2.2, 0.0, 1.0)
			var ease_t := 1.0 - pow(1.0 - t, 3.0)
			_desired_pos = Vector3(
				lerpf(-9.0, 0.8, ease_t),
				lerpf(6.2, 3.2, ease_t),
				lerpf(11.6, 8.8, ease_t)
			)
			_desired_look = Vector3(lerpf(0.8, 0.0, ease_t), 1.35, 0.0)
			_desired_roll_deg = lerpf(-3.0, 0.0, ease_t) if not reduced_motion else 0.0
		Mode.IDLE_ORBIT:
			if reduced_motion:
				_desired_pos = Vector3(0.0, 3.5, 9.5)
				_desired_look = Vector3(0.0, 1.35, 0.0)
			else:
				# 5.0s multi-angle FF7 idle montage cycle
				var angle := (_mode_time / 5.0) * TAU
				_desired_pos = Vector3(sin(angle) * 4.6, 3.4 + sin(_mode_time * 0.4) * 0.2, 9.0 + cos(angle) * 1.6)
				_desired_look = Vector3(0.0, 1.35, 0.0)
		Mode.COMMAND_OVER_SHOULDER:
			var sway := sin(_mode_time * 1.3) * 0.16 if not reduced_motion else 0.0
			_desired_pos.y = _focus_actor_pos.y + 2.05 + _target_nudge_elevation + _manual_elevation
			_desired_look.z = _focus_target_pos.z + sway
		Mode.TARGET_LOCK:
			var pull := minf(_mode_time * 0.2, 0.3)
			_desired_pos.y = _focus_target_pos.y + 1.9 + _target_nudge_elevation + _manual_elevation
		Mode.ACTION_CUTIN:
			var pull := minf(_mode_time * 0.55, 0.45)
			var front_x: float = (2.55 - pull) if _focus_actor_is_player else (-2.55 + pull)
			var side_z: float = 1.65 if _focus_actor_is_player else -1.65
			_desired_pos = _focus_actor_pos + Vector3(front_x, 1.35 + pull * 0.15, side_z)
			_desired_look = _focus_actor_pos + Vector3(0.0, 1.50, 0.0)
		Mode.VICTORY_ORBIT:
			# Grounded elliptical Victory Orbit (91c135c: base_center.y = 0.0, torso aim y = 0.95, rx = 7.8->7.0m, rz = 9.6->8.8m)
			var a := _mode_time * 0.65 + 0.55
			var rx := lerpf(7.8, 7.0, 0.5 + sin(_mode_time * 0.3) * 0.5)
			var rz := lerpf(9.6, 8.8, 0.5 + cos(_mode_time * 0.3) * 0.5)
			_desired_pos = _focus_actor_pos + Vector3(cos(a) * rx, 0.95 + sin(a * 0.5) * 0.25, sin(a) * rz)
			_desired_look = _focus_actor_pos + Vector3(0.0, 0.95, 0.0)

	var weight := clampf(delta * _lerp_speed, 0.0, 1.0)
	camera.global_position = camera.global_position.lerp(_desired_pos, weight)
	_current_look = _current_look.lerp(_desired_look, weight)
	camera.fov = lerpf(camera.fov, _desired_fov, weight)
	_current_roll_deg = lerpf(_current_roll_deg, _desired_roll_deg, weight)

	var shake_offset := Vector3.ZERO
	if _shake_intensity > 0.005 and not reduced_motion:
		shake_offset = Vector3(
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-0.5, 0.5)
		) * _shake_intensity
		_shake_intensity = maxf(0.0, _shake_intensity - delta * _shake_decay)

	var final_pos := camera.global_position + shake_offset
	if final_pos.distance_squared_to(_current_look) > 0.001:
		camera.look_at_from_position(final_pos, _current_look, Vector3.UP)
		if not reduced_motion:
			camera.rotate_object_local(Vector3.FORWARD, deg_to_rad(_current_roll_deg))
