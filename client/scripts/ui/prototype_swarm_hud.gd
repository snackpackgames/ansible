class_name PrototypeSwarmHUD
extends CanvasLayer

## THROWAWAY PROTOTYPE — Ticket #68 (Map #6)
## Reskinned with locked C2 — Starlight Ink Scrim (Ticket #31, prototype/neon-western-ui-kit):
## - Matte dark charcoal ink slabs (#0E0D11 @ 89%) with straight 1px top hairline + torn-paper
##   left/right/bottom SDF shader (prototype_ui_holo_glass.gdshader, straight_top = 1.0)
## - ~90% calm monochrome ink & warm cream typography (#F2EBDC / #A39E99) + quiet brass accents
## - Electric Cyan (#38F0FF) reserved strictly for active focus: solid inverted cyan active skill,
##   COMMIT primary CTA with dark ink text, Revolver Cylinder AP rounds, and active target focus
##
## Hosts 3 structurally distinct touch target-selection ergonomics:
## - Variant A: Chevron Terrace + Direct 3D Tap (2-tap confirm) + Thumb Helper Pad + Cam Nudge + Telemetry Ribbon
## - Variant B: Clean 3D viewport + 2-Row Tactical Target Roster Dock (tap or drag-scrub)
## - Variant C: Ambush Horseshoe + Magnetic Drag-to-Aim Reticle + Thumb Helper Pad + Cam Nudge + Telemetry Ribbon

signal skill_selected(skill_id: String)
signal target_selected(enemy_id: String, confirm_if_same: bool)
signal row_selected(row_name: String, confirm_if_same: bool)
signal confirm_action_pressed()
signal cycle_target_requested(step: int)
signal drag_aim_started()
signal drag_aim_updated(enemy_id: String, row_name: String)
signal drag_aim_ended()
signal camera_nudge_requested(delta_yaw_deg: float, delta_elev: float)
signal camera_high_angle_toggled()
signal camera_nudge_reset_requested()

const C2_KEY := "B" # PrototypeUIThemeKit "B" = C2 (Starlight Ink · Electric Cyan · Straight Top + Torn Edges)

const COL_INK_BG := PrototypeUIThemeKit.COL_INK_DARK
const COL_INK_SOLID := Color(0.055, 0.050, 0.065, 1.0)
const COL_INK_ELEV := Color(0.11, 0.10, 0.13, 0.94)
const COL_CREAM := PrototypeUIThemeKit.COL_CREAM
const COL_ASH := PrototypeUIThemeKit.COL_ASH
const COL_DIM := PrototypeUIThemeKit.COL_DIM
const COL_BRASS := PrototypeUIThemeKit.COL_BRASS_QUIET
const COL_HP_CALM := PrototypeUIThemeKit.COL_HP_CALM
const COL_CYAN := PrototypeUIThemeKit.COL_NEON_CYAN
const COL_AMBER := PrototypeUIThemeKit.COL_NEON_AMBER
const COL_ORANGE := PrototypeUIThemeKit.COL_NEON_ORANGE
const COL_MAGENTA := PrototypeUIThemeKit.COL_NEON_MAGENTA
const COL_CRIMSON := Color(0.96, 0.26, 0.30, 1.0)
const COL_GOLD := Color(1.0, 0.88, 0.36, 1.0)

var active_variant: String = "A"
var show_intents: bool = true

var _root: Control
var _arena_touch_layer: Control
var _plates_layer: Control
var _row_pills_layer: Control
var _drag_reticle_layer: Control
var _popups_layer: Control

var _top_bar: HBoxContainer
var _round_label: Label
var _cam_badge: Label
var _dispatch_label: Label

# Shared Bottom Command Deck (Starlight Ink slab + 5 target-mode buttons + COMMIT CTA)
var _command_panel: PanelContainer
var _actor_hdr: Label
var _cylinder_gauge: Control
var _skill_buttons: Array[Button] = []
var _skill_desc: Label
var _fire_btn: PrototypeUIThemeKit.PrototypeActionButton

# Shared Persistent Squad Roster (matte ink slab + quiet brass Sheriff Star + calm HP bars)
var _squad_panel: PanelContainer
var _squad_list: VBoxContainer

# Variant B: Dedicated 2-Row Tactical Target Roster Dock
var _roster_dock_panel: PanelContainer
var _front_col: VBoxContainer
var _back_col: VBoxContainer
var _front_hdr_btn: Button
var _back_hdr_btn: Button
var _roster_chips: Dictionary = {}

# Variant A & C: Right-Thumb Target Helper Pad + Camera Angle Nudge + Telemetry Ribbon
var _telemetry_ribbon: PanelContainer
var _telemetry_ribbon_label: Label
var _scrub_pad_panel: PanelContainer
var _high_angle_btn: Button
var _drag_crosshair: PanelContainer
var _drag_crosshair_label: Label

# Variant A: Floating FRONT / BACK row pills + smart collapsing plates
var _front_row_pill: Button
var _back_row_pill: Button
var _enemy_plates: Dictionary = {}

# Live state snapshot for screen projection & touch hit-testing
var _cached_enemies: Array = []
var _cached_players: Array = []
var _cached_preview: Dictionary = {}
var _cached_skill: Dictionary = {}
var _cached_camera: Camera3D
var _cached_actors: Dictionary = {}
var _projected_enemy_centers: Dictionary = {}

var _is_dragging_aim: bool = false
var _is_orbiting_cam: bool = false
var _press_start_pos: Vector2 = Vector2.ZERO
var _press_was_left: bool = false
var _press_dragged_cam: bool = false
var _last_drag_pos: Vector2 = Vector2.ZERO
var _high_angle_active: bool = false
var _drag_screen_pos: Vector2 = Vector2.ZERO
var _drag_locked_id: String = ""
var _drag_locked_row: String = "front"
var _is_scrubbing_dock: bool = false
var _last_viewport_size: Vector2 = Vector2.ZERO


func _ready() -> void:
	layer = 10
	_build_ui()


func _make_ink_panel(pad_x: int = 12, pad_y: int = 8, tear: float = 4.6, show_top_rule: bool = true) -> PrototypeUIThemeKit.PrototypeShaderPanel:
	return PrototypeUIThemeKit.make_panel(C2_KEY, pad_x, pad_y, tear, false, show_top_rule)


