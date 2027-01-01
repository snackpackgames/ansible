class_name CombatSessionLifecycle
extends Node

## Manages mobile and web session lifecycle, BattlePlaybackClock freezing,
## cold-boot resume banners, and sequence skip guardrails (#71 / #97).

signal session_paused()
signal session_resumed()
signal cold_boot_banner_requested(turn_number: int, banner_text: String)
signal fast_skip_triggered(sequence_name: String)

var _clock: BattlePlaybackClock
var _preferences: CombatPreferences
var _active_sequence: String = "" # e.g. "establishing_sweep", "victory_orbit", "action_playback"


func _init(clock: BattlePlaybackClock = null, prefs: CombatPreferences = null) -> void:
	_clock = clock
	_preferences = prefs if prefs != null else CombatPreferences.new()


func set_clock(clock: BattlePlaybackClock) -> void:
	_clock = clock


func set_preferences(prefs: CombatPreferences) -> void:
	_preferences = prefs


func set_active_sequence(seq_name: String) -> void:
	_active_sequence = seq_name


func get_active_sequence() -> String:
	return _active_sequence


func is_skippable_sequence(seq_name: String = "") -> bool:
	var s := seq_name if seq_name != "" else _active_sequence
	return s == "establishing_sweep" or s == "victory_orbit"


func request_fast_skip() -> bool:
	if is_skippable_sequence(_active_sequence):
		fast_skip_triggered.emit(_active_sequence)
		return true
	return false


func notify_cold_boot_reconnect(turn_number: int) -> String:
	var banner := "RESUMED — TURN %d" % turn_number
	cold_boot_banner_requested.emit(turn_number, banner)
	return banner


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			on_app_paused()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			on_app_resumed()


func on_app_paused() -> void:
	if _clock != null:
		_clock.set_paused(true)
	if _preferences != null:
		_preferences.flush()
	session_paused.emit()


func on_app_resumed() -> void:
	if _clock != null:
		_clock.set_paused(false)
	session_resumed.emit()
