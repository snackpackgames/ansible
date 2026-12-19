shader_type canvas_item;
// Starlight Ink Panel Shader: Matte charcoal ink slabs with a straight top edge
// and analytical SDF torn-paper left/right/bottom edges, subtle paper grain,
// mobile mediump-safe TIME wrapping, motion_scale uniform, and Opaque High-Contrast Panels mode.

uniform vec4 base_color : source_color = vec4(0.055, 0.051, 0.067, 0.89);
uniform vec4 opaque_color : source_color = vec4(0.055, 0.051, 0.067, 0.97);
uniform vec4 accent_color : source_color = vec4(0.219, 0.941, 1.0, 1.0);
uniform bool opaque_mode = false;
uniform float motion_scale : hint_range(0.0, 1.0) = 1.0;
uniform float torn_depth : hint_range(0.0, 0.1) = 0.02;

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

void fragment() {
    vec2 uv = UV;
    float t = mod(TIME, 1000.0) * 0.2 * motion_scale;

    // Straight top edge (1px hairline rule), analytical SDF torn edges on left, right, bottom
    float top_dist = uv.y;
    float bottom_dist = 1.0 - uv.y;
    float left_dist = uv.x;
    float right_dist = 1.0 - uv.x;

    // Static organic noise for torn edges (not animated: a tear must not jitter)
    float noise_l = (hash(vec2(floor(uv.y * 40.0), 1.0)) - 0.5) * torn_depth;
    float noise_r = (hash(vec2(floor(uv.y * 40.0), 11.0)) - 0.5) * torn_depth;
    float noise_b = (hash(vec2(floor(uv.x * 40.0), 21.0)) - 0.5) * torn_depth;

    float effective_left = left_dist + noise_l;
    float effective_right = right_dist + noise_r;
    float effective_bottom = bottom_dist + noise_b;

    // Discard outside torn bounds (except top edge which is straight)
    if (effective_left < 0.0 || effective_right < 0.0 || effective_bottom < 0.0) {
        discard;
    }

    vec4 col = opaque_mode ? opaque_color : base_color;

    // Subtle paper grain (disabled in opaque high contrast mode)
    if (!opaque_mode) {
        float grain = (hash(uv * 500.0 + vec2(t)) - 0.5) * 0.04;
        col.rgb += vec3(grain);
    } else {
        // Crisp 1px flat border in opaque mode
        if (uv.x < 0.01 || uv.x > 0.99 || uv.y < 0.01 || uv.y > 0.99 || uv.y < 0.02) {
            col.rgb = mix(col.rgb, accent_color.rgb, 0.5);
        }
    }

    // Top hairline rule
    if (uv.y < 0.015) {
        col.rgb = mix(col.rgb, accent_color.rgb, 0.7);
    }

    COLOR = col;
}
