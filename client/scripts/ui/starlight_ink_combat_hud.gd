class_name StarlightInkCombatHUD
extends CanvasLayer

## Responsive Starlight Ink Scrim Combat HUD.
## Features:
## - Persistent Squad ledger (bottom-left) and Turn Queue (top-right / top ticker)
## - Contextual sliding Interactive Command Panel (bottom-right) with 2-step AIM -> COMMIT targeting
## - Compact vs Wide/Medium responsive layouts inside SafeAreaFrame
## - Diegetic 3D targeting integration, touch swarm ergonomics (< Prev / Next > steppers),
##   and hover / long-press (~350ms) inspect for enemy Pending Intent and status breakdowns
## - Wired UI & Cylinder AP foley dispatched via AudioManager
## - Mid-battle SettingsModal access and <= 88% height-capped battle end modal

signal skill_selected(skill_id: String)
signal target_selected(target_id: String)
signal confirm_action_pressed()
signal recolor_squad_pressed()
signal restart_battle_pressed()
signal retry_connection_pressed()
signal settings_opened()
signal step_changed(step: int)

enum Step {
	MOVE_SELECT = 1, # Step 1: Pick a Move
	TARGET_AIM = 2,  # Step 2: Aim Target
}

const SIC := preload("res://scripts/ui/starlight_ink_components.gd")

var _safe_area: SafeAreaFrame
var _root: Control

# Top bar & telemetry
var _round_label: Label
var _net_badge: Label
var _cam_badge: Label
var _palette_btn: Button
var _settings_btn: Button
var _dispatch_panel: Control
var _dispatch_label: Label

# Turn Queue (Wide/Medium vertical vs Compact horizontal ticker)
var _turn_queue_panel: Control
var _turn_queue_vbox: VBoxContainer
var _turn_ticker_panel: Control
var _turn_ticker_hbox: HBoxContainer

# Squad ledger (Wide/Medium full cards vs Compact slim strip)
var _squad_panel: Control
var _squad_vbox: VBoxContainer
var _squad_compact_strip: Control
var _squad_compact_vbox: VBoxContainer
var _squad_compact_expanded: bool = false

# Contextual Command Panel (StarlightInkSlidingPanel)
var _command_slider: Control # StarlightInkSlidingPanel
var _command_panel_content: Control
var _wide_command_container: HBoxContainer
var _compact_command_container: VBoxContainer

# Command controls
var _actor_name_label: Label
var _actor_role_label: Label
var _cylinder_gauge: Control # RevolverCylinderGauge
var _readout_label: Label
var _aim_btn: Button
var _commit_btn: Button
var _back_btn: Button
var _prev_target_btn: Button
var _next_target_btn: Button

# Skill buttons
var _skill_buttons: Array[Button] = []
var _command_rows_vbox: VBoxContainer

# Modals & layers
var _modal_presenter: Control # StarlightInkModalPresenter
var _enemy_plates_layer: Control
var _inspect_popup: Control
var _inspect_title: Label
var _inspect_body: Label
var _popups_layer: Control
var _enemy_banner: Control
var _enemy_banner_label: Label

# State
var _step: int = Step.MOVE_SELECT
var _current_tier: int = 2 # Wide
var _current_skill_id: String = ""
var _selected_target_id: String = ""
var _input_unlocked: bool = false
var _active_ap: int = 0
var _last_ap: int = -1
var _last_engine_ref: BattleEngine = null
var _enemy_plates: Dictionary = {}
var _long_press_timers: Dictionary = {}

const COMPACT_TEXT_SCALE_CAP: float = 1.15


func _ready() -> void:
	layer = 10
	_build_ui()
	_connect_responsive_and_settings()
	_update_tier_layout()


func _exit_tree() -> void:
	var responsive := get_node_or_null("/root/ResponsiveLayout")
	if responsive != null:
		if responsive.has_signal("tier_changed") and responsive.tier_changed.is_connected(_on_tier_changed):
			responsive.tier_changed.disconnect(_on_tier_changed)
		if responsive.has_signal("input_mode_changed") and responsive.input_mode_changed.is_connected(_on_input_mode_changed):
			responsive.input_mode_changed.disconnect(_on_input_mode_changed)
	SIC.disconnect_settings(_on_accessibility_settings_changed)


func _connect_responsive_and_settings() -> void:
	var responsive := get_node_or_null("/root/ResponsiveLayout")
	if responsive != null:
		if responsive.has_signal("tier_changed"):
			responsive.tier_changed.connect(_on_tier_changed)
		if responsive.has_signal("input_mode_changed"):
			responsive.input_mode_changed.connect(_on_input_mode_changed)
		_current_tier = int(responsive.get("current_tier"))
	SIC.connect_settings(_on_accessibility_settings_changed)


func _on_tier_changed(tier: int) -> void:
	_current_tier = tier
	_update_tier_layout()
	if _last_engine_ref != null:
		refresh_state(_last_engine_ref, _current_skill_id, _selected_target_id, _input_unlocked)


func _on_input_mode_changed(_mode: int) -> void:
	_update_button_prompts()


func _on_accessibility_settings_changed() -> void:
	_restyle_hud()


func _play_sfx(cue_name: String) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("play_sfx"):
		audio.play_sfx(cue_name)


func get_step() -> int:
	return _step


func set_step(new_step: int) -> void:
	if _step == new_step:
		return
	_step = new_step
	_update_step_ui()
	step_changed.emit(_step)


# ============================================================================
# UI Construction inside SafeAreaFrame
# ============================================================================

