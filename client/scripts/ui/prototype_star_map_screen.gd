class_name PrototypeStarMapScreen
extends Control
## THROWAWAY PROTOTYPE — Ticket #20 (Map #16)
## Three structurally different Star Map & Path-Plotting UI variants, switchable via
## the floating bottom switcher bar (or --variant=A|B|C on the CLI), on a dedicated
## throwaway scene (res://scenes/prototype_star_map.tscn):
##   Variant A: Chart & Drawer (Full-bleed canvas + right-side POI Inspector + auto-pan)
##   Variant B: Thumb-Arc Deck (Mobile-first open sky + diegetic radial halo + bottom thumb strip)
##   Variant C: Tactical Radar Split (Persistent scrollable contact roster + live map pane)

const SIC := preload("res://scripts/ui/starlight_ink_components.gd")

const PHONE_SIM_SIZE := Vector2(844, 390)

var model: PrototypeStarMapModel
var switcher: PrototypeStarMapSwitcher
var current_variant: String = "A"
var phone_sim_mode: bool = false

var _backdrop: ColorRect
var _device_bezel: PanelContainer
var _stage: Control
var _canvas: PrototypeStarMapCanvas

# Dynamic variant references refreshed on model.state_changed
var _variant_root: Control
var _screenshot_path: String = ""
var _screenshot_frames_left: int = -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	model = PrototypeStarMapModel.new()
	model.state_changed.connect(_on_model_changed)

	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.03, 0.03, 0.04, 1.0)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)

	_device_bezel = PanelContainer.new()
	_device_bezel.clip_contents = true
	add_child(_device_bezel)

	_stage = Control.new()
	_stage.name = "StarMapStage"
	_stage.clip_contents = true
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_device_bezel.add_child(_stage)

	switcher = PrototypeStarMapSwitcher.new()
	add_child(switcher)
	switcher.variant_changed.connect(_set_variant)
	switcher.ship_cycle_requested.connect(func() -> void:
		model.cycle_ship_preset()
		if _canvas != null:
			_canvas.focus_node(model.current_node_id, false)
	)
	switcher.jury_rigged_toggled.connect(func() -> void:
		model.set_jury_rigged(not model.jury_rigged)
	)
	switcher.viewport_mode_toggled.connect(func() -> void:
		phone_sim_mode = not phone_sim_mode
		_apply_viewport_frame()
		_rebuild_variant()
	)
	switcher.reset_requested.connect(func() -> void:
		model.reset_run()
		if _canvas != null:
			_canvas.focus_node(model.current_node_id, false)
	)

	_parse_cli_args()
	_apply_viewport_frame()
	_rebuild_variant()
	_sync_switcher()


func _parse_cli_args() -> void:
	var args := OS.get_cmdline_user_args()
	var select_arg := ""
	for a in args:
		if a.begins_with("--variant="):
			var v := a.substr(10).to_upper()
			if v in ["A", "B", "C"]:
				current_variant = v
		elif a.begins_with("--ship="):
			model.set_ship_preset(int(a.substr(7)))
		elif a == "--jury":
			model.set_jury_rigged(true)
		elif a == "--compact" or a == "--phone":
			phone_sim_mode = true
		elif a.begins_with("--select="):
			select_arg = a.substr(9)
		elif a.begins_with("--screenshot="):
			_screenshot_path = a.substr(13)
			_screenshot_frames_left = 4
	if not select_arg.is_empty():
		model.select_node(select_arg)


func _process(_delta: float) -> void:
	if _screenshot_frames_left > 0:
		_screenshot_frames_left -= 1
		if _screenshot_frames_left == 0 and not _screenshot_path.is_empty():
			var img := get_viewport().get_texture().get_image()
			var err := img.save_png(_screenshot_path)
			print("PROTO_SCREENSHOT status=%d path=%s" % [err, _screenshot_path])
			get_tree().quit(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _device_bezel != null:
		_apply_viewport_frame()


func _apply_viewport_frame() -> void:
	AccessibilitySettings.set_compact_viewport(phone_sim_mode)
	if phone_sim_mode:
		var vp := get_viewport_rect().size
		var pos := (vp - PHONE_SIM_SIZE) * 0.5
		pos.y = maxf(16.0, pos.y - 18.0)
		_device_bezel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_device_bezel.position = pos
		_device_bezel.size = PHONE_SIM_SIZE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.05, 0.07, 1.0)
		sb.border_color = Color(0.55, 0.55, 0.62, 0.9)
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(18)
		_device_bezel.add_theme_stylebox_override("panel", sb)
	else:
		_device_bezel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_device_bezel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_sync_switcher()


