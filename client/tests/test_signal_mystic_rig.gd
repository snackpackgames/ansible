extends GutTest
## Signal Mystic's rigged GLB (one skinned mesh, humanoid skeleton, six clips) and its use as
## a battle actor through DrifterModel and DrifterActor3D.

const MODEL := "res://assets/characters/signal_mystic/signal_mystic.glb"
const LOOPS := ["guard", "idle"]
const ONE_SHOTS := ["attack", "defeat", "hit", "skill"]
const WEAPONS := {"plasma_revolver": "", "coach_shotgun": "shotgun_"}  # weapon: clip prefix
const SOCKETS := ["Socket_LeftHand", "Socket_RightHand", "Socket_Head", "Socket_Back"]


func _glb() -> Node3D:
	var m: Node3D = (load(MODEL) as PackedScene).instantiate()
	add_child_autofree(m)
	return m


func _mesh(model: Node) -> MeshInstance3D:
	return model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


func _actor(id := "drifter_syl", extra := {}) -> DrifterActor3D:
	var actor := DrifterActor3D.new()
	add_child_autofree(actor)
	actor.setup(
		{"id": id, "species": "vexari", "faction": "player", "slot_index": 2}.merged(extra),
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
	for prefix: String in WEAPONS.values():
		for clip in LOOPS + ONE_SHOTS:
			var full: String = prefix + clip
			assert_true(anim.has_animation(full), "clip %s" % full)
			var expected := Animation.LOOP_LINEAR if clip in LOOPS else Animation.LOOP_NONE
			assert_eq(anim.get_animation(full).loop_mode, expected, "%s loop mode" % full)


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


## Every vertex of the body and weapon in `clip`, in the actor's space.
func _posed_points(actor: DrifterActor3D, clip: String) -> PackedVector3Array:
	var model := actor.get_model()
	var skel := DrifterEquipment.find_skeleton(model)
	var anim := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var attach := DrifterEquipment.get_attachment(model, DrifterEquipment.SOCKET_RIGHT_HAND)
	var out := PackedVector3Array()
	anim.play(clip, 0.0)
	for step in 5:
		anim.seek(anim.get_animation(clip).length * step / 4.0, true)
		skel.force_update_all_bone_transforms()
		attach.on_skeleton_update()
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var binds: Array[Transform3D] = []
			for b in (mi.skin.get_bind_count() if mi.skin != null else 0):
				var bone := skel.find_bone(mi.skin.get_bind_name(b))
				binds.append(skel.global_transform * skel.get_bone_global_pose(bone) * mi.skin.get_bind_pose(b))
			for s in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(s)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for v in verts.size():
					var p := Vector3.ZERO
					if binds.is_empty():
						p = mi.global_transform * verts[v]
					else:
						for k in 4:
							p += (binds[arrays[Mesh.ARRAY_BONES][v * 4 + k]] * verts[v]) * arrays[Mesh.ARRAY_WEIGHTS][v * 4 + k]
					out.append(actor.to_local(p))
	return out


func test_guard_bubble_holds_the_whole_mystic_and_weapon() -> void:
	var actor := _actor()
	for weapon: String in WEAPONS:
		actor.get_model().equip_weapon(weapon)
		actor.set_guarding(true)
		var dome := actor._guard_dome
		var faces := dome.mesh.get_faces()
		for clip: String in ["guard", "hit"]:
			var points := _posed_points(actor, WEAPONS[weapon] + clip)
			var outside := -INF  # how far the worst vertex is past the bubble's flat facets
			for f in range(0, faces.size(), 3):
				var n := (faces[f + 1] - faces[f]).cross(faces[f + 2] - faces[f])
				if n.length() < 1e-6:
					continue
				n = n.normalized() * signf(n.dot(faces[f]))
				var d := n.dot(faces[f] + dome.position)
				for p in points:
					outside = maxf(outside, n.dot(p) - d)
			gut.p("%s %s: %.3f m inside the bubble" % [weapon, clip, -outside])
			assert_lt(outside, 0.0, "%s %s fits inside the bubble" % [weapon, clip])


func test_shotgun_is_held_with_both_hands_in_every_clip() -> void:
	var model := _actor().get_model()
	model.equip_weapon("coach_shotgun")
	var gun := DrifterEquipment.get_equipped(model)
	assert_eq(model.current_clip(), &"idle")
	var skel := DrifterEquipment.find_skeleton(model)
	var attach := DrifterEquipment.get_attachment(model, DrifterEquipment.SOCKET_RIGHT_HAND)
	var anim := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var forend := DrifterEquipment.get_forend_node(gun)
	var left := skel.find_bone(DrifterEquipment.SOCKET_LEFT_HAND)
	var most_racked := 0.0
	for clip in LOOPS + ONE_SHOTS:
		anim.play("shotgun_" + clip, 0.0)
		var frames := int(anim.get_animation("shotgun_" + clip).length * 24.0)
		var worst := 0.0
		for frame in frames + 1:
			anim.seek(frame / 24.0, true)
			skel.force_update_all_bone_transforms()
			attach.on_skeleton_update()
			most_racked = maxf(most_racked, DrifterEquipment.sync_pump_forend(model))
			var hand := skel.global_transform * skel.get_bone_global_pose(left).origin
			worst = maxf(worst, hand.distance_to(forend.global_position))
		assert_lt(worst, 0.02, "%s: left hand stays on the pump (worst %.3f m)" % [clip, worst])
	assert_gt(most_racked, 0.95, "the pump is racked all the way")


func test_equipment_decides_the_weapon() -> void:
	assert_eq(_actor().get_model().get_weapon_id(), "plasma_revolver", "Syl's starting weapon")
	var actor := _actor("drifter_syl", {"equipment": {"weapon": "coach_shotgun"}})
	var model := actor.get_model()
	assert_eq(model.get_weapon_id(), "coach_shotgun", "the combatant's own equipment wins")
	assert_not_null(DrifterEquipment.get_equipped(model).find_child("WP_SignalShotgun", true, false), "in the Mystic's size")
	actor.set_equipment({"weapon": "plasma_revolver"})
	assert_eq(model.get_weapon_id(), "plasma_revolver", "changes live")
	actor.set_equipment({"weapon": "not_made_yet"})
	assert_eq(model.get_weapon_id(), "plasma_revolver", "an unfitted weapon is refused")
	assert_engine_error("no 'not_made_yet' made for this body")
	_actor("drifter_krix").set_equipment({"weapon": "plasma_revolver"})  # placeholder body: no effect


func test_roster_equipment_merges_by_slot() -> void:
	for c in DrifterRoster.create_default_combatants():
		var weapon := String(DrifterRoster.get_equipment(c).get("weapon", ""))
		if c["faction"] == "player":
			assert_true(DrifterEquipment.STARTER_WEAPONS.has(weapon), "%s starts armed" % c["id"])
		else:
			assert_eq(weapon, "", "outlaws have none")
	var got := DrifterRoster.get_equipment({"id": "drifter_vega", "equipment": {"trinket": "x"}})
	assert_eq(got, {"weapon": "plasma_revolver", "trinket": "x"}, "other slots keep the starting weapon")
	assert_eq(DrifterRoster.STARTING_EQUIPMENT["drifter_vega"].size(), 1, "the defaults are not modified")


func test_swapping_weapons_swaps_clips_and_aim() -> void:
	var actor := _actor()
	var model := actor.get_model()
	var anim := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	model.equip_weapon("coach_shotgun")
	actor.play_attack_lunge()
	assert_eq(anim.assigned_animation, "shotgun_attack")
	assert_eq(model.crt_face.face, &"angry")
	await wait_seconds(0.46)
	var aim := DrifterEquipment.get_barrel_world_direction(model)
	assert_gt(aim.x, 0.95, "shotgun points across the arena (got %s)" % aim)
	model.equip_weapon("plasma_revolver")
	assert_eq(anim.assigned_animation, "idle", "back to the one-handed clips")
	var gun := DrifterEquipment.get_equipped(model)
	model.equip_weapon("plasma_revolver")
	assert_eq(DrifterEquipment.get_equipped(model), gun, "equipping the held weapon changes nothing")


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
		assert_true(got.is_equal_approx(colours["primary"] as Color), "coat follows preset %d" % preset)
	actor.set_active_turn(true)
	assert_eq(body.get_shader_parameter("rim_amount"), 0.75)


func test_targeting_lights_up_the_mystic() -> void:
	var actor := _actor()
	var glow := func() -> float: return actor._model._materials[0].get_shader_parameter("rim_amount")
	actor.set_targeted(true)
	assert_true(actor._target_reticle.visible and actor._ground_lock_ring.visible)
	assert_almost_eq(glow.call(), 0.95, 0.001)
	actor.set_targeted(false)
	assert_false(actor._target_reticle.visible or actor._ground_lock_ring.visible)
	assert_almost_eq(glow.call(), 0.25, 0.001)