func _build_ui() -> void:
	_safe_area = SafeAreaFrame.new()
	_safe_area.name = "CombatSafeArea"
	_safe_area.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_safe_area)

	_root = Control.new()
	_root.name = "CombatHUDRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_area.add_child(_root)

	# 1. Enemy Overhead Nameplates (3D unprojected behind chrome)
	_enemy_plates_layer = Control.new()
	_enemy_plates_layer.name = "EnemyPlatesLayer"
	_enemy_plates_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_enemy_plates_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_enemy_plates_layer)

	# 2. Inspect Popup
	_build_inspect_popup()

	# 3. Top Bar (Emblem, Dispatch Ticker, Settings & Recolor)
	_build_top_bar()

	# 4. Turn Queue (Wide/Medium vertical + Compact horizontal ticker)
	_build_turn_queue()

	# 5. Persistent Squad Ledger (Bottom-Left)
	_build_squad_ledger()

	# 6. Contextual Sliding Command Panel (Bottom-Right)
	_build_command_panel()

	# 7. Enemy Turn Banner
	_build_enemy_banner()

	# 8. Modals (Battle End & Settings via StarlightInkModalPresenter)
	_modal_presenter = SIC.StarlightInkModalPresenter.new()
	_modal_presenter.name = "CombatModalPresenter"
	_root.add_child(_modal_presenter)

	# 9. Popups Layer (3D projected damage text on topmost layer)
	_popups_layer = Control.new()
	_popups_layer.name = "PopupsLayer"
	_popups_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_popups_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_popups_layer)


func _build_inspect_popup() -> void:
	_inspect_popup = SIC.StarlightInkPanel.new()
	_inspect_popup.name = "InspectPopup"
	_inspect_popup.custom_minimum_size = Vector2(230, 95)
	_inspect_popup.visible = false
	_inspect_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_inspect_popup)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 10
	vb.offset_right = -10
	vb.offset_top = 8
	vb.offset_bottom = -8
	_inspect_popup.add_child(vb)

	_inspect_title = Label.new()
	_inspect_title.name = "InspectTitle"
	_inspect_title.add_theme_font_size_override("font_size", 12)
	vb.add_child(_inspect_title)

	_inspect_body = Label.new()
	_inspect_body.name = "InspectBody"
	_inspect_body.add_theme_font_size_override("font_size", 11)
	_inspect_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_inspect_body)


func _build_top_bar() -> void:
	var top_bar := HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 12
	top_bar.offset_right = -12
	top_bar.offset_top = 10
	top_bar.offset_bottom = 58
	top_bar.add_theme_constant_override("separation", 10)
	_root.add_child(top_bar)

	# Title Sign / Round counter
	var title_panel := SIC.StarlightInkPanel.new()
	title_panel.custom_minimum_size = Vector2(170, 44)
	top_bar.add_child(title_panel)

	var title_vb := VBoxContainer.new()
	title_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	title_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_vb.offset_left = 10
	title_vb.offset_right = -10
	title_panel.add_child(title_vb)

	_round_label = Label.new()
	_round_label.name = "RoundLabel"
	_round_label.text = "★ ANSIBLE // ROUND 1"
	_round_label.add_theme_font_size_override("font_size", 12)
	title_vb.add_child(_round_label)

	var sub_hb := HBoxContainer.new()
	sub_hb.add_theme_constant_override("separation", 6)
	title_vb.add_child(sub_hb)

	_net_badge = Label.new()
	_net_badge.name = "NetBadge"
	_net_badge.text = "RUST-PARITY"
	_net_badge.add_theme_font_size_override("font_size", 9)
	sub_hb.add_child(_net_badge)

	_cam_badge = Label.new()
	_cam_badge.name = "CameraBadge"
	_cam_badge.text = "CAM // SWEEP"
	_cam_badge.add_theme_font_size_override("font_size", 9)
	sub_hb.add_child(_cam_badge)

	# Center: Frontier Dispatch Ticker
	_dispatch_panel = SIC.StarlightInkPanel.new()
	_dispatch_panel.name = "DispatchPanel"
	_dispatch_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dispatch_panel.custom_minimum_size = Vector2(240, 44)
	top_bar.add_child(_dispatch_panel)

	_dispatch_label = Label.new()
	_dispatch_label.name = "DispatchLabel"
	_dispatch_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dispatch_label.text = "★ DRAW IRON, DRIFTERS!"
	_dispatch_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dispatch_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dispatch_label.add_theme_font_size_override("font_size", 12)
	_dispatch_panel.add_child(_dispatch_label)

	# Right Utility Cluster: Settings [⚙] + Recolor [R]
	var util_hb := HBoxContainer.new()
	util_hb.add_theme_constant_override("separation", 6)
	top_bar.add_child(util_hb)

	_settings_btn = SIC.StarlightInkButton.new()
	_settings_btn.name = "SettingsButton"
	_settings_btn.text = "⚙"
	_settings_btn.custom_minimum_size = Vector2(48, 44)
	_settings_btn.pressed.connect(_on_settings_pressed)
	util_hb.add_child(_settings_btn)

	_palette_btn = SIC.StarlightInkButton.new()
	_palette_btn.name = "RecolorSquadButton"
	_palette_btn.text = "[R] SUNSET"
	_palette_btn.custom_minimum_size = Vector2(110, 44)
	_palette_btn.pressed.connect(func() -> void: recolor_squad_pressed.emit())
	util_hb.add_child(_palette_btn)


func _build_turn_queue() -> void:
	# 1. Wide/Medium vertical NEXT UP CTB panel (Top-Right)
	_turn_queue_panel = SIC.StarlightInkPanel.new()
	_turn_queue_panel.name = "VerticalTurnQueue"
	_turn_queue_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_turn_queue_panel.offset_left = -210
	_turn_queue_panel.offset_right = -12
	_turn_queue_panel.offset_top = 66
	_turn_queue_panel.offset_bottom = 280
	_turn_queue_panel.custom_minimum_size = Vector2(198, 200)
	_root.add_child(_turn_queue_panel)

	var v_outer := VBoxContainer.new()
	v_outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	v_outer.offset_left = 10
	v_outer.offset_right = -10
	v_outer.offset_top = 8
	v_outer.offset_bottom = -8
	v_outer.add_theme_constant_override("separation", 4)
	_turn_queue_panel.add_child(v_outer)

	var q_hdr := Label.new()
	q_hdr.text = tr("COMBAT_NEXT_UP")
	q_hdr.add_theme_font_size_override("font_size", 11)
	v_outer.add_child(q_hdr)

	_turn_queue_vbox = VBoxContainer.new()
	_turn_queue_vbox.name = "TurnOrderVBox"
	_turn_queue_vbox.add_theme_constant_override("separation", 4)
	v_outer.add_child(_turn_queue_vbox)

	# 2. Compact horizontal top CTB ticker
	_turn_ticker_panel = SIC.StarlightInkPanel.new()
	_turn_ticker_panel.name = "HorizontalTurnTicker"
	_turn_ticker_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_turn_ticker_panel.offset_left = 12
	_turn_ticker_panel.offset_right = -12
	_turn_ticker_panel.offset_top = 62
	_turn_ticker_panel.offset_bottom = 102
	_turn_ticker_panel.visible = false
	_root.add_child(_turn_ticker_panel)

	_turn_ticker_hbox = HBoxContainer.new()
	_turn_ticker_hbox.name = "TurnTickerHBox"
	_turn_ticker_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_turn_ticker_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_turn_ticker_hbox.offset_left = 8
	_turn_ticker_hbox.offset_right = -8
	_turn_ticker_hbox.offset_top = 4
	_turn_ticker_hbox.offset_bottom = -4
	_turn_ticker_hbox.add_theme_constant_override("separation", 6)
	_turn_ticker_panel.add_child(_turn_ticker_hbox)


