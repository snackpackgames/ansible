extends GutTest
## TestAudioManager: Validates AudioCueDB manifest completeness, <= 10 MB total / <= 1.5 MB voice
## budgets, software channel gain, user://settings.cfg persistence (preserving [accessibility]),
## 8-SFX cap, 65ms per-cue cooldown, +/-5% pitch & +/-1 dB variance, 1-voice / 1.5s Drifter cooldown,
## BGM KO/CRIT ducking, 1.0x pitch immunity under Engine.time_scale = 0.06, haptics Reduced Motion
## auto-mute, and WebAudio unlock/suspend/resume transitions (#85).

const TEST_CONFIG_PATH := "user://test_audio_settings.cfg"


func before_each() -> void:
	AudioManager.clear_js_bridge_stub()
	AudioManager.set_mobile_feature_override(-1)
	AudioManager.set_clock_override_msec(-1)
	AudioManager.reset_cooldowns_for_test()
	AudioManager.set_channel_volume("master", 1.0)
	AudioManager.set_channel_volume("music", 0.8)
	AudioManager.set_channel_volume("sfx", 0.9)
	AudioManager.set_mute_all(false)
	AudioManager.set_battle_voices(true)
	if AudioManager.is_audio_suspended():
		AudioManager.resume_audio()


func after_each() -> void:
	Engine.time_scale = 1.0
	AudioManager.clear_js_bridge_stub()
	AudioManager.set_mobile_feature_override(-1)
	AudioManager.set_clock_override_msec(-1)
	AudioManager.reset_cooldowns_for_test()
	AccessibilitySettings.reduced_motion = false
	if FileAccess.file_exists(TEST_CONFIG_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CONFIG_PATH))


func test_audio_cue_db_manifest_completeness_and_drop_in_paths() -> void:
	assert_eq(AudioCueDB.DRIFTER_VOICE_PACKS.size(), 7, "Must define 7 Drifter voice archetype packs")
	assert_gte(AudioCueDB.ENEMY_VOICE_PACKS.size(), 2, "Must define >= 2 enemy faction voice packs")
	assert_eq(AudioCueDB.VOCAL_CUES.size(), 7, "Each voice pack must have 7 canonical cues")

	var all_paths := AudioCueDB.get_all_manifest_paths()
	assert_gte(all_paths.size(), 95, "Manifest must cover all music, UI, combat, and vocal cues")
	for p in all_paths:
		assert_true(FileAccess.file_exists(p), "Manifest audio file must exist: %s" % p)


func test_audio_assets_budget_and_format_hygiene() -> void:
	var totals := {"total_bytes": 0, "voice_bytes": 0, "file_count": 0}
	_scan_audio_dir("res://assets/audio", false, totals)

	assert_gt(totals["file_count"], 90, "All placeholder audio files should be present")
	assert_gt(totals["voice_bytes"], 0, "Voice pack assets must be present")
	assert_lte(totals["total_bytes"], 10 * 1024 * 1024, "Total audio bank must stay <= 10 MB")
	assert_lte(totals["voice_bytes"], 1572864, "Voice packs must stay <= 1.5 MB")


func _scan_audio_dir(path: String, is_voices: bool, totals: Dictionary) -> void:
	var dir := DirAccess.open(path)
	assert_not_null(dir, "Directory must open: %s" % path)
	dir.list_dir_begin()
	var fn := dir.get_next()
	while not fn.is_empty():
		if fn != "." and fn != "..":
			var full := path + "/" + fn
			if dir.current_is_dir():
				_scan_audio_dir(full, is_voices or fn == "voices", totals)
			elif not fn.ends_with(".import") and not fn.ends_with(".uid"):
				assert_false(fn.ends_with(".wav.wav"), "No broken double-extension .wav.wav files allowed: %s" % fn)
				assert_true(fn.ends_with(".ogg") or fn.ends_with(".wav"), "Audio file format must be OGG or WAV: %s" % fn)
				var f := FileAccess.open(full, FileAccess.READ)
				if f != null:
					var sz := f.get_length()
					totals["total_bytes"] = int(totals["total_bytes"]) + sz
					if is_voices:
						totals["voice_bytes"] = int(totals["voice_bytes"]) + sz
					totals["file_count"] = int(totals["file_count"]) + 1
					f.close()
		fn = dir.get_next()
	dir.list_dir_end()


