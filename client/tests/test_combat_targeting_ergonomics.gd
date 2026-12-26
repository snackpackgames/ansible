extends GutTest

## Headless GUT Test Suite for Graduated Combat Targeting Ergonomics (Map #6, Issue #96).
## Exercises:
## - 4v8 target selection across all 5 enemy modes + SingleDownedAlly
## - 2-tap confirm vs. > 14px drag rejection (Direct 3D Tap with >= 88px halos)
## - Aim Helper Pad stepping & ROW ⇅ cycling
## - Overhead plate auto-collapse counts
## - ⚡ BREAK suppression on Steady / ⚠ UNSTOPPABLE Bosses
## - Crimson Squad Roster threat pill assignment across Web 16:9 (1280x720) and Mobile Portrait (460x840)
## - CombatTargetPreview3D live 3D visual previews and unshaded WebGL2 materials

var _hud: CombatTargetingHUD
var _preview_3d: CombatTargetPreview3D


func before_each() -> void:
	_hud = CombatTargetingHUD.new()
	_hud.size = Vector2(1280, 720)
	add_child_autofree(_hud)

	_preview_3d = CombatTargetPreview3D.new()
	add_child_autofree(_preview_3d)


func _build_4v8_test_formation() -> Dictionary:
	var players: Array[Dictionary] = [
		{"id": "drifter_vega", "name": "Vega", "short": "VEGA", "faction": "player", "hp": 120, "max_hp": 120, "alive": true},
		{"id": "drifter_krix", "name": "Krix", "short": "KRIX", "faction": "player", "hp": 105, "max_hp": 105, "alive": true},
		{"id": "drifter_syl", "name": "Syl", "short": "SYL", "faction": "player", "hp": 90, "max_hp": 90, "alive": true},
		{"id": "drifter_guest", "name": "Guest", "short": "GUEST", "faction": "player", "hp": 0, "max_hp": 100, "alive": false},
	]

	var enemies: Array[Dictionary] = [
		{"id": "e_f0", "name": "Hound A", "short": "HOUND A", "faction": "enemy", "row": "front", "row_slot": 0, "slot_index": 0, "hp": 60, "max_hp": 60, "alive": true},
		{"id": "e_f1", "name": "Hound B", "short": "HOUND B", "faction": "enemy", "row": "front", "row_slot": 1, "slot_index": 1, "hp": 60, "max_hp": 60, "alive": true},
		{"id": "e_f2", "name": "Baron Vane", "short": "BARON", "faction": "enemy", "row": "front", "row_slot": 2, "slot_index": 2, "hp": 220, "max_hp": 220, "alive": true},
		{"id": "e_f3", "name": "Hound C", "short": "HOUND C", "faction": "enemy", "row": "front", "row_slot": 3, "slot_index": 3, "hp": 60, "max_hp": 60, "alive": true},
		{"id": "e_b0", "name": "Sniper A", "short": "SNIPER A", "faction": "enemy", "row": "back", "row_slot": 0, "slot_index": 4, "hp": 80, "max_hp": 80, "alive": true},
		{"id": "e_b1", "name": "Sniper B", "short": "SNIPER B", "faction": "enemy", "row": "back", "row_slot": 1, "slot_index": 5, "hp": 80, "max_hp": 80, "alive": true},
		{"id": "e_b2", "name": "Gunner A", "short": "GUNNER A", "faction": "enemy", "row": "back", "row_slot": 2, "slot_index": 6, "hp": 95, "max_hp": 95, "alive": true},
		{"id": "e_b3", "name": "Gunner B", "short": "GUNNER B", "faction": "enemy", "row": "back", "row_slot": 3, "slot_index": 7, "hp": 95, "max_hp": 95, "alive": true},
	]

	var combatants: Array = []
	combatants.append_array(players)
	combatants.append_array(enemies)

	return {
		"players": players,
		"enemies": enemies,
		"combatants": combatants,
	}


# ============================================================================
# 1. 4v8 Target Modes & Preview Calculations
# ============================================================================