func _build_squad_ledger() -> void:
	# Wide/Medium persistent squad panel (Bottom-Left)
	_squad_panel = SIC.StarlightInkPanel.new()
	_squad_panel.name = "DrifterSquadPanel"
	_squad_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_squad_panel.offset_left = 12
	_squad_panel.offset_right = 320
	_squad_panel.offset_top = -260
	_squad_panel.offset_bottom = -12
	_root.add_child(_squad_panel)

	var sq_outer := VBoxContainer.new()
	sq_outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	sq_outer.offset_left = 10
	sq_outer.offset_right = -10
	sq_outer.offset_top = 8
	sq_outer.offset_bottom = -8
	sq_outer.add_theme_constant_override("separation", 6)
	_squad_panel.add_child(sq_outer)

	var sq_hdr := Label.new()
	sq_hdr.text = tr("COMBAT_SQUAD")
	sq_hdr.add_theme_font_size_override("font_size", 12)
	sq_outer.add_child(sq_hdr)

	_squad_vbox = VBoxContainer.new()
	_squad_vbox.name = "SquadCardsVBox"
	_squad_vbox.add_theme_constant_override("separation", 6)
	sq_outer.add_child(_squad_vbox)

	# Compact slim bottom-left strip (~140dp wide, tappable to expand)
	_squad_compact_strip = SIC.StarlightInkPanel.new()
	_squad_compact_strip.name = "SquadCompactStrip"
	_squad_compact_strip.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_squad_compact_strip.offset_left = 8
	_squad_compact_strip.offset_right = 148
	_squad_compact_strip.offset_top = -140
	_squad_compact_strip.offset_bottom = -8
	_squad_compact_strip.visible = false
	_squad_compact_strip.gui_input.connect(_on_compact_squad_clicked)
	_root.add_child(_squad_compact_strip)

	_squad_compact_vbox = VBoxContainer.new()
	_squad_compact_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_squad_compact_vbox.offset_left = 6
	_squad_compact_vbox.offset_right = -6
	_squad_compact_vbox.offset_top = 4
	_squad_compact_vbox.offset_bottom = -4
	_squad_compact_vbox.add_theme_constant_override("separation", 4)
	_squad_compact_strip.add_child(_squad_compact_vbox)


func _on_compact_squad_clicked(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_squad_compact_expanded = not _squad_compact_expanded
		_play_sfx("revolver_tick")
		_squad_compact_strip.offset_top = -240 if _squad_compact_expanded else -140
		if _last_engine_ref != null:
			_refresh_squad_ledger(_last_engine_ref)


func _build_command_panel() -> void:
	# Uses StarlightInkSlidingPanel wrapper
	_command_slider = SIC.StarlightInkSlidingPanel.new()
	_command_slider.name = "CommandSlider"
	_command_slider.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_command_slider.offset_left = -560
	_command_slider.offset_right = -12
	_command_slider.offset_top = -230
	_command_slider.offset_bottom = -12
	_root.add_child(_command_slider)

	_command_panel_content = SIC.StarlightInkPanel.new()
	_command_panel_content.name = "CommandInkPanel"
	_command_panel_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_command_slider.add_child(_command_panel_content)

	# 1. Wide / Medium 2-column container
	_wide_command_container = HBoxContainer.new()
	_wide_command_container.name = "WideCommandContainer"
	_wide_command_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wide_command_container.offset_left = 12
	_wide_command_container.offset_right = -12
	_wide_command_container.offset_top = 10
	_wide_command_container.offset_bottom = -10
	_wide_command_container.add_theme_constant_override("separation", 14)
	_command_panel_content.add_child(_wide_command_container)

	# Left Column: Active Drifter + Cylinder AP + Readout + CTA buttons
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(210, 0)
	left_col.add_theme_constant_override("separation", 6)
	_wide_command_container.add_child(left_col)

	_actor_name_label = Label.new()
	_actor_name_label.name = "ActorNameLabel"
	_actor_name_label.text = "VEGA VANCE"
	_actor_name_label.add_theme_font_size_override("font_size", 14)
	left_col.add_child(_actor_name_label)

	_actor_role_label = Label.new()
	_actor_role_label.name = "ActorRoleLabel"
	_actor_role_label.text = "GUNSLINGER"
	_actor_role_label.add_theme_font_size_override("font_size", 10)
	left_col.add_child(_actor_role_label)

	_cylinder_gauge = SIC.RevolverCylinderGauge.new()
	_cylinder_gauge.name = "RevolverCylinderGauge"
	_cylinder_gauge.custom_minimum_size = Vector2(120, 48)
	left_col.add_child(_cylinder_gauge)

	_readout_label = Label.new()
	_readout_label.name = "ReadoutLabel"
	_readout_label.text = "Select a move."
	_readout_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_readout_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_readout_label.add_theme_font_size_override("font_size", 11)
	left_col.add_child(_readout_label)

	# Left CTA row: BACK / AIM / COMMIT
	var cta_hb := HBoxContainer.new()
	cta_hb.add_theme_constant_override("separation", 8)
	left_col.add_child(cta_hb)

	_back_btn = SIC.StarlightInkButton.new()
	_back_btn.name = "BackButton"
	_back_btn.text = tr("UI_CTA_BACK")
	_back_btn.custom_minimum_size = Vector2(72, 40)
	_back_btn.visible = false
	_back_btn.pressed.connect(_on_back_pressed)
	cta_hb.add_child(_back_btn)

	_aim_btn = SIC.StarlightInkButton.new()
	_aim_btn.name = "AimButton"
	_aim_btn.text = tr("UI_CTA_AIM")
	_aim_btn.custom_minimum_size = Vector2(100, 40)
	_aim_btn.pressed.connect(_on_aim_pressed)
	cta_hb.add_child(_aim_btn)

	_commit_btn = SIC.StarlightInkButton.new()
	_commit_btn.name = "CommitButton"
	_commit_btn.text = tr("UI_CTA_COMMIT")
	_commit_btn.custom_minimum_size = Vector2(100, 40)
	_commit_btn.visible = false
	_commit_btn.pressed.connect(_on_commit_pressed)
	cta_hb.add_child(_commit_btn)

	# Right Column: Core Command Deck / 3-Skill Loadout
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 6)
	_wide_command_container.add_child(right_col)

	var deck_hdr := Label.new()
	deck_hdr.text = tr("COMBAT_COMMAND")
	deck_hdr.add_theme_font_size_override("font_size", 11)
	right_col.add_child(deck_hdr)

	_command_rows_vbox = VBoxContainer.new()
	_command_rows_vbox.name = "CommandRowsVBox"
	_command_rows_vbox.add_theme_constant_override("separation", 4)
	right_col.add_child(_command_rows_vbox)

	for i in range(4):
		var btn := SIC.StarlightInkButton.new()
		btn.name = "SkillButton_%d" % i
		btn.custom_minimum_size = Vector2(0, 36)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_command_rows_vbox.add_child(btn)
		_skill_buttons.append(btn)

	# 2. Compact single-column container
	_compact_command_container = VBoxContainer.new()
	_compact_command_container.name = "CompactCommandContainer"
	_compact_command_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_compact_command_container.offset_left = 8
	_compact_command_container.offset_right = -8
	_compact_command_container.offset_top = 6
	_compact_command_container.offset_bottom = -6
	_compact_command_container.add_theme_constant_override("separation", 4)
	_compact_command_container.visible = false
	_command_panel_content.add_child(_compact_command_container)

	# Compact Steppers (< Prev / Next >)
	_prev_target_btn = SIC.StarlightInkButton.new()
	_prev_target_btn.name = "PrevTargetButton"
	_prev_target_btn.text = tr("COMBAT_PREV")
	_prev_target_btn.custom_minimum_size = Vector2(62, 38)
	_prev_target_btn.pressed.connect(func() -> void: step_target(-1))

	_next_target_btn = SIC.StarlightInkButton.new()
	_next_target_btn.name = "NextTargetButton"
	_next_target_btn.text = tr("COMBAT_NEXT")
	_next_target_btn.custom_minimum_size = Vector2(62, 38)
	_next_target_btn.pressed.connect(func() -> void: step_target(1))


