class_name PrototypeUIThemeKit
extends RefCounted

## THROWAWAY PROTOTYPE — Ticket #31 Pass 3 (Map #30)
## Converged on Starlight Ink Scrim (C) + Electric Cyan/Blue Highlight (B).
## Compares 3 focused variations of the winning Starlight Cyan direction:
##   A = C1 (Cyan · Torn All)            — Starlight Ink Scrim, organic torn edges on all sides, solid inverted cyan highlight
##   B = C2 (Cyan · Straight Top)        — Perfectly straight crisp top edge on every panel + torn left/right/bottom, solid inverted cyan highlight
##   C = C3 (Cyan · Straight Top + Holo) — Perfectly straight crisp top edge + torn left/right/bottom, translucent cyan holo-scanline wash highlight

const SHADER_INK_SCRIM: Shader = preload("res://shaders/prototype_ui_holo_glass.gdshader")
const SHADER_ROW_HIGHLIGHT: Shader = preload("res://shaders/prototype_ui_button_glow.gdshader")

# Restrained Monochrome Foundation (90% of UI — RDR2 light-on-dark matte)
const COL_INK_DARK := Color(0.055, 0.050, 0.065, 0.89)
const COL_CREAM := Color(0.95, 0.92, 0.86, 1.0)
const COL_ASH := Color(0.64, 0.62, 0.60, 1.0)
const COL_DIM := Color(0.40, 0.39, 0.40, 0.85)
const COL_BRASS_QUIET := Color(0.76, 0.66, 0.50, 0.72)
const COL_HP_CALM := Color(0.86, 0.85, 0.80, 0.95)
const COL_HP_LOW := Color(0.92, 0.30, 0.28, 1.0)
const COL_ENEMY_CALM := Color(0.84, 0.28, 0.30, 0.95)

# Purposeful Neon Accents — Electric Cyan/Blue from B as Primary Active Highlight!
const COL_NEON_CYAN := Color(0.22, 0.94, 1.0, 1.0)
const COL_NEON_AMBER := Color(1.0, 0.72, 0.26, 1.0)
const COL_NEON_MAGENTA := Color(1.0, 0.28, 0.62, 1.0)
const COL_NEON_ORANGE := Color(1.0, 0.48, 0.18, 1.0)

const VARIANT_META := {
	"A": {
		"name": "C1 · Cyan · Torn All",
		"short": "C1 (Cyan · Torn All)",
		"edges": "Organic torn-paper ink edges on all 4 sides",
		"highlight": "Solid inverted cyan brush bar + dark ink text",
		"straight_top": false,
		"solid_invert": true,
		"active_neon": COL_NEON_CYAN,
	},
	"B": {
		"name": "C2 · Cyan · Straight Top",
		"short": "C2 (Cyan · Straight Top)",
		"edges": "Perfectly straight crisp top edge + random torn left/right/bottom",
		"highlight": "Solid inverted cyan brush bar + dark ink text",
		"straight_top": true,
		"solid_invert": true,
		"active_neon": COL_NEON_CYAN,
	},
	"C": {
		"name": "C3 · Straight Top + Holo",
		"short": "C3 (Straight Top + Holo)",
		"edges": "Perfectly straight crisp top edge + random torn left/right/bottom",
		"highlight": "B's translucent cyan holo-scanline wash + glowing left bar",
		"straight_top": true,
		"solid_invert": false,
		"active_neon": COL_NEON_CYAN,
	},
}


