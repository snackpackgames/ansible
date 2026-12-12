class_name AudioManagerClass
extends Node

## Web-safe synth-western audio manager autoload.
## Handles mixing architecture, settings persistence, music crossfades & ducking,
## polyphony & anti-spam guardrails, and WebAudio unlock/suspend/resume lifecycle.

signal volume_changed(channel: String, value: float)
signal mute_toggled(muted: bool)
signal battle_voices_toggled(enabled: bool)
signal haptics_toggled(enabled: bool)

var master_volume: float = 1.0
var music_volume: float = 0.8
var sfx_volume: float = 0.9
var mute_all: bool = false
var battle_voices_enabled: bool = true
var haptics_enabled: bool = true

var _music_player_a: AudioStreamPlayer
var _music_player_b: AudioStreamPlayer
var _active_music_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _max_sfx_voices: int = 8

var _cue_cooldowns: Dictionary = {} # cue_name -> timestamp_msec
var _drifter_cooldowns: Dictionary = {} # drifter_id -> timestamp_msec
var _global_vocal_active: bool = false

var _current_music_key: String = ""
var _audio_unlocked: bool = false
var _unmute_pill: Control = null

const SETTINGS_PATH := "user://settings.cfg"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	_setup_nodes()
	_setup_unmute_overlay()


func _setup_nodes() -> void:
	_music_player_a = AudioStreamPlayer.new()
	_music_player_b = AudioStreamPlayer.new()
	add_child(_music_player_a)
	add_child(_music_player_b)
	_active_music_player = _music_player_a

	for i in range(_max_sfx_voices):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)


func _setup_unmute_overlay() -> void:
	# Non-blocking corner speaker-unmute pill fallback for Web/mobile autoplay policies
	_unmute_pill = Control.new()
	_unmute_pill.name = "UnmutePill"
	_unmute_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_unmute_pill.position = Vector2(-160, 20)
	_unmute_pill.visible = false
	
	var btn := Button.new()
	btn.text = "🔊 Unmute Audio"
	btn.size = Vector2(140, 36)
	btn.pressed.connect(_on_unmute_pressed)
	_unmute_pill.add_child(btn)
	
	# Add to root viewport if possible
	call_deferred("_attach_unmute_pill")


func _attach_unmute_pill() -> void:
	var tree := get_tree()
	if tree and tree.root and not _unmute_pill.is_inside_tree():
		tree.root.add_child.call_deferred(_unmute_pill)


func _input(event: InputEvent) -> void:
	if not _audio_unlocked and (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey):
		unlock_audio()


func unlock_audio() -> void:
	if _audio_unlocked:
		return
	_audio_unlocked = true
	if _unmute_pill:
		_unmute_pill.visible = false
	# Resume AudioContext if supported (Web)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof AudioContext !== 'undefined' && window._audio_ctx) { window._audio_ctx.resume(); }")
	# Fade in current music or default outpost
	if _current_music_key.is_empty():
		play_music("title_outpost")


func _on_unmute_pressed() -> void:
	unlock_audio()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_pause_audio()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_resume_audio()


func _pause_audio() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), -80.0)


func _resume_audio() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), linear_to_db(master_volume if not mute_all else 0.0))
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (window._audio_ctx) { window._audio_ctx.resume(); }")


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		master_volume = cfg.get_value("audio", "master_volume", 1.0)
		music_volume = cfg.get_value("audio", "music_volume", 0.8)
		sfx_volume = cfg.get_value("audio", "sfx_volume", 0.9)
		mute_all = cfg.get_value("audio", "mute_all", false)
		battle_voices_enabled = cfg.get_value("audio", "battle_voices", true)
		haptics_enabled = cfg.get_value("audio", "haptics", true)
	_apply_volumes()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "mute_all", mute_all)
	cfg.set_value("audio", "battle_voices", battle_voices_enabled)
	cfg.set_value("audio", "haptics", haptics_enabled)
	cfg.save(SETTINGS_PATH)


func set_channel_volume(channel: String, val: float) -> void:
	val = clamp(val, 0.0, 1.0)
	match channel:
		"master":
			master_volume = val
		"music":
			music_volume = val
		"sfx":
			sfx_volume = val
	_apply_volumes()
	save_settings()
	emit_signal("volume_changed", channel, val)


func set_mute_all(muted: bool) -> void:
	mute_all = muted
	_apply_volumes()
	save_settings()
	emit_signal("mute_toggled", muted)


func set_battle_voices(enabled: bool) -> void:
	battle_voices_enabled = enabled
	save_settings()
	emit_signal("battle_voices_toggled", enabled)


func set_haptics(enabled: bool) -> void:
	haptics_enabled = enabled
	save_settings()
	emit_signal("haptics_toggled", enabled)


func _apply_volumes() -> void:
	var effective_master = 0.0 if mute_all else master_volume
	# Software channel gain scaling across buses/players
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), linear_to_db(effective_master))


