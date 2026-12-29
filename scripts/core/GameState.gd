class_name GameState
extends RefCounted

signal player_eliminated(player: int, reason: int)
signal log_added(entry: String)

enum OutReason { OVER_LIMIT, TIMEOUT }

var over_limit_player: int = -1  # who went over the limit, -1 = nobody
var timed_out_player: int = -1  # who ran out of time, -1 = nobody

var log_entries: Array[String] = []

var mode: GameMode
var player_count: int
var direction: int = 1                 # 1 = clockwise, -1 = anticlockwise
var active: Array[bool] = []
var out_reason: Array[int] = []        # -1 while still in
var hands: Array[Array] = []
var declared: Array[bool] = []         # declared on the play that left them with 1 card
var unlocked: Array[bool] = []         # their turn has come round again since declaring
# Who may still declare late: whoever acted last, until the next player acts (-1: nobody)
var late_declare_player: int = -1
# Skipped the only opponent down to your last card: no declaring until someone else really plays
var kadi_blocked: Array[bool] = []
var pickup_memory: Array = []          # per player: [hearts, diamonds, clubs, spades]

var current_suit: int
var current_player: int = 0

# --- Pending situations (each one limits what the current player can do) ---
var awaiting_suit_choice: bool = false  # after an Ace, until a suit is chosen
var pending_penalty: int = 0            # stacked 2s and 3s the current player must take or counter
var pending_jump_rank: int = 0          # 11 (J) or 13 (K) while the target may counter or accept
var pending_jump_by: int = -1           # who played the last J/K
var awaiting_answer: bool = false       # after a Q or 8, the same player must answer or pick up
var question_suit: int = -1
var awaiting_call: bool = false  # after two Aces, until an exact card is called
var call_rank: int = 0           # called card's number, 0 = no active call
var call_suit: int = -1          # -1 = no active call
var call_by: int = -1            # who made the double-Ace call
var call_round: int = 0          # 0 = no call, 1 = first pass, 2 = second pass
var call_prev_suit: int = -1     # suit in play before the double Ace
var print_log: bool = true

# --- Declaration ("Niko Kadi") ---
var winner: int = 0  # 0 = none, 1 = you, 2 = opponent

# --- Deck state ---
var draw_pile: Deck
var discard_pile: Array[Card] = []


func _init(p_mode: GameMode, p_player_count: int) -> void:
	assert(p_player_count >= 2 and p_player_count <= 4, "2 to 4 players supported")
	mode = p_mode
	player_count = p_player_count
	for i in player_count:
		hands.append([])
		declared.append(false)
		unlocked.append(false)
		kadi_blocked.append(false)
		active.append(true)
		out_reason.append(-1)
		pickup_memory.append([0.0, 0.0, 0.0, 0.0])


func start_game(starting_player: int = 0) -> void:
	assert(starting_player >= 0 and starting_player < player_count, "Starting player is out of range")
	draw_pile = Deck.new()
	draw_pile.build()
	draw_pile.shuffle()

	for i in 4:
		for p in player_count:
			hands[p].append(draw_pile.draw())

	# Starter card: if it's special, tuck it at the bottom and redraw
	var starter := draw_pile.draw()
	while starter.is_special():
		draw_pile.cards.push_front(starter)
		starter = draw_pile.draw()

	discard_pile.append(starter)
	current_suit = starter.suit
	current_player = starting_player

	var sizes: Array[String] = []
	for p in player_count:
		sizes.append("%s=%d" % [_who(p), hands[p].size()])
	_log("Game started | Starter: %s | Suit: %s | Hand sizes: %s" % [starter, _suit_sym(current_suit), ", ".join(PackedStringArray(sizes))])


func top_card() -> Card:
	return discard_pile.back()


func has_declared(player: int) -> bool:
	return declared[player] and hands[player].size() == 1


func can_win_with_last_card(player: int) -> bool:
	if not (declared[player] and unlocked[player]):
		return false
	for other in opponents_of(player):
		if hands[other].is_empty():
			return false  # someone else has no cards: the declaration is void
	return true


# Declare on your own turn while holding one plain card. The opponent has already
# had a full turn since you got down to this card, so it unlocks immediately.
func declare_now(player: int) -> void:
	assert(current_player == player, "declare_now is for your own turn")
	assert(not kadi_blocked[player], "No declaring after skipping the only opponent to your last card")
	assert(not awaiting_answer, "Can't declare in the middle of a Q/8 answer")
	assert(hands[player].size() == 1 and hands[player][0].is_plain(), "Declaring needs exactly one plain card")
	assert(not declared[player], "Already declared")
	declared[player] = true
	unlocked[player] = true
	_log("%s declared NIKO KADI! (1 card left)" % _who(player))


