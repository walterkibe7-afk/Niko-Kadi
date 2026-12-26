extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var connections := ServerConnections.new()
	var rooms := ServerRooms.new(connections)
	rooms.now_ms = Time.get_ticks_msec()

	var previous_host := LanMatchHost.new(
		ModeCatalog.create(ModeCatalog.CLASSIC, 2),
		2,
		{1: 0, 2: 1},
		rooms.now_ms
	)
	previous_host.game.winner = 1

	var previous_match := ServerRooms.MatchState.new()
	previous_match.host = previous_host
	previous_match.game_mode = ModeCatalog.create(ModeCatalog.CLASSIC, 2)
	previous_match.peers = [1, 2]

	var room := ServerRooms.ServerRoom.new()
	room.code = "TEST"
	room.mode_id = ModeCatalog.CLASSIC
	room.player_count = 2
	room.peers = [1, 2]
	room.is_friend_room = true
	room.match = previous_match

	rooms._rooms = {"TEST": room}
	rooms._peer_room = {1: "TEST", 2: "TEST"}
	rooms._identities = {
		1: {"user_id": "rematch_p1", "display_name": "P1", "ready": true},
		2: {"user_id": "rematch_p2", "display_name": "P2", "ready": true},
	}

	rooms.handle_rematch_request(1)
	assert(room.match == previous_match, "A single rematch request must wait for the other player")
	assert(room.match.rematch_requests.has(1), "The first player's rematch vote is recorded")

	rooms.handle_rematch_request(2)
	assert(room.match != previous_match, "Two rematch requests start a new authoritative match")
	assert(room.match.host.game.is_game_over() == 0, "The rematch starts with a fresh game state")
	assert(room.match.rematch_requests.is_empty(), "Rematch votes clear after restart")

	print("PASS: server waits for unanimous rematch requests")
	quit()
