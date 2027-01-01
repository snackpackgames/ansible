class_name CombatSituationsHUD
extends Control

## Adaptive Unbounded Combat Situations HUD & Atmosphere Layering (#69 / #97).
## Tucked beneath the Turn Order strip on the left side:
## - 0 active: hidden
## - 1–2 active: compact tappable Situation Pills with quick tooltip/details
## - 3+ active (supports 5+ chaos fights): auto-collapses into '⚡ N CONDITIONS ▾' badge button
##   opening a scrollable Starlight Ink overlay drawer showing every situation's rule text and Timed Hazard AV countdown
## - Atmosphere layering hook: highest-priority biome drives lighting/skybox tint,
##   up to 2 secondary hazards layer lightweight particle/ambient accents.

signal situation_tapped(situation_id: String)
signal drawer_toggled(is_open: bool)

const PRESET_CATALOG := {
	"static_storm": {
		"title": "Static Storm",
		"mode": "Timed CTB Hazard + Rule",
		"rule_text": "+20% Tech potency; periodic lightning deals light EMP + Shock chance.",
		"is_timed_hazard": true,
		"priority": 10,
		"ambient_accent": "lightning_sparks",
		"skybox_tint": Color(0.18, 0.22, 0.35, 1.0),
	},
	"thermal_surge": {
		"title": "Thermal Surge",
		"mode": "Timed CTB Hazard + Rule",
		"rule_text": "Burn DoT deals +35% damage; periodic solar flare scorches un-Guarded foes.",
		"is_timed_hazard": true,
		"priority": 9,
		"ambient_accent": "heat_haze",
		"skybox_tint": Color(0.35, 0.15, 0.10, 1.0),
	},
	"close_quarters": {
		"title": "Close Quarters",
		"mode": "Passive Rule",
		"rule_text": "+20% Crit Chance and -15% Evasion for all combatants.",
		"is_timed_hazard": false,
		"priority": 5,
		"ambient_accent": "dust_motes",
		"skybox_tint": Color(0.20, 0.18, 0.15, 1.0),
	},
	"heavy_gravity": {
		"title": "Heavy Gravity",
		"mode": "CTB / Mitigation Rule",
		"rule_text": "Heavy 125% CTB skills incur +15% extra recovery; all gain +15% Grit.",
		"is_timed_hazard": false,
		"priority": 6,
		"ambient_accent": "heavy_fog",
		"skybox_tint": Color(0.15, 0.12, 0.22, 1.0),
	},
	"jamming_field": {
		"title": "Jamming Field",
		"mode": "Accuracy Rule",
		"rule_text": "-15% base Hit chance on non-SureHit attacks unless target is Marked.",
		"is_timed_hazard": false,
		"priority": 4,
		"ambient_accent": "holo_glitch",
		"skybox_tint": Color(0.12, 0.15, 0.18, 1.0),
	},
	"zero_g_drift": {
		"title": "Zero-G Drift",
		"mode": "Timeline / Bounce Rule",
		"rule_text": "AV Delay & Advance are +50% stronger; Ricochet gains +1 extra bounce.",
		"is_timed_hazard": false,
		"priority": 7,
		"ambient_accent": "space_dust",
		"skybox_tint": Color(0.08, 0.08, 0.18, 1.0),
	},
	"corrosive_fog": {
		"title": "Corrosive Fog",
		"mode": "Armor Rule",
		"rule_text": "-20% effective Grit mitigation for all; Shred lasts +1 turn.",
		"is_timed_hazard": false,
		"priority": 8,
		"ambient_accent": "green_mist",
		"skybox_tint": Color(0.14, 0.22, 0.12, 1.0),
	},
	"overcharged_grid": {
		"title": "Overcharged Grid",
		"mode": "Resource Rule",
		"rule_text": "Squad starts with +1 bonus AP; Overclock buffs grant +45% instead of +30%.",
		"is_timed_hazard": false,
		"priority": 8,
		"ambient_accent": "electric_glow",
		"skybox_tint": Color(0.10, 0.25, 0.28, 1.0),
	},
}

var _active_situations: Array[Dictionary] = []
var _pill_container: HBoxContainer
var _collapse_button: Button
var _drawer_panel: PanelContainer
var _drawer_scroll: ScrollContainer
var _drawer_vbox: VBoxContainer
var _drawer_open: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(260, 36)
	_build_ui()


func _build_ui() -> void:
	# 1–2 Pill container
	_pill_container = HBoxContainer.new()
	_pill_container.name = "SituationPills"
	_pill_container.add_theme_constant_override("separation", 6)
	add_child(_pill_container)

	# 3+ Collapse button
	_collapse_button = Button.new()
	_collapse_button.name = "ConditionsBadge"
	_collapse_button.custom_minimum_size = Vector2(160, 32)
	_collapse_button.visible = false
	_collapse_button.pressed.connect(_toggle_drawer)
	add_child(_collapse_button)

	# Scrollable Starlight Ink drawer overlay
	_drawer_panel = PanelContainer.new()
	_drawer_panel.name = "ConditionsDrawer"
	_drawer_panel.visible = false
	_drawer_panel.custom_minimum_size = Vector2(320, 240)
	_drawer_panel.position = Vector2(0, 38)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.06, 0.12, 0.96)
	sb.border_color = Color(0.85, 0.75, 0.45, 0.9)
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_drawer_panel.add_theme_stylebox_override("panel", sb)

	_drawer_scroll = ScrollContainer.new()
	_drawer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_drawer_panel.add_child(_drawer_scroll)

	_drawer_vbox = VBoxContainer.new()
	_drawer_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drawer_vbox.add_theme_constant_override("separation", 8)
	_drawer_scroll.add_child(_drawer_vbox)

	add_child(_drawer_panel)
	_update_visibility()


