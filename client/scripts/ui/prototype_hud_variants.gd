class_name PrototypeHUDVariants
extends CanvasLayer

## THROWAWAY PROTOTYPE — Ticket #31 Pass 4 (Map #30)
## Starlight Ink Scrim + Electric Cyan Highlight + Straight Top / Torn Edges + Motion Juice:
## - Squad Roster Panel (HP + status tags) stays anchored on screen at all times.
## - Interactive Command/Detail Panel ONLY appears when player interaction is active,
##   eased in/out with short cubic fade + slight horizontal slide (`TRANS_CUBIC`).
## - Staggered subtle horizontal slide-in on Command List rows + subtle selection nudge.

signal skill_selected(skill_id: String)
signal target_selected(target_id: String)
signal confirm_action_pressed()
signal cancel_targeting_pressed()
signal recolor_squad_pressed()
signal restart_battle_pressed()

# Motion language constants (deliberate, smooth 0.55s-0.65s Western-cinematic cadence)
const TWEEN_IN_DUR := 0.65
const TWEEN_OUT_DUR := 0.55
const SLIDE_OFFSET_PX := 40.0
const ROW_STAGGER_SEC := 0.075

var active_variant: String = "B" # Default to C2 (Cyan · Straight Top)
var show_kit_drawer: bool = false
var force_modal_preview: bool = false

var _root: Control
var _enemy_plates_layer: Control
var _popups_layer: Control
var _kit_overlay_slot: Control
var _end_modal: PrototypeUIThemeKit.PrototypeShaderPanel
var _end_title: Label
var _end_body: Label

# Separate panels so Squad stays persistent while Command/Detail eases in & out!
var _turn_panel: Control
var _squad_panel: Control
var _command_panel: Control
var _enemy_banner: Control

var _round_label: Label
var _turn_container: BoxContainer
var _dispatch_label: Label
var _actor_header_label: Label
var _actor_role_label: Label
var _cylinder_ap: PrototypeUIThemeKit.PrototypeCylinderAP
var _command_header_label: Label
var _command_rows: Array[PrototypeUIThemeKit.PrototypeCommandRow] = []
var _skill_desc_label: Label
var _target_readout_label: Label
var _target_hint_label: Label
var _back_btn: PrototypeUIThemeKit.PrototypeActionButton
var _fire_btn: PrototypeUIThemeKit.PrototypeActionButton
var _is_targeting_phase: bool = false
var _enemy_banner_label: Label
var _squad_container: BoxContainer

var _enemy_plates: Dictionary = {}

# Tween tracking per control so rapid state flips cleanly interrupt previous tweens
var _panel_tweens: Dictionary = {}
var _panel_rest_x: Dictionary = {}
var _command_panel_shown: bool = false
var _enemy_banner_shown: bool = false
var _kit_drawer_node: Control = null

var _last_engine: BattleEngine = null
var _last_skill_id: String = ""
var _last_target_id: String = ""
var _last_input_unlocked: bool = false
var _last_dispatch_text: String = ""
var _last_battle_end_visible: bool = false


func _ready() -> void:
	layer = 10
	_rebuild_variant(active_variant)


func set_variant(variant: String) -> void:
	var v := variant.to_upper()
	if not PrototypeUIThemeKit.VARIANT_META.has(v):
		v = "B"
	active_variant = v
	_rebuild_variant(v)
	if _last_engine != null:
		refresh_state(_last_engine, _last_skill_id, _last_target_id, _last_input_unlocked)
	_apply_overlay_toggles()


func toggle_kit_drawer() -> void:
	show_kit_drawer = not show_kit_drawer
	_apply_overlay_toggles()


func toggle_modal_preview() -> void:
	force_modal_preview = not force_modal_preview
	_apply_overlay_toggles()


func replay_transition_preview() -> void:
	## Lets the reviewer feel the exact fade-out -> fade-in horizontal slide on demand!
	if _command_panel == null:
		return
	if _command_panel_shown:
		_set_panel_shown(_command_panel, false, SLIDE_OFFSET_PX)
		_command_panel_shown = false
		var tw := create_tween()
		tw.tween_interval(0.68)
		tw.tween_callback(func() -> void:
			if is_instance_valid(_command_panel) and _last_input_unlocked:
				_command_panel_shown = true
				_set_panel_shown(_command_panel, true, SLIDE_OFFSET_PX)
				_animate_command_rows_in()
		)
	elif _last_input_unlocked:
		_command_panel_shown = true
		_set_panel_shown(_command_panel, true, SLIDE_OFFSET_PX)
		_animate_command_rows_in()


