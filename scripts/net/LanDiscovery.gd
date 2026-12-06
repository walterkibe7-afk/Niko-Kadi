class_name LanDiscovery
extends Node

signal room_found(room_info: Dictionary)
signal room_lost(room_code: String)

const DISCOVERY_PORT := 7351
const BROADCAST_INTERVAL_MSEC := 1000
const ROOM_TTL_MSEC := 3000

var _socket: PacketPeerUDP = null
var _broadcast_timer: float = 0.0
var _announcing: bool = false
var _listening: bool = false
var _announce_data: Dictionary = {}
var _known_rooms: Dictionary = {}
var _local_port: int = 0

func start_listening(p_local_port: int = 0) -> void:
	_local_port = p_local_port
	_listening = true
	if _socket != null:
		_socket.close()
	_socket = PacketPeerUDP.new()
	var err := _socket.bind(DISCOVERY_PORT, "*")
	assert(err == OK, "UDP bind on %d failed: %d" % [DISCOVERY_PORT, err])
	set_process_mode(Node.PROCESS_MODE_ALWAYS)

func stop_listening() -> void:
	_listening = false
	_known_rooms.clear()
	if not _announcing:
		if _socket != null:
			_socket.close()
			_socket = null
		set_process_mode(Node.PROCESS_MODE_DISABLED)

func start_announcing(p_room_code: String, p_mode_id: String, p_host_name: String, p_player_count: int, p_current_players: int, p_port: int, p_host_ip: String) -> void:
	_announcing = true
	_broadcast_timer = BROADCAST_INTERVAL_MSEC
	_announce_data = {
		"type": "room_announce",
		"room_code": p_room_code,
		"mode_id": p_mode_id,
		"host_name": p_host_name,
		"player_count": p_player_count,
		"current_players": p_current_players,
		"port": p_port,
		"timestamp": Time.get_ticks_msec()
	}
	if _socket == null:
		_socket = PacketPeerUDP.new()
		_socket.set_broadcast_enabled(true)
		var err := _socket.set_dest_address(_directed_broadcast(p_host_ip), DISCOVERY_PORT)
		assert(err == OK, "set_dest_address failed: %d" % err)
	set_process_mode(Node.PROCESS_MODE_ALWAYS)

# Assumes a /24 network (typical home Wi-Fi and Android hotspot).
func _directed_broadcast(ip: String) -> String:
	var parts := ip.split(".")
	assert(parts.size() == 4, "Not an IPv4 address: " + ip)
	return "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]

func stop_announcing() -> void:
	_announcing = false
	_announce_data.clear()
	if not _listening:
		if _socket != null:
			_socket.close()
			_socket = null
		set_process_mode(Node.PROCESS_MODE_DISABLED)

func _process(_delta: float) -> void:
	if _socket == null:
		return
	
	_broadcast_timer += _delta * 1000.0
	
	if _announcing and _broadcast_timer >= BROADCAST_INTERVAL_MSEC:
		_broadcast_timer = 0.0
		_send_announcement()
	
	while _socket.get_available_packet_count() > 0:
		var packet = _socket.get_packet()
		var sender_ip = _socket.get_packet_ip()
		var sender_port = _socket.get_packet_port()
		var data = packet.get_string_from_utf8()
		var parsed = JSON.parse_string(data)
		if parsed is Dictionary:
			_handle_message(parsed, sender_ip, sender_port)
	
	_cleanup_stale_rooms()

func _send_announcement() -> void:
	assert(_socket != null and _announcing, "Announce called while not announcing")
	var err := _socket.put_packet(JSON.stringify(_announce_data).to_utf8_buffer())
	assert(err == OK, "UDP announce failed: %d" % err)

func _handle_message(msg: Dictionary, sender_ip: String, _sender_port: int) -> void:
	if msg.get("type") != "room_announce":
		return
	for key in ["room_code", "mode_id", "host_name", "player_count", "current_players", "port"]:
		assert(msg.has(key), "room_announce missing key: " + key)
	var room_code: String = msg["room_code"]
	var room_info = {
		"room_code": room_code,
		"mode_id": msg["mode_id"],
		"host_name": msg["host_name"],
		"player_count": msg["player_count"],
		"current_players": msg["current_players"],
		"port": msg["port"],
		"host_ip": sender_ip,
		"last_seen": Time.get_ticks_msec()
	}
	
	var is_new = not _known_rooms.has(room_code)
	_known_rooms[room_code] = room_info
	
	if is_new:
		room_found.emit(room_info)

func _cleanup_stale_rooms() -> void:
	var now = Time.get_ticks_msec()
	var to_remove: Array = []
	for code in _known_rooms:
		var info = _known_rooms[code]
		if now - info["last_seen"] > ROOM_TTL_MSEC:
			to_remove.append(code)
	for code in to_remove:
		_known_rooms.erase(code)
		room_lost.emit(code)

func get_known_rooms() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for code in _known_rooms:
		result.append(_known_rooms[code])
	return result