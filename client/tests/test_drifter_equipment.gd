extends GutTest

## Verification of starter PS1 weapon GLBs (plasma_revolver, coach_shotgun),
## lossless 5-region CharacterPalette maps, and DrifterEquipment BoneAttachment3D mounting
## on Model Y33-H4W's Socket_RightHand across animated shooting clips.

const YEEHAW_GLB := "res://assets/characters/model_y33_h4w/model_y33_h4w.glb"


func _image(tex: Texture2D) -> Image:
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	return img


func _instantiate_yeehaw() -> Node3D:
	var scene := load(YEEHAW_GLB) as PackedScene
	assert_not_null(scene, "model_y33_h4w.glb loads")
	var inst := scene.instantiate() as Node3D
	add_child_autofree(inst)
	return inst


func test_starter_weapon_assets_palettes_and_muzzles() -> void:
	var expected_meshes := {
		"plasma_revolver": ["WP_PlasmaRevolver"],
		"coach_shotgun": ["WP_CoachShotgun", "WP_CoachShotgun_Forend"],
	}
	for weapon_id in expected_meshes:
		var spec: Dictionary = DrifterEquipment.STARTER_WEAPONS[weapon_id]
		var scene := load(String(spec["scene"])) as PackedScene
		assert_not_null(scene, "%s GLB loads as PackedScene" % weapon_id)
		var inst := scene.instantiate() as Node3D
		add_child_autofree(inst)

		var meshes := inst.find_children("*", "MeshInstance3D", true, false)
		var mesh_names := []
		for m in meshes:
			mesh_names.append(String(m.name))
		mesh_names.sort()
		var exp_sorted: Array = expected_meshes[weapon_id].duplicate()
		exp_sorted.sort()
		assert_eq(mesh_names, exp_sorted, "%s mesh objects match expected" % weapon_id)

		var muzzle := DrifterEquipment.get_muzzle_node(inst)
		assert_not_null(muzzle, "%s exports Muzzle node" % weapon_id)
		assert_gt(muzzle.position.z, 0.30, "%s Muzzle sits forward along +Z barrel axis" % weapon_id)
		assert_gt(muzzle.position.y, 0.05, "%s Muzzle sits above grip along +Y" % weapon_id)

		var pal := load(String(spec["palette"])) as CharacterPalette
		assert_not_null(pal, "%s palette loads as CharacterPalette" % weapon_id)
		assert_eq(pal.region_names.size(), 5, "%s has 5 shared weapon regions" % weapon_id)
		assert_eq(pal.colors, pal.reference, "%s reference palette matches painted look" % weapon_id)
		for idx in range(5):
			assert_eq(pal.index_of(["fixed", "body", "grip", "trim", "plasma"][idx]), idx)

		var region_tex := load(String(spec["region_map"])) as Texture2D
		assert_not_null(region_tex, "%s region map loads" % weapon_id)
		var img := _image(region_tex)
		var found := {}
		for y in img.get_height():
			for x in img.get_width():
				var id := roundi(img.get_pixel(x, y).r * 255.0)
				if not found.has(id):
					found[id] = true
		for id in found:
			assert_lt(int(id), 5, "%s region ID %d is uncorrupted (lossless)" % [weapon_id, int(id)])
		for id in range(5):
			assert_true(found.has(id), "%s lossless region map contains region %d" % [weapon_id, id])

		var mats := pal.apply(inst, region_tex)
		assert_eq(mats.size(), exp_sorted.size(), "%s surfaces switched to CharacterPalette shader" % weapon_id)
		for mat in mats:
			assert_eq(mat.shader, CharacterPalette.SHADER)
			assert_not_null(mat.get_shader_parameter("albedo_tex"))
			assert_not_null(mat.get_shader_parameter("emission_tex"))