func _make_flat_chip(border_col: Color, bg_col: Color, border_w: int = 1, radius: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


func _style_starlight_btn(btn: Button, is_selected: bool = false, accent: Color = COL_CYAN, quiet_border: Color = Color(0.84, 0.86, 0.88, 0.22)) -> void:
	if is_selected:
		# Starlight Ink C2 signature: Solid inverted Electric Cyan brush fill + dark ink text!
		btn.add_theme_stylebox_override("normal", _make_flat_chip(accent, accent, 1, 2))
		btn.add_theme_stylebox_override("hover", _make_flat_chip(COL_CREAM, accent.lightened(0.08), 1, 2))
		btn.add_theme_stylebox_override("pressed", _make_flat_chip(accent, accent.darkened(0.28), 1, 2))
		btn.add_theme_stylebox_override("focus", _make_flat_chip(accent, accent, 1, 2))
		btn.add_theme_color_override("font_color", COL_INK_SOLID)
		btn.add_theme_color_override("font_hover_color", COL_INK_SOLID)
		btn.add_theme_color_override("font_pressed_color", COL_INK_SOLID)
	else:
		# Restrained matte dark ink button with crisp hairline border and warm cream text
		btn.add_theme_stylebox_override("normal", _make_flat_chip(quiet_border, Color(0.09, 0.085, 0.105, 0.78), 1, 2))
		btn.add_theme_stylebox_override("hover", _make_flat_chip(accent, Color(accent.r * 0.16, accent.g * 0.20, accent.b * 0.24, 0.90), 1, 2))
		btn.add_theme_stylebox_override("pressed", _make_flat_chip(accent, Color(accent.r * 0.30, accent.g * 0.34, accent.b * 0.38, 0.95), 1, 2))
		btn.add_theme_stylebox_override("focus", _make_flat_chip(accent, Color(0.11, 0.11, 0.14, 0.88), 1, 2))
		btn.add_theme_color_override("font_color", COL_CREAM)
		btn.add_theme_color_override("font_hover_color", COL_CREAM)
		btn.add_theme_color_override("font_pressed_color", COL_CREAM)


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "PrototypeSwarmHUDRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = PrototypeUIThemeKit.build_theme(C2_KEY)
	add_child(_root)

	# Full-screen arena touch catcher (Variant A 3D tap + orbit drag, Variant C drag reticle)
	_arena_touch_layer = Control.new()
	_arena_touch_layer.name = "ArenaTouchLayer"
	_arena_touch_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arena_touch_layer.mouse_filter = Control.MOUSE_FILTER_PASS
	_arena_touch_layer.gui_input.connect(_on_arena_gui_input)
	_root.add_child(_arena_touch_layer)

	_plates_layer = Control.new()
	_plates_layer.name = "EnemyPlatesLayer"
	_plates_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_plates_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_plates_layer)

	_row_pills_layer = Control.new()
	_row_pills_layer.name = "RowPillsLayer"
	_row_pills_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_row_pills_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_row_pills_layer)

	_front_row_pill = Button.new()
	_front_row_pill.name = "FrontRowPill"
	_front_row_pill.text = "◎ FRONT ROW"
	_front_row_pill.custom_minimum_size = Vector2(114, 32)
	_front_row_pill.add_theme_font_size_override("font_size", 11)
	_style_starlight_btn(_front_row_pill, true, COL_CYAN)
	_front_row_pill.pressed.connect(func() -> void: row_selected.emit("front", true))
	_front_row_pill.visible = false
	_row_pills_layer.add_child(_front_row_pill)

	_back_row_pill = Button.new()
	_back_row_pill.name = "BackRowPill"
	_back_row_pill.text = "◎ BACK ROW"
	_back_row_pill.custom_minimum_size = Vector2(114, 32)
	_back_row_pill.add_theme_font_size_override("font_size", 11)
	_style_starlight_btn(_back_row_pill, false, COL_CYAN)
	_back_row_pill.pressed.connect(func() -> void: row_selected.emit("back", true))
	_back_row_pill.visible = false
	_row_pills_layer.add_child(_back_row_pill)

	# === TOP BAR (Starlight Ink Slabs — Straight Top + Torn Bottom) ===
	_top_bar = HBoxContainer.new()
	_top_bar.name = "TopBar"
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_left = 14
	_top_bar.offset_right = -14
	_top_bar.offset_top = 8
	_top_bar.offset_bottom = 52
	_top_bar.add_theme_constant_override("separation", 10)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_top_bar)

	var title_p := _make_ink_panel(14, 6, 4.0, true)
	_top_bar.add_child(title_p)
	var title_hb := HBoxContainer.new()
	title_hb.add_theme_constant_override("separation", 6)
	title_p.add_child(title_hb)
	title_hb.add_child(PrototypeUIThemeKit.PrototypeSheriffStar.new(14.0, COL_BRASS))
	_round_label = Label.new()
	_round_label.text = "ANSIBLE // SWARM STAGING"
	_round_label.add_theme_color_override("font_color", COL_CREAM)
	_round_label.add_theme_font_size_override("font_size", 12)
	title_hb.add_child(_round_label)

	var dispatch_p := _make_ink_panel(14, 6, 4.0, true)
	dispatch_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_bar.add_child(dispatch_p)
	_dispatch_label = Label.new()
	_dispatch_label.text = "SELECT A TARGET MODE [1–5] · TAP 3D ENEMIES OR DRAG TO ADJUST CAMERA"
	_dispatch_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dispatch_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dispatch_label.add_theme_color_override("font_color", COL_ASH)
	_dispatch_label.add_theme_font_size_override("font_size", 11)
	_dispatch_label.clip_text = true
	dispatch_p.add_child(_dispatch_label)

	var cam_p := _make_ink_panel(12, 6, 4.0, true)
	_top_bar.add_child(cam_p)
	_cam_badge = Label.new()
	_cam_badge.text = "[A] CAM // 3/4 WIDE"
	_cam_badge.add_theme_color_override("font_color", COL_CYAN)
	_cam_badge.add_theme_font_size_override("font_size", 11)
	cam_p.add_child(_cam_badge)

	# === BOTTOM-LEFT: STARLIGHT INK COMMAND DECK (5 TARGET-MODE SKILLS + COMMIT CTA) ===
	_command_panel = _make_ink_panel(14, 10, 5.2, true)
	_command_panel.name = "StarlightCommandDeck"
	_root.add_child(_command_panel)

	var cmd_vb := VBoxContainer.new()
	cmd_vb.add_theme_constant_override("separation", 6)
	_command_panel.add_child(cmd_vb)

	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 10)
	cmd_vb.add_child(hdr_hb)

	_actor_hdr = Label.new()
	_actor_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actor_hdr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_actor_hdr.text = "VEGA VANCE · GUNSLINGER"
	_actor_hdr.add_theme_color_override("font_color", COL_CREAM)
	_actor_hdr.add_theme_font_size_override("font_size", 13)
	hdr_hb.add_child(_actor_hdr)

	# Authentic Starlight Ink Revolver Cylinder AP Gauge!
	var cyl := PrototypeUIThemeKit.PrototypeCylinderAP.new(COL_CYAN, true)
	cyl.set_ap(4, 5)
	_cylinder_gauge = cyl
	hdr_hb.add_child(_cylinder_gauge)

	_fire_btn = PrototypeUIThemeKit.make_action_button(C2_KEY, "COMMIT [ENTER]", Vector2(128, 30), 11, true)
	_fire_btn.name = "CommitActionButton"
	_fire_btn.pressed.connect(func() -> void:
		_fire_btn.play_tactile_click()
		confirm_action_pressed.emit()
	)
	hdr_hb.add_child(_fire_btn)

	cmd_vb.add_child(PrototypeUIThemeKit.make_hairline())

	var skill_row := HBoxContainer.new()
	skill_row.add_theme_constant_override("separation", 5)
	cmd_vb.add_child(skill_row)

	for i in range(PrototypeSwarmVariants.TARGET_SKILLS.size()):
		var sk: Dictionary = PrototypeSwarmVariants.TARGET_SKILLS[i]
		var btn := Button.new()
		btn.name = "TargetModeSkill_%d" % i
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 34)
		btn.add_theme_font_size_override("font_size", 11)
		btn.text = "[%d] %s" % [i + 1, String(sk["mode_label"]).to_upper()]
		var sid := String(sk["id"])
		btn.pressed.connect(func() -> void: skill_selected.emit(sid))
		_style_starlight_btn(btn, false, COL_CYAN)
		skill_row.add_child(btn)
		_skill_buttons.append(btn)

	_skill_desc = Label.new()
	_skill_desc.text = ""
	_skill_desc.add_theme_color_override("font_color", COL_ASH)
	_skill_desc.add_theme_font_size_override("font_size", 11)
	_skill_desc.clip_text = true
	cmd_vb.add_child(_skill_desc)

	# === VARIANT B: DEDICATED 2-ROW TACTICAL TARGET ROSTER DOCK (STARLIGHT INK SLAB) ===
	_roster_dock_panel = _make_ink_panel(14, 10, 5.2, true)
	_roster_dock_panel.name = "VariantBRosterDock"
	_roster_dock_panel.visible = false
	_root.add_child(_roster_dock_panel)

	var dock_vb := VBoxContainer.new()
	dock_vb.add_theme_constant_override("separation", 5)
	_roster_dock_panel.add_child(dock_vb)

	var dock_title := Label.new()
	dock_title.text = "2-ROW TARGET DOCK · TAP OR DRAG-SCRUB"
	dock_title.add_theme_color_override("font_color", COL_ASH)
	dock_title.add_theme_font_size_override("font_size", 10)
	dock_vb.add_child(dock_title)
	dock_vb.add_child(PrototypeUIThemeKit.make_hairline())

	var cols_hb := HBoxContainer.new()
	cols_hb.add_theme_constant_override("separation", 8)
	dock_vb.add_child(cols_hb)

	var front_wrap := VBoxContainer.new()
	front_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	front_wrap.add_theme_constant_override("separation", 4)
	cols_hb.add_child(front_wrap)

	_front_hdr_btn = Button.new()
	_front_hdr_btn.text = "FRONT ROW"
	_front_hdr_btn.custom_minimum_size = Vector2(0, 24)
	_front_hdr_btn.add_theme_font_size_override("font_size", 10)
	_style_starlight_btn(_front_hdr_btn, false, COL_CYAN)
	_front_hdr_btn.pressed.connect(func() -> void: row_selected.emit("front", false))
	front_wrap.add_child(_front_hdr_btn)

	_front_col = VBoxContainer.new()
	_front_col.add_theme_constant_override("separation", 4)
	front_wrap.add_child(_front_col)

	var back_wrap := VBoxContainer.new()
	back_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_wrap.add_theme_constant_override("separation", 4)
	cols_hb.add_child(back_wrap)

	_back_hdr_btn = Button.new()
	_back_hdr_btn.text = "BACK ROW"
	_back_hdr_btn.custom_minimum_size = Vector2(0, 24)
	_back_hdr_btn.add_theme_font_size_override("font_size", 10)
	_style_starlight_btn(_back_hdr_btn, false, COL_CYAN)
	_back_hdr_btn.pressed.connect(func() -> void: row_selected.emit("back", false))
	back_wrap.add_child(_back_hdr_btn)

	_back_col = VBoxContainer.new()
	_back_col.add_theme_constant_override("separation", 4)
	back_wrap.add_child(_back_col)

	# === VARIANT A & C: TARGET TELEMETRY RIBBON + RIGHT-THUMB HELPER & CAM NUDGE PAD ===
	_telemetry_ribbon = _make_ink_panel(12, 5, 3.6, true)
	_telemetry_ribbon.name = "StarlightTelemetryRibbon"
	_telemetry_ribbon.visible = false
	_root.add_child(_telemetry_ribbon)

	_telemetry_ribbon_label = Label.new()
	_telemetry_ribbon_label.text = "TARGET TELEMETRY"
	_telemetry_ribbon_label.add_theme_color_override("font_color", COL_CYAN)
	_telemetry_ribbon_label.add_theme_font_size_override("font_size", 11)
	_telemetry_ribbon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_telemetry_ribbon.add_child(_telemetry_ribbon_label)

	_scrub_pad_panel = _make_ink_panel(12, 8, 5.0, true)
	_scrub_pad_panel.name = "StarlightTargetHelperPad"
	_scrub_pad_panel.visible = false
	_root.add_child(_scrub_pad_panel)

	var scrub_vb := VBoxContainer.new()
	scrub_vb.add_theme_constant_override("separation", 5)
	_scrub_pad_panel.add_child(scrub_vb)

	var scrub_lbl := Label.new()
	scrub_lbl.text = "AIM HELPER · CAM ANGLE (DRAG ARENA / RMB)"
	scrub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scrub_lbl.add_theme_color_override("font_color", COL_ASH)
	scrub_lbl.add_theme_font_size_override("font_size", 9)
	scrub_vb.add_child(scrub_lbl)

	scrub_vb.add_child(PrototypeUIThemeKit.make_hairline())

	var scrub_row := HBoxContainer.new()
	scrub_row.add_theme_constant_override("separation", 5)
	scrub_vb.add_child(scrub_row)

	var prev_btn := Button.new()
	prev_btn.text = "◀ PREV"
	prev_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_btn.custom_minimum_size = Vector2(68, 36)
	prev_btn.add_theme_font_size_override("font_size", 11)
	_style_starlight_btn(prev_btn, false, COL_CYAN)
	prev_btn.pressed.connect(func() -> void: cycle_target_requested.emit(-1))
	scrub_row.add_child(prev_btn)

	var flip_btn := Button.new()
	flip_btn.text = "ROW ⇅"
	flip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flip_btn.custom_minimum_size = Vector2(68, 36)
	flip_btn.add_theme_font_size_override("font_size", 11)
	_style_starlight_btn(flip_btn, false, COL_CYAN)
	flip_btn.pressed.connect(func() -> void:
		var cur_r := String(_cached_preview.get("row", "front"))
		row_selected.emit("back" if cur_r == "front" else "front", false)
	)
	scrub_row.add_child(flip_btn)

	var next_btn := Button.new()
	next_btn.text = "NEXT ▶"
	next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_btn.custom_minimum_size = Vector2(68, 36)
	next_btn.add_theme_font_size_override("font_size", 11)
	_style_starlight_btn(next_btn, false, COL_CYAN)
	next_btn.pressed.connect(func() -> void: cycle_target_requested.emit(1))
	scrub_row.add_child(next_btn)

	# Camera angle nudge strip (helps 3D-tapping Back Row!)
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 5)
	scrub_vb.add_child(cam_row)

	var cam_l := Button.new()
	cam_l.text = "↶ [Q]"
	cam_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cam_l.custom_minimum_size = Vector2(54, 28)
	cam_l.add_theme_font_size_override("font_size", 10)
	_style_starlight_btn(cam_l, false, COL_CYAN)
	cam_l.pressed.connect(func() -> void: camera_nudge_requested.emit(-10.0, 0.0))
	cam_row.add_child(cam_l)

	_high_angle_btn = Button.new()
	_high_angle_btn.text = "HIGH ↑ [T]"
	_high_angle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_high_angle_btn.custom_minimum_size = Vector2(88, 28)
	_high_angle_btn.add_theme_font_size_override("font_size", 10)
	_style_starlight_btn(_high_angle_btn, false, COL_CYAN)
	_high_angle_btn.pressed.connect(func() -> void: camera_high_angle_toggled.emit())
	cam_row.add_child(_high_angle_btn)

	var cam_r := Button.new()
	cam_r.text = "[E] ↷"
	cam_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cam_r.custom_minimum_size = Vector2(54, 28)
	cam_r.add_theme_font_size_override("font_size", 10)
	_style_starlight_btn(cam_r, false, COL_CYAN)
	cam_r.pressed.connect(func() -> void: camera_nudge_requested.emit(10.0, 0.0))
	cam_row.add_child(cam_r)

	var cam_rst := Button.new()
	cam_rst.text = "↺"
	cam_rst.custom_minimum_size = Vector2(30, 28)
	cam_rst.add_theme_font_size_override("font_size", 11)
	_style_starlight_btn(cam_rst, false, COL_CREAM)
	cam_rst.pressed.connect(func() -> void: camera_nudge_reset_requested.emit())
	cam_row.add_child(cam_rst)

	# === PERSISTENT SQUAD ROSTER SLAB (STARLIGHT INK + QUIET BRASS STAR) ===
	_squad_panel = _make_ink_panel(12, 8, 4.8, true)
	_squad_panel.name = "StarlightSquadPanel"
	_root.add_child(_squad_panel)

	var sq_vb := VBoxContainer.new()
	sq_vb.add_theme_constant_override("separation", 4)
	_squad_panel.add_child(sq_vb)

	var sq_hdr_hb := HBoxContainer.new()
	sq_hdr_hb.add_theme_constant_override("separation", 6)
	sq_vb.add_child(sq_hdr_hb)
	sq_hdr_hb.add_child(PrototypeUIThemeKit.PrototypeSheriffStar.new(12.0, COL_BRASS))
	var sq_hdr := Label.new()
	sq_hdr.text = "DRIFTER SQUAD (3+1)"
	sq_hdr.add_theme_color_override("font_color", COL_ASH)
	sq_hdr.add_theme_font_size_override("font_size", 10)
	sq_hdr_hb.add_child(sq_hdr)

	sq_vb.add_child(PrototypeUIThemeKit.make_hairline())

	_squad_list = VBoxContainer.new()
	_squad_list.add_theme_constant_override("separation", 4)
	sq_vb.add_child(_squad_list)

	# === VARIANT C MAGNETIC DRAG RETICLE OVERLAY ===
	_drag_reticle_layer = Control.new()
	_drag_reticle_layer.name = "DragReticleLayer"
	_drag_reticle_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drag_reticle_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_drag_reticle_layer)

	_drag_crosshair = PanelContainer.new()
	_drag_crosshair.custom_minimum_size = Vector2(96, 28)
	_drag_crosshair.add_theme_stylebox_override("panel", _make_flat_chip(COL_CYAN, COL_INK_BG, 1, 2))
	_drag_crosshair.visible = false
	_drag_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_reticle_layer.add_child(_drag_crosshair)

	_drag_crosshair_label = Label.new()
	_drag_crosshair_label.text = "◎ LOCK"
	_drag_crosshair_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drag_crosshair_label.add_theme_color_override("font_color", COL_CYAN)
	_drag_crosshair_label.add_theme_font_size_override("font_size", 11)
	_drag_crosshair.add_child(_drag_crosshair_label)

	# Floating damage/status popups
	_popups_layer = Control.new()
	_popups_layer.name = "PopupsLayer"
	_popups_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_popups_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_popups_layer)


