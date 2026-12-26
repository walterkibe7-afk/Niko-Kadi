class_name ServerRooms
extends RefCounted

# Emitted (once per peer, in order) when a queue match ends with remaining
# peers who should go back to the public queue.
signal queue_peer_released(peer_id: int)
signal managed_room_closed(match_id: String)

const ROOM_CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const FORFEIT_GRACE_MS := 15000

class MatchState:
	var host: LanMatchHost = null
	var game_mode: GameMode = null
	var peers: Array[int] = []
	var rematch_requests: Dictionary = {}
	var match_id: String = ""
	var device_ids: Dictionary = {}  # peer_id -> device_id
	var ranked_result_sent: bool = false
	var forfeit_peer_id: int = -1
	var forfeit_deadline_ms: int = -1


class ServerRoom:
	var code: String = ""
	var mode_id: String = "classic"
	var player_count: int = 2
	var peers: Array[int] = []
	var is_friend_room: bool = true
	var is_ranked: bool = false
	var match: MatchState = null
	var managed_match_id: String = ""
	var managed_seats: Dictionary = {}  # peer_id -> allocated seat
	var match_sequence: int = 0


# Set by ServerMain each frame (same value the original _now_ms held).
var now_ms: int = 0

var _conn: ServerConnections = null
var _rooms: Dictionary = {}  # room code -> ServerRoom
var _peer_room: Dictionary = {}  # peer_id -> room code
var _identities: Dictionary = {}  # peer_id -> { user_id, display_name, device_id, ready }
var _room_counter: int = 0
var ranked_ratings: ServerRankedRatings = null
var _match_counter: int = 0


func _init(connections: ServerConnections, p_ranked_ratings: ServerRankedRatings = null) -> void:
	_conn = connections
	ranked_ratings = p_ranked_ratings if p_ranked_ratings != null else ServerRankedRatings.new()


# --- public surface used by ServerMain / ServerMatchmaking ---

func is_in_room(peer_id: int) -> bool:
	return _peer_room.has(peer_id)


func remember_identity(peer_id: int, data: Dictionary) -> void:
	var ident: Dictionary = _identities.get(peer_id, {})
	if data.has("user_id"):
		ident["user_id"] = str(data["user_id"])
	if data.has("display_name"):
		ident["display_name"] = str(data["display_name"])
	if data.has("device_id"):
		ident["device_id"] = str(data["device_id"])
	if not ident.has("ready"):
		ident["ready"] = true
	_identities[peer_id] = ident


func handle_disconnect(peer_id: int) -> void:
	leave(peer_id)
	_identities.erase(peer_id)


func tick() -> void:
	for room in _rooms.values():
		var server_room: ServerRoom = room
		if server_room.match == null:
			continue
		if _tick_ranked_forfeit(server_room):
			continue
		var changed: bool = server_room.match.host.tick(now_ms)
		if changed:
			_broadcast_snapshots(server_room)
		_maybe_finish_ranked_match(server_room)


func has_active_queue_match() -> bool:
	for room in _rooms.values():
		var server_room: ServerRoom = room
		if not server_room.is_friend_room and server_room.managed_match_id.is_empty() and server_room.match != null:
			return true
	return false


# Creates and registers a public-queue room for the given peers (not started).
func open_queue_room(pids: Array[int], player_count: int, is_ranked: bool = false) -> ServerRoom:
	_room_counter += 1
	var room := ServerRoom.new()
	room.code = "Q%d" % _room_counter
	room.mode_id = ModeCatalog.CLASSIC
	room.player_count = player_count
	room.peers = pids
	room.is_friend_room = false
	room.is_ranked = is_ranked
	_rooms[room.code] = room
	for pid in pids:
		_peer_room[pid] = room.code
	return room


