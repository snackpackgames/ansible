class_name StarlightInkCombatHUD
extends CanvasLayer

## Responsive Starlight Ink battle HUD.
## - Always on screen: Squad ledger (bottom-left) and turn queue (top-right, or a top ticker on Compact)
## - On the player's turn: a sliding command panel (bottom-right), used in two steps, AIM then COMMIT
## - Enemy nameplates that can be tapped to target, and hovered or held (~350ms) to inspect
## - Settings and battle-end modals
## The controller turns keyboard, gamepad and mouse input into the request_*, step_* and select_* calls.

signal skill_selected(skill_id: String)
signal target_selected(target_id: String)
signal confirm_action_pressed()
signal recolor_squad_pressed()
signal restart_battle_pressed()
signal retry_connection_pressed()
signal settings_opened()
signal step_changed(step: int)
signal camera_command(command: String)  ## cam_left, cam_right, cam_high or cam_reset

enum Step {
	MOVE_SELECT = 1,
	TARGET_AIM = 2,
}

const SIC := preload("res://scripts/ui/starlight_ink_components.gd")
const SETTINGS_SCENE := "res://scenes/SettingsModal.tscn"
const SKILL_SLOTS := 4
const LONG_PRESS_SEC := 0.35
const TAP_HALO_PX := 88.0
const DIMMED := 0.35
const UNAFFORDABLE := 0.55

var _safe_area: SafeAreaFrame
var _root: Control

var _top_bar: HBoxContainer
var _title_panel: Control
var _round_label: Label
var _debug_row: HBoxContainer
var _net_badge: Label
var _cam_badge: Label
var _palette_btn: Button
var _settings_btn: Button
var _dispatch_panel: Control
var _dispatch_label: Label

var _turn_queue_panel: Control
var _turn_queue_vbox: VBoxContainer
var _turn_ticker_panel: Control
var _turn_ticker_hbox: HBoxContainer

var _squad_panel: Control
var _squad_vbox: VBoxContainer
var _squad_compact_strip: Control
var _squad_compact_vbox: VBoxContainer
var _squad_compact_expanded: bool = false

var _command_slider: Control
var _command_panel_content: Control
var _wide_command_container: HBoxContainer
var _wide_left: VBoxContainer
var _wide_right: VBoxContainer
var _wide_cta: HBoxContainer
var _compact_command_container: VBoxContainer
var _compact_header: HBoxContainer
var _compact_scroll: ScrollContainer
var _compact_steppers: HBoxContainer
var _compact_cta: HBoxContainer

var _actor_name_label: Label
var _actor_role_label: Label
var _cylinder_gauge: Control
var _readout_label: Label
var _aim_btn: Button
var _commit_btn: Button
var _back_btn: Button
var _prev_target_btn: Button
var _next_target_btn: Button
var _row_btn: Button
var _aim_pad: Control
var _aim_pad_row: HBoxContainer
var _aim_readout: Label
var _cam_btns: Dictionary = {}  ## camera command -> button
var _row_pills: Dictionary = {}  ## row -> button
var _skill_buttons: Array[Button] = []
var _command_rows_vbox: VBoxContainer

var _modal_presenter: Control
var _enemy_plates_layer: Control
var _inspect_popup: Control
var _inspect_title: Label
var _inspect_body: Label
var _popups_layer: Control
var _compact_dispatch: Control
var _compact_dispatch_label: Label

var _step: int = Step.MOVE_SELECT
var _current_tier: int = ResponsiveLayout.Tier.WIDE
var _current_skill_id: String = ""
var _selected_target_id: String = ""
var _input_unlocked: bool = false
var _last_ap: Dictionary = {}  ## combatant id -> AP last shown
var _engine: BattleEngine = null
var _enemy_plates: Dictionary = {}
var _held_plate_id: String = ""
var _rows: Dictionary = {}  ## combatant id -> "front" or "back"
var _preview: Dictionary = CombatTargeting.compute_preview({}, "", [])
var _press_count: int = 0  ## tells a hold timer whether its own press is still the current one


func _ready() -> void:
	layer = 10
	_build_ui()
	ResponsiveLayout.tier_changed.connect(_on_tier_changed)
	ResponsiveLayout.input_mode_changed.connect(_on_input_mode_changed)
	SIC.connect_settings(_on_settings_changed)
	_on_tier_changed(ResponsiveLayout.current_tier)


func _exit_tree() -> void:
	SIC.disconnect_settings(_on_settings_changed)


func _on_tier_changed(tier: int) -> void:
	_current_tier = tier
	_update_tier_layout()
	_refresh_again()


func _on_input_mode_changed(_mode: int) -> void:
	_update_button_prompts()


func _on_settings_changed() -> void:
	_restyle(_root)
	_update_button_prompts()
	_refresh_again()


func _refresh_again() -> void:
	if _engine != null:
		refresh_state(_engine, _current_skill_id, _selected_target_id, _input_unlocked)


func _is_compact() -> bool:
	return _current_tier == ResponsiveLayout.Tier.COMPACT


func _play_sfx(cue_name: String) -> void:
	AudioManager.play_sfx(cue_name)


# ============================================================================
# Labels: localized, and restyled when the settings change
# ============================================================================

static func _t(key: String, params: Variant = null) -> String:
	return AccessibilitySettings.localize(key, params)


## `ink` is a key of the current palette. A `key` is translated again when the settings change.
func _label(role: String, ink: String = "text_primary", key: String = "") -> Label:
	var lbl := Label.new()
	lbl.set_meta("role", role)
	lbl.set_meta("ink", ink)
	if key != "":
		lbl.set_meta("key", key)
	_restyle_label(lbl)
	return lbl


func _restyle_label(lbl: Label) -> void:
	var role := String(lbl.get_meta("role"))
	var size_role := "BodySans" if role.begins_with("BodySans") else role
	lbl.add_theme_font_override("font", AccessibilitySettings.get_role_font("HeaderSlabSemiBold" if role == "HeaderSlab" else role))
	lbl.add_theme_font_size_override("font_size", AccessibilitySettings.get_scaled_font_size(size_role, _is_compact()))
	lbl.add_theme_color_override("font_color", SIC.palette()[lbl.get_meta("ink")])
	if lbl.has_meta("key"):
		lbl.text = _t(String(lbl.get_meta("key")))


func _set_ink(lbl: Label, ink: String) -> void:
	lbl.set_meta("ink", ink)
	lbl.add_theme_color_override("font_color", SIC.palette()[ink])


func _restyle(node: Node) -> void:
	for lbl in node.find_children("*", "Label", true, false):
		if lbl.has_meta("role"):
			_restyle_label(lbl)
	for btn in node.find_children("*", "Button", true, false):
		if btn.has_meta("key"):
			btn.text = _t(String(btn.get_meta("key")))


func _panel(pad_x: float, pad_y: float) -> Control:
	var panel := SIC.StarlightInkPanel.new()
	var sb := panel.get_theme_stylebox("panel")
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y + 3.0  # clears the torn edge
	return panel