# True after a play or pick up that left you with 1 plain card, until the next player acts.
func can_declare_late(player: int) -> bool:
	return (late_declare_player == player and current_player != player and not declared[player]
			and not kadi_blocked[player]
			and hands[player].size() == 1 and hands[player][0].is_plain())


func declare_late(player: int) -> void:
	assert(can_declare_late(player), "Too late to declare, or not holding exactly one plain card")
	declared[player] = true
	_log("%s declared NIKO KADI! (1 card left)" % _who(player))


# Is this card legal for the current player right now?
func can_play(card: Card) -> bool:
	if pending_jump_rank != 0:
		return card.rank == pending_jump_rank  # J answers J, K answers K
	if call_rank != 0:
		if mode.rules.call_scope == RuleSet.CallScope.ALL_PLAYERS and current_player == call_by and card.rank == 14:
			return false  # the caller cannot escape their own call with an Ace
		return card.rank == 14 or (card.rank == call_rank and card.suit == call_suit)
	if card.rank == 14:
		return true  # an Ace goes on anything and cancels a 2/3 stack
	if pending_penalty > 0:
		var is_pick_card: bool = card.rank == 2 or card.rank == 3
		return is_pick_card and (card.suit == current_suit or card.rank == top_card().rank)
	if awaiting_answer:
		# K/J cannot answer a Q/8 question, even in the matching suit.
		return card.suit == question_suit and card.rank != 11 and card.rank != 13
	return card.suit == current_suit or card.rank == top_card().rank


func has_legal_move(player: int) -> bool:
	if player != current_player:
		return false
	for card in hands[player]:
		if can_play(card):
			return true
	return false


func active_players() -> Array[int]:
	var result: Array[int] = []
	for p in player_count:
		if active[p]:
			result.append(p)
	return result


func active_count() -> int:
	return active_players().size()


func opponents_of(player: int) -> Array[int]:
	var result: Array[int] = []
	for p in active_players():
		if p != player:
			result.append(p)
	return result


# Next active player after `from`, following `direction`. `from` may itself be out.
func next_player(from: int, steps: int = 1) -> int:
	assert(steps >= 1, "steps must be at least 1")
	assert(active_count() >= 2, "next_player needs at least 2 active players")
	var p := from
	for i in steps:
		p = posmod(p + direction, player_count)
		while not active[p]:
			p = posmod(p + direction, player_count)
	return p


func _grant_turn(player: int) -> void:
	if declared[player]:
		unlocked[player] = true
		_log("%s Niko Kadi unlocked!" % ("Your" if player == 0 else _who(player) + "'s"))
	current_player = player


func _clear_pending() -> void:
	pending_penalty = 0
	pending_jump_rank = 0
	pending_jump_by = -1
	awaiting_answer = false
	awaiting_suit_choice = false
	awaiting_call = false
	call_rank = 0
	call_suit = -1
	call_by = -1
	call_round = 0
	call_prev_suit = -1


func _start_jump(player: int, rank: int, played_str: String, rem: int) -> void:
	pending_jump_rank = rank
	pending_jump_by = player
	_log("%s played %s (jump pending, hand=%d)" % [_who(player), played_str, rem])
	current_player = next_player(player)


func _end_call() -> void:
	call_rank = 0
	call_suit = -1
	call_by = -1
	call_round = 0
	call_prev_suit = -1


func _holds_called_card(player: int) -> bool:
	for c in hands[player]:
		if c.rank == call_rank and c.suit == call_suit:
			return true
	return false


# J always skips; K does too when the game started too small for it to reverse
func _skips_only_opponent(rank: int) -> bool:
	return active_count() == 2 and (rank == 11 or (rank == 13 and player_count < mode.rules.k_reverses_min_players))


# Someone else really played, so earlier blocks no longer apply
func _lift_kadi_blocks(actor: int) -> void:
	for p in player_count:
		if p != actor:
			kadi_blocked[p] = false


