extends SceneTree

const ScriptErrorCounter := preload("res://tests/script_error_counter.gd")

var _errors := ScriptErrorCounter.new()
var _failed: Array[String] = []


func run_test(name: String, test_fn: Callable) -> void:
	print("Running: " + name)
	var errors_before: int = _errors.count
	test_fn.call()
	if _errors.count == errors_before:
		print("  PASS")
	else:
		_failed.append(name)
		print("  FAIL")


func test_01_new_room_and_configure_shrink_grow() -> void:
	var room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 2)
	assert(room.seats.size() == 2, "New room has 2 seats")
	assert(room.seats[0].kind == Seat.Kind.HOST and room.seats[0].ready, "Seat 0 is HOST and ready")
	assert(room.seats[1].kind == Seat.Kind.EMPTY, "Seat 1 is EMPTY")

	room.configure("host_1", ModeCatalog.CLASSIC, 4)
	assert(room.player_count() == 4, "configure grows to 4 seats")
	for i in range(1, 4):
		assert(room.seats[i].kind == Seat.Kind.EMPTY, "New trailing seats are EMPTY")

	room.configure("host_1", ModeCatalog.CLASSIC, 2)
	assert(room.player_count() == 2, "configure shrinks back to 2 seats when trailing seats empty")


func test_02_invite_accept_and_ready() -> void:
	var room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 2)
	var amani := Friend.new("amani", "Amani", Friend.Presence.ONLINE)
	room.invite("host_1", amani, 1_000)
	assert(room.seats[1].kind == Seat.Kind.INVITED, "Seat 1 is INVITED")
	assert(room.start_blocker() == "Waiting for invited players to answer", "Pending invite blocks start")

	room.respond_to_invite("amani", true, 2_000)
	assert(room.seats[1].kind == Seat.Kind.JOINED and not room.seats[1].ready, "Accept gives JOINED and not ready")
	assert(room.start_blocker() == "Waiting for players to ready up", "Unready guest blocks start")

	room.set_ready("amani", true)
	assert(room.seats[1].ready, "set_ready marks guest ready")


func test_03_decline_and_expire_invites() -> void:
	var room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 3)
	var f1 := Friend.new("baraka", "Baraka", Friend.Presence.ONLINE)
	room.invite("host_1", f1, 500)
	room.respond_to_invite("baraka", false, 1_200)
	assert(room.seats[1].kind == Seat.Kind.EMPTY, "Decline frees the seat")

	var f2 := Friend.new("zawadi", "Zawadi", Friend.Presence.ONLINE)
	room.invite("host_1", f2, 10_000)
	room.expire_invites(10_000 + Room.INVITE_TTL_MSEC - 1)
	assert(room.seats[1].kind == Seat.Kind.INVITED, "Invite remains 1ms before TTL")
	room.expire_invites(10_000 + Room.INVITE_TTL_MSEC)
	assert(room.seats[1].kind == Seat.Kind.EMPTY, "Invite expires cleanly at TTL")


func test_04_configure_resets_guest_ready() -> void:
	var room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 2)
	var amani := Friend.new("amani", "Amani", Friend.Presence.ONLINE)
	room.invite("host_1", amani, 0)
	room.respond_to_invite("amani", true, 1_000)
	room.set_ready("amani", true)
	assert(room.seats[1].ready, "Guest is ready before configure")

	room.configure("host_1", ModeCatalog.CLASSIC, 3)
	assert(not room.seats[1].ready, "configure resets joined guest ready flag")


func test_05_fill_empty_with_bots_and_start() -> void:
	var room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 4)
	room.fill_empty_with_bots("host_1")
	assert(room.start_blocker() == "", "Full bot room has no start blocker")
	var setup := room.start("host_1")
	assert(setup.player_count == 4, "Setup preserves 4-player count")
	assert(setup.user_ids[0] == "host_1", "Player 0 is host")
	assert(not setup.is_bot[0] and setup.is_bot[1] and setup.is_bot[2] and setup.is_bot[3], "Bots flagged on seats 1..3")


