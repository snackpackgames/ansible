shader_type spatial;
// Animated CRT face screen (Signal Mystic's head), driven by CrtFace (scripts/visual/crt_face.gd).
//
// Draws the same look the build script bakes into T_SignalMystic_Screen, live, from a face
// mask (R = eyes and brows, G = mouth; one texel per screen pixel): teal glass with a
// vignette, the glowing face with a soft halo, scanlines that scroll, and a rolling
// brighter band. Everything snaps to the screen's pixel grid.
//
// Changing face: `morph` runs 0 -> 1. Each feature of the old face squashes flat and wide
// and vanishes, then the new face's feature pops in, stretching tall past full size and
// wobbling as it settles. The mouth follows the eyes a beat later. At rest morph = 1 and
// only the `to_` face shows.

uniform sampler2D from_mask : filter_nearest, repeat_disable;
uniform sampler2D to_mask : filter_nearest, repeat_disable;
// Squash pivots, in UV: (eye x offset from the centre, eye v, mouth u, mouth v).
// Both eyes scale about their own centres (faces are left-right symmetric).
uniform vec4 from_pivots = vec4(0.195, 0.3, 0.5, 0.6);
uniform vec4 to_pivots = vec4(0.195, 0.3, 0.5, 0.6);
uniform float morph : hint_range(0.0, 1.0) = 1.0;
uniform float pop : hint_range(0.0, 2.0) = 1.0;      // overshoot / wobble amount
uniform float mouth_delay : hint_range(0.0, 0.5) = 0.15;

uniform vec3 glass_color = vec3(0.059, 0.204, 0.212); // sRGB, like the build palette
uniform vec3 glow_color = vec3(0.310, 0.878, 0.839);
uniform float emission_energy = 3.0;
uniform float screen_pixels = 64.0;
uniform float scan_speed = 8.0;     // scanline scroll, screen rows per second
uniform float roll_speed = 0.35;    // rolling band, screen heights per second
uniform float roll_strength = 0.25;

const float OUT_END = 0.35;  // share of a feature's transition spent squashing out

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// Height scale of a feature at transition progress f (0..1); `incoming` picks the mask.
float feature_scale(float f, out bool incoming) {
	incoming = f >= OUT_END;
	if (!incoming) {
		float k = f / OUT_END;
		return 1.0 - k * k;
	}
	float k = (f - OUT_END) / (1.0 - OUT_END);
	float elastic = 1.0 - exp(-5.0 * k) * cos(12.0 * k) * (1.0 - k);  // overshoots ~1.25
	float smooth_in = 1.0 - (1.0 - k) * (1.0 - k);
	return mix(smooth_in, elastic, pop);
}

// Squash and stretch: wide when flat, thin when tall.
vec2 squash(float sy) {
	return vec2(1.0 / sqrt(max(sy, 0.3)), sy);
}

float eyes_at(sampler2D m, vec4 piv, vec2 p, vec2 s) {
	if (s.y < 0.03) return 0.0;
	float side = p.x < 0.5 ? -1.0 : 1.0;
	float off = piv.x + (abs(p.x - 0.5) - piv.x) / s.x;
	if (off < 0.0) return 0.0;
	vec2 src = vec2(0.5 + side * off, piv.y + (p.y - piv.y) / s.y);
	if (any(lessThan(src, vec2(0.0))) || any(greaterThan(src, vec2(1.0)))) return 0.0;
	return step(0.5, texture(m, src).r);
}

float mouth_at(sampler2D m, vec4 piv, vec2 p, vec2 s) {
	if (s.y < 0.03) return 0.0;
	vec2 src = piv.zw + (p - piv.zw) / s;
	if (any(lessThan(src, vec2(0.0))) || any(greaterThan(src, vec2(1.0)))) return 0.0;
	return step(0.5, texture(m, src).g);
}

void fragment() {
	float n = screen_pixels;
	vec2 cell = floor(UV * n);
	vec2 p = (cell + 0.5) / n;

	// each feature's progress through its own transition
	float span = 1.0 - mouth_delay;
	bool eyes_new;
	bool mouth_new;
	vec2 se = squash(feature_scale(clamp(morph / span, 0.0, 1.0), eyes_new));
	vec2 sm = squash(feature_scale(clamp((morph - mouth_delay) / span, 0.0, 1.0), mouth_new));
	vec4 pe = eyes_new ? to_pivots : from_pivots;
	vec4 pm = mouth_new ? to_pivots : from_pivots;

	// face at this pixel, and a soft halo from its neighbours (same weights as the bake)
	float face = 0.0;
	float halo = 0.0;
	for (int dy = -2; dy <= 2; dy++) {
		for (int dx = -2; dx <= 2; dx++) {
			vec2 q = p + vec2(float(dx), float(dy)) / n;
			float e = eyes_new ? eyes_at(to_mask, pe, q, se) : eyes_at(from_mask, pe, q, se);
			float m = mouth_new ? mouth_at(to_mask, pm, q, sm) : mouth_at(from_mask, pm, q, sm);
			float hit = max(e, m);
			float w = 1.0 - 0.3 * float(max(abs(dx), abs(dy)));
			halo = max(halo, hit * w);
			if (dx == 0 && dy == 0) face = hit;
		}
	}

	vec2 c = p - 0.5;
	float vign = 1.0 - dot(c, c);
	vec3 col = glass_color * vign * 1.3;
	col = mix(col, glow_color * 0.55, halo * 0.6);
	col = mix(col, glow_color, face);

	float t = mod(TIME, 1000.0);
	float row = cell.y + floor(t * scan_speed);
	col *= mod(row, 2.0) < 1.0 ? 0.82 : 1.0;
	float band = fract(t * roll_speed);
	col *= 1.0 + roll_strength * (1.0 - smoothstep(0.0, 0.12, abs(p.y - band)));

	vec3 lin = to_linear(clamp(col, 0.0, 1.0));
	ALBEDO = lin;
	ROUGHNESS = 0.85;
	EMISSION = lin * emission_energy;
}