func test_equip_swap_recolor_and_unequip_on_yeehaw() -> void:
	var model := _instantiate_yeehaw()
	var rev := DrifterEquipment.equip_by_id(model, "plasma_revolver", {
		"body": Color("8a3c2a"),
		"plasma": Color("ff9a3c"),
	})
	assert_not_null(rev, "plasma_revolver equips onto Socket_RightHand")
	assert_eq(DrifterEquipment.get_equipped(model, DrifterEquipment.SOCKET_RIGHT_HAND), rev)

	var attach := DrifterEquipment.get_attachment(model, DrifterEquipment.SOCKET_RIGHT_HAND)
	assert_not_null(attach, "BoneAttachment3D created on Skeleton3D")
	assert_eq(attach.bone_name, DrifterEquipment.SOCKET_RIGHT_HAND)
	assert_eq(attach.get_child_count(), 1, "one weapon child mounted")

	# Verify live recolor applied
	var rev_mesh := rev.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var rev_mat := rev_mesh.get_surface_override_material(0) as ShaderMaterial
	assert_not_null(rev_mat, "equipped revolver uses CharacterPalette ShaderMaterial")
	assert_eq(rev_mat.shader, CharacterPalette.SHADER)

	# Swap cleanly to coach_shotgun on the same socket
	var sg := DrifterEquipment.equip_by_id(model, "coach_shotgun")
	assert_not_null(sg, "coach_shotgun swaps cleanly onto Socket_RightHand")
	assert_eq(DrifterEquipment.get_equipped(model, DrifterEquipment.SOCKET_RIGHT_HAND), sg)
	assert_eq(attach.get_child_count(), 1, "old weapon removed before mounting new one")

	# Unequip cleans up cleanly
	assert_true(DrifterEquipment.unequip(model, DrifterEquipment.SOCKET_RIGHT_HAND))
	assert_null(DrifterEquipment.get_equipped(model, DrifterEquipment.SOCKET_RIGHT_HAND))
	assert_eq(attach.get_child_count(), 0, "socket empty after unequip")
	assert_false(DrifterEquipment.unequip(model, DrifterEquipment.SOCKET_RIGHT_HAND))
	await wait_process_frames(1)


