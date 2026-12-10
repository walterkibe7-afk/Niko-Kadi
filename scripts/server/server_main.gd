class_name ServerMain
extends Node

signal client_connected(peer_id: int)
signal client_disconnected(peer_id: int)

const TICK_INTERVAL_MS = 16

var _tcp_server: TCPServer = null
var _pending_peers: Dictionary = {}  # peer_id -> WebSocketPeer
var _clients: Dictionary = {}  # peer_id -> WebSocketPeer
var _closing_peers: Dictionary = {}  # peer_id -> { "peer": WebSocketPeer, "deadline_ms": int }
var _peer_counter: int = 1
var _target_players: int = 2
var _host: LanMatchHost = null
var _game_mode: GameMode = null
var _tick_timer: int = 0
var _now_ms: int = 0

func _ready() -> void:
	var port_str := OS.get_environment("PORT")
	assert(not port_str.is_empty(), "PORT environment variable must be set")
	if port_str.is_empty():
		OS.crash("PORT environment variable must be set")
	
	var port := int(port_str)
	assert(port > 0 and port <= 65535, "PORT must be a valid port (1-65535), got: %s" % port_str)
	if port <= 0 or port > 65535:
		OS.crash("PORT must be a valid port (1-65535), got: %s" % port_str)

	var pc_str := OS.get_environment("PLAYER_COUNT")
	if not pc_str.is_empty():
		assert(pc_str.is_valid_int(), "PLAYER_COUNT must be an integer (2-4), got: %s" % pc_str)
		if not pc_str.is_valid_int():
			OS.crash("PLAYER_COUNT must be an integer (2-4), got: %s" % pc_str)
		_target_players = int(pc_str)
		assert(_target_players >= 2 and _target_players <= 4, "PLAYER_COUNT must be 2-4, got: %d" % _target_players)
		if _target_players < 2 or _target_players > 4:
			OS.crash("PLAYER_COUNT must be 2-4, got: %d" % _target_players)
	
	_setup_websocket_server(port)
	
	set_process_mode(Node.PROCESS_MODE_ALWAYS)
	print("Kadi server started on port %d (debug=%s, players=%d), waiting for %d clients" % [port, OS.is_debug_build(), _target_players, _target_players])

func _setup_websocket_server(port: int) -> void:
	_tcp_server = TCPServer.new()
	var err := _tcp_server.listen(port)
	assert(err == OK, "Failed to start TCP/WebSocket server on port %d: %s" % [port, err])
	if err != OK:
		OS.crash("Failed to start TCP/WebSocket server on port %d: %s" % [port, err])
	
	print("WebSocket server listening on port %d (TCPServer + WebSocketPeer)" % port)

func _start_match() -> void:
	assert(_host == null, "_start_match called while match already active")
	assert(_clients.size() == _target_players, "_start_match requires %d clients, got %d" % [_target_players, _clients.size()])
	var pids: Array = _clients.keys()
	pids.sort()
	_game_mode = ModeCatalog.create("classic", _target_players)
	var peer_to_player := {}
	for i in _target_players:
		peer_to_player[int(pids[i])] = i
	_now_ms = Time.get_ticks_msec()
	_tick_timer = 0
	_host = LanMatchHost.new(_game_mode, _target_players, peer_to_player, _now_ms)
	print("Match initialized: classic %d-player (peers=%s, now_ms=%d)" % [_target_players, str(pids), _now_ms])
	for pid in pids:
		_send_match_start(int(pid))
		_send_snapshot_to(int(pid))


func _reset_to_waiting() -> void:
	_host = null
	_game_mode = null
	_tick_timer = 0
	print("Server returned to waiting state")

func _process(_delta: float) -> void:
	_poll_network()
	
	_now_ms = Time.get_ticks_msec()
	_tick_timer += int(_delta * 1000)
	
	while _tick_timer >= TICK_INTERVAL_MS:
		_tick()
		_tick_timer -= TICK_INTERVAL_MS

func _poll_network() -> void:
	if _tcp_server != null:
		while _tcp_server.is_connection_available():
			var tcp_peer := _tcp_server.take_connection()
			if tcp_peer != null:
				var ws_peer := WebSocketPeer.new()
				var err := ws_peer.accept_stream(tcp_peer)
				if err == OK:
					var peer_id := _peer_counter
					_peer_counter += 1
					_pending_peers[peer_id] = ws_peer
				else:
					push_error("Failed to accept WebSocket stream: %s" % err)
	
	for peer_id in _pending_peers.keys():
		var peer: WebSocketPeer = _pending_peers[peer_id]
		peer.poll()
		var state := peer.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			_pending_peers.erase(peer_id)
			_on_client_connected(peer_id, peer)
		elif state == WebSocketPeer.STATE_CLOSED:
			_pending_peers.erase(peer_id)
	
	for peer_id in _clients.keys():
		var peer: WebSocketPeer = _clients.get(peer_id)
		if peer == null:
			continue
		peer.poll()
		var state := peer.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			while peer.get_available_packet_count() > 0:
				var packet := peer.get_packet()
				var text := packet.get_string_from_utf8()
				var data = JSON.parse_string(text)
				if data is Dictionary:
					_handle_client_message(peer_id, data)
		elif state == WebSocketPeer.STATE_CLOSED:
			_handle_disconnect(peer_id)
	
	for peer_id in _closing_peers.keys():
		var entry: Dictionary = _closing_peers[peer_id]
		var peer: WebSocketPeer = entry["peer"]
		peer.poll()
		var state := peer.get_ready_state()
		if state == WebSocketPeer.STATE_CLOSED:
			_closing_peers.erase(peer_id)
		elif peer.get_current_outbound_buffered_amount() == 0 or Time.get_ticks_msec() >= int(entry["deadline_ms"]):
			peer.close(1008, "Match already in progress")
			_closing_peers.erase(peer_id)