func _apply_overlay_toggles() -> void:
	if _kit_overlay_slot != null:
		if show_kit_drawer:
			if not is_instance_valid(_kit_drawer_node):
				_kit_drawer_node = PrototypeUIThemeKit.build_specimen_drawer(active_variant)
				_kit_overlay_slot.add_child(_kit_drawer_node)
				_register_rest_x(_kit_drawer_node)
				_kit_drawer_node.visible = false
				_kit_drawer_node.modulate.a = 0.0
			_set_panel_shown(_kit_drawer_node, true, -SLIDE_OFFSET_PX)
		elif is_instance_valid(_kit_drawer_node):
			var dying := _kit_drawer_node
			_kit_drawer_node = null
			_set_panel_shown(dying, false, -SLIDE_OFFSET_PX, true)

	if _end_modal != null:
		var show_modal := _last_battle_end_visible or force_modal_preview
		if force_modal_preview and not _last_battle_end_visible:
			_end_title.text = "BOUNTY CLAIMED"
			_end_title.add_theme_color_override("font_color", PrototypeUIThemeKit.COL_CREAM)
			_end_body.text = "Outlaw gang cleared. Time advances at the Ansible.\n+120 Scrap   ·   +45 Holo-Data"
		_set_panel_shown(_end_modal, show_modal, -SLIDE_OFFSET_PX)


func _rebuild_variant(variant: String) -> void:
	for tw in _panel_tweens.values():
		if is_instance_valid(tw):
			tw.kill()
	_panel_tweens.clear()
	_panel_rest_x.clear()
	_kit_drawer_node = null
	_command_panel_shown = false
	_enemy_banner_shown = false

	for ch in get_children():
		ch.queue_free()
	_enemy_plates.clear()
	_command_rows.clear()

	_root = Control.new()
	_root.name = "PrototypeHUDRoot_" + variant
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = PrototypeUIThemeKit.build_theme(variant)
	add_child(_root)

	_enemy_plates_layer = Control.new()
	_enemy_plates_layer.name = "EnemyPlatesLayer"
	_enemy_plates_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_enemy_plates_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_enemy_plates_layer)

	_build_starlight_layout(variant)
	_build_shared_modal(variant)

	_kit_overlay_slot = Control.new()
	_kit_overlay_slot.name = "KitSpecimenLayer"
	_kit_overlay_slot.set_anchors_preset(Control.PRESET_FULL_RECT)
	_kit_overlay_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_kit_overlay_slot)

	_popups_layer = Control.new()
	_popups_layer.name = "PopupsLayer"
	_popups_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_popups_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_popups_layer)

	set_dispatch(_last_dispatch_text)

	# Play crisp initial entrance slide-in for persistent panels (Squad + Turn Queue)
	_animate_persistent_entrance()


func _animate_persistent_entrance() -> void:
	if is_instance_valid(_squad_panel):
		_squad_panel.visible = false
		_squad_panel.modulate.a = 0.0
		_set_panel_shown(_squad_panel, true, -SLIDE_OFFSET_PX)
	if is_instance_valid(_turn_panel):
		_turn_panel.visible = false
		_turn_panel.modulate.a = 0.0
		_set_panel_shown(_turn_panel, true, SLIDE_OFFSET_PX)