# Single place that says whether the draw pile may be used right now.
func can_pick_up(player: int) -> bool:
	if player != current_player or awaiting_suit_choice or awaiting_call or pending_jump_rank != 0:
		return false
	if call_rank != 0 and mode.rules.call_scope == RuleSet.CallScope.ALL_PLAYERS:
		if player != call_by and _holds_called_card(player):
			return false  # must play the called card
		if player == call_by and call_round == 2 and _holds_called_card(player):
			return false  # the caller can only withhold once
	return true


func play_card(player: int, card: Card, declare: bool) -> bool:
	var single: Array[Card] = [card]
	return play_cards(player, single, declare)


# cards = the play order. The first must be legal; all must share one rank.
# The last card played sets the suit in play.
func play_cards(player: int, cards: Array[Card], declare: bool) -> bool:
	if player != current_player or awaiting_suit_choice or awaiting_call or cards.is_empty():
		return false
	var rank: int = cards[0].rank
	for card in cards:
		if card.rank != rank or cards.count(card) != 1 or not hands[player].has(card):
			return false
	if cards.size() > 1 and cards.size() >= hands[player].size():
		return false  # a chain can never empty your hand
	if not can_play(cards[0]):
		return false
	late_declare_player = player
	_lift_kadi_blocks(player)

	# Enforce declaration rules here, not only in the UI: callers (including the
	# bot) may pass declare=true for an ineligible last card such as a Q.
	var valid_declare := declare and can_declare_on_play(player, cards)
	var can_win: bool = can_win_with_last_card(player)

	var suit_before: int = current_suit
	var was_calling: bool = call_rank != 0
	for card in cards:
		hands[player].erase(card)
		discard_pile.append(card)
	# Only a plain card played as the very last card wins
	if hands[player].is_empty() and cards[0].is_plain() and can_win:
		mode.on_player_finished(self, player)
	current_suit = cards.back().suit
	awaiting_answer = false
	_end_call()

	# A play that leaves exactly 1 card must declare, otherwise the last card stays locked
	declared[player] = hands[player].size() == 1 and valid_declare
	unlocked[player] = false
	kadi_blocked[player] = hands[player].size() == 1 and _skips_only_opponent(rank)

	var count: int = cards.size()
	var played_str := _cards_str(cards)
	var rem := hands[player].size()
	match rank:
		2, 3:
			match mode.rules.penalty_mode:
				RuleSet.PenaltyMode.ADDITIVE:
					pending_penalty += rank * count
				RuleSet.PenaltyMode.TOP_CARD_ONLY:
					pending_penalty = rank  # only the top card counts, chains do not multiply
			_log("%s played %s (penalty stack=%d, hand=%d)" % [_who(player), played_str, pending_penalty, rem])
			_end_turn(player)
		14:
			if was_calling:
				if count >= 3:
					call_prev_suit = suit_before
					awaiting_call = true  # 1st Ace counters the call; remaining 2+ Aces call an exact card
					_log("%s countered the call with %s (calling an exact card, hand=%d)" % [_who(player), played_str, rem])
				elif count == 2:
					awaiting_suit_choice = true  # two Aces cancel the call, suit only
					_log("%s countered the call with %s (choosing suit, hand=%d)" % [_who(player), played_str, rem])
				else:
					current_suit = suit_before  # one Ace removes the number, called suit stays
					_log("%s countered the call with %s (number removed, suit stays %s, hand=%d)" % [_who(player), played_str, _suit_sym(current_suit), rem])
					_end_turn(player)
			elif pending_penalty > 0:
				pending_penalty = 0  # the first Ace blocks
				if count >= 3:
					call_prev_suit = suit_before
					awaiting_call = true  # 1st Ace blocks penalty; remaining 2+ Aces call an exact card
					_log("%s played %s (blocked penalty, calling an exact card, hand=%d)" % [_who(player), played_str, rem])
				elif count == 2:
					awaiting_suit_choice = true  # the second Ace changes the suit
					_log("%s played %s (blocked penalty, choosing suit, hand=%d)" % [_who(player), played_str, rem])
				else:
					current_suit = suit_before  # a blocking Ace is transparent
					_log("%s played %s (blocked penalty, suit stays %s, hand=%d)" % [_who(player), played_str, _suit_sym(current_suit), rem])
					_end_turn(player)
			elif count >= 2:
				call_prev_suit = suit_before
				awaiting_call = true  # two Aces call an exact card
				_log("%s played %s (calling an exact card, hand=%d)" % [_who(player), played_str, rem])
			else:
				awaiting_suit_choice = true
				_log("%s played %s (choosing suit, hand=%d)" % [_who(player), played_str, rem])
		11:
			_start_jump(player, rank, played_str, rem)
		13:
			if player_count >= mode.rules.k_reverses_min_players:
				if count % 2 == 1:
					direction = -direction  # every K flips; an even chain cancels out
				_log("%s played %s (direction %s, hand=%d)" % [_who(player), played_str, "clockwise" if direction == 1 else "anticlockwise", rem])
				_end_turn(player)
			else:
				_start_jump(player, rank, played_str, rem)
		12, 8:
			awaiting_answer = true
			question_suit = current_suit
			_log("%s played %s (awaiting %s answer, hand=%d)" % [_who(player), played_str, _suit_sym(question_suit), rem])
		_:
			_log("%s played %s (hand=%d)" % [_who(player), played_str, rem])
			_end_turn(player)

	if hands[player].is_empty() and winner == 0:
		_log("%s %s out of cards without winning" % [_who(player), _be(player)])
	if declared[player]:
		_log("%s declared NIKO KADI! (1 card left)" % _who(player))
	return true


