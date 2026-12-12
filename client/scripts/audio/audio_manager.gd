extends Node
## AudioManager (Autoload): Web-safe synth-western audio engine.
## Uses software logical channel gain (Master / Music / SFX) on the Master bus with zero
## runtime AudioEffect bus dependencies so single-threaded Godot 4 Web Sample builds stay reliable.
## Implements per-device user://settings.cfg persistence (merging sibling sections),
## 0.4s BGM crossfades, KO/CRIT ducking, 8-SFX cap, 65ms per-cue cooldown, +/-5% pitch & +/-1 dB
## variance, 1-global vocal cap + 1.5s per-Drifter cooldown, 1.0x real-time pitch immunity,
## silent first-gesture WebAudio unlock + corner unmute pill fallback, and visibility/focus recovery.

signal volume_changed(channel: String, value: float)
signal mute_toggled(muted: bool)
signal battle_voices_toggled(enabled: bool)
signal haptics_toggled(enabled: bool)
signal audio_unlocked
signal audio_suspended_changed(suspended: bool)

const SETTINGS_PATH := "user://settings.cfg"
const SECTION_AUDIO := "audio"

const MAX_SFX_VOICES: int = 8
const CUE_COOLDOWN_MSEC: int = 65
const DRIFTER_VOCAL_COOLDOWN_MSEC: int = 1500
const MUSIC_CROSSFADE_SEC: float = 0.4
const DUCK_KO_DB: float = -3.0
const DUCK_KO_DURATION_SEC: float = 0.25
const DUCK_CRIT_DB: float = -4.0
const DUCK_CRIT_DURATION_SEC: float = 0.35
const SILENCE_DB: float = -80.0

var master_volume: float = 1.0
var music_volume: float = 0.8
var sfx_volume: float = 0.9
var mute_all: bool = false
var battle_voices_enabled: bool = true
var haptics_enabled: bool = true

var _music_player_a: AudioStreamPlayer
var _music_player_b: AudioStreamPlayer
var _active_music_player: AudioStreamPlayer
var _stinger_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _vocal_player: AudioStreamPlayer

var _cue_cooldowns: Dictionary = {} # cue_name -> timestamp_msec
var _drifter_cooldowns: Dictionary = {} # drifter_id -> timestamp_msec
var _global_vocal_active: bool = false

var _current_music_key: String = ""
var _bgm_duck_db: float = 0.0
var _duck_timer: float = 0.0
var _audio_unlocked: bool = false
var _is_suspended: bool = false
var _unmute_pill_layer: CanvasLayer = null
var _unmute_pill_button: Button = null
var _rng := RandomNumberGenerator.new()

var _js_eval_override: Callable = Callable()
var _web_feature_override: int = -1
var _mobile_feature_override: int = -1
var _now_msec_override: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	haptics_enabled = is_haptics_supported()
	_setup_players()
	_setup_unmute_pill()
	load_settings()
	if not _is_web_platform():
		_audio_unlocked = true
	else:
		_install_web_visibility_hook()


func _process(delta: float) -> void:
	if _duck_timer > 0.0:
		_duck_timer = maxf(0.0, _duck_timer - delta)
		if _duck_timer <= 0.0:
			_bgm_duck_db = 0.0
			_apply_music_volume()
	if _is_web_platform():
		_poll_web_visibility_state()


func set_js_bridge_stub(evaluator: Callable, force_web: bool = true) -> void:
	_js_eval_override = evaluator
	_web_feature_override = 1 if force_web else 0


func clear_js_bridge_stub() -> void:
	_js_eval_override = Callable()
	_web_feature_override = -1


func set_mobile_feature_override(force_mobile: int) -> void:
	_mobile_feature_override = force_mobile


func set_clock_override_msec(msec: int) -> void:
	_now_msec_override = msec


func _now_msec() -> int:
	if _now_msec_override >= 0:
		return _now_msec_override
	return Time.get_ticks_msec()


func _is_web_platform() -> bool:
	if _web_feature_override == 0:
		return false
	if _web_feature_override == 1:
		return true
	return OS.has_feature("web")


