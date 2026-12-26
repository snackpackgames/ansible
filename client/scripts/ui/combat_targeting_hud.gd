class_name CombatTargetingHUD
extends Control

## Graduated Combat Targeting Ergonomics & HUD Telegraphs (Map #6, Issue #96).
## Implements:
## - Direct 3D Tap & Touch / Pointer target selection (>= 88px halos, 2-tap confirm, > 14px drag guard)
## - Floating FRONT / BACK row pills over row centroids in Row mode
## - Thumb Aim Helper Pad (PREV, ROW FLIP, NEXT, HIGH CAM, Q/E NUDGE, RESET) with Landscape/Portrait adaptation
## - Quiet Target Telemetry Ribbon above Command Deck with steady/unstoppable break suppression
## - Smart auto-collapsing overhead plates (expand primary/splash/intent; collapse non-intent swarm to micro-bars)
## - Crimson Squad Roster threat pills (TARGETED for single, AOE IN for squad-wide wind-ups)

signal target_selected(target_id: String)
signal row_selected(row_name: String)
signal confirm_action_requested()
signal cycle_target_requested(direction: int)
signal row_flip_requested()
signal camera_nudge_requested(delta_yaw: float, delta_elev: float)
signal camera_high_angle_toggled()
signal camera_reset_requested()

const COL_CYAN := Color(0.22, 0.94, 1.0, 1.0)
const COL_ORANGE := Color(1.0, 0.48, 0.18, 1.0)
const COL_MAGENTA := Color(1.0, 0.24, 0.64, 1.0)
const COL_CRIMSON := Color(1.0, 0.22, 0.28, 1.0)
const COL_GOLD := Color(1.0, 0.90, 0.34, 1.0)
const COL_AMBER := Color(1.0, 0.74, 0.22, 1.0)
const COL_INK_BG := Color(0.08, 0.05, 0.12, 0.92)
const COL_MUTED_BG := Color(0.055, 0.045, 0.075, 0.85)
const COL_CREAM := Color(0.96, 0.94, 0.90, 1.0)
const COL_ASH := Color(0.72, 0.70, 0.76, 1.0)

const TAP_HALO_RADIUS: float = 88.0
const DRAG_THRESHOLD_PX: float = 14.0

# Layers
var _tap_catcher: Control
var _row_pills_layer: Control
var _plates_layer: Control
var _telemetry_ribbon: PanelContainer
var _telemetry_label: Label
var _aim_helper_pad: PanelContainer
var _high_angle_btn: Button
var _front_row_pill: Button
var _back_row_pill: Button

# Pointer / Drag State
var _press_start_pos: Vector2 = Vector2.ZERO
var _last_drag_pos: Vector2 = Vector2.ZERO
var _is_pressed: bool = false
var _is_drag_cam: bool = false
var _is_rmb_drag: bool = false

# Cached Simulation & Layout State
var _cached_preview: Dictionary = {}
var _cached_enemies: Array = []
var _cached_players: Array = []
var _cached_skill: Dictionary = {}
var _cached_actors: Dictionary = {}
var _cached_camera: Camera3D = null
var _projected_targets: Dictionary = {} # cid -> Vector2
var _threatened_player_ids: Dictionary = {} # pid -> "single" | "all"
var _enemy_plates: Dictionary = {} # eid -> Control
var _selected_target_id: String = ""
var _selected_row: String = "front"
var _high_angle_active: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_ui()


