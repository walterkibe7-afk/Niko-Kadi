extends SceneTree

const CLASSIC_MODE := preload("res://scripts/core/ClassicMode.gd")

# Headless checks for the declaration banner, the jump-route pause, and the
# final-card reveal. Drives the real Table scene so UI timing is exercised.

const ScriptErrorCounter := preload("res://tests/script_error_counter.gd")
const TIMEOUT_MS := 60_000
const WARNING_TINT := Color("#FFD79A")

var _errors := ScriptErrorCounter.new()
var table: Table
var passed := true


func _initialize() -> void:
	OS.add_logger(_errors)
	await _run()


# A script error can stop _run() before quit(), so end the run from here
func _process(_delta: float) -> bool:
	if _errors.count > 0 or Time.get_ticks_msec() > TIMEOUT_MS:
		print("FAIL: %s" % ("script error" if _errors.count > 0 else "timed out"))
		quit(1)
	return false


# A solo table with no live bot, so only the test moves the game on
func _open_table() -> void:
	if table != null:
		table.queue_free()
		await process_frame
	RoomSession.setup = MatchSetup.new("classic", ["local", "bot"], ["You", "Opponent"], [false, true])
	table = (load("res://scenes/table.tscn") as PackedScene).instantiate() as Table
	table._bot_loop_running = true
	root.add_child(table)
	await process_frame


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
	g.declared = [false, false]
	g.unlocked = [false, false]
	g.pending_penalty = 0
	g.pending_jump_rank = 0
	g.pending_jump_by = -1
	g.awaiting_answer = false
	g.awaiting_suit_choice = false
	return g


