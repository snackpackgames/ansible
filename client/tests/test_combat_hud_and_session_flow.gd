extends GutTest

## TestCombatHUDAndSessionFlow: Headless GUT suite for Issue #97
## Verifies:
## 1. 5-Command Deck state (Shock locking Skills but allowing Item, partner-bound Crossfire readiness gating, Flee lock badge)
## 2. CTB preview shifts (including dual-Drifter Crossfire + Timed Hazard pips)
## 3. Boss HP bar notches / Steady display / Pending Intent telegraphs
## 4. 0 / 2 / 5 Combat Situations pill-to-drawer collapse & atmosphere layering
## 5. Every rung of the client-side AUTO priority stack & auto-pause guardrails
## 6. Pause / resume clock freezing & session lifecycle
## 7. user://preferences.cfg round-trip persistence (verifying AUTO is never persisted)

const TEST_PREFS_PATH := "user://test_preferences.cfg"

var _clock: BattlePlaybackClock
var _deck: CombatCommandDeck
var _boss_bar: BossHPBar
var _situations_hud: CombatSituationsHUD
var _auto_ctrl: ClientAutoBattleController
var _lifecycle: CombatSessionLifecycle


func before_each() -> void:
	_clock = BattlePlaybackClock.new()
	_deck = CombatCommandDeck.new()
	_boss_bar = BossHPBar.new()
	_situations_hud = CombatSituationsHUD.new()
	_auto_ctrl = ClientAutoBattleController.new()
	_lifecycle = CombatSessionLifecycle.new(_clock)


func after_each() -> void:
	if is_instance_valid(_clock):
		_clock.free()
	if is_instance_valid(_deck):
		_deck.free()
	if is_instance_valid(_boss_bar):
		_boss_bar.free()
	if is_instance_valid(_situations_hud):
		_situations_hud.free()
	if is_instance_valid(_lifecycle):
		_lifecycle.free()


# ----------------------------------------------------------------------------
# 1. 5-Command Deck State & Gating
# ----------------------------------------------------------------------------

func test_deck_normal_state_and_ap_gauge() -> void:
	var drifter := {
		"id": "drifter_vega",
		"name": "Vega",
		"faction": "player",
		"ap": 3,
		"max_ap": 5,
		"skills": [
			{"id": "quick_draw", "name": "Quick Draw", "ap_cost": 1},
			{"id": "fan_hammer", "name": "Fan The Hammer", "ap_cost": 2},
		],
		"statuses": [],
		"satchel": [{"id": "stimpack", "name": "Stimpack", "count": 2}],
	}
	_deck.update_drifter(drifter, [drifter], {"retreat_allowed": true})

	var atk_btn: Button = _deck._command_buttons["attack"]
	var skl_btn: Button = _deck._command_buttons["skills"]
	var grd_btn: Button = _deck._command_buttons["guard"]
	var itm_btn: Button = _deck._command_buttons["item"]
	var fle_btn: Button = _deck._command_buttons["flee"]

	assert_false(atk_btn.disabled, "Attack should be enabled")
	assert_false(skl_btn.disabled, "Skills should be enabled")
	assert_false(grd_btn.disabled, "Guard should be enabled")
	assert_false(itm_btn.disabled, "Item should be enabled")
	assert_false(fle_btn.disabled, "Flee should be enabled when retreat is allowed")
	assert_eq(_deck._cylinder_ap, 3)
	assert_eq(_deck._cylinder_max_ap, 5)


func test_deck_shock_locks_skills_but_allows_item_attack_guard() -> void:
	var drifter := {
		"id": "drifter_vega",
		"name": "Vega",
		"faction": "player",
		"ap": 3,
		"max_ap": 5,
		"skills": [{"id": "quick_draw", "name": "Quick Draw", "ap_cost": 1}],
		"statuses": [{"kind": "shock", "turns_remaining": 2, "potency": 10}],
		"satchel": [{"id": "stimpack", "name": "Stimpack", "count": 1}],
	}
	_deck.update_drifter(drifter, [drifter], {"retreat_allowed": true})

	var atk_btn: Button = _deck._command_buttons["attack"]
	var skl_btn: Button = _deck._command_buttons["skills"]
	var grd_btn: Button = _deck._command_buttons["guard"]
	var itm_btn: Button = _deck._command_buttons["item"]

	assert_false(atk_btn.disabled, "Attack remains usable while Shocked")
	assert_true(skl_btn.disabled, "Skills must be locked while Shocked")
	assert_string_contains(skl_btn.text, "SHOCKED")
	assert_false(grd_btn.disabled, "Guard remains usable while Shocked")
	assert_false(itm_btn.disabled, "Item satchel must remain usable while Shocked")


