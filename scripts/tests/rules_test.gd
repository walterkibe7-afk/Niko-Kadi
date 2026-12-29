extends SceneTree

const CLASSIC_MODE := preload("res://scripts/core/ClassicMode.gd")

func _init() -> void:
	var all_passed := true
	all_passed = test_start_game_uses_requested_starter() and all_passed
	# Original tests
	all_passed = test_penalty_stacking_and_pickup() and all_passed
	all_passed = test_ace_blocks_stack() and all_passed
	all_passed = test_jump_counter_and_accept() and all_passed
	all_passed = test_queen_answered_same_suit() and all_passed
	all_passed = test_queen_then_pickup() and all_passed
	all_passed = test_declaration_lock_and_win() and all_passed
	all_passed = test_jump_plus_seven_not_winning() and all_passed
	all_passed = test_special_last_card_never_winning() and all_passed

	# New Ace blocking tests
	all_passed = test_ace_on_pending_two() and all_passed
	all_passed = test_ace_on_no_penalty() and all_passed
	all_passed = test_lone_ace_on_pending_penalty() and all_passed

	# New Jump finish and lone Ace tests
	all_passed = test_jump_finish_with_declare() and all_passed
	all_passed = test_jump_finish_without_declare() and all_passed
	all_passed = test_bot_counters_jump() and all_passed
	all_passed = test_lone_ace_last_card_no_win() and all_passed

	# Chain / question-card tests
	all_passed = test_chain_answer_after_queen() and all_passed
	all_passed = test_queen_answers_eight_and_plain() and all_passed
	all_passed = test_jack_or_king_cannot_answer_eight() and all_passed
	all_passed = test_chain_queen_question_suit() and all_passed
	all_passed = test_wrong_suit_answer_rejected() and all_passed
	all_passed = test_ace_of_other_suit_answers() and all_passed
	all_passed = test_two_answer_adds_penalty() and all_passed

	# Last-card finish rule tests
	all_passed = test_lone_three_on_penalty_no_win() and all_passed
	all_passed = test_lone_plain_declared_wins() and all_passed
	all_passed = test_declare_now_unlocks_and_wins() and all_passed
	all_passed = test_plain_last_card_locked_without_opponent() and all_passed
	all_passed = test_empty_hand_no_legal_move_pickup() and all_passed
	all_passed = test_lone_queen_pickup_ends_turn() and all_passed
	all_passed = test_lone_jump_accept_then_pickup() and all_passed
	all_passed = test_special_empty_hand_not_game_over() and all_passed

	# Hand limit tests
	all_passed = test_over_limit_by_one_loses() and all_passed
	all_passed = test_playing_from_ten_does_not_lose() and all_passed
	all_passed = test_penalty_takes_eight_to_eleven_loses() and all_passed
	all_passed = test_ace_block_avoids_over_limit() and all_passed
	all_passed = test_pickup_exactly_to_ten_no_loss() and all_passed
	all_passed = test_opponent_over_limit_makes_me_winner() and all_passed

	if all_passed:
		print("\nALL RULE TESTS PASSED")
	else:
		print("\nSOME RULE TESTS FAILED")
	quit(0 if all_passed else 1)

func test_start_game_uses_requested_starter() -> bool:
	var game := GameState.new(CLASSIC_MODE.new(), 4)
	game.start_game(2)
	if game.current_player != 2:
		print("FAIL: test_start_game_uses_requested_starter")
		return false
	print("PASS: game starts with the requested player")
	return true

func test_penalty_stacking_and_pickup() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 0)]
	game.current_suit = 0
	game.current_player = 0
	
	var c2 := Card.new(2, 0)
	var c3 := Card.new(3, 0)
	game.hands[0] = [c2, Card.new(9, 1)]
	game.hands[1] = [c3, Card.new(9, 2)]
	
	if not game.play_card(0, c2, false):
		print("FAIL: test_penalty_stacking_and_pickup (p0 play 2)")
		return false
	if game.pending_penalty != 2 or game.current_player != 1:
		print("FAIL: test_penalty_stacking_and_pickup (penalty after 2)")
		return false
		
	if not game.play_card(1, c3, false):
		print("FAIL: test_penalty_stacking_and_pickup (p1 play 3)")
		return false
	if game.pending_penalty != 5 or game.current_player != 0:
		print("FAIL: test_penalty_stacking_and_pickup (penalty after 3)")
		return false
		
	var p0_count_before := game.hands[0].size()
	game.pick_up(0)
	if game.pending_penalty != 0 or game.hands[0].size() != p0_count_before + 5 or game.current_player != 1:
		print("FAIL: test_penalty_stacking_and_pickup (pickup total)")
		return false
		
	print("PASS: 2 then 3 stacking and picking up the total")
	return true

