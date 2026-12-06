class_name PrototypeVariantACamera
extends BattleCameraRig

## THROWAWAY PROTOTYPE — Ticket #68 (Map #6)
## Locked Variant A (PS1 Hybrid Cuts) camera rig from Ticket #9 + Victory Orbit addendum (91c135c),
## extended with dynamic 2-row swarm pullback (1–8 enemies) and steady-camera drag lock support
## so target-selection ergonomics can be tested against the real production camera choreography.

signal letterbox_changed(amount: float)
signal crit_flash_requested(intensity: float)

var hitstop_enabled: bool = true
var letterbox_mode: String = "auto" # "auto", "on", "off"
var formation_label: String = "4v8"

# Dynamic arena bounds updated per variant and formation (1–8 enemies)
var squad_center := Vector3(-4.6, 1.0, 0.0)
var enemy_center := Vector3(5.4, 1.0, 0.0)
var squad_span_z: float = 5.4
var enemy_span_z: float = 6.8
var enemy_span_x: float = 3.2
var viewport_aspect: float = 16.0 / 9.0

var _is_aoe_lock: bool = false
var _is_signature_cutin: bool = true
var _is_crit_cutin: bool = false
var _last_cut_kind: String = "SNAP-EASE"
var _idle_montage_idx: int = -1
var _letterbox_target: float = 0.0
var _letterbox_current: float = 0.0

var _time_dilation_remaining: float = 0.0
var _active_time_scale: float = 1.0
var _fov_punch: float = 0.0
var _roll_kick_deg: float = 0.0
var _trauma_dir := Vector3.ZERO

var _last_actor_pos := Vector3(-4.4, 0.0, -2.5)
var _last_target_pos := Vector3(4.4, 0.0, 0.0)
var _last_is_player: bool = true

# Bounded player camera adjustment during targeting (helps 3D-tapping Back Row!)
var target_cam_yaw_deg: float = 0.0 # clamped -24..+24 deg around look target
var target_cam_elev: float = 0.0 # clamped 0..+2.8 m vertical lift
var high_angle_mode: bool = false # one-tap high tactical angle (+2.1m lift)
var back_row_focus_lift: float = 0.0 # automatic +0.85m lift when targeting Back Row


func nudge_targeting_camera(delta_yaw_deg: float, delta_elev: float) -> void:
	target_cam_yaw_deg = clampf(target_cam_yaw_deg + delta_yaw_deg, -24.0, 24.0)
	target_cam_elev = clampf(target_cam_elev + delta_elev, 0.0, 2.8)


func set_high_angle_mode(enabled: bool) -> void:
	high_angle_mode = enabled


func set_back_row_focus(is_back_row: bool) -> void:
	back_row_focus_lift = 0.90 if is_back_row else 0.0


func reset_targeting_nudge() -> void:
	target_cam_yaw_deg = 0.0
	target_cam_elev = 0.0
	high_angle_mode = false


func _apply_targeting_offset(base_pos: Vector3, look_pt: Vector3) -> Vector3:
	if current_mode != Mode.COMMAND_OVER_SHOULDER and current_mode != Mode.TARGET_LOCK:
		return base_pos
	var extra_y := target_cam_elev + back_row_focus_lift + (2.15 if high_angle_mode else 0.0)
	var extra_pull := 1.25 if high_angle_mode else 0.0
	var offset := base_pos - look_pt
	if absf(target_cam_yaw_deg) > 0.05:
		offset = offset.rotated(Vector3.UP, deg_to_rad(target_cam_yaw_deg))
	if extra_pull > 0.01:
		var flat := Vector3(offset.x, 0.0, offset.z)
		if flat.length_squared() > 0.01:
			offset += flat.normalized() * extra_pull
	offset.y += extra_y
	return look_pt + offset


func set_arena_bounds(
	p_center: Vector3,
	p_span_z: float,
	e_center: Vector3,
	e_span_z: float,
	e_span_x: float,
	f_label: String
) -> void:
	squad_center = p_center
	squad_span_z = maxf(p_span_z, 3.0)
	enemy_center = e_center
	enemy_span_z = maxf(e_span_z, 3.0)
	enemy_span_x = maxf(e_span_x, 1.5)
	formation_label = f_label


