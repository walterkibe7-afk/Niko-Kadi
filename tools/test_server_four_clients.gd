extends SceneTree

const NetScript := preload("res://scripts/net/Net.gd")
const DEFAULT_URL := "ws://localhost:8080"
const TIMEOUT_MS := 10000
const CLOCK_TOLERANCE_MS := 500


func _make_client(url: String, uid: String, display_name: String) -> Dictionary:
	var net := NetScript.new()
	net.server_url = url
	net.init(uid, display_name)
	var state := {
		"net": net,
		"errors": [] as Array[String],
		"waiting": [] as Array[String],
		"opponent_left": [] as Array[String],
		"setups": [] as Array[MatchSetup],
		"snaps": [] as Array[Dictionary],
	}
	net.network_error.connect(func(msg: String) -> void:
		state["errors"].append(msg)
	)
	net.waiting_for_opponent.connect(func(msg: String) -> void:
		state["waiting"].append(msg)
	)
	net.opponent_left.connect(func(msg: String) -> void:
		state["opponent_left"].append(msg)
	)
	net.match_start_received.connect(func(setup: MatchSetup) -> void:
		state["setups"].append(setup)
	)
	net.match_snapshot_received.connect(func(snap: Dictionary) -> void:
		state["snaps"].append(snap)
	)
	return state


func _cleanup_clients(clients: Array) -> void:
	for c in clients:
		if c != null and c.has("net") and is_instance_valid(c["net"]):
			var net: Node = c["net"]
			net.disconnect_all()
			net.free()


func _poll_clients(clients: Array) -> void:
	for c in clients:
		if c != null and c.has("net") and is_instance_valid(c["net"]):
			c["net"]._process(0.016)


func _wait_until(clients: Array, pred: Callable, timeout_ms: int) -> bool:
	var start_ms := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start_ms < timeout_ms:
		_poll_clients(clients)
		if pred.call():
			return true
		OS.delay_msec(16)
	return pred.call()


func _poll_for(clients: Array, duration_ms: int) -> void:
	var start_ms := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start_ms < duration_ms:
		_poll_clients(clients)
		OS.delay_msec(16)


func _fail(clients: Array, msg: String) -> void:
	printerr("FAIL: %s" % msg)
	_cleanup_clients(clients)
	quit(1)


func _count_active(snap: Dictionary) -> int:
	var act: Array = snap.get("active", [])
	var cnt := 0
	for v in act:
		if bool(v):
			cnt += 1
	return cnt