## Battle buttons take no focus: the controller owns the keys, and a focused button would eat them.
func _button(key: String, min_size: Vector2, on_pressed: Callable) -> Button:
	var btn := SIC.StarlightInkButton.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.press_cue = ""  # the request_* calls play the sound, for every input device
	btn.custom_minimum_size = min_size
	if key != "":
		btn.set_meta("key", key)
		btn.text = _t(key)
	btn.pressed.connect(on_pressed)
	return btn


static func _box(box: BoxContainer, separation: int) -> BoxContainer:
	box.add_theme_constant_override("separation", separation)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


static func _move_to(node: Node, parent: Node) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	parent.add_child(node)


static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


## Pin to a corner and grow away from it as the content needs.
static func _pin(ctl: Control, preset: Control.LayoutPreset, margin: Vector2) -> void:
	ctl.set_anchors_and_offsets_preset(preset)
	var right := ctl.anchor_left == 1.0
	var bottom := ctl.anchor_top == 1.0
	ctl.grow_horizontal = Control.GROW_DIRECTION_BEGIN if right else (Control.GROW_DIRECTION_BOTH if ctl.anchor_left == 0.5 else Control.GROW_DIRECTION_END)
	ctl.grow_vertical = Control.GROW_DIRECTION_BEGIN if bottom else Control.GROW_DIRECTION_END
	ctl.offset_left = -margin.x if right else margin.x
	ctl.offset_right = ctl.offset_left
	ctl.offset_top = -margin.y if bottom else margin.y
	ctl.offset_bottom = ctl.offset_top


# ============================================================================
# Construction
# ============================================================================

func _build_ui() -> void:
	_safe_area = SafeAreaFrame.new()
	_safe_area.name = "CombatSafeArea"
	_safe_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe_area)
	_root = _layer("CombatHUDRoot", _safe_area)
	_enemy_plates_layer = _layer("EnemyPlatesLayer", _root)
	_build_row_pills()
	_build_top_bar()
	_build_turn_queue()
	_build_squad_ledger()
	_build_command_panel()
	_build_compact_dispatch()
	_build_inspect_popup()
	_popups_layer = _layer("PopupsLayer", _root)
	_modal_presenter = SIC.StarlightInkModalPresenter.new()
	_modal_presenter.name = "CombatModalPresenter"
	_root.add_child(_modal_presenter)


func _layer(layer_name: String, parent: Node) -> Control:
	var ctl := Control.new()
	ctl.name = layer_name
	ctl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(ctl)
	return ctl


func _build_top_bar() -> void:
	_top_bar = _box(HBoxContainer.new(), 10)
	_top_bar.name = "TopBar"
	_top_bar.alignment = BoxContainer.ALIGNMENT_END
	_top_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_root.add_child(_top_bar)

	_title_panel = _panel(16, 6)
	_top_bar.add_child(_title_panel)
	_round_label = _label("MonoTelemetry", "primary")
	_round_label.name = "RoundLabel"
	_round_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_panel.add_child(_round_label)

	_dispatch_panel = _panel(16, 6)
	_dispatch_panel.name = "DispatchPanel"
	_dispatch_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_bar.add_child(_dispatch_panel)
	_dispatch_label = _label("BodySansSemiBold")
	_dispatch_label.name = "DispatchLabel"
	_dispatch_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dispatch_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dispatch_label.clip_text = true
	_dispatch_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_dispatch_panel.add_child(_dispatch_label)

	_palette_btn = _button("", Vector2(110, 48), func() -> void: recolor_squad_pressed.emit())
	_palette_btn.press_cue = "revolver_tick"
	_palette_btn.name = "RecolorSquadButton"
	_top_bar.add_child(_palette_btn)
	_settings_btn = _button("", Vector2(48, 48), open_settings)
	_settings_btn.name = "SettingsButton"
	_settings_btn.text = "⚙"
	_top_bar.add_child(_settings_btn)

	# Connection and camera readouts are for developers only
	_debug_row = _box(HBoxContainer.new(), 12)
	_debug_row.visible = OS.is_debug_build()
	_root.add_child(_debug_row)
	_net_badge = _label("MicroChrome", "text_secondary")
	_cam_badge = _label("MicroChrome", "text_secondary")
	for badge in [_net_badge, _cam_badge]:
		badge.add_theme_font_size_override("font_size", 11)
		badge.remove_meta("role")
		_debug_row.add_child(badge)


func _build_turn_queue() -> void:
	_turn_queue_panel = _panel(14, 10)
	_turn_queue_panel.name = "VerticalTurnQueue"
	_turn_queue_panel.custom_minimum_size.x = 200
	_root.add_child(_turn_queue_panel)
	var outer := _box(VBoxContainer.new(), 4)
	_turn_queue_panel.add_child(outer)
	outer.add_child(_label("MicroChrome", "text_secondary", "COMBAT_NEXT_UP"))
	_turn_queue_vbox = _box(VBoxContainer.new(), 2)
	_turn_queue_vbox.name = "TurnOrderVBox"
	outer.add_child(_turn_queue_vbox)

	_turn_ticker_panel = _panel(10, 4)
	_turn_ticker_panel.name = "HorizontalTurnTicker"
	_root.add_child(_turn_ticker_panel)
	_turn_ticker_hbox = _box(HBoxContainer.new(), 10)
	_turn_ticker_hbox.name = "TurnTickerHBox"
	_turn_ticker_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_turn_ticker_panel.add_child(_turn_ticker_hbox)


func _build_squad_ledger() -> void:
	_squad_panel = _panel(14, 10)
	_squad_panel.name = "DrifterSquadPanel"
	_squad_panel.gui_input.connect(_on_squad_gui_input)
	_root.add_child(_squad_panel)
	var outer := _box(VBoxContainer.new(), 6)
	_squad_panel.add_child(outer)
	outer.add_child(_label("MicroChrome", "text_secondary", "COMBAT_SQUAD"))
	_squad_vbox = _box(VBoxContainer.new(), 8)
	_squad_vbox.name = "SquadCardsVBox"
	outer.add_child(_squad_vbox)

	_squad_compact_strip = _panel(8, 6)
	_squad_compact_strip.name = "SquadCompactStrip"
	_squad_compact_strip.custom_minimum_size.x = 140
	_squad_compact_strip.gui_input.connect(_on_squad_gui_input)
	_root.add_child(_squad_compact_strip)
	_squad_compact_vbox = _box(VBoxContainer.new(), 4)
	_squad_compact_strip.add_child(_squad_compact_vbox)


## On Compact, a tap swaps the slim strip and the full ledger.
func _on_squad_gui_input(event: InputEvent) -> void:
	if not _is_compact() or not event is InputEventMouseButton:
		return
	if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_squad_compact_expanded = not _squad_compact_expanded
		_play_sfx("revolver_tick")
		_update_squad_visibility()