func set_camera_label(label: String) -> void:
	if _cam_badge != null:
		_cam_badge.text = label


func set_dispatch(msg: String) -> void:
	if _dispatch_label != null:
		_dispatch_label.text = msg


func _apply_responsive_layout() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var win := get_window()
	if win != null:
		var phys := DisplayServer.window_get_size()
		var desired_scale := 1.0
		if phys.x < phys.y:
			desired_scale = 1.85
		elif phys.y <= 480:
			desired_scale = 1.15
		if absf(win.content_scale_factor - desired_scale) > 0.05:
			win.content_scale_factor = desired_scale
			_last_viewport_size = Vector2.ZERO

	var sz := vp.get_visible_rect().size
	if sz == _last_viewport_size and _last_viewport_size != Vector2.ZERO:
		return
	_last_viewport_size = sz
	var is_portrait := sz.x < sz.y
	var is_compact_land := (not is_portrait) and (sz.y < 520.0)

	var bot_margin := 52.0

	if is_portrait:
		_command_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_command_panel.offset_left = 10
		_command_panel.offset_right = -10
		_command_panel.offset_bottom = -bot_margin
		_command_panel.offset_top = -bot_margin - 128

		_squad_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_squad_panel.offset_left = 10
		_squad_panel.offset_right = 220
		_squad_panel.offset_top = 58
		_squad_panel.offset_bottom = 186

		_roster_dock_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_roster_dock_panel.offset_left = 10
		_roster_dock_panel.offset_right = -10
		_roster_dock_panel.offset_bottom = -bot_margin - 134
		_roster_dock_panel.offset_top = -bot_margin - 332

		_scrub_pad_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_scrub_pad_panel.offset_left = 10
		_scrub_pad_panel.offset_right = -10
		_scrub_pad_panel.offset_bottom = -bot_margin - 134
		_scrub_pad_panel.offset_top = -bot_margin - 246

		_telemetry_ribbon.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_telemetry_ribbon.offset_left = 10
		_telemetry_ribbon.offset_right = -10
		_telemetry_ribbon.offset_bottom = -bot_margin - 252
		_telemetry_ribbon.offset_top = -bot_margin - 284
	else:
		var cmd_w := 480.0 if is_compact_land else 560.0
		var cmd_h := 116.0 if is_compact_land else 128.0
		_command_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_command_panel.offset_left = 14
		_command_panel.offset_right = 14 + cmd_w
		_command_panel.offset_bottom = -bot_margin
		_command_panel.offset_top = -bot_margin - cmd_h

		var sq_w := 215.0 if is_compact_land else 248.0
		_squad_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_squad_panel.offset_left = 14
		_squad_panel.offset_right = 14 + sq_w
		_squad_panel.offset_top = 58
		_squad_panel.offset_bottom = 178 if is_compact_land else 204

		var dock_w := 365.0 if is_compact_land else 435.0
		var dock_h := 184.0 if is_compact_land else 226.0
		_roster_dock_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_roster_dock_panel.offset_right = -14
		_roster_dock_panel.offset_left = -14 - dock_w
		_roster_dock_panel.offset_bottom = -bot_margin
		_roster_dock_panel.offset_top = -bot_margin - dock_h

		_scrub_pad_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_scrub_pad_panel.offset_right = -14
		_scrub_pad_panel.offset_left = -292
		_scrub_pad_panel.offset_bottom = -bot_margin
		_scrub_pad_panel.offset_top = -bot_margin - 118

		_telemetry_ribbon.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_telemetry_ribbon.offset_left = 14
		_telemetry_ribbon.offset_right = 14 + cmd_w
		_telemetry_ribbon.offset_bottom = -bot_margin - cmd_h - 6
		_telemetry_ribbon.offset_top = -bot_margin - cmd_h - 36


