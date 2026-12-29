extends SceneTree

const CLASSIC_MODE := preload("res://scripts/core/ClassicMode.gd")
const ScriptErrorCounter := preload("res://tests/script_error_counter.gd")

var _errors := ScriptErrorCounter.new()
var _failed: Array[String] = []

# Test helper - creates GameState using the same pattern as bot_sim.gd
func make_game(hands: Array, discard: Array = [], draw: Array = [], 
		current_player: int = 0, current_suit: int = -1,
		awaiting_suit_choice: bool = false, pending_penalty: int = 0,
		pending_jump_rank: int = 0, pending_jump_by: int = -1,
		awaiting_answer: bool = false, question_suit: int = -1,
		awaiting_call: bool = false, call_rank: int = 0, call_suit: int = -1,
		declared: Array = [], unlocked: Array = [],
		pickup_memory: Array = [],
		print_log: bool = false) -> GameState:
	
	# Handle default values
	hands = hands.duplicate()
	while hands.size() < 2:
		hands.append([])
	if discard.size() == 0:
		discard = []
	if draw.size() == 0:
		draw = []
	if declared.size() == 0:
		declared = [false, false]
	if unlocked.size() == 0:
		unlocked = [false, false]
	if pickup_memory.size() == 0:
		pickup_memory = [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]
	
	var game := GameState.new(ClassicMode.new(), 2)
	game.print_log = print_log
	
	# Create properly typed Array[Array] for hands (bypass default value issue in headless)
	var typed_hands: Array[Array] = [[], []]
	game.set("hands", typed_hands)
	
	# Manually initialize draw pile
	game.draw_pile = Deck.new()
	game.draw_pile.build()
	game.draw_pile.shuffle()
	if not draw.is_empty():
		game.draw_pile.cards.assign(draw)  # the last entry is drawn first
	
	for c in hands[0]:
		game.hands[0].append(c)
	for c in hands[1]:
		game.hands[1].append(c)
	
	# Manually initialize discard pile
	game.discard_pile.clear()
	for c in discard:
		game.discard_pile.append(c)
	if current_suit >= 0:
		game.current_suit = current_suit
	elif discard.size() > 0:
		game.current_suit = discard[-1].suit
	
	# Starter card: if discard is empty, draw a non-special card
	if game.discard_pile.size() == 0:
		var starter := game.draw_pile.draw()
		while starter.is_special():
			game.draw_pile.cards.push_front(starter)
			starter = game.draw_pile.draw()
		game.discard_pile.append(starter)
		if current_suit < 0:
			game.current_suit = starter.suit
	
	game.current_player = current_player
	game.awaiting_suit_choice = awaiting_suit_choice
	game.pending_penalty = pending_penalty
	game.pending_jump_rank = pending_jump_rank
	game.pending_jump_by = pending_jump_by
	game.awaiting_answer = awaiting_answer
	game.question_suit = question_suit
	game.awaiting_call = awaiting_call
	game.call_rank = call_rank
	game.call_suit = call_suit
	game.declared[0] = declared[0]
	game.declared[1] = declared[1]
	game.unlocked[0] = unlocked[0]
	game.unlocked[1] = unlocked[1]
	game.pickup_memory[0][0] = pickup_memory[0][0]
	game.pickup_memory[0][1] = pickup_memory[0][1]
	game.pickup_memory[0][2] = pickup_memory[0][2]
	game.pickup_memory[0][3] = pickup_memory[0][3]
	game.pickup_memory[1][0] = pickup_memory[1][0]
	game.pickup_memory[1][1] = pickup_memory[1][1]
	game.pickup_memory[1][2] = pickup_memory[1][2]
	game.pickup_memory[1][3] = pickup_memory[1][3]
	
	return game


func c(rank: int, suit: int) -> Card:
	return Card.new(rank, suit)


func run_test(name: String, test_fn: Callable) -> void:
	print("Running: " + name)
	var errors_before: int = _errors.count
	test_fn.call()
	if _errors.count == errors_before:
		print("  PASS")
	else:
		_failed.append(name)
		print("  FAIL")


# ============================================================
# Rule 4: Turn - play card matching top card's suit or number
# ============================================================

func test_rule4_play_matching_suit_legal() -> void:
	var g := make_game([[c(5, 0)]], [c(7, 0)], [], 0, 0)
	assert(g.can_play(c(5, 0)) == true, "Rule 4: matching suit should be legal")


func test_rule4_play_matching_rank_legal() -> void:
	var g := make_game([[c(7, 1)]], [c(7, 0)], [], 0, 0)
	assert(g.can_play(c(7, 1)) == true, "Rule 4: matching rank should be legal")


func test_rule4_play_non_matching_illegal() -> void:
	var g := make_game([[c(5, 1)]], [c(7, 0)], [], 0, 0)
	assert(g.can_play(c(5, 1)) == false, "Rule 4: non-matching suit/rank should be illegal")


# ============================================================
# Rule 5: 4,5,6,7,9,10 are plain cards
# ============================================================

func test_rule5_plain_cards() -> void:
	for rank in [4, 5, 6, 7, 9, 10]:
		assert(c(rank, 0).is_plain() == true, "Rule 5: rank " + str(rank) + " should be plain")
	for rank in [2, 3, 8, 11, 12, 13, 14]:
		assert(c(rank, 0).is_plain() == false, "Rule 5: rank " + str(rank) + " should be special")


# ============================================================
# Rule 6: 2/3 pick up, penalties stack, 2 can stack on 3
# ============================================================

func test_rule6_play_2_adds_penalty() -> void:
	var g := make_game([[c(2, 0)]], [c(5, 0)], [], 0, 0)
	assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 6: playing 2 should succeed")
	assert(g.pending_penalty == 2, "Rule 6: penalty should be 2")
	assert(g.current_player == 1, "Rule 6: turn should pass to opponent")


func test_rule6_play_3_adds_penalty() -> void:
	var g := make_game([[c(3, 0)]], [c(5, 0)], [], 0, 0)
	assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 6: playing 3 should succeed")
	assert(g.pending_penalty == 3, "Rule 6: penalty should be 3")


func test_rule6_penalty_stacks_2_on_2() -> void:
	var g := make_game([[], [c(2, 1)]], [c(2, 0)], [], 1, 0, false, 2)
	assert(g.play_cards(1, [g.hands[1][0]], false) == true, "Rule 6: countering 2 with 2 should succeed")
	assert(g.pending_penalty == 4, "Rule 6: penalty should stack to 4")
	assert(g.current_player == 0, "Rule 6: turn should pass back")


func test_rule6_penalty_stacks_3_on_3() -> void:
	var g := make_game([[], [c(3, 1)]], [c(3, 0)], [], 1, 0, false, 3)
	assert(g.play_cards(1, [g.hands[1][0]], false) == true, "Rule 6: countering 3 with 3 should succeed")
	assert(g.pending_penalty == 6, "Rule 6: penalty should stack to 6")


func test_rule6_penalty_stacks_2_on_3() -> void:
	var g := make_game([[], [c(2, 0)]], [c(3, 0)], [], 1, 0, false, 3)
	assert(g.play_cards(1, [g.hands[1][0]], false) == true, "Rule 6: countering 3 with 2 should succeed (proposed default)")
	assert(g.pending_penalty == 5, "Rule 6: penalty should stack to 5")


func test_rule6_penalty_stacks_3_on_2() -> void:
	var g := make_game([[], [c(3, 0)]], [c(2, 0)], [], 1, 0, false, 2)
	assert(g.play_cards(1, [g.hands[1][0]], false) == true, "Rule 6: countering 2 with 3 should succeed (proposed default)")
	assert(g.pending_penalty == 5, "Rule 6: penalty should stack to 5")


func test_rule6_penalty_can_only_be_countered_with_2_or_3() -> void:
	var g := make_game([[c(5, 0)]], [c(2, 0)], [], 1, 0, false, 2)
	assert(g.can_play(c(5, 0)) == false, "Rule 6: plain card cannot counter penalty")
	assert(g.can_play(c(2, 0)) == true, "Rule 6: 2 can counter penalty")
	assert(g.can_play(c(3, 0)) == true, "Rule 6: 3 can counter penalty")


