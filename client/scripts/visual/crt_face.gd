class_name CrtFace
extends Node
## Animated CRT face for a TV-headed character (Signal Mystic): scrolling scanlines, a
## rolling band, and squash-and-stretch transitions between emoticon faces.
##
## Each face is a mask texture written by the character's build script (R = eyes and
## brows, G = mouth). Add a CrtFace under the model; it puts crt_face.gdshader on the
## screen surface:
##
##   var face := CrtFace.install(model, CrtFace.load_faces(DIR, "T_SignalMystic_FaceMask_"), palette)
##   face.change_to(&"angry")    # animated
##   face.set_face(&"smile")     # instant

signal face_changed(face: StringName)

const SHADER := preload("res://shaders/crt_face.gdshader")
## Screen colours the faces were designed with (the build script's palette, sRGB).
const GLASS := Color("0f3436")
const GLOW := Color("4fe0d6")

## Face name -> mask texture.
@export var faces: Dictionary = {}
## Seconds a face change takes, both features included.
@export var transition_time := 0.55
@export var default_face: StringName = &"smile"

var material: ShaderMaterial
var face: StringName = &""
var _pivots := {}
var _t := 1.0


## Face masks in `dir` named <prefix><face>.png, keyed by face name.
static func load_faces(dir: String, prefix: String) -> Dictionary:
	var out := {}
	for file in ResourceLoader.list_directory(dir):
		if file.begins_with(prefix) and file.ends_with(".png"):
			out[StringName(file.trim_prefix(prefix).get_basename())] = load(dir.path_join(file))
	return out


## Add a CrtFace under `model` and attach it to the screen. Returns null if no screen.
static func install(model: Node, face_masks: Dictionary, palette: CharacterPalette = null,
		screen_material := "MS_Screen") -> CrtFace:
	var crt := CrtFace.new()
	crt.name = "CrtFace"
	crt.faces = face_masks
	model.add_child(crt)
	if not crt.attach(model, palette, screen_material):
		crt.queue_free()
		return null
	return crt


## Put the face shader on every surface under `root` whose material is `screen_material`.
## With a palette, the screen follows the palette's "screen" region colour.
func attach(root: Node, palette: CharacterPalette = null, screen_material := "MS_Screen") -> bool:
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.resource_name = screen_material
	var found := false
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			if src == null or src.resource_name != screen_material:
				continue
			if src is BaseMaterial3D and (src as BaseMaterial3D).emission_enabled:
				material.set_shader_parameter("emission_energy", (src as BaseMaterial3D).emission_energy_multiplier)
			mi.set_surface_override_material(s, material)
			found = true
	if not found:
		push_error("CrtFace: no surface with material '%s'" % screen_material)
		return false
	set_palette(palette)
	set_face(default_face if faces.has(default_face) else StringName(faces.keys().front()))
	return true


## Recolour the screen to a palette's "screen" region (null = the designed colours).
func set_palette(palette: CharacterPalette) -> void:
	var glass := GLASS
	var glow := GLOW
	if palette != null:
		var id := palette.index_of(String(palette.material_regions.get(material.resource_name, "screen")))
		if id >= 0:
			glass = palette.recolor(GLASS, id)
			glow = palette.recolor(GLOW, id)
	material.set_shader_parameter("glass_color", Vector3(glass.r, glass.g, glass.b))
	material.set_shader_parameter("glow_color", Vector3(glow.r, glow.g, glow.b))


## Show a face immediately.
func set_face(name: StringName) -> void:
	if not _check(name):
		return
	_set_side("from", name)
	_set_side("to", name)
	face = name
	_t = 1.0
	material.set_shader_parameter("morph", 1.0)
	face_changed.emit(face)


## Animate to a face: the current features squash out, the new ones pop in.
func change_to(name: StringName) -> void:
	if not _check(name) or (name == face and not is_changing()):
		return
	_set_side("from", face)  # a change mid-transition starts from its target
	_set_side("to", name)
	face = name
	_t = 0.0
	material.set_shader_parameter("morph", 0.0)


func is_changing() -> bool:
	return _t < 1.0


## Squash pivots of a face: (eye x offset from the centre, eye v, mouth u, mouth v).
func pivots_of(name: StringName) -> Vector4:
	if not _pivots.has(name):
		_pivots[name] = _measure(faces[name])
	return _pivots[name]


func _process(delta: float) -> void:
	if _t >= 1.0:
		return
	_t = minf(_t + delta / maxf(transition_time, 0.001), 1.0)
	material.set_shader_parameter("morph", _t)
	if _t >= 1.0:
		face_changed.emit(face)


func _set_side(side: String, name: StringName) -> void:
	material.set_shader_parameter(side + "_mask", faces[name])
	material.set_shader_parameter(side + "_pivots", pivots_of(name))


func _check(name: StringName) -> bool:
	if material == null:
		push_error("CrtFace: attach() first")
		return false
	if not faces.has(name):
		push_error("CrtFace: no face named '%s'" % name)
		return false
	return true


## Centroids of the right eye (as an offset from the centre, since eyes are mirrored)
## and of the mouth, in UV.
static func _measure(mask: Texture2D) -> Vector4:
	var img := mask.get_image()
	if img.is_compressed():
		img.decompress()
	var w := img.get_width()
	var h := img.get_height()
	var eye := Vector2.ZERO
	var eye_n := 0
	var mouth := Vector2.ZERO
	var mouth_n := 0
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			var uv := Vector2((x + 0.5) / w, (y + 0.5) / h)
			if c.r > 0.5 and uv.x > 0.5:
				eye += uv
				eye_n += 1
			if c.g > 0.5:
				mouth += uv
				mouth_n += 1
	eye = eye / eye_n if eye_n else Vector2(0.695, 0.3)
	mouth = mouth / mouth_n if mouth_n else Vector2(0.5, 0.6)
	return Vector4(eye.x - 0.5, eye.y, mouth.x, mouth.y)
