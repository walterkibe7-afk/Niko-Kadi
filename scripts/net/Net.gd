extends Node

signal connection_status_changed(status_text: String, is_connected: bool)
signal lan_rooms_updated(rooms: Array)
signal room_synced(room_dict: Dictionary)
signal match_start_received(setup: MatchSetup)
signal match_action_received(sender_peer_id: int, action: String, payload: Dictionary)
signal match_snapshot_received(snapshot: Dictionary)
signal peer_left_match(peer_id: int, user_id: String)
signal waiting_for_opponent(message: String)
signal opponent_left(message: String)
signal network_error(message: String)

signal pong_received()

enum Transport { LAN, ONLINE }
enum Role { HOST, CLIENT }

const ServerConfigScript := preload("res://scripts/net/ServerConfig.gd")
const DEFAULT_LAN_PORT := 7350
const WS_CONNECT_TIMEOUT_MS := 5000

var server_url: String = ServerConfigScript.SERVER_URL
var latest_snapshot: Dictionary = {}

var transport: Transport = Transport.LAN
var role: Role = Role.HOST
var local_network_user_id: String
var local_display_name: String
var room_code: String = ""
var active_port: int = DEFAULT_LAN_PORT

var _peer: ENetMultiplayerPeer = null
var _ws: WebSocketPeer = null
var _ws_prev_state: WebSocketPeer.State = WebSocketPeer.STATE_CLOSED
var _ws_connect_started_ms: int = 0
var _last_ping_sent_ms: int = 0
var last_rtt_ms: int = -1
var local_seat_index: int = -1
var _lan_discovery: LanDiscovery = null
var _host_ip: String = ""
var _connected: bool = false
var _is_host: bool = false
var _room: Room = null
var _pending_online_join: String = ""
var _peer_user_ids: Dictionary = {}
var _peer_rtts_ms: Dictionary = {}

static var instance = null

func _ready() -> void:
	instance = self
	set_process_mode(Node.PROCESS_MODE_ALWAYS)
	_lan_discovery = LanDiscovery.new()
	_lan_discovery.room_found.connect(_on_room_found)
	_lan_discovery.room_lost.connect(_on_room_lost)
	add_child(_lan_discovery)

static func get_instance():
	return instance

func init(p_user_id: String, p_display_name: String) -> void:
	local_network_user_id = p_user_id
	local_display_name = p_display_name

func is_network_active() -> bool:
	return _connected

func is_client() -> bool:
	return role == Role.CLIENT and _connected

func is_host() -> bool:
	return _is_host

func get_lan_ip() -> String:
	return _host_ip

func get_relay_url() -> String:
	return server_url

func disconnect_all() -> void:
	if _peer != null:
		multiplayer.multiplayer_peer = null
		_peer.close()
		_peer = null
	if _ws != null:
		_ws.close()
		_ws = null
	_ws_prev_state = WebSocketPeer.STATE_CLOSED
	_last_ping_sent_ms = 0
	last_rtt_ms = -1
	local_seat_index = -1
	if _lan_discovery != null:
		_lan_discovery.stop_listening()
		_lan_discovery.stop_announcing()
	_connected = false
	_is_host = false
	_room = null
	room_code = ""
	_pending_online_join = ""
	_peer_user_ids.clear()
	_peer_rtts_ms.clear()
	latest_snapshot.clear()

func host_lan_room(p_room: Room) -> void:
	if _peer != null:
		multiplayer.multiplayer_peer = null
		_peer.close()
		_peer = null
	transport = Transport.LAN
	role = Role.HOST
	_room = p_room
	room_code = _generate_room_code()
	active_port = DEFAULT_LAN_PORT
	_host_ip = _get_local_ip()
	if _room != null:
		_room.room_code = room_code
		_room.host_address = "%s:%d" % [_host_ip, active_port]
		_room.network_mode = "lan_host"
	
	_peer = ENetMultiplayerPeer.new()
	var err = _peer.create_server(active_port, 4)
	if err != OK:
		_peer = null
		network_error.emit("Failed to start LAN host on port %d (err=%d — already in use?)" % [active_port, err])
		return
	multiplayer.multiplayer_peer = _peer
	_connected = true
	_is_host = true
	
	_setup_multiplayer_signals()
	_start_lan_announcement()
	
	connection_status_changed.emit("LAN Host started on port %d" % active_port, true)
	_emit_room_synced()

