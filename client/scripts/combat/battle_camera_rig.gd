class_name BattleCameraRig
extends Node3D
## PlayStation-era Final Fantasy cinematic battle camera rig — Graduated Variant A (PS1 Hybrid Cuts).
## Supports:
## - 1.85s Establishing Sweep, fast snap-ease (~0.18s) Command 3/4 wide & outside-flank / AoE Target Lock
## - Brisk 0-AP basic punch (42 deg FOV, no letterbox), 1-2 AP Dutch close-ups (+/-7.5 deg, 33 deg FOV),
##   Sergio Leone CRIT visor snaps (+/-9.5 deg, 27.5 deg FOV), dual-Drifter Crossfire hard cuts,
##   and reverse over-target impacts (+4.2/+6.2 deg)
## - 5.0s real-time 3-angle FF7 idle montage (unaffected by 2x playback scale)
## - Grounded elliptical Victory Orbit (91c135c: base_center.y = 0.0, torso aim y = 0.95)
## - Behind-HUD CanvasLayer 5 widescreen letterbox bars (zero Control anchor warnings)
## - Bounded targeting camera nudges (+0.90m Back-Row lift, HIGH +2.15m/+1.25m, +/-24 deg yaw, +0..2.8m elev)
## - Decoupled BattlePlaybackClock integration (never mutates Engine.time_scale) & Reduced Camera Motion path

signal camera_mode_changed(mode_label: String)
signal letterbox_changed(amount: float)
signal crit_flash_requested(intensity: float)

enum Mode {
	ESTABLISHING_SWEEP,
	IDLE_ORBIT,
	COMMAND_OVER_SHOULDER,
	TARGET_LOCK,
	ACTION_CUTIN,
	CROSSFIRE_CUTIN,
	IMPACT_FOCUS,
	VICTORY_ORBIT,
}

const IDLE_MONTAGE_INTERVAL_SEC: float = 5.0
const LETTERBOX_BAR_HEIGHT_PX: float = 54.0

var camera: Camera3D
var playback_clock: BattlePlaybackClock
var letterbox_layer: CanvasLayer
var letterbox_top: ColorRect
var letterbox_bottom: ColorRect

var current_mode: Mode = Mode.ESTABLISHING_SWEEP
var reduced_motion: bool = false
var letterbox_mode: String = "auto" # "auto", "on", "off"
var formation_label: String = "3v3"

# Dynamic arena bounds updated by SwarmArenaLayout
var squad_center := Vector3(-4.6, 1.0, 0.0)
var enemy_center := Vector3(5.0, 1.0, 0.0)
var squad_span_z: float = 4.8
var enemy_span_z: float = 4.8
var enemy_span_x: float = 2.0
var viewport_aspect: float = 16.0 / 9.0

# Bounded player camera adjustment during targeting (auto-resets on COMMIT)
var target_cam_yaw_deg: float = 0.0 # clamped -24..+24 deg
var target_cam_elev: float = 0.0 # clamped 0..+2.8 m
var high_angle_mode: bool = false # one-tap HIGH (+2.15m lift, +1.25m pullback)
## Share of the screen width a side panel covers on the right; the view turns to keep the fight in the clear part.
var covered_right: float = 0.0
var _covered_right_now: float = 0.0
var back_row_focus_lift: float = 0.0 # automatic +0.90m lift when targeting Back Row

var _desired_pos := Vector3(0.0, 5.2, 11.5)
var _desired_look := Vector3(0.0, 1.3, 0.0)
var _desired_fov: float = 46.0
var _desired_roll_deg: float = 0.0

var _current_look := Vector3(0.0, 1.3, 0.0)
var _current_roll_deg: float = 0.0
var _lerp_speed: float = 5.5
var _mode_time: float = 0.0
var _idle_real_timer: float = 0.0
var _idle_montage_idx: int = 0

var _focus_actor_pos := Vector3(-4.2, 0.0, 0.0)
var _focus_partner_pos := Vector3(-4.8, 0.0, 2.0)
var _focus_target_pos := Vector3(4.2, 0.0, 0.0)
var _focus_actor_is_player: bool = true
var _victory_base_center := Vector3(-4.6, 0.0, 0.0)

var _is_signature_cutin: bool = true
var _is_crit_cutin: bool = false
var _last_cut_kind: String = "SNAP-EASE"
var _letterbox_target: float = 0.0
var _letterbox_current: float = 0.0

