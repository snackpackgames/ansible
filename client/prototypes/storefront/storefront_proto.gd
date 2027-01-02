extends Control

## THROWAWAY PROTOTYPE (#115): Saloon Beacon flow + Trading Post + Season + Spending,
## built only from the C2 Starlight Ink Scrim kit (#31). Questions it answers:
## do the #108/#110/#111/#113/#114 rules read clearly on mobile + web, in the locked style?
##
## Run:   godot --path client res://prototypes/storefront/StorefrontProto.tscn
## Demo:  ... -- --storefront-demo [--auto-quit]
## Shots: ... -- --storefront-shots --shot-dir=/abs/dir
## Keys:  F2 prototype controls · 1-4 screens · P platform · M minor · A accent
##        R reduced motion · H high contrast · T text scale

const SCREENS := ["saloon", "trading", "season", "spending"]
const SCREEN_LABELS := {"saloon": "Saloon", "trading": "Trading Post", "season": "Season", "spending": "Spending"}
const SCREEN_SHORT := {"saloon": "Saloon", "trading": "Shop", "season": "Season", "spending": "Spend"}
const TRY_ON_PALETTES := {
	"base": {"primary": Color(0.76, 0.24, 0.14), "accent": Color(0.18, 0.94, 1.0), "skin": Color(0.84, 0.65, 0.52), "emissive": Color(1.0, 0.72, 0.22)},
	"dust": {"primary": Color(0.62, 0.48, 0.30), "accent": Color(0.55, 0.20, 0.14), "skin": Color(0.84, 0.65, 0.52), "emissive": Color(1.0, 0.78, 0.40)},
	"brass": {"primary": Color(0.20, 0.17, 0.16), "accent": Color(0.86, 0.66, 0.30), "skin": Color(0.84, 0.65, 0.52), "emissive": Color(1.0, 0.80, 0.35)},
	"neon": {"primary": Color(0.12, 0.12, 0.22), "accent": Color(1.0, 0.30, 0.62), "skin": Color(0.84, 0.65, 0.52), "emissive": Color(0.25, 0.95, 1.0)},
	"marshal": {"primary": Color(0.85, 0.82, 0.74), "accent": Color(0.30, 0.22, 0.16), "skin": Color(0.84, 0.65, 0.52), "emissive": Color(1.0, 0.86, 0.45)},
}

var be := MockStoreBackend.new()
var screen: String = "saloon"
var sel_item: String = "pack_neon_saloon"
var compact_detail: bool = false
var try_on_after: bool = true
var carousel_idx: int = 0  # Saloon: which candidate is on show
var carousel_dir: int = 0  # slide direction of the next render (0 = none)
var toast_text: String = ""

var compact: bool = false
var _backdrop: Control
var _saloon3d: SaloonScene  # persistent 3D room behind the Saloon screen
var _ui: Control  # rebuilt
var _modal_layer: Control
var _modal: Control
var _proto: Control
var _proto_visible: bool = false
var _btn: Dictionary = {}  # named controls for the demo driver
var _try_on_actor: Node3D
var _spin: Array = []  # [pivot, rad/s] turntables, cleared on every render
var _resize_pending: bool = false
var _demo: StorefrontDemo  # held so the driver's coroutine is not freed mid-await


func _ready() -> void:
	# Treat window pixels as dp so the layout tier follows the real device size.
	# (The project's canvas_items stretch from a 1280x720 base turns a 932x430 phone
	# into a 1560x720 canvas: Compact never triggers and 48dp targets shrink to ~29px.
	# Finding for #84 ResponsiveLayout.)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop = Backdrop.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	if OS.get_cmdline_user_args().has("--new-models"):
		SaloonScene.new_models = true
	_saloon3d = SaloonScene.new()
	_saloon3d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_saloon3d.gui_input.connect(_on_carousel_input)
	add_child(_saloon3d)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_modal_layer = Control.new()
	_modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_modal_layer)
	_proto = Control.new()
	_proto.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_proto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_proto)
	get_viewport().size_changed.connect(func() -> void:
		if not _resize_pending:
			_resize_pending = true
			await get_tree().process_frame
			_resize_pending = false
			render(false)
	)
	render(true)
	var args := OS.get_cmdline_user_args()
	if args.has("--storefront-demo"):
		_demo = StorefrontDemo.new()
		_demo.run(self, args.has("--auto-quit"))
	elif args.has("--storefront-shots"):
		var dir := "user://shots"
		for a in args:
			if a.begins_with("--shot-dir="):
				dir = a.substr(11)
		_demo = StorefrontDemo.new()
		_demo.shots(self, dir)


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_F2:
			_proto_visible = not _proto_visible
			_render_proto()
		KEY_1, KEY_2, KEY_3, KEY_4:
			go(SCREENS[k.keycode - KEY_1])
		KEY_P:
			cycle_platform()
		KEY_M:
			toggle_minor()
		KEY_A:
			cycle_accent()
		KEY_R:
			InkKit.reduced_motion = not InkKit.reduced_motion
			render(false)
		KEY_H:
			InkKit.high_contrast = not InkKit.high_contrast
			render(false)
		KEY_T:
			cycle_text_scale()
		KEY_C:
			toggle_new_models()
		KEY_ESCAPE:
			close_modal()
		KEY_LEFT, KEY_RIGHT:
			if screen == "saloon" and _modal == null:
				step_carousel(-1 if k.keycode == KEY_LEFT else 1)


# ============================================================================
# Settings / prototype toggles
# ============================================================================
func toggle_new_models() -> void:
	_saloon3d.set_new_models(not SaloonScene.new_models)
	_saloon3d.focus(posmod(carousel_idx, be.board.size()), false)
	render(false)


func cycle_platform() -> void:
	be.platform = MockStoreBackend.PLATFORMS[(MockStoreBackend.PLATFORMS.find(be.platform) + 1) % 4]
	render(false)


func toggle_minor() -> void:
	be.set_age_band("adult" if be.age_band == "minor" else "minor")
	render(false)


func cycle_accent() -> void:
	InkKit.accent_idx = (InkKit.accent_idx + 1) % InkKit.ACCENT_PRESETS.size()
	render(false)


func cycle_text_scale() -> void:
	InkKit.text_scale = {1.0: 1.15, 1.15: 1.30}.get(InkKit.text_scale, 1.0)
	render(false)


func go(s: String) -> void:
	if s == screen:
		return
	screen = s
	compact_detail = false
	close_modal()
	render(true)


# ============================================================================
# Layout
# ============================================================================
func render(animate: bool) -> void:
	var vp := get_viewport_rect().size
	compact = vp.x < 1000.0 or vp.y < 520.0
	for c in _ui.get_children():
		c.queue_free()
	_btn.clear()
	_try_on_actor = null
	_spin.clear()
	var top_h := 52.0 if compact else 60.0
	var rail_w := 56.0 if compact else 180.0
	var gap := 8.0 if compact else 14.0

	var top := _top_bar()
	_ui.add_child(top)
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = top_h
	top.offset_left = 0
	top.offset_right = 0

	var rail := _nav_rail()
	_ui.add_child(rail)
	rail.anchor_bottom = 1.0
	rail.offset_top = top_h + gap
	rail.offset_left = gap * 0.5
	rail.offset_right = gap * 0.5 + rail_w
	rail.offset_bottom = -gap

	var stage := Control.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(stage)
	stage.anchor_right = 1.0
	stage.anchor_bottom = 1.0
	stage.offset_left = rail_w + gap * 1.5
	stage.offset_top = top_h + gap
	stage.offset_right = -gap
	stage.offset_bottom = -gap

	_saloon3d.visible = screen == "saloon"
	if screen == "saloon":
		_saloon3d.set_board(be.board)
		_saloon3d.focus(posmod(carousel_idx, be.board.size()), true)
	var body: Control
	match screen:
		"saloon":
			body = _saloon()
		"trading":
			body = _trading()
		"season":
			body = _season()
		_:
			body = _spending()
	stage.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if animate:
		InkKit.slide_in(body, 40.0)
	if toast_text != "":
		_show_toast(toast_text)
	_render_proto()


