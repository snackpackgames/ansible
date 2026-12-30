class_name StarlightInkComponents
extends RefCounted
## StarlightInkComponents: production Starlight Ink (C2 · Straight Top) UI components.
## Torn-edge ink panels, tactile CTA buttons, sliding panels with row cascade, the unboxed
## Command List, the fluted Revolver Cylinder AP gauge, the Sheriff-Star emblem, status pills
## and the Holo-Shield bar. Every component restyles live when AccessibilitySettings changes
## (accent preset, text scale, Reduced Motion, Opaque High-Contrast Panels).

const PANEL_SHADER: Shader = preload("res://shaders/starlight_ink_panel.gdshader")
const BUTTON_SHADER: Shader = preload("res://shaders/starlight_ink_button.gdshader")

# Motion cadence (#86). Reduced Motion swaps translation/scale for short opacity changes.
const PRESS_IN_SEC := 0.06
const PRESS_HOLD_SEC := 0.28
const PRESS_RELEASE_SEC := 0.22
const PRESS_SCALE := 0.86
const PRESS_MODULATE := Color(0.56, 0.62, 0.68, 1.0)
const REDUCED_FLASH_SEC := 0.08
const PANEL_IN_SEC := 0.65
const PANEL_OUT_SEC := 0.55
const PANEL_SLIDE_PX := 40.0
const REDUCED_FADE_SEC := 0.10
const ROW_CASCADE_SEC := 0.42
const ROW_STAGGER_SEC := 0.075
const ROW_NUDGE_SEC := 0.32
const ROW_NUDGE_PX := 10.0

# Theme-independent material colours (Starlight Ink design system tokens).
const COL_BRASS := Color(0.76, 0.66, 0.50, 0.72)
const COL_CARTRIDGE := Color(0.84, 0.68, 0.36, 1.0)
const COL_CARTRIDGE_RIM := Color(0.92, 0.78, 0.50, 1.0)
const COL_GUNMETAL := Color(0.16, 0.16, 0.19, 0.98)
const COL_GUNMETAL_RIM := Color(0.46, 0.46, 0.48, 0.85)
const COL_SPENT := Color(0.28, 0.26, 0.30, 0.45)
const COL_HAIRLINE := Color(0.86, 0.84, 0.80, 0.20)

const MIN_TOUCH := 48.0
const PANEL_MARGIN := 16
const TORN_DEPTH := 5.5

static var _white_tex: ImageTexture = null


static func palette() -> Dictionary:
	return AccessibilitySettings.get_current_palette()


static func reduced_motion() -> bool:
	return AccessibilitySettings.reduced_motion


static func white_texture() -> ImageTexture:
	if _white_tex == null:
		var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white_tex = ImageTexture.create_from_image(img)
	return _white_tex


static func focus_ring_style() -> StyleBoxFlat:
	## Universal 2px active-accent focus ring, drawn outside the control.
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = palette()["primary"]
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(2)
	sb.set_expand_margin_all(2)
	return sb


static func connect_settings(callable: Callable) -> void:
	if not AccessibilitySettings.settings_changed.is_connected(callable):
		AccessibilitySettings.settings_changed.connect(callable)


static func disconnect_settings(callable: Callable) -> void:
	if AccessibilitySettings.settings_changed.is_connected(callable):
		AccessibilitySettings.settings_changed.disconnect(callable)


static func cascade_in(rows: Array) -> Tween:
	## Row cascade: 0.42s fade per row with a 75ms stagger; one 0.10s fade under Reduced Motion.
	if rows.is_empty():
		return null
	var host: Node = rows[0]
	if not host.is_inside_tree():
		for r in rows:
			(r as CanvasItem).modulate.a = 1.0
		return null
	var tween := host.create_tween().set_parallel(true)
	for i in range(rows.size()):
		var row := rows[i] as CanvasItem
		row.modulate.a = 0.0
		if reduced_motion():
			tween.tween_property(row, "modulate:a", 1.0, REDUCED_FADE_SEC)
		else:
			tween.tween_property(row, "modulate:a", 1.0, ROW_CASCADE_SEC).set_delay(i * ROW_STAGGER_SEC) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return tween


## Matte charcoal scrim slab: straight top with a 1px hairline, torn left/right/bottom.
class StarlightInkPanel:
	extends PanelContainer

	var opaque_override: Variant = null  ## null = follow AccessibilitySettings.opaque_high_contrast_panels
	var shader_material: ShaderMaterial

	func _init() -> void:
		shader_material = ShaderMaterial.new()
		shader_material.shader = StarlightInkComponents.PANEL_SHADER
		material = shader_material
		var sb := StyleBoxTexture.new()
		sb.texture = StarlightInkComponents.white_texture()
		var pad := StarlightInkComponents.PANEL_MARGIN
		var tear_pad := int(ceil(StarlightInkComponents.TORN_DEPTH))
		sb.content_margin_left = pad + tear_pad
		sb.content_margin_right = pad + tear_pad
		sb.content_margin_top = pad
		sb.content_margin_bottom = pad + tear_pad
		add_theme_stylebox_override("panel", sb)
		apply_settings()

	func _enter_tree() -> void:
		StarlightInkComponents.connect_settings(apply_settings)
		apply_settings()

	func _exit_tree() -> void:
		StarlightInkComponents.disconnect_settings(apply_settings)

	func is_opaque() -> bool:
		if opaque_override != null:
			return bool(opaque_override)
		return AccessibilitySettings.opaque_high_contrast_panels

	func apply_settings() -> void:
		var pal := StarlightInkComponents.palette()
		shader_material.set_shader_parameter("base_color", pal["panel"])
		shader_material.set_shader_parameter("opaque_color", pal["panel_opaque"])
		shader_material.set_shader_parameter("accent_color", pal["primary"])
		shader_material.set_shader_parameter("opaque_mode", is_opaque())
		shader_material.set_shader_parameter("torn_depth", StarlightInkComponents.TORN_DEPTH)
		var grain_on := AccessibilitySettings.is_grain_and_scanlines_enabled()
		shader_material.set_shader_parameter("motion_scale", AccessibilitySettings.get_motion_scale() if grain_on else 0.0)
		_sync_size()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_sync_size()

	func _sync_size() -> void:
		if size.x > 1.0 and size.y > 1.0:
			shader_material.set_shader_parameter("panel_size", size)