func _set_variant(v: String) -> void:
	current_variant = v
	_rebuild_variant()
	_sync_switcher()


func _sync_switcher() -> void:
	if switcher != null and model != null:
		switcher.set_state(current_variant, String(model.get_ship()["name"]), model.jury_rigged, phone_sim_mode)


func _on_model_changed() -> void:
	_sync_switcher()
	_rebuild_variant_chrome_only()


func _rebuild_variant() -> void:
	for c in _stage.get_children():
		c.queue_free()

	_canvas = PrototypeStarMapCanvas.new()
	_canvas.name = "StarMapCanvas"
	_canvas.poi_tapped.connect(_on_poi_tapped)
	_canvas.poi_double_tapped.connect(_on_poi_double_tapped)
	_canvas.background_tapped.connect(func() -> void: model.select_node(""))

	_variant_root = Control.new()
	_variant_root.name = "VariantRoot_" + current_variant
	_variant_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(_variant_root)

	match current_variant:
		"A":
			_build_variant_a_skeleton()
		"B":
			_build_variant_b_skeleton()
		"C":
			_build_variant_c_skeleton()

	_canvas.bind_model(model)
	if not model.selected_node_id.is_empty():
		_canvas.focus_node(model.selected_node_id, true)
	else:
		_canvas.focus_node(model.current_node_id, true)
	_rebuild_variant_chrome_only()


func _on_poi_tapped(node_id: String) -> void:
	model.select_node(node_id)
	if _canvas != null:
		_canvas.focus_node(node_id, false)


func _on_poi_double_tapped(node_id: String) -> void:
	if node_id == model.selected_node_id and bool(model.preview_route.get("reachable", false)) and bool(model.preview_route.get("can_afford", false)):
		model.execute_next_hop()
		if _canvas != null:
			_canvas.focus_node(model.current_node_id, false)


# ==============================================================================
# VARIANT A: Chart & Drawer (Full-bleed canvas + slim top bar + right POI Drawer)
# ==============================================================================
var _a_top_holder: Control
var _a_drawer_holder: Control
var _a_bottom_left_holder: Control

func _build_variant_a_skeleton() -> void:
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.show_diegetic_halo = false
	_canvas.safe_focus_margin_top = 60.0
	_canvas.safe_focus_margin_bottom = 54.0
	_canvas.safe_focus_margin_right = 270.0 if phone_sim_mode else 340.0
	_variant_root.add_child(_canvas)

	_a_top_holder = MarginContainer.new()
	_a_top_holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_a_top_holder.offset_left = 10
	_a_top_holder.offset_right = -10
	_a_top_holder.offset_top = 8
	_a_top_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_variant_root.add_child(_a_top_holder)

	_a_drawer_holder = MarginContainer.new()
	var drawer_w := 272.0 if phone_sim_mode else 348.0
	_a_drawer_holder.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_a_drawer_holder.offset_left = -drawer_w - 10
	_a_drawer_holder.offset_right = -10
	_a_drawer_holder.offset_top = 74 if not phone_sim_mode else 64
	_a_drawer_holder.offset_bottom = -56 if not phone_sim_mode else -12
	_a_drawer_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_variant_root.add_child(_a_drawer_holder)

	_a_bottom_left_holder = VBoxContainer.new()
	_a_bottom_left_holder.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_a_bottom_left_holder.offset_left = 12
	_a_bottom_left_holder.offset_right = 460
	_a_bottom_left_holder.offset_top = -124 if not phone_sim_mode else -100
	_a_bottom_left_holder.offset_bottom = -54 if not phone_sim_mode else -10
	_a_bottom_left_holder.add_theme_constant_override("separation", 6)
	_a_bottom_left_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_variant_root.add_child(_a_bottom_left_holder)