func _top_bar() -> Control:
	var p := InkKit.InkPanel.new(16 if not compact else 10, 6, 3.0)
	var h := InkKit.hbox(18 if not compact else 10)
	h.alignment = BoxContainer.ALIGNMENT_BEGIN
	p.add_child(h)
	h.add_child(InkKit.SheriffStar.new(24))
	if not compact:
		var t := InkKit.label("ANSIBLE OUTPOST", 15)
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(t)
		h.add_child(_stat("Scrap", str(be.scrap)))
		h.add_child(_stat("Intel", str(be.intel)))
	h.add_child(_stat("Beacons", str(be.beacons)))
	h.add_child(_stat("Tuned", str(be.beacons_tuned)))
	h.add_child(InkKit.spacer())
	var lim := be.effective_limit()
	var spend := "This month  %s" % MockStoreBackend.usd(be.spend_this_month())
	if lim >= 0.0:
		spend += "  of  %s" % MockStoreBackend.usd(lim)
	var sb := InkKit.Btn.new(spend, false)
	sb.custom_minimum_size.y = 44
	sb.tapped.connect(func() -> void: go("spending"))
	_btn["top_spend"] = sb
	h.add_child(sb)
	return p


func _stat(k: String, v: String) -> Control:
	var h := InkKit.hbox(6)
	var a := InkKit.label(k.to_upper(), 11, InkKit.COL_MUTED)
	a.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var b := InkKit.label(v, 15)
	b.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(a)
	h.add_child(b)
	return h


func _nav_rail() -> Control:
	var p := InkKit.InkPanel.new(4 if compact else 8, 10, 4.0)
	var v := InkKit.vbox(4)
	p.add_child(v)
	for s in SCREENS:
		if compact:
			# 56dp icon-width rail: short labels, selected = solid invert
			var b := InkKit.Btn.new(SCREEN_SHORT[s], s == screen)
			b.add_theme_font_size_override("font_size", InkKit.fs(11))
			b.custom_minimum_size = Vector2(48, 52)
			for st in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
				(b.get_theme_stylebox(st) as StyleBoxEmpty).content_margin_left = 2
				(b.get_theme_stylebox(st) as StyleBoxEmpty).content_margin_right = 2
			b.pressed.connect(go.bind(s))
			_btn["nav_" + s] = b
			v.add_child(b)
			continue
		var r := InkKit.Row.new(SCREEN_LABELS[s])
		r.custom_minimum_size = Vector2(48, 52)
		r.set_selected(s == screen)
		r.pressed.connect(go.bind(s))
		_btn["nav_" + s] = r
		v.add_child(r)
	return p


# ============================================================================
# SALOON (0110)
# ============================================================================
func _saloon() -> Control:
	# One board of 3 drifters, standing in the 3D saloon. The camera pans to the drifter
	# on show; their info flanks them in two scrims. It refreshes on a timer; NEW
	# DRIFTERS replaces it now.
	var vp := get_viewport_rect().size
	var n := be.board.size()
	carousel_idx = posmod(carousel_idx, n)
	var c: Dictionary = be.board[carousel_idx]
	var side_w := 300.0 if not compact else (230.0 if vp.x >= 760.0 else 196.0)
	var gap := 8.0 if compact else 14.0
	var foot_h := 64.0 if not compact else 60.0

	var body := Control.new()  # plain Control: children placed by anchors, slide-able
	body.name = "Carousel"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the room behind takes swipes
	_carousel = body

	# Left flank: who they are + M.I.G.H.T.
	var stage_w := vp.x - (56.0 if compact else 180.0) - gap * 2.5
	var mid_w := stage_w - side_w * 2.0 - gap * 2.0
	var header_in_gap := mid_w >= 360.0
	var left := _flank(side_w, foot_h + gap, true)
	body.add_child(left)
	var lv: VBoxContainer = left.get_meta("col")
	if not header_in_gap:
		lv.add_child(_board_header(true))
		lv.add_child(InkKit.hairline())
	var g: int = c["grade"]
	lv.add_child(InkKit.tag("%s  %d★ grade" % ["★".repeat(g) + "☆".repeat(3 - g), g], InkKit.accent() if g == 3 else InkKit.COL_MUTED))
	lv.add_child(InkKit.label(c["name"], 20 if compact else 26, InkKit.COL_CREAM, true))
	lv.add_child(InkKit.label("%s · %s" % [c["origin"], c["class"]], 13 if compact else 14, InkKit.COL_MUTED, true))
	lv.add_child(InkKit.hairline())
	lv.add_child(_might_block(c))

	# Right flank: gear
	var right := _flank(side_w, foot_h + gap, false)
	body.add_child(right)
	(right.get_meta("col") as VBoxContainer).add_child(_gear_block(c))

	# Board header, floating in the gap over the room
	if header_in_gap:
		var hp := InkKit.InkPanel.new(14, 6, 3.0)
		hp.add_child(_board_header(false))
		body.add_child(hp)
		hp.anchor_left = 0.5
		hp.anchor_right = 0.5
		hp.offset_left = -mid_w * 0.5 + 8.0
		hp.offset_right = mid_w * 0.5 - 8.0

	# Chevrons at the inner edges of the flanks, mid-height on the drifter
	var prev := _chevron("‹", -1)
	_btn["carousel_prev"] = prev
	body.add_child(prev)
	prev.anchor_top = 0.5
	prev.anchor_bottom = 0.5
	prev.offset_left = side_w + gap
	prev.offset_right = side_w + gap + 44.0
	prev.offset_top = -48.0 - foot_h * 0.5
	prev.offset_bottom = 48.0 - foot_h * 0.5
	var next := _chevron("›", 1)
	_btn["carousel_next"] = next
	body.add_child(next)
	next.anchor_left = 1.0
	next.anchor_right = 1.0
	next.anchor_top = 0.5
	next.anchor_bottom = 0.5
	next.offset_left = -side_w - gap - 44.0
	next.offset_right = -side_w - gap
	next.offset_top = -48.0 - foot_h * 0.5
	next.offset_bottom = 48.0 - foot_h * 0.5

	# Sticky footer across the bottom: SIGN (drifter on show) + NEW DRIFTERS
	var fp := InkKit.InkPanel.new(10, 6, 3.0)
	body.add_child(fp)
	fp.anchor_top = 1.0
	fp.anchor_right = 1.0
	fp.anchor_bottom = 1.0
	fp.offset_top = -foot_h
	var foot := InkKit.hbox(10)
	fp.add_child(foot)
	if c["signed"]:
		foot.add_child(InkKit.tag("Signed", InkKit.COL_CREAM, "✓"))
		foot.add_child(InkKit.spacer())
	else:
		var sign := InkKit.Btn.new("SIGN · %d SCRAP" % int(c["bounty"]) if int(c["bounty"]) > 0 else "SIGN · FREE", true)
		sign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sign.set_disabled_state(be.scrap < int(c["bounty"]))
		var idx := carousel_idx
		sign.tapped.connect(func() -> void:
			be.sign(idx)
			render(false)
		)
		_btn["sign"] = sign
		foot.add_child(sign)
	var nd := InkKit.Btn.new("NEW DRIFTERS", false, 150 if compact else 200)
	nd.tapped.connect(_open_new_drifters)
	_btn["new_drifters"] = nd
	foot.add_child(nd)

	if carousel_dir != 0:
		InkKit.slide_in(left, -30.0)
		InkKit.slide_in(right, 30.0)
		carousel_dir = 0
	return body