## Tactile CTA: calm cream-on-charcoal at rest, solid accent invert on hover/focus/active,
## and the shared mechanical press on every input (mouse, touch, keyboard, gamepad).
class StarlightInkButton:
	extends Button

	var is_cta: bool = true
	var is_active: bool = false : set = set_active  ## the one recommended action per view
	var press_tween: Tween = null
	var press_cue := "revolver_tick"
	var shader_material: ShaderMaterial
	var _bg: ColorRect
	var _hovered: bool = false
	var _focused: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(StarlightInkComponents.MIN_TOUCH, StarlightInkComponents.MIN_TOUCH)
		focus_mode = FOCUS_ALL
		shader_material = ShaderMaterial.new()
		shader_material.shader = StarlightInkComponents.BUTTON_SHADER
		_bg = ColorRect.new()
		_bg.color = Color.WHITE
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.show_behind_parent = true
		_bg.material = shader_material
		_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_bg, false, Node.INTERNAL_MODE_FRONT)
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 16
		empty.content_margin_right = 16
		empty.content_margin_top = 8
		empty.content_margin_bottom = 8
		for st in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, empty)
		mouse_entered.connect(func() -> void:
			_hovered = true
			_update_state()
		)
		mouse_exited.connect(func() -> void:
			_hovered = false
			_update_state()
		)
		focus_entered.connect(func() -> void:
			_focused = true
			_update_state()
		)
		focus_exited.connect(func() -> void:
			_focused = false
			_update_state()
		)
		pressed.connect(_on_pressed_action)
		apply_settings()

	func _ready() -> void:
		custom_minimum_size = Vector2(maxf(custom_minimum_size.x, StarlightInkComponents.MIN_TOUCH), maxf(custom_minimum_size.y, StarlightInkComponents.MIN_TOUCH))

	func _enter_tree() -> void:
		StarlightInkComponents.connect_settings(apply_settings)
		apply_settings()

	func _exit_tree() -> void:
		StarlightInkComponents.disconnect_settings(apply_settings)

	func set_active(val: bool) -> void:
		is_active = val
		_update_state()

	func apply_settings() -> void:
		var pal := StarlightInkComponents.palette()
		shader_material.set_shader_parameter("normal_bg", AccessibilitySettings.get_active_panel_color())
		shader_material.set_shader_parameter("border_color", pal["text_secondary"])
		shader_material.set_shader_parameter("active_accent", pal["primary"])
		add_theme_stylebox_override("focus", StarlightInkComponents.focus_ring_style())
		var font := AccessibilitySettings.get_role_font("BodySansSemiBold")
		if font != null:
			add_theme_font_override("font", font)
		add_theme_font_size_override("font_size", AccessibilitySettings.get_scaled_font_size("BodySans", AccessibilitySettings.is_compact_viewport))
		_update_state()

	func is_inverted() -> bool:
		return (_hovered or _focused or is_active) and not disabled

	func _update_state() -> void:
		var pal := StarlightInkComponents.palette()
		shader_material.set_shader_parameter("hover_amount", 1.0 if (_hovered or _focused) else 0.0)
		shader_material.set_shader_parameter("selected_amount", 1.0 if is_active else 0.0)
		shader_material.set_shader_parameter("disabled_amount", 1.0 if disabled else 0.0)
		var ink: Color = pal["text_inverted"] if is_inverted() else pal["text_primary"]
		for key in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(key, ink)
		add_theme_color_override("font_disabled_color", pal["text_secondary"])

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED and size.x > 1.0:
			shader_material.set_shader_parameter("panel_size", size)

	func _on_pressed_action() -> void:
		play_tactile_press()
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null and press_cue != "":
			audio.play_sfx(press_cue)

	func play_tactile_press() -> Tween:
		## 0.06s shrink to 0.86 + darken -> 0.28s held plateau -> 0.22s cubic release (0.56s).
		## Reduced Motion: a 0.08s darkened flash with no scale.
		if is_instance_valid(press_tween):
			press_tween.kill()
		scale = Vector2.ONE
		modulate = Color.WHITE
		pivot_offset = size * 0.5
		press_tween = create_tween()
		var set_pressed_amount := func(v: float) -> void: shader_material.set_shader_parameter("pressed_amount", v)
		if StarlightInkComponents.reduced_motion():
			press_tween.tween_method(set_pressed_amount, 1.0, 0.0, StarlightInkComponents.REDUCED_FLASH_SEC)
			return press_tween
		press_tween.set_parallel(true)
		press_tween.tween_property(self, "scale", Vector2.ONE * StarlightInkComponents.PRESS_SCALE, StarlightInkComponents.PRESS_IN_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		press_tween.tween_property(self, "modulate", StarlightInkComponents.PRESS_MODULATE, StarlightInkComponents.PRESS_IN_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		press_tween.tween_method(set_pressed_amount, 0.0, 1.0, StarlightInkComponents.PRESS_IN_SEC)
		# Release starts after the press-in plus the held plateau (explicit delay keeps the hold exact).
		var release_at := StarlightInkComponents.PRESS_IN_SEC + StarlightInkComponents.PRESS_HOLD_SEC
		press_tween.tween_property(self, "scale", Vector2.ONE, StarlightInkComponents.PRESS_RELEASE_SEC).set_delay(release_at).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		press_tween.tween_property(self, "modulate", Color.WHITE, StarlightInkComponents.PRESS_RELEASE_SEC).set_delay(release_at).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		press_tween.tween_method(set_pressed_amount, 1.0, 0.0, StarlightInkComponents.PRESS_RELEASE_SEC).set_delay(release_at).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		return press_tween


## Animated sliding panel wrapper: 0.65s in / 0.55s out with a 40px horizontal slide;
## a 0.10s opacity-only cross-fade under Reduced Motion.
class StarlightInkSlidingPanel:
	extends Control

	var is_open: bool = false
	var slide_tween: Tween = null
	## Distance from rest. Moves the offsets, so the panel stays anchored when the window resizes.
	var slide_px: float = 0.0 : set = set_slide_px

	var _rest := Vector2.ZERO  ## left and right offsets while not slid

	func set_slide_px(px: float) -> void:
		if slide_px == 0.0:
			_rest = Vector2(offset_left, offset_right)
		slide_px = px
		offset_left = _rest.x + px
		offset_right = _rest.y + px

	func slide_in(animated: bool = true) -> Tween:
		is_open = true
		visible = true
		if is_instance_valid(slide_tween):
			slide_tween.kill()
		if not animated or not is_inside_tree():
			slide_px = 0.0
			modulate.a = 1.0
			return null
		slide_tween = create_tween().set_parallel(true)
		if StarlightInkComponents.reduced_motion():
			slide_px = 0.0
			slide_tween.tween_property(self, "modulate:a", 1.0, StarlightInkComponents.REDUCED_FADE_SEC).from(0.0)
		else:
			slide_px = -StarlightInkComponents.PANEL_SLIDE_PX
			modulate.a = 0.0
			slide_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			slide_tween.tween_property(self, "slide_px", 0.0, StarlightInkComponents.PANEL_IN_SEC)
			slide_tween.tween_property(self, "modulate:a", 1.0, StarlightInkComponents.PANEL_IN_SEC)
		return slide_tween

	func slide_out(animated: bool = true) -> Tween:
		is_open = false
		if is_instance_valid(slide_tween):
			slide_tween.kill()
		if not animated or not is_inside_tree():
			modulate.a = 0.0
			slide_px = 0.0
			visible = false
			return null
		slide_tween = create_tween().set_parallel(true)
		if StarlightInkComponents.reduced_motion():
			slide_tween.tween_property(self, "modulate:a", 0.0, StarlightInkComponents.REDUCED_FADE_SEC)
		else:
			slide_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			slide_tween.tween_property(self, "slide_px", -StarlightInkComponents.PANEL_SLIDE_PX, StarlightInkComponents.PANEL_OUT_SEC)
			slide_tween.tween_property(self, "modulate:a", 0.0, StarlightInkComponents.PANEL_OUT_SEC)
		slide_tween.chain().tween_callback(func() -> void:
			visible = false
			slide_px = 0.0
		)
		return slide_tween


## One unboxed command row: ▸ cursor, label (wraps to 2 lines), right-aligned AP cost glyph.
class StarlightInkCommandRow:
	extends Button

	var selected: bool = false
	var nudge_tween: Tween = null
	var _bg: ColorRect
	var _content: HBoxContainer
	var cursor_label: Label
	var title_label: Label
	var cost_label: Label
	var _hovered: bool = false

	func _init() -> void:
		focus_mode = FOCUS_ALL
		custom_minimum_size = Vector2(240, StarlightInkComponents.MIN_TOUCH)
		text = ""
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, empty)
		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.show_behind_parent = true
		_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_bg, false, Node.INTERNAL_MODE_FRONT)
		_content = HBoxContainer.new()
		_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_content.offset_left = 10
		_content.offset_right = -10
		_content.add_theme_constant_override("separation", 6)
		add_child(_content)
		cursor_label = Label.new()
		cursor_label.custom_minimum_size = Vector2(14, 0)
		cursor_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_content.add_child(cursor_label)
		title_label = Label.new()
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title_label.max_lines_visible = 2
		title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_content.add_child(title_label)
		cost_label = Label.new()
		cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_content.add_child(cost_label)
		mouse_entered.connect(func() -> void:
			_hovered = true
			_update_visual()
		)
		mouse_exited.connect(func() -> void:
			_hovered = false
			_update_visual()
		)
		focus_entered.connect(_update_visual)
		focus_exited.connect(_update_visual)

	func set_content(title_txt: String, cost_txt: String, is_disabled: bool = false) -> void:
		title_label.text = title_txt
		cost_label.text = cost_txt
		disabled = is_disabled
		_update_visual()

	func set_selected(val: bool) -> void:
		selected = val
		_update_visual()

	func apply_settings() -> void:
		var compact := AccessibilitySettings.is_compact_viewport
		var body := AccessibilitySettings.get_role_font("BodySansSemiBold")
		var mono := AccessibilitySettings.get_role_font("MonoTelemetry")
		if body != null:
			title_label.add_theme_font_override("font", body)
			cursor_label.add_theme_font_override("font", body)
		if mono != null:
			cost_label.add_theme_font_override("font", mono)
		title_label.add_theme_font_size_override("font_size", AccessibilitySettings.get_scaled_font_size("BodySans", compact))
		cursor_label.add_theme_font_size_override("font_size", AccessibilitySettings.get_scaled_font_size("MicroChrome", compact))
		cost_label.add_theme_font_size_override("font_size", AccessibilitySettings.get_scaled_font_size("MonoTelemetry", compact))
		add_theme_stylebox_override("focus", StarlightInkComponents.focus_ring_style())
		_update_visual()

	func _update_visual() -> void:
		var pal := StarlightInkComponents.palette()
		var ink: Color = pal["text_primary"]
		var muted: Color = pal["text_secondary"]
		if disabled:
			cursor_label.text = ""
			ink = muted
			_bg.color = Color(0, 0, 0, 0)
		elif selected:
			cursor_label.text = "▸"
			ink = pal["text_inverted"]
			muted = pal["text_inverted"]
			_bg.color = pal["primary"]
		else:
			cursor_label.text = "·" if (_hovered or has_focus()) else ""
			_bg.color = Color(0, 0, 0, 0)
		cursor_label.add_theme_color_override("font_color", muted)
		title_label.add_theme_color_override("font_color", ink)
		cost_label.add_theme_color_override("font_color", muted)
		queue_redraw()

	func _draw() -> void:
		if not selected:
			draw_line(Vector2(0, size.y - 0.5), Vector2(size.x, size.y - 0.5), StarlightInkComponents.COL_HAIRLINE, 1.0)

	func play_nudge() -> Tween:
		## Active-row nudge: content slides in 10px over 0.32s; skipped under Reduced Motion.
		if is_instance_valid(nudge_tween):
			nudge_tween.kill()
		_content.offset_left = 10
		_content.offset_right = -10
		if StarlightInkComponents.reduced_motion() or not is_inside_tree():
			return null
		nudge_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		nudge_tween.tween_property(_content, "offset_left", 10.0, StarlightInkComponents.ROW_NUDGE_SEC).from(10.0 + StarlightInkComponents.ROW_NUDGE_PX)
		nudge_tween.tween_property(_content, "offset_right", -10.0, StarlightInkComponents.ROW_NUDGE_SEC).from(-10.0 + StarlightInkComponents.ROW_NUDGE_PX)
		return nudge_tween