# ============================================================================
# Starlight Ink Scrim Split Layout:
#   - Persistent Squad Roster Panel (Bottom-Left, ALWAYS visible!)
#   - Interactive Command/Detail Panel (Bottom-Center/Right, fades in/out on demand!)
#   - Persistent FFX Right-Edge Turn Queue (Top-Right)
# ============================================================================
func _build_starlight_layout(variant: String) -> void:
	var meta: Dictionary = PrototypeUIThemeKit.VARIANT_META.get(variant, PrototypeUIThemeKit.VARIANT_META["B"])
	var active_neon: Color = meta["active_neon"]

	# Subtle unboxed top-center caption
	_dispatch_label = _make_caption_label()
	_root.add_child(_dispatch_label)

	# 1. TOP-RIGHT: Persistent FFX-Style Vertical Turn Queue
	var turn_p := PrototypeUIThemeKit.make_panel(variant, 18, 12, 5.2, true, true)
	turn_p.name = "TurnQueuePanel"
	turn_p.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	turn_p.offset_left = -196
	turn_p.offset_right = -18
	turn_p.offset_top = 18
	turn_p.offset_bottom = 228
	_root.add_child(turn_p)
	_turn_panel = turn_p
	_register_rest_x(turn_p)

	var t_vb := VBoxContainer.new()
	t_vb.add_theme_constant_override("separation", 5)
	turn_p.add_child(t_vb)
	var t_hdr := HBoxContainer.new()
	t_vb.add_child(t_hdr)
	var th := _make_label("NEXT UP", PrototypeUIThemeKit.COL_ASH, 10)
	th.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	t_hdr.add_child(th)
	_round_label = _make_label("· R1", PrototypeUIThemeKit.COL_BRASS_QUIET, 10)
	t_hdr.add_child(_round_label)
	t_vb.add_child(PrototypeUIThemeKit.make_hairline())
	var t_list := VBoxContainer.new()
	t_list.add_theme_constant_override("separation", 4)
	t_vb.add_child(t_list)
	_turn_container = t_list

	# 2. BOTTOM-LEFT: Persistent Squad Roster Panel (Status & HP ALWAYS on screen!)
	var sq_p := PrototypeUIThemeKit.make_panel(variant, 20, 14, 5.4, false, true)
	sq_p.name = "PersistentSquadPanel"
	sq_p.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	sq_p.offset_left = 24
	sq_p.offset_right = 310
	sq_p.offset_top = -246
	sq_p.offset_bottom = -52
	_root.add_child(sq_p)
	_squad_panel = sq_p
	_register_rest_x(sq_p)

	var sq_col := VBoxContainer.new()
	sq_col.add_theme_constant_override("separation", 6)
	sq_p.add_child(sq_col)
	var sq_hdr := HBoxContainer.new()
	sq_col.add_child(sq_hdr)
	var sh := _make_label("SQUAD", PrototypeUIThemeKit.COL_ASH, 10)
	sh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sq_hdr.add_child(sh)
	sq_hdr.add_child(PrototypeUIThemeKit.PrototypeSheriffStar.new(14.0, PrototypeUIThemeKit.COL_BRASS_QUIET))
	sq_col.add_child(PrototypeUIThemeKit.make_hairline())
	var sq_list := VBoxContainer.new()
	sq_list.add_theme_constant_override("separation", 10)
	sq_col.add_child(sq_list)
	_squad_container = sq_list

	# 3. BOTTOM-RIGHT/CENTER: Interactive Detail & Command Panel
	#    Appears ONLY when there is player interaction to handle; fades & slides smoothly out otherwise!
	var cmd_p := PrototypeUIThemeKit.make_panel(variant, 24, 15, 6.0, false, true)
	cmd_p.name = "InteractiveCommandPanel"
	cmd_p.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	cmd_p.offset_left = -732
	cmd_p.offset_right = -24
	cmd_p.offset_top = -246
	cmd_p.offset_bottom = -52
	cmd_p.visible = false
	cmd_p.modulate.a = 0.0
	_root.add_child(cmd_p)
	_command_panel = cmd_p
	_register_rest_x(cmd_p)

	var cmd_cols := HBoxContainer.new()
	cmd_cols.add_theme_constant_override("separation", 20)
	cmd_p.add_child(cmd_cols)

	# Left half of interactive panel: Active Drifter + Revolver Cylinder AP + Desc + Target & DRAW
	var mid_col := VBoxContainer.new()
	mid_col.custom_minimum_size = Vector2(284, 0)
	mid_col.add_theme_constant_override("separation", 7)
	cmd_cols.add_child(mid_col)

	var a_hb := HBoxContainer.new()
	a_hb.add_theme_constant_override("separation", 8)
	mid_col.add_child(a_hb)
	_actor_header_label = _make_label("Vega Vance", PrototypeUIThemeKit.COL_CREAM, 17)
	a_hb.add_child(_actor_header_label)
	_actor_role_label = _make_label("Gunslinger", PrototypeUIThemeKit.COL_ASH, 11)
	_actor_role_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	a_hb.add_child(_actor_role_label)

	_cylinder_ap = PrototypeUIThemeKit.PrototypeCylinderAP.new(active_neon, true)
	mid_col.add_child(_cylinder_ap)

	_skill_desc_label = _make_label("High-noon plasma revolver shot.", PrototypeUIThemeKit.COL_ASH, 11)
	_skill_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid_col.add_child(_skill_desc_label)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	mid_col.add_child(act_row)

	var tgt_vb := VBoxContainer.new()
	tgt_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tgt_vb.add_theme_constant_override("separation", 1)
	act_row.add_child(tgt_vb)
	_target_readout_label = _make_label("◎ Redline Kid", active_neon, 12)
	tgt_vb.add_child(_target_readout_label)
	_target_hint_label = _make_label("Click / WASD / Stick to aim", PrototypeUIThemeKit.COL_ASH, 10)
	tgt_vb.add_child(_target_hint_label)

	_back_btn = PrototypeUIThemeKit.make_action_button(variant, "BACK", Vector2(66, 32), 11, false)
	_back_btn.visible = false
	_back_btn.pressed.connect(func() -> void: cancel_targeting_pressed.emit())
	act_row.add_child(_back_btn)

	_fire_btn = PrototypeUIThemeKit.make_action_button(variant, "AIM", Vector2(94, 32), 12, true)
	_fire_btn.pressed.connect(func() -> void:
		if _is_targeting_phase:
			confirm_action_pressed.emit()
		elif _last_skill_id != "":
			skill_selected.emit(_last_skill_id)
	)
	act_row.add_child(_fire_btn)

	# Subtle Vertical Divider inside interactive panel
	var vdiv := ColorRect.new()
	vdiv.color = Color(0.84, 0.86, 0.88, 0.18)
	vdiv.custom_minimum_size = Vector2(1, 0)
	cmd_cols.add_child(vdiv)

	# Right half of interactive panel: 4-Row JRPG Command List
	var list_col := VBoxContainer.new()
	list_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_col.add_theme_constant_override("separation", 3)
	cmd_cols.add_child(list_col)
	_command_header_label = _make_label("COMMANDS  ·  W/S OR STICK", PrototypeUIThemeKit.COL_ASH, 10)
	list_col.add_child(_command_header_label)
	list_col.add_child(PrototypeUIThemeKit.make_hairline())
	for i in range(4):
		var row := PrototypeUIThemeKit.make_command_row(variant, "Skill %d" % (i + 1), "", 265)
		list_col.add_child(row)
		_command_rows.append(row)

	# 4. Quiet Outlaw/Action Indicator (Only slides in when an enemy is acting; stays tiny so arena shines!)
	var eb := PrototypeUIThemeKit.make_panel(variant, 18, 10, 4.2, false, true)
	eb.name = "EnemyTurnIndicator"
	eb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	eb.offset_left = -310
	eb.offset_right = -24
	eb.offset_top = -104
	eb.offset_bottom = -54
	eb.visible = false
	eb.modulate.a = 0.0
	_root.add_child(eb)
	_enemy_banner = eb
	_register_rest_x(eb)
	_enemy_banner_label = _make_label("Outlaw taking aim...", PrototypeUIThemeKit.COL_CREAM, 13)
	_enemy_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eb.add_child(_enemy_banner_label)