func _build_enemy_banner() -> void:
	_enemy_banner = SIC.StarlightInkPanel.new()
	_enemy_banner.name = "EnemyTurnBanner"
	_enemy_banner.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_enemy_banner.offset_left = -440
	_enemy_banner.offset_right = -12
	_enemy_banner.offset_top = -75
	_enemy_banner.offset_bottom = -12
	_enemy_banner.visible = false
	_root.add_child(_enemy_banner)

	_enemy_banner_label = Label.new()
	_enemy_banner_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_enemy_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enemy_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_enemy_banner_label.text = "OUTLAW TURN IN PROGRESS..."
	_enemy_banner_label.add_theme_font_size_override("font_size", 13)
	_enemy_banner.add_child(_enemy_banner_label)


# ============================================================================
# Responsive Tier Layout & Styling
# ============================================================================

func _update_tier_layout() -> void:
	var is_compact := (_current_tier == 0) # Tier.COMPACT

	if is_compact:
		# Compact Turn Queue: horizontal ticker visible, vertical hidden
		_turn_queue_panel.visible = false
		_turn_ticker_panel.visible = true

		# Compact Squad: slim strip visible, full panel hidden
		_squad_panel.visible = false
		_squad_compact_strip.visible = true

		# Compact Command Slider: stacked single column
		_command_slider.offset_left = -310
		_command_slider.offset_right = -8
		_command_slider.offset_top = -250
		_command_slider.offset_bottom = -8
		_wide_command_container.visible = false
		_compact_command_container.visible = true
		_reparent_command_controls_for_compact()
	else:
		# Wide / Medium
		_turn_queue_panel.visible = true
		_turn_ticker_panel.visible = false
		_squad_panel.visible = true
		_squad_compact_strip.visible = false

		_command_slider.offset_left = -560
		_command_slider.offset_right = -12
		_command_slider.offset_top = -230
		_command_slider.offset_bottom = -12
		_wide_command_container.visible = true
		_compact_command_container.visible = false
		_reparent_command_controls_for_wide()

	_restyle_hud()


func _reparent_command_controls_for_compact() -> void:
	# Clear compact container
	for c in _compact_command_container.get_children():
		_compact_command_container.remove_child(c)

	# Compact Header: Name + role + compact AP cylinder
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	_compact_command_container.add_child(hdr)

	if _actor_name_label.get_parent():
		_actor_name_label.get_parent().remove_child(_actor_name_label)
	hdr.add_child(_actor_name_label)

	if _cylinder_gauge.get_parent():
		_cylinder_gauge.get_parent().remove_child(_cylinder_gauge)
	_cylinder_gauge.call("set_show_cartridges", false)
	_cylinder_gauge.custom_minimum_size = Vector2(48, 36)
	hdr.add_child(_cylinder_gauge)

	# Scrollable rows of moves
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 110)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_compact_command_container.add_child(scroll)

	if _command_rows_vbox.get_parent():
		_command_rows_vbox.get_parent().remove_child(_command_rows_vbox)
	_command_rows_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_command_rows_vbox)

	# Footer: Readout + Compact CTA bar
	if _readout_label.get_parent():
		_readout_label.get_parent().remove_child(_readout_label)
	_compact_command_container.add_child(_readout_label)

	var footer := HBoxContainer.new()
	footer.name = "CompactFooter"
	footer.add_theme_constant_override("separation", 4)
	_compact_command_container.add_child(footer)

	if _back_btn.get_parent():
		_back_btn.get_parent().remove_child(_back_btn)
	footer.add_child(_back_btn)

	if _prev_target_btn.get_parent():
		_prev_target_btn.get_parent().remove_child(_prev_target_btn)
	footer.add_child(_prev_target_btn)

	if _next_target_btn.get_parent():
		_next_target_btn.get_parent().remove_child(_next_target_btn)
	footer.add_child(_next_target_btn)

	if _aim_btn.get_parent():
		_aim_btn.get_parent().remove_child(_aim_btn)
	footer.add_child(_aim_btn)

	if _commit_btn.get_parent():
		_commit_btn.get_parent().remove_child(_commit_btn)
	footer.add_child(_commit_btn)

	_update_step_ui()