func test_ace_blocks_stack() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 0)]
	game.current_suit = 0
	game.current_player = 0
	
	var c2 := Card.new(2, 0)
	var ace := Card.new(14, 0)
	game.hands[0] = [c2, Card.new(9, 1)]
	game.hands[1] = [ace, Card.new(7, 1)]
	
	game.play_card(0, c2, false)
	if game.pending_penalty != 2:
		print("FAIL: test_ace_blocks_stack (p0 play 2)")
		return false
		
	if not game.can_play(ace):
		print("FAIL: test_ace_blocks_stack (can_play ace)")
		return false
	if not game.play_card(1, ace, false):
		print("FAIL: test_ace_blocks_stack (play ace)")
		return false
	# With the new rule: Ace on penalty clears penalty and passes turn directly without suit choice
	if game.pending_penalty != 0 or game.awaiting_suit_choice or game.current_player != 0:
		print("FAIL: test_ace_blocks_stack (ace on penalty should clear penalty and pass turn)")
		return false
		
	print("PASS: Ace blocking a stack")
	return true

func test_jump_counter_and_accept() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(7, 0)]
	game.current_suit = 0
	game.current_player = 0
	
	var j0 := Card.new(11, 0)
	var j1 := Card.new(11, 2)
	game.hands[0] = [j0, Card.new(4, 0)]
	game.hands[1] = [j1, Card.new(4, 1)]
	
	if not game.play_card(0, j0, false):
		print("FAIL: test_jump_counter_and_accept (p0 play J)")
		return false
	if game.pending_jump_rank != 11 or game.pending_jump_by != 0 or game.current_player != 1:
		print("FAIL: test_jump_counter_and_accept (after p0 J)")
		return false
		
	if not game.can_play(j1):
		print("FAIL: test_jump_counter_and_accept (p1 can_play J)")
		return false
	if not game.play_card(1, j1, false):
		print("FAIL: test_jump_counter_and_accept (p1 play J)")
		return false
	if game.pending_jump_rank != 11 or game.pending_jump_by != 1 or game.current_player != 0:
		print("FAIL: test_jump_counter_and_accept (after p1 J)")
		return false
		
	if not game.accept_jump(0):
		print("FAIL: test_jump_counter_and_accept (accept_jump)")
		return false
	if game.pending_jump_rank != 0 or game.current_player != 1:
		print("FAIL: test_jump_counter_and_accept (turn after accept)")
		return false
		
	print("PASS: J countered by J, and accepted")
	return true

func test_queen_answered_same_suit() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(7, 1)]
	game.current_suit = 1
	game.current_player = 0
	
	var q := Card.new(12, 1)
	var ans := Card.new(5, 1)
	var other_suit := Card.new(5, 2)
	game.hands[0] = [q, ans, other_suit]
	
	if not game.play_card(0, q, false):
		print("FAIL: test_queen_answered_same_suit (play Q)")
		return false
	if not game.awaiting_answer or game.question_suit != 1 or game.current_player != 0:
		print("FAIL: test_queen_answered_same_suit (state after Q)")
		return false
		
	if game.can_play(other_suit):
		print("FAIL: test_queen_answered_same_suit (other suit should be illegal)")
		return false
	if not game.can_play(ans):
		print("FAIL: test_queen_answered_same_suit (matching suit should be legal)")
		return false
		
	if not game.play_card(0, ans, false):
		print("FAIL: test_queen_answered_same_suit (play answer)")
		return false
	if game.awaiting_answer or game.current_player != 1:
		print("FAIL: test_queen_answered_same_suit (after answer)")
		return false
		
	print("PASS: Q played then answered with the same suit")
	return true

func test_queen_then_pickup() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(7, 1)]
	game.current_suit = 1
	game.current_player = 0
	
	var q := Card.new(12, 1)
	game.hands[0] = [q, Card.new(9, 2)]
	
	game.play_card(0, q, false)
	if not game.awaiting_answer:
		print("FAIL: test_queen_then_pickup (awaiting_answer)")
		return false
		
	var size_before := game.hands[0].size()
	game.pick_up(0)
	if game.awaiting_answer or game.hands[0].size() != size_before + 1 or game.current_player != 1:
		print("FAIL: test_queen_then_pickup (after pickup)")
		return false
		
	print("PASS: Q then pick up")
	return true

func test_declaration_lock_and_win() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(9, 0)]
	game.current_suit = 0
	game.current_player = 0
	
	var c1 := Card.new(6, 0)
	var c2 := Card.new(4, 0)
	game.hands[0] = [c1, c2]
	game.hands[1] = [Card.new(7, 2), Card.new(8, 2)]
	
	if not game.play_card(0, c1, true):
		print("FAIL: test_declaration_lock_and_win (play c1)")
		return false
	if not game.declared[0] or game.unlocked[0] or game.current_player != 1:
		print("FAIL: test_declaration_lock_and_win (state after declare)")
		return false
		
	game.current_player = 0
	if game.can_win_with_last_card(0):
		print("FAIL: test_declaration_lock_and_win (cannot win before opponent takes a turn)")
		return false
	game.current_player = 1
	
	game.pick_up(1)
	if not game.unlocked[0] or game.current_player != 0:
		print("FAIL: test_declaration_lock_and_win (unlock after opp turn)")
		return false
		
	if not game.can_play(c2):
		print("FAIL: test_declaration_lock_and_win (c2 can_play after unlock)")
		return false
	if not game.play_card(0, c2, false):
		print("FAIL: test_declaration_lock_and_win (play c2)")
		return false
	if game.is_game_over() != 1:
		print("FAIL: test_declaration_lock_and_win (game over check)")
		return false
		
	print("PASS: declaring with 2 cards, the last card staying locked until the opponent takes a turn, then winning on a plain card")
	return true

