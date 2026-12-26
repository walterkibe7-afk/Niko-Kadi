class_name ServerMain
extends Node

signal client_connected(peer_id: int)
signal client_disconnected(peer_id: int)

const TICK_INTERVAL_MS = 16
const UNCLASSIFIED_TIMEOUT_MS = 3000

var _connections: ServerConnections = null
var _rooms: ServerRooms = null
var _matchmaking: ServerMatchmaking = null
var _allocator: ServerAllocations = null

var _target_players: int = 2
var _tick_timer: int = 0
var _now_ms: int = 0
var _unclassified: Dictionary = {}  # peer_id -> first_seen_ms

# --- Managed mode config ---
var _mode: String = "standalone"
var _port: int = 0
var _max_matches: int = 0


func _init() -> void:
	_connections = ServerConnections.new()
	_rooms = ServerRooms.new(_connections)
	_matchmaking = ServerMatchmaking.new(_connections, _rooms)
	_allocator = ServerAllocations.new()

	_connections.peer_opened.connect(_on_peer_opened)
	_connections.peer_closed.connect(_on_peer_closed)
	_connections.message_received.connect(_handle_client_message)
	_rooms.queue_peer_released.connect(_on_queue_peer_released)
	_rooms.managed_room_closed.connect(_on_managed_room_closed)


func _ready() -> void:
	var config_error := _configure_from_environment()
	if not config_error.is_empty():
		OS.crash(config_error)
		return

	# --- PLAYER_COUNT (standalone only) ---
	var pc_str := OS.get_environment("PLAYER_COUNT")
	if not pc_str.is_empty():
		assert(pc_str.is_valid_int(), "PLAYER_COUNT must be an integer (2-4), got: %s" % pc_str)
		if not pc_str.is_valid_int():
			OS.crash("PLAYER_COUNT must be an integer (2-4), got: %s" % pc_str)
		_target_players = int(pc_str)
		assert(_target_players >= 2 and _target_players <= 4, "PLAYER_COUNT must be 2-4, got: %d" % _target_players)
		if _target_players < 2 or _target_players > 4:
			OS.crash("PLAYER_COUNT must be 2-4, got: %d" % _target_players)
	_matchmaking.target_players = _target_players
	_sync_allocator_config()
	if _mode == "managed":
		_connections.enable_managed_limits(_max_matches)

	_setup_websocket_server(_port)

	set_process_mode(Node.PROCESS_MODE_ALWAYS)
	print("Kadi server started on port %d (mode=%s, debug=%s, queue_players=%d)" % [_port, _mode, OS.is_debug_build(), _target_players])


func _configure_from_environment() -> String:
	# --- MODE (defaults to standalone when absent) ---
	var mode := "standalone"
	if OS.has_environment("MODE"):
		mode = OS.get_environment("MODE").strip_edges().to_lower()
		if mode != "standalone" and mode != "managed":
			return "Invalid MODE value: '%s'. Must be 'standalone' or 'managed'." % mode

	# --- PORT (required in all modes) ---
	var port_str := OS.get_environment("PORT")
	if port_str.is_empty():
		return "PORT environment variable must be set"

	var normalized_port_str := port_str.strip_edges()
	if not normalized_port_str.is_valid_int():
		return "PORT must be a valid port (1-65535), got: %s" % port_str
	var port := int(normalized_port_str)
	if port <= 0 or port > 65535:
		return "PORT must be a valid port (1-65535), got: %s" % port_str

	# --- MAX_MATCHES (required in managed mode) ---
	var max_matches := 0
	if mode == "managed":
		var max_matches_str := OS.get_environment("MAX_MATCHES")
		if max_matches_str.is_empty():
			return "MAX_MATCHES environment variable must be set in managed mode"
		if not max_matches_str.is_valid_int():
			return "MAX_MATCHES must be a positive integer, got: %s" % max_matches_str
		max_matches = int(max_matches_str)
		if max_matches <= 0:
			return "MAX_MATCHES must be a positive integer, got: %s" % max_matches_str

	_mode = mode
	_port = port
	_max_matches = max_matches
	return ""


