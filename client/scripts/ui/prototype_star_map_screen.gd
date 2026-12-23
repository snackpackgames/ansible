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
const WIDGETS := preload("res://scripts/ui/prototype_star_map_widgets.gd")

const PHONE_SIM_SIZE := Vector2(844, 390)

var model: PrototypeStarMapModel
var switcher: PrototypeStarMapSwitcher
var current_variant: String = "D"
var phone_sim_mode: bool = false
var crew_panel_expanded: bool = false

var _backdrop: ColorRect
var _device_bezel: PanelContainer
var _stage: Control
var _canvas: PrototypeStarMapCanvas

var _variant_root: Control
var _modal_layer: Control
var _confirm_modal_open: bool = false
var _crew_modal_open: bool = false
var _inventory_modal_open: bool = false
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

	_modal_layer = Control.new()
	_modal_layer.name = "JumpConfirmModalLayer"
	_modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_layer.visible = false
	_device_bezel.add_child(_modal_layer)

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
			if v in ["A", "B", "C", "D"]:
				current_variant = v
		elif a.begins_with("--ship="):
			model.set_ship_preset(int(a.substr(7)))
		elif a.begins_with("--used-fuel="):
			var spent := int(a.substr(12))
			model.jumps_remaining = maxi(0, model.jumps_max - spent)
		elif a == "--jury":
			model.set_jury_rigged(true)
		elif a == "--compact" or a == "--phone":
			phone_sim_mode = true
		elif a == "--crew":
			crew_panel_expanded = true
		elif a == "--inventory":
			_inventory_modal_open = true
		elif a.begins_with("--select="):
			select_arg = a.substr(9)
		elif a == "--confirm":
			_confirm_modal_open = true
		elif a.begins_with("--screenshot="):
			_screenshot_path = a.substr(13)
			_screenshot_frames_left = 4
	if not select_arg.is_empty():
		model.select_node(select_arg)
	if _confirm_modal_open:
		call_deferred("_open_jump_confirm_modal")
	elif _inventory_modal_open:
		call_deferred("_open_inventory_modal")
	elif crew_panel_expanded and phone_sim_mode and current_variant == "D":
		call_deferred("_open_mobile_crew_modal")


func _process(_delta: float) -> void:
	if current_variant == "D":
		_position_variant_d_popover()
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
		"D":
			_build_variant_d_skeleton()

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


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := event as InputEventKey
	if _confirm_modal_open:
		if k.keycode == KEY_ESCAPE:
			_close_jump_confirm_modal()
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
			_confirm_and_execute_jump()
			get_viewport().set_input_as_handled()
		return
	if _crew_modal_open:
		if k.keycode == KEY_ESCAPE:
			_close_mobile_crew_modal()
			get_viewport().set_input_as_handled()
		return
	if _inventory_modal_open:
		if k.keycode == KEY_ESCAPE:
			_close_inventory_modal()
			get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_ESCAPE and not model.selected_node_id.is_empty():
		model.select_node("")
		get_viewport().set_input_as_handled()


func _on_poi_double_tapped(node_id: String) -> void:
	if node_id == model.selected_node_id and bool(model.preview_route.get("reachable", false)) and bool(model.preview_route.get("can_afford", false)):
		_open_jump_confirm_modal()


func _can_rest_here() -> bool:
	if model.squad_hp_pct >= 100:
		return false
	var cur: Dictionary = model.nodes[model.current_node_id]
	return bool(cur["is_waystation"]) or not bool(cur["rested"])


func _fmt_cycles(n: int) -> String:
	return "%d %s" % [n, "Cycle" if n == 1 else "Cycles"]


func _fmt_jumps(n: int) -> String:
	return "%d %s" % [n, "Jump" if n == 1 else "Jumps"]


func _rest_label() -> String:
	var cur: Dictionary = model.nodes[model.current_node_id]
	var pct := "+75%" if bool(cur["is_waystation"]) else "+35%"
	return "REST %s · 1 Cycle" % pct


func _make_ship_art(w: float, h: float, full_bleed: bool = false) -> PrototypeShipArtwork:
	var art := PrototypeShipArtwork.new()
	art.custom_minimum_size = Vector2(w, h)
	art.ship_id = String(model.get_ship()["id"])
	art.jury_rigged = model.jury_rigged
	art.full_bleed = full_bleed
	if full_bleed:
		art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return art


func _get_mock_crew() -> Array[Dictionary]:
	# Scales Squad HP proportionally with model.squad_hp_pct so REST updates bars live!
	var s := float(model.squad_hp_pct) / 82.0
	return [
		{
			"name": "Y33-H4W",
			"role": "Gunslinger",
			"origin": "yeehaw",
			"hp": mini(110, int(round(92.0 * s))),
			"hp_max": 110,
			"track_lv": 4,
			"xp": 240,
			"xp_max": 300,
			"status": "",
			"guest": false,
		},
		{
			"name": "Signal Mystic",
			"role": "Shaman",
			"origin": "mystic",
			"hp": mini(95, int(round(68.0 * s))),
			"hp_max": 95,
			"track_lv": 3,
			"xp": 185,
			"xp_max": 250,
			"status": "Injured",
			"guest": false,
		},
		{
			"name": "Indemnitor",
			"role": "Vanguard",
			"origin": "indemnitor",
			"hp": mini(140, int(round(122.0 * s))),
			"hp_max": 140,
			"track_lv": 4,
			"xp": 110,
			"xp_max": 300,
			"status": "",
			"guest": false,
		},
		{
			"name": "Vex (Guest)",
			"role": "Bounty Hunter",
			"origin": "cyber",
			"hp": mini(100, int(round(95.0 * s))),
			"hp_max": 100,
			"track_lv": 5,
			"xp": 350,
			"xp_max": 350,
			"status": "Guest",
			"guest": true,
		},
	]


# ==============================================================================
# VARIANT A: Chart & Drawer (Full-bleed canvas + slim top bar + right POI Drawer)
# ==============================================================================
var _a_top_holder: Control
var _a_drawer_holder: Control
var _a_bottom_left_holder: Control

func _build_variant_a_skeleton() -> void:
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.show_diegetic_halo = false
	_canvas.safe_focus_margin_top = 74.0
	_canvas.safe_focus_margin_bottom = 54.0
	_canvas.safe_focus_margin_right = 250.0 if phone_sim_mode else 310.0
	_variant_root.add_child(_canvas)

	_a_top_holder = MarginContainer.new()
	_a_top_holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_a_top_holder.offset_left = 10
	_a_top_holder.offset_right = -10
	_a_top_holder.offset_top = 8
	_a_top_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_variant_root.add_child(_a_top_holder)

	_a_drawer_holder = MarginContainer.new()
	var drawer_w := 248.0 if phone_sim_mode else 308.0
	_a_drawer_holder.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_a_drawer_holder.offset_left = -drawer_w - 10
	_a_drawer_holder.offset_right = -10
	_a_drawer_holder.offset_top = 86 if not phone_sim_mode else 74
	_a_drawer_holder.offset_bottom = -56 if not phone_sim_mode else -12
	_a_drawer_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_variant_root.add_child(_a_drawer_holder)

	_a_bottom_left_holder = HBoxContainer.new()
	_a_bottom_left_holder.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_a_bottom_left_holder.offset_left = 12
	_a_bottom_left_holder.offset_right = 520
	_a_bottom_left_holder.offset_top = -104 if not phone_sim_mode else -60
	_a_bottom_left_holder.offset_bottom = -54 if not phone_sim_mode else -10
	_a_bottom_left_holder.add_theme_constant_override("separation", 8)
	_a_bottom_left_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_variant_root.add_child(_a_bottom_left_holder)


