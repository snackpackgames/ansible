class_name PrototypeCameraVariants
extends BattleCameraRig

## THROWAWAY PROTOTYPE — Ticket #9 (Map #6)
## Three structurally different PS1-era Final Fantasy battle camera choreography variants,
## switchable live inside BattleArena.tscn via the floating bottom bar or --cam-variant=A|B|C.
##
## Plan: Compare (A) PS1 Classic Hard Cuts [FF7/8], (B) Continuous Steadicam Duel [FFX/Leone],
## and (C) Snappy Tactical Cinema [180°-Safe / Mobile-First] across establishing sweep,
## idle pan, command framing, target/AoE lock, skill & crit cut-ins, hit-stop/shake, and victory.

signal variant_changed(variant_key: String)
signal letterbox_changed(amount: float)
signal crit_flash_requested(intensity: float)

const VARIANT_META := {
	"A": {
		"short": "A · PS1 Hybrid Cuts (LOCKED)",
		"cut_style": "HYBRID CUTS",
		"summary": "Fast snap-ease on Command/Target, hard cuts on 1-2 AP Skills/CRITs/Impact, 5s FF7 idle montage, tight hero orbit.",
	},
	"B": {
		"short": "B · Steadicam Duel (FFX/Leone)",
		"cut_style": "SPRING CRANE",
		"summary": "Fluid unbroken crane sweeps, tight hip OTS command, whip-pan + bolt chase, slow-mo crit dilation.",
	},
	"C": {
		"short": "C · Snappy Tactical (180° Mobile)",
		"cut_style": "180° ANCHORED",
		"summary": "Zero-flip side diorama for 4v6 swarms, brisk basic attacks, letterboxed Dutch cut-ins on skills/crits.",
	},
}

var active_variant: String = "A"
var hitstop_enabled: bool = true
var letterbox_mode: String = "auto" # "auto", "on", "off"
var formation_label: String = "3v3"

# Arena bounds updated by controller so 3v3 and 4v6 swarms both stay framed
var squad_center := Vector3(-4.6, 1.2, 0.0)
var enemy_center := Vector3(4.6, 1.2, 0.0)
var squad_span_z: float = 5.0
var enemy_span_z: float = 4.8

# Extended choreography state
var _is_crit_cutin: bool = false
var _is_signature_cutin: bool = true
var _is_aoe_lock: bool = false
var _last_cut_kind: String = "SMOOTH"
var _idle_montage_idx: int = -1
var _letterbox_target: float = 0.0
var _letterbox_current: float = 0.0

# Projectile tracking (used by Variant B bolt-chase)
var _tracking_projectile: bool = false
var _projectile_world_pos := Vector3.ZERO

# Deterministic hit-stop / slow-mo state (works in live play AND MovieWriter --fixed-fps)
var _time_dilation_remaining: float = 0.0
var _active_time_scale: float = 1.0
var _fov_punch: float = 0.0
var _roll_kick_deg: float = 0.0
var _trauma_dir := Vector3.ZERO

# Last beat params so switching variants live immediately re-frames the current shot!
var _last_actor_pos := Vector3(-4.4, 0.0, -2.5)
var _last_target_pos := Vector3(4.4, 0.0, -2.4)
var _last_is_player: bool = true


func set_variant(key: String) -> void:
	var upper := key.to_upper()
	if not VARIANT_META.has(upper):
		return
	active_variant = upper
	_idle_montage_idx = -1
	_reapply_current_mode_for_variant()
	variant_changed.emit(active_variant)
	camera_mode_changed.emit(get_mode_label())


func set_arena_bounds(p_center: Vector3, p_span_z: float, e_center: Vector3, e_span_z: float, f_label: String) -> void:
	squad_center = p_center
	squad_span_z = maxf(p_span_z, 3.0)
	enemy_center = e_center
	enemy_span_z = maxf(e_span_z, 3.0)
	formation_label = f_label


func get_mode_label() -> String:
	var base := super.get_mode_label()
	return "[%s] %s" % [active_variant, base]