func _reparent_command_controls_for_wide() -> void:
	if _wide_command_container.get_child_count() < 2:
		return
	var left_col := _wide_command_container.get_child(0) as VBoxContainer
	var right_col := _wide_command_container.get_child(1) as VBoxContainer

	# Clear wide columns
	for c in left_col.get_children():
		left_col.remove_child(c)
	for c in right_col.get_children():
		right_col.remove_child(c)

	left_col.add_child(_actor_name_label)
	left_col.add_child(_actor_role_label)
	_cylinder_gauge.call("set_show_cartridges", true)
	_cylinder_gauge.custom_minimum_size = Vector2(120, 48)
	left_col.add_child(_cylinder_gauge)
	left_col.add_child(_readout_label)

	var cta_hb := HBoxContainer.new()
	cta_hb.add_theme_constant_override("separation", 8)
	left_col.add_child(cta_hb)

	if _back_btn.get_parent():
		_back_btn.get_parent().remove_child(_back_btn)
	cta_hb.add_child(_back_btn)

	if _aim_btn.get_parent():
		_aim_btn.get_parent().remove_child(_aim_btn)
	cta_hb.add_child(_aim_btn)

	if _commit_btn.get_parent():
		_commit_btn.get_parent().remove_child(_commit_btn)
	cta_hb.add_child(_commit_btn)

	var deck_hdr := Label.new()
	deck_hdr.text = tr("COMBAT_COMMAND")
	deck_hdr.add_theme_font_size_override("font_size", 11)
	right_col.add_child(deck_hdr)

	if _command_rows_vbox.get_parent():
		_command_rows_vbox.get_parent().remove_child(_command_rows_vbox)
	right_col.add_child(_command_rows_vbox)

	_update_step_ui()


func _restyle_hud() -> void:
	var pal: Dictionary = SIC.palette()
	var is_compact := (_current_tier == 0)
	var text_scale: float = AccessibilitySettings.text_scale
	if is_compact and text_scale > COMPACT_TEXT_SCALE_CAP:
		text_scale = COMPACT_TEXT_SCALE_CAP

	var slab := AccessibilitySettings.get_role_font("HeaderSlabSemiBold")
	var mono := AccessibilitySettings.get_role_font("MonoTelemetry")
	var body_semi := AccessibilitySettings.get_role_font("BodySansSemiBold")

	if _round_label != null:
		_round_label.add_theme_color_override("font_color", pal["primary"])
	if _dispatch_label != null:
		_dispatch_label.add_theme_color_override("font_color", pal["text_primary"])
	if _actor_name_label != null:
		_actor_name_label.add_theme_color_override("font_color", pal["primary"])
		if slab != null:
			_actor_name_label.add_theme_font_override("font", slab)
	if _actor_role_label != null:
		_actor_role_label.add_theme_color_override("font_color", pal["text_secondary"])
		if mono != null:
			_actor_role_label.add_theme_font_override("font", mono)
	if _readout_label != null:
		_readout_label.add_theme_color_override("font_color", pal["text_primary"])
		if body_semi != null:
			_readout_label.add_theme_font_override("font", body_semi)


func _update_button_prompts() -> void:
	var responsive := get_node_or_null("/root/ResponsiveLayout")
	var mode: int = int(responsive.get("current_input_mode")) if responsive != null else 0
	match mode:
		1: # Gamepad
			_aim_btn.text = "[A] " + tr("UI_CTA_AIM")
			_commit_btn.text = "[A] " + tr("UI_CTA_COMMIT")
			_back_btn.text = "[B] " + tr("UI_CTA_BACK")
		2: # Touch
			_aim_btn.text = tr("UI_CTA_AIM")
			_commit_btn.text = tr("UI_CTA_COMMIT")
			_back_btn.text = tr("UI_CTA_BACK")
		_: # Keyboard/Mouse
			_aim_btn.text = "[SPACE] " + tr("UI_CTA_AIM")
			_commit_btn.text = "[ENTER] " + tr("UI_CTA_COMMIT")
			_back_btn.text = "[ESC] " + tr("UI_CTA_BACK")


# ============================================================================
# 2-Step Targeting State Machine & Foliage
# ============================================================================

func _update_step_ui() -> void:
	var is_compact := (_current_tier == 0)
	if _step == Step.MOVE_SELECT:
		_aim_btn.visible = true
		_commit_btn.visible = false
		_back_btn.visible = false
		if _prev_target_btn != null:
			_prev_target_btn.visible = false
		if _next_target_btn != null:
			_next_target_btn.visible = false
		for btn in _skill_buttons:
			btn.modulate.a = 1.0
	else:
		_aim_btn.visible = false
		_commit_btn.visible = true
		_back_btn.visible = true
		if _prev_target_btn != null:
			_prev_target_btn.visible = is_compact
		if _next_target_btn != null:
			_next_target_btn.visible = is_compact
		# Dim unselected skills in Step 2
		for btn in _skill_buttons:
			var sid := String(btn.get_meta("skill_id", ""))
			btn.modulate.a = 1.0 if sid == _current_skill_id else 0.35

	_update_button_prompts()


func _on_aim_pressed() -> void:
	if not _input_unlocked:
		return
	var cost := _get_skill_cost(_current_skill_id)
	if cost > _active_ap:
		_play_sfx("dry_fire")
		_readout_label.text = tr("COMBAT_NOT_ENOUGH_AP")
		return
	_play_sfx("hammer_clack")
	set_step(Step.TARGET_AIM)