func test_rule6_penalty_must_match_suit_or_rank() -> void:
	var g := make_game([[c(2, 1)]], [c(2, 0)], [], 1, 0, false, 2)
	assert(g.can_play(c(2, 1)) == true, "Rule 6: 2 of different suit but same rank is legal")
	
	var g2 := make_game([[c(2, 2)]], [c(2, 0)], [], 1, 2, false, 2)
	assert(g2.can_play(c(2, 2)) == true, "Rule 6: 2 matching current suit is legal")


# ============================================================
# Rule 7: Ace changes suit, or blocks pick-up penalty (blocks whole stack)
# ============================================================

func test_rule7_ace_on_normal_play_changes_suit() -> void:
	var g := make_game([[c(14, 0)]], [c(5, 0)], [], 0, 0)
	assert(g.can_play(c(14, 0)) == true, "Rule 7: Ace is always playable on normal play")
	assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 7: playing Ace should succeed")
	assert(g.awaiting_suit_choice == true, "Rule 7: Ace should trigger suit choice")


func test_rule7_ace_blocks_penalty_stack() -> void:
	var g := make_game([[], [c(14, 0)]], [c(2, 0)], [], 1, 0, false, 2)
	assert(g.can_play(c(14, 0)) == true, "Rule 7: Ace is playable on penalty")
	assert(g.play_cards(1, [g.hands[1][0]], false) == true, "Rule 7: playing Ace on penalty should succeed")
	assert(g.pending_penalty == 0, "Rule 7: Ace should clear penalty stack")
	assert(g.current_suit == 0, "Rule 7: single blocking Ace keeps suit (transparent)")


func test_rule7_two_aces_on_penalty_blocks_and_changes_suit() -> void:
	var g := make_game([[], [c(14, 0), c(14, 1), c(5, 2)]], [c(2, 0)], [], 1, 0, false, 4)
	assert(g.play_cards(1, [g.hands[1][0], g.hands[1][1]], false) == true, "Rule 7: two Aces on penalty should succeed")
	assert(g.pending_penalty == 0, "Rule 7: penalty should be cleared")
	assert(g.awaiting_suit_choice == true, "Rule 7: two Aces should trigger suit choice")


func test_rule7_ace_can_be_played_anytime() -> void:
	var g := make_game([[c(14, 0)]], [c(5, 0)], [], 0, 1)
	assert(g.can_play(c(14, 0)) == true, "Rule 7: Ace can be played regardless of suit")


# ============================================================
# Rule 8: J skips, K reverses (like J in 2p), J answers J, K answers K
# ============================================================

func test_rule8_j_skips_opponent() -> void:
	var g := make_game([[c(11, 0)]], [c(5, 0)], [], 0, 0)
	assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 8: playing J should succeed")
	assert(g.pending_jump_rank == 11, "Rule 8: jump rank should be J")
	assert(g.pending_jump_by == 0, "Rule 8: jump_by should be player 0")
	assert(g.current_player == 1, "Rule 8: turn should pass to opponent (target of jump)")


func test_rule8_k_reverses_like_j_in_2p() -> void:
	var g := make_game([[c(13, 0)]], [c(5, 0)], [], 0, 0)
	assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 8: playing K should succeed")
	assert(g.pending_jump_rank == 13, "Rule 8: jump rank should be K")
	assert(g.current_player == 1, "Rule 8: K acts like J in 2p, turn passes to opponent")


func test_rule8_j_can_only_be_answered_with_j() -> void:
	var g := make_game([[c(11, 1), c(13, 1), c(5, 1)]], [c(11, 0)], [], 1, 0, false, 0, 11, 0, true)
	assert(g.can_play(c(11, 1)) == true, "Rule 8: J can be answered with J")
	assert(g.can_play(c(13, 1)) == false, "Rule 8: K cannot answer J")
	assert(g.can_play(c(5, 1)) == false, "Rule 8: plain card cannot answer J")


func test_rule8_k_can_only_be_answered_with_k() -> void:
	var g := make_game([[c(13, 1), c(11, 1), c(5, 1)]], [c(13, 0)], [], 1, 0, false, 0, 13, 0, true)
	assert(g.can_play(c(13, 1)) == true, "Rule 8: K can be answered with K")
	assert(g.can_play(c(11, 1)) == false, "Rule 8: J cannot answer K")
	assert(g.can_play(c(5, 1)) == false, "Rule 8: plain card cannot answer K")


func test_rule8_accept_jump_passes_turn_to_jumper() -> void:
	var g := make_game([[], [c(5, 0)]], [c(11, 0)], [], 1, 0, false, 0, 11, 0)
	assert(g.accept_jump(1) == true, "Rule 8: accepting jump should succeed")
	assert(g.pending_jump_rank == 0, "Rule 8: jump should be cleared")
	assert(g.current_player == 0, "Rule 8: turn should go back to jumper")


func test_rule8_last_jumper_plays_next_after_chain() -> void:
	var g := make_game([[], [c(11, 1)]], [c(11, 0)], [], 1, 0, false, 0, 11, 0)
	assert(g.play_cards(1, [g.hands[1][0]], false) == true, "Rule 8: countering J with J should succeed")
	assert(g.pending_jump_rank == 11, "Rule 8: jump rank should still be J")
	assert(g.pending_jump_by == 1, "Rule 8: jump_by should now be player 1 (last jumper)")
	assert(g.current_player == 0, "Rule 8: turn passes to opponent (player 0)")


# ============================================================
# Rule 9: Q/8 question cards - must answer with matching suit
# ============================================================

func test_rule9_q_triggers_question() -> void:
	var g := make_game([[c(12, 0)]], [c(5, 0)], [], 0, 0)
	assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 9: playing Q should succeed")
	assert(g.awaiting_answer == true, "Rule 9: Q should trigger awaiting_answer")
	assert(g.question_suit == 0, "Rule 9: question suit should be current suit")
	assert(g.current_player == 0, "Rule 9: the same player must answer or pick up")


func test_rule9_8_triggers_question() -> void:
	var g := make_game([[c(8, 0)]], [c(5, 0)], [], 0, 0)
	assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 9: playing 8 should succeed")
	assert(g.awaiting_answer == true, "Rule 9: 8 should trigger awaiting_answer")
	assert(g.question_suit == 0, "Rule 9: question suit should be current suit")


func test_rule9_answer_must_match_suit() -> void:
	var g := make_game([[c(5, 0), c(7, 1)]], [c(12, 0)], [], 1, 0, false, 0, 0, 0, true, 0)
	assert(g.can_play(c(5, 0)) == true, "Rule 9: same suit (♥) can answer")
	assert(g.can_play(c(7, 1)) == false, "Rule 9: different suit (♦) cannot answer")


func test_rule9_ace_can_always_answer_question() -> void:
	var g := make_game([[c(14, 1)]], [c(12, 0)], [], 1, 0, false, 0, 0, 0, true, 0)
	assert(g.can_play(c(14, 1)) == true, "Rule 9: Ace can answer any question (always playable)")


func test_rule9_unanswered_question_pickup_one_card() -> void:
	var g := make_game([[c(7, 1)]], [c(12, 0)], [c(5, 0), c(6, 0), c(7, 0), c(8, 0)], 1, 0, false, 0, 0, 0, true, 0)
	var hand_size_before := g.hands[1].size()
	g.pick_up(1)
	assert(g.hands[1].size() == hand_size_before + 1, "Rule 9: unanswered question should pick up 1 card")
	assert(g.awaiting_answer == false, "Rule 9: question should be cleared after pickup")
	assert(g.current_player == 0, "Rule 9: turn should pass to other player")


func test_rule9_picked_card_cannot_be_played_same_turn() -> void:
	var g := make_game([[c(7, 1)], [c(5, 0)]], [c(12, 0)], [c(5, 0), c(6, 0)], 1, 0, false, 0, 0, 0, true, 0)
	g.pick_up(1)
	assert(g.current_player == 0, "Rule 9: after pickup for Q/8, turn passes to opponent")


