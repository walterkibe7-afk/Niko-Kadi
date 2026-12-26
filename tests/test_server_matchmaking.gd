extends SceneTree

var _failures: int = 0


class FakeConnections extends ServerConnections:
	var connected_peers: Dictionary = {}
	var sent_messages: Array[Dictionary] = []

	func has_peer(peer_id: int) -> bool:
		return connected_peers.has(peer_id)

	func send(peer_id: int, msg: Dictionary) -> void:
		sent_messages.append({"peer_id": peer_id, "message": msg.duplicate(true)})


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)


func _make_harness(peer_ids: Array[int], target_players: int = 2) -> Dictionary:
	var connections := FakeConnections.new()
	for peer_id in peer_ids:
		connections.connected_peers[peer_id] = true
	var rooms := ServerRooms.new(connections)
	rooms.now_ms = 0
	var matchmaking := ServerMatchmaking.new(connections, rooms)
	matchmaking.target_players = target_players
	return {"connections": connections, "rooms": rooms, "matchmaking": matchmaking}


func _only_room(rooms: ServerRooms) -> ServerRooms.ServerRoom:
	var room_values: Array = rooms._rooms.values()
	if room_values.size() != 1:
		return null
	return room_values[0]


func _last_message_of_type(connections: FakeConnections, message_type: String) -> Dictionary:
	for i in range(connections.sent_messages.size() - 1, -1, -1):
		var entry: Dictionary = connections.sent_messages[i]
		var message: Dictionary = entry["message"]
		if str(message.get("type", "")) == message_type:
			return message
	return {}


func _run() -> void:
	_test_ranked_and_casual_are_never_paired()
	_test_default_queue_type_is_casual()
	_test_ranked_is_two_player_classic()
	_test_ranked_setup_and_rematch_stay_ranked()

	if _failures > 0:
		printerr("test_server_matchmaking: %d failure(s)" % _failures)
		quit(1)
	else:
		print("ALL MATCHMAKING CHECKS PASSED")
		quit(0)


func _test_ranked_and_casual_are_never_paired() -> void:
	var harness := _make_harness([1, 2, 3])
	var rooms: ServerRooms = harness["rooms"]
	var matchmaking: ServerMatchmaking = harness["matchmaking"]

	matchmaking.handle_queue_message(1, "ranked")
	matchmaking.handle_queue_message(2)
	_expect(rooms._rooms.is_empty(), "ranked and casual players wait in separate queues")
	_expect(not rooms.is_in_room(1) and not rooms.is_in_room(2), "neither queued player starts a cross-queue match")

	matchmaking.handle_queue_message(3, "ranked")
	var room := _only_room(rooms)
	_expect(room != null, "two ranked players form a ranked match")
	if room == null:
		return
	_expect(room.is_ranked, "ranked queue creates a ranked room")
	_expect(room.peers == [1, 3], "ranked players are paired with each other, never with the casual player")
	_expect(not rooms.is_in_room(2), "casual player remains outside the ranked match")


func _test_default_queue_type_is_casual() -> void:
	var harness := _make_harness([1, 2])
	var connections: FakeConnections = harness["connections"]
	var rooms: ServerRooms = harness["rooms"]
	var matchmaking: ServerMatchmaking = harness["matchmaking"]

	matchmaking.handle_queue_message(1)
	matchmaking.handle_queue_message(2)
	var room := _only_room(rooms)
	_expect(room != null and not room.is_ranked, "omitted queue_type defaults to the casual queue")
	var start := _last_message_of_type(connections, "match_start")
	var setup: Dictionary = start.get("setup", {})
	_expect(not bool(setup.get("is_ranked", true)), "casual match setup is not marked ranked")


func _test_ranked_is_two_player_classic() -> void:
	var harness := _make_harness([1, 2, 3, 4], 3)
	var rooms: ServerRooms = harness["rooms"]
	var matchmaking: ServerMatchmaking = harness["matchmaking"]

	matchmaking.handle_queue_message(1, "ranked")
	matchmaking.handle_queue_message(2, "casual")
	matchmaking.handle_queue_message(3, "casual")
	_expect(rooms._rooms.is_empty(), "ranked player is not used to fill a casual match")
	matchmaking.handle_queue_message(4, "ranked")

	var room := _only_room(rooms)
	_expect(room != null, "ranked players still pair while casual needs three players")
	if room == null:
		return
	_expect(room.is_ranked, "ranked room is marked ranked regardless of casual target size")
	_expect(room.player_count == 2 and room.peers == [1, 4], "ranked matches are exactly two players")
	_expect(room.mode_id == ModeCatalog.CLASSIC, "ranked matches are Classic mode")


func _test_ranked_setup_and_rematch_stay_ranked() -> void:
	var harness := _make_harness([1, 2])
	var connections: FakeConnections = harness["connections"]
	var rooms: ServerRooms = harness["rooms"]
	var matchmaking: ServerMatchmaking = harness["matchmaking"]

	matchmaking.handle_queue_message(1, "ranked")
	matchmaking.handle_queue_message(2, "ranked")
	var room := _only_room(rooms)
	_expect(room != null, "ranked match starts")
	if room == null:
		return

	var start := _last_message_of_type(connections, "match_start")
	var start_setup: Dictionary = start.get("setup", {})
	_expect(bool(start_setup.get("is_ranked", false)), "server sets the ranked flag in the match setup")
	_expect(str(start_setup.get("origin_mode", "")) == "ranked", "server marks ranked setup origin_mode")

	room.match.host.game.winner = 1
	connections.sent_messages.clear()
	rooms.handle_rematch_request(1)
	rooms.handle_rematch_request(2)
	var rematch := _last_message_of_type(connections, "rematch_started")
	var rematch_setup: Dictionary = rematch.get("setup", {})
	_expect(bool(rematch_setup.get("is_ranked", false)), "ranked rematch keeps the ranked flag")
	_expect(str(rematch_setup.get("origin_mode", "")) == "ranked", "ranked rematch keeps ranked origin_mode")
