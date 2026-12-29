extends GutTest
## Signal Mystic's rigged GLB (one skinned mesh, humanoid skeleton, six clips) and its use as
## a battle actor through DrifterModel and DrifterActor3D.

const MODEL := "res://assets/characters/signal_mystic/signal_mystic.glb"
const LOOPS := ["guard", "idle"]
const ONE_SHOTS := ["attack", "defeat", "hit", "skill"]
const SOCKETS := ["Socket_LeftHand", "Socket_RightHand", "Socket_Head", "Socket_Back"]


func _glb() -> Node3D:
	var m: Node3D = (load(MODEL) as PackedScene).instantiate()
	add_child_autofree(m)
	return m


func _mesh(model: Node) -> MeshInstance3D:
	return model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


func _actor(id := "drifter_syl") -> DrifterActor3D:
	var actor := DrifterActor3D.new()
	add_child_autofree(actor)
	actor.setup(
		{"id": id, "species": "vexari", "faction": "player", "slot_index": 2},
		DrifterRoster.get_palette_for(id, 0), Vector3(-4.0, 0.0, 2.0)
	)
	return actor


func test_one_skinned_mesh_with_two_surfaces() -> void:
	var model := _glb()
	assert_eq(model.find_children("*", "MeshInstance3D", true, false).size(), 1, "parts joined")
	var mi := _mesh(model)
	assert_eq(mi.mesh.get_surface_count(), 2, "atlas + CRT screen = two draw calls")
	assert_not_null(mi.skin, "mesh is skinned")
	for s in mi.mesh.get_surface_count():
		var fmt := (mi.mesh as ArrayMesh).surface_get_format(s)
		assert_eq(fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS, 0, "at most 4 bones per vertex")


func test_skeleton_has_humanoid_cloth_and_socket_bones() -> void:
	var skel := DrifterEquipment.find_skeleton(_glb())
	assert_eq(skel.get_bone_count(), 65, "Root + 22 body + 30 finger + 8 coat + 4 sockets")
	var profile := SkeletonProfileHumanoid.new()
	for i in profile.bone_size:
		var bone := String(profile.get_bone_name(i))
		if bone not in ["LeftEye", "RightEye", "Jaw"]:
			assert_ne(skel.find_bone(bone), -1, "humanoid bone %s" % bone)
	for side in ["Left", "Right"]:
		for face in ["Front", "Back"]:
			var upper := skel.find_bone("%sCoat%sUpper" % [side, face])
			assert_eq(skel.get_bone_name(skel.get_bone_parent(upper)), "Hips", "coat hangs off the hips")


func test_sockets_exist_and_carry_no_weight() -> void:
	var model := _glb()
	var skel := DrifterEquipment.find_skeleton(model)
	var mi := _mesh(model)
	var used := {}
	for s in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(s)
		for i in arrays[Mesh.ARRAY_BONES].size():
			if arrays[Mesh.ARRAY_WEIGHTS][i] > 0.0:
				used[mi.skin.get_bind_name(arrays[Mesh.ARRAY_BONES][i])] = true
	assert_true(used.has(&"Head"), "weights resolve to bone names")
	for socket in SOCKETS:
		assert_ne(skel.find_bone(socket), -1, "%s exists" % socket)
		assert_false(used.has(StringName(socket)), "%s has no weight" % socket)


func test_clips_import_with_loop_modes() -> void:
	var anim := _glb().find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip in LOOPS + ONE_SHOTS:
		assert_true(anim.has_animation(clip), "clip %s" % clip)
		var expected := Animation.LOOP_LINEAR if clip in LOOPS else Animation.LOOP_NONE
		assert_eq(anim.get_animation(clip).loop_mode, expected, "%s loop mode" % clip)