func choose_suit(player: int, suit: int, declare: bool) -> bool:
	if player != current_player or not awaiting_suit_choice:
		return false
	late_declare_player = player
	_log("%s chose suit %s" % [_who(player), _suit_sym(suit)])
	current_suit = suit
	awaiting_suit_choice = false
	_declare_after_choice(player, declare)
	_end_turn(player)
	return true


func _declare_after_choice(player: int, declare: bool) -> void:
	if hands[player].size() == 1 and declare and hands[player][0].is_plain() and not declared[player]:
		declared[player] = true
		_log("%s declared NIKO KADI! (1 card left)" % _who(player))


func choose_call(player: int, rank: int, suit: int, declare: bool) -> bool:
	if player != current_player or not awaiting_call:
		return false
	assert(rank >= 2 and rank <= 13, "Called rank must be 2-13")
	assert(suit >= 0 and suit <= 3, "Called suit must be 0-3")
	late_declare_player = player
	_log("%s called %s%s" % [_who(player), rank_str(rank), _suit_sym(suit)])
	call_rank = rank
	call_suit = suit
	call_by = player
	call_round = 1
	current_suit = suit
	awaiting_call = false
	_declare_after_choice(player, declare)
	_end_turn(player)
	return true


func rank_str(rank: int) -> String:
	match rank:
		11: return "J"
		12: return "Q"
		13: return "K"
		14: return "A"
		_: return str(rank)


# The target of a J/K gives in: they are skipped and the jumper plays again
func accept_jump(player: int) -> bool:
	if pending_jump_rank == 0 or player != current_player:
		return false
	late_declare_player = -1
	pending_jump_rank = 0
	pending_jump_by = -1
	var next := next_player(player)
	_log("%s %s skipped -> %s %s" % [_who(player), "were" if player == 0 else "was", _who(next), "play" if next == 0 else "plays"])
	_grant_turn(next)
	return true


# Pick up 1 card, or the whole penalty stack. Also ends an unanswered question.
func pick_up(player: int) -> void:
	if not can_pick_up(player):
		return
	late_declare_player = player
	_lift_kadi_blocks(player)
	kadi_blocked[player] = false
	var count := 1
	var reason := "draw"
	var call_failed := false
	if pending_penalty > 0:
		count = pending_penalty
		pending_penalty = 0
		reason = "penalty"
	elif awaiting_answer:
		reason = "unanswered Q/8"
	elif call_rank != 0:
		reason = "called card"
		if mode.rules.call_scope == RuleSet.CallScope.ALL_PLAYERS and player == call_by:
			if call_round == 1:
				count = mode.rules.caller_pass_penalty
				reason = "caller penalty"
			else:
				assert(not _holds_called_card(player), "a caller holding the called card must play it in round 2")
				count = mode.rules.caller_failed_penalty
				reason = "failed call"
				call_failed = true
	# Record the suit being avoided (used by SmartBot._suit_scores)
	var pickup_suit := current_suit
	for i in count:
		hands[player].append(_draw_card())
	pickup_memory[player][pickup_suit] += 1.0
	awaiting_answer = false
	if call_rank != 0 and mode.rules.call_scope == RuleSet.CallScope.ALL_PLAYERS:
		if player == call_by:
			if call_failed:
				assert(call_prev_suit >= 0 and call_prev_suit <= 3, "call_prev_suit was never set")
				current_suit = call_prev_suit
				_end_call()
			else:
				call_round = 2
	else:
		_end_call()
	declared[player] = false  # picking up voids a declaration
	unlocked[player] = false
	_log("%s picked up %d (%s) -> hand=%d" % [_who(player), count, reason, hands[player].size()])
	if hands[player].size() > mode.rules.max_hand:
		_log("%s went over %d cards" % [_who(player), mode.rules.max_hand])
		eliminate(player, OutReason.OVER_LIMIT)
	if winner == 0:
		_end_turn(player)