func _update_squad_visibility() -> void:
	_squad_panel.visible = not _is_compact() or _squad_compact_expanded
	_squad_compact_strip.visible = not _squad_panel.visible


func _build_command_panel() -> void:
	_command_slider = SIC.StarlightInkSlidingPanel.new()
	_command_slider.name = "CommandSlider"
	_command_slider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_command_slider)
	_command_panel_content = _panel(14, 10)
	_command_panel_content.name = "CommandInkPanel"
	var stack := _box(VBoxContainer.new(), 6)
	stack.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_command_slider.add_child(stack)
	_build_aim_pad(stack)
	stack.add_child(_command_panel_content)

	_actor_name_label = _label("HeaderSlab", "primary")
	_actor_name_label.name = "ActorNameLabel"
	_actor_name_label.clip_text = true
	_actor_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_actor_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actor_role_label = _label("MicroChrome", "text_secondary")
	_actor_role_label.name = "ActorRoleLabel"
	_cylinder_gauge = SIC.RevolverCylinderGauge.new()
	_cylinder_gauge.name = "RevolverCylinderGauge"
	_readout_label = _label("BodySans")
	_readout_label.name = "ReadoutLabel"
	_readout_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_back_btn = _button("UI_CTA_BACK", Vector2(72, 48), request_back)
	_back_btn.name = "BackButton"
	_aim_btn = _button("UI_CTA_AIM", Vector2(100, 48), request_aim)
	_aim_btn.name = "AimButton"
	_commit_btn = _button("UI_CTA_COMMIT", Vector2(100, 48), request_commit)
	_commit_btn.name = "CommitButton"
	_aim_btn.is_active = true
	_commit_btn.is_active = true
	_prev_target_btn = _button("COMBAT_PREV", Vector2(62, 48), step_target.bind(-1))
	_prev_target_btn.name = "PrevTargetButton"
	_next_target_btn = _button("COMBAT_NEXT", Vector2(62, 48), step_target.bind(1))
	_next_target_btn.name = "NextTargetButton"
	_row_btn = _button("COMBAT_ROW", Vector2(62, 48), flip_row)
	_row_btn.name = "RowFlipButton"
	for btn in [_prev_target_btn, _next_target_btn, _row_btn]:
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for btn in [_aim_btn, _commit_btn, _prev_target_btn, _next_target_btn, _row_btn]:
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_command_rows_vbox = _box(VBoxContainer.new(), 4)
	_command_rows_vbox.name = "CommandRowsVBox"
	_command_rows_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(SKILL_SLOTS):
		var btn := _button("", Vector2(0, 48), _on_skill_button_clicked.bind(i))
		btn.name = "SkillButton_%d" % i
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_command_rows_vbox.add_child(btn)
		_skill_buttons.append(btn)

	# Wide and Medium: Drifter on the left, moves on the right
	_wide_command_container = _box(HBoxContainer.new(), 14)
	_wide_command_container.name = "WideCommandContainer"
	_command_panel_content.add_child(_wide_command_container)
	_wide_left = _box(VBoxContainer.new(), 6)
	_wide_left.custom_minimum_size.x = 240
	_wide_command_container.add_child(_wide_left)
	_wide_right = _box(VBoxContainer.new(), 6)
	_wide_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wide_command_container.add_child(_wide_right)
	_wide_right.add_child(_label("MicroChrome", "text_secondary", "COMBAT_COMMAND"))
	_wide_cta = _box(HBoxContainer.new(), 8)

	# Compact: one stacked column
	_compact_command_container = _box(VBoxContainer.new(), 4)
	_compact_command_container.name = "CompactCommandContainer"
	_command_panel_content.add_child(_compact_command_container)
	_compact_header = _box(HBoxContainer.new(), 6)
	_compact_command_container.add_child(_compact_header)
	_compact_scroll = ScrollContainer.new()
	_compact_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_compact_command_container.add_child(_compact_scroll)
	_compact_steppers = _box(HBoxContainer.new(), 8)
	_compact_command_container.add_child(_compact_steppers)
	_compact_cta = _box(HBoxContainer.new(), 8)
	_compact_command_container.add_child(_compact_cta)

	_command_slider.call("slide_out", false)


## Wide and Medium, while aiming: what the move will hit, target steppers and camera angles.
func _build_aim_pad(parent: Node) -> void:
	_aim_pad = _panel(12, 8)
	_aim_pad.name = "AimPad"
	parent.add_child(_aim_pad)
	var vb := _box(VBoxContainer.new(), 4)
	_aim_pad.add_child(vb)
	_aim_readout = _label("BodySansSemiBold")
	_aim_readout.name = "AimReadout"
	_aim_readout.clip_text = true
	_aim_readout.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(_aim_readout)
	_aim_pad_row = _box(HBoxContainer.new(), 6)
	vb.add_child(_aim_pad_row)
	for command in ["cam_left", "cam_high", "cam_right", "cam_reset"]:
		var btn := _button("", Vector2(54, 48), func() -> void: camera_command.emit(command))
		btn.press_cue = "revolver_tick"
		_aim_pad_row.add_child(btn)
		_cam_btns[command] = btn


## Labels that float over each enemy row while a row move is aimed.
func _build_row_pills() -> void:
	for row in ["front", "back"]:
		var pill := _button("COMBAT_ROW_" + row.to_upper(), Vector2(130, 48), _on_row_pill_pressed.bind(row))
		pill.name = "RowPill_" + row
		pill.visible = false
		_enemy_plates_layer.add_child(pill)
		_row_pills[row] = pill


## Compact has no room for the ticker in the top bar, so it floats while the drawer is closed.
func _build_compact_dispatch() -> void:
	_compact_dispatch = _panel(14, 4)
	_compact_dispatch.name = "CompactDispatch"
	_compact_dispatch.visible = false
	_compact_dispatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_compact_dispatch)
	_compact_dispatch_label = _label("MicroChrome")
	_compact_dispatch.add_child(_compact_dispatch_label)


func _build_inspect_popup() -> void:
	_inspect_popup = _panel(14, 8)
	_inspect_popup.name = "InspectPopup"
	_inspect_popup.visible = false
	_inspect_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_inspect_popup)
	var vb := _box(VBoxContainer.new(), 2)
	_inspect_popup.add_child(vb)
	_inspect_title = _label("HeaderSlab", "danger")
	vb.add_child(_inspect_title)
	_inspect_body = _label("BodySans")
	vb.add_child(_inspect_body)


# ============================================================================
# Responsive layout
# ============================================================================