func _refresh_variant_a() -> void:
	_clear_children(_a_top_holder)
	_clear_children(_a_drawer_holder)
	_clear_children(_a_bottom_left_holder)

	# 1. Slim Expedition Top Bar
	var top_panel := SIC.StarlightInkPanel.new()
	_a_top_holder.add_child(top_panel)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 10 if phone_sim_mode else 16)
	top_panel.add_child(tb)

	var ship := model.get_ship()
	var ship_lbl := _make_label(
		"%s%s" % [ship["name"], " [JURY-RIG]" if model.jury_rigged else ""],
		"HeaderSlab",
		_pal()["danger"] if model.jury_rigged else _pal()["primary"]
	)
	tb.add_child(ship_lbl)

	tb.add_child(_make_telemetry_chip("JUMPS", "%d/%d" % [model.jumps_remaining, model.jumps_max], _pal()["danger"] if model.jumps_remaining <= 2 else _pal()["primary"]))
	tb.add_child(_make_telemetry_chip("THREAT", "%d CYC" % model.threat_clock, _pal()["danger"] if model.threat_clock <= 2 else _pal()["secondary"]))
	tb.add_child(_make_telemetry_chip("CARGO", "%d/%d WU" % [model.cargo_used, model.cargo_max], _pal()["text_primary"]))
	if not phone_sim_mode:
		tb.add_child(_make_telemetry_chip("INTEL", str(model.intel_banked), _pal()["buff"]))
		tb.add_child(_make_telemetry_chip("SQUAD", "%d%% HP" % model.squad_hp_pct, _pal()["text_primary"]))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb.add_child(spacer)

	var rest_btn := _make_cta("REST (1C)", false, 40 if phone_sim_mode else 48)
	rest_btn.pressed.connect(func() -> void: model.field_rest())
	tb.add_child(rest_btn)

	var is_safe := model.is_node_safe_exit(model.current_node_id)
	var ext_btn := _make_cta("EXTRACT" if is_safe else "ABORT", is_safe, 40 if phone_sim_mode else 48)
	ext_btn.pressed.connect(func() -> void: model.extract_or_abort())
	tb.add_child(ext_btn)

	# 2. Bottom-left Zoom controls + Capabilities Strip + Event Ticker
	var tools_row := HBoxContainer.new()
	tools_row.add_theme_constant_override("separation", 6)
	_a_bottom_left_holder.add_child(tools_row)
	tools_row.add_child(_make_zoom_cluster())
	tools_row.add_child(_make_capabilities_strip())

	var log_lbl := _make_label(model.last_event_log, "MicroChrome", _pal()["text_secondary"])
	log_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_a_bottom_left_holder.add_child(log_lbl)

	# 3. Right-side POI Inspector Drawer (only shown when a POI is selected)
	if model.selected_node_id.is_empty():
		_canvas.safe_focus_margin_right = 0.0
		return

	_canvas.safe_focus_margin_right = 270.0 if phone_sim_mode else 340.0
	var drawer := SIC.StarlightInkPanel.new()
	_a_drawer_holder.add_child(drawer)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	drawer.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)

	var n: Dictionary = model.nodes[model.selected_node_id]
	var head := HBoxContainer.new()
	vb.add_child(head)
	var title := _make_label(String(n["name"]), "HeaderSlab", _pal()["text_primary"])
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(title)
	var close_b := _make_small_btn("✕")
	close_b.pressed.connect(func() -> void: model.select_node(""))
	head.add_child(close_b)

	var meta_txt := "%s · DANGER %d · %.1f SU away" % [
		String(n["category"]).to_upper(),
		int(n["danger"]),
		model.distance_su(model.current_node_id, model.selected_node_id),
	]
	vb.add_child(_make_label(meta_txt, "MonoTelemetry", _pal()["secondary"]))

	var desc := _make_wrapped_label(String(n["desc"]), "BodySans", _pal()["text_secondary"])
	vb.add_child(desc)

	_append_route_details_box(vb, n)


# ==============================================================================
# VARIANT B: Thumb-Arc Deck (Open sky + Diegetic Radial Halo + Bottom Thumb Bar)
# ==============================================================================
var _b_tl_holder: Control
var _b_tr_holder: Control
var _b_dock_holder: Control

func _build_variant_b_skeleton() -> void:
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.show_diegetic_halo = true
	_canvas.safe_focus_margin_top = 48.0
	_canvas.safe_focus_margin_bottom = 148.0 if not phone_sim_mode else 124.0
	_canvas.safe_focus_margin_right = 0.0
	_variant_root.add_child(_canvas)

	_b_tl_holder = HBoxContainer.new()
	_b_tl_holder.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_b_tl_holder.offset_left = 12
	_b_tl_holder.offset_top = 10
	_b_tl_holder.add_theme_constant_override("separation", 6)
	_variant_root.add_child(_b_tl_holder)

	_b_tr_holder = HBoxContainer.new()
	_b_tr_holder.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_b_tr_holder.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_b_tr_holder.offset_left = -460
	_b_tr_holder.offset_right = -12
	_b_tr_holder.offset_top = 10
	_b_tr_holder.alignment = BoxContainer.ALIGNMENT_END
	_b_tr_holder.add_theme_constant_override("separation", 6)
	_variant_root.add_child(_b_tr_holder)

	_b_dock_holder = MarginContainer.new()
	_b_dock_holder.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_b_dock_holder.offset_left = 12
	_b_dock_holder.offset_right = -12
	_b_dock_holder.offset_top = -146 if not phone_sim_mode else -118
	_b_dock_holder.offset_bottom = -52 if not phone_sim_mode else -10
	_variant_root.add_child(_b_dock_holder)


