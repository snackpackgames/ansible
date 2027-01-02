class_name SaloonScene
extends SubViewportContainer

## THROWAWAY PROTOTYPE (#115): the Saloon as a lit 3D room behind the Starlight Ink
## scrims. A bar with shelves and a neon sign, round tables, a piano, and Drifters
## around the room: the 3 board candidates stand where they can be looked at, locals
## sit at the tables and a bartender works the bar. The carousel pans the camera to
## the candidate on show. Everything is primitives; placeholder for real set dressing.

const ORIGIN_RIG := {  # stand-in rigs until the Origin models land (#15)
	"Cyber-Drifter": ["human", "drifter_vega"],
	"Signal Mystic": ["vexari", "drifter_syl"],
	"Model Y33-H4W": ["chitinoid", "drifter_krix"],
	"Indemnitor": ["void_raider", "drifter_syl"],
}
# Where the 3 board candidates stand: position, facing (towards the camera side).
const SPOTS := [
	[Vector3(-1.3, 0.0, -2.75), Vector3(0.15, 0.0, 1.0)],  # leaning on the bar
	[Vector3(3.6, 0.0, 1.2), Vector3(-0.55, 0.0, 1.0)],  # by the piano table
	[Vector3(-4.6, 0.0, 2.2), Vector3(0.55, 0.0, 1.0)],  # by the window
]
# Locals: [species, palette id, look, position, facing, seated]
const LOCALS := [
	["human", "drifter_vega", 2, Vector3(1.6, 0.0, -4.35), Vector3(0, 0, 1), false],  # bartender
	["vexari", "drifter_syl", 1, Vector3(2.0, -0.5, -0.5), Vector3(0.1, 0, 1), true],
	["chitinoid", "drifter_krix", 0, Vector3(-4.2, -0.5, -0.95), Vector3(0.3, 0, 1), true],
	["human", "drifter_vega", 1, Vector3(5.0, -0.5, -2.3), Vector3(-0.4, 0, 1), true],
]
# Tables sit off the camera's lines to the candidates, behind them as set dressing.
const TABLES := [Vector3(2.0, 0, 0.2), Vector3(-4.2, 0, -0.2), Vector3(5.0, 0, -1.6)]

## Prototype models version: every Drifter in the room uses one of the models in progress,
## each with its own palette: Model Y33-H4W ("Yeehaw", #120: rigged, idle/victory clips)
## for that Origin, the Signal Mystic (#76/#77: animated CRT face) for the rest. Off: the
## battle stand-in rigs, except Signal Mystic and Model Y33-H4W candidates, who always get
## their new model.
static var new_models: bool = false

var _vp: SubViewport
var _locals: Array = []
var _world: Node3D
var _cam: Camera3D
var _cands: Array = []  # DrifterActor3D per board slot
var _board_ref: Array = []
var _focus_idx: int = -1
var _cam_tw: Tween
var _look: Vector3 = Vector3.ZERO  # where the camera is looking right now
var _shade: ColorRect


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(_vp)
	_world = Node3D.new()
	_vp.add_child(_world)
	_cam = Camera3D.new()
	_cam.fov = 46
	_world.add_child(_cam)
	# Fade-to-dark layer for board refreshes (drawn over the 3D view).
	_shade = ColorRect.new()
	_shade.color = Color(0.03, 0.02, 0.04, 0.0)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	resized.connect(func() -> void: _shade.size = size)


func _ready() -> void:
	_build_room()  # in _ready: DrifterActor3D.setup() needs the actors in the tree


# --- board + camera --------------------------------------------------------------
func set_board(board: Array) -> void:
	if is_same(board, _board_ref) and _cands.size() == board.size():
		return
	_board_ref = board
	for a in _cands:
		if is_instance_valid(a):
			a.queue_free()
	_cands.clear()
	for i in range(board.size()):
		var c: Dictionary = board[i]
		var spot: Array = SPOTS[i % SPOTS.size()]
		if c["origin"] == "Model Y33-H4W":
			_cands.append(_spawn_proto("yeehaw", int(c["look"]) + i, spot[0], spot[1], &""))
		elif new_models or c["origin"] == "Signal Mystic":
			_cands.append(_spawn_proto("mystic", int(c["look"]) + i, spot[0], spot[1], &"neutral"))
		else:
			var rig: Array = ORIGIN_RIG[c["origin"]]
			_cands.append(_spawn(rig[0], DrifterRoster.get_palette_for(rig[1], int(c["look"])), spot[0], spot[1]))
	_focus_idx = -1