func _init() -> void:
	var env_url := OS.get_environment("SERVER_URL")
	var url := env_url if not env_url.is_empty() else DEFAULT_URL
	var expected_clock_ms := ModeCatalog.create("classic", 4).rules.clock_ms

	var clients: Array = [
		_make_client(url, "p0", "P0"),
		_make_client(url, "p1", "P1"),
		_make_client(url, "p2", "P2"),
		_make_client(url, "p3", "P3"),
	]

	# Connect first 3 clients and verify waiting_for_opponent with no match_start yet
	for i in 3:
		var c: Dictionary = clients[i]
		c["net"].connect_online()
		if not _wait_until(clients.slice(0, i + 1), func() -> bool:
			return not c["waiting"].is_empty() or not c["errors"].is_empty()
		, TIMEOUT_MS):
			_fail(clients, "Timed out waiting for P%d waiting_for_opponent" % i)
			return
		if not c["errors"].is_empty():
			_fail(clients, "P%d connection error: %s" % [i, str(c["errors"])])
			return
		if not c["setups"].is_empty():
			_fail(clients, "Match started prematurely with only %d clients" % (i + 1))
			return
	print("PASS: First 3 clients received waiting_for_opponent without premature match_start")

	# Connect 4th client -> match starts for all 4
	clients[3]["net"].connect_online()
	if not _wait_until(clients, func() -> bool:
		for c in clients:
			if not c["errors"].is_empty():
				return true
			if c["setups"].is_empty() or c["snaps"].is_empty():
				return false
		return true
	, TIMEOUT_MS):
		_fail(clients, "Timed out waiting for 4-player match_start + snapshots")
		return

	var seats := {}
	for i in 4:
		var c: Dictionary = clients[i]
		if not c["errors"].is_empty():
			_fail(clients, "P%d error: %s" % [i, str(c["errors"])])
			return
		var seat: int = c["net"].local_seat_index
		if seat < 0 or seat >= 4 or seats.has(seat):
			_fail(clients, "Duplicate or invalid seat for P%d: %d" % [i, seat])
			return
		seats[seat] = true
		var clk: Array = c["snaps"][0].get("clock_remaining_ms", [])
		if clk.size() != 4:
			_fail(clients, "Expected 4 clocks in P%d snapshot, got %s" % [i, str(clk)])
			return
		for k in 4:
			if int(clk[k]) < expected_clock_ms - CLOCK_TOLERANCE_MS:
				_fail(clients, "P%d clock[%d]=%d too low" % [i, k, int(clk[k])])
				return
	print("PASS: 4-player match_start with distinct seats (0..3) and 4 full clocks")

	# 5th client waits in the queue, not joining the running match
	var extra := _make_client(url, "p4", "P4")
	extra["net"].connect_online()
	if not _wait_until(clients + [extra], func() -> bool:
		return not extra["waiting"].is_empty() or not extra["errors"].is_empty() or not extra["setups"].is_empty()
	, 5000):
		_fail(clients + [extra], "Timed out waiting for the 5th client to be queued")
		return
	if not extra["setups"].is_empty():
		_fail(clients + [extra], "5th client unexpectedly received match_start")
		return
	if not extra["errors"].is_empty():
		_fail(clients + [extra], "5th client got an error instead of a place in the queue: %s" % str(extra["errors"]))
		return
	print("PASS: 5th client mid-match waits in the queue ('%s')" % extra["waiting"][0])
	_cleanup_clients([extra])

	# Disconnect P1 (seat 1) mid-match -> game must CONTINUE with P0, P2, P3 (3 active)
	var snap_counts := [clients[0]["snaps"].size(), 0, clients[2]["snaps"].size(), clients[3]["snaps"].size()]
	_cleanup_clients([clients[1]])
	var remaining := [clients[0], clients[2], clients[3]]
	if not _wait_until(remaining, func() -> bool:
		return clients[0]["snaps"].size() > snap_counts[0] and clients[2]["snaps"].size() > snap_counts[2] and clients[3]["snaps"].size() > snap_counts[3]
	, 5000):
		_fail(remaining, "Remaining 3 clients did not receive snapshot after P1 left")
		return
	_poll_for(remaining, 200)
	for c in remaining:
		if not c["opponent_left"].is_empty():
			_fail(remaining, "Remaining client unexpectedly received opponent_left while 3 players remain")
			return
		var latest: Dictionary = c["snaps"].back()
		if int(latest.get("winner", -1)) != 0 or _count_active(latest) != 3:
			_fail(remaining, "Expected ongoing 3-player match after P1 left, got winner=%s active=%d" % [
				str(latest.get("winner")), _count_active(latest)
			])
			return
	print("PASS: P1 left -> game continued with 3 active players (winner=0)")

	# Active player among remaining 3 takes a turn -> all 3 get snapshot
	var active_idx := -1
	for idx in remaining.size():
		if int(remaining[idx]["snaps"].back().get("current_player", -1)) == 0:
			active_idx = idx
			break
	if active_idx == -1:
		_fail(remaining, "No remaining player has current_player == 0")
		return
	var before_3 := [remaining[0]["snaps"].size(), remaining[1]["snaps"].size(), remaining[2]["snaps"].size()]
	var draw_before := int(remaining[0]["snaps"].back()["draw_pile_size"])
	remaining[active_idx]["net"].send_match_action("pick_up", {})
	if not _wait_until(remaining, func() -> bool:
		return remaining[0]["snaps"].size() > before_3[0] and remaining[1]["snaps"].size() > before_3[1] and remaining[2]["snaps"].size() > before_3[2]
	, 5000):
		_fail(remaining, "Timed out waiting for all 3 remaining clients to receive pick_up snapshot")
		return
	if int(remaining[0]["snaps"].back()["draw_pile_size"]) >= draw_before:
		_fail(remaining, "Expected draw_pile_size to decrease after pick_up in 3-player continuation")
		return
	print("PASS: Remaining 3 players continued playing (draw_pile %d->%d)" % [
		draw_before, int(remaining[0]["snaps"].back()["draw_pile_size"])
	])

	# Disconnect P2 -> game continues with 2 active players (P0, P3)
	var before_2 := [clients[0]["snaps"].size(), clients[3]["snaps"].size()]
	_cleanup_clients([clients[2]])
	var two_left := [clients[0], clients[3]]
	if not _wait_until(two_left, func() -> bool:
		return clients[0]["snaps"].size() > before_2[0] and clients[3]["snaps"].size() > before_2[1]
	, 5000):
		_fail(two_left, "Remaining 2 clients did not receive snapshot after P2 left")
		return
	if int(clients[0]["snaps"].back().get("winner", -1)) != 0 or _count_active(clients[0]["snaps"].back()) != 2:
		_fail(two_left, "Expected ongoing 2-player match after P2 left")
		return
	print("PASS: P2 left -> game continued with 2 active players (winner=0)")

	# Disconnect P3 -> only P0 remains -> P0 receives opponent_left
	_cleanup_clients([clients[3]])
	if not _wait_until([clients[0]], func() -> bool:
		return not clients[0]["opponent_left"].is_empty()
	, 5000):
		_fail([clients[0]], "Expected P0 to receive opponent_left when P3 disconnected")
		return
	print("PASS: Last opponent P3 left -> P0 received opponent_left ('%s')" % clients[0]["opponent_left"][0])

	_cleanup_clients([clients[0]])
	quit(0)
