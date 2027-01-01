class_name CombatCommandDeck
extends Control

## Full 5-Command Deck & Live CTB Turn-Order Strip (#86 / #97).
## Commands:
## 1. Attack (+1 AP, 0 cost)
## 2. Skills (3 class skills + partner-bound Crossfire rows showing 3 AP & greyed reason badges)
## 3. Guard (+1 AP, 75% CTB)
## 4. Item (Expedition Supply Satchel stack counts, usable while Shocked)
## 5. Flee (shows escape % or greyed retreat_lock_reason badge like "BOSS LOCK" / "AMBUSHED")
## Cylinder AP gauge: fluted 5-chamber Revolver AP gauge.
## Live CTB Turn-Order Strip: actor order, amber Timed Hazard pips, and projected placement shift previews.

signal command_selected(cmd_type: String, cmd_id: String)
signal target_requested(cmd_type: String, cmd_id: String)
signal ctb_preview_changed(preview_data: Dictionary)

const SIC := preload("res://scripts/ui/starlight_ink_components.gd")

var _root_split: HBoxContainer
var _left_column: VBoxContainer
var _right_deck: VBoxContainer

# Cylinder AP & Actor Header
var _actor_name_label: Label
var _cylinder_container: Control
var _cylinder_ap: int = 3
var _cylinder_max_ap: int = 5

# Command buttons / rows
var _command_buttons: Dictionary = {} # "attack", "skills", "guard", "item", "flee"
var _skills_sub_deck: VBoxContainer
var _items_sub_deck: VBoxContainer
var _current_drifter: Dictionary = {}
var _retreat_allowed: bool = true
var _retreat_lock_reason: String = ""

# Live CTB Turn Strip
var _ctb_strip_container: HBoxContainer
var _turn_order_combatants: Array[Dictionary] = []
var _timed_hazards: Array[Dictionary] = []


func _init() -> void:
	custom_minimum_size = Vector2(480, 240)
	_build_ui()


func _build_ui() -> void:
	_root_split = HBoxContainer.new()
	_root_split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_split.add_theme_constant_override("separation", 16)
	add_child(_root_split)

	# Left Column: Drifter info + Cylinder AP
	_left_column = VBoxContainer.new()
	_left_column.custom_minimum_size = Vector2(160, 0)
	_left_column.add_theme_constant_override("separation", 8)
	_root_split.add_child(_left_column)

	_actor_name_label = Label.new()
	_actor_name_label.text = "DRIFTER"
	_actor_name_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45, 1.0))
	_actor_name_label.add_theme_font_size_override("font_size", 16)
	_left_column.add_child(_actor_name_label)

	_cylinder_container = Control.new()
	_cylinder_container.custom_minimum_size = Vector2(140, 36)
	_cylinder_container.draw.connect(_draw_cylinder_ap)
	_left_column.add_child(_cylinder_container)

	# Right Deck: 5 canonical commands + drill-down subdecks
	_right_deck = VBoxContainer.new()
	_right_deck.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_deck.add_theme_constant_override("separation", 6)
	_root_split.add_child(_right_deck)

	_build_5_command_buttons()

	# Subdecks for Skills and Items
	_skills_sub_deck = VBoxContainer.new()
	_skills_sub_deck.name = "SkillsSubDeck"
	_skills_sub_deck.visible = false
	_skills_sub_deck.add_theme_constant_override("separation", 4)
	_right_deck.add_child(_skills_sub_deck)

	_items_sub_deck = VBoxContainer.new()
	_items_sub_deck.name = "ItemsSubDeck"
	_items_sub_deck.visible = false
	_items_sub_deck.add_theme_constant_override("separation", 4)
	_right_deck.add_child(_items_sub_deck)

	# Bottom CTB Turn Strip
	_ctb_strip_container = HBoxContainer.new()
	_ctb_strip_container.name = "CTBTurnStrip"
	_ctb_strip_container.custom_minimum_size = Vector2(0, 32)
	_ctb_strip_container.add_theme_constant_override("separation", 6)
	_left_column.add_child(_ctb_strip_container)