func _eval_js(code: String) -> Variant:
	if _js_eval_override.is_valid():
		return _js_eval_override.call(code)
	if _is_web_platform() and Engine.has_singleton("JavaScriptBridge"):
		return JavaScriptBridge.eval(code)
	return null


func _setup_players() -> void:
	_music_player_a = AudioStreamPlayer.new()
	_music_player_a.name = "MusicPlayerA"
	_music_player_b = AudioStreamPlayer.new()
	_music_player_b.name = "MusicPlayerB"
	_stinger_player = AudioStreamPlayer.new()
	_stinger_player.name = "StingerPlayer"
	_vocal_player = AudioStreamPlayer.new()
	_vocal_player.name = "VocalPlayer"
	_vocal_player.finished.connect(_on_vocal_finished)

	add_child(_music_player_a)
	add_child(_music_player_b)
	add_child(_stinger_player)
	add_child(_vocal_player)
	_active_music_player = _music_player_a

	for i in range(MAX_SFX_VOICES):
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		add_child(p)
		_sfx_players.append(p)


func _setup_unmute_pill() -> void:
	_unmute_pill_layer = CanvasLayer.new()
	_unmute_pill_layer.name = "WebAudioUnmuteLayer"
	_unmute_pill_layer.layer = 95
	add_child(_unmute_pill_layer)

	var anchor := Control.new()
	anchor.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	anchor.offset_left = -168.0
	anchor.offset_top = 14.0
	anchor.offset_right = -14.0
	anchor.offset_bottom = 54.0
	_unmute_pill_layer.add_child(anchor)

	_unmute_pill_button = Button.new()
	_unmute_pill_button.name = "UnmutePillButton"
	_unmute_pill_button.text = "Unmute Audio"
	_unmute_pill_button.set_anchors_preset(Control.PRESET_FULL_RECT)
	_unmute_pill_button.visible = false
	_unmute_pill_button.pressed.connect(unlock_audio)
	anchor.add_child(_unmute_pill_button)


func _install_web_visibility_hook() -> void:
	_eval_js("""
		(function () {
			if (typeof document === 'undefined' || window.__ansibleAudioVisInstalled) { return; }
			window.__ansibleAudioVisInstalled = true;
			window.__ansiblePageHidden = Boolean(document.hidden);
			document.addEventListener('visibilitychange', function () {
				window.__ansiblePageHidden = Boolean(document.hidden);
			});
		})();
	""")


func _poll_web_visibility_state() -> void:
	var hidden: Variant = _eval_js("(typeof window !== 'undefined' && window.__ansiblePageHidden) ? true : false")
	if hidden is bool:
		on_web_visibility_changed(hidden)


func on_web_visibility_changed(is_hidden: bool) -> void:
	if is_hidden and not _is_suspended:
		suspend_audio()
	elif not is_hidden and _is_suspended:
		resume_audio()


func _input(event: InputEvent) -> void:
	if _audio_unlocked:
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		if event.is_pressed():
			unlock_audio()


func is_audio_unlocked() -> bool:
	return _audio_unlocked


func is_audio_suspended() -> bool:
	return _is_suspended


func show_unmute_pill_if_locked() -> void:
	if _unmute_pill_button != null:
		_unmute_pill_button.visible = (not _audio_unlocked) and _is_web_platform()


func is_unmute_pill_visible() -> bool:
	return _unmute_pill_button != null and _unmute_pill_button.visible


func unlock_audio() -> bool:
	if _audio_unlocked:
		return false
	_audio_unlocked = true
	if _unmute_pill_button != null:
		_unmute_pill_button.visible = false
	_resume_web_audio_context()
	if AudioServer.get_bus_count() > 0:
		AudioServer.set_bus_mute(0, false)
	if not _current_music_key.is_empty() and _active_music_player != null:
		_fade_in_active_music(MUSIC_CROSSFADE_SEC)
	audio_unlocked.emit()
	return true