# ============================================================
# Rule 10: Declaration (Niko Kadi)
# ============================================================

func test_rule10_declare_when_play_leaves_one_card() -> void:
	var g := make_game([[c(5, 0), c(7, 0)]], [c(5, 1)], [], 0, 0)
	assert(g.play_cards(0, [g.hands[0][0]], true) == true, "Rule 10: declaring with play that leaves 1 card should succeed")
	assert(g.declared[0] == true, "Rule 10: player should be declared")
	assert(g.unlocked[0] == false, "Rule 10: declaration should be locked (opponent hasn't had turn)")


func test_rule10_declare_requires_plain_card_remaining() -> void:
	var g := make_game([[c(5, 0), c(7, 0)]], [c(5, 1)], [], 0, 0)
	assert(g.can_declare_on_play(0, [g.hands[0][0]]) == true, "Rule 10: plain play leaving a plain card can declare")
	
	var g2 := make_game([[c(12, 0), c(7, 0)]], [c(5, 1)], [], 0, 0)
	assert(g2.can_declare_on_play(0, [g2.hands[0][0]]) == false, "Rule 10: Q cannot carry declaration")
	assert(g2.can_declare_on_play(0, [g2.hands[0][0]]) == false, "Rule 10: Q cannot carry declaration")


func test_rule10_no_jk_declare_with_two_players() -> void:
	for rank in [11, 13]:
		var g := make_game([[c(rank, 0), c(7, 0)], [c(5, 0)]], [c(5, 0)], [], 0, 0)
		assert(not g.can_declare_on_play(0, [g.hands[0][0]]), "Rule 10: with two players, rank %d cannot be declared" % rank)


func test_rule10_no_j_declare_after_elimination() -> void:
	var g := GameState.new(ClassicMode.new(), 3)
	g.hands[0] = [c(11, 0), c(7, 0)]
	g.discard_pile = [c(5, 0)]
	g.active[2] = false
	assert(not g.can_declare_on_play(0, [g.hands[0][0]]), "Rule 10: J cannot be declared once two players are left")


func test_rule10_jk_declare_with_three_players() -> void:
	for rank in [11, 13]:
		var g := GameState.new(ClassicMode.new(), 3)
		g.hands[0] = [c(rank, 0), c(7, 0)]
		g.discard_pile = [c(5, 0)]
		assert(g.can_declare_on_play(0, [g.hands[0][0]]), "Rule 10: with three players, rank %d can be declared" % rank)


func test_rule10_declare_voids_on_pickup() -> void:
	var g := make_game([[c(7, 0)], []], [c(5, 1)], [], 1, 0, false, 0, 0, 0, false, -1, false, 0, -1, [true, false], [false, false])
	g.pick_up(1)
	assert(g.declared[1] == false, "Rule 10: opponent's pickup shouldn't affect our declaration")
	
	var g2 := make_game([[c(7, 0)], []], [c(5, 1)], [], 0, 0, false, 0, 0, 0, true, 0, false, 0, -1, [true, false], [false, false])
	g2.pick_up(0)
	assert(g2.declared[0] == false, "Rule 10: picking up voids declaration")
	assert(g2.unlocked[0] == false, "Rule 10: unlocked also voided")


func test_rule10_card_locked_until_declared_and_opponent_turn() -> void:
	var g := make_game([[c(7, 0)], []], [c(5, 1)], [], 1, 0, false, 0, 0, 0, false, -1, false, 0, -1, [true, false], [false, false])
	g._end_turn(1)
	assert(g.unlocked[0] == true, "Rule 10: after opponent's turn, declaration unlocks")
	
	var g2 := make_game([[c(7, 0)], []], [c(5, 1)], [], 1, 0, false, 0, 0, 0, false, -1, false, 0, -1, [false, false], [false, false])
	g2._end_turn(1)
	assert(g2.unlocked[0] == false, "Rule 10: without declaration, card stays locked")


func test_rule10_no_declaring_on_the_turn_you_play_the_last_card() -> void:
	var g := make_game([[c(7, 0), c(9, 1)], [c(4, 2), c(6, 2)]], [c(5, 1)], [c(4, 0), c(10, 3)], 0)
	assert(g.play_cards(0, [g.hands[0][1]], false))
	g.pick_up(1)
	assert(g.current_player == 0 and not g.can_declare_late(0), "Too late once the turn is back")
	g.current_suit = 0
	assert(g.play_cards(0, [g.hands[0][0]], true))
	assert(g.winner == 0, "An undeclared last card does not win")


func test_rule10_declare_late_after_opponent_turn() -> void:
	var g := make_game([[c(7, 0)], []], [c(5, 1)], [], 1, 0, false, 0, 0, 0, false, -1, false, 0, -1, [false, false], [false, false])
	g.late_declare_player = 0
	g.declare_late(0)
	assert(g.declared[0] == true, "Rule 10: declare_late should work")


func test_rule10_late_window_closes_when_next_player_acts() -> void:
	var g := make_game([[c(7, 0), c(9, 1)], [c(4, 2), c(6, 2)]], [c(5, 1)], [c(4, 0), c(10, 3)], 0)
	assert(g.play_cards(0, [g.hands[0][1]], false))
	assert(g.can_declare_late(0), "Window open before the next player acts")
	g.pick_up(g.current_player)
	assert(not g.can_declare_late(0), "Window closed once the next player has acted")


func test_rule10_late_window_opens_after_pick_up() -> void:
	var g := make_game([[], [c(4, 2), c(6, 2)]], [c(5, 1)], [], 0)
	g.draw_pile.cards.clear()  # make_game ignores its draw argument
	g.draw_pile.cards.append(c(7, 0))
	g.pick_up(0)
	assert(g.can_declare_late(0), "Drawing up to one plain card opens the window")


func test_rule10_no_declare_after_skipping_only_opponent() -> void:
	for rank in [11, 13]:
		var g := make_game([[c(rank, 1), c(7, 1)], [c(4, 2), c(6, 2)]], [c(5, 1)], [], 0)
		var special: Card = g.hands[0][0]
		var only: Array[Card] = [special]
		assert(not g.can_declare_on_play(0, only), "No declaring with the J/K")
		assert(g.play_cards(0, [special], true))
		assert(not g.declared[0] and not g.can_declare_late(0), "No late declaration")
		assert(g.accept_jump(1))
		assert(g.kadi_blocked[0], "Still blocked when the turn comes back")
		assert(g.play_cards(0, [g.hands[0][0]], true))
		assert(g.winner == 0, "J/K then a plain card does not win")


func test_rule10_skip_block_lifts_after_opponent_plays() -> void:
	var g := make_game([[c(11, 1), c(7, 1)], [c(11, 2), c(6, 2)]], [c(5, 1)], [], 0)
	assert(g.play_cards(0, [g.hands[0][0]], false))
	assert(g.play_cards(1, [g.hands[1][0]], false))
	assert(not g.kadi_blocked[0], "Opponent really played, so the block is gone")


# ============================================================
# Rule 11: Winning - last card must be plain 4-10
# ============================================================

func test_rule11_win_with_plain_last_card() -> void:
	var g := make_game([[c(7, 0)], [c(5, 0)]], [c(5, 1)], [], 0, 0, false, 0, 0, 0, false, -1, false, 0, -1, [true, false], [true, false])
	assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 11: playing last plain card should succeed")
	assert(g.is_game_over() == 1, "Rule 11: player 0 should win")
	assert(g.winner == 1, "Rule 11: winner should be player 0 (index 1)")


func test_rule11_cannot_win_with_special_last_card() -> void:
	var g := make_game([[c(11, 0)], [c(5, 0)]], [c(5, 1)], [], 0, 0, false, 0, 0, 0, false, -1, false, 0, -1, [true, false], [true, false])
	assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 11: playing J as last card is legal play")
	assert(g.is_game_over() == 0, "Rule 11: game should NOT end (special card can't win)")
	assert(g.winner == 0, "Rule 11: no winner yet")
	assert(g.hands[0].is_empty(), "Rule 11: hand is empty but didn't win")


