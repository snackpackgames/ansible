class_name PrototypeStarMapWidgets
extends RefCounted
## THROWAWAY PROTOTYPE — Ticket #20 (Map #16)
## Custom Starlight Ink HUD widgets for the Hybrid Frontier Star Map layout:
## - FuelPipsGauge: horizontal filled vs. empty capacity pips with FUEL: label
## - LabeledVitalBar: horizontal HP/MP bar with exact value rendered directly on top
## - ThreatClockWheel: circular clock wheel countdown with radial ticks
## - ThreatThumbnail: full-bleed neon-western hostile threat portrait
## - DrifterPortrait: full-bleed low-poly silhouette portrait for Crew Status cards


class FuelPipsGauge:
	extends Control

	var available: int = 8 : set = _set_avail
	var capacity: int = 8 : set = _set_cap
	var spent_preview: int = 0 : set = _set_prev
	var compact: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_update_min_size()

	func setup(p_avail: int, p_cap: int, p_preview: int = 0, p_compact: bool = false) -> void:
		available = p_avail
		capacity = maxi(1, p_cap)
		spent_preview = maxi(0, p_preview)
		compact = p_compact
		_update_min_size()
		queue_redraw()

	func _set_avail(v: int) -> void:
		available = v
		queue_redraw()

	func _set_cap(v: int) -> void:
		capacity = maxi(1, v)
		_update_min_size()
		queue_redraw()

	func _set_prev(v: int) -> void:
		spent_preview = maxi(0, v)
		queue_redraw()

	func _update_min_size() -> void:
		var pip_w := 8.5 if compact else 11.0
		var gap := 2.5 if compact else 4.0
		var label_w := 46.0 if compact else 56.0
		custom_minimum_size = Vector2(label_w + capacity * (pip_w + gap) + 4.0, 18.0 if compact else 20.0)

	func _draw() -> void:
		var pal := AccessibilitySettings.get_current_palette()
		var font := AccessibilitySettings.get_role_font("MonoTelemetry")
		if font == null:
			font = ThemeDB.fallback_font

		var fsize := 10 if compact else 12
		var label_w := 46.0 if compact else 56.0
		var col_fill: Color = pal["danger"] if available <= 2 else pal["primary"]
		var col_warn: Color = pal["secondary"]
		var col_empty_rim := Color(0.55, 0.53, 0.58, 0.55)
		var col_empty_bg := Color(0.09, 0.09, 0.12, 0.80)

		draw_string(font, Vector2(0.0, size.y * 0.5 + 4.0), "JUMPS:", HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, pal["text_secondary"])

		var pip_w := 8.5 if compact else 11.0
		var pip_h := 10.0 if compact else 12.0
		var gap := 2.5 if compact else 4.0
		var y := (size.y - pip_h) * 0.5
		var x := label_w

		for i in range(capacity):
			var r := Rect2(Vector2(x, y), Vector2(pip_w, pip_h))
			if i < available:
				var will_spend := (spent_preview > 0 and i >= maxi(0, available - spent_preview))
				var c := col_warn if will_spend else col_fill
				draw_rect(r, c, true)
				draw_rect(Rect2(r.position + Vector2(1.5, 1.5), Vector2(pip_w - 3.0, 2.5)), Color(1.0, 1.0, 1.0, 0.35), true)
			else:
				draw_rect(r, col_empty_bg, true)
				draw_rect(r, col_empty_rim, false, 1.3)
			x += pip_w + gap


