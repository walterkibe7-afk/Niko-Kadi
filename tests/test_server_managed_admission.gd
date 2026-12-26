extends SceneTree

const MANAGED_PORT := 18766
const MANAGED_URL := "ws://127.0.0.1:%d" % MANAGED_PORT

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _grant(match_id: String, seat: int, account_id: String) -> Dictionary:
	return {
		"match_id": match_id,
		"seat": seat,
		"account_id": account_id,
		"mode": ModeCatalog.CLASSIC,
		"queue_type": "casual",
		"player_count": 2
	}


func _run() -> void:
	await _test_managed_server_protocol()

	var connections := ServerConnections.new()
	var rooms := ServerRooms.new(connections)
	rooms.now_ms = Time.get_ticks_msec()
	var closed_matches: Array[String] = []
	var requeued_peers: Array[int] = []
	rooms.managed_room_closed.connect(func(match_id: String) -> void:
		closed_matches.append(match_id)
	)
	rooms.queue_peer_released.connect(func(peer_id: int) -> void:
		requeued_peers.append(peer_id)
	)

	_expect(
		rooms.admit_managed_peer(1, _grant("managed_match", 1, "account_b")),
		"first authorized peer attaches to its allocated seat"
	)
	_expect(
		not rooms.try_start_managed_match("managed_match"),
		"managed match waits until all allocated seats are admitted"
	)
	_expect(
		not rooms.admit_managed_peer(2, _grant("managed_match", 1, "duplicate_seat")),
		"duplicate allocated seat is rejected"
	)
	_expect(
		rooms.admit_managed_peer(2, _grant("managed_match", 0, "account_a")),
		"second peer attaches to the remaining allocated seat"
	)
	_expect(
		rooms.try_start_managed_match("managed_match"),
		"managed match starts when all seats are admitted"
	)
	_expect(rooms.is_in_room(1) and rooms.is_in_room(2), "both admitted peers belong to the managed room")

	rooms.leave(1)
	_expect(closed_matches == ["managed_match"], "managed room closure signals allocation release")
	_expect(requeued_peers.is_empty(), "managed peers are never returned to public matchmaking")
	_expect(not rooms.is_in_room(2), "remaining peer is detached when managed room closes")

	if _failures > 0:
		printerr("test_server_managed_admission: %d failure(s)" % _failures)
		quit(1)
	else:
		print("ALL MANAGED ROOM ADMISSION CHECKS PASSED")
		quit(0)


