shader_type spatial;
render_mode cull_back;

// Palette-region recolouring for textured characters (Compatibility / WebGL2 safe).
//
// region_map holds a region ID per texel (red channel = ID / 255, nearest-sampled so IDs
// stay exact). Each region takes its hue from palette[id]; the painted texel keeps its
// shading as brightness relative to the region's reference colour, plus its own colour
// detail (grime tint) as an offset from the reference. A palette equal to the reference
// reproduces the painted texture exactly. Region 0 is fixed (never recoloured).
// region_override >= 0 skips the map and recolours the whole surface as one region (the
// CRT screen). Colours arrive linear, set by CharacterPalette.
//
// Keep MAX_REGIONS in sync with CharacterPalette.MAX_REGIONS.
const int MAX_REGIONS = 16;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, hint_default_white;
uniform int smooth_region = -1;  // region shown with smooth filtering
uniform sampler2D emission_tex : source_color, filter_nearest_mipmap, hint_default_black;
uniform sampler2D region_map : filter_nearest, hint_default_black;
uniform int region_override = -1;
// Optional: thin lines too fine for the atlas, drawn from the distance to them so they stay
// smooth at any zoom. R = distance to a trimmed edge, G = to a dark line (seam, pocket slit).
// trim_widths = where the outer band, inner band and dark line end; 0 = no trim.
uniform sampler2D trim_map : filter_linear, hint_default_white;
uniform vec3 trim_widths = vec3(0.0);
uniform int trim_outer = 0;
uniform int trim_inner = 0;
uniform vec4 trim_outer_paint : source_color = vec4(1.0);  // reference colours, as if painted
uniform vec4 trim_inner_paint : source_color = vec4(1.0);
uniform vec4 palette[16];
uniform vec4 reference[16];

uniform vec4 emission_tint : source_color = vec4(1.0);
uniform float emission_energy = 1.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.85;

// battle feedback, as in drifter_recolor.gdshader
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 hit_flash_color : source_color = vec4(1.0, 0.92, 0.85, 1.0);
uniform float rim_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 rim_color : source_color = vec4(0.2, 0.96, 1.0, 1.0);

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

// painted texel -> recoloured: new hue at the painted brightness, plus the painted detail
vec3 recolor(vec3 painted, vec3 ref, vec3 col) {
	float k = dot(painted, LUMA) / max(dot(ref, LUMA), 0.002);
	return max(col * k + (painted - ref * k), vec3(0.0));
}

// share of the pixel closer than `edge`
float within(float edge, float dist) {
	float pixel = max(length(vec2(dFdx(dist), dFdy(dist))), 0.0001);
	return clamp((edge - dist) / pixel + 0.5, 0.0, 1.0);
}

void fragment() {
	int id = region_override >= 0 ? region_override : int(texture(region_map, UV).r * 255.0 + 0.5);
	id = clamp(id, 0, MAX_REGIONS - 1);
	vec3 ref = reference[id].rgb;
	vec3 col = palette[id].rgb;

	vec3 texel = texture(albedo_tex, UV).rgb;
	if (smooth_region >= 0) {
		// By hand: Compatibility filters per texture, so a second, linear sampler on
		// albedo_tex would smooth every region.
		vec2 size = vec2(textureSize(albedo_tex, 0));
		vec2 at = UV * size - 0.5;
		vec2 t = fract(at);
		vec2 uv = (floor(at) + 0.5) / size;
		vec2 dx = dFdx(UV);
		vec2 dy = dFdy(UV);
		vec3 low = mix(textureGrad(albedo_tex, uv, dx, dy).rgb, textureGrad(albedo_tex, uv + vec2(1.0, 0.0) / size, dx, dy).rgb, t.x);
		vec3 high = mix(textureGrad(albedo_tex, uv + vec2(0.0, 1.0) / size, dx, dy).rgb, textureGrad(albedo_tex, uv + 1.0 / size, dx, dy).rgb, t.x);
		texel = id == smooth_region ? mix(low, high, t.y) : texel;
	}
	vec3 base = recolor(texel, ref, col);
	vec3 glow = recolor(texture(emission_tex, UV).rgb, ref, col) * emission_tint.rgb * emission_energy;
	if (trim_widths.x > 0.0) {
		vec2 dist = texture(trim_map, UV).rg;
		float outer = within(trim_widths.x, dist.r);
		float both = within(trim_widths.y, dist.r);
		vec3 band = mix(recolor(trim_inner_paint.rgb, reference[trim_inner].rgb, palette[trim_inner].rgb),
				recolor(trim_outer_paint.rgb, reference[trim_outer].rgb, palette[trim_outer].rgb), outer);
		base = mix(base * mix(1.0, 0.12, within(trim_widths.z, dist.g)), band, both);
		glow = mix(glow, band * emission_tint.rgb * emission_energy, both);
	}
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);

	ALBEDO = mix(base, hit_flash_color.rgb, hit_flash);
	ROUGHNESS = roughness_value;
	EMISSION = glow + rim_color.rgb * fresnel * rim_amount * 1.4 + hit_flash_color.rgb * hit_flash * 1.1;
}