func _refresh_variant_a() -> void:
	_clear_children(_a_top_holder)
	_clear_children(_a_drawer_holder)
	_clear_children(_a_bottom_left_holder)

	# 1. Ship Diagnostics Top Bar (with Ship Artwork)
	var top_panel := SIC.StarlightInkPanel.new()
	_a_top_holder.add_child(top_panel)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 10 if phone_sim_mode else 14)
	tb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_panel.add_child(tb)

	tb.add_child(_make_ship_art(66 if phone_sim_mode else 82, 42 if phone_sim_mode else 50))

	var ship := model.get_ship()
	var ship_col := VBoxContainer.new()
	ship_col.add_theme_constant_override("separation", 2)
	tb.add_child(ship_col)
	ship_col.add_child(_make_label(String(ship["name"]), "HeaderSlab", _pal()["danger"] if model.jury_rigged else _pal()["primary"]))
	if model.jury_rigged:
		ship_col.add_child(_make_label("Jury-Rigged", "MicroChrome", _pal()["danger"]))
	else:
		ship_col.add_child(_make_label("Scanner Band %d · %.1f SU" % [model.get_effective_scanner_band(), model.get_effective_scanner_su()], "MicroChrome", _pal()["text_secondary"]))

	tb.add_child(_make_telemetry_chip("JUMPS", "%d/%d" % [model.jumps_remaining, model.jumps_max], _pal()["danger"] if model.jumps_remaining <= 2 else _pal()["primary"]))
	tb.add_child(_make_telemetry_chip("THREAT", _fmt_cycles(model.threat_clock), _pal()["danger"] if model.threat_clock <= 2 else _pal()["secondary"]))
	tb.add_child(_make_telemetry_chip("CARGO", "%d/%d WU" % [model.cargo_used, model.cargo_max], _pal()["text_primary"]))
	if not phone_sim_mode:
		tb.add_child(_make_telemetry_chip("INTEL", str(model.intel_banked), _pal()["buff"]))
		tb.add_child(_make_telemetry_chip("SQUAD HP", "%d%%" % model.squad_hp_pct, _pal()["text_primary"]))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb.add_child(spacer)

	if _can_rest_here():
		var rest_btn := _make_cta(_rest_label(), false, 44 if phone_sim_mode else 48)
		rest_btn.pressed.connect(func() -> void: model.field_rest())
		tb.add_child(rest_btn)

	var is_safe := model.is_node_safe_exit(model.current_node_id)
	var ext_btn := _make_cta("EXTRACT" if is_safe else "ABORT -50%", is_safe, 44 if phone_sim_mode else 48)
	ext_btn.pressed.connect(func() -> void: model.extract_or_abort())
	tb.add_child(ext_btn)

	# 2. Bottom-left Zoom controls + Capabilities Strip (no verbose event text!)
	_a_bottom_left_holder.add_child(_make_zoom_cluster())
	_a_bottom_left_holder.add_child(_make_capabilities_strip())

	# 3. Right-side POI Inspector Drawer (only shown when a POI is selected)
	if model.selected_node_id.is_empty():
		_canvas.safe_focus_margin_right = 0.0
		return

	_canvas.safe_focus_margin_right = 250.0 if phone_sim_mode else 310.0
	var drawer := SIC.StarlightInkPanel.new()
	_a_drawer_holder.add_child(drawer)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	drawer.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	scroll.add_child(vb)

	var n: Dictionary = model.nodes[model.selected_node_id]
	var head := HBoxContainer.new()
	vb.add_child(head)
	var title := _make_wrapped_label(String(n["name"]), "HeaderSlab", _pal()["text_primary"])
	head.add_child(title)
	var close_b := _make_small_btn("✕")
	close_b.pressed.connect(func() -> void: model.select_node(""))
	head.add_child(close_b)

	var danger_pips := ""
	for _i in range(int(n["danger"])):
		danger_pips += "▪"
	var meta_txt := "%s · %.1f SU%s" % [
		String(n["category"]).to_upper(),
		model.distance_su(model.current_node_id, model.selected_node_id),
		(" · " + danger_pips) if not danger_pips.is_empty() else "",
	]
	vb.add_child(_make_label(meta_txt, "MonoTelemetry", _pal()["secondary"]))

	_append_compact_route_box(vb, n)


# ==============================================================================
# VARIANT B: Thumb-Arc Deck (Open sky + Diegetic Radial Halo + Bottom Thumb Bar)
# ==============================================================================
var _b_tl_holder: Control
var _b_tr_holder: Control
var _b_dock_holder: Control

func _build_variant_b_skeleton() -> void:
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.show_diegetic_halo = true
	_canvas.safe_focus_margin_top = 66.0
	_canvas.safe_focus_margin_bottom = 132.0 if not phone_sim_mode else 108.0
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
	_b_tr_holder.offset_left = -480
	_b_tr_holder.offset_right = -12
	_b_tr_holder.offset_top = 10
	_b_tr_holder.alignment = BoxContainer.ALIGNMENT_END
	_b_tr_holder.add_theme_constant_override("separation", 6)
	_variant_root.add_child(_b_tr_holder)

	_b_dock_holder = MarginContainer.new()
	_b_dock_holder.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_b_dock_holder.offset_left = 12
	_b_dock_holder.offset_right = -12
	_b_dock_holder.offset_top = -128 if not phone_sim_mode else -102
	_b_dock_holder.offset_bottom = -52 if not phone_sim_mode else -10
	_variant_root.add_child(_b_dock_holder)


