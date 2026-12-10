extends SceneTree

const ServerConfig := preload("res://scripts/net/ServerConfig.gd")


class MockNet extends Node:
	signal connection_status_changed(status_text: String, is_connected: bool)
	signal waiting_for_opponent(message: String)
	signal match_start_received(setup: MatchSetup)
	signal network_error(message: String)

	var server_url: String = ""
	var connect_called: bool = false

	func connect_online() -> void:
		connect_called = true

	func disconnect_all() -> void:
		pass


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var real_net := root.get_node("Net")
	root.remove_child(real_net)
	real_net.free()
	var mock_net := MockNet.new()
	mock_net.name = "Net"
	root.add_child(mock_net)

	var screen := OnlineWaitScreen.new()
	root.add_child(screen)
	await process_frame

	assert(mock_net.server_url == ServerConfig.SERVER_URL, "Online screen uses the configured server URL")
	assert(mock_net.connect_called, "Online screen starts the connection")
	assert(screen._status_label.text == "Connecting...", "Online screen begins with a connecting status")

	mock_net.waiting_for_opponent.emit("Waiting for another player...")
	assert(screen._status_label.text == "Waiting for another player...", "Waiting message is shown")

	var setup := MatchSetup.new("classic", ["player-1", "player-2"], ["Player 1", "Player 2"], [false, false])
	var received := [0]
	screen.match_requested.connect(func(received_setup: MatchSetup) -> void:
		assert(received_setup == setup, "Match setup is forwarded")
		received[0] += 1
	)
	mock_net.match_start_received.emit(setup)
	assert(received[0] == 1, "Match start is emitted once")

	mock_net.connection_status_changed.emit("Connection failed", false)
	assert(screen._status_label.text == "Connection failed", "Failed connection is shown")
	assert(screen._back_button.text == "‹ Back", "Failed connection changes Cancel to Back")

	mock_net.network_error.emit("Server unavailable")
	assert(screen._status_label.text == "Server unavailable", "Network error is shown")
	assert(screen._back_button.text == "‹ Back", "Cancel is replaced with Back")

	var waiting_handler := Callable(screen, "_on_waiting_for_opponent")
	screen.queue_free()
	await process_frame
	assert(not mock_net.waiting_for_opponent.is_connected(waiting_handler), "Online screen disconnects its signals")
	mock_net.queue_free()
	await process_frame
	print("PASS: online wait status, match handoff, and network error")
	quit()