func test_06_two_humans_can_start_with_online_available() -> void:
	var room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 3)
	var amani := Friend.new("amani", "Amani", Friend.Presence.ONLINE)
	room.invite("host_1", amani, 0)
	room.respond_to_invite("amani", true, 500)
	room.fill_empty_with_bots("host_1")
	room.set_ready("amani", false)
	assert(room.start_blocker() == "Waiting for players to ready up", "An unready friend blocks the start")
	room.set_ready("amani", true)
	assert(room.start_blocker() == "", "2+ humans can start now that online play is available")


func test_07_host_leave_transfers_or_closes() -> void:
	var room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 3)
	var amani := Friend.new("amani", "Amani", Friend.Presence.ONLINE)
	var zawadi := Friend.new("zawadi", "Zawadi", Friend.Presence.ONLINE)
	room.invite("host_1", amani, 0)
	room.respond_to_invite("amani", true, 500)
	room.invite("host_1", zawadi, 600)
	room.leave("host_1")
	assert(room.state == Room.State.OPEN, "Room stays open with guest")
	assert(room.host_id == "amani" and room.seats[1].kind == Seat.Kind.HOST and room.seats[1].ready, "Joined guest becomes host")
	assert(room.seats[2].kind == Seat.Kind.EMPTY, "Pending invites from old host are cleared")

	var solo_room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 2)
	solo_room.leave("host_1")
	assert(solo_room.state == Room.State.CLOSED, "Solo room closes when host leaves")


func test_08_rotation_keeps_turn_order_after_host_transfer() -> void:
	var room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 3)
	var amani := Friend.new("amani", "Amani", Friend.Presence.ONLINE)
	room.invite("host_1", amani, 0)
	room.respond_to_invite("amani", true, 100)
	room.leave("host_1")  # seat 0 EMPTY, seat 1 HOST (amani), seat 2 EMPTY
	room.fill_empty_with_bots("amani")
	var setup := room.start("amani")
	assert(setup.user_ids[0] == "amani", "New host is rotated to setup index 0")
	assert(setup.user_ids[1] == "bot_2" and setup.user_ids[2] == "bot_0", "Turn order preserved around seats")


func test_09_finish_match_resets_for_rematch() -> void:
	var room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 2)
	room.fill_empty_with_bots("host_1")
	room.start("host_1")
	assert(room.state == Room.State.IN_GAME, "Room enters IN_GAME")
	room.finish_match()
	assert(room.state == Room.State.OPEN, "finish_match reopens room")
	assert(room.seats[0].ready, "Host stays ready")


func test_10_remove_guest_add_bot_remove_bot() -> void:
	var room := Room.new("host_1", "Host", ModeCatalog.CLASSIC, 3)
	var zawadi := Friend.new("zawadi", "Zawadi", Friend.Presence.ONLINE)
	room.invite("host_1", zawadi, 0)
	room.remove_guest("host_1", "zawadi")
	assert(room.seats[1].kind == Seat.Kind.EMPTY, "remove_guest cancels pending invite")

	room.add_bot("host_1", 2)
	assert(room.seats[2].kind == Seat.Kind.BOT, "add_bot fills empty seat")
	room.remove_bot("host_1", 2)
	assert(room.seats[2].kind == Seat.Kind.EMPTY, "remove_bot clears bot seat")


func test_11_mode_catalog_call_scope() -> void:
	var mode_2 := ModeCatalog.create(ModeCatalog.CLASSIC, 2)
	var mode_4 := ModeCatalog.create(ModeCatalog.CLASSIC, 4)
	assert(mode_2.rules.call_scope == RuleSet.CallScope.NEXT_PLAYER, "2-player Classic uses NEXT_PLAYER call_scope")
	assert(mode_4.rules.call_scope == RuleSet.CallScope.ALL_PLAYERS, "4-player Classic uses ALL_PLAYERS call_scope")