## Vertical unboxed Command List with inline Cylinder AP cost glyphs (+1, •, ••).
class StarlightInkCommandList:
	extends VBoxContainer

	signal command_selected(index: int)
	signal command_activated(index: int)

	var rows: Array[StarlightInkCommandRow] = []
	var selected_index: int = -1

	func _init() -> void:
		add_theme_constant_override("separation", 0)

	func _enter_tree() -> void:
		StarlightInkComponents.connect_settings(apply_settings)
		apply_settings()

	func _exit_tree() -> void:
		StarlightInkComponents.disconnect_settings(apply_settings)

	func set_commands(items: Array) -> void:
		## items: [{"label": String, "cost": String, "disabled": bool}]
		for r in rows:
			r.queue_free()
		rows.clear()
		selected_index = -1
		for i in range(items.size()):
			var it: Dictionary = items[i]
			var row := StarlightInkCommandRow.new()
			add_child(row)
			row.set_content(String(it.get("label", "")), String(it.get("cost", "")), bool(it.get("disabled", false)))
			row.apply_settings()
			var idx := i
			row.pressed.connect(func() -> void:
				select(idx)
				command_activated.emit(idx)
			)
			row.focus_entered.connect(func() -> void: select(idx))
			rows.append(row)
		for i in range(rows.size()):
			if not rows[i].disabled:
				select(i, false)
				break

	func select(index: int, animate: bool = true) -> void:
		if index < 0 or index >= rows.size() or rows[index].disabled or index == selected_index:
			return
		selected_index = index
		for i in range(rows.size()):
			rows[i].set_selected(i == index)
		if animate:
			rows[index].play_nudge()
		command_selected.emit(index)

	func cascade_in() -> Tween:
		return StarlightInkComponents.cascade_in(rows)

	func apply_settings() -> void:
		for r in rows:
			r.apply_settings()