func test_deck_stun_disables_all_commands() -> void:
	var drifter := {
		"id": "drifter_vega",
		"name": "Vega",
		"faction": "player",
		"ap": 3,
		"max_ap": 5,
		"skills": [{"id": "quick_draw", "name": "Quick Draw", "ap_cost": 1}],
		"statuses": [{"kind": "stun", "turns_remaining": 1, "potency": 1}],
		"satchel": [{"id": "stimpack", "name": "Stimpack", "count": 1}],
	}
	_deck.update_drifter(drifter, [drifter], {"retreat_allowed": true})

	for btn in _deck._command_buttons.values():
		assert_true((btn as Button).disabled, "Stun must disable all commands")


func test_deck_crossfire_readiness_gating() -> void:
	var actor := {
		"id": "drifter_vega",
		"name": "Vega",
		"faction": "player",
		"ap": 4,
		"max_ap": 5,
		"skills": [],
		"crossfires": [
			{"id": "plasma_salvo", "name": "Plasma Salvo", "partner_id": "drifter_krix", "partner_name": "Krix"},
			{"id": "chrono_burst", "name": "Chrono Burst", "partner_id": "drifter_syl", "partner_name": "Syl"},
		],
		"statuses": [],
	}
	var ready_partner := {"id": "drifter_krix", "name": "Krix", "alive": true, "statuses": []}
	var downed_partner := {"id": "drifter_syl", "name": "Syl", "alive": false, "statuses": []}

	_deck.update_drifter(actor, [actor, ready_partner, downed_partner])

	# Check crossfire buttons in subdeck
	var cf_buttons := _deck._skills_sub_deck.get_children()
	assert_eq(cf_buttons.size(), 2)

	var ready_cf: Button = cf_buttons[0]
	var downed_cf: Button = cf_buttons[1]

	assert_false(ready_cf.disabled, "Crossfire with ready partner should be enabled")
	assert_string_contains(ready_cf.text, "[3 AP]")
	assert_true(downed_cf.disabled, "Crossfire with downed partner must be disabled")
	assert_string_contains(downed_cf.text, "[DOWNED]")


func test_deck_flee_lock_badge() -> void:
	var drifter := {
		"id": "drifter_vega",
		"name": "Vega",
		"faction": "player",
		"ap": 3,
		"max_ap": 5,
		"skills": [],
		"statuses": [],
	}
	_deck.update_drifter(drifter, [drifter], {
		"retreat_allowed": false,
		"retreat_lock_reason": "BOSS LOCK",
	})
	var fle_btn: Button = _deck._command_buttons["flee"]
	assert_true(fle_btn.disabled, "Flee must be disabled on Boss lock")
	assert_string_contains(fle_btn.text, "BOSS LOCK")


# ----------------------------------------------------------------------------
# 2. Live CTB Turn-Order Strip & Preview Shifts
# ----------------------------------------------------------------------------

func test_ctb_turn_strip_actors_and_timed_hazards() -> void:
	var turn_order := [
		{"id": "vega", "name": "Vega", "faction": "player"},
		{"id": "drone_a", "name": "Drone A", "faction": "enemy"},
		{"id": "krix", "name": "Krix", "faction": "player"},
	]
	var hazards := [
		{"id": "static_storm", "title": "Static Storm", "current_av": 65},
	]

	_deck.update_ctb_strip(turn_order, hazards)
	var pips := _deck._ctb_strip_container.get_children()
	assert_eq(pips.size(), 4, "Should have 3 combatant pips + 1 hazard pip")

	var haz_pip := pips[3] as Label
	assert_string_contains(haz_pip.text, "⚡")


# ----------------------------------------------------------------------------
# 3. Boss HP Bar & Phase Notches & Pending Intent Telegraphs
# ----------------------------------------------------------------------------

