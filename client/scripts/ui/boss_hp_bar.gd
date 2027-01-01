class_name BossHPBar
extends Control

## Top-Center Starlight Ink Boss Nameplate & HP Bar (#69 / #97).
## Features:
## - Segmented continuous HP bar with phase threshold notches (2–3 phases)
## - Diagonal-hatched Holo-Shield overlay with (+N) monospace readout
## - Visible Steady status pill (2-turn post-Stun immunity) + debuff/buff indicators
## - Active Pending Intent telegraph callouts (⚠ SKILL, ⚡ BREAK, ⚠ UNSTOPPABLE)
## - Stacked slim bars for 2 co-bosses
## - Adapts between Web 16:9 and Mobile Portrait

const SIC := preload("res://scripts/ui/starlight_ink_components.gd")

var _container: VBoxContainer
var _boss_entries: Array[Dictionary] = [] # [{node, data}]
var _phase_notches: Array[float] = [0.5] # 50% for 2-phase default


func _init() -> void:
	custom_minimum_size = Vector2(360, 48)
	_container = VBoxContainer.new()
	_container.name = "BossBarsContainer"
	_container.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_container.alignment = BoxContainer.ALIGNMENT_CENTER
	_container.add_theme_constant_override("separation", 6)
	add_child(_container)


func set_phase_notches(notches: Array[float]) -> void:
	_phase_notches = notches


func update_bosses(bosses: Array[Dictionary], targeted_by_interrupt: bool = false) -> void:
	# Clear existing children
	for child in _container.get_children():
		child.queue_free()
	_boss_entries.clear()

	if bosses.is_empty():
		visible = false
		return

	visible = true
	var is_co_boss := bosses.size() > 1

	for boss_data in bosses:
		var bar_node := _build_boss_bar(boss_data, is_co_boss, targeted_by_interrupt)
		_container.add_child(bar_node)
		_boss_entries.append({"node": bar_node, "data": boss_data})


func _has_status(data: Dictionary, kind: String) -> bool:
	for s in data.get("statuses", []):
		if String(s.get("kind", "")).to_lower() == kind.to_lower() and int(s.get("turns_remaining", 1)) > 0:
			return true
	return false


func _build_boss_bar(data: Dictionary, is_slim: bool, targeted_by_interrupt: bool) -> Control:
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(320 if is_slim else 380, 36 if is_slim else 46)
	root.add_theme_constant_override("separation", 2)

	# --- Header: Name + Phase / Boss Tag + Steady / Intent ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)

	var name_label := Label.new()
	var b_name: String = String(data.get("name", "BOSS")).to_upper()
	name_label.text = "★ " + b_name
	name_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.35, 1.0))
	header.add_child(name_label)

	var phase_idx: int = int(data.get("phase", 1))
	var phase_badge := Label.new()
	phase_badge.text = "PHASE %d" % phase_idx
	phase_badge.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75, 1.0))
	header.add_child(phase_badge)

	# Status pips (e.g. STEADY)
	var is_steady := _has_status(data, "steady")
	if is_steady:
		var steady_pill := Label.new()
		steady_pill.text = "[STEADY 2T]"
		steady_pill.add_theme_color_override("font_color", Color(0.35, 0.95, 1.0, 1.0))
		header.add_child(steady_pill)

	# Spacer
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	# Active Pending Intent callout
	var intent: Dictionary = data.get("pending_intent", {})
	if intent.is_empty() and data.has("intent_skill"):
		intent = {
			"skill_id": data.get("intent_skill", ""),
			"interruptible": data.get("interruptible", true),
		}

	if not intent.is_empty():
		var intent_label := Label.new()
		var is_interruptible: bool = bool(intent.get("interruptible", true))
		var skill_name: String = String(intent.get("skill_id", "STRIKE")).to_upper()

		# Strictly suppress BREAK if steady or not interruptible
		if not is_interruptible:
			intent_label.text = "⚠ UNSTOPPABLE: " + skill_name
			intent_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.35, 1.0))
		elif targeted_by_interrupt and not is_steady:
			intent_label.text = "⚡ BREAK: " + skill_name
			intent_label.add_theme_color_override("font_color", Color(0.22, 0.94, 1.0, 1.0))
		else:
			intent_label.text = "⚠ " + skill_name
			intent_label.add_theme_color_override("font_color", Color(1.0, 0.65, 0.20, 1.0))
		header.add_child(intent_label)

	root.add_child(header)

	# --- HP + Holo-Shield Bar with Phase Notches ---
	var cur_hp: int = int(data.get("hp", 100))
	var max_hp: int = maxi(1, int(data.get("max_hp", 100)))
	var shield: int = int(data.get("holo_shield", data.get("shield", 0)))
	var hp_ratio := clampf(float(cur_hp) / float(max_hp), 0.0, 1.0)

	var bar_height: float = 12.0 if is_slim else 16.0
	var bar_panel := Control.new()
	bar_panel.custom_minimum_size = Vector2(0, bar_height)
	bar_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Draw logic: Background + HP fill + Shield overlay + Phase notches
	bar_panel.draw.connect(func() -> void:
		var w := bar_panel.size.x
		var h := bar_panel.size.y
		# BG
		bar_panel.draw_rect(Rect2(0, 0, w, h), Color(0.10, 0.08, 0.12, 0.95))

		# HP fill (Crimson / Orange gradient)
		var hp_w := w * hp_ratio
		if hp_w > 0:
			bar_panel.draw_rect(Rect2(0, 0, hp_w, h), Color(0.92, 0.24, 0.30, 1.0))

		# Holo-Shield overlay
		if shield > 0:
			var shield_ratio := clampf(float(shield) / float(max_hp), 0.0, 1.0)
			var s_w := minf(w * shield_ratio, w)
			# Diagonal hatching style
			bar_panel.draw_rect(Rect2(0, 0, s_w, h), Color(0.22, 0.94, 1.0, 0.35))
			var x_step := 8.0
			var x := 0.0
			while x < s_w:
				bar_panel.draw_line(Vector2(x, h), Vector2(minf(x + h, s_w), 0), Color(0.22, 0.94, 1.0, 0.70), 1.5)
				x += x_step

		# Phase threshold notches (drawn at notch % of width)
		for notch_pct in _phase_notches:
			var nx := w * notch_pct
			bar_panel.draw_line(Vector2(nx, 0), Vector2(nx, h), Color(1.0, 0.95, 0.85, 0.95), 2.0)
			# Small diamond notch head
			bar_panel.draw_line(Vector2(nx - 2, 0), Vector2(nx + 2, 0), Color(1.0, 0.95, 0.85, 1.0), 2.0)

		# Border outline
		bar_panel.draw_rect(Rect2(0, 0, w, h), Color(0.76, 0.66, 0.50, 0.8), false, 1.0)
	)
	root.add_child(bar_panel)

	# --- Readout row: HP number + Shield (+N) ---
	var readout := HBoxContainer.new()
	var hp_text := Label.new()
	hp_text.text = "%d / %d" % [cur_hp, max_hp]
	hp_text.add_theme_font_size_override("font_size", 11)
	hp_text.add_theme_color_override("font_color", Color(0.85, 0.82, 0.78, 0.9))
	readout.add_child(hp_text)

	if shield > 0:
		var shield_text := Label.new()
		shield_text.text = " (+%d SHIELD)" % shield
		shield_text.add_theme_font_size_override("font_size", 11)
		shield_text.add_theme_color_override("font_color", Color(0.22, 0.94, 1.0, 1.0))
		readout.add_child(shield_text)

	root.add_child(readout)
	return root