func refresh_ui(
	variant: String,
	formation_key: String,
	players: Array,
	enemies: Array,
	selected_skill: Dictionary,
	preview: Dictionary,
	intents_enabled: bool
) -> void:
	active_variant = variant
	show_intents = intents_enabled
	_cached_players = players
	_cached_enemies = enemies
	_cached_skill = selected_skill
	_cached_preview = preview
	_last_viewport_size = Vector2.ZERO
	_apply_responsive_layout()

	var f_count := 0
	var b_count := 0
	for e in enemies:
		if bool(e.get("alive", true)):
			if String(e.get("row", "front")) == "back":
				b_count += 1
			else:
				f_count += 1

	_round_label.text = "%s (%dF/%dB) · VAR %s" % [formation_key.to_upper(), f_count, b_count, variant]

	# Highlight active target-mode skill button using Starlight Ink solid cyan inversion!
	var sel_sid := String(selected_skill.get("id", ""))
	for i in range(_skill_buttons.size()):
		var sk: Dictionary = PrototypeSwarmVariants.TARGET_SKILLS[i]
		var btn := _skill_buttons[i]
		var is_sel := String(sk["id"]) == sel_sid
		_style_starlight_btn(btn, is_sel, COL_CYAN)
	_skill_desc.text = String(selected_skill.get("description", ""))

	# Determine which Drifters have an incoming enemy PendingIntent locked onto them
	var threatened_map: Dictionary = {} # player_id -> "single" | "all"
	if intents_enabled:
		for e in enemies:
			if not bool(e.get("alive", true)):
				continue
			var intent: Dictionary = e.get("pending_intent", {})
			if bool(intent.get("active", false)):
				var t_ids: Array = intent.get("locked_target_ids", [])
				var kind := "all" if t_ids.size() > 1 else "single"
				for pid in t_ids:
					var spid := String(pid)
					if not threatened_map.has(spid) or kind == "single":
						threatened_map[spid] = kind

	# Rebuild calm monochrome Squad Roster rows (with incoming enemy-target pills on threatened Drifters!)
	for c in _squad_list.get_children():
		c.queue_free()
	for p in players:
		var pid := String(p["id"])
		var threat_kind := String(threatened_map.get(pid, ""))
		var row_vb := VBoxContainer.new()
		row_vb.add_theme_constant_override("separation", 2)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		row_vb.add_child(hb)

		var n_lbl := Label.new()
		n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var prefix := "▶ " if pid == "drifter_vega" else ""
		n_lbl.text = "%s%s" % [prefix, String(p["short"])]
		n_lbl.add_theme_color_override("font_color", COL_CYAN if pid == "drifter_vega" else (COL_BRASS if bool(p.get("is_guest", false)) else COL_CREAM))
		n_lbl.add_theme_font_size_override("font_size", 10)
		hb.add_child(n_lbl)

		if threat_kind != "":
			var warn_pill := PanelContainer.new()
			warn_pill.add_theme_stylebox_override("panel", _make_flat_chip(COL_CRIMSON, Color(0.24, 0.05, 0.07, 0.92), 1, 2))
			var wl := Label.new()
			wl.text = "⚠ TARGETED" if threat_kind == "single" else "⚠ AOE IN"
			wl.add_theme_color_override("font_color", COL_CRIMSON)
			wl.add_theme_font_size_override("font_size", 8)
			warn_pill.add_child(wl)
			hb.add_child(warn_pill)

		var hp_lbl := Label.new()
		var sh := int(p.get("shield", 0))
		hp_lbl.text = "%d/%d%s" % [int(p["hp"]), int(p["max_hp"]), (" +%d" % sh) if sh > 0 else ""]
		hp_lbl.add_theme_color_override("font_color", COL_CYAN if sh > 0 else COL_ASH)
		hp_lbl.add_theme_font_size_override("font_size", 10)
		hb.add_child(hp_lbl)

		# Calm RDR2-style thin monochrome HP bar
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 4)
		bar.max_value = int(p["max_hp"])
		bar.value = int(p["hp"])
		bar.show_percentage = false
		var fill := StyleBoxFlat.new()
		fill.bg_color = COL_CYAN if sh > 0 else COL_HP_CALM
		bar.add_theme_stylebox_override("fill", fill)
		row_vb.add_child(bar)

		_squad_list.add_child(row_vb)

	# Toggle variant-specific chrome
	_roster_dock_panel.visible = (variant == "B")
	_scrub_pad_panel.visible = (variant == "A" or variant == "C")
	_telemetry_ribbon.visible = (variant == "A" or variant == "C")
	var tmode := String(preview.get("mode", "single_enemy"))
	_front_row_pill.visible = (variant == "A" and tmode == "row" and f_count > 0)
	_back_row_pill.visible = (variant == "A" and tmode == "row" and b_count > 0)
	if variant == "A" and tmode == "row":
		var sel_row := String(preview.get("row", "front"))
		_style_starlight_btn(_front_row_pill, sel_row == "front", COL_CYAN)
		_style_starlight_btn(_back_row_pill, sel_row == "back", COL_CYAN)

	if variant == "B":
		_rebuild_variant_b_dock(enemies, preview, intents_enabled)

	if variant == "A" or variant == "C":
		_update_telemetry_ribbon(enemies, preview, selected_skill, intents_enabled)

	_rebuild_enemy_plates(variant, enemies, preview, intents_enabled)


