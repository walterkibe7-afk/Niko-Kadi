extends SceneTree

var table: Table

func _initialize() -> void:
	await _run()

func _run() -> void:
	var scene := load("res://scenes/table.tscn") as PackedScene
	RoomSession.setup = MatchSetup.new(ModeCatalog.CLASSIC,
		["me", "bot"] as Array[String], ["Me", "Bot"] as Array[String], [false, true] as Array[bool])
	table = scene.instantiate() as Table
	root.add_child(table)
	await process_frame

	# A game of its own: the bot may already be thinking about the first one
	table.game = GameState.new(ClassicMode.new(), 2)
	table.game.start_game()
	# Holding one plain card on my own turn is too late: the opponent could not defend
	table.input_enabled = true
	table.game.current_player = 0
	table.game.discard_pile = [Card.new(9, Card.Suit.CLUBS)]
	table.game.current_suit = Card.Suit.CLUBS
	table.game.hands[0] = [Card.new(5, Card.Suit.CLUBS)]
	table._update_niko_kadi_button_style()
	var refused := table.niko_kadi_button.disabled
	print("PASS: not offered on the last card" if refused else "FAIL: offered on the last card")

	# With two cards the button is live, and the tap declares with the play
	table.game.hands[0] = [Card.new(5, Card.Suit.CLUBS), Card.new(7, Card.Suit.HEARTS)]
	table._update_niko_kadi_button_style()
	var offered := not table.niko_kadi_button.disabled
	table._on_niko_kadi_toggled()
	table._commit_cards([table.game.hands[0][0]])
	var declared := table.game.has_declared(0)
	print("PASS: button offered" if offered else "FAIL: button not offered")
	print("PASS: tap declares" if declared else "FAIL: tap did not declare")

	table._update_niko_kadi_button_style()
	print("_update_niko_kadi_button_style did not crash")

	quit(0 if refused and offered and declared else 1)
