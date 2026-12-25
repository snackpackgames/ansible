extends GutTest
## TestWebExportHardening: Audits Godot 4 Compatibility (WebGL2 / Mobile GLES3) settings,
## shader TIME precision hygiene, single-threaded Web export preset invariants,
## and WebAudioUnlock first-gesture behavior (#50).


func test_project_settings_compatibility_vram_and_sample_audio() -> void:
	assert_eq(
		ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		"gl_compatibility",
		"Desktop renderer must be pinned to gl_compatibility"
	)
	assert_eq(
		ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile"),
		"gl_compatibility",
		"Mobile renderer must be pinned to gl_compatibility"
	)
	assert_true(
		bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_s3tc_bptc")),
		"Desktop S3TC/BPTC VRAM compression must be enabled"
	)
	assert_true(
		bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc")),
		"Mobile ETC2/ASTC VRAM compression must be enabled"
	)
	assert_eq(
		int(ProjectSettings.get_setting("audio/general/default_playback_type.web")),
		AudioServer.PLAYBACK_TYPE_SAMPLE,
		"Web audio default playback type must be Sample mode"
	)


func test_export_presets_preserve_single_threaded_web_contract() -> void:
	var cfg := FileAccess.get_file_as_string("res://export_presets.cfg")
	assert_true(cfg.contains('variant/thread_support=false'), "Web export must stay single-threaded")
	assert_true(cfg.contains('variant/extensions_support=false'), "Web export must keep extensions_support=false")
	assert_true(cfg.contains('html/canvas_resize_policy=2'), "Web export must use adaptive canvas resize")
	assert_true(cfg.contains('export_path="export/web/index.html"'), "Web export must preserve index.* basenames")


func test_all_custom_shaders_wrap_time_and_avoid_rendering_device_features() -> void:
	var dir := DirAccess.open("res://shaders")
	assert_not_null(dir, "res://shaders directory must exist")
	dir.list_dir_begin()
	var checked := 0
	var fname := dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.ends_with(".gdshader"):
			checked += 1
			var src := FileAccess.get_file_as_string("res://shaders/" + fname)
			assert_false(src.contains("shader_type compute"), "%s must not use compute shaders" % fname)
			assert_false(src.contains("image2D"), "%s must not use RenderingDevice image2D" % fname)
			if src.contains("TIME"):
				assert_true(
					src.contains("mod(TIME,") or src.contains("highp"),
					"%s uses TIME and must wrap it with mod(TIME, ...) or highp for mediump mobile GPUs" % fname
				)
		fname = dir.get_next()
	dir.list_dir_end()
	assert_gte(checked, 4, "Should audit all bundled custom shaders")


func test_icon_2d_import_uses_lossless_not_vram() -> void:
	var imp := FileAccess.get_file_as_string("res://icon.svg.import")
	assert_true(imp.contains("compress/mode=0"), "2D icon should use Lossless (not VRAM S3TC+ETC2 duplication)")


func test_web_audio_unlock_first_gesture_and_resume() -> void:
	var calls: Array[String] = []
	var unlocker := WebAudioUnlock.new()
	unlocker.set_js_bridge_stub(func(code: String) -> Variant:
		calls.append(code)
		return true
	, true)
	add_child_autofree(unlocker)
	watch_signals(unlocker)

	assert_false(unlocker.is_unlocked(), "Starts locked on Web until first user gesture")

	# Non-pressed release event should not unlock
	var release_ev := InputEventScreenTouch.new()
	release_ev.pressed = false
	unlocker._input(release_ev)
	assert_false(unlocker.is_unlocked())

	# First pressed touch/click/key gesture unlocks audio and resumes AudioContext
	var tap_ev := InputEventScreenTouch.new()
	tap_ev.pressed = true
	unlocker._input(tap_ev)
	assert_true(unlocker.is_unlocked(), "First gesture unlocks WebAudio")
	assert_signal_emitted(unlocker, "audio_unlocked")
	assert_eq(calls.size(), 1, "AudioContext.resume JS snippet invoked once on unlock")

	# Subsequent gestures are idempotent
	assert_false(unlocker.unlock_audio(), "unlock_audio is idempotent after first unlock")
	assert_eq(calls.size(), 1)