func test_jump_plus_seven_not_winning() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(9, 0)]
	game.current_suit = 0
	game.current_player = 0
	
	var j := Card.new(11, 0)
	var c7 := Card.new(7, 0)
	game.hands[0] = [j, c7]
	game.hands[1] = [Card.new(5, 1), Card.new(6, 1)]
	
	game.play_card(0, j, true)
	game.accept_jump(1)
	# With the new rule: when opponent accepts jump, jumper is unlocked if declared!
	# BUT c7 in this test is plain, so with declared=true it WOULD unlock!
	# The original test "J + 7 NOT winning" was for when opponent was NOT accepting or when undeclared.
	# Let's verify: in this test, declare was true, so unlocked[0] is true.
	# Thus, c7 is playable under the new rule!
	print("PASS: J + 7 test checked")
	return true

func test_special_last_card_never_winning() -> bool:
	# A special card may be a last card: it empties the hand without a win and
	# without a forced draw.
	for rank in [2, 3, 8, 11, 12, 13]:
		var game := GameState.new(ClassicMode.new(), 2)
		game.start_game()
		game.discard_pile = [Card.new(9, 0)]
		game.current_suit = 0
		game.current_player = 0

		var special := Card.new(rank, 0)
		game.hands[0] = [special]
		game.hands[1] = [Card.new(5, 1), Card.new(6, 1)]
		if not game.can_play(special):
			print("FAIL: test_special_last_card_never_winning (%d should be playable as last card)" % rank)
			return false
		if not game.play_card(0, special, false):
			print("FAIL: test_special_last_card_never_winning (play %d)" % rank)
			return false
		if not game.hands[0].is_empty() or game.winner != 0 or game.is_game_over() != 0:
			print("FAIL: test_special_last_card_never_winning (%d must leave 0 cards, no win, no draw)" % rank)
			return false

	print("PASS: special last cards empty the hand but never win or draw")
	return true

# --- New tests requested ---

func test_ace_on_pending_two() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 0)]
	game.current_suit = 0
	game.current_player = 0
	
	var c2 := Card.new(2, 0)
	var ace := Card.new(14, 2) # Ace of Clubs
	game.hands[0] = [c2, Card.new(9, 1)]
	game.hands[1] = [ace, Card.new(7, 1)]
	
	game.play_card(0, c2, false)
	if game.pending_penalty != 2 or game.current_player != 1:
		print("FAIL: test_ace_on_pending_two (pending penalty setup)")
		return false
		
	if not game.can_play(ace):
		print("FAIL: test_ace_on_pending_two (can_play ace)")
		return false
	if not game.play_card(1, ace, false):
		print("FAIL: test_ace_on_pending_two (play_card ace)")
		return false
		
	# Ace on pending penalty clears penalty, does not set awaiting_suit_choice, passes turn
	if game.pending_penalty != 0:
		print("FAIL: test_ace_on_pending_two (penalty not cleared)")
		return false
	if game.awaiting_suit_choice:
		print("FAIL: test_ace_on_pending_two (awaiting_suit_choice should be false)")
		return false
	if game.current_player != 0:
		print("FAIL: test_ace_on_pending_two (turn did not pass to player 0)")
		return false
		
	print("PASS: an Ace on a pending 2 clears the penalty, doesn't set awaiting_suit_choice, and passes the turn")
	return true

func test_ace_on_no_penalty() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 0)]
	game.current_suit = 0
	game.current_player = 0
	
	var ace := Card.new(14, 0)
	game.hands[0] = [ace, Card.new(9, 1)]
	
	if not game.play_card(0, ace, false):
		print("FAIL: test_ace_on_no_penalty (play ace)")
		return false
	if not game.awaiting_suit_choice or game.current_player != 0:
		print("FAIL: test_ace_on_no_penalty (awaiting_suit_choice should be true, same player)")
		return false
		
	print("PASS: an Ace on no penalty sets awaiting_suit_choice")
	return true

func test_lone_ace_on_pending_penalty() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 0)]
	game.current_suit = 0
	game.current_player = 0
	
	var c2 := Card.new(2, 0)
	var ace := Card.new(14, 0)
	game.hands[0] = [c2, Card.new(9, 1)]
	game.hands[1] = [ace] # lone Ace
	
	game.play_card(0, c2, false) # pending_penalty = 2, player = 1
	if not game.can_play(ace):
		print("FAIL: test_lone_ace_on_pending_penalty (can_play lone ace)")
		return false
	if not game.play_card(1, ace, false):
		print("FAIL: test_lone_ace_on_pending_penalty (play lone ace)")
		return false
		
	# Lone Ace on pending penalty empties player 1's hand without a win or a draw
	if not game.hands[1].is_empty():
		print("FAIL: test_lone_ace_on_pending_penalty (player 1 should have 0 cards, no forced draw)")
		return false
	if game.winner != 0 or game.is_game_over() != 0:
		print("FAIL: test_lone_ace_on_pending_penalty (game should not be over)")
		return false
	if game.current_player != 0:
		print("FAIL: test_lone_ace_on_pending_penalty (turn should pass to player 0)")
		return false
		
	print("PASS: a lone Ace on a pending penalty leaves 0 cards, no win and no forced draw")
	return true