func get_telemetry() -> Dictionary:
	var meta: Dictionary = VARIANT_META.get(active_variant, {})
	return {
		"variant": active_variant,
		"variant_short": String(meta.get("short", active_variant)),
		"cut_style": String(meta.get("cut_style", "")),
		"last_cut": _last_cut_kind,
		"mode": get_mode_label(),
		"fov": camera.fov if camera != null else _desired_fov,
		"roll_deg": _current_roll_deg + _roll_kick_deg,
		"time_scale": _active_time_scale,
		"shake": _shake_intensity,
		"letterbox": _letterbox_current,
		"formation": formation_label,
		"hitstop": hitstop_enabled,
	}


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


func _reapply_current_mode_for_variant() -> void:
	match current_mode:
		Mode.ESTABLISHING_SWEEP:
			set_mode_establishing()
		Mode.IDLE_ORBIT:
			set_mode_idle_orbit()
		Mode.COMMAND_OVER_SHOULDER:
			set_mode_command_over_shoulder(_last_actor_pos, enemy_center)
		Mode.TARGET_LOCK:
			set_mode_target_lock_ex(_last_actor_pos, _last_target_pos, _is_aoe_lock)
		Mode.ACTION_CUTIN:
			set_mode_action_cutin_ex(_last_actor_pos, _last_target_pos, _last_is_player, _is_signature_cutin, _is_crit_cutin)
		Mode.IMPACT_FOCUS:
			set_mode_impact_focus_ex(_last_target_pos, _last_actor_pos, _is_crit_cutin)
		Mode.VICTORY_ORBIT:
			set_mode_victory_orbit(squad_center)


# ============================================================================
# Overridden & Extended Camera Beat Entrypoints
# ============================================================================

func set_mode_establishing() -> void:
	current_mode = Mode.ESTABLISHING_SWEEP
	_mode_time = 0.0
	_tracking_projectile = false
	_is_crit_cutin = false
	_letterbox_target = 1.0

	var swarm_pull := maxf(0.0, (enemy_span_z - 4.8) * 0.45)
	match active_variant:
		"A":
			# High dramatic PS1 crane dive from diagonal corner
			_lerp_speed = 4.6
			_snap_cut(Vector3(-10.8, 7.8, 13.4 + swarm_pull), Vector3(0.4, 1.3, 0.0), 52.0, -3.5)
			_last_cut_kind = "CRANE DIVE"
		"B":
			# Horizon-to-duel grand arc starting from the ringed gas giant & neon arch
			_lerp_speed = 3.2
			_snap_cut(Vector3(6.5, 6.4, -10.5), Vector3(0.0, 2.2, 0.0), 54.0, 2.5)
			_last_cut_kind = "HORIZON ARC"
		"C":
			# Brisk 1.1s elevated tactical overview zoom into anchored side diorama
			_lerp_speed = 6.2
			_snap_cut(Vector3(-0.6, 8.6, 15.8 + swarm_pull), Vector3(0.2, 1.1, 0.0), 48.0, 0.0)
			_last_cut_kind = "BRISK ZOOM"
	camera_mode_changed.emit(get_mode_label())


func set_mode_idle_orbit() -> void:
	current_mode = Mode.IDLE_ORBIT
	_mode_time = 0.0
	_idle_montage_idx = -1
	_tracking_projectile = false
	_letterbox_target = 0.0
	match active_variant:
		"A":
			_lerp_speed = 4.0
			_last_cut_kind = "MONTAGE CUTS"
		"B":
			_lerp_speed = 2.6
			_last_cut_kind = "STEADICAM 8"
		"C":
			_lerp_speed = 3.6
			_desired_roll_deg = 0.0
			_desired_fov = 44.0
			_last_cut_kind = "ANCHOR TRUCK"
	camera_mode_changed.emit(get_mode_label())