func test_4v8_target_modes_preview_computation() -> void:
	var f := _build_4v8_test_formation()
	var combatants: Array = f["combatants"]

	# Mode 1: SingleEnemy
	var sk_single := {"id": "deadeye", "target_mode": "single_enemy"}
	var p_single := CombatTargetingHUD.compute_target_preview(sk_single, "e_f1", "front", combatants)
	assert_eq(p_single["mode"], "single_enemy")
	assert_eq(p_single["primary"], ["e_f1"])
	assert_true(p_single["secondary"].is_empty())

	# Mode 2: Splash (primary e_f1 has same-row neighbors e_f0 and e_f2)
	var sk_splash := {"id": "coach_gun", "target_mode": "splash"}
	var p_splash := CombatTargetingHUD.compute_target_preview(sk_splash, "e_f1", "front", combatants)
	assert_eq(p_splash["mode"], "splash")
	assert_eq(p_splash["primary"], ["e_f1"])
	assert_eq(p_splash["secondary"], ["e_f0", "e_f2"], "e_f1 should splash to same-row adjacent e_f0 and e_f2")

	# Splash on row edge e_f0
	var p_splash_edge := CombatTargetingHUD.compute_target_preview(sk_splash, "e_f0", "front", combatants)
	assert_eq(p_splash_edge["secondary"], ["e_f1"], "Front row edge e_f0 splashes only to e_f1")

	# Mode 3: Row (Front vs Back)
	var sk_row := {"id": "sweeper", "target_mode": "row"}
	var p_row_front := CombatTargetingHUD.compute_target_preview(sk_row, "", "front", combatants)
	assert_eq(p_row_front["primary"].size(), 4, "Front row should target all 4 front-row enemies")
	assert_true("e_f0" in p_row_front["primary"])
	assert_true("e_f3" in p_row_front["primary"])

	var p_row_back := CombatTargetingHUD.compute_target_preview(sk_row, "", "back", combatants)
	assert_eq(p_row_back["primary"].size(), 4, "Back row should target all 4 back-row enemies")
	assert_true("e_b0" in p_row_back["primary"])
	assert_true("e_b3" in p_row_back["primary"])

	# Mode 4: AllEnemies
	var sk_all := {"id": "thermite", "target_mode": "all_enemies"}
	var p_all := CombatTargetingHUD.compute_target_preview(sk_all, "", "front", combatants)
	assert_eq(p_all["primary"].size(), 8, "AllEnemies should lock all 8 living enemies")

	# Mode 5: Ricochet
	var sk_ricochet := {"id": "trick_shot", "target_mode": "ricochet"}
	var p_ricochet := CombatTargetingHUD.compute_target_preview(sk_ricochet, "", "front", combatants)
	assert_eq(p_ricochet["primary"].size(), 8)
	assert_eq(p_ricochet["bounce_odds"], 13, "8 enemies should yield ~13% bounce odds each")

	# Mode 6: SingleDownedAlly (Revive target)
	var sk_revive := {"id": "smelling_salts", "target_mode": "single_downed_ally"}
	var p_revive := CombatTargetingHUD.compute_target_preview(sk_revive, "", "front", combatants)
	assert_eq(p_revive["primary"], ["drifter_guest"], "SingleDownedAlly locks downed player drifter_guest")


# ============================================================================
# 2. Direct 3D Tap: 2-Tap Confirm vs. > 14px Drag Rejection
# ============================================================================

func test_direct_3d_tap_2_tap_confirm_and_drag_rejection() -> void:
	var f := _build_4v8_test_formation()
	var sk_single := {"id": "deadeye", "target_mode": "single_enemy"}
	var preview := CombatTargetingHUD.compute_target_preview(sk_single, "e_f1", "front", f["combatants"])

	_hud.refresh_targeting(preview, sk_single, f["players"], f["enemies"], "e_f1", "front", true)

	# Mock projected enemy positions
	_hud._projected_targets["e_f1"] = Vector2(640, 360)
	_hud._projected_targets["e_f2"] = Vector2(750, 360)

	watch_signals(_hud)

	# Step 1: Tap on e_f2 (new target) -> emits target_selected("e_f2"), NO confirm
	var mb_press := InputEventMouseButton.new()
	mb_press.button_index = MOUSE_BUTTON_LEFT
	mb_press.pressed = true
	mb_press.position = Vector2(752, 362)
	_hud._on_tap_catcher_gui_input(mb_press)

	var mb_release := InputEventMouseButton.new()
	mb_release.button_index = MOUSE_BUTTON_LEFT
	mb_release.pressed = false
	mb_release.position = Vector2(752, 362)
	_hud._on_tap_catcher_gui_input(mb_release)

	assert_signal_emitted_with_parameters(_hud, "target_selected", ["e_f2"], 0)
	assert_signal_not_emitted(_hud, "confirm_action_requested")

	# Update HUD selection state to e_f2
	_hud._selected_target_id = "e_f2"

	# Step 2: Second tap on e_f2 -> 2-tap confirm fires confirm_action_requested immediately!
	_hud._on_tap_catcher_gui_input(mb_press)
	_hud._on_tap_catcher_gui_input(mb_release)
	assert_signal_emitted(_hud, "confirm_action_requested")

	# Step 3: Drag gesture > 14px guard
	# Press at (640, 360), drag by 28px to (668, 360), release
	var drag_start := InputEventMouseButton.new()
	drag_start.button_index = MOUSE_BUTTON_LEFT
	drag_start.pressed = true
	drag_start.position = Vector2(640, 360)
	_hud._on_tap_catcher_gui_input(drag_start)

	var drag_motion := InputEventMouseMotion.new()
	drag_motion.position = Vector2(668, 360)
	_hud._on_tap_catcher_gui_input(drag_motion)

	assert_signal_emitted(_hud, "camera_nudge_requested")

	var drag_end := InputEventMouseButton.new()
	drag_end.button_index = MOUSE_BUTTON_LEFT
	drag_end.pressed = false
	drag_end.position = Vector2(668, 360)

	var prev_target_emits := get_signal_emit_count(_hud, "target_selected")
	var prev_confirm_emits := get_signal_emit_count(_hud, "confirm_action_requested")

	_hud._on_tap_catcher_gui_input(drag_end)

	assert_eq(get_signal_emit_count(_hud, "target_selected"), prev_target_emits, "Drag release must NOT emit target_selected")
	assert_eq(get_signal_emit_count(_hud, "confirm_action_requested"), prev_confirm_emits, "Drag release must NOT emit confirm")


