class_name ServerMatchmaking
extends RefCounted

# Number of queued peers required to form a public casual match (PLAYER_COUNT).
var target_players: int = 2

const QUEUE_CASUAL := "casual"
const QUEUE_RANKED := "ranked"
const RANKED_PLAYERS := 2

var _conn: ServerConnections = null
var _rooms: ServerRooms = null
var _queues: Dictionary = {}
var _peer_queue: Dictionary = {}  # peer_id -> queue_type


func _init(connections: ServerConnections, rooms: ServerRooms) -> void:
	_conn = connections
	_rooms = rooms
	var casual_queue: Array[int] = []
	var ranked_queue: Array[int] = []
	_queues[QUEUE_CASUAL] = casual_queue
	_queues[QUEUE_RANKED] = ranked_queue


# Handles an explicit {"type": "queue"} message.
func handle_queue_message(peer_id: int, queue_type: String = QUEUE_CASUAL) -> void:
	if _rooms.is_in_room(peer_id):
		_conn.send_error(peer_id, "Already in a room")
	elif not _is_queued(peer_id):
		enqueue(peer_id, queue_type)


func enqueue(peer_id: int, queue_type: String = QUEUE_CASUAL) -> void:
	if not _conn.has_peer(peer_id):
		return
	if _rooms.is_in_room(peer_id) or _is_queued(peer_id):
		return
	if _rooms.has_active_queue_match():
		_conn.send_error(peer_id, "Match already in progress: server full")
		dequeue(peer_id)
		_conn.reject(peer_id)
		return

	var normalized := _normalize_queue_type(queue_type)
	_queue_for(normalized).append(peer_id)
	_peer_queue[peer_id] = normalized
	_send_waiting(peer_id, normalized)
	_try_match_queue(normalized)


func dequeue(peer_id: int) -> void:
	for queue_type in _queues:
		var queue: Array[int] = _queues[queue_type]
		queue.erase(peer_id)
	_peer_queue.erase(peer_id)


func _try_match_queue(queue_type: String) -> void:
	var normalized := _normalize_queue_type(queue_type)
	var queue := _queue_for(normalized)
	var needed := _players_for_queue(normalized)
	while queue.size() >= needed and not _rooms.has_active_queue_match():
		var pids: Array[int] = []
		for i in needed:
			var pid := int(queue.pop_front())
			pids.append(pid)
			_peer_queue.erase(pid)

		var is_ranked := normalized == QUEUE_RANKED
		var room := _rooms.open_queue_room(pids, needed, is_ranked)
		_rooms.start_match(room, false)


func _send_waiting(peer_id: int, queue_type: String) -> void:
	var connected := _queue_for(queue_type).size()
	var needed := _players_for_queue(queue_type)
	var msg := "Waiting for opponent to join..." if needed == 2 else "Waiting for opponents (%d/%d players connected)..." % [connected, needed]
	_conn.send(peer_id, {
		"type": "waiting_for_opponent",
		"message": msg
	})


func _normalize_queue_type(queue_type: String) -> String:
	return QUEUE_RANKED if queue_type == QUEUE_RANKED else QUEUE_CASUAL


func _queue_for(queue_type: String) -> Array[int]:
	return _queues[_normalize_queue_type(queue_type)]


func _players_for_queue(queue_type: String) -> int:
	return RANKED_PLAYERS if _normalize_queue_type(queue_type) == QUEUE_RANKED else target_players


func _is_queued(peer_id: int) -> bool:
	return _peer_queue.has(peer_id)