func _refresh_variant_b() -> void:
	_clear_children(_b_tl_holder)
	_clear_children(_b_tr_holder)
	_clear_children(_b_dock_holder)

	# Lightweight corner HUD chips (leaves ~75% of sky completely clear!)
	var ship := model.get_ship()
	_b_tl_holder.add_child(_make_floating_chip(
		"%s · %d/%d JMP · %d CYC%s" % [
			ship["name"], model.jumps_remaining, model.jumps_max, model.threat_clock,
			" · JURY-RIG" if model.jury_rigged else ""
		],
		_pal()["danger"] if (model.jury_rigged or model.jumps_remaining <= 2) else _pal()["primary"]
	))

	_b_tr_holder.add_child(_make_floating_chip(
		"%d/%d WU · %d INT" % [model.cargo_used, model.cargo_max, model.intel_banked],
		_pal()["text_primary"]
	))
	_b_tr_holder.add_child(_make_zoom_cluster())
	var is_safe := model.is_node_safe_exit(model.current_node_id)
	var ext_btn := _make_cta("EXTRACT" if is_safe else "ABORT", is_safe, 44)
	ext_btn.pressed.connect(func() -> void: model.extract_or_abort())
	_b_tr_holder.add_child(ext_btn)

	# Bottom Thumb-Arc Command Deck
	var deck := SIC.StarlightInkPanel.new()
	_b_dock_holder.add_child(deck)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	deck.add_child(hb)

	# LEFT THUMB ZONE: Target Stepper + Long-Jump Toggle + Rest
	var left_thumb := HBoxContainer.new()
	left_thumb.add_theme_constant_override("separation", 6)
	hb.add_child(left_thumb)

	var prev_poi := _make_cta("◀ POI", false, 48)
	prev_poi.pressed.connect(func() -> void: _step_visible_poi(-1))
	left_thumb.add_child(prev_poi)

	var next_poi := _make_cta("POI ▶", false, 48)
	next_poi.pressed.connect(func() -> void: _step_visible_poi(1))
	left_thumb.add_child(next_poi)

	if model.get_effective_long_jump_su() > 0.0:
		var lj_btn := _make_cta("LJ: ON" if model.allow_long_jump_routing else "LJ: OFF", model.allow_long_jump_routing, 48)
		lj_btn.pressed.connect(func() -> void: model.set_allow_long_jump_routing(not model.allow_long_jump_routing))
		left_thumb.add_child(lj_btn)

	var rest_btn := _make_cta("REST", false, 48)
	rest_btn.pressed.connect(func() -> void: model.field_rest())
	left_thumb.add_child(rest_btn)

	# CENTER TELEMETRY SUMMARY
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 2)
	hb.add_child(mid)

	if model.selected_node_id.is_empty() or model.selected_node_id == model.current_node_id:
		var cur: Dictionary = model.nodes[model.current_node_id]
		mid.add_child(_make_label("AT: %s (Band %d · %.1f SU)" % [cur["name"], model.get_effective_scanner_band(), model.get_effective_scanner_su()], "HeaderSlab", _pal()["primary"]))
		var sub := _make_label(model.last_event_log, "MicroChrome", _pal()["text_secondary"])
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mid.add_child(sub)
	else:
		var n: Dictionary = model.nodes[model.selected_node_id]
		var r := model.preview_route
		var headline := "%s  [%s]" % [n["name"], String(n["category"]).to_upper()]
		mid.add_child(_make_label(headline, "HeaderSlab", _pal()["text_primary"]))
		if bool(r.get("hard_locked", false)):
			mid.add_child(_make_label(String(r["reason"]), "MicroChrome", _pal()["danger"]))
		elif bool(r.get("reachable", false)):
			var hops: Array = r["hops"]
			var summary := "%d hop(s) · -%d Jumps · -%d Cycles · Threat→%dC" % [
				hops.size(), int(r["total_jumps"]), int(r["total_cycles"]), maxi(0, int(r["threat_after"]))
			]
			if bool(r.get("point_of_no_return", false)):
				summary = "⚠ POINT OF NO RETURN! " + summary
			elif not (r["hazards"] as Array).is_empty():
				summary += " · ⚠ " + ", ".join(r["hazards"])
			var col: Color = _pal()["danger"] if (bool(r.get("point_of_no_return", false)) or not bool(r["can_afford"])) else (_pal()["secondary"] if not (r["hazards"] as Array).is_empty() else _pal()["primary"])
			var s_lbl := _make_label(summary, "MonoTelemetry", col)
			s_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			mid.add_child(s_lbl)
		else:
			mid.add_child(_make_label(String(r.get("reason", "Unreachable")), "MicroChrome", _pal()["danger"]))

	# RIGHT THUMB ZONE: Oversized primary commit CTA
	var r := model.preview_route
	var can_jump := (not model.selected_node_id.is_empty() and bool(r.get("reachable", false)) and bool(r.get("can_afford", false)))
	var cta_txt := "ENGAGE JUMP"
	if can_jump and (r["hops"] as Array).size() > 1:
		cta_txt = "STEP 1/%d (-%dJ)" % [(r["hops"] as Array).size(), int(r["hops"][0]["jumps"])]
	elif can_jump:
		cta_txt = "ENGAGE (-%dJ)" % int(r["hops"][0]["jumps"])
	elif model.is_node_hard_locked(model.selected_node_id) if not model.selected_node_id.is_empty() else false:
		cta_txt = "HARD LOCKED"
	var commit := _make_cta(cta_txt, can_jump, 56)
	commit.disabled = not can_jump
	commit.custom_minimum_size.x = 156 if phone_sim_mode else 190
	commit.pressed.connect(func() -> void:
		if model.execute_next_hop() and _canvas != null:
			_canvas.focus_node(model.current_node_id, false)
	)
	hb.add_child(commit)