func _tick() -> void:
	if _host == null:
		return
	
	var changed := _host.tick(_now_ms)
	if changed:
		_broadcast_snapshots()

func _on_client_connected(peer_id: int, peer: WebSocketPeer) -> void:
	if _host != null or _clients.size() >= _target_players:
		print("Rejecting extra client peer_id=%d (match active or room full)" % peer_id)
		var err_json := JSON.stringify({
			"type": "error",
			"message": "Match already in progress: server full"
		})
		peer.put_packet(err_json.to_utf8_buffer())
		peer.poll()
		_closing_peers[peer_id] = {
			"peer": peer,
			"deadline_ms": Time.get_ticks_msec() + 500
		}
		return

	_clients[peer_id] = peer
	client_connected.emit(peer_id)
	print("Client connected: peer_id=%d (connected=%d/%d)" % [peer_id, _clients.size(), _target_players])
	
	if _clients.size() < _target_players:
		var msg := "Waiting for opponent to join..." if _target_players == 2 else "Waiting for opponents (%d/%d players connected)..." % [_clients.size(), _target_players]
		for pid in _clients:
			_send_to_peer(int(pid), {
				"type": "waiting_for_opponent",
				"message": msg
			})
	elif _clients.size() == _target_players:
		_start_match()
	else:
		assert(false, "Unexpected _clients.size()=%d in _on_client_connected" % _clients.size())

func _handle_disconnect(peer_id: int) -> void:
	if _clients.has(peer_id):
		_clients.erase(peer_id)
	
	client_disconnected.emit(peer_id)
	print("Client disconnected: peer_id=%d (remaining=%d)" % [peer_id, _clients.size()])
	
	if _host != null:
		if _host.game.is_game_over() == 0:
			_host.handle_disconnect(peer_id, _now_ms)
		if _host.game.is_game_over() == 0 and _clients.size() >= 2:
			_broadcast_snapshots()
		else:
			if _clients.size() == 1:
				var remaining_peer_id := int(_clients.keys()[0])
				_send_to_peer(remaining_peer_id, {
					"type": "opponent_left",
					"message": "Opponent disconnected. Match ended."
				})
			_reset_to_waiting()
	elif _clients.is_empty():
		_reset_to_waiting()
	else:
		var msg := "Waiting for opponent to join..." if _target_players == 2 else "Waiting for opponents (%d/%d players connected)..." % [_clients.size(), _target_players]
		for pid in _clients:
			_send_to_peer(int(pid), {
				"type": "waiting_for_opponent",
				"message": msg
			})

func _handle_client_message(peer_id: int, data: Dictionary) -> void:
	var msg_type = data.get("type", "")
	
	match msg_type:
		"action":
			var action = str(data.get("action", ""))
			var payload = data.get("payload")
			var lag_credit = int(data.get("lag_credit_ms", 0))
			if _host == null:
				_send_to_peer(peer_id, {
					"type": "error",
					"message": "Action '%s' rejected: match has not started" % action
				})
				return
			var validation_error := _host.validate_action(peer_id, action, payload)
			if not validation_error.is_empty():
				_send_to_peer(peer_id, {
					"type": "error",
					"message": validation_error
				})
				return
			_host.handle_action(peer_id, action, payload, _now_ms, lag_credit)
			_broadcast_snapshots()
		"ping":
			_send_pong(peer_id)
		_:
			push_warning("Unknown message type from peer %d: %s" % [peer_id, msg_type])
			_send_to_peer(peer_id, {
				"type": "error",
				"message": "Unknown message type: %s" % str(msg_type)
			})

func _send_match_start(peer_id: int) -> void:
	assert(_host != null, "_send_match_start requires active _host")
	var peer = _clients.get(peer_id)
	if peer == null:
		return
	
	var user_ids: Array[String] = []
	var display_names: Array[String] = []
	var is_bot: Array[bool] = []
	for i in _target_players:
		user_ids.append("server_player_%d" % i)
		display_names.append("Player %d" % (i + 1))
		is_bot.append(false)
	
	var setup = MatchSetup.new(
		"classic",
		user_ids,
		display_names,
		is_bot
	)
	setup.network_mode = "lan_host"
	setup.origin_mode = "server"
	
	var seat := _host.player_for_peer(peer_id)
	var msg = {
		"type": "match_start",
		"seat": seat,
		"user_id": setup.user_ids[seat],
		"setup": _match_setup_to_dict(setup)
	}
	_send_to_peer(peer_id, msg)

func _send_snapshot_to(peer_id: int) -> void:
	if _host == null:
		return
	var snap = _host.build_snapshot_for(_host.player_for_peer(peer_id), _now_ms)
	_send_to_peer(peer_id, {
		"type": "snapshot",
		"snapshot": snap
	})

func _broadcast_snapshots() -> void:
	if _host == null:
		return
	
	for peer_id in _clients:
		_send_snapshot_to(peer_id)

func _send_pong(peer_id: int) -> void:
	var msg = {"type": "pong"}
	_send_to_peer(peer_id, msg)

func _send_to_peer(peer_id: int, msg: Dictionary) -> void:
	var peer = _clients.get(peer_id)
	if peer == null or peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var json = JSON.stringify(msg)
	peer.put_packet(json.to_utf8_buffer())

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