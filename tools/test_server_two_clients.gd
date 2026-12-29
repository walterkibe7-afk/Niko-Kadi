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
		"pongs": [0],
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
	net.pong_received.connect(func() -> void:
		state["pongs"][0] += 1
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


func _assert_full_clocks(clients: Array, snap: Dictionary, label: String, expected_clock_ms: int) -> bool:
	var clk: Array = snap.get("clock_remaining_ms", [])
	if clk.size() != 2:
		_fail(clients, "%s expected 2 clock entries, got %s" % [label, str(clk)])
		return false
	for i in 2:
		var remaining := int(clk[i])
		if remaining < expected_clock_ms - CLOCK_TOLERANCE_MS or remaining > expected_clock_ms:
			_fail(clients, "%s clock[%d]=%d ms outside full-clock tolerance [%d, %d]" % [
				label, i, remaining, expected_clock_ms - CLOCK_TOLERANCE_MS, expected_clock_ms
			])
			return false
	return true


func _init() -> void:
	var env_url := OS.get_environment("SERVER_URL")
	var url := env_url if not env_url.is_empty() else DEFAULT_URL
	var expected_clock_ms := ModeCatalog.create("classic", 2).rules.clock_ms
	var all_clients: Array = []

	var a := _make_client(url, "client_a", "Client A")
	var b := _make_client(url, "client_b", "Client B")
	all_clients = [a, b]

	# (a) Connect A, verify waiting_for_opponent, wait 3s, then connect B and verify full clock
	print("Connecting Client A to %s..." % url)
	a["net"].connect_online()
	if not _wait_until([a], func() -> bool:
		return not a["waiting"].is_empty() or not a["errors"].is_empty()
	, TIMEOUT_MS):
		_fail(all_clients, "Timed out waiting for Client A waiting_for_opponent")
		return
	if not a["errors"].is_empty():
		_fail(all_clients, "Client A connection error: %s" % str(a["errors"]))
		return
	print("PASS: Client A received waiting_for_opponent ('%s')" % a["waiting"][0])

	print("Waiting 3000 ms before connecting Client B...")
	_poll_for([a], 3000)
	if not a["setups"].is_empty() or not a["snaps"].is_empty():
		_fail(all_clients, "Match started prematurely while only Client A was connected")
		return

	print("Connecting Client B to %s..." % url)
	b["net"].connect_online()
	if not _wait_until(all_clients, func() -> bool:
		return (not a["setups"].is_empty() and not a["snaps"].is_empty() and not b["setups"].is_empty() and not b["snaps"].is_empty()) or not a["errors"].is_empty() or not b["errors"].is_empty()
	, TIMEOUT_MS):
		_fail(all_clients, "Timed out waiting for match_start + initial snapshot on A & B")
		return
	if not a["errors"].is_empty() or not b["errors"].is_empty():
		_fail(all_clients, "Connection errors during A/B start: A=%s B=%s" % [str(a["errors"]), str(b["errors"])])
		return

	var net_a: Node = a["net"]
	var net_b: Node = b["net"]
	if net_a.local_seat_index < 0 or net_b.local_seat_index < 0 or net_a.local_seat_index == net_b.local_seat_index:
		_fail(all_clients, "Expected distinct valid seats in match_start (A=%d, B=%d)" % [net_a.local_seat_index, net_b.local_seat_index])
		return
	print("PASS: Distinct seats in match_start (A seat=%d, B seat=%d)" % [net_a.local_seat_index, net_b.local_seat_index])

	if not _assert_full_clocks(all_clients, a["snaps"][0], "Client A initial", expected_clock_ms):
		return
	if not _assert_full_clocks(all_clients, b["snaps"][0], "Client B initial", expected_clock_ms):
		return
	print("PASS: Initial clocks are full after 3s wait (A=%s, B=%s, expected~%d ms)" % [
		str(a["snaps"][0]["clock_remaining_ms"]), str(b["snaps"][0]["clock_remaining_ms"]), expected_clock_ms
	])

	# Ping check (>= 1)
	net_a.send_online_ping()
	net_b.send_online_ping()
	if not _wait_until(all_clients, func() -> bool:
		return (a["pongs"][0] >= 1 and b["pongs"][0] >= 1) or not a["errors"].is_empty() or not b["errors"].is_empty()
	, 5000):
		_fail(all_clients, "Timed out waiting for pong_received (A=%d, B=%d)" % [a["pongs"][0], b["pongs"][0]])
		return
	print("PASS: Both clients received pong >= 1 (A=%d rtt=%dms, B=%d rtt=%dms)" % [
		a["pongs"][0], net_a.last_rtt_ms, b["pongs"][0], net_b.last_rtt_ms
	])

	# Turn checks: out-of-turn rejected, in-turn updates both
	var snap_a_0: Dictionary = a["snaps"].back()
	var snap_b_0: Dictionary = b["snaps"].back()
	var a_has_turn := int(snap_a_0.get("current_player", -1)) == 0
	var b_has_turn := int(snap_b_0.get("current_player", -1)) == 0
	if a_has_turn == b_has_turn:
		_fail(all_clients, "Expected exactly one client to have the turn")
		return

	var active := a if a_has_turn else b
	var idle := b if a_has_turn else a
	var active_label := "A" if a_has_turn else "B"
	var idle_label := "B" if a_has_turn else "A"

	var count_a_before: int = a["snaps"].size()
	var count_b_before: int = b["snaps"].size()
	var err_idle_before: int = idle["errors"].size()
	var draw_pile_before := int(snap_a_0.get("draw_pile_size", -1))
	var hand_sizes_a_before: Array = snap_a_0.get("hand_sizes", []).duplicate()

	idle["net"].send_match_action("pick_up", {})
	if not _wait_until(all_clients, func() -> bool:
		return idle["errors"].size() > err_idle_before
	, 5000):
		_fail(all_clients, "Timed out waiting for rejection error on out-of-turn action from Client %s" % idle_label)
		return
	_poll_for(all_clients, 200)
	# Only the refused player is sent the current state again.
	var count_active_before := count_a_before if a_has_turn else count_b_before
	if active["snaps"].size() != count_active_before:
		_fail(all_clients, "Out-of-turn action sent a snapshot to the other player")
		return
	var snap_a_after_reject: Dictionary = a["snaps"].back()
	if int(snap_a_after_reject.get("draw_pile_size", -1)) != draw_pile_before or snap_a_after_reject.get("hand_sizes", []) != hand_sizes_a_before:
		_fail(all_clients, "Out-of-turn action mutated game state")
		return
	print("PASS: Out-of-turn action by Client %s rejected ('%s') with no state change" % [idle_label, idle["errors"].back()])

	count_a_before = a["snaps"].size()
	count_b_before = b["snaps"].size()
	var err_a_before: int = a["errors"].size()
	var err_b_before: int = b["errors"].size()
	active["net"].send_match_action("pick_up", {})
	if not _wait_until(all_clients, func() -> bool:
		return (a["snaps"].size() > count_a_before and b["snaps"].size() > count_b_before) or a["errors"].size() > err_a_before or b["errors"].size() > err_b_before
	, 5000):
		_fail(all_clients, "Timed out waiting for snapshots on both clients after Client %s pick_up" % active_label)
		return
	if a["errors"].size() > err_a_before or b["errors"].size() > err_b_before:
		_fail(all_clients, "Unexpected error during in-turn pick_up: A=%s B=%s" % [str(a["errors"]), str(b["errors"])])
		return
	print("PASS: In-turn pick_up by Client %s updated snapshots on BOTH clients (draw_pile %d->%d)" % [
		active_label, draw_pile_before, int(a["snaps"].back()["draw_pile_size"])
	])

	# (c) Third client mid-match must wait in the queue, not join the running match
	var c := _make_client(url, "client_c", "Client C")
	all_clients.append(c)
	c["net"].connect_online()
	if not _wait_until(all_clients, func() -> bool:
		return not c["waiting"].is_empty() or not c["errors"].is_empty() or not c["setups"].is_empty()
	, 5000):
		_fail(all_clients, "Timed out waiting for the 3rd client to be queued")
		return
	if not c["setups"].is_empty():
		_fail(all_clients, "3rd client unexpectedly received match_start")
		return
	if not c["errors"].is_empty():
		_fail(all_clients, "3rd client got an error instead of a place in the queue: %s" % str(c["errors"]))
		return
	print("PASS: 3rd client mid-match waits in the queue ('%s')" % c["waiting"][0])
	_cleanup_clients([c])
	all_clients.erase(c)

	# (b) Disconnect A mid-match -> B receives opponent_left; then new pair starts fresh match
	_cleanup_clients([a])
	all_clients.erase(a)
	if not _wait_until([b], func() -> bool:
		return not b["opponent_left"].is_empty()
	, 5000):
		_fail(all_clients, "Timed out waiting for Client B opponent_left after Client A disconnected")
		return
	print("PASS: Client B received opponent_left ('%s')" % b["opponent_left"][0])

	_cleanup_clients([b])
	all_clients.erase(b)
	_poll_for([], 200)

	# New pair C2 and D2 without restarting container
	var c2 := _make_client(url, "client_c2", "Client C2")
	var d2 := _make_client(url, "client_d2", "Client D2")
	all_clients = [c2, d2]

	c2["net"].connect_online()
	if not _wait_until([c2], func() -> bool:
		return not c2["waiting"].is_empty() or not c2["errors"].is_empty()
	, TIMEOUT_MS):
		_fail(all_clients, "Timed out waiting for Client C2 waiting_for_opponent on fresh match")
		return
	if not c2["errors"].is_empty():
		_fail(all_clients, "Client C2 error on fresh match: %s" % str(c2["errors"]))
		return

	d2["net"].connect_online()
	if not _wait_until(all_clients, func() -> bool:
		return (not c2["setups"].is_empty() and not c2["snaps"].is_empty() and not d2["setups"].is_empty() and not d2["snaps"].is_empty()) or not c2["errors"].is_empty() or not d2["errors"].is_empty()
	, TIMEOUT_MS):
		_fail(all_clients, "Timed out waiting for fresh match_start + snapshot on C2 & D2")
		return
	if not c2["errors"].is_empty() or not d2["errors"].is_empty():
		_fail(all_clients, "Errors during fresh match start: C2=%s D2=%s" % [str(c2["errors"]), str(d2["errors"])])
		return
	if c2["net"].local_seat_index == d2["net"].local_seat_index or c2["net"].local_seat_index < 0 or d2["net"].local_seat_index < 0:
		_fail(all_clients, "Invalid/duplicate seats on fresh match: C2=%d D2=%d" % [c2["net"].local_seat_index, d2["net"].local_seat_index])
		return
	if not _assert_full_clocks(all_clients, c2["snaps"][0], "Fresh match C2", expected_clock_ms):
		return
	print("PASS: Fresh match started for new pair (C2 seat=%d, D2 seat=%d, clock=%s)" % [
		c2["net"].local_seat_index, d2["net"].local_seat_index, str(c2["snaps"][0]["clock_remaining_ms"])
	])

	_cleanup_clients(all_clients)
	quit(0)