func _start_lan_announcement() -> void:
	var ip = _get_local_ip()
	_host_ip = ip
	_lan_discovery.start_announcing(room_code, _room.mode_id, local_display_name, _room.player_count(), _room.human_count(), active_port, ip)

func _get_local_ip() -> String:
	var is_android := OS.get_name() == "Android"
	for iface in IP.get_local_interfaces():
		var name_l := str(iface["name"]).to_lower()
		var combined := name_l + " " + str(iface["friendly"]).to_lower()
		if is_android:
			# Wi-Fi client = wlan*, Wi-Fi hotspot host = swlan*/ap*
			if not (name_l.begins_with("wlan") or name_l.begins_with("swlan") or name_l.begins_with("ap")):
				continue
		elif (
			combined.contains("vethernet") or combined.contains("wsl")
			or combined.contains("hyper-v") or combined.contains("virtual")
			or combined.contains("vmware") or combined.contains("vbox")
			or combined.contains("docker") or combined.contains("loopback")
		):
			continue
		for addr in iface["addresses"]:
			var s := str(addr)
			if s.contains(".") and (s.begins_with("192.168.") or s.begins_with("10.")):
				return s
	assert(false, "No Wi-Fi/LAN IPv4 address found")
	return ""

func _generate_room_code() -> String:
	var chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var code = ""
	for i in 6:
		code += chars[randi() % chars.length()]
	return code

func start_lan_discovery_listen() -> void:
	transport = Transport.LAN
	role = Role.CLIENT
	_lan_discovery.start_listening()

func join_lan_room(p_ip: String, p_port: int) -> void:
	transport = Transport.LAN
	role = Role.CLIENT
	_host_ip = p_ip
	active_port = p_port
	
	_peer = ENetMultiplayerPeer.new()
	var err = _peer.create_client(_host_ip, active_port)
	if err != OK:
		_peer = null
		network_error.emit("Failed to connect to LAN host: %s" % err)
		return
	multiplayer.multiplayer_peer = _peer
	_connected = true
	
	_setup_multiplayer_signals()
	connection_status_changed.emit("Connecting to %s:%d..." % [_host_ip, active_port], true)

func connect_online() -> void:
	_connect_ws("Connecting to %s..." % server_url)

func host_online_room(_p_mode_id: String, _p_player_count: int) -> void:
	room_code = _generate_room_code()
	active_port = 0
	_connect_ws("Connecting to %s..." % server_url)

func join_online_room(p_code: String) -> void:
	_pending_online_join = p_code.to_upper()
	active_port = 0
	_connect_ws("Connecting to %s..." % server_url)

func _connect_ws(status_text: String) -> void:
	assert(server_url.begins_with("ws://") or server_url.begins_with("wss://"), "server_url must start with ws:// or wss://")
	if _ws != null:
		_ws.close()
		_ws = null
	transport = Transport.ONLINE
	role = Role.CLIENT
	_is_host = false
	_connected = false
	latest_snapshot.clear()
	_ws = WebSocketPeer.new()
	var err := _ws.connect_to_url(server_url)
	if err != OK:
		_ws = null
		_ws_prev_state = WebSocketPeer.STATE_CLOSED
		var msg := "Failed to initiate WebSocket connection to %s (err=%d)" % [server_url, err]
		connection_status_changed.emit(msg, false)
		network_error.emit(msg)
		return
	_ws_prev_state = _ws.get_ready_state()
	_ws_connect_started_ms = Time.get_ticks_msec()
	connection_status_changed.emit(status_text, false)

