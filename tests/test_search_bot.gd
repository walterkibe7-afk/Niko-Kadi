extends SceneTree

# `godot --headless --path . --script res://tests/test_search_bot.gd`

var _failed := false


func _initialize() -> void:
	seed(1)
	_test_thinking_leaves_the_game_alone()
	_test_plays_the_winning_card()
	_test_declares_after_drawing_to_one_plain_card()
	await _test_live_turn()
	print("test_search_bot: ", "FAILED" if _failed else "all passed")
	quit(1 if _failed else 0)


func _check(ok: bool, what: String) -> void:
	print("PASS: " if ok else "FAIL: ", what)
	if not ok:
		_failed = true


func _game(players: int = 2) -> GameState:
	var game := GameState.new(ClassicMode.new(), players)
	game.print_log = false
	game.start_game(1)
	return game


# Bot (player 1) holds `card`, with a plain heart face up
func _last_card_game(card: Card) -> GameState:
	var game := _game()
	game.discard_pile.append(Card.new(9, Card.Suit.HEARTS))
	game.current_suit = Card.Suit.HEARTS
	game.hands[1] = [card]
	return game


func _test_thinking_leaves_the_game_alone() -> void:
	var game := _game()
	var bot := SearchBot.new()
	var before := str([game.hands, game.draw_pile.cards, game.discard_pile, game.current_player, game.current_suit, game.log_entries])
	var search = bot._begin(game, 1)
	for i in 20:
		bot._examine_deal(game, 1, search)
	var after := str([game.hands, game.draw_pile.cards, game.discard_pile, game.current_player, game.current_suit, game.log_entries])
	_check(before == after, "thinking does not change the real game")
	var deal: GameState = bot._imagine(game, 1)
	_check(str(deal.hands[1]) == str(game.hands[1]) and deal.hands[0].size() == game.hands[0].size(), "imagined deals keep its own hand and the opponent's card count")


func _test_plays_the_winning_card() -> void:
	var game := _last_card_game(Card.new(5, Card.Suit.HEARTS))
	game.declared[1] = true
	game.unlocked[1] = true
	SearchBot.new().step(game, 1)
	_check(game.winner == 2, "plays a winning last card")


func _test_declares_after_drawing_to_one_plain_card() -> void:
	var game := _game()
	game.hands[1] = []
	game.draw_pile.cards.append(Card.new(6, Card.Suit.CLUBS))
	SearchBot.new().step(game, 1)
	_check(game.has_declared(1), "declares when a pick up leaves one plain card")


func _test_live_turn() -> void:
	var game := _game(3)
	var steps := [0]
	var started := Time.get_ticks_msec()
	await SearchBot.new().take_turn(game, self, func() -> void: steps[0] += 1)
	var took := Time.get_ticks_msec() - started
	_check(steps[0] > 0 and (game.current_player == 0 or game.winner != 0), "live turns run until the human is up")
	_check(took < steps[0] * (SearchBot.THINK_MS + 250), "live turns keep to their time (%d ms for %d moves)" % [took, steps[0]])