func get_telemetry() -> Dictionary:
	return {
		"mode": get_mode_label(),
		"last_cut": _last_cut_kind,
		"fov": camera.fov if camera != null else _desired_fov,
		"roll_deg": _current_roll_deg + _roll_kick_deg,
		"time_scale": _active_time_scale,
		"letterbox": _letterbox_current,
		"formation": formation_label,
		"yaw_deg": target_cam_yaw_deg,
		"elev": target_cam_elev + (2.15 if high_angle_mode else 0.0),
		"high_angle": high_angle_mode,
	}


func _compute_swarm_pull() -> float:
	var z_pull := maxf(0.0, (maxf(enemy_span_z, squad_span_z) - 4.8) * 0.58)
	var x_pull := maxf(0.0, (enemy_span_x - 1.8) * 0.42)
	var aspect_pull := 0.0
	if viewport_aspect < 1.0:
		# Portrait mobile needs extra pull-back so both Squad and 2-row Swarm stay visible
		aspect_pull = 4.6
	elif viewport_aspect > 2.0:
		# Ultra-wide mobile landscape needs slight pull-up to keep back-row hats clear of HUD
		aspect_pull = 0.65
	return z_pull + x_pull + aspect_pull


func _snap_cut(pos: Vector3, look: Vector3, fov: float, roll_deg: float) -> void:
	_desired_pos = pos
	_desired_look = look
	_desired_fov = fov
	_desired_roll_deg = roll_deg
	_last_cut_kind = "HARD CUT"
	if camera != null:
		camera.global_position = pos
		camera.fov = fov
	_current_look = look
	_current_roll_deg = roll_deg


func set_mode_establishing() -> void:
	current_mode = Mode.ESTABLISHING_SWEEP
	_mode_time = 0.0
	_is_crit_cutin = false
	_letterbox_target = 1.0
	var pull := _compute_swarm_pull()
	_lerp_speed = 4.6
	_snap_cut(Vector3(-10.8 - pull * 0.35, 7.8 + pull * 0.3, 13.4 + pull * 1.05), Vector3(0.7, 1.25, 0.0), 52.0, -3.5)
	_last_cut_kind = "CRANE DIVE"
	camera_mode_changed.emit("[A] CAM // ESTABLISHING SWEEP")


func set_mode_command_over_shoulder(actor_pos: Vector3, e_center: Vector3) -> void:
	current_mode = Mode.COMMAND_OVER_SHOULDER
	_mode_time = 0.0
	_last_actor_pos = actor_pos
	_focus_actor_pos = actor_pos
	_focus_target_pos = e_center
	_focus_actor_is_player = true
	_is_aoe_lock = false
	_letterbox_target = 0.0

	var pull := _compute_swarm_pull()
	# Locked Variant A: Classic FF7/FF8 angled 3/4 wide line-up with fast snap-ease (~0.18s)
	var portrait_y := 2.4 if viewport_aspect < 1.0 else 0.0
	var portrait_fov := 54.0 if viewport_aspect < 1.0 else 46.0
	_desired_pos = Vector3(-8.8 - pull * 0.52, 3.7 + pull * 0.32 + portrait_y, 7.8 + pull * 0.92)
	_desired_look = Vector3(0.95 + (enemy_span_x - 1.5) * 0.14, 1.22, enemy_center.z * 0.25)
	_desired_fov = portrait_fov
	_desired_roll_deg = -1.2
	_lerp_speed = 11.5
	_last_cut_kind = "SNAP-EASE (3/4 WIDE)"
	camera_mode_changed.emit("[A] CAM // 3/4 WIDE COMMAND")


