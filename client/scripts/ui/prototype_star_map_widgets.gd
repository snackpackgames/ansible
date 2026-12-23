class_name PrototypeStarMapWidgets
extends RefCounted
## THROWAWAY PROTOTYPE — Ticket #20 (Map #16)
## Custom Starlight Ink HUD widgets for the Hybrid Frontier Star Map layout:
## - FuelPipsGauge: horizontal filled vs. empty capacity pips with FUEL: label
## - ThreatClockWheel: circular clock wheel countdown with radial ticks
## - ThreatThumbnail: neon-western hostile threat portrait badge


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
		var pip_w := 9.0 if compact else 11.0
		var gap := 3.0 if compact else 4.0
		var label_w := 44.0 if compact else 50.0
		custom_minimum_size = Vector2(label_w + capacity * (pip_w + gap) + 4.0, 20.0 if compact else 22.0)

	func _draw() -> void:
		var pal := AccessibilitySettings.get_current_palette()
		var font := AccessibilitySettings.get_role_font("MonoTelemetry")
		if font == null:
			font = ThemeDB.fallback_font

		var fsize := 11 if compact else 12
		var label_w := 44.0 if compact else 50.0
		var col_fill: Color = pal["danger"] if available <= 2 else pal["primary"]
		var col_warn: Color = pal["secondary"]
		var col_empty_rim := Color(0.55, 0.53, 0.58, 0.55)
		var col_empty_bg := Color(0.09, 0.09, 0.12, 0.80)

		draw_string(font, Vector2(0.0, size.y * 0.5 + 4.5), "FUEL:", HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, pal["text_secondary"])

		var pip_w := 9.0 if compact else 11.0
		var pip_h := 11.0 if compact else 13.0
		var gap := 3.0 if compact else 4.0
		var y := (size.y - pip_h) * 0.5
		var x := label_w

		for i in range(capacity):
			var r := Rect2(Vector2(x, y), Vector2(pip_w, pip_h))
			if i < available:
				var will_spend := (spent_preview > 0 and i >= maxi(0, available - spent_preview))
				var c := col_warn if will_spend else col_fill
				draw_rect(r, c, true)
				# Crisp inner highlight bar for mechanical gauge feel
				draw_rect(Rect2(r.position + Vector2(1.5, 1.5), Vector2(pip_w - 3.0, 2.5)), Color(1.0, 1.0, 1.0, 0.35), true)
			else:
				# Empty used-capacity pip
				draw_rect(r, col_empty_bg, true)
				draw_rect(r, col_empty_rim, false, 1.3)
			x += pip_w + gap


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
		var dim := 46.0 if compact else 56.0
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

		# Dial background
		draw_circle(c, radius, Color(0.05, 0.04, 0.07, 0.96))
		# Full clock track
		draw_arc(c, radius, 0.0, TAU, 48, col_track, 3.6, true)

		# Remaining countdown arc starting at 12 o'clock (-PI/2)
		var frac := clampf(float(remaining) / float(max_value), 0.0, 1.0)
		if frac > 0.0:
			var start_a := -PI * 0.5
			var end_a := start_a + TAU * frac
			draw_arc(c, radius, start_a, end_a, 48, col_arc, 3.8, true)

		# 12 subtle clock-face tick marks
		for t in range(12):
			var ang := -PI * 0.5 + (TAU * float(t) / 12.0)
			var inner_r := radius - (5.0 if t % 3 == 0 else 3.2)
			var p0 := c + Vector2(cos(ang), sin(ang)) * inner_r
			var p1 := c + Vector2(cos(ang), sin(ang)) * (radius - 1.5)
			draw_line(p0, p1, Color(0.85, 0.82, 0.88, 0.40 if t % 3 == 0 else 0.18), 1.1)

		# Center numeral
		var num_str := str(remaining)
		var num_size := 16 if compact else 19
		var nsz := font_mono.get_string_size(num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, num_size)
		draw_string(font_mono, c + Vector2(-nsz.x * 0.5, 4.0 if compact else 4.5), num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, num_size, col_arc)

		# Tiny unit label right below numeral inside dial
		var u_size := 8 if compact else 9
		var u_txt := "Cycle" if remaining == 1 else unit_label
		var usz := font_mono.get_string_size(u_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, u_size)
		draw_string(font_mono, c + Vector2(-usz.x * 0.5, 14.0 if compact else 16.0), u_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, u_size, pal["text_secondary"])


class ThreatThumbnail:
	extends Control

	var severity: int = 3
	var compact: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(46, 46)

	func setup(p_severity: int = 3, p_compact: bool = false) -> void:
		severity = p_severity
		compact = p_compact
		var d := 38.0 if compact else 46.0
		custom_minimum_size = Vector2(d, d)
		queue_redraw()

	func _draw() -> void:
		var pal := AccessibilitySettings.get_current_palette()
		var col_danger: Color = pal["danger"]
		var col_warn: Color = pal["secondary"]

		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.14, 0.04, 0.08, 0.96), true)

		# Subtle crimson radar sweep rings inside thumbnail
		var c := size * 0.5
		var sc := minf(size.x, size.y) / 46.0
		draw_arc(c, 18.0 * sc, 0.0, TAU, 28, Color(col_danger.r, col_danger.g, col_danger.b, 0.25), 1.0)
		draw_arc(c, 11.0 * sc, 0.0, TAU, 24, Color(col_danger.r, col_danger.g, col_danger.b, 0.35), 1.0)

		# Void Raider skull-dreadnought silhouette
		var ship := PackedVector2Array([
			c + Vector2(0, -15) * sc,
			c + Vector2(12, -5) * sc,
			c + Vector2(15, 6) * sc,
			c + Vector2(6, 4) * sc,
			c + Vector2(4, 13) * sc,
			c + Vector2(0, 10) * sc,
			c + Vector2(-4, 13) * sc,
			c + Vector2(-6, 4) * sc,
			c + Vector2(-15, 6) * sc,
			c + Vector2(-12, -5) * sc,
		])
		draw_colored_polygon(ship, Color(0.24, 0.06, 0.11, 1.0))
		var closed := ship.duplicate()
		closed.append(ship[0])
		draw_polyline(closed, col_danger, 1.6, true)

		# Glowing visor eyes / cannon pods
		draw_circle(c + Vector2(-4, -3) * sc, 2.2 * sc, col_warn)
		draw_circle(c + Vector2(4, -3) * sc, 2.2 * sc, col_warn)
		draw_rect(rect, Color(col_danger.r, col_danger.g, col_danger.b, 0.72), false, 1.3)
