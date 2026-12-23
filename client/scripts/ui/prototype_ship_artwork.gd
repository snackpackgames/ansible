class_name PrototypeShipArtwork
extends Control
## THROWAWAY PROTOTYPE — Ticket #20 (Map #16)
## Crisp Starlight Ink holographic silhouette artwork for each launch Ship Class
## (Dustrunner, Jackrabbit, Longhorn, Mirage), with Jury-Rigged damage state.

var ship_id: String = "dustrunner_t1" : set = set_ship_id
var jury_rigged: bool = false : set = set_jury_rigged
var full_bleed: bool = false : set = set_full_bleed
var _time: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(74, 46)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_ship_id(val: String) -> void:
	ship_id = val
	queue_redraw()


func set_jury_rigged(val: bool) -> void:
	jury_rigged = val
	queue_redraw()


func set_full_bleed(val: bool) -> void:
	full_bleed = val
	queue_redraw()


func _process(delta: float) -> void:
	if not AccessibilitySettings.reduced_motion:
		_time += delta
		queue_redraw()


func _draw() -> void:
	var pal := AccessibilitySettings.get_current_palette()
	var col_primary: Color = pal["primary"]
	var col_secondary: Color = pal["secondary"]
	var col_danger: Color = pal["danger"]
	var col_text: Color = pal["text_primary"]

	var rect := Rect2(Vector2.ZERO, size)
	var hull_accent := col_danger if jury_rigged else col_primary
	var hull_fill := Color(0.14, 0.13, 0.17, 1.0)
	var hull_shade := Color(0.08, 0.08, 0.11, 1.0)

	# Blueprint backdrop (full-bleed fills edge-to-edge with no border; legacy keeps framed border)
	draw_rect(rect, Color(0.08, 0.06, 0.13, 1.0) if full_bleed else Color(0.05, 0.05, 0.08, 0.94), true)
	# Subtle horizontal blueprint scanlines
	var scan_col := Color(hull_accent.r, hull_accent.g, hull_accent.b, 0.08 if full_bleed else 0.06)
	var sy := 4.0
	while sy < size.y:
		draw_line(Vector2(0 if full_bleed else 2, sy), Vector2(size.x if full_bleed else size.x - 2, sy), scan_col, 1.0)
		sy += 5.0

	if not full_bleed:
		draw_rect(rect, Color(hull_accent.r, hull_accent.g, hull_accent.b, 0.55), false, 1.2)
		var t := 5.0
		draw_line(Vector2(0, t), Vector2(0, 0), hull_accent, 1.6)
		draw_line(Vector2(0, 0), Vector2(t, 0), hull_accent, 1.6)
		draw_line(Vector2(size.x - t, size.y), Vector2(size.x, size.y), hull_accent, 1.6)
		draw_line(Vector2(size.x, size.y - t), Vector2(size.x, size.y), hull_accent, 1.6)
	else:
		# Soft radial glow behind full-bleed ship silhouette
		draw_circle(size * 0.5, minf(size.x, size.y) * 0.46, Color(hull_accent.r, hull_accent.g, hull_accent.b, 0.11))

	var c := size * 0.5
	var sc := minf(size.x / (68.0 if full_bleed else 78.0), size.y / (40.0 if full_bleed else 48.0))
	var thrust_pulse := 1.0 if AccessibilitySettings.reduced_motion else (0.72 + 0.28 * sin(_time * (14.0 if jury_rigged else 6.0)))

	match ship_id:
		"dustrunner_t1":
			_draw_dustrunner(c, sc, hull_fill, hull_shade, hull_accent, col_secondary, col_text, thrust_pulse)
		"jackrabbit_t1":
			_draw_jackrabbit(c, sc, hull_fill, hull_shade, hull_accent, col_secondary, col_text, thrust_pulse)
		"longhorn_t1":
			_draw_longhorn(c, sc, hull_fill, hull_shade, hull_accent, col_secondary, col_text, thrust_pulse)
		"mirage_t2":
			_draw_mirage(c, sc, hull_fill, hull_shade, hull_accent, col_secondary, col_text, thrust_pulse)
		_:
			_draw_dustrunner(c, sc, hull_fill, hull_shade, hull_accent, col_secondary, col_text, thrust_pulse)

	# Jury-rigged damage crack + spark overlay
	if jury_rigged:
		var crack := PackedVector2Array([
			c + Vector2(-4, -8) * sc,
			c + Vector2(2, -1) * sc,
			c + Vector2(-2, 4) * sc,
			c + Vector2(5, 10) * sc,
		])
		draw_polyline(crack, col_danger, 1.8, true)
		var spark_a := 0.85 if AccessibilitySettings.reduced_motion else (0.35 + 0.65 * absf(sin(_time * 9.0)))
		draw_circle(c + Vector2(2, -1) * sc, 2.4 * sc, Color(col_secondary.r, col_secondary.g, col_secondary.b, spark_a))


