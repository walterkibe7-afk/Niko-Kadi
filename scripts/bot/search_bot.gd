class_name SearchBot
extends SmartBot

# The hard bot. It deals the cards it cannot see at random, plays every option it has
# a few moves forward on many such deals, and takes the option that leaves it best placed.
# It never looks at the real hands or the real order of the draw pile.

const THINK_MS := 1000          # length of a live turn, the same pause the other bots take
const FRAME_BUDGET_US := 7000   # thinking per frame, small enough to keep the table smooth
const LOOK_AHEAD := 5           # moves played after its own before judging the position
const MIN_DEALS := 12           # deals before an option may be dropped
const DROP_MARGIN := 1.3        # higher keeps weak-looking options alive for longer

enum Act { PLAY, PICK_UP, SUIT, CALL, ACCEPT }

# Deals examined per decision; also the whole budget of a headless step().
var max_deals: int = 200


# A copy of the game to play forward. The real one is never touched.
class SimState extends GameState:
	func _log(_msg: String) -> void:
		pass

	func _cards_str(_cards: Array[Card]) -> String:
		return ""


# One decision in progress, so that thinking can be spread over several frames.
class Search:
	var options: Array = []     # [Act, payload]
	var alive: Array[int] = []
	var score: Array[float] = []
	var deals := 0


func step(game: GameState, player: int) -> void:
	assert(game.current_player == player and game.is_game_over() == 0, "step called out of turn")
	var search := _begin(game, player)
	while not _is_settled(search):
		_examine_deal(game, player, search)
	_finish(game, player, search)


func take_turn(game: GameState, tree: SceneTree, on_step: Callable) -> void:
	assert(on_step.is_valid(), "take_turn requires a step callback")
	while game.current_player != 0 and game.is_game_over() == 0:
		var player := game.current_player
		var search := _begin(game, player)
		var turn_ends := Time.get_ticks_msec() + THINK_MS
		while Time.get_ticks_msec() < turn_ends:
			var frame_ends := Time.get_ticks_usec() + FRAME_BUDGET_US
			while not _is_settled(search) and Time.get_ticks_usec() < frame_ends:
				_examine_deal(game, player, search)
			await tree.process_frame
			if game.current_player != player or game.is_game_over() != 0:
				break
		if game.current_player != player or game.is_game_over() != 0:
			continue  # the clock ran out while thinking
		_finish(game, player, search)
		on_step.call()


func _begin(game: GameState, player: int) -> Search:
	var search := Search.new()
	search.options = _options(game, player)
	assert(not search.options.is_empty(), "Bot has nothing to do")
	for i in search.options.size():
		search.alive.append(i)
		search.score.append(0.0)
	return search


func _is_settled(search: Search) -> bool:
	return search.alive.size() <= 1 or search.deals >= max_deals


# Try every option still in the running on the same deal, so luck of the deal cancels out.
func _examine_deal(game: GameState, player: int, search: Search) -> void:
	var deal := _imagine(game, player)
	for i in search.alive:
		search.score[i] += _play_out(_copy(deal), player, search.options[i])
	search.deals += 1
	if search.deals < MIN_DEALS or search.deals % 4 != 0:
		return
	var best := -INF
	for i in search.alive:
		best = maxf(best, search.score[i])
	var margin := DROP_MARGIN * sqrt(float(search.deals)) * 0.5
	search.alive = search.alive.filter(func(i: int) -> bool: return best - search.score[i] <= margin)


func _finish(game: GameState, player: int, search: Search) -> void:
	var best: int = search.alive[0]
	for i in search.alive:
		if search.score[i] > search.score[best]:
			best = i
	_declare_if_waiting(game, player)
	_apply(game, player, search.options[best])
	if game.is_game_over() == 0 and game.can_declare_late(player):
		game.declare_late(player)


# Holding one undeclared plain card at the start of a turn: declaring unlocks it at once.
func _declare_if_waiting(game: GameState, player: int) -> void:
	var hand: Array = game.hands[player]
	if (hand.size() == 1 and hand[0].is_plain() and not game.declared[player]
			and not game.kadi_blocked[player] and not game.awaiting_answer
			and not game.awaiting_suit_choice and not game.awaiting_call):
		game.declare_now(player)


func _options(game: GameState, player: int) -> Array:
	var options: Array = []
	if game.awaiting_suit_choice:
		for suit in 4:
			options.append([Act.SUIT, suit])
		return options

	if game.awaiting_call:
		# Only cards nobody else can hold. Among those already discarded, one per suit is enough.
		var suits_seen := {}
		for c in game.hands[player]:
			if c.rank <= 13:
				options.append([Act.CALL, c])
				suits_seen[c.suit] = true
		for c in game.discard_pile:
			if c.rank <= 13 and not suits_seen.has(c.suit):
				options.append([Act.CALL, c])
				suits_seen[c.suit] = true
		return options

	var seen := {}
	for play in _legal_plays(game, player):
		# Chains of the same cards differ only in which card ends up on top
		var ids: Array = play.map(func(c: Card) -> int: return c.rank * 4 + c.suit)
		var top: int = ids.back()
		ids.sort()
		var key := [ids, top]
		if not seen.has(key):
			seen[key] = true
			options.append([Act.PLAY, play])
	# Going out on a card that cannot win still stops everyone else from winning
	var hand: Array = game.hands[player]
	if hand.size() == 1 and options.is_empty() and game.can_play(hand[0]):
		var last: Array[Card] = [hand[0]]
		options.append([Act.PLAY, last])
	if game.pending_jump_rank != 0:
		options.append([Act.ACCEPT, null])
	elif game.can_pick_up(player):
		options.append([Act.PICK_UP, null])
	return options


