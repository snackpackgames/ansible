class_name InkKit
extends RefCounted

## THROWAWAY PROTOTYPE (#115): C2 Starlight Ink Scrim component kit, trimmed from
## prototype/neon-western-ui-kit @ 56b3025 (client/scripts/ui/prototype_ui_theme_kit.gd)
## and extended with the AccessibilitySettings switches locked in #79 / #86:
## 4 semantic accent presets, Reduced Motion, Opaque High-Contrast Panels, text scale.
## When #86 lands on master, these components are replaced by the production kit.

const SHADER_PANEL: Shader = preload("res://prototypes/storefront/starlight_ink_panel.gdshader")
const SHADER_BUTTON: Shader = preload("res://prototypes/storefront/starlight_ink_button.gdshader")

# --- C2 tokens (from #31 resolution) ---------------------------------------
const COL_INK := Color(14.0 / 255.0, 13.0 / 255.0, 17.0 / 255.0, 0.89)
const COL_INK_SOLID := Color(0.05, 0.07, 0.09, 1.0)  # dark ink text on solid invert
const COL_CREAM := Color("#F2EBDC")
const COL_MUTED := Color("#A39E99")
const COL_DIM := Color(0.40, 0.39, 0.40, 0.85)
const COL_BRASS := Color(0.76, 0.66, 0.50, 0.72)
const COL_HAIRLINE := Color(0.86, 0.84, 0.80, 0.20)

# 4 curated semantic accent presets (#79). Only the "active" accent is used here.
const ACCENT_PRESETS := [
	{"name": "Default Starlight Cyan", "accent": Color("#38F0FF")},
	{"name": "Red-Green Safe", "accent": Color("#56B4E9")},
	{"name": "Blue-Yellow Safe", "accent": Color("#FF5FA2")},
	{"name": "High-Contrast Mono + Gold", "accent": Color("#FFD23F")},
]

# --- Live AccessibilitySettings stand-in -----------------------------------
static var accent_idx: int = 0
static var reduced_motion: bool = false
static var high_contrast: bool = false
static var text_scale: float = 1.0  # 1.0 / 1.15 / 1.30


static func accent() -> Color:
	return ACCENT_PRESETS[accent_idx]["accent"]


static func fs(base: int) -> int:
	return int(round(base * text_scale))


static func _white_tex() -> ImageTexture:
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return ImageTexture.create_from_image(img)


static var _tex: ImageTexture = null


static func white() -> ImageTexture:
	if _tex == null:
		_tex = _white_tex()
	return _tex


# --- Small factory helpers -------------------------------------------------
static func label(txt: String, size: int = 14, col: Color = COL_CREAM, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_color_override("font_color", col if not high_contrast or col != COL_MUTED else Color(0.85, 0.84, 0.82))
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Struck-through price ("was" price, owned bundle part). RichTextLabel for [s].
static func strike(txt: String, size: int = 13, col: Color = COL_MUTED) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", fs(size))
	r.add_theme_color_override("default_color", col)
	r.text = "[s]%s[/s]" % txt
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return r


static func heading(txt: String) -> Label:
	var l := label(txt.to_upper(), 12, COL_MUTED)
	l.add_theme_constant_override("outline_size", 0)
	return l


static func hairline() -> ColorRect:
	var r := ColorRect.new()
	r.color = COL_CREAM if high_contrast else COL_HAIRLINE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Matte pill with a crisp 1px border. Meaning is always carried by the text
## (and an optional leading glyph), never by color alone.
static func tag(txt: String, col: Color = COL_MUTED, glyph: String = "") -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.04, 0.05, 0.9)
	sb.border_color = col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label((glyph + " " if glyph != "" else "") + txt.to_upper(), 10, col)
	p.add_child(l)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return p


static func vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


# --- Panel slide-in (locked #31 cadence) -----------------------------------
## 0.65s fade + 40px horizontal slide IN (cubic ease-out); 0.10s opacity-only
## cross-fade under Reduced Motion.
static func slide_in(c: Control, from_dx: float = 40.0, delay: float = 0.0) -> void:
	# `c` must be anchored inside a plain Control (not a Container), so offsets are ours.
	c.modulate.a = 0.0
	var tw := c.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	if reduced_motion:
		tw.tween_property(c, "modulate:a", 1.0, 0.10)
		return
	var l0 := c.offset_left
	var r0 := c.offset_right
	c.offset_left = l0 + from_dx
	c.offset_right = r0 + from_dx
	tw.set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "offset_left", l0, 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "offset_right", r0, 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 0.42s row cascade with a 75ms stagger.