func focus(idx: int, animate: bool) -> void:
	for i in range(_cands.size()):
		var a: Node3D = _cands[i]
		if not is_instance_valid(a) or not a.is_inside_tree():
			continue
		if a is ProtoActor:
			(a as ProtoActor).set_focused(i == idx)
		elif (a as DrifterActor3D)._turn_ring != null:
			(a as DrifterActor3D).set_active_turn(i == idx)
	var spot: Array = SPOTS[idx % SPOTS.size()]
	var p: Vector3 = spot[0]
	var f: Vector3 = (spot[1] as Vector3).normalized()
	# Pull back far enough that the room around them reads: bar, tables, locals.
	var to_pos := p + f * 7.2 + Vector3(0, 2.3, 0)
	var to_look := p + Vector3(0, 1.15, 0)
	var first := _focus_idx < 0
	_focus_idx = idx
	if is_instance_valid(_cam_tw):
		_cam_tw.kill()
	if first or not animate or InkKit.reduced_motion:
		_place_cam(to_pos, to_look)
		return
	var from_pos := _cam.position
	var from_look := _look
	_cam_tw = create_tween()
	# Pan along an arc that pulls back a little mid-move, so the room reads as a space.
	_cam_tw.tween_method(func(t: float) -> void:
		var pos := from_pos.lerp(to_pos, t) + Vector3(0, 0.5, 2.0) * sin(t * PI)
		_place_cam(pos, from_look.lerp(to_look, t))
	, 0.0, 1.0, 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _place_cam(pos: Vector3, look: Vector3) -> void:
	_cam.position = pos
	_look = look
	_cam.look_at(look, Vector3.UP)


## Darken the room (0 = clear, 1 = near black) for the board refresh beat.
func shade(to: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(_shade, "color:a", 0.92 * to, dur).set_trans(Tween.TRANS_CUBIC)


func _spawn(species: String, palette: Dictionary, pos: Vector3, facing: Vector3) -> DrifterActor3D:
	var a := DrifterActor3D.new()
	_world.add_child(a)
	a.setup({"id": "saloon_%d" % _world.get_child_count(), "species": species, "faction": "player", "slot_index": _world.get_child_count() % 5}, palette, pos)
	# The rig faces +X; turn the whole actor towards `facing`.
	a.rotation.y = atan2(-facing.z, facing.x)
	return a


# --- room ------------------------------------------------------------------------
func _mat(col: Color, emissive: float = 0.0, rough: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if emissive > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emissive
	return m


func _box(size: Vector3, pos: Vector3, m: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	mi.rotation.y = rot_y
	_world.add_child(mi)
	return mi


func _cyl(r_top: float, r_bot: float, h: float, pos: Vector3, m: Material, segs: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.position = pos
	_world.add_child(mi)
	return mi


func _light(pos: Vector3, col: Color, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	_world.add_child(l)


func _build_room() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.03, 0.05)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.42, 0.30, 0.34)
	env.environment.ambient_light_energy = 0.55
	_world.add_child(env)

	var plank := _mat(Color(0.30, 0.17, 0.10))
	var plank_dark := _mat(Color(0.20, 0.11, 0.07))
	var wall := _mat(Color(0.26, 0.13, 0.12))
	var trim := _mat(Color(0.14, 0.07, 0.06))
	var brass := _mat(Color(0.80, 0.60, 0.28), 0.0, 0.4)

	# Floor, with plank seams
	_box(Vector3(16, 0.1, 12), Vector3(0, -0.05, 0), plank)
	for i in range(-7, 8):
		_box(Vector3(0.04, 0.012, 12), Vector3(i * 1.05, 0.006, 0), plank_dark)
	# Walls: back, left, right; wainscot trim
	_box(Vector3(16, 6, 0.2), Vector3(0, 3, -5.6), wall)
	_box(Vector3(0.2, 6, 12), Vector3(-7.6, 3, 0), wall)
	_box(Vector3(0.2, 6, 12), Vector3(7.6, 3, 0), wall)
	_box(Vector3(16, 1.0, 0.08), Vector3(0, 0.5, -5.48), trim)
	_box(Vector3(0.08, 1.0, 12), Vector3(-7.48, 0.5, 0), trim)
	_box(Vector3(0.08, 1.0, 12), Vector3(7.48, 0.5, 0), trim)
	# Ceiling beams
	for z in [-3.5, -0.5, 2.5]:
		_box(Vector3(16, 0.25, 0.3), Vector3(0, 4.2, z), trim)

	# Window on the left wall: the dusk outside
	_box(Vector3(0.06, 1.6, 2.4), Vector3(-7.45, 2.1, 1.6), _mat(Color(0.95, 0.45, 0.30), 1.4))
	_box(Vector3(0.1, 0.08, 2.5), Vector3(-7.4, 2.1, 1.6), trim)
	_box(Vector3(0.1, 1.7, 0.08), Vector3(-7.4, 2.1, 1.6), trim)
	_light(Vector3(-6.4, 2.2, 1.6), Color(1.0, 0.55, 0.35), 1.4, 6.0)

	# Bar: counter, brass rail, back shelves with bottles, neon sign
	_box(Vector3(7.5, 1.1, 0.7), Vector3(0.4, 0.55, -3.65), _mat(Color(0.24, 0.12, 0.07)))
	_box(Vector3(7.7, 0.08, 0.9), Vector3(0.4, 1.12, -3.65), _mat(Color(0.36, 0.20, 0.11), 0.0, 0.5))
	_box(Vector3(7.5, 0.05, 0.05), Vector3(0.4, 0.22, -3.25), brass)
	for y in [1.5, 2.1, 2.7]:
		_box(Vector3(6.5, 0.06, 0.4), Vector3(0.4, y, -5.3), trim)
	var rng := RandomNumberGenerator.new()
	rng.seed = 115
	var glass := [Color(0.25, 0.55, 0.30), Color(0.55, 0.30, 0.12), Color(0.30, 0.25, 0.55), Color(0.70, 0.62, 0.40)]
	for y in [1.5, 2.1, 2.7]:
		var x := -2.7
		while x < 3.5:
			var h := rng.randf_range(0.22, 0.38)
			_cyl(0.05, 0.07, h, Vector3(x, y + 0.03 + h * 0.5, -5.25), _mat(glass[rng.randi_range(0, 3)], 0.25, 0.2), 6)
			x += rng.randf_range(0.18, 0.34)
	var sign := Label3D.new()
	sign.text = "SALOON"
	sign.font_size = 110
	sign.pixel_size = 0.006
	sign.modulate = Color(0.22, 0.94, 1.0)
	sign.outline_size = 0
	sign.shaded = false
	sign.position = Vector3(0.4, 3.55, -5.45)
	_world.add_child(sign)
	_light(Vector3(0.4, 3.4, -4.6), Color(0.25, 0.9, 1.0), 1.2, 5.0)
	_box(Vector3(5.6, 0.04, 0.04), Vector3(0.4, 3.0, -5.45), _mat(Color(1.0, 0.35, 0.62), 2.0))  # pink neon underline

	# Bar stools
	for x in [-2.4, -1.4, 0.4, 2.2]:
		_cyl(0.24, 0.24, 0.08, Vector3(x, 0.78, -2.95), _mat(Color(0.45, 0.12, 0.12)))
		_cyl(0.04, 0.06, 0.76, Vector3(x, 0.38, -2.95), brass, 6)

	# Round tables with chairs and a hanging lamp each
	for t in TABLES:
		_cyl(0.75, 0.75, 0.08, t + Vector3(0, 0.78, 0), _mat(Color(0.34, 0.19, 0.10), 0.0, 0.6), 14)
		_cyl(0.07, 0.09, 0.76, t + Vector3(0, 0.38, 0), trim, 6)
		for a in [0.3, 2.4, 4.4]:
			var cp: Vector3 = t + Vector3(cos(a) * 1.05, 0, sin(a) * 1.05)
			_box(Vector3(0.45, 0.06, 0.45), cp + Vector3(0, 0.46, 0), plank_dark, -a)
			_box(Vector3(0.06, 0.55, 0.45), cp + Vector3(cos(a) * 0.22, 0.75, sin(a) * 0.22), plank_dark, -a)
		_cyl(0.18, 0.3, 0.2, t + Vector3(0, 3.0, 0), _mat(Color(1.0, 0.78, 0.45), 1.6), 8)
		_light(t + Vector3(0, 2.7, 0), Color(1.0, 0.72, 0.42), 1.6, 5.5)
		_cyl(0.06, 0.08, 0.2, t + Vector3(0.2, 0.92, 0.1), _mat(Color(0.70, 0.62, 0.40), 0.3, 0.2), 6)  # a glass

	# Piano against the right wall
	_box(Vector3(0.9, 1.4, 2.0), Vector3(6.9, 0.7, -3.2), _mat(Color(0.12, 0.06, 0.05), 0.0, 0.4))
	_box(Vector3(0.35, 0.05, 1.7), Vector3(6.35, 0.95, -3.2), _mat(Color(0.92, 0.90, 0.84)))
	# Swinging doors glow on the right wall
	_box(Vector3(0.06, 2.2, 1.6), Vector3(7.45, 1.4, 2.6), _mat(Color(0.95, 0.55, 0.32), 0.9))
	_box(Vector3(0.12, 1.1, 0.7), Vector3(7.35, 1.3, 2.25), plank)
	_box(Vector3(0.12, 1.1, 0.7), Vector3(7.35, 1.3, 2.95), plank)

	_spawn_locals()


## Switch between stand-in rigs and the prototype models (rebuilds every Drifter).
func set_new_models(on: bool) -> void:
	if on == new_models and not _locals.is_empty():
		return
	new_models = on
	_spawn_locals()
	var b := _board_ref
	_board_ref = []
	set_board(b)


func _spawn_locals() -> void:
	for a in _locals:
		if is_instance_valid(a):
			a.queue_free()
	_locals.clear()
	# Bartender and one regular are Yeehaws; the other two regulars are Mystics.
	var kinds := ["yeehaw", "mystic", "yeehaw", "mystic"]
	var faces := [&"", &"cat", &"", &"smile"]
	for i in range(LOCALS.size()):
		var l: Array = LOCALS[i]
		if new_models:
			_locals.append(_spawn_proto(kinds[i], 3 + i, l[3] + (Vector3(0, -0.1, 0) if l[5] else Vector3.ZERO), l[4], faces[i]))
		else:
			_locals.append(_spawn(l[0], DrifterRoster.get_palette_for(l[1], l[2]), l[3], l[4]))


func _spawn_proto(kind: String, look: int, pos: Vector3, facing: Vector3, face: StringName) -> ProtoActor:
	var a := ProtoActor.new(kind, look, face)
	_world.add_child(a)
	a.position = pos
	a.home = pos
	# The GLB faces +Z (A-pose arms along X, pack on its back at -Z).
	a.rotation.y = atan2(facing.x, facing.z)
	return a


# ============================================================================
# Prototype models in the saloon: Signal Mystic (palette + CRT face, no rig yet) and
# Model Y33-H4W "Yeehaw" (palette + skinned clips). Both GLBs face +Z.
# ============================================================================
class ProtoActor extends Node3D:
	const MYSTIC := "res://assets/characters/signal_mystic/"
	const YEEHAW := "res://assets/characters/model_y33_h4w/"
	static var _cache := {}  # kind -> {scene, regions, palettes, faces}

	var home := Vector3.ZERO
	var kind := ""
	var _t := 0.0
	var _crt: CrtFace
	var _anim: AnimationPlayer
	var _ring: MeshInstance3D
	var _key: OmniLight3D
	var _idle_face: StringName

	static func _assets(k: String) -> Dictionary:
		if _cache.has(k):
			return _cache[k]
		var d := {}
		if k == "mystic":
			var base: CharacterPalette = load(MYSTIC + "signal_mystic_palette.tres")
			d = {
				"scene": load(MYSTIC + "signal_mystic.glb"),
				"regions": load(MYSTIC + "T_SignalMystic_Regions.png"),
				"trim": load(MYSTIC + "T_SignalMystic_Trim.png"),
				"faces": CrtFace.load_faces(MYSTIC, "T_SignalMystic_FaceMask_"),
				"palettes": [
					base,
					load(MYSTIC + "palettes/dust_storm.tres"),
					load(MYSTIC + "palettes/night_rider.tres"),
					base.variant({"coat": Color("6b2f3a"), "trim_outer": Color("ffb347"), "screen": Color("ffcf6b")}),
					base.variant({"coat": Color("2f4d5c"), "trim_outer": Color("e8e2cf"), "bandana": Color("9c2f2f")}),
					base.variant({"coat": Color("4a5a2e"), "trim_outer": Color("d9a441"), "screen": Color("7cf5a8")}),
					base.variant({"coat": Color("1e1b24"), "trim_outer": Color("ff5fa2"), "screen": Color("ff7ac8")}),
				],
			}
		else:
			var base: CharacterPalette = load(YEEHAW + "model_y33_h4w_palette.tres")
			d = {
				"scene": load(YEEHAW + "model_y33_h4w.glb"),
				"regions": load(YEEHAW + "T_ModelY33H4W_Regions.png"),
				"faces": {},
				"palettes": [
					base,
					base.variant({"armor": Color("2c6e8f"), "helmet": Color("2c6e8f"), "pack": Color("2c6e8f"), "boots": Color("2c6e8f"), "horns": Color("e8e2cf"), "optics": Color("ffcf6b")}),
					# Recolours toward warm hues lose their red on this model (red → dark green,
					# cream → mint), so the crowd sticks to hues that survive. Finding for #120.
					base.variant({"armor": Color("b8bcc2"), "helmet": Color("b8bcc2"), "pack": Color("5c6670"), "boots": Color("3a4048"), "horns": Color("d9a441"), "optics": Color("7cf5a8")}),
					base.variant({"armor": Color("d9c9a3"), "helmet": Color("d9c9a3"), "pack": Color("6b5a3a"), "boots": Color("6b5a3a"), "horns": Color("6b5a3a"), "optics": Color("ff5fa2")}),
				],
			}
		_cache[k] = d
		return d

	func _init(k: String, look: int, idle_face: StringName) -> void:
		kind = k
		_idle_face = idle_face
		_t = float(look) * 0.9
		var d := _assets(k)
		var model: Node3D = (d["scene"] as PackedScene).instantiate()
		model.scale = Vector3.ONE * 0.9  # ~1.9 m tall, like the stand-ins
		add_child(model)
		var pal: CharacterPalette = d["palettes"][posmod(look, d["palettes"].size())]
		pal.apply(model, d["regions"], d.get("trim"))
		if not (d["faces"] as Dictionary).is_empty():
			_crt = CrtFace.install(model, d["faces"], pal)
			if _crt:
				_crt.set_face(idle_face)
		_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if _anim:
			_anim.animation_finished.connect(func(_n): _anim.play("idle", 0.25))
			_anim.play("idle")
			_anim.seek(fmod(_t, maxf(_anim.current_animation_length, 0.01)), true)  # out of step
		var torus := TorusMesh.new()
		torus.inner_radius = 0.62
		torus.outer_radius = 0.74
		torus.rings = 16
		torus.ring_segments = 8
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = Color(0.22, 0.96, 1.0)
		_ring = MeshInstance3D.new()
		_ring.mesh = torus
		_ring.material_override = rm
		_ring.position.y = 0.04
		_ring.visible = false
		add_child(_ring)
		# Soft key light from the camera side while on show, so the model reads against the room.
		_key = OmniLight3D.new()
		_key.light_color = Color(1.0, 0.9, 0.78)
		_key.light_energy = 1.4
		_key.omni_range = 4.5
		_key.position = Vector3(0.6, 2.4, 1.8)
		_key.visible = false
		add_child(_key)

	## On show: ring on, plus a reaction (Mystic grins; Yeehaw plays its victory clip).
	func set_focused(on: bool) -> void:
		var was := _ring.visible
		_ring.visible = on
		_key.visible = on
		if _crt:
			_crt.change_to(&"grin" if on else _idle_face)
		if _anim and on and not was and not InkKit.reduced_motion and _anim.has_animation("victory"):
			_anim.play("victory", 0.2)

	func _process(delta: float) -> void:
		_t += delta
		# The Mystic has no rig in the repo yet (#100's skinned export): breathe and sway.
		if _anim == null and not InkKit.reduced_motion:
			position = home + Vector3(0, sin(_t * 2.2) * 0.02, 0)
			rotation.z = sin(_t * 1.3) * 0.025
		if _ring.visible:
			_ring.rotation.y += delta * 1.8