func _update_tier_layout() -> void:
	var compact := _is_compact()
	var edge := 8.0 if compact else 12.0

	_title_panel.visible = not compact
	_dispatch_panel.visible = not compact
	_palette_btn.visible = not compact
	_top_bar.offset_left = edge
	_top_bar.offset_right = -edge
	_top_bar.offset_top = edge
	_pin(_debug_row, Control.PRESET_TOP_LEFT, Vector2(edge + 4.0, 64.0))
	_debug_row.modulate.a = 0.0 if compact else 0.7

	_turn_queue_panel.visible = not compact
	_turn_ticker_panel.visible = compact
	_pin(_turn_queue_panel, Control.PRESET_TOP_RIGHT, Vector2(edge, 68.0))
	_pin(_turn_ticker_panel, Control.PRESET_TOP_LEFT, Vector2(edge, edge))
	_pin(_compact_dispatch, Control.PRESET_CENTER_TOP, Vector2(0.0, 62.0))

	_squad_compact_expanded = false
	_update_squad_visibility()
	_pin(_squad_panel, Control.PRESET_BOTTOM_LEFT, Vector2(edge, edge))
	_pin(_squad_compact_strip, Control.PRESET_BOTTOM_LEFT, Vector2(edge, edge))

	_command_slider.set("slide_px", 0.0)
	_pin(_command_slider, Control.PRESET_BOTTOM_RIGHT, Vector2(edge, edge))
	_command_slider.offset_left -= 310.0 if compact else 580.0

	_wide_command_container.visible = not compact
	_compact_command_container.visible = compact
	_cylinder_gauge.call("set_show_cartridges", not compact)
	if compact:
		_move_to(_actor_name_label, _compact_header)
		_move_to(_cylinder_gauge, _compact_header)
		_move_to(_command_rows_vbox, _compact_scroll)
		_move_to(_readout_label, _compact_command_container)
		_compact_command_container.move_child(_readout_label, 2)
		_move_ctas(_compact_cta)
		for btn in [_prev_target_btn, _row_btn, _next_target_btn]:
			_move_to(btn, _compact_steppers)
	else:
		_move_to(_actor_name_label, _wide_left)
		_move_to(_actor_role_label, _wide_left)
		_move_to(_cylinder_gauge, _wide_left)
		_move_to(_readout_label, _wide_left)
		_move_to(_wide_cta, _wide_left)
		_move_ctas(_wide_cta)
		_move_to(_command_rows_vbox, _wide_right)
		for btn in [_next_target_btn, _row_btn, _prev_target_btn]:
			_move_to(btn, _aim_pad_row)
			_aim_pad_row.move_child(btn, 0)
	# One line on Compact, where height is short; the full text elsewhere
	_readout_label.size_flags_vertical = Control.SIZE_FILL if compact else Control.SIZE_EXPAND_FILL
	_readout_label.max_lines_visible = 1 if compact else -1
	_readout_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if compact else TextServer.OVERRUN_NO_TRIMMING
	_restyle(_root)
	_update_step_ui()


func _move_ctas(row: Node) -> void:
	for btn in [_back_btn, _aim_btn, _commit_btn]:
		_move_to(btn, row)


func _update_button_prompts() -> void:
	var glyphs := ["", "", ""]
	match ResponsiveLayout.current_input_mode:
		ResponsiveLayout.InputMode.GAMEPAD:
			glyphs = ["[A] ", "[A] ", "[B] "]
		ResponsiveLayout.InputMode.KEYBOARD_MOUSE:
			if not _is_compact():
				glyphs = ["[SPACE] ", "[ENTER] ", "[ESC] "]
	_aim_btn.text = glyphs[0] + _t("UI_CTA_AIM")
	_commit_btn.text = glyphs[1] + _t("UI_CTA_COMMIT")
	_back_btn.text = glyphs[2] + _t("UI_CTA_BACK")
	var hints := {"cam_left": "", "cam_high": "", "cam_right": "", "cam_reset": ""}
	match ResponsiveLayout.current_input_mode:
		ResponsiveLayout.InputMode.GAMEPAD:
			hints = {"cam_left": "LB", "cam_high": "Y", "cam_right": "RB", "cam_reset": "R3"}
		ResponsiveLayout.InputMode.KEYBOARD_MOUSE:
			hints = {"cam_left": "Q", "cam_high": "T", "cam_right": "E", "cam_reset": "C"}
	var faces := {"cam_left": "↶", "cam_high": "↑", "cam_right": "↷", "cam_reset": "↺"}
	for command in _cam_btns:
		_cam_btns[command].text = (faces[command] + " " + hints[command]).strip_edges()
		_cam_btns[command].tooltip_text = _t("COMBAT_" + command.to_upper())


# ============================================================================
# Two-step targeting
# ============================================================================

func get_step() -> int:
	return _step


func set_step(new_step: int) -> void:
	if _step == new_step:
		return
	_step = new_step
	_update_step_ui()
	step_changed.emit(_step)


func _update_step_ui() -> void:
	var aiming := _step == Step.TARGET_AIM
	_aim_btn.visible = not aiming
	_commit_btn.visible = aiming
	_back_btn.visible = aiming
	_compact_steppers.visible = aiming
	_aim_pad.visible = aiming and not _is_compact()
	var can_step: bool = _preview["mode"] == "row" or not CombatTargeting.GROUP_MODES.has(_preview["mode"])
	_prev_target_btn.visible = can_step
	_next_target_btn.visible = can_step
	_row_btn.visible = not _other_row_ids().is_empty()
	for row in _row_pills:
		_row_pills[row].visible = false  # placed each frame by update_enemy_plate_positions
	if _engine != null:
		_refresh_enemy_plates()
		_aim_readout.text = _aim_text()
		if _is_compact():
			_readout_label.text = _aim_readout.text if aiming else _t(String(_current_skill().get("description", "")))
	_compact_scroll.custom_minimum_size.y = 48.0 if aiming else 100.0
	var ap := int(_active_actor().get("ap", 0))
	for btn in _skill_buttons:
		if btn.is_queued_for_deletion() or not btn.has_meta("skill_id"):
			continue
		if aiming and String(btn.get_meta("skill_id")) != _current_skill_id:
			btn.modulate.a = DIMMED
		else:
			btn.modulate.a = 1.0 if int(btn.get_meta("ap_cost")) <= ap else UNAFFORDABLE
	_update_button_prompts()


func _active_actor() -> Dictionary:
	return _engine.get_combatant(_engine.get_active_combatant_id()) if _engine != null else {}


func _current_skill() -> Dictionary:
	for s in _active_actor().get("skills", []):
		if String(s["id"]) == _current_skill_id:
			return s
	return {}


## Every way into step 2 goes through here, so an unaffordable move can't be aimed.
func request_aim() -> bool:
	if not _input_unlocked:
		return false
	if _step == Step.TARGET_AIM:
		return true
	var skill := _current_skill()
	if skill.is_empty() or int(skill.get("ap_cost", 0)) > int(_active_actor().get("ap", 0)):
		_play_sfx("dry_fire")
		_readout_label.text = _t("COMBAT_NOT_ENOUGH_AP")
		return false
	_play_sfx("hammer_clack")
	set_step(Step.TARGET_AIM)
	return true


func request_commit() -> void:
	if not _input_unlocked or _step != Step.TARGET_AIM:
		return
	_play_sfx("hammer_clack")
	confirm_action_pressed.emit()