func _rebuild_variant_b_dock(enemies: Array, preview: Dictionary, intents_enabled: bool) -> void:
	for c in _front_col.get_children():
		c.queue_free()
	for c in _back_col.get_children():
		c.queue_free()
	_roster_chips.clear()

	var mode := String(preview.get("mode", "single_enemy"))
	var primary_ids: Array = preview.get("primary", [])
	var secondary_ids: Array = preview.get("secondary", [])
	var sel_row := String(preview.get("row", "front"))

	_style_starlight_btn(_front_hdr_btn, mode == "row" and sel_row == "front", COL_CYAN)
	_style_starlight_btn(_back_hdr_btn, mode == "row" and sel_row == "back", COL_CYAN)

	var living_count := 0
	for e in enemies:
		if bool(e.get("alive", true)):
			living_count += 1

	for e in enemies:
		if not bool(e.get("alive", true)):
			continue
		var eid := String(e["id"])
		var row_name := String(e.get("row", "front"))
		var is_prim := primary_ids.has(eid)
		var is_sec := secondary_ids.has(eid)
		var intent: Dictionary = e.get("pending_intent", {})
		var has_intent := intents_enabled and bool(intent.get("active", false))

		var chip := Button.new()
		chip.name = "RosterChip_" + eid
		chip.custom_minimum_size = Vector2(0, 34)
		chip.alignment = HORIZONTAL_ALIGNMENT_LEFT
		chip.add_theme_font_size_override("font_size", 10)

		var tag := ""
		if mode == "ricochet" and is_prim:
			var pct := int(round(100.0 / maxf(1.0, float(living_count))))
			tag = " [~%d%%×4]" % pct
			_style_starlight_btn(chip, true, COL_CYAN)
		elif is_prim:
			tag = " [LOCK]" if mode == "single_enemy" else (" [PRIM]" if mode == "splash" else " [HIT]")
			_style_starlight_btn(chip, true, COL_CYAN)
		elif is_sec:
			tag = " [+SPLASH]"
			_style_starlight_btn(chip, false, COL_ORANGE, COL_ORANGE)
		elif has_intent:
			_style_starlight_btn(chip, false, COL_CRIMSON, COL_CRIMSON)
		else:
			_style_starlight_btn(chip, false, COL_CYAN)

		var intent_flag := " ⚠" if has_intent else ""
		var sh := int(e.get("shield", 0))
		var sh_str := (" +%dS" % sh) if sh > 0 else ""
		chip.text = "%s%s  %d/%d%s%s" % [String(e["short"]), intent_flag, int(e["hp"]), int(e["max_hp"]), sh_str, tag]

		var captured_id := eid
		var captured_row := row_name
		chip.pressed.connect(func() -> void:
			if mode == "row":
				row_selected.emit(captured_row, false)
			else:
				target_selected.emit(captured_id, false)
		)
		chip.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
				_is_scrubbing_dock = ev.pressed
		)
		chip.mouse_entered.connect(func() -> void:
			if _is_scrubbing_dock:
				if mode == "row":
					row_selected.emit(captured_row, false)
				else:
					target_selected.emit(captured_id, false)
		)

		if row_name == "back":
			_back_col.add_child(chip)
		else:
			_front_col.add_child(chip)
		_roster_chips[eid] = chip