# Attaches an authorized peer using the identity and seat from its server grant.
func admit_managed_peer(peer_id: int, grant: Dictionary) -> bool:
	if _peer_room.has(peer_id):
		return false

	var match_id := str(grant.get("match_id", ""))
	var seat := int(grant.get("seat", -1))
	var player_count := int(grant.get("player_count", 0))
	if match_id.is_empty() or player_count < 2 or player_count > 4:
		return false

	var key := _managed_key(match_id)
	var room: ServerRoom = _rooms.get(key)
	var created := false
	if room == null:
		if seat < 0 or seat >= player_count:
			return false
		room = ServerRoom.new()
		room.code = key
		room.mode_id = str(grant.get("mode", ""))
		room.player_count = player_count
		room.is_friend_room = false
		room.is_ranked = str(grant.get("queue_type", "")) == "ranked"
		room.managed_match_id = match_id
		created = true
	elif room.match != null \
			or room.player_count != player_count \
			or room.mode_id != str(grant.get("mode", "")) \
			or room.managed_seats.values().has(seat):
		return false
	if seat < 0 or seat >= room.player_count or room.peers.size() >= room.player_count:
		return false

	if created:
		_rooms[key] = room
	room.peers.append(peer_id)
	room.managed_seats[peer_id] = seat
	_peer_room[peer_id] = key
	_identities[peer_id] = {
		"user_id": str(grant.get("account_id", "")),
		"display_name": "Player %d" % (seat + 1),
		"device_id": str(grant.get("device_id", grant.get("account_id", ""))),
		"ready": true
	}
	return true


func try_start_managed_match(match_id: String) -> bool:
	var room: ServerRoom = _rooms.get(_managed_key(match_id))
	if room == null or room.match != null:
		return false
	if room.peers.size() != room.player_count or room.managed_seats.size() != room.player_count:
		return false

	var ordered: Array[int] = []
	ordered.resize(room.player_count)
	var filled: Dictionary = {}
	for pid in room.peers:
		var seat := int(room.managed_seats.get(pid, -1))
		if seat < 0 or seat >= room.player_count or filled.has(seat):
			return false
		filled[seat] = true
		ordered[seat] = int(pid)
	room.peers = ordered

	start_match(room, false)
	return true


func close_managed_room(match_id: String, message: String) -> Array[int]:
	var peers_out: Array[int] = []
	var key := _managed_key(match_id)
	var room: ServerRoom = _rooms.get(key)
	if room == null:
		return peers_out
	for pid in room.peers:
		peers_out.append(int(pid))
		_conn.send(int(pid), {
			"type": "opponent_left",
			"message": message
		})
		_peer_room.erase(int(pid))
	_rooms.erase(key)
	return peers_out


# --- private friend rooms ---

func handle_create_room(peer_id: int, data: Dictionary) -> void:
	if _peer_room.has(peer_id):
		_conn.send_error(peer_id, "Leave the current room first")
		return

	var mode_id := str(data.get("mode_id", ModeCatalog.CLASSIC))
	var player_count := int(data.get("player_count", 2))
	if mode_id != ModeCatalog.CLASSIC:
		_conn.send_error(peer_id, "Unknown game mode: %s" % mode_id)
		return
	if player_count < 2 or player_count > 4:
		_conn.send_error(peer_id, "Player count must be 2-4")
		return

	var code := _generate_room_code()
	var room := ServerRoom.new()
	room.code = code
	room.mode_id = mode_id
	room.player_count = player_count
	room.peers = [peer_id]
	room.is_friend_room = true
	_rooms[code] = room
	_peer_room[peer_id] = code

	print("Room created: code=%s host_peer=%d mode=%s players=%d" % [code, peer_id, mode_id, player_count])
	_conn.send(peer_id, {
		"type": "room_created",
		"room": _room_dict(room)
	})
	_conn.send(peer_id, {
		"type": "room_state",
		"room": _room_dict(room)
	})


func handle_join_room(peer_id: int, data: Dictionary) -> void:
	if _peer_room.has(peer_id):
		_conn.send_error(peer_id, "Leave the current room first")
		return

	var code := str(data.get("room_code", "")).strip_edges().to_upper()
	var room: ServerRoom = _rooms.get(code)
	if room == null or not room.is_friend_room:
		_conn.send_error(peer_id, "Room not found: %s" % code)
		return
	if room.match != null:
		_conn.send_error(peer_id, "Match already in progress in this room")
		return
	if room.peers.size() >= room.player_count:
		_conn.send_error(peer_id, "Room is full")
		return

	room.peers.append(peer_id)
	_peer_room[peer_id] = code
	var ident := _identity_for(peer_id)
	ident["ready"] = true
	_identities[peer_id] = ident

	print("Room joined: code=%s peer_id=%d (%d/%d)" % [code, peer_id, room.peers.size(), room.player_count])
	_broadcast_room_state(room)