func _draw_cylinder_ap() -> void:
	# Fluted 5-chamber Revolver Cylinder AP gauge
	var w := _cylinder_container.size.x
	var h := _cylinder_container.size.y
	var chamber_w := w / float(_cylinder_max_ap)

	for i in range(_cylinder_max_ap):
		var x := i * chamber_w + 2.0
		var r_rect := Rect2(x, 4.0, chamber_w - 4.0, h - 8.0)
		if i < _cylinder_ap:
			# Standing brass cartridge with active-accent cyan tip
			_cylinder_container.draw_rect(r_rect, Color(0.84, 0.68, 0.36, 1.0))
			_cylinder_container.draw_rect(Rect2(x, 4.0, chamber_w - 4.0, 4.0), Color(0.22, 0.94, 1.0, 1.0))
		else:
			# Dim empty chamber outline
			_cylinder_container.draw_rect(r_rect, Color(0.20, 0.18, 0.24, 0.60))
			_cylinder_container.draw_rect(r_rect, Color(0.40, 0.38, 0.44, 0.40), false, 1.0)


func _build_5_command_buttons() -> void:
	# 1. ATTACK (+1 AP)
	var atk_btn := _create_command_row("Attack", "+1 AP", func() -> void:
		_on_attack_pressed()
	)
	_right_deck.add_child(atk_btn)
	_command_buttons["attack"] = atk_btn

	# 2. SKILLS (Opens class skills + Crossfire)
	var skl_btn := _create_command_row("Skills", "3 Skills + Crossfire", func() -> void:
		_toggle_skills_subdeck()
	)
	_right_deck.add_child(skl_btn)
	_command_buttons["skills"] = skl_btn

	# 3. GUARD (+1 AP, 75% CTB)
	var grd_btn := _create_command_row("Guard", "+1 AP · 75% CTB", func() -> void:
		_on_guard_pressed()
	)
	_right_deck.add_child(grd_btn)
	_command_buttons["guard"] = grd_btn

	# 4. ITEM (Expedition Supply Satchel)
	var itm_btn := _create_command_row("Item", "Supply Satchel", func() -> void:
		_toggle_items_subdeck()
	)
	_right_deck.add_child(itm_btn)
	_command_buttons["item"] = itm_btn

	# 5. FLEE (Speed-RNG escape % or lock badge)
	var fle_btn := _create_command_row("Flee", "EVAL: 65%", func() -> void:
		_on_flee_pressed()
	)
	_right_deck.add_child(fle_btn)
	_command_buttons["flee"] = fle_btn


func _create_command_row(label: String, cost_text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 36)
	btn.text = "%s   [%s]" % [label, cost_text]
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.10, 0.16, 0.92)
	sb.border_color = Color(0.70, 0.65, 0.50, 0.60)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 12
	sb.content_margin_right = 10
	btn.add_theme_stylebox_override("normal", sb)

	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.border_color = Color(0.22, 0.94, 1.0, 1.0)
	sb_h.bg_color = Color(0.18, 0.15, 0.24, 0.96)
	btn.add_theme_stylebox_override("hover", sb_h)

	var sb_d := sb.duplicate() as StyleBoxFlat
	sb_d.bg_color = Color(0.08, 0.08, 0.10, 0.50)
	sb_d.border_color = Color(0.35, 0.35, 0.35, 0.30)
	btn.add_theme_stylebox_override("disabled", sb_d)

	btn.pressed.connect(callback)
	return btn