func _resume_web_audio_context() -> void:
	if not _is_web_platform():
		return
	_eval_js("""
		(function () {
			if (typeof window === 'undefined') { return false; }
			var ctx = window.GODOT_AUDIO_CONTEXT || window.audioContext || (window.GodotAudio && window.GodotAudio.ctx);
			if (ctx && typeof ctx.resume === 'function' && ctx.state === 'suspended') {
				ctx.resume().catch(function () {});
				return true;
			}
			return false;
		})();
	""")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		suspend_audio()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		resume_audio()


func suspend_audio() -> void:
	if _is_suspended:
		return
	_is_suspended = true
	if _active_music_player != null:
		_active_music_player.stream_paused = true
	if _stinger_player != null:
		_stinger_player.stream_paused = true
	if AudioServer.get_bus_count() > 0:
		AudioServer.set_bus_mute(0, true)
	audio_suspended_changed.emit(true)


func resume_audio() -> void:
	if not _is_suspended:
		return
	_is_suspended = false
	_resume_web_audio_context()
	if AudioServer.get_bus_count() > 0:
		AudioServer.set_bus_mute(0, mute_all)
	if _active_music_player != null:
		_active_music_player.stream_paused = false
	if _stinger_player != null:
		_stinger_player.stream_paused = false
	_apply_volumes()
	audio_suspended_changed.emit(false)