func request_back() -> void:
	if not _input_unlocked:
		return
	_play_sfx("revolver_tick")
	set_step(Step.MOVE_SELECT)


func select_skill_index(index: int) -> void:
	var skills: Array = _active_actor().get("skills", [])
	if not _input_unlocked or index < 0 or index >= skills.size():
		return
	_play_sfx("revolver_tick")
	_current_skill_id = String(skills[index]["id"])
	set_step(Step.MOVE_SELECT)
	skill_selected.emit(_current_skill_id)
	_refresh_skills()


func step_skill(direction: int) -> void:
	var ids: Array = _active_actor().get("skills", []).map(func(s: Dictionary) -> String: return String(s["id"]))
	if not ids.is_empty():
		select_skill_index(posmod(ids.find(_current_skill_id) + direction, ids.size()))


func _on_skill_button_clicked(index: int) -> void:
	var btn := _skill_buttons[index]
	if _step == Step.MOVE_SELECT and String(btn.get_meta("skill_id", "")) == _current_skill_id:
		request_aim()  # second tap
	else:
		select_skill_index(index)
	# The press animation ends at full opacity; put the dimming back
	var press: Tween = btn.get("press_tween")
	if is_instance_valid(press) and press.is_valid():
		press.finished.connect(_update_step_ui)


func step_target(direction: int) -> void:
	if not _input_unlocked or _engine == null:
		return
	var mode := String(_preview["mode"])
	if mode == "row":
		flip_row()
	elif not CombatTargeting.GROUP_MODES.has(mode):
		var ids := _valid_target_ids()
		if ids.size() > 1:
			_select_target(ids[posmod(ids.find(_selected_target_id) + direction, ids.size())])


## Aim at the other enemy row, at the place closest to the current one.
func flip_row() -> void:
	var ids := _other_row_ids()
	if _input_unlocked and not ids.is_empty():
		var foes := get_combatants().filter(func(c: Dictionary) -> bool: return String(c["faction"]) == "enemy" and bool(c["alive"]))
		var here := CombatTargeting.row_in_order(foes, _preview["row"]).map(func(c: Dictionary) -> String: return String(c["id"]))
		_select_target(ids[clampi(here.find(_selected_target_id), 0, ids.size() - 1)])


func _other_row_ids() -> Array:
	if not String(_preview["mode"]) in ["single_enemy", "splash", "row"]:
		return []
	var foes := get_combatants().filter(func(c: Dictionary) -> bool: return String(c["faction"]) == "enemy" and bool(c["alive"]))
	return CombatTargeting.row_in_order(foes, "back" if _preview["row"] == "front" else "front").map(func(c: Dictionary) -> String: return String(c["id"]))


func _valid_target_ids() -> Array:
	return _engine.get_valid_targets(_current_skill()).map(func(c: Dictionary) -> String: return String(c["id"]))


func _select_target(cid: String) -> void:
	_selected_target_id = cid
	_update_preview()
	_play_sfx("revolver_tick")
	target_selected.emit(cid)
	_update_step_ui()


## First tap aims at a target, a second tap on it commits. Same for nameplates, row labels and the arena.
func tap_target(cid: String) -> void:
	if not _input_unlocked or _engine == null:
		return
	if not _valid_target_ids().has(cid):
		_play_sfx("dry_fire")
		return
	var already_aimed: bool = _preview["primary"].has(cid)
	if _step == Step.TARGET_AIM and already_aimed:
		request_commit()
	elif request_aim() and not already_aimed:
		_select_target(cid)


## Tap on the 3D arena: takes the nearest valid target within reach of a thumb.
func tap_arena(at: Vector2, camera: Camera3D, actors: Dictionary) -> void:
	if not _input_unlocked or _engine == null:
		return
	var best := ""
	var best_dist := TAP_HALO_PX
	for cid in _valid_target_ids():
		if not actors.has(cid):
			continue
		var chest: Vector3 = actors[cid].global_position + Vector3(0.0, 1.1, 0.0)
		if camera.is_position_behind(chest):
			continue
		var dist := camera.unproject_position(chest).distance_to(at)
		if dist < best_dist:
			best = cid
			best_dist = dist
	if best != "":
		tap_target(best)


func _on_row_pill_pressed(row: String) -> void:
	if row == _preview["row"]:
		request_commit()
	else:
		flip_row()


func set_high_angle_active(active: bool) -> void:
	_cam_btns["cam_high"].call("set_active", active)


# ============================================================================
# Who the move hits
# ============================================================================

func set_rows(rows: Dictionary) -> void:
	_rows = rows


## Combatants with the row they stand in.
func get_combatants() -> Array:
	return _engine.state.get("combatants", []).map(func(c: Dictionary) -> Dictionary:
		return c.merged({"row": _rows[c["id"]]}, true) if _rows.has(c["id"]) else c
	)


func get_preview() -> Dictionary:
	return _preview


func _update_preview() -> void:
	_preview = CombatTargeting.compute_preview(_current_skill() if _input_unlocked else {}, _selected_target_id, get_combatants())


func _aim_text() -> String:
	var hit: Array = _preview["primary"]
	var parts: PackedStringArray = []
	match String(_preview["mode"]):
		"row":
			parts.append("%s · %s" % [_t("COMBAT_ROW_" + String(_preview["row"]).to_upper()), _t("COMBAT_AIM_COUNT", {"count": hit.size()})])
		"all_enemies":
			parts.append(_t("COMBAT_AIM_COUNT", {"count": hit.size()}))
		"ricochet":
			parts.append(_t("COMBAT_AIM_RICOCHET", {"count": _preview["bounces"], "odds": _preview["bounce_odds"]}))
		_:
			if not hit.is_empty():
				parts.append("◎ " + String(_engine.get_combatant(hit[0]).get("name", "")))
			if not _preview["secondary"].is_empty():
				parts.append(_t("COMBAT_AIM_SPLASH", {"count": _preview["secondary"].size()}))
	var breakable := 0
	var winding := 0
	for c in get_combatants():
		var intent := CombatTargeting.intent_state(c, _current_skill(), _preview) if String(c["faction"]) == "enemy" else ""
		breakable += int(intent == "breakable")
		winding += int(intent != "")
	if breakable > 0:
		parts.append(_t("COMBAT_AIM_BREAKABLE", {"count": breakable}))
	elif winding > 0:
		parts.append(_t("COMBAT_AIM_WINDING", {"count": winding}))
	return " · ".join(parts)


func _intent_text(foe: Dictionary, state: String) -> String:
	var intent: Dictionary = foe["pending_intent"]
	var skill := _t(String(intent.get("skill_name", "")))
	match state:
		"breakable":
			return _t("COMBAT_INTENT_BREAK", {"skill": skill})
		"unstoppable":
			return _t("COMBAT_INTENT_UNSTOPPABLE", {"skill": skill})
	var locked: Array = intent.get("locked_target_ids", [])
	var at := _t("COMBAT_INTENT_ALL") if locked.size() != 1 else String(_engine.get_combatant(locked[0]).get("name", "")).split(" ")[0]
	return _t("COMBAT_INTENT", {"skill": skill, "target": at})