var _fov_punch: float = 0.0
var _roll_kick_deg: float = 0.0
var _shake_intensity: float = 0.0
var _shake_decay: float = 4.2
var _trauma_dir := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 9001
	camera = Camera3D.new()
	camera.name = "MainBattleCamera"
	camera.current = true
	camera.fov = _desired_fov
	camera.near = 0.1
	camera.far = 260.0
	add_child(camera)

	# Dedicated CanvasLayer 5 for widescreen letterbox bars (strictly behind HUD layer 10).
	# Uses PRESET_TOP_WIDE / PRESET_BOTTOM_WIDE + offset_top/offset_bottom to avoid anchor warnings.
	letterbox_layer = CanvasLayer.new()
	letterbox_layer.name = "LetterboxLayer"
	letterbox_layer.layer = 5
	add_child(letterbox_layer)

	letterbox_top = ColorRect.new()
	letterbox_top.name = "LetterboxTop"
	letterbox_top.color = Color.BLACK
	letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	letterbox_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	letterbox_top.offset_top = 0.0
	letterbox_top.offset_bottom = 0.0
	letterbox_layer.add_child(letterbox_top)

	letterbox_bottom = ColorRect.new()
	letterbox_bottom.name = "LetterboxBottom"
	letterbox_bottom.color = Color.BLACK
	letterbox_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	letterbox_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	letterbox_bottom.offset_top = 0.0
	letterbox_bottom.offset_bottom = 0.0
	letterbox_layer.add_child(letterbox_bottom)

	set_letterbox_amount(0.0)
	set_mode_establishing()


func bind_playback_clock(clock: BattlePlaybackClock) -> void:
	playback_clock = clock
	if playback_clock != null:
		reduced_motion = playback_clock.reduced_camera_motion
		if not playback_clock.reduced_camera_motion_changed.is_connected(_on_reduced_motion_changed):
			playback_clock.reduced_camera_motion_changed.connect(_on_reduced_motion_changed)


func _on_reduced_motion_changed(enabled: bool) -> void:
	reduced_motion = enabled
	if _is_steady_wide_only():
		_apply_steady_wide_framing()


func _is_steady_wide_only() -> bool:
	if reduced_motion:
		return true
	if playback_clock != null and not playback_clock.allows_cutins():
		return true
	return false


func _is_shake_allowed() -> bool:
	if _is_steady_wide_only():
		return false
	var acc := get_node_or_null("/root/AccessibilitySettings")
	if acc != null and not bool(acc.get("camera_shake")):
		return false
	return true


func set_arena_bounds(
	p_center: Vector3,
	p_span_z: float,
	e_center: Vector3,
	e_span_z: float,
	e_span_x: float,
	f_label: String = "3v3"
) -> void:
	squad_center = p_center
	squad_span_z = maxf(p_span_z, 3.0)
	enemy_center = e_center
	enemy_span_z = maxf(e_span_z, 3.0)
	enemy_span_x = maxf(e_span_x, 1.5)
	formation_label = f_label


func set_letterbox_amount(amount: float) -> void:
	var clamped := clampf(amount, 0.0, 1.0)
	if _is_steady_wide_only() or (playback_clock != null and not playback_clock.allows_letterbox()):
		clamped = 0.0
	_letterbox_current = clamped
	var h := LETTERBOX_BAR_HEIGHT_PX * clamped
	if letterbox_top != null:
		letterbox_top.offset_top = 0.0
		letterbox_top.offset_bottom = h
	if letterbox_bottom != null:
		letterbox_bottom.offset_top = -h
		letterbox_bottom.offset_bottom = 0.0
	letterbox_changed.emit(_letterbox_current)


func set_letterbox_visible(visible: bool, _duration: float = 0.25) -> void:
	_letterbox_target = 1.0 if visible else 0.0
	set_letterbox_amount(_letterbox_target)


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
	back_row_focus_lift = 0.0


func _compute_swarm_pull() -> float:
	var z_pull := maxf(0.0, (maxf(enemy_span_z, squad_span_z) - 4.8) * 0.58)
	var x_pull := maxf(0.0, (enemy_span_x - 1.8) * 0.42)
	var aspect_pull := 0.0
	if viewport_aspect < 1.0:
		aspect_pull = 4.6
	elif viewport_aspect > 2.0:
		aspect_pull = 0.65
	return z_pull + x_pull + aspect_pull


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


