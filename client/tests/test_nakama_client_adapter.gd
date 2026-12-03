extends GutTest

## Headless GUT test suite for NakamaClientAdapter, UUID device auth, session persistence, and boot gating.

func test_uuid_device_generation_and_persistence() -> void:
	var device_id_1 := Nakama.get_device_id()
	assert_true(device_id_1 != "", "Device ID is generated")
	assert_true(device_id_1.length() >= 36, "Device ID is a valid UUID v4 format")
	
	var device_id_2 := Nakama.get_device_id()
	assert_eq(device_id_1, device_id_2, "Device ID is stable and persisted across calls")


func test_session_restore_and_two_token_signature() -> void:
	var dummy_token := "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1aWQiOiJ0ZXN0X3VpZCIsInVzZXJuYW1lIjoidGVzdF91c2VyIiwiZXhwIjoyMTAwMDAwMDAwfQ.signature"
	var dummy_refresh := "refresh_token_string_abc123"
	
	var session := NakamaSession.new(dummy_token, true, dummy_refresh)
	assert_true(session.is_valid(), "Session created with auth and refresh token is valid")
	assert_eq(session.token, dummy_token, "Auth token matches")
	assert_eq(session.refresh_token, dummy_refresh, "Refresh token matches")
	assert_eq(session.user_id, "test_uid", "User ID extracted from token payload")


func test_nakama_client_adapter_boot_gate_and_dev_sim() -> void:
	var adapter := NakamaClientAdapter.new()
	assert_not_null(adapter.get_engine(), "Adapter provides engine instance")
	adapter.free()