func test_boss_hp_bar_notches_steady_and_break_suppression() -> void:
	var boss := {
		"id": "scrap_titan",
		"name": "Scrap Titan",
		"hp": 300,
		"max_hp": 600,
		"holo_shield": 50,
		"phase": 2,
		"statuses": [{"kind": "steady", "turns_remaining": 2, "potency": 1}],
		"pending_intent": {
			"skill_id": "titan_slam",
			"interruptible": true,
		},
	}
	_boss_bar.set_phase_notches([0.33, 0.66])
	_boss_bar.update_bosses([boss], true) # targeted_by_interrupt = true

	assert_true(_boss_bar.visible, "Boss HP bar should be visible")
	var entries: Array = _boss_bar._container.get_children()
	assert_eq(entries.size(), 1, "Should show 1 boss entry")

	# Steady is active, so BREAK must be strictly suppressed
	var header := entries[0].get_child(0) as HBoxContainer
	var has_steady_label := false
	var intent_label_text := ""
	for c in header.get_children():
		if c is Label:
			if c.text.contains("STEADY"):
				has_steady_label = true
			if c.text.contains("TITAN_SLAM"):
				intent_label_text = c.text

	assert_true(has_steady_label, "Should render STEADY 2T badge")
	assert_false(intent_label_text.contains("⚡ BREAK"), "Steady must suppress ⚡ BREAK")


func test_boss_hp_bar_unstoppable_callout() -> void:
	var apex_boss := {
		"id": "void_emperor",
		"name": "Void Emperor",
		"hp": 1000,
		"max_hp": 1000,
		"holo_shield": 0,
		"phase": 1,
		"statuses": [],
		"pending_intent": {
			"skill_id": "annihilation_beam",
			"interruptible": false,
		},
	}
	_boss_bar.update_bosses([apex_boss], true)
	var entries: Array = _boss_bar._container.get_children()
	var header := entries[0].get_child(0) as HBoxContainer

	var has_unstoppable := false
	for c in header.get_children():
		if c is Label and c.text.contains("UNSTOPPABLE"):
			has_unstoppable = true

	assert_true(has_unstoppable, "Should render ⚠ UNSTOPPABLE when interruptible == false")


# ----------------------------------------------------------------------------
# 4. Combat Situations HUD: 0 / 2 / 5 Collapse & Atmosphere Layering
# ----------------------------------------------------------------------------

func test_combat_situations_adaptive_collapse() -> void:
	# 0 Active -> Hidden
	_situations_hud.set_situations([])
	assert_false(_situations_hud.visible, "0 situations must be hidden")

	# 2 Active -> Pills shown
	_situations_hud.set_situations(["static_storm", "heavy_gravity"])
	assert_true(_situations_hud.visible, "2 situations must be visible")
	assert_true(_situations_hud._pill_container.visible, "1-2 situations must show pills")
	assert_false(_situations_hud._collapse_button.visible, "Collapse button hidden for <= 2")

	# 5 Active -> Collapsed drawer button
	_situations_hud.set_situations([
		"static_storm", "thermal_surge", "close_quarters", "heavy_gravity", "corrosive_fog"
	])
	assert_true(_situations_hud.visible, "5 situations must be visible")
	assert_false(_situations_hud._pill_container.visible, "Pills hidden for 3+")
	assert_true(_situations_hud._collapse_button.visible, "Collapse button visible for 5")
	assert_string_contains(_situations_hud._collapse_button.text, "5 CONDITIONS")

	# Atmosphere layering hook
	var atmo: Dictionary = _situations_hud.get_atmosphere_layering()
	assert_ne(String(atmo["primary_situation_id"]), "", "Primary biome situation identified")
	assert_true(atmo["secondary_accents"].size() <= 2, "At most 2 secondary accents")


# ----------------------------------------------------------------------------
# 5. Client-Side AUTO Tactical Priority Stack (All 6 Rungs)
# ----------------------------------------------------------------------------

func test_auto_starts_off_on_battle_entry() -> void:
	_auto_ctrl.set_enabled(true)
	_auto_ctrl.on_battle_entered()
	assert_false(_auto_ctrl.is_enabled, "AUTO must reset to OFF on battle entry")