func _apply_steady_wide_framing() -> void:
	var pull := _compute_swarm_pull()
	_desired_pos = Vector3(-8.4 - pull * 0.5, 4.1 + pull * 0.3, 8.6 + pull * 0.9)
	_desired_look = Vector3(0.6, 1.25, 0.0)
	_desired_fov = 47.0
	_desired_roll_deg = 0.0
	_letterbox_target = 0.0
	set_letterbox_amount(0.0)
	_lerp_speed = 6.0
	_last_cut_kind = "STEADY WIDE"


func get_mode_label() -> String:
	if reduced_motion:
		return "CAM // REDUCED MOTION WIDE"
	if playback_clock != null and playback_clock.speed_mode == BattlePlaybackClock.SpeedMode.FAST:
		return "CAM // FAST 3/4 WIDE"
	match current_mode:
		Mode.ESTABLISHING_SWEEP:
			return "CAM // ESTABLISHING SWEEP"
		Mode.IDLE_ORBIT:
			return "CAM // IDLE MONTAGE"
		Mode.COMMAND_OVER_SHOULDER:
			return "CAM // 3/4 WIDE COMMAND"
		Mode.TARGET_LOCK:
			return "CAM // TARGET LOCK"
		Mode.ACTION_CUTIN:
			return "CAM // LEONE CRIT CUT-IN" if _is_crit_cutin else ("CAM // DUTCH CUT-IN" if _is_signature_cutin else "CAM // BRISK BASIC")
		Mode.CROSSFIRE_CUTIN:
			return "CAM // CROSSFIRE DUAL CUT-IN"
		Mode.IMPACT_FOCUS:
			return "CAM // IMPACT FOCUS"
		Mode.VICTORY_ORBIT:
			return "CAM // VICTORY ORBIT"
	return "CAM // FRONTIER"


func get_idle_montage_index() -> int:
	return _idle_montage_idx


func get_victory_base_center() -> Vector3:
	return _victory_base_center


func get_telemetry() -> Dictionary:
	return {
		"mode": get_mode_label(),
		"last_cut": _last_cut_kind,
		"fov": camera.fov if camera != null else _desired_fov,
		"desired_fov": _desired_fov,
		"desired_roll_deg": _desired_roll_deg,
		"roll_deg": _current_roll_deg + _roll_kick_deg,
		"letterbox": _letterbox_current,
		"formation": formation_label,
		"yaw_deg": target_cam_yaw_deg,
		"elev": target_cam_elev + back_row_focus_lift + (2.15 if high_angle_mode else 0.0),
		"high_angle": high_angle_mode,
		"back_row_lift": back_row_focus_lift,
	}


func set_mode_establishing() -> void:
	current_mode = Mode.ESTABLISHING_SWEEP
	_mode_time = 0.0
	_is_crit_cutin = false
	if _is_steady_wide_only():
		_apply_steady_wide_framing()
		camera_mode_changed.emit(get_mode_label())
		return
	_letterbox_target = 1.0
	var pull := _compute_swarm_pull()
	_lerp_speed = 4.6
	_snap_cut(Vector3(-10.8 - pull * 0.35, 7.8 + pull * 0.3, 13.4 + pull * 1.05), Vector3(0.7, 1.25, 0.0), 52.0, -3.5)
	_last_cut_kind = "CRANE DIVE"
	set_letterbox_amount(1.0)
	camera_mode_changed.emit(get_mode_label())


func set_mode_idle_orbit() -> void:
	current_mode = Mode.IDLE_ORBIT
	_mode_time = 0.0
	_idle_real_timer = 0.0
	_idle_montage_idx = 0
	if _is_steady_wide_only():
		_apply_steady_wide_framing()
		camera_mode_changed.emit(get_mode_label())
		return
	_letterbox_target = 0.0
	_apply_idle_montage_angle(0)
	camera_mode_changed.emit(get_mode_label())


func _apply_idle_montage_angle(angle_idx: int) -> void:
	var pull := _compute_swarm_pull()
	var idx := posmod(angle_idx, 3)
	_idle_montage_idx = idx
	match idx:
		0:
			_snap_cut(Vector3(-8.4 - pull * 0.45, 3.8 + pull * 0.25, 8.2 + pull * 0.85), Vector3(0.6, 1.2, 0.0), 46.0, -1.0)
		1:
			_snap_cut(Vector3(7.6 + pull * 0.35, 4.4 + pull * 0.25, 9.2 + pull * 0.85), Vector3(-1.2, 1.25, 0.0), 44.0, 1.4)
		2:
			_snap_cut(Vector3(-1.8, 6.2 + pull * 0.35, -10.4 - pull * 0.85), Vector3(0.4, 1.15, 0.0), 48.0, 0.0)
	_last_cut_kind = "IDLE MONTAGE HARD CUT"