func sync_room_to_peers(p_room: Room) -> void:
	_room = p_room
	if transport == Transport.LAN and _is_host and _connected:
		if not multiplayer.get_peers().is_empty():
			rpc("rpc_receive_room_state", _room_to_dict(p_room))
	elif transport == Transport.ONLINE and _is_host and _ws != null:
		_send_ws({ "type": "sync_room", "room": _room_to_dict(p_room) })

func send_guest_ready(p_ready: bool) -> void:
	if transport == Transport.LAN:
		rpc_id(1, "rpc_guest_ready", local_network_user_id, p_ready)
	elif transport == Transport.ONLINE and _ws != null:
		_send_ws({ "type": "guest_ready", "user_id": local_network_user_id, "ready": p_ready })

func broadcast_start_match(p_setup: MatchSetup) -> void:
	if transport == Transport.LAN:
		if not multiplayer.get_peers().is_empty():
			rpc("rpc_start_match", _match_setup_to_dict(p_setup))
	elif transport == Transport.ONLINE and _ws != null:
		_send_ws({ "type": "start_match", "setup": _match_setup_to_dict(p_setup) })

func peer_id_for_user(user_id: String) -> int:
	for pid in _peer_user_ids:
		if _peer_user_ids[pid] == user_id:
			return int(pid)
	assert(false, "No peer_id found for user_id: %s" % user_id)
	return -1

func get_peer_rtt_ms(peer_id: int) -> int:
	assert(_is_host, "Only host tracks peer RTT")
	assert(_peer_rtts_ms.has(peer_id), "Unknown peer_id for RTT: %d" % peer_id)
	return int(_peer_rtts_ms[peer_id])

func ping_peers() -> void:
	if not _is_host or not _connected or transport != Transport.LAN:
		return
	var now_ms := Time.get_ticks_msec()
	for pid in multiplayer.get_peers():
		rpc_id(pid, "rpc_host_ping", now_ms)

func send_online_ping() -> void:
	assert(transport == Transport.ONLINE and _connected, "send_online_ping requires an active ONLINE connection")
	_last_ping_sent_ms = Time.get_ticks_msec()
	_send_ws({ "type": "ping" })

func send_match_action(action: String, payload: Dictionary = {}) -> void:
	assert(is_client(), "send_match_action must only be called by a connected client")
	assert(not action.is_empty(), "send_match_action action must not be empty")
	if transport == Transport.LAN:
		rpc_id(1, "rpc_match_action", action, payload)
	elif transport == Transport.ONLINE:
		_send_ws({
			"type": "action",
			"action": action,
			"payload": payload,
			"lag_credit_ms": 0
		})
	else:
		assert(false, "Unsupported transport in send_match_action: %s" % transport)

func send_match_snapshot(peer_id: int, snapshot: Dictionary) -> void:
	assert(_is_host, "Only host sends match snapshots")
	rpc_id(peer_id, "rpc_receive_match_snapshot", snapshot)

func _setup_multiplayer_signals() -> void:
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)

func _process(_delta: float) -> void:
	if transport == Transport.LAN and _peer != null:
		_peer.poll()
	elif transport == Transport.ONLINE and _ws != null:
		_poll_ws()