func _refresh_variant_b() -> void:
	_clear_children(_b_tl_holder)
	_clear_children(_b_tr_holder)
	_clear_children(_b_dock_holder)

	# Top-left: Ship Artwork + Compact Diagnostics Card
	var ship := model.get_ship()
	var diag_panel := PanelContainer.new()
	var d_sb := StyleBoxFlat.new()
	d_sb.bg_color = Color(0.055, 0.051, 0.070, 0.92)
	var border_c: Color = _pal()["danger"] if (model.jury_rigged or model.jumps_remaining <= 2) else _pal()["primary"]
	d_sb.border_color = Color(border_c.r, border_c.g, border_c.b, 0.72)
	d_sb.set_border_width_all(1)
	d_sb.set_corner_radius_all(4)
	d_sb.content_margin_left = 8
	d_sb.content_margin_right = 10
	d_sb.content_margin_top = 6
	d_sb.content_margin_bottom = 6
	diag_panel.add_theme_stylebox_override("panel", d_sb)
	_b_tl_holder.add_child(diag_panel)

	var diag_hb := HBoxContainer.new()
	diag_hb.add_theme_constant_override("separation", 10)
	diag_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	diag_panel.add_child(diag_hb)

	diag_hb.add_child(_make_ship_art(62 if phone_sim_mode else 76, 38 if phone_sim_mode else 46))

	var diag_vb := VBoxContainer.new()
	diag_vb.add_theme_constant_override("separation", 2)
	diag_hb.add_child(diag_vb)

	var top_line := "%s%s" % [ship["name"], " · Jury-Rigged" if model.jury_rigged else ""]
	diag_vb.add_child(_make_label(top_line, "HeaderSlab", _pal()["danger"] if model.jury_rigged else _pal()["primary"]))
	if phone_sim_mode:
		diag_vb.add_child(_make_label("%d/%d Jumps · %s" % [model.jumps_remaining, model.jumps_max, _fmt_cycles(model.threat_clock)], "MonoTelemetry", _pal()["text_primary"]))
		diag_vb.add_child(_make_label("%d/%d WU · %d%% HP" % [model.cargo_used, model.cargo_max, model.squad_hp_pct], "MicroChrome", _pal()["text_secondary"]))
	else:
		var stat_line := "%d/%d Jumps · %s · %d/%d WU · %d%% HP" % [
			model.jumps_remaining, model.jumps_max, _fmt_cycles(model.threat_clock),
			model.cargo_used, model.cargo_max, model.squad_hp_pct
		]
		diag_vb.add_child(_make_label(stat_line, "MonoTelemetry", _pal()["text_primary"]))

	# Top-right: Zoom + contextual REST + EXTRACT / ABORT
	_b_tr_holder.add_child(_make_zoom_cluster())
	if _can_rest_here():
		var rest_btn := _make_cta("REST · 1 Cycle", false, 48)
		rest_btn.pressed.connect(func() -> void: model.field_rest())
		_b_tr_holder.add_child(rest_btn)
	var is_safe := model.is_node_safe_exit(model.current_node_id)
	var ext_btn := _make_cta("EXTRACT" if is_safe else "ABORT -50%", is_safe, 48)
	ext_btn.pressed.connect(func() -> void: model.extract_or_abort())
	_b_tr_holder.add_child(ext_btn)

	# Bottom Thumb-Arc Command Deck (lean & self-evident)
	var deck := SIC.StarlightInkPanel.new()
	_b_dock_holder.add_child(deck)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	deck.add_child(hb)

	# LEFT THUMB: POI stepper + contextual Long-Jump mode switch
	var prev_poi := _make_cta("◀", false, 48)
	prev_poi.pressed.connect(func() -> void: _step_visible_poi(-1))
	hb.add_child(prev_poi)

	var next_poi := _make_cta("▶", false, 48)
	next_poi.pressed.connect(func() -> void: _step_visible_poi(1))
	hb.add_child(next_poi)

	if model.get_effective_long_jump_su() > 0.0:
		var lj_btn := _make_cta("LONG-JUMP", model.allow_long_jump_routing, 48)
		lj_btn.pressed.connect(func() -> void: model.set_allow_long_jump_routing(not model.allow_long_jump_routing))
		hb.add_child(lj_btn)

	# CENTER: Clean target readout (no verbose prose!)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 2)
	hb.add_child(mid)

	var has_target := (not model.selected_node_id.is_empty() and model.selected_node_id != model.current_node_id)
	if not has_target:
		var cur: Dictionary = model.nodes[model.current_node_id]
		var tag := "Safe Exit" if model.is_node_safe_exit(model.current_node_id) else String(cur["category"]).capitalize()
		mid.add_child(_make_label(String(cur["name"]), "HeaderSlab", _pal()["primary"]))
		mid.add_child(_make_label("%s · Scanner Band %d (%.1f SU)" % [tag, model.get_effective_scanner_band(), model.get_effective_scanner_su()], "MonoTelemetry", _pal()["text_secondary"]))
	else:
		var n: Dictionary = model.nodes[model.selected_node_id]
		var r := model.preview_route
		mid.add_child(_make_label(String(n["name"]), "HeaderSlab", _pal()["text_primary"]))
		if bool(r.get("hard_locked", false)):
			var cap_name: String = PrototypeStarMapModel.CAPABILITIES[n["hard_lock"]]["name"]
			mid.add_child(_make_label("Locked · %s" % cap_name, "MonoTelemetry", _pal()["danger"]))
		elif bool(r.get("reachable", false)):
			var tags: Array[String] = [
				_fmt_jumps(int(r["total_jumps"])),
				_fmt_cycles(int(r["total_cycles"])),
			]
			if bool(r.get("uses_long_jump", false)):
				tags.append("Long-Jump")
			for h_sit in (r["hazards"] as Array):
				tags.append("⚠ " + String(h_sit))
			if bool(r.get("point_of_no_return", false)):
				tags.append("⚠ No Safe Return")
			var col: Color = _pal()["danger"] if (bool(r.get("point_of_no_return", false)) or not bool(r["can_afford"])) else (_pal()["secondary"] if not (r["hazards"] as Array).is_empty() else _pal()["primary"])
			mid.add_child(_make_label(" · ".join(tags), "MonoTelemetry", col))

	# RIGHT THUMB: Contextual Jump CTA (hidden if no target or Hard-Locked!)
	if has_target:
		var r := model.preview_route
		if bool(r.get("reachable", false)):
			var can_afford := bool(r["can_afford"])
			var hops: Array = r["hops"]
			var first_hop: Dictionary = hops[0]
			var fj := int(first_hop["jumps"])
			var cta_txt := ""
			if not can_afford:
				cta_txt = "NEED %s" % _fmt_jumps(int(r["total_jumps"])).to_upper()
			elif hops.size() > 1:
				cta_txt = "HOP 1/%d (%s)" % [hops.size(), _fmt_jumps(fj)]
			elif bool(first_hop["is_long_jump"]):
				cta_txt = "LONG-JUMP (%s)" % _fmt_jumps(fj)
			else:
				cta_txt = "JUMP (%s)" % _fmt_jumps(fj)
			var commit := _make_cta(cta_txt, can_afford, 52)
			commit.disabled = not can_afford
			commit.custom_minimum_size.x = 166 if phone_sim_mode else 206
			commit.pressed.connect(func() -> void: _open_jump_confirm_modal())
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
	_c_top_holder.custom_minimum_size = Vector2(0, 62 if phone_sim_mode else 72)
	outer.add_child(_c_top_holder)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 10)
	outer.add_child(split)

	_c_roster_holder = MarginContainer.new()
	_c_roster_holder.custom_minimum_size = Vector2(268 if phone_sim_mode else 356, 0)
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

	# Ship Artwork + Diagnostics Top Strip
	var top_panel := SIC.StarlightInkPanel.new()
	top_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c_top_holder.add_child(top_panel)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 10 if phone_sim_mode else 14)
	tb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_panel.add_child(tb)

	tb.add_child(_make_ship_art(62 if phone_sim_mode else 78, 38 if phone_sim_mode else 46))

	var ship := model.get_ship()
	var ship_col := VBoxContainer.new()
	ship_col.add_theme_constant_override("separation", 1)
	tb.add_child(ship_col)
	ship_col.add_child(_make_label(String(ship["name"]), "HeaderSlab", _pal()["danger"] if model.jury_rigged else _pal()["primary"]))
	ship_col.add_child(_make_label("Jury-Rigged" if model.jury_rigged else ("Scanner Band %d · %.1f SU" % [model.get_effective_scanner_band(), model.get_effective_scanner_su()]), "MicroChrome", _pal()["danger"] if model.jury_rigged else _pal()["text_secondary"]))

	tb.add_child(_make_telemetry_chip("JUMPS", "%d/%d" % [model.jumps_remaining, model.jumps_max], _pal()["danger"] if model.jumps_remaining <= 2 else _pal()["primary"]))
	tb.add_child(_make_telemetry_chip("THREAT", _fmt_cycles(model.threat_clock), _pal()["danger"] if model.threat_clock <= 2 else _pal()["secondary"]))
	tb.add_child(_make_telemetry_chip("CARGO", "%d/%d WU" % [model.cargo_used, model.cargo_max], _pal()["text_primary"]))
	if not phone_sim_mode:
		tb.add_child(_make_telemetry_chip("INTEL", str(model.intel_banked), _pal()["buff"]))
		tb.add_child(_make_telemetry_chip("SQUAD HP", "%d%%" % model.squad_hp_pct, _pal()["text_primary"]))

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb.add_child(sp)

	if _can_rest_here():
		var rest_b := _make_cta("REST · 1 Cycle", false, 44)
		rest_b.pressed.connect(func() -> void: model.field_rest())
		tb.add_child(rest_b)

	var is_safe := model.is_node_safe_exit(model.current_node_id)
	var ext_b := _make_cta("EXTRACT" if is_safe else "ABORT -50%", is_safe, 44)
	ext_b.pressed.connect(func() -> void: model.extract_or_abort())
	tb.add_child(ext_b)

	# Left Persistent Contact Roster
	var roster_panel := SIC.StarlightInkPanel.new()
	_c_roster_holder.add_child(roster_panel)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	roster_panel.add_child(rv)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(scroll)

	var list_box := VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 5)
	scroll.add_child(list_box)

	var groups := model.get_classified_contacts()
	_add_contact_group(list_box, "1-HOP LANES", groups["direct"], _pal()["primary"])
	_add_contact_group(list_box, "LONG-JUMP (2 JUMPS)", groups["long_jump"], _pal()["secondary"])
	_add_contact_group(list_box, "MULTI-HOP", groups["multi_hop"], _pal()["text_primary"])
	_add_contact_group(list_box, "LOCKED", groups["locked"], _pal()["danger"])

	# Contextual Roster Footer (only rendered when a selected target has status/action)
	var r := model.preview_route
	var has_target := (not model.selected_node_id.is_empty() and model.selected_node_id != model.current_node_id)
	if has_target:
		if bool(r.get("point_of_no_return", false)):
			rv.add_child(_make_alert_box("⚠ No Safe Return", _pal()["danger"]))
		elif bool(r.get("hard_locked", false)):
			var cap_name: String = PrototypeStarMapModel.CAPABILITIES[model.nodes[model.selected_node_id]["hard_lock"]]["name"]
			rv.add_child(_make_alert_box("Locked · %s" % cap_name, _pal()["danger"]))

		if bool(r.get("reachable", false)):
			var can_afford := bool(r["can_afford"])
			var first_hop: Dictionary = r["hops"][0]
			var target_name: String = model.nodes[first_hop["to"]]["name"]
			var fj := int(first_hop["jumps"])
			var btn_lbl := ("NEED %s" % _fmt_jumps(int(r["total_jumps"])).to_upper()) if not can_afford else ("JUMP → %s (%s)" % [target_name, _fmt_jumps(fj)])
			var commit := _make_cta(btn_lbl, can_afford, 48)
			commit.disabled = not can_afford
			commit.pressed.connect(func() -> void: _open_jump_confirm_modal())
			rv.add_child(commit)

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
			badge = "Locked · " + String(PrototypeStarMapModel.CAPABILITIES[n["hard_lock"]]["short"])
		elif bool(route.get("reachable", false)):
			badge = "%s · %s" % [_fmt_jumps(int(route["total_jumps"])), _fmt_cycles(int(route["total_cycles"]))]
			if bool(route.get("point_of_no_return", false)):
				badge += " ⚠"
			elif haz:
				badge += " ⚠"
		else:
			badge = "—"

		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 48)
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.text = "%s\n%s" % [n["name"], badge]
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
				_open_jump_confirm_modal()
			else:
				_on_poi_tapped(nid)
		)
		parent.add_child(row_btn)


