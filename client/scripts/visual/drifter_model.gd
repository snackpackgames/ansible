class_name DrifterModel
extends Node3D
## A rigged Drifter GLB with its CharacterPalette, battle clips, sidearm and (for Signal Mystic)
## CRT face. The clips' hand poses are made for the "weapon" listed here.
##
##   var model := DrifterModel.create("signal_mystic")
##   add_child(model)
##   model.play_action("attack")    # plays once, then returns to idle or guard

const CLIP_IDLE := &"idle"
const CLIP_ATTACK := &"attack"
const CLIP_SKILL := &"skill"
const CLIP_GUARD := &"guard"
const CLIP_HIT := &"hit"
const CLIP_DEFEAT := &"defeat"
const BLEND_TIME := 0.12

## roster_regions maps the battle roster's four palette colours to the model's regions.
const MODELS := {
	"signal_mystic": {
		"dir": "res://assets/characters/signal_mystic/",
		"scene": "signal_mystic.glb",
		"palette": "signal_mystic_palette.tres",
		"region_map": "T_SignalMystic_Regions.png",
		"face_prefix": "T_SignalMystic_FaceMask_",
		"weapon": "signal_revolver",
		"faces": {
			CLIP_IDLE: &"smile",
			CLIP_ATTACK: &"angry",
			CLIP_SKILL: &"grin",
			CLIP_GUARD: &"neutral",
			CLIP_HIT: &"surprised",
			CLIP_DEFEAT: &"sad",
		},
		"roster_regions": {
			"primary": ["coat"],
			"accent": ["trim_outer"],
			"emissive": ["trim_inner", "screen"],
		},
	},
}

var crt_face: CrtFace

var _spec: Dictionary
var _palette: CharacterPalette
var _materials: Array[ShaderMaterial] = []
var _anim: AnimationPlayer
var _scene: Node3D
var _weapon_materials: Array[ShaderMaterial] = []
var _guarding := false
var _defeated := false


static func create(model_id: String) -> DrifterModel:
	if not MODELS.has(model_id):
		push_error("DrifterModel: unknown model '%s'" % model_id)
		return null
	var model := DrifterModel.new()
	model.name = "DrifterModel"
	model._build(MODELS[model_id])
	return model


func _build(spec: Dictionary) -> void:
	_spec = spec
	var dir := String(spec["dir"])
	var scene := (load(dir + String(spec["scene"])) as PackedScene).instantiate() as Node3D
	_scene = scene
	add_child(scene)
	_palette = load(dir + String(spec["palette"])) as CharacterPalette
	# Before the CRT face, which then takes over the screen surface
	_materials = _palette.apply(scene, load(dir + String(spec["region_map"])) as Texture2D)
	crt_face = CrtFace.install(scene, CrtFace.load_faces(dir, String(spec["face_prefix"])), _palette)

	var weapon := DrifterEquipment.equip_by_id(scene, String(spec["weapon"]))
	for mesh: MeshInstance3D in weapon.find_children("*", "MeshInstance3D", true, false):
		_weapon_materials.append(mesh.get_active_material(0) as ShaderMaterial)

	_anim = scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	_anim.animation_finished.connect(_on_clip_finished)
	_play(CLIP_IDLE)


## Recolour from a battle roster palette ({"primary", "accent", "skin", "emissive"}).
func apply_roster_palette(roster_palette: Dictionary) -> void:
	var overrides := {}
	for key: String in _spec["roster_regions"]:
		for region: String in _spec["roster_regions"][key]:
			overrides[region] = roster_palette[key]
	var recoloured := _palette.variant(overrides)
	for m in _materials:
		recoloured.update_material(m)
	crt_face.set_palette(recoloured)


## Battle feedback uniforms shared with drifter_recolor.gdshader (hit_flash, rim_amount, ...).
func set_feedback(param: StringName, value: Variant) -> void:
	for m in _materials + _weapon_materials:
		m.set_shader_parameter(param, value)


## Play a one-shot clip from the start, then return to the resting loop.
func play_action(clip: StringName) -> void:
	if not _defeated:
		_play(clip, true)


func set_guarding(guarding: bool) -> void:
	if guarding == _guarding or _defeated:
		return
	_guarding = guarding
	if current_clip() in [CLIP_IDLE, CLIP_GUARD]:
		_play(_resting_clip())


## Play the defeat clip and hold its last frame.
func set_defeated() -> void:
	if not _defeated:
		_defeated = true
		_play(CLIP_DEFEAT)


func current_clip() -> StringName:
	return _anim.assigned_animation


func get_muzzle_world_position() -> Vector3:
	return DrifterEquipment.get_muzzle_world_position(_scene)


## Offset the resting loop so a line-up doesn't breathe in unison.
func desync(seconds: float) -> void:
	_anim.seek(fposmod(seconds, _anim.current_animation_length), true)


func _resting_clip() -> StringName:
	return CLIP_GUARD if _guarding else CLIP_IDLE


func _on_clip_finished(_clip: StringName) -> void:
	if not _defeated:
		_play(_resting_clip())


func _play(clip: StringName, restart := false) -> void:
	if restart and _anim.assigned_animation == clip:
		_anim.stop(true)
	_anim.play(clip, BLEND_TIME)
	crt_face.change_to(_spec["faces"][clip])