class LabeledVitalBar:
	extends Control

	var current_val: int = 80
	var max_val: int = 100
	var prefix: String = "HP"
	var unit_suffix: String = ""
	var fill_color: Color = Color(0.29, 0.95, 0.63, 1.0)
	var compact: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(120, 18)

	func setup(p_prefix: String, p_cur: int, p_max: int, p_color: Color, p_compact: bool = false, p_min_w: float = 128.0, p_suffix: String = "") -> void:
		prefix = p_prefix
		current_val = maxi(0, p_cur)
		max_val = maxi(1, p_max)
		fill_color = p_color
		compact = p_compact
		unit_suffix = p_suffix
		custom_minimum_size = Vector2(p_min_w, 16.0 if compact else 18.0)
		queue_redraw()

	func _draw() -> void:
		var font := AccessibilitySettings.get_role_font("MonoTelemetry")
		if font == null:
			font = ThemeDB.fallback_font

		var r := Rect2(Vector2.ZERO, size)
		var ratio := clampf(float(current_val) / float(max_val), 0.0, 1.0)

		# Dark recessed bar track
		draw_rect(r, Color(0.08, 0.07, 0.11, 0.96), true)
		# Filled portion
		if ratio > 0.0:
			var fill_r := Rect2(Vector2.ZERO, Vector2(size.x * ratio, size.y))
			draw_rect(fill_r, Color(fill_color.r, fill_color.g, fill_color.b, 0.78), true)
			draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * ratio, 3.0)), Color(1.0, 1.0, 1.0, 0.25), true)

		# Crisp subtle outline
		draw_rect(r, Color(fill_color.r, fill_color.g, fill_color.b, 0.45), false, 1.0)

		# High-contrast numeric readout directly on top of the bar (shadow + cream ink)
		var txt := "%s %d/%d%s" % [prefix, current_val, max_val, unit_suffix]
		var fsize := 10 if compact else 11
		var tsz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
		var tx := (size.x - tsz.x) * 0.5
		var ty := size.y * 0.5 + (3.8 if compact else 4.2)
		draw_string(font, Vector2(tx + 1.0, ty + 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.03, 0.03, 0.05, 0.92))
		draw_string(font, Vector2(tx, ty), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.97, 0.95, 0.90, 1.0))


class ThreatClockWheel:
	extends Control

	var remaining: int = 9
	var max_value: int = 12
	var unit_label: String = "Cycles"
	var compact: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(56, 56)

	func setup(p_rem: int, p_max: int = 12, p_unit: String = "Cycles", p_compact: bool = false) -> void:
		remaining = maxi(0, p_rem)
		max_value = maxi(1, p_max)
		unit_label = p_unit
		compact = p_compact
		var dim := 44.0 if compact else 54.0
		custom_minimum_size = Vector2(dim, dim)
		queue_redraw()

	func _draw() -> void:
		var pal := AccessibilitySettings.get_current_palette()
		var font_mono := AccessibilitySettings.get_role_font("MonoTelemetry")
		if font_mono == null:
			font_mono = ThemeDB.fallback_font

		var c := size * 0.5
		var radius := minf(size.x, size.y) * 0.44
		var col_arc: Color = pal["danger"] if remaining <= 2 else (pal["secondary"] if remaining <= 4 else pal["primary"])
		var col_track := Color(0.28, 0.25, 0.32, 0.72)

		draw_circle(c, radius, Color(0.05, 0.04, 0.07, 0.96))
		draw_arc(c, radius, 0.0, TAU, 48, col_track, 3.6, true)

		var frac := clampf(float(remaining) / float(max_value), 0.0, 1.0)
		if frac > 0.0:
			var start_a := -PI * 0.5
			var end_a := start_a + TAU * frac
			draw_arc(c, radius, start_a, end_a, 48, col_arc, 3.8, true)

		for t in range(12):
			var ang := -PI * 0.5 + (TAU * float(t) / 12.0)
			var inner_r := radius - (5.0 if t % 3 == 0 else 3.2)
			var p0 := c + Vector2(cos(ang), sin(ang)) * inner_r
			var p1 := c + Vector2(cos(ang), sin(ang)) * (radius - 1.5)
			draw_line(p0, p1, Color(0.85, 0.82, 0.88, 0.40 if t % 3 == 0 else 0.18), 1.1)

		var num_str := str(remaining)
		var num_size := 15 if compact else 18
		var nsz := font_mono.get_string_size(num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, num_size)
		draw_string(font_mono, c + Vector2(-nsz.x * 0.5, 3.5 if compact else 4.0), num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, num_size, col_arc)

		var u_size := 7 if compact else 8
		var u_txt := "Cycle" if remaining == 1 else unit_label
		var usz := font_mono.get_string_size(u_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, u_size)
		draw_string(font_mono, c + Vector2(-usz.x * 0.5, 13.0 if compact else 15.0), u_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, u_size, pal["text_secondary"])