# ============================================================================
# State
# ============================================================================

func refresh_state(engine: BattleEngine, selected_skill_id: String, selected_target_id: String, input_unlocked: bool) -> void:
	_engine = engine
	_current_skill_id = selected_skill_id
	_selected_target_id = selected_target_id
	_input_unlocked = input_unlocked
	_update_preview()
	_round_label.text = "★ " + _t("COMBAT_ROUND", {"round": int(engine.state.get("round", 1))})
	_refresh_turn_queue()
	_refresh_squad_ledger()
	_refresh_enemy_plates()

	var active := _active_actor()
	var ongoing := String(engine.state.get("outcome", "ongoing")) == "ongoing" and not active.is_empty()
	var players_turn := ongoing and String(active["faction"]) == "player"
	_slide_command_panel(players_turn and input_unlocked)
	_compact_dispatch.visible = _is_compact() and ongoing and not (players_turn and input_unlocked)
	if not players_turn or not input_unlocked:
		return

	_actor_name_label.text = String(active["name"]).to_upper()
	_actor_role_label.text = "%s · %s" % [String(active.get("species_label", "")), String(active.get("role_label", ""))]
	var ap := int(active.get("ap", 0))
	_cylinder_gauge.call("set_ap", ap, int(active.get("max_ap", 5)))
	var actor_id := String(active["id"])
	if int(_last_ap.get(actor_id, ap)) != ap:
		_play_sfx("cylinder_ratchet_%d" % clampi(ap, 1, 5))
	_last_ap[actor_id] = ap
	_refresh_skills()


func _slide_command_panel(open: bool) -> void:
	if bool(_command_slider.get("is_open")) == open:
		return
	_play_sfx("drawer_slide")
	_command_slider.call("slide_in" if open else "slide_out", true)


## Share of the screen on the right that the view should keep the fight clear of: the Compact drawer,
## or on larger screens the aim pad when a move hits several enemies.
func get_covered_right() -> float:
	if not bool(_command_slider.get("is_open")) or _root.size.x <= 0.0:
		return 0.0
	if not _is_compact():
		var several: bool = _preview["primary"].size() + _preview["secondary"].size() > 1
		return 0.35 if _step == Step.TARGET_AIM and several else 0.0
	return (_command_slider.size.x + 12.0) / _root.size.x


func _refresh_skills() -> void:
	var skills: Array = _active_actor().get("skills", [])
	for i in range(_skill_buttons.size()):
		var btn := _skill_buttons[i]
		btn.visible = i < skills.size()
		if not btn.visible:
			continue
		var s: Dictionary = skills[i]
		var cost := int(s.get("ap_cost", 0))
		btn.set_meta("skill_id", String(s["id"]))
		btn.set_meta("ap_cost", cost)
		var cost_tag := _t("COMBAT_FREE") if cost == 0 else _t("COMBAT_AP_COST", {"ap": cost})
		btn.text = "%d  %s  · %s" % [i + 1, _t(String(s["name"])), cost_tag]
		btn.call("set_active", String(s["id"]) == _current_skill_id)
	_readout_label.text = _t(String(_current_skill().get("description", "")))
	_update_step_ui()


func _refresh_turn_queue() -> void:
	_clear(_turn_queue_vbox)
	_clear(_turn_ticker_hbox)
	var upcoming := _engine.get_upcoming_turn_ids(5 if _current_tier == ResponsiveLayout.Tier.MEDIUM else 6)
	for i in range(upcoming.size()):
		var c := _engine.get_combatant(upcoming[i])
		var foe := String(c["faction"]) == "enemy"
		var short := String(c["name"]).split(" ")[0].to_upper()
		var ink := "danger" if foe else "text_primary"

		var row := _box(HBoxContainer.new(), 6)
		_turn_queue_vbox.add_child(row)
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(3, 16)
		bar.color = SIC.palette()["danger" if foe else "primary"]
		row.add_child(bar)
		var name_lbl := _label("MicroChrome", ink)
		name_lbl.text = ("▶ " if i == 0 else "") + short
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)
		var winding := foe and CombatTargeting.intent_state(c, {}, {}) != ""
		if winding:
			var mark := _label("MicroChrome", "danger")
			mark.text = "!"
			row.add_child(mark)
		if foe:
			row.add_child(SIC.FoeBadge.new())

		var chip := _label("MicroChrome", ink)
		chip.text = ("▶" if i == 0 else "") + ("◆" if foe else "") + short.substr(0, 4) + ("!" if winding else "")
		_turn_ticker_hbox.add_child(chip)


func _refresh_squad_ledger() -> void:
	_clear(_squad_vbox)
	_clear(_squad_compact_vbox)
	var active_id := _engine.get_active_combatant_id()
	var threats := CombatTargeting.squad_threats(get_combatants())
	for c in _engine.state.get("combatants", []):
		if String(c["faction"]) != "player":
			continue
		var is_active := String(c["id"]) == active_id
		var card := _box(VBoxContainer.new(), 3)
		card.name = "SquadCard_" + String(c["id"])
		_squad_vbox.add_child(card)
		var hbar := SIC.HoloShieldBar.new()
		hbar.custom_minimum_size.x = 260
		hbar.setup(String(c["name"]), false, is_active)
		hbar.set_stats(int(c["hp"]), int(c["max_hp"]), int(c.get("shield", 0)))
		card.add_child(hbar)
		var pills := _box(HBoxContainer.new(), 4)
		for st in _live_statuses(c):
			var pill := SIC.StatusPillWidget.new()
			pill.setup(String(st["kind"]).capitalize())
			pill.set_turns(int(st["turns_remaining"]))
			pills.add_child(pill)
		var threat := String(threats.get(String(c["id"]), ""))
		if threat != "":
			var warning := _label("MicroChrome", "danger")
			warning.name = "ThreatPill"
			warning.text = _t("COMBAT_THREAT_SINGLE" if threat == "single" else "COMBAT_THREAT_ALL")
			pills.add_child(warning)
		if pills.get_child_count() > 0:
			card.add_child(pills)
		else:
			pills.free()

		var row := _box(HBoxContainer.new(), 6)
		_squad_compact_vbox.add_child(row)
		var name_lbl := _label("MicroChrome", "danger" if threat != "" else ("primary" if is_active else "text_primary"))
		name_lbl.text = ("⚠" if threat != "" else "") + String(c["name"]).substr(0, 4).to_upper()
		name_lbl.custom_minimum_size.x = 44
		row.add_child(name_lbl)
		row.add_child(_hp_track(c, 70))
	# Every child must let taps through to the strip
	for ctl in _squad_compact_vbox.find_children("*", "Control", true, false) + _squad_vbox.find_children("*", "Control", true, false):
		ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _live_statuses(c: Dictionary) -> Array:
	return c.get("statuses", []).filter(func(st: Dictionary) -> bool: return int(st.get("turns_remaining", 0)) > 0)


