class_name PrototypeStarMapCanvas
extends Control
## THROWAWAY PROTOTYPE — Ticket #20 (Map #16)
## Interactive touch-friendly 2D Fog-of-War Star Map canvas:
## - Smooth pan/pinch-to-zoom/mouse-wheel zoom
## - Scanner Band ring (1.2-3.6 SU) + Long-Jump ring (1.8/2.4 SU, hidden Jury-Rigged)
## - 3-tier Fog of War + faint Uncharted Boss directional ping
## - Multi-hop route preview (constellation lanes + curved cross-void Long-Jump arcs)
## - >= 48dp touch hit targets, Hard-Lock padlocks, Soft-Hazard amber warnings, PONR alerts
## - Optional Variant B diegetic radial halo around the selected POI

signal poi_tapped(node_id: String)
signal poi_double_tapped(node_id: String)
signal background_tapped

const NEBULA_SHADER: Shader = preload("res://shaders/prototype_star_map_nebula.gdshader")
const PIXELS_PER_SU: float = 155.0
const MIN_ZOOM: float = 0.58
const MAX_ZOOM: float = 2.05
const TAP_DRAG_THRESHOLD_PX: float = 12.0
const NODE_TOUCH_HIT_RADIUS_PX: float = 30.0 # 60dp diameter >= 48dp floor

var model: PrototypeStarMapModel
var show_diegetic_halo: bool = false
var popover_tether_target: Vector2 = Vector2.ZERO
var popover_tether_active: bool = false
var safe_focus_margin_right: float = 0.0
var safe_focus_margin_left: float = 0.0
var safe_focus_margin_bottom: float = 0.0
var safe_focus_margin_top: float = 0.0

var cam_world_center: Vector2 = Vector2.ZERO
var target_world_center: Vector2 = Vector2.ZERO
var cam_zoom: float = 0.88
var target_zoom: float = 0.88

var _time: float = 0.0
var _hovered_id: String = ""
var _starfield: Array[Dictionary] = []
var _scanner_grad_tex: GradientTexture2D = null
var _nebula_rect: ColorRect
var _nebula_mat: ShaderMaterial

# Pointer & multi-touch state
var _dragging_mouse: bool = false
var _mouse_down_pos: Vector2 = Vector2.ZERO
var _mouse_moved: bool = false
var _touches: Dictionary = {} # touch_idx -> Vector2
var _touch_down_pos: Vector2 = Vector2.ZERO
var _touch_moved: bool = false
var _last_pinch_dist: float = 0.0


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_generate_starfield()
	_nebula_rect = ColorRect.new()
	_nebula_rect.name = "NebulaBackdrop"
	_nebula_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nebula_rect.show_behind_parent = true
	_nebula_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_nebula_mat = ShaderMaterial.new()
	_nebula_mat.shader = NEBULA_SHADER
	_nebula_rect.material = _nebula_mat
	add_child(_nebula_rect)


func bind_model(m: PrototypeStarMapModel) -> void:
	if model != null and model.state_changed.is_connected(queue_redraw):
		model.state_changed.disconnect(queue_redraw)
	model = m
	model.state_changed.connect(queue_redraw)
	focus_node(model.current_node_id, true)
	queue_redraw()


func _generate_starfield() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42088
	for i in range(130):
		_starfield.append({
			"world": Vector2(rng.randf_range(-6.0, 6.5), rng.randf_range(-4.0, 4.0)),
			"size": rng.randf_range(0.9, 2.2),
			"alpha": rng.randf_range(0.14, 0.48),
			"phase": rng.randf_range(0.0, TAU),
		})


func _process(delta: float) -> void:
	_time += delta
	var reduced := AccessibilitySettings.reduced_motion
	var lerp_rate := 1.0 if reduced else clampf(delta * 9.5, 0.0, 1.0)
	cam_world_center = cam_world_center.lerp(target_world_center, lerp_rate)
	cam_zoom = lerpf(cam_zoom, target_zoom, lerp_rate)
	if _nebula_mat != null:
		_nebula_mat.set_shader_parameter("cam_offset", cam_world_center)
		_nebula_mat.set_shader_parameter("cam_zoom", cam_zoom)
		_nebula_mat.set_shader_parameter("motion_scale", 0.0 if reduced else 1.0)
	queue_redraw()