func set_mode_command_over_shoulder(actor_pos: Vector3, e_center: Vector3) -> void:
	current_mode = Mode.COMMAND_OVER_SHOULDER
	_mode_time = 0.0
	_focus_actor_pos = actor_pos
	_focus_target_pos = e_center
	_focus_actor_is_player = true
	if _is_steady_wide_only():
		_apply_steady_wide_framing()
		camera_mode_changed.emit(get_mode_label())
		return
	var pull := _compute_swarm_pull()
	var portrait_y := 2.4 if viewport_aspect < 1.0 else 0.0
	var portrait_fov := 54.0 if viewport_aspect < 1.0 else 46.0
	_desired_pos = Vector3(-8.8 - pull * 0.52, 3.7 + pull * 0.32 + portrait_y, 7.8 + pull * 0.92)
	_desired_look = Vector3(0.95 + (enemy_span_x - 1.5) * 0.14, 1.22, enemy_center.z * 0.25)
	_desired_fov = portrait_fov
	_desired_roll_deg = -1.2
	_lerp_speed = 11.5
	_letterbox_target = 0.0
	_last_cut_kind = "SNAP-EASE (3/4 WIDE)"
	camera_mode_changed.emit(get_mode_label())


func set_mode_target_lock(actor_pos: Vector3, target_pos: Vector3, is_back_row: bool = false, is_aoe: bool = false) -> void:
	current_mode = Mode.TARGET_LOCK
	_mode_time = 0.0
	_focus_actor_pos = actor_pos
	_focus_target_pos = target_pos
	set_back_row_focus(is_back_row)
	if _is_steady_wide_only():
		_apply_steady_wide_framing()
		camera_mode_changed.emit(get_mode_label())
		return

	var pull := _compute_swarm_pull()
	_lerp_speed = 12.5
	if is_aoe:
		var portrait_y := 2.2 if viewport_aspect < 1.0 else 0.0
		_desired_pos = Vector3(-4.0 - pull * 0.28, 4.45 + pull * 0.34 + portrait_y, 10.6 + pull * 1.0)
		_desired_look = enemy_center + Vector3(0.15, 0.15, 0.0)
		_desired_fov = 52.0 if viewport_aspect < 1.0 else 47.0
		_desired_roll_deg = -2.0
		_letterbox_target = 0.35
		_last_cut_kind = "SNAP-EASE (AOE LOCK)"
	else:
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
		_letterbox_target = 0.0
		_last_cut_kind = "SNAP-EASE (2-SHOT)"
	camera_mode_changed.emit(get_mode_label())


func set_mode_action_cutin(
	actor_pos: Vector3,
	target_pos: Vector3,
	is_player: bool,
	is_signature: bool = true,
	is_crit: bool = false
) -> void:
	current_mode = Mode.ACTION_CUTIN
	_mode_time = 0.0
	_focus_actor_pos = actor_pos
	_focus_target_pos = target_pos
	_focus_actor_is_player = is_player
	_is_signature_cutin = is_signature
	_is_crit_cutin = is_crit

	if _is_steady_wide_only():
		_apply_steady_wide_framing()
		camera_mode_changed.emit(get_mode_label())
		return

	var front_x: float = 2.45 if is_player else -2.45
	var side_z: float = 1.55 if is_player else -1.55
	var sign_roll: float = -1.0 if is_player else 1.0
	_lerp_speed = 11.5

	if is_crit:
		_letterbox_target = 1.0
		set_letterbox_amount(1.0)
		var cpos := actor_pos + Vector3(front_x * 0.96, 1.48, side_z * 0.72)
		var clook := actor_pos + Vector3(0.0, 1.62, 0.0)
		_snap_cut(cpos, clook, 27.5, sign_roll * 9.5)
		_last_cut_kind = "LEONE CRIT SNAP"
		crit_flash_requested.emit(0.55)
	elif is_signature:
		_letterbox_target = 1.0
		set_letterbox_amount(1.0)
		var cut_pos := actor_pos + Vector3(front_x * 1.08, 1.34, side_z * 1.05)
		var cut_look := actor_pos + Vector3(0.0, 1.50, 0.0)
		_snap_cut(cut_pos, cut_look, 33.0, sign_roll * 7.5)
		_last_cut_kind = "PS1 HARD CUT-IN"
	else:
		_letterbox_target = 0.0
		set_letterbox_amount(0.0)
		var pull := _compute_swarm_pull()
		_desired_pos = Vector3(-7.6 - pull * 0.4, 3.3 + pull * 0.25, 7.2 + pull * 0.85)
		_desired_look = actor_pos.lerp(target_pos, 0.48) + Vector3(0.0, 1.25, 0.0)
		_desired_fov = 42.0
		_desired_roll_deg = -1.6
		_last_cut_kind = "BRISK 3/4 PUNCH"
	camera_mode_changed.emit(get_mode_label())


