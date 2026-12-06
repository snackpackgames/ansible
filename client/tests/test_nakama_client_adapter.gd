extends GutTest

## Headless GUT test suite for NakamaClientAdapter:
## - RFC-4122 UUID v4 device ID generation & persistence (zero OS.get_unique_id calls)
## - 2-token session persistence, restore, near-expiry refresh & expired-refresh fallback
## - Production boot-gate blocking/retry vs. explicit dev local simulation fallback
## - Exponential backoff + jitter reconnection & abrupt close code handling without duplicates
## - Web https: SSL auto-detection & email account linking via transport seam


class StubTransport extends RefCounted:
	var auth_calls: int = 0
	var refresh_calls: int = 0
	var link_email_calls: int = 0
	var rpc_calls: int = 0
	var socket_connect_calls: int = 0
	var last_device_id: String = ""
	var last_rpc_id: String = ""
	var auth_should_fail: bool = false
	var refresh_should_fail: bool = false
	var socket_should_fail: bool = false
	var next_auth_session: NakamaSession = null
	var next_refresh_session: NakamaSession = null
	var next_rpc_payload: String = ""

	func authenticate_device_async(device_id: String) -> NakamaSession:
		auth_calls += 1
		last_device_id = device_id
		if auth_should_fail:
			return NakamaSession.new(null, false, null, NakamaException.new("offline"))
		return next_auth_session

	func session_refresh_async(_session: NakamaSession) -> NakamaSession:
		refresh_calls += 1
		if refresh_should_fail:
			return NakamaSession.new(null, false, null, NakamaException.new("refresh failed"))
		return next_refresh_session

	func link_email_async(_session: NakamaSession, _email: String, _password: String) -> NakamaAsyncResult:
		link_email_calls += 1
		return NakamaAsyncResult.new(null)

	func rpc_async(_session: NakamaSession, rpc_id: String, _payload: String) -> NakamaAPI.ApiRpc:
		rpc_calls += 1
		last_rpc_id = rpc_id
		var rpc := NakamaAPI.ApiRpc.new()
		rpc._payload = next_rpc_payload
		return rpc

	func connect_socket_async(_session: NakamaSession) -> NakamaAsyncResult:
		socket_connect_calls += 1
		if socket_should_fail:
			return NakamaAsyncResult.new(NakamaException.new("socket unreachable"))
		return NakamaAsyncResult.new(null)


static func _make_jwt(uid: String, username: String, exp_unix: int) -> String:
	var header_b64: String = Marshalls.utf8_to_base64('{"alg":"HS256","typ":"JWT"}')
	var payload_json: String = JSON.stringify({
		"uid": uid,
		"usn": username,
		"exp": exp_unix,
	})
	var payload_b64: String = Marshalls.utf8_to_base64(payload_json)
	header_b64 = header_b64.replace("+", "-").replace("/", "_").rstrip("=")
	payload_b64 = payload_b64.replace("+", "-").replace("/", "_").rstrip("=")
	return "%s.%s.sig" % [header_b64, payload_b64]


func _new_test_adapter(suffix: String) -> NakamaClientAdapter:
	var adapter := NakamaClientAdapter.new()
	adapter.auto_initialize_on_ready = false
	adapter.server_key = "test-prod-key"
	adapter.session_storage_path = "user://test_nakama_session_%s.json" % suffix
	adapter.device_id_storage_path = "user://test_ansible_device_%s.txt" % suffix
	_cleanup_file(adapter.session_storage_path)
	_cleanup_file(adapter.device_id_storage_path)
	add_child_autofree(adapter)
	return adapter


func _cleanup_file(user_path: String) -> void:
	if FileAccess.file_exists(user_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(user_path))


func test_uuid_device_generation_and_persistence() -> void:
	var adapter := _new_test_adapter("uuid")
	var id1: String = adapter.get_or_create_device_id()
	assert_eq(id1.length(), 36, "Device ID is 36-char UUID v4")
	assert_eq(id1.substr(14, 1), "4", "UUID v4 version nibble is 4")
	var variant_char: String = id1.substr(19, 1).to_lower()
	assert_true(variant_char in ["8", "9", "a", "b"], "UUID v4 RFC-4122 variant nibble is valid")

	var id2: String = adapter.get_or_create_device_id()
	assert_eq(id1, id2, "Device ID is persisted and stable across calls")

	# Also verify vendored Nakama autoload singleton is registered and works.
	var sdk_id1: String = Nakama.get_device_id()
	var sdk_id2: String = Nakama.get_device_id()
	assert_eq(sdk_id1.length(), 36, "Nakama autoload generates 36-char device ID")
	assert_eq(sdk_id1, sdk_id2, "Nakama autoload persists device ID")
	_cleanup_file(adapter.device_id_storage_path)


