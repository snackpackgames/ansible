shader_type canvas_item;

// THROWAWAY PROTOTYPE SHADER — Ticket #31 Pass 2 (Variant B: Frontier Ink & Matte Notched Slab)
// WebGL2 / GL Compatibility safe: calm matte obsidian-espresso slab with subtle notched
// western corners, faint hand-inked edge grain, and a crisp hairline accent bar on one edge.

uniform vec2 panel_size = vec2(320.0, 160.0);
uniform vec4 slab_color : source_color = vec4(0.085, 0.072, 0.088, 0.91);
uniform vec4 trim_color : source_color = vec4(0.32, 0.28, 0.26, 0.65);
uniform vec4 active_bar_color : source_color = vec4(0.22, 0.94, 1.0, 0.0); // Alpha 0 when resting!
uniform float notch_px : hint_range(0.0, 14.0) = 7.0;
uniform float organic_jitter : hint_range(0.0, 2.5) = 1.1;

float hash21(vec2 p) {
	p = fract(p * vec2(234.12, 567.89));
	p += dot(p, p + 34.12);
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

float sdf_notched_slab(vec2 p, vec2 half_ext, float n) {
	vec2 q = abs(p) - half_ext;
	float box_d = max(q.x, q.y);
	float diag_d = (q.x + q.y + n) * 0.70710678;
	return max(box_d, diag_d);
}

void fragment() {
	vec2 size = max(panel_size, vec2(16.0));
	vec2 px = UV * size;
	vec2 centered = px - size * 0.5;
	vec2 half_ext = size * 0.5 - vec2(2.5);
	float n = min(notch_px, min(half_ext.x, half_ext.y) * 0.35);

	float jitter = (vnoise(px * 0.08) - 0.5) * organic_jitter * 2.0;
	float d = sdf_notched_slab(centered, half_ext, n) + jitter;
	float mask = 1.0 - smoothstep(-0.8, 0.8, d);

	// Calm matte charcoal with ultra-faint canvas weave
	float grain = (hash21(floor(px)) - 0.5) * 0.016;
	vec3 col = mix(slab_color.rgb * 1.08, slab_color.rgb * 0.90, UV.y) + vec3(grain);

	// Quiet muted brass/ash hairline trim (matte)
	float hairline = (1.0 - smoothstep(0.0, 1.4, abs(d + 1.0))) * mask;
	col = mix(col, trim_color.rgb, hairline * trim_color.a);

	// Optional left-edge neon accent bar (only lit when panel/card is actively selected!)
	if (active_bar_color.a > 0.01) {
		float left_bar = (1.0 - smoothstep(2.5, 4.0, px.x)) * mask;
		float wash = exp(-px.x * 0.04) * 0.16 * mask;
		col += active_bar_color.rgb * wash * active_bar_color.a;
		col = mix(col, active_bar_color.rgb, left_bar * active_bar_color.a);
	}

	float shadow = exp(-max(d, 0.0) * 0.50) * 0.32;
	vec3 final_rgb = mix(vec3(0.02, 0.015, 0.025), col, mask);
	float final_a = clamp(mask * slab_color.a + (1.0 - mask) * shadow, 0.0, 1.0);

	COLOR = vec4(final_rgb, final_a) * COLOR;
}
