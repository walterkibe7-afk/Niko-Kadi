class_name ServerMatchmaking
extends RefCounted

# Number of queued peers required to form a public casual match (PLAYER_COUNT).
var target_players: int = 2

const QUEUE_CASUAL := "casual"
const QUEUE_RANKED := "ranked"
const RANKED_SIZES := [2, 3, 4]

var _conn: ServerConnections = null
var _rooms: ServerRooms = null
var _queues: Dictionary = {}  # queue key -> Array[int] of peer ids
var _peer_queue: Dictionary = {}  # peer_id -> queue key


func _init(connections: ServerConnections, rooms: ServerRooms) -> void:
	_conn = connections
	_rooms = rooms
	_add_queue(QUEUE_CASUAL)
	for size in RANKED_SIZES:
		_add_queue(_queue_key(QUEUE_RANKED, size))


func _add_queue(key: String) -> void:
	var queue: Array[int] = []
	_queues[key] = queue


# Every ranked table size has its own queue, so players only meet others who chose it.
# An unknown or missing size (older app versions) means a 2-player table.
func _queue_key(queue_type: String, player_count: int) -> String:
	if queue_type != QUEUE_RANKED:
		return QUEUE_CASUAL
	return "%s:%d" % [QUEUE_RANKED, player_count if player_count in RANKED_SIZES else 2]


# Handles an explicit {"type": "queue"} message.
func handle_queue_message(peer_id: int, queue_type: String = QUEUE_CASUAL, player_count: int = 2) -> void:
	if _rooms.is_in_room(peer_id):
		_conn.send_error(peer_id, "Already in a room")
	elif not _is_queued(peer_id):
		enqueue(peer_id, queue_type, player_count)


func enqueue(peer_id: int, queue_type: String = QUEUE_CASUAL, player_count: int = 2) -> void:
	if not _conn.has_peer(peer_id):
		return
	if _rooms.is_in_room(peer_id) or _is_queued(peer_id):
		return

	var key := _queue_key(queue_type, player_count)
	_queues[key].append(peer_id)
	_peer_queue[peer_id] = key
	_send_waiting(key)
	_try_match_queue(key)


func dequeue(peer_id: int) -> void:
	if not _peer_queue.has(peer_id):
		return
	var key := str(_peer_queue[peer_id])
	_queues[key].erase(peer_id)
	_peer_queue.erase(peer_id)
	_send_waiting(key)


func _try_match_queue(key: String) -> void:
	var queue: Array[int] = _queues[key]
	var needed := _players_for_queue(key)
	while queue.size() >= needed:
		var pids: Array[int] = []
		for i in needed:
			var pid := int(queue.pop_front())
			pids.append(pid)
			_peer_queue.erase(pid)

		var is_ranked := key != QUEUE_CASUAL
		var room := _rooms.open_queue_room(pids, needed, is_ranked)
		_rooms.start_match(room, false)


# Tells everyone in the queue, so the count goes up on every phone when someone joins.
func _send_waiting(key: String) -> void:
	var needed := _players_for_queue(key)
	var waiting: int = _queues[key].size()
	if waiting >= needed:
		return
	var msg := "Waiting for opponent to join..." if needed == 2 else "%d of %d players here. Waiting for more..." % [waiting, needed]
	for peer_id in _queues[key]:
		_conn.send(peer_id, {
			"type": "waiting_for_opponent",
			"message": msg
		})


func _players_for_queue(key: String) -> int:
	return target_players if key == QUEUE_CASUAL else int(key.get_slice(":", 1))


func _is_queued(peer_id: int) -> bool:
	return _peer_queue.has(peer_id)
