extends SceneTree

# "Niko Kadi" has to work the same in every kind of match: against bots, on the phone hosting
# a Wi-Fi match, on the phone that joined, and on the online server, with 2 to 4 players.
# Drives the real table for this phone's seat. Everyone else always gets a turn to defend.

const TableScene := preload("res://scenes/table.tscn")

var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _ok(condition: bool, label: String) -> void:
	print(("PASS: " if condition else "FAIL: ") + label)
	_passed = _passed and condition


func _setup(players: int, network_mode: String) -> MatchSetup:
	var ids: Array[String] = []
	var names: Array[String] = []
	var bots: Array[bool] = []
	for i in players:
		ids.append("p%d" % i)
		names.append("Player %d" % (i + 1))
		bots.append(i > 0 and network_mode.is_empty())
	var setup := MatchSetup.new(ModeCatalog.CLASSIC, ids, names, bots)
	if not network_mode.is_empty():
		setup.network_mode = network_mode
		setup.origin_mode = "friends"
	return setup


# Seat 0 holds two matching cards and everyone else has cards that never fit.
func _deal(game: GameState) -> void:
	game.discard_pile = [Card.new(9, Card.Suit.CLUBS)] as Array[Card]
	game.current_suit = Card.Suit.CLUBS
	game.current_player = 0
	game.hands[0] = [Card.new(5, Card.Suit.CLUBS), Card.new(7, Card.Suit.CLUBS)] as Array[Card]
	for p in range(1, game.player_count):
		game.hands[p] = [Card.new(10, Card.Suit.HEARTS), Card.new(6, Card.Suit.HEARTS)] as Array[Card]


func _others_draw(game: GameState) -> void:
	while game.current_player != 0:
		game.pick_up(game.current_player)


func _finish_and_check(game: GameState, label: String) -> void:
	_ok(game.has_declared(0) and not game.can_win_with_last_card(0), label + ": announced, and the others can still defend")
	_others_draw(game)
	_ok(game.can_win_with_last_card(0), label + ": the last card can win once the turn is back")


func _check_host(players: int, late: bool) -> void:
	var label := "Wi-Fi host, %d players, %s" % [players, "after playing" if late else "before playing"]
	RoomSession.setup = _setup(players, "lan_host")
	var table := TableScene.instantiate() as Table
	root.add_child(table)
	await process_frame
	_deal(table.game)
	table._refresh_lan_host_table()
	if not late:
		table._on_niko_kadi_toggled()
	table._commit_cards([table.game.hands[0][0]])
	if late:
		_ok(not table.niko_kadi_button.disabled, label + ": button is live")
		table._take_late_declaration()
	_finish_and_check(table.game, label)
	table.queue_free()
	await process_frame


# The rules engine the hosting phone and the online server share, asked by a joined phone.
func _check_joined(players: int, late: bool) -> void:
	var label := "Joined phone or online, %d players, %s" % [players, "after playing" if late else "before playing"]
	var peers := {}
	for i in players:
		peers[10 + i] = i
	var host := LanMatchHost.new(ModeCatalog.create(ModeCatalog.CLASSIC, players), players, peers, 0)
	_deal(host.game)

	RoomSession.setup = _setup(players, "online_client")
	var table := TableScene.instantiate() as Table
	root.add_child(table)
	await process_frame
	table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
	_ok(not table.niko_kadi_button.disabled, label + ": button is live with two cards")
	table._on_niko_kadi_toggled()
	var play := {"cards": [{"rank": 5, "suit": Card.Suit.CLUBS}], "declare": not late and table.is_niko_kadi_declared}
	_ok(host.validate_action(10, "play_cards", play).is_empty(), label + ": play accepted")
	host.handle_action(10, "play_cards", play, 0, 0)
	table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
	if late:
		_ok(table._late_declare_open and not table.niko_kadi_button.disabled, label + ": button is live")
		_ok(host.validate_action(10, "declare_late", {}).is_empty(), label + ": announcement accepted")
		host.handle_action(10, "declare_late", {}, 0, 0)
		table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
	_ok(table.player_banner.visible, label + ": this phone shows it")
	_ok(bool(host.build_snapshot_for(1, 0)["declared"][players - 1]), label + ": the next player is told")
	_finish_and_check(host.game, label)
	table.queue_free()
	await process_frame


func _check_bots(players: int, late: bool) -> void:
	var label := "Bots, %d players, %s" % [players, "after playing" if late else "before playing"]
	RoomSession.setup = _setup(players, "")
	var table := TableScene.instantiate() as Table
	root.add_child(table)
	await process_frame
	table.game = GameState.new(ModeCatalog.create(ModeCatalog.CLASSIC, players), players)
	table.game.start_game()
	table._bot_loop_running = true  # the bots wait; their turns are played below
	table.input_enabled = true
	_deal(table.game)
	if not late:
		table._on_niko_kadi_toggled()
	table._commit_cards([table.game.hands[0][0]])
	if late:
		table._offer_late_declaration()
		_ok(table._late_declare_open, label + ": button is live")
		table._take_late_declaration()
	_finish_and_check(table.game, label)
	table.queue_free()
	await process_frame


func _run() -> void:
	var net := root.get_node("Net")
	net._is_host = true
	net.local_network_user_id = "p0"
	for i in range(1, 4):
		net._peer_user_ids[40 + i] = "p%d" % i
	for players in [2, 3, 4]:
		for late in [false, true]:
			await _check_bots(players, late)
			await _check_host(players, late)
	net._is_host = false
	for players in [2, 3, 4]:
		for late in [false, true]:
			await _check_joined(players, late)
	quit(0 if _passed else 1)
