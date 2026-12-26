extends SceneTree

const NetScript := preload("res://scripts/net/Net.gd")
const RoomScreenScript := preload("res://scripts/ui/room_screen.gd")
const TIMEOUT_MS := 10000


func _wait_until(pred: Callable, timeout_ms: int) -> bool:
	var start_ms := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start_ms < timeout_ms:
		if pred.call():
			return true
		await process_frame
	return pred.call()


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var root := get_root()
	var host_net: Node = root.get_node_or_null("Net")
	assert(host_net != null, "Net autoload must exist")

	if not RoomSession.is_installed():
		RoomSession.install(LocalRoomService.new("UI Tester"))
	RoomSession.preferred_lobby_transport = "online"
	RoomSession.preferred_lobby_role = "host"

	var screen: Control = RoomScreenScript.new()
	root.add_child(screen)
	await process_frame

	var host_setups: Array = []
	screen.match_requested.connect(func(setup: MatchSetup) -> void:
		host_setups.append(setup)
	)

	if not await _wait_until(func() -> bool:
		return screen._room != null and screen._room.room_code.length() == 6
	, TIMEOUT_MS):
		push_error("FAIL: room screen did not receive a server room code")
		quit(1)
		return
	var code: String = screen._room.room_code
	print("PASS: Room screen hosted online room %s (status: %s)" % [code, screen._status_message])

	var guest := NetScript.new()
	guest.name = "GuestNet"
	guest.server_url = host_net.server_url
	guest.init("ui_guest", "UI Guest")
	root.add_child(guest)

	var guest_setups: Array = []
	var guest_rooms: Array = []
	guest.match_start_received.connect(func(setup: MatchSetup) -> void:
		guest_setups.append(setup)
	)
	guest.room_synced.connect(func(room_dict: Dictionary) -> void:
		guest_rooms.append(room_dict)
	)

	guest.join_online_room(code)
	if not await _wait_until(func() -> bool:
		return screen._room.seats.size() == 2 \
			and screen._room.seat_of("ui_guest") == 1 \
			and not guest_rooms.is_empty()
	, TIMEOUT_MS):
		push_error("FAIL: guest did not join the room screen's room")
		quit(1)
		return
	print("PASS: Guest joined via room code; host screen now shows 2 seats at index 1")

	if screen._room.start_blocker() != "":
		push_error("FAIL: host start blocked: %s" % screen._room.start_blocker())
		quit(1)
		return
	print("PASS: Host start button is unblocked with the guest ready")

	screen._on_start_pressed()
	if not await _wait_until(func() -> bool:
		return not host_setups.is_empty() and not guest_setups.is_empty()
	, TIMEOUT_MS):
		push_error("FAIL: match_start did not reach both the room screen and guest")
		quit(1)
		return

	var host_setup: MatchSetup = host_setups.back()
	var guest_setup: MatchSetup = guest_setups.back()
	assert(host_setup.room_code == code, "Host setup room_code mismatch")
	assert(guest_setup.room_code == code, "Guest setup room_code mismatch")
	assert(host_setup.origin_mode == "friends", "Host setup origin_mode must be friends")
	assert(guest_setup.origin_mode == "friends", "Guest setup origin_mode must be friends")
	assert(host_setup.network_mode == "online_server", "Host setup network_mode must be online_server")
	assert(guest_setup.network_mode == "online_server", "Guest setup network_mode must be online_server")
	assert(host_net.local_seat_index == 0, "Host should be seat 0")
	assert(guest.local_seat_index == 1, "Guest should be seat 1")
	assert(screen._room.state == Room.State.IN_GAME, "Host room should be IN_GAME after match_start")
	print("PASS: Room screen Start produced a server match for both clients (seats 0/1)")

	screen._on_back_pressed()
	guest.disconnect_all()
	guest.queue_free()
	screen.queue_free()
	await process_frame
	await process_frame

	# --- Phase 2: guest room screen joins a raw host's room ---
	var raw_host := NetScript.new()
	raw_host.name = "RawHostNet"
	raw_host.server_url = host_net.server_url
	raw_host.init("ui_host_2", "UI Host 2")
	root.add_child(raw_host)

	var raw_host_rooms: Array = []
	raw_host.room_synced.connect(func(room_dict: Dictionary) -> void:
		raw_host_rooms.append(room_dict)
	)
	raw_host.host_online_room("classic", 2)
	if not await _wait_until(func() -> bool:
		return not raw_host_rooms.is_empty() and str(raw_host.room_code).length() == 6
	, TIMEOUT_MS):
		push_error("FAIL: raw host did not create a room for the guest-screen phase")
		quit(1)
		return
	var guest_code: String = raw_host.room_code
	print("PASS: Raw host created room %s for guest-screen phase" % guest_code)

	RoomSession.preferred_lobby_transport = "online"
	RoomSession.preferred_lobby_role = "join"
	var guest_screen: Control = RoomScreenScript.new()
	root.add_child(guest_screen)
	await process_frame

	var guest_screen_setups: Array = []
	guest_screen.match_requested.connect(func(setup: MatchSetup) -> void:
		guest_screen_setups.append(setup)
	)
	guest_screen._code_input.text = guest_code
	guest_screen._on_join_online_code_pressed()

	if not await _wait_until(func() -> bool:
		return guest_screen._joined_as_guest \
			and guest_screen._room != null \
			and guest_screen._room.seats.size() == 2 \
			and guest_screen._room.seat_of(host_net.local_network_user_id) == 1
	, TIMEOUT_MS):
		push_error("FAIL: guest room screen did not join/seat via the room code")
		quit(1)
		return
	print("PASS: Guest room screen joined room %s and showed seat index 1" % guest_code)

	raw_host.request_online_start()
	if not await _wait_until(func() -> bool:
		return not guest_screen_setups.is_empty()
	, TIMEOUT_MS):
		push_error("FAIL: guest room screen did not receive match_start")
		quit(1)
		return

	var guest_screen_setup: MatchSetup = guest_screen_setups.back()
	assert(guest_screen_setup.room_code == guest_code, "Guest screen setup room_code mismatch")
	assert(guest_screen_setup.origin_mode == "friends", "Guest screen setup origin_mode must be friends")
	assert(guest_screen_setup.network_mode == "online_server", "Guest screen setup network_mode must be online_server")
	assert(host_net.local_seat_index == 1, "Guest screen client should be seat 1")
	assert(guest_screen._joined_as_guest, "Guest screen should still be marked as guest")
	print("PASS: Guest room screen Start wait produced a server match at seat 1")

	guest_screen._on_back_pressed()
	raw_host.disconnect_all()
	raw_host.queue_free()
	guest_screen.queue_free()
	await process_frame

	print("ALL ROOM SCREEN FRIEND ROOM CHECKS PASSED")
	quit(0)