# ==============================================================================
# VARIANT D: Hybrid Frontier (All Starlight Ink organic-edge panels, matched
#            Ship + Crew width, Revolver Cylinder AP + Track XP bars, JUMPS:
#            pips, Dedicated Threat Warning Wheel, Node-Anchored Popover, and
#            Mobile Modal Crew Scroll View)
# ==============================================================================
const D_WIDE_LEFT_W: float = 348.0
const D_PHONE_LEFT_W: float = 274.0

var _d_left_column: VBoxContainer
var _d_ship_slot: Control
var _d_threat_slot: Control
var _d_crew_slot: VBoxContainer
var _d_crew_cards_box: VBoxContainer
var _d_actions_slot: Control
var _d_bottom_left_slot: Control
var _d_popover_panel: PanelContainer

func _build_variant_d_skeleton() -> void:
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.show_diegetic_halo = false
	_canvas.popover_tether_active = false
	_canvas.safe_focus_margin_top = 92.0 if not phone_sim_mode else 96.0
	_canvas.safe_focus_margin_bottom = 54.0 if not phone_sim_mode else 16.0
	_canvas.safe_focus_margin_left = (D_WIDE_LEFT_W + 20.0) if (not phone_sim_mode and crew_panel_expanded) else 0.0
	_canvas.safe_focus_margin_right = 0.0
	_variant_root.add_child(_canvas)

	if phone_sim_mode:
		# Mobile Landscape: unified left vertical stack (Ship -> Threat -> Crew Modal Button)
		_d_left_column = VBoxContainer.new()
		_d_left_column.name = "MobileHudStack"
		_d_left_column.set_anchors_preset(Control.PRESET_LEFT_WIDE)
		_d_left_column.offset_left = 10
		_d_left_column.offset_right = 10 + D_PHONE_LEFT_W
		_d_left_column.offset_top = 8
		_d_left_column.offset_bottom = -10
		_d_left_column.add_theme_constant_override("separation", 8)
		_d_left_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_variant_root.add_child(_d_left_column)

		_d_ship_slot = VBoxContainer.new()
		_d_ship_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_left_column.add_child(_d_ship_slot)

		_d_threat_slot = VBoxContainer.new()
		_d_threat_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_left_column.add_child(_d_threat_slot)

		var gap_m := Control.new()
		gap_m.custom_minimum_size = Vector2(0, 4)
		gap_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_left_column.add_child(gap_m)

		_d_crew_slot = VBoxContainer.new()
		_d_crew_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_left_column.add_child(_d_crew_slot)

		_d_actions_slot = HBoxContainer.new()
		_d_actions_slot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_d_actions_slot.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_d_actions_slot.offset_left = -380
		_d_actions_slot.offset_right = -10
		_d_actions_slot.offset_top = 8
		_d_actions_slot.alignment = BoxContainer.ALIGNMENT_END
		_d_actions_slot.add_theme_constant_override("separation", 6)
		_d_actions_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_variant_root.add_child(_d_actions_slot)

		_d_bottom_left_slot = HBoxContainer.new()
		_d_bottom_left_slot.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_d_bottom_left_slot.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_d_bottom_left_slot.offset_left = -260
		_d_bottom_left_slot.offset_right = -10
		_d_bottom_left_slot.offset_top = -42
		_d_bottom_left_slot.offset_bottom = -10
		_d_bottom_left_slot.alignment = BoxContainer.ALIGNMENT_END
		_d_bottom_left_slot.add_theme_constant_override("separation", 6)
		_d_bottom_left_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_variant_root.add_child(_d_bottom_left_slot)
	else:
		# Wide Desktop:
		# - Unified Left Column (exact fixed width D_WIDE_LEFT_W so Ship & Crew match 100%)
		# - Centered WARNING Threat Panel at top
		# - Top-right action controls
		_d_left_column = VBoxContainer.new()
		_d_left_column.name = "LeftStatusColumn"
		_d_left_column.set_anchors_preset(Control.PRESET_LEFT_WIDE)
		_d_left_column.offset_left = 12
		_d_left_column.offset_right = 12 + D_WIDE_LEFT_W
		_d_left_column.offset_top = 10
		_d_left_column.offset_bottom = -104
		_d_left_column.add_theme_constant_override("separation", 0)
		_d_left_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_variant_root.add_child(_d_left_column)

		_d_ship_slot = VBoxContainer.new()
		_d_ship_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_d_ship_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_left_column.add_child(_d_ship_slot)

		# Generous breathing margin between Ship Status and Crew Status accordion button
		var spacer_gap := Control.new()
		spacer_gap.custom_minimum_size = Vector2(0, 22)
		spacer_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_left_column.add_child(spacer_gap)

		_d_crew_slot = VBoxContainer.new()
		_d_crew_slot.name = "CrewStatusSection"
		_d_crew_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_d_crew_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_d_crew_slot.add_theme_constant_override("separation", 6)
		_d_crew_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_left_column.add_child(_d_crew_slot)

		# Top-Center Dedicated WARNING Threat Panel
		var threat_anchor := HBoxContainer.new()
		threat_anchor.set_anchors_preset(Control.PRESET_TOP_WIDE)
		threat_anchor.offset_left = 12 + D_WIDE_LEFT_W + 16
		threat_anchor.offset_right = -440
		threat_anchor.offset_top = 10
		threat_anchor.alignment = BoxContainer.ALIGNMENT_CENTER
		threat_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_variant_root.add_child(threat_anchor)

		_d_threat_slot = HBoxContainer.new()
		_d_threat_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		threat_anchor.add_child(_d_threat_slot)

		# Top-Right Action Controls
		_d_actions_slot = HBoxContainer.new()
		_d_actions_slot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_d_actions_slot.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_d_actions_slot.offset_left = -450
		_d_actions_slot.offset_right = -12
		_d_actions_slot.offset_top = 10
		_d_actions_slot.alignment = BoxContainer.ALIGNMENT_END
		_d_actions_slot.add_theme_constant_override("separation", 6)
		_d_actions_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_variant_root.add_child(_d_actions_slot)

		_d_bottom_left_slot = HBoxContainer.new()
		_d_bottom_left_slot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_d_bottom_left_slot.offset_left = 12
		_d_bottom_left_slot.offset_right = 500
		_d_bottom_left_slot.offset_top = -96
		_d_bottom_left_slot.offset_bottom = -52
		_d_bottom_left_slot.add_theme_constant_override("separation", 6)
		_d_bottom_left_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_variant_root.add_child(_d_bottom_left_slot)

	_d_popover_panel = null