func _build_shared_modal(variant: String) -> void:
	_end_modal = PrototypeUIThemeKit.make_panel(variant, 28, 22, 5.8, false, true)
	_end_modal.name = "BattleEndModal"
	_end_modal.set_anchors_preset(Control.PRESET_CENTER)
	_end_modal.offset_left = -245
	_end_modal.offset_right = 245
	_end_modal.offset_top = -120
	_end_modal.offset_bottom = 110
	_end_modal.visible = false
	_end_modal.modulate.a = 0.0
	_root.add_child(_end_modal)
	_register_rest_x(_end_modal)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	_end_modal.add_child(vb)

	var star_hb := HBoxContainer.new()
	star_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	star_hb.add_child(PrototypeUIThemeKit.PrototypeSheriffStar.new(28.0, PrototypeUIThemeKit.COL_BRASS_QUIET))
	vb.add_child(star_hb)

	_end_title = _make_label("BOUNTY CLAIMED", PrototypeUIThemeKit.COL_CREAM, 21)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_end_title)
	vb.add_child(PrototypeUIThemeKit.make_hairline())

	_end_body = _make_label("Outlaw gang cleared.", PrototypeUIThemeKit.COL_ASH, 13)
	_end_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_end_body)

	var restart_btn := PrototypeUIThemeKit.make_action_button(variant, "RIDE AGAIN", Vector2(180, 36), 13, true)
	restart_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	restart_btn.pressed.connect(func() -> void:
		force_modal_preview = false
		restart_battle_pressed.emit()
	)
	vb.add_child(restart_btn)


