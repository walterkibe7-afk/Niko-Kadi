extends SceneTree

# An Ace that needs a suit or a called card stays in the hand until the choice is
# confirmed, so Cancel must leave the match exactly as it was, in every kind of match.

const TableScene := preload("res://scenes/table.tscn")
const ScriptErrorCounter := preload("res://tests/script_error_counter.gd")

var _passed := true
var _errors := ScriptErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()


func _ok(condition: bool, label: String) -> void:
	print(("PASS: " if condition else "FAIL: ") + label)
	_passed = _passed and condition


func _ace(suit: int) -> Card:
	return Card.new(14, suit)


func _deal(game: GameState, hand: Array[Card]) -> void:
	game.discard_pile = [Card.new(9, Card.Suit.CLUBS)] as Array[Card]
	game.current_suit = Card.Suit.CLUBS
	game.current_player = 0
	game.hands[0] = hand
	game.hands[1] = [Card.new(10, Card.Suit.HEARTS), Card.new(6, Card.Suit.HEARTS)] as Array[Card]


func _open_table(network_mode: String) -> Table:
	RoomSession.setup = MatchSetup.new(ModeCatalog.CLASSIC, ["p0", "p1"], ["You", "Other"],
		[false, network_mode.is_empty()])
	RoomSession.setup.network_mode = network_mode
	if not network_mode.is_empty():
		RoomSession.setup.origin_mode = "friends"
	var table := TableScene.instantiate() as Table
	root.add_child(table)
	await process_frame
	return table


func _bot_table(hand: Array[Card]) -> Table:
	var table: Table = await _open_table("")
	table.game = GameState.new(ModeCatalog.create(ModeCatalog.CLASSIC, 2), 2)
	table.game.player_eliminated.connect(table._on_player_eliminated)
	table.game.start_game()
	table._bot_loop_running = true  # the bot waits
	_deal(table.game, hand)
	table._hand_over_turn_clock()
	table._show_deal()
	return table


func _tap(table: Table, button: Button) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = button.get_global_rect().get_center()
	table._input(click)


func _close(table: Table) -> void:
	table.queue_free()
	await process_frame


func _check_untouched(table: Table, cards: int, label: String) -> void:
	_ok(table.game.hands[0].size() == cards and table.game.discard_pile.size() == 1
		and table.game.current_player == 0 and not table.game.awaiting_suit_choice
		and not table.game.awaiting_call, label)


func _check_bots() -> void:
	var table := await _bot_table([_ace(0), Card.new(7, Card.Suit.SPADES)] as Array[Card])
	table._on_card_clicked(table.game.hands[0][0])
	_ok(table.suit_picker_overlay.visible and table._suit_cancel_button.visible, "one Ace: the suit dialog offers Cancel")
	_ok(table.suit_picker_niko_button.visible, "one Ace: Niko Kadi is offered for the one card left")
	_check_untouched(table, 2, "one Ace: nothing is played while choosing")
	_tap(table, table._suit_cancel_button)
	_ok(not table.suit_picker_overlay.visible, "one Ace: Cancel closes the dialog")
	_check_untouched(table, 2, "one Ace: Cancel keeps the Ace and the turn")
	_ok(table.clock.running_player == 0, "one Ace: my clock keeps running")
	table._on_card_clicked(table.game.hands[0][0])
	_tap(table, table.suit_picker_niko_button)
	_tap(table, table.suit_buttons[1])
	_ok(table.game.current_suit == 1 and table.game.current_player == 1 and table.game.hands[0].size() == 1,
		"one Ace: it can still be played after a cancel")
	_ok(table.game.declared[0], "one Ace: Niko Kadi in the dialog counts")
	_ok(table._recent_moves.back() != null and table.game.top_card().rank == 14, "one Ace: it is on the pile")
	await create_timer(0.3).timeout
	_ok(not table.suit_picker_overlay.visible, "one Ace: the dialog closes after choosing")
	await _close(table)

	table = await _bot_table([_ace(0), _ace(1), Card.new(7, 3), Card.new(5, 3)] as Array[Card])
	var pair: Array[Card] = [table.game.hands[0][0], table.game.hands[0][1]]
	table._on_card_clicked(pair[0])
	table._on_card_clicked(pair[1])
	table._commit_staged_chain()
	_ok(table.call_picker_overlay.visible and table._call_cancel_button.visible, "two Aces: the call dialog offers Cancel")
	_tap(table, table._call_cancel_button)
	_ok(not table.call_picker_overlay.visible, "two Aces: Cancel closes the dialog")
	_check_untouched(table, 4, "two Aces: Cancel keeps both Aces and the turn")
	table._commit_cards(pair)
	_tap(table, table._call_rank_buttons[3])
	_tap(table, table._call_suit_buttons[2])
	_tap(table, table._call_confirm_button)
	_ok(table.game.call_rank == 5 and table.game.call_suit == 2 and table.game.hands[0].size() == 2
		and table.game.current_player == 1, "two Aces: they can still call a card after a cancel")
	await _close(table)

	table = await _bot_table([_ace(0), Card.new(7, 3), Card.new(5, 3)] as Array[Card])
	table.game.pending_penalty = 2
	table._on_card_clicked(table.game.hands[0][0])
	_ok(not table.suit_picker_overlay.visible and table.game.pending_penalty == 0 and table.game.current_player == 1,
		"an Ace blocking a penalty needs no choice and is played at once")
	await _close(table)

	table = await _bot_table([_ace(0), Card.new(7, 3), Card.new(5, 3)] as Array[Card])
	table.game.awaiting_answer = true
	table.game.question_suit = Card.Suit.CLUBS
	table._start_answer_countdown()
	table._on_card_clicked(table.game.hands[0][0])
	await create_timer(3.2).timeout
	_ok(table.suit_picker_overlay.visible and table.game.awaiting_answer, "answering a question: no pick-up while choosing")
	_tap(table, table._suit_cancel_button)
	await create_timer(3.2).timeout
	_ok(not table.game.awaiting_answer and table.game.hands[0].size() == 4, "answering a question: the countdown restarts after Cancel")
	await _close(table)

	table = await _bot_table([_ace(0), Card.new(7, 3), Card.new(5, 3)] as Array[Card])
	table._on_card_clicked(table.game.hands[0][0])
	table.clock.remaining_ms[0] = 0
	table._check_clock_flag()
	_ok(not table.suit_picker_overlay.visible and table._held_aces.is_empty(), "running out of time closes the dialog")
	await _close(table)


