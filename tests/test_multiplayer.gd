extends SceneTree

const NetScript := preload("res://scripts/net/Net.gd")
const RoomScreenScene := preload("res://scripts/ui/room_screen.gd")


func run_test(test_name: String, test_fn: Callable) -> void:
	print("Running: " + test_name)
	await test_fn.call()
	print("  PASS")


func test_01_leave_room_safe_when_not_seated() -> void:
	var svc := LocalRoomService.new("Guest")
	var room := svc.create_room(ModeCatalog.CLASSIC, 2)
	# Simulate receiving a remote host's room state where local user is not seated
	var remote := Room.new("remote_host", "RemoteHost", ModeCatalog.CLASSIC, 2)
	room.apply_dict({
		"mode_id": remote.mode_id,
		"host_id": remote.host_id,
		"state": remote.state,
		"is_quick_play": false,
		"room_code": "ABC123",
		"host_address": "127.0.0.1:7350",
		"network_mode": "lan_host",
		"seats": [
			{"kind": Seat.Kind.HOST, "user_id": "remote_host", "display_name": "RemoteHost", "ready": true, "joined_at_msec": 0, "invited_at_msec": 0},
			{"kind": Seat.Kind.EMPTY, "user_id": "", "display_name": "", "ready": false, "joined_at_msec": 0, "invited_at_msec": 0},
		]
	})
	# Previously crashed with: assert(index != -1, "User is not in this room")
	svc.leave_room()
	assert(svc.room == null, "leave_room clears active room safely even if user was not seated")


func test_02_lan_room_allows_two_humans_to_start() -> void:
	var room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 2)
	room.network_mode = "lan_host"
	var f := Friend.new("guest_1", "Guest", Friend.Presence.ONLINE)
	room.invite("host_1", f, 0)
	room.respond_to_invite("guest_1", true, 100)
	room.set_ready("guest_1", true)
	assert(room.start_blocker() == "", "LAN room with 2 ready humans has no start blocker")


func test_03_net_serialization_roundtrip() -> void:
	var net := NetScript.new()
	net.init("u1", "Alice")
	net.room_code = "KAD42X"
	net.active_port = 7350

	var room := Room.new("u1", "Alice", ModeCatalog.CLASSIC, 3)
	room.network_mode = "lan_host"
	room.add_bot("u1", 1)
	room.add_bot("u1", 2)

	var d: Dictionary = net._room_to_dict(room)
	var restored: Room = net._dict_to_room(d)
	assert(restored.host_id == "u1", "Restored host_id matches")
	assert(restored.mode_id == ModeCatalog.CLASSIC, "Restored mode_id matches")
	assert(restored.seats.size() == 3, "Restored seat count matches")
	assert(restored.seats[2].kind == Seat.Kind.BOT, "Restored bot seat matches")
	assert(restored.room_code == "KAD42X", "Restored room_code matches")
	assert(restored.network_mode == "lan_host", "Restored network_mode matches")

	var setup := room.start("u1")
	setup.network_mode = "lan_host"
	setup.room_code = "KAD42X"
	setup.host_address = "127.0.0.1:7350"
	var sd: Dictionary = net._match_setup_to_dict(setup)
	var restored_setup: MatchSetup = net._dict_to_match_setup(sd)
	assert(restored_setup.user_ids.size() == 3, "Restored MatchSetup user_ids count matches")
	assert(restored_setup.display_names[0] == "Alice", "Restored MatchSetup display_names[0] matches")
	assert(restored_setup.is_bot[2] == true, "Restored MatchSetup is_bot[2] matches")
	assert(restored_setup.network_mode == "lan_host", "Restored MatchSetup network_mode matches")
	net.free()