func set_mode_target_lock_ex(actor_pos: Vector3, target_pos: Vector3, is_aoe: bool, hold_wide: bool = false) -> void:
	current_mode = Mode.TARGET_LOCK
	_mode_time = 0.0
	_last_actor_pos = actor_pos
	_last_target_pos = target_pos
	_focus_actor_pos = actor_pos
	_focus_target_pos = target_pos
	_is_aoe_lock = is_aoe
	_letterbox_target = 0.35 if (is_aoe and not hold_wide) else 0.0

	var pull := _compute_swarm_pull()
	_lerp_speed = 12.5

	if hold_wide:
		# Keep wide 3/4 framing steady while finger is actively dragging/scrubbing (Variant C drag-to-aim)
		var portrait_y := 2.4 if viewport_aspect < 1.0 else 0.0
		_desired_pos = Vector3(-8.6 - pull * 0.50, 3.85 + pull * 0.32 + portrait_y, 8.0 + pull * 0.92)
		_desired_look = Vector3(1.15, 1.22, target_pos.z * 0.18)
		_desired_fov = 54.0 if viewport_aspect < 1.0 else 46.5
		_desired_roll_deg = -1.0
		_last_cut_kind = "STEADY DRAG LOCK"
		camera_mode_changed.emit("[A] CAM // STEADY DRAG VIEW")
		return

	if is_aoe:
		# Locked Variant A: Wide enemy-line sweep for Row / AllEnemies / Ricochet
		var portrait_y := 2.2 if viewport_aspect < 1.0 else 0.0
		_desired_pos = Vector3(-4.0 - pull * 0.28, 4.45 + pull * 0.34 + portrait_y, 10.6 + pull * 1.0)
		_desired_look = enemy_center + Vector3(0.15, 0.15, 0.0)
		_desired_fov = 52.0 if viewport_aspect < 1.0 else 47.0
		_desired_roll_deg = -2.0
		_last_cut_kind = "SNAP-EASE (AOE LOCK)"
		camera_mode_changed.emit("[A] CAM // AOE SWARM LOCK")
	else:
		# Locked Variant A: Outside-flank 2-shot (no teammate foreground photobomb!)
		var dir := target_pos - actor_pos
		dir.y = 0.0
		dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.RIGHT
		var outside_sign: float = -1.0 if actor_pos.z < -0.5 else 1.0
		var side := Vector3(-dir.z, 0.0, dir.x) * outside_sign
		var extra_z := 1.4 if viewport_aspect < 1.0 else 0.0
		_desired_pos = actor_pos - dir * (3.55 + extra_z) + side * (2.35 + extra_z * 0.45) + Vector3(0.0, 2.25 + extra_z * 0.5, 0.0)
		_desired_look = target_pos.lerp(actor_pos, 0.14) + Vector3(0.0, 1.22, 0.0)
		_desired_fov = 47.0 if viewport_aspect < 1.0 else 40.5
		_desired_roll_deg = -2.6 * outside_sign
		_last_cut_kind = "SNAP-EASE (2-SHOT)"
		camera_mode_changed.emit("[A] CAM // OUTSIDE-FLANK LOCK")


func set_mode_action_cutin_ex(actor_pos: Vector3, target_pos: Vector3, is_player: bool, is_signature: bool, is_crit: bool) -> void:
	current_mode = Mode.ACTION_CUTIN
	_mode_time = 0.0
	_last_actor_pos = actor_pos
	_last_target_pos = target_pos
	_last_is_player = is_player
	_focus_actor_pos = actor_pos
	_focus_target_pos = target_pos
	_focus_actor_is_player = is_player
	_is_signature_cutin = is_signature
	_is_crit_cutin = is_crit

	var front_x: float = 2.45 if is_player else -2.45
	var side_z: float = 1.55 if is_player else -1.55
	var sign_roll: float = -1.0 if is_player else 1.0
	_lerp_speed = 11.5

	if is_crit:
		_letterbox_target = 1.0
		var cpos := actor_pos + Vector3(front_x * 0.96, 1.48, side_z * 0.72)
		var clook := actor_pos + Vector3(0.0, 1.62, 0.0)
		_snap_cut(cpos, clook, 27.5, sign_roll * 9.5)
		_last_cut_kind = "LEONE CRIT SNAP"
		crit_flash_requested.emit(0.55)
		camera_mode_changed.emit("[A] CAM // LEONE CRIT CUT-IN")
	elif is_signature:
		_letterbox_target = 1.0
		var cut_pos := actor_pos + Vector3(front_x * 1.08, 1.34, side_z * 1.05)
		var cut_look := actor_pos + Vector3(0.0, 1.50, 0.0)
		_snap_cut(cut_pos, cut_look, 33.0, sign_roll * 7.5)
		_last_cut_kind = "PS1 HARD CUT-IN"
		camera_mode_changed.emit("[A] CAM // DUTCH CUT-IN")
	else:
		_letterbox_target = 0.0
		var pull := _compute_swarm_pull()
		_desired_pos = Vector3(-7.6 - pull * 0.4, 3.3 + pull * 0.25, 7.2 + pull * 0.85)
		_desired_look = actor_pos.lerp(target_pos, 0.48) + Vector3(0.0, 1.25, 0.0)
		_desired_fov = 42.0
		_desired_roll_deg = -1.6
		_last_cut_kind = "BRISK 3/4 PUNCH"
		camera_mode_changed.emit("[A] CAM // BRISK BASIC")