func _board_header(stacked: bool) -> Control:
	var title: String = {"free": "Free arrivals", "beacon": "Beacon board", "tuned": "Tuned Beacon board"}[be.board_kind]
	var when := ("New arrivals in " if be.board_kind == "free" else "Leaves in ") + be.refresh_text()
	var row := InkKit.hbox(10)
	var dots := InkKit.hbox(8)
	dots.add_child(InkKit.label("%d / %d" % [carousel_idx + 1, be.board.size()], 13, InkKit.COL_MUTED))
	dots.add_child(InkKit.Dots.new(carousel_idx, be.board.size()))
	if stacked:
		var v := InkKit.vbox(2)
		var th := InkKit.hbox(8)
		th.add_child(InkKit.heading(title))
		th.add_child(InkKit.spacer())
		th.add_child(dots)
		v.add_child(th)
		v.add_child(InkKit.label(when, 12, InkKit.COL_MUTED))
		return v
	row.add_child(InkKit.heading(title))
	row.add_child(InkKit.label(when, 13, InkKit.COL_MUTED))
	row.add_child(InkKit.spacer())
	row.add_child(dots)
	return row


## A full-height scrim on one side of the stage with a scrolling column inside.
func _flank(w: float, bottom_gap: float, is_left: bool) -> Control:
	var p := InkKit.InkPanel.new(12 if compact else 18, 10 if compact else 14)
	if is_left:
		p.offset_right = w
	else:
		p.anchor_left = 1.0
		p.anchor_right = 1.0
		p.offset_left = -w
	var col := InkKit.vbox(6 if compact else 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if compact:
		# Short screens: full-height flank that scrolls.
		p.anchor_bottom = 1.0
		p.offset_bottom = -bottom_gap
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		p.add_child(sc)
		sc.add_child(col)
	else:
		# Wide: the flank is only as tall as its content, so the room shows below it.
		p.add_child(col)
	p.set_meta("col", col)
	return p


func _chevron(glyph: String, dir: int) -> Control:
	var b := InkKit.Btn.new(glyph, false, 44)
	b.add_theme_font_size_override("font_size", InkKit.fs(30))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size.y = 96
	b.tooltip_text = "Previous drifter" if dir < 0 else "Next drifter"
	b.tapped.connect(func() -> void: step_carousel(dir))
	return b


func step_carousel(dir: int) -> void:
	carousel_idx = posmod(carousel_idx + dir, be.board.size())
	carousel_dir = dir
	render(false)


var _drag_x: float = 0.0


func _on_carousel_input(e: InputEvent) -> void:
	# Swipe on the slide: a 60px horizontal drag steps the carousel.
	if e is InputEventScreenTouch or e is InputEventMouseButton:
		if e.pressed:
			_drag_x = 0.0
	elif e is InputEventScreenDrag or (e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_drag_x += e.relative.x
		if absf(_drag_x) > 60.0:
			var d := -1 if _drag_x > 0.0 else 1
			_drag_x = 0.0
			step_carousel(d)


func _might_block(c: Dictionary) -> Control:
	var v := InkKit.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(InkKit.label("M.I.G.H.T.", 11, InkKit.COL_MUTED))
	var m: Array = c["might"]
	for k in range(5):
		var r := InkKit.hbox(8)
		var name_l := InkKit.label(MockStoreBackend.MIGHT_KEYS[k], 13)
		name_l.custom_minimum_size.x = (78.0 if not compact else 66.0) * InkKit.text_scale
		r.add_child(name_l)
		var bar := InkKit.StatBar.new(int(m[k]))
		bar.custom_minimum_size.x = 30 if compact else 60
		r.add_child(bar)
		var val := InkKit.label(str(m[k]), 15)
		val.custom_minimum_size.x = 22.0 * InkKit.text_scale
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.add_child(val)
		v.add_child(r)
	return v


func _gear_block(c: Dictionary) -> Control:
	var v := InkKit.vbox(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(InkKit.label("LOADOUT", 11, InkKit.COL_MUTED))
	for sk in c["loadout"]:
		v.add_child(InkKit.label("•  " + String(sk), 13, InkKit.COL_CREAM, true))
	v.add_child(InkKit.spacer())
	var perk: Array = c["perk"]
	_gear_line(v, "ORIGIN PERK", perk[0], perk[1])
	for t in c["traits"]:
		_gear_line(v, "TRAIT", t[0], t[1])
	var q: Array = c["quirk"]
	_gear_line(v, "QUIRK", q[0], q[1])
	return v


func _gear_line(v: VBoxContainer, kind: String, title: String, effect: String) -> void:
	var h := InkKit.hbox(6)
	h.add_child(InkKit.label(kind, 11, InkKit.COL_MUTED))
	h.add_child(InkKit.label(title, 13, InkKit.COL_CREAM, true))
	v.add_child(h)
	v.add_child(InkKit.label(effect, 12, InkKit.COL_MUTED, true))


func _use_beacon(tuned: bool, origin: String, force_dry: bool = false) -> void:
	var r := {}
	await _refresh_board(func() -> void: r.merge(be.use_beacon(tuned, origin, force_dry)))
	if r.get("forced", false):
		toast_text = "Guaranteed 3★"
		_show_toast(toast_text)


## Board refresh: the whole carousel fades out, the new board is rolled, then the
## carousel fades back in on drifter 1. Reduced Motion: a 0.10s cross-fade each way.
var _refreshing: bool = false
var _carousel: Control  # the live carousel panel (render() queue_frees the old one a frame late)


func _refresh_board(roll: Callable) -> void:
	if _refreshing:
		return
	_refreshing = true
	close_modal()
	var old := _carousel
	if is_instance_valid(old):
		var d_out := 0.10 if InkKit.reduced_motion else 0.35
		var out := old.create_tween()
		out.tween_property(old, "modulate:a", 0.0, d_out).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_saloon3d.shade(1.0, d_out)  # the room dims while the old set leaves
		# Wait on a timer, not the tween: a re-render frees the panel and kills its
		# tween, and a tween that never finishes would leave the refresh locked.
		await get_tree().create_timer(d_out).timeout
		if not InkKit.reduced_motion:
			await get_tree().create_timer(0.15).timeout  # a beat of empty board
	roll.call()
	carousel_idx = 0
	carousel_dir = 0
	render(false)
	var fresh := _carousel
	if is_instance_valid(fresh) and fresh != old:
		fresh.modulate.a = 0.0
		var d_in := 0.10 if InkKit.reduced_motion else 0.65
		var tw := fresh.create_tween()
		tw.tween_property(fresh, "modulate:a", 1.0, d_in).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_saloon3d.shade(0.0, d_in)
		await get_tree().create_timer(d_in).timeout
	_refreshing = false


## Confirm before anything replaces the board, when it still has unsigned drifters.
## One modal at a time: this replaces the NEW DRIFTERS sheet, and BACK returns to it.
func _confirm_refresh(go_refresh: Callable) -> void:
	var unsigned := 0
	for c in be.board:
		if not c["signed"]:
			unsigned += 1
	if unsigned == 0:
		go_refresh.call()
		return
	var p := _modal_panel(460)
	var v: VBoxContainer = p.get_meta("body")
	v.add_child(InkKit.label("Refresh available drifters?", 20, InkKit.COL_CREAM, true))
	v.add_child(InkKit.label("The current set will disappear.", 15, InkKit.COL_CREAM, true))
	var h := InkKit.hbox(12)
	var back := InkKit.Btn.new("BACK", false, 130)
	back.tapped.connect(_open_new_drifters)
	_btn["modal_back"] = back
	h.add_child(back)
	h.add_child(InkKit.spacer())
	var ok := InkKit.Btn.new("REFRESH", true, 180)
	ok.tapped.connect(go_refresh)
	ok.pressed.connect(func() -> void:  # one refresh per confirm, even on a double tap
		ok.set_disabled_state(true)
		back.set_disabled_state(true)
	)
	_btn["confirm_refresh"] = ok
	h.add_child(ok)
	(p.get_meta("foot") as Control).add_child(h)
	_present_modal(p, false)


# --- NEW DRIFTERS sheet: every way to replace the board, in one place ----------
func _open_new_drifters() -> void:
	var p := _modal_panel(600)
	var v: VBoxContainer = p.get_meta("body")
	var hh := InkKit.hbox(8)
	hh.add_child(InkKit.SheriffStar.new(20))
	hh.add_child(InkKit.heading("New drifters"))
	v.add_child(hh)
	v.add_child(InkKit.hairline())

	# Beacon
	var thr: int = MockStoreBackend.BEACON_CONFIG["pity_threshold"]
	var pity_line := "Next one: guaranteed 3★" if be.pity >= thr else "3★ guaranteed within %d" % (thr - be.pity + 1)
	var use := InkKit.Btn.new("USE", true, 130)
	use.set_disabled_state(be.beacons <= 0)
	use.tapped.connect(func() -> void: _confirm_refresh(func() -> void: _use_beacon(false, "")))
	_btn["use_beacon"] = use
	v.add_child(_option_row("Beacon", be.beacons, ["3 drifters, 2★ or better", pity_line], use, be.pity >= thr))

	# Tuned Beacon + inline Origin picker
	var tuned := InkKit.Btn.new("PICK ORIGIN", false, 130)
	tuned.set_disabled_state(be.beacons_tuned <= 0)
	_btn["use_tuned"] = tuned
	v.add_child(_option_row("Tuned Beacon", be.beacons_tuned, ["3 drifters from one Origin, 2★ or better"], tuned, false))
	var picker := InkKit.vbox(4)
	picker.visible = false
	for o in MockStoreBackend.ORIGINS:
		var locked := not be.unlocked_origins.has(o)
		var r := InkKit.Row.new(o, "", "")
		r.disabled = locked
		if locked:
			r.add_tag(InkKit.tag("Locked", InkKit.COL_MUTED))
		r.pressed.connect(func() -> void: _confirm_refresh(func() -> void: _use_beacon(true, o)))
		_btn["origin_" + o] = r
		picker.add_child(r)
	v.add_child(picker)
	tuned.tapped.connect(func() -> void:
		picker.visible = not picker.visible
		if picker.visible:
			InkKit.cascade(picker.get_children())
		_refit_sheet(p)
		if picker.visible:
			await get_tree().process_frame
			await get_tree().process_frame
			var sc := picker.get_parent().get_parent() as ScrollContainer
			if sc:
				sc.ensure_control_visible(picker.get_child(picker.get_child_count() - 1))
	)

	# Rewarded ad: free-arrival boards only, adults, not on Steam (0108/0110)
	if be.age_band == "adult" and be.platform != "Steam" and be.board_kind == "free":
		var left := 1 - be.saloon_ad_rerolls_today
		var ad := InkKit.Btn.new("WATCH", false, 130)
		ad.set_disabled_state(left <= 0)
		ad.tapped.connect(func() -> void:
			_confirm_refresh(func() -> void: _refresh_board(func() -> void: be.ad_reroll_free_board()))
		)
		_btn["ad_reroll"] = ad
		v.add_child(_option_row("Watch an ad", -1, ["3 new free arrivals · %d left today" % left], ad, false))

	var bh := InkKit.hbox(10)
	var back := InkKit.Btn.new("BACK", false, 130)
	back.tapped.connect(close_modal)
	_btn["modal_back"] = back
	bh.add_child(back)
	bh.add_child(InkKit.spacer())
	var odds := InkKit.Btn.new("ODDS", false, 130)
	odds.tapped.connect(func() -> void: _open_odds(true))
	_btn["odds"] = odds
	bh.add_child(odds)
	(p.get_meta("foot") as Control).add_child(bh)
	_present_modal(p, true)


func _option_row(title: String, count: int, lines: Array, btn: Control, hot: bool) -> Control:
	var h := InkKit.hbox(12)
	var info := InkKit.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var th := InkKit.hbox(8)
	th.add_child(InkKit.label(title, 17))
	if count >= 0:
		th.add_child(InkKit.label("×%d" % count, 17, InkKit.COL_MUTED))
	info.add_child(th)
	for i in range(lines.size()):
		var col := InkKit.accent() if hot and i == lines.size() - 1 else InkKit.COL_MUTED
		info.add_child(InkKit.label(lines[i], 13, col, true))
	h.add_child(info)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(btn)
	return h


func _open_odds(from_sheet: bool = false) -> void:
	var p := _modal_panel(560)
	var v: VBoxContainer = p.get_meta("body")
	var hh := InkKit.hbox(8)
	hh.add_child(InkKit.SheriffStar.new(20))
	hh.add_child(InkKit.heading("Beacon odds & rules"))
	v.add_child(hh)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 8)
	for t in ["Board", "1★", "2★", "3★", "Origin"]:
		grid.add_child(InkKit.label(t.to_upper(), 11, InkKit.COL_MUTED))
	var rows := [
		["Free arrival", "62%", "33%", "5%", "Even"],
		["Beacon", "0%", "80%", "20%", "Even"],
		["Tuned Beacon", "0%", "80%", "20%", "Chosen"],
	]
	for r in rows:
		for x in r:
			grid.add_child(InkKit.label(x, 14))
	v.add_child(grid)
	v.add_child(InkKit.hairline())
	v.add_child(InkKit.label("At least one 3★ per Beacon board: 48.8%", 13, InkKit.COL_CREAM, true))
	v.add_child(InkKit.label("Guaranteed 3★ after 4 Beacon boards without one · yours: %d of 4" % be.pity, 13, InkKit.COL_CREAM, true))
	v.add_child(InkKit.label("%s · %s" % [MockStoreBackend.BEACON_CONFIG["version"], MockStoreBackend.BEACON_CONFIG["hash"]], 11, InkKit.COL_MUTED))
	var bh := InkKit.hbox(10)
	bh.add_child(InkKit.spacer())
	var back := InkKit.Btn.new("BACK", false, 140)
	back.tapped.connect(_open_new_drifters if from_sheet else close_modal)
	_btn["modal_back"] = back
	bh.add_child(back)
	(p.get_meta("foot") as Control).add_child(bh)
	_present_modal(p, false)


# ============================================================================
# TRADING POST (0108 / 0111 / 0113)
# ============================================================================
func _trading() -> Control:
	var show_list := not compact or not compact_detail
	var show_detail := not compact or compact_detail
	var h := InkKit.hbox(14)
	if show_list:
		var lp := InkKit.InkPanel.new(10, 12)
		lp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lp.size_flags_stretch_ratio = 0.38 / 0.62
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		lp.add_child(sc)
		var v := InkKit.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(v)
		var groups := [["Story gate", ["full_frontier"]], ["Origins", ["origin_indemnitor"]],
			["Cosmetics", ["pack_dustcoat", "pack_brass", "pack_neon_saloon"]], ["Bundles", ["bundle_outfitter"]],
			["Earn-only", ["prestige_marshal"]]]
		var rows := []
		for g in groups:
			var hd := InkKit.heading(g[0])
			hd.custom_minimum_size.y = 24
			v.add_child(hd)
			for id in g[1]:
				var r := _store_row(id)
				v.add_child(r)
				rows.append(r)
		InkKit.cascade(rows)
		h.add_child(lp)
	if show_detail:
		h.add_child(_item_detail(sel_item))
	return h


func _store_row(id: String) -> Control:
	var it := be.item(id)
	var price := ""
	if be.owned.has(id):
		price = "Owned"
	elif it["kind"] == "prestige":
		price = "—"
	elif it["kind"] == "bundle":
		var q := be.quote_bundle(it)
		price = MockStoreBackend.usd(float(q.get("usd", 0.0))) if q["state"] == "bundle" else "Owned"
	else:
		price = MockStoreBackend.usd(be.price_of(it))
	var r := InkKit.Row.new(it["name"], "", price)
	if it.has("sale_usd") and not be.owned.has(id):
		r.add_tag(InkKit.tag("Sale", InkKit.COL_CREAM))
	if it["kind"] == "prestige":
		r.add_tag(InkKit.tag("Not for sale", InkKit.COL_MUTED))
	r.set_selected(id == sel_item and not compact)
	r.pressed.connect(func() -> void:
		sel_item = id
		compact_detail = true
		render(false)
	)
	_btn["row_" + id] = r
	return r


func _item_detail(id: String) -> Control:
	var it := be.item(id)
	var p := InkKit.InkPanel.new(18 if not compact else 12, 14 if not compact else 8)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var outer_v := InkKit.vbox(6)
	p.add_child(outer_v)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_v.add_child(sc)
	var v := InkKit.vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var foot := InkKit.vbox(4)
	if compact:
		var back := InkKit.Btn.new("‹  BACK", false, 120)
		back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		back.tapped.connect(func() -> void:
			compact_detail = false
			render(false)
		)
		_btn["detail_back"] = back
		v.add_child(back)

	var top := InkKit.hbox(16)
	v.add_child(top)
	var info := InkKit.vbox(8)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info)
	info.add_child(InkKit.label(it["name"], 22))
	var tags := InkKit.hbox(6)
	if be.owned.has(id):
		tags.add_child(InkKit.tag("Owned", InkKit.COL_CREAM, "✓"))
	if it.get("fits", false):
		tags.add_child(InkKit.tag("Fits your Origins", InkKit.COL_MUTED))
	if it.has("sale_usd") and not be.owned.has(id):
		tags.add_child(InkKit.tag("Sale", InkKit.COL_CREAM))
	if it["kind"] == "prestige":
		tags.add_child(InkKit.tag("Not for sale", InkKit.COL_MUTED))
	info.add_child(tags)
	if it["sub"] != "":
		info.add_child(InkKit.label(it["sub"], 13, InkKit.COL_MUTED, true))
	info.add_child(InkKit.hairline())
	info.add_child(InkKit.heading("What you get"))

	var q := {}
	if it["kind"] == "bundle":
		q = be.quote_bundle(it)
		for part in it["parts"]:
			var pit := be.item(part)
			var ph := InkKit.hbox(8)
			var own := be.owned.has(part)
			ph.add_child(InkKit.label(("✓  " if own else "•  ") + pit["name"], 14, InkKit.COL_MUTED if own else InkKit.COL_CREAM))
			ph.add_child(InkKit.spacer())
			if be.owned.has(id):
				ph.add_child(InkKit.label("Owned", 13, InkKit.COL_MUTED))
			elif own:
				ph.add_child(InkKit.strike(MockStoreBackend.usd(be.price_of(pit))))
				ph.add_child(InkKit.label("skipped", 13, InkKit.COL_MUTED))
			else:
				ph.add_child(InkKit.label(MockStoreBackend.usd(be.price_of(pit)), 13, InkKit.COL_CREAM))
			info.add_child(ph)
	else:
		for c in it["contents"]:
			info.add_child(InkKit.label("•  " + c, 14, InkKit.COL_CREAM, true))

	if it.has("palette"):
		top.add_child(_try_on(it))

	# Sticky footer: price + BUY never scroll out of the thumb zone.
	outer_v.add_child(InkKit.hairline())
	outer_v.add_child(foot)
	var pr := InkKit.hbox(14)
	foot.add_child(pr)
	var pv := InkKit.vbox(2)
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pr.add_child(pv)
	var can_buy := true
	var reason := ""
	if it["kind"] == "prestige":
		can_buy = false
		pass
	elif be.owned.has(id) or (it["kind"] == "bundle" and q.get("state", "") == "owned"):
		can_buy = false
	else:
		var price := be.price_of(it)
		var ph := InkKit.hbox(10)
		ph.add_child(InkKit.label(MockStoreBackend.usd(price), 22 if compact else 26))
		# Struck reference price: sale "was" price, or the missing parts bought one by one.
		if it.has("sale_usd"):
			ph.add_child(InkKit.strike(MockStoreBackend.usd(it["usd"]), 15))
		elif it["kind"] == "bundle":
			ph.add_child(InkKit.strike(MockStoreBackend.usd(q["missing_total"]), 15))
		pv.add_child(ph)
		if be.would_block(id) == "limit":
			can_buy = false
			reason = "limit"
	if it["kind"] != "prestige":
		var bv := InkKit.vbox(4)
		var buy := InkKit.Btn.new("BUY" if can_buy else ("OWNED" if reason == "" else "LIMIT REACHED"), true, 200)
		buy.set_disabled_state(not can_buy)
		buy.tapped.connect(func() -> void: _start_purchase(id))
		_btn["buy"] = buy
		bv.add_child(buy)
		pr.add_child(bv)
	return p


func _try_on(it: Dictionary) -> Control:
	var v := InkKit.vbox(6)
	v.custom_minimum_size = Vector2(240 if not compact else 190, 0)
	var pal_key: String = it["palette"] if try_on_after else "base"
	var with_acc: bool = try_on_after and it.get("accessory", false)
	var svc := _model_view("human", TRY_ON_PALETTES[pal_key], Vector2(240 if not compact else 190, 210 if not compact else 150), with_acc, 0.6)
	v.add_child(svc)
	var tog := InkKit.hbox(6)
	var b1 := InkKit.Btn.new("YOURS", not try_on_after)
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b1.tapped.connect(func() -> void:
		try_on_after = false
		render(false)
	)
	var b2 := InkKit.Btn.new("TRY ON", try_on_after)
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b2.tapped.connect(func() -> void:
		try_on_after = true
		render(false)
	)
	_btn["tryon_before"] = b1
	_btn["tryon_after"] = b2
	tog.add_child(b1)
	tog.add_child(b2)
	v.add_child(tog)
	return v


## A turntable 3D view of one drifter rig (Saloon centrepiece, Trading Post try-on).
func _model_view(species: String, palette: Dictionary, min_size: Vector2, accessories: bool, spin: float) -> SubViewportContainer:
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = min_size
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.msaa_3d = Viewport.MSAA_DISABLED
	svc.add_child(sv)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.1, 4.0)
	cam.rotation_degrees = Vector3(-4, 0, 0)
	cam.fov = 40
	sv.add_child(cam)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 30, 0)
	sv.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.62)
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	sv.add_child(env)
	var pivot := Node3D.new()
	sv.add_child(pivot)
	var actor := DrifterActor3D.new()
	pivot.add_child(actor)
	# DrifterActor3D.setup() reads global transforms, so run it once in the tree.
	actor.ready.connect(func() -> void:
		actor.setup({"id": "preview", "species": species, "faction": "player", "slot_index": 0}, palette, Vector3.ZERO)
		actor.rotation.y = -PI * 0.5
		if accessories:
			_add_accessories(actor)
	, CONNECT_ONE_SHOT)
	_try_on_actor = actor
	_spin.append([pivot, spin])
	return svc