func _update_telemetry_ribbon(enemies: Array, preview: Dictionary, selected_skill: Dictionary, intents_enabled: bool) -> void:
	var mode := String(preview.get("mode", "single_enemy"))
	var primary_ids: Array = preview.get("primary", [])
	var secondary_ids: Array = preview.get("secondary", [])
	var is_interrupt := bool(selected_skill.get("is_interrupt", false))

	var p_names: PackedStringArray = []
	var s_names: PackedStringArray = []
	var intent_hits: int = 0

	for e in enemies:
		var eid := String(e["id"])
		var has_i := intents_enabled and bool(e.get("pending_intent", {}).get("active", false))
		if primary_ids.has(eid):
			p_names.append(String(e["short"]))
			if has_i:
				intent_hits += 1
		elif secondary_ids.has(eid):
			s_names.append(String(e["short"]))
			if has_i:
				intent_hits += 1

	var msg := ""
	match mode:
		"single_enemy":
			msg = "LOCK: %s" % (", ".join(p_names))
		"splash":
			msg = "PRIMARY: %s  ·  SPLASH: %s" % [", ".join(p_names), (", ".join(s_names) if not s_names.is_empty() else "NONE")]
		"row":
			msg = "%s ROW (%d TARGETS): %s" % [String(preview.get("row", "front")).to_upper(), p_names.size(), ", ".join(p_names)]
		"all_enemies":
			msg = "ALL-SWARM: %d LIVING ENEMIES LOCKED" % p_names.size()
		"ricochet":
			msg = "RICOCHET: 4 BOUNCES ACROSS %d FOES (~%d%% EACH)" % [p_names.size(), int(round(100.0 / maxf(1.0, float(p_names.size()))))]

	if intent_hits > 0:
		msg += "  ·  ⚡ %d INTENT BREAKABLE" % intent_hits if is_interrupt else "  ·  ⚠ %d WINDING UP" % intent_hits
	_telemetry_ribbon_label.text = msg


