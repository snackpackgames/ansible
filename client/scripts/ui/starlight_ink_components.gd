class_name StarlightInkComponents
extends RefCounted
## StarlightInkComponents: Reusable production Starlight Ink UI components,
## Tactile CTA buttons, sliding panels, unboxed command lists, revolver cylinder AP gauges,
## colorblind-safe 11-status grammar, and Holo-Shield bars fully integrated with AccessibilitySettings.


class StarlightInkButton:
	extends Button
	
	var is_cta: bool = true
	
	func _ready() -> void:
		custom_minimum_size = Vector2(maxf(custom_minimum_size.x, 48.0), maxf(custom_minimum_size.y, 48.0))
		focus_mode = FOCUS_ALL
		pressed.connect(_on_pressed_action)
	
	func _on_pressed_action() -> void:
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.play_ui_sfx("ui_revolver_tick")


class StarlightInkSlidingPanel:
	extends Control
	
	var is_open: bool = false
	
	func slide_in(animated: bool = true) -> void:
		is_open = true
		visible = true
		var rm := AccessibilitySettings.reduced_motion
		if rm or not animated:
			modulate.a = 1.0
			position.x = 0.0
			return
		
		# Standard horizontal slide (0.65s IN, 40px cubic ease)
		var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(self, "position:x", 0.0, 0.65)
		tween.tween_property(self, "modulate:a", 1.0, 0.65)
	
	func slide_out(animated: bool = true) -> void:
		is_open = false
		var rm := AccessibilitySettings.reduced_motion
		if rm or not animated:
			modulate.a = 0.0
			visible = false
			return
		
		var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tween.tween_property(self, "position:x", -40.0, 0.55)
		tween.tween_property(self, "modulate:a", 0.0, 0.55)
		await tween.finished
		visible = false


class RevolverCylinderGauge:
	extends HBoxContainer
	
	var max_ap: int = 5
	var current_ap: int = 5
	
	func set_ap(current: int, maximum: int = 5) -> void:
		current_ap = clampi(current, 0, maximum)
		max_ap = maximum
		for child in get_children():
			child.queue_free()
		
		for i in range(max_ap):
			var chamber := Panel.new()
			chamber.custom_minimum_size = Vector2(24, 32)
			var style := StyleBoxFlat.new()
			if i < current_ap:
				style.bg_color = AccessibilitySettings.get_current_palette()["primary"]
				style.border_color = AccessibilitySettings.get_current_palette()["text_primary"]
			else:
				style.bg_color = Color(0.1, 0.1, 0.1, 0.5)
				style.border_color = AccessibilitySettings.get_current_palette()["text_secondary"]
			style.border_width_left = 1
			style.border_width_right = 1
			style.border_width_top = 1
			style.border_width_bottom = 1
			chamber.add_theme_stylebox_override("panel", style)
			add_child(chamber)


class StatusPillWidget:
	extends PanelContainer
	
	const CANONICAL_STATUSES := {
		"Guard": {"type": "buff", "pip": "▲"},
		"Taunt": {"type": "buff", "pip": "▲"},
		"Overclock": {"type": "buff", "pip": "▲"},
		"Haste": {"type": "buff", "pip": "▲"},
		"Burn": {"type": "debuff", "pip": "▼"},
		"Shock": {"type": "debuff", "pip": "▼"},
		"Marked": {"type": "debuff", "pip": "▼"},
		"Shred": {"type": "debuff", "pip": "▼"},
		"Blind": {"type": "debuff", "pip": "▼"},
		"Slow": {"type": "debuff", "pip": "▼"},
		"Stun": {"type": "debuff", "pip": "▼"}
	}
	
	var status_name: String = "Guard"
	var stacks_or_turns: String = "1"
	
	func setup(p_status: String, p_stacks: String = "") -> void:
		status_name = p_status
		stacks_or_turns = p_stacks
		
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 4)
		
		var info = CANONICAL_STATUSES.get(status_name, {"type": "buff", "pip": "▲"})
		var is_buff = (info["type"] == "buff")
		
		var pip_lbl := Label.new()
		pip_lbl.text = info["pip"]
		hbox.add_child(pip_lbl)
		
		var text_lbl := Label.new()
		text_lbl.text = status_name + ((" " + stacks_or_turns) if stacks_or_turns != "" else "")
		TextOverflow.configure_tight_chrome(text_lbl, 13)
		hbox.add_child(text_lbl)
		
		add_child(hbox)
		
		var style := StyleBoxFlat.new()
		style.bg_color = AccessibilitySettings.get_current_palette()["buff"] if is_buff else AccessibilitySettings.get_current_palette()["danger"]
		style.bg_color.a = 0.25
		style.border_color = AccessibilitySettings.get_current_palette()["buff"] if is_buff else AccessibilitySettings.get_current_palette()["danger"]
		style.border_width_left = 1
		style.border_width_right = 1
		style.border_width_top = 1
		style.border_width_bottom = 1
		style.corner_radius_top_left = 6 if is_buff else 2
		style.corner_radius_bottom_left = 6 if is_buff else 2
		style.corner_radius_top_right = 6 if is_buff else 2
		style.corner_radius_bottom_right = 6 if is_buff else 2
		add_theme_stylebox_override("panel", style)


class HoloShieldBar:
	extends VBoxContainer
	
	var hp_current: int = 100
	var hp_max: int = 100
	var shield_current: int = 25
	
	func set_stats(curr_hp: int, max_hp: int, shield: int) -> void:
		hp_current = curr_hp
		hp_max = max_hp
		shield_current = shield
		
		for child in get_children():
			child.queue_free()
		
		var bar_hbox := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = "HP: %d/%d (+%d)" % [hp_current, hp_max, shield_current]
		TextOverflow.configure_tight_chrome(lbl, 13)
		bar_hbox.add_child(lbl)
		add_child(bar_hbox)
