class_name AudioCueDB
extends RefCounted

## Typed Audio Cue Database Manifest for Ansible synth-western audio engine.

const MUSIC_CUES := {
	"title_outpost": "res://assets/audio/title_outpost.ogg",
	"starmap_expedition": "res://assets/audio/starmap_expedition.ogg",
	"standard_combat": "res://assets/audio/standard_combat.ogg",
	"boss_combat": "res://assets/audio/boss_combat.ogg",
	"stinger_victory": "res://assets/audio/stinger_victory.ogg",
	"stinger_defeat": "res://assets/audio/stinger_defeat.ogg",
}

const UI_CUES := {
	"revolver_tick": "res://assets/audio/ui_revolver_tick.ogg",
	"hammer_clack": "res://assets/audio/ui_hammer_clack.ogg",
	"drawer_slide": "res://assets/audio/ui_drawer_slide.ogg",
	"dry_fire": "res://assets/audio/ui_dry_fire.ogg",
	"radio_chirp": "res://assets/audio/ui_radio_chirp.ogg",
	"sonar_ping": "res://assets/audio/ui_sonar_ping.ogg",
	"warp_whoosh": "res://assets/audio/ui_warp_whoosh.ogg",
	"cylinder_ratchet_1": "res://assets/audio/ui_cylinder_ratchet_1.ogg",
	"cylinder_ratchet_2": "res://assets/audio/ui_cylinder_ratchet_2.ogg",
	"cylinder_ratchet_3": "res://assets/audio/ui_cylinder_ratchet_3.ogg",
	"cylinder_ratchet_4": "res://assets/audio/ui_cylinder_ratchet_4.ogg",
	"cylinder_ratchet_5": "res://assets/audio/ui_cylinder_ratchet_5.ogg",
}

const COMBAT_CUES := {
	"weapon_revolver": "res://assets/audio/combat_weapon_revolver.ogg",
	"weapon_plasma": "res://assets/audio/combat_weapon_plasma.ogg",
	"weapon_rail": "res://assets/audio/combat_weapon_rail.ogg",
	"weapon_demolition": "res://assets/audio/combat_weapon_demolition.ogg",
	"weapon_shaman": "res://assets/audio/combat_weapon_shaman.ogg",
	"guard_hum": "res://assets/audio/combat_guard_hum.ogg",
	"shield_absorb": "res://assets/audio/combat_shield_absorb.ogg",
	"shield_shatter": "res://assets/audio/combat_shield_shatter.ogg",
	"pending_intent": "res://assets/audio/combat_pending_intent.ogg",
	"crossfire_chord": "res://assets/audio/combat_crossfire_chord.ogg",
	"status_burn": "res://assets/audio/status_burn.ogg",
	"status_shock": "res://assets/audio/status_shock.ogg",
	"status_stun": "res://assets/audio/status_stun.ogg",
	"status_marked": "res://assets/audio/status_marked.ogg",
}

static func get_music_path(cue_name: String) -> String:
	return MUSIC_CUES.get(cue_name, "")

static func get_ui_path(cue_name: String) -> String:
	return UI_CUES.get(cue_name, "")

static func get_combat_path(cue_name: String) -> String:
	return COMBAT_CUES.get(cue_name, "")

static func get_vocal_path(drifter_id: String, cue_name: String) -> String:
	var valid_drifter := drifter_id
	if valid_drifter.is_empty():
		valid_drifter = "drifter_vega"
	return "res://assets/audio/voices/%s/%s.ogg" % [valid_drifter, cue_name]
