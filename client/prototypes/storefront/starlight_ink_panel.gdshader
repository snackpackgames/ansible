shader_type canvas_item;

// THROWAWAY PROTOTYPE SHADER — #115 storefront, copied verbatim from #31 C2 Starlight Ink Scrim
// (prototype/neon-western-ui-kit @ 56b3025, prototype_ui_holo_glass.gdshader) + Opaque High-Contrast mode.
// WebGL2 / GL Compatibility safe: matte dark charcoal ink scrim with organic
// torn-paper edges. When `straight_top > 0.5`, the top edge is perfectly straight
// (with an optional subtle 1px top hairline) while left, right, and bottom keep
// the random organic torn-edge silhouette.

uniform vec2 panel_size = vec2(320.0, 160.0);
uniform vec4 scrim_color : source_color = vec4(0.055, 0.050, 0.065, 0.88);
uniform vec4 divider_color : source_color = vec4(0.78, 0.84, 0.88, 0.28);
uniform float straight_top : hint_range(0.0, 1.0) = 0.0; // 0=All torn, 1=Perfectly straight top + torn left/right/bottom
uniform float show_top_rule : hint_range(0.0, 1.0) = 1.0;
uniform float tear_strength : hint_range(1.0, 10.0) = 5.5;
uniform float high_contrast : hint_range(0.0, 1.0) = 0.0; // Opaque High-Contrast Panels: 0.97 alpha, crisp 1px flat border, no grain
uniform vec4 border_color : source_color = vec4(0.95, 0.92, 0.86, 1.0);
uniform float feather_left : hint_range(0.0, 1.0) = 0.0; // Subtle fade on left of right-anchored turn queue (only when straight_top == 0)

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

// Multi-octave organic torn-paper displacement along an edge
float tear_noise(vec2 px, vec2 seed_off) {
	float n1 = (vnoise(px * 0.048 + seed_off) - 0.5) * 1.0;
	float n2 = (vnoise(px * 0.145 + seed_off * 2.3) - 0.5) * 0.45;
	float n3 = (vnoise(px * 0.34 + seed_off * 4.1) - 0.5) * 0.18;
	return (n1 + n2 + n3) * tear_strength;
}

void fragment() {
	vec2 size = max(panel_size, vec2(16.0));
	vec2 px = UV * size;

	// Independent torn noise per edge so corners look naturally hand-torn, not mirrored
	float n_top = tear_noise(vec2(px.x, 0.0), vec2(3.1, 7.4));
	float n_bot = tear_noise(vec2(px.x, 12.0), vec2(19.7, 2.9));
	float n_left = tear_noise(vec2(0.0, px.y), vec2(41.2, 13.8));
	float n_right = tear_noise(vec2(24.0, px.y), vec2(73.5, 29.1));

	float pad = tear_strength * 0.65 + 2.0;

	// Top edge: either perfectly straight OR organic torn
	float top_mask = 0.0;
	if (straight_top > 0.5) {
		top_mask = smoothstep(0.0, 1.1, px.y);
	} else {
		top_mask = smoothstep(pad - 1.2, pad + 1.2, px.y + n_top);
	}

	// Bottom, left, right edges ALWAYS have organic torn-edge silhouette
	float bot_mask = smoothstep(pad - 1.2, pad + 1.2, (size.y - px.y) + n_bot);
	float left_mask = smoothstep(pad - 1.2, pad + 1.2, px.x + n_left);
	float right_mask = smoothstep(pad - 1.2, pad + 1.2, (size.x - px.x) + n_right);

	// Optional soft left feather only when explicitly requested on torn-all variant
	if (feather_left > 0.5 && straight_top < 0.5) {
		left_mask = smoothstep(0.0, 0.28, UV.x);
	}

	float mask = top_mask * bot_mask * left_mask * right_mask;

	// Subtle matte dark charcoal paper/ink grain
	float grain = (hash21(floor(px * 0.8)) - 0.5) * 0.018;
	vec3 col = mix(scrim_color.rgb * 1.08, scrim_color.rgb * 0.90, UV.y) + vec3(grain);

	// Crisp 1px matte hairline along the straight top edge (grounds the top edge cleanly!)
	if (straight_top > 0.5 && show_top_rule > 0.5) {
		float top_line = (1.0 - smoothstep(0.0, 1.4, abs(px.y - 1.0))) * left_mask * right_mask;
		col = mix(col, divider_color.rgb, top_line * divider_color.a);
	}

	// Subtle dark grounding shadow hugging the torn outer contour
	float shadow_bot = smoothstep(0.0, pad + 3.0, (size.y - px.y) + n_bot);
	float shadow_left = smoothstep(0.0, pad + 3.0, px.x + n_left);
	float shadow_right = smoothstep(0.0, pad + 3.0, (size.x - px.x) + n_right);
	float shadow_mask = top_mask * shadow_bot * shadow_left * shadow_right;

	float final_a = clamp(mask * scrim_color.a + (1.0 - mask) * shadow_mask * 0.26, 0.0, 1.0);
	vec3 final_rgb = mix(vec3(0.015, 0.015, 0.022), col, mask);

	if (high_contrast > 0.5) {
		float inside = step(1.0, px.x) * step(1.0, px.y) * step(1.0, size.x - px.x) * step(1.0, size.y - px.y);
		float border = 1.0 - step(1.0, px.x) * step(1.0, px.y) * step(1.0, size.x - px.x) * step(1.0, size.y - px.y);
		vec3 hc = mix(vec3(0.039, 0.039, 0.051), border_color.rgb, border);
		final_rgb = hc;
		final_a = 0.97;
	}
	COLOR = vec4(final_rgb, final_a) * COLOR;
}