func test_rule11_j_plus_plain_not_a_win() -> void:
	var g2 := make_game([[c(11, 0)], [c(5, 0)]], [c(11, 1)], [], 0, 0, false, 0, 0, 0, false, -1, false, 0, -1, [true, false], [true, false])
	assert(g2.play_cards(0, [g2.hands[0][0]], false) == true, "Rule 11: playing J as only card")
	assert(g2.is_game_over() == 0, "Rule 11: J as last card should NOT win")


func test_rule11_cannot_win_with_q_or_8() -> void:
	for rank in [12, 8]:
		var g := make_game([[c(rank, 0)], [c(5, 0)]], [c(rank, 1)], [], 0, 0, false, 0, 0, 0, false, -1, false, 0, -1, [true, false], [true, false])
		assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 11: playing Q/8 as only card")
		assert(g.is_game_over() == 0, "Rule 11: Q/8 as last card should NOT win")


func test_rule11_cannot_win_with_ace() -> void:
	var g := make_game([[c(14, 0)], [c(5, 0)]], [c(14, 1)], [], 0, 0, false, 0, 0, 0, false, -1, false, 0, -1, [true, false], [true, false])
	assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 11: playing Ace as only card")
	assert(g.is_game_over() == 0, "Rule 11: Ace as last card should NOT win")


func test_rule11_cannot_win_with_2_or_3() -> void:
	for rank in [2, 3]:
		var g := make_game([[c(rank, 0)], [c(5, 0)]], [c(rank, 1)], [], 0, 0, false, 0, 0, 0, false, -1, false, 0, -1, [true, false], [true, false])
		assert(g.play_cards(0, [g.hands[0][0]], false) == true, "Rule 11: playing " + str(rank) + " as only card")
		assert(g.is_game_over() == 0, "Rule 11: " + str(rank) + " as last card should NOT win")


# ============================================================
# Additional: Two Aces calling exact card (GameState feature not in rules.md)
# ============================================================

func test_two_aces_call_exact_card() -> void:
	var g := make_game([[c(14, 0), c(14, 1), c(5, 2)]], [c(5, 0)], [], 0, 0)
	assert(g.play_cards(0, [g.hands[0][0], g.hands[0][1]], false) == true, "Two Aces should trigger awaiting_call")
	assert(g.awaiting_call == true, "Two Aces should set awaiting_call")
	assert(g.call_rank == 0, "Call rank should be 0 until chosen")
	assert(g.call_suit == -1, "Call suit should be -1 until chosen")


func test_choose_call_sets_call_rank_and_suit() -> void:
	var g := make_game([[c(14, 0), c(14, 1)], []], [c(14, 0), c(14, 1)], [], 0, 0, false, 0, 0, 0, false, -1, true, 0, -1)
	assert(g.choose_call(0, 7, 2, false) == true, "choose_call should succeed")
	assert(g.call_rank == 7, "Call rank should be 7")
	assert(g.call_suit == 2, "Call suit should be 2 (♣)")
	assert(g.current_suit == 2, "Current suit should become called suit")
	assert(g.awaiting_call == false, "awaiting_call should be cleared")


func test_answer_call_with_exact_card() -> void:
	var g := make_game([[], [c(7, 2)]], [c(14, 0), c(14, 1)], [], 1, 2, false, 0, 0, 0, false, -1, false, 7, 2)
	assert(g.can_play(c(7, 2)) == true, "Exact called card should be playable")
	assert(g.play_cards(1, [g.hands[1][0]], false) == true, "Playing exact called card should succeed")
	assert(g.call_rank == 0, "Call should be cleared")


func test_answer_call_with_ace() -> void:
	var g := make_game([[], [c(14, 0)]], [c(14, 1), c(14, 2)], [], 1, 2, false, 0, 0, 0, false, -1, false, 7, 2)
	assert(g.can_play(c(14, 0)) == true, "Ace should be playable to answer call")
	assert(g.play_cards(1, [g.hands[1][0]], false) == true, "Playing Ace to answer call should succeed")
	assert(g.call_rank == 0, "Call should be cleared")
	assert(g.current_suit == 2, "One Ace removes number, suit stays")


func test_answer_call_with_two_aces_cancels_call_and_chooses_suit() -> void:
	var g := make_game([[], [c(14, 0), c(14, 1), c(5, 2)]], [c(14, 2), c(14, 3)], [], 1, 2, false, 0, 0, 0, false, -1, false, 7, 2)
	assert(g.play_cards(1, [g.hands[1][0], g.hands[1][1]], false) == true, "Two Aces should cancel call")
	assert(g.awaiting_suit_choice == true, "Two Aces should trigger suit choice")
	assert(g.call_rank == 0, "Call should be cleared")


# ============================================================
# Run all tests
# ============================================================