func _apply(game: GameState, player: int, option: Array) -> void:
	var one_left: bool = game.hands[player].size() == 1
	var ok := true
	match option[0]:
		Act.PLAY:
			_commit(game, player, option[1])
		Act.PICK_UP:
			game.pick_up(player)
		Act.SUIT:
			ok = game.choose_suit(player, option[1], one_left)
		Act.CALL:
			ok = game.choose_call(player, option[1].rank, option[1].suit, one_left)
		Act.ACCEPT:
			ok = game.accept_jump(player)
	assert(ok, "Bot action was rejected by GameState")


# 1 for a win, 0 for a loss, otherwise the estimated chance of winning from there
func _play_out(sim: GameState, player: int, option: Array) -> float:
	_declare_if_waiting(sim, player)
	_apply(sim, player, option)
	if sim.winner == 0 and sim.can_declare_late(player):
		sim.declare_late(player)
	for i in LOOK_AHEAD:
		if sim.winner != 0 or not sim.active[player]:
			break
		var p := sim.current_player
		_declare_if_waiting(sim, p)
		_quick_step(sim, p)
		if sim.winner == 0 and sim.can_declare_late(p):
			sim.declare_late(p)
	if sim.winner != 0:
		return 1.0 if sim.winner == player + 1 else 0.0
	return _estimate(sim, player)


# The game as it might be: every card this player cannot see is dealt again at random.
func _imagine(game: GameState, player: int) -> GameState:
	var sim := _copy(game)
	var unseen: Array[Card] = sim.draw_pile.cards
	for p in sim.opponents_of(player):
		unseen.append_array(sim.hands[p])
	unseen.shuffle()
	for p in sim.opponents_of(player):
		var size: int = sim.hands[p].size()
		sim.hands[p] = []
		if size == 1 and sim.declared[p]:
			# Everyone heard the declaration, so that last card is a plain one
			for i in unseen.size():
				if unseen[i].is_plain():
					sim.hands[p].append(unseen[i])
					unseen.remove_at(i)
					break
		while sim.hands[p].size() < size:
			sim.hands[p].append(unseen.pop_back())
	return sim


func _copy(game: GameState) -> GameState:
	var sim := SimState.new(game.mode, game.player_count)
	_copy_into(game, sim)
	return sim


func _copy_into(game: GameState, sim: GameState) -> void:
	sim.print_log = false
	sim.direction = game.direction
	sim.active = game.active.duplicate()
	sim.out_reason = game.out_reason.duplicate()
	for p in game.player_count:
		sim.hands[p] = game.hands[p].duplicate()
		sim.pickup_memory[p] = game.pickup_memory[p].duplicate()
	sim.declared = game.declared.duplicate()
	sim.unlocked = game.unlocked.duplicate()
	sim.kadi_blocked = game.kadi_blocked.duplicate()
	sim.late_declare_player = game.late_declare_player
	sim.current_suit = game.current_suit
	sim.current_player = game.current_player
	sim.awaiting_suit_choice = game.awaiting_suit_choice
	sim.pending_penalty = game.pending_penalty
	sim.pending_jump_rank = game.pending_jump_rank
	sim.pending_jump_by = game.pending_jump_by
	sim.awaiting_answer = game.awaiting_answer
	sim.question_suit = game.question_suit
	sim.awaiting_call = game.awaiting_call
	sim.call_rank = game.call_rank
	sim.call_suit = game.call_suit
	sim.call_by = game.call_by
	sim.call_round = game.call_round
	sim.call_prev_suit = game.call_prev_suit
	sim.winner = game.winner
	sim.over_limit_player = game.over_limit_player
	sim.timed_out_player = game.timed_out_player
	sim.draw_pile = Deck.new()
	sim.draw_pile.cards = game.draw_pile.cards.duplicate()
	sim.discard_pile = game.discard_pile.duplicate()