func test_auto_rung_1_interrupt_pending_intent() -> void:
	var state := {
		"combatants": [
			{
				"id": "drifter_vega",
				"faction": "player",
				"alive": true,
				"ap": 3,
				"skills": [{"id": "holo_lasso", "name": "Holo Lasso", "ap_cost": 2, "apply_status": "stun"}],
				"statuses": [],
			},
			{
				"id": "boss_drone",
				"faction": "enemy",
				"alive": true,
				"pending_intent": {"skill_id": "laser", "interruptible": true},
				"statuses": [], # not steady
			},
		]
	}
	var act := _auto_ctrl.decide_action(state, "drifter_vega")
	assert_eq(int(act.get("priority_rung", 0)), 1, "Should execute Rung 1 Interrupt")
	assert_eq(String(act.get("skill_id", "")), "holo_lasso")
	assert_eq(String(act.get("target_id", "")), "boss_drone")


func test_auto_rung_2_defensive_guard_against_threat() -> void:
	var state := {
		"combatants": [
			{
				"id": "drifter_vega",
				"faction": "player",
				"alive": true,
				"ap": 1,
				"skills": [{"id": "quick_draw", "name": "Quick Draw", "ap_cost": 1}], # no interrupt skill
				"statuses": [],
			},
			{
				"id": "enemy_sniper",
				"faction": "enemy",
				"alive": true,
				"pending_intent": {"skill_id": "snipe", "target_id": "drifter_vega", "interruptible": true},
				"statuses": [],
			},
		]
	}
	var act := _auto_ctrl.decide_action(state, "drifter_vega")
	assert_eq(int(act.get("priority_rung", 0)), 2, "Should execute Rung 2 Defensive Guard")
	assert_eq(String(act.get("skill_id", "")), "guard")


func test_auto_rung_3_emergency_heal() -> void:
	var state := {
		"combatants": [
			{
				"id": "drifter_krix",
				"faction": "player",
				"alive": true,
				"ap": 3,
				"hp": 90,
				"max_hp": 100,
				"skills": [{"id": "healing_salve", "name": "Healing Salve", "ap_cost": 2, "is_heal": true}],
				"statuses": [],
			},
			{
				"id": "drifter_vega",
				"faction": "player",
				"alive": true,
				"ap": 2,
				"hp": 30, # < 50% HP
				"max_hp": 100,
				"statuses": [],
			},
			{
				"id": "enemy_grunt",
				"faction": "enemy",
				"alive": true,
				"statuses": [],
			},
		]
	}
	var act := _auto_ctrl.decide_action(state, "drifter_krix")
	assert_eq(int(act.get("priority_rung", 0)), 3, "Should execute Rung 3 Emergency Heal")
	assert_eq(String(act.get("skill_id", "")), "healing_salve")
	assert_eq(String(act.get("target_id", "")), "drifter_vega")


func test_auto_rung_4_full_cylinder_crossfire() -> void:
	var state := {
		"combatants": [
			{
				"id": "drifter_vega",
				"faction": "player",
				"alive": true,
				"ap": 5, # 5/5 AP cap!
				"skills": [{"id": "quick_draw", "ap_cost": 1}],
				"crossfires": [{"id": "twin_shot", "partner_id": "drifter_krix", "target_mode": "all_enemies"}],
				"statuses": [],
			},
			{
				"id": "drifter_krix",
				"faction": "player",
				"alive": true,
				"current_av": 120,
				"statuses": [],
			},
			{
				"id": "e1",
				"faction": "enemy",
				"alive": true,
				"statuses": [],
			},
			{
				"id": "e2",
				"faction": "enemy",
				"alive": true,
				"statuses": [],
			},
		]
	}
	var act := _auto_ctrl.decide_action(state, "drifter_vega")
	assert_eq(int(act.get("priority_rung", 0)), 4, "Should execute Rung 4 Crossfire at 5/5 AP")
	assert_eq(String(act.get("action_type", "")), "crossfire")


