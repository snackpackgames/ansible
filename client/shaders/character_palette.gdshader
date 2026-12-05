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
uniform sampler2D emission_tex : source_color, filter_nearest_mipmap, hint_default_black;
uniform sampler2D region_map : filter_nearest, hint_default_black;
uniform int region_override = -1;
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

void fragment() {
	int id = region_override >= 0 ? region_override : int(texture(region_map, UV).r * 255.0 + 0.5);
	id = clamp(id, 0, MAX_REGIONS - 1);
	vec3 ref = reference[id].rgb;
	vec3 col = palette[id].rgb;

	vec3 base = recolor(texture(albedo_tex, UV).rgb, ref, col);
	vec3 glow = recolor(texture(emission_tex, UV).rgb, ref, col) * emission_tint.rgb * emission_energy;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);

	ALBEDO = mix(base, hit_flash_color.rgb, hit_flash);
	ROUGHNESS = roughness_value;
	EMISSION = glow + rim_color.rgb * fresnel * rim_amount * 1.4 + hit_flash_color.rgb * hit_flash * 1.1;
}