func _add_accessories(actor: Node3D) -> void:
	## Stand-in for #15 BoneAttachment3D sockets: brass hat band + deputy badge.
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.86, 0.66, 0.30)
	brass.metallic = 0.7
	brass.roughness = 0.35
	var band := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.20
	tor.outer_radius = 0.26
	tor.rings = 12
	tor.ring_segments = 6
	band.mesh = tor
	band.material_override = brass
	band.position = Vector3(0, 1.72, 0)  # approx. head height of the human rig
	actor.add_child(band)
	var badge := MeshInstance3D.new()
	var bx := PrismMesh.new()
	bx.size = Vector3(0.12, 0.12, 0.03)
	badge.mesh = bx
	badge.material_override = brass
	badge.position = Vector3(0.0, 1.15, 0.22)
	actor.add_child(badge)


func _process(delta: float) -> void:
	if InkKit.reduced_motion:
		return
	for sp in _spin:
		if is_instance_valid(sp[0]):
			(sp[0] as Node3D).rotation.y += delta * float(sp[1])


# ============================================================================
# Purchase flow: [parental gate] -> confirm sheet -> platform store sheet -> owned
# Max one modal at a time: each step REPLACES the previous one.
# ============================================================================
func _start_purchase(id: String) -> void:
	var r := be.begin_purchase(id)
	if not r["ok"]:
		if r["reason"] == "parental_gate":
			_open_parental_gate(id)
		return
	_open_confirm(id, r)