func _poll_ws() -> void:
	_ws.poll()
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if _ws_prev_state != WebSocketPeer.STATE_OPEN:
			_ws_prev_state = WebSocketPeer.STATE_OPEN
			_on_ws_connected()
		while _ws.get_available_packet_count() > 0:
			var text := _ws.get_packet().get_string_from_utf8()
			var parsed = JSON.parse_string(text)
			assert(parsed is Dictionary, "Expected JSON Dictionary from server, got: %s" % text)
			_handle_ws_message(parsed)
	elif state == WebSocketPeer.STATE_CLOSED:
		var code := _ws.get_close_code()
		var reason := _ws.get_close_reason()
		var was_open := (_ws_prev_state == WebSocketPeer.STATE_OPEN)
		_ws_prev_state = WebSocketPeer.STATE_CLOSED
		_ws = null
		if was_open:
			_on_ws_disconnected(code, reason)
		else:
			_on_ws_connection_failed(code, reason)
	else:
		_ws_prev_state = state
		if state == WebSocketPeer.STATE_CONNECTING and Time.get_ticks_msec() - _ws_connect_started_ms >= WS_CONNECT_TIMEOUT_MS:
			_ws.close()
			_ws = null
			_ws_prev_state = WebSocketPeer.STATE_CLOSED
			_on_ws_connection_failed(-1, "Connection timed out after %d ms" % WS_CONNECT_TIMEOUT_MS)

func _on_connected_to_server() -> void:
	_connected = true
	connection_status_changed.emit("Connected to LAN host", true)
	rpc_id(1, "rpc_request_room_state", local_network_user_id, local_display_name)

func _on_connection_failed() -> void:
	_connected = false
	connection_status_changed.emit("Connection failed", false)
	network_error.emit("Failed to connect to host")

func _on_server_disconnected() -> void:
	_connected = false
	_is_host = false
	connection_status_changed.emit("Disconnected from host", false)
	network_error.emit("Host disconnected")

func _on_peer_connected(peer_id: int) -> void:
	_peer_rtts_ms[peer_id] = 0
	if _is_host and _room != null:
		rpc_id(peer_id, "rpc_receive_room_state", _room_to_dict(_room))

func _on_peer_disconnected(peer_id: int) -> void:
	var uid := str(_peer_user_ids.get(peer_id, ""))
	_peer_user_ids.erase(peer_id)
	_peer_rtts_ms.erase(peer_id)
	if not uid.is_empty():
		peer_left_match.emit(peer_id, uid)

func _on_ws_connected() -> void:
	_connected = true
	connection_status_changed.emit("Connected to %s" % server_url, true)

func _on_ws_connection_failed(code: int, reason: String) -> void:
	_connected = false
	_is_host = false
	var detail := reason if not reason.is_empty() else "code=%d" % code
	var msg := "Could not connect to server %s (%s)" % [server_url, detail]
	connection_status_changed.emit("Connection failed", false)
	network_error.emit(msg)

func _on_ws_disconnected(code: int, reason: String) -> void:
	_connected = false
	_is_host = false
	var detail := reason if not reason.is_empty() else "code=%d" % code
	var msg := "Lost connection to server %s (%s)" % [server_url, detail]
	connection_status_changed.emit("Disconnected from server", false)
	network_error.emit(msg)

func _send_ws(msg: Dictionary) -> void:
	assert(_ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN, "_send_ws called when WebSocket is not open")
	var json := JSON.stringify(msg)
	var err := _ws.put_packet(json.to_utf8_buffer())
	assert(err == OK, "Failed to send WebSocket packet: %s" % err)