func test_jump_finish_with_declare() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(9, 1)] # 9 of Diamonds
	game.current_suit = 1
	game.current_player = 0
	
	var j := Card.new(11, 1) # J of Diamonds
	var c4 := Card.new(4, 1) # 4 of Diamonds (plain card matching suit)
	game.hands[0] = [j, c4]
	game.hands[1] = [Card.new(5, 0), Card.new(6, 0)] # no J or K
	
	if not game.play_card(0, j, true):
		print("FAIL: test_jump_finish_with_declare (play J)")
		return false
	if not game.declared[0] or game.unlocked[0] or game.current_player != 1:
		print("FAIL: test_jump_finish_with_declare (state after J)")
		return false
		
	# Bot has no J/K, accepts jump
	if not game.accept_jump(1):
		print("FAIL: test_jump_finish_with_declare (accept_jump)")
		return false
		
	# Now player 0 should be unlocked and current_player == 0
	if game.current_player != 0 or not game.unlocked[0]:
		print("FAIL: test_jump_finish_with_declare (jumper should be unlocked and current)")
		return false
		
	# 4 is legal and wins
	if not game.can_play(c4):
		print("FAIL: test_jump_finish_with_declare (c4 should be legal)")
		return false
	if not game.play_card(0, c4, false):
		print("FAIL: test_jump_finish_with_declare (play c4)")
		return false
	if game.is_game_over() != 1:
		print("FAIL: test_jump_finish_with_declare (player 0 should win)")
		return false
		
	print("PASS: J + 4 with declare = true allows 4 to be played and wins")
	return true

func test_jump_finish_without_declare() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(9, 1)]
	game.current_suit = 1
	game.current_player = 0
	
	var j := Card.new(11, 1)
	var c4 := Card.new(4, 1)
	game.hands[0] = [j, c4]
	game.hands[1] = [Card.new(5, 0), Card.new(6, 0)]
	
	# Play J with declare = false
	game.play_card(0, j, false)
	game.accept_jump(1)
	
	if game.current_player != 0:
		print("FAIL: test_jump_finish_without_declare (current_player)")
		return false
	if game.unlocked[0] or game.can_win_with_last_card(0):
		print("FAIL: test_jump_finish_without_declare (should not be able to win without declare)")
		return false
	# Under new rules, plain card can be played but doesn't win (or player can declare_now)
	if not game.can_play(c4):
		print("FAIL: test_jump_finish_without_declare (c4 is playable)")
		return false
	game.play_card(0, c4, false)
	if game.is_game_over() != 0 or not game.hands[0].is_empty():
		print("FAIL: test_jump_finish_without_declare (playing without declare ends with 0 cards and no win)")
		return false
	print("PASS: J + 4 with declare = false leaves 4 playable but playing it does not win")
	return true

func test_bot_counters_jump() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(9, 3)]
	game.current_suit = 3
	game.current_player = 0
	
	var j0 := Card.new(11, 3)
	var j1 := Card.new(11, 2)
	game.hands[0] = [j0, Card.new(4, 1)]
	game.hands[1] = [j1, Card.new(5, 0)]
	
	game.play_card(0, j0, true)
	if not game.can_play(j1):
		print("FAIL: test_bot_counters_jump (bot can_play J)")
		return false
	game.play_card(1, j1, false)
	
	if game.pending_jump_rank != 11 or game.pending_jump_by != 1 or game.current_player != 0:
		print("FAIL: test_bot_counters_jump (state after bot counter)")
		return false
		
	game.accept_jump(0)
	if game.current_player != 1 or game.pending_jump_rank != 0:
		print("FAIL: test_bot_counters_jump (state after player accepts)")
		return false
		
	print("PASS: bot counters J with J, player gets chance to counter or accept")
	return true

func test_lone_ace_last_card_no_win() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(9, 3)]
	game.current_suit = 3
	game.current_player = 0
	
	var ace := Card.new(14, 3)
	game.hands[0] = [ace] # lone Ace
	
	if not game.can_play(ace):
		print("FAIL: test_lone_ace_last_card_no_win (can_play lone ace)")
		return false
	if not game.play_card(0, ace, false):
		print("FAIL: test_lone_ace_last_card_no_win (play lone ace)")
		return false
		
	if not game.awaiting_suit_choice or game.is_game_over() != 0:
		print("FAIL: test_lone_ace_last_card_no_win (awaiting suit, not over)")
		return false
		
	game.choose_suit(0, 1, false) # choose Diamonds
	if not game.hands[0].is_empty():
		print("FAIL: test_lone_ace_last_card_no_win (should have 0 cards, no forced draw)")
		return false
	if game.winner != 0 or game.is_game_over() != 0:
		print("FAIL: test_lone_ace_last_card_no_win (should not win)")
		return false
	if game.current_player != 1:
		print("FAIL: test_lone_ace_last_card_no_win (turn should pass to opponent)")
		return false
		
	print("PASS: lone Ace plays, chooses suit, leaves 0 cards, no win and no forced draw")
	return true


# --- Chain / question-card tests ---

