extends SceneTree

# Headless checks for what the table tells the player: declaration banners, the pause
# before a skip, the result card, chains, empty hands and the hand limit.
# Drives the real Table scene, so timing is exercised too.

var table: Table
var passed := true


func _initialize() -> void:
	await _run()


func _ok(condition: bool, label: String) -> void:
	if condition:
		print("PASS: %s" % label)
	else:
		passed = false
		print("FAIL: %s" % label)


func _cards_for_ui(count: int) -> Array[Card]:
	var cards: Array[Card] = []
	for i in count:
		cards.append(Card.new(4 + (i % 6), i % 4))
	return cards


func _fresh_game() -> GameState:
	var g := GameState.new(ClassicMode.new(), 2)
	g.start_game()
	g.discard_pile = [Card.new(9, Card.Suit.CLUBS)]
	g.current_suit = Card.Suit.CLUBS
	g.current_player = 0
	return g


# A new table each time, so nothing left running by the previous check can leak in.
func _fresh_table() -> void:
	if table != null:
		table.queue_free()
		await process_frame
	RoomSession.setup = MatchSetup.new(ModeCatalog.CLASSIC,
		["me", "bot"] as Array[String], ["Me", "Bot"] as Array[String], [false, true] as Array[bool])
	table = (load("res://scenes/table.tscn") as PackedScene).instantiate() as Table
	root.add_child(table)
	await process_frame
	table.game = _fresh_game()
	table.input_enabled = true


func _end_card_says(text: String) -> bool:
	if table._end_modal == null:
		return false
	return table._end_modal.find_children("*", "Label", true, false).any(
		func(label: Label) -> bool: return label.text == text)


func _finish(winner: int, out_player: int = -1) -> void:
	if out_player != -1:
		table.game.active[out_player] = false
		table.game.out_reason[out_player] = GameState.OutReason.OVER_LIMIT
	table.game.winner = winner
	table._show_deal()
	table._check_game_over()