func _on_commit_pressed() -> void:
	if not _input_unlocked:
		return
	_play_sfx("hammer_clack")
	if _commit_btn != null and _commit_btn.has_method("play_tactile_press"):
		_commit_btn.call("play_tactile_press")
	confirm_action_pressed.emit()


func _on_back_pressed() -> void:
	_play_sfx("revolver_tick")
	set_step(Step.MOVE_SELECT)


func _get_skill_cost(skill_id: String) -> int:
	if _last_engine_ref == null:
		return 0
	var active := _last_engine_ref.get_combatant(_last_engine_ref.get_active_combatant_id())
	for s in active.get("skills", []):
		if String(s["id"]) == skill_id:
			return int(s.get("ap_cost", 0))
	return 0


func step_target(direction: int) -> void:
	if _last_engine_ref == null:
		return
	var enemies := _last_engine_ref.get_living_by_faction("enemy")
	if enemies.is_empty():
		return
	var idx := 0
	for i in range(enemies.size()):
		if String(enemies[i]["id"]) == _selected_target_id:
			idx = i
			break
	idx = posmod(idx + direction, enemies.size())
	_selected_target_id = String(enemies[idx]["id"])
	_play_sfx("revolver_tick")
	target_selected.emit(_selected_target_id)
	refresh_state(_last_engine_ref, _current_skill_id, _selected_target_id, _input_unlocked)


# ============================================================================
# State Refresh & Data Binding
# ============================================================================

func refresh_state(engine: BattleEngine, selected_skill_id: String, selected_target_id: String, input_unlocked: bool) -> void:
	_last_engine_ref = engine
	_current_skill_id = selected_skill_id
	_selected_target_id = selected_target_id
	_input_unlocked = input_unlocked

	_round_label.text = "★ ANSIBLE // ROUND %d" % int(engine.state.get("round", 1))

	var active_id := engine.get_active_combatant_id()
	var active := engine.get_combatant(active_id)
	var outcome := String(engine.state.get("outcome", "ongoing"))

	# Update CTB Turn Queue
	_refresh_turn_queue(engine)

	# Update Squad Ledger
	_refresh_squad_ledger(engine)

	# Update Enemy Overhead Plates
	_refresh_enemy_plates(engine)

	# Handle Outcome / Slide State
	if outcome != "ongoing":
		_slide_command_panel(false)
		_enemy_banner.visible = false
		return

	if active.is_empty() or String(active["faction"]) != "player" or not input_unlocked:
		_slide_command_panel(false)
		_enemy_banner.visible = not active.is_empty()
		if not active.is_empty():
			if String(active["faction"]) == "enemy":
				_enemy_banner_label.text = "☠ OUTLAW TURN — %s TAKING AIM!" % String(active["name"]).to_upper()
			else:
				_enemy_banner_label.text = "★ %s EXECUTING ACTION..." % String(active["name"]).to_upper()
		return

	# Player active turn
	_slide_command_panel(true)
	_enemy_banner.visible = false

	# Active Drifter Info
	_actor_name_label.text = String(active["name"]).to_upper()
	_actor_role_label.text = "%s // %s" % [String(active.get("species_label", "HUMAN")), String(active.get("role_label", "GUNSLINGER"))]

	# AP Gauge & Audio Ratchet
	var cur_ap := int(active.get("ap", 0))
	var max_ap := int(active.get("max_ap", 5))
	_active_ap = cur_ap
	_cylinder_gauge.call("set_ap", cur_ap, max_ap)
	if _last_ap != -1 and cur_ap != _last_ap:
		_play_sfx("cylinder_ratchet_%d" % clampi(cur_ap, 1, 5))
	_last_ap = cur_ap

	# Bind Skills
	_refresh_skills(active)
	_update_step_ui()


func _slide_command_panel(open: bool) -> void:
	if _command_slider == null:
		return
	var is_open: bool = bool(_command_slider.get("is_open"))
	if is_open == open:
		return
	if open:
		_play_sfx("drawer_slide")
		_command_slider.call("slide_in", true)
	else:
		_play_sfx("drawer_slide")
		_command_slider.call("slide_out", true)


func _refresh_turn_queue(engine: BattleEngine) -> void:
	var upcoming := engine.get_upcoming_turn_ids(6)

	# 1. Vertical Queue
	for child in _turn_queue_vbox.get_children():
		child.queue_free()
	# 2. Horizontal Ticker
	for child in _turn_ticker_hbox.get_children():
		child.queue_free()

	for i in range(upcoming.size()):
		var cid := upcoming[i]
		var c := engine.get_combatant(cid)
		if c.is_empty():
			continue

		var is_first := (i == 0)
		var is_player := String(c.get("faction")) == "player"

		# Vertical row
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_turn_queue_vbox.add_child(row)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(3, 16)
		bar.color = SIC.palette()["primary"] if is_player else SIC.palette()["danger"]
		row.add_child(bar)

		var name_lbl := Label.new()
		name_lbl.text = ("▶ " if is_first else "") + String(c["name"]).split(" ")[0].to_upper()
		name_lbl.add_theme_font_size_override("font_size", 10)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)

		# Live AV preview on selected move
		var av_lbl := Label.new()
		av_lbl.text = "AV %d" % int(10000 / maxi(1, int(c.get("speed", 10))))
		av_lbl.add_theme_font_size_override("font_size", 9)
		av_lbl.add_theme_color_override("font_color", SIC.palette()["text_secondary"])
		row.add_child(av_lbl)

		if not is_player:
			var badge := SIC.FoeBadge.new()
			badge.active = true
			row.add_child(badge)

		# Horizontal Chip
		var chip := SIC.StarlightInkPanel.new()
		chip.custom_minimum_size = Vector2(70, 28)
		_turn_ticker_hbox.add_child(chip)

		var chip_hb := HBoxContainer.new()
		chip_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		chip_hb.offset_left = 4
		chip_hb.offset_right = -4
		chip_hb.add_theme_constant_override("separation", 4)
		chip.add_child(chip_hb)

		var t_lbl := Label.new()
		t_lbl.text = String(c["name"]).split(" ")[0].substr(0, 4).to_upper()
		t_lbl.add_theme_font_size_override("font_size", 10)
		chip_hb.add_child(t_lbl)