func _step_visible_poi(dir: int) -> void:
	var visible_ids: Array[String] = []
	for nid in model.node_order:
		if nid == model.current_node_id:
			continue
		if int(model.nodes[nid]["visibility"]) != PrototypeStarMapModel.Visibility.UNCHARTED:
			visible_ids.append(nid)
	if visible_ids.is_empty():
		return
	var cur_idx := visible_ids.find(model.selected_node_id)
	var next_idx := 0 if cur_idx < 0 else posmod(cur_idx + dir, visible_ids.size())
	_on_poi_tapped(visible_ids[next_idx])


# ==============================================================================
# VARIANT C: Tactical Radar Split (Left Sensor Contact Roster + Right Live Map)
# ==============================================================================
var _c_top_holder: Control
var _c_roster_holder: Control
var _c_map_overlay_holder: Control

func _build_variant_c_skeleton() -> void:
	var outer := VBoxContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.offset_left = 10
	outer.offset_right = -10
	outer.offset_top = 8
	outer.offset_bottom = -52 if not phone_sim_mode else -10
	outer.add_theme_constant_override("separation", 8)
	_variant_root.add_child(outer)

	_c_top_holder = Control.new()
	_c_top_holder.custom_minimum_size = Vector2(0, 52 if phone_sim_mode else 60)
	outer.add_child(_c_top_holder)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 10)
	outer.add_child(split)

	_c_roster_holder = MarginContainer.new()
	_c_roster_holder.custom_minimum_size = Vector2(276 if phone_sim_mode else 375, 0)
	_c_roster_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(_c_roster_holder)

	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.04, 0.06, 1.0)
	sb.border_color = Color(0.86, 0.84, 0.80, 0.22)
	sb.set_border_width_all(1)
	map_frame.add_theme_stylebox_override("panel", sb)
	split.add_child(map_frame)

	var map_inner := Control.new()
	map_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_inner.clip_contents = true
	map_frame.add_child(map_inner)

	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.show_diegetic_halo = false
	_canvas.safe_focus_margin_left = 0.0
	_canvas.safe_focus_margin_right = 0.0
	_canvas.safe_focus_margin_top = 0.0
	_canvas.safe_focus_margin_bottom = 0.0
	map_inner.add_child(_canvas)

	_c_map_overlay_holder = HBoxContainer.new()
	_c_map_overlay_holder.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_c_map_overlay_holder.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_c_map_overlay_holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_c_map_overlay_holder.offset_left = -168
	_c_map_overlay_holder.offset_right = -10
	_c_map_overlay_holder.offset_top = -58
	_c_map_overlay_holder.offset_bottom = -10
	_c_map_overlay_holder.alignment = BoxContainer.ALIGNMENT_END
	map_inner.add_child(_c_map_overlay_holder)