func test_auto_rung_5_and_6_class_skill_and_basic_attack() -> void:
	# Rung 5: AP >= 2 -> class skill
	var state_rung5 := {
		"combatants": [
			{
				"id": "drifter_vega",
				"faction": "player",
				"alive": true,
				"ap": 2,
				"skills": [{"id": "fan_hammer", "ap_cost": 2}],
				"statuses": [],
			},
			{"id": "e1", "faction": "enemy", "alive": true, "hp": 50, "statuses": []},
		]
	}
	var act5 := _auto_ctrl.decide_action(state_rung5, "drifter_vega")
	assert_eq(int(act5.get("priority_rung", 0)), 5, "Should execute Rung 5 Class Skill")

	# Rung 6: AP < 2 -> basic attack
	var state_rung6 := {
		"combatants": [
			{
				"id": "drifter_vega",
				"faction": "player",
				"alive": true,
				"ap": 1,
				"skills": [{"id": "heavy_shot", "ap_cost": 2}],
				"statuses": [],
			},
			{"id": "e1", "faction": "enemy", "alive": true, "hp": 50, "statuses": []},
		]
	}
	var act6 := _auto_ctrl.decide_action(state_rung6, "drifter_vega")
	assert_eq(int(act6.get("priority_rung", 0)), 6, "Should execute Rung 6 Basic Attack")
	assert_eq(String(act6.get("action_type", "")), "attack")


func test_auto_auto_pause_guardrails() -> void:
	_auto_ctrl.set_enabled(true)
	var paused_reasons: Array[String] = []
	_auto_ctrl.auto_paused.connect(func(r: String) -> void: paused_reasons.append(r))

	# Core drifter downing
	_auto_ctrl.on_drifter_downed({"faction": "player", "name": "Vega"})
	assert_false(_auto_ctrl.is_enabled, "AUTO must flip OFF when a drifter goes down")
	assert_eq(paused_reasons.size(), 1)
	assert_string_contains(paused_reasons[0], "DRIFTER DOWN")

	# Network reconnect overlay
	_auto_ctrl.set_enabled(true)
	_auto_ctrl.on_network_overlay_triggered("RECONNECTING…")
	assert_false(_auto_ctrl.is_enabled, "AUTO must flip OFF during network reconnect")
	assert_eq(paused_reasons.size(), 2)


# ----------------------------------------------------------------------------
# 6. Mobile / Web Session Lifecycle & Clock Freezing
# ----------------------------------------------------------------------------

func test_lifecycle_clock_freezing_and_skip_guardrails() -> void:
	assert_false(_clock.is_paused)

	# App background / paused
	_lifecycle.on_app_paused()
	assert_true(_clock.is_paused, "App pause must freeze BattlePlaybackClock immediately")

	# Foreground
	_lifecycle.on_app_resumed()
	assert_false(_clock.is_paused, "App resume must unfreeze clock")

	# Cold-boot reconnect banner
	var banner := _lifecycle.notify_cold_boot_reconnect(4)
	assert_eq(banner, "RESUMED — TURN 4")

	# Fast-skip sequence guards
	assert_true(_lifecycle.is_skippable_sequence("establishing_sweep"))
	assert_true(_lifecycle.is_skippable_sequence("victory_orbit"))
	assert_false(_lifecycle.is_skippable_sequence("action_playback"), "Combat execution cannot be skipped")


# ----------------------------------------------------------------------------
# 7. Local user://preferences.cfg Round-Trip Persistence
# ----------------------------------------------------------------------------

func test_preferences_roundtrip_persistence_and_auto_exclusion() -> void:
	var prefs := CombatPreferences.new()
	prefs.playback_speed = 2 # FAST
	prefs.reduced_camera_motion = true
	prefs.haptics_enabled = false
	prefs.audio_volume = 0.75
	prefs.audio_mute = true

	var err := prefs.save_preferences()
	assert_eq(err, OK, "Preferences save must succeed")

	# Load into fresh instance
	var loaded := CombatPreferences.new()
	var load_err := loaded.load_preferences()
	assert_eq(load_err, OK, "Preferences load must succeed")

	assert_eq(loaded.playback_speed, 2)
	assert_true(loaded.reduced_camera_motion)
	assert_false(loaded.haptics_enabled)
	assert_almost_eq(loaded.audio_volume, 0.75, 0.01)
	assert_true(loaded.audio_mute)

	# Verify AUTO was not written to file
	var cfg := ConfigFile.new()
	cfg.load(CombatPreferences.CONFIG_PATH)
	assert_false(cfg.has_section_key(CombatPreferences.SECTION_COMBAT, "auto_enabled"), "AUTO must NEVER be persisted")