func _rebuild_enemy_plates(variant: String, enemies: Array, preview: Dictionary, intents_enabled: bool) -> void:
	for c in _plates_layer.get_children():
		c.queue_free()
	_enemy_plates.clear()

	var mode := String(preview.get("mode", "single_enemy"))
	var primary_ids: Array = preview.get("primary", [])
	var secondary_ids: Array = preview.get("secondary", [])

	for e in enemies:
		if not bool(e.get("alive", true)):
			continue
		var eid := String(e["id"])
		var is_prim := primary_ids.has(eid)
		var is_sec := secondary_ids.has(eid)
		var intent: Dictionary = e.get("pending_intent", {})
		var has_intent := intents_enabled and bool(intent.get("active", false))

		if variant == "B":
			continue

		var plate := PanelContainer.new()
		plate.name = "EnemyPlate_" + eid
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE

		if variant == "A":
			var is_multi_mode := mode in ["row", "all_enemies", "ricochet"]
			var expanded := has_intent or ((is_prim or is_sec) and not is_multi_mode)
			var border := COL_CYAN if is_prim else (COL_ORANGE if is_sec else (COL_CRIMSON if has_intent else Color(0.84, 0.86, 0.88, 0.22)))
			plate.add_theme_stylebox_override("panel", _make_flat_chip(border, COL_INK_BG if expanded else Color(0.055, 0.050, 0.065, 0.78), 2 if is_prim else 1, 2))
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 2)
			plate.add_child(vb)

			if expanded:
				var top_lbl := Label.new()
				var badge := "◎ " if is_prim else ("◈ +SPLASH " if is_sec else "")
				top_lbl.text = "%s%s" % [badge, String(e["short"])]
				top_lbl.add_theme_color_override("font_color", COL_CYAN if is_prim else (COL_ORANGE if is_sec else COL_CREAM))
				top_lbl.add_theme_font_size_override("font_size", 10)
				vb.add_child(top_lbl)

			var bar := ProgressBar.new()
			bar.custom_minimum_size = Vector2(94 if expanded else 52, 5 if expanded else 4)
			bar.max_value = int(e["max_hp"])
			bar.value = int(e["hp"])
			bar.show_percentage = false
			var fill := StyleBoxFlat.new()
			fill.bg_color = COL_CYAN if is_prim else PrototypeUIThemeKit.COL_ENEMY_CALM
			bar.add_theme_stylebox_override("fill", fill)
			vb.add_child(bar)

			if expanded and has_intent:
				var i_lbl := Label.new()
				var locked_arr: Array = intent.get("locked_target_ids", [])
				var tgt_tag := "ALL" if locked_arr.size() > 1 else _lookup_player_short(String(locked_arr[0]) if not locked_arr.is_empty() else "")
				var is_brk := bool(_cached_skill.get("is_interrupt", false)) and (is_prim or is_sec)
				i_lbl.text = "%s %s → %s" % ["⚡ BREAK:" if is_brk else "⚠", String(intent.get("skill_name", "INTENT")).to_upper(), tgt_tag]
				i_lbl.add_theme_color_override("font_color", COL_CYAN if is_brk else COL_CRIMSON)
				i_lbl.add_theme_font_size_override("font_size", 9)
				vb.add_child(i_lbl)

		elif variant == "C":
			var border := COL_CYAN if is_prim else (COL_ORANGE if is_sec else (COL_CRIMSON if has_intent else Color(0.84, 0.86, 0.88, 0.24)))
			plate.add_theme_stylebox_override("panel", _make_flat_chip(border, COL_INK_BG, 2 if is_prim else 1, 2))
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 4)
			plate.add_child(hb)

			if has_intent:
				var bang := Label.new()
				bang.text = "⚠!"
				bang.add_theme_color_override("font_color", COL_CRIMSON)
				bang.add_theme_font_size_override("font_size", 10)
				hb.add_child(bang)

			var hp_l := Label.new()
			hp_l.text = "%d" % int(e["hp"])
			hp_l.add_theme_color_override("font_color", COL_CYAN if is_prim else (COL_ORANGE if is_sec else COL_CREAM))
			hp_l.add_theme_font_size_override("font_size", 10)
			hb.add_child(hp_l)

		_plates_layer.add_child(plate)
		_enemy_plates[eid] = plate


# ============================================================================
# Live 3D -> 2D Projection & Screen-Space Overlap Telemetry Metric
# ============================================================================