func _draw_dustrunner(c: Vector2, sc: float, fill: Color, shade: Color, accent: Color, sec: Color, _txt: Color, pulse: float) -> void:
	# Twin aft thruster plumes
	var flame := Color(sec.r, sec.g, sec.b, 0.78 * pulse)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-22, -7) * sc, c + Vector2(-32, -5) * sc, c + Vector2(-22, -3) * sc
	]), flame)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-22, 3) * sc, c + Vector2(-30 if jury_rigged else -32, 5) * sc, c + Vector2(-22, 7) * sc
	]), flame * (0.4 if jury_rigged else 1.0))

	# Outrigger skids
	var top_skid := PackedVector2Array([
		c + Vector2(-18, -14) * sc, c + Vector2(8, -14) * sc,
		c + Vector2(12, -9) * sc, c + Vector2(-16, -9) * sc,
	])
	var bot_skid := PackedVector2Array([
		c + Vector2(-18, 14) * sc, c + Vector2(8, 14) * sc,
		c + Vector2(12, 9) * sc, c + Vector2(-16, 9) * sc,
	])
	_poly_outlined(top_skid, shade, accent, 1.3)
	_poly_outlined(bot_skid, shade, accent, 1.3)

	# Main frontier skiff fuselage
	var body := PackedVector2Array([
		c + Vector2(-22, -9) * sc,
		c + Vector2(12, -10) * sc,
		c + Vector2(26, -4) * sc,
		c + Vector2(26, 4) * sc,
		c + Vector2(12, 10) * sc,
		c + Vector2(-22, 9) * sc,
	])
	_poly_outlined(body, fill, accent, 1.7)

	# Cockpit visor + Heavy Tow Winch bow clamp
	var canopy := PackedVector2Array([
		c + Vector2(4, -5) * sc, c + Vector2(16, -3) * sc,
		c + Vector2(16, 3) * sc, c + Vector2(4, 5) * sc,
	])
	draw_colored_polygon(canopy, Color(sec.r, sec.g, sec.b, 0.85))
	draw_line(c + Vector2(26, -4) * sc, c + Vector2(31, -6) * sc, sec, 1.8)
	draw_line(c + Vector2(26, 4) * sc, c + Vector2(31, 6) * sc, sec, 1.8)


func _draw_jackrabbit(c: Vector2, sc: float, fill: Color, shade: Color, accent: Color, sec: Color, _txt: Color, pulse: float) -> void:
	# Long-Jump spool rings & needle thruster
	if not jury_rigged:
		draw_arc(c + Vector2(-24, 0) * sc, 7.0 * sc, -1.1, 1.1, 14, Color(sec.r, sec.g, sec.b, 0.72 * pulse), 1.5)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-21, -3) * sc, c + Vector2(-34, 0) * sc, c + Vector2(-21, 3) * sc
	]), Color(accent.r, accent.g, accent.b, 0.85 * pulse))

	# Swept delta recon wings
	var wings := PackedVector2Array([
		c + Vector2(-18, -17) * sc,
		c + Vector2(4, -6) * sc,
		c + Vector2(-10, -4) * sc,
		c + Vector2(-22, -14) * sc,
	])
	var wings_b := PackedVector2Array([
		c + Vector2(-18, 17) * sc,
		c + Vector2(4, 6) * sc,
		c + Vector2(-10, 4) * sc,
		c + Vector2(-22, 14) * sc,
	])
	_poly_outlined(wings, shade, accent, 1.4)
	_poly_outlined(wings_b, shade, accent, 1.4)

	# Sleek needle fuselage
	var hull := PackedVector2Array([
		c + Vector2(-22, -5) * sc,
		c + Vector2(8, -6) * sc,
		c + Vector2(31, 0) * sc,
		c + Vector2(8, 6) * sc,
		c + Vector2(-22, 5) * sc,
	])
	_poly_outlined(hull, fill, accent, 1.7)

	# Recon visor & antenna stripe
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(6, -3) * sc, c + Vector2(20, 0) * sc, c + Vector2(6, 3) * sc
	]), Color(accent.r, accent.g, accent.b, 0.90))
	draw_line(c + Vector2(-12, 0) * sc, c + Vector2(2, 0) * sc, sec, 1.5)