# ============================================================================
# Shared Motion Language: Short Eased Fade + Slight Horizontal Slide
# ============================================================================
func _register_rest_x(ctrl: Control) -> void:
	_panel_rest_x[ctrl.get_instance_id()] = Vector2(ctrl.offset_left, ctrl.offset_right)


func _set_panel_shown(ctrl: Control, should_show: bool, slide_dx: float, free_on_hide: bool = false) -> void:
	if not is_instance_valid(ctrl):
		return
	var id := ctrl.get_instance_id()
	if _panel_tweens.has(id) and is_instance_valid(_panel_tweens[id]):
		(_panel_tweens[id] as Tween).kill()

	if not should_show and not ctrl.visible:
		if free_on_hide:
			ctrl.queue_free()
		return

	var rest: Vector2 = _panel_rest_x.get(id, Vector2(ctrl.offset_left, ctrl.offset_right))
	var tw := create_tween()
	_panel_tweens[id] = tw

	if should_show:
		if not ctrl.visible or ctrl.modulate.a < 0.05:
			ctrl.offset_left = rest.x + slide_dx
			ctrl.offset_right = rest.y + slide_dx
			ctrl.modulate.a = 0.0
		ctrl.visible = true
		tw.set_parallel(true)
		tw.tween_property(ctrl, "offset_left", rest.x, TWEEN_IN_DUR).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(ctrl, "offset_right", rest.y, TWEEN_IN_DUR).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(ctrl, "modulate:a", 1.0, TWEEN_IN_DUR).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		tw.set_parallel(true)
		tw.tween_property(ctrl, "offset_left", rest.x + slide_dx * 0.75, TWEEN_OUT_DUR).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(ctrl, "offset_right", rest.y + slide_dx * 0.75, TWEEN_OUT_DUR).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(ctrl, "modulate:a", 0.0, TWEEN_OUT_DUR).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(func() -> void:
			if is_instance_valid(ctrl):
				ctrl.visible = false
				ctrl.offset_left = rest.x
				ctrl.offset_right = rest.y
				if free_on_hide:
					ctrl.queue_free()
		)


