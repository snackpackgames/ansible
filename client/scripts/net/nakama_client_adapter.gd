class_name NakamaClientAdapter
extends Node

## Production-grade Nakama client adapter for Ansible (browser & mobile compatible).
## Wraps NakamaClient (HTTPS rpc_async for gameplay) and persistent NakamaSocket (wss:// for push),
## handles UUID device auth, 2-token session persistence & refresh, suspension/resume reconnection,
## and production boot gating vs. local dev simulation fallback.

signal connection_mode_changed(mode_label: String)
signal boot_gate_triggered(active: bool)
signal session_authenticated(session: NakamaSession)
signal error_occurred(message: String)

const SESSION_STORAGE_PATH := "user://nakama_session.json"
const BACKOFF_CAP := 30.0
const BASE_BACKOFF := 1.0

@export var server_host: String = "127.0.0.1"
@export var server_port: int = 7350
@export var server_key: String = "defaultkey"
@export var use_ssl: bool = false
@export var auto_connect: bool = true

var _engine := BattleEngine.new()
var _online := false
var _client: NakamaClient = null
var _socket: NakamaSocket = null
var _session: NakamaSession = null
var _boot_gate_active := false
var _dev_local_sim := false

var _reconnect_attempts := 0
var _reconnect_timer := 0.0
var _is_reconnecting := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	# Determine if local dev sim is allowed
	_dev_local_sim = OS.has_feature("editor") || OS.has_feature("test") || OS.get_environment("ANSIBLE_LOCAL_SIM") == "1"
	
	# Auto-detect https/wss on web builds
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var js_proto = JavaScriptBridge.eval("window.location.protocol")
		if js_proto == "https:":
			use_ssl = true
			var host = JavaScriptBridge.eval("window.location.hostname")
			if host and host != "":
				server_host = host

	_init_nakama()


func _init_nakama() -> void:
	var scheme = "https" if use_ssl else "http"
	_client = Nakama.create_client(server_key, server_host, server_port, scheme)
	
	_try_restore_session()
	
	if _session == null and not _dev_local_sim:
		await _authenticate_device()

	if _session == null and not _dev_local_sim:
		_boot_gate_active = true
		boot_gate_triggered.emit(true)
		connection_mode_changed.emit("DISCONNECTED // BOOT GATE")
	else:
		_boot_gate_active = false
		boot_gate_triggered.emit(false)
		if auto_connect and _session != null:
			_try_connect_socket()


func get_mode_label() -> String:
	if _online:
		return "NAKAMA WS // RUST-WASM"
	elif _session != null:
		return "NAKAMA HTTPS // AUTHENTICATED"
	elif _dev_local_sim:
		return "LOCAL SIM // DEV FALLBACK"
	else:
		return "DISCONNECTED // BOOT GATE"


func get_engine() -> BattleEngine:
	return _engine


func get_session() -> NakamaSession:
	return _session


func is_boot_gate_active() -> bool:
	return _boot_gate_active


func _try_restore_session() -> void:
	if not FileAccess.file_exists(SESSION_STORAGE_PATH):
		return
	var file := FileAccess.open(SESSION_STORAGE_PATH, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text()
	file.close()
	
	var json := JSON.new()
	if json.parse(text) == OK and json.get_data() is Dictionary:
		var data: Dictionary = json.get_data()
		var token := String(data.get("auth_token", ""))
		var refresh_token := String(data.get("refresh_token", ""))
		if token != "":
			# Work around nakama-godot #207 by passing both token and refresh_token
			_session = NakamaSession.new(token, true, refresh_token)
			if _session != null and _session.is_valid():
				if _session.is_refresh_expired():
					_session = null
				elif _session.is_expired():
					var refreshed = await _client.session_refresh_async(_session)
					if refreshed != null and not refreshed.is_exception():
						_session = refreshed
						_persist_session()
					else:
						_session = null


func _persist_session() -> void:
	if _session == null:
		if FileAccess.file_exists(SESSION_STORAGE_PATH):
			DirAccess.remove_absolute(SESSION_STORAGE_PATH)
		return
	
	var data := {
		"auth_token": _session.token,
		"refresh_token": _session.refresh_token
	}
	var file := FileAccess.open(SESSION_STORAGE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))
		file.close()