func _refresh_variant_c() -> void:
	_clear_children(_c_top_holder)
	_clear_children(_c_roster_holder)
	_clear_children(_c_map_overlay_holder)

	# Compact top telemetry strip
	var top_panel := SIC.StarlightInkPanel.new()
	top_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c_top_holder.add_child(top_panel)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 10)
	top_panel.add_child(tb)

	var ship := model.get_ship()
	tb.add_child(_make_label("RADAR · %s%s" % [ship["name"], " [JURY]" if model.jury_rigged else ""], "HeaderSlab", _pal()["danger"] if model.jury_rigged else _pal()["primary"]))
	tb.add_child(_make_telemetry_chip("JMP", "%d/%d" % [model.jumps_remaining, model.jumps_max], _pal()["danger"] if model.jumps_remaining <= 2 else _pal()["primary"]))
	tb.add_child(_make_telemetry_chip("THREAT", "%dC" % model.threat_clock, _pal()["secondary"]))
	tb.add_child(_make_telemetry_chip("CARGO", "%d/%d" % [model.cargo_used, model.cargo_max], _pal()["text_primary"]))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb.add_child(sp)
	var rest_b := _make_cta("REST", false, 40)
	rest_b.pressed.connect(func() -> void: model.field_rest())
	tb.add_child(rest_b)
	var is_safe := model.is_node_safe_exit(model.current_node_id)
	var ext_b := _make_cta("EXTRACT" if is_safe else "ABORT", is_safe, 40)
	ext_b.pressed.connect(func() -> void: model.extract_or_abort())
	tb.add_child(ext_b)

	# Left Persistent Contact Roster
	var roster_panel := SIC.StarlightInkPanel.new()
	_c_roster_holder.add_child(roster_panel)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	roster_panel.add_child(rv)

	rv.add_child(_make_label("SENSOR CONTACTS (Band %d · %.1f SU)" % [model.get_effective_scanner_band(), model.get_effective_scanner_su()], "MonoTelemetry", _pal()["primary"]))

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(scroll)

	var list_box := VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(list_box)

	var groups := model.get_classified_contacts()
	_add_contact_group(list_box, "IN RANGE (1-HOP LANES)", groups["direct"], _pal()["primary"])
	_add_contact_group(list_box, "CROSS-VOID LONG-JUMP (2J)", groups["long_jump"], _pal()["secondary"])
	_add_contact_group(list_box, "MULTI-HOP CHARTED", groups["multi_hop"], _pal()["text_primary"])
	_add_contact_group(list_box, "HARD-LOCKED / BLOCKED", groups["locked"], _pal()["danger"])

	# Pinned Roster Footer Commit Area
	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 4)
	rv.add_child(footer)

	var r := model.preview_route
	if not model.selected_node_id.is_empty() and bool(r.get("point_of_no_return", false)):
		var ponr := _make_label("⚠ " + String(r["ponr_reason"]), "MicroChrome", _pal()["danger"])
		ponr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		footer.add_child(ponr)
	elif not model.selected_node_id.is_empty() and bool(r.get("hard_locked", false)):
		var lock := _make_label(String(r["reason"]), "MicroChrome", _pal()["danger"])
		lock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		footer.add_child(lock)
	else:
		var ev := _make_label(model.last_event_log, "MicroChrome", _pal()["text_secondary"])
		ev.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		footer.add_child(ev)

	var can_jump := (not model.selected_node_id.is_empty() and bool(r.get("reachable", false)) and bool(r.get("can_afford", false)))
	var btn_lbl := "SELECT CONTACT"
	if can_jump:
		var target_name: String = model.nodes[r["hops"][0]["to"]]["name"]
		btn_lbl = "JUMP → %s (-%dJ · -%dC)" % [target_name, int(r["hops"][0]["jumps"]), int(r["hops"][0]["cycles"])]
	var commit := _make_cta(btn_lbl, can_jump, 48)
	commit.disabled = not can_jump
	commit.pressed.connect(func() -> void:
		if model.execute_next_hop() and _canvas != null:
			_canvas.focus_node(model.current_node_id, false)
	)
	footer.add_child(commit)

	# Map pane corner zoom cluster
	_c_map_overlay_holder.add_child(_make_zoom_cluster())


