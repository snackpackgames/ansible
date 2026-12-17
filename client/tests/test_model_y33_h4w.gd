extends GutTest

## Verification of Model Y33-H4W Godot import: rigged Skeleton3D (55 bones + sockets),
## 10 AnimationPlayer clips (with loop modes), and CharacterPalette lossless region map.

const DIR := "res://assets/characters/model_y33_h4w/"
const MODEL := DIR + "model_y33_h4w.glb"
const REGION_MAP := DIR + "T_ModelY33H4W_Regions.png"
const PALETTE := DIR + "model_y33_h4w_palette.tres"

const EXPECTED_CLIPS := [
	"attack_1",
	"cast",
	"death",
	"guard",
	"hit",
	"idle",
	"shoot_revolver",
	"shoot_shotgun",
	"victory",
	"walk",
]
const LOOP_CLIPS := ["guard", "idle", "victory", "walk"]


func _instantiate_model() -> Node:
	var scene := load(MODEL) as PackedScene
	assert_not_null(scene, "model_y33_h4w.glb loads as a PackedScene")
	var inst := scene.instantiate()
	add_child_autofree(inst)
	return inst


func _image(tex: Texture2D) -> Image:
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	return img


func test_skeleton_has_55_humanoid_bones_and_weapon_sockets() -> void:
	var model := _instantiate_model()
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	assert_eq(meshes.size(), 13, "all 13 YH_* mesh parts imported")

	var skels := model.find_children("*", "Skeleton3D", true, false)
	assert_eq(skels.size(), 1, "one Skeleton3D present")
	var skel := skels[0] as Skeleton3D
	assert_eq(skel.get_bone_count(), 55, "55 bones (Root + 22 body + 30 fingers + 2 sockets)")

	for required_bone in [
		"Root", "Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
		"LeftUpperArm", "LeftLowerArm", "LeftHand", "Socket_LeftHand",
		"RightUpperArm", "RightLowerArm", "RightHand", "Socket_RightHand",
		"LeftIndexProximal", "RightThumbDistal",
		"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
		"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
	]:
		assert_ne(skel.find_bone(required_bone), -1, "bone '%s' exists" % required_bone)


func test_animation_player_has_all_10_clips_with_loop_modes() -> void:
	var model := _instantiate_model()
	var players := model.find_children("*", "AnimationPlayer", true, false)
	assert_eq(players.size(), 1, "one AnimationPlayer present")
	var anim_player := players[0] as AnimationPlayer
	var list := Array(anim_player.get_animation_list())
	list.sort()
	for cname in EXPECTED_CLIPS:
		assert_true(anim_player.has_animation(cname), "clip '%s' imported" % cname)
		var anim := anim_player.get_animation(cname)
		assert_gt(anim.length, 0.5, "clip '%s' has positive duration" % cname)
		assert_gt(anim.get_track_count(), 0, "clip '%s' has animation tracks" % cname)
		if cname in LOOP_CLIPS:
			assert_eq(anim.loop_mode, Animation.LOOP_LINEAR, "clip '%s' loops linearly" % cname)
		else:
			assert_eq(anim.loop_mode, Animation.LOOP_NONE, "clip '%s' is one-shot" % cname)


func test_palette_and_lossless_region_map() -> void:
	var p := load(PALETTE) as CharacterPalette
	assert_not_null(p, "model_y33_h4w_palette.tres loads as CharacterPalette")
	assert_eq(p.region_names.size(), 10, "10 regions (fixed + 9 recolourable)")
	assert_eq(p.colors, p.reference, "reference palette matches painted look")
	assert_eq(p.index_of("fixed"), 0)
	assert_eq(p.index_of("armor"), 1)
	assert_eq(p.index_of("optics"), 9)

	var ids := _image(load(REGION_MAP))
	var found := {}
	for y in ids.get_height():
		for x in ids.get_width():
			var id := roundi(ids.get_pixel(x, y).r * 255.0)
			if not found.has(id):
				found[id] = Vector2i(x, y)
	for id in found:
		assert_lt(int(id), p.region_names.size(), "region ID %d is valid (uncorrupted)" % int(id))
	for id in range(10):
		assert_true(found.has(id), "region %d present in lossless region map" % id)

	var model := _instantiate_model()
	var surfaces := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		surfaces += (node as MeshInstance3D).mesh.get_surface_count()
	var made := p.apply(model, load(REGION_MAP))
	assert_eq(made.size(), surfaces, "all surfaces switched to CharacterPalette shader")
	for m in made:
		assert_eq(m.shader, CharacterPalette.SHADER)
		assert_not_null(m.get_shader_parameter("albedo_tex"), "albedo texture preserved")
		assert_not_null(m.get_shader_parameter("emission_tex"), "emission texture preserved")