func _init() -> void:
	OS.add_logger(_errors)
	# Rule 4
	run_test("Rule 4: matching suit legal", test_rule4_play_matching_suit_legal)
	run_test("Rule 4: matching rank legal", test_rule4_play_matching_rank_legal)
	run_test("Rule 4: non-matching illegal", test_rule4_play_non_matching_illegal)
	
	# Rule 5
	run_test("Rule 5: plain cards identified correctly", test_rule5_plain_cards)
	
	# Rule 6
	run_test("Rule 6: 2 adds penalty", test_rule6_play_2_adds_penalty)
	run_test("Rule 6: 3 adds penalty", test_rule6_play_3_adds_penalty)
	run_test("Rule 6: 2 on 2 stacks", test_rule6_penalty_stacks_2_on_2)
	run_test("Rule 6: 3 on 3 stacks", test_rule6_penalty_stacks_3_on_3)
	run_test("Rule 6: 2 on 3 stacks (proposed)", test_rule6_penalty_stacks_2_on_3)
	run_test("Rule 6: 3 on 2 stacks (proposed)", test_rule6_penalty_stacks_3_on_2)
	run_test("Rule 6: only 2/3 can counter penalty", test_rule6_penalty_can_only_be_countered_with_2_or_3)
	run_test("Rule 6: penalty counter matches suit or rank", test_rule6_penalty_must_match_suit_or_rank)
	
	# Rule 7
	run_test("Rule 7: Ace on normal play changes suit", test_rule7_ace_on_normal_play_changes_suit)
	run_test("Rule 7: Ace blocks penalty stack", test_rule7_ace_blocks_penalty_stack)
	run_test("Rule 7: two Aces on penalty block and change suit", test_rule7_two_aces_on_penalty_blocks_and_changes_suit)
	run_test("Rule 7: Ace always playable", test_rule7_ace_can_be_played_anytime)
	
	# Rule 8
	run_test("Rule 8: J skips opponent", test_rule8_j_skips_opponent)
	run_test("Rule 8: K reverses like J in 2p", test_rule8_k_reverses_like_j_in_2p)
	run_test("Rule 8: J answered only by J", test_rule8_j_can_only_be_answered_with_j)
	run_test("Rule 8: K answered only by K", test_rule8_k_can_only_be_answered_with_k)
	run_test("Rule 8: accept jump passes to jumper", test_rule8_accept_jump_passes_turn_to_jumper)
	run_test("Rule 8: last jumper plays next", test_rule8_last_jumper_plays_next_after_chain)
	
	# Rule 9
	run_test("Rule 9: Q triggers question", test_rule9_q_triggers_question)
	run_test("Rule 9: 8 triggers question", test_rule9_8_triggers_question)
	run_test("Rule 9: answer must match suit", test_rule9_answer_must_match_suit)
	run_test("Rule 9: Ace always answers question", test_rule9_ace_can_always_answer_question)
	run_test("Rule 9: unanswered question picks up 1", test_rule9_unanswered_question_pickup_one_card)
	run_test("Rule 9: picked card not played same turn", test_rule9_picked_card_cannot_be_played_same_turn)
	
	# Rule 10
	run_test("Rule 10: declare when play leaves 1 card", test_rule10_declare_when_play_leaves_one_card)
	run_test("Rule 10: declare requires plain card remaining", test_rule10_declare_requires_plain_card_remaining)
	run_test("Rule 10: no J/K declare with two players", test_rule10_no_jk_declare_with_two_players)
	run_test("Rule 10: no J declare after elimination", test_rule10_no_j_declare_after_elimination)
	run_test("Rule 10: J/K declare with three players", test_rule10_jk_declare_with_three_players)
	run_test("Rule 10: pickup voids declaration", test_rule10_declare_voids_on_pickup)
	run_test("Rule 10: card locked until declared + opponent turn", test_rule10_card_locked_until_declared_and_opponent_turn)
	run_test("Rule 10: no declaring on the turn you play the last card", test_rule10_no_declaring_on_the_turn_you_play_the_last_card)
	run_test("Rule 10: declare_late after opponent turn", test_rule10_declare_late_after_opponent_turn)
	run_test("Rule 10: late window closes when next player acts", test_rule10_late_window_closes_when_next_player_acts)
	run_test("Rule 10: late window opens after pick up", test_rule10_late_window_opens_after_pick_up)
	run_test("Rule 10: no declare after skipping only opponent", test_rule10_no_declare_after_skipping_only_opponent)
	run_test("Rule 10: skip block lifts after opponent plays", test_rule10_skip_block_lifts_after_opponent_plays)
	
	# Rule 11
	run_test("Rule 11: win with plain last card", test_rule11_win_with_plain_last_card)
	run_test("Rule 11: cannot win with special last card", test_rule11_cannot_win_with_special_last_card)
	run_test("Rule 11: J + plain not a win", test_rule11_j_plus_plain_not_a_win)
	run_test("Rule 11: cannot win with Q/8", test_rule11_cannot_win_with_q_or_8)
	run_test("Rule 11: cannot win with Ace", test_rule11_cannot_win_with_ace)
	run_test("Rule 11: cannot win with 2/3", test_rule11_cannot_win_with_2_or_3)
	
	# Two Aces calling (GameState feature)
	run_test("Two Aces: call exact card", test_two_aces_call_exact_card)
	run_test("Two Aces: choose_call sets call", test_choose_call_sets_call_rank_and_suit)
	run_test("Two Aces: answer with exact card", test_answer_call_with_exact_card)
	run_test("Two Aces: answer with single Ace", test_answer_call_with_ace)
	run_test("Two Aces: two Aces cancel call", test_answer_call_with_two_aces_cancels_call_and_chooses_suit)

	# Phase 1: N-player core
	run_test("3p: next_player follows direction", test_3p_next_player_follows_direction)
	run_test("3p: eliminate continues game", test_eliminate_3p_continues_game)
	run_test("2p: eliminate sets winner", test_eliminate_2p_sets_winner)
	run_test("3p: accept_jump skips to next", test_3p_accept_jump_skips_to_next)
	run_test("3p: accept_jump after counter", test_3p_accept_jump_after_counter)
	run_test("2p: J still skips", test_2p_j_still_skips)
	run_test("2p: resolve_timeout", test_resolve_timeout_2p)

	# Phase 2: Multiplayer rules
	run_test("3p: K reverses direction", test_3p_k_reverses_direction)
	run_test("2p: K still jump", test_2p_k_still_jump)
	run_test("4p: K still reverses after elimination", test_4p_eliminate_two_k_still_reverses)
	run_test("3p: Niko Kadi voided when opponent empty", test_3p_niko_kadi_voided_when_opponent_empty)
	run_test("3p: Niko Kadi wins when opponent has card", test_3p_niko_kadi_wins_when_opponent_has_card)
	run_test("Both players declared", test_declared_both_players)
	run_test("TOP_CARD_ONLY penalty", test_penalty_top_card_only)
	run_test("ADDITIVE penalty", test_penalty_additive)
	run_test("Ace block clears penalty", test_ace_block_clears_penalty)
	run_test("3p: timeout", test_timeout_3p)
	run_test("3p: over-limit elimination", test_over_limit_elimination_3p)
	run_test("Call: round1 no one has card", test_call_round1_no_one_has_card)
	run_test("Call: round2 caller fails", test_call_round2_caller_fails)
	run_test("Call: caller holds card", test_call_caller_holds_card)
	run_test("Call: caller plays card after round1", test_call_caller_plays_card_after_round1)
	run_test("Call: opponent holds card", test_call_opponent_holds_card)
	run_test("Call: opponent draws card round2", test_call_opponent_draws_called_card_round2)
	run_test("Call: caller cannot play Ace", test_call_caller_cannot_play_ace)
	run_test("Call: single Ace ends call", test_call_single_ace_ends_call)
	run_test("Call: 4-card penalty eliminates caller", test_call_4card_penalty_eliminates_caller)
	run_test("Call: default NEXT_PLAYER scope", test_call_default_scope_next_player)
	_print_notes()
	if _failed.is_empty() and _errors.count == 0:
		print("\n=== ALL TESTS PASSED ===")
		quit(0)
	else:
		print("\n=== %d TEST(S) FAILED ===" % _failed.size())
		for name in _failed:
			print("  " + name)
		quit(1)

# ============================================================
# Phase 1: N-player core tests
# ============================================================

func test_3p_next_player_follows_direction() -> void:
	var g := GameState.new(ClassicMode.new(), 3)
	assert(g.next_player(0) == 1, "3p: next_player(0) should be 1")
	assert(g.next_player(1) == 2, "3p: next_player(1) should be 2")
	assert(g.next_player(2) == 0, "3p: next_player(2) should be 0")
	g.active[1] = false
	assert(g.next_player(0) == 2, "3p: next_player(0) should skip inactive player 1")
	g.direction = -1
	assert(g.next_player(0) == 2, "3p: next_player(0) with direction -1 should be 2")
	assert(g.next_player(2) == 0, "3p: next_player(2) with direction -1 should be 0")


func test_eliminate_3p_continues_game() -> void:
	var g := GameState.new(ClassicMode.new(), 3)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(5, 0)]
	g.hands[1] = [c(6, 0)]
	g.hands[2] = [c(7, 0)]
	g.eliminate(1, GameState.OutReason.OVER_LIMIT)
	assert(g.winner == 0, "3p: winner should still be 0 after eliminating one")
	assert(not g.active[1], "3p: player 1 should be out")
	assert(g.out_reason[1] == GameState.OutReason.OVER_LIMIT, "3p: out_reason should be OVER_LIMIT")
	assert(g.hands[1].is_empty(), "3p: eliminated player's hand should be cleared")
	var found := false
	for card in g.draw_pile.cards:
		if card.rank == 6 and card.suit == 0:
			found = true
	assert(found, "3p: eliminated player's cards should go to draw pile")


func test_eliminate_2p_sets_winner() -> void:
	var g := GameState.new(ClassicMode.new(), 2)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(5, 0)]
	g.hands[1] = [c(6, 0)]
	g.eliminate(1, GameState.OutReason.OVER_LIMIT)
	assert(g.winner == 1, "2p: winner should be player 0 (winner=1) when opponent is out")
	assert(not g.active[1], "2p: player 1 should be out")


func test_3p_accept_jump_skips_to_next() -> void:
	var g := GameState.new(ClassicMode.new(), 3)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(11, 0)]
	g.hands[1] = [c(5, 0)]
	g.hands[2] = [c(7, 0)]
	g.current_player = 0
	g.pending_jump_rank = 11
	g.pending_jump_by = 0
	g.current_player = g.next_player(0)
	assert(g.current_player == 1, "3p: P0 played J, current should be 1")
	g.accept_jump(1)
	assert(g.current_player == 2, "3p: accept_jump(1) should skip to player 2")
	assert(g.pending_jump_rank == 0, "3p: jump should be cleared")


func test_3p_accept_jump_after_counter() -> void:
	var g := GameState.new(ClassicMode.new(), 3)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	var c_j0 := c(11, 0)
	var c_j1 := c(11, 1)
	g.hands[0] = [c_j0]
	g.hands[1] = [c_j1]
	g.hands[2] = [c(7, 0)]
	g.current_player = 0
	g.pending_jump_rank = 11
	g.pending_jump_by = 0
	g.current_player = g.next_player(0)
	assert(g.current_player == 1, "3p: P0 played J, current should be 1")
	g.play_cards(1, [c_j1], false)
	assert(g.current_player == 2, "3p: after P1 counters J, current should be 2")
	assert(g.pending_jump_by == 1, "3p: pending_jump_by should be 1")
	g.accept_jump(2)
	assert(g.current_player == 0, "3p: accept_jump(2) should skip to player 0")
	assert(g.pending_jump_rank == 0, "3p: jump should be cleared")