func set_situations(situations: Array) -> void:
	_active_situations.clear()
	for s in situations:
		if s is Dictionary:
			var sid: String = String(s.get("id", s.get("situation_id", ""))).to_lower()
			var preset: Dictionary = PRESET_CATALOG.get(sid, {})
			var merged := s.duplicate()
			if not preset.is_empty():
				for k in preset.keys():
					if not merged.has(k):
						merged[k] = preset[k]
			_active_situations.append(merged)
		elif s is String:
			var sid: String = (s as String).to_lower()
			var preset: Dictionary = PRESET_CATALOG.get(sid, {
				"title": sid.capitalize(),
				"mode": "Passive Rule",
				"rule_text": "Active combat condition.",
				"is_timed_hazard": false,
				"priority": 1,
			})
			var it := preset.duplicate()
			it["id"] = sid
			_active_situations.append(it)

	_rebuild_display()


func get_active_count() -> int:
	return _active_situations.size()


func _rebuild_display() -> void:
	# Clear pills
	for child in _pill_container.get_children():
		child.queue_free()
	# Clear drawer
	for child in _drawer_vbox.get_children():
		child.queue_free()

	var count := _active_situations.size()
	if count == 0:
		visible = false
		_drawer_open = false
		_drawer_panel.visible = false
		return

	visible = true

	if count <= 2:
		# 1–2 Active Situations: Show pills
		_pill_container.visible = true
		_collapse_button.visible = false
		_drawer_panel.visible = false
		_drawer_open = false

		for sit in _active_situations:
			var pill := _create_situation_pill(sit)
			_pill_container.add_child(pill)
	else:
		# 3+ Active Situations (including 5+ chaos fights): Auto-collapse
		_pill_container.visible = false
		_collapse_button.visible = true
		_collapse_button.text = "⚡ %d CONDITIONS ▾" % count

		# Populate drawer
		var title_label := Label.new()
		title_label.text = "ACTIVE COMBAT CONDITIONS (%d)" % count
		title_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35, 1.0))
		title_label.add_theme_font_size_override("font_size", 13)
		_drawer_vbox.add_child(title_label)

		for sit in _active_situations:
			var entry := _create_drawer_entry(sit)
			_drawer_vbox.add_child(entry)


func _create_situation_pill(sit: Dictionary) -> Button:
	var btn := Button.new()
	var title: String = String(sit.get("title", "Condition"))
	var is_timed: bool = bool(sit.get("is_timed_hazard", false))
	var prefix := "⚡ " if is_timed else "✦ "
	btn.text = prefix + title
	btn.tooltip_text = String(sit.get("rule_text", ""))

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.08, 0.18, 0.92)
	sb.border_color = Color(1.0, 0.65, 0.20, 0.90) if is_timed else Color(0.35, 0.85, 0.95, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)

	var sid: String = String(sit.get("id", ""))
	btn.pressed.connect(func() -> void:
		situation_tapped.emit(sid)
	)
	return btn


func _create_drawer_entry(sit: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)

	var title_bar := HBoxContainer.new()
	var title_lbl := Label.new()
	var is_timed: bool = bool(sit.get("is_timed_hazard", false))
	title_lbl.text = ("⚡ " if is_timed else "✦ ") + String(sit.get("title", "Condition"))
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25, 1.0) if is_timed else Color(0.4, 0.9, 1.0, 1.0))
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_bar.add_child(title_lbl)

	if is_timed:
		var av_val: int = int(sit.get("current_av", 100))
		var av_lbl := Label.new()
		av_lbl.text = " [AV: %d]" % av_val
		av_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.25, 1.0))
		av_lbl.add_theme_font_size_override("font_size", 11)
		title_bar.add_child(av_lbl)

	box.add_child(title_bar)

	var desc_lbl := Label.new()
	desc_lbl.text = String(sit.get("rule_text", ""))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_color_override("font_color", Color(0.85, 0.85, 0.88, 0.9))
	desc_lbl.add_theme_font_size_override("font_size", 11)
	box.add_child(desc_lbl)

	return box


func _toggle_drawer() -> void:
	_drawer_open = not _drawer_open
	_drawer_panel.visible = _drawer_open
	drawer_toggled.emit(_drawer_open)


func _update_visibility() -> void:
	visible = not _active_situations.is_empty()


## Arena atmosphere layering hook per #69:
## Highest-priority biome situation drives base lighting/skybox tint,
## while up to 2 secondary hazards layer lightweight particle/ambient accents.
func get_atmosphere_layering() -> Dictionary:
	if _active_situations.is_empty():
		return {
			"primary_situation_id": "",
			"skybox_tint": Color.WHITE,
			"secondary_accents": [],
		}

	# Sort by priority descending
	var sorted := _active_situations.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("priority", 0)) > int(b.get("priority", 0))
	)

	var primary := sorted[0]
	var primary_id := String(primary.get("id", ""))
	var skybox_tint: Color = primary.get("skybox_tint", Color.WHITE)

	var accents: Array[String] = []
	for i in range(1, mini(3, sorted.size())):
		var acc: String = String(sorted[i].get("ambient_accent", ""))
		if acc != "" and not accents.has(acc):
			accents.append(acc)

	return {
		"primary_situation_id": primary_id,
		"skybox_tint": skybox_tint,
		"secondary_accents": accents,
	}
