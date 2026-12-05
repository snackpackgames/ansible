class_name NakamaClientAdapter
extends Node

## Production-grade Nakama client adapter for Ansible (browser & mobile compatible).
## Wraps NakamaClient (stateless HTTPS rpc_async for gameplay) and persistent
## NakamaSocket (wss:// for push), handles UUID v4 device auth, 2-token session
## persistence & near-expiry refresh, suspension/resume & tab-visibility reconnection
## with exponential backoff + jitter, and production boot gating vs. opt-in local dev sim.

signal connection_mode_changed(mode_label: String)
signal boot_gate_triggered(active: bool)
signal session_authenticated(session: NakamaSession)
signal error_occurred(message: String)

const SESSION_STORAGE_PATH := "user://nakama_session.json"
const DEVICE_ID_STORAGE_PATH := "user://ansible_device_id.txt"
const REFRESH_MARGIN_SECONDS := 300
const BACKOFF_CAP := 30.0
const BASE_BACKOFF := 1.0
const DEFAULT_DEV_SERVER_KEY := "defaultkey"

@export var server_host: String = "127.0.0.1"
@export var server_port: int = 7350
@export var server_key: String = DEFAULT_DEV_SERVER_KEY
@export var use_ssl: bool = false
@export var auto_connect: bool = true
@export var session_storage_path: String = SESSION_STORAGE_PATH
@export var device_id_storage_path: String = DEVICE_ID_STORAGE_PATH
@export var auto_initialize_on_ready: bool = true

var _engine := BattleEngine.new()
var _online := false
var _client: NakamaClient = null
var _socket: NakamaSocket = null
var _session: NakamaSession = null
var _boot_gate_active := false
var _boot_gate_reason := ""
var _dev_local_sim := false
var _transport: Object = null
var _visibility_callback: Variant = null

var _reconnect_attempts := 0
var _reconnect_timer := 0.0
var _is_reconnecting := false
var _is_connecting_socket := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dev_local_sim = _detect_dev_local_sim()

	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var js_proto: String = str(JavaScriptBridge.eval("window.location.protocol"))
		var js_host: String = str(JavaScriptBridge.eval("window.location.hostname"))
		apply_web_protocol(js_proto, js_host)
		_register_web_visibility_hook()

	if auto_initialize_on_ready:
		initialize()


func _detect_dev_local_sim() -> bool:
	if OS.has_feature("editor") or OS.has_feature("test"):
		return true
	if OS.get_environment("ANSIBLE_LOCAL_SIM") == "1":
		return true
	for arg in OS.get_cmdline_args():
		if arg == "--local-sim" or arg == "--auto-playtest":
			return true
	for arg in OS.get_cmdline_user_args():
		if arg == "--local-sim" or arg == "--auto-playtest":
			return true
	return false


func set_dev_local_sim(enabled: bool) -> void:
	_dev_local_sim = enabled


func is_dev_local_sim() -> bool:
	return _dev_local_sim


## Injects a test transport responder implementing the adapter transport seam:
##   authenticate_device_async(device_id: String) -> NakamaSession
##   session_refresh_async(session: NakamaSession) -> NakamaSession
##   link_email_async(session: NakamaSession, email: String, password: String) -> Variant
##   rpc_async(session: NakamaSession, rpc_id: String, payload: String) -> Variant
##   connect_socket_async(session: NakamaSession) -> Variant
func set_transport(transport: Object) -> void:
	_transport = transport


func apply_web_protocol(protocol: String, hostname: String = "") -> void:
	if protocol.to_lower() == "https:":
		use_ssl = true
		if hostname != "":
			server_host = hostname
	else:
		use_ssl = false