func set_mode_command_over_shoulder(actor_pos: Vector3, e_center: Vector3) -> void:
	current_mode = Mode.COMMAND_OVER_SHOULDER
	_mode_time = 0.0
	_last_actor_pos = actor_pos
	_focus_actor_pos = actor_pos
	_focus_target_pos = e_center
	_focus_actor_is_player = true
	_tracking_projectile = false
	_is_aoe_lock = false
	_letterbox_target = 0.0

	var swarm_pull := maxf(0.0, (maxf(enemy_span_z, squad_span_z) - 4.8) * 0.55)

	match active_variant:
		"A":
			# Classic FF7/FF8 side-angled 3/4 wide line-up — fast snap-ease (~0.18s) to avoid jarring planning cuts
			_desired_pos = Vector3(-8.8 - swarm_pull * 0.5, 3.6 + swarm_pull * 0.25, 7.6 + swarm_pull * 0.9)
			_desired_look = Vector3(0.6, 1.25, 0.0)
			_desired_fov = 46.0
			_desired_roll_deg = -1.2
			_lerp_speed = 11.5
			_last_cut_kind = "SNAP-EASE"
		"B":
			# Tight hip/shoulder Sergio Leone / FFX Over-The-Shoulder on OUTSIDE flank (avoids hat & teammate occlusion!)
			var out_z: float = -2.35 if actor_pos.z < -0.5 else 2.35
			_desired_pos = actor_pos + Vector3(-3.85, 2.38, out_z)
			_desired_look = e_center.lerp(actor_pos + Vector3(3.4, 1.32, 0.0), 0.18)
			_desired_fov = 43.0
			_desired_roll_deg = -2.2
			_lerp_speed = 4.8
			_last_cut_kind = "SPRING GLIDE"
		"C":
			# Elevated 180°-safe broadcast tactical diorama (left=squad, right=enemies, 0° roll, clears bottom HUD)
			_desired_pos = Vector3(-0.8, 5.2 + swarm_pull * 0.5, 12.6 + swarm_pull * 1.25)
			_desired_look = Vector3(0.45, 0.92, 0.0)
			_desired_fov = 44.0
			_desired_roll_deg = 0.0
			_lerp_speed = 7.2
			_last_cut_kind = "ANCHOR PAN"

	camera_mode_changed.emit(get_mode_label())


func set_mode_target_lock(actor_pos: Vector3, target_pos: Vector3) -> void:
	set_mode_target_lock_ex(actor_pos, target_pos, false)


func set_mode_target_lock_ex(actor_pos: Vector3, target_pos: Vector3, is_aoe: bool) -> void:
	current_mode = Mode.TARGET_LOCK
	_mode_time = 0.0
	_last_actor_pos = actor_pos
	_last_target_pos = target_pos
	_focus_actor_pos = actor_pos
	_focus_target_pos = target_pos
	_is_aoe_lock = is_aoe
	_tracking_projectile = false
	_letterbox_target = 0.35 if is_aoe else 0.0

	var dir := (target_pos - actor_pos)
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.RIGHT
	# Always step to the OUTSIDE flank of the shooter so squadmates never photobomb the foreground!
	var outside_sign: float = -1.0 if actor_pos.z < -0.5 else 1.0
	var side := Vector3(-dir.z, 0.0, dir.x) * outside_sign
	var swarm_pull := maxf(0.0, (enemy_span_z - 4.8) * 0.5)

	match active_variant:
		"A":
			# Fast snap-ease (~0.18s) into crisp outside-flank 2-shot (or wide enemy-line sweep on AoE)
			_lerp_speed = 12.5
			_last_cut_kind = "SNAP-EASE"
			if is_aoe:
				_desired_pos = Vector3(-4.2, 4.3, 10.4 + swarm_pull)
				_desired_look = enemy_center + Vector3(0.0, 0.05, 0.0)
				_desired_fov = 47.0
				_desired_roll_deg = -2.0
			else:
				_desired_pos = actor_pos - dir * 3.45 + side * 2.25 + Vector3(0.0, 2.15, 0.0)
				_desired_look = target_pos.lerp(actor_pos, 0.14) + Vector3(0.0, 1.25, 0.0)
				_desired_fov = 40.0
				_desired_roll_deg = -2.6 * outside_sign
		"B":
			# Smooth lateral rack-glide down the Drifter's outside flank barrel
			_lerp_speed = 5.4
			_last_cut_kind = "RACK GLIDE"
			if is_aoe:
				_desired_pos = actor_pos + Vector3(-4.5, 3.2, 5.8 + swarm_pull * 0.5)
				_desired_look = enemy_center + Vector3(0.0, 0.05, 0.0)
				_desired_fov = 48.0
				_desired_roll_deg = -1.8
			else:
				_desired_pos = actor_pos - dir * 3.35 + side * 2.10 + Vector3(0.0, 2.08, 0.0)
				_desired_look = target_pos + Vector3(0.0, 1.25, 0.0)
				_desired_fov = 39.0
				_desired_roll_deg = -2.4 * outside_sign
		"C":
			# 180°-safe micro-nudge & shallow zoom — targets NEVER flip sides on mobile!
			_lerp_speed = 8.0
			_last_cut_kind = "SAFE NUDGE"
			if is_aoe:
				_desired_pos = Vector3(0.4, 5.4 + swarm_pull * 0.5, 12.6 + swarm_pull * 1.15)
				_desired_look = enemy_center.lerp(Vector3(0.8, 0.95, 0.0), 0.38)
				_desired_fov = 45.0
				_desired_roll_deg = 0.0
			else:
				var bias_z := clampf(target_pos.z * 0.35, -1.6, 1.6)
				_desired_pos = Vector3(0.2, 4.55 + swarm_pull * 0.35, 11.2 + swarm_pull * 0.95 + bias_z * 0.25)
				_desired_look = target_pos.lerp(actor_pos, 0.32) + Vector3(0.0, 1.02, 0.0)
				_desired_fov = 39.5
				_desired_roll_deg = 0.0

	camera_mode_changed.emit(get_mode_label())