func _test_managed_server_protocol() -> void:
	var saved_environment := {}
	for key in ["MODE", "PORT", "MAX_MATCHES"]:
		saved_environment[key] = {
			"present": OS.has_environment(key),
			"value": OS.get_environment(key)
		}
	OS.set_environment("MODE", "managed")
	OS.set_environment("PORT", str(MANAGED_PORT))
	OS.set_environment("MAX_MATCHES", "1")

	var server := ServerMain.new()
	root.add_child(server)
	await process_frame
	var ticket_a := "A".repeat(ServerAllocations.TICKET_LENGTH)
	var ticket_b := "B".repeat(ServerAllocations.TICKET_LENGTH)
	var allocation := {
		"protocol_version": ServerAllocations.PROTOCOL_VERSION,
		"match_id": "managed_protocol_test",
		"mode": ModeCatalog.CLASSIC,
		"queue_type": "casual",
		"player_count": 2,
		"seats": [
			{"seat": 0, "account_id": "trusted_a", "ticket_hash": ticket_a.sha256_text()},
			{"seat": 1, "account_id": "trusted_b", "ticket_hash": ticket_b.sha256_text()}
		],
		"result_secret": "test_secret",
		"grace_ms": 1000,
		"join_deadline_ms": 30000
	}
	_expect(
		server.register_managed_allocation(allocation).get("status") == "accepted",
		"managed server accepts a valid allocation"
	)

	var unauthenticated_clients: Array[Dictionary] = []
	for i in ServerConnections.MAX_UNAUTHENTICATED_CONNECTIONS:
		unauthenticated_clients.append(await _connect_client())
	var over_limit_client := _start_client()
	_expect(
		await _wait_for_close(over_limit_client, 1500),
		"managed server rejects connections beyond the unauthenticated limit"
	)
	for client in unauthenticated_clients:
		_close_client(client)
	_close_client(over_limit_client)
	await create_timer(100.0 / 1000.0).timeout

	var queue_client := await _connect_client()
	_send_message(queue_client, {"type": "queue"})
	var queue_error := await _wait_for_type(queue_client, "error", 1500)
	_expect(
		queue_error.get("message", "") == "Admission required",
		"unadmitted peer receives a generic admission-required error: %s" % str(queue_error)
	)
	_expect(
		await _wait_for_close(queue_client, 1500),
		"managed peer cannot enter public matchmaking before admission"
	)

	var oversized_client := await _connect_client()
	_send_message(oversized_client, {"type": "hello", "padding": "x".repeat(16 * 1024)})
	_expect(
		await _wait_for_close(oversized_client, 1500),
		"oversized managed message is disconnected"
	)

	var malformed_client := await _connect_client()
	_send_raw_message(malformed_client, "{")
	_expect(
		await _wait_for_close(malformed_client, 1500),
		"unadmitted peer sending malformed JSON is disconnected"
	)

	var idle_client := await _connect_client()
	_expect(
		await _wait_for_close(idle_client, ServerConnections.HELLO_TIMEOUT_MS + 1500),
		"managed peer that omits hello is disconnected at the admission timeout"
	)

	var first_client := await _connect_client()
	_send_message(first_client, {
		"type": "hello",
		"protocol_version": ServerAllocations.PROTOCOL_VERSION,
		"match_id": "managed_protocol_test",
		"match_ticket": ticket_b,
		"user_id": "forged_account",
		"display_name": "Forged Name"
	})
	var waiting := await _wait_for_type(first_client, "waiting_for_opponent", 1500)
	_expect(not waiting.is_empty(), "valid hello admits the allocated seat")
	_send_raw_message(first_client, "{")
	_expect(
		await _remains_open_for(first_client, 100),
		"malformed JSON from an admitted peer is ignored"
	)

	var duplicate_client := await _connect_client()
	_send_message(duplicate_client, {
		"type": "hello",
		"protocol_version": ServerAllocations.PROTOCOL_VERSION,
		"match_id": "managed_protocol_test",
		"match_ticket": ticket_b
	})
	var duplicate_error := await _wait_for_type(duplicate_client, "error", 1500)
	_expect(
		duplicate_error.get("message", "") == "Admission rejected",
		"ticket failure exposes only a generic admission error: %s" % str(duplicate_error)
	)
	_expect(
		await _wait_for_close(duplicate_client, 1500),
		"ticket cannot be consumed by a second peer"
	)

	var second_client := await _connect_client()
	_send_message(second_client, {
		"type": "hello",
		"protocol_version": ServerAllocations.PROTOCOL_VERSION,
		"match_id": "managed_protocol_test",
		"match_ticket": ticket_a,
		"user_id": "another_forged_account"
	})
	var first_start := await _wait_for_type(first_client, "match_start", 1500)
	var second_start := await _wait_for_type(second_client, "match_start", 1500)
	_expect(not first_start.is_empty() and not second_start.is_empty(), "match starts after all seats are admitted")
	if not first_start.is_empty() and not second_start.is_empty():
		_expect(first_start.get("seat") == 1, "first peer receives its allocated seat index")
		var setup: Dictionary = first_start.get("setup", {})
		var user_ids: Array = setup.get("user_ids", [])
		_expect(
			user_ids == ["trusted_a", "trusted_b"],
			"match identity comes from allocation rather than client fields"
		)

	_send_message(first_client, {"type": "ping"})
	_expect(
		not (await _wait_for_type(first_client, "pong", 1000)).is_empty(),
		"admitted peer may use the ping message"
	)
	var burst_sent := true
	var first_peer: WebSocketPeer = first_client["peer"]
	for i in 100:
		if first_peer.send_text(JSON.stringify({"type": "ping"})) != OK:
			burst_sent = false
			break
	_expect(burst_sent, "rate-limit test sends a burst of admitted messages")
	_expect(
		await _wait_for_close(first_client, 1500),
		"managed peer is disconnected when its message rate exceeds the limit"
	)
	_expect(
		await _wait_for_capacity_release(server, "replacement_after_match"),
		"managed match disconnect releases its allocation capacity"
	)
	_expect(
		server.release_managed_allocation("replacement_after_match"),
		"test allocation can release capacity after the match-end check"
	)

	var expiry_ticket := "C".repeat(ServerAllocations.TICKET_LENGTH)
	var expiry_allocation := {
		"protocol_version": ServerAllocations.PROTOCOL_VERSION,
		"match_id": "managed_expiry_test",
		"mode": ModeCatalog.CLASSIC,
		"queue_type": "casual",
		"player_count": 2,
		"seats": [
			{"seat": 0, "account_id": "expiry_a", "ticket_hash": expiry_ticket.sha256_text()},
			{"seat": 1, "account_id": "expiry_b", "ticket_hash": "D".repeat(ServerAllocations.TICKET_LENGTH).sha256_text()}
		],
		"result_secret": "expiry_secret",
		"grace_ms": 1000,
		"join_deadline_ms": 1500
	}
	_expect(
		server.register_managed_allocation(expiry_allocation).get("status") == "accepted",
		"incomplete allocation is accepted for expiry test"
	)
	var expiry_client := await _connect_client()
	_send_message(expiry_client, {
		"type": "hello",
		"protocol_version": ServerAllocations.PROTOCOL_VERSION,
		"match_id": "managed_expiry_test",
		"match_ticket": expiry_ticket
	})
	_expect(
		not (await _wait_for_type(expiry_client, "waiting_for_opponent", 1000)).is_empty(),
		"partially admitted room waits for its remaining seat"
	)
	_expect(
		await _wait_for_close(expiry_client, 2500),
		"join deadline closes and disconnects an incomplete managed room"
	)
	_expect(
		await _wait_for_capacity_release(server, "replacement_after_expiry"),
		"allocation expiry returns managed capacity"
	)
	server.release_managed_allocation("replacement_after_expiry")

	for client in unauthenticated_clients:
		_close_client(client)
	for client in [over_limit_client, queue_client, oversized_client, malformed_client, idle_client, first_client, duplicate_client, second_client, expiry_client]:
		_close_client(client)
	server.free()
	await process_frame
	for key in saved_environment:
		var saved: Dictionary = saved_environment[key]
		if bool(saved["present"]):
			OS.set_environment(key, str(saved["value"]))
		else:
			OS.unset_environment(key)