func _refresh_squad_ledger(engine: BattleEngine) -> void:
	for child in _squad_vbox.get_children():
		child.queue_free()
	for child in _squad_compact_vbox.get_children():
		child.queue_free()

	var active_id := engine.get_active_combatant_id()
	for c in engine.state.get("combatants", []):
		if String(c["faction"]) != "player":
			continue

		var is_active := (String(c["id"]) == active_id)
		var hbar := SIC.HoloShieldBar.new()
		hbar.setup(String(c["name"]), false, is_active)
		hbar.set_stats(int(c["hp"]), int(c["max_hp"]), int(c.get("shield", 0)))
		_squad_vbox.add_child(hbar)

		# Status pills under HP bar
		var st_hb := HBoxContainer.new()
		st_hb.add_theme_constant_override("separation", 4)
		_squad_vbox.add_child(st_hb)
		for st in c.get("statuses", []):
			if int(st.get("turns_remaining", 0)) > 0:
				var pill := SIC.StatusPillWidget.new()
				pill.setup(String(st["kind"]))
				pill.set_turns(int(st["turns_remaining"]))
				st_hb.add_child(pill)

		# Compact strip row
		var c_row := HBoxContainer.new()
		c_row.add_theme_constant_override("separation", 4)
		_squad_compact_vbox.add_child(c_row)

		var c_name := Label.new()
		c_name.text = String(c["name"]).split(" ")[0].substr(0, 3).to_upper()
		c_name.add_theme_font_size_override("font_size", 9)
		c_row.add_child(c_name)

		var c_bar := ProgressBar.new()
		c_bar.custom_minimum_size = Vector2(60, 6)
		c_bar.max_value = int(c["max_hp"])
		c_bar.value = int(c["hp"])
		c_bar.show_percentage = false
		c_row.add_child(c_bar)


func _refresh_skills(active: Dictionary) -> void:
	var skills: Array = active.get("skills", [])
	var cur_ap: int = int(active.get("ap", 0))
	var selected_found: bool = false

	for i in range(_skill_buttons.size()):
		var btn := _skill_buttons[i]
		for conn in btn.pressed.get_connections():
			btn.pressed.disconnect(conn["callable"])

		if i < skills.size():
			var s: Dictionary = skills[i]
			var sid := String(s["id"])
			var cost := int(s.get("ap_cost", 0))
			var affordable := (cost <= cur_ap)
			btn.visible = true
			btn.disabled = not affordable
			btn.set_meta("skill_id", sid)

			var cost_tag := "FREE" if cost == 0 else ("%d AP" % cost)
			btn.text = "[%d] %s  (%s)" % [i + 1, String(s["name"]).to_upper(), cost_tag]
			btn.call("set_active", sid == _current_skill_id)

			btn.pressed.connect(func() -> void:
				_on_skill_button_clicked(sid, s)
			)

			if sid == _current_skill_id:
				selected_found = true
				_readout_label.text = String(s.get("description", ""))
		else:
			btn.visible = false

	if not selected_found and not skills.is_empty():
		_current_skill_id = String(skills[0]["id"])
		_readout_label.text = String(skills[0].get("description", ""))


func _on_skill_button_clicked(sid: String, skill_data: Dictionary) -> void:
	if sid == _current_skill_id and _step == Step.MOVE_SELECT:
		# Second tap advances to Step 2
		_on_aim_pressed()
		return

	_current_skill_id = sid
	_readout_label.text = String(skill_data.get("description", ""))
	_play_sfx("revolver_tick")
	skill_selected.emit(sid)
	_update_step_ui()


# ============================================================================
# Enemy Overhead Plates & Touch Swarm Ergonomics
# ============================================================================

func _refresh_enemy_plates(engine: BattleEngine) -> void:
	for c in engine.state.get("combatants", []):
		if String(c["faction"]) != "enemy":
			continue
		var cid := String(c["id"])
		var plate: Control
		if _enemy_plates.has(cid):
			plate = _enemy_plates[cid]
		else:
			plate = _create_enemy_plate(c)
			_enemy_plates[cid] = plate

		plate.visible = bool(c.get("alive", false))
		if plate.visible:
			_update_enemy_plate_content(plate, c, cid == _selected_target_id)


func _create_enemy_plate(c: Dictionary) -> Control:
	var cid := String(c["id"])
	var plate := SIC.StarlightInkPanel.new()
	plate.name = "EnemyPlate_" + cid
	plate.custom_minimum_size = Vector2(120, 48) # Minimum 48dp touch hit-slop
	plate.mouse_filter = Control.MOUSE_FILTER_STOP
	_enemy_plates_layer.add_child(plate)

	plate.gui_input.connect(func(event: InputEvent) -> void:
		_on_enemy_plate_gui_input(event, cid, c)
	)
	plate.mouse_entered.connect(func() -> void:
		_show_inspect_popup(c, plate.global_position)
	)
	plate.mouse_exited.connect(func() -> void:
		_hide_inspect_popup()
	)
	return plate


func _update_enemy_plate_content(plate: Control, c: Dictionary, is_targeted: bool) -> void:
	for ch in plate.get_children():
		ch.queue_free()

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 6
	vb.offset_right = -6
	vb.offset_top = 4
	vb.offset_bottom = -4
	vb.add_theme_constant_override("separation", 2)
	plate.add_child(vb)

	var name_lbl := Label.new()
	name_lbl.text = ("◎ " if is_targeted else "") + String(c["name"]).to_upper()
	name_lbl.add_theme_font_size_override("font_size", 10)
	name_lbl.add_theme_color_override("font_color", SIC.palette()["primary"] if is_targeted else SIC.palette()["text_primary"])
	vb.add_child(name_lbl)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(100, 6)
	bar.max_value = int(c["max_hp"])
	bar.value = int(c["hp"])
	bar.show_percentage = false
	vb.add_child(bar)