func _open_parental_gate(id: String) -> void:
	var p := _modal_panel(520)
	var v: VBoxContainer = p.get_meta("body")
	v.add_child(InkKit.heading("Ask a parent"))
	var how: String = {
		"iOS": "Ask to Buy sends this to your parent's device through Family Sharing.",
		"Android": "Google Play asks your parent to approve with their account.",
		"Web": "A parent signs in to approve. Purchases stay off until they do.",
		"Steam": "Steam Family asks your parent to approve.",
	}[be.platform]
	v.add_child(InkKit.label(how, 15, InkKit.COL_CREAM, true))
	(p.get_meta("foot") as Control).add_child(_sheet_buttons("ASK A PARENT", func() -> void:
		be.parental_ok_session = true
		_start_purchase(id)
	, "parent_ok"))
	_present_modal(p, true)


func _open_confirm(id: String, r: Dictionary) -> void:
	var it := be.item(id)
	var p := _modal_panel(600)
	var v: VBoxContainer = p.get_meta("body")
	v.add_child(InkKit.heading("Confirm purchase"))
	var nh := InkKit.hbox(10)
	nh.add_child(InkKit.label(it["name"], 20))
	nh.add_child(InkKit.spacer())
	nh.add_child(InkKit.label(MockStoreBackend.usd(float(r["usd"])), 20))
	v.add_child(nh)
	if it["kind"] == "bundle":
		var q := be.quote_bundle(it)
		var names := []
		for m in q["missing"]:
			names.append(be.item(m)["name"])
		v.add_child(InkKit.label("You get: " + ", ".join(names), 13, InkKit.COL_CREAM, true))
	else:
		v.add_child(InkKit.label("You get: " + ", ".join(it["contents"]), 13, InkKit.COL_CREAM, true))
	v.add_child(InkKit.hairline())
	v.add_child(InkKit.label("Charged by %s" % be.store_name(), 15, InkKit.COL_CREAM, true))
	var after := be.spend_this_month() + float(r["usd"])
	var lim := be.effective_limit()
	v.add_child(InkKit.label("This month after: %s%s" % [MockStoreBackend.usd(after), (" of %s" % MockStoreBackend.usd(lim)) if lim >= 0.0 else ""], 13, InkKit.COL_MUTED, true))
	var status := InkKit.label("", 13, InkKit.accent())
	status.name = "Status"
	v.add_child(status)
	(p.get_meta("foot") as Control).add_child(_sheet_buttons("COMMIT", func() -> void: _commit(id, status), "commit"))
	_present_modal(p, true)