func _draw_longhorn(c: Vector2, sc: float, fill: Color, shade: Color, accent: Color, sec: Color, _txt: Color, pulse: float) -> void:
	# Heavy quad industrial thrusters
	var flame := Color(sec.r, sec.g, sec.b, 0.80 * pulse)
	for y_off in [-9.0, -3.5, 3.5, 9.0]:
		draw_rect(Rect2(c + Vector2(-30, y_off - 1.5) * sc, Vector2(7, 3) * sc), flame, true)

	# Broad armored cargo barge
	var hull := PackedVector2Array([
		c + Vector2(-23, -13) * sc,
		c + Vector2(14, -13) * sc,
		c + Vector2(20, -8) * sc,
		c + Vector2(20, 8) * sc,
		c + Vector2(14, 13) * sc,
		c + Vector2(-23, 13) * sc,
	])
	_poly_outlined(hull, fill, accent, 1.8)

	# Twin "Longhorn" forward drill/salvage prongs
	var horn_t := PackedVector2Array([
		c + Vector2(14, -12) * sc, c + Vector2(29, -15) * sc,
		c + Vector2(32, -10) * sc, c + Vector2(18, -7) * sc,
	])
	var horn_b := PackedVector2Array([
		c + Vector2(14, 12) * sc, c + Vector2(29, 15) * sc,
		c + Vector2(32, 10) * sc, c + Vector2(18, 7) * sc,
	])
	_poly_outlined(horn_t, shade, sec, 1.5)
	_poly_outlined(horn_b, shade, sec, 1.5)

	# Cargo bulkhead ribs + bridge slit
	for x_off in [-14.0, -5.0, 4.0]:
		draw_line(c + Vector2(x_off, -10) * sc, c + Vector2(x_off, 10) * sc, Color(sec.r, sec.g, sec.b, 0.45), 1.4)
	draw_rect(Rect2(c + Vector2(10, -4) * sc, Vector2(6, 8) * sc), Color(accent.r, accent.g, accent.b, 0.85), true)


func _draw_mirage(c: Vector2, sc: float, fill: Color, shade: Color, accent: Color, sec: Color, _txt: Color, pulse: float) -> void:
	# Luminous starlight slipstream ring behind hull
	if not jury_rigged:
		draw_arc(c + Vector2(-6, 0) * sc, 15.0 * sc, 0, TAU, 28, Color(accent.r, accent.g, accent.b, 0.35 + 0.25 * pulse), 1.8)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-20, -4) * sc, c + Vector2(-33, 0) * sc, c + Vector2(-20, 4) * sc
	]), Color(accent.r, accent.g, accent.b, 0.88 * pulse))

	# Split-prow anomaly cruiser catamaran arcs
	var upper := PackedVector2Array([
		c + Vector2(-22, -5) * sc,
		c + Vector2(-8, -16) * sc,
		c + Vector2(16, -13) * sc,
		c + Vector2(30, -5) * sc,
		c + Vector2(10, -5) * sc,
		c + Vector2(-8, -8) * sc,
	])
	var lower := PackedVector2Array([
		c + Vector2(-22, 5) * sc,
		c + Vector2(-8, 16) * sc,
		c + Vector2(16, 13) * sc,
		c + Vector2(30, 5) * sc,
		c + Vector2(10, 5) * sc,
		c + Vector2(-8, 8) * sc,
	])
	_poly_outlined(upper, fill, accent, 1.6)
	_poly_outlined(lower, fill, accent, 1.6)

	# Central grav-drive core crystal
	var core := PackedVector2Array([
		c + Vector2(-12, 0) * sc, c + Vector2(2, -5) * sc,
		c + Vector2(16, 0) * sc, c + Vector2(2, 5) * sc,
	])
	_poly_outlined(core, shade, sec, 1.6)
	draw_circle(c + Vector2(2, 0) * sc, 3.0 * sc, Color(sec.r, sec.g, sec.b, 0.90))


func _poly_outlined(pts: PackedVector2Array, fill: Color, outline: Color, width: float) -> void:
	draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, outline, width, true)