func set_mode_impact_focus_ex(target_pos: Vector3, attacker_pos: Vector3, is_crit: bool, is_aoe: bool = false) -> void:
	current_mode = Mode.IMPACT_FOCUS
	_mode_time = 0.0
	_last_target_pos = target_pos
	_last_actor_pos = attacker_pos
	_focus_target_pos = target_pos
	_focus_actor_pos = attacker_pos
	_is_crit_cutin = is_crit
	_letterbox_target = 1.0 if (is_crit or is_aoe) else 0.0

	var from_dir := attacker_pos - target_pos
	from_dir.y = 0.0
	from_dir = from_dir.normalized() if from_dir.length_squared() > 0.001 else Vector3.LEFT
	var side := Vector3(-from_dir.z, 0.0, from_dir.x)
	_trauma_dir = -from_dir

	_lerp_speed = 12.0
	if is_aoe:
		var pull := _compute_swarm_pull()
		var p_aoe := Vector3(1.2, 4.2 + pull * 0.35, 9.6 + pull * 0.95)
		_snap_cut(p_aoe, enemy_center + Vector3(0.0, 0.95, 0.0), 44.0, 3.2)
		_last_cut_kind = "SWARM IMPACT CUT"
	else:
		var dist := 3.25 if is_crit else 3.75
		var pos := target_pos + from_dir * dist + side * 2.55 + Vector3(0.0, 1.80, 0.0)
		var look := target_pos + Vector3(0.0, 1.22, 0.0)
		_snap_cut(pos, look, 35.0 if is_crit else 40.0, 6.2 if is_crit else 4.2)
		_last_cut_kind = "IMPACT HARD CUT"

	_fov_punch = -4.5 if is_crit else -2.0
	_roll_kick_deg = 4.2 if is_crit else 1.8
	trigger_shake(0.52 if is_crit else 0.26)
	if hitstop_enabled:
		trigger_hitstop(0.095 if is_crit else 0.052, 0.06)
	camera_mode_changed.emit("[A] CAM // IMPACT FOCUS")


func trigger_hitstop(real_seconds: float, scale_factor: float = 0.06) -> void:
	if not hitstop_enabled:
		return
	_time_dilation_remaining = maxf(_time_dilation_remaining, real_seconds)
	_active_time_scale = clampf(scale_factor, 0.04, 1.0)
	Engine.time_scale = _active_time_scale