func play_music(cue_name: String, crossfade_duration: float = 0.4) -> void:
	if _current_music_key == cue_name and _active_music_player.playing:
		return
	_current_music_key = cue_name
	var path := AudioCueDB.get_music_path(cue_name)
	if path.is_empty():
		return
	var stream := load(path) as AudioStream
	if not stream:
		return
		
	var next_player := _music_player_b if _active_music_player == _music_player_a else _music_player_a
	next_player.stream = stream
	var target_vol = (music_volume * master_volume) if not mute_all else 0.0
	next_player.volume_db = -80.0
	next_player.pitch_scale = 1.0 # 1.0x pitch immune to Engine.time_scale
	next_player.play()
	
	# Crossfade via tween
	var tw := create_tween().set_parallel(true).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_property(next_player, "volume_db", linear_to_db(target_vol), crossfade_duration)
	tw.tween_property(_active_music_player, "volume_db", -80.0, crossfade_duration)
	
	await tw.finished
	_active_music_player.stop()
	_active_music_player = next_player


func play_stinger(cue_name: String) -> void:
	var path := AudioCueDB.get_music_path(cue_name)
	if path.is_empty():
		return
	var stream := load(path) as AudioStream
	if not stream:
		return
	# Play stinger on an SFX player or dedicated stinger slot
	var p := _get_available_sfx_player()
	if p:
		p.stream = stream
		p.volume_db = linear_to_db(music_volume * master_volume) if not mute_all else -80.0
		p.pitch_scale = 1.0
		p.play()


func trigger_ducking(duck_db: float, duration: float) -> void:
	if not _active_music_player or not _active_music_player.playing:
		return
	var orig_vol = linear_to_db((music_volume * master_volume) if not mute_all else 0.0)
	var ducked_vol = orig_vol + duck_db
	var tw := create_tween()
	tw.tween_property(_active_music_player, "volume_db", ducked_vol, 0.05)
	tw.tween_interval(duration)
	tw.tween_property(_active_music_player, "volume_db", orig_vol, 0.15)


func play_sfx(cue_name: String, is_foley: bool = false) -> void:
	if mute_all or master_volume <= 0.0 or sfx_volume <= 0.0:
		return
		
	# 65ms per-cue retrigger cooldown anti-spam
	var now := Time.get_ticks_msec()
	if _cue_cooldowns.has(cue_name) and now - _cue_cooldowns[cue_name] < 65:
		return
	_cue_cooldowns[cue_name] = now
	
	var path := AudioCueDB.get_combat_path(cue_name)
	if path.is_empty():
		path = AudioCueDB.get_ui_path(cue_name)
	if path.is_empty():
		return
		
	var stream := load(path) as AudioStream
	if not stream:
		return
		
	var p := _get_available_sfx_player()
	if not p:
		return
		
	p.stream = stream
	var base_vol = sfx_volume * master_volume
	if is_foley:
		# ±1 dB gain variance (~0.89 to 1.12 multiplier)
		var gain_var = randf_range(0.89, 1.12)
		base_vol *= gain_var
		# ±5% pitch micro-jitter (0.95 - 1.05)
		p.pitch_scale = randf_range(0.95, 1.05)
	else:
		p.pitch_scale = 1.0 # 1.0x real-time pitch immune to Engine.time_scale
		
	p.volume_db = linear_to_db(base_vol)
	p.play()


func play_vocal(drifter_id: String, cue_name: String) -> void:
	if not battle_voices_enabled or mute_all or master_volume <= 0.0 or sfx_volume <= 0.0:
		return
	if _global_vocal_active:
		return
		
	# >= 1.5s cooldown per Drifter
	var now := Time.get_ticks_msec()
	if _drifter_cooldowns.has(drifter_id) and now - _drifter_cooldowns[drifter_id] < 1500:
		return
	_drifter_cooldowns[drifter_id] = now
	_global_vocal_active = true
	
	var path := AudioCueDB.get_vocal_path(drifter_id, cue_name)
	var stream := load(path) as AudioStream
	if not stream:
		# fallback to default
		path = AudioCueDB.get_vocal_path("drifter_vega", cue_name)
		stream = load(path) as AudioStream
	if not stream:
		_global_vocal_active = false
		return
		
	var p := _get_available_sfx_player()
	if not p:
		_global_vocal_active = false
		return
		
	p.stream = stream
	p.volume_db = linear_to_db(sfx_volume * master_volume * 0.9)
	p.pitch_scale = 1.0 # 1.0x real-time playback pitch immune to Engine.time_scale
	p.play()
	
	# Release global vocal lock after clip duration (or approx 1.0s)
	get_tree().create_timer(1.0).timeout.connect(func(): _global_vocal_active = false)


func trigger_haptics() -> void:
	if not haptics_enabled:
		return
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(40)


func _get_available_sfx_player() -> AudioStreamPlayer:
	# Enforce 8 concurrent SFX voices hard cap
	var active_count = 0
	var candidate: AudioStreamPlayer = null
	for p in _sfx_players:
		if p.playing:
			active_count += 1
		else:
			if not candidate:
			   candidate = p
	if active_count >= _max_sfx_voices:
		# steal oldest/first SFX player
		candidate = _sfx_players[0]
		candidate.stop()
	return candidate