func _add_contact_group(parent: Control, heading: String, items: Array, accent: Color) -> void:
	if items.is_empty():
		return
	parent.add_child(_make_label(heading, "MicroChrome", accent))
	for item in items:
		var nid: String = item["id"]
		var n: Dictionary = item["node"]
		var route: Dictionary = item["route"]
		var selected := (nid == model.selected_node_id)
		var locked := bool(route.get("hard_locked", false))
		var haz := model.is_node_soft_hazard_active(nid)

		var badge := ""
		if locked:
			badge = "LOCK " + String(PrototypeStarMapModel.CAPABILITIES[n["hard_lock"]]["short"])
		elif bool(route.get("reachable", false)):
			badge = "%dJ·%dC" % [int(route["total_jumps"]), int(route["total_cycles"])]
			if bool(route.get("point_of_no_return", false)):
				badge += " ⚠PONR"
			elif haz:
				badge += " ⚠"
		else:
			badge = "BLOCKED"

		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 48)
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.text = "%s   [%s]" % [n["name"], badge]
		var font := AccessibilitySettings.get_role_font("BodySansSemiBold")
		if font != null:
			row_btn.add_theme_font_override("font", font)
		row_btn.add_theme_font_size_override("font_size", 14)

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(accent.r, accent.g, accent.b, 0.22) if selected else Color(0.10, 0.10, 0.13, 0.85)
		sb.border_color = accent if selected else Color(0.86, 0.84, 0.80, 0.16)
		sb.set_border_width_all(2 if selected else 1)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		row_btn.add_theme_stylebox_override("normal", sb)
		row_btn.add_theme_stylebox_override("hover", sb)
		row_btn.add_theme_stylebox_override("pressed", sb)
		var txt_col: Color = _pal()["danger"] if locked else (_pal()["primary"] if selected else _pal()["text_primary"])
		row_btn.add_theme_color_override("font_color", txt_col)
		row_btn.add_theme_color_override("font_hover_color", txt_col)
		row_btn.pressed.connect(func() -> void:
			if selected and bool(route.get("reachable", false)) and bool(route.get("can_afford", false)):
				model.execute_next_hop()
				if _canvas != null:
					_canvas.focus_node(model.current_node_id, false)
			else:
				_on_poi_tapped(nid)
		)
		parent.add_child(row_btn)


# ==============================================================================
# SHARED ROUTE DETAILS + HELPER BUILDERS
# ==============================================================================
func _rebuild_variant_chrome_only() -> void:
	if _variant_root == null:
		return
	match current_variant:
		"A":
			_refresh_variant_a()
		"B":
			_refresh_variant_b()
		"C":
			_refresh_variant_c()


func _append_route_details_box(vb: VBoxContainer, n: Dictionary) -> void:
	var nid: String = n["id"]
	if nid == model.current_node_id:
		vb.add_child(_make_label("CURRENT POSITION", "MonoTelemetry", _pal()["buff"]))
		return

	var r := model.preview_route
	# Capability / Hazard banners
	if not String(n["hard_lock"]).is_empty():
		var cap_name: String = PrototypeStarMapModel.CAPABILITIES[n["hard_lock"]]["name"]
		var unlocked := model.has_capability(n["hard_lock"])
		vb.add_child(_make_alert_box(
			("✓ CAPABILITY MET: %s" % cap_name) if unlocked else ("LOCKED — Missing %s" % cap_name),
			_pal()["buff"] if unlocked else _pal()["danger"]
		))
	if not String(n["soft_hazard"]).is_empty():
		var cap_name: String = PrototypeStarMapModel.CAPABILITIES[n["soft_hazard"]]["name"]
		var active := model.is_node_soft_hazard_active(nid)
		vb.add_child(_make_alert_box(
			("⚠ HAZARD: %s (+1 Cycle & Combat Situation; countered by %s)" % [n["hazard_situation"], cap_name]) if active else ("✓ HAZARD COUNTERED (%s)" % cap_name),
			_pal()["secondary"] if active else _pal()["buff"]
		))

	if not bool(r.get("reachable", false)):
		vb.add_child(_make_wrapped_label(String(r.get("reason", "Unreachable")), "MicroChrome", _pal()["danger"]))
		var dis := _make_cta("CANNOT PLOT JUMP", false, 48)
		dis.disabled = true
		vb.add_child(dis)
		return

	# Multi-hop ledger
	var hops: Array = r["hops"]
	vb.add_child(_make_wrapped_label("ROUTE PREVIEW (%d HOP%s)" % [hops.size(), "S" if hops.size() > 1 else ""], "MonoTelemetry", _pal()["primary"]))
	for i in range(hops.size()):
		var h: Dictionary = hops[i]
		var dest_name: String = model.nodes[h["to"]]["name"]
		var kind := "LONG-JUMP" if bool(h["is_long_jump"]) else "Lane"
		var haz_txt := " ⚠ %s" % String(h["hazard_situation"]) if bool(h["hazard_uncountered"]) else ""
		var line := "%d. %s → %s (-%dJ, -%dC)%s" % [i + 1, kind, dest_name, int(h["jumps"]), int(h["cycles"]), haz_txt]
		vb.add_child(_make_wrapped_label(line, "MicroChrome", _pal()["secondary"] if bool(h["is_long_jump"]) or bool(h["hazard_uncountered"]) else _pal()["text_primary"]))

	var totals := "TOTAL: -%d Jumps (%d left) · -%d Cycles (Threat → %dC)" % [
		int(r["total_jumps"]), int(r["jumps_after"]), int(r["total_cycles"]), maxi(0, int(r["threat_after"]))
	]
	vb.add_child(_make_wrapped_label(totals, "MonoTelemetry", _pal()["primary"] if bool(r["can_afford"]) else _pal()["danger"]))

	if bool(r.get("triggers_distress", false)):
		vb.add_child(_make_alert_box("⚠ THREAT CLOCK DISTRESS will trigger en route (Return or Hold Course).", _pal()["secondary"]))
	if bool(r.get("point_of_no_return", false)):
		vb.add_child(_make_alert_box("⚠ POINT OF NO RETURN: " + String(r["ponr_reason"]), _pal()["danger"]))

	var can_afford := bool(r["can_afford"])
	var cta_label := "PLOT JUMP (-%dJ)" % int(hops[0]["jumps"]) if hops.size() == 1 else "EXECUTE HOP 1/%d (-%dJ)" % [hops.size(), int(hops[0]["jumps"])]
	var plot_btn := _make_cta(cta_label, can_afford, 48)
	plot_btn.disabled = not can_afford
	plot_btn.pressed.connect(func() -> void:
		if model.execute_next_hop() and _canvas != null:
			_canvas.focus_node(model.current_node_id, false)
	)
	vb.add_child(plot_btn)


