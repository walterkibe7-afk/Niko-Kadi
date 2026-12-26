extends SceneTree

const CONFIG_ENV_KEYS := ["MODE", "PORT", "MAX_MATCHES"]

var _original_environment: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _capture_environment() -> void:
	for key in CONFIG_ENV_KEYS:
		_original_environment[key] = {
			"present": OS.has_environment(key),
			"value": OS.get_environment(key)
		}


func _restore_environment() -> void:
	for key in CONFIG_ENV_KEYS:
		var saved: Dictionary = _original_environment[key]
		if bool(saved["present"]):
			OS.set_environment(key, str(saved["value"]))
		else:
			OS.unset_environment(key)


func _set_server_environment(
	mode_is_set: bool,
	mode_value: String,
	port_is_set: bool,
	port_value: String,
	max_matches_is_set: bool,
	max_matches_value: String
) -> void:
	if mode_is_set:
		OS.set_environment("MODE", mode_value)
	else:
		OS.unset_environment("MODE")
	if port_is_set:
		OS.set_environment("PORT", port_value)
	else:
		OS.unset_environment("PORT")
	if max_matches_is_set:
		OS.set_environment("MAX_MATCHES", max_matches_value)
	else:
		OS.unset_environment("MAX_MATCHES")


func _startup_config_result(
	mode_is_set: bool,
	mode_value: String,
	port_is_set: bool,
	port_value: String,
	max_matches_is_set: bool,
	max_matches_value: String
) -> Dictionary:
	_set_server_environment(
		mode_is_set, mode_value, port_is_set, port_value,
		max_matches_is_set, max_matches_value
	)
	var candidate := ServerMain.new()
	var validation_error: String = candidate._configure_from_environment()
	var result := {
		"error": validation_error,
		"mode": candidate._mode,
		"port": candidate._port,
		"max_matches": candidate._max_matches
	}
	candidate.free()
	return result


func _valid_allocation(match_id: String) -> Dictionary:
	return {
		"match_id": match_id,
		"protocol_version": "1.0",
		"mode": "classic",
		"queue_type": "casual",
		"player_count": 2,
		"seats": [
			{"seat": 0, "account_id": "acc_p1", "ticket_hash": "ticket_p1".sha256_text()},
			{"seat": 1, "account_id": "acc_p2", "ticket_hash": "ticket_p2".sha256_text()}
		],
		"result_secret": "res_secret",
		"grace_ms": 30000,
		"join_deadline_ms": 60000
	}