# ============================================================================
# 3. Aim Helper Pad Stepping & ROW Cycling
# ============================================================================

func test_aim_helper_pad_stepping_and_row_cycling() -> void:
	watch_signals(_hud)

	var prev_btn: Button = _hud._aim_helper_pad.find_child("PrevTargetButton", true, false)
	var next_btn: Button = _hud._aim_helper_pad.find_child("NextTargetButton", true, false)
	var row_btn: Button = _hud._aim_helper_pad.find_child("RowFlipButton", true, false)
	var high_btn: Button = _hud._aim_helper_pad.find_child("CamHighAngleButton", true, false)
	var nudge_l: Button = _hud._aim_helper_pad.find_child("CamNudgeLeftButton", true, false)
	var nudge_r: Button = _hud._aim_helper_pad.find_child("CamNudgeRightButton", true, false)
	var reset_btn: Button = _hud._aim_helper_pad.find_child("CamResetButton", true, false)

	assert_not_null(prev_btn)
	assert_not_null(next_btn)
	assert_not_null(row_btn)
	assert_not_null(high_btn)
	assert_not_null(nudge_l)
	assert_not_null(nudge_r)
	assert_not_null(reset_btn)

	prev_btn.emit_signal("pressed")
	assert_signal_emitted_with_parameters(_hud, "cycle_target_requested", [-1])

	next_btn.emit_signal("pressed")
	assert_signal_emitted_with_parameters(_hud, "cycle_target_requested", [1])

	row_btn.emit_signal("pressed")
	assert_signal_emitted(_hud, "row_flip_requested")

	nudge_l.emit_signal("pressed")
	assert_signal_emitted_with_parameters(_hud, "camera_nudge_requested", [-10.0, 0.0])

	nudge_r.emit_signal("pressed")
	assert_signal_emitted_with_parameters(_hud, "camera_nudge_requested", [10.0, 0.0])

	high_btn.emit_signal("pressed")
	assert_signal_emitted(_hud, "camera_high_angle_toggled")

	reset_btn.emit_signal("pressed")
	assert_signal_emitted(_hud, "camera_reset_requested")

	# High angle button text updates cleanly
	_hud.set_high_angle_indicator(true)
	assert_eq(high_btn.text, "HIGH: ON [T]")
	_hud.set_high_angle_indicator(false)
	assert_eq(high_btn.text, "HIGH ↑ [T]")


# ============================================================================
# 4. Smart Auto-Collapsing Overhead Plates
# ============================================================================