static func cascade(rows: Array) -> void:
	var i := 0
	for r in rows:
		var c := r as Control
		if c == null:
			continue
		c.modulate.a = 0.0
		var tw := c.create_tween()
		tw.tween_interval(0.0 if reduced_motion else 0.075 * i)
		tw.tween_property(c, "modulate:a", 1.0, 0.10 if reduced_motion else 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		i += 1


# ============================================================================
# Starlight Ink panel: straight top + 1px hairline, torn L/R/B edges.
# ============================================================================
class InkPanel extends PanelContainer:
	var _mat: ShaderMaterial

	func _init(pad_x: int = 18, pad_y: int = 14, tear: float = 5.5) -> void:
		var sb := StyleBoxTexture.new()
		sb.texture = InkKit.white()
		sb.content_margin_left = pad_x
		sb.content_margin_right = pad_x
		sb.content_margin_top = pad_y
		sb.content_margin_bottom = pad_y + 4
		add_theme_stylebox_override("panel", sb)
		_mat = ShaderMaterial.new()
		_mat.shader = InkKit.SHADER_PANEL
		_mat.set_shader_parameter("scrim_color", InkKit.COL_INK)
		_mat.set_shader_parameter("divider_color", Color(0.84, 0.88, 0.90, 0.30))
		_mat.set_shader_parameter("straight_top", 1.0)
		_mat.set_shader_parameter("show_top_rule", 1.0)
		_mat.set_shader_parameter("tear_strength", tear)
		_mat.set_shader_parameter("high_contrast", 1.0 if InkKit.high_contrast else 0.0)
		_mat.set_shader_parameter("border_color", InkKit.COL_CREAM)
		material = _mat
		resized.connect(_sync)

	func _notification(what: int) -> void:
		# Re-sync on every draw too: modals shrink-to-fit after their first layout pass,
		# and a stale panel_size makes the torn bottom edge cut through the panel.
		if what == NOTIFICATION_DRAW:
			_sync()

	func _sync() -> void:
		if size.x > 1.0 and size.y > 1.0:
			_mat.set_shader_parameter("panel_size", size)


# ============================================================================
# Tactile button. Primary = solid accent invert + dark ink text.
# Secondary = calm cream text that inverts on hover / focus.
# ============================================================================
class Btn extends Button:
	var primary: bool = false
	var _bg: ColorRect
	var _mat: ShaderMaterial
	var _hover: bool = false
	var _tw: Tween

	signal tapped

	func _init(txt: String = "", is_primary: bool = false, min_w: float = 0.0) -> void:
		primary = is_primary
		text = txt
		custom_minimum_size = Vector2(min_w, 48)  # >= 48dp touch target
		focus_mode = Control.FOCUS_ALL
		add_theme_font_size_override("font_size", InkKit.fs(15))
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 18
		empty.content_margin_right = 18
		for st in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, empty)
		# Universal 2px active-accent focus frame
		var focus := StyleBoxFlat.new()
		focus.draw_center = false
		focus.border_color = InkKit.accent()
		focus.set_border_width_all(2)
		focus.expand_margin_left = 2
		focus.expand_margin_right = 2
		focus.expand_margin_top = 2
		focus.expand_margin_bottom = 2
		add_theme_stylebox_override("focus", focus)

		_bg = ColorRect.new()
		_bg.color = Color.WHITE
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.show_behind_parent = true
		_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_bg, false, Node.INTERNAL_MODE_FRONT)
		_mat = ShaderMaterial.new()
		_mat.shader = InkKit.SHADER_BUTTON
		_mat.set_shader_parameter("idle_fill", Color(0.14, 0.13, 0.16, 0.80))
		_mat.set_shader_parameter("neon_accent", InkKit.accent())
		_mat.set_shader_parameter("highlight_mode", 2.0)
		_mat.set_shader_parameter("motion_scale", 0.0 if InkKit.reduced_motion else 1.0)
		_bg.material = _mat
		mouse_entered.connect(func() -> void: _hover = true; _refresh())
		mouse_exited.connect(func() -> void: _hover = false; _refresh())
		focus_entered.connect(_refresh)
		focus_exited.connect(_refresh)
		resized.connect(func() -> void:
			if size.x > 1.0:
				_mat.set_shader_parameter("panel_size", size)
		)
		pressed.connect(_on_pressed)
		_refresh()

	func set_disabled_state(d: bool) -> void:
		disabled = d
		_refresh()

	func _refresh() -> void:
		if _mat == null:
			return
		var sel := primary and not disabled
		_mat.set_shader_parameter("selected_amount", 1.0 if sel else 0.0)
		_mat.set_shader_parameter("hover_amount", 1.0 if (_hover or has_focus()) and not disabled else 0.0)
		_mat.set_shader_parameter("disabled_amount", 1.0 if disabled else 0.0)
		var ink := InkKit.COL_INK_SOLID
		if disabled:
			add_theme_color_override("font_color", InkKit.COL_DIM)
			add_theme_color_override("font_disabled_color", InkKit.COL_DIM)
		elif sel:
			for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
				add_theme_color_override(k, ink)
		else:
			for k in ["font_color", "font_pressed_color"]:
				add_theme_color_override(k, InkKit.COL_CREAM)
			for k in ["font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
				add_theme_color_override(k, Color(1.0, 0.99, 0.96))

	## Locked tactile press (#31 addendum): 0.06s down to 0.86 + 52% darken,
	## 0.28s hold, 0.22s cubic release = 0.56s. Reduced Motion: 0.08s darken flash.
	func play_press() -> float:
		pivot_offset = size * 0.5
		if is_instance_valid(_tw):
			_tw.kill()
		_tw = create_tween()
		var set_p := func(v: float) -> void: _mat.set_shader_parameter("pressed_amount", v)
		if InkKit.reduced_motion:
			_tw.tween_method(set_p, 1.0, 0.0, 0.08)
			return 0.08
		_tw.set_parallel(true)
		_tw.tween_property(self, "scale", Vector2(0.86, 0.86), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tw.tween_method(set_p, 0.0, 1.0, 0.06)
		_tw.chain().tween_interval(0.28)
		_tw.chain().set_parallel(true)
		_tw.tween_property(self, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tw.tween_method(set_p, 1.0, 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		return 0.56

	func _on_pressed() -> void:
		var dur := play_press()
		# Emit after the visible press beat so the action reads as deliberate.
		get_tree().create_timer(minf(dur, 0.34)).timeout.connect(func() -> void: tapped.emit())


# ============================================================================
# Unboxed list row (Command-List grammar): title, sub-line, right-aligned value.
# Selected row = solid accent invert with dark ink text.
# ============================================================================
class Row extends Button:
	var _bg: ColorRect
	var _mat: ShaderMaterial
	var _title: Label
	var _sub: Label
	var _value: Label
	var _cursor: Label
	var _tags: HBoxContainer
	var selected: bool = false
	var _hover: bool = false

	func _init(title: String, sub: String = "", value: String = "") -> void:
		custom_minimum_size = Vector2(0, 52 if sub != "" else 48)
		focus_mode = Control.FOCUS_ALL
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "disabled", "hover_pressed", "focus"]:
			add_theme_stylebox_override(st, empty)
		_bg = ColorRect.new()
		_bg.color = Color.WHITE
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.show_behind_parent = true
		_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_bg, false, Node.INTERNAL_MODE_FRONT)
		_mat = ShaderMaterial.new()
		_mat.shader = InkKit.SHADER_BUTTON
		_mat.set_shader_parameter("idle_fill", Color(0.12, 0.11, 0.13, 0.0))
		_mat.set_shader_parameter("neon_accent", InkKit.accent())
		_mat.set_shader_parameter("highlight_mode", 2.0)
		_bg.material = _mat

		var hb := HBoxContainer.new()
		hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 10
		hb.offset_right = -12
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 8)
		add_child(hb)
		_cursor = InkKit.label("", 13)
		_cursor.custom_minimum_size = Vector2(12, 0)
		_cursor.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hb.add_child(_cursor)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(v)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(top)
		_title = InkKit.label(title, 15)
		_title.clip_text = true
		_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		top.add_child(_title)
		_tags = HBoxContainer.new()
		_tags.add_theme_constant_override("separation", 4)
		_tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(_tags)
		if sub != "":
			_sub = InkKit.label(sub, 12, InkKit.COL_MUTED)
			_sub.clip_text = true
			_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			v.add_child(_sub)
		_value = InkKit.label(value, 14)
		_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hb.add_child(_value)
		mouse_entered.connect(func() -> void: _hover = true; _refresh())
		mouse_exited.connect(func() -> void: _hover = false; _refresh())
		resized.connect(func() -> void:
			if size.x > 1.0:
				_mat.set_shader_parameter("panel_size", size)
		)
		_refresh()

	func add_tag(t: Control) -> void:
		_tags.add_child(t)

	func set_selected(s: bool) -> void:
		selected = s
		_refresh()
		if s and not InkKit.reduced_motion:
			# 0.32s, 10px active-row nudge
			_cursor.position.x = -10
			var tw := create_tween()
			tw.tween_property(_cursor, "position:x", 0.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _refresh() -> void:
		_mat.set_shader_parameter("selected_amount", 1.0 if selected else 0.0)
		_mat.set_shader_parameter("hover_amount", 1.0 if _hover and not selected else 0.0)
		_mat.set_shader_parameter("disabled_amount", 1.0 if disabled else 0.0)
		var ink := InkKit.COL_INK_SOLID
		if selected:
			_cursor.text = "▸"
			for l in [_cursor, _title, _value]:
				l.add_theme_color_override("font_color", ink)
			if _sub:
				_sub.add_theme_color_override("font_color", Color(0.10, 0.12, 0.14))
		else:
			_cursor.text = "·" if _hover else ""
			_cursor.add_theme_color_override("font_color", InkKit.COL_MUTED)
			_title.add_theme_color_override("font_color", InkKit.COL_DIM if disabled else InkKit.COL_CREAM)
			_value.add_theme_color_override("font_color", InkKit.COL_DIM if disabled else InkKit.COL_CREAM)
			if _sub:
				_sub.add_theme_color_override("font_color", InkKit.COL_MUTED)


# ============================================================================
# Muted brass 5-point Sheriff-Star (Saloon / Bounty surfaces only).
# ============================================================================
class SheriffStar extends Control:
	func _init(p_size: float = 22.0) -> void:
		custom_minimum_size = Vector2(p_size, p_size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var ro := minf(size.x, size.y) * 0.44
		var ri := ro * 0.42
		var pts := PackedVector2Array()
		for i in range(10):
			var a := -PI * 0.5 + float(i) * (TAU / 10.0)
			pts.append(c + Vector2(cos(a), sin(a)) * (ro if i % 2 == 0 else ri))
		var col := InkKit.COL_BRASS
		draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.22))
		pts.append(pts[0])
		draw_polyline(pts, col, 1.4, true)
		for i in range(5):
			var a := -PI * 0.5 + float(i) * (TAU / 5.0)
			draw_circle(c + Vector2(cos(a), sin(a)) * ro, maxf(1.4, ro * 0.11), col)


# ============================================================================
# Pity pips: N chambers, filled = dry boards so far. Shape + text, not color only.
# ============================================================================
class Pips extends Control:
	var filled: int = 0
	var total: int = 4

	func _init(p_filled: int, p_total: int) -> void:
		filled = p_filled
		total = p_total
		custom_minimum_size = Vector2(p_total * 22, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in range(total):
			var c := Vector2(11 + i * 22, size.y * 0.5)
			if i < filled:
				draw_circle(c, 7.0, InkKit.accent())
			else:
				draw_arc(c, 7.0, 0.0, TAU, 20, InkKit.COL_MUTED, 1.2, true)


## One M.I.G.H.T. stat as a hairline track with a cream fill (no new colour tokens).
class StatBar extends Control:
	var value: int = 0
	var max_value: int = 24

	func _init(p_value: int, p_max: int = 24) -> void:
		value = p_value
		max_value = p_max
		custom_minimum_size = Vector2(60, 6)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y := size.y * 0.5
		draw_line(Vector2(0, y), Vector2(size.x, y), InkKit.COL_HAIRLINE, 2.0)
		var w := size.x * clampf(float(value) / float(max_value), 0.0, 1.0)
		draw_rect(Rect2(0, y - 2.5, w, 5.0), InkKit.COL_CREAM)


## Carousel position: the current slot is a filled accent dot, the rest hollow.
class Dots extends Control:
	var current: int = 0
	var total: int = 3

	func _init(p_current: int, p_total: int) -> void:
		current = p_current
		total = p_total
		custom_minimum_size = Vector2(p_total * 16, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in range(total):
			var c := Vector2(8 + i * 16, size.y * 0.5)
			if i == current:
				draw_circle(c, 5.0, InkKit.accent())
			else:
				draw_arc(c, 4.5, 0.0, TAU, 16, InkKit.COL_MUTED, 1.2, true)