func _run() -> void:
	_capture_environment()

	var config := _startup_config_result(false, "", true, "8080", false, "")
	assert(config["error"].is_empty(), "Unset MODE with valid PORT must start")
	assert(config["mode"] == "standalone", "Unset MODE must default to standalone")
	print("PASS: absent MODE defaults to standalone")

	config = _startup_config_result(true, "", true, "8080", false, "")
	assert(not config["error"].is_empty(), "Explicitly empty MODE must fail validation")
	print("PASS: explicitly empty MODE rejected")

	config = _startup_config_result(true, "invalid", true, "8080", false, "")
	assert(not config["error"].is_empty(), "Invalid MODE must fail validation")
	print("PASS: invalid MODE rejected")

	config = _startup_config_result(true, "managed", false, "", true, "2")
	assert(not config["error"].is_empty(), "Managed mode without PORT must fail validation")
	print("PASS: managed mode rejects missing PORT")

	config = _startup_config_result(true, "managed", true, "invalid", true, "2")
	assert(not config["error"].is_empty(), "Managed mode with invalid PORT must fail validation")
	print("PASS: managed mode rejects invalid PORT")

	config = _startup_config_result(true, "managed", true, "8080", false, "")
	assert(not config["error"].is_empty(), "Managed mode without MAX_MATCHES must fail validation")
	print("PASS: managed mode rejects missing MAX_MATCHES")

	config = _startup_config_result(true, "managed", true, "8080", true, "invalid")
	assert(not config["error"].is_empty(), "Managed mode with invalid MAX_MATCHES must fail validation")
	print("PASS: managed mode rejects invalid MAX_MATCHES")

	config = _startup_config_result(true, "managed", true, "8080", true, "2")
	assert(config["error"].is_empty(), "Valid managed configuration must pass startup validation")
	assert(config["mode"] == "managed", "Valid configuration must select managed mode")
	assert(config["port"] == 8080, "Valid configuration must set PORT")
	assert(config["max_matches"] == 2, "Valid configuration must set MAX_MATCHES")
	print("PASS: valid managed configuration accepted")

	_set_server_environment(false, "", true, "8080", false, "")
	var server := ServerMain.new()
	var startup_error: String = server._configure_from_environment()
	assert(startup_error.is_empty(), "Standalone startup configuration must validate")

	var ack := server.register_managed_allocation(_valid_allocation("match-standalone"))
	assert(ack.get("status") == "rejected", "Standalone mode must reject managed allocations")
	assert(ack.get("reason") == "not_managed_mode", "Reason must be not_managed_mode")
	assert(server._allocator.active_count() == 0, "Rejected allocation must not consume capacity")
	print("PASS: standalone mode rejects managed allocations")

	_set_server_environment(true, "managed", true, "8080", true, "2")
	startup_error = server._configure_from_environment()
	assert(startup_error.is_empty(), "Managed startup configuration must validate")


	# ------------------------------------------------------------------
	# 3. Valid allocation is accepted and reserves capacity
	# ------------------------------------------------------------------
	ack = server.register_managed_allocation(_valid_allocation("match-valid-1"))
	assert(ack.get("status") == "accepted", "Valid allocation must be accepted")
	assert(ack.get("match_id") == "match-valid-1", "Ack must echo the match ID")
	assert(server._allocator.active_count() == 1, "Accepted allocation must reserve 1 slot")
	var events := server.get_pending_control_events()
	assert(events.size() == 1, "One pending control event expected after acceptance")
	assert(events[0].get("type") == "match_allocated", "Event type must be match_allocated")
	assert(events[0].get("match_id") == "match-valid-1", "Event must carry the match ID")
	assert(not bool(events[0].get("acked", true)), "Event must start unacknowledged")
	var event_id := str(events[0].get("id", ""))
	assert(not event_id.is_empty(), "Event must have a stable ID")
	print("PASS: valid allocation accepted, capacity reserved, event emitted")


	# ------------------------------------------------------------------
	# 4. Invalid protocol version
	# ------------------------------------------------------------------
	var bad := _valid_allocation("match-bad-proto")
	bad["protocol_version"] = ""
	ack = server.register_managed_allocation(bad)
	assert(ack.get("status") == "rejected", "Empty protocol version must be rejected")
	assert(ack.get("reason") == "invalid_protocol_version", "Reason must be invalid_protocol_version")
	assert(server._allocator.active_count() == 1, "Rejected allocation must not consume extra capacity")
	print("PASS: invalid protocol version rejected")


	# ------------------------------------------------------------------
	# 5. Invalid mode
	# ------------------------------------------------------------------
	bad = _valid_allocation("match-bad-mode")
	bad["mode"] = "not_a_mode"
	ack = server.register_managed_allocation(bad)
	assert(ack.get("status") == "rejected", "Invalid mode must be rejected")
	assert(ack.get("reason") == "invalid_mode", "Reason must be invalid_mode")
	assert(server._allocator.active_count() == 1, "Rejected allocation must not consume capacity")
	print("PASS: invalid mode rejected")


	# ------------------------------------------------------------------
	# 6. Invalid queue type
	# ------------------------------------------------------------------
	bad = _valid_allocation("match-bad-queue")
	bad["queue_type"] = "not_a_queue"
	ack = server.register_managed_allocation(bad)
	assert(ack.get("status") == "rejected", "Invalid queue type must be rejected")
	assert(ack.get("reason") == "invalid_queue_type", "Reason must be invalid_queue_type")
	assert(server._allocator.active_count() == 1, "Rejected allocation must not consume capacity")
	print("PASS: invalid queue type rejected")


	# ------------------------------------------------------------------
	# 7. Invalid player count (outside 2-4 for classic)
	# ------------------------------------------------------------------
	bad = _valid_allocation("match-bad-count")
	bad["player_count"] = 1
	ack = server.register_managed_allocation(bad)
	assert(ack.get("status") == "rejected", "Player count 1 must be rejected")
	assert(ack.get("reason") == "invalid_player_count", "Reason must be invalid_player_count")
	assert(server._allocator.active_count() == 1, "Rejected allocation must not consume capacity")

	bad = _valid_allocation("match-bad-count-2")
	bad["player_count"] = 5
	ack = server.register_managed_allocation(bad)
	assert(ack.get("status") == "rejected", "Player count 5 must be rejected")
	assert(ack.get("reason") == "invalid_player_count", "Reason must be invalid_player_count")
	assert(server._allocator.active_count() == 1, "Rejected allocation must not consume capacity")
	print("PASS: invalid player count rejected")


	# ------------------------------------------------------------------
	# 8. Duplicate match ID
	# ------------------------------------------------------------------
	ack = server.register_managed_allocation(_valid_allocation("match-valid-1"))
	assert(ack.get("status") == "rejected", "Duplicate match ID must be rejected")
	assert(ack.get("reason") == "duplicate_match_id", "Reason must be duplicate_match_id")
	assert(server._allocator.active_count() == 1, "Duplicate allocation must not consume capacity")
	print("PASS: duplicate match ID rejected")


	# ------------------------------------------------------------------
	# 9. Duplicate seat index
	# ------------------------------------------------------------------
	bad = _valid_allocation("match-dup-seat")
	bad["seats"] = [
		{"seat": 0, "account_id": "acc_p1", "ticket_hash": "ticket_p1".sha256_text()},
		{"seat": 0, "account_id": "acc_p2", "ticket_hash": "ticket_p2".sha256_text()}
	]
	ack = server.register_managed_allocation(bad)
	assert(ack.get("status") == "rejected", "Duplicate seat must be rejected")
	assert(ack.get("reason") == "duplicate_seat", "Reason must be duplicate_seat")
	assert(server._allocator.active_count() == 1, "Rejected allocation must not consume capacity")
	print("PASS: duplicate seat rejected")


	# ------------------------------------------------------------------
	# 11. Duplicate account ID
	# ------------------------------------------------------------------
	bad = _valid_allocation("match-dup-account")
	bad["seats"] = [
		{"seat": 0, "account_id": "same_acc", "ticket_hash": "ticket_p1".sha256_text()},
		{"seat": 1, "account_id": "same_acc", "ticket_hash": "ticket_p2".sha256_text()}
	]
	ack = server.register_managed_allocation(bad)
	assert(ack.get("status") == "rejected", "Duplicate account ID must be rejected")
	assert(ack.get("reason") == "duplicate_account_id", "Reason must be duplicate_account_id")
	assert(server._allocator.active_count() == 1, "Rejected allocation must not consume capacity")
	print("PASS: duplicate account ID rejected")


	# ------------------------------------------------------------------
	# 12. Duplicate ticket hash
	# ------------------------------------------------------------------
	bad = _valid_allocation("match-dup-ticket")
	bad["seats"] = [
		{"seat": 0, "account_id": "acc_p1", "ticket_hash": "a".repeat(64)},
		{"seat": 1, "account_id": "acc_p2", "ticket_hash": "a".repeat(64)}
	]
	ack = server.register_managed_allocation(bad)
	assert(ack.get("status") == "rejected", "Duplicate ticket hash must be rejected")
	assert(ack.get("reason") == "duplicate_ticket_hash", "Reason must be duplicate_ticket_hash")
	assert(server._allocator.active_count() == 1, "Rejected allocation must not consume capacity")
	print("PASS: duplicate ticket hash rejected")


	# ------------------------------------------------------------------
	# 13. Missing result secret
	# ------------------------------------------------------------------
	bad = _valid_allocation("match-no-secret")
	bad["result_secret"] = ""
	ack = server.register_managed_allocation(bad)
	assert(ack.get("status") == "rejected", "Empty result secret must be rejected")
	assert(ack.get("reason") == "invalid_result_secret", "Reason must be invalid_result_secret")
	assert(server._allocator.active_count() == 1, "Rejected allocation must not consume capacity")
	print("PASS: missing result secret rejected")


	# ------------------------------------------------------------------
	# 14. Missing grace period
	# ------------------------------------------------------------------
	bad = _valid_allocation("match-no-grace")
	bad.erase("grace_ms")
	ack = server.register_managed_allocation(bad)
	assert(ack.get("status") == "rejected", "Missing grace_ms must be rejected")
	assert(ack.get("reason") == "invalid_grace_period", "Reason must be invalid_grace_period")
	assert(server._allocator.active_count() == 1, "Rejected allocation must not consume capacity")
	print("PASS: missing grace period rejected")


	# ------------------------------------------------------------------
	# 15. Missing join deadline
	# ------------------------------------------------------------------
	bad = _valid_allocation("match-no-deadline")
	bad.erase("join_deadline_ms")
	ack = server.register_managed_allocation(bad)
	assert(ack.get("status") == "rejected", "Missing join_deadline_ms must be rejected")
	assert(ack.get("reason") == "invalid_join_deadline", "Reason must be invalid_join_deadline")
	assert(server._allocator.active_count() == 1, "Rejected allocation must not consume capacity")
	print("PASS: missing join deadline rejected")


	# ------------------------------------------------------------------
	# 16. Capacity limit: accept one more, then reject at max
	# ------------------------------------------------------------------
	ack = server.register_managed_allocation(_valid_allocation("match-valid-2"))
	assert(ack.get("status") == "accepted", "Second valid allocation must be accepted")
	assert(server._allocator.active_count() == 2, "Allocated count must be 2 (at max)")

	ack = server.register_managed_allocation(_valid_allocation("match-over-capacity"))
	assert(ack.get("status") == "rejected", "Allocation beyond max must be rejected")
	assert(ack.get("reason") == "no_capacity", "Reason must be no_capacity")
	assert(server._allocator.active_count() == 2, "Rejected allocation must not exceed max capacity")
	print("PASS: capacity limit enforced")


	# ------------------------------------------------------------------
	# 17. Event retrieval and acknowledgement
	# ------------------------------------------------------------------
	events = server.get_pending_control_events()
	assert(events.size() == 2, "Two pending control events expected")

	var first_id := str(events[0].get("id", ""))
	var second_id := str(events[1].get("id", ""))
	assert(first_id != second_id, "Event IDs must be unique")

	# Acknowledge first event
	var result := server.acknowledge_control_event(first_id)
	assert(result == true, "First acknowledgement must return true")
	events = server.get_pending_control_events()
	assert(events.size() == 1, "One pending event remains after first ack")
	assert(events[0].get("id") == second_id, "Remaining event must be the second one")

	# Duplicate acknowledgement must return false
	result = server.acknowledge_control_event(first_id)
	assert(result == false, "Duplicate acknowledgement must return false")
	events = server.get_pending_control_events()
	assert(events.size() == 1, "Still one pending event after duplicate ack")

	# Acknowledge second event
	result = server.acknowledge_control_event(second_id)
	assert(result == true, "Second acknowledgement must return true")
	events = server.get_pending_control_events()
	assert(events.size() == 0, "No pending events after all acknowledgements")

	# Unknown event ID must return false
	result = server.acknowledge_control_event("evt_999999")
	assert(result == false, "Unknown event ID must return false")
	print("PASS: event retrieval and acknowledgement work correctly")


	print("\n=== ALL MANAGED SERVER TESTS PASSED ===")
	server.free()
	_restore_environment()
	quit()