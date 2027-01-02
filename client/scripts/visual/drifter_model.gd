class_name DrifterModel
extends Node3D
## A rigged Drifter GLB with its CharacterPalette, battle clips, sidearm and (for Signal Mystic)
## CRT face. It carries "default_weapon" until equip_weapon() swaps it. "weapon_fits" lists the
## weapons this body can hold and the model made for its hands. A model with a "clip_prefix" plays its own set of clips (shotgun_idle, shotgun_attack, ...).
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
		"trim_map": "T_SignalMystic_Trim.png",
		"face_prefix": "T_SignalMystic_FaceMask_",
		"default_weapon": "plasma_revolver",
		"weapon_fits": {
			"plasma_revolver": "signal_revolver",
			"coach_shotgun": "signal_shotgun",
		},
		# holds every guard and hit pose with either weapon: radius, and centre with +Z forward
		"guard_bubble_radius": 1.6,
		"guard_bubble_center": Vector3(0.0, 1.25, 0.15),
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
var _clip: StringName
var _clip_prefix := ""
var _weapon_id := ""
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
	_materials = _palette.apply(
		scene,
		load(dir + String(spec["region_map"])) as Texture2D,
		load(dir + String(spec["trim_map"])) as Texture2D
	)
	crt_face = CrtFace.install(scene, CrtFace.load_faces(dir, String(spec["face_prefix"])), _palette)

	_anim = scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	_anim.animation_finished.connect(_on_clip_finished)
	equip_weapon(String(spec["default_weapon"]))
	# After equipping, so the weapon has already followed the hand when the pump is placed
	DrifterEquipment.find_skeleton(scene).skeleton_updated.connect(
		func() -> void: DrifterEquipment.sync_pump_forend(_scene)
	)


## Swap the held weapon and the clips that go with it. The current clip restarts as the resting
## loop. A weapon with no fit for this body is refused, and it keeps the one it has.
func equip_weapon(weapon_id: String) -> void:
	if _defeated or weapon_id == _weapon_id:
		return
	if not _spec["weapon_fits"].has(weapon_id):
		push_warning("DrifterModel: no '%s' made for this body, keeping '%s'" % [weapon_id, _weapon_id])
		return
	var fitted: String = _spec["weapon_fits"][weapon_id]
	var weapon := DrifterEquipment.equip_by_id(_scene, fitted)
	_weapon_id = weapon_id
	_clip_prefix = String(DrifterEquipment.STARTER_WEAPONS[fitted].get("clip_prefix", ""))
	_weapon_materials.clear()
	for mesh: MeshInstance3D in weapon.find_children("*", "MeshInstance3D", true, false):
		_weapon_materials.append(mesh.get_active_material(0) as ShaderMaterial)
	_play(_resting_clip())


func get_weapon_id() -> String:
	return _weapon_id


func get_guard_bubble_radius() -> float:
	return float(_spec["guard_bubble_radius"])


func get_guard_bubble_center() -> Vector3:
	return _spec["guard_bubble_center"]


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
	return _clip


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
	_clip = clip
	var anim_name := StringName(_clip_prefix + clip)
	if restart and _anim.assigned_animation == anim_name:
		_anim.stop(true)
	_anim.play(anim_name, BLEND_TIME)
	crt_face.change_to(_spec["faces"][clip])
