extends SceneTree

var _failures: int = 0


class FakeConnections extends ServerConnections:
	var connected_peers: Dictionary = {}
	var sent_messages: Array[Dictionary] = []

	func has_peer(peer_id: int) -> bool:
		return connected_peers.has(peer_id)

	func send(peer_id: int, msg: Dictionary) -> void:
		if connected_peers.has(peer_id):
			sent_messages.append({"peer_id": peer_id, "message": msg.duplicate(true)})


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _make_harness(tag: String) -> Dictionary:
	var path := "user://ranked_ratings_test_%s_%d_%d.json" % [tag, Time.get_ticks_usec(), randi()]
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var ratings := ServerRankedRatings.new(path)
	var connections := FakeConnections.new()
	connections.connected_peers[1] = true
	connections.connected_peers[2] = true
	var rooms := ServerRooms.new(connections, ratings)
	rooms.now_ms = 1000
	var matchmaking := ServerMatchmaking.new(connections, rooms)
	matchmaking.target_players = 2
	return {
		"path": path,
		"ratings": ratings,
		"connections": connections,
		"rooms": rooms,
		"matchmaking": matchmaking
	}


func _start_ranked(harness: Dictionary, device_ids: Dictionary, size: int = 2) -> ServerRooms.ServerRoom:
	var rooms: ServerRooms = harness["rooms"]
	var matchmaking: ServerMatchmaking = harness["matchmaking"]
	for peer_id in range(1, size + 1):
		var pid := int(peer_id)
		rooms.remember_identity(pid, {
			"user_id": "user_%d" % pid,
			"display_name": "Player %d" % pid,
			"device_id": str(device_ids.get(pid, "device_%d" % pid))
		})
		connections_for(harness)[pid] = true
		matchmaking.handle_queue_message(pid, "ranked", size)
	var room_values: Array = rooms._rooms.values()
	if room_values.is_empty():
		return null
	return room_values[0]


func connections_for(harness: Dictionary) -> Dictionary:
	return harness["connections"].connected_peers