func _draw_card() -> Card:
	if draw_pile.cards.is_empty():
		_reshuffle()
	var card: Card = draw_pile.draw()
	assert(card != null, "No cards left to draw")
	return card


# Keep the top card in play, shuffle the rest back into the draw pile
func _reshuffle() -> void:
	var recycled: int = maxi(0, discard_pile.size() - 1)
	var top: Card = discard_pile.pop_back()
	draw_pile.cards.append_array(discard_pile)
	discard_pile.clear()
	discard_pile.append(top)
	draw_pile.shuffle()
	_log("Reshuffled %d discard cards into draw pile" % recycled)


# A real turn is over: pass play on. If the opponent had declared,
# they have now seen a full turn, so their last card unlocks.
func _end_turn(player: int) -> void:
	_grant_turn(next_player(player))


func is_game_over() -> int:
	return winner

# Running out of time puts the player out, at any player count.
func resolve_timeout(flagged: int) -> void:
	assert(winner == 0, "Game is already decided")
	assert(flagged == current_player, "Only the player whose turn it is can time out")
	late_declare_player = -1
	eliminate(flagged, OutReason.TIMEOUT)
	if winner == 0:
		_clear_pending()
		_end_turn(flagged)


func eliminate(player: int, reason: int) -> void:
	assert(active[player], "Player is already out")
	active[player] = false
	out_reason[player] = reason
	if reason == OutReason.OVER_LIMIT:
		over_limit_player = player
	else:
		timed_out_player = player
	_log("%s %s out (%s)" % [_who(player), _be(player), "over the hand limit" if reason == OutReason.OVER_LIMIT else "timed out"])
	player_eliminated.emit(player, reason)
	if player == call_by:
		_end_call()
	mode.on_player_eliminated(self, player, reason)
	if winner == 0:
		# the game continues: their cards go to the bottom of the draw pile
		for c in hands[player]:
			draw_pile.cards.push_front(c)
		hands[player].clear()
		declared[player] = false
		unlocked[player] = false

func can_declare_on_play(player: int, cards: Array[Card]) -> bool:
	if player != current_player or awaiting_suit_choice or awaiting_call or cards.is_empty():
		return false
	if hands[player].size() - cards.size() != 1:
		return false
	var rank: int = cards[0].rank
	# Q (12) and 8 never win and keep the turn in awaiting_answer, so they cannot carry a declaration
	if rank == 12 or rank == 8:
		return false
	if _skips_only_opponent(rank):
		return false
	for card in cards:
		if card.rank != rank or cards.count(card) != 1 or not hands[player].has(card):
			return false
	if cards.size() > 1 and cards.size() >= hands[player].size():
		return false
	if not can_play(cards[0]):
		return false
	for c in hands[player]:
		if not (c in cards):
			return c.is_plain()
	return false


# --- Sys log helpers ---
# Public wrapper so UI code can log the final result without calling a private helper.
func log_event(msg: String) -> void:
	_log(msg)


func _who(player: int) -> String:
	if player == 0:
		return "You"
	if player_count == 2:
		return "Opp"
	return "Bot %d" % player


# Player 0 is shown as "You", which takes plural verbs
func _be(player: int) -> String:
	return "are" if player == 0 else "is"


func _suit_sym(suit: int) -> String:
	return ["♥", "♦", "♣", "♠"][suit]


func _cards_str(cards: Array[Card]) -> String:
	var parts: Array[String] = []
	for c in cards:
		parts.append(str(c))
	return ", ".join(PackedStringArray(parts))


func _log(msg: String) -> void:
	var entry := "[%02d] %s" % [log_entries.size() + 1, msg]
	log_entries.append(entry)
	if print_log:
		print("[SYS] " + entry)
	log_added.emit(entry)