func _build_ui() -> void:
	# 1. Full-screen arena tap & drag input catcher
	_tap_catcher = Control.new()
	_tap_catcher.name = "ArenaTapCatcher"
	_tap_catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tap_catcher.mouse_filter = Control.MOUSE_FILTER_PASS
	_tap_catcher.gui_input.connect(_on_tap_catcher_gui_input)
	add_child(_tap_catcher)

	# 2. Overhead plates layer
	_plates_layer = Control.new()
	_plates_layer.name = "OverheadPlatesLayer"
	_plates_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_plates_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_plates_layer)

	# 3. Floating row pills layer
	_row_pills_layer = Control.new()
	_row_pills_layer.name = "RowPillsLayer"
	_row_pills_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_row_pills_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row_pills_layer)

	_front_row_pill = Button.new()
	_front_row_pill.name = "FrontRowPill"
	_front_row_pill.text = "◎ FRONT ROW"
	_front_row_pill.custom_minimum_size = Vector2(118, 32)
	_front_row_pill.add_theme_font_size_override("font_size", 11)
	_style_starlight_button(_front_row_pill, true, COL_CYAN)
	_front_row_pill.pressed.connect(func() -> void: _on_row_pill_pressed("front"))
	_front_row_pill.visible = false
	_row_pills_layer.add_child(_front_row_pill)

	_back_row_pill = Button.new()
	_back_row_pill.name = "BackRowPill"
	_back_row_pill.text = "◎ BACK ROW"
	_back_row_pill.custom_minimum_size = Vector2(118, 32)
	_back_row_pill.add_theme_font_size_override("font_size", 11)
	_style_starlight_button(_back_row_pill, false, COL_CYAN)
	_back_row_pill.pressed.connect(func() -> void: _on_row_pill_pressed("back"))
	_back_row_pill.visible = false
	_row_pills_layer.add_child(_back_row_pill)

	# 4. Target Telemetry Ribbon
	_telemetry_ribbon = PanelContainer.new()
	_telemetry_ribbon.name = "TargetTelemetryRibbon"
	_telemetry_ribbon.add_theme_stylebox_override("panel", _make_starlight_stylebox(COL_CYAN, COL_INK_BG, 1, 3))
	_telemetry_ribbon.visible = false
	add_child(_telemetry_ribbon)

	_telemetry_label = Label.new()
	_telemetry_label.name = "TelemetryLabel"
	_telemetry_label.text = "TARGET TELEMETRY"
	_telemetry_label.add_theme_color_override("font_color", COL_CYAN)
	_telemetry_label.add_theme_font_size_override("font_size", 11)
	_telemetry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_telemetry_ribbon.add_child(_telemetry_label)

	# 5. Thumb Aim Helper Pad
	_aim_helper_pad = PanelContainer.new()
	_aim_helper_pad.name = "ThumbAimHelperPad"
	_aim_helper_pad.add_theme_stylebox_override("panel", _make_starlight_stylebox(COL_AMBER, COL_INK_BG, 2, 4))
	_aim_helper_pad.visible = false
	add_child(_aim_helper_pad)

	var pad_vb := VBoxContainer.new()
	pad_vb.add_theme_constant_override("separation", 5)
	_aim_helper_pad.add_child(pad_vb)

	var pad_title := Label.new()
	pad_title.text = "AIM HELPER · CAM ANGLE (DRAG ARENA / RMB)"
	pad_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pad_title.add_theme_color_override("font_color", COL_ASH)
	pad_title.add_theme_font_size_override("font_size", 9)
	pad_vb.add_child(pad_title)

	# Stepper Row (PREV, ROW FLIP, NEXT)
	var step_row := HBoxContainer.new()
	step_row.add_theme_constant_override("separation", 6)
	pad_vb.add_child(step_row)

	var prev_btn := Button.new()
	prev_btn.name = "PrevTargetButton"
	prev_btn.text = "◀ PREV"
	prev_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_btn.custom_minimum_size = Vector2(72, 36)
	prev_btn.add_theme_font_size_override("font_size", 11)
	_style_starlight_button(prev_btn, false, COL_CYAN)
	prev_btn.pressed.connect(func() -> void: cycle_target_requested.emit(-1))
	step_row.add_child(prev_btn)

	var row_btn := Button.new()
	row_btn.name = "RowFlipButton"
	row_btn.text = "ROW ⇅"
	row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_btn.custom_minimum_size = Vector2(72, 36)
	row_btn.add_theme_font_size_override("font_size", 11)
	_style_starlight_button(row_btn, false, COL_CYAN)
	row_btn.pressed.connect(func() -> void: row_flip_requested.emit())
	step_row.add_child(row_btn)

	var next_btn := Button.new()
	next_btn.name = "NextTargetButton"
	next_btn.text = "NEXT ▶"
	next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_btn.custom_minimum_size = Vector2(72, 36)
	next_btn.add_theme_font_size_override("font_size", 11)
	_style_starlight_button(next_btn, false, COL_CYAN)
	next_btn.pressed.connect(func() -> void: cycle_target_requested.emit(1))
	step_row.add_child(next_btn)

	# Camera Angle Nudge Row
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 5)
	pad_vb.add_child(cam_row)

	var nudge_l := Button.new()
	nudge_l.name = "CamNudgeLeftButton"
	nudge_l.text = "↶ [Q]"
	nudge_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nudge_l.custom_minimum_size = Vector2(52, 28)
	nudge_l.add_theme_font_size_override("font_size", 10)
	_style_starlight_button(nudge_l, false, COL_CYAN)
	nudge_l.pressed.connect(func() -> void: camera_nudge_requested.emit(-10.0, 0.0))
	cam_row.add_child(nudge_l)

	_high_angle_btn = Button.new()
	_high_angle_btn.name = "CamHighAngleButton"
	_high_angle_btn.text = "HIGH ↑ [T]"
	_high_angle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_high_angle_btn.custom_minimum_size = Vector2(84, 28)
	_high_angle_btn.add_theme_font_size_override("font_size", 10)
	_style_starlight_button(_high_angle_btn, false, COL_CYAN)
	_high_angle_btn.pressed.connect(func() -> void: camera_high_angle_toggled.emit())
	cam_row.add_child(_high_angle_btn)

	var nudge_r := Button.new()
	nudge_r.name = "CamNudgeRightButton"
	nudge_r.text = "[E] ↷"
	nudge_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nudge_r.custom_minimum_size = Vector2(52, 28)
	nudge_r.add_theme_font_size_override("font_size", 10)
	_style_starlight_button(nudge_r, false, COL_CYAN)
	nudge_r.pressed.connect(func() -> void: camera_nudge_requested.emit(10.0, 0.0))
	cam_row.add_child(nudge_r)

	var cam_reset := Button.new()
	cam_reset.name = "CamResetButton"
	cam_reset.text = "↺ [C]"
	cam_reset.custom_minimum_size = Vector2(44, 28)
	cam_reset.add_theme_font_size_override("font_size", 10)
	_style_starlight_button(cam_reset, false, COL_CREAM)
	cam_reset.pressed.connect(func() -> void: camera_reset_requested.emit())
	cam_row.add_child(cam_reset)