## Fluted 5-chamber Revolver Cylinder AP gauge: gunmetal drum plus standing brass
## cartridges with active-accent plasma tips; spent AP stays visible as dim casings.
class RevolverCylinderGauge:
	extends Control

	var max_ap: int = 5
	var current_ap: int = 5
	var show_cartridges: bool = true : set = set_show_cartridges

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_update_min_size()

	func _enter_tree() -> void:
		StarlightInkComponents.connect_settings(queue_redraw)

	func _exit_tree() -> void:
		StarlightInkComponents.disconnect_settings(queue_redraw)

	func set_show_cartridges(val: bool) -> void:
		show_cartridges = val
		_update_min_size()
		queue_redraw()

	func _update_min_size() -> void:
		custom_minimum_size = Vector2(54.0 + 14.0 * max_ap, 48.0) if show_cartridges else Vector2(48.0, 48.0)

	func set_ap(current: int, maximum: int = 5) -> void:
		max_ap = maxi(1, maximum)
		current_ap = clampi(current, 0, max_ap)
		tooltip_text = "AP %d/%d" % [current_ap, max_ap]
		_update_min_size()
		queue_redraw()

	func _draw() -> void:
		var neon: Color = StarlightInkComponents.palette()["primary"]
		var drum_r := minf(size.y * 0.45, 21.0)
		var c := Vector2(drum_r + 3.0, size.y * 0.5) if show_cartridges else size * 0.5
		draw_circle(c, drum_r, StarlightInkComponents.COL_GUNMETAL)
		draw_arc(c, drum_r, 0.0, TAU, 32, StarlightInkComponents.COL_GUNMETAL_RIM, 1.5, true)
		for i in range(max_ap):
			var flute_ang := -PI * 0.5 + (float(i) + 0.5) * (TAU / float(max_ap))
			draw_circle(c + Vector2(cos(flute_ang), sin(flute_ang)) * (drum_r * 1.02), drum_r * 0.16, Color(0.055, 0.050, 0.065, 0.95))
		draw_circle(c, drum_r * 0.16, Color(0.55, 0.52, 0.48, 0.90))
		draw_circle(c, drum_r * 0.07, Color(0.12, 0.11, 0.14, 1.0))
		var orbit_r := drum_r * 0.57
		var ch_r := drum_r * 0.23
		for i in range(max_ap):
			var ang := -PI * 0.5 + float(i) * (TAU / float(max_ap))
			var p := c + Vector2(cos(ang), sin(ang)) * orbit_r
			if i < current_ap:
				draw_circle(p, ch_r + 2.0, Color(neon.r, neon.g, neon.b, 0.28))
				draw_circle(p, ch_r, StarlightInkComponents.COL_CARTRIDGE)
				draw_circle(p, ch_r * 0.56, neon)
			else:
				draw_circle(p, ch_r, Color(0.05, 0.045, 0.06, 0.98))
				draw_arc(p, ch_r, 0.0, TAU, 16, Color(0.32, 0.30, 0.34, 0.75), 1.1, true)
		if not show_cartridges:
			return
		var start_x := c.x + drum_r + 12.0
		var base_y := size.y * 0.5 + 11.0
		for i in range(max_ap):
			var bx := start_x + float(i) * 14.0
			var casing := Rect2(bx - 3.5, base_y - 13.0, 7.0, 11.5)
			var rim := Rect2(bx - 4.4, base_y - 2.0, 8.8, 2.2)
			var tip := PackedVector2Array([
				Vector2(bx - 3.5, base_y - 13.0), Vector2(bx - 2.6, base_y - 18.5), Vector2(bx, base_y - 22.0),
				Vector2(bx + 2.6, base_y - 18.5), Vector2(bx + 3.5, base_y - 13.0),
			])
			if i < current_ap:
				draw_rect(casing, StarlightInkComponents.COL_CARTRIDGE, true)
				draw_rect(rim, StarlightInkComponents.COL_CARTRIDGE_RIM, true)
				draw_colored_polygon(tip, neon)
			else:
				draw_rect(casing, StarlightInkComponents.COL_SPENT, false, 1.1)
				draw_rect(rim, StarlightInkComponents.COL_SPENT, true)
				tip.append(tip[0])
				draw_polyline(tip, StarlightInkComponents.COL_SPENT, 1.0, true)