func _make_starlight_ink_bleed_panel(accent_override: Variant = null) -> PanelContainer:
	## Authentic Starlight Ink organic torn-edge panel (NO outer box border).
	## Enforces >= MIN_INNER_PADDING (8px) inside the torn ink silhouette on all 4 sides
	## so full-bleed icons & portraits stay strictly contained within the panel.
	var p := SIC.StarlightInkPanel.new()
	p.opaque_override = false
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxTexture.new()
	sb.texture = SIC.white_texture()
	var pad := SIC.MIN_INNER_PADDING
	var tear := SIC.TORN_EDGE_INSET
	sb.content_margin_left = tear + pad
	sb.content_margin_right = tear + pad
	sb.content_margin_top = 2 + pad
	sb.content_margin_bottom = tear + pad
	p.add_theme_stylebox_override("panel", sb)
	if accent_override != null:
		p.shader_material.set_shader_parameter("accent_color", accent_override)
	return p


func _pad_box(child: Control, l: int, r: int, t: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_bottom", b)
	m.add_child(child)
	return m


func _refresh_variant_d() -> void:
	_clear_children(_d_ship_slot)
	_clear_children(_d_threat_slot)
	_clear_children(_d_crew_slot)
	_clear_children(_d_actions_slot)
	_clear_children(_d_bottom_left_slot)
	if is_instance_valid(_d_popover_panel):
		_d_popover_panel.queue_free()
		_d_popover_panel = null

	# 1. Ship Status — Starlight Ink torn-edge panel (min 8px inner padding on all sides)
	#    Contained full-bleed Ship Art + Hull HP Bar + Weight Bar + View Inventory link + JUMPS: Pips
	var ship := model.get_ship()
	var s_accent: Color = _pal()["danger"] if (model.jury_rigged or model.jumps_remaining <= 2) else _pal()["primary"]
	var ship_card := _make_starlight_ink_bleed_panel(s_accent)
	_d_ship_slot.add_child(ship_card)

	var sh_hb := HBoxContainer.new()
	sh_hb.add_theme_constant_override("separation", 10)
	ship_card.add_child(sh_hb)

	# Full-bleed ship artwork contained cleanly inside the Starlight Ink panel padding
	sh_hb.add_child(_make_ship_art(66 if phone_sim_mode else 84, 72 if phone_sim_mode else 88, true))

	var sh_vb := VBoxContainer.new()
	sh_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh_vb.add_theme_constant_override("separation", 4)
	sh_hb.add_child(sh_vb)

	sh_vb.add_child(_make_label(
		"%s%s" % [ship["name"], " · Jury-Rigged" if model.jury_rigged else ""],
		"HeaderSlab",
		_pal()["danger"] if model.jury_rigged else _pal()["primary"]
	))

	# Ship Hull HP bar labeled directly on top
	var ship_hp_cur := 48 if model.jury_rigged else 92
	var ship_hp_col: Color = _pal()["danger"] if ship_hp_cur <= 50 else _pal()["buff"]
	var ship_hp_bar := WIDGETS.LabeledVitalBar.new()
	ship_hp_bar.setup("HULL", ship_hp_cur, 100, ship_hp_col, phone_sim_mode, 140.0 if phone_sim_mode else 200.0)
	sh_vb.add_child(ship_hp_bar)

	# Cargo Weight bar directly below Hull HP (Intel moved out into View Inventory modal)
	var wt_ratio := float(model.cargo_used) / float(maxi(1, model.cargo_max))
	var wt_col: Color = _pal()["danger"] if wt_ratio >= 0.90 else (_pal()["secondary"] if wt_ratio >= 0.70 else SIC.COL_CARTRIDGE)
	var weight_bar := WIDGETS.LabeledVitalBar.new()
	weight_bar.setup("WEIGHT", model.cargo_used, model.cargo_max, wt_col, phone_sim_mode, 140.0 if phone_sim_mode else 200.0, " WU")
	sh_vb.add_child(weight_bar)

	# Text link directly underneath the weight bar
	var inv_link := _make_text_link("View Inventory ▸")
	inv_link.pressed.connect(_open_inventory_modal)
	sh_vb.add_child(inv_link)

	# Horizontal JUMPS: pips gauge (filled = available, empty = used capacity)
	var fuel_gauge := WIDGETS.FuelPipsGauge.new()
	var preview_spend := int(model.preview_route.get("total_jumps", 0)) if bool(model.preview_route.get("reachable", false)) else 0
	fuel_gauge.setup(model.jumps_remaining, model.jumps_max, preview_spend, phone_sim_mode)
	sh_vb.add_child(fuel_gauge)

	# 2. Dedicated WARNING Threat Panel — Starlight Ink torn-edge panel + contained full-bleed Thumbnail + Circular Clock Wheel
	var t_accent: Color = _pal()["danger"] if model.threat_clock <= 3 else _pal()["secondary"]
	var threat_panel := _make_starlight_ink_bleed_panel(t_accent)
	_d_threat_slot.add_child(threat_panel)

	var th_hb := HBoxContainer.new()
	th_hb.add_theme_constant_override("separation", 10)
	th_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	threat_panel.add_child(th_hb)

	var thumb := WIDGETS.ThreatThumbnail.new()
	thumb.setup(3, phone_sim_mode, true)
	th_hb.add_child(thumb)

	var th_info := VBoxContainer.new()
	th_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th_info.add_theme_constant_override("separation", 1)
	th_hb.add_child(th_info)

	th_info.add_child(_make_label("⚠ WARNING", "MicroChrome", t_accent))
	th_info.add_child(_make_label("Void Raider Raid", "HeaderSlab", _pal()["text_primary"]))
	th_info.add_child(_make_label("THREAT LEVEL ▪▪▪▫▫", "MicroChrome", _pal()["danger"]))

	var wheel := WIDGETS.ThreatClockWheel.new()
	wheel.setup(model.threat_clock, 12, "Cycles", phone_sim_mode)
	th_hb.add_child(wheel)

	# 3. Left-Side Crew Status Section (same horizontal width as Ship Status!)
	var crew := _get_mock_crew()
	var toggle_txt := ""
	if phone_sim_mode:
		toggle_txt = "CREW STATUS (%d)" % crew.size()
	else:
		toggle_txt = ("CREW STATUS (%d)  ▾" % crew.size()) if crew_panel_expanded else ("CREW STATUS (%d)  ▸" % crew.size())
	var toggle_btn := _make_cta(toggle_txt, (not phone_sim_mode and crew_panel_expanded) or _crew_modal_open, 44 if phone_sim_mode else 48)
	toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle_btn.pressed.connect(func() -> void:
		if phone_sim_mode:
			_open_mobile_crew_modal()
		else:
			crew_panel_expanded = not crew_panel_expanded
			_canvas.safe_focus_margin_left = (D_WIDE_LEFT_W + 20.0) if crew_panel_expanded else 0.0
			_refresh_variant_d()
			if crew_panel_expanded and is_instance_valid(_d_crew_cards_box) and not AccessibilitySettings.reduced_motion:
				_animate_crew_slide_in(_d_crew_cards_box)
	)
	_d_crew_slot.add_child(toggle_btn)

	if not phone_sim_mode and crew_panel_expanded:
		var crew_scroll := ScrollContainer.new()
		crew_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		crew_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		crew_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_d_crew_slot.add_child(crew_scroll)

		_d_crew_cards_box = VBoxContainer.new()
		_d_crew_cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_d_crew_cards_box.add_theme_constant_override("separation", 6)
		crew_scroll.add_child(_d_crew_cards_box)

		# AP Revolver Cylinder Gauge header at the top of Crew Status
		_d_crew_cards_box.add_child(_build_ap_cylinder_header_card(false))
		for member in crew:
			_d_crew_cards_box.add_child(_build_crew_member_card(member, false))
	else:
		_d_crew_cards_box = null

	# 4. Top-Right Controls (Zoom + contextual REST + EXTRACT / ABORT)
	_d_actions_slot.add_child(_make_zoom_cluster())
	if _can_rest_here():
		var rest_btn := _make_cta("REST · 1 Cycle", false, 48)
		rest_btn.pressed.connect(func() -> void: model.field_rest())
		_d_actions_slot.add_child(rest_btn)
	var is_safe := model.is_node_safe_exit(model.current_node_id)
	var ext_btn := _make_cta("EXTRACT" if is_safe else "ABORT -50%", is_safe, 48)
	ext_btn.pressed.connect(func() -> void: model.extract_or_abort())
	_d_actions_slot.add_child(ext_btn)

	# 5. Active Ship capabilities strip
	_d_bottom_left_slot.add_child(_make_capabilities_strip())

	# 6. Node-Anchored Floating Popover Info Panel (organic Starlight Ink panel, ONLY when selected!)
	if model.selected_node_id.is_empty():
		_canvas.popover_tether_active = false
		return

	var n: Dictionary = model.nodes[model.selected_node_id]
	var pop := SIC.StarlightInkPanel.new()
	pop.opaque_override = false
	pop.name = "SelectedNodePopover"
	pop.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pop.custom_minimum_size = Vector2(236 if phone_sim_mode else 284, 0)
	_variant_root.add_child(pop)
	_d_popover_panel = pop

	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	vb.add_theme_constant_override("separation", 8)
	pop.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	vb.add_child(head)
	var title := _make_wrapped_label(String(n["name"]), "HeaderSlab", _pal()["text_primary"])
	head.add_child(title)
	var close_b := _make_small_btn("✕")
	close_b.pressed.connect(func() -> void: model.select_node(""))
	head.add_child(close_b)

	var danger_pips := ""
	for _i in range(int(n["danger"])):
		danger_pips += "▪"
	var meta_txt := "%s · %.1f SU%s" % [
		String(n["category"]).to_upper(),
		model.distance_su(model.current_node_id, model.selected_node_id),
		(" · " + danger_pips) if not danger_pips.is_empty() else "",
	]
	vb.add_child(_make_label(meta_txt, "MonoTelemetry", _pal()["secondary"]))

	_append_compact_route_box(vb, n)
	call_deferred("_position_variant_d_popover")


func _build_ap_cylinder_header_card(compact: bool) -> Control:
	var card := _make_starlight_ink_bleed_panel(_pal()["primary"])
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(hb)

	var cyl := SIC.RevolverCylinderGauge.new()
	cyl.set_ap(4, 5) # 4/5 starting Cylinder AP with borrowed Guest deployed
	hb.add_child(cyl)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	hb.add_child(info)
	info.add_child(_make_label("CYLINDER AP", "MicroChrome", _pal()["text_secondary"]))
	info.add_child(_make_label("4 / 5 Ready", "MonoTelemetry", _pal()["primary"]))
	if not compact:
		info.add_child(_make_label("+1 Guest Chamber", "MicroChrome", _pal()["secondary"]))
	return card


func _build_crew_member_card(member: Dictionary, compact: bool) -> Control:
	var is_guest := bool(member["guest"])
	var status_txt := String(member["status"])
	var accent: Color = _pal()["danger"] if status_txt == "Injured" else (_pal()["primary"] if is_guest else _pal()["buff"])
	var card := _make_starlight_ink_bleed_panel(accent)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	# Full-bleed Drifter portrait contained cleanly inside the Starlight Ink panel padding
	var portrait := WIDGETS.DrifterPortrait.new()
	portrait.setup(String(member["origin"]), accent, is_guest, compact)
	hb.add_child(portrait)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 3)
	hb.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	vb.add_child(top)
	var nm := _make_label(String(member["name"]), "BodySans", _pal()["text_primary"])
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(nm)
	var tag := status_txt if not status_txt.is_empty() else ("%s · Lv %d" % [String(member["role"]), int(member["track_lv"])])
	top.add_child(_make_label(tag, "MicroChrome", _pal()["danger"] if status_txt == "Injured" else _pal()["text_secondary"]))

	var hp_cur := int(member["hp"])
	var hp_max := int(member["hp_max"])
	var hp_ratio := float(hp_cur) / float(maxi(1, hp_max))
	var hp_col: Color = _pal()["danger"] if hp_ratio <= 0.45 else (_pal()["secondary"] if hp_ratio <= 0.72 else _pal()["buff"])
	var hp_bar := WIDGETS.LabeledVitalBar.new()
	hp_bar.setup("HP", hp_cur, hp_max, hp_col, compact, 140.0 if compact else 200.0)
	vb.add_child(hp_bar)

	# Secondary bar: Class Track XP tracker
	var xp_bar := WIDGETS.LabeledVitalBar.new()
	xp_bar.setup("LV %d XP" % int(member["track_lv"]), int(member["xp"]), int(member["xp_max"]), SIC.COL_CARTRIDGE, compact, 140.0 if compact else 200.0)
	vb.add_child(xp_bar)

	return card