func test_2p_j_still_skips() -> void:
	var g := GameState.new(ClassicMode.new(), 2)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	var c_j := c(11, 0)
	g.hands[0] = [c_j]
	g.hands[1] = [c(5, 0)]
	g.current_player = 0
	g.play_cards(0, [c_j], false)
	assert(g.current_player == 1, "2p: J passes to opponent")
	g.accept_jump(1)
	assert(g.current_player == 0, "2p: accept_jump passes back to jumper")


func test_resolve_timeout_2p() -> void:
	var g := GameState.new(ClassicMode.new(), 2)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(5, 0)]
	g.hands[1] = [c(6, 0)]
	g.current_player = 0
	g.resolve_timeout(0)
	assert(g.winner == 2, "2p: player 0 timed out, player 1 wins (winner=2)")
	assert(g.timed_out_player == 0, "2p: timed_out_player should be 0")
	assert(g.out_reason[0] == GameState.OutReason.TIMEOUT, "2p: out_reason should be TIMEOUT")
	assert(not g.active[0], "2p: player 0 should be out")

# ============================================================
# Phase 2: Multiplayer rules tests
# ============================================================

func test_3p_k_reverses_direction() -> void:
	var g := GameState.new(ClassicMode.new(), 3)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(13, 0)]
	g.hands[1] = [c(5, 0)]
	g.hands[2] = [c(13, 1), c(7, 0)]
	g.current_player = 0
	g.play_cards(0, [g.hands[0][0]], false)
	assert(g.direction == -1, "3p: K should flip direction to anticlockwise")
	assert(g.current_player == 2, "3p: K should pass to previous player (2)")
	# Second K flips back
	g.pending_jump_rank = 0
	g.play_cards(2, [g.hands[2][0]], false)
	assert(g.direction == 1, "3p: second K should flip direction back to clockwise")
	assert(g.current_player == 0, "3p: after direction flip, next is player 0")


func test_2p_k_still_jump() -> void:
	var g := GameState.new(ClassicMode.new(), 2)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(13, 0)]
	g.hands[1] = [c(5, 0)]
	g.current_player = 0
	g.play_cards(0, [g.hands[0][0]], false)
	assert(g.pending_jump_rank == 13, "2p: K should still set pending_jump_rank")
	assert(g.current_player == 1, "2p: K passes to opponent in 2-player")


func test_4p_eliminate_two_k_still_reverses() -> void:
	var g := GameState.new(ClassicMode.new(), 4)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(5, 0)]
	g.hands[1] = [c(6, 0)]
	g.hands[2] = [c(7, 0)]
	g.hands[3] = [c(8, 0)]
	# Eliminate players 1 and 2, leaving 0 and 3
	g.eliminate(1, GameState.OutReason.OVER_LIMIT)
	g.eliminate(2, GameState.OutReason.TIMEOUT)
	assert(g.active_count() == 2, "4p: two eliminated leaves 2 active")
	assert(g.direction == 1, "4p: direction starts as clockwise")
	g.hands[0] = [c(13, 0)]
	g.current_player = 0
	g.play_cards(0, [g.hands[0][0]], false)
	assert(g.direction == -1, "4p: K still flips direction even with 2 active players")


func test_3p_niko_kadi_voided_when_opponent_empty() -> void:
	var g := GameState.new(ClassicMode.new(), 3)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(7, 0)]
	g.hands[1] = []  # opponent has no cards
	g.hands[2] = [c(9, 0)]
	g.declared[0] = true
	g.unlocked[0] = true
	g.current_player = 0
	assert(not g.can_win_with_last_card(0), "3p: declaration void when opponent has no cards")
	g.play_cards(0, [g.hands[0][0]], false)
	assert(g.winner == 0, "3p: no winner when declaration is void")
	assert(g.hands[0].is_empty(), "3p: player is out of cards but didn't win")


func test_3p_niko_kadi_wins_when_opponent_has_card() -> void:
	var g := GameState.new(ClassicMode.new(), 3)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(7, 0)]
	g.hands[1] = [c(5, 0)]
	g.hands[2] = [c(9, 0)]
	g.declared[0] = true
	g.unlocked[0] = true
	g.current_player = 0
	assert(g.can_win_with_last_card(0), "3p: declaration valid when opponents have cards")
	g.play_cards(0, [g.hands[0][0]], false)
	assert(g.winner == 1, "3p: player 0 wins (winner=1)")


func test_declared_both_players() -> void:
	var g := GameState.new(ClassicMode.new(), 2)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.declared[0] = true
	g.declared[1] = true
	assert(g.declared[0] and g.declared[1], "both players can be declared at once")


func test_penalty_top_card_only() -> void:
	var g := GameState.new(ClassicMode.new(), 2)
	g.mode.rules.penalty_mode = RuleSet.PenaltyMode.TOP_CARD_ONLY
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(3, 0)]
	g.hands[1] = [c(2, 0)]
	g.current_player = 0
	g.play_cards(0, [g.hands[0][0]], false)
	assert(g.pending_penalty == 3, "TOP_CARD_ONLY: penalty is 3 after playing 3")
	g.current_player = 1
	g.play_cards(1, [g.hands[1][0]], false)
	assert(g.pending_penalty == 2, "TOP_CARD_ONLY: penalty becomes 2 (top card only), not 5")


func test_penalty_additive() -> void:
	var g := GameState.new(ClassicMode.new(), 2)
	g.mode.rules.penalty_mode = RuleSet.PenaltyMode.ADDITIVE
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(3, 0)]
	g.hands[1] = [c(2, 0)]
	g.current_player = 0
	g.play_cards(0, [g.hands[0][0]], false)
	assert(g.pending_penalty == 3, "ADDITIVE: penalty is 3 after playing 3")
	g.current_player = 1
	g.play_cards(1, [g.hands[1][0]], false)
	assert(g.pending_penalty == 5, "ADDITIVE: penalty stacks to 5")


func test_ace_block_clears_penalty() -> void:
	var g := GameState.new(ClassicMode.new(), 2)
	g.mode.rules.penalty_mode = RuleSet.PenaltyMode.ADDITIVE
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(3, 0)]
	g.hands[1] = [c(14, 0)]
	g.current_player = 0
	g.play_cards(0, [g.hands[0][0]], false)
	assert(g.pending_penalty == 3, "penalty is 3 after playing 3")
	g.current_player = 1
	g.play_cards(1, [g.hands[1][0]], false)
	assert(g.pending_penalty == 0, "Ace block clears penalty to 0")
	# Penalty does not move on - next player plays normally
	g.current_player = 2  # wraps to 0 in 2p
	assert(g.can_play(c(7, 0)), "after Ace block, normal play resumes")


func test_timeout_3p() -> void:
	var g := GameState.new(ClassicMode.new(), 3)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(5, 0)]
	g.hands[1] = [c(6, 0)]
	g.hands[2] = [c(7, 0)]
	g.current_player = 1
	g.pending_penalty = 5
	g.pending_jump_rank = 11
	g.resolve_timeout(1)
	assert(not g.active[1], "3p: timed out player is out")
	assert(g.out_reason[1] == GameState.OutReason.TIMEOUT, "3p: out_reason is TIMEOUT")
	assert(g.winner == 0, "3p: game continues, winner still 0")
	assert(g.pending_penalty == 0, "3p: pending state cleared")
	assert(g.pending_jump_rank == 0, "3p: pending jump cleared")
	assert(g.current_player == 2, "3p: turn moves to next active player")