## Muted brass 5-point Sheriff-Star emblem; active-accent when it marks the acting Drifter.
class SheriffStar:
	extends Control

	var active: bool = false : set = set_active

	func _init(p_size: float = 20.0) -> void:
		custom_minimum_size = Vector2(p_size, p_size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _enter_tree() -> void:
		StarlightInkComponents.connect_settings(queue_redraw)

	func _exit_tree() -> void:
		StarlightInkComponents.disconnect_settings(queue_redraw)

	func set_active(val: bool) -> void:
		active = val
		queue_redraw()

	func star_color() -> Color:
		return StarlightInkComponents.palette()["primary"] if active else StarlightInkComponents.COL_BRASS

	func _draw() -> void:
		var col := star_color()
		var c := size * 0.5
		var r_outer := minf(size.x, size.y) * 0.44
		var r_inner := r_outer * 0.42
		var pts := PackedVector2Array()
		for i in range(10):
			var ang := -PI * 0.5 + float(i) * (TAU / 10.0)
			pts.append(c + Vector2(cos(ang), sin(ang)) * (r_outer if i % 2 == 0 else r_inner))
		draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.22))
		pts.append(pts[0])
		draw_polyline(pts, col, 1.4, true)
		for i in range(5):
			var ang := -PI * 0.5 + float(i) * (TAU / 5.0)
			draw_circle(c + Vector2(cos(ang), sin(ang)) * r_outer, maxf(1.4, r_outer * 0.11), col)