func _messages_for(connections: FakeConnections, peer_id: int, message_type: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entry in connections.sent_messages:
		var message: Dictionary = entry["message"]
		if int(entry["peer_id"]) == peer_id and str(message.get("type", "")) == message_type:
			found.append(message)
	return found


func _remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _run() -> void:
	_test_win_result()
	_test_loss_result()
	_test_forfeit_after_grace()
	_test_bigger_table_points()
	_test_leaving_a_bigger_table()
	_test_double_applied_match_id()
	_test_legacy_ratings_cleared()

	if _failures > 0:
		printerr("test_server_ranked_results: %d failure(s)" % _failures)
		quit(1)
	else:
		print("ALL RANKED RESULT CHECKS PASSED")
		quit(0)


func _test_win_result() -> void:
	var harness := _make_harness("win")
	var connections: FakeConnections = harness["connections"]
	var rooms: ServerRooms = harness["rooms"]
	var ratings: ServerRankedRatings = harness["ratings"]
	var path := str(harness["path"])
	var room := _start_ranked(harness, {1: "device_a", 2: "device_b"})
	_expect(room != null and room.is_ranked, "ranked queue starts a ranked room")
	if room == null:
		_remove_file(path)
		return

	connections.sent_messages.clear()
	room.match.host.game.winner = 1
	rooms.tick()
	var seat0_results := _messages_for(connections, 1, "match_result")
	var seat1_results := _messages_for(connections, 2, "match_result")
	_expect(seat0_results.size() == 1 and seat1_results.size() == 1, "both clients receive one match_result for a normal win")
	if seat0_results.size() == 1 and seat1_results.size() == 1:
		var winner_msg: Dictionary = seat0_results[0]
		var loser_msg: Dictionary = seat1_results[0]
		_expect(str(winner_msg.get("match_id", "")) == room.match.match_id, "match_result includes the server match_id")
		_expect(int(winner_msg.get("winner", -1)) == 0 and int(loser_msg.get("winner", -1)) == 0, "winner is the winning seat index")
		_expect(str(winner_msg.get("reason", "")) == "win", "normal game end reason is win")
		_expect(int(winner_msg.get("rp_delta", 0)) == 28 and int(winner_msg.get("new_rp", 0)) == 28, "winner receives +28 RP from zero")
		_expect(int(loser_msg.get("rp_delta", 0)) == 0 and int(loser_msg.get("new_rp", 0)) == 0, "loser stays at 0 RP")
	_expect(ratings.get_rp("device_a") == 28, "winner RP is stored server-side")
	_expect(ratings.get_rp("device_b") == 0, "loser RP is stored server-side")
	var reloaded := ServerRankedRatings.new(path)
	_expect(reloaded.get_rp("device_a") == 28 and reloaded.get_rp("device_b") == 0, "server RP persists to the JSON file")
	rooms.tick()
	_expect(_messages_for(connections, 1, "match_result").size() == 1, "finished match is not reported twice")
	_remove_file(path)


func _test_loss_result() -> void:
	var harness := _make_harness("loss")
	var connections: FakeConnections = harness["connections"]
	var rooms: ServerRooms = harness["rooms"]
	var ratings: ServerRankedRatings = harness["ratings"]
	var path := str(harness["path"])
	var room := _start_ranked(harness, {1: "device_a", 2: "device_b"})
	if room == null:
		_expect(false, "ranked queue starts a ranked room for loss test")
		_remove_file(path)
		return

	connections.sent_messages.clear()
	room.match.host.game.winner = 2
	rooms.tick()
	var loser_results := _messages_for(connections, 1, "match_result")
	var winner_results := _messages_for(connections, 2, "match_result")
	_expect(loser_results.size() == 1 and winner_results.size() == 1, "both clients receive match_result when seat 1 wins")
	if loser_results.size() == 1 and winner_results.size() == 1:
		var loser_msg: Dictionary = loser_results[0]
		var winner_msg: Dictionary = winner_results[0]
		_expect(int(loser_msg.get("winner", -1)) == 1, "match_result reports the other seat as winner")
		_expect(int(loser_msg.get("rp_delta", 0)) == 0 and int(loser_msg.get("new_rp", 0)) == 0, "losing client is told its 0 RP delta at floor")
		_expect(int(winner_msg.get("rp_delta", 0)) == 28 and int(winner_msg.get("new_rp", 0)) == 28, "winning client is told its +28 RP delta")
	_expect(ratings.get_rp("device_a") == 0, "losing device RP stays at 0")
	_expect(ratings.get_rp("device_b") == 28, "winning device RP rises to 28")
	_remove_file(path)


func _test_forfeit_after_grace() -> void:
	var harness := _make_harness("forfeit")
	var connections: FakeConnections = harness["connections"]
	var rooms: ServerRooms = harness["rooms"]
	var ratings: ServerRankedRatings = harness["ratings"]
	var path := str(harness["path"])
	var room := _start_ranked(harness, {1: "device_a", 2: "device_b"})
	_expect(room != null, "ranked queue starts a room for forfeit test")
	if room == null:
		_remove_file(path)
		return

	connections.sent_messages.clear()
	rooms.now_ms = 5000
	connections.connected_peers.erase(1)
	rooms.handle_disconnect(1)
	_expect(room.match != null, "ranked disconnect keeps the match alive during grace")
	_expect(room.match.forfeit_peer_id == 1, "leaver is recorded as the pending forfeiter")
	_expect(room.match.host.game.is_game_over() == 0, "game is not decided during the grace period")
	_expect(_messages_for(connections, 2, "match_result").is_empty(), "opponent receives no result during grace")

	rooms.now_ms = 5000 + ServerRooms.FORFEIT_GRACE_MS - 1
	rooms.tick()
	_expect(_messages_for(connections, 2, "match_result").is_empty(), "no forfeit result before 15 seconds")
	_expect(ratings.get_rp("device_a") == 0 and ratings.get_rp("device_b") == 0, "RP remains unchanged during grace")

	rooms.now_ms = 5000 + ServerRooms.FORFEIT_GRACE_MS
	rooms.tick()
	var results := _messages_for(connections, 2, "match_result")
	_expect(results.size() == 1, "remaining player receives match_result at grace expiry")
	if results.size() == 1:
		var result: Dictionary = results[0]
		_expect(int(result.get("winner", -1)) == 1, "remaining player wins the forfeit")
		_expect(str(result.get("reason", "")) == "forfeit", "forfeit reason is reported")
		_expect(int(result.get("rp_delta", 0)) == 28 and int(result.get("new_rp", 0)) == 28, "forfeit winner receives +28 RP")
	_expect(ratings.get_rp("device_a") == 0, "disconnecting leaver stays at 0 RP")
	_expect(ratings.get_rp("device_b") == 28, "remaining player gains 28 RP")
	_expect(not rooms.is_in_room(2), "ranked forfeit room is closed after the result")
	_remove_file(path)


# One winner gains more at a bigger table; every other player loses the same 14.
func _test_bigger_table_points() -> void:
	for table in [[3, 42], [4, 56]]:
		var size := int(table[0])
		var harness := _make_harness("table%d" % size)
		var connections: FakeConnections = harness["connections"]
		var ratings: ServerRankedRatings = harness["ratings"]
		var devices := {}
		for pid in range(1, size + 1):
			devices[pid] = "device_%d" % pid
			ratings._ratings[devices[pid]] = 100
		var room := _start_ranked(harness, devices, size)
		_expect(room != null and room.is_ranked and room.player_count == size, "%d-player ranked match starts" % size)
		connections.sent_messages.clear()
		room.match.host.game.winner = size  # the last seat wins
		harness["rooms"].tick()
		harness["rooms"].tick()
		for pid in range(1, size + 1):
			var results := _messages_for(connections, pid, "match_result")
			var expected := int(table[1]) if pid == size else -14
			_expect(results.size() == 1 and int(results[0]["rp_delta"]) == expected and int(results[0]["new_rp"]) == 100 + expected
				and ratings.get_rp(devices[pid]) == 100 + expected, "%d players: seat %d gets %d" % [size, pid, expected])
		_remove_file(str(harness["path"]))


func _test_leaving_a_bigger_table() -> void:
	var harness := _make_harness("leave3")
	var connections: FakeConnections = harness["connections"]
	var rooms: ServerRooms = harness["rooms"]
	var ratings: ServerRankedRatings = harness["ratings"]
	var devices := {1: "device_1", 2: "device_2", 3: "device_3"}
	for pid in devices:
		ratings._ratings[devices[pid]] = 100
	var room := _start_ranked(harness, devices, 3)
	connections.sent_messages.clear()
	connections.connected_peers.erase(1)
	rooms.handle_disconnect(1)
	_expect(room.match != null and room.match.host.game.is_game_over() == 0 and room.match.forfeit_peer_id == -1,
		"the other two play on when one of three leaves")
	_expect(not room.match.host.game.active[0], "the player who left is out")
	_expect(_messages_for(connections, 2, "match_result").is_empty(), "no result while the match goes on")
	connections.connected_peers.erase(2)
	rooms.handle_disconnect(2)
	var results := _messages_for(connections, 3, "match_result")
	_expect(results.size() == 1 and int(results[0]["rp_delta"]) == 42 and str(results[0]["reason"]) == "forfeit",
		"the last player left wins the 3-player points")
	_expect(ratings.get_rp("device_1") == 86 and ratings.get_rp("device_2") == 86, "both leavers lose points")
	_expect(not rooms.is_in_room(3), "the winner is free to look for a new match")
	_remove_file(str(harness["path"]))


func _test_double_applied_match_id() -> void:
	var harness := _make_harness("duplicate")
	var ratings: ServerRankedRatings = harness["ratings"]
	var path := str(harness["path"])
	var first := ratings.apply_result("duplicate_match", "device_a", "device_b")
	_expect(bool(first.get("applied", false)), "first application of a match_id is applied")
	var after_first_a := ratings.get_rp("device_a")
	var after_first_b := ratings.get_rp("device_b")
	_expect(after_first_a == 28 and after_first_b == 0, "first application uses +28 with a floor of 0")

	var second := ratings.apply_result("duplicate_match", "device_a", "device_b")
	_expect(not bool(second.get("applied", true)) and bool(second.get("duplicate", false)), "second application of same match_id is a duplicate")
	_expect(ratings.get_rp("device_a") == after_first_a and ratings.get_rp("device_b") == after_first_b, "duplicate match_id does not change RP")
	var duplicate_changes: Dictionary = second.get("changes", {})
	var winner_change: Dictionary = duplicate_changes.get("device_a", {})
	_expect(int(winner_change.get("new_rp", 0)) == 28, "duplicate returns stored outcome without reapplying")

	var reloaded := ServerRankedRatings.new(path)
	_expect(reloaded.has_applied("duplicate_match"), "applied match_id guard persists in JSON")
	_expect(reloaded.get_rp("device_a") == 28 and reloaded.get_rp("device_b") == 0, "persisted result keeps stored RP")
	_remove_file(path)


func _test_legacy_ratings_cleared() -> void:
	var path := "user://ranked_ratings_legacy_%d_%d.json" % [Time.get_ticks_usec(), randi()]
	var legacy := FileAccess.open(path, FileAccess.WRITE)
	legacy.store_string(JSON.stringify({
		"ratings": {"device_a": 1180, "device_b": 1180},
		"applied_matches": {"old_match": {"changes": {}}}
	}))
	legacy.close()
	var ratings := ServerRankedRatings.new(path)
	_expect(ratings.get_rp("device_a") == 0 and ratings.get_rp("device_b") == 0, "legacy saved ranked points are cleared to zero")
	_expect(not ratings.has_applied("old_match"), "legacy saved ranked match history is cleared")
	var reloaded := ServerRankedRatings.new(path)
	_expect(reloaded.get_rp("device_a") == 0, "cleared ranked points stay zero after reload")
	reloaded.apply_result("new_match", "device_a", "device_b")
	var persisted := ServerRankedRatings.new(path)
	_expect(persisted.get_rp("device_a") == 28, "new ranked points persist after the one-time clear")
	_remove_file(path)