static func build_theme(_variant: String) -> Theme:
	var theme := Theme.new()
	theme.set_color("font_color", "Label", COL_CREAM)
	theme.set_color("font_color", "Button", COL_CREAM)
	theme.set_color("font_hover_color", "Button", Color(1.0, 0.98, 0.95))
	theme.set_color("font_pressed_color", "Button", Color(1.0, 1.0, 1.0))
	theme.set_color("font_disabled_color", "Button", COL_DIM)
	theme.set_font_size("font_size", "Label", 13)
	theme.set_font_size("font_size", "Button", 14)

	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.20, 0.19, 0.22, 0.72)
	pb_bg.set_corner_radius_all(1)
	theme.set_stylebox("background", "ProgressBar", pb_bg)

	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = COL_HP_CALM
	pb_fill.set_corner_radius_all(1)
	theme.set_stylebox("fill", "ProgressBar", pb_fill)

	var empty_panel := StyleBoxEmpty.new()
	empty_panel.content_margin_left = 14
	empty_panel.content_margin_right = 14
	empty_panel.content_margin_top = 10
	empty_panel.content_margin_bottom = 10
	theme.set_stylebox("panel", "PanelContainer", empty_panel)
	return theme


static func make_panel(
	variant: String,
	pad_x: int = 18,
	pad_y: int = 12,
	tear_strength: float = 5.5,
	feather_left: bool = false,
	show_top_rule: bool = true
) -> PrototypeShaderPanel:
	var p := PrototypeShaderPanel.new()
	p.configure(variant, pad_x, pad_y, tear_strength, feather_left, show_top_rule)
	return p


static func make_command_row(
	variant: String,
	label_text: String,
	cost_text: String,
	min_w: float = 240.0
) -> PrototypeCommandRow:
	var row := PrototypeCommandRow.new()
	row.configure(variant, label_text, cost_text, min_w)
	return row


static func make_action_button(
	variant: String,
	text: String,
	min_size: Vector2 = Vector2(100, 32),
	font_size: int = 12,
	is_primary: bool = false
) -> PrototypeActionButton:
	var b := PrototypeActionButton.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font_size)
	b.configure(variant, is_primary)
	return b


static func make_status_tag(kind: String, turns: int) -> PanelContainer:
	var tag := PanelContainer.new()
	var k := kind.to_lower()
	var col := COL_NEON_MAGENTA
	if k == "burn":
		col = COL_NEON_ORANGE
	elif k == "guard":
		col = COL_NEON_CYAN
	elif k == "overdrive" or k == "buff":
		col = COL_NEON_AMBER

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col.r * 0.18, col.g * 0.14, col.b * 0.18, 0.92)
	sb.border_color = col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	tag.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.text = "%s %d" % [kind.to_upper(), turns]
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_font_size_override("font_size", 10)
	tag.add_child(lbl)
	return tag


static func make_hairline(col: Color = Color(0.86, 0.84, 0.80, 0.20)) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# ============================================================================
# Starlight Ink Scrim Panel (Straight-Top OR Torn-All Organic Paper Shader)
# ============================================================================
class PrototypeShaderPanel:
	extends PanelContainer

	static var _white_tex: ImageTexture = null
	var _mat: ShaderMaterial

	static func _get_white_tex() -> ImageTexture:
		if _white_tex == null:
			var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
			img.fill(Color.WHITE)
			_white_tex = ImageTexture.create_from_image(img)
		return _white_tex

	func configure(
		variant: String,
		pad_x: int = 18,
		pad_y: int = 12,
		tear_strength: float = 5.5,
		feather_left: bool = false,
		show_top_rule: bool = true
	) -> void:
		var meta: Dictionary = VARIANT_META.get(variant, VARIANT_META["B"])
		var sb := StyleBoxTexture.new()
		sb.texture = _get_white_tex()
		sb.content_margin_left = pad_x
		sb.content_margin_right = pad_x
		sb.content_margin_top = pad_y
		sb.content_margin_bottom = pad_y
		add_theme_stylebox_override("panel", sb)

		_mat = ShaderMaterial.new()
		_mat.shader = SHADER_INK_SCRIM
		_mat.set_shader_parameter("scrim_color", COL_INK_DARK)
		_mat.set_shader_parameter("divider_color", Color(0.84, 0.88, 0.90, 0.30))
		_mat.set_shader_parameter("straight_top", 1.0 if bool(meta["straight_top"]) else 0.0)
		_mat.set_shader_parameter("show_top_rule", 1.0 if show_top_rule else 0.0)
		_mat.set_shader_parameter("tear_strength", tear_strength)
		_mat.set_shader_parameter("feather_left", 1.0 if feather_left else 0.0)

		material = _mat
		_sync_size()

	func set_top_rule_color(col: Color) -> void:
		if _mat != null:
			_mat.set_shader_parameter("divider_color", col)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED or what == NOTIFICATION_READY:
			_sync_size()

	func _sync_size() -> void:
		if _mat != null and size.x > 1.0 and size.y > 1.0:
			_mat.set_shader_parameter("panel_size", size)