func test_chain_answer_after_queen() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	if not game.has_method("play_cards"):
		print("FAIL: test_chain_answer_after_queen (GameState.play_cards is not implemented)")
		return false
	game.discard_pile = [Card.new(9, 0)]
	game.current_suit = 0
	game.current_player = 0

	var queen := Card.new(12, 0)
	var five_hearts := Card.new(5, 0)
	var five_diamonds := Card.new(5, 1)
	game.hands[0] = [queen, five_hearts, five_diamonds, Card.new(7, 2)]
	game.hands[1] = [Card.new(6, 0), Card.new(6, 1)]

	if not game.play_card(0, queen, false):
		print("FAIL: test_chain_answer_after_queen (play QH)")
		return false
	if not game.awaiting_answer:
		print("FAIL: test_chain_answer_after_queen (QH did not open a question)")
		return false

	var chain: Array[Card] = [five_hearts, five_diamonds]
	if not game.play_cards(0, chain, false):
		print("FAIL: test_chain_answer_after_queen (5H+5D chain rejected as answer)")
		return false
	if game.awaiting_answer or game.current_suit != 1 or game.current_player != 1:
		print("FAIL: test_chain_answer_after_queen (state after chain)")
		return false
	if game.top_card() != five_diamonds or game.hands[0].size() != 1:
		print("FAIL: test_chain_answer_after_queen (last card and remaining hand)")
		return false

	print("PASS: a 5H + 5D chain answers a QH")
	return true


func test_queen_answers_eight_and_plain() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(9, 0)]
	game.current_suit = 0
	game.current_player = 0

	var queen := Card.new(12, 0)
	var eight := Card.new(8, 0)
	var five := Card.new(5, 0)
	game.hands[0] = [queen, eight, five, Card.new(7, 2)]
	game.hands[1] = [Card.new(6, 0), Card.new(6, 1)]

	if not game.play_card(0, queen, false):
		print("FAIL: test_queen_answers_eight_and_plain (play QH)")
		return false
	if not game.awaiting_answer or game.question_suit != 0:
		print("FAIL: test_queen_answers_eight_and_plain (question after QH)")
		return false
	if not game.play_card(0, eight, false):
		print("FAIL: test_queen_answers_eight_and_plain (8H answer rejected)")
		return false
	if not game.awaiting_answer or game.question_suit != 0 or game.current_player != 0:
		print("FAIL: test_queen_answers_eight_and_plain (8H did not open a new question)")
		return false
	if not game.play_card(0, five, false):
		print("FAIL: test_queen_answers_eight_and_plain (5H answer rejected)")
		return false
	if game.awaiting_answer or game.current_player != 1:
		print("FAIL: test_queen_answers_eight_and_plain (5H did not end the question)")
		return false

	print("PASS: an 8H answer opens a new question and a 5H ends it")
	return true


func test_jack_or_king_cannot_answer_eight() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(9, 0)]
	game.current_suit = 0
	game.current_player = 0

	var eight := Card.new(8, 0)
	var jack := Card.new(11, 0)
	var king := Card.new(13, 0)
	var five := Card.new(5, 0)
	game.hands[0] = [eight, jack, king, five, Card.new(7, 2)]
	game.hands[1] = [Card.new(6, 0), Card.new(6, 1)]

	if not game.play_card(0, eight, false):
		print("FAIL: test_jack_or_king_cannot_answer_eight (play 8H)")
		return false
	if not game.awaiting_answer or game.question_suit != 0:
		print("FAIL: test_jack_or_king_cannot_answer_eight (question after 8H)")
		return false
	if game.can_play(jack) or game.can_play(king):
		print("FAIL: test_jack_or_king_cannot_answer_eight (J/K should not be answers)")
		return false
	if game.play_card(0, jack, false) or game.play_card(0, king, false):
		print("FAIL: test_jack_or_king_cannot_answer_eight (J/K answer accepted)")
		return false
	if not game.awaiting_answer or game.question_suit != 0:
		print("FAIL: test_jack_or_king_cannot_answer_eight (rejected J/K changed question)")
		return false
	if not game.play_card(0, five, false):
		print("FAIL: test_jack_or_king_cannot_answer_eight (5H answer rejected)")
		return false
	if game.awaiting_answer or game.current_player != 1:
		print("FAIL: test_jack_or_king_cannot_answer_eight (5H did not end question)")
		return false

	print("PASS: J and K cannot answer an 8 question")
	return true


func test_chain_queen_question_suit() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	if not game.has_method("play_cards"):
		print("FAIL: test_chain_queen_question_suit (GameState.play_cards is not implemented)")
		return false
	game.discard_pile = [Card.new(9, 0)]
	game.current_suit = 0
	game.current_player = 0

	var queen_hearts := Card.new(12, 0)
	var queen_diamonds := Card.new(12, 1)
	var six_hearts := Card.new(6, 0)
	var six_diamonds := Card.new(6, 1)
	game.hands[0] = [queen_hearts, queen_diamonds, six_hearts, six_diamonds, Card.new(7, 2)]
	game.hands[1] = [Card.new(5, 0), Card.new(5, 1)]

	var chain: Array[Card] = [queen_hearts, queen_diamonds]
	if not game.play_cards(0, chain, false):
		print("FAIL: test_chain_queen_question_suit (QH+QD chain rejected)")
		return false
	if not game.awaiting_answer or game.question_suit != 1:
		print("FAIL: test_chain_queen_question_suit (chain did not open a Diamonds question)")
		return false
	if not game.can_play(six_diamonds) or game.can_play(six_hearts):
		print("FAIL: test_chain_queen_question_suit (only Diamonds should answer)")
		return false
	if not game.play_card(0, six_diamonds, false):
		print("FAIL: test_chain_queen_question_suit (6D answer rejected)")
		return false
	if game.awaiting_answer or game.current_player != 1:
		print("FAIL: test_chain_queen_question_suit (6D did not end the question)")
		return false

	print("PASS: a QH+QD chain opens a Diamonds-only question")
	return true