func _handle_ws_message(msg: Dictionary) -> void:
	assert(msg.has("type"), "Server message missing 'type' field: %s" % str(msg))
	var mtype := str(msg["type"])
	match mtype:
		"match_start":
			assert(msg.has("setup") and msg["setup"] is Dictionary, "match_start missing 'setup' Dictionary")
			var setup := _dict_to_match_setup(msg["setup"])
			latest_snapshot.clear()
			if msg.has("seat"):
				local_seat_index = int(msg["seat"])
			if msg.has("user_id"):
				local_network_user_id = str(msg["user_id"])
			elif setup.origin_mode == "server" and not setup.user_ids.has(local_network_user_id):
				assert(not setup.user_ids.is_empty(), "Server MatchSetup user_ids must not be empty")
				local_network_user_id = setup.user_ids[0]
			RoomSession.remember_setup(setup)
			match_start_received.emit(setup)
		"snapshot":
			assert(msg.has("snapshot") and msg["snapshot"] is Dictionary, "snapshot missing 'snapshot' Dictionary")
			rpc_receive_match_snapshot(msg["snapshot"])
		"pong":
			if _last_ping_sent_ms > 0:
				last_rtt_ms = maxi(Time.get_ticks_msec() - _last_ping_sent_ms, 0)
			pong_received.emit()
		"waiting_for_opponent":
			assert(msg.has("message"), "waiting_for_opponent message missing 'message' field")
			waiting_for_opponent.emit(str(msg["message"]))
		"opponent_left":
			assert(msg.has("message"), "opponent_left message missing 'message' field")
			opponent_left.emit(str(msg["message"]))
		"error":
			assert(msg.has("message"), "error message missing 'message' field")
			network_error.emit(str(msg["message"]))
		_:
			assert(false, "Unexpected server message type: %s" % mtype)

func _emit_room_synced() -> void:
	if _room != null:
		room_synced.emit(_room_to_dict(_room))

@rpc("any_peer", "call_remote", "reliable")
func rpc_request_room_state(requester_id: String, requester_name: String) -> void:
	if _is_host and _room != null:
		var sender_id := multiplayer.get_remote_sender_id()
		assert(not requester_id.is_empty(), "Requester user_id must not be empty")
		_peer_user_ids[sender_id] = requester_id
		if _room.seat_of(requester_id) == -1 and _room.state == Room.State.OPEN:
			for i in _room.seats.size():
				if _room.seats[i].kind == Seat.Kind.EMPTY:
					var seat := _room.seats[i]
					seat.kind = Seat.Kind.JOINED
					seat.user_id = requester_id
					seat.display_name = requester_name
					seat.ready = false
					seat.joined_at_msec = Time.get_ticks_msec()
					_room.changed.emit()
					break
		rpc_id(sender_id, "rpc_receive_room_state", _room_to_dict(_room))

@rpc("authority", "call_remote", "unreliable")
func rpc_host_ping(host_sent_ms: int) -> void:
	rpc_id(1, "rpc_host_pong", host_sent_ms)

@rpc("any_peer", "call_remote", "unreliable")
func rpc_host_pong(host_sent_ms: int) -> void:
	assert(_is_host, "Only host handles pong")
	var sender_id := multiplayer.get_remote_sender_id()
	_peer_rtts_ms[sender_id] = maxi(Time.get_ticks_msec() - host_sent_ms, 0)

@rpc("any_peer", "call_remote", "reliable")
func rpc_match_action(action: String, payload: Dictionary) -> void:
	assert(_is_host, "Only host handles match actions")
	var sender_id := multiplayer.get_remote_sender_id()
	match_action_received.emit(sender_id, action, payload)

@rpc("authority", "call_remote", "reliable")
func rpc_receive_match_snapshot(snapshot: Dictionary) -> void:
	latest_snapshot = snapshot
	match_snapshot_received.emit(snapshot)

@rpc("any_peer", "call_remote", "reliable")
func rpc_receive_room_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	_room = _dict_to_room(state)
	room_synced.emit(state)

@rpc("any_peer", "call_remote", "reliable")
func rpc_seat_update(seat_index: int, user_id: String, display_name: String, kind: int, p_ready: bool) -> void:
	if _room == null:
		return
	if seat_index >= 0 and seat_index < _room.seats.size():
		var seat = _room.seats[seat_index]
		seat.user_id = user_id
		seat.display_name = display_name
		seat.kind = kind
		seat.ready = p_ready
		room_synced.emit(_room_to_dict(_room))

@rpc("any_peer", "call_remote", "reliable")
func rpc_guest_ready(user_id: String, p_ready: bool) -> void:
	if _is_host and _room != null:
		var idx = _room.seat_of(user_id)
		if idx != -1:
			_room.seats[idx].ready = p_ready
			_room.changed.emit()