func set_mode_action_cutin(actor_pos: Vector3, target_pos: Vector3, is_player: bool) -> void:
	set_mode_action_cutin_ex(actor_pos, target_pos, is_player, true, false)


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
	_tracking_projectile = false

	var front_x: float = 2.45 if is_player else -2.45
	var side_z: float = 1.55 if is_player else -1.55
	var sign_roll: float = -1.0 if is_player else 1.0

	match active_variant:
		"A":
			# Selective PS1 hard-cut close-ups: 1-2 Cylinder AP skills & CRITs cut in with letterbox;
			# 0-AP basic attacks stay brisk in 3/4 wide framing with a quick micro-zoom punch (no fatigue).
			_lerp_speed = 11.5
			if is_crit:
				_letterbox_target = 1.0
				var cpos := actor_pos + Vector3(front_x * 0.96, 1.48, side_z * 0.72)
				var clook := actor_pos + Vector3(0.0, 1.62, 0.0)
				_snap_cut(cpos, clook, 27.5, sign_roll * 9.5)
				_last_cut_kind = "LEONE CRIT SNAP"
				crit_flash_requested.emit(0.55)
			elif is_signature:
				_letterbox_target = 1.0
				var cut_pos := actor_pos + Vector3(front_x * 1.08, 1.34, side_z * 1.05)
				var cut_look := actor_pos + Vector3(0.0, 1.50, 0.0)
				_snap_cut(cut_pos, cut_look, 33.0, sign_roll * 7.5)
				_last_cut_kind = "PS1 HARD CUT-IN"
			else:
				_letterbox_target = 0.0
				var swarm_pull := maxf(0.0, (enemy_span_z - 4.8) * 0.5)
				_desired_pos = Vector3(-7.6 - swarm_pull * 0.4, 3.3 + swarm_pull * 0.2, 7.2 + swarm_pull * 0.8)
				_desired_look = actor_pos.lerp(target_pos, 0.48) + Vector3(0.0, 1.25, 0.0)
				_desired_fov = 42.0
				_desired_roll_deg = -1.6
				_last_cut_kind = "BRISK 3/4 PUNCH"
		"B":
			# Fast whip-pan dolly rush around muzzle (NO hard cut unless CRIT kill-flash)
			_lerp_speed = 9.5
			_letterbox_target = 0.9 if (is_signature or is_crit) else 0.4
			var mult := 0.98 if is_crit else 1.15
			_desired_pos = actor_pos + Vector3(front_x * mult, 1.46, side_z * 1.12)
			_desired_look = actor_pos + Vector3(0.0, 1.54, 0.0)
			_desired_fov = 31.0 if is_crit else 36.0
			_desired_roll_deg = sign_roll * (6.8 if is_crit else 4.5)
			_last_cut_kind = "CRIT WHIP-RUSH" if is_crit else "WHIP-PAN RUSH"
			if is_crit:
				crit_flash_requested.emit(0.45)
		"C":
			# Selective cut-in: 0-AP basics stay in brisk anchored view; Skills & Crits get punchy Dutch cut-in!
			_lerp_speed = 12.0
			if is_signature or is_crit:
				_letterbox_target = 1.0
				var c_mult := 0.98 if is_crit else 1.08
				var cut_pos := actor_pos + Vector3(front_x * c_mult, 1.44, absf(side_z) * 0.96) # Always +Z side (180° safe!)
				var cut_look := actor_pos + Vector3(0.0, 1.56, 0.0)
				_snap_cut(cut_pos, cut_look, 29.5 if is_crit else 33.0, sign_roll * (8.5 if is_crit else 6.8))
				_last_cut_kind = "LETTERBOX CRIT" if is_crit else "SKILL CUT-IN"
				if is_crit:
					crit_flash_requested.emit(0.50)
			else:
				# Keep tactical framing with snappy micro-zoom punch so basic attacks feel lightning fast
				_letterbox_target = 0.0
				_desired_pos = Vector3(-0.6, 4.4, 10.2)
				_desired_look = actor_pos.lerp(target_pos, 0.45) + Vector3(0.0, 1.25, 0.0)
				_desired_fov = 39.5
				_desired_roll_deg = 0.0
				_last_cut_kind = "BRISK MICRO-ZOOM"

	camera_mode_changed.emit(get_mode_label())