func test_mounted_weapons_aim_forward_and_track_animated_muzzle() -> void:
	var model := _instantiate_yeehaw()
	var skel := DrifterEquipment.find_skeleton(model)
	var anim_player := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer

	# 1) Plasma Revolver during shoot_revolver aim hold (frame 13 -> t = 12/24 = 0.50 s)
	var rev := DrifterEquipment.equip_by_id(model, "plasma_revolver")
	assert_not_null(rev)
	var attach := DrifterEquipment.get_attachment(model, DrifterEquipment.SOCKET_RIGHT_HAND)

	anim_player.play("shoot_revolver")
	anim_player.seek(0.0, true)
	skel.force_update_all_bone_transforms()
	attach.on_skeleton_update()
	var muzzle_guard := DrifterEquipment.get_muzzle_world_position(model)

	anim_player.seek(12.0 / 24.0, true)
	skel.force_update_all_bone_transforms()
	attach.on_skeleton_update()
	var muzzle_aim := DrifterEquipment.get_muzzle_world_position(model)
	var rev_barrel := DrifterEquipment.get_barrel_world_direction(model)
	var rev_up := rev.global_transform.basis.y.normalized()

	assert_gt(muzzle_aim.distance_to(muzzle_guard), 0.35, "revolver muzzle moves significantly from guard to aim")
	# Model faces +Z in Godot (Blender -Y exported via glTF +Y Up)
	assert_gt(rev_barrel.z, 0.95, "revolver barrel aims straight forward (+Z) during aim hold (got %s)" % rev_barrel)
	assert_lt(absf(rev_barrel.y), 0.18, "revolver barrel is level during aim hold (got %s)" % rev_barrel)
	assert_gt(rev_up.y, 0.90, "revolver sights stay upright (+Y) during aim hold (got %s)" % rev_up)

	# 2) Coach Shotgun during shoot_shotgun aim (frame 11 -> t = 10/24 s) and recoil (frame 19 -> t = 18/24 s)
	var sg := DrifterEquipment.equip_by_id(model, "coach_shotgun")
	assert_not_null(sg)
	anim_player.play("shoot_shotgun")
	anim_player.seek(10.0 / 24.0, true)
	skel.force_update_all_bone_transforms()
	attach.on_skeleton_update()
	var sg_barrel_aim := DrifterEquipment.get_barrel_world_direction(model)
	var sg_up_aim := sg.global_transform.basis.y.normalized()
	var sg_muzzle_aim := DrifterEquipment.get_muzzle_world_position(model)

	assert_gt(sg_barrel_aim.z, 0.95, "shotgun barrel aims straight forward (+Z) during aim (got %s)" % sg_barrel_aim)
	assert_lt(absf(sg_barrel_aim.y), 0.20, "shotgun barrel is level during aim (got %s)" % sg_barrel_aim)
	assert_gt(sg_up_aim.y, 0.90, "shotgun stays upright (+Y) during aim (got %s)" % sg_up_aim)

	# Check left hand sits near the shotgun's sliding pump forend (rest local (0, 0.052, 0.365))
	var forend := DrifterEquipment.get_forend_node(sg)
	assert_not_null(forend, "coach_shotgun exposes WP_CoachShotgun_Forend node")
	assert_almost_eq(forend.position.z, 0.365, 0.005, "forend starts locked forward at z=0.365")

	var l_idx := skel.find_bone(DrifterEquipment.SOCKET_LEFT_HAND)
	var l_hand_w := skel.global_transform * skel.get_bone_global_pose(l_idx).origin
	var forend_w := forend.global_position
	assert_lt(
		l_hand_w.distance_to(forend_w), 0.08,
		"Socket_LeftHand sits right on shotgun pump forend in Godot (dist=%.3f m)" % l_hand_w.distance_to(forend_w)
	)

	# Recoil kicks muzzle upward (+Y)
	anim_player.seek(18.0 / 24.0, true)
	skel.force_update_all_bone_transforms()
	attach.on_skeleton_update()
	var sg_muzzle_recoil := DrifterEquipment.get_muzzle_world_position(model)
	var sg_barrel_recoil := DrifterEquipment.get_barrel_world_direction(model)
	assert_gt(sg_barrel_recoil.y, sg_barrel_aim.y + 0.30, "shotgun recoil kicks barrel upward")
	assert_gt(sg_muzzle_recoil.y, sg_muzzle_aim.y + 0.20, "shotgun muzzle rises on recoil")

	# Verify sliding pump forend tracks Socket_LeftHand across guard -> aim -> rack back -> rack forward
	anim_player.seek(0.0, true)  # guard: left hand off gun -> stays locked forward
	skel.force_update_all_bone_transforms()
	attach.on_skeleton_update()
	assert_almost_eq(DrifterEquipment.sync_pump_forend(model), 0.0, 0.01, "forend stays locked forward at guard")
	assert_almost_eq(forend.position.z, 0.365, 0.005)

	anim_player.seek(26.0 / 24.0, true)  # frame 27: pump rack BACK
	skel.force_update_all_bone_transforms()
	attach.on_skeleton_update()
	var rack_back := DrifterEquipment.sync_pump_forend(model)
	assert_gt(rack_back, 0.75, "pump forend slides back cleanly during rack-back (got %.2f)" % rack_back)
	assert_lt(forend.position.z, 0.305, "forend z moves back toward receiver (got %.3f)" % forend.position.z)

	anim_player.seek(30.0 / 24.0, true)  # frame 31: pump rack FORWARD
	skel.force_update_all_bone_transforms()
	attach.on_skeleton_update()
	var rack_fwd := DrifterEquipment.sync_pump_forend(model)
	assert_lt(rack_fwd, 0.15, "pump forend snaps back forward into battery (got %.2f)" % rack_fwd)
	assert_gt(forend.position.z, 0.350, "forend z returns to locked-forward position (got %.3f)" % forend.position.z)

	# Verify direct scalar API as well (0..1)
	DrifterEquipment.set_pump_slide(model, 1.0)
	assert_almost_eq(forend.position.z, 0.285, 0.002, "set_pump_slide(1.0) hits exact full-back stop")
	DrifterEquipment.set_pump_slide(model, 0.0)
	assert_almost_eq(forend.position.z, 0.365, 0.002, "set_pump_slide(0.0) returns to battery")
	await wait_process_frames(1)