func _register_web_visibility_hook() -> void:
	if not (OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge")):
		return
	_visibility_callback = JavaScriptBridge.create_callback(_on_web_visibility_changed)
	var doc: Variant = JavaScriptBridge.get_interface("document")
	if doc != null:
		doc.addEventListener("visibilitychange", _visibility_callback)


func _on_web_visibility_changed(_args: Array) -> void:
	if not (OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge")):
		return
	var hidden: bool = bool(JavaScriptBridge.eval("document.hidden"))
	handle_app_visibility_change(hidden)


func handle_app_visibility_change(hidden: bool) -> void:
	if hidden:
		_persist_session()
	elif _session != null and not _online and not _is_connecting_socket:
		_check_and_reconnect_socket()


func initialize() -> void:
	if _transport == null and _client == null:
		if not _dev_local_sim and server_key == DEFAULT_DEV_SERVER_KEY:
			_set_boot_gate(true, "Production build cannot connect with default development server key.")
			error_occurred.emit(_boot_gate_reason)
			return
		var scheme: String = "https" if use_ssl else "http"
		_client = Nakama.create_client(server_key, server_host, server_port, scheme)

	await _try_restore_session()

	if _session == null and not _dev_local_sim:
		await _authenticate_device()

	if _session == null and not _dev_local_sim:
		_set_boot_gate(true, "Unable to reach Ansible frontier servers. Check your connection and retry.")
	else:
		_set_boot_gate(false, "")
		if auto_connect and _session != null:
			await _try_connect_socket()


func _set_boot_gate(active: bool, reason: String) -> void:
	_boot_gate_active = active
	_boot_gate_reason = reason
	boot_gate_triggered.emit(active)
	connection_mode_changed.emit(get_mode_label())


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


func get_boot_gate_reason() -> String:
	return _boot_gate_reason


func is_online() -> bool:
	return _online


func get_reconnect_attempts() -> int:
	return _reconnect_attempts


func get_reconnect_timer() -> float:
	return _reconnect_timer


func is_reconnecting() -> bool:
	return _is_reconnecting


## Generates and persists a random RFC-4122 UUID v4 in private user:// storage
## without ever calling OS.get_unique_id().
func get_or_create_device_id() -> String:
	if device_id_storage_path == "":
		return Nakama.get_device_id()

	if FileAccess.file_exists(device_id_storage_path):
		var read_file := FileAccess.open(device_id_storage_path, FileAccess.READ)
		if read_file != null:
			var stored: String = read_file.get_as_text().strip_edges()
			read_file.close()
			if stored.length() == 36:
				return stored

	var uuid: String = _generate_uuid_v4()
	var write_file := FileAccess.open(device_id_storage_path, FileAccess.WRITE)
	if write_file != null:
		write_file.store_string(uuid)
		write_file.close()
	return uuid


static func _generate_uuid_v4() -> String:
	var bytes: PackedByteArray = Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var hex: String = bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [
		hex.substr(0, 8),
		hex.substr(8, 4),
		hex.substr(12, 4),
		hex.substr(16, 4),
		hex.substr(20, 12),
	]


func _try_restore_session() -> void:
	if not FileAccess.file_exists(session_storage_path):
		return
	var file := FileAccess.open(session_storage_path, FileAccess.READ)
	if file == null:
		return
	var text: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK or not (json.get_data() is Dictionary):
		return

	var data: Dictionary = json.get_data()
	var token: String = String(data.get("auth_token", ""))
	var refresh_token: String = String(data.get("refresh_token", ""))
	if token == "":
		return

	# Work around nakama-godot 1-arg restore bug by passing both token and refresh_token.
	var restored := NakamaSession.new(token, false, refresh_token)
	if restored == null or not restored.is_valid():
		_session = null
		return

	_session = restored
	if _session.is_refresh_expired():
		_session = null
		_persist_session()
		return

	if _session.is_expired() or _session.would_expire_in(REFRESH_MARGIN_SECONDS):
		await _refresh_or_clear_session()


func _refresh_or_clear_session() -> bool:
	if _session == null:
		return false
	if _session.is_refresh_expired():
		_session = null
		_persist_session()
		return false
	var refreshed: Variant = await _transport_refresh_session(_session)
	if refreshed != null and not refreshed.is_exception() and refreshed.is_valid():
		_session = refreshed
		_persist_session()
		return true
	_session = null
	_persist_session()
	return false


func ensure_valid_session() -> bool:
	if _session != null and _session.is_valid():
		if not _session.is_expired() and not _session.would_expire_in(REFRESH_MARGIN_SECONDS):
			return true
		if await _refresh_or_clear_session():
			return true
	await _authenticate_device()
	return _session != null and _session.is_valid()


func _persist_session() -> void:
	if _session == null:
		if FileAccess.file_exists(session_storage_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(session_storage_path))
		return

	var data := {
		"auth_token": _session.token,
		"refresh_token": _session.refresh_token,
	}
	var file := FileAccess.open(session_storage_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))
		file.close()


func _authenticate_device() -> void:
	var device_id: String = get_or_create_device_id()
	if device_id == "":
		return
	var session: Variant = await _transport_authenticate_device(device_id)
	if session != null and not session.is_exception() and session.is_valid():
		_session = session
		_persist_session()
		session_authenticated.emit(_session)
	else:
		var err_msg: String = "Unknown auth error"
		if session != null and session.get_exception() != null:
			err_msg = str(session.get_exception().message)
		error_occurred.emit(err_msg)


func link_email(email: String, password: String) -> bool:
	if not await ensure_valid_session():
		return false
	var res: Variant = await _transport_link_email(_session, email, password)
	return res != null and not res.is_exception()


func retry_connection() -> bool:
	_set_boot_gate(false, "")
	if _transport == null and _client == null:
		if not _dev_local_sim and server_key == DEFAULT_DEV_SERVER_KEY:
			_set_boot_gate(true, "Production build cannot connect with default development server key.")
			return false
		var scheme: String = "https" if use_ssl else "http"
		_client = Nakama.create_client(server_key, server_host, server_port, scheme)

	var ok: bool = await ensure_valid_session()
	if ok:
		if auto_connect:
			await _try_connect_socket()
		_set_boot_gate(false, "")
		return true

	_set_boot_gate(true, "Connection failed. Please check your network and retry.")
	return false


func start_battle(battle_id: String = "frontier_skirmish", seed_val: int = 2026) -> Dictionary:
	if not _dev_local_sim:
		if not await ensure_valid_session():
			_set_boot_gate(true, "Authenticated Nakama session required to start a battle.")
			return {}

	if _session != null and (_transport != null or _client != null):
		if await ensure_valid_session():
			var payload: String = JSON.stringify({"battle_id": battle_id, "seed": str(seed_val)})
			var rpc_res: Variant = await _transport_rpc(_session, "ansible_battle_start", payload)
			if rpc_res != null and not rpc_res.is_exception():
				var json := JSON.new()
				if json.parse(str(rpc_res.payload)) == OK and json.get_data() is Dictionary:
					var state_dict: Dictionary = json.get_data()
					_engine.state = state_dict
					connection_mode_changed.emit(get_mode_label())
					return state_dict
		if not _dev_local_sim:
			_set_boot_gate(true, "Failed to start authoritative battle on server.")
			return {}

	var st: Dictionary = _engine.init_default_battle(battle_id, seed_val)
	if _dev_local_sim and _session == null:
		connection_mode_changed.emit("LOCAL SIM // DEV FALLBACK")
	else:
		connection_mode_changed.emit(get_mode_label())
	return st


func submit_action(action: Dictionary = {}) -> Dictionary:
	if not _dev_local_sim:
		if not await ensure_valid_session():
			_set_boot_gate(true, "Authenticated Nakama session required to submit actions.")
			return {"ok": false, "error": "Disconnected: authentication required"}

	var actor_id: String = String(action.get("actor_id", ""))
	var skill_id: String = String(action.get("skill_id", ""))
	var target_id: String = String(action.get("target_id", ""))
	var battle_id: String = String(_engine.state.get("battle_id", "frontier_skirmish"))

	if _session != null and (_transport != null or _client != null) and battle_id != "":
		if await ensure_valid_session():
			var action_payload := {
				"actor_id": actor_id,
				"skill_id": skill_id,
				"target_id": target_id,
			}
			var payload: String = JSON.stringify({"battle_id": battle_id, "action": action_payload})
			var rpc_res: Variant = await _transport_rpc(_session, "ansible_battle_step", payload)
			if rpc_res != null and not rpc_res.is_exception():
				var json := JSON.new()
				if json.parse(str(rpc_res.payload)) == OK and json.get_data() is Dictionary:
					var res_dict: Dictionary = json.get_data()
					if res_dict.has("state") and res_dict["state"] is Dictionary:
						_engine.state = res_dict["state"]
					return res_dict
		if not _dev_local_sim:
			return {"ok": false, "error": "Server unreachable"}

	return _engine.step_turn(action)


func _try_connect_socket() -> void:
	if _session == null or (_transport == null and _client == null):
		return
	if _online or _socket != null or _is_connecting_socket:
		return

	_is_connecting_socket = true
	var connected: Variant = await _transport_connect_socket(_session)
	_is_connecting_socket = false

	if connected != null and not connected.is_exception():
		_online = true
		_reconnect_attempts = 0
		_is_reconnecting = false
		_reconnect_timer = 0.0
		connection_mode_changed.emit(get_mode_label())
	else:
		_online = false
		_teardown_socket()
		_schedule_reconnect()


func _teardown_socket() -> void:
	if _socket != null:
		if _socket.closed.is_connected(_on_socket_closed):
			_socket.closed.disconnect(_on_socket_closed)
		if _socket.received_error.is_connected(_on_socket_error):
			_socket.received_error.disconnect(_on_socket_error)
		_socket = null


func _on_socket_closed() -> void:
	handle_socket_closed(0)


func handle_socket_closed(_close_code: int = 0) -> void:
	_online = false
	_is_connecting_socket = false
	_teardown_socket()
	connection_mode_changed.emit(get_mode_label())
	_schedule_reconnect()


func _on_socket_error(_err: Variant) -> void:
	_online = false
	connection_mode_changed.emit(get_mode_label())


func compute_reconnect_delay(attempt: int, jitter_unit: float = -1.0) -> float:
	var clamped_attempt: int = maxi(1, attempt)
	var backoff: float = minf(BACKOFF_CAP, BASE_BACKOFF * pow(2.0, float(clamped_attempt - 1)))
	var unit: float = randf() if jitter_unit < 0.0 else clampf(jitter_unit, 0.0, 1.0)
	var jitter: float = backoff * (unit * 0.4 - 0.2)
	return maxf(0.5, backoff + jitter)


func _schedule_reconnect() -> void:
	if _is_reconnecting:
		return
	_is_reconnecting = true
	_reconnect_attempts += 1
	_reconnect_timer = compute_reconnect_delay(_reconnect_attempts)


func _process(delta: float) -> void:
	if _is_reconnecting:
		_reconnect_timer -= delta
		if _reconnect_timer <= 0.0:
			_is_reconnecting = false
			_check_and_reconnect_socket()


func _check_and_reconnect_socket() -> void:
	if _session == null or _online or _is_connecting_socket:
		return
	if not await ensure_valid_session():
		if not _dev_local_sim:
			_set_boot_gate(true, "Session expired and could not be renewed. Retry to reconnect.")
		return
	await _try_connect_socket()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_persist_session()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			if _session != null and not _online and not _is_connecting_socket:
				_check_and_reconnect_socket()


# ============================================================================
# Transport Seam (live NakamaClient/NakamaSocket vs. injected GUT test stub)
# ============================================================================

func _transport_authenticate_device(device_id: String) -> Variant:
	if _transport != null:
		return await _transport.authenticate_device_async(device_id)
	if _client == null:
		return null
	return await _client.authenticate_device_async(device_id)


func _transport_refresh_session(session: NakamaSession) -> Variant:
	if _transport != null:
		return await _transport.session_refresh_async(session)
	if _client == null:
		return null
	return await _client.session_refresh_async(session)


func _transport_link_email(session: NakamaSession, email: String, password: String) -> Variant:
	if _transport != null:
		return await _transport.link_email_async(session, email, password)
	if _client == null:
		return null
	return await _client.link_email_async(session, email, password)


func _transport_rpc(session: NakamaSession, rpc_id: String, payload: String) -> Variant:
	if _transport != null:
		return await _transport.rpc_async(session, rpc_id, payload)
	if _client == null:
		return null
	return await _client.rpc_async(session, rpc_id, payload)


func _transport_connect_socket(session: NakamaSession) -> Variant:
	if _transport != null:
		return await _transport.connect_socket_async(session)
	if _client == null:
		return null
	_socket = Nakama.create_socket_from(_client)
	_socket.closed.connect(_on_socket_closed)
	_socket.received_error.connect(_on_socket_error)
	return await _socket.connect_async(session)
