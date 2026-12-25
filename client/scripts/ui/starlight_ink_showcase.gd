extends Control
## StarlightInkShowcase: every Starlight Ink component on one 1280x720 screen, for the GUT
## settings matrix (accent presets x opaque panels x Reduced Motion x text scale x pseudo-loc)
## and for eyeballing the kit in the editor or a movie render. Not shipped in a player flow.

const SIC := preload("res://scripts/ui/starlight_ink_components.gd")

var panels: Array[Control] = []
var buttons: Array[Button] = []
var command_list: Control
var cylinder: Control
var star: Control
var pills: Array[Control] = []
var friend_bars: Array[Control] = []
var foe_bars: Array[Control] = []
var sliding_panel: Control

var _built := false
var _bg: ColorRect


func _ready() -> void:
	build()


func build() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.name = "Ground"
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_bg = bg

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	margin.add_child(columns)

	# Column 1: commands + CTAs
	var col1 := VBoxContainer.new()
	col1.add_theme_constant_override("separation", 12)
	col1.custom_minimum_size = Vector2(300, 0)
	columns.add_child(col1)
	var cmd_panel := _panel(col1, "Commands")
	command_list = SIC.StarlightInkCommandList.new()
	cmd_panel.get_child(0).add_child(command_list)
	command_list.set_commands([
		{"label": "Attack", "cost": "+1"},
		{"label": "Fan the Hammer", "cost": "••"},
		{"label": "Guard", "cost": "•"},
		{"label": "Item", "cost": "•"},
		{"label": "Retreat", "cost": "•••", "disabled": true},
	])
	var cta_row := HFlowContainer.new()
	cta_row.add_theme_constant_override("h_separation", 8)
	cta_row.add_theme_constant_override("v_separation", 8)
	col1.add_child(cta_row)
	for spec in [["AIM", false], ["COMMIT", true], ["BACK", false]]:
		var b := SIC.StarlightInkButton.new()
		b.set_meta("label_key", spec[0])
		b.is_active = spec[1]
		cta_row.add_child(b)
		buttons.append(b)

	# Column 2: squad, AP, status grammar
	var col2 := VBoxContainer.new()
	col2.add_theme_constant_override("separation", 12)
	col2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(col2)
	var squad := _panel(col2, "Squad")
	var squad_box: VBoxContainer = squad.get_child(0)
	var f1 := SIC.HoloShieldBar.new()
	f1.setup("Y33-H4W", false, true)
	f1.set_stats(80, 100, 30)
	squad_box.add_child(f1)
	var f2 := SIC.HoloShieldBar.new()
	f2.setup("Signal Mystic")
	f2.set_stats(22, 100, 0)
	squad_box.add_child(f2)
	friend_bars.append_array([f1, f2])
	var ap_row := HBoxContainer.new()
	ap_row.add_theme_constant_override("separation", 12)
	squad_box.add_child(ap_row)
	cylinder = SIC.RevolverCylinderGauge.new()
	cylinder.set_ap(3, 5)
	ap_row.add_child(cylinder)
	star = SIC.SheriffStar.new(28.0)
	ap_row.add_child(star)

	var status_panel := _panel(col2, "Status")
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	status_panel.get_child(0).add_child(flow)
	for status_name in SIC.StatusPillWidget.CANONICAL_STATUSES.keys():
		var pill := SIC.StatusPillWidget.new()
		flow.add_child(pill)
		pill.setup(status_name)
		if status_name in ["Burn", "Shock"]:
			pill.set_stacks(3 if status_name == "Burn" else 1)
		elif status_name == "Overclock":
			pill.set_turns(2)
		pills.append(pill)

	# Column 3: enemies inside a sliding panel
	sliding_panel = SIC.StarlightInkSlidingPanel.new()
	sliding_panel.custom_minimum_size = Vector2(300, 0)
	columns.add_child(sliding_panel)
	var foes_panel := SIC.StarlightInkPanel.new()
	foes_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	sliding_panel.add_child(foes_panel)
	panels.append(foes_panel)
	var foes_box := VBoxContainer.new()
	foes_box.add_theme_constant_override("separation", 12)
	foes_panel.add_child(foes_box)
	var e1 := SIC.HoloShieldBar.new()
	e1.setup("Void Raider", true)
	e1.set_stats(140, 180, 0)
	e1.set_intent(true)
	foes_box.add_child(e1)
	var e2 := SIC.HoloShieldBar.new()
	e2.setup("Scrap Drone", true)
	e2.set_stats(40, 60, 15)
	foes_box.add_child(e2)
	foe_bars.append_array([e1, e2])

	AccessibilitySettings.settings_changed.connect(_relabel)
	_relabel()


func _exit_tree() -> void:
	if AccessibilitySettings.settings_changed.is_connected(_relabel):
		AccessibilitySettings.settings_changed.disconnect(_relabel)


func _relabel() -> void:
	if _bg != null:
		_bg.color = AccessibilitySettings.get_current_palette()["bg"]
	for b in buttons:
		b.text = AccessibilitySettings.localize(String(b.get_meta("label_key")))
	for p in panels:
		var title := p.find_child("Title", true, false) as Label
		if title != null:
			title.text = AccessibilitySettings.localize(String(title.get_meta("label_key")))
			title.add_theme_font_size_override("font_size", AccessibilitySettings.get_scaled_font_size("HeaderSlab", AccessibilitySettings.is_compact_viewport))
			title.add_theme_color_override("font_color", AccessibilitySettings.get_current_palette()["text_primary"])


func _panel(parent: Control, title_key: String) -> Control:
	var panel := SIC.StarlightInkPanel.new()
	parent.add_child(panel)
	panels.append(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := Label.new()
	title.name = "Title"
	title.set_meta("label_key", title_key)
	var font := AccessibilitySettings.get_role_font("HeaderSlab")
	if font != null:
		title.add_theme_font_override("font", font)
	title.add_theme_color_override("font_color", AccessibilitySettings.get_current_palette()["text_primary"])
	box.add_child(title)
	return panel


func all_text_labels() -> Array[Label]:
	var out: Array[Label] = []
	for n in find_children("*", "Label", true, false):
		out.append(n as Label)
	return out


func touch_targets() -> Array[Control]:
	var out: Array[Control] = []
	for b in buttons:
		out.append(b)
	for r in command_list.rows:
		out.append(r)
	return out
