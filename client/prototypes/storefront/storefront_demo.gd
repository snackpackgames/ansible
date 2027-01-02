class_name StorefrontDemo
extends RefCounted

## THROWAWAY PROTOTYPE (#115): scripted walkthrough for review footage, and a
## screenshot pass for the viewport matrix. Taps go through the same `pressed`
## signals a finger or mouse would, so the tactile press animation is captured.

var ui: Node


func _wait(t: float) -> void:
	await ui.get_tree().create_timer(t).timeout


func tap(key: String, after: float = 1.2) -> void:
	var b: Control = ui._btn.get(key)
	if b == null:
		push_warning("demo: no control '%s'" % key)
	else:
		b.emit_signal("pressed")
	await _wait(after)


func run(p_ui: Node, quit_after: bool) -> void:
	ui = p_ui
	await _wait(2.0)
	# 1. Saloon: page the free board, then open NEW DRIFTERS and its odds
	await tap("carousel_next", 1.8)
	await tap("new_drifters", 2.5)
	await tap("odds", 4.0)
	await tap("modal_back", 2.0)  # back to the NEW DRIFTERS sheet
	# 2. A dry Beacon board fills the pity, the next one is a sure 3★
	ui.be.rng.seed = 3
	ui.be.pity = 3
	ui._open_new_drifters()
	await _wait(1.5)
	ui.be.beacons += 1
	ui._use_beacon(false, "", true)  # forced dry board for the demo (no confirm)
	await _wait(2.8)
	await tap("new_drifters", 2.5)  # pity line now reads "Next one: guaranteed 3★"
	await tap("use_beacon", 2.2)
	await tap("confirm_refresh", 3.2)  # "Refresh available drifters?" then the fade
	# Carousel: page through the board, sign the guaranteed 3★
	for i in range(3):
		if ui.be.board[ui.carousel_idx]["grade"] == 3 and not ui.be.board[ui.carousel_idx]["signed"]:
			await tap("sign", 2.0)
			break
		await tap("carousel_next", 2.2)
	# Tuned Beacon: the inline Origin picker shows the locked Origin
	await tap("new_drifters", 1.6)
	await tap("use_tuned", 2.5)
	await tap("origin_Signal Mystic", 2.2)
	await tap("confirm_refresh", 3.2)
	# 3. Trading Post: sale item + try-on
	await tap("nav_trading", 2.5)
	await tap("tryon_before", 1.8)
	await tap("tryon_after", 2.2)
	# Bundle priced for what you own
	await tap("row_bundle_outfitter", 3.5)
	await tap("buy", 2.5)
	await tap("commit", 1.6)
	await tap("store_approve", 3.0)
	# Prestige: not for sale
	await tap("row_prestige_marshal", 2.5)
	# 4. Season page
	await tap("nav_season", 4.0)
	# 5. Spending: set a $20 limit (lowering is immediate)
	await tap("nav_spending", 2.0)
	await tap("limit_20", 2.0)
	await tap("limit_50", 2.5)  # raising waits 24h
	# Full Frontier now over the limit: BUY is off before any store sheet
	await tap("nav_trading", 1.6)
	await tap("row_full_frontier", 3.5)
	# 6. Minor account on iOS: parental gate, then confirm (one modal at a time)
	ui.be.platform = "iOS"
	ui.toggle_minor()
	await _wait(1.0)
	await tap("row_origin_indemnitor", 2.0)
	await tap("buy", 2.8)
	await tap("parent_ok", 3.0)
	await tap("modal_back", 1.4)
	# 7. Accessibility: accent presets, high contrast, text scale, reduced motion
	ui.toggle_minor()
	ui.be.platform = "Android"
	await tap("nav_saloon", 1.5)
	for i in range(3):
		ui.cycle_accent()
		await _wait(1.4)
	ui.cycle_accent()
	InkKit.high_contrast = true
	ui.render(false)
	await _wait(2.0)
	InkKit.high_contrast = false
	ui.cycle_text_scale()
	ui.cycle_text_scale()
	await _wait(2.2)
	ui.cycle_text_scale()
	InkKit.reduced_motion = true
	await tap("nav_trading", 1.0)
	await tap("buy", 1.5)
	await tap("modal_back", 1.0)
	InkKit.reduced_motion = false
	await _wait(1.0)
	if quit_after:
		ui.get_tree().quit()


## Screenshot pass at whatever resolution the process was started with.
func shots(p_ui: Node, dir: String) -> void:
	ui = p_ui
	DirAccess.make_dir_recursive_absolute(dir)
	var vp: Vector2 = ui.get_viewport_rect().size
	var tag := "%dx%d" % [vp.x, vp.y]
	var steps := [
		["saloon", func() -> void: pass],
		["new_drifters", func() -> void: ui._open_new_drifters()],
		["odds", func() -> void: ui._open_odds(true)],
		["confirm_refresh", func() -> void: ui._confirm_refresh(func() -> void: pass)],
		["beacon_board", func() -> void:
			ui.close_modal()
			ui.be.pity = 4
			ui._use_beacon(false, "")],
		["beacon_board_next", func() -> void: ui.step_carousel(1)],
		["tuned_picker", func() -> void:
			ui._open_new_drifters()
			await ui.get_tree().create_timer(0.8).timeout
			ui._btn["use_tuned"].emit_signal("tapped")],
		["tuned_board", func() -> void: ui._use_beacon(true, "Signal Mystic")],
		["trading", func() -> void: ui.go("trading")],
		["trading_detail_bundle", func() -> void:
			ui.sel_item = "bundle_outfitter"
			ui.compact_detail = true
			ui.render(false)],
		["confirm_sheet", func() -> void: ui._start_purchase("bundle_outfitter")],
		["season", func() -> void: ui.go("season")],
		["spending", func() -> void:
			ui.go("spending")
			ui.be.request_limit(20.0)
			ui.render(false)],
		["limit_reached", func() -> void:
			ui.go("trading")
			ui.sel_item = "full_frontier"
			ui.compact_detail = true
			ui.render(false)],
		["minor_parental_gate", func() -> void:
			ui.be.platform = "iOS"
			ui.toggle_minor()
			ui.sel_item = "origin_indemnitor"
			ui.render(false)
			ui._start_purchase("origin_indemnitor")],
		["high_contrast_gold", func() -> void:
			ui.close_modal()
			ui.toggle_minor()
			InkKit.accent_idx = 3
			InkKit.high_contrast = true
			InkKit.text_scale = 1.3
			ui.go("saloon")
			ui.render(false)],
	]
	for s in steps:
		s[1].call()
		await _wait(1.6)
		var img: Image = ui.get_viewport().get_texture().get_image()
		img.save_png("%s/%s_%s.png" % [dir, tag, s[0]])
	ui.get_tree().quit()