func handle_configure_room(peer_id: int, data: Dictionary) -> void:
	var room := _room_for_peer(peer_id)
	if room == null:
		_conn.send_error(peer_id, "No active room")
		return
	if room.peers.is_empty() or room.peers[0] != peer_id:
		_conn.send_error(peer_id, "Only the host can configure the room")
		return
	if room.match != null:
		_conn.send_error(peer_id, "Cannot change the room during a match")
		return

	var mode_id := str(data.get("mode_id", room.mode_id))
	var player_count := int(data.get("player_count", room.player_count))
	if mode_id != ModeCatalog.CLASSIC:
		_conn.send_error(peer_id, "Unknown game mode: %s" % mode_id)
		return
	if player_count < 2 or player_count > 4:
		_conn.send_error(peer_id, "Player count must be 2-4")
		return
	if player_count < room.peers.size():
		_conn.send_error(peer_id, "Cannot shrink below the number of joined players")
		return

	room.mode_id = mode_id
	room.player_count = player_count
	_broadcast_room_state(room)


func handle_request_start(peer_id: int) -> void:
	var room := _room_for_peer(peer_id)
	if room == null:
		_conn.send_error(peer_id, "No active room")
		return
	if room.peers.is_empty() or room.peers[0] != peer_id:
		_conn.send_error(peer_id, "Only the host can start the match")
		return
	if room.match != null:
		_conn.send_error(peer_id, "Match is already running")
		return
	if room.peers.size() != room.player_count:
		_conn.send_error(peer_id, "Waiting for players (%d/%d)" % [room.peers.size(), room.player_count])
		return
	for pid in room.peers:
		var ident: Dictionary = _identities.get(int(pid), {})
		if int(pid) != room.peers[0] and not bool(ident.get("ready", true)):
			_conn.send_error(peer_id, "Waiting for all players to ready up")
			return

	start_match(room, false)


func handle_guest_ready(peer_id: int, data: Dictionary) -> void:
	var room := _room_for_peer(peer_id)
	if room == null or room.match != null:
		return
	if room.peers.is_empty() or room.peers[0] == peer_id:
		return
	var ident := _identity_for(peer_id)
	ident["ready"] = bool(data.get("ready", true))
	_identities[peer_id] = ident
	_broadcast_room_state(room)


# Removes a peer from whatever room / match it is in (also used for the
# "leave_room" message). Handles friend rooms, queue rooms and live matches.
func leave(peer_id: int) -> void:
	var code := str(_peer_room.get(peer_id, ""))
	if code.is_empty():
		return
	var room: ServerRoom = _rooms.get(code)
	_peer_room.erase(peer_id)
	if room == null:
		return

	var was_host := not room.peers.is_empty() and room.peers[0] == peer_id
	room.peers.erase(peer_id)
	room.managed_seats.erase(peer_id)

	if room.match != null:
		if room.is_ranked and room.match.host.game.is_game_over() == 0:
			if room.match.forfeit_peer_id == -1:
				_begin_ranked_forfeit(room, peer_id)
			return
		room.match.host.handle_disconnect(peer_id, now_ms)
		var match_continues: bool = room.match.host.game.is_game_over() == 0 and room.peers.size() >= 2
		if match_continues:
			var left_name := str(_identities.get(peer_id, {}).get("display_name", "A player"))
			for pid in room.peers:
				_conn.send(int(pid), {"type": "player_left", "name": left_name})
			_broadcast_snapshots(room)
			if room.is_friend_room:
				_broadcast_room_state(room)
			return

		var remaining := room.peers.duplicate()
		var room_stays_open: bool = room.is_friend_room and not was_host and not room.peers.is_empty()
		for pid in remaining:
			_conn.send(int(pid), {
				"type": "opponent_left",
				"message": "Opponent disconnected. Match ended.",
				"room_open": room_stays_open
			})
		room.match = null

		if not room.managed_match_id.is_empty():
			_dissolve_managed_room(room)
		elif room.is_friend_room:
			if was_host or room.peers.is_empty():
				_close_room(room, "Host closed the room.")
			else:
				_broadcast_room_state(room)
		else:
			_rooms.erase(code)
			for pid in remaining:
				_peer_room.erase(int(pid))
				queue_peer_released.emit(int(pid))
		return

	if room.is_friend_room:
		if was_host or room.peers.is_empty():
			_close_room(room, "Host closed the room.")
		else:
			_broadcast_room_state(room)
	elif room.peers.is_empty():
		_rooms.erase(code)