func _connect_client() -> Dictionary:
	var client := _start_client()
	var peer: WebSocketPeer = client["peer"]
	var deadline := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < deadline:
		peer.poll()
		if peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			return client
		if peer.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await create_timer(0.01).timeout
	_expect(false, "managed test client connects to server")
	return client


func _start_client() -> Dictionary:
	var peer := WebSocketPeer.new()
	var err := peer.connect_to_url(MANAGED_URL)
	_expect(err == OK, "managed test client starts WebSocket connection")
	return {"peer": peer, "messages": [] as Array[Dictionary]}


func _send_message(client: Dictionary, data: Dictionary) -> void:
	var peer: WebSocketPeer = client["peer"]
	var err := peer.send_text(JSON.stringify(data))
	_expect(err == OK, "managed test message is sent")


func _send_raw_message(client: Dictionary, data: String) -> void:
	var peer: WebSocketPeer = client["peer"]
	var err := peer.send_text(data)
	_expect(err == OK, "managed test raw message is sent")


func _poll_client(client: Dictionary) -> void:
	var peer: WebSocketPeer = client["peer"]
	peer.poll()
	while peer.get_available_packet_count() > 0:
		var data = JSON.parse_string(peer.get_packet().get_string_from_utf8())
		if data is Dictionary:
			(client["messages"] as Array).append(data)


func _wait_for_type(client: Dictionary, message_type: String, timeout_ms: int) -> Dictionary:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		_poll_client(client)
		for message in client["messages"]:
			if str(message.get("type", "")) == message_type:
				return message
		if (client["peer"] as WebSocketPeer).get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await create_timer(0.01).timeout
	return {}


func _wait_for_close(client: Dictionary, timeout_ms: int) -> bool:
	var peer: WebSocketPeer = client["peer"]
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		_poll_client(client)
		if peer.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			return true
		await create_timer(0.01).timeout
	return peer.get_ready_state() == WebSocketPeer.STATE_CLOSED


func _remains_open_for(client: Dictionary, duration_ms: int) -> bool:
	var peer: WebSocketPeer = client["peer"]
	var deadline := Time.get_ticks_msec() + duration_ms
	while Time.get_ticks_msec() < deadline:
		_poll_client(client)
		if peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
			return false
		await create_timer(0.01).timeout
	return peer.get_ready_state() == WebSocketPeer.STATE_OPEN


func _wait_for_capacity_release(server: ServerMain, replacement_match_id: String) -> bool:
	var deadline := Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < deadline:
		var replacement := server.register_managed_allocation({
			"protocol_version": ServerAllocations.PROTOCOL_VERSION,
			"match_id": replacement_match_id,
			"mode": ModeCatalog.CLASSIC,
			"queue_type": "casual",
			"player_count": 2,
			"seats": [
				{"seat": 0, "account_id": "replacement_a", "ticket_hash": "replacement_ticket_a".sha256_text()},
				{"seat": 1, "account_id": "replacement_b", "ticket_hash": "replacement_ticket_b".sha256_text()}
			],
			"result_secret": "replacement_secret",
			"grace_ms": 1000,
			"join_deadline_ms": 30000
		})
		if replacement.get("status") == "accepted":
			return true
		await create_timer(0.01).timeout
	return false


func _close_client(client: Dictionary) -> void:
	var peer: WebSocketPeer = client["peer"]
	if peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		peer.close()
		peer.poll()