func _run() -> void:
	# --- Banners ---
	await _fresh_table()
	table.game.hands[1] = [Card.new(6, Card.Suit.CLUBS)]
	table.game.declared[1] = true
	table._process(0.016)
	_ok(table.opponent_banner.visible, "opponent banner appears when the opponent declares")
	_ok(table._action_feedback_text == "Opponent declared NIKO KADI!", "the dock says so too")
	_ok(not table.player_banner.visible, "player banner hidden while only the opponent declared")

	table.game.declared[1] = false
	table.game.hands[0] = [Card.new(6, Card.Suit.CLUBS)]
	table.game.declared[0] = true
	table._process(0.016)
	_ok(table.player_banner.visible, "player banner appears for my declaration")
	table.game.declared[0] = false
	table._process(0.016)
	_ok(not table.player_banner.visible and not table.opponent_banner.visible, "banners hide when declarations clear")

	# --- Skip after a declaration, nothing to answer with: a pause, then it is accepted ---
	await _fresh_table()
	table.game.hands[0] = [Card.new(5, Card.Suit.HEARTS), Card.new(6, Card.Suit.DIAMONDS)]
	table.game.hands[1] = [Card.new(4, Card.Suit.CLUBS)]
	table.game.declared[1] = true
	table.game.pending_jump_rank = 11
	table.game.pending_jump_by = 1
	table._show_deal()
	table._update_ui_state()
	_ok(table._dock_draw_btn.text == "SKIP", "the draw button offers the skip")
	await create_timer(0.8).timeout
	_ok(table.game.pending_jump_rank == 11, "the skip waits so the declaration can be read")
	await create_timer(0.9).timeout
	_ok(table.game.pending_jump_rank == 0, "the skip is accepted after the pause")

	# --- Skip that I can answer: time to choose ---
	await _fresh_table()
	table.game.hands[0] = [Card.new(13, Card.Suit.HEARTS), Card.new(6, Card.Suit.DIAMONDS)]
	table.game.hands[1] = [Card.new(4, Card.Suit.CLUBS)]
	table.game.declared[1] = true
	table.game.pending_jump_rank = 13
	table.game.pending_jump_by = 1
	table._show_deal()
	table._update_ui_state()
	await create_timer(2.2).timeout
	_ok(table.game.pending_jump_rank == 13, "with an answer in hand the skip keeps waiting")
	_ok(table._jump_waiting_for_input, "the table is waiting for my choice")
	await create_timer(2.6).timeout
	_ok(table.game.pending_jump_rank == 0, "the skip is accepted when the time to choose is over")

	# --- The last card stays visible before the result ---
	await _fresh_table()
	table.game.hands[0] = []
	_finish(1)
	_ok(table._end_modal == null, "no result card at the moment of winning")
	_ok(table._top_view != null and table._top_view.face_up, "the winning card stays on the table")
	await create_timer(0.8).timeout
	_ok(table._end_modal == null, "result still held back after 0.8s")
	await create_timer(0.8).timeout
	_ok(_end_card_says("You won!"), "the result card appears after the reveal")

	# --- Niko Kadi can be armed before a chain and stays armed through it ---
	await _fresh_table()
	table.game.discard_pile = [Card.new(7, Card.Suit.SPADES)]
	table.game.current_suit = Card.Suit.SPADES
	var ten_s := Card.new(10, Card.Suit.SPADES)
	var ten_h := Card.new(10, Card.Suit.HEARTS)
	table.game.hands[0] = [ten_s, ten_h, Card.new(5, Card.Suit.CLUBS)]
	table._show_deal()
	table._update_ui_state()
	_ok(table.niko_kadi_button.visible and not table.niko_kadi_button.disabled, "Niko Kadi offered for a chain that leaves one card")
	table._on_niko_kadi_toggled()
	_ok(table.is_niko_kadi_declared, "Niko Kadi can be armed before staging the chain")
	table._on_card_clicked(ten_s)
	_ok(table.is_niko_kadi_declared and not table.niko_kadi_button.disabled, "it stays armed after the first card")
	table._on_card_clicked(ten_h)
	_ok(table._chain_commit_button.visible, "Play chain is offered")
	table._chain_commit_button.pressed.emit()
	_ok(table.game.declared[0] and table.game.hands[0].size() == 1, "playing the chain declares Niko Kadi")

	# --- Empty hand ---
	await _fresh_table()
	table.game.hands[0] = []
	table._show_deal()
	table._update_ui_state()
	_ok(table._dock_draw_btn.text == "DRAW", "an empty hand is offered a card")
	await process_frame  # the tip card settles to its real height
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = table.draw_pile_view.position
	table._input(click)
	_ok(table.game.hands[0].size() == 1, "the draw pile can be tapped with 0 cards")

	# --- Nobody can win while another player has no cards ---
	await _fresh_table()
	table.game.hands[0] = [Card.new(4, Card.Suit.CLUBS)]
	table.game.hands[1] = []
	table.game.declared[0] = true
	table.game.unlocked[0] = true
	_ok(not table.game.can_win_with_last_card(0), "no win while the opponent has no cards")
	table.game.hands[1] = [Card.new(6, Card.Suit.CLUBS)]
	_ok(table.game.can_win_with_last_card(0), "the win is back once they hold a card")

	# --- Hand counts, warning colour and an 11-card layout ---
	await _fresh_table()
	table.game.hands[0] = _cards_for_ui(6)
	table.game.hands[1] = _cards_for_ui(9)
	table._show_deal()
	table._update_hand_count_labels()
	var opp_count: Label = table._opp_ui[1]["count"]
	_ok(table.my_count_label.text == "6/10", "my hand count shows the limit")
	_ok(opp_count.text == "9/10", "opponent hand count shows the limit")
	var calm := table.my_count_label.get_theme_color("font_color")
	_ok(opp_count.get_theme_color("font_color") != calm, "9 cards is tinted as a warning")
	table.game.hands[0] = _cards_for_ui(11)
	table._show_deal()
	table._update_hand_count_labels()
	_ok(table.my_hand_views.size() == 11, "an 11-card hand is still laid out")
	_ok(table.my_count_label.get_theme_color("font_color") != calm, "my own count is tinted too")

	# --- Hand limit results ---
	await _fresh_table()
	_finish(2, 0)
	await create_timer(1.5).timeout
	_ok(_end_card_says("So close") and _end_card_says("You went over 10 cards."), "going over the limit is explained")
	await _fresh_table()
	_finish(1, 1)
	await create_timer(1.5).timeout
	_ok(_end_card_says("You won!") and _end_card_says("You outlasted the table."), "winning because the other player went over")

	# --- Bot with 0 cards picks up ---
	var bot_game := _fresh_game()
	bot_game.current_player = 1
	bot_game.hands[0] = [Card.new(6, Card.Suit.CLUBS)]
	bot_game.hands[1] = []
	await SimpleBot.new().take_turn(bot_game, self, func() -> void: pass)
	_ok(bot_game.hands[1].size() == 1, "a bot with 0 cards picks up 1")

	print("\nUI DECLARATION TESTS %s" % ("PASSED" if passed else "FAILED"))
	quit(0 if passed else 1)
