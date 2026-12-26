extends SceneTree

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _valid_allocation(match_id: String) -> Dictionary:
	return {
		"protocol_version": "1.0",
		"match_id": match_id,
		"mode": ModeCatalog.CLASSIC,
		"queue_type": "casual",
		"player_count": 2,
		"seats": [
			{"seat": 0, "account_id": match_id + "_p1", "ticket_hash": (match_id + "_t1").sha256_text()},
			{"seat": 1, "account_id": match_id + "_p2", "ticket_hash": (match_id + "_t2").sha256_text()}
		],
		"result_secret": "secret_" + match_id,
		"grace_ms": 30000,
		"join_deadline_ms": 60000
	}


func _new_managed_allocations(max_matches: int) -> ServerAllocations:
	var allocations := ServerAllocations.new()
	allocations.configure("managed", max_matches)
	return allocations


func _run() -> void:
	_test_mode_validation_and_capacity()
	_test_control_events()
	_test_ticket_authorization()
	_test_release_and_secret_lifecycle()
	_test_join_deadline_expiry()
	_test_server_main_delegates()

	if _failures > 0:
		printerr("test_server_allocations: %d failure(s)" % _failures)
		quit(1)
	else:
		print("ALL ALLOCATION CHECKS PASSED")
		quit(0)


func _test_mode_validation_and_capacity() -> void:
	var standalone := ServerAllocations.new()
	var ack := standalone.register_managed_allocation(_valid_allocation("standalone"))
	_expect(ack.get("status") == "rejected", "standalone rejects managed allocations")
	_expect(ack.get("reason") == "not_managed_mode", "standalone rejection reason")
	_expect(standalone.active_count() == 0, "standalone rejection uses no capacity")

	var allocations := _new_managed_allocations(1)
	ack = allocations.register_managed_allocation(_valid_allocation("match_a"))
	_expect(ack.get("status") == "accepted", "valid allocation is accepted")
	_expect(allocations.active_count() == 1, "accepted allocation reserves capacity")

	ack = allocations.register_managed_allocation(_valid_allocation("match_b"))
	_expect(ack.get("status") == "rejected", "allocation beyond capacity is rejected")
	_expect(ack.get("reason") == "no_capacity", "capacity rejection reason")
	_expect(allocations.active_count() == 1, "capacity rejection does not change active count")

	var invalid := _valid_allocation("invalid")
	invalid["queue_type"] = "unknown"
	ack = allocations.register_managed_allocation(invalid)
	_expect(ack.get("reason") == "invalid_queue_type", "validation runs before capacity rejection")

	var invalid_ticket_hash := _valid_allocation("invalid_ticket_hash")
	invalid_ticket_hash["seats"][0]["ticket_hash"] = "not-a-sha256-hash"
	ack = allocations.register_managed_allocation(invalid_ticket_hash)
	_expect(ack.get("reason") == "invalid_ticket_hash", "allocation ticket hashes must be SHA-256 hex")
	_expect(allocations.active_count() == 1, "invalid ticket hash allocation consumes no capacity")


func _test_control_events() -> void:
	var allocations := _new_managed_allocations(2)
	allocations.register_managed_allocation(_valid_allocation("event_a"))
	allocations.register_managed_allocation(_valid_allocation("event_b"))

	var events := allocations.get_pending_control_events()
	_expect(events.size() == 2, "accepted allocations emit pending events")
	if events.size() != 2:
		return

	var first_id := str(events[0].get("id", ""))
	var second_id := str(events[1].get("id", ""))
	_expect(first_id == "evt_1" and second_id == "evt_2", "event IDs are stable and unique")
	_expect(allocations.acknowledge_control_event(first_id), "first event acknowledgement succeeds")
	_expect(not allocations.acknowledge_control_event(first_id), "duplicate acknowledgement is rejected")
	_expect(not allocations.acknowledge_control_event("unknown"), "unknown event acknowledgement is rejected")
	_expect(allocations.get_pending_control_events().size() == 1, "acknowledged event is no longer pending")


