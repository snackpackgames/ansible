class_name ClientAutoBattleController
extends RefCounted

## Client-Side AUTO Combat Controller (#71 / #97).
## Runs strictly on client_view, submitting standard battle step actions one player turn at a time.
## Strictly NEVER uses Item or Flee.
## Always starts OFF on battle entry (never persisted).
## Implements the exact 6-step tactical priority stack and auto-pause guardrails.

signal auto_toggled(enabled: bool)
signal auto_paused(reason: String)
signal action_decided(action: Dictionary)

var is_enabled: bool = false : set = set_enabled


func set_enabled(val: bool) -> void:
	if is_enabled == val:
		return
	is_enabled = val
	auto_toggled.emit(is_enabled)


func toggle() -> bool:
	set_enabled(not is_enabled)
	return is_enabled


func on_battle_entered() -> void:
	# Always resets to OFF on battle entry
	set_enabled(false)


func on_drifter_downed(combatant: Dictionary) -> void:
	if String(combatant.get("faction", "")) == "player":
		if is_enabled:
			set_enabled(false)
			auto_paused.emit("AUTO PAUSED — DRIFTER DOWN")


func on_network_overlay_triggered(reason: String = "RECONNECTING…") -> void:
	if is_enabled:
		set_enabled(false)
		auto_paused.emit("AUTO PAUSED — " + reason)


func get_inter_turn_delay(speed_mode: int) -> float:
	match speed_mode:
		0: # SPEED_1X
			return 0.35
		1: # SPEED_2X
			return 0.18
		2: # FAST
			return 0.10
	return 0.35


func _has_status(combatant: Dictionary, status_kind: String) -> bool:
	for s in combatant.get("statuses", []):
		if String(s.get("kind", "")).to_lower() == status_kind.to_lower() and int(s.get("turns_remaining", 1)) > 0:
			return true
	return false


func _is_skill_interrupt(skill: Dictionary) -> bool:
	if bool(skill.get("is_interrupt", false)):
		return true
	var app: String = String(skill.get("apply_status", "")).to_lower()
	if app == "stun":
		return true
	var sid: String = String(skill.get("id", "")).to_lower()
	if sid == "holo_lasso" or sid == "stun_grenade":
		return true
	return false


func _is_ready_partner(c: Dictionary) -> bool:
	if not bool(c.get("alive", true)):
		return false
	if _has_status(c, "stun") or _has_status(c, "shock"):
		return false
	return true