func _animate_command_rows_in() -> void:
	for i in range(_command_rows.size()):
		var row := _command_rows[i]
		if not is_instance_valid(row) or not row.visible:
			continue
		row.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(float(i) * ROW_STAGGER_SEC)
		tw.tween_property(row, "modulate:a", 1.0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# ============================================================================
# Public NeonWesternHUD-Compatible API
# ============================================================================
func play_primary_button_click() -> void:
	if is_instance_valid(_fire_btn):
		_fire_btn.play_tactile_click()


func play_back_button_click() -> void:
	if is_instance_valid(_back_btn):
		_back_btn.play_tactile_click()


func set_targeting_phase(in_targeting: bool) -> void:
	_is_targeting_phase = in_targeting


func set_camera_label(_label: String) -> void:
	pass


func set_network_label(_label: String) -> void:
	pass


func set_palette_label(_preset_name: String) -> void:
	pass


func set_dispatch(msg: String) -> void:
	_last_dispatch_text = msg
	if _dispatch_label != null:
		var clean := msg.replace("★ ", "").replace("☠ ", "").replace("🎨 ", "")
		_dispatch_label.text = clean


func refresh_state(engine: BattleEngine, selected_skill_id: String, selected_target_id: String, input_unlocked: bool) -> void:
	var prev_skill_id := _last_skill_id
	_last_engine = engine
	_last_skill_id = selected_skill_id
	_last_target_id = selected_target_id
	_last_input_unlocked = input_unlocked

	var meta: Dictionary = PrototypeUIThemeKit.VARIANT_META.get(active_variant, PrototypeUIThemeKit.VARIANT_META["B"])
	var active_neon: Color = meta["active_neon"]

	var round_num := int(engine.state.get("round", 1))
	if _round_label != null:
		_round_label.text = "· R%d" % round_num

	# Persistent Turn Queue always stays live
	for ch in _turn_container.get_children():
		ch.queue_free()
	var upcoming := engine.get_upcoming_turn_ids(6)
	for i in range(upcoming.size()):
		var c := engine.get_combatant(upcoming[i])
		if c.is_empty():
			continue
		var is_first := i == 0
		var is_enemy := String(c["faction"]) == "enemy"
		var short_name := String(c["name"]).split(" ")[0]
		var lbl_col := active_neon if is_first else (Color(0.84, 0.56, 0.54) if is_enemy else PrototypeUIThemeKit.COL_ASH)
		var txt := ("▸ " + short_name) if is_first else short_name
		var lbl := _make_label(txt, lbl_col, 13 if is_first else 12)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_turn_container.add_child(lbl)

	# Persistent Squad Roster Panel ALWAYS stays on screen & updates live HP / status tags!
	for ch in _squad_container.get_children():
		ch.queue_free()
	var active_id := engine.get_active_combatant_id()
	for c in engine.state.get("combatants", []):
		if String(c["faction"]) == "player":
			_squad_container.add_child(_build_squad_entry(c, String(c["id"]) == active_id, active_neon))

	# Enemy Overhead Plates (only highlight targeted plate during Target Aim phase)
	for c in engine.state.get("combatants", []):
		if String(c["faction"]) == "enemy":
			_ensure_enemy_plate(c, _is_targeting_phase and String(c["id"]) == selected_target_id, active_neon)

	var active := engine.get_combatant(active_id)
	var outcome := String(engine.state.get("outcome", "ongoing"))
	var wants_command := (outcome == "ongoing" and not active.is_empty() and String(active["faction"]) == "player" and input_unlocked)
	var wants_enemy_banner := (outcome == "ongoing" and not active.is_empty() and not wants_command and String(active["faction"]) == "enemy")

	# Eased show/hide for the interactive Command/Detail panel!
	if wants_command != _command_panel_shown:
		_command_panel_shown = wants_command
		_set_panel_shown(_command_panel, wants_command, SLIDE_OFFSET_PX)
		if wants_command:
			_animate_command_rows_in()

	# Eased show/hide for compact Enemy Turn indicator (stays hidden during player action anims too!)
	if wants_enemy_banner != _enemy_banner_shown:
		_enemy_banner_shown = wants_enemy_banner
		_set_panel_shown(_enemy_banner, wants_enemy_banner, SLIDE_OFFSET_PX)
	if wants_enemy_banner:
		_enemy_banner_label.text = "%s taking aim..." % String(active["name"])

	if not wants_command:
		return

	_actor_header_label.text = String(active["name"])
	if _actor_role_label != null:
		_actor_role_label.text = "%s %s" % [String(active["species_label"]).capitalize(), String(active["role_label"]).capitalize()]

	var ap_val := int(active["ap"])
	var max_ap := maxi(5, int(active["max_ap"]))
	if _cylinder_ap != null:
		_cylinder_ap.set_ap(ap_val, max_ap)

	var skills: Array = active["skills"]
	var selected_skill: Dictionary = {}
	for i in range(_command_rows.size()):
		var row := _command_rows[i]
		for conn in row.pressed.get_connections():
			row.pressed.disconnect(conn["callable"])
		if i < skills.size():
			var s: Dictionary = skills[i]
			var sid := String(s["id"])
			var cost := int(s["ap_cost"])
			var affordable := ap_val >= cost
			row.visible = true
			var cost_tag := "+1" if cost == 0 else ("•".repeat(cost))
			var is_sel := sid == selected_skill_id
			row.set_row_content(String(s["name"]), cost_tag, is_sel, not affordable)
			row.modulate.a = 1.0 if (not _is_targeting_phase or is_sel) else 0.42
			if is_sel and sid != prev_skill_id and prev_skill_id != "":
				# Smooth 10px tactile micro-nudge when switching active skill!
				row.position.x = 10.0
				var ntw := create_tween()
				ntw.tween_property(row, "position:x", 0.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			row.pressed.connect(func() -> void: skill_selected.emit(sid))
			if is_sel:
				selected_skill = s
		else:
			row.visible = false

	if not selected_skill.is_empty():
		_skill_desc_label.text = String(selected_skill["description"])

	# Clear 2-step phase prompts: SELECT_COMMAND vs. SELECT_TARGET
	if _command_header_label != null:
		_command_header_label.text = "LOCKED MOVE  ·  ESC / B BACK" if _is_targeting_phase else "COMMANDS  ·  W/S OR STICK"
		_command_header_label.add_theme_color_override("font_color", PrototypeUIThemeKit.COL_ASH if _is_targeting_phase else active_neon)
	if _back_btn != null:
		_back_btn.visible = _is_targeting_phase
	if _fire_btn != null:
		_fire_btn.text = "COMMIT" if _is_targeting_phase else "AIM"

	var tmode := String(selected_skill.get("target_mode", "single_enemy"))
	if _target_readout_label != null:
		if not _is_targeting_phase:
			_target_readout_label.text = "1. Pick a Move"
			_target_readout_label.add_theme_color_override("font_color", PrototypeUIThemeKit.COL_CREAM)
			_target_hint_label.text = "W/S / Stick · Enter / A to aim"
		elif tmode == "all_enemies":
			_target_readout_label.text = "◎ All Outlaws"
			_target_readout_label.add_theme_color_override("font_color", active_neon)
			_target_hint_label.text = "Enter / A: Commit  ·  Esc / B: Back"
		elif tmode == "self_only":
			_target_readout_label.text = "◎ %s (Self)" % String(active["name"])
			_target_readout_label.add_theme_color_override("font_color", PrototypeUIThemeKit.COL_CREAM)
			_target_hint_label.text = "Enter / A: Commit  ·  Esc / B: Back"
		else:
			var t_comb := engine.get_combatant(selected_target_id)
			var t_name := String(t_comb.get("name", "Select Target")) if not t_comb.is_empty() else "Select Target"
			_target_readout_label.text = "◎ " + t_name
			_target_readout_label.add_theme_color_override("font_color", active_neon)
			_target_hint_label.text = "WASD / Stick / Click  ·  Enter: Commit"


func _build_squad_entry(c: Dictionary, is_active: bool, active_neon: Color) -> Control:
	var alive := bool(c["alive"])
	var hp := int(c["hp"])
	var max_hp := int(c["max_hp"])
	var pct := float(hp) / maxf(1.0, float(max_hp))

	var cid := String(c["id"])
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 4)
	inner.mouse_filter = Control.MOUSE_FILTER_STOP
	inner.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	inner.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			target_selected.emit(cid)
	)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	inner.add_child(top)
	var name_txt := ("▸ " if is_active else "") + String(c["name"])
	var n_col := active_neon if is_active else (PrototypeUIThemeKit.COL_CREAM if alive else PrototypeUIThemeKit.COL_DIM)
	var n_lbl := _make_label(name_txt, n_col, 13)
	n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(n_lbl)

	var hp_lbl := _make_label("%d/%d" % [hp, max_hp], PrototypeUIThemeKit.COL_ASH if alive else PrototypeUIThemeKit.COL_DIM, 11)
	top.add_child(hp_lbl)

	var bar := ProgressBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(0, 5)
	bar.max_value = max_hp
	bar.value = hp
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = PrototypeUIThemeKit.COL_HP_CALM if pct > 0.30 else PrototypeUIThemeKit.COL_HP_LOW
	bar.add_theme_stylebox_override("fill", fill)
	inner.add_child(bar)

	var statuses: Array = c.get("statuses", [])
	var active_st: Array = []
	for s in statuses:
		if int(s["turns_remaining"]) > 0:
			active_st.append(s)
	if not active_st.is_empty():
		var st_hb := HBoxContainer.new()
		st_hb.add_theme_constant_override("separation", 4)
		inner.add_child(st_hb)
		for s in active_st:
			st_hb.add_child(PrototypeUIThemeKit.make_status_tag(String(s["kind"]), int(s["turns_remaining"])))

	return inner