func load_settings(config_path: String = SETTINGS_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(config_path) == OK:
		master_volume = clampf(float(cfg.get_value(SECTION_AUDIO, "master_volume", 1.0)), 0.0, 1.0)
		music_volume = clampf(float(cfg.get_value(SECTION_AUDIO, "music_volume", 0.8)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value(SECTION_AUDIO, "sfx_volume", 0.9)), 0.0, 1.0)
		mute_all = bool(cfg.get_value(SECTION_AUDIO, "mute_all", false))
		battle_voices_enabled = bool(cfg.get_value(SECTION_AUDIO, "battle_voices", true))
		haptics_enabled = bool(cfg.get_value(SECTION_AUDIO, "haptics", is_haptics_supported()))
	_apply_volumes()


func save_settings(config_path: String = SETTINGS_PATH) -> void:
	var cfg := ConfigFile.new()
	# Load first so sibling sections (e.g. [accessibility]) are preserved.
	cfg.load(config_path)
	cfg.set_value(SECTION_AUDIO, "master_volume", master_volume)
	cfg.set_value(SECTION_AUDIO, "music_volume", music_volume)
	cfg.set_value(SECTION_AUDIO, "sfx_volume", sfx_volume)
	cfg.set_value(SECTION_AUDIO, "mute_all", mute_all)
	cfg.set_value(SECTION_AUDIO, "battle_voices", battle_voices_enabled)
	cfg.set_value(SECTION_AUDIO, "haptics", haptics_enabled)
	cfg.save(config_path)


func set_channel_volume(channel: String, val: float) -> void:
	val = clampf(val, 0.0, 1.0)
	match channel:
		"master":
			master_volume = val
		"music":
			music_volume = val
		"sfx":
			sfx_volume = val
		_:
			return
	_apply_volumes()
	save_settings()
	volume_changed.emit(channel, val)


func set_mute_all(muted: bool) -> void:
	mute_all = muted
	_apply_volumes()
	save_settings()
	mute_toggled.emit(muted)


func set_battle_voices(enabled: bool) -> void:
	battle_voices_enabled = enabled
	if not enabled and _vocal_player != null:
		_vocal_player.stop()
		_global_vocal_active = false
	save_settings()
	battle_voices_toggled.emit(enabled)


func set_haptics(enabled: bool) -> void:
	haptics_enabled = enabled
	save_settings()
	haptics_toggled.emit(enabled)


func is_haptics_supported() -> bool:
	if _mobile_feature_override == 0:
		return false
	if _mobile_feature_override == 1:
		return true
	return OS.has_feature("ios") or OS.has_feature("android")


func is_haptics_effectively_enabled() -> bool:
	if not is_haptics_supported() or not haptics_enabled:
		return false
	var acc := get_node_or_null("/root/AccessibilitySettings")
	if acc != null and bool(acc.get("reduced_motion")):
		return false
	return true


func trigger_haptics(duration_ms: int = 40) -> bool:
	if not is_haptics_effectively_enabled():
		return false
	Input.vibrate_handheld(duration_ms)
	return true


## Logical software channel gain (Web-safe: all players stay on Master bus with zero AudioEffects).
func get_effective_music_linear() -> float:
	if mute_all or _is_suspended:
		return 0.0
	return clampf(master_volume * music_volume, 0.0, 1.0)


func get_effective_sfx_linear() -> float:
	if mute_all or _is_suspended:
		return 0.0
	return clampf(master_volume * sfx_volume, 0.0, 1.0)


func get_effective_music_db() -> float:
	var lin := get_effective_music_linear()
	if lin <= 0.0001:
		return SILENCE_DB
	return linear_to_db(lin) + _bgm_duck_db


func get_effective_sfx_db() -> float:
	var lin := get_effective_sfx_linear()
	if lin <= 0.0001:
		return SILENCE_DB
	return linear_to_db(lin)


func _apply_volumes() -> void:
	if AudioServer.get_bus_count() > 0:
		AudioServer.set_bus_mute(0, mute_all or _is_suspended)
	_apply_music_volume()
	var sfx_db := get_effective_sfx_db()
	for p in _sfx_players:
		if p != null and p.playing:
			p.volume_db = sfx_db
	if _vocal_player != null and _vocal_player.playing:
		_vocal_player.volume_db = sfx_db


func _apply_music_volume() -> void:
	if _active_music_player != null:
		_active_music_player.volume_db = get_effective_music_db()


## Screen-level single-loop music playback with 0.4s crossfade (loads per screen, never pins all loops).
func play_music(cue_name: String, crossfade_sec: float = MUSIC_CROSSFADE_SEC) -> bool:
	var path := AudioCueDB.get_music_path(cue_name)
	if path.is_empty():
		return false
	if cue_name == _current_music_key and _active_music_player != null and _active_music_player.playing:
		return true

	var stream := load(path) as AudioStream
	if stream == null:
		return false

	_current_music_key = cue_name
	var outgoing := _active_music_player
	var incoming := _music_player_b if outgoing == _music_player_a else _music_player_a
	_active_music_player = incoming

	incoming.stream = stream
	incoming.pitch_scale = 1.0
	incoming.volume_db = SILENCE_DB

	if not _audio_unlocked and _is_web_platform():
		show_unmute_pill_if_locked()
		return true

	incoming.play()
	var target_db := get_effective_music_db()
	if crossfade_sec > 0.0 and is_inside_tree():
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(incoming, "volume_db", target_db, crossfade_sec)
		if outgoing != null and outgoing.playing:
			tw.tween_property(outgoing, "volume_db", SILENCE_DB, crossfade_sec)
			tw.chain().tween_callback(func() -> void:
				outgoing.stop()
				outgoing.stream = null
			)
	else:
		incoming.volume_db = target_db
		if outgoing != null:
			outgoing.stop()
			outgoing.stream = null
	return true


func _fade_in_active_music(duration_sec: float) -> void:
	if _active_music_player == null or _active_music_player.stream == null:
		return
	if not _active_music_player.playing:
		_active_music_player.volume_db = SILENCE_DB
		_active_music_player.play()
	if duration_sec > 0.0 and is_inside_tree():
		var tw := create_tween()
		tw.tween_property(_active_music_player, "volume_db", get_effective_music_db(), duration_sec)
	else:
		_active_music_player.volume_db = get_effective_music_db()


func play_stinger(cue_name: String) -> bool:
	var path := AudioCueDB.get_music_path(cue_name)
	if path.is_empty():
		return false
	var stream := load(path) as AudioStream
	if stream == null or _stinger_player == null:
		return false
	_stinger_player.stream = stream
	_stinger_player.volume_db = get_effective_music_db()
	_stinger_player.pitch_scale = 1.0
	_stinger_player.play()
	return true


## Temporary BGM ducking (-3 dB for 0.25s on KO; -4 dB for 0.35s on CRIT/Crossfire).
func duck_bgm(duck_db: float, duration_sec: float) -> void:
	_bgm_duck_db = minf(_bgm_duck_db, duck_db)
	_duck_timer = maxf(_duck_timer, duration_sec)
	_apply_music_volume()


func duck_bgm_ko() -> void:
	duck_bgm(DUCK_KO_DB, DUCK_KO_DURATION_SEC)


func duck_bgm_crit() -> void:
	duck_bgm(DUCK_CRIT_DB, DUCK_CRIT_DURATION_SEC)


func get_current_bgm_duck_db() -> float:
	return _bgm_duck_db


## Play a UI or combat SFX cue with 65ms per-cue cooldown, 8-voice polyphony cap,
## optional +/-5% pitch & +/-1 dB gain variance, and strict 1.0x pitch immunity to Engine.time_scale.
func play_sfx(cue_name: String, allow_jitter: bool = true) -> AudioStreamPlayer:
	var now := _now_msec()
	if _cue_cooldowns.has(cue_name) and (now - int(_cue_cooldowns[cue_name])) < CUE_COOLDOWN_MSEC:
		return null

	var path := AudioCueDB.get_sfx_path(cue_name)
	if path.is_empty():
		return null
	var stream := load(path) as AudioStream
	if stream == null:
		return null

	var player := _acquire_sfx_player()
	if player == null:
		return null

	_cue_cooldowns[cue_name] = now
	player.stream = stream

	var gain_jitter_db := _rng.randf_range(-1.0, 1.0) if allow_jitter else 0.0
	var pitch := _rng.randf_range(0.95, 1.05) if allow_jitter else 1.0

	var base_db := get_effective_sfx_db()
	player.volume_db = SILENCE_DB if base_db <= SILENCE_DB else (base_db + gain_jitter_db)
	# Pitch stays at real-time 1.0x (+/-5% foley jitter only), never multiplied by Engine.time_scale.
	player.pitch_scale = pitch
	player.play()
	return player


## Play a language-neutral Drifter or enemy vocal bark (max 1 global voice + >= 1.5s per-Drifter cooldown).
func play_vocal(drifter_id: String, cue_name: String) -> bool:
	if not battle_voices_enabled or _global_vocal_active:
		return false

	var now := _now_msec()
	if _drifter_cooldowns.has(drifter_id) and (now - int(_drifter_cooldowns[drifter_id])) < DRIFTER_VOCAL_COOLDOWN_MSEC:
		return false

	var path := AudioCueDB.get_vocal_path(drifter_id, cue_name)
	var stream := load(path) as AudioStream
	if stream == null:
		stream = load(AudioCueDB.get_vocal_path("drifter_vega", cue_name)) as AudioStream
	if stream == null or _vocal_player == null:
		return false

	_drifter_cooldowns[drifter_id] = now
	_global_vocal_active = true
	_vocal_player.stream = stream
	_vocal_player.volume_db = get_effective_sfx_db()
	_vocal_player.pitch_scale = 1.0
	_vocal_player.play()
	return true


func _on_vocal_finished() -> void:
	_global_vocal_active = false


func is_vocal_active() -> bool:
	return _global_vocal_active


func reset_cooldowns_for_test() -> void:
	_cue_cooldowns.clear()
	_drifter_cooldowns.clear()
	_global_vocal_active = false
	_bgm_duck_db = 0.0
	_duck_timer = 0.0
	if _vocal_player != null:
		_vocal_player.stop()
	for p in _sfx_players:
		if p != null:
			p.stop()


func get_active_sfx_voice_count() -> int:
	var count := 0
	for p in _sfx_players:
		if p != null and p.playing:
			count += 1
	return count


func _acquire_sfx_player() -> AudioStreamPlayer:
	for p in _sfx_players:
		if p != null and not p.playing:
			return p
	if _sfx_players.is_empty():
		return null
	var stolen := _sfx_players[0]
	stolen.stop()
	return stolen
