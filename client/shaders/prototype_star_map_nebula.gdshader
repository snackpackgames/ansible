shader_type canvas_item;
// THROWAWAY PROTOTYPE — Ticket #20 (Map #16)
// Lightweight WebGL2-safe synthwave / neon spaghetti-western pink & violet space nebula
// backdrop for the Fog-of-War Star Map, contrasting sharply with matte charcoal Starlight Ink panels.

uniform vec2 cam_offset = vec2(0.0, 0.0);
uniform float cam_zoom = 0.88;
uniform float motion_scale = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = rot * p * 2.04 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	// Parallax world coordinates anchored loosely to camera pan
	vec2 uv = (UV - 0.5) * vec2(1.78, 1.0) / max(0.55, cam_zoom * 0.72) + cam_offset * 0.065;
	float t = TIME * 0.025 * motion_scale;

	// Warped FBM clouds for sweeping cosmic nebula ridges
	vec2 q = vec2(fbm(uv * 1.45 + vec2(t, -t * 0.6)), fbm(uv * 1.45 + vec2(5.2, 1.3)));
	float n1 = fbm(uv * 1.65 + q * 1.35 + vec2(-t * 0.4, t * 0.3));
	float n2 = fbm(uv * 2.6 - q * 0.9 + vec2(2.4, -3.1));

	// Diagonal neon-western frontier rift band
	float band = exp(-pow((uv.y * 0.85 + uv.x * 0.42 + (q.x - 0.5) * 0.75), 2.0) * 2.6);

	// Palette: deep midnight plum -> royal violet -> neon hot pink -> soft cyan-orchid wisps
	vec3 deep_space = vec3(0.075, 0.032, 0.118);
	vec3 royal_violet = vec3(0.245, 0.075, 0.345);
	vec3 neon_pink = vec3(0.82, 0.18, 0.54);
	vec3 sunset_magenta = vec3(0.95, 0.34, 0.62);
	vec3 starlight_cyan = vec3(0.16, 0.46, 0.64);

	vec3 col = mix(deep_space, royal_violet, smoothstep(0.24, 0.72, n1));
	float pink_mask = smoothstep(0.38, 0.78, n1 * 0.72 + band * 0.52);
	col = mix(col, neon_pink, pink_mask * 0.58);
	float core_wisp = smoothstep(0.56, 0.86, n2 * band + n1 * 0.35);
	col = mix(col, sunset_magenta, core_wisp * 0.42);
	float cyan_veil = smoothstep(0.58, 0.88, n2) * (1.0 - band * 0.55);
	col = mix(col, starlight_cyan, cyan_veil * 0.28);

	// Soft edge vignette so panels stay anchored without crushing nebula vibrance
	float vig = 1.0 - smoothstep(0.45, 1.08, length((UV - 0.5) * vec2(1.35, 1.15)));
	col *= mix(0.76, 1.08, vig);

	COLOR = vec4(col, 1.0);
}
