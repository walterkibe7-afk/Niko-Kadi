class_name ServerConnections
extends RefCounted

signal peer_opened(peer_id: int)
signal peer_closed(peer_id: int)
signal message_received(peer_id: int, data: Dictionary)

const MAX_MESSAGE_BYTES := 16 * 1024
const HELLO_TIMEOUT_MS := 5000
const MAX_UNAUTHENTICATED_CONNECTIONS := 32
const CONNECTIONS_PER_MATCH := 4
const TOKEN_REFILL_PER_SECOND := 30.0
const TOKEN_BUCKET_BURST := 60.0
const KICK_FLUSH_GRACE_MS := 100

const DEFAULT_REJECT_CODE := 1008
const DEFAULT_REJECT_REASON := "Match already in progress"

var _tcp_server: TCPServer = null
var _pending_peers: Dictionary = {}  # peer_id -> WebSocketPeer
var _clients: Dictionary = {}  # peer_id -> WebSocketPeer
var _closing_peers: Dictionary = {}  # peer_id -> { "peer", "deadline_ms", "code", "reason" }
var _peer_counter: int = 1

# Managed-only state. These remain inert in standalone mode.
var _managed: bool = false
var _max_matches: int = 0
var _accepted_ms: Dictionary = {}  # peer_id -> tick time the TCP connection was accepted
var _admitted: Dictionary = {}  # peer_id -> true
var _buckets: Dictionary = {}  # peer_id -> { "tokens": float, "last_ms": int }


func listen(port: int) -> Error:
	_tcp_server = TCPServer.new()
	return _tcp_server.listen(port)


# Enables transport limits for managed mode only.
func enable_managed_limits(max_matches: int) -> void:
	_managed = true
	_max_matches = max_matches


func has_peer(peer_id: int) -> bool:
	return _clients.has(peer_id)


func peer_count() -> int:
	return _clients.size()


func is_admitted(peer_id: int) -> bool:
	return _admitted.has(peer_id)


func mark_admitted(peer_id: int) -> void:
	if not _clients.has(peer_id):
		return
	_admitted[peer_id] = true
	_accepted_ms.erase(peer_id)


func poll() -> void:
	var now_ms := Time.get_ticks_msec()

	if _tcp_server != null:
		while _tcp_server.is_connection_available():
			var tcp_peer := _tcp_server.take_connection()
			if tcp_peer != null:
				if _managed and not _can_accept_managed():
					tcp_peer.disconnect_from_host()
					continue
				var ws_peer := WebSocketPeer.new()
				var err := ws_peer.accept_stream(tcp_peer)
				if err == OK:
					var peer_id := _peer_counter
					_peer_counter += 1
					_pending_peers[peer_id] = ws_peer
					if _managed:
						_accepted_ms[peer_id] = now_ms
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
			_accepted_ms.erase(peer_id)
		elif _managed and now_ms - int(_accepted_ms.get(peer_id, now_ms)) >= HELLO_TIMEOUT_MS:
			peer.close(1008, "Hello timeout")
			_pending_peers.erase(peer_id)
			_accepted_ms.erase(peer_id)

	for peer_id in _clients.keys():
		var peer: WebSocketPeer = _clients.get(peer_id)
		if peer == null:
			continue
		peer.poll()
		var state := peer.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			if _managed and not _admitted.has(peer_id) \
					and now_ms - int(_accepted_ms.get(peer_id, now_ms)) >= HELLO_TIMEOUT_MS:
				kick(peer_id, 1008, "Hello timeout")
				continue
			while peer.get_available_packet_count() > 0:
				var packet := peer.get_packet()
				if _managed:
					if packet.size() > MAX_MESSAGE_BYTES:
						kick(peer_id, 1009, "Message too large")
						break
					if not _take_token(peer_id, now_ms):
						kick(peer_id, 1008, "Rate limit exceeded")
						break
				var text := packet.get_string_from_utf8()
				if _managed:
					var json := JSON.new()
					var parse_result := json.parse(text)
					if parse_result == OK and json.data is Dictionary:
						message_received.emit(peer_id, json.data)
					elif not _admitted.has(peer_id):
						kick(peer_id, 1008, "Malformed message")
						break
				else:
					var data = JSON.parse_string(text)
					if data is Dictionary:
						message_received.emit(peer_id, data)
				if _managed and not _clients.has(peer_id):
					break
		elif state == WebSocketPeer.STATE_CLOSED:
			_handle_disconnect(peer_id)

	for peer_id in _closing_peers.keys():
		var entry: Dictionary = _closing_peers[peer_id]
		var peer: WebSocketPeer = entry["peer"]
		peer.poll()
		var state := peer.get_ready_state()
		if state == WebSocketPeer.STATE_CLOSED:
			_closing_peers.erase(peer_id)
		elif Time.get_ticks_msec() >= int(entry["deadline_ms"]) \
				or (
					Time.get_ticks_msec() >= int(entry["close_after_ms"])
					and peer.get_current_outbound_buffered_amount() == 0
				):
			peer.close(int(entry["code"]), str(entry["reason"]))
			_closing_peers.erase(peer_id)