func set_mode_crossfire_cutin(actor_a: Vector3, actor_b: Vector3, target_pos: Vector3) -> void:
	current_mode = Mode.CROSSFIRE_CUTIN
	_mode_time = 0.0
	_focus_actor_pos = actor_a
	_focus_partner_pos = actor_b
	_focus_target_pos = target_pos
	_is_signature_cutin = true
	_is_crit_cutin = false
	if _is_steady_wide_only():
		_apply_steady_wide_framing()
		camera_mode_changed.emit(get_mode_label())
		return
	var midpoint := actor_a.lerp(actor_b, 0.5)
	var span := maxf(actor_a.distance_to(actor_b), 2.2)
	_letterbox_target = 1.0
	set_letterbox_amount(1.0)
	_snap_cut(midpoint + Vector3(3.1 + span * 0.35, 1.55, 2.2 + span * 0.25), midpoint + Vector3(0.0, 1.35, 0.0), 34.0, -7.5)
	_last_cut_kind = "CROSSFIRE HARD CUT"
	camera_mode_changed.emit(get_mode_label())


func set_mode_impact_focus(
	target_pos: Vector3,
	attacker_pos: Vector3,
	is_crit: bool = false,
	is_aoe: bool = false
) -> void:
	current_mode = Mode.IMPACT_FOCUS
	_mode_time = 0.0
	_focus_target_pos = target_pos
	_focus_actor_pos = attacker_pos
	_is_crit_cutin = is_crit

	if playback_clock != null:
		playback_clock.trigger_hit_stop(-1.0, is_crit)

	if _is_steady_wide_only():
		_apply_steady_wide_framing()
		camera_mode_changed.emit(get_mode_label())
		return

	_letterbox_target = 1.0 if (is_crit or is_aoe) else 0.0
	set_letterbox_amount(_letterbox_target)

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
	camera_mode_changed.emit(get_mode_label())


func set_mode_victory_orbit(squad_origin: Vector3) -> void:
	current_mode = Mode.VICTORY_ORBIT
	_mode_time = 0.0
	# Grounded elliptical Victory Orbit (91c135c: base_center.y = 0.0, torso aim y = 0.95)
	_victory_base_center = Vector3(squad_origin.x, 0.0, squad_origin.z)
	_focus_actor_pos = _victory_base_center
	_lerp_speed = 3.5
	_desired_fov = 44.0
	_desired_roll_deg = 0.0
	_letterbox_target = 0.0 if _is_steady_wide_only() else 0.65
	set_letterbox_amount(_letterbox_target)
	_last_cut_kind = "VICTORY ORBIT"
	camera_mode_changed.emit(get_mode_label())


func trigger_shake(intensity: float) -> void:
	if not _is_shake_allowed():
		return
	_shake_intensity = maxf(_shake_intensity, intensity)