## Decides the next action for actor_id using the exact 6-step tactical priority stack.
func decide_action(state: Dictionary, actor_id: String) -> Dictionary:
	var combatants: Array = state.get("combatants", [])
	var actor: Dictionary = {}
	for c in combatants:
		if String(c.get("id", "")) == actor_id:
			actor = c
			break
	if actor.is_empty():
		return {}

	var living_enemies: Array[Dictionary] = []
	var living_allies: Array[Dictionary] = []
	for c in combatants:
		if bool(c.get("alive", true)):
			if String(c.get("faction", "")) == "enemy":
				living_enemies.append(c)
			elif String(c.get("faction", "")) == "player":
				living_allies.append(c)

	var actor_ap: int = int(actor.get("ap", 0))
	var is_shocked: bool = _has_status(actor, "shock")
	var skills: Array = actor.get("skills", [])
	var crossfires: Array = actor.get("crossfires", [])

	# === 1. INTERRUPT / STUN PENDING INTENT ===
	if not is_shocked:
		for enemy in living_enemies:
			var intent: Dictionary = enemy.get("pending_intent", {})
			if intent.is_empty() and enemy.has("intent_skill"):
				intent = {"skill_id": enemy.get("intent_skill", ""), "interruptible": enemy.get("interruptible", true)}
			if not intent.is_empty():
				var interruptible: bool = bool(intent.get("interruptible", true))
				var is_steady: bool = _has_status(enemy, "steady")
				if interruptible and not is_steady:
					# Check for an affordable interrupt skill
					for sk in skills:
						if int(sk.get("ap_cost", 0)) <= actor_ap and _is_skill_interrupt(sk):
							var act := {
								"actor_id": actor_id,
								"skill_id": String(sk.get("id", "")),
								"target_id": String(enemy.get("id", "")),
								"action_type": "skill",
								"priority_rung": 1,
							}
							action_decided.emit(act)
							return act

	# === 2. DEFENSIVE GUARD ===
	# Check if an uninterrupted Pending Intent threatens this actor
	var actor_threatened: bool = false
	for enemy in living_enemies:
		var intent: Dictionary = enemy.get("pending_intent", {})
		if intent.is_empty() and enemy.has("intent_skill"):
			intent = {
				"skill_id": enemy.get("intent_skill", ""),
				"target_id": enemy.get("intent_target_id", ""),
				"target_mode": enemy.get("intent_target_mode", "single_enemy"),
			}
		if not intent.is_empty():
			var tid: String = String(intent.get("target_id", ""))
			var tmode: String = String(intent.get("target_mode", ""))
			if tid == actor_id or tmode in ["all_allies", "all_enemies", "squad", "all"]:
				actor_threatened = true
				break

	if actor_threatened:
		# Guard is universal, generates +1 AP, braces for 55% damage reduction
		var act := {
			"actor_id": actor_id,
			"skill_id": "guard",
			"target_id": actor_id,
			"action_type": "guard",
			"priority_rung": 2,
		}
		action_decided.emit(act)
		return act

	# === 3. EMERGENCY ALLY SUPPORT (< 50% HP) ===
	if not is_shocked:
		var lowest_ally: Dictionary = {}
		var lowest_ratio: float = 1.0
		for ally in living_allies:
			var max_hp: int = maxi(1, int(ally.get("max_hp", 100)))
			var cur_hp: int = int(ally.get("hp", max_hp))
			var ratio: float = float(cur_hp) / float(max_hp)
			if ratio < 0.5 and ratio < lowest_ratio:
				lowest_ratio = ratio
				lowest_ally = ally

		if not lowest_ally.is_empty():
			for sk in skills:
				var is_heal: bool = bool(sk.get("is_heal", false)) or bool(sk.get("is_shield", false))
				if is_heal and int(sk.get("ap_cost", 0)) <= actor_ap:
					var act := {
						"actor_id": actor_id,
						"skill_id": String(sk.get("id", "")),
						"target_id": String(lowest_ally.get("id", actor_id)),
						"action_type": "skill",
						"priority_rung": 3,
					}
					action_decided.emit(act)
					return act

	# === 4. FULL-CYLINDER CROSSFIRE (5/5 AP) ===
	if actor_ap >= 5 and not is_shocked and not crossfires.is_empty():
		var ready_partners: Array[Dictionary] = []
		for ally in living_allies:
			if String(ally.get("id", "")) != actor_id and _is_ready_partner(ally):
				ready_partners.append(ally)

		if not ready_partners.is_empty():
			# Sort ready partners by highest Action Value (or speed if AV absent)
			ready_partners.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a.get("current_av", a.get("speed", 0))) > int(b.get("current_av", b.get("speed", 0)))
			)
			var chosen_partner := ready_partners[0]
			var partner_id := String(chosen_partner.get("id", ""))

			# Pick crossfire combo with this partner
			var candidate_cfs: Array[Dictionary] = []
			for cf in crossfires:
				if String(cf.get("partner_id", "")) == partner_id or String(cf.get("partner_id", "")) == "":
					candidate_cfs.append(cf)

			if not candidate_cfs.is_empty():
				# Prefer AoE when >= 2 enemies alive
				var chosen_cf := candidate_cfs[0]
				if living_enemies.size() >= 2:
					for cf in candidate_cfs:
						if String(cf.get("target_mode", "")) in ["all_enemies", "row", "splash"]:
							chosen_cf = cf
							break
				var tgt := String(living_enemies[0].get("id", "")) if not living_enemies.is_empty() else ""
				var act := {
					"actor_id": actor_id,
					"skill_id": String(chosen_cf.get("id", "")),
					"target_id": tgt,
					"partner_id": partner_id,
					"action_type": "crossfire",
					"priority_rung": 4,
				}
				action_decided.emit(act)
				return act

	# === 5. CLASS SKILL (AP >= 2) ===
	if actor_ap >= 2 and not is_shocked:
		var affordable_skills: Array[Dictionary] = []
		for sk in skills:
			var cost: int = int(sk.get("ap_cost", 0))
			if cost >= 1 and cost <= actor_ap and not bool(sk.get("is_heal", false)):
				affordable_skills.append(sk)

		if not affordable_skills.is_empty():
			# Prefer AoE on >= 2 enemies, otherwise pick highest power or lowest-HP kill-confirm
			var chosen_sk: Dictionary = affordable_skills[0]
			if living_enemies.size() >= 2:
				for sk in affordable_skills:
					if String(sk.get("target_mode", "")) in ["all_enemies", "row", "splash"]:
						chosen_sk = sk
						break

			var tgt_id := ""
			if String(chosen_sk.get("target_mode", "")) == "all_enemies":
				tgt_id = ""
			else:
				# Find lowest HP enemy for kill-confirm
				var min_hp: int = 999999
				for e in living_enemies:
					var hp_val := int(e.get("hp", 100))
					if hp_val < min_hp:
						min_hp = hp_val
						tgt_id = String(e.get("id", ""))

			var act := {
				"actor_id": actor_id,
				"skill_id": String(chosen_sk.get("id", "")),
				"target_id": tgt_id,
				"action_type": "skill",
				"priority_rung": 5,
			}
			action_decided.emit(act)
			return act

	# === 6. BASIC ATTACK FALLBACK ===
	var tgt_id := ""
	# Target marked enemy if present, otherwise lowest HP enemy
	for e in living_enemies:
		if _has_status(e, "marked"):
			tgt_id = String(e.get("id", ""))
			break
	if tgt_id == "" and not living_enemies.is_empty():
		var min_hp: int = 999999
		for e in living_enemies:
			var hp_val := int(e.get("hp", 100))
			if hp_val < min_hp:
				min_hp = hp_val
				tgt_id = String(e.get("id", ""))

	var basic_act := {
		"actor_id": actor_id,
		"skill_id": "basic_attack",
		"target_id": tgt_id,
		"action_type": "attack",
		"priority_rung": 6,
	}
	action_decided.emit(basic_act)
	return basic_act