func test_smart_overhead_plates_auto_collapse_counts() -> void:
	var f := _build_4v8_test_formation()

	# Give one enemy a winding-up pending intent
	f["enemies"][4]["pending_intent"] = {
		"active": true,
		"skill_name": "Sniper Volley",
		"locked_target_ids": ["drifter_vega"],
		"interruptible": true,
	}

	# Test SingleEnemy: 1 primary (e_f1) + 1 intent (e_b0) = 2 expanded, 6 collapsed micro-bars
	var sk_single := {"id": "deadeye", "target_mode": "single_enemy", "is_interrupt": false}
	var p_single := CombatTargetingHUD.compute_target_preview(sk_single, "e_f1", "front", f["combatants"])
	_hud.refresh_targeting(p_single, sk_single, f["players"], f["enemies"], "e_f1", "front", true)

	assert_eq(_hud.get_expanded_plate_count(), 2, "SingleEnemy should expand primary + intent foes")
	assert_eq(_hud.get_collapsed_plate_count(), 6, "SingleEnemy should collapse 6 non-intent mobs")

	# Test Splash: 1 primary (e_f1) + 2 neighbors (e_f0, e_f2) + 1 intent (e_b0) = 4 expanded, 4 collapsed
	var sk_splash := {"id": "coach_gun", "target_mode": "splash", "is_interrupt": true}
	var p_splash := CombatTargetingHUD.compute_target_preview(sk_splash, "e_f1", "front", f["combatants"])
	_hud.refresh_targeting(p_splash, sk_splash, f["players"], f["enemies"], "e_f1", "front", true)

	assert_eq(_hud.get_expanded_plate_count(), 4, "Splash should expand primary + neighbors + intent foes")
	assert_eq(_hud.get_collapsed_plate_count(), 4, "Splash should collapse remaining 4 mobs")

	# Test Row / AllEnemies / Ricochet: all non-intent mobs collapsed to micro-bars
	var sk_row := {"id": "sweeper", "target_mode": "row", "is_interrupt": false}
	var p_row := CombatTargetingHUD.compute_target_preview(sk_row, "", "front", f["combatants"])
	_hud.refresh_targeting(p_row, sk_row, f["players"], f["enemies"], "e_f0", "front", true)

	assert_eq(_hud.get_expanded_plate_count(), 1, "Row mode should only expand intent foe (e_b0)")
	assert_eq(_hud.get_collapsed_plate_count(), 7, "Row mode collapses 7 non-intent mobs to micro-bars")


# ============================================================================
# 5. Pending Intent Telegraphs & Steady / Unstoppable Suppression
# ============================================================================

func test_intent_telegraph_break_suppression_on_steady_and_unstoppable() -> void:
	var f := _build_4v8_test_formation()

	# Case A: Normal interruptible mob targeted by interrupt skill -> ⚡ BREAK
	var e_normal: Dictionary = f["enemies"][1]
	e_normal["pending_intent"] = {
		"active": true,
		"skill_name": "Bite",
		"locked_target_ids": ["drifter_vega"],
		"interruptible": true,
	}
	var sk_interrupt := {"id": "coach_gun", "target_mode": "single_enemy", "is_interrupt": true}
	var p_norm := CombatTargetingHUD.compute_target_preview(sk_interrupt, "e_f1", "front", f["combatants"])
	_hud.refresh_targeting(p_norm, sk_interrupt, f["players"], f["enemies"], "e_f1", "front", true)

	var plate_normal := _hud.get_plate("e_f1")
	assert_not_null(plate_normal)
	var callout_lbl: Label = plate_normal.find_child("IntentCalloutLabel", true, false)
	assert_not_null(callout_lbl)
	assert_true("⚡ BREAK:" in callout_lbl.text, "Interrupt skill on interruptible foe renders ⚡ BREAK")
	assert_eq(callout_lbl.get_theme_color("font_color"), CombatTargetingHUD.COL_CYAN)
	assert_true("⚡ 1 INTENT BREAKABLE" in _hud._telemetry_label.text)

	# Case B: Boss with Steady status -> strictly suppresses ⚡ BREAK
	var e_steady: Dictionary = f["enemies"][2]
	e_steady["statuses"] = [{"kind": "steady", "turns_remaining": 2}]
	e_steady["pending_intent"] = {
		"active": true,
		"skill_name": "Void Mortar",
		"locked_target_ids": ["drifter_vega"],
		"interruptible": true,
	}
	var p_steady := CombatTargetingHUD.compute_target_preview(sk_interrupt, "e_f2", "front", f["combatants"])
	_hud.refresh_targeting(p_steady, sk_interrupt, f["players"], f["enemies"], "e_f2", "front", true)

	var plate_steady := _hud.get_plate("e_f2")
	var steady_callout: Label = plate_steady.find_child("IntentCalloutLabel", true, false)
	assert_not_null(steady_callout)
	assert_false("⚡ BREAK:" in steady_callout.text, "Steady status MUST suppress ⚡ BREAK telegraph")
	assert_true("⚠" in steady_callout.text)
	assert_eq(steady_callout.get_theme_color("font_color"), CombatTargetingHUD.COL_CRIMSON)
	assert_false("⚡ 1 INTENT BREAKABLE" in _hud._telemetry_label.text, "Telemetry ribbon must suppress ⚡ BREAK when Steady")
	assert_true("⚠ 2 WINDING UP" in _hud._telemetry_label.text)

	# Case C: Apex Boss with interruptible == false -> ⚠ UNSTOPPABLE callout
	var e_unstoppable: Dictionary = f["enemies"][0]
	e_unstoppable["pending_intent"] = {
		"active": true,
		"skill_name": "Cataclysm",
		"locked_target_ids": ["drifter_vega", "drifter_krix"],
		"interruptible": false,
	}
	var p_unstop := CombatTargetingHUD.compute_target_preview(sk_interrupt, "e_f0", "front", f["combatants"])
	_hud.refresh_targeting(p_unstop, sk_interrupt, f["players"], f["enemies"], "e_f0", "front", true)

	var plate_unstop := _hud.get_plate("e_f0")
	var unstop_callout: Label = plate_unstop.find_child("IntentCalloutLabel", true, false)
	assert_not_null(unstop_callout)
	assert_true("⚠ UNSTOPPABLE" in unstop_callout.text, "Non-interruptible intent MUST display distinct ⚠ UNSTOPPABLE callout")
	assert_eq(unstop_callout.get_theme_color("font_color"), CombatTargetingHUD.COL_CRIMSON)