class ThreatThumbnail:
	extends Control

	var severity: int = 3
	var compact: bool = false
	var full_bleed: bool = true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(54, 54)

	func setup(p_severity: int = 3, p_compact: bool = false, p_full_bleed: bool = true) -> void:
		severity = p_severity
		compact = p_compact
		full_bleed = p_full_bleed
		var w := 48.0 if compact else 58.0
		var h := 44.0 if compact else 56.0
		custom_minimum_size = Vector2(w, h)
		queue_redraw()

	func _draw() -> void:
		var pal := AccessibilitySettings.get_current_palette()
		var col_danger: Color = pal["danger"]
		var col_warn: Color = pal["secondary"]

		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.18, 0.04, 0.10, 1.0), true)

		var c := size * 0.5
		var sc := minf(size.x, size.y) / 36.0
		draw_arc(c, 16.0 * sc, 0.0, TAU, 28, Color(col_danger.r, col_danger.g, col_danger.b, 0.28), 1.0)
		draw_arc(c, 10.0 * sc, 0.0, TAU, 24, Color(col_danger.r, col_danger.g, col_danger.b, 0.38), 1.0)

		var ship := PackedVector2Array([
			c + Vector2(0, -14) * sc,
			c + Vector2(11, -5) * sc,
			c + Vector2(14, 6) * sc,
			c + Vector2(5, 4) * sc,
			c + Vector2(4, 12) * sc,
			c + Vector2(0, 9) * sc,
			c + Vector2(-4, 12) * sc,
			c + Vector2(-5, 4) * sc,
			c + Vector2(-14, 6) * sc,
			c + Vector2(-11, -5) * sc,
		])
		draw_colored_polygon(ship, Color(0.28, 0.06, 0.13, 1.0))
		var closed := ship.duplicate()
		closed.append(ship[0])
		draw_polyline(closed, col_danger, 1.7, true)

		draw_circle(c + Vector2(-3.8, -2.5) * sc, 2.2 * sc, col_warn)
		draw_circle(c + Vector2(3.8, -2.5) * sc, 2.2 * sc, col_warn)

		if not full_bleed:
			draw_rect(rect, Color(col_danger.r, col_danger.g, col_danger.b, 0.72), false, 1.3)