func focus_node(node_id: String, instant: bool = false) -> void:
	if model == null or not model.nodes.has(node_id):
		return
	var pos: Vector2 = model.nodes[node_id]["pos"]
	# Shift camera target so the node lands in the unoccluded visual center
	var offset_px := Vector2(
		(safe_focus_margin_right - safe_focus_margin_left) * 0.5,
		(safe_focus_margin_bottom - safe_focus_margin_top) * 0.5
	)
	var world_shift := offset_px / (PIXELS_PER_SU * target_zoom)
	target_world_center = pos + world_shift
	if instant:
		cam_world_center = target_world_center


func zoom_by(factor: float) -> void:
	target_zoom = clampf(target_zoom * factor, MIN_ZOOM, MAX_ZOOM)


func recenter_on_ship() -> void:
	if model != null:
		focus_node(model.current_node_id, false)


func world_to_screen(w: Vector2) -> Vector2:
	return size * 0.5 + (w - cam_world_center) * (PIXELS_PER_SU * cam_zoom)


func screen_to_world(s: Vector2) -> Vector2:
	return cam_world_center + (s - size * 0.5) / (PIXELS_PER_SU * cam_zoom)


func _gui_input(event: InputEvent) -> void:
	if model == null:
		return

	# Trackpad / macOS pinch gesture
	if event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		_zoom_around(mg.position, mg.factor)
		accept_event()
		return

	# Multi-touch pan & pinch
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1:
				_touch_down_pos = st.position
				_touch_moved = false
			elif _touches.size() == 2:
				_touch_moved = true
				_last_pinch_dist = _two_finger_dist()
		else:
			var was_single_tap := (_touches.size() == 1 and not _touch_moved)
			_touches.erase(st.index)
			if was_single_tap:
				_handle_tap(st.position)
			if _touches.size() < 2:
				_last_pinch_dist = 0.0
		accept_event()
		return

	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() == 1:
			if sd.position.distance_to(_touch_down_pos) > TAP_DRAG_THRESHOLD_PX:
				_touch_moved = true
			if _touch_moved:
				var delta_w := sd.relative / (PIXELS_PER_SU * cam_zoom)
				target_world_center -= delta_w
				cam_world_center = target_world_center
		elif _touches.size() >= 2:
			_touch_moved = true
			var d := _two_finger_dist()
			if _last_pinch_dist > 10.0 and d > 10.0:
				var mid := _two_finger_mid()
				_zoom_around(mid, d / _last_pinch_dist)
			_last_pinch_dist = d
		accept_event()
		return

	# Desktop mouse pan, wheel zoom & click
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_around(mb.position, 1.14)
			accept_event()
			return
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_around(mb.position, 0.88)
			accept_event()
			return
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging_mouse = true
				_mouse_down_pos = mb.position
				_mouse_moved = false
			else:
				var was_click := _dragging_mouse and not _mouse_moved
				_dragging_mouse = false
				if was_click:
					_handle_tap(mb.position)
			accept_event()
			return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging_mouse:
			if mm.position.distance_to(_mouse_down_pos) > TAP_DRAG_THRESHOLD_PX:
				_mouse_moved = true
			if _mouse_moved:
				var delta_w := mm.relative / (PIXELS_PER_SU * cam_zoom)
				target_world_center -= delta_w
				cam_world_center = target_world_center
		else:
			_hovered_id = _pick_node_at(mm.position)


func _two_finger_dist() -> float:
	var pts := _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)


func _two_finger_mid() -> Vector2:
	var pts := _touches.values()
	return ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5