## Colorblind-safe status tag: [pip] [label] [stacks/turns]. Buffs are rounded pills with ▲,
## debuffs are notched pills with angled ends and ▼, so shape and pip carry the meaning even
## where two presets make danger and accent nearly the same colour. Per-status icons: #128.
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
	const STACK_CAPS := {"Burn": 3, "Shock": 3}
	const NOTCH := 7.0
	const BUFF_RADIUS := 6
	const TINT := 0.22

	var status_name: String = "Guard"
	var stacks_or_turns: String = ""
	var icon_rect: TextureRect
	var pip_label: Label
	var name_label: Label
	var count_label: Label
	var _box: HBoxContainer

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		_box = HBoxContainer.new()
		_box.add_theme_constant_override("separation", 4)
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_box)
		icon_rect = TextureRect.new()
		icon_rect.visible = false
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.custom_minimum_size = Vector2(14, 14)
		_box.add_child(icon_rect)
		pip_label = Label.new()
		name_label = Label.new()
		count_label = Label.new()
		for lbl in [pip_label, name_label, count_label]:
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_box.add_child(lbl)

	func _enter_tree() -> void:
		StarlightInkComponents.connect_settings(_restyle)
		_restyle()

	func _exit_tree() -> void:
		StarlightInkComponents.disconnect_settings(_restyle)

	func setup(p_status: String, p_stacks: String = "") -> void:
		status_name = p_status
		stacks_or_turns = p_stacks
		_restyle()

	func set_stacks(count: int) -> void:
		## Burn and Shock stack x1-x3; other statuses ignore stacks.
		if STACK_CAPS.has(status_name):
			stacks_or_turns = "x%d" % clampi(count, 1, int(STACK_CAPS[status_name]))
		_restyle()

	func set_turns(turns: int) -> void:
		stacks_or_turns = "%dT" % maxi(0, turns)
		_restyle()

	func set_icon(tex: Texture2D) -> void:
		icon_rect.texture = tex
		icon_rect.visible = tex != null

	func is_buff() -> bool:
		var info: Dictionary = CANONICAL_STATUSES.get(status_name, {"type": "buff"})
		return info["type"] == "buff"

	func signal_color() -> Color:
		var pal := StarlightInkComponents.palette()
		return pal["buff"] if is_buff() else pal["danger"]

	func _restyle() -> void:
		var pal := StarlightInkComponents.palette()
		var compact := AccessibilitySettings.is_compact_viewport
		var info: Dictionary = CANONICAL_STATUSES.get(status_name, {"type": "buff", "pip": "▲"})
		pip_label.text = String(info["pip"])
		name_label.text = AccessibilitySettings.localize(status_name)
		count_label.text = stacks_or_turns
		count_label.visible = stacks_or_turns != ""
		var chrome := AccessibilitySettings.get_role_font("MicroChrome")
		var mono := AccessibilitySettings.get_role_font("MonoTelemetry")
		var chrome_size := AccessibilitySettings.get_scaled_font_size("MicroChrome", compact)
		if chrome != null:
			name_label.add_theme_font_override("font", chrome)
			pip_label.add_theme_font_override("font", chrome)
		if mono != null:
			count_label.add_theme_font_override("font", mono)
		name_label.add_theme_font_size_override("font_size", chrome_size)
		pip_label.add_theme_font_size_override("font_size", maxi(10, chrome_size - 3))
		count_label.add_theme_font_size_override("font_size", maxi(12, chrome_size - 1))
		pip_label.add_theme_color_override("font_color", signal_color())
		name_label.add_theme_color_override("font_color", pal["text_primary"])
		count_label.add_theme_color_override("font_color", pal["text_secondary"])
		var sb := StyleBoxEmpty.new()
		var side := 8.0 + (0.0 if is_buff() else NOTCH)
		sb.content_margin_left = side
		sb.content_margin_right = side
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		add_theme_stylebox_override("panel", sb)
		tooltip_text = "%s: %s %s" % ["Buff" if is_buff() else "Debuff", name_label.text, stacks_or_turns]
		queue_redraw()

	func pill_points() -> PackedVector2Array:
		## Notched debuff outline (angled ends); empty for buffs, which draw a rounded box.
		if is_buff():
			return PackedVector2Array()
		return PackedVector2Array([Vector2(NOTCH, 0), Vector2(size.x, 0), Vector2(size.x - NOTCH, size.y), Vector2(0, size.y)])

	func _draw() -> void:
		var pal := StarlightInkComponents.palette()
		var col := signal_color()
		var fill: Color = (pal["bg"] as Color).lerp(col, TINT)
		if is_buff():
			var sb := StyleBoxFlat.new()
			sb.bg_color = fill
			sb.border_color = col
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(BUFF_RADIUS)
			sb.anti_aliasing = true
			draw_style_box(sb, Rect2(Vector2.ZERO, size))
		else:
			var pts := pill_points()
			draw_colored_polygon(pts, fill)
			pts.append(pts[0])
			draw_polyline(pts, col, 1.0, true)


## Diamond badge marking an enemy HP bar.
class FoeBadge:
	extends Control

	func _init() -> void:
		custom_minimum_size = Vector2(18, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var col: Color = StarlightInkComponents.palette()["danger"]
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.45
		var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)])
		draw_polyline(pts, col, 1.2, true)
		draw_circle(c, r * 0.28, col)


## Diagonal-hatched translucent Holo-Shield overlay (clips its own hatch).
class HoloShieldOverlay:
	extends Control

	const PITCH := 5.0

	func _init() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var buff: Color = StarlightInkComponents.palette()["buff"]
		draw_rect(Rect2(Vector2.ZERO, size), Color(buff.r, buff.g, buff.b, 0.18), true)
		var x := -size.y
		while x < size.x:
			draw_line(Vector2(x, size.y), Vector2(x + size.y, 0), Color(buff.r, buff.g, buff.b, 0.7), 2.0)
			x += PITCH
		draw_line(Vector2(0.5, 0), Vector2(0.5, size.y), buff, 1.0)


## HP track with the calm cream fill (danger at <= 25%) and the Holo-Shield overlay.
class HoloShieldTrack:
	extends Control

	const HEIGHT := 8.0

	var hp: int = 100
	var hp_max: int = 100
	var shield: int = 0
	var overlay: HoloShieldOverlay

	func _init() -> void:
		custom_minimum_size = Vector2(160, HEIGHT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay = HoloShieldOverlay.new()
		add_child(overlay)

	func is_low() -> bool:
		return float(hp) / float(maxi(1, hp_max)) <= 0.25

	func hp_ratio() -> float:
		return clampf(float(hp) / float(maxi(1, hp_max)), 0.0, 1.0)

	func shield_rect() -> Rect2:
		## Shield is drawn over the end of the HP fill, capped at the track's width.
		if shield <= 0:
			return Rect2()
		var w := size.x * clampf(float(shield) / float(maxi(1, hp_max)), 0.0, 1.0)
		var left := clampf(size.x * hp_ratio(), 0.0, size.x - w)
		return Rect2(left, 0, w, size.y)

	func refresh() -> void:
		var r := shield_rect()
		overlay.visible = r.size.x > 0.0
		overlay.position = r.position
		overlay.size = r.size
		overlay.queue_redraw()
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			refresh()

	func _draw() -> void:
		var pal := StarlightInkComponents.palette()
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.20, 0.19, 0.22, 0.72), true)
		var fill_col: Color = pal["danger"] if is_low() else Color(0.86, 0.85, 0.80, 0.95)
		draw_rect(Rect2(0, 0, size.x * hp_ratio(), size.y), fill_col, true)


