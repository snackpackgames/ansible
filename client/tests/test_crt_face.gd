extends GutTest
## CrtFace: Signal Mystic's animated screen faces.

const DIR := "res://assets/characters/signal_mystic/"
const PREFIX := "T_SignalMystic_FaceMask_"
const FACES := [&"smile", &"grin", &"sad", &"angry", &"surprised", &"neutral", &"cat"]


func _model() -> Node3D:
	var m: Node3D = (load(DIR + "signal_mystic.glb") as PackedScene).instantiate()
	add_child_autofree(m)
	return m


func _screen_override(model: Node3D) -> Material:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name == "MS_Screen":
				return mi.get_surface_override_material(s)
	return null


func test_every_face_mask_loads_with_eyes_and_mouth() -> void:
	var masks := CrtFace.load_faces(DIR, PREFIX)
	for f in FACES:
		assert_true(masks.has(f), "face %s" % f)
		var img := (masks[f] as Texture2D).get_image()
		assert_eq(img.get_size(), Vector2i(64, 64), "%s is one texel per screen pixel" % f)
		var eyes := 0
		var mouth := 0
		var blurred := 0
		for y in 64:
			for x in 64:
				var c := img.get_pixel(x, y)
				eyes += int(c.r > 0.5)
				mouth += int(c.g > 0.5)
				blurred += int(c.r > 0.01 and c.r < 0.99) + int(c.g > 0.01 and c.g < 0.99)
		assert_eq(blurred, 0, "%s mask is binary" % f)
		assert_gt(eyes, 0, "%s has eyes" % f)
		assert_gt(mouth, 0, "%s has a mouth" % f)


func test_pivots_sit_on_the_features() -> void:
	var crt := CrtFace.new()
	crt.faces = CrtFace.load_faces(DIR, PREFIX)
	var smile := crt.pivots_of(&"smile")
	assert_almost_eq(smile.x, 0.195, 0.01, "eyes mirror about the centre")
	assert_lt(smile.y, 0.5, "eyes in the top half")
	assert_almost_eq(smile.z, 0.5, 0.01, "mouth centred")
	assert_gt(smile.w, smile.y, "mouth below the eyes")
	assert_lt(crt.pivots_of(&"angry").y, smile.y, "brows lift the angry eyes' centre")
	crt.free()


func test_install_puts_the_face_shader_on_the_screen() -> void:
	var model := _model()
	var crt := CrtFace.install(model, CrtFace.load_faces(DIR, PREFIX))
	assert_not_null(crt)
	assert_eq(_screen_override(model), crt.material, "screen uses the face material")
	assert_eq(crt.material.shader, CrtFace.SHADER)
	assert_eq(crt.face, &"smile", "starts on the default face")
	assert_eq(crt.material.get_shader_parameter("morph"), 1.0, "at rest")
	assert_false(crt.is_changing())


func test_change_to_animates_then_settles() -> void:
	var crt := CrtFace.install(_model(), CrtFace.load_faces(DIR, PREFIX))
	watch_signals(crt)
	crt.change_to(&"angry")
	assert_true(crt.is_changing())
	assert_eq(crt.material.get_shader_parameter("from_mask"), crt.faces[&"smile"])
	assert_eq(crt.material.get_shader_parameter("to_mask"), crt.faces[&"angry"])
	assert_eq(crt.material.get_shader_parameter("morph"), 0.0)
	crt._process(crt.transition_time / 2.0)
	assert_almost_eq(float(crt.material.get_shader_parameter("morph")), 0.5, 0.001, "half way")
	assert_signal_not_emitted(crt, "face_changed")
	crt._process(crt.transition_time)
	assert_eq(crt.material.get_shader_parameter("morph"), 1.0, "settled")
	assert_signal_emitted_with_parameters(crt, "face_changed", [&"angry"])
	assert_eq(crt.face, &"angry")


func test_change_mid_transition_starts_from_its_target() -> void:
	var crt := CrtFace.install(_model(), CrtFace.load_faces(DIR, PREFIX))
	crt.change_to(&"angry")
	crt._process(crt.transition_time / 4.0)
	crt.change_to(&"cat")
	assert_eq(crt.material.get_shader_parameter("from_mask"), crt.faces[&"angry"])
	assert_eq(crt.material.get_shader_parameter("to_mask"), crt.faces[&"cat"])
	assert_eq(crt.material.get_shader_parameter("morph"), 0.0)


func test_screen_follows_the_palette() -> void:
	var palette: CharacterPalette = load(DIR + "signal_mystic_palette.tres")
	var crt := CrtFace.install(_model(), CrtFace.load_faces(DIR, PREFIX), palette)
	var glow: Vector3 = crt.material.get_shader_parameter("glow_color")
	assert_almost_eq(glow, Vector3(CrtFace.GLOW.r, CrtFace.GLOW.g, CrtFace.GLOW.b), Vector3.ONE * 0.003,
			"reference palette keeps the designed glow")
	crt.set_palette(load(DIR + "palettes/night_rider.tres"))
	glow = crt.material.get_shader_parameter("glow_color")
	assert_gt(glow.x, glow.y, "night_rider's screen glows pink")
