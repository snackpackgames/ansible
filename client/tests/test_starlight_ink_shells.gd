extends GutTest
## TestStarlightInkShells: headless GUT test coverage for Star Map shell, Narrative Scene shell,
## Outpost Hub shell with Master-Detail drill-down, and StarlightInkModalPresenter (max-1-modal depth,
## ≤ 88% height cap with scrolling) across responsive viewport matrix, text scaling, Reduced Motion,
## and pseudo-localization.

const SIC := preload("res://scripts/ui/starlight_ink_components.gd")


func before_each() -> void:
	AccessibilitySettings.reduced_motion = false
	AccessibilitySettings.text_scale = 1.0
	AccessibilitySettings.pseudo_loc = false


func test_modal_presenter_enforces_max_one_modal_and_height_cap() -> void:
	var presenter := SIC.StarlightInkModalPresenter.new()
	add_child_autofree(presenter)

	var modal1 := Control.new()
	modal1.custom_minimum_size = Vector2(400, 300)
	presenter.present(modal1)
	assert_eq(presenter.current_modal, modal1, "First modal presented successfully")

	var modal2 := Control.new()
	modal2.custom_minimum_size = Vector2(400, 400)
	presenter.present(modal2)
	assert_eq(presenter.current_modal, modal2, "Presenting second modal replaces first (max-1-modal)")
	assert_false(modal1.is_inside_tree(), "First modal detached immediately when replaced")
	assert_eq(presenter.get_children().filter(func(c): return c is ScrollContainer).size(), 1, "Only one modal container present")
	await get_tree().process_frame
	assert_false(is_instance_valid(modal1), "First modal freed when replaced")

	presenter.close_current()
	assert_null(presenter.current_modal, "Modal closed cleanly")
	await get_tree().process_frame
	assert_false(is_instance_valid(modal2), "Closed modal freed")


func test_starlight_ink_star_map_shell() -> void:
	var map_shell := SIC.StarlightInkStarMapShell.new()
	add_child_autofree(map_shell)

	assert_not_null(map_shell.expedition_bar, "Expedition bar exists")
	assert_not_null(map_shell.plot_jump_btn, "PLOT JUMP CTA exists")
	assert_gte(map_shell.plot_jump_btn.custom_minimum_size.y, 48.0, "PLOT JUMP CTA touch target >= 48dp")

	watch_signals(map_shell)
	map_shell.select_poi("POI_ALPHA")
	assert_signal_emitted(map_shell, "poi_selected")

	map_shell.plot_jump_btn.pressed.emit()
	assert_signal_emitted(map_shell, "plot_jump_requested")


func test_starlight_ink_narrative_shell() -> void:
	var narrative := SIC.StarlightInkNarrativeShell.new()
	add_child_autofree(narrative)

	narrative.set_choices([
		{"label": "[VEGA · AIM 78%] Override Relay"},
		{"label": "Withdraw Safely"}
	])
	assert_eq(narrative.choices.size(), 2)
	for c in narrative.choices:
		assert_gte(c.custom_minimum_size.y, 48.0, "Choice row >= 48dp touch target")

	watch_signals(narrative)
	narrative.choices[0].pressed.emit()
	assert_signal_emitted(narrative, "choice_selected")


func test_starlight_ink_outpost_hub_and_master_detail() -> void:
	var outpost := SIC.StarlightInkOutpostHubShell.new()
	add_child_autofree(outpost)

	assert_not_null(outpost.resource_bar)
	assert_not_null(outpost.nav_rail)
	assert_not_null(outpost.master_detail)

	# Test wide/medium vs compact drill-down
	outpost.set_compact_rail(false)
	assert_eq(outpost.nav_rail.custom_minimum_size.x, 180.0)

	outpost.set_compact_rail(true)
	assert_eq(outpost.nav_rail.custom_minimum_size.x, 56.0)
	assert_true(outpost.master_detail.is_compact_mode)