# --- match lifecycle ---

func start_match(room: ServerRoom, is_rematch: bool) -> void:
	assert(room.peers.size() == room.player_count, "_start_match requires a full room")
	var game_mode := ModeCatalog.create(room.mode_id, room.player_count)
	var peer_to_player := {}
	for i in room.player_count:
		peer_to_player[int(room.peers[i])] = i

	var match_state := MatchState.new()
	match_state.game_mode = game_mode
	match_state.peers = room.peers.duplicate()
	room.match_sequence += 1
	match_state.match_id = _new_match_id(room)
	for i in room.player_count:
		var pid := int(room.peers[i])
		var ident: Dictionary = _identities.get(pid, {})
		var device_id := str(ident.get("device_id", ""))
		if device_id.is_empty():
			device_id = str(ident.get("user_id", ""))
		if device_id.is_empty():
			device_id = "peer_%d" % pid
		match_state.device_ids[pid] = device_id
	match_state.host = LanMatchHost.new(game_mode, room.player_count, peer_to_player, now_ms)
	room.match = match_state

	print("Match initialized: %s %d-player (room=%s, peers=%s, friends=%s, now_ms=%d)" % [
		room.mode_id, room.player_count, room.code, str(room.peers), str(room.is_friend_room), now_ms
	])
	for pid in room.peers:
		if is_rematch:
			_send_start_message(room, int(pid), "rematch_started")
		else:
			_send_start_message(room, int(pid), "match_start")
		_send_snapshot_to(room, int(pid))


func handle_action(peer_id: int, data: Dictionary) -> void:
	var room := _room_for_peer(peer_id)
	if room == null or room.match == null:
		_conn.send_error(peer_id, "Action rejected: match has not started")
		return
	if room.match.forfeit_peer_id != -1:
		_conn.send_error(peer_id, "Opponent reconnect grace period is active")
		return

	var action = str(data.get("action", ""))
	var payload = data.get("payload")
	var lag_credit = int(data.get("lag_credit_ms", 0))
	var validation_error: String = room.match.host.validate_action(peer_id, action, payload)
	if not validation_error.is_empty():
		_conn.send_error(peer_id, validation_error)
		_send_snapshot_to(room, peer_id)
		return

	room.match.host.handle_action(peer_id, action, payload, now_ms, lag_credit)
	_broadcast_snapshots(room)
	_maybe_finish_ranked_match(room)


func handle_rematch_request(peer_id: int) -> void:
	var room := _room_for_peer(peer_id)
	if room == null or room.match == null:
		_conn.send_error(peer_id, "Rematch is only available after the match has ended")
		return
	if room.match.host.game.is_game_over() == 0:
		_conn.send_error(peer_id, "Rematch is only available after the match has ended")
		return
	if not room.peers.has(peer_id):
		_conn.send_error(peer_id, "All players must remain connected to rematch")
		return

	room.match.rematch_requests[peer_id] = true
	if room.match.rematch_requests.size() == room.player_count:
		room.match = null
		start_match(room, true)
	else:
		_conn.send(peer_id, {
			"type": "rematch_waiting",
			"message": "Rematch requested; waiting for opponent..."
		})


# --- internals ---

func _new_match_id(room: ServerRoom) -> String:
	_match_counter += 1
	if not room.managed_match_id.is_empty():
		if room.match_sequence <= 1:
			return room.managed_match_id
		return "%s:rematch:%d" % [room.managed_match_id, room.match_sequence - 1]
	var stamp := int(Time.get_unix_time_from_system() * 1000.0)
	return "%s-%d-%d" % [room.code, stamp, _match_counter]