func _open_mobile_crew_modal() -> void:
	_confirm_modal_open = false
	_crew_modal_open = true
	_clear_children(_modal_layer)
	_modal_layer.visible = true

	var dim := Button.new()
	dim.flat = false
	dim.focus_mode = Control.FOCUS_NONE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim_sb := StyleBoxFlat.new()
	dim_sb.bg_color = Color(0.03, 0.02, 0.05, 0.72)
	for st in ["normal", "hover", "pressed"]:
		dim.add_theme_stylebox_override(st, dim_sb)
	dim.pressed.connect(_close_mobile_crew_modal)
	_modal_layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_layer.add_child(center)

	var modal := SIC.StarlightInkPanel.new()
	modal.opaque_override = false
	var modal_h := minf(_stage.size.y * 0.86, 336.0)
	modal.custom_minimum_size = Vector2(minf(_stage.size.x * 0.84, 460.0), modal_h)
	center.add_child(modal)

	var outer := VBoxContainer.new()
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 8)
	modal.add_child(outer)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	outer.add_child(head)
	var title := _make_label("CREW STATUS", "HeaderSlab", _pal()["primary"])
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_b := _make_small_btn("✕")
	close_b.pressed.connect(_close_mobile_crew_modal)
	head.add_child(close_b)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)

	list.add_child(_build_ap_cylinder_header_card(true))
	for member in _get_mock_crew():
		list.add_child(_build_crew_member_card(member, true))


func _close_mobile_crew_modal() -> void:
	_crew_modal_open = false
	if _modal_layer != null:
		_modal_layer.visible = false
		_clear_children(_modal_layer)


