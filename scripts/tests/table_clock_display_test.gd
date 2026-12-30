extends SceneTree

const CLASSIC_MODE := preload("res://scripts/core/ClassicMode.gd")

var failed := false


func _initialize() -> void:
	await _run()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS: %s" % label)
	else:
		failed = true
		print("FAIL: %s" % label)


func _run() -> void:
	var table := Table.new()
	table.game = GameState.new(CLASSIC_MODE.new(), 2)
	table.game.start_game()
	table.game.current_player = 1
	table.setup = MatchSetup.new("classic", ["human", "bot"], ["You", "Bot Alpha"], [false, true])
	table.clock = ChessClock.new(2, 60_000)
	table.clock.remaining_ms[0] = 45_000
	table.clock.remaining_ms[1] = 80_000
	table.clock.start(1, Time.get_ticks_msec())
	table.my_clock_label = Label.new()
	table.add_child(table.my_clock_label)
	table._dock_status_label = Label.new()
	table.add_child(table._dock_status_label)
	var bot_clock_label := Label.new()
	table.add_child(bot_clock_label)
	table._opp_ui = [{}, {"clock": bot_clock_label}]

	table._update_clock_display()

	_check(table._dock_status_label.text == "00:45",
		"bottom timer shows only the local player's 45-second clock on an opponent turn")
	_check(table.my_clock_label.text.is_empty() and bot_clock_label.text.begins_with("01:"),
		"opponent timer remains visible while the local seat has no duplicate timer")

	table.game = GameState.new(CLASSIC_MODE.new(), 4)
	table.game.start_game()
	table.suit_indicator_label = Label.new()
	table.add_child(table.suit_indicator_label)
	table._update_suit_indicator()
	_check(not table.suit_indicator_label.text.contains("CW")
		and not table.suit_indicator_label.text.contains("CCW"),
		"direction text is omitted from the suit chip in four-player games")

	table.free()

	RoomSession.setup = MatchSetup.new("classic", ["human", "bot"], ["You", "Bot Alpha"], [false, true])
	var table_scene := load("res://scenes/table.tscn") as PackedScene
	var ui_table := table_scene.instantiate() as Table
	root.add_child(ui_table)
	await process_frame
	_check(not ui_table.my_clock_label.visible and ui_table._opp_ui[1]["clock"].visible,
		"only the local seat timer is hidden in the actual table UI")
	_check(ui_table._dock_status_label.get_theme_font_size("font_size") >= 20
		and ui_table._opp_ui[1]["clock"].get_theme_font_size("font_size") >= 16,
		"local and opponent timer digits use larger fonts")
	_check(ui_table._turn_ring.size.x >= 410.0 and ui_table._turn_ring.size.y >= 410.0,
		"turn ring uses the enlarged drawing area")

	var chain_spades := Card.new(10, Card.Suit.SPADES)
	var chain_hearts := Card.new(10, Card.Suit.HEARTS)
	ui_table.game.hands[0] = [chain_spades, chain_hearts, Card.new(5, Card.Suit.CLUBS)]
	ui_table.game.discard_pile = [Card.new(7, Card.Suit.SPADES)]
	ui_table.game.current_suit = Card.Suit.SPADES
	ui_table.game.current_player = 0
	ui_table._show_deal()
	ui_table._on_card_clicked(chain_spades)
	ui_table._on_card_clicked(chain_hearts)
	_check(ui_table._chain_commit_button.visible and ui_table.staged_chain.size() == 2,
		"staged chain offers an explicit play action")
	await create_timer(2.0).timeout
	_check(ui_table.staged_chain.size() == 2 and ui_table.game.hands[0].size() == 3,
		"staged chain is not auto-played after waiting")
	ui_table._chain_commit_button.pressed.emit()
	_check(ui_table.staged_chain.is_empty() and ui_table.game.hands[0].size() == 1,
		"explicit play action commits the staged chain")

	ui_table.free()
	await process_frame

	for bots in [1, 2, 3]:
		for difficulty in ["easy", "hard"]:
			await _check_every_bot_clock_runs(table_scene, bots, difficulty)

	quit(1 if failed else 0)


# Every bot must spend its own time, and only on its own turn.
func _check_every_bot_clock_runs(table_scene: PackedScene, bots: int, difficulty: String) -> void:
	var ids: Array[String] = ["human"]
	var names: Array[String] = ["You"]
	var is_bot: Array[bool] = [false]
	var spent: Array[bool] = [true]
	for i in bots:
		ids.append("b%d" % (i + 1))
		names.append("Bot %d" % (i + 1))
		is_bot.append(true)
		spent.append(false)
	RoomSession.setup = MatchSetup.new("classic", ids, names, is_bot, difficulty)
	var table := table_scene.instantiate() as Table
	root.add_child(table)
	var start_ms: int = table.game.mode.rules.clock_ms
	var clock_follows_turn := true
	var deadline := Time.get_ticks_msec() + 60_000
	while spent.has(false) and not table._is_over() and Time.get_ticks_msec() < deadline:
		await process_frame
		if table._is_over():
			break
		if table.game.current_player == 0:
			table._on_draw_pile_clicked()
		elif table.clock.running_player != table.game.current_player:
			clock_follows_turn = false
		for p in range(1, bots + 1):
			if table.clock.time_left(p, Time.get_ticks_msec()) <= start_ms - 500:
				spent[p] = true
	var left: Array[int] = []
	for p in range(1, bots + 1):
		left.append(table.clock.time_left(p, Time.get_ticks_msec()))
	var label := "%d %s bot(s), ms left %s" % [bots, difficulty, left]
	_check(clock_follows_turn, "the running clock belongs to the bot whose turn it is: " + label)
	_check(not spent.has(false), "every bot's clock counts down: " + label)
	table.free()
	await process_frame