func _ensure_enemy_plate(c: Dictionary, is_targeted: bool, active_neon: Color) -> void:
	var cid := String(c["id"])
	var plate: PrototypeUIThemeKit.PrototypeShaderPanel
	if _enemy_plates.has(cid):
		plate = _enemy_plates[cid]
	else:
		plate = PrototypeUIThemeKit.make_panel(active_variant, 12, 8, 3.6, false, true)
		plate.name = "EnemyPlate_" + cid
		plate.mouse_filter = Control.MOUSE_FILTER_STOP
		plate.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		plate.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				target_selected.emit(cid)
		)
		_enemy_plates_layer.add_child(plate)
		_enemy_plates[cid] = plate

	plate.visible = bool(c["alive"])
	if not plate.visible:
		return

	plate.set_top_rule_color(active_neon if is_targeted else Color(0.84, 0.88, 0.90, 0.25))
	for child in plate.get_children():
		child.queue_free()

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	plate.add_child(vb)

	var lbl := _make_label(
		("◎ " if is_targeted else "") + String(c["name"]),
		active_neon if is_targeted else PrototypeUIThemeKit.COL_CREAM,
		11
	)
	vb.add_child(lbl)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(110, 5)
	bar.max_value = int(c["max_hp"])
	bar.value = int(c["hp"])
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = PrototypeUIThemeKit.COL_ENEMY_CALM
	bar.add_theme_stylebox_override("fill", fill)
	vb.add_child(bar)

	var statuses: Array = c.get("statuses", [])
	var active_st: Array = []
	for s in statuses:
		if int(s["turns_remaining"]) > 0:
			active_st.append(s)
	if not active_st.is_empty():
		var st_hb := HBoxContainer.new()
		st_hb.add_theme_constant_override("separation", 4)
		for s in active_st:
			st_hb.add_child(PrototypeUIThemeKit.make_status_tag(String(s["kind"]), int(s["turns_remaining"])))
		vb.add_child(st_hb)


