extends SceneTree

const SERVER_URL := "ws://localhost:8080"
const TIMEOUT_MS := 10000

func _init() -> void:
	var ws := WebSocketPeer.new()
	var err := ws.connect_to_url(SERVER_URL)
	assert(err == OK, "Failed to initiate WebSocket connection to %s: %s" % [SERVER_URL, err])
	if err != OK:
		quit(1)
		return

	var start_ms := Time.get_ticks_msec()
	var ping_sent := false
	var got_pong := false

	while Time.get_ticks_msec() - start_ms < TIMEOUT_MS:
		ws.poll()
		var state := ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			if not ping_sent:
				var ping_json := JSON.stringify({"type": "ping"})
				var send_err := ws.put_packet(ping_json.to_utf8_buffer())
				assert(send_err == OK, "Failed to send ping: %s" % send_err)
				print("Sent ping to %s" % SERVER_URL)
				ping_sent = true

			while ws.get_available_packet_count() > 0:
				var text := ws.get_packet().get_string_from_utf8()
				print("Received: %s" % text)
				var data = JSON.parse_string(text)
				if data is Dictionary and data.get("type", "") == "pong":
					got_pong = true
					break
			if got_pong:
				break
		elif state == WebSocketPeer.STATE_CLOSED:
			var code := ws.get_close_code()
			var reason := ws.get_close_reason()
			assert(false, "WebSocket closed unexpectedly: code=%d reason=%s" % [code, reason])
			quit(1)
			return

		OS.delay_msec(10)

	assert(ping_sent, "Timed out before WebSocket connection opened")
	assert(got_pong, "Timed out waiting for pong reply from %s" % SERVER_URL)
	if not got_pong:
		quit(1)
		return

	ws.close()
	print("PASS: Received pong reply from %s" % SERVER_URL)
	quit(0)