func _check_wifi_host() -> void:
	var net := root.get_node("Net")
	net._is_host = true
	net.local_network_user_id = "p0"
	net._peer_user_ids[41] = "p1"
	var table: Table = await _open_table("lan_host")
	_deal(table.game, [_ace(0), Card.new(7, 3), Card.new(5, 3)] as Array[Card])
	table._refresh_lan_host_table()
	table._on_card_clicked(table.game.hands[0][0])
	table._refresh_lan_host_table()
	_ok(table.suit_picker_overlay.visible, "Wi-Fi host: the dialog survives a table refresh")
	_tap(table, table._suit_cancel_button)
	_check_untouched(table, 3, "Wi-Fi host: Cancel keeps the Ace and the turn")
	table._on_card_clicked(table.game.hands[0][0])
	_tap(table, table.suit_buttons[1])
	_ok(table.game.current_suit == 1 and table.game.current_player == 1 and table.game.hands[0].size() == 2
		and not table.suit_picker_overlay.visible, "Wi-Fi host: the Ace and its suit are played together")
	await _close(table)
	net._is_host = false


# A joined phone or an online player, talking to a real socket so its messages can be read.
func _check_joined() -> void:
	var net := root.get_node("Net")
	var listener := TCPServer.new()
	var port := 18500 + randi() % 1000
	assert(listener.listen(port, "127.0.0.1") == OK, "Could not open a local port")
	var phone := WebSocketPeer.new()
	phone.connect_to_url("ws://127.0.0.1:%d" % port)
	var server := WebSocketPeer.new()
	while phone.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
		phone.poll()
		if listener.is_connection_available():
			server.accept_stream(listener.take_connection())
		server.poll()
		await process_frame

	var host := LanMatchHost.new(ModeCatalog.create(ModeCatalog.CLASSIC, 2), 2, {10: 0, 11: 1}, 0)
	_deal(host.game, [_ace(0), _ace(1), Card.new(7, 3), Card.new(5, 3)] as Array[Card])
	var table: Table = await _open_table("online_client")
	net._ws = phone
	net._connected = true
	net.role = net.Role.CLIENT
	net.transport = net.Transport.ONLINE
	table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))

	table._commit_cards([table.game.hands[0][0], table.game.hands[0][1]] as Array[Card])
	table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
	_ok(table.call_picker_overlay.visible, "joined: the dialog survives a table update")
	_tap(table, table._call_cancel_button)
	_ok((await _sent(phone, server)).is_empty() and not table._awaiting_server, "joined: Cancel sends nothing")

	table._commit_cards([table.game.hands[0][0], table.game.hands[0][1]] as Array[Card])
	_tap(table, table._call_rank_buttons[3])
	_tap(table, table._call_suit_buttons[2])
	_tap(table, table._call_confirm_button)
	for expected in ["play_cards", "choose_call"]:
		var messages: Array = await _sent(phone, server)
		_ok(messages.size() == 1 and messages[0]["action"] == expected, "joined: sends %s" % expected)
		if messages.size() != 1:
			break
		var error := host.validate_action(10, messages[0]["action"], messages[0]["payload"])
		_ok(error.is_empty(), "joined: %s is accepted %s" % [expected, error])
		host.handle_action(10, messages[0]["action"], messages[0]["payload"], 0, 0)
		table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
		_ok(not table.call_picker_overlay.visible, "joined: the dialog does not come back after %s" % expected)
	_ok(host.game.call_rank == 5 and host.game.call_suit == 2 and host.game.current_player == 1, "joined: the call reaches the match")

	_deal(host.game, [_ace(0), Card.new(7, 3), Card.new(5, 3)] as Array[Card])
	host.game._end_call()
	host.game.awaiting_answer = true
	host.game.question_suit = Card.Suit.CLUBS
	table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
	table._commit_cards([table.game.hands[0][0]] as Array[Card])
	_ok((await _sent(phone, server)).size() == 1 and not table.suit_picker_overlay.visible,
		"joined, answering a question: the Ace is played at once to beat the 3-second limit")
	net._connected = false
	net._ws = null
	await _close(table)
	listener.stop()


func _sent(phone: WebSocketPeer, server: WebSocketPeer) -> Array:
	var messages: Array = []
	for i in 10:
		phone.poll()
		server.poll()
		while server.get_available_packet_count() > 0:
			var message: Dictionary = JSON.parse_string(server.get_packet().get_string_from_utf8())
			if message["type"] == "action":
				messages.append(message)
		await create_timer(0.01).timeout
	return messages


func _run() -> void:
	await _check_bots()
	await _check_wifi_host()
	await _check_joined()
	_ok(_errors.count == 0, "no script errors (%d)" % _errors.count)
	quit(0 if _passed else 1)