func step_camera(delta: float) -> void:
	var vp := get_viewport()
	if vp != null:
		var sz := vp.get_visible_rect().size
		if sz.y > 1.0:
			viewport_aspect = sz.x / sz.y

	var scaled_delta := playback_clock.get_scaled_delta(delta) if playback_clock != null else delta
	var real_delta := playback_clock.get_real_delta(delta) if playback_clock != null else delta

	_mode_time += scaled_delta
	var pull := _compute_swarm_pull()

	match current_mode:
		Mode.ESTABLISHING_SWEEP:
			if not _is_steady_wide_only():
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
		Mode.IDLE_ORBIT:
			if not _is_steady_wide_only() and (playback_clock == null or playback_clock.allows_idle_montage()):
				_idle_real_timer += real_delta
				if _idle_real_timer >= IDLE_MONTAGE_INTERVAL_SEC:
					_idle_real_timer -= IDLE_MONTAGE_INTERVAL_SEC
					_apply_idle_montage_angle(_idle_montage_idx + 1)
		Mode.COMMAND_OVER_SHOULDER:
			if not _is_steady_wide_only():
				_desired_pos.x = (-8.8 - pull * 0.52) + sin(_mode_time * 0.4) * 0.16
		Mode.ACTION_CUTIN:
			if not _is_steady_wide_only() and (_is_signature_cutin or _is_crit_cutin):
				var dpull := minf(_mode_time * 0.55, 0.42)
				var fx: float = ((2.60 if not _is_crit_cutin else 2.30) - dpull) * (1.0 if _focus_actor_is_player else -1.0)
				var sz: float = (1.60 if not _is_crit_cutin else 1.15) * (1.0 if _focus_actor_is_player else -1.0)
				_desired_pos = _focus_actor_pos + Vector3(fx, 1.42 + dpull * 0.14, sz)
				_desired_look = _focus_actor_pos + Vector3(0.0, 1.56 if not _is_crit_cutin else 1.62, 0.0)
		Mode.VICTORY_ORBIT:
			var a := _mode_time * 0.42
			var z_pad := maxf(0.0, (squad_span_z - 4.8) * 0.55)
			var rx := lerpf(7.8, 7.0, 0.5 + sin(_mode_time * 0.3) * 0.5)
			var rz := lerpf(9.6, 8.8, 0.5 + cos(_mode_time * 0.3) * 0.5) + z_pad
			_desired_pos = _victory_base_center + Vector3(cos(a) * rx, 1.85 + sin(a * 0.5) * 0.25, sin(a) * rz)
			_desired_look = _victory_base_center + Vector3(0.0, 0.95, 0.0)

	_fov_punch = lerpf(_fov_punch, 0.0, clampf(real_delta * 11.0, 0.0, 1.0))
	_roll_kick_deg = lerpf(_roll_kick_deg, 0.0, clampf(real_delta * 10.0, 0.0, 1.0))

	var weight := clampf(scaled_delta * _lerp_speed, 0.0, 1.0)
	var effective_pos := _apply_targeting_offset(_desired_pos, _desired_look)
	if camera != null:
		camera.global_position = camera.global_position.lerp(effective_pos, weight)
		_current_look = _current_look.lerp(_desired_look, weight)
		camera.fov = clampf(lerpf(camera.fov, _desired_fov + _fov_punch, weight), 18.0, 75.0)
		_current_roll_deg = lerpf(_current_roll_deg, _desired_roll_deg, weight)

		var shake_offset := Vector3.ZERO
		if _shake_intensity > 0.005 and _is_shake_allowed():
			var jitter := Vector3(
				_rng.randf_range(-1.0, 1.0),
				_rng.randf_range(-1.0, 1.0),
				_rng.randf_range(-0.5, 0.5)
			)
			shake_offset = (jitter * 0.65 + _trauma_dir * _rng.randf_range(0.2, 1.0) * 0.45) * _shake_intensity
			_shake_intensity = maxf(0.0, _shake_intensity - real_delta * _shake_decay)

		var final_pos := camera.global_position + shake_offset
		if final_pos.distance_squared_to(_current_look) > 0.001:
			camera.look_at_from_position(final_pos, _current_look, Vector3.UP)
			_covered_right_now = covered_right if _is_steady_wide_only() else lerpf(_covered_right_now, covered_right, weight)
			var half_view := tan(deg_to_rad(camera.fov * 0.5)) * viewport_aspect
			camera.rotate_object_local(Vector3.UP, -atan(half_view * _covered_right_now))
			if not _is_steady_wide_only():
				camera.rotate_object_local(Vector3.FORWARD, deg_to_rad(_current_roll_deg + _roll_kick_deg))

	var desired_lb := 0.0
	if not _is_steady_wide_only():
		if letterbox_mode == "on":
			desired_lb = 1.0
		elif letterbox_mode == "auto":
			desired_lb = _letterbox_target
	if absf(_letterbox_current - desired_lb) > 0.004:
		set_letterbox_amount(lerpf(_letterbox_current, desired_lb, clampf(real_delta * 9.0, 0.0, 1.0)))


func _process(delta: float) -> void:
	step_camera(delta)