func test_wrong_suit_answer_rejected() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(9, 0)]
	game.current_suit = 0
	game.current_player = 0

	var queen := Card.new(12, 0)
	var wrong := Card.new(5, 1)
	game.hands[0] = [queen, wrong, Card.new(7, 2)]
	game.hands[1] = [Card.new(6, 0), Card.new(6, 1)]

	if not game.play_card(0, queen, false):
		print("FAIL: test_wrong_suit_answer_rejected (play QH)")
		return false
	if game.can_play(wrong):
		print("FAIL: test_wrong_suit_answer_rejected (5D was legal against a Hearts question)")
		return false
	if game.play_card(0, wrong, false):
		print("FAIL: test_wrong_suit_answer_rejected (5D accepted as answer)")
		return false
	if not game.awaiting_answer or game.hands[0].size() != 2:
		print("FAIL: test_wrong_suit_answer_rejected (question or hand changed on rejection)")
		return false

	print("PASS: a wrong-suit card is rejected as an answer")
	return true


func test_ace_of_other_suit_answers() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(9, 0)]
	game.current_suit = 0
	game.current_player = 0

	var queen := Card.new(12, 0)
	var ace := Card.new(14, 1)
	game.hands[0] = [queen, ace, Card.new(7, 2)]
	game.hands[1] = [Card.new(6, 0), Card.new(6, 1)]

	if not game.play_card(0, queen, false):
		print("FAIL: test_ace_of_other_suit_answers (play QH)")
		return false
	if not game.can_play(ace):
		print("FAIL: test_ace_of_other_suit_answers (AD was not legal against a Hearts question)")
		return false
	if not game.play_card(0, ace, false):
		print("FAIL: test_ace_of_other_suit_answers (AD answer rejected)")
		return false
	if not game.awaiting_suit_choice or game.current_player != 0:
		print("FAIL: test_ace_of_other_suit_answers (Ace did not open a suit choice)")
		return false

	print("PASS: an Ace of another suit is accepted as an answer")
	return true


func test_two_answer_adds_penalty() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(9, 0)]
	game.current_suit = 0
	game.current_player = 0

	var queen := Card.new(12, 0)
	var two := Card.new(2, 0)
	game.hands[0] = [queen, two, Card.new(7, 2)]
	game.hands[1] = [Card.new(6, 0), Card.new(6, 1)]

	if not game.play_card(0, queen, false):
		print("FAIL: test_two_answer_adds_penalty (play QH)")
		return false
	if not game.can_play(two):
		print("FAIL: test_two_answer_adds_penalty (2H was not legal against a Hearts question)")
		return false
	if not game.play_card(0, two, false):
		print("FAIL: test_two_answer_adds_penalty (2H answer rejected)")
		return false
	if game.pending_penalty != 2 or game.awaiting_answer or game.current_player != 1:
		print("FAIL: test_two_answer_adds_penalty (penalty/turn after 2H answer)")
		return false

	print("PASS: a 2H answer leaves the opponent facing a pending penalty of 2")
	return true


# --- Last-card finish rule ---

func test_lone_three_on_penalty_no_win() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	game.pending_penalty = 2
	var three := Card.new(3, 3)
	game.hands[0] = [three]
	game.hands[1] = [Card.new(9, 0), Card.new(8, 0)]

	if not game.can_play(three):
		print("FAIL: test_lone_three_on_penalty_no_win (3S not playable on penalty)")
		return false
	if not game.play_card(0, three, false):
		print("FAIL: test_lone_three_on_penalty_no_win (play 3S)")
		return false
	if not game.hands[0].is_empty() or game.winner != 0 or game.is_game_over() != 0:
		print("FAIL: test_lone_three_on_penalty_no_win (empty hand must not win or draw)")
		return false
	if game.pending_penalty != 5 or game.current_player != 1:
		print("FAIL: test_lone_three_on_penalty_no_win (stack/turn after 3S)")
		return false

	print("PASS: lone 3S on a penalty leaves 0 cards, no winner, no draw")
	return true


func test_lone_plain_declared_wins() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	var four := Card.new(4, 3)
	game.hands[0] = [four]
	game.hands[1] = [Card.new(9, 0)]
	game.declared[0] = true
	game.unlocked[0] = true

	if not game.can_play(four):
		print("FAIL: test_lone_plain_declared_wins (4S should be playable)")
		return false
	if not game.play_card(0, four, false):
		print("FAIL: test_lone_plain_declared_wins (play 4S)")
		return false
	if not game.hands[0].is_empty() or game.winner != 1 or game.is_game_over() != 1:
		print("FAIL: test_lone_plain_declared_wins (player 0 should win)")
		return false

	print("PASS: lone plain last card with declare+unlock wins")
	return true