func send(peer_id: int, msg: Dictionary) -> void:
	var peer = _clients.get(peer_id)
	if peer == null or peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var json = JSON.stringify(msg)
	peer.put_packet(json.to_utf8_buffer())


func send_error(peer_id: int, message: String) -> void:
	send(peer_id, {
		"type": "error",
		"message": message
	})


# Hands the peer to the closing queue so queued outbound data (e.g. an error
# message) can flush before the socket is closed with code 1008.
func reject(
	peer_id: int,
	code: int = DEFAULT_REJECT_CODE,
	reason: String = DEFAULT_REJECT_REASON
) -> void:
	var peer = _clients.get(peer_id)
	if peer == null:
		return
	_closing_peers[peer_id] = {
		"peer": peer,
		"deadline_ms": Time.get_ticks_msec() + 500,
		"close_after_ms": Time.get_ticks_msec(),
		"code": code,
		"reason": reason
	}
	_forget(peer_id)


func kick(peer_id: int, code: int, reason: String) -> void:
	var peer = _clients.get(peer_id)
	if peer == null:
		return
	_closing_peers[peer_id] = {
		"peer": peer,
		"deadline_ms": Time.get_ticks_msec() + 500,
		"close_after_ms": Time.get_ticks_msec() + KICK_FLUSH_GRACE_MS,
		"code": code,
		"reason": reason
	}
	_forget(peer_id)
	peer_closed.emit(peer_id)


func _can_accept_managed() -> bool:
	var total := _pending_peers.size() + _clients.size()
	var unauthenticated := total - _admitted.size()
	if unauthenticated >= MAX_UNAUTHENTICATED_CONNECTIONS:
		return false
	return total < CONNECTIONS_PER_MATCH * _max_matches + MAX_UNAUTHENTICATED_CONNECTIONS


func _take_token(peer_id: int, now_ms: int) -> bool:
	var bucket: Dictionary = _buckets.get(peer_id, {})
	if bucket.is_empty():
		bucket = {"tokens": TOKEN_BUCKET_BURST, "last_ms": now_ms}
	var elapsed := maxi(now_ms - int(bucket["last_ms"]), 0)
	var tokens := minf(
		TOKEN_BUCKET_BURST,
		float(bucket["tokens"]) + float(elapsed) * TOKEN_REFILL_PER_SECOND / 1000.0
	)
	bucket["last_ms"] = now_ms
	if tokens < 1.0:
		bucket["tokens"] = tokens
		_buckets[peer_id] = bucket
		return false
	bucket["tokens"] = tokens - 1.0
	_buckets[peer_id] = bucket
	return true


func _forget(peer_id: int) -> void:
	_clients.erase(peer_id)
	_admitted.erase(peer_id)
	_accepted_ms.erase(peer_id)
	_buckets.erase(peer_id)


func _on_client_connected(peer_id: int, peer: WebSocketPeer) -> void:
	_clients[peer_id] = peer
	if _managed:
		_buckets[peer_id] = {"tokens": TOKEN_BUCKET_BURST, "last_ms": Time.get_ticks_msec()}
	peer_opened.emit(peer_id)


func _handle_disconnect(peer_id: int) -> void:
	_forget(peer_id)
	peer_closed.emit(peer_id)
