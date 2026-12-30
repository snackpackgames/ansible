class_name CharacterPalette
extends Resource
## Recolourable palette for a textured character (palette-index recolouring, as PS1 games
## did palette swaps).
##
## A character's build script paints a region map: one region ID per texel (0 = fixed).
## This resource names the regions and holds a colour for each, plus the reference colour
## the texture was painted with. `colors == reference` reproduces the painted look;
## change a colour to recolour that region, keeping its painted shading and grime.
##
##   var palette: CharacterPalette = load("res://assets/characters/signal_mystic/signal_mystic_palette.tres")
##   var dusty := palette.variant({"coat": Color("8a5a3c"), "trim_outer": Color("ff9a3c")})
##   dusty.apply(model, load("res://assets/characters/signal_mystic/T_SignalMystic_Regions.png"))

const MAX_REGIONS := 16  # keep in sync with character_palette.gdshader
const LUMA := Vector3(0.2126, 0.7152, 0.0722)  # same weights as the shader
const SHADER := preload("res://shaders/character_palette.gdshader")

## Region names in ID order (index = the ID stored in the region map).
@export var region_names: PackedStringArray = PackedStringArray()
## Colours the texture was painted with (sRGB), one per region.
@export var reference: PackedColorArray = PackedColorArray()
## Colours to show (sRGB), one per region.
@export var colors: PackedColorArray = PackedColorArray()
## Material name -> region recoloured as a whole (e.g. "MS_Screen" -> "screen").
@export var material_regions: Dictionary = {}
## For characters with a trim map: where the outer band, inner band and dark line end, as a
## share of the map's distance range.
@export var trim_widths := Vector3.ZERO
## Region whose texture is filtered smoothly (cloth grime); "" keeps crisp texels everywhere.
@export var smooth_region := ""


func index_of(region: String) -> int:
	return region_names.find(region)


func get_color(region: String) -> Color:
	var i := index_of(region)
	return colors[i] if i >= 0 else Color.BLACK


func set_color(region: String, color: Color) -> void:
	var i := index_of(region)
	if i < 0:
		push_error("CharacterPalette: no region named '%s'" % region)
		return
	colors[i] = color


## A copy with some regions recoloured: {"coat": Color(...), ...}.
func variant(overrides: Dictionary) -> CharacterPalette:
	var p: CharacterPalette = duplicate(true)
	for region in overrides:
		p.set_color(String(region), overrides[region])
	return p


## The shader's recolour for one texel (sRGB in and out), for the CRT face and tests. Works in
## linear, so shaded texels differ slightly from the Compatibility renderer, which works in sRGB.
func recolor(painted: Color, region: int) -> Color:
	var p := _vec(painted.srgb_to_linear())
	var ref := _vec(reference[region].srgb_to_linear())
	var col := _vec(colors[region].srgb_to_linear())
	var k := p.dot(LUMA) / maxf(ref.dot(LUMA), 0.002)
	var out := (col * k + (p - ref * k)).max(Vector3.ZERO)
	return Color(out.x, out.y, out.z, painted.a).linear_to_srgb()


## Swap every surface under `root` to the palette shader, keeping each source material's
## textures. Returns the new materials (update them later with update_material()). With a
## trim map, the regions "trim_outer" and "trim_inner" colour the bands drawn from it.
func apply(root: Node, region_map: Texture2D, trim_map: Texture2D = null) -> Array[ShaderMaterial]:
	var made: Array[ShaderMaterial] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as BaseMaterial3D
			if src == null:
				continue
			var m := make_material(src, region_map, trim_map)
			mi.set_surface_override_material(s, m)
			made.append(m)
	return made


func make_material(
	source: BaseMaterial3D, region_map: Texture2D, trim_map: Texture2D = null
) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.resource_name = source.resource_name
	m.set_shader_parameter("albedo_tex", source.albedo_texture)
	m.set_shader_parameter("roughness_value", source.roughness)
	if source.emission_enabled:
		m.set_shader_parameter("emission_tex", source.emission_texture)
		m.set_shader_parameter("emission_tint", source.emission)
		m.set_shader_parameter("emission_energy", source.emission_energy_multiplier)
	m.set_shader_parameter("region_map", region_map)
	m.set_shader_parameter("region_override", index_of(String(material_regions.get(source.resource_name, ""))))
	m.set_shader_parameter("smooth_region", index_of(smooth_region))
	if trim_map != null and not material_regions.has(source.resource_name):
		m.set_shader_parameter("trim_map", trim_map)
		m.set_shader_parameter("trim_widths", trim_widths)
		m.set_shader_parameter("trim_outer", index_of("trim_outer"))
		m.set_shader_parameter("trim_inner", index_of("trim_inner"))
	update_material(m)
	return m


## Push this palette's colours into a material made by apply()/make_material().
func update_material(m: ShaderMaterial) -> void:
	m.set_shader_parameter("palette", _padded(colors))
	m.set_shader_parameter("reference", _padded(reference))


func _vec(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


## One colour per shader slot, in sRGB: the shader's source_color hint does any conversion.
func _padded(src: PackedColorArray) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(MAX_REGIONS)
	for i in MAX_REGIONS:
		out[i] = src[i] if i < src.size() else Color.WHITE
	return out
