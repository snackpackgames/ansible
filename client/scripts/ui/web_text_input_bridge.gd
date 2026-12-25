class_name WebTextInputBridge
extends Node
## WebTextInputBridge: Bridges occasional Mobile Web text fields (Email/Password linking,
## Friend Codes, Drifter rename) to the Starlight Ink HTML <input> overlay in client/web/shell.html,
## avoiding Godot's experimental_virtual_keyboard resize/clipping glitches on iOS Safari.
## Falls back cleanly to native Godot input on Desktop/iOS/Android.

signal submitted(value: String)
signal cancelled

var is_open: bool = false
var active_field_id: String = ""
var current_value: String = ""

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


## Request text input. Returns true when routed to the HTML overlay, false when using native fallback.
func open_input(
	field_id: String,
	prompt_label: String,
	initial_text: String = "",
	input_type: String = "text",
	max_length: int = 64
) -> bool:
	active_field_id = field_id
	current_value = initial_text
	is_open = true

	if not _is_web_platform():
		return false

	var payload := JSON.stringify({
		"fieldId": field_id,
		"label": prompt_label,
		"value": initial_text,
		"type": input_type,
		"maxLength": maxi(1, max_length),
	})
	var js := "(window.AnsibleWebShell && window.AnsibleWebShell.openTextInput) ? window.AnsibleWebShell.openTextInput(%s) : false" % payload
	var opened: Variant = _eval_js(js)
	return bool(opened)


## Poll the HTML <input> overlay result (called each frame while open on Web, or directly in tests).
func poll_web_result() -> bool:
	if not is_open or not _is_web_platform():
		return false
	var raw: Variant = _eval_js(
		"(window.AnsibleWebShell && window.AnsibleWebShell.pollTextInputJson) ? window.AnsibleWebShell.pollTextInputJson() : ''"
	)
	if not (raw is String) or raw.is_empty():
		return false
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return false
	var status: String = str(parsed.get("status", "pending"))
	if status == "submitted":
		current_value = str(parsed.get("value", ""))
		is_open = false
		submitted.emit(current_value)
		return true
	if status == "cancelled":
		is_open = false
		cancelled.emit()
		return true
	return false


func _process(_delta: float) -> void:
	if is_open and _is_web_platform():
		poll_web_result()


## Native / non-Web fallback completion helpers.
func submit_fallback(value: String) -> void:
	if not is_open:
		return
	current_value = value
	is_open = false
	submitted.emit(current_value)


func cancel_fallback() -> void:
	if not is_open:
		return
	is_open = false
	if _is_web_platform():
		_eval_js("window.AnsibleWebShell && window.AnsibleWebShell.closeTextInput && window.AnsibleWebShell.closeTextInput()")
	cancelled.emit()