func test_04_live_lan_host_and_client_handshake() -> void:
	# Create two isolated subtrees with independent MultiplayerAPIs in the same SceneTree
	var host_root := Node.new()
	host_root.name = "HostRoot"
	root.add_child(host_root)
	set_multiplayer(SceneMultiplayer.new(), host_root.get_path())

	var client_root := Node.new()
	client_root.name = "ClientRoot"
	root.add_child(client_root)
	set_multiplayer(SceneMultiplayer.new(), client_root.get_path())

	var host_net := NetScript.new()
	host_net.name = "Net"
	host_root.add_child(host_net)
	host_net.init("host_u1", "HostPlayer")

	var client_net := NetScript.new()
	client_net.name = "Net"
	client_root.add_child(client_net)
	client_net.init("guest_u2", "GuestPlayer")

	var host_room := Room.new("host_u1", "HostPlayer", ModeCatalog.CLASSIC, 2)
	var host_sync_count := 0
	host_room.changed.connect(func() -> void:
		host_sync_count += 1
		host_net.sync_room_to_peers(host_room)
	)

	var client_received_states: Array = []
	client_net.room_synced.connect(func(state: Dictionary) -> void:
		client_received_states.append(state)
	)

	var client_received_setups: Array = []
	client_net.match_start_received.connect(func(setup: MatchSetup) -> void:
		client_received_setups.append(setup)
	)

	# 1. Host starts LAN room
	host_net.host_lan_room(host_room)
	assert(host_net.is_network_active() and host_net.is_host(), "Host is active")

	# 2. Client connects to 127.0.0.1:7350
	client_net.join_lan_room("127.0.0.1", NetScript.DEFAULT_LAN_PORT)

	# Pump frames until client receives room state with itself seated
	for _i in 60:
		await process_frame
		if host_room.seat_of("guest_u2") != -1 and not client_received_states.is_empty():
			var last_state: Dictionary = client_received_states.back()
			if last_state.get("seats", []).size() == 2 and last_state["seats"][1].get("user_id", "") == "guest_u2":
				break

	assert(host_room.seat_of("guest_u2") == 1, "Host seated guest_u2 in seat 1")
	assert(not client_received_states.is_empty(), "Client received room_synced state")

	# 3. Guest sends ready = true
	client_net.send_guest_ready(true)
	for _i in 40:
		await process_frame
		if host_room.seats[1].ready:
			break

	assert(host_room.seats[1].ready, "Host marked guest_u2 as ready via RPC")
	assert(host_room.start_blocker() == "", "LAN room is ready to start with 2 humans")

	# 4. Host starts match and broadcasts MatchSetup
	var setup := host_room.start("host_u1")
	setup.network_mode = "lan_host"
	setup.room_code = host_room.room_code
	setup.host_address = host_room.host_address
	host_net.broadcast_start_match(setup)

	for _i in 40:
		await process_frame
		if not client_received_setups.is_empty():
			break

	assert(client_received_setups.size() == 1, "Client received MatchSetup exactly once")
	assert(client_received_setups[0].user_ids[0] == "host_u1", "MatchSetup player 0 is host")
	assert(client_received_setups[0].user_ids[1] == "guest_u2", "MatchSetup player 1 is guest")

	# 5. Cleanup & verify re-hosting does not duplicate signal connections
	client_net.disconnect_all()
	host_net.disconnect_all()
	var host_room2 := Room.new("host_u1", "HostPlayer", ModeCatalog.CLASSIC, 2)
	host_net.host_lan_room(host_room2)
	host_net.disconnect_all()

	host_root.queue_free()
	client_root.queue_free()
	await process_frame


func test_05_room_screen_tab_switching_no_crash() -> void:
	var net_node := root.get_node_or_null("Net")
	var created_net := false
	if net_node == null:
		net_node = NetScript.new()
		net_node.name = "Net"
		root.add_child(net_node)
		created_net = true

	if not RoomSession.is_installed():
		RoomSession.install(LocalRoomService.new("Tester"))

	var screen: Control = RoomScreenScene.new()
	root.add_child(screen)
	await process_frame

	# Switch Host -> Join -> Online -> Host -> Back
	screen._activate_mode("lan", "join")
	await process_frame
	screen._activate_mode("online", "join")
	await process_frame
	screen._activate_mode("lan", "host")
	await process_frame
	screen._on_back_pressed()
	await process_frame

	assert(RoomSession.service.room == null, "Back button leaves room cleanly")
	screen.queue_free()
	if created_net:
		net_node.queue_free()
	await process_frame


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await run_test("01. leave_room safe when user is not seated", test_01_leave_room_safe_when_not_seated)
	await run_test("02. LAN room allows 2 humans to start", test_02_lan_room_allows_two_humans_to_start)
	await run_test("03. Net Room & MatchSetup serialization roundtrip", test_03_net_serialization_roundtrip)
	await run_test("04. Live ENet LAN Host <-> Client handshake & match start", test_04_live_lan_host_and_client_handshake)
	await run_test("05. room_screen tab switching & back button", test_05_room_screen_tab_switching_no_crash)
	print("\n=== ALL MULTIPLAYER TESTS PASSED ===")
	quit()