func test_two_token_session_restore_and_near_expiry_refresh() -> void:
	var now_unix: int = int(Time.get_unix_time_from_system())
	var near_exp_auth: String = _make_jwt("u_near", "drifter_one", now_unix + 60)
	var long_refresh: String = _make_jwt("u_near", "drifter_one", now_unix + 86400)
	var fresh_auth: String = _make_jwt("u_near", "drifter_one", now_unix + 7200)
	var fresh_refresh: String = _make_jwt("u_near", "drifter_one", now_unix + 172800)

	# Verify 2-token NakamaSession constructor keeps both auth and refresh tokens cleanly.
	var direct := NakamaSession.new(fresh_auth, true, fresh_refresh)
	assert_true(direct.is_valid(), "2-token NakamaSession is valid")
	assert_false(direct.is_exception(), "2-token NakamaSession has no parse exception")
	assert_eq(direct.token, fresh_auth, "Auth token matches")
	assert_eq(direct.refresh_token, fresh_refresh, "Refresh token matches")
	assert_eq(direct.user_id, "u_near", "User ID extracted from JWT")

	# Persist a near-expiry session and verify initialize() proactively refreshes it.
	var adapter := _new_test_adapter("refresh")
	adapter.set_dev_local_sim(false)
	var stub := StubTransport.new()
	stub.next_refresh_session = NakamaSession.new(fresh_auth, false, fresh_refresh)
	adapter.set_transport(stub)

	var f := FileAccess.open(adapter.session_storage_path, FileAccess.WRITE)
	assert_not_null(f, "Session fixture file opens for write")
	f.store_string(JSON.stringify({"auth_token": near_exp_auth, "refresh_token": long_refresh}))
	f.close()

	await adapter.initialize()
	assert_eq(stub.refresh_calls, 1, "Near-expiry stored session triggers proactive refresh")
	assert_eq(stub.auth_calls, 0, "Successful refresh avoids full device re-auth")
	assert_eq(adapter.get_session().token, fresh_auth, "Adapter updated session to refreshed token")
	assert_false(adapter.is_boot_gate_active(), "Boot gate remains inactive after refresh")
	_cleanup_file(adapter.session_storage_path)
	_cleanup_file(adapter.device_id_storage_path)


func test_expired_refresh_token_falls_back_to_reauth() -> void:
	var now_unix: int = int(Time.get_unix_time_from_system())
	var expired_auth: String = _make_jwt("u_old", "drifter_old", now_unix - 120)
	var expired_refresh: String = _make_jwt("u_old", "drifter_old", now_unix - 60)
	var fresh_auth: String = _make_jwt("u_new", "drifter_new", now_unix + 7200)
	var fresh_refresh: String = _make_jwt("u_new", "drifter_new", now_unix + 86400)

	var adapter := _new_test_adapter("expired_refresh")
	adapter.set_dev_local_sim(false)
	var stub := StubTransport.new()
	stub.next_auth_session = NakamaSession.new(fresh_auth, true, fresh_refresh)
	adapter.set_transport(stub)

	var f := FileAccess.open(adapter.session_storage_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"auth_token": expired_auth, "refresh_token": expired_refresh}))
	f.close()

	await adapter.initialize()
	assert_eq(stub.refresh_calls, 0, "Expired refresh token skips futile refresh call")
	assert_eq(stub.auth_calls, 1, "Expired refresh token falls back cleanly to device re-auth")
	assert_eq(adapter.get_session().user_id, "u_new", "Session replaced with fresh re-authenticated session")
	_cleanup_file(adapter.session_storage_path)
	_cleanup_file(adapter.device_id_storage_path)


func test_production_boot_gate_blocks_until_retry_succeeds() -> void:
	var now_unix: int = int(Time.get_unix_time_from_system())
	var fresh_auth: String = _make_jwt("u_prod", "frontier_kid", now_unix + 7200)
	var fresh_refresh: String = _make_jwt("u_prod", "frontier_kid", now_unix + 86400)

	var adapter := _new_test_adapter("boot_gate")
	adapter.set_dev_local_sim(false)
	var stub := StubTransport.new()
	stub.auth_should_fail = true
	adapter.set_transport(stub)

	await adapter.initialize()
	assert_true(adapter.is_boot_gate_active(), "Production boot without session activates boot gate")
	assert_eq(adapter.get_mode_label(), "DISCONNECTED // BOOT GATE", "Mode label reflects boot gate")

	var blocked_state: Dictionary = await adapter.start_battle("blocked", 2026)
	assert_true(blocked_state.is_empty(), "Production mode refuses silent offline local simulation")

	# Server becomes reachable -> retry clears boot gate and connects socket.
	stub.auth_should_fail = false
	stub.next_auth_session = NakamaSession.new(fresh_auth, true, fresh_refresh)
	var retried_ok: bool = await adapter.retry_connection()
	assert_true(retried_ok, "Retry succeeds once server responds")
	assert_false(adapter.is_boot_gate_active(), "Boot gate clears after successful retry")
	assert_true(adapter.is_online(), "Socket connects after retry")
	assert_eq(stub.socket_connect_calls, 1, "Single socket connection established")
	_cleanup_file(adapter.session_storage_path)
	_cleanup_file(adapter.device_id_storage_path)