func _begin_ranked_forfeit(room: ServerRoom, peer_id: int) -> void:
	var match_state := room.match
	if match_state == null or match_state.forfeit_peer_id != -1:
		return
	match_state.forfeit_peer_id = peer_id
	match_state.forfeit_deadline_ms = now_ms + FORFEIT_GRACE_MS
	var left_name := str(_identities.get(peer_id, {}).get("display_name", "A player"))
	for pid in room.peers:
		_conn.send(int(pid), {"type": "player_left", "name": left_name})


func _tick_ranked_forfeit(room: ServerRoom) -> bool:
	var match_state := room.match
	if match_state == null or match_state.forfeit_peer_id == -1:
		return false
	if now_ms < match_state.forfeit_deadline_ms:
		return true
	if match_state.peers.has(match_state.forfeit_peer_id):
		match_state.host.declare_forfeit(match_state.forfeit_peer_id, now_ms)
	_broadcast_snapshots(room)
	_emit_ranked_match_result(room, "forfeit")
	if not room.managed_match_id.is_empty():
		_dissolve_managed_room(room)
	else:
		for pid in room.peers:
			_peer_room.erase(int(pid))
		_rooms.erase(room.code)
	return true


func _maybe_finish_ranked_match(room: ServerRoom) -> void:
	if not room.is_ranked or room.match == null or room.match.ranked_result_sent:
		return
	if room.match.host.game.is_game_over() == 0:
		return
	_emit_ranked_match_result(room, "win")


func _emit_ranked_match_result(room: ServerRoom, reason: String) -> void:
	var match_state := room.match
	if not room.is_ranked or match_state == null or match_state.ranked_result_sent:
		return
	var winner_seat := match_state.host.game.winner - 1
	if winner_seat < 0 or winner_seat >= match_state.peers.size():
		return
	var winner_peer := int(match_state.peers[winner_seat])
	var loser_peer := -1
	for pid in match_state.peers:
		if int(pid) != winner_peer:
			loser_peer = int(pid)
			break
	if loser_peer == -1:
		return
	var winner_device := _match_device_id(match_state, winner_peer)
	var loser_device := _match_device_id(match_state, loser_peer)
	var outcome: Dictionary = ranked_ratings.apply_result(match_state.match_id, winner_device, loser_device)
	var changes: Dictionary = outcome.get("changes", {})
	if not bool(outcome.get("applied", false)) and not bool(outcome.get("duplicate", false)):
		push_error("Failed to apply ranked result for %s" % match_state.match_id)
		return
	match_state.ranked_result_sent = true
	for pid in match_state.peers:
		var peer_id := int(pid)
		var device_id := _match_device_id(match_state, peer_id)
		var change: Dictionary = changes.get(device_id, {})
		var rp_delta := int(change.get("rp_delta", 0))
		var new_rp := int(change.get("new_rp", ranked_ratings.get_rp(device_id)))
		var player_won := peer_id == winner_peer
		_conn.send(peer_id, {
			"type": "match_result",
			"match_id": match_state.match_id,
			"winner": winner_seat,
			"reason": reason,
			"rp_delta": rp_delta,
			"new_rp": new_rp,
			"coins": 50 if player_won else 15,
			"xp": 45 if player_won else 20
		})


func _match_device_id(match_state: MatchState, peer_id: int) -> String:
	return str(match_state.device_ids.get(peer_id, "peer_%d" % peer_id))


func _room_for_peer(peer_id: int) -> ServerRoom:
	var code := str(_peer_room.get(peer_id, ""))
	if code.is_empty():
		return null
	return _rooms.get(code)


func _managed_key(match_id: String) -> String:
	return "managed:%s" % match_id


func _dissolve_managed_room(room: ServerRoom) -> void:
	for pid in room.peers:
		_peer_room.erase(int(pid))
	_rooms.erase(room.code)
	managed_room_closed.emit(room.managed_match_id)