static func _status_text(c: Dictionary) -> String:
	var out: PackedStringArray = []
	for st in _live_statuses(c):
		out.append("%s %dT" % [_t(String(st["kind"]).capitalize()), int(st["turns_remaining"])])
	return "  ".join(out)


func _hp_track(c: Dictionary, width: float) -> Control:
	var track := SIC.HoloShieldTrack.new()
	track.custom_minimum_size.x = width
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_set_track(track, c)
	return track


static func _set_track(track: Control, c: Dictionary) -> void:
	track.set("hp", int(c["hp"]))
	track.set("hp_max", int(c["max_hp"]))
	track.set("shield", int(c.get("shield", 0)))
	track.call("refresh")


# ============================================================================
# Enemy nameplates
# ============================================================================

func _refresh_enemy_plates() -> void:
	var shrink := _input_unlocked and (_step == Step.TARGET_AIM or _is_compact())
	for c in get_combatants():
		if String(c["faction"]) != "enemy":
			continue
		var cid := String(c["id"])
		if not _enemy_plates.has(cid):
			_enemy_plates[cid] = _create_enemy_plate(cid)
		var plate: Control = _enemy_plates[cid]
		plate.set_meta("alive", bool(c["alive"]))
		plate.visible = bool(c["alive"])
		var full := not shrink or CombatTargeting.keeps_full_plate(_preview, c)
		plate.set_meta("full", full)
		plate.custom_minimum_size = Vector2(120, SIC.MIN_TOUCH) if full else Vector2(64, 0)
		var hit := _input_unlocked and CombatTargeting.is_hit(_preview, cid)
		var name_lbl: Label = plate.find_child("PlateName", true, false)
		name_lbl.visible = full
		name_lbl.text = ("◎ " if hit else "") + String(c["name"]).to_upper()
		_set_ink(name_lbl, "primary" if hit else "text_primary")
		var track: Control = plate.find_child("PlateTrack", true, false)
		track.custom_minimum_size.x = 100 if full else 44
		_set_track(track, c)
		var status_lbl: Label = plate.find_child("PlateStatus", true, false)
		status_lbl.text = _status_text(c)
		status_lbl.visible = full and status_lbl.text != ""
		var intent := CombatTargeting.intent_state(c, _current_skill(), _preview)
		var intent_lbl: Label = plate.find_child("PlateIntent", true, false)
		intent_lbl.visible = intent != ""
		if intent != "":
			intent_lbl.text = _intent_text(c, intent)
			_set_ink(intent_lbl, "primary" if intent == "breakable" else "danger")
		plate.reset_size()


func _create_enemy_plate(cid: String) -> Control:
	var plate := _panel(10, 5)
	plate.name = "EnemyPlate_" + cid
	plate.custom_minimum_size = Vector2(120, SIC.MIN_TOUCH)
	_enemy_plates_layer.add_child(plate)
	var vb := _box(VBoxContainer.new(), 3)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	plate.add_child(vb)
	var intent_lbl := _label("MicroChrome", "danger")
	intent_lbl.name = "PlateIntent"
	vb.add_child(intent_lbl)
	var name_lbl := _label("MicroChrome")
	name_lbl.name = "PlateName"
	vb.add_child(name_lbl)
	var track := _hp_track(_engine.get_combatant(cid), 100)
	track.name = "PlateTrack"
	vb.add_child(track)
	var status_lbl := _label("MicroChrome", "danger")
	status_lbl.name = "PlateStatus"
	vb.add_child(status_lbl)
	plate.gui_input.connect(_on_enemy_plate_gui_input.bind(cid))
	plate.mouse_entered.connect(func() -> void:
		if ResponsiveLayout.current_input_mode != ResponsiveLayout.InputMode.TOUCH:
			show_inspect(cid)
	)
	plate.mouse_exited.connect(_hide_inspect_popup)
	return plate


## Tap to target. A hold (~350ms) inspects instead, and its release doesn't target.
func _on_enemy_plate_gui_input(event: InputEvent, cid: String) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_held_plate_id = cid
		_press_count += 1
		var press := _press_count
		get_tree().create_timer(LONG_PRESS_SEC).timeout.connect(func() -> void:
			if _held_plate_id == cid and _press_count == press:
				_held_plate_id = ""
				show_inspect(cid)
		)
	elif _held_plate_id == cid:
		_held_plate_id = ""
		_hide_inspect_popup()
		tap_target(cid)
	else:
		_hide_inspect_popup()


func show_inspect(cid: String) -> void:
	var c := _engine.get_combatant(cid) if _engine != null else {}
	if c.is_empty():
		return
	_inspect_title.text = String(c["name"]).to_upper()
	var lines: PackedStringArray = [_t("COMBAT_INSPECT_HP", {"hp": int(c["hp"]), "max": int(c["max_hp"])})]
	if int(c.get("shield", 0)) > 0:
		lines.append(_t("COMBAT_INSPECT_SHIELD", {"shield": int(c["shield"])}))
	for st in _live_statuses(c):
		lines.append("%s · %dT" % [_t(String(st["kind"]).capitalize()), int(st["turns_remaining"])])
	var intent := CombatTargeting.intent_state(c, {}, {})
	if intent != "":
		lines.append(_intent_text(c, intent))
	_inspect_body.text = "\n".join(lines)
	_inspect_popup.visible = true
	_inspect_popup.reset_size()
	var plate: Control = _enemy_plates.get(cid)
	if plate != null:
		var spot := plate.position + Vector2(0.0, plate.size.y + 4.0)
		_inspect_popup.position = spot.clamp(Vector2.ZERO, (_root.size - _inspect_popup.size).max(Vector2.ZERO))


func _hide_inspect_popup() -> void:
	_inspect_popup.visible = false


func update_enemy_plate_positions(camera: Camera3D, actors: Dictionary) -> void:
	if camera == null:
		return
	var placed: Array[Rect2] = []
	placed.append_array(_place_row_pills(camera, actors))
	# The target keeps its spot, then full plates choose, then health bars
	var rank := func(cid: String) -> int: return 0 if cid == _selected_target_id else (1 if _enemy_plates[cid].get_meta("full") else 2)
	var ids := _enemy_plates.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return rank.call(a) < rank.call(b))
	for cid in ids:
		var plate: Control = _enemy_plates[cid]
		if not actors.has(cid) or not is_instance_valid(actors[cid]):
			plate.visible = false
			continue
		var head: Vector3 = actors[cid].get_head_world_position()
		plate.visible = bool(plate.get_meta("alive", false)) and not camera.is_position_behind(head)
		if not plate.visible:
			continue
		var spot := _to_hud(camera.unproject_position(head)) - Vector2(plate.size.x * 0.5, plate.size.y + 12.0)
		var width := _root.size.x * (1.0 - get_covered_right())
		var room := Rect2(0.0, 62.0, maxf(0.0, width - plate.size.x), maxf(0.0, _root.size.y - plate.size.y - 62.0))
		if _input_unlocked:
			var own := spot.clamp(room.position, room.end)
			spot = _clear_spot(Rect2(own, plate.size), placed, room)  # a target stays tappable
			if not plate.get_meta("full") and spot.distance_to(own) > 40.0:
				plate.visible = false  # a bare health bar means nothing far from its enemy
				continue
			placed.append(Rect2(spot, plate.size))
		else:
			plate.visible = room.has_point(spot)  # close-ups push plates under the top bar
		plate.position = spot