# ============================================================================
# JRPG Command List Row (Cyan Solid-Invert vs. Cyan Holo-Scanline Wash)
# ============================================================================
class PrototypeCommandRow:
	extends Button

	var _bg: ColorRect
	var _mat: ShaderMaterial
	var _cursor_lbl: Label
	var _title_lbl: Label
	var _cost_lbl: Label
	var _solid_invert: bool = true
	var _accent: Color = COL_NEON_CYAN
	var _selected: bool = false
	var _hovered: bool = false
	var _click_tween: Tween = null

	func play_tactile_click() -> void:
		## Physical mechanical button press envelope (snap-in -> visible pressed hold -> release):
		##   0.06s snap down (scale 0.86, darkened pressed state)
		##   0.28s hold in pressed/darkened state (so keyboard/controller press clearly registers!)
		##   0.22s smooth release back to baseline (0.56s total).
		pivot_offset = size * 0.5
		if is_instance_valid(_click_tween):
			_click_tween.kill()
		_click_tween = create_tween()
		# 1. Snappy press-in
		_click_tween.set_parallel(true)
		_click_tween.tween_property(self, "scale", Vector2(0.86, 0.86), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_click_tween.tween_property(self, "modulate", Color(0.56, 0.62, 0.68, 1.0), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if _mat != null:
			_click_tween.tween_method(func(v: float) -> void:
				if _mat != null:
					_mat.set_shader_parameter("pressed_amount", v)
			, 0.0, 1.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		# 2. Visible pressed-state hold plateau
		_click_tween.chain().tween_interval(0.28)
		# 3. Smooth release back to baseline
		_click_tween.chain().set_parallel(true)
		_click_tween.tween_property(self, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_click_tween.tween_property(self, "modulate", Color.WHITE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if _mat != null:
			_click_tween.tween_method(func(v: float) -> void:
				if _mat != null:
					_mat.set_shader_parameter("pressed_amount", v)
			, 1.0, 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func configure(variant: String, title_txt: String, cost_txt: String, min_w: float = 240.0) -> void:
		var meta: Dictionary = VARIANT_META.get(variant, VARIANT_META["B"])
		_accent = meta["active_neon"]
		_solid_invert = bool(meta["solid_invert"])
		custom_minimum_size = Vector2(min_w, 34)
		focus_mode = Control.FOCUS_NONE
		text = ""

		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)

		if _bg == null:
			_bg = ColorRect.new()
			_bg.color = Color.WHITE
			_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_bg.show_behind_parent = true
			_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			add_child(_bg, false, Node.INTERNAL_MODE_FRONT)

			var hb := HBoxContainer.new()
			hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			hb.offset_left = 10
			hb.offset_right = -10
			hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_theme_constant_override("separation", 6)
			add_child(hb)

			_cursor_lbl = Label.new()
			_cursor_lbl.custom_minimum_size = Vector2(14, 0)
			_cursor_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_cursor_lbl.add_theme_font_size_override("font_size", 13)
			hb.add_child(_cursor_lbl)

			_title_lbl = Label.new()
			_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_title_lbl.add_theme_font_size_override("font_size", 14)
			hb.add_child(_title_lbl)

			_cost_lbl = Label.new()
			_cost_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_cost_lbl.add_theme_font_size_override("font_size", 12)
			hb.add_child(_cost_lbl)

			mouse_entered.connect(func() -> void:
				_hovered = true
				_update_visual()
			)
			mouse_exited.connect(func() -> void:
				_hovered = false
				_update_visual()
			)
			button_down.connect(_update_visual)
			button_up.connect(_update_visual)

		_mat = ShaderMaterial.new()
		_mat.shader = SHADER_ROW_HIGHLIGHT
		_mat.set_shader_parameter("idle_fill", Color(0.12, 0.11, 0.13, 0.0))
		_mat.set_shader_parameter("neon_accent", _accent)
		_mat.set_shader_parameter("highlight_mode", 2.0 if _solid_invert else 1.0)
		_bg.material = _mat

		set_row_content(title_txt, cost_txt, false, false)
		_sync_size()

	func set_row_content(title_txt: String, cost_txt: String, is_selected: bool, is_disabled: bool) -> void:
		_selected = is_selected
		disabled = is_disabled
		if _title_lbl != null:
			_title_lbl.text = title_txt
		if _cost_lbl != null:
			_cost_lbl.text = cost_txt
		_update_visual()

	func _update_visual() -> void:
		if _mat != null:
			_mat.set_shader_parameter("hover_amount", 1.0 if _hovered else 0.0)
			_mat.set_shader_parameter("pressed_amount", 1.0 if button_pressed else 0.0)
			_mat.set_shader_parameter("selected_amount", 1.0 if _selected else 0.0)
			_mat.set_shader_parameter("disabled_amount", 1.0 if disabled else 0.0)

		if _title_lbl == null:
			return
		if disabled:
			_cursor_lbl.text = ""
			_title_lbl.add_theme_color_override("font_color", COL_DIM)
			_cost_lbl.add_theme_color_override("font_color", COL_DIM)
		elif _selected and _solid_invert:
			var ink := Color(0.05, 0.07, 0.09, 1.0)
			_cursor_lbl.text = "▸"
			_cursor_lbl.add_theme_color_override("font_color", ink)
			_title_lbl.add_theme_color_override("font_color", ink)
			_cost_lbl.add_theme_color_override("font_color", ink)
		elif _selected:
			_cursor_lbl.text = "▸"
			_cursor_lbl.add_theme_color_override("font_color", _accent)
			_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.99, 0.96))
			_cost_lbl.add_theme_color_override("font_color", _accent)
		else:
			_cursor_lbl.text = "·" if _hovered else ""
			_cursor_lbl.add_theme_color_override("font_color", COL_ASH)
			_title_lbl.add_theme_color_override("font_color", COL_CREAM if _hovered else Color(0.88, 0.86, 0.82))
			_cost_lbl.add_theme_color_override("font_color", COL_ASH)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED or what == NOTIFICATION_READY:
			_sync_size()

	func _sync_size() -> void:
		if _mat != null and size.x > 1.0 and size.y > 1.0:
			_mat.set_shader_parameter("panel_size", size)


# ============================================================================
# Compact Matte Action / Target Button
# ============================================================================
class PrototypeActionButton:
	extends Button

	var _bg: ColorRect
	var _mat: ShaderMaterial
	var _accent: Color = COL_NEON_CYAN
	var _solid_invert: bool = true
	var _selected: bool = false
	var _hovered: bool = false
	var _click_tween: Tween = null

	func play_tactile_click() -> void:
		## Physical mechanical button press envelope (snap-in -> visible pressed hold -> release):
		##   0.06s snap down (scale 0.86, darkened pressed state)
		##   0.28s hold in pressed/darkened state (so keyboard/controller press clearly registers!)
		##   0.22s smooth release back to baseline (0.56s total).
		pivot_offset = size * 0.5
		if is_instance_valid(_click_tween):
			_click_tween.kill()
		_click_tween = create_tween()
		# 1. Snappy press-in
		_click_tween.set_parallel(true)
		_click_tween.tween_property(self, "scale", Vector2(0.86, 0.86), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_click_tween.tween_property(self, "modulate", Color(0.56, 0.62, 0.68, 1.0), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if _mat != null:
			_click_tween.tween_method(func(v: float) -> void:
				if _mat != null:
					_mat.set_shader_parameter("pressed_amount", v)
			, 0.0, 1.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		# 2. Visible pressed-state hold plateau
		_click_tween.chain().tween_interval(0.28)
		# 3. Smooth release back to baseline
		_click_tween.chain().set_parallel(true)
		_click_tween.tween_property(self, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_click_tween.tween_property(self, "modulate", Color.WHITE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if _mat != null:
			_click_tween.tween_method(func(v: float) -> void:
				if _mat != null:
					_mat.set_shader_parameter("pressed_amount", v)
			, 1.0, 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func configure(variant: String, is_primary: bool = false) -> void:
		var meta: Dictionary = VARIANT_META.get(variant, VARIANT_META["B"])
		_accent = meta["active_neon"]
		_solid_invert = is_primary or bool(meta["solid_invert"])
		focus_mode = Control.FOCUS_NONE

		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 12
		empty.content_margin_right = 12
		empty.content_margin_top = 5
		empty.content_margin_bottom = 5
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)

		if _bg == null:
			_bg = ColorRect.new()
			_bg.color = Color.WHITE
			_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_bg.show_behind_parent = true
			_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			add_child(_bg, false, Node.INTERNAL_MODE_FRONT)
			mouse_entered.connect(func() -> void:
				_hovered = true
				_update_state()
			)
			mouse_exited.connect(func() -> void:
				_hovered = false
				_update_state()
			)
			button_down.connect(_update_state)
			button_up.connect(_update_state)

		_mat = ShaderMaterial.new()
		_mat.shader = SHADER_ROW_HIGHLIGHT
		_mat.set_shader_parameter("idle_fill", Color(0.14, 0.13, 0.16, 0.80))
		_mat.set_shader_parameter("neon_accent", _accent)
		_mat.set_shader_parameter("highlight_mode", 2.0 if _solid_invert else 1.0)
		_bg.material = _mat
		_selected = is_primary
		_sync_size()
		_update_state()

	func set_selected_state(is_sel: bool, custom_accent: Color = Color(0, 0, 0, 0)) -> void:
		_selected = is_sel
		if custom_accent.a > 0.01:
			_accent = custom_accent
			if _mat != null:
				_mat.set_shader_parameter("neon_accent", _accent)
		_update_state()

	func _update_state() -> void:
		if _mat != null:
			_mat.set_shader_parameter("hover_amount", 1.0 if _hovered else 0.0)
			_mat.set_shader_parameter("pressed_amount", 1.0 if button_pressed else 0.0)
			_mat.set_shader_parameter("selected_amount", 1.0 if _selected else 0.0)
			_mat.set_shader_parameter("disabled_amount", 1.0 if disabled else 0.0)

		if disabled:
			add_theme_color_override("font_color", COL_DIM)
		elif _selected and _solid_invert:
			var ink := Color(0.05, 0.07, 0.09, 1.0)
			add_theme_color_override("font_color", ink)
			add_theme_color_override("font_hover_color", ink)
		elif _selected:
			add_theme_color_override("font_color", _accent)
			add_theme_color_override("font_hover_color", Color(1.0, 0.99, 0.96))
		else:
			add_theme_color_override("font_color", COL_CREAM)
			add_theme_color_override("font_hover_color", Color(1.0, 0.99, 0.96))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED or what == NOTIFICATION_READY:
			_sync_size()

	func _sync_size() -> void:
		if _mat != null and size.x > 1.0 and size.y > 1.0:
			_mat.set_shader_parameter("panel_size", size)


# ============================================================================
# Quiet Subtle Sheriff-Star Emblem
# ============================================================================
class PrototypeSheriffStar:
	extends Control

	var star_color: Color = COL_BRASS_QUIET

	func _init(p_size: float = 20.0, p_color: Color = COL_BRASS_QUIET) -> void:
		custom_minimum_size = Vector2(p_size, p_size)
		star_color = p_color
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r_outer := minf(size.x, size.y) * 0.44
		var r_inner := r_outer * 0.42
		var pts := PackedVector2Array()
		for i in range(10):
			var ang := -PI * 0.5 + float(i) * (TAU / 10.0)
			var r := r_outer if (i % 2 == 0) else r_inner
			pts.append(c + Vector2(cos(ang), sin(ang)) * r)
		draw_colored_polygon(pts, Color(star_color.r, star_color.g, star_color.b, 0.22))
		pts.append(pts[0])
		draw_polyline(pts, star_color, 1.4, true)
		for i in range(5):
			var ang := -PI * 0.5 + float(i) * (TAU / 5.0)
			draw_circle(c + Vector2(cos(ang), sin(ang)) * r_outer, maxf(1.4, r_outer * 0.11), star_color)


# ============================================================================
# Tactile Revolver Cylinder AP (Fluted Drum + Brass/Cyan-Plasma Bullets!)
# ============================================================================
class PrototypeCylinderAP:
	extends Control

	var current_ap: int = 3
	var max_ap: int = 5
	var bullet_neon: Color = COL_NEON_CYAN
	var show_cartridges_beside: bool = true

	func _init(p_neon: Color = COL_NEON_CYAN, p_show_cartridges: bool = true) -> void:
		bullet_neon = p_neon
		show_cartridges_beside = p_show_cartridges
		custom_minimum_size = Vector2(138, 44) if p_show_cartridges else Vector2(48, 48)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_ap(cur: int, max_v: int = 5) -> void:
		current_ap = clampi(cur, 0, max_v)
		max_ap = maxi(1, max_v)
		queue_redraw()

	func _draw() -> void:
		var drum_r := minf(size.y * 0.45, 21.0)
		var c := Vector2(drum_r + 3.0, size.y * 0.5) if show_cartridges_beside else size * 0.5

		draw_circle(c, drum_r, Color(0.16, 0.16, 0.19, 0.98))
		draw_arc(c, drum_r, 0.0, TAU, 32, Color(0.46, 0.46, 0.48, 0.85), 1.5, true)
		for i in range(max_ap):
			var flute_ang := -PI * 0.5 + (float(i) + 0.5) * (TAU / float(max_ap))
			var fp := c + Vector2(cos(flute_ang), sin(flute_ang)) * (drum_r * 1.02)
			draw_circle(fp, drum_r * 0.16, Color(0.055, 0.050, 0.065, 0.95))

		draw_circle(c, drum_r * 0.16, Color(0.55, 0.52, 0.48, 0.90))
		draw_circle(c, drum_r * 0.07, Color(0.12, 0.11, 0.14, 1.0))

		var orbit_r := drum_r * 0.57
		var ch_r := drum_r * 0.23
		for i in range(max_ap):
			var ang := -PI * 0.5 + float(i) * (TAU / float(max_ap))
			var p := c + Vector2(cos(ang), sin(ang)) * orbit_r
			var loaded := i < current_ap
			if loaded:
				draw_circle(p, ch_r + 2.0, Color(bullet_neon.r, bullet_neon.g, bullet_neon.b, 0.28))
				draw_circle(p, ch_r, Color(0.84, 0.68, 0.36, 1.0))
				draw_circle(p, ch_r * 0.56, bullet_neon)
				draw_circle(p, ch_r * 0.24, Color(0.94, 1.0, 1.0))
			else:
				draw_circle(p, ch_r, Color(0.05, 0.045, 0.06, 0.98))
				draw_arc(p, ch_r, 0.0, TAU, 16, Color(0.32, 0.30, 0.34, 0.75), 1.1, true)

		if not show_cartridges_beside:
			return
		var start_x := c.x + drum_r + 12.0
		var spacing := 14.0
		var base_y := size.y * 0.5 + 11.0
		for i in range(max_ap):
			var bx := start_x + float(i) * spacing
			var loaded := i < current_ap
			var casing_rect := Rect2(bx - 3.5, base_y - 13.0, 7.0, 11.5)
			var rim_rect := Rect2(bx - 4.4, base_y - 2.0, 8.8, 2.2)
			var tip_pts := PackedVector2Array([
				Vector2(bx - 3.5, base_y - 13.0),
				Vector2(bx - 2.6, base_y - 18.5),
				Vector2(bx, base_y - 22.0),
				Vector2(bx + 2.6, base_y - 18.5),
				Vector2(bx + 3.5, base_y - 13.0),
			])
			if loaded:
				draw_circle(Vector2(bx, base_y - 14.0), 7.5, Color(bullet_neon.r, bullet_neon.g, bullet_neon.b, 0.18))
				draw_rect(casing_rect, Color(0.80, 0.64, 0.36, 0.96), true)
				draw_rect(rim_rect, Color(0.92, 0.78, 0.50, 1.0), true)
				draw_colored_polygon(tip_pts, bullet_neon)
				draw_line(Vector2(bx - 1.2, base_y - 12.0), Vector2(bx - 1.2, base_y - 3.5), Color(0.95, 1.0, 1.0, 0.55), 1.0)
			else:
				draw_rect(casing_rect, Color(0.28, 0.26, 0.30, 0.45), false, 1.1)
				draw_rect(rim_rect, Color(0.32, 0.30, 0.34, 0.55), true)
				draw_polyline(tip_pts, Color(0.28, 0.26, 0.30, 0.40), 1.0, true)


# ============================================================================
# Component & Shader Specimen Drawer (Toggleable with [K])
# ============================================================================
static func build_specimen_drawer(variant: String) -> Control:
	var meta: Dictionary = VARIANT_META.get(variant, VARIANT_META["B"])
	var neon: Color = meta["active_neon"]

	var wrap := make_panel(variant, 24, 18, 6.0, false, true)
	wrap.name = "PrototypeKitSpecimenDrawer"
	wrap.set_anchors_preset(Control.PRESET_CENTER)
	wrap.offset_left = -415
	wrap.offset_right = 415
	wrap.offset_top = -215
	wrap.offset_bottom = 175

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 12)
	wrap.add_child(root_vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	root_vb.add_child(hdr)
	hdr.add_child(PrototypeSheriffStar.new(22.0, COL_BRASS_QUIET))
	var title := Label.new()
	title.text = "COMPONENT KIT // %s" % String(meta["short"]).to_upper()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", COL_CREAM)
	title.add_theme_font_size_override("font_size", 15)
	hdr.add_child(title)
	var badge := Label.new()
	badge.text = "STRAIGHT TOP + TORN EDGES" if bool(meta["straight_top"]) else "TORN ALL SIDES"
	badge.add_theme_color_override("font_color", neon)
	badge.add_theme_font_size_override("font_size", 11)
	hdr.add_child(badge)

	root_vb.add_child(make_hairline())

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_child(cols)

	# 1. Command List States
	var cmd_col := VBoxContainer.new()
	cmd_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_col.add_theme_constant_override("separation", 6)
	cols.add_child(cmd_col)
	var c_hdr := Label.new()
	c_hdr.text = "COMMAND LIST STATES"
	c_hdr.add_theme_color_override("font_color", COL_ASH)
	c_hdr.add_theme_font_size_override("font_size", 11)
	cmd_col.add_child(c_hdr)
	cmd_col.add_child(make_hairline())

	var r1 := make_command_row(variant, "Quickdraw", "+1", 210)
	r1.set_row_content("Quickdraw", "+1", true, false)
	cmd_col.add_child(r1)
	var r2 := make_command_row(variant, "Fan the Hammer", "••", 210)
	r2.set_row_content("Fan the Hammer", "••", false, false)
	cmd_col.add_child(r2)
	var r3 := make_command_row(variant, "Bounty Mark", "•", 210)
	r3.set_row_content("Bounty Mark", "•", false, false)
	cmd_col.add_child(r3)
	var r4 := make_command_row(variant, "Deadeye Barrage", "•••", 210)
	r4.set_row_content("Deadeye Barrage", "•••", false, true)
	cmd_col.add_child(r4)

	# 2. Revolver Cylinder AP + Status Tags
	var mid_col := VBoxContainer.new()
	mid_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_col.add_theme_constant_override("separation", 8)
	cols.add_child(mid_col)
	var m_hdr := Label.new()
	m_hdr.text = "REVOLVER CYLINDER AP & STATUS TAGS"
	m_hdr.add_theme_color_override("font_color", COL_ASH)
	m_hdr.add_theme_font_size_override("font_size", 11)
	mid_col.add_child(m_hdr)
	mid_col.add_child(make_hairline())

	var cyl := PrototypeCylinderAP.new(neon, true)
	cyl.set_ap(3, 5)
	mid_col.add_child(cyl)
	var cyl_cap := Label.new()
	cyl_cap.text = "3 of 5 live plasma rounds loaded."
	cyl_cap.add_theme_color_override("font_color", COL_ASH)
	cyl_cap.add_theme_font_size_override("font_size", 11)
	mid_col.add_child(cyl_cap)

	var tag_hdr := Label.new()
	tag_hdr.text = "NEON STATUS TAGS"
	tag_hdr.add_theme_color_override("font_color", COL_ASH)
	tag_hdr.add_theme_font_size_override("font_size", 10)
	mid_col.add_child(tag_hdr)

	var tags_hb := HBoxContainer.new()
	tags_hb.add_theme_constant_override("separation", 6)
	mid_col.add_child(tags_hb)
	tags_hb.add_child(make_status_tag("MARKED", 2))
	tags_hb.add_child(make_status_tag("BURN", 3))
	tags_hb.add_child(make_status_tag("GUARD", 1))

	# 3. Wanted Target Dossier Card (Demonstrates Straight Top + Torn Sides/Bottom on nested card!)
	var w_card := make_panel(variant, 16, 12, 4.8, false, true)
	w_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(w_card)
	var w_vb := VBoxContainer.new()
	w_vb.add_theme_constant_override("separation", 6)
	w_card.add_child(w_vb)
	var w_top := HBoxContainer.new()
	w_vb.add_child(w_top)
	var w_k := Label.new()
	w_k.text = "WANTED BOUNTY"
	w_k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_k.add_theme_color_override("font_color", COL_BRASS_QUIET)
	w_k.add_theme_font_size_override("font_size", 11)
	w_top.add_child(w_k)
	w_top.add_child(PrototypeSheriffStar.new(18.0, COL_BRASS_QUIET))
	var w_name := Label.new()
	w_name.text = "Redline Kid"
	w_name.add_theme_color_override("font_color", COL_CREAM)
	w_name.add_theme_font_size_override("font_size", 16)
	w_vb.add_child(w_name)
	var w_bar := ProgressBar.new()
	w_bar.custom_minimum_size = Vector2(0, 6)
	w_bar.max_value = 100
	w_bar.value = 64
	w_bar.show_percentage = false
	var wf := StyleBoxFlat.new()
	wf.bg_color = COL_ENEMY_CALM
	w_bar.add_theme_stylebox_override("fill", wf)
	w_vb.add_child(w_bar)
	var w_sub := Label.new()
	w_sub.text = "Outlaw Deadeye  ·  Bounty 420 Scrap"
	w_sub.add_theme_color_override("font_color", COL_ASH)
	w_sub.add_theme_font_size_override("font_size", 11)
	w_vb.add_child(w_sub)
	var w_tags := HBoxContainer.new()
	w_tags.add_theme_constant_override("separation", 5)
	w_vb.add_child(w_tags)
	w_tags.add_child(make_status_tag("MARKED", 2))
	w_tags.add_child(make_status_tag("BURN", 2))

	root_vb.add_child(make_hairline())
	var spec := Label.new()
	spec.text = "EDGES: %s  |  HIGHLIGHT: %s" % [String(meta["edges"]), String(meta["highlight"])]
	spec.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spec.add_theme_color_override("font_color", COL_ASH)
	spec.add_theme_font_size_override("font_size", 11)
	root_vb.add_child(spec)

	return wrap