func _zoom_around(screen_pt: Vector2, factor: float) -> void:
	var before := screen_to_world(screen_pt)
	target_zoom = clampf(target_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	cam_zoom = target_zoom
	var after := screen_to_world(screen_pt)
	target_world_center += (before - after)
	cam_world_center = target_world_center


func _pick_node_at(screen_pt: Vector2) -> String:
	var best_id := ""
	var best_d := NODE_TOUCH_HIT_RADIUS_PX
	for nid in model.node_order:
		var n: Dictionary = model.nodes[nid]
		if int(n["visibility"]) == PrototypeStarMapModel.Visibility.UNCHARTED:
			continue
		var sp := world_to_screen(n["pos"])
		var d := sp.distance_to(screen_pt)
		if d < best_d:
			best_d = d
			best_id = nid
	return best_id


func _handle_tap(screen_pt: Vector2) -> void:
	var nid := _pick_node_at(screen_pt)
	if nid.is_empty():
		background_tapped.emit()
		return
	if nid == model.selected_node_id and nid != model.current_node_id:
		poi_double_tapped.emit(nid)
	else:
		poi_tapped.emit(nid)


func _draw() -> void:
	if model == null:
		return

	var pal := AccessibilitySettings.get_current_palette()
	var col_bg := Color(0.045, 0.042, 0.062, 1.0)
	var col_primary: Color = pal["primary"]
	var col_secondary: Color = pal["secondary"]
	var col_danger: Color = pal["danger"]
	var col_buff: Color = pal["buff"]
	var col_text: Color = pal["text_primary"]
	var col_muted: Color = pal["text_secondary"]
	var font_mono := AccessibilitySettings.get_role_font("MonoTelemetry")
	var font_body := AccessibilitySettings.get_role_font("BodySans")
	var font_slab := AccessibilitySettings.get_role_font("HeaderSlab")
	if font_mono == null:
		font_mono = ThemeDB.fallback_font
	if font_body == null:
		font_body = ThemeDB.fallback_font
	if font_slab == null:
		font_slab = ThemeDB.fallback_font

	# 1. Subtle chart grid & parallax stars over the neon pink/violet nebula shader backdrop
	_draw_grid_and_stars(col_primary, col_muted)

	# 2. Fog-of-war uncharted nebula vignette + Boss directional radar ping
	_draw_boss_ping(col_danger, font_mono)

	# 3. Scanner Radius (soft atmospheric fog-clearing tint, no dashed line)
	#    & Long-Jump Ring (the sole crisp tactical movement ring when unlocked)
	var cur_pos: Vector2 = model.nodes[model.current_node_id]["pos"]
	var cur_screen := world_to_screen(cur_pos)
	var scan_su := model.get_effective_scanner_su()
	var scan_px := scan_su * PIXELS_PER_SU * cam_zoom
	_draw_scanner_fog_field(cur_screen, scan_px, col_primary)

	var lj_su := model.get_effective_long_jump_su()
	if lj_su > 0.0:
		var lj_px := lj_su * PIXELS_PER_SU * cam_zoom
		var lj_active := model.allow_long_jump_routing
		var lj_col := Color(col_secondary.r, col_secondary.g, col_secondary.b, 0.78 if lj_active else 0.24)
		_draw_dashed_circle(cur_screen, lj_px, lj_col, 2.0, 40, 0.45)
		var lj_lbl := "LONG-JUMP · %.1f SU" % lj_su
		var lbl_pos := cur_screen + Vector2(-62, lj_px + 16)
		if lbl_pos.y > size.y - 72.0:
			lbl_pos = cur_screen + Vector2(lj_px * 0.72 + 8, lj_px * 0.65)
		draw_string(font_mono, lbl_pos, lj_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, lj_col)

	# 4. Constellation jump lanes
	for e in model.edges:
		var a_id: String = e[0]
		var b_id: String = e[1]
		var va := int(model.nodes[a_id]["visibility"])
		var vb := int(model.nodes[b_id]["visibility"])
		if va == PrototypeStarMapModel.Visibility.UNCHARTED or vb == PrototypeStarMapModel.Visibility.UNCHARTED:
			continue
		var pa := world_to_screen(model.nodes[a_id]["pos"])
		var pb := world_to_screen(model.nodes[b_id]["pos"])
		var touches_current := (a_id == model.current_node_id or b_id == model.current_node_id)
		var locked_edge := model.is_node_hard_locked(a_id) or model.is_node_hard_locked(b_id)
		var col := Color(0.65, 0.60, 0.50, 0.26)
		var w := 1.4
		if locked_edge:
			col = Color(col_muted.r, col_muted.g, col_muted.b, 0.20)
		elif touches_current:
			col = Color(col_primary.r, col_primary.g, col_primary.b, 0.55)
			w = 2.0
		draw_line(pa, pb, col, w, true)

	# 5. Multi-hop route preview overlay
	if not model.preview_route.is_empty() and bool(model.preview_route.get("reachable", false)):
		_draw_route_preview(model.preview_route, col_primary, col_secondary, col_danger, font_mono)

	# 6. POI nodes
	for nid in model.node_order:
		var n: Dictionary = model.nodes[nid]
		var vis := int(n["visibility"])
		if vis == PrototypeStarMapModel.Visibility.UNCHARTED:
			_draw_uncharted_ghost(n)
			continue
		_draw_poi_node(n, col_primary, col_secondary, col_danger, col_buff, col_text, col_muted, font_mono, font_body)

	# 7. Variant B diegetic radial halo around selected POI
	if show_diegetic_halo and not model.selected_node_id.is_empty() and model.selected_node_id != model.current_node_id:
		_draw_diegetic_halo(model.selected_node_id, col_primary, col_secondary, col_danger, col_text, font_mono)

	# 8. Variant D popover tether line connecting selected node to its anchored popover
	if popover_tether_active and not model.selected_node_id.is_empty() and model.nodes.has(model.selected_node_id):
		var sp := world_to_screen(model.nodes[model.selected_node_id]["pos"])
		var locked := model.is_node_hard_locked(model.selected_node_id)
		var t_col := col_danger if locked else col_primary
		var dir := (popover_tether_target - sp).normalized()
		var p_start := sp + dir * 24.0
		draw_line(p_start, popover_tether_target, Color(t_col.r, t_col.g, t_col.b, 0.78), 1.8, true)
		draw_circle(p_start, 3.0, t_col)
		draw_circle(popover_tether_target, 3.0, t_col)


func _draw_grid_and_stars(col_primary: Color, col_muted: Color) -> void:
	# Subtle 1.0 SU sector coordinate grid (crisp over pink/violet nebula)
	var tl := screen_to_world(Vector2.ZERO)
	var br := screen_to_world(size)
	var gx_start := int(floor(tl.x))
	var gx_end := int(ceil(br.x))
	var gy_start := int(floor(tl.y))
	var gy_end := int(ceil(br.y))
	var grid_col := Color(1.0, 0.88, 0.96, 0.085)
	for gx in range(gx_start, gx_end + 1):
		var sx := world_to_screen(Vector2(gx, 0.0)).x
		draw_line(Vector2(sx, 0), Vector2(sx, size.y), grid_col, 1.0)
	for gy in range(gy_start, gy_end + 1):
		var sy := world_to_screen(Vector2(0.0, gy)).y
		draw_line(Vector2(0, sy), Vector2(size.x, sy), grid_col, 1.0)

	# Parallax starfield (warm cream & neon pink/cyan sparkles)
	var reduced := AccessibilitySettings.reduced_motion
	for i in range(_starfield.size()):
		var s: Dictionary = _starfield[i]
		var sp := world_to_screen(s["world"])
		if sp.x < -10 or sp.x > size.x + 10 or sp.y < -10 or sp.y > size.y + 10:
			continue
		var twinkle := 1.0 if reduced else (0.70 + 0.30 * sin(_time * 1.4 + float(s["phase"])))
		var star_tint := Color(1.0, 0.94, 0.92) if (i % 4 != 0) else (Color(1.0, 0.62, 0.86) if (i % 8 == 0) else Color(0.55, 0.95, 1.0))
		draw_circle(sp, float(s["size"]), Color(star_tint.r, star_tint.g, star_tint.b, minf(0.88, float(s["alpha"]) * 1.45 * twinkle)))

	# Faint concentric astronomical compass crosshairs around origin
	var orig := world_to_screen(Vector2.ZERO)
	draw_arc(orig, 2.2 * PIXELS_PER_SU * cam_zoom, 0, TAU, 64, Color(col_primary.r, col_primary.g, col_primary.b, 0.05), 1.0)


func _draw_boss_ping(col_danger: Color, font_mono: Font) -> void:
	var boss: Dictionary = model.nodes["iron_baron_citadel"]
	if int(boss["visibility"]) != PrototypeStarMapModel.Visibility.UNCHARTED:
		return
	var b_screen := world_to_screen(boss["pos"])
	var pulse: float = 0.55 if AccessibilitySettings.reduced_motion else (0.4 + 0.45 * absf(sin(_time * 1.8)))
	# Faint hazy radar ring in the fog
	var r1 := 24.0 + (0.0 if AccessibilitySettings.reduced_motion else fmod(_time * 18.0, 26.0))
	draw_arc(b_screen, r1, 0, TAU, 36, Color(col_danger.r, col_danger.g, col_danger.b, 0.35 * pulse), 1.8)
	draw_circle(b_screen, 5.0, Color(col_danger.r, col_danger.g, col_danger.b, 0.45))
	draw_string(font_mono, b_screen + Vector2(-46, 22), "BOSS SIGNAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(col_danger.r, col_danger.g, col_danger.b, 0.72))


func _draw_uncharted_ghost(n: Dictionary) -> void:
	if bool(n["is_boss"]):
		return
	# Very subtle fog smudge so player feels uncharted frontier expanse
	var sp := world_to_screen(n["pos"])
	draw_circle(sp, 4.0 * cam_zoom, Color(0.45, 0.42, 0.52, 0.09))


func _draw_route_preview(route: Dictionary, col_primary: Color, col_secondary: Color, col_danger: Color, font_mono: Font) -> void:
	var hops: Array = route["hops"]
	var is_ponr := bool(route.get("point_of_no_return", false))
	var can_afford := bool(route.get("can_afford", true))

	for i in range(hops.size()):
		var h: Dictionary = hops[i]
		var pa := world_to_screen(model.nodes[h["from"]]["pos"])
		var pb := world_to_screen(model.nodes[h["to"]]["pos"])
		var is_lj := bool(h["is_long_jump"])
		var is_haz := bool(h["hazard_uncountered"])
		var line_col := col_secondary if is_lj else col_primary
		if not can_afford or is_ponr:
			line_col = col_danger
		elif is_haz:
			line_col = col_secondary

		var mid := (pa + pb) * 0.5
		if is_lj:
			# Curved cross-void arc for Long-Jump so it's unmistakable from constellation lanes
			var dir := (pb - pa).normalized()
			var perp := Vector2(-dir.y, dir.x)
			var ctrl := mid + perp * 38.0 * cam_zoom
			var pts := PackedVector2Array()
			for s in range(21):
				var t := float(s) / 20.0
				var q := pa.lerp(ctrl, t).lerp(ctrl.lerp(pb, t), t)
				pts.append(q)
			draw_polyline(pts, Color(line_col.r, line_col.g, line_col.b, 0.28), 8.0, true)
			draw_polyline(pts, line_col, 3.0, true)
			mid = pa.lerp(ctrl, 0.5).lerp(ctrl.lerp(pb, 0.5), 0.5)
		else:
			draw_line(pa, pb, Color(line_col.r, line_col.g, line_col.b, 0.25), 9.0, true)
			draw_line(pa, pb, line_col, 3.2, true)

		# Hop cost pill badge (full consistent terms, dynamically sized, offset slightly off line)
		var j_num := int(h["jumps"])
		var c_num := int(h["cycles"])
		var badge := "%d %s · %d %s" % [
			j_num, "Jump" if j_num == 1 else "Jumps",
			c_num, "Cycle" if c_num == 1 else "Cycles",
		]
		if is_haz:
			badge += " ⚠"
		var txt_sz := font_mono.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
		var pill_w := txt_sz.x + 12.0
		var pill_center := mid + Vector2(0.0, 14.0 if is_lj else 0.0)
		var pill_rect := Rect2(pill_center - Vector2(pill_w * 0.5, 9), Vector2(pill_w, 18))
		draw_rect(pill_rect, Color(0.06, 0.06, 0.08, 0.94), true)
		draw_rect(pill_rect, line_col, false, 1.2)
		draw_string(font_mono, pill_rect.position + Vector2(6, 13), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, line_col)


func _draw_poi_node(
	n: Dictionary,
	col_primary: Color,
	col_secondary: Color,
	col_danger: Color,
	col_buff: Color,
	col_text: Color,
	col_muted: Color,
	font_mono: Font,
	font_body: Font
) -> void:
	var nid: String = n["id"]
	var sp := world_to_screen(n["pos"])
	var is_current := (nid == model.current_node_id)
	var is_selected := (nid == model.selected_node_id)
	var is_hovered := (nid == _hovered_id)
	var is_locked := model.is_node_hard_locked(nid)
	var is_haz := model.is_node_soft_hazard_active(nid)
	var has_soft_countered := (not String(n["soft_hazard"]).is_empty() and not is_haz)
	var is_surveyed := (int(n["visibility"]) == PrototypeStarMapModel.Visibility.SURVEYED)
	var cat: String = n["category"]

	var base_r := 15.0 * clampf(cam_zoom, 0.85, 1.25)
	if is_current or cat == "boss":
		base_r *= 1.18

	# Selection / hover outer ring
	if is_selected:
		var sel_col := col_danger if (is_locked or bool(model.preview_route.get("point_of_no_return", false))) else col_primary
		var pulse_r := base_r + 9.0 + (0.0 if AccessibilitySettings.reduced_motion else 2.5 * sin(_time * 4.5))
		draw_arc(sp, pulse_r, 0, TAU, 36, sel_col, 2.4)
	elif is_hovered:
		draw_arc(sp, base_r + 6.0, 0, TAU, 32, Color(col_text.r, col_text.g, col_text.b, 0.45), 1.4)

	# Node fill & rim color by semantic category
	var rim_col := col_primary
	var fill_col := Color(0.08, 0.08, 0.11, 0.96)
	var glyph := "•"
	match cat:
		"beacon":
			rim_col = col_buff
			glyph = "✦"
		"boss":
			rim_col = col_danger
			glyph = "☠"
		"waystation":
			rim_col = col_secondary
			glyph = "+"
		"sensor":
			rim_col = col_primary
			glyph = "◎"
		"derelict":
			rim_col = col_secondary
			glyph = "⚓"
		"vault":
			rim_col = col_primary
			glyph = "◈"
		"mining":
			rim_col = col_secondary
			glyph = "◆"
		"combat":
			rim_col = col_danger if int(n["danger"]) >= 3 else col_secondary
			glyph = "✕"
		"narrative":
			rim_col = col_text
			glyph = "?"
		"salvage":
			rim_col = Color(0.84, 0.68, 0.36, 1.0)
			glyph = "⬡"

	if is_locked:
		rim_col = Color(0.54, 0.50, 0.56, 0.90)
		fill_col = Color(0.11, 0.10, 0.13, 0.94)
		glyph = ""
	elif is_surveyed and not is_current:
		fill_col = Color(0.08, 0.12, 0.13, 0.90)

	# Distinct shape silhouettes per category
	if cat == "beacon":
		var pts := PackedVector2Array([
			sp + Vector2(0, -base_r * 1.15),
			sp + Vector2(base_r * 1.15, 0),
			sp + Vector2(0, base_r * 1.15),
			sp + Vector2(-base_r * 1.15, 0),
		])
		draw_colored_polygon(pts, fill_col)
		pts.append(pts[0])
		draw_polyline(pts, rim_col, 2.2, true)
	elif cat == "boss":
		var pts := PackedVector2Array()
		for k in range(8):
			var ang := k * TAU / 8.0 + PI / 8.0
			pts.append(sp + Vector2(cos(ang), sin(ang)) * base_r * 1.15)
		draw_colored_polygon(pts, Color(0.18, 0.05, 0.08, 0.96))
		pts.append(pts[0])
		draw_polyline(pts, rim_col, 2.6, true)
	else:
		draw_circle(sp, base_r, fill_col)
		draw_arc(sp, base_r, 0, TAU, 32, rim_col, 2.2)

	# Center glyph (or crisp vector padlock when Hard-Locked)
	if is_locked:
		draw_arc(sp + Vector2(0, -2.5), 4.0, PI, TAU, 12, col_danger, 1.8)
		draw_rect(Rect2(sp + Vector2(-5.5, -2.5), Vector2(11.0, 8.5)), col_danger, true)
		draw_circle(sp + Vector2(0, 1.5), 1.4, fill_col)
	else:
		draw_string(font_body, sp + Vector2(-6, 5), glyph, HORIZONTAL_ALIGNMENT_CENTER, 12, 13, rim_col)

	# Current node indicator: downward-facing oscillating chevron pointing at the node
	if is_current:
		var bob := 0.0 if AccessibilitySettings.reduced_motion else sin(_time * 2.2) * 3.5
		var tip_y := sp.y - base_r - 9.0 + bob
		var tag_col := col_danger if model.jury_rigged else col_primary
		# Crisp downward-facing chevron polygon
		var chevron := PackedVector2Array([
			Vector2(sp.x - 9.5, tip_y - 10.5),
			Vector2(sp.x, tip_y - 4.5),
			Vector2(sp.x + 9.5, tip_y - 10.5),
			Vector2(sp.x + 9.5, tip_y - 5.5),
			Vector2(sp.x, tip_y + 1.0),
			Vector2(sp.x - 9.5, tip_y - 5.5),
		])
		draw_colored_polygon(chevron, tag_col)
		if model.jury_rigged:
			var jr_sz := font_mono.get_string_size("Jury-Rigged", HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
			draw_string(font_mono, Vector2(sp.x - jr_sz.x * 0.5, tip_y - 15.0), "Jury-Rigged", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col_danger)

	# Capability / Hazard corner badge (dynamically sized, consistent terminology)
	if is_locked:
		var cap_short: String = PrototypeStarMapModel.CAPABILITIES[n["hard_lock"]]["short"]
		var sz := font_mono.get_string_size(cap_short, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
		var br := Rect2(sp + Vector2(base_r - 2, -base_r - 9), Vector2(sz.x + 10.0, 16))
		draw_rect(br, Color(0.18, 0.14, 0.16, 0.96), true)
		draw_rect(br, col_danger, false, 1.2)
		draw_string(font_mono, br.position + Vector2(5, 12), cap_short, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col_danger)
	elif is_haz:
		var haz_badge := "⚠ +1 Cycle"
		var sz := font_mono.get_string_size(haz_badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
		var hr := Rect2(sp + Vector2(base_r - 2, -base_r - 9), Vector2(sz.x + 10.0, 16))
		draw_rect(hr, Color(0.20, 0.14, 0.05, 0.96), true)
		draw_rect(hr, col_secondary, false, 1.2)
		draw_string(font_mono, hr.position + Vector2(5, 12), haz_badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col_secondary)
	elif has_soft_countered:
		var shd_badge := "✓ Shielded"
		var sz := font_mono.get_string_size(shd_badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
		var cr := Rect2(sp + Vector2(base_r - 2, -base_r - 9), Vector2(sz.x + 10.0, 16))
		draw_rect(cr, Color(0.06, 0.17, 0.12, 0.94), true)
		draw_rect(cr, col_buff, false, 1.1)
		draw_string(font_mono, cr.position + Vector2(5, 12), shd_badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col_buff)

	# Node label + Danger tier pips below node
	var label_col := col_muted if is_locked else (col_text if (is_selected or is_current) else Color(col_text.r, col_text.g, col_text.b, 0.84))
	var title_txt: String = n["name"]
	if is_surveyed and not is_current and not bool(n["safe_exit"]) and not bool(n["is_waystation"]):
		title_txt += " ✓"
	draw_string(font_body, sp + Vector2(-78, base_r + 15), title_txt, HORIZONTAL_ALIGNMENT_CENTER, 156, 11, label_col)

	var danger := int(n["danger"])
	if danger > 0 and not is_surveyed:
		var pips := ""
		for _p in range(danger):
			pips += "▪"
		draw_string(font_mono, sp + Vector2(-30, base_r + 27), "DANGER " + pips, HORIZONTAL_ALIGNMENT_CENTER, 60, 9, col_danger if danger >= 3 else col_secondary)


func _draw_diegetic_halo(node_id: String, col_primary: Color, col_secondary: Color, col_danger: Color, col_text: Color, font_mono: Font) -> void:
	var n: Dictionary = model.nodes[node_id]
	var sp := world_to_screen(n["pos"])
	var route := model.preview_route
	var chips: Array[Dictionary] = []

	if model.is_node_hard_locked(node_id):
		var cap_name: String = PrototypeStarMapModel.CAPABILITIES[n["hard_lock"]]["name"]
		chips.append({"text": "Locked: " + cap_name, "col": col_danger})
	elif bool(route.get("reachable", false)):
		var tj := int(route["total_jumps"])
		var tc := int(route["total_cycles"])
		chips.append({"text": "%d %s" % [tj, "Jump" if tj == 1 else "Jumps"], "col": col_primary if bool(route["can_afford"]) else col_danger})
		chips.append({"text": "%d %s" % [tc, "Cycle" if tc == 1 else "Cycles"], "col": col_text})
		if bool(route.get("uses_long_jump", false)):
			chips.append({"text": "Long-Jump", "col": col_secondary})
		var hazs: Array = route.get("hazards", [])
		if not hazs.is_empty():
			chips.append({"text": "⚠ " + String(hazs[0]), "col": col_secondary})
		if bool(route.get("point_of_no_return", false)):
			chips.append({"text": "⚠ No Safe Return", "col": col_danger})

	var total_w := 0.0
	var widths: Array[float] = []
	for c in chips:
		var w := font_mono.get_string_size(String(c["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 14.0
		widths.append(w)
		total_w += w + 4.0
	total_w = maxf(0.0, total_w - 4.0)
	var x := sp.x - total_w * 0.5
	var y := sp.y - 46.0
	for idx in range(chips.size()):
		var c: Dictionary = chips[idx]
		var txt: String = c["text"]
		var col: Color = c["col"]
		var w: float = widths[idx]
		var r := Rect2(Vector2(x, y), Vector2(w, 20.0))
		draw_rect(r, Color(0.06, 0.06, 0.09, 0.95), true)
		draw_rect(r, col, false, 1.3)
		draw_string(font_mono, r.position + Vector2(7, 14), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
		x += w + 4.0


func _ensure_scanner_grad_tex() -> GradientTexture2D:
	if _scanner_grad_tex != null:
		return _scanner_grad_tex
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.72, 0.93, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.10),
		Color(1.0, 1.0, 1.0, 0.06),
		Color(1.0, 1.0, 1.0, 0.16),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	_scanner_grad_tex = tex
	return _scanner_grad_tex


func _draw_scanner_fog_field(center: Vector2, radius: float, tint: Color) -> void:
	## Smooth GPU-interpolated radial fog-clearing field representing passive Scanner reach,
	## paired with a calm sweeping radar beam + subtle expanding circular ping pulse strictly
	## inside the scanner radius (static when Reduced Motion is enabled).
	var tex := _ensure_scanner_grad_tex()
	var r := radius * 1.04
	var rect := Rect2(center - Vector2(r, r), Vector2(r * 2.0, r * 2.0))
	draw_texture_rect(tex, rect, false, tint)

	if AccessibilitySettings.reduced_motion:
		return

	# 1. Subtle expanding circular radar ping ring from ship out to scanner perimeter
	var ping_t := fmod(_time * 0.32, 1.0)
	var ping_r := maxf(10.0, radius * ping_t)
	var ping_alpha := sin(ping_t * PI) * 0.24
	if ping_alpha > 0.01:
		draw_arc(center, ping_r, 0.0, TAU, 64, Color(tint.r, tint.g, tint.b, ping_alpha), 1.6, true)

	# 2. Clockwise sweeping radar arm + soft trailing phosphor wake wedge (~50 deg)
	var sweep_ang := fmod(_time * 1.05 - PI * 0.5, TAU)
	var wake_span := deg_to_rad(50.0)
	var slices := 12
	for i in range(slices):
		var f0 := float(i) / float(slices)
		var f1 := float(i + 1) / float(slices)
		var a0 := sweep_ang - wake_span * (1.0 - f0)
		var a1 := sweep_ang - wake_span * (1.0 - f1)
		var slice_alpha := pow(f1, 2.2) * 0.14
		var tri := PackedVector2Array([
			center,
			center + Vector2(cos(a0), sin(a0)) * radius,
			center + Vector2(cos(a1), sin(a1)) * radius,
		])
		draw_colored_polygon(tri, Color(tint.r, tint.g, tint.b, slice_alpha))

	# Crisp leading radar sweep line
	var tip := center + Vector2(cos(sweep_ang), sin(sweep_ang)) * radius
	draw_line(center, tip, Color(tint.r, tint.g, tint.b, 0.42), 1.5, true)


func _draw_dashed_circle(center: Vector2, radius: float, color: Color, width: float, segments: int, dash_ratio: float) -> void:
	var step := TAU / float(segments)
	for i in range(segments):
		var a0 := i * step
		var a1 := a0 + step * dash_ratio
		draw_arc(center, radius, a0, a1, 4, color, width, true)