## HP + Holo-Shield bar with a monospace hp/max (+N) readout. Friend: brass faction bar on
## the left and a Sheriff-Star on the acting Drifter. Foe: diamond badge on the right and a
## pulsing ! while the enemy has a Pending Intent (steady under Reduced Motion).
class HoloShieldBar:
	extends VBoxContainer

	const PULSE_SEC := 1.2

	var hp_current: int = 100
	var hp_max: int = 100
	var shield_current: int = 0
	var display_name: String = ""
	var is_foe: bool = false
	var is_active: bool = false
	var has_intent: bool = false

	var header: HBoxContainer
	var faction_bar: ColorRect
	var star: SheriffStar
	var name_label: Label
	var readout_label: Label
	var shield_label: Label
	var intent_label: Label
	var badge: FoeBadge
	var track: HoloShieldTrack
	var pulse_tween: Tween = null

	func _init() -> void:
		add_theme_constant_override("separation", 4)
		custom_minimum_size = Vector2(220, 0)
		header = HBoxContainer.new()
		header.add_theme_constant_override("separation", 6)
		add_child(header)
		faction_bar = ColorRect.new()
		faction_bar.custom_minimum_size = Vector2(3, 0)
		faction_bar.color = StarlightInkComponents.COL_BRASS
		header.add_child(faction_bar)
		star = SheriffStar.new(16.0)
		star.active = true
		header.add_child(star)
		name_label = Label.new()
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		header.add_child(name_label)
		readout_label = Label.new()
		header.add_child(readout_label)
		shield_label = Label.new()
		header.add_child(shield_label)
		intent_label = Label.new()
		intent_label.text = "!"
		header.add_child(intent_label)
		badge = FoeBadge.new()
		header.add_child(badge)
		track = HoloShieldTrack.new()
		add_child(track)
		_apply_layout()

	func _enter_tree() -> void:
		StarlightInkComponents.connect_settings(_restyle)
		_restyle()

	func _exit_tree() -> void:
		StarlightInkComponents.disconnect_settings(_restyle)
		if is_instance_valid(pulse_tween):
			pulse_tween.kill()

	func setup(p_name: String, foe: bool = false, active: bool = false) -> void:
		display_name = p_name
		is_foe = foe
		is_active = active
		_apply_layout()
		_restyle()

	func set_intent(val: bool) -> void:
		has_intent = val
		_apply_layout()
		_update_pulse()

	func set_stats(curr_hp: int, max_hp: int, shield: int) -> void:
		hp_max = maxi(1, max_hp)
		hp_current = clampi(curr_hp, 0, hp_max)
		shield_current = maxi(0, shield)
		track.hp = hp_current
		track.hp_max = hp_max
		track.shield = shield_current
		readout_label.text = "%d/%d" % [hp_current, hp_max]
		shield_label.text = "(+%d)" % shield_current
		shield_label.visible = shield_current > 0
		track.refresh()

	func readout_text() -> String:
		return readout_label.text + ((" " + shield_label.text) if shield_label.visible else "")

	func _apply_layout() -> void:
		faction_bar.visible = not is_foe
		star.visible = (not is_foe) and is_active
		badge.visible = is_foe
		intent_label.visible = is_foe and has_intent

	func _restyle() -> void:
		var pal := StarlightInkComponents.palette()
		var compact := AccessibilitySettings.is_compact_viewport
		name_label.text = AccessibilitySettings.localize(display_name) if display_name != "" else ""
		var slab := AccessibilitySettings.get_role_font("HeaderSlabSemiBold")
		var mono := AccessibilitySettings.get_role_font("MonoTelemetry")
		if slab != null:
			name_label.add_theme_font_override("font", slab)
		for lbl in [readout_label, shield_label, intent_label]:
			if mono != null:
				lbl.add_theme_font_override("font", mono)
			lbl.add_theme_font_size_override("font_size", AccessibilitySettings.get_scaled_font_size("MonoTelemetry", compact))
		name_label.add_theme_font_size_override("font_size", AccessibilitySettings.get_scaled_font_size("BodySans", compact))
		name_label.add_theme_color_override("font_color", pal["text_primary"])
		readout_label.add_theme_color_override("font_color", pal["text_primary"])
		shield_label.add_theme_color_override("font_color", pal["buff"])
		intent_label.add_theme_color_override("font_color", pal["danger"])
		badge.queue_redraw()
		track.refresh()
		_update_pulse()

	func _update_pulse() -> void:
		if is_instance_valid(pulse_tween):
			pulse_tween.kill()
		pulse_tween = null
		intent_label.modulate.a = 1.0
		if not (is_foe and has_intent) or StarlightInkComponents.reduced_motion() or not is_inside_tree():
			return
		pulse_tween = create_tween().set_loops()
		pulse_tween.tween_property(intent_label, "modulate:a", 0.35, PULSE_SEC * 0.5).set_trans(Tween.TRANS_SINE)
		pulse_tween.tween_property(intent_label, "modulate:a", 1.0, PULSE_SEC * 0.5).set_trans(Tween.TRANS_SINE)


## Reusable modal presenter enforcing max-1-modal depth and ≤ 88% SafeAreaFrame height cap with
## internal scrolling. Hidden while empty, so its scrim neither dims nor blocks the screen behind it.
class StarlightInkModalPresenter:
	extends Control

	const MAX_HEIGHT_RATIO := 0.88

	signal modal_presented(modal: Control)
	signal modal_closed(modal: Control)

	var current_modal: Control = null
	var scrim: ColorRect

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scrim = ColorRect.new()
		scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scrim.color = Color(0, 0, 0, 0.7)
		add_child(scrim)
		visible = false

	func present(modal: Control) -> void:
		if is_instance_valid(current_modal):
			close_current()
		current_modal = modal
		var scroll := ScrollContainer.new()
		scroll.name = "ModalScroll"
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scroll.anchor_top = (1.0 - MAX_HEIGHT_RATIO) * 0.5
		scroll.anchor_bottom = 1.0 - scroll.anchor_top
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		modal.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
		modal.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
		modal.reparent(scroll) if modal.get_parent() else scroll.add_child(modal)
		add_child(scroll)
		visible = true
		modal_presented.emit(modal)

	func close_current() -> void:
		if is_instance_valid(current_modal):
			var m := current_modal
			current_modal = null
			# Detach immediately so max-1-modal depth holds within the same frame; free at idle.
			var node_to_free: Node = m.get_parent() if m.get_parent() is ScrollContainer else m
			if node_to_free.get_parent():
				node_to_free.get_parent().remove_child(node_to_free)
			node_to_free.queue_free()
			visible = false
			modal_closed.emit(m)