func _authenticate_device() -> void:
	var device_id := Nakama.get_device_id()
	if device_id == "":
		return
	var session = await _client.authenticate_device_async(device_id)
	if session != null and not session.is_exception() and session.is_valid():
		_session = session
		_persist_session()
		session_authenticated.emit(_session)
	else:
		var err_msg = session.get_exception().message if session and session.get_exception() else "Unknown auth error"
		error_occurred.emit(err_msg)


func link_email(email: String, password: String) -> bool:
	if _session == null:
		return false
	var res = await _client.link_email_async(_session, email, password)
	return res != null and not res.is_exception()


func retry_connection() -> void:
	_boot_gate_active = false
	boot_gate_triggered.emit(false)
	await _authenticate_device()
	if _session != null:
		_try_connect_socket()
	else:
		_boot_gate_active = true
		boot_gate_triggered.emit(true)


func start_battle(battle_id: String = "frontier_skirmish", seed_val: int = 2026) -> Dictionary:
	if _session != null and _client != null:
		var payload = JSON.stringify({"battle_id": battle_id, "seed": seed_val})
		var rpc_res = await _client.rpc_async(_session, "ansible_battle_start", payload)
		if rpc_res != null and not rpc_res.is_exception():
			var state_dict = {}
			var json = JSON.new()
			if json.parse(rpc_res.payload) == OK and json.get_data() is Dictionary:
				state_dict = json.get_data()
				_engine.state = state_dict
				connection_mode_changed.emit(get_mode_label())
				return state_dict

	var st := _engine.init_default_battle(battle_id, seed_val)
	if _dev_local_sim and _session == null:
		connection_mode_changed.emit("LOCAL SIM // DEV FALLBACK")
	else:
		connection_mode_changed.emit(get_mode_label())
	return st


func submit_action(action: Dictionary = {}) -> Dictionary:
	var actor_id = String(action.get("actor_id", ""))
	var skill_id = String(action.get("skill_id", ""))
	var target_id = String(action.get("target_id", ""))
	var battle_id = String(_engine.state.get("battle_id", "frontier_skirmish"))

	if _session != null and _client != null and battle_id != "":
		var action_payload = {"actor_id": actor_id, "skill_id": skill_id, "target_id": target_id}
		var payload = JSON.stringify({"battle_id": battle_id, "action": action_payload})
		var rpc_res = await _client.rpc_async(_session, "ansible_battle_step", payload)
		if rpc_res != null and not rpc_res.is_exception():
			var json = JSON.new()
			if json.parse(rpc_res.payload) == OK and json.get_data() is Dictionary:
				var res_dict: Dictionary = json.get_data()
				if res_dict.has("state") and res_dict["state"] is Dictionary:
					_engine.state = res_dict["state"]
				return res_dict

	return _engine.step_turn(action)


func _try_connect_socket() -> void:
	if _session == null || _client == null:
		return
	if _socket != null:
		return
	
	_socket = Nakama.create_socket_from(_client)
	_socket.closed.connect(_on_socket_closed)
	_socket.received_error.connect(_on_socket_error)
	
	var connected = await _socket.connect_async(_session)
	if connected != null and not connected.is_exception():
		_online = true
		_reconnect_attempts = 0
		connection_mode_changed.emit(get_mode_label())
	else:
		_online = false
		_socket = null
		_schedule_reconnect()


func _on_socket_closed() -> void:
	_online = false
	_socket = null
	connection_mode_changed.emit(get_mode_label())
	_schedule_reconnect()


func _on_socket_error(_err) -> void:
	_online = false
	connection_mode_changed.emit(get_mode_label())


func _schedule_reconnect() -> void:
	if _is_reconnecting:
		return
	_is_reconnecting = true
	_reconnect_attempts += 1
	var backoff = min(BACKOFF_CAP, BASE_BACKOFF * pow(2.0, _reconnect_attempts - 1))
	var jitter = backoff * (randf() * 0.4 - 0.2)
	_reconnect_timer = max(0.5, backoff + jitter)


func _process(delta: float) -> void:
	if _is_reconnecting:
		_reconnect_timer -= delta
		if _reconnect_timer <= 0.0:
			_is_reconnecting = false
			_check_and_reconnect_socket()


func _check_and_reconnect_socket() -> void:
	if _session == null:
		return
	if _session.is_expired():
		var refreshed = await _client.session_refresh_async(_session)
		if refreshed != null and not refreshed.is_exception():
			_session = refreshed
			_persist_session()
		else:
			return
	_try_connect_socket()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_persist_session()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			if _session != null and not _online and _socket == null:
				_check_and_reconnect_socket()