func test_dev_local_sim_fallback_allows_offline_battle() -> void:
	var adapter := _new_test_adapter("dev_sim")
	adapter.set_dev_local_sim(true)
	await adapter.initialize()
	assert_false(adapter.is_boot_gate_active(), "Dev local sim does not trigger boot gate")
	var st: Dictionary = await adapter.start_battle("dev_skirmish", 2026)
	assert_false(st.is_empty(), "Dev local sim starts deterministic local battle")
	assert_eq(adapter.get_mode_label(), "LOCAL SIM // DEV FALLBACK", "Mode label shows dev local fallback")
	_cleanup_file(adapter.session_storage_path)
	_cleanup_file(adapter.device_id_storage_path)


func test_reconnect_exponential_backoff_and_abrupt_close_codes() -> void:
	var now_unix: int = int(Time.get_unix_time_from_system())
	var fresh_auth: String = _make_jwt("u_ws", "ws_rider", now_unix + 7200)
	var fresh_refresh: String = _make_jwt("u_ws", "ws_rider", now_unix + 86400)

	var adapter := _new_test_adapter("backoff")
	adapter.set_dev_local_sim(false)
	var stub := StubTransport.new()
	stub.next_auth_session = NakamaSession.new(fresh_auth, true, fresh_refresh)
	adapter.set_transport(stub)

	# Verify deterministic backoff curve at neutral jitter (0.5 -> 0% jitter): 1, 2, 4, 8, 16, 30.
	assert_almost_eq(adapter.compute_reconnect_delay(1, 0.5), 1.0, 0.001, "Attempt 1 base delay is 1s")
	assert_almost_eq(adapter.compute_reconnect_delay(2, 0.5), 2.0, 0.001, "Attempt 2 base delay is 2s")
	assert_almost_eq(adapter.compute_reconnect_delay(3, 0.5), 4.0, 0.001, "Attempt 3 base delay is 4s")
	assert_almost_eq(adapter.compute_reconnect_delay(4, 0.5), 8.0, 0.001, "Attempt 4 base delay is 8s")
	assert_almost_eq(adapter.compute_reconnect_delay(6, 0.5), 30.0, 0.001, "Delay caps at 30s")
	# Jitter stays within +-20% of cap (24s..36s)
	var low_jitter: float = adapter.compute_reconnect_delay(6, 0.0)
	var high_jitter: float = adapter.compute_reconnect_delay(6, 1.0)
	assert_almost_eq(low_jitter, 24.0, 0.001, "Lower jitter bound is -20%")
	assert_almost_eq(high_jitter, 36.0, 0.001, "Upper jitter bound is +20%")

	await adapter.initialize()
	assert_true(adapter.is_online(), "Initially online")
	assert_eq(stub.socket_connect_calls, 1, "Connected once")

	# Abrupt socket close codes 0 and -1 schedule reconnect once without duplicate sockets.
	adapter.handle_socket_closed(-1)
	assert_false(adapter.is_online(), "Socket marked offline on abrupt close (-1)")
	assert_true(adapter.is_reconnecting(), "Reconnect timer scheduled")
	assert_eq(adapter.get_reconnect_attempts(), 1, "Attempt counter incremented to 1")

	# Repeated close event while already reconnecting must not duplicate reconnect state.
	adapter.handle_socket_closed(0)
	assert_eq(adapter.get_reconnect_attempts(), 1, "Duplicate close does not double-schedule reconnect")
	_cleanup_file(adapter.session_storage_path)
	_cleanup_file(adapter.device_id_storage_path)


func test_web_https_ssl_auto_detection_and_email_linking() -> void:
	var now_unix: int = int(Time.get_unix_time_from_system())
	var fresh_auth: String = _make_jwt("u_web", "web_drifter", now_unix + 7200)
	var fresh_refresh: String = _make_jwt("u_web", "web_drifter", now_unix + 86400)

	var adapter := _new_test_adapter("web_ssl")
	adapter.apply_web_protocol("https:", "api.ansible.snackpack.games")
	assert_true(adapter.use_ssl, "https: page auto-enables SSL/WSS")
	assert_eq(adapter.server_host, "api.ansible.snackpack.games", "https: updates server_host")

	adapter.apply_web_protocol("http:", "127.0.0.1")
	assert_false(adapter.use_ssl, "http: page keeps use_ssl disabled")

	adapter.set_dev_local_sim(false)
	var stub := StubTransport.new()
	stub.next_auth_session = NakamaSession.new(fresh_auth, true, fresh_refresh)
	adapter.set_transport(stub)
	await adapter.initialize()

	var linked: bool = await adapter.link_email("drifter@ansible.example", "frontier-pass-123")
	assert_true(linked, "link_email succeeds via authenticated transport")
	assert_eq(stub.link_email_calls, 1, "link_email delegates once through transport seam")
	_cleanup_file(adapter.session_storage_path)
	_cleanup_file(adapter.device_id_storage_path)
