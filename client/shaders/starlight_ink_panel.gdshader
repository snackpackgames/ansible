shader_type canvas_item;
// Starlight Ink Panel (C2 · Straight Top): matte charcoal ink slab with a perfectly
// straight top edge carrying a 1px hairline, and organic torn left/right/bottom edges.
// WebGL2 / gl_compatibility safe: analytical noise only, no hint_screen_texture.
// Edges are computed in pixels (panel_size), so the hairline, border and tear depth
// stay the same on any panel shape. The tear is static; only the grain moves, and it
// freezes when motion_scale is 0 (Reduced Motion).
// Opaque High-Contrast mode: 0.97 alpha, crisp 1px flat border, no tear, no grain.

uniform vec2 panel_size = vec2(320.0, 160.0);
uniform vec4 base_color : source_color = vec4(0.055, 0.051, 0.067, 0.89);
uniform vec4 opaque_color : source_color = vec4(0.055, 0.051, 0.067, 0.97);
uniform vec4 accent_color : source_color = vec4(0.219, 0.941, 1.0, 1.0);
uniform bool opaque_mode = false;
uniform float motion_scale : hint_range(0.0, 1.0) = 1.0;
uniform float torn_depth : hint_range(1.0, 10.0) = 5.5;
uniform float hairline_strength : hint_range(0.0, 1.0) = 0.7;
uniform float grain_strength : hint_range(0.0, 0.1) = 0.018;

float hash21(vec2 p) {
	p = fract(p * vec2(173.17, 391.47));
	p += dot(p, p + 29.71);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

// Multi-octave torn-paper displacement along one edge (in pixels).
float tear_noise(float along, vec2 seed_off) {
	vec2 p = vec2(along, 0.0);
	float n1 = (vnoise(p * 0.048 + seed_off) - 0.5) * 1.0;
	float n2 = (vnoise(p * 0.145 + seed_off * 2.3) - 0.5) * 0.45;
	float n3 = (vnoise(p * 0.34 + seed_off * 4.1) - 0.5) * 0.18;
	return (n1 + n2 + n3) * torn_depth;
}

void fragment() {
	vec2 size = max(panel_size, vec2(16.0));
	vec2 px = UV * size;

	if (opaque_mode) {
		vec3 col = opaque_color.rgb;
		float edge = min(min(px.x, size.x - px.x), min(px.y, size.y - px.y));
		float border = 1.0 - step(1.0, edge);
		col = mix(col, accent_color.rgb, border);
		COLOR = vec4(col, opaque_color.a) * COLOR;
	} else {
		float t = mod(TIME, 1000.0) * motion_scale;

		float n_bot = tear_noise(px.x, vec2(19.7, 2.9));
		float n_left = tear_noise(px.y, vec2(41.2, 13.8));
		float n_right = tear_noise(px.y, vec2(73.5, 29.1));
		float pad = torn_depth * 0.65 + 2.0;

		float top_mask = smoothstep(0.0, 1.1, px.y);
		float bot_mask = smoothstep(pad - 1.2, pad + 1.2, (size.y - px.y) + n_bot);
		float left_mask = smoothstep(pad - 1.2, pad + 1.2, px.x + n_left);
		float right_mask = smoothstep(pad - 1.2, pad + 1.2, (size.x - px.x) + n_right);
		float mask = top_mask * bot_mask * left_mask * right_mask;

		// Matte ink with a faint top-to-bottom falloff and subtle paper grain.
		float grain = (hash21(floor(px * 0.8) + floor(t * 6.0)) - 0.5) * grain_strength;
		vec3 col = mix(base_color.rgb * 1.08, base_color.rgb * 0.90, UV.y) + vec3(grain);

		// Crisp 1px hairline along the straight top edge.
		float top_line = (1.0 - smoothstep(0.0, 1.4, abs(px.y - 1.0))) * left_mask * right_mask;
		col = mix(col, accent_color.rgb, top_line * hairline_strength);

		// Soft grounding shadow hugging the torn contour.
		float shadow_bot = smoothstep(0.0, pad + 3.0, (size.y - px.y) + n_bot);
		float shadow_left = smoothstep(0.0, pad + 3.0, px.x + n_left);
		float shadow_right = smoothstep(0.0, pad + 3.0, (size.x - px.x) + n_right);
		float shadow_mask = top_mask * shadow_bot * shadow_left * shadow_right;

		float final_a = clamp(mask * base_color.a + (1.0 - mask) * shadow_mask * 0.26, 0.0, 1.0);
		vec3 final_rgb = mix(vec3(0.015, 0.015, 0.022), col, mask);
		COLOR = vec4(final_rgb, final_a) * COLOR;
	}
}
