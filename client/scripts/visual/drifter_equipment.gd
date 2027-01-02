class_name DrifterEquipment
extends RefCounted
## Reusable BoneAttachment3D weapon & gear mounting helper for rigged Drifter GLBs.
##
## Expects rigged characters to provide zero-weight `Socket_*` helper bones (such as
## `Socket_RightHand` and `Socket_LeftHand`) and weapon GLBs to be authored with origin at
## the main-hand grip, barrel along Blender `-Y` (Godot `+Z` under glTF +Y Up), top/sights
## along Blender `+Z` (Godot `+Y`), and an optional `Muzzle` Node3D at the barrel tip.
##
## Example:
##   var gun := DrifterEquipment.equip_by_id(yeehaw_model, "plasma_revolver", {
##       "body": Color("8a3c2a"),
##       "plasma": Color("ff9a3c"),
##   })
##   var muzzle_pos := DrifterEquipment.get_muzzle_world_position(yeehaw_model)

const SOCKET_RIGHT_HAND := "Socket_RightHand"
const SOCKET_LEFT_HAND := "Socket_LeftHand"
const MUZZLE_NODE_NAME := "Muzzle"
const ATTACH_PREFIX := "Attach_"
const EQUIPPED_META := &"drifter_equipment_weapon"
const WEAPON_SPEC_META := &"drifter_equipment_spec"

## Canonical socket-local mount transform:
## Rotates glTF weapon (+Z barrel, +Y top, +X left) by 180 deg around Y so the barrel points
## along the forearm axis (bone -Z) and sights point along thumb side (bone +Y).
static func default_mount_transform() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(0.0, PI, 0.0)), Vector3.ZERO)


const STARTER_WEAPONS := {
	"plasma_revolver": {
		"scene": "res://assets/weapons/plasma_revolver/plasma_revolver.glb",
		"palette": "res://assets/weapons/plasma_revolver/plasma_revolver_palette.tres",
		"region_map": "res://assets/weapons/plasma_revolver/T_PlasmaRevolver_Regions.png",
		"socket": SOCKET_RIGHT_HAND,
		"shoot_clip": "shoot_revolver",
		"two_handed": false,
	},
	# The signal_* weapons are sized for Signal Mystic's hands; the others are for ordinary hands
	"signal_revolver": {
		"scene": "res://assets/weapons/signal_revolver/signal_revolver.glb",
		"palette": "res://assets/weapons/signal_revolver/signal_revolver_palette.tres",
		"region_map": "res://assets/weapons/signal_revolver/T_SignalRevolver_Regions.png",
		"socket": SOCKET_RIGHT_HAND,
		"shoot_clip": "attack",
		"two_handed": false,
	},
	"signal_shotgun": {
		"scene": "res://assets/weapons/signal_shotgun/signal_shotgun.glb",
		"palette": "res://assets/weapons/signal_shotgun/signal_shotgun_palette.tres",
		"region_map": "res://assets/weapons/signal_shotgun/T_SignalShotgun_Regions.png",
		"socket": SOCKET_RIGHT_HAND,
		"shoot_clip": "shotgun_attack",
		"clip_prefix": "shotgun_",
		"two_handed": true,
		"forend_node": "WP_SignalShotgun_Forend",
		"forend_rest_z": 0.500,
		"forend_slide_back": 0.085,
		"forend_tube_y": 0.240,
	},
	"coach_shotgun": {
		"scene": "res://assets/weapons/coach_shotgun/coach_shotgun.glb",
		"palette": "res://assets/weapons/coach_shotgun/coach_shotgun_palette.tres",
		"region_map": "res://assets/weapons/coach_shotgun/T_CoachShotgun_Regions.png",
		"socket": SOCKET_RIGHT_HAND,
		"shoot_clip": "shoot_shotgun",
		"two_handed": true,
		"forend_node": "WP_CoachShotgun_Forend",
		"forend_rest_z": 0.365,
		"forend_slide_back": 0.080,
		"forend_tube_y": 0.052,
	},
}


