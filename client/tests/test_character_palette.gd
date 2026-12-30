extends GutTest

## Palette-region recolouring for textured characters (CharacterPalette +
## character_palette.gdshader), checked against the Signal Mystic export.

const DIR := "res://assets/characters/signal_mystic/"
const REGION_MAP := DIR + "T_SignalMystic_Regions.png"
const TRIM_MAP := DIR + "T_SignalMystic_Trim.png"
const PALETTE := DIR + "signal_mystic_palette.tres"
const MODEL := DIR + "signal_mystic.glb"


func _palette() -> CharacterPalette:
	return load(PALETTE) as CharacterPalette


func _image(tex: Texture2D) -> Image:
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	return img


func _region_ids() -> Image:
	return _image(load(REGION_MAP))


func _albedo_image() -> Image:
	var model: Node = (load(MODEL) as PackedScene).instantiate()
	var tex: Texture2D = null
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			if mesh.surface_get_material(i).resource_name == "M_SignalMystic":
				tex = (mesh.surface_get_material(i) as BaseMaterial3D).albedo_texture
	model.free()
	return _image(tex)


## First texel of each region ID found in the map: {id: Vector2i}.
func _texel_per_region(ids: Image) -> Dictionary:
	var found := {}
	for y in ids.get_height():
		for x in ids.get_width():
			var id := roundi(ids.get_pixel(x, y).r * 255.0)
			if not found.has(id):
				found[id] = Vector2i(x, y)
	return found


func _assert_same_color(got: Color, want: Color, msg: String) -> void:
	var d := maxf(maxf(absf(got.r - want.r), absf(got.g - want.g)), absf(got.b - want.b))
	assert_lt(d, 0.002, "%s (got %s, want %s)" % [msg, got, want])


## A painted (not background) texel of region `id`.
func _painted_texel(ids: Image, albedo: Image, id: int) -> Vector2i:
	for y in ids.get_height():
		for x in ids.get_width():
			if roundi(ids.get_pixel(x, y).r * 255.0) == id and albedo.get_pixel(x, y).get_luminance() > 0.1:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func test_reference_palette_loads() -> void:
	var p := _palette()
	assert_not_null(p, "reference palette loads as a CharacterPalette")
	assert_eq(p.region_names.size(), 13, "13 regions, fixed + 12 recolourable")
	assert_eq(p.colors, p.reference, "reference palette shows the painted colours")
	assert_eq(p.index_of("fixed"), 0, "region 0 is fixed")
	assert_eq(p.index_of("coat"), 1)
	assert_eq(String(p.material_regions.get("MS_Screen", "")), "screen", "screen material is one region")
	assert_lte(p.region_names.size(), CharacterPalette.MAX_REGIONS, "fits the shader's palette array")


func test_region_map_ids_are_exact() -> void:
	var ids := _region_ids()
	var regions := _texel_per_region(ids)
	var count := _palette().region_names.size()
	for id in regions:
		assert_lt(int(id), count, "region map ID %d names a palette region" % int(id))
	var p := _palette()
	for id in range(12):  # 0-11 (the screen is a material override)
		var drawn: bool = id in [p.index_of("trim_outer"), p.index_of("trim_inner")]
		assert_eq(regions.has(id), not drawn, "region %d is painted, or drawn from the trim map" % id)


func test_reference_palette_reproduces_the_texture() -> void:
	var p := _palette()
	var albedo := _albedo_image()
	var ids := _region_ids()
	var regions := _texel_per_region(ids)
	for id in regions:
		var at: Vector2i = regions[id]
		var painted := albedo.get_pixel(at.x, at.y)
		_assert_same_color(p.recolor(painted, int(id)), painted,
				"region %d unchanged under the reference palette" % int(id))


func test_variant_recolours_only_its_region() -> void:
	var base := _palette()
	var red := base.variant({"coat": Color(0.8, 0.1, 0.1)})
	assert_eq(base.get_color("coat"), base.reference[1], "variant() leaves the original alone")
	var albedo := _albedo_image()
	var ids := _region_ids()
	var coat_at := _painted_texel(ids, albedo, red.index_of("coat"))
	var fixed_at := _painted_texel(ids, albedo, 0)
	assert_ne(fixed_at, Vector2i(-1, -1), "found a painted fixed texel")
	var coat := albedo.get_pixel(coat_at.x, coat_at.y)
	var fixed := albedo.get_pixel(fixed_at.x, fixed_at.y)
	var recoloured := red.recolor(coat, red.index_of("coat"))
	assert_gt(recoloured.r, recoloured.g * 2.0, "coat texel turns red")
	_assert_same_color(red.recolor(fixed, 0), fixed, "fixed texel unchanged")


func test_trim_map_draws_smooth_bands() -> void:
	var p := _palette()
	var w := p.trim_widths
	assert_true(w.x > 0.0 and w.x < w.y and w.y < 1.0 and w.z > 0.0, "band widths %s" % w)
	var tex := load(TRIM_MAP) as Texture2D
	var img := tex.get_image()
	assert_false(img.is_compressed(), "imported lossless, or the bands wobble")
	assert_false(img.has_mipmaps(), "no mipmaps")
	# distances change gradually, so a filtered sample between two texels is a true distance
	var near := 0
	var steps := 0
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width() - 1, 3):
			var d := img.get_pixel(x, y).r
			if d < w.y:
				near += 1
				if absf(img.get_pixel(x + 1, y).r - d) > 0.2:
					steps += 1
	assert_gt(near, 1000, "the map has trimmed edges")
	assert_lt(float(steps) / near, 0.1, "steps only where UV islands end")
	var model: Node = (load(MODEL) as PackedScene).instantiate()
	add_child_autofree(model)
	for m in p.apply(model, load(REGION_MAP), tex):
		var body: bool = m.resource_name != "MS_Screen"
		assert_eq(m.get_shader_parameter("trim_map"), tex if body else null, m.resource_name)
	var plain: Node = (load(MODEL) as PackedScene).instantiate()
	add_child_autofree(plain)
	for m in p.apply(plain, load(REGION_MAP)):
		assert_null(m.get_shader_parameter("trim_map"), "no trim without a map")


func test_apply_puts_every_surface_on_the_palette_shader() -> void:
	var p := _palette()
	var model: Node = (load(MODEL) as PackedScene).instantiate()
	add_child_autofree(model)
	var surfaces := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		surfaces += (node as MeshInstance3D).mesh.get_surface_count()
	var made := p.apply(model, load(REGION_MAP))
	assert_eq(made.size(), surfaces, "every surface recoloured")
	var screen := 0
	for m in made:
		assert_eq(m.shader, CharacterPalette.SHADER)
		assert_not_null(m.get_shader_parameter("albedo_tex"), "%s keeps its albedo texture" % m.resource_name)
		var override: int = m.get_shader_parameter("region_override")
		if m.resource_name == "MS_Screen":
			screen += 1
			assert_eq(override, p.index_of("screen"), "screen recolours as one region")
		else:
			assert_eq(override, -1, "%s reads the region map" % m.resource_name)
	assert_eq(screen, 1, "one CRT screen surface")