func _sheet_buttons(primary_txt: String, on_primary: Callable, key: String) -> Control:
	# Thumb zone: primary bottom-right, BACK bottom-left, both >= 48dp.
	var h := InkKit.hbox(12)
	var back := InkKit.Btn.new("BACK", false, 130)
	back.tapped.connect(close_modal)
	_btn["modal_back"] = back
	h.add_child(back)
	h.add_child(InkKit.spacer())
	var ok := InkKit.Btn.new(primary_txt, true, 220)
	ok.custom_minimum_size.y = 56
	ok.tapped.connect(on_primary)
	# Double-purchase guard: disable on first press, before the tapped beat fires.
	ok.pressed.connect(func() -> void:
		ok.set_disabled_state(true)
		back.set_disabled_state(true)
	)
	_btn[key] = ok
	h.add_child(ok)
	return h


func _commit(id: String, status: Label) -> void:
	status.text = "Waiting for %s…" % be.store_name().split(" (")[0]
	await get_tree().create_timer(0.6).timeout
	if not is_instance_valid(status):
		return
	_show_store_sheet(id)


func _show_store_sheet(id: String) -> void:
	## Placeholder for the platform's own payment sheet (not our UI, so not Starlight Ink).
	var it := be.item(id)
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_layer.add_child(layer)
	var sheet := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.93, 0.93, 0.95)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	sheet.add_theme_stylebox_override("panel", sb)
	layer.add_child(sheet)
	sheet.anchor_left = 0.5
	sheet.anchor_right = 0.5
	sheet.anchor_top = 1.0
	sheet.anchor_bottom = 1.0
	sheet.offset_left = -200
	sheet.offset_right = 200
	sheet.offset_top = -150
	sheet.offset_bottom = -12
	var v := VBoxContainer.new()
	sheet.add_child(v)
	for t in ["[ %s payment sheet — platform UI, mocked ]" % be.store_name().split(" (")[0], "Ansible · " + it["name"], MockStoreBackend.usd(be.price_of(it))]:
		var l := Label.new()
		l.text = t
		l.add_theme_color_override("font_color", Color(0.1, 0.1, 0.12))
		v.add_child(l)
	var pay := Button.new()
	pay.text = "Approve"
	pay.custom_minimum_size.y = 44
	v.add_child(pay)
	_btn["store_approve"] = pay
	pay.pressed.connect(func() -> void:
		be.complete_purchase(id)
		layer.queue_free()
		close_modal()
		toast_text = "%s purchased" % it["name"]
		render(false)
	)