func notify_projectile_position(world_pos: Vector3) -> void:
	_projectile_world_pos = world_pos
	if active_variant == "B":
		_tracking_projectile = true


func clear_projectile_tracking() -> void:
	_tracking_projectile = false


func set_mode_impact_focus(target_pos: Vector3, attacker_pos: Vector3) -> void:
	set_mode_impact_focus_ex(target_pos, attacker_pos, false)


func set_mode_impact_focus_ex(target_pos: Vector3, attacker_pos: Vector3, is_crit: bool) -> void:
	current_mode = Mode.IMPACT_FOCUS
	_mode_time = 0.0
	_last_target_pos = target_pos
	_last_actor_pos = attacker_pos
	_focus_target_pos = target_pos
	_focus_actor_pos = attacker_pos
	_is_crit_cutin = is_crit
	_tracking_projectile = false

	var from_dir := (attacker_pos - target_pos)
	from_dir.y = 0.0
	from_dir = from_dir.normalized() if from_dir.length_squared() > 0.001 else Vector3.LEFT
	var side := Vector3(-from_dir.z, 0.0, from_dir.x)

	match active_variant:
		"A":
			# Classic PS1 hard-cut reverse impact angle
			_lerp_speed = 9.0
			_letterbox_target = 0.85 if is_crit else 0.0
			var ipos := target_pos + from_dir * 3.5 + side * 2.5 + Vector3(0.0, 1.72, 0.0)
			var ilook := target_pos + Vector3(0.0, 1.25, 0.0)
			_snap_cut(ipos, ilook, 35.0 if is_crit else 40.0, 6.2 if is_crit else 4.2)
			_last_cut_kind = "REVERSE HARD CUT"
		"B":
			# Continuous whip-follow into dramatic low impact angle
			_lerp_speed = 8.5
			_letterbox_target = 0.8 if is_crit else 0.25
			_desired_pos = target_pos + from_dir * 3.9 + side * 2.4 + Vector3(0.0, 1.55, 0.0)
			_desired_look = target_pos + Vector3(0.0, 1.28, 0.0)
			_desired_fov = 34.0 if is_crit else 40.0
			_desired_roll_deg = 5.4 if is_crit else 3.2
			_last_cut_kind = "IMPACT FOLLOW"
		"C":
			# 180°-safe impact zoom (ALWAYS stays on +Z broadcast side so left/right never flips!)
			_lerp_speed = 10.5
			_letterbox_target = 0.7 if is_crit else 0.0
			var sign_x := -1.0 if target_pos.x > 0.0 else 1.0
			_desired_pos = target_pos + Vector3(sign_x * 2.9, 2.55, 5.8)
			_desired_look = target_pos + Vector3(0.0, 1.22, 0.0)
			_desired_fov = 34.0 if is_crit else 38.5
			_desired_roll_deg = -3.8 if is_crit else 0.0
			_last_cut_kind = "180° SAFE IMPACT"

	camera_mode_changed.emit(get_mode_label())