func update_drifter(drifter: Dictionary, all_combatants: Array = [], encounter_config: Dictionary = {}) -> void:
	_current_drifter = drifter
	_actor_name_label.text = String(drifter.get("name", "DRIFTER")).to_upper()
	_cylinder_ap = int(drifter.get("ap", 3))
	_cylinder_max_ap = int(drifter.get("max_ap", 5))
	_cylinder_container.queue_redraw()

	var is_shocked := _has_status(drifter, "shock")
	var is_stunned := _has_status(drifter, "stun")

	# Retreat settings
	_retreat_allowed = bool(encounter_config.get("retreat_allowed", true))
	_retreat_lock_reason = String(encounter_config.get("retreat_lock_reason", ""))

	# 1. Attack button
	var atk_btn: Button = _command_buttons["attack"]
	atk_btn.disabled = is_stunned

	# 2. Skills button: LOCKED if Shocked or Stunned
	var skl_btn: Button = _command_buttons["skills"]
	if is_stunned:
		skl_btn.disabled = true
		skl_btn.text = "Skills   [STUNNED]"
	elif is_shocked:
		skl_btn.disabled = true
		skl_btn.text = "Skills   [SHOCKED]"
	else:
		skl_btn.disabled = false
		skl_btn.text = "Skills   [3 Skills + Crossfire]"

	# 3. Guard button
	var grd_btn: Button = _command_buttons["guard"]
	grd_btn.disabled = is_stunned

	# 4. Item button: USABLE while Shocked! Only disabled if Stunned or 0 items
	var itm_btn: Button = _command_buttons["item"]
	var satchel: Array = drifter.get("satchel", [{"id": "medpack", "name": "Medpack", "count": 2}])
	var has_items := not satchel.is_empty()
	itm_btn.disabled = is_stunned or not has_items
	itm_btn.text = "Item   [Satchel (%d)]" % satchel.size()

	# 5. Flee button: shows escape % or lock badge
	var fle_btn: Button = _command_buttons["flee"]
	if not _retreat_allowed:
		fle_btn.disabled = true
		fle_btn.text = "Flee   [%s]" % (_retreat_lock_reason if _retreat_lock_reason != "" else "BOSS LOCK")
	elif is_stunned:
		fle_btn.disabled = true
		fle_btn.text = "Flee   [STUNNED]"
	else:
		fle_btn.disabled = false
		fle_btn.text = "Flee   [EVAL: 65%]"

	# Populate subdecks
	_populate_skills_subdeck(drifter, all_combatants, is_shocked)
	_populate_items_subdeck(satchel)


func _has_status(c: Dictionary, kind: String) -> bool:
	for s in c.get("statuses", []):
		if String(s.get("kind", "")).to_lower() == kind.to_lower() and int(s.get("turns_remaining", 1)) > 0:
			return true
	return false


func _populate_skills_subdeck(drifter: Dictionary, all_combatants: Array, is_shocked: bool) -> void:
	for child in _skills_sub_deck.get_children():
		child.queue_free()

	# Class skills (3 equipped)
	var skills: Array = drifter.get("skills", [])
	for sk in skills:
		var sk_id := String(sk.get("id", ""))
		var sk_name := String(sk.get("name", sk_id))
		var cost := int(sk.get("ap_cost", 1))
		var affordable := cost <= _cylinder_ap and not is_shocked

		var btn := Button.new()
		btn.text = "%s   [%d AP]" % [sk_name, cost]
		btn.disabled = not affordable
		btn.mouse_entered.connect(func() -> void:
			# Live preview of CTB placement shift
			emit_signal("ctb_preview_changed", {"actor_id": String(drifter.get("id", "")), "recovery_rate": 1.0})
		)
		btn.pressed.connect(func() -> void:
			command_selected.emit("skill", sk_id)
		)
		_skills_sub_deck.add_child(btn)

	# Explicit Partner-Bound Crossfire Rows
	# Crossfire costs 3 AP, requires ready partner (alive, not stunned, not shocked)
	var crossfires: Array = drifter.get("crossfires", [])
	for cf in crossfires:
		var cf_id := String(cf.get("id", ""))
		var cf_name := String(cf.get("name", "Crossfire"))
		var partner_id := String(cf.get("partner_id", ""))
		var partner_name := String(cf.get("partner_name", "Partner"))

		var partner_obj: Dictionary = {}
		for c in all_combatants:
			if String(c.get("id", "")) == partner_id:
				partner_obj = c
				break

		var partner_downed := false
		var partner_stunned := false
		var partner_shocked := false

		if not partner_obj.is_empty():
			partner_downed = not bool(partner_obj.get("alive", true))
			partner_stunned = _has_status(partner_obj, "stun")
			partner_shocked = _has_status(partner_obj, "shock")

		var cf_btn := Button.new()
		var reason_badge := ""
		if partner_downed:
			reason_badge = "[DOWNED]"
		elif partner_stunned:
			reason_badge = "[STUNNED]"
		elif partner_shocked:
			reason_badge = "[SHOCKED]"
		elif _cylinder_ap < 3:
			reason_badge = "[NEED 3 AP]"

		var partner_ready := (reason_badge == "") and not is_shocked
		cf_btn.disabled = not partner_ready

		var display_text := "Crossfire: %s [w/ %s]" % [cf_name, partner_name]
		if reason_badge != "":
			cf_btn.text = "%s  %s" % [display_text, reason_badge]
		else:
			cf_btn.text = "%s  [3 AP]" % display_text

		# Live dual CTB shift preview (Actor 125% + Partner +50% base_av)
		cf_btn.mouse_entered.connect(func() -> void:
			emit_signal("ctb_preview_changed", {
				"actor_id": String(drifter.get("id", "")),
				"actor_recovery": 1.25,
				"partner_id": partner_id,
				"partner_av_penalty": 0.50,
			})
		)
		cf_btn.pressed.connect(func() -> void:
			command_selected.emit("crossfire", cf_id)
		)
		_skills_sub_deck.add_child(cf_btn)