func test_sidearm_is_sized_for_the_hand_and_reaches_the_grip() -> void:
	var model := _actor().get_model()
	var gun := DrifterEquipment.get_equipped(model)
	assert_not_null(gun, "armed without any extra call")
	assert_not_null(gun.find_child("WP_SignalRevolver", true, false), "with the Mystic-sized revolver")
	var skel := DrifterEquipment.find_skeleton(model)
	var anim := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip in LOOPS + ONE_SHOTS:
		anim.play(clip)
		for step in 5:
			anim.seek(anim.get_animation(clip).length * step / 4.0, true)
			skel.force_update_all_bone_transforms()
			var grip := skel.get_bone_global_pose(skel.find_bone("Socket_RightHand"))
			for finger in ["Middle", "Ring", "Little"]:
				# distance from the handle's axis (socket Y) to the last finger joint
				var joint := skel.get_bone_global_pose(skel.find_bone("Right%sDistal" % finger)).origin
				var off := grip.affine_inverse() * joint
				var dist := Vector2(off.x, off.z).length()
				assert_between(dist, 0.07, 0.11, "%s: %s finger stays on the handle" % [clip, finger])


func test_attack_aims_the_barrel_at_the_enemy() -> void:
	var actor := _actor()
	actor.play_attack_lunge()
	await wait_seconds(0.52)
	var aim := DrifterEquipment.get_barrel_world_direction(actor.get_model())
	assert_gt(aim.x, 0.9, "barrel points across the arena (got %s)" % aim)


func test_actor_uses_the_rig_only_for_mapped_combatants() -> void:
	assert_not_null(_actor().get_model(), "Syl is Signal Mystic")
	var vega := _actor("drifter_vega")
	assert_null(vega.get_model())
	assert_not_null(vega.find_child("LowPolyBody", true, false), "others keep the placeholder")


func test_actor_plays_battle_clips_and_faces() -> void:
	var actor := _actor()
	var model := actor.get_model()
	assert_eq(model.current_clip(), &"idle")
	actor.play_attack_lunge()
	assert_eq(model.current_clip(), &"attack")
	assert_eq(model.crt_face.face, &"angry")
	actor.play_attack_lunge(true)
	assert_eq(model.current_clip(), &"skill")
	actor.play_hit_recoil()
	assert_eq(model.current_clip(), &"hit")
	await wait_seconds(0.9)
	assert_eq(model.current_clip(), &"idle", "one-shots return to idle")
	assert_eq(model.crt_face.face, &"smile")


func test_guarding_holds_through_a_hit() -> void:
	var actor := _actor()
	var model := actor.get_model()
	actor.set_guarding(true)
	assert_eq(model.current_clip(), &"guard")
	actor.play_hit_recoil()
	await wait_seconds(0.9)
	assert_eq(model.current_clip(), &"guard", "back to guard, not idle")
	actor.set_guarding(false)
	assert_eq(model.current_clip(), &"idle")


func test_defeat_is_final() -> void:
	var actor := _actor()
	var model := actor.get_model()
	actor.set_guarding(true)
	actor.set_defeated()
	actor.play_hit_recoil()
	actor.play_attack_lunge()
	await wait_seconds(2.0)
	assert_eq(model.current_clip(), &"defeat")
	assert_eq(model.crt_face.face, &"sad")


func test_attack_moves_the_muzzle_towards_the_enemy() -> void:
	var actor := _actor()
	await wait_process_frames(2)
	var before := actor.get_muzzle_world_position()
	actor.play_attack_lunge()
	await wait_seconds(0.55)
	var after := actor.get_muzzle_world_position()
	assert_gt(after.x - before.x, 0.4, "hand thrusts across the arena (+X for players)")
	assert_gt(after.y, 1.2, "at chest height")


func test_roster_palette_and_feedback_reach_the_model() -> void:
	var actor := _actor()
	var mi := _mesh(actor.get_model())
	var body: ShaderMaterial
	for s in mi.mesh.get_surface_count():
		var m := mi.get_active_material(s) as ShaderMaterial
		if m.shader == CharacterPalette.SHADER:
			body = m
	var coat := (load("res://assets/characters/signal_mystic/signal_mystic_palette.tres") as CharacterPalette).index_of("coat")
	for preset in 2:
		var colours := DrifterRoster.get_palette_for("drifter_syl", preset)
		actor.apply_palette(colours)
		var got: Color = body.get_shader_parameter("palette")[coat]
		assert_true(got.is_equal_approx((colours["primary"] as Color).srgb_to_linear()), "coat follows preset %d" % preset)
	actor.set_active_turn(true)
	assert_eq(body.get_shader_parameter("rim_amount"), 0.75)