func test_channel_gain_and_settings_persistence_preserves_accessibility() -> void:
	var seed_cfg := ConfigFile.new()
	seed_cfg.set_value("accessibility", "text_scale", 1.30)
	assert_eq(seed_cfg.save(TEST_CONFIG_PATH), OK)

	AudioManager.set_channel_volume("master", 0.5)
	AudioManager.set_channel_volume("music", 0.5)
	AudioManager.set_channel_volume("sfx", 0.8)
	AudioManager.set_battle_voices(false)
	AudioManager.save_settings(TEST_CONFIG_PATH)

	assert_almost_eq(AudioManager.get_effective_music_linear(), 0.25, 0.001)
	assert_almost_eq(AudioManager.get_effective_sfx_linear(), 0.40, 0.001)

	AudioManager.set_mute_all(true)
	assert_almost_eq(AudioManager.get_effective_music_linear(), 0.0, 0.001)
	assert_almost_eq(AudioManager.get_effective_sfx_linear(), 0.0, 0.001)

	# Reload from isolated config and confirm [accessibility] survived untouched
	AudioManager.set_mute_all(false)
	AudioManager.set_channel_volume("master", 1.0)
	AudioManager.load_settings(TEST_CONFIG_PATH)
	assert_almost_eq(AudioManager.master_volume, 0.5, 0.001)
	assert_almost_eq(AudioManager.music_volume, 0.5, 0.001)
	assert_almost_eq(AudioManager.sfx_volume, 0.8, 0.001)
	assert_false(AudioManager.battle_voices_enabled)

	var verify := ConfigFile.new()
	assert_eq(verify.load(TEST_CONFIG_PATH), OK)
	assert_almost_eq(float(verify.get_value("accessibility", "text_scale", 0.0)), 1.30, 0.001)


func test_haptics_mobile_only_and_auto_muted_under_reduced_motion() -> void:
	AudioManager.set_mobile_feature_override(0)
	AudioManager.set_haptics(true)
	assert_false(AudioManager.is_haptics_supported())
	assert_false(AudioManager.is_haptics_effectively_enabled())

	AudioManager.set_mobile_feature_override(1)
	AccessibilitySettings.reduced_motion = false
	assert_true(AudioManager.is_haptics_supported())
	assert_true(AudioManager.is_haptics_effectively_enabled())

	AccessibilitySettings.reduced_motion = true
	assert_false(AudioManager.is_haptics_effectively_enabled(), "Haptics must auto-mute when Reduced Motion is enabled")


func test_sfx_polyphony_cooldown_variance_and_time_scale_immunity() -> void:
	# 65ms per-cue cooldown
	AudioManager.set_clock_override_msec(1000)
	var first := AudioManager.play_sfx("revolver_tick", true)
	assert_not_null(first, "First cue plays")
	assert_between(first.pitch_scale, 0.95, 1.05, "Jittered foley stays within +/-5% pitch")

	AudioManager.set_clock_override_msec(1040)
	assert_null(AudioManager.play_sfx("revolver_tick", true), "Retrigger within 65ms is blocked")

	AudioManager.set_clock_override_msec(1070)
	assert_not_null(AudioManager.play_sfx("revolver_tick", true), "Retrigger after >= 65ms succeeds")

	# 8 concurrent SFX voices hard cap
	AudioManager.set_clock_override_msec(2000)
	var cues := [
		"weapon_revolver", "weapon_plasma", "weapon_rail", "weapon_demolition",
		"weapon_shaman", "guard_hum", "shield_absorb", "shield_shatter",
		"pending_intent", "crossfire_chord",
	]
	for cue in cues:
		AudioManager.play_sfx(cue, false)
	assert_lte(AudioManager.get_active_sfx_voice_count(), AudioManager.MAX_SFX_VOICES, "Never exceeds 8 concurrent SFX voices")

	# 1.0x pitch immunity under Engine.time_scale = 0.06 hit-stop
	Engine.time_scale = 0.06
	AudioManager.set_clock_override_msec(3000)
	var p := AudioManager.play_sfx("weapon_revolver", false)
	assert_not_null(p)
	assert_almost_eq(p.pitch_scale, 1.0, 0.001, "Playback pitch stays 1.0x immune to Engine.time_scale")
	Engine.time_scale = 1.0