func force_snap_to_desired() -> void:
	var snapped_pos := _apply_targeting_offset(_desired_pos, _desired_look)
	if camera != null:
		camera.global_position = snapped_pos
		camera.fov = _desired_fov
	_current_look = _desired_look
	_current_roll_deg = _desired_roll_deg
	if camera != null and camera.global_position.distance_squared_to(_current_look) > 0.001:
		camera.look_at_from_position(camera.global_position, _current_look, Vector3.UP)
		camera.rotate_object_local(Vector3.FORWARD, deg_to_rad(_current_roll_deg))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	var vp := get_viewport()
	if vp != null:
		var sz := vp.get_visible_rect().size
		if sz.y > 1.0:
			viewport_aspect = sz.x / sz.y

	var raw_delta := delta / maxf(Engine.time_scale, 0.04)
	if _time_dilation_remaining > 0.0:
		_time_dilation_remaining = maxf(0.0, _time_dilation_remaining - raw_delta)
		if _time_dilation_remaining <= 0.0:
			_active_time_scale = 1.0
			Engine.time_scale = 1.0

	_mode_time += delta
	var pull := _compute_swarm_pull()

	match current_mode:
		Mode.ESTABLISHING_SWEEP:
			var t := clampf(_mode_time / 1.85, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - t, 3.0)
			_desired_pos = Vector3(
				lerpf(-10.8 - pull * 0.35, -1.2, e),
				lerpf(7.8 + pull * 0.3, 3.4 + pull * 0.25, e),
				lerpf(13.4 + pull * 1.05, 9.8 + pull * 0.95, e)
			)
			_desired_look = Vector3(lerpf(0.6, 0.5, e), 1.3, 0.0)
			_desired_fov = lerpf(52.0, 46.0, e)
			_desired_roll_deg = lerpf(-3.5, 0.0, e)
		Mode.COMMAND_OVER_SHOULDER:
			_desired_pos.x = (-8.8 - pull * 0.52) + sin(_mode_time * 0.4) * 0.16
		Mode.ACTION_CUTIN:
			if _is_signature_cutin or _is_crit_cutin:
				var dpull := minf(_mode_time * 0.55, 0.42)
				var fx: float = ((2.60 if not _is_crit_cutin else 2.30) - dpull) * (1.0 if _focus_actor_is_player else -1.0)
				var sz: float = (1.60 if not _is_crit_cutin else 1.15) * (1.0 if _focus_actor_is_player else -1.0)
				_desired_pos = _focus_actor_pos + Vector3(fx, 1.42 + dpull * 0.14, sz)
				_desired_look = _focus_actor_pos + Vector3(0.0, 1.56 if not _is_crit_cutin else 1.62, 0.0)

	_fov_punch = lerpf(_fov_punch, 0.0, clampf(raw_delta * 11.0, 0.0, 1.0))
	_roll_kick_deg = lerpf(_roll_kick_deg, 0.0, clampf(raw_delta * 10.0, 0.0, 1.0))

	var weight := clampf(delta * _lerp_speed, 0.0, 1.0)
	var effective_pos := _apply_targeting_offset(_desired_pos, _desired_look)
	camera.global_position = camera.global_position.lerp(effective_pos, weight)
	_current_look = _current_look.lerp(_desired_look, weight)
	camera.fov = clampf(lerpf(camera.fov, _desired_fov + _fov_punch, weight), 18.0, 75.0)
	_current_roll_deg = lerpf(_current_roll_deg, _desired_roll_deg, weight)

	var shake_offset := Vector3.ZERO
	if _shake_intensity > 0.005:
		var jitter := Vector3(
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-0.5, 0.5)
		)
		shake_offset = (jitter * 0.65 + _trauma_dir * _rng.randf_range(0.2, 1.0) * 0.45) * _shake_intensity
		_shake_intensity = maxf(0.0, _shake_intensity - raw_delta * _shake_decay)

	var final_pos := camera.global_position + shake_offset
	if final_pos.distance_squared_to(_current_look) > 0.001:
		camera.look_at_from_position(final_pos, _current_look, Vector3.UP)
		camera.rotate_object_local(Vector3.FORWARD, deg_to_rad(_current_roll_deg + _roll_kick_deg))

	var desired_lb := 0.0
	if letterbox_mode == "on":
		desired_lb = 1.0
	elif letterbox_mode == "auto":
		desired_lb = _letterbox_target
	if absf(_letterbox_current - desired_lb) > 0.004:
		_letterbox_current = lerpf(_letterbox_current, desired_lb, clampf(raw_delta * 9.0, 0.0, 1.0))
		letterbox_changed.emit(_letterbox_current)
