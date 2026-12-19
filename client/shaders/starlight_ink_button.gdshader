shader_type canvas_item;
// Starlight Ink Invert Button / CTA Shader: Warm-cream-on-charcoal restraint
// with solid active-accent inverted highlight + dark ink text, and pressed_amount darkening.

uniform vec4 normal_bg : source_color = vec4(0.055, 0.051, 0.067, 0.95);
uniform vec4 active_accent : source_color = vec4(0.219, 0.941, 1.0, 1.0);
uniform float pressed_amount : hint_range(0.0, 1.0) = 0.0;
uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float motion_scale : hint_range(0.0, 1.0) = 1.0;

void fragment() {
    vec2 uv = UV;
    vec4 col = mix(normal_bg, active_accent, hover_amount * 0.3 + pressed_amount * 0.7);
    
    // Darkening when pressed
    if (pressed_amount > 0.0) {
        col.rgb *= mix(1.0, 0.52, pressed_amount);
    }

    // Subtle inner border/corner restraint
    float border = smoothstep(0.0, 0.03, uv.x) * smoothstep(1.0, 0.97, uv.x) *
                   smoothstep(0.0, 0.03, uv.y) * smoothstep(1.0, 0.97, uv.y);
    col.rgb = mix(col.rgb, active_accent.rgb, (1.0 - border) * 0.4);

    COLOR = col;
}