func test_vocal_global_cap_and_drifter_cooldown() -> void:
	AudioManager.set_clock_override_msec(5000)
	assert_true(AudioManager.play_vocal("drifter_vega", "turn_select"), "First vocal plays")
	assert_true(AudioManager.is_vocal_active())

	# Global 1-voice cap blocks another drifter while first is active
	assert_false(AudioManager.play_vocal("drifter_syl", "attack_effort"), "Global 1-voice cap blocks overlapping bark")

	# Finish first vocal, test 1.5s per-Drifter cooldown
	AudioManager._on_vocal_finished()
	AudioManager.set_clock_override_msec(5800)
	assert_false(AudioManager.play_vocal("drifter_vega", "attack_effort"), "Same drifter blocked inside 1.5s cooldown")
	assert_true(AudioManager.play_vocal("drifter_syl", "attack_effort"), "Different drifter allowed after global lock clears")

	AudioManager._on_vocal_finished()
	AudioManager.set_clock_override_msec(6600)
	assert_true(AudioManager.play_vocal("drifter_vega", "crit_callout"), "Same drifter allowed after >= 1.5s cooldown")


func test_bgm_ducking_and_web_unlock_suspend_resume_lifecycle() -> void:
	assert_true(AudioManager.play_music("standard_combat", 0.0))
	var base_db := AudioManager.get_effective_music_db()

	AudioManager.duck_bgm_ko()
	assert_almost_eq(AudioManager.get_current_bgm_duck_db(), -3.0, 0.01)
	assert_almost_eq(AudioManager.get_effective_music_db(), base_db - 3.0, 0.01)

	AudioManager.duck_bgm_crit()
	assert_almost_eq(AudioManager.get_current_bgm_duck_db(), -4.0, 0.01)
	AudioManager._process(0.5)
	assert_almost_eq(AudioManager.get_current_bgm_duck_db(), 0.0, 0.01, "Ducking recovers after duration")

	# WebAudio unlock, corner unmute pill fallback, visibility suspend, and resume recovery
	var js_calls: Array[String] = []
	AudioManager.set_js_bridge_stub(func(code: String) -> Variant:
		js_calls.append(code)
		return true
	, true)
	AudioManager._audio_unlocked = false
	AudioManager.show_unmute_pill_if_locked()
	assert_true(AudioManager.is_unmute_pill_visible(), "Unmute pill appears on Web while locked")

	watch_signals(AudioManager)
	assert_true(AudioManager.unlock_audio(), "Unlock succeeds on first gesture")
	assert_signal_emitted(AudioManager, "audio_unlocked")
	assert_false(AudioManager.is_unmute_pill_visible(), "Unmute pill hides after unlock")
	assert_gte(js_calls.size(), 1, "AudioContext.resume invoked on unlock")

	AudioManager.on_web_visibility_changed(true)
	assert_true(AudioManager.is_audio_suspended(), "Tab hidden suspends audio")
	AudioManager.on_web_visibility_changed(false)
	assert_false(AudioManager.is_audio_suspended(), "Tab visible resumes audio")
	assert_gte(js_calls.size(), 2, "AudioContext.resume invoked on tab return")