func _present_modal(p: Control, bottom_sheet: bool) -> void:
	close_modal()
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_layer.add_child(layer)
	# Block input behind the modal. No black dim: ink-on-dimmed-ink hid the scrim's torn
	# edges. Instead the screen's own panels recede so the modal floats over the lit
	# dusk world, as #31's modal floats over the battle arena.
	var block := Control.new()
	block.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	block.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(block)
	_recede_screen(true)
	layer.add_child(p)
	var vp := get_viewport_rect().size
	var w: float = minf(float(p.get_meta("w")), vp.x - 24.0)
	# <= 88% of the safe area, content scrolls inside
	var max_h := vp.y * 0.88
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.offset_left = -w * 0.5
	p.offset_right = w * 0.5
	if bottom_sheet or compact:
		p.anchor_top = 1.0
		p.anchor_bottom = 1.0
		p.offset_bottom = -8
		p.offset_top = -max_h
		p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	else:
		p.anchor_top = 0.5
		p.anchor_bottom = 0.5
		p.offset_top = -max_h * 0.5
		p.offset_bottom = max_h * 0.5
	_modal = layer
	# Shrink to content height (cap at max_h). Wait two frames: autowrapped labels only
	# report their real height once the panel has given them a width.
	p.modulate.a = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(p):
		return
	var body: Control = p.get_meta("body")
	var foot: Control = p.get_meta("foot")
	var want := minf(body.get_combined_minimum_size().y + foot.get_combined_minimum_size().y + (60.0 if not compact else 40.0), max_h)
	if bottom_sheet or compact:
		p.offset_top = -want - 8
	else:
		p.offset_top = -want * 0.5
		p.offset_bottom = want * 0.5
	InkKit.slide_in(p, 0.0 if bottom_sheet else 40.0)
	if bottom_sheet and not InkKit.reduced_motion:
		var t0 := p.offset_top
		var b0 := p.offset_bottom
		p.offset_top += 40
		p.offset_bottom += 40
		var tw := p.create_tween().set_parallel(true)
		tw.tween_property(p, "offset_top", t0, 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "offset_bottom", b0, 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Re-measure a bottom sheet after its content changed (e.g. the Origin picker opened).
func _refit_sheet(p: Control) -> void:
	await get_tree().process_frame
	if not is_instance_valid(p):
		return
	var body: Control = p.get_meta("body")
	var foot: Control = p.get_meta("foot")
	var want := minf(body.get_combined_minimum_size().y + foot.get_combined_minimum_size().y + (60.0 if not compact else 40.0), get_viewport_rect().size.y * 0.88)
	var tw := p.create_tween()
	tw.tween_property(p, "offset_top", -want - 8.0, 0.10 if InkKit.reduced_motion else 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _modal_panel(w: float) -> Control:
	var p := InkKit.InkPanel.new(22 if not compact else 14, 18 if not compact else 10)
	p.set_meta("w", w)
	var wrap := InkKit.vbox(10)
	p.add_child(wrap)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_child(sc)
	var v := InkKit.vbox(12 if not compact else 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	# Buttons live outside the scroll: always visible, always in the thumb zone.
	var foot := InkKit.vbox(0)
	wrap.add_child(foot)
	p.set_meta("body", v)
	p.set_meta("foot", foot)
	return p


func close_modal() -> void:
	var had := _modal != null
	for c in _modal_layer.get_children():
		c.queue_free()
	_modal = null
	if had:
		_recede_screen(false)


var _recede_tw: Tween


func _recede_screen(on: bool) -> void:
	if is_instance_valid(_recede_tw):
		_recede_tw.kill()
	_recede_tw = _ui.create_tween()
	var d := 0.10 if InkKit.reduced_motion else (0.32 if on else 0.22)
	_recede_tw.tween_property(_ui, "modulate:a", 0.15 if on else 1.0, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _show_toast(t: String) -> void:
	toast_text = ""
	var p := InkKit.InkPanel.new(16, 10, 3.0)
	p.add_child(InkKit.label("✓  " + t, 14))
	_ui.add_child(p)
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.offset_left = -200
	p.offset_right = 200
	# Top of the screen in every layout: all action buttons live in sticky bottom footers.
	var top_h := (52.0 if compact else 60.0) + (46.0 if screen == "saloon" else 0.0)  # clear the board header
	p.offset_top = top_h + 6
	p.offset_bottom = top_h + 48
	InkKit.slide_in(p, 0.0)
	var tw := p.create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.55 if not InkKit.reduced_motion else 0.10)
	tw.tween_callback(p.queue_free)


# ============================================================================
# SEASON (0114)
# ============================================================================
func _season() -> Control:
	var s := MockStoreBackend.SEASON
	var p := InkKit.InkPanel.new()
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var v := InkKit.vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var hh := InkKit.hbox(12)
	hh.add_child(InkKit.label(s["name"], 22))
	hh.add_child(InkKit.spacer())
	hh.add_child(InkKit.label("Week %d of %d · Tier %d of %d" % [s["week"], s["weeks"], s["tier"], s["tiers"]], 14, InkKit.COL_MUTED))
	v.add_child(hh)
	v.add_child(InkKit.hairline())
	var cols: BoxContainer = InkKit.vbox(10) if compact and get_viewport_rect().size.x < 760 else InkKit.hbox(18)
	v.add_child(cols)
	for track in ["free", "paid"]:
		var tv := InkKit.vbox(2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var th := InkKit.hbox(8)
		th.add_child(InkKit.heading("Free track" if track == "free" else "Paid track · cosmetics only"))
		tv.add_child(th)
		for r in s[track]:
			var reached: bool = int(r["tier"]) <= int(s["tier"])
			var sub := "" if track == "free" else "Returns " + String(r["back"]).replace("Frontier Archive · ", "")
			var row := InkKit.Row.new("Tier %d · %s" % [r["tier"], r["item"]], sub, "✓" if reached and track == "free" else "")
			row.custom_minimum_size.y = 52
			row.focus_mode = Control.FOCUS_NONE
			tv.add_child(row)
		if track == "paid":
			var bh := InkKit.hbox(10)
			bh.add_child(InkKit.label(MockStoreBackend.usd(s["paid_usd"]), 15))
			bh.add_child(InkKit.spacer())
			var buy := InkKit.Btn.new("BUY TRACK", true, 160)
			_btn["season_buy"] = buy
			bh.add_child(buy)
			tv.add_child(bh)
		cols.add_child(tv)
	if be.age_band == "adult" and be.platform != "Steam":
		v.add_child(InkKit.hairline())
		var ah := InkKit.hbox(10)
		ah.add_child(InkKit.spacer())
		var ad := InkKit.Btn.new("AD · +SCRAP  (%d/3 today)" % be.store_ads_today, false, 220)
		ah.add_child(ad)
		v.add_child(ah)
	return p


# ============================================================================
# SPENDING (0113 §6)
# ============================================================================
func _spending() -> Control:
	var narrow := get_viewport_rect().size.x < 760.0
	var h: BoxContainer = InkKit.vbox(10) if narrow else InkKit.hbox(10 if compact else 14)
	var a := InkKit.InkPanel.new()
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var asc := ScrollContainer.new()
	asc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	a.add_child(asc)
	var av := InkKit.vbox(8)
	av.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	av.size_flags_vertical = Control.SIZE_EXPAND_FILL
	asc.add_child(av)
	av.add_child(InkKit.heading("This month (December, UTC)"))
	av.add_child(InkKit.label(MockStoreBackend.usd(be.spend_this_month()), 28 if compact else 34))
	av.add_child(InkKit.hairline())
	for r in be.ledger:
		var row := InkKit.Row.new(r["item"], "%s · %s" % [r["date"], r["store"]], MockStoreBackend.usd(r["usd"]))
		row.focus_mode = Control.FOCUS_NONE
		av.add_child(row)
	av.add_child(InkKit.spacer())
	var restore := InkKit.Btn.new("RESTORE PURCHASES", false)
	av.add_child(restore)
	h.add_child(a)

	var b := InkKit.InkPanel.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bsc := ScrollContainer.new()
	bsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	b.add_child(bsc)
	var bv := InkKit.vbox(6)
	bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bsc.add_child(bv)
	bv.add_child(InkKit.heading("Monthly limit"))
	var lim := be.effective_limit()
	bv.add_child(InkKit.label("No limit" if lim < 0.0 else MockStoreBackend.usd(lim), 24))
	if be.age_band == "minor":
		bv.add_child(InkKit.label("Set by a parent", 12, InkKit.COL_MUTED))
	var opts := [10.0, 20.0, 50.0, 100.0, -1.0]
	for o in opts:
		var r := InkKit.Row.new("No limit" if o < 0.0 else MockStoreBackend.usd(o), "", "")
		r.set_selected(is_equal_approx(o, lim))
		r.disabled = be.age_band == "minor"
		r.pressed.connect(func() -> void:
			be.request_limit(o)
			render(false)
		)
		_btn["limit_%d" % int(o)] = r
		bv.add_child(r)
	if be.pending_limit_usd > -2.0:
		bv.add_child(InkKit.tag("Raise to %s starts %s" % ["no limit" if be.pending_limit_usd < 0.0 else MockStoreBackend.usd(be.pending_limit_usd), be.pending_limit_at], InkKit.COL_CREAM, "◷"))
	h.add_child(b)
	if narrow:
		var outer := ScrollContainer.new()
		outer.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		a.custom_minimum_size.y = 300
		outer.add_child(h)
		return outer
	return h


# ============================================================================
# Prototype controls (NOT game UI, deliberately plain grey)
# ============================================================================
func _render_proto() -> void:
	for c in _proto.get_children():
		c.queue_free()
	var vp := get_viewport_rect().size
	var tag := Label.new()
	tag.text = "PROTOTYPE #115 · F2 controls · %s · %s · %dx%d %s%s" % [be.platform, be.age_band, vp.x, vp.y, "Compact" if compact else "Wide", " · prototype models" if SaloonScene.new_models else ""]
	tag.add_theme_font_size_override("font_size", 10)
	tag.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6, 0.6))
	_proto.add_child(tag)
	tag.anchor_left = 1.0
	tag.anchor_right = 1.0
	tag.anchor_top = 1.0
	tag.anchor_bottom = 1.0
	tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tag.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tag.offset_right = -10
	tag.offset_bottom = -2
	if not _proto_visible:
		return
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.22, 0.22, 0.24, 0.96)
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	_proto.add_child(p)
	p.anchor_left = 1.0
	p.anchor_right = 1.0
	p.offset_left = -300
	p.offset_right = -8
	p.offset_top = 70
	var v := VBoxContainer.new()
	p.add_child(v)
	var l := Label.new()
	l.text = "PROTOTYPE CONTROLS (not game UI)"
	v.add_child(l)
	var items := [
		["Platform: %s  [P]" % be.platform, cycle_platform],
		["Age: %s  [M]" % be.age_band, toggle_minor],
		["Accent: %s  [A]" % InkKit.ACCENT_PRESETS[InkKit.accent_idx]["name"], cycle_accent],
		["Reduced Motion: %s  [R]" % ("on" if InkKit.reduced_motion else "off"), func() -> void:
			InkKit.reduced_motion = not InkKit.reduced_motion
			render(false)],
		["High-Contrast Panels: %s  [H]" % ("on" if InkKit.high_contrast else "off"), func() -> void:
			InkKit.high_contrast = not InkKit.high_contrast
			render(false)],
		["Text scale: %d%%  [T]" % int(round(InkKit.text_scale * 100)), cycle_text_scale],
		["Characters: %s  [C]" % ("prototype models" if SaloonScene.new_models else "stand-ins"), toggle_new_models],
		["+ Beacon (earn)", func() -> void:
			be.beacons += 1
			render(false)],
	]
	for it in items:
		var b := Button.new()
		b.text = it[0]
		b.pressed.connect(it[1])
		v.add_child(b)


# ============================================================================
# Backdrop: night sky over a mesa line, very dim (keeps panels the focus).
# ============================================================================
class Backdrop extends Control:
	## Scene art, not UI: a neon-western dusk behind the Starlight Ink scrims. The scrim
	## panels (straight top, torn-paper edges) only read as slabs over a lit world, as
	## over #31's battle arena; over near-black they looked like plain rectangles.
	const SKY := [
		[0.00, Color(0.10, 0.06, 0.16)],
		[0.38, Color(0.30, 0.10, 0.28)],
		[0.62, Color(0.62, 0.20, 0.30)],
		[0.78, Color(0.92, 0.42, 0.26)],
		[1.00, Color(0.98, 0.66, 0.34)],
	]

	func _sky(t: float) -> Color:
		for i in range(SKY.size() - 1):
			var a: Array = SKY[i]
			var b: Array = SKY[i + 1]
			if t <= b[0]:
				return (a[1] as Color).lerp(b[1], (t - a[0]) / (b[0] - a[0]))
		return SKY[-1][1]

	func _draw() -> void:
		var s := size
		var horizon := s.y * 0.78
		var bands := 72
		for i in range(bands):
			var y0 := horizon * i / bands
			draw_rect(Rect2(0, y0, s.x, horizon / bands + 1.0), _sky(float(i) / bands))
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in range(90):  # stars fade out toward the glow
			var p := Vector2(rng.randf() * s.x, rng.randf() * horizon * 0.45)
			draw_circle(p, rng.randf_range(0.6, 1.3), Color(1.0, 0.95, 0.88, rng.randf_range(0.15, 0.55) * (1.0 - p.y / (horizon * 0.45))))
		# low sun behind the mesas
		var sun := Vector2(s.x * 0.68, horizon - 10.0)
		for r in [160.0, 110.0, 70.0]:
			draw_circle(sun, r, Color(1.0, 0.72, 0.40, 0.10))
		draw_circle(sun, 46.0, Color(1.0, 0.82, 0.55))
		# far mesas (violet haze), then near mesas (dark)
		_ridge(rng, 17, horizon - 34.0, 70.0, Color(0.40, 0.16, 0.30))
		_ridge(rng, 11, horizon + 6.0, 90.0, Color(0.17, 0.07, 0.15))
		draw_rect(Rect2(0, horizon + 6.0, s.x, s.y - horizon), Color(0.13, 0.05, 0.11))

	func _ridge(rng: RandomNumberGenerator, seed: int, base: float, height: float, col: Color) -> void:
		rng.seed = seed
		var pts := PackedVector2Array([Vector2(0, size.y)])
		var x := -20.0
		while x <= size.x + 80.0:
			var mesa := rng.randf() < 0.35
			var h := rng.randf_range(0.15, 0.45) * height + (height * 0.55 if mesa else 0.0)
			var w := rng.randf_range(60.0, 160.0)
			pts.append(Vector2(x, base - h * (0.85 if mesa else 0.3)))
			pts.append(Vector2(x + w * 0.15, base - h))
			pts.append(Vector2(x + w * 0.85, base - h))
			x += w
		pts.append(Vector2(size.x, size.y))
		draw_colored_polygon(pts, col)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()
