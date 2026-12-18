class_name WebAudioUnlock
extends Node
## First-gesture browser WebAudio unlock hook for Godot 4 Web exports
## (compatible with single-threaded Sample playback mode and Chrome/Safari autoplay policies).
## Exposes resume_audio_context() and audio_unlocked signal so AudioManager (#85) can extend it cleanly.

signal audio_unlocked

var _unlocked: bool = false
var _js_eval_override: Callable = Callable()
var _web_feature_override: int = -1


func set_js_bridge_stub(evaluator: Callable, force_web: bool = true) -> void:
	_js_eval_override = evaluator
	_web_feature_override = 1 if force_web else 0


func clear_js_bridge_stub() -> void:
	_js_eval_override = Callable()
	_web_feature_override = -1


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


func _ready() -> void:
	if not _is_web_platform():
		_unlocked = true
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(true)


func is_unlocked() -> bool:
	return _unlocked


func _input(event: InputEvent) -> void:
	if _unlocked:
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		if event.is_pressed():
			unlock_audio()


func unlock_audio() -> bool:
	if _unlocked:
		return false
	_unlocked = true
	resume_audio_context()
	if AudioServer.get_bus_count() > 0:
		AudioServer.set_bus_mute(0, false)
	audio_unlocked.emit()
	return true


func resume_audio_context() -> void:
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
