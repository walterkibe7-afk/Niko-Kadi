extends SceneTree

const NetScript := preload("res://scripts/net/Net.gd")

func _fail(msg: String) -> void:
	printerr("FAIL: %s" % msg)
	quit(1)

func _init() -> void:
	var url := OS.get_environment("TEST_URL")
	if url.is_empty():
		_fail("TEST_URL environment variable must be set")
		return

	var client_a := NetScript.new()
	var client_b := NetScript.new()
	client_a.server_url = url
	client_b.server_url = url
	client_a.init("user_a", "Client A")
	client_b.init("user_b", "Client B")

	var errors_a: Array[String] = []
	var errors_b: Array[String] = []
	var setups_a: Array[MatchSetup] = []
	var setups_b: Array[MatchSetup] = []
	var snaps_a: Array[Dictionary] = []
	var snaps_b: Array[Dictionary] = []
	var pongs := [0, 0]

	client_a.network_error.connect(func(m: String) -> void: errors_a.append(m))
	client_b.network_error.connect(func(m: String) -> void: errors_b.append(m))
	client_a.match_start_received.connect(func(s: MatchSetup) -> void: setups_a.append(s))
	client_b.match_start_received.connect(func(s: MatchSetup) -> void: setups_b.append(s))
	client_a.match_snapshot_received.connect(func(s: Dictionary) -> void: snaps_a.append(s))
	client_b.match_snapshot_received.connect(func(s: Dictionary) -> void: snaps_b.append(s))
	client_a.pong_received.connect(func() -> void: pongs[0] += 1)
	client_b.pong_received.connect(func() -> void: pongs[1] += 1)

	client_a.connect_online()
	client_b.connect_online()

	var start_ms := Time.get_ticks_msec()
	while (setups_a.is_empty() or setups_b.is_empty() or snaps_a.is_empty() or snaps_b.is_empty()) and errors_a.is_empty() and errors_b.is_empty() and Time.get_ticks_msec() - start_ms < 10000:
		client_a._process(0.016)
		client_b._process(0.016)
		OS.delay_msec(16)

	if not errors_a.is_empty() or not errors_b.is_empty():
		_fail("Connection error on %s: A=%s B=%s" % [url, str(errors_a), str(errors_b)])
		return
	if setups_a.is_empty() or setups_b.is_empty() or snaps_a.is_empty() or snaps_b.is_empty():
		_fail("Timed out waiting for match_start/initial snapshot on %s" % url)
		return

	if client_a.local_seat_index == client_b.local_seat_index:
		_fail("Expected different seats in match_start, both got %d" % client_a.local_seat_index)
		return
	if client_a.local_network_user_id == client_b.local_network_user_id:
		_fail("Expected different user_ids in match_start, both got %s" % client_a.local_network_user_id)
		return
	print("PASS: Distinct seats assigned (A seat=%d uid=%s, B seat=%d uid=%s)" % [
		client_a.local_seat_index, client_a.local_network_user_id,
		client_b.local_seat_index, client_b.local_network_user_id
	])

	# Ping/pong check (>= 1)
	client_a.send_online_ping()
	client_b.send_online_ping()
	start_ms = Time.get_ticks_msec()
	while (pongs[0] < 1 or pongs[1] < 1) and errors_a.is_empty() and errors_b.is_empty() and Time.get_ticks_msec() - start_ms < 5000:
		client_a._process(0.016)
		client_b._process(0.016)
		OS.delay_msec(16)
	if pongs[0] < 1 or pongs[1] < 1:
		_fail("Expected pong >= 1 on both clients, got A=%d B=%d" % [pongs[0], pongs[1]])
		return
	print("PASS: Pong received (A=%d, B=%d)" % [pongs[0], pongs[1]])

	# Determine whose turn it is (in rotated snapshot, current_player == 0 means local client's turn)
	var a_turn := int(snaps_a.back()["current_player"]) == 0
	var b_turn := int(snaps_b.back()["current_player"]) == 0
	if a_turn == b_turn:
		_fail("Expected exactly one client to have the turn, got a_turn=%s b_turn=%s" % [a_turn, b_turn])
		return

	var active_client := client_a if a_turn else client_b
	var prev_a := snaps_a.size()
	var prev_b := snaps_b.size()
	active_client.send_match_action("pick_up", {})

	start_ms = Time.get_ticks_msec()
	while (snaps_a.size() <= prev_a or snaps_b.size() <= prev_b) and errors_a.is_empty() and errors_b.is_empty() and Time.get_ticks_msec() - start_ms < 5000:
		client_a._process(0.016)
		client_b._process(0.016)
		OS.delay_msec(16)

	if snaps_a.size() <= prev_a or snaps_b.size() <= prev_b:
		_fail("Expected snapshot on BOTH clients after in-turn pick_up (A=%d->%d, B=%d->%d, errA=%s, errB=%s)" % [
			prev_a, snaps_a.size(), prev_b, snaps_b.size(), str(errors_a), str(errors_b)
		])
		return
	print("PASS: In-turn pick_up produced snapshots on BOTH clients (A=%d->%d, B=%d->%d)" % [
		prev_a, snaps_a.size(), prev_b, snaps_b.size()
	])

	# Out-of-turn action by the client without the turn
	var a_turn_now := int(snaps_a.back()["current_player"]) == 0
	var idle_client := client_b if a_turn_now else client_a
	var idle_errors := errors_b if a_turn_now else errors_a
	prev_a = snaps_a.size()
	prev_b = snaps_b.size()
	var prev_err_count := idle_errors.size()

	idle_client.send_match_action("pick_up", {})
	start_ms = Time.get_ticks_msec()
	while idle_errors.size() <= prev_err_count and Time.get_ticks_msec() - start_ms < 2000:
		client_a._process(0.016)
		client_b._process(0.016)
		OS.delay_msec(16)

	if idle_errors.size() <= prev_err_count:
		_fail("Expected visible network_error when out-of-turn client sent pick_up")
		return
	if snaps_a.size() != prev_a or snaps_b.size() != prev_b:
		_fail("Expected no state change on out-of-turn action, but snapshots changed (A=%d->%d, B=%d->%d)" % [
			prev_a, snaps_a.size(), prev_b, snaps_b.size()
		])
		return
	print("PASS: Out-of-turn action rejected with error '%s' and no state change" % idle_errors.back())

	client_a.disconnect_all()
	client_b.disconnect_all()
	client_a.free()
	client_b.free()
	quit(0)