func update_enemy_plate_positions(camera: Camera3D, actors: Dictionary) -> void:
	if camera == null:
		return
	for cid in _enemy_plates.keys():
		var plate: Control = _enemy_plates[cid]
		if not is_instance_valid(plate) or not plate.visible or not actors.has(cid):
			continue
		var actor: DrifterActor3D = actors[cid]
		var world_p := actor.get_head_world_position()
		if camera.is_position_behind(world_p):
			plate.visible = false
			continue
		var screen_p := camera.unproject_position(world_p)
		plate.position = screen_p - Vector2(plate.size.x * 0.5, plate.size.y + 8.0)


func spawn_floating_popup(camera: Camera3D, world_pos: Vector3, text: String, color: Color) -> void:
	if camera == null or camera.is_position_behind(world_pos):
		return
	var screen_p := camera.unproject_position(world_pos)
	var lbl := _make_label(text, color, 22)
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.95))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.position = Vector2(clampf(screen_p.x - 46.0, 40.0, 1120.0), maxf(120.0, screen_p.y - 18.0))
	_popups_layer.add_child(lbl)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 68.0, 1.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.05).set_delay(0.25)
	tw.chain().tween_callback(lbl.queue_free)


func show_battle_end(outcome: String, scrap: int, holo_data: int) -> void:
	_last_battle_end_visible = true
	if _command_panel_shown:
		_command_panel_shown = false
		_set_panel_shown(_command_panel, false, SLIDE_OFFSET_PX)
	if _enemy_banner_shown:
		_enemy_banner_shown = false
		_set_panel_shown(_enemy_banner, false, SLIDE_OFFSET_PX)
	if outcome == "victory":
		_end_title.text = "BOUNTY CLAIMED"
		_end_title.add_theme_color_override("font_color", PrototypeUIThemeKit.COL_CREAM)
		_end_body.text = "Outlaw gang cleared. Time advances at the Ansible.\n+%d Scrap   ·   +%d Holo-Data" % [scrap, holo_data]
	else:
		_end_title.text = "RETREATED TO ANSIBLE"
		_end_title.add_theme_color_override("font_color", PrototypeUIThemeKit.COL_ENEMY_CALM)
		_end_body.text = "Emergency beacon engaged.\n+%d Scrap   ·   +%d Holo-Data" % [scrap, holo_data]
	_set_panel_shown(_end_modal, true, -SLIDE_OFFSET_PX)


func hide_battle_end() -> void:
	_last_battle_end_visible = false
	if _end_modal != null and not force_modal_preview:
		_set_panel_shown(_end_modal, false, -SLIDE_OFFSET_PX)


func _make_caption_label() -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	l.offset_left = -360
	l.offset_right = 360
	l.offset_top = 18
	l.offset_bottom = 44
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", Color(0.95, 0.92, 0.86, 0.86))
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.92))
	l.add_theme_constant_override("outline_size", 4)
	l.add_theme_font_size_override("font_size", 13)
	return l


func _make_label(txt: String, col: Color, fsize: int) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", fsize)
	return l