class DrifterPortrait:
	extends Control

	var origin_id: String = "yeehaw"
	var accent: Color = Color(0.22, 0.94, 1.0, 1.0)
	var is_guest: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(54, 58)

	func setup(p_origin: String, p_accent: Color, p_guest: bool = false, p_compact: bool = false) -> void:
		origin_id = p_origin
		accent = p_accent
		is_guest = p_guest
		custom_minimum_size = Vector2(46.0 if p_compact else 56.0, 50.0 if p_compact else 62.0)
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		var bg := Color(0.11, 0.08, 0.16, 1.0) if not is_guest else Color(0.06, 0.12, 0.17, 1.0)
		draw_rect(rect, bg, true)
		var c := Vector2(size.x * 0.5, size.y * 0.54)
		var sc := minf(size.x, size.y) / 48.0

		# Soft neon backdrop halo
		draw_circle(c + Vector2(0, -4) * sc, 18.0 * sc, Color(accent.r, accent.g, accent.b, 0.16))

		# Shoulders / frontier duster silhouette flush to bottom edge
		var shoulders := PackedVector2Array([
			Vector2(0.0, size.y),
			c + Vector2(-18, 9) * sc,
			c + Vector2(-7, 4) * sc,
			c + Vector2(7, 4) * sc,
			c + Vector2(18, 9) * sc,
			Vector2(size.x, size.y),
		])
		draw_colored_polygon(shoulders, Color(0.18, 0.16, 0.23, 1.0))
		draw_polyline(PackedVector2Array([shoulders[1], shoulders[2], shoulders[3], shoulders[4]]), accent, 1.4, true)

		match origin_id:
			"mystic":
				# Signal Mystic CRT monitor head + glowing cyan face screen
				var box := Rect2(c + Vector2(-12, -18) * sc, Vector2(24, 19) * sc)
				draw_rect(box, Color(0.20, 0.19, 0.24, 1.0), true)
				draw_rect(box, accent, false, 1.6)
				var scr := Rect2(c + Vector2(-9, -15) * sc, Vector2(18, 13) * sc)
				draw_rect(scr, Color(0.05, 0.14, 0.18, 1.0), true)
				draw_circle(c + Vector2(-3.5, -9) * sc, 2.0 * sc, accent)
				draw_circle(c + Vector2(3.5, -9) * sc, 2.0 * sc, accent)
				draw_line(c + Vector2(-3, -5) * sc, c + Vector2(3, -5) * sc, accent, 1.4)
			"yeehaw":
				# Model Y33-H4W cowboy hat + outlaw bot glowing optic band
				draw_circle(c + Vector2(0, -8) * sc, 9.5 * sc, Color(0.22, 0.20, 0.26, 1.0))
				draw_arc(c + Vector2(0, -8) * sc, 9.5 * sc, 0, TAU, 24, accent, 1.4)
				draw_rect(Rect2(c + Vector2(-7, -11) * sc, Vector2(14, 4.5) * sc), accent, true)
				# Wide cowboy hat brim + crown
				draw_rect(Rect2(c + Vector2(-17, -15.5) * sc, Vector2(34, 3.2) * sc), Color(0.14, 0.12, 0.18, 1.0), true)
				draw_line(c + Vector2(-17, -14) * sc, c + Vector2(17, -14) * sc, accent, 1.6)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-9, -15.5) * sc, c + Vector2(-7, -23) * sc,
					c + Vector2(7, -23) * sc, c + Vector2(9, -15.5) * sc
				]), Color(0.16, 0.14, 0.21, 1.0))
			"indemnitor":
				# Indemnitor heavy vanguard helm + glowing T-visor
				var helm := PackedVector2Array([
					c + Vector2(-10, -17) * sc, c + Vector2(0, -21) * sc,
					c + Vector2(10, -17) * sc, c + Vector2(11, -3) * sc,
					c + Vector2(0, 2) * sc, c + Vector2(-11, -3) * sc,
				])
				draw_colored_polygon(helm, Color(0.22, 0.19, 0.24, 1.0))
				var closed := helm.duplicate()
				closed.append(helm[0])
				draw_polyline(closed, accent, 1.5, true)
				draw_line(c + Vector2(-7, -10) * sc, c + Vector2(7, -10) * sc, accent, 2.4)
				draw_line(c + Vector2(0, -10) * sc, c + Vector2(0, -3) * sc, accent, 2.0)
			_:
				# Cyber-Drifter guest hologram with neon poncho collar & visor
				draw_circle(c + Vector2(0, -9) * sc, 9.5 * sc, Color(0.12, 0.22, 0.28, 1.0))
				draw_arc(c + Vector2(0, -9) * sc, 9.5 * sc, 0, TAU, 24, accent, 1.5)
				draw_rect(Rect2(c + Vector2(-8, -11) * sc, Vector2(16, 3.8) * sc), accent, true)
				# Holographic scanlines on Guest portrait
				var sy := 3.0
				while sy < size.y:
					draw_line(Vector2(0, sy), Vector2(size.x, sy), Color(accent.r, accent.g, accent.b, 0.12), 1.0)
					sy += 4.0