func _on_enemy_plate_gui_input(event: InputEvent, cid: String, c_data: Dictionary) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				# Start long-press timer (~350ms)
				var t := get_tree().create_timer(0.35)
				_long_press_timers[cid] = t
				t.timeout.connect(func() -> void:
					if _long_press_timers.get(cid) == t:
						_show_inspect_popup(c_data, _enemy_plates[cid].global_position)
				)
			else:
				# Released: tap/click selection
				_long_press_timers.erase(cid)
				_hide_inspect_popup()
				_on_enemy_plate_clicked(cid)


func _on_enemy_plate_clicked(cid: String) -> void:
	_selected_target_id = cid
	_play_sfx("revolver_tick")
	target_selected.emit(cid)
	if _step == Step.MOVE_SELECT:
		set_step(Step.TARGET_AIM)
	if _last_engine_ref != null:
		refresh_state(_last_engine_ref, _current_skill_id, _selected_target_id, _input_unlocked)


func _show_inspect_popup(c: Dictionary, screen_pos: Vector2) -> void:
	_inspect_title.text = "%s [%s]" % [String(c["name"]).to_upper(), String(c.get("faction", "ENEMY")).to_upper()]
	var intent_desc: String = String(c.get("pending_intent", "Guarding position"))
	_inspect_body.text = "HP: %d/%d  Shield: %d\nPending Intent: %s" % [
		int(c["hp"]), int(c["max_hp"]), int(c.get("shield", 0)), intent_desc
	]
	_inspect_popup.position = screen_pos + Vector2(0, 52)
	_inspect_popup.visible = true


func _hide_inspect_popup() -> void:
	if _inspect_popup != null:
		_inspect_popup.visible = false


func update_enemy_plate_positions(camera: Camera3D, actors: Dictionary) -> void:
	if camera == null:
		return
	for cid in _enemy_plates.keys():
		var plate: Control = _enemy_plates[cid]
		if not plate.visible or not actors.has(cid):
			continue
		var actor: Node3D = actors[cid]
		var world_p: Vector3 = actor.call("get_head_world_position")
		if camera.is_position_behind(world_p):
			plate.visible = false
			continue
		var screen_p := camera.unproject_position(world_p)
		plate.position = screen_p - Vector2(plate.size.x * 0.5, plate.size.y + 12.0)


# ============================================================================
# Modals & Battle End (<= 88% height cap)
# ============================================================================

func _on_settings_pressed() -> void:
	_play_sfx("drawer_slide")
	settings_opened.emit()
	var modal_scene := load("res://scenes/SettingsModal.tscn") as PackedScene
	if modal_scene != null:
		var modal: Control = modal_scene.instantiate()
		_modal_presenter.call("present", modal)
		if modal.has_signal("closed"):
			modal.connect("closed", func() -> void:
				_modal_presenter.call("close_current")
			)


func show_battle_end(outcome: String, scrap: int, holo_data: int) -> void:
	_slide_command_panel(false)
	_enemy_banner.visible = false

	var end_panel := SIC.StarlightInkPanel.new()
	end_panel.name = "BattleEndPanel"
	end_panel.custom_minimum_size = Vector2(400, 220)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 16
	vb.offset_right = -16
	vb.offset_top = 16
	vb.offset_bottom = -16
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	end_panel.add_child(vb)

	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text = tr("UI_BANNER_BOUNTY") if outcome == "victory" else tr("UI_BANNER_DEFEAT")
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", SIC.palette()["primary"] if outcome == "victory" else SIC.palette()["danger"])
	vb.add_child(title)

	var body := Label.new()
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = "Salvage Recovered:\n+%d Scrap  |  +%d Holo-Data" % [scrap, holo_data]
	body.add_theme_font_size_override("font_size", 13)
	vb.add_child(body)

	var restart_btn := SIC.StarlightInkButton.new()
	restart_btn.text = tr("COMBAT_RIDE_AGAIN")
	restart_btn.custom_minimum_size = Vector2(240, 44)
	restart_btn.pressed.connect(func() -> void:
		_modal_presenter.call("close_current")
		restart_battle_pressed.emit()
	)
	vb.add_child(restart_btn)

	_modal_presenter.call("present", end_panel)


func hide_battle_end() -> void:
	if _modal_presenter != null:
		_modal_presenter.call("close_current")


func set_boot_gate_visible(active: bool, reason: String = "") -> void:
	if not active:
		_modal_presenter.call("close_current")
		return

	var gate_panel := SIC.StarlightInkPanel.new()
	gate_panel.name = "BootGatePanel"
	gate_panel.custom_minimum_size = Vector2(420, 200)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 16
	vb.offset_right = -16
	vb.offset_top = 16
	vb.offset_bottom = -16
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	gate_panel.add_child(vb)

	var title := Label.new()
	title.text = tr("COMBAT_CONNECTION_REQUIRED")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", SIC.palette()["danger"])
	vb.add_child(title)

	var body := Label.new()
	body.text = reason if reason != "" else "Unable to reach Ansible frontier servers."
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 12)
	vb.add_child(body)

	var retry_btn := SIC.StarlightInkButton.new()
	retry_btn.text = tr("COMBAT_RETRY_CONNECTION")
	retry_btn.custom_minimum_size = Vector2(200, 44)
	retry_btn.pressed.connect(func() -> void:
		_modal_presenter.call("close_current")
		retry_connection_pressed.emit()
	)
	vb.add_child(retry_btn)

	_modal_presenter.call("present", gate_panel)


func set_camera_label(label: String) -> void:
	if _cam_badge != null:
		_cam_badge.text = label


func set_network_label(label: String) -> void:
	if _net_badge != null:
		_net_badge.text = label


func set_palette_label(preset_name: String) -> void:
	if _palette_btn != null:
		_palette_btn.text = "[R] " + preset_name.to_upper()


func set_dispatch(msg: String) -> void:
	if _dispatch_label != null:
		_dispatch_label.text = msg


func spawn_floating_popup(camera: Camera3D, world_pos: Vector3, text: String, color: Color) -> void:
	if camera == null or camera.is_position_behind(world_pos):
		return
	var screen_p := camera.unproject_position(world_pos)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08, 1.0))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.position = Vector2(clampf(screen_p.x - 40.0, 30.0, 1150.0), maxf(120.0, screen_p.y - 15.0))
	_popups_layer.add_child(lbl)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 60.0, 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.95).set_delay(0.2)
	tw.chain().tween_callback(lbl.queue_free)
