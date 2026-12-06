class_name WebAudioUnlock
extends Node

## First-gesture browser WebAudio unlock hook for Godot 4 Web exports
## (compatible with single-threaded Sample playback mode).

var _unlocked: bool = false


func _ready() -> void:
	if not OS.has_feature("web"):
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(true)


func _unhandled_input(event: InputEvent) -> void:
	if _unlocked:
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		if event.pressed:
			_unlock_audio()


func _unlock_audio() -> void:
	if _unlocked:
		return
	_unlocked = true

	if JavaScriptBridge.eval("typeof window !== 'undefined'") != null:
		JavaScriptBridge.eval("""
			if (window.AudioContext || window.webkitAudioContext) {
				var ctx = window.GODOT_AUDIO_CONTEXT || window.audioContext;
				if (ctx && ctx.state === 'suspended') {
					ctx.resume();
				}
			}
		""")

	AudioServer.set_bus_mute(0, false)
	queue_free()
