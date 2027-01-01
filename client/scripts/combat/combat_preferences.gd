class_name CombatPreferences
extends RefCounted

## Device-local combat preferences persisted to user://preferences.cfg (#71 / #97).
## Stores Playback Speed (1x/2x/FAST), Reduced Camera Motion, Haptics, and Audio volume/mute.
## Never synced to Nakama.
## Note: Client AUTO is explicitly excluded from persistence and resets to OFF every battle.

const CONFIG_PATH := "user://preferences.cfg"
const SECTION_COMBAT := "combat"
const SECTION_AUDIO := "audio"

var playback_speed: int = 0 # 0 = 1x, 1 = 2x, 2 = FAST (BattlePlaybackClock.SpeedMode)
var reduced_camera_motion: bool = false
var haptics_enabled: bool = true
var audio_volume: float = 1.0
var audio_mute: bool = false


func load_preferences() -> Error:
	var cfg := ConfigFile.new()
	var err := cfg.load(CONFIG_PATH)
	if err != OK:
		return err

	playback_speed = clampi(int(cfg.get_value(SECTION_COMBAT, "playback_speed", playback_speed)), 0, 2)
	reduced_camera_motion = bool(cfg.get_value(SECTION_COMBAT, "reduced_camera_motion", reduced_camera_motion))
	haptics_enabled = bool(cfg.get_value(SECTION_COMBAT, "haptics_enabled", haptics_enabled))
	audio_volume = clampf(float(cfg.get_value(SECTION_AUDIO, "audio_volume", audio_volume)), 0.0, 1.0)
	audio_mute = bool(cfg.get_value(SECTION_AUDIO, "audio_mute", audio_mute))
	return OK


func save_preferences() -> Error:
	var cfg := ConfigFile.new()
	# Preserve existing non-combat sections if file exists
	var _err := cfg.load(CONFIG_PATH)

	cfg.set_value(SECTION_COMBAT, "playback_speed", playback_speed)
	cfg.set_value(SECTION_COMBAT, "reduced_camera_motion", reduced_camera_motion)
	cfg.set_value(SECTION_COMBAT, "haptics_enabled", haptics_enabled)
	cfg.set_value(SECTION_AUDIO, "audio_volume", audio_volume)
	cfg.set_value(SECTION_AUDIO, "audio_mute", audio_mute)

	# Ensure AUTO is NEVER saved
	if cfg.has_section_key(SECTION_COMBAT, "auto_enabled"):
		cfg.erase_section_key(SECTION_COMBAT, "auto_enabled")

	return cfg.save(CONFIG_PATH)


func flush() -> Error:
	return save_preferences()


func apply_to_clock(clock: BattlePlaybackClock) -> void:
	if clock == null:
		return
	clock.set_speed_mode(playback_speed as BattlePlaybackClock.SpeedMode)
	clock.set_reduced_camera_motion(reduced_camera_motion)


func read_from_clock(clock: BattlePlaybackClock) -> void:
	if clock == null:
		return
	playback_speed = int(clock.speed_mode)
	reduced_camera_motion = clock.reduced_camera_motion