func test_12_local_room_service_simulation_with_fixed_clock() -> void:
	var svc := LocalRoomService.new("Host")
	var solo := svc.create_solo(ModeCatalog.CLASSIC, 4)
	assert(solo.player_count == 4 and solo.is_bot[1] and solo.is_bot[2] and solo.is_bot[3], "create_solo creates 3 bots")

	var room := svc.create_room(ModeCatalog.CLASSIC, 4)
	svc.invite(room, "amani", 0)
	svc.tick(1_500)
	assert(room.seats[1].kind == Seat.Kind.JOINED and not room.seats[1].ready, "Amani joins at 1500ms")
	svc.tick(2_500)
	assert(room.seats[1].ready, "Amani is ready at 2500ms")

	svc.invite(room, "baraka", 3_000)
	svc.tick(4_500)
	assert(room.seats[2].kind == Seat.Kind.EMPTY, "Baraka declines by 4500ms")

	svc.invite(room, "zawadi", 10_000)
	svc.tick(30_000)
	assert(room.seats[2].kind == Seat.Kind.INVITED, "Zawadi remains INVITED at 30000ms")
	svc.tick(70_000)
	assert(room.seats[2].kind == Seat.Kind.EMPTY, "Zawadi invite expires at 70000ms (invited at 10000ms + 60000ms)")

	svc.leave_room()


func test_13_quick_play_room_factory() -> void:
	var room := Room.quick_play("host_1", "Host", ModeCatalog.CLASSIC)
	assert(room.is_quick_play, "Room.quick_play sets is_quick_play")
	assert(room.player_count() == ModeCatalog.quick_play_players(ModeCatalog.CLASSIC), "Quick play room uses mode quick_play_players")
	assert(room.seats[0].kind == Seat.Kind.HOST and room.seats[0].ready, "Seat 0 is HOST and ready")
	assert(room.seats[1].kind == Seat.Kind.EMPTY, "Seat 1 starts EMPTY")


func test_14_quick_play_search_fills_bots_at_20s() -> void:
	var room := Room.quick_play("host_1", "Host", ModeCatalog.CLASSIC)
	var qp := QuickPlaySearch.new(room, 5_000)
	assert(qp.state == QuickPlaySearch.State.SEARCHING, "Search starts SEARCHING")

	qp.tick(5_000 + QuickPlaySearch.BOT_FILL_AFTER_MSEC - 1)
	assert(qp.state == QuickPlaySearch.State.SEARCHING, "Search stays SEARCHING 1ms before 20s")
	assert(room.has_empty_seat(), "Empty seat stays empty before 20s")

	qp.tick(5_000 + QuickPlaySearch.BOT_FILL_AFTER_MSEC)
	assert(qp.state == QuickPlaySearch.State.READY, "Search becomes READY at 20s")
	assert(not room.has_empty_seat(), "Empty seat filled with bot at 20s")
	assert(room.seats[1].kind == Seat.Kind.BOT, "Seat 1 is BOT")

	var setup := qp.start()
	assert(setup.player_count == 2, "Quick play MatchSetup has 2 players")
	assert(setup.user_ids[0] == "host_1" and not setup.is_bot[0], "Player 0 is host")
	assert(setup.user_ids[1] == "bot_1" and setup.is_bot[1], "Player 1 is bot_1")


func test_15_quick_play_seconds_until_bots() -> void:
	var room := Room.quick_play("host_1", "Host", ModeCatalog.CLASSIC)
	var qp := QuickPlaySearch.new(room, 10_000)
	assert(qp.seconds_until_bots(10_000) == 20, "20s left at start")
	assert(qp.seconds_until_bots(10_001) == 20, "Rounds up partial second to 20s")
	assert(qp.seconds_until_bots(29_500) == 1, "1s left at 19.5s elapsed")
	assert(qp.seconds_until_bots(30_000) == 0, "0s left at 20s elapsed")
	assert(qp.seconds_until_bots(35_000) == 0, "Clamped to 0s after 20s")


func test_16_quick_play_stranger_join_ready_without_bots() -> void:
	var room := Room.quick_play("host_1", "Host", ModeCatalog.CLASSIC)
	var qp := QuickPlaySearch.new(room, 1_000)
	room.join_quick("stranger_9", "Zuri", 3_000)
	assert(room.seats[1].kind == Seat.Kind.JOINED and room.seats[1].ready, "Stranger takes empty seat already ready")
	assert(room.seats[1].user_id == "stranger_9" and room.seats[1].display_name == "Zuri", "Stranger identity saved")
	qp.tick(3_000)
	assert(qp.state == QuickPlaySearch.State.READY, "Search is READY as soon as room is full with stranger")
	assert(not room.has_empty_seat(), "Room has no empty seats")