## Fog-of-War Star Map Shell: interactive canvas, slim expedition bar, and 2-step POI Inspector drawer with PLOT JUMP CTA.
class StarlightInkStarMapShell:
	extends Control

	signal poi_selected(poi_id: String)
	signal plot_jump_requested(poi_id: String)
	signal extract_requested

	var expedition_bar: HBoxContainer
	var inspector_drawer: Control
	var plot_jump_btn: Button
	var active_poi_id: String = ""

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_build_ui()

	func _build_ui() -> void:
		expedition_bar = HBoxContainer.new()
		expedition_bar.name = "ExpeditionBar"
		expedition_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		add_child(expedition_bar)

		inspector_drawer = Control.new()
		inspector_drawer.name = "POIInspector"
		add_child(inspector_drawer)

		plot_jump_btn = StarlightInkComponents.StarlightInkButton.new()
		plot_jump_btn.text = "PLOT JUMP"
		plot_jump_btn.is_active = true
		plot_jump_btn.custom_minimum_size = Vector2(StarlightInkComponents.MIN_TOUCH, StarlightInkComponents.MIN_TOUCH)
		plot_jump_btn.pressed.connect(func() -> void:
			var audio := get_node_or_null("/root/AudioManager")
			if audio != null and audio.has_method("play_sfx"):
				audio.play_sfx("warp_whoosh")
			plot_jump_requested.emit(active_poi_id)
		)
		inspector_drawer.add_child(plot_jump_btn)

	func select_poi(poi_id: String) -> void:
		active_poi_id = poi_id
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null and audio.has_method("play_sfx"):
			audio.play_sfx("sonar_ping")
		poi_selected.emit(poi_id)


## Narrative Scene Dialog Shell: asymmetric split with warm-cream story card and ≥ 48dp Choice Rows.
class StarlightInkNarrativeShell:
	extends Control

	signal choice_selected(index: int)

	var story_panel: Control
	var choices_container: VBoxContainer
	var choices: Array[Button] = []

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var split := HBoxContainer.new()
		split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(split)

		story_panel = StarlightInkComponents.StarlightInkPanel.new()
		story_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.add_child(story_panel)

		choices_container = VBoxContainer.new()
		choices_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choices_container.add_theme_constant_override("separation", 8)
		split.add_child(choices_container)

	func set_choices(items: Array) -> void:
		for c in choices:
			c.queue_free()
		choices.clear()
		for i in range(items.size()):
			var it: Dictionary = items[i]
			var btn := StarlightInkComponents.StarlightInkButton.new()
			btn.text = String(it.get("label", ""))
			btn.custom_minimum_size = Vector2(0, StarlightInkComponents.MIN_TOUCH)
			var idx := i
			btn.pressed.connect(func() -> void:
				var audio := get_node_or_null("/root/AudioManager")
				if audio != null and audio.has_method("play_sfx"):
					audio.play_sfx("radio_chirp")
				choice_selected.emit(idx)
			)
			choices_container.add_child(btn)
			choices.append(btn)


## Reusable Master-Detail container: side-by-side on Wide/Medium, Two-Screen Drill-Down on Compact.
class StarlightInkMasterDetailContainer:
	extends Control

	signal item_selected(id: String)
	signal back_pressed

	var split: HBoxContainer
	var list_pane: VBoxContainer
	var detail_pane: Control
	var back_btn: Button
	var is_compact_mode: bool = false
	var showing_detail_on_compact: bool = false

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		split = HBoxContainer.new()
		split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		split.add_theme_constant_override("separation", 16)
		add_child(split)

		list_pane = VBoxContainer.new()
		list_pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.add_child(list_pane)

		detail_pane = StarlightInkComponents.StarlightInkPanel.new()
		detail_pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.add_child(detail_pane)

		back_btn = StarlightInkComponents.StarlightInkButton.new()
		back_btn.text = "< Back"
		back_btn.custom_minimum_size = Vector2(StarlightInkComponents.MIN_TOUCH, StarlightInkComponents.MIN_TOUCH)
		back_btn.visible = false
		back_btn.pressed.connect(func() -> void:
			showing_detail_on_compact = false
			_update_view_mode()
			back_pressed.emit()
		)
		add_child(back_btn)

	func set_compact(compact: bool) -> void:
		is_compact_mode = compact
		_update_view_mode()

	func _update_view_mode() -> void:
		if is_compact_mode:
			list_pane.visible = not showing_detail_on_compact
			detail_pane.visible = showing_detail_on_compact
			back_btn.visible = showing_detail_on_compact
		else:
			list_pane.visible = true
			detail_pane.visible = true
			back_btn.visible = false


## Ansible Outpost Hub Shell: top Resource Bar, collapsible Navigation Rail, and Master-Detail container.
class StarlightInkOutpostHubShell:
	extends Control

	var resource_bar: HBoxContainer
	var nav_rail: VBoxContainer
	var master_detail: StarlightInkMasterDetailContainer

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(vb)

		resource_bar = HBoxContainer.new()
		vb.add_child(resource_bar)

		var hb := HBoxContainer.new()
		hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(hb)

		nav_rail = VBoxContainer.new()
		hb.add_child(nav_rail)

		master_detail = StarlightInkMasterDetailContainer.new()
		master_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(master_detail)

	func set_compact_rail(compact: bool) -> void:
		nav_rail.custom_minimum_size.x = 56.0 if compact else 180.0
		master_detail.set_compact(compact)

