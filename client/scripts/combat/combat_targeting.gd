class_name CombatTargeting
extends RefCounted
## Who a move hits, and what enemies are winding up. Rules only: the HUD and the 3D previews draw them.
## Combatants carry "row" ("front"/"back"); an enemy may carry
## "pending_intent": {active, skill_name, locked_target_ids, interruptible}.

const GROUP_MODES := ["row", "all_enemies", "ricochet"]  ## one lock covers several targets


## {mode, row, primary: ids hit, secondary: ids splashed, bounces, bounce_odds}
static func compute_preview(skill: Dictionary, target_id: String, combatants: Array) -> Dictionary:
	var mode := String(skill.get("target_mode", ""))
	var foes := combatants.filter(func(c: Dictionary) -> bool: return String(c["faction"]) == "enemy" and bool(c["alive"]))
	var row := "front"
	for f in foes:
		if String(f["id"]) == target_id:
			row = row_of(f)
	var preview := {"mode": mode, "row": row, "primary": [], "secondary": [], "bounces": 0, "bounce_odds": 0}
	match mode:
		"":
			pass
		"row":
			preview["primary"] = _ids(foes.filter(func(f: Dictionary) -> bool: return row_of(f) == row))
		"all_enemies":
			preview["primary"] = _ids(foes)
		"ricochet":
			preview["primary"] = _ids(foes)
			preview["bounces"] = int(skill.get("bounces", 4))
			preview["bounce_odds"] = roundi(100.0 / maxf(1.0, foes.size()))
		_:
			if target_id != "":
				preview["primary"] = [target_id]
			if mode == "splash":
				var line := _ids(row_in_order(foes, row))
				var at := line.find(target_id)
				if at > 0:
					preview["secondary"].append(line[at - 1])
				if at != -1 and at < line.size() - 1:
					preview["secondary"].append(line[at + 1])
	return preview


static func row_of(c: Dictionary) -> String:
	return String(c.get("row", "front"))


static func row_in_order(foes: Array, row: String) -> Array:
	var line := foes.filter(func(f: Dictionary) -> bool: return row_of(f) == row)
	line.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("slot_index", 0)) < int(b.get("slot_index", 0)))
	return line


static func _ids(list: Array) -> Array:
	return list.map(func(c: Dictionary) -> String: return String(c["id"]))


static func is_hit(preview: Dictionary, id: String) -> bool:
	return preview.get("primary", []).has(id) or preview.get("secondary", []).has(id)


## Enemies that keep a full nameplate while aiming; the others shrink to a health bar.
static func keeps_full_plate(preview: Dictionary, foe: Dictionary) -> bool:
	if intent_state(foe, {}, preview) != "":
		return true
	return not GROUP_MODES.has(preview.get("mode", "")) and is_hit(preview, String(foe["id"]))


## "" (nothing), "winding_up", "unstoppable", or "breakable" when the aimed move would interrupt it.
static func intent_state(foe: Dictionary, skill: Dictionary, preview: Dictionary) -> String:
	var intent: Dictionary = foe.get("pending_intent", {})
	if not bool(foe["alive"]) or not bool(intent.get("active", false)):
		return ""
	if not bool(intent.get("interruptible", true)):
		return "unstoppable"
	var steady: bool = foe.get("statuses", []).any(func(s: Dictionary) -> bool: return String(s["kind"]) == "steady")
	if bool(skill.get("is_interrupt", false)) and is_hit(preview, String(foe["id"])) and not steady:
		return "breakable"
	return "winding_up"


## Drifter id -> "single" or "all". Being singled out matters more than being one of several.
static func squad_threats(combatants: Array) -> Dictionary:
	var out := {}
	for c in combatants:
		if String(c["faction"]) != "enemy" or intent_state(c, {}, {}) == "":
			continue
		var locked: Array = c["pending_intent"].get("locked_target_ids", [])
		for id in locked:
			if locked.size() == 1 or not out.has(id):
				out[id] = "single" if locked.size() == 1 else "all"
	return out