func trigger_impact_feedback(is_crit: bool, hit_dir: Vector3 = Vector3.RIGHT) -> void:
	_trauma_dir = hit_dir.normalized() if hit_dir.length_squared() > 0.001 else Vector3.RIGHT

	match active_variant:
		"A":
			trigger_shake(0.54 if is_crit else 0.28)
			_roll_kick_deg = (6.5 if is_crit else 2.8) * (1.0 if _rng.randf() > 0.5 else -1.0)
			_fov_punch = -4.5 if is_crit else -2.0
			if hitstop_enabled:
				_trigger_time_dilation(0.06, 0.095 if is_crit else 0.052)
			if is_crit:
				crit_flash_requested.emit(0.70)
		"B":
			trigger_shake(0.62 if is_crit else 0.34)
			_roll_kick_deg = (8.0 if is_crit else 3.5)
			_fov_punch = -7.5 if is_crit else -3.0
			if hitstop_enabled:
				# Variant B uses dramatic FFX/Leone slow-motion dilation on crits!
				_trigger_time_dilation(0.22 if is_crit else 0.12, 0.18 if is_crit else 0.06)
			if is_crit:
				crit_flash_requested.emit(0.65)
		"C":
			trigger_shake(0.42 if is_crit else 0.20)
			_roll_kick_deg = (4.0 if is_crit else 1.4)
			_fov_punch = -4.0 if is_crit else -1.5
			if hitstop_enabled:
				_trigger_time_dilation(0.08, 0.080 if is_crit else 0.044)
			if is_crit:
				crit_flash_requested.emit(0.55)


func _trigger_time_dilation(scale_val: float, real_duration: float) -> void:
	_active_time_scale = clampf(scale_val, 0.05, 1.0)
	_time_dilation_remaining = maxf(_time_dilation_remaining, real_duration)
	Engine.time_scale = _active_time_scale