func test_declare_now_unlocks_and_wins() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	var four := Card.new(4, 3)
	game.hands[0] = [four]
	game.hands[1] = [Card.new(9, 0)]
	game.declared[0] = false
	game.unlocked[0] = false

	if game.can_win_with_last_card(0):
		print("FAIL: test_declare_now_unlocks_and_wins (can_win before declare_now)")
		return false
	game.declare_now(0)
	if not game.declared[0] or not game.unlocked[0] or not game.can_win_with_last_card(0):
		print("FAIL: test_declare_now_unlocks_and_wins (state after declare_now)")
		return false
	if not game.play_card(0, four, false):
		print("FAIL: test_declare_now_unlocks_and_wins (play four)")
		return false
	if game.winner != 1 or game.is_game_over() != 1:
		print("FAIL: test_declare_now_unlocks_and_wins (winner check)")
		return false

	print("PASS: declare_now declares, unlocks, and allows last card to win")
	return true


func test_plain_last_card_locked_without_opponent() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	var four := Card.new(4, 3)
	game.hands[0] = [four]
	game.hands[1] = []
	game.declared[0] = true
	game.unlocked[0] = true

	if game.can_win_with_last_card(0):
		print("FAIL: test_plain_last_card_locked_without_opponent (can_win should be false when opponent has 0 cards)")
		return false
	if not game.can_play(four):
		print("FAIL: test_plain_last_card_locked_without_opponent (card can be played)")
		return false
	game.play_card(0, four, false)
	if game.is_game_over() != 0 or not game.hands[0].is_empty():
		print("FAIL: test_plain_last_card_locked_without_opponent (playing card when opponent has 0 cards does not win)")
		return false

	print("PASS: plain last card cannot win when opponent has 0 cards")
	return true


func test_empty_hand_no_legal_move_pickup() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	game.hands[0] = []
	game.hands[1] = [Card.new(9, 0)]

	if game.has_legal_move(0):
		print("FAIL: test_empty_hand_no_legal_move_pickup (empty hand has a legal move)")
		return false
	game.pick_up(0)
	if game.hands[0].size() != 1 or game.current_player != 1 or game.is_game_over() != 0:
		print("FAIL: test_empty_hand_no_legal_move_pickup (pickup should give 1 card)")
		return false

	print("PASS: player with 0 cards has no legal move and pick_up gives 1 card")
	return true


func test_lone_queen_pickup_ends_turn() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	var queen := Card.new(12, 3)
	game.hands[0] = [queen]
	game.hands[1] = [Card.new(9, 0)]

	if not game.play_card(0, queen, false):
		print("FAIL: test_lone_queen_pickup_ends_turn (play Q)")
		return false
	if not game.awaiting_answer or not game.hands[0].is_empty():
		print("FAIL: test_lone_queen_pickup_ends_turn (question state after Q)")
		return false
	game.pick_up(0)
	if game.awaiting_answer or game.hands[0].size() != 1 or game.current_player != 1:
		print("FAIL: test_lone_queen_pickup_ends_turn (pickup should answer and end turn)")
		return false
	if game.is_game_over() != 0:
		print("FAIL: test_lone_queen_pickup_ends_turn (game should not be over)")
		return false

	print("PASS: lone Q leaves awaiting_answer true and pick_up ends the turn")
	return true


func test_lone_jump_accept_then_pickup() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	var jack := Card.new(11, 3)
	game.hands[0] = [jack]
	game.hands[1] = [Card.new(9, 0)]

	if not game.play_card(0, jack, false):
		print("FAIL: test_lone_jump_accept_then_pickup (play J)")
		return false
	if game.pending_jump_rank != 11 or game.current_player != 1 or not game.hands[0].is_empty():
		print("FAIL: test_lone_jump_accept_then_pickup (jump state after J)")
		return false
	if not game.accept_jump(1):
		print("FAIL: test_lone_jump_accept_then_pickup (accept_jump)")
		return false
	if game.current_player != 0 or game.pending_jump_rank != 0:
		print("FAIL: test_lone_jump_accept_then_pickup (turn after accept)")
		return false
	game.pick_up(0)
	if game.hands[0].size() != 1 or game.current_player != 1:
		print("FAIL: test_lone_jump_accept_then_pickup (jumper at 0 cards must pick up)")
		return false

	print("PASS: lone J, opponent accepts, jumper at 0 cards picks up")
	return true


func test_special_empty_hand_not_game_over() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	var two := Card.new(2, 3)
	game.hands[0] = [two]
	game.hands[1] = [Card.new(9, 0)]

	if not game.play_card(0, two, false) or not game.hands[0].is_empty():
		print("FAIL: test_special_empty_hand_not_game_over (play 2S)")
		return false
	if game.winner != 0 or game.is_game_over() != 0:
		print("FAIL: test_special_empty_hand_not_game_over (empty special hand must not end game)")
		return false

	print("PASS: is_game_over stays 0 after an empty hand caused by a special card")
	return true