# ============================================================================
# 6. Squad Threat Pills & Landscape vs Portrait Layout
# ============================================================================

func test_squad_threat_pills_and_responsive_layout() -> void:
	var f := _build_4v8_test_formation()

	# Single target lock on Vega, squad-wide lock on Syl & Krix
	f["enemies"][0]["pending_intent"] = {
		"active": true,
		"skill_name": "Snipe",
		"locked_target_ids": ["drifter_vega"],
	}
	f["enemies"][1]["pending_intent"] = {
		"active": true,
		"skill_name": "Cluster Bomb",
		"locked_target_ids": ["drifter_krix", "drifter_syl"],
	}

	var threats := _hud.update_squad_threats(f["players"], f["enemies"], true)
	assert_eq(threats["drifter_vega"], "single", "Vega has single-target lock")
	assert_eq(threats["drifter_krix"], "all", "Krix has AoE lock")
	assert_eq(threats["drifter_syl"], "all", "Syl has AoE lock")
	assert_eq(threats.get("drifter_guest", ""), "", "Guest has no threat")

	# Web 16:9 Landscape layout adaptation
	_hud.apply_responsive_layout(Vector2(1280, 720))
	assert_eq(_hud._aim_helper_pad.anchors_preset, Control.PRESET_BOTTOM_RIGHT, "Landscape places aim pad bottom-right")
	assert_eq(_hud._telemetry_ribbon.anchors_preset, Control.PRESET_BOTTOM_LEFT)

	# Mobile Portrait stacked layout adaptation
	_hud.apply_responsive_layout(Vector2(460, 840))
	assert_eq(_hud._aim_helper_pad.anchors_preset, Control.PRESET_BOTTOM_WIDE, "Portrait places aim pad bottom-wide stacked")
	assert_eq(_hud._telemetry_ribbon.anchors_preset, Control.PRESET_BOTTOM_WIDE)


# ============================================================================
# 7. CombatTargetPreview3D Live 3D Previews & WebGL2 Materials
# ============================================================================

func test_combat_target_preview_3d_modes_and_unshaded_materials() -> void:
	var f := _build_4v8_test_formation()
	var dummy_actors: Dictionary = {}
	for c in f["combatants"]:
		var cid: String = c["id"]
		var n := Node3D.new()
		n.position = Vector3(1.0, 0.0, 1.0)
		dummy_actors[cid] = n
		add_child_autofree(n)

	# Test all modes rebuild without error
	for mode in ["single_enemy", "splash", "row", "all_enemies", "ricochet", "single_downed_ally"]:
		var sk := {"id": "test_sk", "target_mode": mode, "is_interrupt": true}
		var p := CombatTargetingHUD.compute_target_preview(sk, "e_f1", "front", f["combatants"])
		_preview_3d.rebuild_overlays(p, f["enemies"], f["players"], dummy_actors, sk, true)

		# Verify materials are unshaded StandardMaterial3D (zero WebGL2 warnings)
		_assert_all_materials_unshaded(_preview_3d)

	_preview_3d.clear_all()
	assert_true(_preview_3d.active_primary_ids.is_empty())


func _assert_all_materials_unshaded(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override != null and mi.material_override is StandardMaterial3D:
			var sm := mi.material_override as StandardMaterial3D
			assert_eq(sm.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "Preview meshes must use unshaded StandardMaterial3D for WebGL2")
	for child in node.get_children():
		_assert_all_materials_unshaded(child)