func _room_dict(room: ServerRoom) -> Dictionary:
	var seats: Array = []
	for i in room.player_count:
		if i < room.peers.size():
			var pid := int(room.peers[i])
			var ident := _identity_for(pid)
			seats.append({
				"kind": Seat.Kind.HOST if i == 0 else Seat.Kind.JOINED,
				"user_id": str(ident.get("user_id", "")),
				"display_name": str(ident.get("display_name", "")),
				"ready": true if i == 0 else bool(ident.get("ready", true)),
				"joined_at_msec": 0,
				"invited_at_msec": 0
			})
		else:
			seats.append({
				"kind": Seat.Kind.EMPTY,
				"user_id": "",
				"display_name": "",
				"ready": false,
				"joined_at_msec": 0,
				"invited_at_msec": 0
			})

	var host_ident := _identity_for(int(room.peers[0])) if not room.peers.is_empty() else {}
	return {
		"code": room.code,
		"room_code": room.code,
		"host_id": str(host_ident.get("user_id", "")),
		"mode_id": room.mode_id,
		"player_count": room.player_count,
		"state": 0 if room.match == null else 1,
		"seats": seats,
		"is_quick_play": false,
		"network_mode": "online_server"
	}


func _broadcast_room_state(room: ServerRoom) -> void:
	var dict := _room_dict(room)
	for pid in room.peers:
		_conn.send(int(pid), {
			"type": "room_state",
			"room": dict
		})


func _close_room(room: ServerRoom, message: String) -> void:
	for pid in room.peers:
		_conn.send(int(pid), {
			"type": "opponent_left",
			"message": message
		})
		_peer_room.erase(int(pid))
	_rooms.erase(room.code)


func _send_start_message(room: ServerRoom, peer_id: int, message_type: String) -> void:
	var seat := room.peers.find(peer_id)
	assert(seat != -1, "_send_start_message peer is not in the room")

	var user_ids: Array[String] = []
	var display_names: Array[String] = []
	var is_bot: Array[bool] = []
	for i in room.player_count:
		var uid := "server_player_%d" % i
		var display_name := "Player %d" % (i + 1)
		if i < room.peers.size():
			var ident := _identity_for(int(room.peers[i]))
			uid = str(ident.get("user_id", uid))
			display_name = str(ident.get("display_name", display_name))
		user_ids.append(uid)
		display_names.append(display_name)
		is_bot.append(false)

	var setup = MatchSetup.new(room.mode_id, user_ids, display_names, is_bot)
	setup.network_mode = "online_server"
	setup.origin_mode = "friends" if room.is_friend_room else ("ranked" if room.is_ranked else "server")
	setup.is_ranked = room.is_ranked
	setup.room_code = room.code if room.is_friend_room else ""

	_conn.send(peer_id, {
		"type": message_type,
		"seat": seat,
		"user_id": user_ids[seat],
		"setup": _match_setup_to_dict(setup)
	})


func _send_snapshot_to(room: ServerRoom, peer_id: int) -> void:
	if room.match == null:
		return
	var player := room.match.host.player_for_peer(peer_id)
	var snap := room.match.host.build_snapshot_for(player, now_ms)
	_conn.send(peer_id, {
		"type": "snapshot",
		"snapshot": snap
	})


func _broadcast_snapshots(room: ServerRoom) -> void:
	if room.match == null:
		return
	for pid in room.peers:
		_send_snapshot_to(room, int(pid))


func _identity_for(peer_id: int) -> Dictionary:
	var ident: Dictionary = _identities.get(peer_id, {})
	return {
		"user_id": str(ident.get("user_id", "server_player_%d" % peer_id)),
		"display_name": str(ident.get("display_name", "Player %d" % peer_id)),
		"device_id": str(ident.get("device_id", "")),
		"ready": bool(ident.get("ready", true))
	}


func _generate_room_code() -> String:
	for attempt in 100:
		var code := ""
		for i in 6:
			code += ROOM_CODE_CHARS[randi() % ROOM_CODE_CHARS.length()]
		if not _rooms.has(code):
			return code
	OS.crash("Could not generate a unique room code")
	return ""


func _match_setup_to_dict(setup: MatchSetup) -> Dictionary:
	return {
		"mode_id": setup.mode_id,
		"user_ids": setup.user_ids,
		"display_names": setup.display_names,
		"is_bot": setup.is_bot,
		"bot_difficulty": setup.bot_difficulty,
		"origin_mode": setup.origin_mode,
		"is_ranked": setup.is_ranked,
		"network_mode": setup.network_mode,
		"room_code": setup.room_code,
		"host_address": setup.host_address
	}