func _style_starlight_button(btn: Button, is_selected: bool, accent: Color) -> void:
	btn.add_theme_stylebox_override("normal", _make_starlight_stylebox(accent if is_selected else Color(0.80, 0.82, 0.86, 0.35), COL_INK_BG if not is_selected else Color(0.12, 0.08, 0.20, 0.95), 2 if is_selected else 1, 2))
	btn.add_theme_stylebox_override("hover", _make_starlight_stylebox(COL_AMBER, Color(0.16, 0.10, 0.24, 0.95), 2, 2))
	btn.add_theme_stylebox_override("pressed", _make_starlight_stylebox(COL_CYAN, Color(0.20, 0.14, 0.32, 1.0), 2, 2))
	btn.add_theme_stylebox_override("focus", _make_starlight_stylebox(COL_AMBER, COL_INK_BG, 2, 2))
	btn.add_theme_color_override("font_color", accent if is_selected else COL_CREAM)
	btn.add_theme_color_override("font_hover_color", COL_AMBER)
	btn.add_theme_color_override("font_pressed_color", COL_CYAN)


func _make_starlight_stylebox(border: Color, bg: Color, border_w: int = 1, radius: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


func set_high_angle_active(active: bool) -> void:
	_high_angle_active = active
	if _high_angle_btn != null:
		_high_angle_btn.text = "HIGH: ON [T]" if active else "HIGH ↑ [T]"
		_style_starlight_button(_high_angle_btn, active, COL_CYAN)


# ============================================================================
# Touch / Pointer Input Handling (>= 88px Halos & > 14px Drag Guard)
# ============================================================================

func _on_tap_catcher_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_is_rmb_drag = mb.pressed
			_last_drag_pos = mb.position
			return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press_start_pos = mb.position
				_last_drag_pos = mb.position
				_is_pressed = true
				_is_drag_cam = false
			else:
				if _is_pressed and not _is_drag_cam:
					_handle_tap_at(mb.position)
				_is_pressed = false
				_is_drag_cam = false

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _is_rmb_drag:
			var d := mm.position - _last_drag_pos
			_last_drag_pos = mm.position
			camera_nudge_requested.emit(-d.x * 0.14, d.y * 0.015)
			return

		if _is_pressed:
			if not _is_drag_cam and mm.position.distance_to(_press_start_pos) > DRAG_THRESHOLD_PX:
				_is_drag_cam = true
			if _is_drag_cam:
				var d := mm.position - _last_drag_pos
				_last_drag_pos = mm.position
				camera_nudge_requested.emit(-d.x * 0.14, d.y * 0.015)

	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_press_start_pos = st.position
			_last_drag_pos = st.position
			_is_pressed = true
			_is_drag_cam = false
		else:
			if _is_pressed and not _is_drag_cam:
				_handle_tap_at(st.position)
			_is_pressed = false
			_is_drag_cam = false

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _is_pressed:
			if not _is_drag_cam and sd.position.distance_to(_press_start_pos) > DRAG_THRESHOLD_PX:
				_is_drag_cam = true
			if _is_drag_cam:
				var d := sd.position - _last_drag_pos
				_last_drag_pos = sd.position
				camera_nudge_requested.emit(-d.x * 0.14, d.y * 0.015)


func _handle_tap_at(screen_pos: Vector2) -> void:
	var tmode := String(_cached_preview.get("mode", "single_enemy"))

	# Row mode tap handling
	if tmode == "row":
		# Check if tap was near front or back row centroid / enemy
		var hit_row := _find_nearest_row(screen_pos)
		if hit_row != "":
			if hit_row == _selected_row:
				# 2-tap confirm on same row fires immediately!
				confirm_action_requested.emit()
			else:
				row_selected.emit(hit_row)
		return

	# Single target / multi-target tap handling
	var hit := _find_nearest_target(screen_pos, TAP_HALO_RADIUS)
	var hit_id := String(hit.get("id", ""))
	if hit_id.is_empty():
		return

	if tmode == "all_enemies" or tmode == "ricochet":
		# Tapping any target in full-party mode confirms if already selected
		confirm_action_requested.emit()
		return

	if hit_id == _selected_target_id:
		# 2-tap confirm: second tap on the locked target fires COMMIT immediately!
		confirm_action_requested.emit()
	else:
		# First tap locks and previews target
		target_selected.emit(hit_id)


func _on_row_pill_pressed(row_name: String) -> void:
	if row_name == _selected_row:
		confirm_action_requested.emit()
	else:
		row_selected.emit(row_name)


func _find_nearest_target(screen_pos: Vector2, max_radius: float) -> Dictionary:
	var best_id := ""
	var best_dist := max_radius
	var mode := String(_cached_preview.get("mode", "single_enemy"))
	var candidates: Array = []

	if mode == "single_downed_ally":
		for p in _cached_players:
			if not bool(p.get("alive", true)) or int(p.get("hp", 0)) <= 0:
				candidates.append(p)
	elif mode == "single_ally":
		for p in _cached_players:
			if bool(p.get("alive", true)) and int(p.get("hp", 0)) > 0:
				candidates.append(p)
	else:
		for e in _cached_enemies:
			if bool(e.get("alive", true)) and int(e.get("hp", 0)) > 0:
				candidates.append(e)

	for c in candidates:
		var cid := String(c["id"])
		if not _projected_targets.has(cid):
			continue
		var p_pos: Vector2 = _projected_targets[cid]
		var d := screen_pos.distance_to(p_pos)
		if d < best_dist:
			best_dist = d
			best_id = cid

	return {"id": best_id, "dist": best_dist}


func _find_nearest_row(screen_pos: Vector2) -> String:
	var front_pts: Array[Vector2] = []
	var back_pts: Array[Vector2] = []
	for e in _cached_enemies:
		if not bool(e.get("alive", true)):
			continue
		var eid := String(e["id"])
		if not _projected_targets.has(eid):
			continue
		var pt: Vector2 = _projected_targets[eid]
		if String(e.get("row", "front")) == "back":
			back_pts.append(pt)
		else:
			front_pts.append(pt)

	var d_front := 9999.0
	for p in front_pts:
		d_front = minf(d_front, screen_pos.distance_to(p))

	var d_back := 9999.0
	for p in back_pts:
		d_back = minf(d_back, screen_pos.distance_to(p))

	if d_front <= TAP_HALO_RADIUS or d_back <= TAP_HALO_RADIUS:
		return "front" if d_front <= d_back else "back"
	return ""


# ============================================================================
# Overhead Plates & Auto-Collapse Logic
# ============================================================================

func rebuild_overhead_plates(
	preview: Dictionary,
	enemies: Array,
	selected_skill: Dictionary,
	intents_enabled: bool
) -> void:
	for c in _plates_layer.get_children():
		c.queue_free()
	_enemy_plates.clear()

	var mode := String(preview.get("mode", "single_enemy"))
	var primary_ids: Array = preview.get("primary", [])
	var secondary_ids: Array = preview.get("secondary", [])
	var is_interrupt := bool(selected_skill.get("is_interrupt", false))

	for e in enemies:
		if not bool(e.get("alive", true)):
			continue
		var eid := String(e["id"])
		var is_prim := primary_ids.has(eid)
		var is_sec := secondary_ids.has(eid)
		var intent: Dictionary = e.get("pending_intent", {})
		var has_intent := intents_enabled and bool(intent.get("active", false))

		# Smart Auto-Collapsing Rules:
		# - During SingleEnemy / Splash: primary, splash neighbors, and winding-up enemies expand; non-intent mobs collapse.
		# - During Row / AllEnemies / Ricochet: non-intent swarm mobs collapse to crisp micro-bars.
		var is_multi_mode := mode in ["row", "all_enemies", "ricochet"]
		var should_expand := has_intent or ((is_prim or is_sec) and not is_multi_mode)

		var plate := PanelContainer.new()
		plate.name = "EnemyPlate_" + eid
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.set_meta("is_expanded", should_expand)

		var border := COL_CYAN if is_prim else (COL_ORANGE if is_sec else (COL_CRIMSON if has_intent else Color(0.80, 0.82, 0.86, 0.25)))
		var bg := COL_INK_BG if should_expand else COL_MUTED_BG
		plate.add_theme_stylebox_override("panel", _make_starlight_stylebox(border, bg, 2 if is_prim else 1, 2))

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		plate.add_child(vb)

		if should_expand:
			var top_lbl := Label.new()
			var badge := "◎ " if is_prim else ("◈ +SPLASH " if is_sec else "")
			var ename := String(e.get("short", String(e.get("name", eid)).split(" ")[0])).to_upper()
			top_lbl.text = "%s%s" % [badge, ename]
			top_lbl.add_theme_color_override("font_color", COL_CYAN if is_prim else (COL_ORANGE if is_sec else COL_CREAM))
			top_lbl.add_theme_font_size_override("font_size", 10)
			vb.add_child(top_lbl)

		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(94 if should_expand else 52, 5 if should_expand else 4)
		bar.max_value = int(e.get("max_hp", 100))
		bar.value = int(e.get("hp", 100))
		bar.show_percentage = false
		var fill := StyleBoxFlat.new()
		fill.bg_color = COL_CYAN if is_prim else Color(0.92, 0.28, 0.32)
		bar.add_theme_stylebox_override("fill", fill)
		vb.add_child(bar)

		if has_intent:
			var intent_lbl := Label.new()
			intent_lbl.name = "IntentCalloutLabel"
			var callout := _format_intent_callout(e, intent, is_prim or is_sec, is_interrupt)
			intent_lbl.text = callout["text"]
			intent_lbl.add_theme_color_override("font_color", callout["color"])
			intent_lbl.add_theme_font_size_override("font_size", 9)
			vb.add_child(intent_lbl)

		_plates_layer.add_child(plate)
		_enemy_plates[eid] = plate


func _format_intent_callout(
	enemy: Dictionary,
	intent: Dictionary,
	is_targeted: bool,
	is_interrupt_skill: bool
) -> Dictionary:
	var locked_arr: Array = intent.get("locked_target_ids", [])
	var tgt_tag := "ALL" if locked_arr.size() > 1 else _lookup_player_short(String(locked_arr[0]) if not locked_arr.is_empty() else "")
	var skill_name := String(intent.get("skill_name", "INTENT")).to_upper()

	var interruptible := bool(intent.get("interruptible", true))
	var has_steady := _combatant_has_steady(enemy)

	if not interruptible:
		return {
			"text": "⚠ UNSTOPPABLE: %s" % skill_name,
			"color": COL_CRIMSON,
			"is_break": false,
		}
	elif has_steady:
		# Steady suppresses BREAK telegraph
		return {
			"text": "⚠ %s → %s" % [skill_name, tgt_tag],
			"color": COL_CRIMSON,
			"is_break": false,
		}
	elif is_targeted and is_interrupt_skill:
		return {
			"text": "⚡ BREAK: %s" % skill_name,
			"color": COL_CYAN,
			"is_break": true,
		}
	else:
		return {
			"text": "⚠ %s → %s" % [skill_name, tgt_tag],
			"color": COL_CRIMSON,
			"is_break": false,
		}


func _combatant_has_steady(c: Dictionary) -> bool:
	for s in c.get("statuses", []):
		var kind: String = ""
		if s is Dictionary:
			kind = String(s.get("kind", s.get("id", s.get("name", ""))))
		elif s is String:
			kind = s
		if kind.to_lower() == "steady":
			return true
	return false


func _lookup_player_short(pid: String) -> String:
	for p in _cached_players:
		if String(p.get("id", "")) == pid:
			return String(p.get("short", String(p.get("name", pid)).split(" ")[0])).to_upper()
	return "SQUAD"


func get_expanded_plate_count() -> int:
	var count := 0
	for plate in _enemy_plates.values():
		if plate != null and bool(plate.get_meta("is_expanded", false)):
			count += 1
	return count


func get_collapsed_plate_count() -> int:
	var count := 0
	for plate in _enemy_plates.values():
		if plate != null and not bool(plate.get_meta("is_expanded", false)):
			count += 1
	return count


func get_plate(eid: String) -> Control:
	return _enemy_plates.get(eid, null)


# ============================================================================
# Telemetry Ribbon Formatting
# ============================================================================

func update_telemetry_ribbon(
	preview: Dictionary,
	enemies: Array,
	selected_skill: Dictionary,
	intents_enabled: bool
) -> void:
	if _telemetry_ribbon == null or _telemetry_label == null:
		return

	var mode := String(preview.get("mode", "single_enemy"))
	var primary_ids: Array = preview.get("primary", [])
	var secondary_ids: Array = preview.get("secondary", [])
	var is_interrupt := bool(selected_skill.get("is_interrupt", false))

	var p_names: PackedStringArray = []
	var s_names: PackedStringArray = []
	var breakable_count := 0
	var winding_up_count := 0

	for e in enemies:
		if not bool(e.get("alive", true)):
			continue
		var eid := String(e["id"])
		var ename := String(e.get("short", String(e.get("name", eid)).split(" ")[0])).to_upper()
		var intent: Dictionary = e.get("pending_intent", {})
		var has_i := intents_enabled and bool(intent.get("active", false))
		var is_targeted := primary_ids.has(eid) or secondary_ids.has(eid)

		if primary_ids.has(eid):
			p_names.append(ename)
		elif secondary_ids.has(eid):
			s_names.append(ename)

		if has_i:
			var has_steady := _combatant_has_steady(e)
			var interruptible := bool(intent.get("interruptible", true))
			if is_targeted and is_interrupt and interruptible and not has_steady:
				breakable_count += 1
			else:
				winding_up_count += 1

	var msg := ""
	match mode:
		"single_enemy":
			msg = "LOCK: %s" % (", ".join(p_names) if not p_names.is_empty() else "NONE")
		"splash":
			msg = "PRIMARY: %s  ·  SPLASH: %s" % [
				", ".join(p_names) if not p_names.is_empty() else "NONE",
				", ".join(s_names) if not s_names.is_empty() else "NONE"
			]
		"row":
			msg = "%s ROW (%d TARGETS): %s" % [
				String(preview.get("row", "front")).to_upper(),
				p_names.size(),
				", ".join(p_names)
			]
		"all_enemies":
			msg = "ALL-SWARM: %d LIVING ENEMIES LOCKED" % p_names.size()
		"ricochet":
			var odds := int(round(100.0 / maxf(1.0, float(p_names.size()))))
			msg = "RICOCHET: 4 BOUNCES ACROSS %d FOES (~%d%% EACH)" % [p_names.size(), odds]
		"single_ally":
			msg = "ALLY LOCK: %s" % (", ".join(p_names) if not p_names.is_empty() else "NONE")
		"single_downed_ally":
			msg = "REVIVE LOCK: %s" % (", ".join(p_names) if not p_names.is_empty() else "NONE")

	if breakable_count > 0:
		msg += "  ·  ⚡ %d INTENT BREAKABLE" % breakable_count
	elif winding_up_count > 0:
		msg += "  ·  ⚠ %d WINDING UP" % winding_up_count

	_telemetry_label.text = msg
	_telemetry_ribbon.visible = true


# ============================================================================
# Squad Roster Threat Pills
# ============================================================================

func update_squad_threats(players: Array, enemies: Array, intents_enabled: bool = true) -> Dictionary:
	_threatened_player_ids.clear()
	if not intents_enabled:
		return _threatened_player_ids

	for e in enemies:
		if not bool(e.get("alive", true)):
			continue
		var intent: Dictionary = e.get("pending_intent", {})
		if not bool(intent.get("active", false)):
			continue
		var locked_ids: Array = intent.get("locked_target_ids", [])
		var threat_kind := "all" if locked_ids.size() > 1 else "single"
		for pid in locked_ids:
			var spid := String(pid)
			# Single target locks take precedence or overwrite "all"
			if not _threatened_player_ids.has(spid) or threat_kind == "single":
				_threatened_player_ids[spid] = threat_kind

	return _threatened_player_ids


func get_squad_threat_kind(player_id: String) -> String:
	return String(_threatened_player_ids.get(player_id, ""))


# ============================================================================
# Projections & Layout Update
# ============================================================================

func refresh_targeting(
	preview: Dictionary,
	selected_skill: Dictionary,
	players: Array,
	enemies: Array,
	target_id: String,
	row_name: String,
	intents_enabled: bool = true
) -> void:
	_cached_preview = preview
	_cached_skill = selected_skill
	_cached_players = players
	_cached_enemies = enemies
	_selected_target_id = target_id
	_selected_row = row_name

	rebuild_overhead_plates(preview, enemies, selected_skill, intents_enabled)
	update_telemetry_ribbon(preview, enemies, selected_skill, intents_enabled)
	update_squad_threats(players, enemies, intents_enabled)

	var tmode := String(preview.get("mode", "single_enemy"))
	var has_front := false
	var has_back := false
	for e in enemies:
		if bool(e.get("alive", true)):
			if String(e.get("row", "front")) == "back":
				has_back = true
			else:
				has_front = true

	_front_row_pill.visible = (tmode == "row" and has_front)
	_back_row_pill.visible = (tmode == "row" and has_back)
	_style_starlight_button(_front_row_pill, _selected_row == "front", COL_CYAN)
	_style_starlight_button(_back_row_pill, _selected_row == "back", COL_CYAN)

	_aim_helper_pad.visible = true


func update_projections(camera: Camera3D, actors: Dictionary) -> void:
	_cached_camera = camera
	_cached_actors = actors
	_projected_targets.clear()

	if camera == null:
		return

	var front_pts: Array[Vector2] = []
	var back_pts: Array[Vector2] = []

	# Project combatant positions to screen
	for cid in actors.keys():
		var actor: Node = actors[cid]
		var world_p := Vector3.ZERO
		var head_p := Vector3.ZERO
		if actor != null and "home_position" in actor:
			world_p = actor.home_position
		elif actor is Node3D:
			world_p = (actor as Node3D).global_position

		if actor != null and "get_head_world_position" in actor:
			head_p = actor.get_head_world_position()
		else:
			head_p = world_p + Vector3(0.0, 2.0, 0.0)

		if not camera.is_position_behind(world_p):
			var sp := camera.unproject_position(world_p)
			_projected_targets[cid] = sp

		# Update enemy overhead plate position
		if _enemy_plates.has(cid):
			var plate: Control = _enemy_plates[cid]
			if camera.is_position_behind(head_p):
				plate.visible = false
			else:
				plate.visible = true
				var hp_scr := camera.unproject_position(head_p)
				plate.position = hp_scr - Vector2(plate.size.x * 0.5, plate.size.y + 8.0)

	# Update row pills over row centroids
	for e in _cached_enemies:
		if not bool(e.get("alive", true)):
			continue
		var eid := String(e["id"])
		if not _projected_targets.has(eid):
			continue
		var pt: Vector2 = _projected_targets[eid]
		if String(e.get("row", "front")) == "back":
			back_pts.append(pt)
		else:
			front_pts.append(pt)

	if _front_row_pill.visible and not front_pts.is_empty():
		var avg_f := _compute_centroid(front_pts)
		_front_row_pill.position = Vector2(avg_f.x - _front_row_pill.size.x * 0.5, maxf(64.0, avg_f.y - 64.0))

	if _back_row_pill.visible and not back_pts.is_empty():
		var avg_b := _compute_centroid(back_pts)
		_back_row_pill.position = Vector2(avg_b.x - _back_row_pill.size.x * 0.5, maxf(64.0, avg_b.y - 64.0))


func _compute_centroid(pts: Array[Vector2]) -> Vector2:
	var sum := Vector2.ZERO
	for p in pts:
		sum += p
	return sum / maxf(1.0, float(pts.size()))


func apply_responsive_layout(viewport_size: Vector2) -> void:
	var is_portrait := viewport_size.x < viewport_size.y or viewport_size.x < 720.0
	var bot_margin := 14.0

	if is_portrait:
		# Mobile Portrait stacked layout
		_aim_helper_pad.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_aim_helper_pad.offset_left = 12
		_aim_helper_pad.offset_right = -12
		_aim_helper_pad.offset_bottom = -bot_margin - 134
		_aim_helper_pad.offset_top = -bot_margin - 246

		_telemetry_ribbon.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_telemetry_ribbon.offset_left = 12
		_telemetry_ribbon.offset_right = -12
		_telemetry_ribbon.offset_bottom = -bot_margin - 252
		_telemetry_ribbon.offset_top = -bot_margin - 286
	else:
		# Web / Mobile Landscape layout
		var cmd_w := 540.0
		var cmd_h := 126.0

		_aim_helper_pad.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_aim_helper_pad.offset_right = -14
		_aim_helper_pad.offset_left = -14 - 300.0
		_aim_helper_pad.offset_bottom = -bot_margin
		_aim_helper_pad.offset_top = -bot_margin - 120.0

		_telemetry_ribbon.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_telemetry_ribbon.offset_left = 14
		_telemetry_ribbon.offset_right = 14 + cmd_w
		_telemetry_ribbon.offset_bottom = -bot_margin - cmd_h - 6
		_telemetry_ribbon.offset_top = -bot_margin - cmd_h - 38


# ============================================================================
# Static Target Mode Preview Calculation
# ============================================================================

static func compute_target_preview(
	skill: Dictionary,
	target_id: String,
	row_name: String,
	combatants: Array
) -> Dictionary:
	var mode := String(skill.get("target_mode", "single_enemy"))
	var primary: Array[String] = []
	var secondary: Array[String] = []
	var living_enemies: Array = []
	var living_players: Array = []
	var downed_players: Array = []

	for c in combatants:
		var is_alive := bool(c.get("alive", true)) and int(c.get("hp", 1)) > 0
		if String(c.get("faction", "")) == "enemy":
			if is_alive:
				living_enemies.append(c)
		else:
			if is_alive:
				living_players.append(c)
			else:
				downed_players.append(c)

	match mode:
		"single_enemy":
			if target_id != "":
				primary.append(target_id)
			elif not living_enemies.is_empty():
				primary.append(String(living_enemies[0]["id"]))
		"splash":
			var prim_id := target_id
			if prim_id.is_empty() and not living_enemies.is_empty():
				prim_id = String(living_enemies[0]["id"])
			if prim_id != "":
				primary.append(prim_id)
				secondary = _get_same_row_splash_neighbors(prim_id, living_enemies)
		"row":
			for e in living_enemies:
				if String(e.get("row", "front")) == row_name:
					primary.append(String(e["id"]))
		"all_enemies":
			for e in living_enemies:
				primary.append(String(e["id"]))
		"ricochet":
			for e in living_enemies:
				primary.append(String(e["id"]))
		"single_ally":
			if target_id != "":
				primary.append(target_id)
			elif not living_players.is_empty():
				primary.append(String(living_players[0]["id"]))
		"single_downed_ally":
			if target_id != "":
				primary.append(target_id)
			elif not downed_players.is_empty():
				primary.append(String(downed_players[0]["id"]))
		"self_only":
			if target_id != "":
				primary.append(target_id)

	var bounce_odds := int(round(100.0 / maxf(1.0, float(living_enemies.size())))) if mode == "ricochet" else 0

	return {
		"mode": mode,
		"primary": primary,
		"secondary": secondary,
		"row": row_name,
		"bounce_odds": bounce_odds,
	}


static func _get_same_row_splash_neighbors(prim_id: String, enemies: Array) -> Array[String]:
	var neighbors: Array[String] = []
	var target_row := "front"
	for e in enemies:
		if String(e["id"]) == prim_id:
			target_row = String(e.get("row", "front"))
			break

	var row_enemies: Array = []
	for e in enemies:
		if String(e.get("row", "front")) == target_row:
			row_enemies.append(e)

	row_enemies.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := float(a.get("row_slot", a.get("slot_index", 0)))
		var sb := float(b.get("row_slot", b.get("slot_index", 0)))
		return sa < sb
	)

	var idx := -1
	for i in range(row_enemies.size()):
		if String(row_enemies[i]["id"]) == prim_id:
			idx = i
			break

	if idx != -1:
		if idx > 0:
			neighbors.append(String(row_enemies[idx - 1]["id"]))
		if idx < row_enemies.size() - 1:
			neighbors.append(String(row_enemies[idx + 1]["id"]))

	return neighbors