func _setup_websocket_server(port: int) -> void:
	var err := _connections.listen(port)
	assert(err == OK, "Failed to start TCP/WebSocket server on port %d: %s" % [port, err])
	if err != OK:
		OS.crash("Failed to start TCP/WebSocket server on port %d: %s" % [port, err])

	print("WebSocket server listening on port %d (TCPServer + WebSocketPeer)" % port)


func _process(_delta: float) -> void:
	_connections.poll()

	_now_ms = Time.get_ticks_msec()
	_rooms.now_ms = _now_ms
	_tick_timer += int(_delta * 1000)

	while _tick_timer >= TICK_INTERVAL_MS:
		_tick()
		_tick_timer -= TICK_INTERVAL_MS

	_classify_idle_peers()


func _tick() -> void:
	if _mode == "managed":
		for expired_id in _allocator.expire_incomplete(_now_ms):
			print("Managed allocation expired: match_id=%s" % expired_id)
			for peer_id in _rooms.close_managed_room(expired_id, "Match allocation expired"):
				_connections.kick(peer_id, 1000, "Allocation expired")

	_rooms.tick()


func _classify_idle_peers() -> void:
	if _mode == "managed":
		return
	for peer_id in _unclassified.keys():
		if not _connections.has_peer(peer_id):
			_unclassified.erase(peer_id)
			continue
		if _now_ms - int(_unclassified[peer_id]) >= UNCLASSIFIED_TIMEOUT_MS:
			_unclassified.erase(peer_id)
			_matchmaking.enqueue(int(peer_id))


func _on_peer_opened(peer_id: int) -> void:
	if _mode != "managed":
		_unclassified[peer_id] = Time.get_ticks_msec()
	client_connected.emit(peer_id)
	print("Client connected: peer_id=%d (connected=%d)" % [peer_id, _connections.peer_count()])


func _on_peer_closed(peer_id: int) -> void:
	_matchmaking.dequeue(peer_id)
	_unclassified.erase(peer_id)
	_rooms.now_ms = Time.get_ticks_msec()
	_rooms.handle_disconnect(peer_id)

	client_disconnected.emit(peer_id)
	print("Client disconnected: peer_id=%d (remaining=%d)" % [peer_id, _connections.peer_count()])


func _on_queue_peer_released(peer_id: int) -> void:
	_matchmaking.enqueue(peer_id)


func _on_managed_room_closed(match_id: String) -> void:
	if _allocator.release_match(match_id):
		print("Managed allocation released: match_id=%s" % match_id)


func _handle_client_message(peer_id: int, data: Dictionary) -> void:
	if _mode == "managed":
		_handle_managed_message(peer_id, data)
		return

	var msg_type = data.get("type", "")
	_rooms.remember_identity(peer_id, data)

	match msg_type:
		"queue":
			_unclassified.erase(peer_id)
			_matchmaking.handle_queue_message(peer_id, str(data.get("queue_type", "casual")))
		"create_room":
			_unclassified.erase(peer_id)
			_matchmaking.dequeue(peer_id)
			_rooms.handle_create_room(peer_id, data)
		"join_room":
			_unclassified.erase(peer_id)
			_matchmaking.dequeue(peer_id)
			_rooms.handle_join_room(peer_id, data)
		"configure_room":
			_rooms.handle_configure_room(peer_id, data)
		"request_start":
			_rooms.handle_request_start(peer_id)
		"guest_ready":
			_rooms.handle_guest_ready(peer_id, data)
		"leave_room":
			_rooms.leave(peer_id)
		"action":
			_rooms.handle_action(peer_id, data)
		"rematch":
			_rooms.handle_rematch_request(peer_id)
		"ping":
			_connections.send(peer_id, {"type": "pong"})
		_:
			push_warning("Unknown message type from peer %d: %s" % [peer_id, msg_type])
			_connections.send_error(peer_id, "Unknown message type: %s" % str(msg_type))