## Returns the space they take.
func _place_row_pills(camera: Camera3D, actors: Dictionary) -> Array[Rect2]:
	var taken: Array[Rect2] = []
	var shown: bool = _input_unlocked and _step == Step.TARGET_AIM and _preview["mode"] == "row"
	for row in _row_pills:
		var pill: Control = _row_pills[row]
		var feet: Array[Vector2] = []
		for cid in _enemy_plates:
			if String(_rows.get(cid, "front")) == row and bool(_enemy_plates[cid].get_meta("alive")) and actors.has(cid):
				if not camera.is_position_behind(actors[cid].global_position):
					feet.append(_to_hud(camera.unproject_position(actors[cid].global_position)))
		pill.visible = shown and not feet.is_empty()
		if pill.visible:
			var center := feet.reduce(func(a: Vector2, b: Vector2) -> Vector2: return a + b, Vector2.ZERO) as Vector2 / feet.size()
			pill.call("set_active", row == _preview["row"])
			var spot := (center + Vector2(-pill.size.x * 0.5, 14.0)).clamp(Vector2.ZERO, (_root.size - pill.size).max(Vector2.ZERO))
			pill.position = _clear_spot(Rect2(spot, pill.size), taken, Rect2(Vector2.ZERO, _root.size - pill.size))
			taken.append(Rect2(pill.position, pill.size))
	return taken


## The nearest place above, or failing that below, that no other plate takes.
static func _clear_spot(rect: Rect2, placed: Array[Rect2], room: Rect2) -> Vector2:
	for direction in [-1.0, 1.0]:
		var r := rect
		for _i in range(placed.size()):
			for other in placed:
				if r.intersects(other):
					r.position.y = other.position.y - r.size.y if direction < 0.0 else other.end.y
		if r.position.y >= room.position.y and r.position.y <= room.end.y and not placed.any(func(o: Rect2) -> bool: return r.intersects(o)):
			return r.position
	return rect.position


## The camera projects into the viewport; the HUD starts inside the safe area.
func _to_hud(viewport_pos: Vector2) -> Vector2:
	return viewport_pos - _root.global_position


# ============================================================================
# Modals
# ============================================================================

func is_modal_open() -> bool:
	return is_instance_valid(_modal_presenter.get("current_modal"))


func close_modal() -> void:
	_modal_presenter.call("close_current")


func open_settings() -> void:
	if is_modal_open():
		return
	_play_sfx("drawer_slide")
	var modal: Control = (load(SETTINGS_SCENE) as PackedScene).instantiate()
	(modal.get_node("DimmerRect") as Control).visible = false  # the presenter has its own
	_modal_presenter.call("present", modal)
	var body: Control = modal.get_node("CenterContainer/PanelContainer")
	var fit := func() -> void: modal.custom_minimum_size = body.get_combined_minimum_size()
	body.minimum_size_changed.connect(fit)
	fit.call()
	modal.connect("closed", close_modal)
	settings_opened.emit()


func show_battle_end(outcome: String, scrap: int, holo_data: int) -> void:
	_slide_command_panel(false)
	_compact_dispatch.visible = false
	var won := outcome == "victory"
	_present_notice(
		"BattleEndPanel",
		"UI_BANNER_BOUNTY" if won else "UI_BANNER_DEFEAT",
		"primary" if won else "danger",
		_t("COMBAT_SALVAGE", {"scrap": scrap, "holo": holo_data}),
		"COMBAT_RIDE_AGAIN",
		restart_battle_pressed
	)


func hide_battle_end() -> void:
	close_modal()


func set_boot_gate_visible(active: bool, reason: String = "") -> void:
	if not active:
		close_modal()
		return
	_present_notice(
		"BootGatePanel",
		"COMBAT_CONNECTION_REQUIRED",
		"danger",
		reason if reason != "" else _t("COMBAT_NO_SERVER"),
		"COMBAT_RETRY_CONNECTION",
		retry_connection_pressed
	)


func _present_notice(panel_name: String, title_key: String, title_ink: String, body: String, button_key: String, done: Signal) -> void:
	var panel := _panel(24, 20)
	panel.name = panel_name
	panel.custom_minimum_size.x = 420
	var vb := _box(VBoxContainer.new(), 14)
	panel.add_child(vb)
	var body_lbl := _label("BodySans")
	body_lbl.text = body
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for lbl in [_label("HeaderSlab", title_ink, title_key), body_lbl]:
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(lbl)
	var btn := _button(button_key, Vector2(240, 48), func() -> void:
		close_modal()
		done.emit()
	)
	btn.focus_mode = Control.FOCUS_ALL
	vb.add_child(btn)
	_modal_presenter.call("present", panel)
	btn.grab_focus()


# ============================================================================
# Readouts and popups
# ============================================================================

func set_camera_label(label: String) -> void:
	_cam_badge.text = label


func set_network_label(label: String) -> void:
	_net_badge.text = label


func set_palette_label(preset_name: String) -> void:
	_palette_btn.text = "[R] " + preset_name


func set_dispatch(msg: String) -> void:
	_dispatch_label.text = msg
	_compact_dispatch_label.text = msg
	_compact_dispatch.reset_size()


func spawn_floating_popup(camera: Camera3D, world_pos: Vector3, text: String, color: Color) -> void:
	if camera == null or camera.is_position_behind(world_pos):
		return
	var lbl := _label("MonoTelemetry")
	lbl.remove_meta("role")
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08, 1.0))
	lbl.add_theme_constant_override("outline_size", 6)
	lbl.add_theme_font_size_override("font_size", 24)
	_popups_layer.add_child(lbl)
	var spot := _to_hud(camera.unproject_position(world_pos)) - Vector2(lbl.size.x * 0.5, 15.0)
	var top := 120.0 if not _is_compact() else 70.0
	lbl.position = spot.clamp(Vector2(12.0, top), Vector2(maxf(12.0, _root.size.x - lbl.size.x - 12.0), maxf(top, _root.size.y - 40.0)))

	var tw := create_tween().set_parallel(true)
	if not AccessibilitySettings.reduced_motion:
		tw.tween_property(lbl, "position:y", lbl.position.y - 60.0, 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.95).set_delay(0.2)
	tw.chain().tween_callback(lbl.queue_free)
