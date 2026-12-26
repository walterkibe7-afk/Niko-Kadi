extends SceneTree

const NetScript := preload("res://scripts/net/Net.gd")
const DEFAULT_URL := "ws://localhost:8080"
const TIMEOUT_MS := 10000


func _make_client(url: String, uid: String, display_name: String) -> Dictionary:
	var net := NetScript.new()
	net.server_url = url
	net.init(uid, display_name)
	var state := {
		"net": net,
		"errors": [] as Array[String],
		"rooms": [] as Array[Dictionary],
		"setups": [] as Array[MatchSetup],
		"snaps": [] as Array[Dictionary],
		"opponent_left": [] as Array[String],
	}
	net.network_error.connect(func(msg: String) -> void:
		state["errors"].append(msg)
	)
	net.room_synced.connect(func(room_dict: Dictionary) -> void:
		state["rooms"].append(room_dict)
	)
	net.match_start_received.connect(func(setup: MatchSetup) -> void:
		state["setups"].append(setup)
	)
	net.match_snapshot_received.connect(func(snap: Dictionary) -> void:
		state["snaps"].append(snap)
	)
	net.opponent_left.connect(func(msg: String) -> void:
		state["opponent_left"].append(msg)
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


func _last_room(state: Dictionary) -> Dictionary:
	var rooms: Array = state["rooms"]
	return rooms.back() if not rooms.is_empty() else {}


func _room_code(state: Dictionary) -> String:
	return str(_last_room(state).get("room_code", ""))


func _seat_index(state: Dictionary, user_id: String) -> int:
	var seats: Array = _last_room(state).get("seats", [])
	for i in seats.size():
		if str(seats[i].get("user_id", "")) == user_id:
			return i
	return -1


func _fail(clients: Array, message: String) -> void:
	push_error("FAIL: " + message)
	_cleanup_clients(clients)
	quit(1)


func _initialize() -> void:
	var all: Array = []
	var host := _make_client(DEFAULT_URL, "friend_host", "Host")
	var guest := _make_client(DEFAULT_URL, "friend_guest", "Guest")
	all.append(host)
	all.append(guest)

	print("Creating online friend room...")
	host["net"].host_online_room("classic", 2)
	if not _wait_until(all, func() -> bool:
		return not _room_code(host).is_empty()
	, TIMEOUT_MS):
		_fail(all, "Timed out waiting for host room code")
		return

	var code := _room_code(host)
	if code.length() != 6:
		_fail(all, "Expected a 6-character room code, got '%s'" % code)
		return
	print("PASS: Host created room %s" % code)

	if _seat_index(host, "friend_host") != 0:
		_fail(all, "Host was not seated at index 0")
		return
	print("PASS: Host is seated at index 0")

	print("Attempting a bad code join...")
	var bad := _make_client(DEFAULT_URL, "friend_bad", "Bad")
	all.append(bad)
	bad["net"].join_online_room("ZZZZZZ")
	if not _wait_until(all, func() -> bool:
		return (bad["errors"] as Array).size() > 0
	, TIMEOUT_MS):
		_fail(all, "Timed out waiting for bad room code rejection")
		return
	print("PASS: Bad room code rejected ('%s')" % str((bad["errors"] as Array).back()))
	bad["net"].disconnect_all()

	print("Guest joining room %s..." % code)
	guest["net"].join_online_room(code)
	if not _wait_until(all, func() -> bool:
		var guest_room := _last_room(guest)
		var host_room := _last_room(host)
		return guest_room.get("seats", []).size() == 2 \
			and _seat_index(guest, "friend_guest") == 1 \
			and host_room.get("seats", []).size() == 2 \
			and _seat_index(host, "friend_guest") == 1
	, TIMEOUT_MS):
		_fail(all, "Timed out waiting for guest to join room")
		return
	print("PASS: Guest joined room at index 1; both clients show 2 seats")

	print("Attempting to join a full room...")
	var full := _make_client(DEFAULT_URL, "friend_full", "Full")
	all.append(full)
	full["net"].join_online_room(code)
	if not _wait_until(all, func() -> bool:
		return (full["errors"] as Array).size() > 0
	, TIMEOUT_MS):
		_fail(all, "Timed out waiting for full-room rejection")
		return
	print("PASS: Full room rejected ('%s')" % str((full["errors"] as Array).back()))
	full["net"].disconnect_all()

	print("Host starting friend match...")
	host["net"].request_online_start()
	if not _wait_until(all, func() -> bool:
		return (host["setups"] as Array).size() > 0 \
			and (guest["setups"] as Array).size() > 0 \
			and (host["snaps"] as Array).size() > 0 \
			and (guest["snaps"] as Array).size() > 0
	, TIMEOUT_MS):
		_fail(all, "Timed out waiting for friend match start/snapshots")
		return

	var host_setup: MatchSetup = (host["setups"] as Array).back()
	var guest_setup: MatchSetup = (guest["setups"] as Array).back()
	if host_setup.room_code != code or guest_setup.room_code != code:
		_fail(all, "Match setup room_code mismatch: host='%s' guest='%s' expected='%s'" % [host_setup.room_code, guest_setup.room_code, code])
		return
	if host_setup.origin_mode != "friends" or guest_setup.origin_mode != "friends":
		_fail(all, "Friend match origin_mode must be 'friends', got host='%s' guest='%s'" % [host_setup.origin_mode, guest_setup.origin_mode])
		return
	if host_setup.network_mode != "online_server" or guest_setup.network_mode != "online_server":
		_fail(all, "Friend match network_mode must be 'online_server', got host='%s' guest='%s'" % [host_setup.network_mode, guest_setup.network_mode])
		return
	if host["net"].local_seat_index != 0 or guest["net"].local_seat_index != 1:
		_fail(all, "Seat assignment mismatch: host=%d guest=%d" % [host["net"].local_seat_index, guest["net"].local_seat_index])
		return
	print("PASS: Both clients received a server-authoritative friend match (room=%s, seats=0/1)" % code)

	var host_snap: Dictionary = (host["snaps"] as Array).back()
	var guest_snap: Dictionary = (guest["snaps"] as Array).back()
	if host_snap.is_empty() or guest_snap.is_empty():
		_fail(all, "Initial snapshots were empty")
		return
	if (host_snap.get("hand_sizes", []) as Array).size() != 2:
		_fail(all, "Expected 2 hand sizes in snapshot, got %s" % str(host_snap.get("hand_sizes", [])))
		return
	print("PASS: Both clients received initial authoritative snapshots (hand_sizes=%s)" % str(host_snap.get("hand_sizes", [])))

	var current_player := int(host_snap.get("current_player", -1))
	var acting := host if host["net"].local_seat_index == current_player else guest
	var acting_label := "Host" if acting == host else "Guest"
	var count_host_before: int = (host["snaps"] as Array).size()
	var count_guest_before: int = (guest["snaps"] as Array).size()
	var draw_before := int(host_snap.get("draw_pile_size", -1))
	acting["net"].send_match_action("pick_up", {})
	if not _wait_until(all, func() -> bool:
		return (host["snaps"] as Array).size() > count_host_before \
			and (guest["snaps"] as Array).size() > count_guest_before
	, TIMEOUT_MS):
		_fail(all, "Timed out waiting for friend-room action broadcast")
		return
	var host_after: Dictionary = (host["snaps"] as Array).back()
	if int(host_after.get("draw_pile_size", -1)) != draw_before - 1:
		_fail(all, "In-turn pick_up did not advance draw pile (before=%d after=%d)" % [draw_before, int(host_after.get("draw_pile_size", -1))])
		return
	print("PASS: In-turn action by %s broadcast to both clients (draw_pile %d->%d)" % [acting_label, draw_before, int(host_after.get("draw_pile_size", -1))])

	print("Disconnecting guest to verify host is notified...")
	var left_before: int = (host["opponent_left"] as Array).size()
	guest["net"].disconnect_all()
	if not _wait_until(all, func() -> bool:
		return (host["opponent_left"] as Array).size() > left_before
	, TIMEOUT_MS):
		_fail(all, "Timed out waiting for host opponent_left after guest disconnect")
		return
	print("PASS: Host was notified that the guest disconnected ('%s')" % str((host["opponent_left"] as Array).back()))

	print("ALL FRIEND ROOM CHECKS PASSED")
	_cleanup_clients(all)
	quit(0)