func _open_inventory_modal() -> void:
	## Rough placeholder mock for Expedition Cargo Hold (Intel + Scrap/Salvage grid).
	## Full UX & jettison rules belong to a dedicated Expedition Inventory ticket.
	_confirm_modal_open = false
	_crew_modal_open = false
	_inventory_modal_open = true
	_clear_children(_modal_layer)
	_modal_layer.visible = true

	var dim := Button.new()
	dim.flat = false
	dim.focus_mode = Control.FOCUS_NONE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim_sb := StyleBoxFlat.new()
	dim_sb.bg_color = Color(0.03, 0.02, 0.05, 0.72)
	for st in ["normal", "hover", "pressed"]:
		dim.add_theme_stylebox_override(st, dim_sb)
	dim.pressed.connect(_close_inventory_modal)
	_modal_layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_layer.add_child(center)

	var modal := SIC.StarlightInkPanel.new()
	modal.opaque_override = false
	modal.custom_minimum_size = Vector2(minf(_stage.size.x * 0.86, 520.0), 0)
	center.add_child(modal)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	modal.add_child(outer)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	outer.add_child(head)
	var title := _make_label("EXPEDITION INVENTORY", "HeaderSlab", _pal()["primary"])
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_make_floating_chip("ROUGH MOCK", _pal()["text_secondary"]))
	var close_b := _make_small_btn("✕")
	close_b.pressed.connect(_close_inventory_modal)
	head.add_child(close_b)

	# Weight bar + Intel counter + Liquid Scrap summary
	var top_stats := HBoxContainer.new()
	top_stats.add_theme_constant_override("separation", 10)
	top_stats.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(top_stats)

	var wt_bar := WIDGETS.LabeledVitalBar.new()
	wt_bar.setup("WEIGHT", model.cargo_used, model.cargo_max, SIC.COL_CARTRIDGE, phone_sim_mode, 180.0, " WU")
	top_stats.add_child(wt_bar)
	top_stats.add_child(_make_floating_chip("Intel: %d" % model.intel_banked, _pal()["buff"]))
	top_stats.add_child(_make_floating_chip("Scrap: %d" % model.scrap_carried, _pal()["secondary"]))

	outer.add_child(_make_label("CARGO HOLD — SALVAGE & SCRAP", "MicroChrome", _pal()["text_secondary"]))

	# Rough 4x3 grid inventory for Salvage / Scrap items
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	outer.add_child(grid)

	var mock_slots: Array[Dictionary] = [
		{"name": "Ion Coil", "wu": "3 WU", "val": "18 Scrap", "filled": true},
		{"name": "Hull Plate", "wu": "5 WU", "val": "24 Scrap", "filled": true},
		{"name": "Nav Beacon", "wu": "2 WU", "val": "30 Scrap", "filled": true},
	]
	for i in range(12):
		var slot := PanelContainer.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.custom_minimum_size = Vector2(96 if phone_sim_mode else 108, 58 if phone_sim_mode else 66)
		var slot_sb := StyleBoxFlat.new()
		var has_item := i < mock_slots.size()
		slot_sb.bg_color = Color(0.11, 0.10, 0.15, 0.92) if has_item else Color(0.06, 0.05, 0.08, 0.65)
		slot_sb.border_color = SIC.COL_CARTRIDGE if has_item else Color(0.45, 0.43, 0.50, 0.25)
		slot_sb.set_border_width_all(1)
		slot_sb.set_corner_radius_all(3)
		slot_sb.content_margin_left = 8
		slot_sb.content_margin_right = 8
		slot_sb.content_margin_top = 6
		slot_sb.content_margin_bottom = 6
		slot.add_theme_stylebox_override("panel", slot_sb)
		grid.add_child(slot)

		if has_item:
			var it: Dictionary = mock_slots[i]
			var ivb := VBoxContainer.new()
			ivb.add_theme_constant_override("separation", 1)
			slot.add_child(ivb)
			ivb.add_child(_make_label(String(it["name"]), "MicroChrome", _pal()["text_primary"]))
			ivb.add_child(_make_label(String(it["wu"]), "MicroChrome", _pal()["secondary"]))
			ivb.add_child(_make_label(String(it["val"]), "MicroChrome", _pal()["text_secondary"]))


func _close_inventory_modal() -> void:
	_inventory_modal_open = false
	if _modal_layer != null:
		_modal_layer.visible = false
		_clear_children(_modal_layer)


func _make_text_link(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0, 22)
	var f := AccessibilitySettings.get_role_font("MicroChrome")
	if f != null:
		b.add_theme_font_override("font", f)
	b.add_theme_font_size_override("font_size", 12 if phone_sim_mode else 13)
	b.add_theme_color_override("font_color", _pal()["primary"])
	b.add_theme_color_override("font_hover_color", _pal()["text_primary"])
	b.add_theme_color_override("font_pressed_color", _pal()["secondary"])
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, empty)
	return b