func test_17_quick_play_cancel_closes_room() -> void:
	var room := Room.quick_play("host_1", "Host", ModeCatalog.CLASSIC)
	var qp := QuickPlaySearch.new(room, 2_000)
	qp.cancel()
	assert(qp.state == QuickPlaySearch.State.CANCELLED, "Search state becomes CANCELLED")
	assert(room.state == Room.State.CLOSED, "Host leaving solo quick-play room closes it")


func test_18_mode_catalog_quick_play_players() -> void:
	assert(ModeCatalog.quick_play_players(ModeCatalog.CLASSIC) == 2, "Classic quick play uses 2 seats")


func test_19_local_room_service_quick_play_flow() -> void:
	var svc := LocalRoomService.new("Host")
	var qp := svc.quick_play(ModeCatalog.CLASSIC, 1_000)
	assert(svc.search == qp, "Service stores active quick-play search")
	svc.tick(20_999)
	assert(qp.state == QuickPlaySearch.State.SEARCHING, "Still searching at 19.999s")
	svc.tick(21_000)
	assert(qp.state == QuickPlaySearch.State.READY, "LocalRoomService tick transitions search to READY at 20s")
	var setup := svc.complete_quick_play()
	assert(svc.search == null, "complete_quick_play clears search")
	assert(setup.player_count == 2 and setup.is_bot[1], "Completed quick play starts 2-player bot match")

	var qp2 := svc.quick_play(ModeCatalog.CLASSIC, 30_000)
	svc.cancel_quick_play()
	assert(svc.search == null, "cancel_quick_play clears search")
	assert(qp2.state == QuickPlaySearch.State.CANCELLED and qp2.room.state == Room.State.CLOSED, "Cancelled search closes room")


func _init() -> void:
	OS.add_logger(_errors)
	run_test("01. New room and configure shrink/grow", test_01_new_room_and_configure_shrink_grow)
	run_test("02. Invite, accept, and set_ready", test_02_invite_accept_and_ready)
	run_test("03. Decline frees seat and expire_invites TTL", test_03_decline_and_expire_invites)
	run_test("04. Configure resets guest ready flag", test_04_configure_resets_guest_ready)
	run_test("05. fill_empty_with_bots and start rotation", test_05_fill_empty_with_bots_and_start)
	run_test("06. Two humans can start with online play", test_06_two_humans_can_start_with_online_available)
	run_test("07. Host leave transfers host or closes room", test_07_host_leave_transfers_or_closes)
	run_test("08. Rotation keeps turn order after host transfer", test_08_rotation_keeps_turn_order_after_host_transfer)
	run_test("09. finish_match resets for rematch", test_09_finish_match_resets_for_rematch)
	run_test("10. remove_guest, add_bot, and remove_bot", test_10_remove_guest_add_bot_remove_bot)
	run_test("11. ModeCatalog Classic call_scope for 2 vs 4 players", test_11_mode_catalog_call_scope)
	run_test("12. LocalRoomService simulation with explicit clock", test_12_local_room_service_simulation_with_fixed_clock)
	run_test("13. Room.quick_play factory", test_13_quick_play_room_factory)
	run_test("14. QuickPlaySearch fills bots at 20s and starts", test_14_quick_play_search_fills_bots_at_20s)
	run_test("15. QuickPlaySearch.seconds_until_bots rounding", test_15_quick_play_seconds_until_bots)
	run_test("16. QuickPlaySearch stranger join marks READY without bots", test_16_quick_play_stranger_join_ready_without_bots)
	run_test("17. QuickPlaySearch cancel closes room", test_17_quick_play_cancel_closes_room)
	run_test("18. ModeCatalog.quick_play_players", test_18_mode_catalog_quick_play_players)
	run_test("19. LocalRoomService quick_play complete and cancel", test_19_local_room_service_quick_play_flow)
	if _failed.is_empty() and _errors.count == 0:
		print("\n=== ALL ROOM TESTS PASSED ===")
		quit(0)
	else:
		print("\n=== %d ROOM TEST(S) FAILED ===" % _failed.size())
		quit(1)
