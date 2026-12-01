shader_type canvas_item;

// THROWAWAY PROTOTYPE SHADER — Ticket #31 Pass 2 (Variant A: RDR2 Matte Deckled Slab)
// WebGL2 / GL Compatibility safe: calm matte charcoal/ink slab with subtle organic
// hand-torn / brush-deckled edges and faint warm paper grain. Zero resting neon borders.

uniform vec2 panel_size = vec2(320.0, 160.0);
uniform vec4 slab_color : source_color = vec4(0.075, 0.068, 0.082, 0.90);
uniform vec4 edge_tint : source_color = vec4(0.20, 0.18, 0.16, 0.55);
uniform vec4 rule_color : source_color = vec4(0.76, 0.64, 0.44, 0.40);
uniform float roughness_px : hint_range(0.0, 4.5) = 2.2;
uniform float corner_radius : hint_range(2.0, 14.0) = 5.0;
uniform float top_rule_y : hint_range(0.0, 48.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float sdf_rounded_box(vec2 p, vec2 half_ext, float r) {
	vec2 q = abs(p) - half_ext + vec2(r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 size = max(panel_size, vec2(16.0));
	vec2 px = UV * size;
	vec2 centered = px - size * 0.5;
	vec2 half_ext = size * 0.5 - vec2(roughness_px + 1.5);

	// Multi-frequency organic deckled/brush-stroke edge perturbation (RDR2 matte slab feel)
	float n1 = value_noise(px * 0.045) - 0.5;
	float n2 = value_noise(px * 0.16 + vec2(17.3, 9.1)) - 0.5;
	float edge_jitter = (n1 * 0.68 + n2 * 0.32) * roughness_px * 2.0;

	float d = sdf_rounded_box(centered, half_ext, corner_radius) + edge_jitter;
	float mask = 1.0 - smoothstep(-0.9, 0.9, d);

	// Subtle matte tactile paper/charcoal grain + gentle top-to-bottom tone lift
	float grain = (hash21(floor(px * 0.75)) - 0.5) * 0.022;
	vec3 col = mix(slab_color.rgb * 1.12, slab_color.rgb * 0.88, UV.y) + vec3(grain);

	// Faint worn parchment/ink edge lip (matte, never glowing!)
	float edge_lip = (1.0 - smoothstep(0.0, 2.4, abs(d + 1.0))) * mask;
	col = mix(col, edge_tint.rgb, edge_lip * edge_tint.a);

	// Optional quiet brass/ivory divider line under a header
	if (top_rule_y > 1.0) {
		float rule = (1.0 - smoothstep(0.0, 1.1, abs(px.y - top_rule_y))) * step(14.0, px.x) * step(px.x, size.x - 14.0);
		col = mix(col, rule_color.rgb, rule * rule_color.a);
	}

	// Soft dark grounding drop-shadow right outside the deckled edge
	float shadow = exp(-max(d, 0.0) * 0.45) * 0.38;
	vec3 final_rgb = mix(vec3(0.02, 0.015, 0.025), col, mask);
	float final_a = clamp(mask * slab_color.a + (1.0 - mask) * shadow, 0.0, 1.0);

	COLOR = vec4(final_rgb, final_a) * COLOR;
}