func _test_ticket_authorization() -> void:
	var allocations := _new_managed_allocations(1)
	var ticket := "A".repeat(43)
	var allocation := _valid_allocation("ticket_match")
	allocation["seats"][0]["ticket_hash"] = ticket.sha256_text()
	_expect(
		allocations.register_managed_allocation(allocation, 100).get("status") == "accepted",
		"ticket test allocation is accepted"
	)

	var grant := allocations.authorize_ticket("ticket_match", ticket, 101)
	_expect(grant.get("ok") == true, "valid ticket authorizes before its deadline")
	_expect(grant.get("seat") == 0, "ticket grant identifies its allocated seat")
	_expect(grant.get("account_id") == "ticket_match_p1", "ticket grant uses allocated account identity")
	_expect(
		allocations.authorize_ticket("ticket_match", ticket, 101).get("ok") == true,
		"authorization does not consume a ticket"
	)
	_expect(
		allocations.authorize_ticket("ticket_match", "invalid", 101).get("reason") == "invalid_ticket",
		"malformed ticket is rejected"
	)
	_expect(
		allocations.authorize_ticket("ticket_match", "B".repeat(43), 101).get("reason") == "invalid_ticket",
		"well-formed ticket with no matching hash is rejected"
	)
	_expect(
		allocations.authorize_ticket("unknown_match", ticket, 101).get("reason") == "unknown_match",
		"ticket for unknown allocation is rejected"
	)
	_expect(allocations.mark_seat_joined("ticket_match", 0), "successful admission consumes its seat ticket")
	_expect(
		allocations.authorize_ticket("ticket_match", ticket, 101).get("reason") == "ticket_consumed",
		"consumed ticket cannot authorize again"
	)
	_expect(
		allocations.authorize_ticket("ticket_match", ticket, 60100).get("reason") == "ticket_expired",
		"ticket expires at the join deadline"
	)


func _test_release_and_secret_lifecycle() -> void:
	var allocations := _new_managed_allocations(1)
	allocations.register_managed_allocation(_valid_allocation("release_a"))
	var record := allocations.get_allocation("release_a")
	_expect(record.get("result_secret", "") == "secret_release_a", "active allocation exposes its result secret")

	_expect(allocations.release_match("release_a"), "active allocation releases once")
	_expect(not allocations.release_match("release_a"), "second release is a no-op")
	_expect(allocations.active_count() == 0, "release returns capacity")
	_expect(allocations.get_allocation("release_a").is_empty(), "released allocation record is discarded")
	_expect(allocations.get_release_reason("release_a") == "match_ended", "release reason is recorded")

	var ack := allocations.register_managed_allocation(_valid_allocation("release_a"))
	_expect(ack.get("reason") == "duplicate_match_id", "released match IDs cannot be reused")
	_expect(allocations.register_managed_allocation(_valid_allocation("release_b")).get("status") == "accepted",
		"released capacity can be reused by a different match")


func _test_join_deadline_expiry() -> void:
	var allocations := _new_managed_allocations(2)
	allocations.register_managed_allocation(_valid_allocation("incomplete"), 100)
	_expect(allocations.expire_incomplete(60099).is_empty(), "allocation remains active before its deadline")
	_expect(allocations.expire_incomplete(60100) == ["incomplete"], "incomplete allocation expires at its deadline")
	_expect(allocations.active_count() == 0, "expiry releases capacity")
	_expect(not allocations.release_match("incomplete"), "release after expiry cannot free capacity twice")
	_expect(allocations.expire_incomplete(999999).is_empty(), "expired allocation is reported once")
	_expect(allocations.get_release_reason("incomplete") == "expired", "expiry reason is recorded")

	allocations.register_managed_allocation(_valid_allocation("complete"), 100)
	_expect(allocations.mark_seat_joined("complete", 0), "first seat join is recorded")
	_expect(not allocations.mark_seat_joined("complete", 0), "duplicate seat join is rejected")
	_expect(allocations.mark_seat_joined("complete", 1), "second seat join is recorded")
	_expect(allocations.expire_incomplete(10000000).is_empty(), "complete allocation does not expire")
	_expect(allocations.active_count() == 1, "complete allocation retains capacity until match end")


func _test_server_main_delegates() -> void:
	var server := ServerMain.new()
	server._mode = "managed"
	server._max_matches = 1

	var ack := server.register_managed_allocation(_valid_allocation("delegated"))
	_expect(ack.get("status") == "accepted", "ServerMain delegates allocation registration")
	_expect(server._allocator.active_count() == 1, "delegate reserves allocation capacity")
	_expect(server.mark_managed_seat_joined("delegated", 0), "ServerMain delegates seat join tracking")

	server._now_ms = Time.get_ticks_msec() + 61000
	server._tick()
	_expect(server._allocator.active_count() == 0, "ServerMain tick expires incomplete allocations")
	_expect(server.release_managed_allocation("delegated") == false, "expired allocation cannot release twice")
	server.free()