func _animate_crew_slide_in(box: VBoxContainer) -> void:
	var cards := box.get_children()
	for i in range(cards.size()):
		var c := cards[i] as Control
		c.modulate.a = 0.0
		var target_x := c.position.x
		c.position.x = target_x - 36.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(c, "modulate:a", 1.0, 0.24).set_delay(i * 0.05)
		tw.tween_property(c, "position:x", target_x, 0.28).set_delay(i * 0.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _position_variant_d_popover() -> void:
	if _canvas == null or not is_instance_valid(_d_popover_panel) or model.selected_node_id.is_empty():
		if _canvas != null:
			_canvas.popover_tether_active = false
		return

	var n: Dictionary = model.nodes[model.selected_node_id]
	var sp := _canvas.world_to_screen(n["pos"])
	var min_sz := _d_popover_panel.get_combined_minimum_size()
	var pop_sz := Vector2(maxf(min_sz.x, 236.0 if phone_sim_mode else 284.0), min_sz.y)

	var stage_sz := _stage.size
	var gap := 36.0
	var left_guard := (D_PHONE_LEFT_W + 18.0) if phone_sim_mode else ((D_WIDE_LEFT_W + 24.0) if crew_panel_expanded else 12.0)
	var place_left := (sp.x + gap + pop_sz.x > stage_sz.x - 14.0) and (sp.x - gap - pop_sz.x >= left_guard)
	var px := (sp.x - gap - pop_sz.x) if place_left else (sp.x + gap)
	px = clampf(px, left_guard, maxf(left_guard, stage_sz.x - pop_sz.x - 12.0))

	var top_floor := 64.0 if phone_sim_mode else 96.0
	var bottom_ceil := stage_sz.y - (10.0 if phone_sim_mode else 58.0)

	var py := sp.y - pop_sz.y * 0.5
	py = clampf(py, top_floor, maxf(top_floor, bottom_ceil - pop_sz.y))

	_d_popover_panel.position = Vector2(px, py)
	_d_popover_panel.size = pop_sz

	var edge_x := (px + pop_sz.x) if place_left else px
	var edge_y := clampf(sp.y, py + 24.0, py + pop_sz.y - 24.0)
	_canvas.popover_tether_target = Vector2(edge_x, edge_y)
	_canvas.popover_tether_active = true


# ==============================================================================
# COMPACT ROUTE TELEMETRY + HELPER BUILDERS (ZERO VERBOSE PROSE)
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
		"D":
			_refresh_variant_d()


func _append_compact_route_box(vb: VBoxContainer, n: Dictionary) -> void:
	var nid: String = n["id"]
	if nid == model.current_node_id:
		if model.is_node_safe_exit(nid):
			vb.add_child(_make_alert_box("SAFE EXIT · 100% HAUL", _pal()["buff"]))
		return

	var r := model.preview_route
	# Compact Capability / Hazard tags only
	if not String(n["hard_lock"]).is_empty():
		var cap_name: String = PrototypeStarMapModel.CAPABILITIES[n["hard_lock"]]["name"]
		var unlocked := model.has_capability(n["hard_lock"])
		vb.add_child(_make_alert_box(
			("✓ %s" % cap_name) if unlocked else ("Locked · %s" % cap_name),
			_pal()["buff"] if unlocked else _pal()["danger"]
		))
	if not String(n["soft_hazard"]).is_empty():
		var active := model.is_node_soft_hazard_active(nid)
		var cap_name: String = PrototypeStarMapModel.CAPABILITIES[n["soft_hazard"]]["name"]
		vb.add_child(_make_alert_box(
			("⚠ %s · +1 Cycle" % String(n["hazard_situation"])) if active else ("✓ Shielded (%s)" % cap_name),
			_pal()["secondary"] if active else _pal()["buff"]
		))

	if not bool(r.get("reachable", false)):
		return # Hide Jump CTA entirely when Hard-Locked or unreachable

	# Compact hop chain + cost strip
	var hops: Array = r["hops"]
	if hops.size() > 1:
		var chain_names: Array[String] = []
		for h in hops:
			chain_names.append(String(model.nodes[h["to"]]["name"]))
		vb.add_child(_make_wrapped_label("→ " + " → ".join(chain_names), "MicroChrome", _pal()["text_secondary"]))

	var cost_row := HFlowContainer.new()
	cost_row.add_theme_constant_override("h_separation", 6)
	cost_row.add_theme_constant_override("v_separation", 6)
	vb.add_child(cost_row)
	cost_row.add_child(_make_floating_chip(_fmt_jumps(int(r["total_jumps"])), _pal()["primary"] if bool(r["can_afford"]) else _pal()["danger"]))
	cost_row.add_child(_make_floating_chip(_fmt_cycles(int(r["total_cycles"])), _pal()["secondary"]))

	if bool(r.get("triggers_distress", false)):
		vb.add_child(_make_alert_box("⚠ Threat Distress", _pal()["secondary"]))
	if bool(r.get("point_of_no_return", false)):
		vb.add_child(_make_alert_box("⚠ No Safe Return", _pal()["danger"]))

	var can_afford := bool(r["can_afford"])
	var first_hop: Dictionary = hops[0]
	var fj := int(first_hop["jumps"])
	var cta_label := ""
	if not can_afford:
		cta_label = "NEED %s" % _fmt_jumps(int(r["total_jumps"])).to_upper()
	elif hops.size() > 1:
		cta_label = "HOP 1/%d (%s)" % [hops.size(), _fmt_jumps(fj)]
	elif bool(first_hop["is_long_jump"]):
		cta_label = "LONG-JUMP (%s)" % _fmt_jumps(fj)
	else:
		cta_label = "JUMP (%s)" % _fmt_jumps(fj)

	var plot_btn := _make_cta(cta_label, can_afford, 48)
	plot_btn.disabled = not can_afford
	plot_btn.pressed.connect(func() -> void: _open_jump_confirm_modal())
	vb.add_child(plot_btn)


# ==============================================================================
# JUMP CONFIRMATION MODAL (Before -> After Resource & Time Deltas)
# ==============================================================================
func _open_jump_confirm_modal() -> void:
	var r := model.preview_route
	if r.is_empty() or not bool(r.get("reachable", false)) or not bool(r.get("can_afford", false)):
		_confirm_modal_open = false
		return
	var hops: Array = r["hops"]
	if hops.is_empty():
		return

	_confirm_modal_open = true
	_clear_children(_modal_layer)
	_modal_layer.visible = true

	# Dimmed full-bleed backdrop (click outside to cancel)
	var dim := Button.new()
	dim.flat = false
	dim.focus_mode = Control.FOCUS_NONE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim_sb := StyleBoxFlat.new()
	dim_sb.bg_color = Color(0.03, 0.02, 0.05, 0.68)
	for st in ["normal", "hover", "pressed"]:
		dim.add_theme_stylebox_override(st, dim_sb)
	dim.pressed.connect(_close_jump_confirm_modal)
	_modal_layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_layer.add_child(center)

	var modal := SIC.StarlightInkPanel.new()
	modal.opaque_override = false
	modal.custom_minimum_size = Vector2(360 if phone_sim_mode else 430, 0)
	center.add_child(modal)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	modal.add_child(vb)

	var first_hop: Dictionary = hops[0]
	var dest_node: Dictionary = model.nodes[first_hop["to"]]
	var is_lj := bool(first_hop["is_long_jump"])
	var hop_j := int(first_hop["jumps"])
	var hop_c := int(first_hop["cycles"])
	var jumps_after := model.jumps_remaining - hop_j
	var threat_after := maxi(0, model.threat_clock - hop_c)

	var heading := "%s → %s" % ["Confirm Long-Jump" if is_lj else "Confirm Jump", String(dest_node["name"])]
	vb.add_child(_make_wrapped_label(heading, "HeaderSlab", _pal()["primary"]))

	if hops.size() > 1:
		var final_name: String = model.nodes[r["target_id"]]["name"]
		vb.add_child(_make_label("Hop 1 of %d toward %s" % [hops.size(), final_name], "MicroChrome", _pal()["text_secondary"]))

	# Before -> After resource & time delta rows
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(grid)

	grid.add_child(_make_label("Jumps", "BodySans", _pal()["text_secondary"]))
	grid.add_child(_make_label("%d → %d" % [model.jumps_remaining, jumps_after], "MonoTelemetry", _pal()["danger"] if jumps_after <= 1 else _pal()["primary"]))
	grid.add_child(_make_label("(-%s)" % _fmt_jumps(hop_j), "MonoTelemetry", _pal()["text_secondary"]))

	grid.add_child(_make_label("Threat Clock", "BodySans", _pal()["text_secondary"]))
	grid.add_child(_make_label("%s → %s" % [_fmt_cycles(model.threat_clock), _fmt_cycles(threat_after)], "MonoTelemetry", _pal()["danger"] if threat_after <= 1 else _pal()["secondary"]))
	grid.add_child(_make_label("(-%s)" % _fmt_cycles(hop_c), "MonoTelemetry", _pal()["text_secondary"]))

	if bool(first_hop["hazard_uncountered"]):
		vb.add_child(_make_alert_box("⚠ %s · +1 Cycle" % String(first_hop["hazard_situation"]), _pal()["secondary"]))
	if threat_after <= 1:
		vb.add_child(_make_alert_box("⚠ Threat Clock Distress", _pal()["secondary"]))
	if bool(r.get("point_of_no_return", false)):
		vb.add_child(_make_alert_box("⚠ No Safe Return", _pal()["danger"]))

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(btn_row)

	var cancel_btn := _make_cta("CANCEL", false, 48)
	cancel_btn.pressed.connect(_close_jump_confirm_modal)
	btn_row.add_child(cancel_btn)

	var confirm_btn := _make_cta("CONFIRM LONG-JUMP" if is_lj else "CONFIRM JUMP", true, 48)
	confirm_btn.pressed.connect(_confirm_and_execute_jump)
	btn_row.add_child(confirm_btn)


func _close_jump_confirm_modal() -> void:
	_confirm_modal_open = false
	if _modal_layer != null:
		_modal_layer.visible = false
		_clear_children(_modal_layer)


func _confirm_and_execute_jump() -> void:
	_close_jump_confirm_modal()
	if model.execute_next_hop() and _canvas != null:
		_canvas.focus_node(model.current_node_id, false)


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
		if not model.has_capability(cap_id):
			continue
		var info: Dictionary = PrototypeStarMapModel.CAPABILITIES[cap_id]
		var label_txt: String = String(info["short"]) if phone_sim_mode else String(info["name"])
		hb.add_child(_make_floating_chip("✓ " + label_txt, _pal()["buff"]))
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
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	p.add_theme_stylebox_override("panel", sb)
	var lbl := _make_wrapped_label(txt, "MonoTelemetry", col)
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
