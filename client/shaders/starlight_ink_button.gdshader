shader_type canvas_item;
// Starlight Ink Invert Button / CTA: ~90% calm warm-cream-on-charcoal at rest with a
// crisp 1px border; a solid active-accent fill (paired with dark ink text, set on the
// labels) when hovered, focused or selected; pressed_amount darkens toward 52%.
// WebGL2 / gl_compatibility safe. Sizes are in pixels via panel_size.

uniform vec2 panel_size = vec2(160.0, 48.0);
uniform vec4 normal_bg : source_color = vec4(0.055, 0.051, 0.067, 0.95);
uniform vec4 border_color : source_color = vec4(0.639, 0.620, 0.600, 1.0);
uniform vec4 active_accent : source_color = vec4(0.219, 0.941, 1.0, 1.0);
uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float selected_amount : hint_range(0.0, 1.0) = 0.0;
uniform float pressed_amount : hint_range(0.0, 1.0) = 0.0;
uniform float disabled_amount : hint_range(0.0, 1.0) = 0.0;
uniform float pressed_brightness : hint_range(0.0, 1.0) = 0.52;

void fragment() {
	vec2 size = max(panel_size, vec2(4.0));
	vec2 px = UV * size;

	float invert = clamp(max(hover_amount, selected_amount), 0.0, 1.0) * (1.0 - disabled_amount);
	vec4 fill = mix(normal_bg, active_accent, invert);

	// Crisp 1px border at rest; it merges into the fill once inverted.
	float edge = min(min(px.x, size.x - px.x), min(px.y, size.y - px.y));
	float border = 1.0 - step(1.0, edge);
	vec3 rim = mix(border_color.rgb, active_accent.rgb, invert);
	vec3 col = mix(fill.rgb, rim, border * mix(1.0, 0.35, disabled_amount));

	col *= mix(1.0, pressed_brightness, pressed_amount);
	float a = mix(fill.a, fill.a * 0.6, disabled_amount);
	COLOR = vec4(col, max(a, border)) * COLOR;
}