func _populate_items_subdeck(satchel: Array) -> void:
	for child in _items_sub_deck.get_children():
		child.queue_free()

	for item in satchel:
		var item_id := String(item.get("id", ""))
		var item_name := String(item.get("name", item_id))
		var count := int(item.get("count", 1))

		var btn := Button.new()
		btn.text = "%s (x%d)" % [item_name, count]
		btn.pressed.connect(func() -> void:
			command_selected.emit("item", item_id)
		)
		_items_sub_deck.add_child(btn)


func _toggle_skills_subdeck() -> void:
	_skills_sub_deck.visible = not _skills_sub_deck.visible
	_items_sub_deck.visible = false


func _toggle_items_subdeck() -> void:
	_items_sub_deck.visible = not _items_sub_deck.visible
	_skills_sub_deck.visible = false


func _on_attack_pressed() -> void:
	_skills_sub_deck.visible = false
	_items_sub_deck.visible = false
	command_selected.emit("attack", "basic_attack")


func _on_guard_pressed() -> void:
	_skills_sub_deck.visible = false
	_items_sub_deck.visible = false
	# Guard generates +1 AP and 75% CTB preview
	emit_signal("ctb_preview_changed", {
		"actor_id": String(_current_drifter.get("id", "")),
		"recovery_rate": 0.75,
	})
	command_selected.emit("guard", "guard")


func _on_flee_pressed() -> void:
	_skills_sub_deck.visible = false
	_items_sub_deck.visible = false
	command_selected.emit("flee", "flee")


## Updates live CTB Turn Strip with actor icons and amber Timed CTB Hazard pips
func update_ctb_strip(turn_order: Array, hazards: Array = []) -> void:
	for child in _ctb_strip_container.get_children():
		child.queue_free()

	# Combatant turn entries
	for entry in turn_order:
		var name_txt: String = String(entry.get("name", entry.get("id", "")))
		var faction: String = String(entry.get("faction", "enemy"))
		var is_player := (faction == "player")

		var pip := Label.new()
		pip.text = name_txt.substr(0, 3).to_upper()
		pip.add_theme_font_size_override("font_size", 11)
		pip.add_theme_color_override("font_color", Color(0.22, 0.94, 1.0, 1.0) if is_player else Color(0.95, 0.35, 0.35, 1.0))
		_ctb_strip_container.add_child(pip)

	# Neutral amber Timed CTB Hazard pips
	for haz in hazards:
		var h_name: String = String(haz.get("title", haz.get("id", "Hazard")))
		var haz_pip := Label.new()
		haz_pip.text = "⚡" + h_name.substr(0, 3).to_upper()
		haz_pip.add_theme_font_size_override("font_size", 11)
		haz_pip.add_theme_color_override("font_color", Color(1.0, 0.72, 0.20, 1.0)) # Neutral amber
		_ctb_strip_container.add_child(haz_pip)