func update_projections(camera: Camera3D, actors: Dictionary) -> Dictionary:
	_cached_camera = camera
	_cached_actors = actors
	_projected_enemy_centers.clear()
	_apply_responsive_layout()

	if camera == null:
		return {"min_sep_px": 0.0, "overlap_pairs": 0}

	var front_pts: Array[Vector2] = []
	var back_pts: Array[Vector2] = []
	var all_enemy_pts: Array[Vector2] = []

	for e in _cached_enemies:
		if not bool(e.get("alive", true)):
			continue
		var eid := String(e["id"])
		if not actors.has(eid):
			continue
		var actor: DrifterActor3D = actors[eid]
		var torso_w := actor.home_position + Vector3(0.0, 1.15, 0.0)
		var head_w := actor.home_position + Vector3(0.0, 2.38, 0.0)
		if camera.is_position_behind(torso_w):
			if _enemy_plates.has(eid):
				(_enemy_plates[eid] as Control).visible = false
			continue

		var torso_s := camera.unproject_position(torso_w)
		var head_s := camera.unproject_position(head_w)
		_projected_enemy_centers[eid] = torso_s
		all_enemy_pts.append(torso_s)
		if String(e.get("row", "front")) == "back":
			back_pts.append(head_s)
		else:
			front_pts.append(head_s)

		if _enemy_plates.has(eid):
			var plate: Control = _enemy_plates[eid]
			plate.visible = true
			plate.position = head_s - Vector2(plate.size.x * 0.5, plate.size.y + 4.0)

	if _front_row_pill.visible and not front_pts.is_empty():
		var avg_f := _avg_vec2(front_pts)
		_front_row_pill.position = Vector2(avg_f.x - _front_row_pill.size.x * 0.5, maxf(64.0, avg_f.y - 62.0))
	if _back_row_pill.visible and not back_pts.is_empty():
		var avg_b := _avg_vec2(back_pts)
		_back_row_pill.position = Vector2(avg_b.x - _back_row_pill.size.x * 0.5, maxf(64.0, avg_b.y - 62.0))

	var min_sep := 9999.0
	var overlap_pairs := 0
	for i in range(all_enemy_pts.size()):
		for j in range(i + 1, all_enemy_pts.size()):
			var d := all_enemy_pts[i].distance_to(all_enemy_pts[j])
			if d < min_sep:
				min_sep = d
			if d < 54.0:
				overlap_pairs += 1
	if all_enemy_pts.size() <= 1:
		min_sep = 999.0

	return {
		"min_sep_px": min_sep,
		"overlap_pairs": overlap_pairs,
	}


func _lookup_player_short(pid: String) -> String:
	for p in _cached_players:
		if String(p["id"]) == pid:
			return String(p["short"])
	return "SQUAD"


func _avg_vec2(arr: Array[Vector2]) -> Vector2:
	var sum := Vector2.ZERO
	for v in arr:
		sum += v
	return sum / maxf(1.0, float(arr.size()))


# ============================================================================
# Touch / Pointer Input Handling
# ============================================================================

func _find_nearest_enemy(screen_pos: Vector2, max_radius: float) -> Dictionary:
	var best_id := ""
	var best_row := "front"
	var best_dist := max_radius
	for e in _cached_enemies:
		if not bool(e.get("alive", true)):
			continue
		var eid := String(e["id"])
		if not _projected_enemy_centers.has(eid):
			continue
		var d := screen_pos.distance_to(_projected_enemy_centers[eid] as Vector2)
		if d < best_dist:
			best_dist = d
			best_id = eid
			best_row = String(e.get("row", "front"))
	return {"id": best_id, "row": best_row, "dist": best_dist}


func set_high_angle_indicator(active: bool) -> void:
	_high_angle_active = active
	if _high_angle_btn != null:
		_high_angle_btn.text = "HIGH: ON [T]" if active else "HIGH ↑ [T]"
		_style_starlight_btn(_high_angle_btn, active, COL_CYAN)


func _on_arena_gui_input(event: InputEvent) -> void:
	var tmode := String(_cached_preview.get("mode", "single_enemy"))

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_is_orbiting_cam = mb.pressed
			_last_drag_pos = mb.position
			return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press_start_pos = mb.position
				_last_drag_pos = mb.position
				_press_was_left = true
				_press_dragged_cam = false
				if active_variant == "C":
					_is_dragging_aim = true
					_drag_screen_pos = mb.position
					drag_aim_started.emit()
					_update_drag_reticle(mb.position)
			else:
				if _is_dragging_aim:
					_is_dragging_aim = false
					_drag_crosshair.visible = false
					drag_aim_ended.emit()
				elif _press_was_left and not _press_dragged_cam:
					var hit := _find_nearest_enemy(mb.position, 88.0 if active_variant == "A" else 68.0)
					if String(hit["id"]) != "":
						var confirm_same := (active_variant == "A")
						if tmode == "row":
							row_selected.emit(String(hit["row"]), confirm_same)
						elif tmode == "all_enemies" or tmode == "ricochet":
							if confirm_same:
								confirm_action_pressed.emit()
						else:
							target_selected.emit(String(hit["id"]), confirm_same)
				_press_was_left = false
				_press_dragged_cam = false

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _is_orbiting_cam:
			var d := mm.position - _last_drag_pos
			_last_drag_pos = mm.position
			camera_nudge_requested.emit(-d.x * 0.14, d.y * 0.015)
			return
		if _is_dragging_aim and active_variant == "C":
			_drag_screen_pos = mm.position
			_update_drag_reticle(mm.position)
			return
		if _press_was_left and active_variant != "C":
			if not _press_dragged_cam and mm.position.distance_to(_press_start_pos) > 14.0:
				_press_dragged_cam = true
			if _press_dragged_cam:
				var d := mm.position - _last_drag_pos
				_last_drag_pos = mm.position
				camera_nudge_requested.emit(-d.x * 0.14, d.y * 0.015)


func _update_drag_reticle(pos: Vector2) -> void:
	var hit := _find_nearest_enemy(pos, 180.0)
	_drag_crosshair.visible = true
	if String(hit["id"]) != "":
		var snapped_pos: Vector2 = _projected_enemy_centers[String(hit["id"])]
		_drag_crosshair.position = snapped_pos - Vector2(_drag_crosshair.size.x * 0.5, 42.0)
		var ename := String(hit["id"])
		for e in _cached_enemies:
			if String(e["id"]) == ename:
				ename = String(e["short"])
				break
		_drag_crosshair_label.text = "◎ %s" % ename
		if String(hit["id"]) != _drag_locked_id or String(hit["row"]) != _drag_locked_row:
			_drag_locked_id = String(hit["id"])
			_drag_locked_row = String(hit["row"])
			drag_aim_updated.emit(_drag_locked_id, _drag_locked_row)
	else:
		_drag_crosshair.position = pos - Vector2(_drag_crosshair.size.x * 0.5, 36.0)
		_drag_crosshair_label.text = "◎ DRAG TO TARGET"


func spawn_floating_popup(camera: Camera3D, world_pos: Vector3, text: String, color: Color) -> void:
	if camera == null or camera.is_position_behind(world_pos):
		return
	var screen_p := camera.unproject_position(world_pos)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08, 1.0))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.add_theme_font_size_override("font_size", 19)
	lbl.position = screen_p - Vector2(36.0, 20.0)
	_popups_layer.add_child(lbl)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 54.0, 0.90).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.90).set_delay(0.20)
	tw.chain().tween_callback(lbl.queue_free)