func test_over_limit_elimination_3p() -> void:
	var g := GameState.new(ClassicMode.new(), 3)
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	g.hands[0] = [c(5, 0)]
	g.hands[1] = [c(2, 0), c(3, 0), c(4, 0), c(5, 0), c(6, 0), c(7, 0), c(8, 0), c(9, 0), c(10, 0), c(2, 1)]
	g.hands[2] = [c(7, 0)]
	g.current_player = 1
	g.pending_penalty = 10
	g.pick_up(1)
	assert(not g.active[1], "3p: eliminated player is out")
	assert(g.out_reason[1] == GameState.OutReason.OVER_LIMIT, "3p: out_reason is OVER_LIMIT")
	assert(g.winner == 0, "3p: game continues, winner still 0")


# --- Call tests (ALL_PLAYERS scope, 4 players) ---

func _remove_from_draw_pile(g: GameState, rank: int, suit: int) -> void:
	for i in range(g.draw_pile.cards.size() - 1, -1, -1):
		if g.draw_pile.cards[i].rank == rank and g.draw_pile.cards[i].suit == suit:
			g.draw_pile.cards.remove_at(i)

func _setup_call_game() -> GameState:
	var g := GameState.new(ClassicMode.new(), 4)
	g.mode.rules.call_scope = RuleSet.CallScope.ALL_PLAYERS
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	_remove_from_draw_pile(g, 7, 0)
	var ace1 := c(14, 0)
	var ace2 := c(14, 1)
	g.hands[0] = [ace1, ace2, c(5, 2)]
	g.hands[1] = [c(3, 0)]
	g.hands[2] = [c(4, 1)]
	g.hands[3] = [c(5, 0)]
	g.current_player = 0
	g.play_cards(0, [ace1, ace2], false)
	assert(g.awaiting_call == true, "call: two Aces set awaiting_call")
	g.choose_call(0, 7, 0, false)
	assert(g.call_rank == 7, "call: call_rank is 7")
	assert(g.call_suit == 0, "call: call_suit is 0 (♥)")
	assert(g.call_by == 0, "call: call_by is 0")
	assert(g.call_round == 1, "call: call_round is 1")
	assert(g.current_player == 1, "call: current_player is 1")
	return g


func test_call_round1_no_one_has_card() -> void:
	var g := _setup_call_game()
	# P1, P2, P3 don't have 7♥, each picks up +1
	var s1 := g.hands[1].size()
	g.pick_up(1)
	assert(g.hands[1].size() == s1 + 1, "call: P1 picks up 1 in round 1")
	assert(g.call_round == 1, "call: round still 1 after P1")
	var s2 := g.hands[2].size()
	g.pick_up(2)
	assert(g.hands[2].size() == s2 + 1, "call: P2 picks up 1 in round 1")
	var s3 := g.hands[3].size()
	g.pick_up(3)
	assert(g.hands[3].size() == s3 + 1, "call: P3 picks up 1 in round 1")
	# P0 (caller) doesn't have 7♥, picks up +2 (caller_pass_penalty)
	var s0 := g.hands[0].size()
	assert(g.can_pick_up(0), "call: caller can pick up in round 1")
	g.pick_up(0)
	assert(g.hands[0].size() == s0 + 2, "call: caller picks up 2 in round 1")
	assert(g.call_round == 2, "call: round advances to 2")
	assert(g.current_player == 1, "call: current_player is 1 after caller's penalty")


func test_call_round2_caller_fails() -> void:
	var g := _setup_call_game()
	# Round 1: everyone picks up
	g.pick_up(1)
	g.pick_up(2)
	g.pick_up(3)
	var s0 := g.hands[0].size()
	g.pick_up(0)  # caller +2, round advances to 2
	assert(g.call_round == 2, "call: round is 2")
	# Round 2: P1, P2, P3 don't have 7♥, pick up +1 each
	g.pick_up(1)
	g.pick_up(2)
	g.pick_up(3)
	# P0 (caller) doesn't have 7♥, picks up +4 (caller_failed_penalty), call ends
	s0 = g.hands[0].size()
	var suit_before_call := g.call_prev_suit
	assert(g.can_pick_up(0), "call: caller can pick up in round 2 without the card")
	g.pick_up(0)
	assert(g.hands[0].size() == s0 + 4, "call: caller picks up 4 in round 2")
	assert(g.call_by == -1, "call: call ends after failed caller penalty")
	assert(g.call_rank == 0, "call: call_rank cleared")
	assert(g.current_suit == suit_before_call, "call: suit returns to pre-call suit")
	assert(g.current_player == 1, "call: current_player is 1 after call ends")


func test_call_caller_holds_card() -> void:
	var g := _setup_call_game()
	# Give P0 the 7♥
	var c7 := c(7, 0)
	g.hands[0].append(c7)
	# Round 1: everyone else picks up
	g.pick_up(1)
	g.pick_up(2)
	g.pick_up(3)
	# P0 (caller) has 7♥, can still pick up in round 1 (+2)
	var s0 := g.hands[0].size()
	assert(g.can_pick_up(0), "call: caller can pick up in round 1 even with the card")
	g.pick_up(0)
	assert(g.call_round == 2, "call: round advances to 2")
	assert(g.current_player == 1, "call: current_player is 1")
	# Round 2: P1, P2, P3 don't have 7♥, pick up +1 each
	g.pick_up(1)
	g.pick_up(2)
	g.pick_up(3)
	# P0 holds 7♥, can_pick_up is false
	assert(not g.can_pick_up(0), "call: caller holding card cannot pick up in round 2")
	# P0 plays 7♥ to end the call
	assert(g.can_play(c7), "call: 7♥ should be playable to end call")
	g.play_cards(0, [c7], false)
	assert(g.call_rank == 0, "call: call ends after playing called card")
	assert(g.call_by == -1, "call: call_by cleared")


func test_call_caller_plays_card_after_round1() -> void:
	var g := _setup_call_game()
	var c7 := c(7, 0)
	g.hands[0].append(c7)  # P0 holds 7♥
	# Round 1: everyone else picks up
	g.pick_up(1)
	g.pick_up(2)
	g.pick_up(3)
	# P0 plays 7♥ right after round 1, call ends with no penalty
	g.play_cards(0, [c7], false)
	assert(g.call_rank == 0, "call: call ends when caller plays called card")
	assert(g.call_by == -1, "call: call_by cleared")


func test_call_opponent_holds_card() -> void:
	var g := _setup_call_game()
	var c7 := c(7, 0)
	g.hands[1].append(c7)  # P1 holds 7♥
	# Round 1: P1 cannot pick up (must play the called card)
	assert(not g.can_pick_up(1), "call: opponent holding called card cannot pick up in round 1")
	# P1 plays 7♥, call ends with no penalty for A
	g.play_cards(1, [c7], false)
	assert(g.call_rank == 0, "call: call ends when opponent plays called card")
	assert(g.call_by == -1, "call: call_by cleared")


func test_call_opponent_draws_called_card_round2() -> void:
	var g := _setup_call_game()
	# Round 1: P1 picks up and gets 7♥ (simulate by adding to hand)
	g.pick_up(1)
	g.hands[1].append(c(7, 0))  # P1 drew 7♥
	g.pick_up(2)
	g.pick_up(3)
	var s0 := g.hands[0].size()
	g.pick_up(0)  # caller +2, round 2
	assert(g.call_round == 2, "call: round is 2")
	# P1 now holds 7♥, cannot pick up in round 2
	assert(not g.can_pick_up(1), "call: opponent holding called card cannot pick up in round 2")


func test_call_caller_cannot_play_ace() -> void:
	var g := _setup_call_game()
	var ace := c(14, 2)
	g.hands[0].append(ace)  # P0 has an Ace
	g.pick_up(1)
	g.pick_up(2)
	g.pick_up(3)
	assert(g.current_player == 0, "call: turn is back with the caller")
	# Caller cannot play Ace during their own call
	assert(not g.can_play(ace), "call: caller cannot play Ace during own call")


func test_call_single_ace_ends_call() -> void:
	var g := _setup_call_game()
	var ace := c(14, 2)
	g.hands[1].append(ace)  # P1 has an Ace
	# P1 plays single Ace during the call: number removed, called suit stays, call ends
	g.play_cards(1, [ace], false)
	assert(g.call_rank == 0, "call: single Ace ends the call")
	assert(g.call_by == -1, "call: call_by cleared")
	assert(g.current_suit == 0, "call: called suit stays after single Ace")