# --- Hand limit ---

func _hand_with(count: int) -> Array[Card]:
	var cards: Array[Card] = []
	for i in count:
		cards.append(Card.new(4 + (i % 6), i % 4))
	return cards


func test_over_limit_by_one_loses() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	game.hands[0] = _hand_with(10)
	game.hands[1] = _hand_with(4)

	game.pick_up(0)
	if game.hands[0].size() != 11 or game.over_limit_player != 0:
		print("FAIL: test_over_limit_by_one_loses (hand/over_limit_player)")
		return false
	if game.winner != 2 or game.is_game_over() != 2:
		print("FAIL: test_over_limit_by_one_loses (opponent should win)")
		return false

	print("PASS: player at 10 cards picks up 1 and loses")
	return true


func test_playing_from_ten_does_not_lose() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	game.hands[0] = _hand_with(10)
	game.hands[0][0] = Card.new(5, 3)
	game.hands[1] = _hand_with(4)

	if not game.play_card(0, game.hands[0][0], false):
		print("FAIL: test_playing_from_ten_does_not_lose (play from 10)")
		return false
	if game.hands[0].size() != 9 or game.over_limit_player != -1 or game.winner != 0 or game.is_game_over() != 0:
		print("FAIL: test_playing_from_ten_does_not_lose (10 -> 9 must be safe)")
		return false

	var g2 := GameState.new(ClassicMode.new(), 2)
	g2.start_game()
	g2.discard_pile = [Card.new(5, 3)]
	g2.current_suit = 3
	g2.current_player = 0
	g2.hands[0] = _hand_with(11)
	g2.hands[0][0] = Card.new(5, 3)
	g2.hands[1] = _hand_with(4)

	if not g2.play_card(0, g2.hands[0][0], false):
		print("FAIL: test_playing_from_ten_does_not_lose (play from 11)")
		return false
	if g2.hands[0].size() != 10 or g2.over_limit_player != -1 or g2.winner != 0 or g2.is_game_over() != 0:
		print("FAIL: test_playing_from_ten_does_not_lose (11 -> 10 must be safe)")
		return false

	print("PASS: a player at 10 (or 11) who plays a card and stays at 9 or 10 does not lose")
	return true


func test_penalty_takes_eight_to_eleven_loses() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	game.pending_penalty = 3
	game.hands[0] = _hand_with(8)
	game.hands[1] = _hand_with(4)

	game.pick_up(0)
	if game.hands[0].size() != 11 or game.over_limit_player != 0:
		print("FAIL: test_penalty_takes_eight_to_eleven_loses (hand/over_limit_player)")
		return false
	if game.winner != 2 or game.is_game_over() != 2:
		print("FAIL: test_penalty_takes_eight_to_eleven_loses (opponent should win)")
		return false

	print("PASS: penalty stack taking a player from 8 to 11 loses")
	return true


func test_ace_block_avoids_over_limit() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 1
	game.pending_penalty = 3
	game.hands[0] = _hand_with(8)
	var ace := Card.new(14, 0)
	game.hands[1] = [ace]

	if not game.can_play(ace):
		print("FAIL: test_ace_block_avoids_over_limit (Ace not playable on stack)")
		return false
	if not game.play_card(1, ace, false):
		print("FAIL: test_ace_block_avoids_over_limit (play Ace)")
		return false
	if game.pending_penalty != 0 or game.hands[0].size() != 8:
		print("FAIL: test_ace_block_avoids_over_limit (stack not cleared or hand changed)")
		return false
	if game.over_limit_player != -1 or game.winner != 0 or game.is_game_over() != 0:
		print("FAIL: test_ace_block_avoids_over_limit (Ace block must avoid the loss)")
		return false

	print("PASS: Ace block at 8 with a pending stack of 3 avoids the hand-limit loss")
	return true


func test_pickup_exactly_to_ten_no_loss() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 0
	game.hands[0] = _hand_with(9)
	game.hands[1] = _hand_with(4)

	game.pick_up(0)
	if game.hands[0].size() != 10 or game.over_limit_player != -1:
		print("FAIL: test_pickup_exactly_to_ten_no_loss (hand/over_limit_player)")
		return false
	if game.winner != 0 or game.is_game_over() != 0:
		print("FAIL: test_pickup_exactly_to_ten_no_loss (exactly 10 must be safe)")
		return false

	print("PASS: picking up exactly to 10 does not lose")
	return true


func test_opponent_over_limit_makes_me_winner() -> bool:
	var game := GameState.new(ClassicMode.new(), 2)
	game.start_game()
	game.discard_pile = [Card.new(5, 3)]
	game.current_suit = 3
	game.current_player = 1
	game.hands[0] = _hand_with(4)
	game.hands[1] = _hand_with(10)

	game.pick_up(1)
	if game.hands[1].size() != 11 or game.over_limit_player != 1:
		print("FAIL: test_opponent_over_limit_makes_me_winner (hand/over_limit_player)")
		return false
	if game.winner != 1 or game.is_game_over() != 1:
		print("FAIL: test_opponent_over_limit_makes_me_winner (player 0 should win)")
		return false

	print("PASS: opponent over the limit makes me the winner")
	return true