func _run() -> void:
	await _open_table()

	# --- Banner visibility and text ---
	table.game = _fresh_game()
	table.game.hands[1] = [Card.new(6, Card.Suit.CLUBS)]
	table.game.declared[1] = true
	table._process(0.016)
	_ok(table.opponent_banner.visible, "opponent banner appears when declared[1] turns true")
	_ok(table.opponent_banner.get_node("Label").text == "NIKO KADI!", "opponent banner text")
	_ok(not table.player_banner.visible, "player banner hidden while only opponent declared")

	table.game.declared[1] = false
	table.game.hands[0] = [Card.new(6, Card.Suit.CLUBS)]
	table.game.declared[0] = true
	table._process(0.016)
	_ok(table.player_banner.visible, "player banner appears for my declaration")
	_ok(table.player_banner.get_node("Label").text == "NIKO KADI!", "player banner text")

	table.game.declared[0] = false
	table._process(0.016)
	_ok(not table.player_banner.visible and not table.opponent_banner.visible, "banners hide when declarations clear")

	# --- J/K declaration: 1.4s pause before auto-accept, no counter held ---
	table.game = _fresh_game()
	table.game.hands[0] = [Card.new(5, Card.Suit.HEARTS), Card.new(6, Card.Suit.DIAMONDS)]
	table.game.hands[1] = [Card.new(4, Card.Suit.CLUBS)]
	table.game.declared[1] = true
	table.game.pending_jump_rank = 11
	table.game.pending_jump_by = 1
	table._jump_state_active = false
	table._show_deal()
	table._update_ui_state()
	await create_timer(1.0).timeout
	_ok(table.game.pending_jump_rank == 11, "skip not accepted during first second")
	await create_timer(0.8).timeout
	_ok(table.game.pending_jump_rank == 0, "skip accepted after the pause")
	_ok(table.opponent_banner.visible, "opponent banner still visible after the jump declaration")

	# --- J/K declaration with a counter: 3s tap window ---
	table.game = _fresh_game()
	table.game.hands[0] = [Card.new(13, Card.Suit.HEARTS), Card.new(6, Card.Suit.DIAMONDS)]
	table.game.hands[1] = [Card.new(4, Card.Suit.CLUBS)]
	table.game.declared[1] = true
	table.game.pending_jump_rank = 13
	table.game.pending_jump_by = 1
	table._jump_state_active = false
	table._show_deal()
	table._update_ui_state()
	await create_timer(2.2).timeout
	_ok(table.game.pending_jump_rank == 13, "counter held: still waiting after the pause")
	_ok(table._jump_waiting_for_input, "table is waiting for a tap")
	await create_timer(3.2).timeout
	_ok(table.game.pending_jump_rank == 0, "counter held: auto-accept after the 3s tap window")

	# Use a fresh table so the previous game's reveal coroutine cannot leak in.
	await _open_table()

	# --- Final card stays on the table before the result label ---
	table.game = _fresh_game()
	table.game.hands[0] = []
	table.game.hands[1] = [Card.new(6, Card.Suit.DIAMONDS)]
	table.game.winner = 1
	table._game_over_shown = false
	table._show_deal()
	table._check_game_over()
	_ok(table._end_modal == null, "end card hidden immediately on win")
	var face_up_views := 0
	for child in table.get_children():
		if child is CardView and child.face_up:
			face_up_views += 1
	_ok(face_up_views >= 1, "final card still on the table")
	await create_timer(0.8).timeout
	_ok(table._end_modal == null, "end card still hidden after 0.8s")
	await create_timer(0.8).timeout
	_ok(table._end_modal != null and table._end_modal.visible and table._end_player_won,
		"victory end card after the reveal")

	# --- Niko Kadi toggle is reachable before, and stays armed through, a chain ---
	await _open_table()
	table.game = _fresh_game()
	table.game.discard_pile = [Card.new(7, Card.Suit.SPADES)]
	table.game.current_suit = Card.Suit.SPADES
	var ten_s := Card.new(10, Card.Suit.SPADES)
	var ten_h := Card.new(10, Card.Suit.HEARTS)
	table.game.hands[0] = [ten_s, ten_h, Card.new(5, Card.Suit.CLUBS)]
	table.game.hands[1] = [Card.new(4, Card.Suit.CLUBS), Card.new(6, Card.Suit.CLUBS)]
	table.is_niko_kadi_declared = false
	table.staged_chain.clear()
	table._show_deal()
	table._update_ui_state()
	_ok(table.niko_kadi_button.visible and not table.niko_kadi_button.disabled,
		"Niko Kadi toggle enabled for a 3-card chain finish")
	table._on_niko_kadi_toggled()
	_ok(table.is_niko_kadi_declared, "Niko Kadi can be armed before staging the chain")
	table._on_card_clicked(ten_s)
	_ok(not table.niko_kadi_button.disabled and table.is_niko_kadi_declared,
		"toggle stays enabled and armed after staging the first card")
	table._on_card_clicked(ten_h)
	table._chain_commit_button.pressed.emit()
	_ok(table.game.declared[0] and table.game.hands[0].size() == 1,
		"PLAY CHAIN commits and declares Niko Kadi when armed")

	# --- Empty hand: draw pile tappable ---
	await _open_table()
	table.game = _fresh_game()
	table.game.hands[0] = []
	table.game.hands[1] = [Card.new(6, Card.Suit.CLUBS)]
	table._show_deal()
	var draw_rect := Rect2(table.draw_pile_view.position - Table.PILE_CARD_SIZE / 2.0, Table.PILE_CARD_SIZE)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = draw_rect.position + draw_rect.size / 2.0
	table._input(click)
	_ok(table.game.hands[0].size() == 1, "draw pile tappable with 0 cards")

	# --- Hand counts with limit, and 11-card layout ---
	await _open_table()
	table.game = _fresh_game()
	table.game.hands[0] = _cards_for_ui(6)
	table.game.hands[1] = _cards_for_ui(9)
	table._show_deal()
	_ok(table.my_count_label.text == "6/10", "my hand count shows the limit")
	_ok(table._opp_ui[1]["count"].text == "9/10", "opponent hand count shows the limit")
	_ok(table._opp_ui[1]["count"].get_theme_color("font_color") == WARNING_TINT,
		"hand count tinted as warning at 9")
	table.game.hands[0] = _cards_for_ui(11)
	table._show_deal()
	_ok(table.my_hand_views.size() == 11, "11-card hand still laid out")
	_ok(table.my_count_label.get_theme_color("font_color") == WARNING_TINT,
		"hand count tinted as warning at 10")

	# --- Hand-limit game over text ---
	await _open_table()
	table.game = _fresh_game()
	table.game.hands[0] = _cards_for_ui(11)
	table.game.hands[1] = _cards_for_ui(4)
	table.game.over_limit_player = 0
	table.game.winner = 2
	table._show_deal()
	table._check_game_over()
	await create_timer(1.6).timeout
	_ok(table._end_modal != null and not table._end_player_won,
		"player over limit shows the defeat card")

	await _open_table()
	table.game = _fresh_game()
	table.game.hands[0] = _cards_for_ui(4)
	table.game.hands[1] = _cards_for_ui(11)
	table.game.over_limit_player = 1
	table.game.winner = 1
	table._show_deal()
	table._check_game_over()
	await create_timer(1.6).timeout
	_ok(table._end_modal != null and table._end_player_won,
		"opponent over limit shows the victory card")

	# --- Bot with 0 cards picks up ---
	var bot_game := _fresh_game()
	bot_game.current_player = 1
	bot_game.hands[0] = [Card.new(6, Card.Suit.CLUBS)]
	bot_game.hands[1] = []
	var bot := SimpleBot.new()
	var step_cb := func() -> void: pass
	await bot.take_turn(bot_game, self, step_cb)
	_ok(bot_game.hands[1].size() == 1, "bot with 0 cards picks up 1")

	passed = passed and _errors.count == 0
	print("\nUI DECLARATION TESTS %s" % ("PASSED" if passed else "FAILED"))
	quit(0 if passed else 1)