@rpc("any_peer", "call_remote", "reliable")
func rpc_start_match(setup_dict: Dictionary) -> void:
	var setup = _dict_to_match_setup(setup_dict)
	RoomSession.remember_setup(setup)
	match_start_received.emit(setup)

func _room_to_dict(r: Room) -> Dictionary:
	var seats_arr: Array = []
	for s in r.seats:
		seats_arr.append({
			"kind": s.kind,
			"user_id": s.user_id,
			"display_name": s.display_name,
			"ready": s.ready,
			"joined_at_msec": s.joined_at_msec,
			"invited_at_msec": s.invited_at_msec
		})
	return {
		"mode_id": r.mode_id,
		"host_id": r.host_id,
		"state": r.state,
		"seats": seats_arr,
		"is_quick_play": r.is_quick_play,
		"room_code": room_code,
		"host_address": "%s:%d" % [_host_ip, active_port],
		"network_mode": r.network_mode
	}

func _dict_to_room(d: Dictionary) -> Room:
	var seats_data: Array = d.get("seats", [])
	var mode_id: String = str(d.get("mode_id", ModeCatalog.CLASSIC))
	var count := maxi(seats_data.size(), ModeCatalog.min_players(mode_id))
	var r = Room.new(str(d.get("host_id", "")), "", mode_id, count)
	r.host_id = str(d.get("host_id", ""))
	r.state = int(d.get("state", Room.State.OPEN))
	r.is_quick_play = bool(d.get("is_quick_play", false))
	r.room_code = str(d.get("room_code", ""))
	r.host_address = str(d.get("host_address", ""))
	r.network_mode = str(d.get("network_mode", ""))
	r.seats.clear()
	for s_dict in seats_data:
		var s = Seat.new()
		s.kind = int(s_dict.get("kind", Seat.Kind.EMPTY))
		s.user_id = str(s_dict.get("user_id", ""))
		s.display_name = str(s_dict.get("display_name", ""))
		s.ready = bool(s_dict.get("ready", false))
		s.joined_at_msec = int(s_dict.get("joined_at_msec", 0))
		s.invited_at_msec = int(s_dict.get("invited_at_msec", 0))
		r.seats.append(s)
	return r

func _match_setup_to_dict(setup: MatchSetup) -> Dictionary:
	return {
		"mode_id": setup.mode_id,
		"user_ids": setup.user_ids,
		"display_names": setup.display_names,
		"is_bot": setup.is_bot,
		"bot_difficulty": setup.bot_difficulty,
		"origin_mode": setup.origin_mode,
		"network_mode": setup.network_mode,
		"room_code": setup.room_code,
		"host_address": setup.host_address
	}

func _dict_to_match_setup(d: Dictionary) -> MatchSetup:
	var ids: Array[String] = []
	var names: Array[String] = []
	var bots: Array[bool] = []
	ids.assign(d.get("user_ids", d.get("player_ids", [])))
	names.assign(d.get("display_names", d.get("player_names", [])))
	bots.assign(d.get("is_bot", []))
	var setup = MatchSetup.new(str(d.get("mode_id", ModeCatalog.CLASSIC)), ids, names, bots)
	setup.bot_difficulty = str(d.get("bot_difficulty", "hard"))
	setup.origin_mode = str(d.get("origin_mode", "friends"))
	setup.network_mode = str(d.get("network_mode", ""))
	setup.room_code = str(d.get("room_code", ""))
	setup.host_address = str(d.get("host_address", ""))
	return setup

func _on_room_found(_info: Dictionary) -> void:
	var rooms_arr = _lan_discovery.get_known_rooms()
	lan_rooms_updated.emit(rooms_arr)

func _on_room_lost(_room_code: String) -> void:
	var rooms_arr = _lan_discovery.get_known_rooms()
	lan_rooms_updated.emit(rooms_arr)