# Managed peers must present an allocation ticket before any room or match
# message is accepted. Client-provided identity is never trusted in this mode.
func _handle_managed_message(peer_id: int, data: Dictionary) -> void:
	var raw_type = data.get("type", "")
	var msg_type: String = raw_type if raw_type is String else ""

	if not _connections.is_admitted(peer_id):
		if msg_type == "hello":
			_handle_hello(peer_id, data)
		else:
			_connections.send_error(peer_id, "Admission required")
			_connections.kick(peer_id, 1008, "Admission required")
		return

	match msg_type:
		"action":
			var sanitized := data.duplicate()
			sanitized["lag_credit_ms"] = 0
			_rooms.handle_action(peer_id, sanitized)
		"rematch":
			_rooms.handle_rematch_request(peer_id)
		"leave_room":
			_rooms.leave(peer_id)
		"ping":
			_connections.send(peer_id, {"type": "pong"})
		_:
			_connections.send_error(peer_id, "Message not allowed")


func _handle_hello(peer_id: int, data: Dictionary) -> void:
	var version = data.get("protocol_version")
	var match_id_value = data.get("match_id")
	var ticket_value = data.get("match_ticket")
	if not (version is String and match_id_value is String and ticket_value is String):
		_deny_admission(peer_id, "malformed_hello")
		return
	if version != ServerAllocations.PROTOCOL_VERSION:
		_deny_admission(peer_id, "unsupported_protocol_version")
		return

	var match_id: String = match_id_value
	var ticket: String = ticket_value
	var grant := _allocator.authorize_ticket(match_id, ticket, Time.get_ticks_msec())
	if not bool(grant.get("ok", false)):
		_deny_admission(peer_id, str(grant.get("reason", "denied")))
		return

	var seat := int(grant["seat"])
	if not _rooms.admit_managed_peer(peer_id, grant):
		_deny_admission(peer_id, "attach_failed")
		return

	if not _allocator.mark_seat_joined(match_id, seat):
		_rooms.handle_disconnect(peer_id)
		_deny_admission(peer_id, "ticket_consumed")
		return

	_connections.mark_admitted(peer_id)
	print("Managed peer admitted: peer_id=%d match_id=%s seat=%d" % [peer_id, match_id, seat])
	if not _rooms.try_start_managed_match(match_id):
		_connections.send(peer_id, {
			"type": "waiting_for_opponent",
			"message": "Waiting for opponent to join..."
		})


func _deny_admission(peer_id: int, reason: String) -> void:
	print("Managed admission rejected: peer_id=%d reason=%s" % [peer_id, reason])
	_connections.send_error(peer_id, "Admission rejected")
	_connections.kick(peer_id, 1008, "Admission rejected")


# --- Managed mode allocation (delegates to ServerAllocations) ---

func register_managed_allocation(allocation: Dictionary) -> Dictionary:
	_sync_allocator_config()
	return _allocator.register_managed_allocation(allocation)


func get_pending_control_events() -> Array[Dictionary]:
	return _allocator.get_pending_control_events()


func acknowledge_control_event(event_id: String) -> bool:
	return _allocator.acknowledge_control_event(event_id)


# New: frees the capacity held by a managed allocation when its match ends.
# Returns true exactly once per allocation.
func release_managed_allocation(match_id: String) -> bool:
	return _allocator.release_match(match_id)


# New: records that a seat of a managed allocation has joined, which keeps the
# allocation from expiring once every seat has joined.
func mark_managed_seat_joined(match_id: String, seat: int) -> bool:
	return _allocator.mark_seat_joined(match_id, seat)


# _mode / _max_matches stay on ServerMain (parsed in _configure_from_environment).
# Syncing on each register call preserves the original behaviour for anything
# that sets them directly, since the original read them at call time.
func _sync_allocator_config() -> void:
	_allocator.configure(_mode, _max_matches)