# How every seat plays inside a playout: sensible, and cheap enough to run thousands of times a turn.
func _quick_step(sim: GameState, p: int) -> void:
	var hand: Array = sim.hands[p]
	if sim.awaiting_suit_choice:
		sim.choose_suit(p, _quick_suit(sim, hand), hand.size() == 1)
		return
	if sim.awaiting_call:
		for source in [hand, sim.discard_pile]:
			for c in source:
				if c.rank <= 13:
					sim.choose_call(p, c.rank, c.suit, hand.size() == 1)
					return
	var plains := 0
	for c in hand:
		if c.is_plain():
			plains += 1
	var threat := false
	for opp in sim.player_count:
		if opp != p and sim.active[opp] and sim.hands[opp].size() <= 2:
			threat = true
	var best: Card = null
	var best_value := -INF
	for c in hand:
		if not sim.can_play(c):
			continue
		var value := _quick_value(sim, hand, c, plains, threat)
		if value > best_value:
			best = c
			best_value = value
	if best == null:
		if sim.pending_jump_rank != 0:
			sim.accept_jump(p)
		else:
			sim.pick_up(p)
		return
	var cards: Array[Card] = [best]
	if best.rank != 14 and sim.pending_jump_rank == 0:
		for c in hand:
			if c.rank == best.rank and c != best and cards.size() < hand.size() - 1:
				cards.append(c)
	sim.play_cards(p, cards, hand.size() - cards.size() == 1)


func _quick_value(sim: GameState, hand: Array, card: Card, plains: int, threat: bool) -> float:
	var value := 0.0
	match card.rank:
		14: value = 1.0
		11, 13: value = 5.0 if threat else 3.0
		2, 3: value = 7.0 if threat else 2.0
		12, 8:
			value = 0.0
			for c in hand:
				if c.suit == card.suit and c.rank != 12 and c.rank != 8 and c.rank != 11 and c.rank != 13:
					value = 6.5
					break
		_: value = 6.0
	if hand.size() > 1 and plains == 1 and card.is_plain():
		value -= 3.5  # only a plain card can win, so keep the last one
	elif hand.size() == 2 and plains == 1 and card.rank != 12 and card.rank != 8:
		value += 4.0  # leaves a plain card to win with
	return value


func _quick_suit(sim: GameState, hand: Array) -> int:
	if hand.is_empty():
		return sim.current_suit
	var counts := [0, 0, 0, 0]
	for c in hand:
		if c.rank != 14:
			counts[c.suit] += 1
	return counts.find(counts.max()) if hand.size() > 1 else hand[0].suit


# Chance of winning an unfinished playout, each player weighed against the others.
func _estimate(sim: GameState, player: int) -> float:
	if not sim.active[player]:
		return 0.0
	var mine := exp(_strength(sim, player))
	var total := mine
	for opp in sim.opponents_of(player):
		total += exp(_strength(sim, opp))
	return mine / total


# One weight per entry of _features(), in the same order.
const WEIGHTS: Array[float] = [
	-0.05, 0.052, -0.085, -0.121, -0.008, 0.252, -0.044, 0.327, 0.071, -0.139, -0.214, 0.021, 0.119, -0.136,
	0.233, 0.324, 0.904, 1.069, -0.071, -0.109, 0.4, -0.034, -0.057, 0.139, 0.151, 0.19, 0.113,
]


# What a player's position is worth. The weights were fitted to the
# results of self-played 3 and 4 player games, and hold up equally well with 2 players.
func _strength(sim: GameState, p: int) -> float:
	var f := _features(sim, p)
	var total := 0.0
	for i in f.size():
		total += WEIGHTS[i] * f[i]
	return total


func _features(sim: GameState, p: int) -> Array[float]:
	var hand: Array = sim.hands[p]
	var n := hand.size()
	var plains := 0
	var aces := 0
	var picks := 0
	var jumps := 0
	var questions := 0
	var playable := 0
	var suits := 0
	var ranks := 0
	var top := sim.top_card().rank
	for c in hand:
		var r: int = c.rank
		ranks |= 1 << r
		if r == 14:
			aces += 1
			continue
		suits |= 1 << c.suit
		if r == 2 or r == 3:
			picks += 1
		elif r == 11 or r == 13:
			jumps += 1
		elif r == 12 or r == 8:
			questions += 1
		else:
			plains += 1
		if c.suit == sim.current_suit or r == top:
			playable += 1
	var suit_count := (suits & 1) + (suits >> 1 & 1) + (suits >> 2 & 1) + (suits >> 3 & 1)
	var rank_count := 0
	while ranks != 0:
		ranks &= ranks - 1
		rank_count += 1
	var ready: bool = n == 1 and sim.declared[p]
	var turn: bool = sim.current_player == p
	return [
		float(n), float(n == 0), float(n == 1), float(n == 2),
		pow(maxi(0, n - 6), 2.0), float(plains > 0), float(plains), float(aces),
		float(picks), float(jumps), float(questions), float(playable),
		float(playable > 0), float(suit_count), float(n - rank_count),
		float(ready), float(ready and playable > 0), float(ready and playable > 0 and turn),
		float(turn), float(sim.pending_penalty) if turn else 0.0,
		float(turn and sim.pending_penalty > 0 and picks + aces > 0),
		float(turn and sim.pending_jump_rank != 0), float(turn and sim.awaiting_answer),
		float(turn and sim.awaiting_suit_choice), float(turn and playable > 0),
		float(n == 2 and plains > 0), float(n == 1 and plains == 1),
	]