func _make_zoom_cluster() -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	var b_in := _make_small_btn("+")
	b_in.pressed.connect(func() -> void: _canvas.zoom_by(1.22))
	var b_out := _make_small_btn("−")
	b_out.pressed.connect(func() -> void: _canvas.zoom_by(0.82))
	var b_rec := _make_small_btn("◎")
	b_rec.pressed.connect(func() -> void: _canvas.recenter_on_ship())
	hb.add_child(b_in)
	hb.add_child(b_out)
	hb.add_child(b_rec)
	return hb


func _make_capabilities_strip() -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	for cap_id in PrototypeStarMapModel.CAPABILITIES.keys():
		var info: Dictionary = PrototypeStarMapModel.CAPABILITIES[cap_id]
		var owned := model.has_capability(cap_id)
		var txt := "%s %s" % ["✓" if owned else "·", info["short"]]
		hb.add_child(_make_floating_chip(txt, _pal()["buff"] if owned else Color(0.55, 0.52, 0.56, 0.7)))
	return hb


func _make_telemetry_chip(k: String, v: String, col: Color) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.add_child(_make_label(k, "MicroChrome", _pal()["text_secondary"]))
	vb.add_child(_make_label(v, "MonoTelemetry", col))
	return vb


func _make_floating_chip(txt: String, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.06, 0.08, 0.90)
	sb.border_color = Color(col.r, col.g, col.b, 0.65)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(_make_label(txt, "MonoTelemetry", col))
	return p


func _make_alert_box(txt: String, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col.r, col.g, col.b, 0.14)
	sb.border_color = col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	var lbl := _make_wrapped_label(txt, "MicroChrome", col)
	p.add_child(lbl)
	return p


func _make_cta(txt: String, active: bool, min_h: float = 48.0) -> Button:
	var b := SIC.StarlightInkButton.new()
	b.text = txt
	b.is_active = active
	b.custom_minimum_size = Vector2(maxf(48.0, min_h), maxf(48.0, min_h))
	return b


func _make_small_btn(txt: String) -> Button:
	var b := SIC.StarlightInkButton.new()
	b.text = txt
	b.custom_minimum_size = Vector2(48, 48)
	return b


func _make_label(txt: String, role: String, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	var f := AccessibilitySettings.get_role_font(role)
	if f != null:
		lbl.add_theme_font_override("font", f)
	lbl.add_theme_font_size_override("font_size", AccessibilitySettings.get_scaled_font_size(role, phone_sim_mode))
	lbl.add_theme_color_override("font_color", col)
	return lbl


func _make_wrapped_label(txt: String, role: String, col: Color) -> Label:
	var lbl := _make_label(txt, role, col)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size.x = 1.0
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return lbl


func _pal() -> Dictionary:
	return AccessibilitySettings.get_current_palette()


func _clear_children(n: Node) -> void:
	if n == null:
		return
	for c in n.get_children():
		c.queue_free()