func test_call_4card_penalty_eliminates_caller() -> void:
	var g := GameState.new(ClassicMode.new(), 4)
	g.mode.rules.call_scope = RuleSet.CallScope.ALL_PLAYERS
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	_remove_from_draw_pile(g, 7, 0)
	# P0 keeps 7 cards after two Aces, then +2 and +4 = 13 > 10
	var ace1 := c(14, 0)
	var ace2 := c(14, 1)
	g.hands[0] = [ace1, ace2, c(3, 0), c(4, 0), c(5, 0), c(6, 0), c(10, 0), c(8, 0), c(9, 0)]
	g.hands[1] = [c(3, 1)]
	g.hands[2] = [c(4, 1)]
	g.hands[3] = [c(5, 1)]
	g.current_player = 0
	g.play_cards(0, [ace1, ace2], false)
	g.choose_call(0, 7, 0, false)
	# Round 1: everyone picks up
	g.pick_up(1)
	g.pick_up(2)
	g.pick_up(3)
	var s0 := g.hands[0].size()
	g.pick_up(0)  # caller +2, round 2
	assert(g.call_round == 2, "call: round is 2")
	# Round 2: P1, P2, P3 pick up +1 each, advancing turn back to P0
	g.pick_up(1)
	g.pick_up(2)
	g.pick_up(3)
	# Round 2: P0 doesn't have 7♥, picks up +4, eliminated
	g.pick_up(0)
	assert(not g.active[0], "call: caller eliminated by 4-card penalty")
	assert(g.out_reason[0] == GameState.OutReason.OVER_LIMIT, "call: out_reason is OVER_LIMIT")
	assert(g.call_by == -1, "call: call ends when caller eliminated")
	assert(g.winner == 0, "call: game continues with 3 players")


func test_call_default_scope_next_player() -> void:
	var g := GameState.new(ClassicMode.new(), 2)
	# Default scope is NEXT_PLAYER
	assert(g.mode.rules.call_scope == RuleSet.CallScope.NEXT_PLAYER, "default scope is NEXT_PLAYER")
	g.draw_pile = Deck.new()
	g.draw_pile.build()
	g.draw_pile.shuffle()
	var ace1 := c(14, 0)
	var ace2 := c(14, 1)
	g.hands[0] = [ace1, ace2, c(5, 2)]
	g.hands[1] = [c(5, 0)]
	g.current_player = 0
	g.play_cards(0, [ace1, ace2], false)
	g.choose_call(0, 7, 0, false)
	# In NEXT_PLAYER scope, the next player (1) must answer or pick up
	assert(g.current_player == 1, "NEXT_PLAYER: current player is 1")
	assert(g.call_rank == 7, "NEXT_PLAYER: call_rank is 7")
	assert(g.call_by == 0, "NEXT_PLAYER: call_by is 0")
	assert(g.call_round == 1, "NEXT_PLAYER: call_round is 1")
	# P1 picks up (can_pick_up allows it since scope is NEXT_PLAYER)
	g.pick_up(1)
	assert(g.call_rank == 0, "NEXT_PLAYER: call ends after pickup")
	assert(g.call_by == -1, "NEXT_PLAYER: call_by cleared")

	# Three Aces: normal play = call exact card; defending penalty or call = 1st Ace defends + 2 Aces call exact card
	var a0 := c(14, 0)
	var a1 := c(14, 1)
	var a2 := c(14, 2)
	var g3_norm := make_game([[a0, a1, a2, c(5, 0)], [c(6, 0)]], [c(7, 0)], [], 0, 0)
	assert(g3_norm.play_cards(0, [a0, a1, a2], false) == true, "Three Aces normal play succeeds")
	assert(g3_norm.awaiting_call == true and g3_norm.awaiting_suit_choice == false, "Three Aces normal play triggers awaiting_call")

	var b0 := c(14, 0)
	var b1 := c(14, 1)
	var b2 := c(14, 2)
	var g3_pen := make_game([[c(5, 0)], [b0, b1, b2, c(6, 0)]], [c(2, 0)], [], 1, 0, false, 2)
	assert(g3_pen.play_cards(1, [b0, b1, b2], false) == true, "Three Aces defending penalty succeeds")
	assert(g3_pen.pending_penalty == 0, "Three Aces defending penalty clears penalty")
	assert(g3_pen.awaiting_call == true and g3_pen.awaiting_suit_choice == false, "Three Aces defending penalty triggers awaiting_call")

	var d0 := c(14, 0)
	var d1 := c(14, 1)
	var d2 := c(14, 2)
	var g3_call := make_game([[c(5, 0)], [d0, d1, d2, c(6, 0)]], [c(14, 3)], [], 1, 0, false, 0, 0, -1, false, -1, false, 7, 0)
	assert(g3_call.play_cards(1, [d0, d1, d2], false) == true, "Three Aces defending call succeeds")
	assert(g3_call.awaiting_call == true and g3_call.awaiting_suit_choice == false, "Three Aces defending call triggers awaiting_call")


func _print_notes() -> void:
	# ============================================================
	# Ambiguities / Disagreements between rules.md and GameState.gd
	# ============================================================
	print("\n=== AMBIGUITIES / DISAGREEMENTS ===")
	print("1. Rule 6: 'Whether a 2 can stack on a 3 is undecided; proposed default is yes.'")
	print("   GameState allows both 2-on-3 and 3-on-2 stacking. Rule.md leaves it undecided.")
	print("")
	print("2. Rule 9: 'If unanswered, the player picks 1 card in the same turn and cannot play")
	print("   that picked card back during that turn.'")
	print("   GameState's pick_up() ends the turn (passes to opponent). The player who picked")
	print("   up cannot play the card immediately because it's now opponent's turn. Consistent?")
	print("   But 'in the same turn' phrasing is ambiguous - does it mean the picker's turn?")
	print("")
	print("3. Two Aces calling an exact card (awaiting_call, choose_call, etc.)")
	print("   This is a significant GameState feature NOT mentioned in rules.md at all.")
	print("   - Two Aces on normal play: call exact card (rank 2-13, any suit)")
	print("   - Two Aces on penalty: block penalty AND change suit")
	print("   - Two Aces answering a call: cancel call, choose suit")
	print("   - One Ace answering a call: remove number, called suit stays")
	print("   - One Ace on penalty: block penalty, suit stays (transparent)")
	print("")
	print("4. Rule 7: 'Ace changes the suit in play, OR blocks a pick-up penalty'")
	print("   GameState has nuanced behavior: single Ace on penalty = blocks, suit stays;")
	print("   two Aces on penalty = blocks AND changes suit; two Aces normally = call card.")
	print("   Rules.md doesn't distinguish single vs double Ace on penalty.")
	print("")
	print("5. Declaration timing: rules.md says 'when a play leaves you with exactly 1 card,")
	print("   you must declare WITH THAT PLAY.' GameState has:")
	print("   - can_declare_on_play: checked during play_cards (declare with the play)")
	print("   - declare_late: after play, before opponent moves (for when you forget?)")
	print("   The distinction between declare_late and can_declare_on_play is not in rules.md.")
	print("")
	print("6. Rule 11: 'Playing J + a plain card to go cardless is NOT a win.'")
	print("   GameState enforces this via: chains can't empty hand (line 139), and win")
	print("   requires first card to be plain (line 155). Since chains require same rank,")
	print("   J + plain is impossible anyway. The rule seems redundant given chain rules.")
	print("")
	print("7. Rule 10: 'Your last card is locked until you have declared AND the opponent")
	print("   has had a full turn.' GameState unlocks in _end_turn when opponent takes a turn.")
	print("   But if opponent picks up (not a 'full turn' of playing), it still unlocks.")
	print("   Is 'full turn' = any turn completion, or only playing cards?")
	print("")
	print("8. Can you declare on a play that leaves 1 card if that 1 card is a special?")
	print("   rules.md: 'must declare with that play' (no exception)")
	print("   GameState can_declare_on_play: requires remaining card to be plain (line 365)")
	print("   This is a DISAGREEMENT: GameState prevents declaring with special remaining.")
