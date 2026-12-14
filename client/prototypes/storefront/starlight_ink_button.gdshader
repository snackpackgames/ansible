shader_type canvas_item;

// THROWAWAY PROTOTYPE SHADER — #115 storefront, copied from #31 (prototype_ui_button_glow.gdshader @ 56b3025).
// Only mode 2 (C2 solid invert) is used here; motion_scale freezes TIME under Reduced Motion.
// WebGL2 / GL Compatibility safe: calm/invisible when idle; ONLY lights up with crisp
// neon western highlight (left glow bar, subtle holo scanline wash, or solid inverted slab)
// when selected, hovered, or pressed!

uniform vec2 panel_size = vec2(240.0, 34.0);
uniform vec4 idle_fill : source_color = vec4(0.11, 0.10, 0.12, 0.0); // Transparent by default for clean command list!
uniform vec4 neon_accent : source_color = vec4(1.0, 0.72, 0.24, 1.0);
uniform float highlight_mode : hint_range(0.0, 2.0) = 0.0; // 0=Neon Left Bar + Soft Wash, 1=Holo Scanline Wash + Hairline, 2=Solid Inverted Slab
uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float pressed_amount : hint_range(0.0, 1.0) = 0.0;
uniform float selected_amount : hint_range(0.0, 1.0) = 0.0;
uniform float disabled_amount : hint_range(0.0, 1.0) = 0.0;
uniform float motion_scale : hint_range(0.0, 1.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 19.19);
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

void fragment() {
	vec2 size = max(panel_size, vec2(16.0));
	vec2 px = UV * size;
	float edge_n = (vnoise(px * 0.09) - 0.5) * 2.2;
	float inside = smoothstep(0.0, 2.2, px.x + edge_n)
		* smoothstep(0.0, 2.2, size.x - px.x - edge_n)
		* smoothstep(0.0, 1.8, px.y + edge_n * 0.6)
		* smoothstep(0.0, 1.8, size.y - px.y - edge_n * 0.6);

	float active = clamp(max(selected_amount, hover_amount * 0.65), 0.0, 1.0) * (1.0 - disabled_amount);
	float pulse = 0.90 + 0.10 * sin(mod(TIME, 6.2831853) * 3.8 * motion_scale);

	vec3 col = idle_fill.rgb;
	float alpha = idle_fill.a * inside;

	if (active > 0.01) {
		if (highlight_mode < 0.5) {
			// Mode A: Crisp neon left cursor bar + warm brushed dark wash fading right
			float bar = 1.0 - smoothstep(2.5, 4.0, px.x);
			float wash = (1.0 - UV.x * 0.68) * (0.20 + 0.10 * selected_amount);
			float top_bot = max(1.0 - smoothstep(0.0, 1.2, px.y), 1.0 - smoothstep(0.0, 1.2, size.y - px.y)) * 0.30 * (1.0 - UV.x * 0.5);
			col = mix(neon_accent.rgb * 0.42 + vec3(0.08, 0.06, 0.08), neon_accent.rgb * 1.15, clamp(bar + top_bot, 0.0, 1.0));
			alpha = max(alpha, clamp((wash + bar * 0.95 + top_bot) * active * pulse, 0.0, 0.96) * inside);
		} else if (highlight_mode < 1.5) {
			// Mode B: Subtle holographic scanline wash + crisp glowing neon edge on active row only
			float scan = sin(px.y * 2.1 + mod(TIME, 6.2831853) * 4.0 * motion_scale) * 0.5 + 0.5;
			float sweep_x = fract(mod(TIME, 100.0) * 0.45 * motion_scale) * 1.6 - 0.3;
			float sweep = exp(-pow((UV.x - sweep_x) * 5.5, 2.0)) * 0.18;
			float bar = 1.0 - smoothstep(2.5, 3.8, px.x);
			float hairline = max(1.0 - smoothstep(0.0, 1.2, px.y), 1.0 - smoothstep(0.0, 1.2, size.y - px.y)) * 0.42;
			col = mix(vec3(0.06, 0.07, 0.11) + neon_accent.rgb * (0.16 + scan * 0.06 + sweep), neon_accent.rgb * 1.15, clamp(bar + hairline, 0.0, 1.0));
			alpha = max(alpha, clamp((0.30 + bar * 0.95 + hairline * 0.6) * active, 0.0, 0.95) * inside);
		} else {
			// Mode C: Bold RDR2-inspired inverted solid organic brush bar (high-contrast neon fill!)
			float bar_alpha = mix(0.24, 0.94, selected_amount) * active;
			col = mix(neon_accent.rgb * 0.55, neon_accent.rgb, selected_amount);
			col = mix(col, vec3(1.0, 0.97, 0.90), pressed_amount * 0.35);
			alpha = max(alpha, bar_alpha * inside);
		}
	}

	if (pressed_amount > 0.01 && disabled_amount < 0.5) {
		// Smooth tactile press-in darkening for both mouse clicks and keyboard/gamepad confirm!
		col *= mix(1.0, 0.52, clamp(pressed_amount, 0.0, 1.0));
	}

	COLOR = vec4(col, alpha) * COLOR;
}