static func find_skeleton(model_root: Node) -> Skeleton3D:
	if model_root == null:
		return null
	if model_root is Skeleton3D:
		return model_root as Skeleton3D
	var skels := model_root.find_children("*", "Skeleton3D", true, false)
	return skels[0] as Skeleton3D if not skels.is_empty() else null


static func get_attachment(model_root: Node, socket_name: String) -> BoneAttachment3D:
	var skel := find_skeleton(model_root)
	if skel == null:
		return null
	var attach_name := ATTACH_PREFIX + socket_name
	return skel.get_node_or_null(attach_name) as BoneAttachment3D


static func get_equipped(model_root: Node, socket_name: String = SOCKET_RIGHT_HAND) -> Node3D:
	var attach := get_attachment(model_root, socket_name)
	if attach == null:
		return null
	for child in attach.get_children():
		if child is Node3D and child.has_meta(EQUIPPED_META):
			return child as Node3D
	return null


static func equip(
	model_root: Node,
	socket_name: String,
	weapon_scene: PackedScene,
	palette: CharacterPalette = null,
	region_map: Texture2D = null,
	local_transform: Transform3D = default_mount_transform()
) -> Node3D:
	if model_root == null or weapon_scene == null:
		push_error("DrifterEquipment.equip: model_root and weapon_scene are required")
		return null
	var skel := find_skeleton(model_root)
	if skel == null:
		push_error("DrifterEquipment.equip: no Skeleton3D under '%s'" % model_root.name)
		return null
	var bone_idx := skel.find_bone(socket_name)
	if bone_idx == -1:
		push_error("DrifterEquipment.equip: socket bone '%s' not found on Skeleton3D" % socket_name)
		return null

	var attach := get_attachment(model_root, socket_name)
	if attach == null:
		attach = BoneAttachment3D.new()
		attach.name = ATTACH_PREFIX + socket_name
		attach.bone_name = socket_name
		skel.add_child(attach)
	else:
		_clear_equipped_children(attach)

	var weapon := weapon_scene.instantiate() as Node3D
	if weapon == null:
		push_error("DrifterEquipment.equip: weapon_scene did not instantiate as Node3D")
		return null
	weapon.set_meta(EQUIPPED_META, true)
	weapon.transform = local_transform
	attach.add_child(weapon)

	if palette != null and region_map != null:
		palette.apply(weapon, region_map)

	return weapon


static func equip_by_id(
	model_root: Node,
	weapon_id: String,
	palette_overrides: Dictionary = {},
	socket_override: String = ""
) -> Node3D:
	if not STARTER_WEAPONS.has(weapon_id):
		push_error("DrifterEquipment.equip_by_id: unknown weapon_id '%s'" % weapon_id)
		return null
	var spec: Dictionary = STARTER_WEAPONS[weapon_id]
	var scene := load(String(spec["scene"])) as PackedScene
	var palette := load(String(spec["palette"])) as CharacterPalette
	var region_map := load(String(spec["region_map"])) as Texture2D
	if palette != null and not palette_overrides.is_empty():
		palette = palette.variant(palette_overrides)
	var socket := socket_override if not socket_override.is_empty() else String(spec["socket"])
	var weapon := equip(model_root, socket, scene, palette, region_map)
	if weapon != null:
		weapon.set_meta(WEAPON_SPEC_META, spec)
	return weapon


static func unequip(model_root: Node, socket_name: String = SOCKET_RIGHT_HAND) -> bool:
	var attach := get_attachment(model_root, socket_name)
	if attach == null:
		return false
	return _clear_equipped_children(attach) > 0


static func get_muzzle_node(weapon_root: Node) -> Node3D:
	if weapon_root == null:
		return null
	var direct := weapon_root.get_node_or_null(MUZZLE_NODE_NAME) as Node3D
	if direct != null:
		return direct
	var found := weapon_root.find_child(MUZZLE_NODE_NAME, true, false) as Node3D
	return found