func set_mode_victory_orbit(s_center: Vector3) -> void:
	current_mode = Mode.VICTORY_ORBIT
	_mode_time = 0.0
	_focus_actor_pos = s_center
	_tracking_projectile = false
	_letterbox_target = 0.85
	match active_variant:
		"A":
			_lerp_speed = 4.2
			_desired_fov = 46.0
			_desired_roll_deg = -1.6
			_last_cut_kind = "HERO ORBIT"
		"B":
			_lerp_speed = 2.8
			_desired_fov = 46.0
			_desired_roll_deg = -1.2
			_last_cut_kind = "GAS-GIANT CRANE"
		"C":
			_lerp_speed = 4.6
			_desired_fov = 38.0
			_desired_roll_deg = 0.0
			_last_cut_kind = "POSSE TRACK"
	camera_mode_changed.emit(get_mode_label())


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	# Recover deterministic real-time delta even while Engine.time_scale < 1.0
	var raw_delta := delta / maxf(Engine.time_scale, 0.04)
	if _time_dilation_remaining > 0.0:
		_time_dilation_remaining -= raw_delta
		if _time_dilation_remaining <= 0.0:
			_time_dilation_remaining = 0.0
			_active_time_scale = 1.0
			Engine.time_scale = 1.0

	_mode_time += delta
	var swarm_pull := maxf(0.0, (enemy_span_z - 4.8) * 0.5)

	match current_mode:
		Mode.ESTABLISHING_SWEEP:
			match active_variant:
				"A":
					var t := clampf(_mode_time / 1.85, 0.0, 1.0)
					var e := 1.0 - pow(1.0 - t, 3.0)
					_desired_pos = Vector3(lerpf(-10.8, -1.5, e), lerpf(7.8, 3.3, e), lerpf(13.4 + swarm_pull, 9.4 + swarm_pull, e))
					_desired_look = Vector3(lerpf(0.4, 0.2, e), 1.35, 0.0)
					_desired_roll_deg = lerpf(-3.5, 0.0, e)
					_desired_fov = lerpf(52.0, 46.0, e)
				"B":
					var t := clampf(_mode_time / 2.2, 0.0, 1.0)
					var e := 1.0 - pow(1.0 - t, 2.6)
					var angle := lerpf(-0.95, 2.15, e)
					var rad := lerpf(12.2, 8.8 + swarm_pull, e)
					_desired_pos = Vector3(sin(angle) * rad * 0.95, lerpf(6.8, 2.9, e), cos(angle) * rad)
					_desired_look = Vector3(lerpf(1.2, -0.4, e), lerpf(2.8, 1.35, e), 0.0)
					_desired_roll_deg = lerpf(2.5, -1.5, e)
					_desired_fov = lerpf(54.0, 45.0, e)
				"C":
					var t := clampf(_mode_time / 1.1, 0.0, 1.0)
					var e := 1.0 - pow(1.0 - t, 3.2)
					_desired_pos = Vector3(lerpf(-0.6, -1.1, e), lerpf(8.6, 4.9 + swarm_pull * 0.45, e), lerpf(15.8 + swarm_pull, 11.4 + swarm_pull * 1.15, e))
					_desired_look = Vector3(0.55, 1.15, 0.0)
					_desired_roll_deg = 0.0
					_desired_fov = lerpf(48.0, 44.0, e)

		Mode.IDLE_ORBIT:
			match active_variant:
				"A":
					# Classic FF7 periodic multi-angle cut montage every 5.0s per angle
					var idx := int(floor(_mode_time / 5.0)) % 3
					var local_t := fmod(_mode_time, 5.0)
					if idx != _idle_montage_idx:
						_idle_montage_idx = idx
						if idx == 0:
							_snap_cut(Vector3(-5.0, 2.2, 8.8 + swarm_pull), Vector3(0.4, 1.3, 0.0), 44.0, -1.5)
						elif idx == 1:
							_snap_cut(Vector3(1.5, 7.6, 11.8 + swarm_pull), Vector3(0.0, 1.1, 0.0), 48.0, 0.0)
						else:
							_snap_cut(Vector3(8.4, 2.6, -5.2), Vector3(-2.8, 1.35, 0.0), 42.0, 2.0)
						_last_cut_kind = "MONTAGE CUT #%d" % (idx + 1)
					if idx == 0:
						_desired_pos = Vector3(-5.0 + local_t * 0.85, 2.2 + local_t * 0.10, 8.8 + swarm_pull)
					elif idx == 1:
						_desired_pos = Vector3(1.5 - local_t * 0.55, 7.6 - local_t * 0.18, 11.8 + swarm_pull - local_t * 0.25)
					else:
						_desired_pos = Vector3(8.4, 2.6 + local_t * 0.08, -5.2 + local_t * 0.85)
				"B":
					# Fluid continuous figure-8 frontier steadicam drift
					var a := _mode_time * 0.34
					_desired_pos = Vector3(sin(a) * 5.2, 3.1 + sin(a * 2.0) * 0.48, 8.8 + swarm_pull + cos(a) * 1.9)
					_desired_look = Vector3(sin(a * 0.5) * 0.8, 1.35, 0.0)
					_desired_roll_deg = sin(a) * 1.8
					_desired_fov = 45.0 + sin(a * 1.5) * 1.5
				"C":
					# Restrained 180°-safe horizontal truck keeping enemy nameplates steady
					var sway := sin(_mode_time * 0.55) * 1.35
					_desired_pos = Vector3(-1.1 + sway, 4.9 + swarm_pull * 0.45, 11.4 + swarm_pull * 1.15)
					_desired_look = Vector3(0.55 + sway * 0.2, 1.15, 0.0)
					_desired_roll_deg = 0.0
					_desired_fov = 44.0

		Mode.COMMAND_OVER_SHOULDER:
			match active_variant:
				"A":
					# Rock-steady FF7/8 3/4 wide framing with barely-there cinematic push
					_desired_pos.x = (-8.8 - swarm_pull * 0.5) + sin(_mode_time * 0.4) * 0.22
				"B":
					# Subtle Leone handheld shoulder breathing
					var sway := sin(_mode_time * 1.25) * 0.14
					_desired_pos.y = _focus_actor_pos.y + 1.78 + sin(_mode_time * 0.9) * 0.07
					_desired_look.z = _focus_target_pos.z + sway
				"C":
					# Ultra-clean stationary tactical anchor (0 seasickness)
					pass

		Mode.ACTION_CUTIN:
			if active_variant == "B" and _tracking_projectile:
				# Variant B chases the plasma bolt mid-flight across the duel lane!
				_desired_pos = _projectile_world_pos + Vector3(0.0, 2.0, 5.6)
				_desired_look = _projectile_world_pos
				_desired_fov = 39.0
				_desired_roll_deg = 2.5
			elif (active_variant == "C" or active_variant == "A") and not (_is_signature_cutin or _is_crit_cutin):
				pass
			else:
				var pull := minf(_mode_time * 0.55, 0.42)
				var front_x: float = ((2.60 if not _is_crit_cutin else 2.30) - pull) * (1.0 if _focus_actor_is_player else -1.0)
				var side_z: float = (1.60 if not _is_crit_cutin else 1.15) * (1.0 if (_focus_actor_is_player or active_variant == "C") else -1.0)
				_desired_pos = _focus_actor_pos + Vector3(front_x, 1.42 + pull * 0.14, side_z)
				_desired_look = _focus_actor_pos + Vector3(0.0, 1.56 if not _is_crit_cutin else 1.62, 0.0)

		Mode.VICTORY_ORBIT:
			# Ground orbit center to floor y=0 so vertical framing aims at full Drifter bodies (0..2m), not over their hats!
			var base_center := Vector3(_focus_actor_pos.x, 0.0, _focus_actor_pos.z)
			var squad_z_pad := maxf(0.0, (squad_span_z - 5.0) * 0.7)
			match active_variant:
				"A":
					# Wide elliptical FF7 hero orbit: extra Z radius keeps closest Drifter well-framed when aligned with the lineup
					var a := _mode_time * 0.78 + 0.45
					var pull_t := clampf(_mode_time / 3.5, 0.0, 1.0)
					var rx := lerpf(7.8, 7.0, pull_t) + squad_z_pad * 0.5
					var rz := lerpf(9.6, 8.8, pull_t) + squad_z_pad
					_desired_pos = base_center + Vector3(cos(a) * rx, 2.05 + sin(a * 0.7) * 0.22, sin(a) * rz)
					_desired_look = base_center + Vector3(0.0, 0.95, 0.0)
				"B":
					# Heroic front-low crane sweep framing surviving Drifters against the ringed gas giant!
					var t := clampf(_mode_time / 2.8, 0.0, 1.0)
					var e := 1.0 - pow(1.0 - t, 2.2)
					_desired_pos = base_center + Vector3(lerpf(6.8, 4.8, e), lerpf(1.45, 2.55, e), lerpf(4.6, 7.6 + squad_z_pad, e))
					_desired_look = base_center + Vector3(lerpf(0.0, -0.4, e), lerpf(1.05, 1.45, e), lerpf(0.0, -1.2, e))
				"C":
					# Western posse curtain-call track left-to-right across surviving Drifters' full silhouettes
					var t := clampf(_mode_time / 2.4, 0.0, 1.0)
					var e := 1.0 - pow(1.0 - t, 2.5)
					var z_pan := lerpf(-squad_span_z * 0.45, squad_span_z * 0.45, e)
					_desired_pos = base_center + Vector3(lerpf(6.6, 7.8, e), 1.95, z_pan + 3.4)
					_desired_look = base_center + Vector3(0.0, 1.0, z_pan * 0.45)

	# Decay transient punch & kick feedback using unscaled delta so hit-stop recovery feels snappy
	_fov_punch = lerpf(_fov_punch, 0.0, clampf(raw_delta * 11.0, 0.0, 1.0))
	_roll_kick_deg = lerpf(_roll_kick_deg, 0.0, clampf(raw_delta * 10.0, 0.0, 1.0))

	var weight := clampf(delta * _lerp_speed, 0.0, 1.0)
	camera.global_position = camera.global_position.lerp(_desired_pos, weight)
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

	# Smooth widescreen cinema letterbox transition
	var desired_lb := 0.0
	if letterbox_mode == "on":
		desired_lb = 1.0
	elif letterbox_mode == "auto":
		desired_lb = _letterbox_target
	if absf(_letterbox_current - desired_lb) > 0.004:
		_letterbox_current = lerpf(_letterbox_current, desired_lb, clampf(raw_delta * 9.0, 0.0, 1.0))
		letterbox_changed.emit(_letterbox_current)