static func get_muzzle_world_position(
	model_root: Node,
	socket_name: String = SOCKET_RIGHT_HAND
) -> Vector3:
	var weapon := get_equipped(model_root, socket_name)
	if weapon == null:
		return (model_root as Node3D).global_position if model_root is Node3D else Vector3.ZERO
	var muzzle := get_muzzle_node(weapon)
	return muzzle.global_position if muzzle != null else weapon.global_position


static func get_barrel_world_direction(
	model_root: Node,
	socket_name: String = SOCKET_RIGHT_HAND
) -> Vector3:
	var weapon := get_equipped(model_root, socket_name)
	if weapon == null:
		return Vector3.ZERO
	# Weapon GLBs export Blender -Y forward as Godot +Z.
	return weapon.global_transform.basis.z.normalized()


static func get_forend_node(weapon_root: Node, forend_name: String = "") -> Node3D:
	if weapon_root == null:
		return null
	var target_name := forend_name
	if target_name.is_empty() and weapon_root.has_meta(WEAPON_SPEC_META):
		var spec: Dictionary = weapon_root.get_meta(WEAPON_SPEC_META)
		target_name = String(spec.get("forend_node", ""))
	if target_name.is_empty():
		return null
	return weapon_root.find_child(target_name, true, false) as Node3D


## Explicitly position a sliding pump forend: slide_amount 0.0 = locked forward, 1.0 = racked back.
static func set_pump_slide(
	model_root: Node,
	slide_amount: float,
	socket_name: String = SOCKET_RIGHT_HAND
) -> float:
	var weapon := get_equipped(model_root, socket_name)
	if weapon == null or not weapon.has_meta(WEAPON_SPEC_META):
		return 0.0
	var spec: Dictionary = weapon.get_meta(WEAPON_SPEC_META)
	var forend := get_forend_node(weapon)
	if forend == null:
		return 0.0
	var rest_z := float(spec.get("forend_rest_z", forend.position.z))
	var travel := float(spec.get("forend_slide_back", 0.080))
	var clamped := clampf(slide_amount, 0.0, 1.0)
	forend.position.z = rest_z - travel * clamped
	return clamped


## Drive a sliding pump forend directly from the support hand bone (e.g. Socket_LeftHand)
## during any pump-shotgun or reload animation. Call each frame after Skeleton3D updates;
## returns normalized rack ratio 0.0 (locked forward) .. 1.0 (racked full back).
static func sync_pump_forend(
	model_root: Node,
	socket_name: String = SOCKET_RIGHT_HAND,
	support_socket: String = SOCKET_LEFT_HAND,
	grip_radius: float = 0.14
) -> float:
	var weapon := get_equipped(model_root, socket_name)
	if weapon == null or not weapon.has_meta(WEAPON_SPEC_META):
		return 0.0
	var spec: Dictionary = weapon.get_meta(WEAPON_SPEC_META)
	var forend := get_forend_node(weapon)
	if forend == null:
		return 0.0
	var rest_z := float(spec.get("forend_rest_z", 0.365))
	var travel := float(spec.get("forend_slide_back", 0.080))
	var tube_y := float(spec.get("forend_tube_y", 0.052))

	var skel := find_skeleton(model_root)
	if skel == null:
		forend.position.z = rest_z
		return 0.0
	var sup_idx := skel.find_bone(support_socket)
	if sup_idx == -1:
		forend.position.z = rest_z
		return 0.0

	var body := forend.get_parent() as Node3D
	if body == null:
		body = weapon
	var hand_world := skel.global_transform * skel.get_bone_global_pose(sup_idx).origin
	var hand_local := body.global_transform.affine_inverse() * hand_world
	var perp := Vector2(hand_local.x, hand_local.y - tube_y).length()
	if perp < grip_radius:
		forend.position.z = clampf(hand_local.z, rest_z - travel, rest_z)
	else:
		forend.position.z = rest_z
	return clampf((rest_z - forend.position.z) / maxf(travel, 0.0001), 0.0, 1.0)


static func _clear_equipped_children(attach: BoneAttachment3D) -> int:
	var removed := 0
	for child in attach.get_children():
		if child.has_meta(EQUIPPED_META):
			attach.remove_child(child)
			child.queue_free()
			removed += 1
	return removed
