class_name LanMatchHost
extends RefCounted

var game: GameState
var clock: ChessClock

var _peer_to_player: Dictionary = {}  # peer_id: int -> player_index: int
var _player_to_peer: Dictionary = {}  # player_index: int -> peer_id: int

var _answer_key := ""
var _answer_deadline_ms := -1
var _jump_key := ""
var _jump_declare_delay_until_ms := -1
var _jump_deadline_ms := -1
var _forced_pickup_key := ""
var _forced_pickup_deadline_ms := -1


func _init(p_mode: GameMode, p_player_count: int, p_peer_to_player: Dictionary, now_ms: int) -> void:
	assert(p_player_count >= 2 and p_player_count <= 4, "LanMatchHost supports 2-4 players, got %d" % p_player_count)
	game = GameState.new(p_mode, p_player_count)
	clock = ChessClock.new(p_player_count, p_mode.rules.clock_ms)
	game.player_eliminated.connect(_on_player_eliminated)
	game.start_game()
	for pid in p_peer_to_player:
		var p_idx := int(p_peer_to_player[pid])
		_peer_to_player[int(pid)] = p_idx
		_player_to_peer[p_idx] = int(pid)
	assert(_peer_to_player.size() == p_player_count, "All players must have peer mappings")
	clock.start(game.current_player, now_ms)
	_refresh_timer_deadlines(now_ms)


func player_for_peer(peer_id: int) -> int:
	assert(_peer_to_player.has(peer_id), "Unknown peer_id: %d" % peer_id)
	return int(_peer_to_player[peer_id])


func peer_for_player(player_idx: int) -> int:
	assert(_player_to_peer.has(player_idx), "Unknown player_idx: %d" % player_idx)
	return int(_player_to_peer[player_idx])


func validate_action(peer_id: int, action: String, payload) -> String:
	if game.is_game_over() != 0:
		return "Match is already over"
	if not _peer_to_player.has(peer_id):
		return "Unknown player"
	if not action in ["play_cards", "pick_up", "choose_suit", "choose_call", "accept_jump", "declare_now", "declare_late"]:
		return "Unknown action"
	if not payload is Dictionary:
		return "Invalid payload"

	var player := int(_peer_to_player[peer_id])
	match action:
		"play_cards":
			if not payload.has("cards") or not payload["cards"] is Array:
				return "Invalid cards"
			if not payload.has("declare") or typeof(payload["declare"]) != TYPE_BOOL:
				return "Invalid declaration"
			var cards: Array = payload["cards"]
			if cards.is_empty():
				return "No cards selected"
			if player != game.current_player:
				return "Not your turn"
			if game.awaiting_suit_choice or game.awaiting_call:
				return "Resolve the pending choice first"
			var seen_cards: Dictionary = {}
			var first_card: Card
			for item in cards:
				if not item is Dictionary or not item.has("rank") or not item.has("suit"):
					return "Invalid card"
				if not _is_integer_value(item["rank"]) or not _is_integer_value(item["suit"]):
					return "Invalid card"
				var card_rank := int(item["rank"])
				var card_suit := int(item["suit"])
				if card_rank < 2 or card_rank > 14 or card_suit < 0 or card_suit > 3:
					return "Invalid card"
				var card_key := "%d:%d" % [card_rank, card_suit]
				if seen_cards.has(card_key):
					return "Duplicate card"
				seen_cards[card_key] = true
				var found := false
				for hand_card in game.hands[player]:
					if hand_card.rank == card_rank and hand_card.suit == card_suit:
						found = true
						if first_card == null:
							first_card = hand_card
						break
				if not found:
					return "Card not in hand"
				if card_rank != first_card.rank:
					return "Cards must share a rank"
			if cards.size() > 1 and cards.size() >= game.hands[player].size():
				return "A chain cannot empty your hand"
			if not game.can_play(first_card):
				return "Illegal card"
		"pick_up":
			if not game.can_pick_up(player):
				return "Cannot pick up now"
		"choose_suit":
			if not payload.has("suit") or not _is_integer_value(payload["suit"]):
				return "Invalid suit"
			if not payload.has("declare") or typeof(payload["declare"]) != TYPE_BOOL:
				return "Invalid declaration"
			if player != game.current_player or not game.awaiting_suit_choice:
				return "No suit choice is pending"
			var chosen_suit := int(payload["suit"])
			if chosen_suit < 0 or chosen_suit > 3:
				return "Invalid suit"
		"choose_call":
			if not payload.has("rank") or not _is_integer_value(payload["rank"]):
				return "Invalid rank"
			if not payload.has("suit") or not _is_integer_value(payload["suit"]):
				return "Invalid suit"
			if not payload.has("declare") or typeof(payload["declare"]) != TYPE_BOOL:
				return "Invalid declaration"
			if player != game.current_player or not game.awaiting_call:
				return "No call is pending"
			var called_rank := int(payload["rank"])
			var called_suit := int(payload["suit"])
			if called_rank < 2 or called_rank > 13:
				return "Invalid rank"
			if called_suit < 0 or called_suit > 3:
				return "Invalid suit"
		"accept_jump":
			if game.pending_jump_rank == 0 or player != game.current_player:
				return "No jump to accept"
		"declare_now":
			if player != game.current_player:
				return "Not your turn"
			if game.awaiting_answer:
				return "Cannot declare while answering"
			if game.kadi_blocked[player]:
				return "Cannot declare after a J or K skip"
			if game.declared[player] or game.hands[player].size() != 1 or not game.hands[player][0].is_plain():
				return "Declaration requires one plain card"
		"declare_late":
			if not game.can_declare_late(player):
				return "Too late to declare Niko Kadi"

	return ""


func handle_action(sender_peer_id: int, action: String, payload: Dictionary, now_ms: int, lag_credit_ms: int) -> void:
	assert(game.is_game_over() == 0, "Match is already over")
	var player := player_for_peer(sender_peer_id)
	var prev_running := clock.running_player

	match action:
		"play_cards":
			assert(player == game.current_player, "play_cards out of turn")
			var raw_cards: Array = payload["cards"]
			var typed_cards: Array[Card] = _resolve_hand_cards(player, raw_cards)
			var declare := bool(payload["declare"])
			var ok := game.play_cards(player, typed_cards, declare)
			assert(ok, "Illegal play_cards rejected by host")
		"pick_up":
			assert(player == game.current_player, "pick_up out of turn")
			game.pick_up(player)
		"choose_suit":
			assert(player == game.current_player, "choose_suit out of turn")
			var ok := game.choose_suit(player, int(payload["suit"]), bool(payload["declare"]))
			assert(ok, "Illegal choose_suit rejected by host")
		"choose_call":
			assert(player == game.current_player, "choose_call out of turn")
			var ok := game.choose_call(player, int(payload["rank"]), int(payload["suit"]), bool(payload["declare"]))
			assert(ok, "Illegal choose_call rejected by host")
		"accept_jump":
			assert(player == game.current_player, "accept_jump out of turn")
			var ok := game.accept_jump(player)
			assert(ok, "Illegal accept_jump rejected by host")
		"declare_now":
			assert(player == game.current_player, "declare_now out of turn")
			game.declare_now(player)
		"declare_late":
			game.declare_late(player)
		_:
			assert(false, "Unknown match action: %s" % action)

	_sync_clock_after_change(prev_running, now_ms, lag_credit_ms)
	_refresh_timer_deadlines(now_ms)


func handle_disconnect(peer_id: int, now_ms: int) -> bool:
	if game.is_game_over() != 0:
		return false
	var player := player_for_peer(peer_id)
	if not game.active[player]:
		return false
	if clock.running_player == player:
		clock.stop(now_ms, 0)
	clock.retire(player)
	if player == game.current_player:
		game.resolve_timeout(player)
	else:
		game.eliminate(player, GameState.OutReason.TIMEOUT)
	if game.is_game_over() == 0 and clock.running_player == -1:
		clock.start(game.current_player, now_ms)
	_refresh_timer_deadlines(now_ms)
	return true


func declare_forfeit(peer_id: int, now_ms: int) -> void:
	if not handle_disconnect(peer_id, now_ms):
		return
	if game.is_game_over() != 0 and clock.running_player != -1:
		clock.stop(now_ms, 0)
		_refresh_timer_deadlines(now_ms)


func tick(now_ms: int) -> bool:
	if game.is_game_over() != 0:
		return false

	var flagged := clock.flagged_player(now_ms)
	if flagged != -1:
		clock.stop(now_ms, 0)
		game.resolve_timeout(flagged)
		clock.retire(flagged)
		_sync_clock_after_change(-1, now_ms, 0)
		_refresh_timer_deadlines(now_ms)
		return true

	_refresh_timer_deadlines(now_ms)

	if game.awaiting_answer and _answer_deadline_ms != -1 and now_ms >= _answer_deadline_ms:
		var prev := clock.running_player
		game.pick_up(game.current_player)
		_sync_clock_after_change(prev, now_ms, 0)
		_refresh_timer_deadlines(now_ms)
		return true

	if game.pending_jump_rank != 0:
		if _jump_declare_delay_until_ms != -1:
			if now_ms < _jump_declare_delay_until_ms:
				return false
			_jump_declare_delay_until_ms = -1
			if game.has_legal_move(game.current_player):
				_jump_deadline_ms = now_ms + 3000
				return false
			var prev := clock.running_player
			var ok := game.accept_jump(game.current_player)
			assert(ok, "accept_jump failed during host tick")
			_sync_clock_after_change(prev, now_ms, 0)
			_refresh_timer_deadlines(now_ms)
			return true
		if _jump_deadline_ms != -1 and now_ms >= _jump_deadline_ms:
			var prev := clock.running_player
			var ok := game.accept_jump(game.current_player)
			assert(ok, "accept_jump failed on jump timeout")
			_sync_clock_after_change(prev, now_ms, 0)
			_refresh_timer_deadlines(now_ms)
			return true

	if _forced_pickup_deadline_ms != -1 and now_ms >= _forced_pickup_deadline_ms:
		var prev := clock.running_player
		game.pick_up(game.current_player)
		_sync_clock_after_change(prev, now_ms, 0)
		_refresh_timer_deadlines(now_ms)
		return true

	return false


func build_snapshot_for(viewer_player: int, now_ms: int) -> Dictionary:
	var n := game.player_count
	assert(viewer_player >= 0 and viewer_player < n, "Bad viewer_player")

	var own_hand: Array = []
	for c in game.hands[viewer_player]:
		own_hand.append({"rank": c.rank, "suit": c.suit})

	var hand_sizes: Array[int] = []
	var declared_rot: Array[bool] = []
	var active_rot: Array[bool] = []
	var unlocked_rot: Array[bool] = []
	var blocked_rot: Array[bool] = []
	var clock_rot: Array[int] = []
	for offset in n:
		var src := (viewer_player + offset) % n
		hand_sizes.append(game.hands[src].size())
		declared_rot.append(game.declared[src])
		active_rot.append(game.active[src])
		unlocked_rot.append(game.unlocked[src])
		blocked_rot.append(game.kadi_blocked[src])
		clock_rot.append(clock.time_left(src, now_ms))

	var top := game.top_card()
	var top_dict := {"rank": top.rank, "suit": top.suit}

	var last_discards: Array = []
	var dp_start := maxi(game.discard_pile.size() - 5, 0)
	for idx in range(dp_start, game.discard_pile.size()):
		var dc: Card = game.discard_pile[idx]
		last_discards.append({"rank": dc.rank, "suit": dc.suit})

	return {
		"hand": own_hand,
		"hand_sizes": hand_sizes,
		"top_card": top_dict,
		"last_discards": last_discards,
		"current_suit": game.current_suit,
		"current_player": _rot(game.current_player, viewer_player, n),
		"direction": game.direction,
		"pending_penalty": game.pending_penalty,
		"pending_jump_rank": game.pending_jump_rank,
		"pending_jump_by": _rot_opt(game.pending_jump_by, viewer_player, n),
		"awaiting_answer": game.awaiting_answer,
		"awaiting_suit_choice": game.awaiting_suit_choice,
		"awaiting_call": game.awaiting_call,
		"question_suit": game.question_suit,
		"call_rank": game.call_rank,
		"call_suit": game.call_suit,
		"call_by": _rot_opt(game.call_by, viewer_player, n),
		"call_round": game.call_round,
		"declared": declared_rot,
		"late_declare_player": _rot_opt(game.late_declare_player, viewer_player, n),
		"active": active_rot,
		"unlocked": unlocked_rot,
		"kadi_blocked": blocked_rot,
		"winner": 0 if game.winner == 0 else 1 + _rot(game.winner - 1, viewer_player, n),
		"over_limit_player": _rot_opt(game.over_limit_player, viewer_player, n),
		"timed_out_player": _rot_opt(game.timed_out_player, viewer_player, n),
		"draw_pile_size": game.draw_pile.cards.size(),
		"clock_remaining_ms": clock_rot,
		"clock_running_player": _rot_opt(clock.running_player, viewer_player, n),
	}


static func apply_snapshot_to_mirror(mirror: GameState, snap: Dictionary) -> Array[Card]:
	var n := mirror.player_count
	var hand_sizes: Array = snap["hand_sizes"]
	assert(hand_sizes.size() == n, "Snapshot hand_sizes mismatch")

	var existing_hand: Array = mirror.hands[0]
	var used_indices: Array[int] = []
	var my_hand: Array[Card] = []
	for cd in snap["hand"]:
		var r := int(cd["rank"])
		var s := int(cd["suit"])
		var reused: Card = null
		for idx in existing_hand.size():
			if idx in used_indices:
				continue
			var candidate: Card = existing_hand[idx]
			if candidate.rank == r and candidate.suit == s:
				reused = candidate
				used_indices.append(idx)
				break
		my_hand.append(reused if reused != null else Card.new(r, s))
	mirror.hands[0] = my_hand
	assert(mirror.hands[0].size() == int(hand_sizes[0]), "Own hand size mismatch")

	for p in range(1, n):
		var opp_hand: Array[Card] = []
		for _i in int(hand_sizes[p]):
			opp_hand.append(Card.new(2, Card.Suit.SPADES))
		mirror.hands[p] = opp_hand

	var dp: Array[Card] = []
	var discards_out: Array[Card] = []
	for dd in snap["last_discards"]:
		var c := Card.new(int(dd["rank"]), int(dd["suit"]))
		dp.append(c)
		discards_out.append(c)
	mirror.discard_pile = dp

	var draw_cards: Array[Card] = []
	for _i in int(snap["draw_pile_size"]):
		draw_cards.append(Card.new(2, Card.Suit.SPADES))
	var deck := Deck.new()
	deck.cards = draw_cards
	mirror.draw_pile = deck

	mirror.current_suit = int(snap["current_suit"])
	mirror.current_player = int(snap["current_player"])
	mirror.direction = int(snap["direction"])
	mirror.pending_penalty = int(snap["pending_penalty"])
	mirror.pending_jump_rank = int(snap["pending_jump_rank"])
	mirror.pending_jump_by = int(snap["pending_jump_by"])
	mirror.awaiting_answer = bool(snap["awaiting_answer"])
	mirror.awaiting_suit_choice = bool(snap["awaiting_suit_choice"])
	mirror.awaiting_call = bool(snap["awaiting_call"])
	mirror.question_suit = int(snap["question_suit"])
	mirror.call_rank = int(snap["call_rank"])
	mirror.call_suit = int(snap["call_suit"])
	mirror.call_by = int(snap["call_by"])
	mirror.call_round = int(snap["call_round"])

	var decl: Array[bool] = []
	decl.assign(snap["declared"])
	mirror.declared = decl
	mirror.late_declare_player = int(snap.get("late_declare_player", -1))

	var act: Array[bool] = []
	act.assign(snap["active"])
	mirror.active = act

	var unl: Array[bool] = []
	unl.assign(snap["unlocked"])
	mirror.unlocked = unl

	if snap.has("kadi_blocked"):
		var blocked: Array[bool] = []
		blocked.assign(snap["kadi_blocked"])
		mirror.kadi_blocked = blocked

	mirror.winner = int(snap["winner"])
	mirror.over_limit_player = int(snap["over_limit_player"])
	mirror.timed_out_player = int(snap["timed_out_player"])

	return discards_out


func _resolve_hand_cards(player: int, raw_cards: Array) -> Array[Card]:
	var remaining := game.hands[player].duplicate()
	var out: Array[Card] = []
	for item in raw_cards:
		var r := int(item["rank"])
		var s := int(item["suit"])
		var found_idx := -1
		for i in remaining.size():
			if remaining[i].rank == r and remaining[i].suit == s:
				found_idx = i
				break
		assert(found_idx != -1, "Card not in player's hand: rank=%d suit=%d" % [r, s])
		out.append(remaining[found_idx])
		remaining.remove_at(found_idx)
	return out


func _is_integer_value(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	return typeof(value) == TYPE_FLOAT and is_finite(float(value)) and floor(float(value)) == float(value)


func _on_player_eliminated(player: int, _reason: int) -> void:
	clock.retire(player)


func _sync_clock_after_change(prev_running: int, now_ms: int, lag_credit_ms: int) -> void:
	if game.is_game_over() != 0:
		if clock.running_player != -1:
			clock.stop(now_ms, lag_credit_ms)
		return
	if prev_running != game.current_player:
		if clock.running_player != -1:
			clock.stop(now_ms, lag_credit_ms)
		clock.start(game.current_player, now_ms)


func _refresh_timer_deadlines(now_ms: int) -> void:
	if game.is_game_over() != 0:
		_answer_key = ""
		_answer_deadline_ms = -1
		_jump_key = ""
		_jump_declare_delay_until_ms = -1
		_jump_deadline_ms = -1
		_forced_pickup_key = ""
		_forced_pickup_deadline_ms = -1
		return

	if game.awaiting_answer:
		var ak := "%d:%d" % [game.current_player, game.discard_pile.size()]
		if ak != _answer_key:
			_answer_key = ak
			var delay := 3000 if game.has_legal_move(game.current_player) else 1000
			_answer_deadline_ms = now_ms + delay
	else:
		_answer_key = ""
		_answer_deadline_ms = -1

	if game.pending_jump_rank != 0:
		var jk := "%d:%d:%d" % [game.current_player, game.pending_jump_rank, game.discard_pile.size()]
		if jk != _jump_key:
			_jump_key = jk
			var any_opp_decl := false
			for opp in game.opponents_of(game.current_player):
				if game.has_declared(opp):
					any_opp_decl = true
					break
			if any_opp_decl:
				_jump_declare_delay_until_ms = now_ms + 1400
				_jump_deadline_ms = -1
			elif game.has_legal_move(game.current_player):
				_jump_declare_delay_until_ms = -1
				_jump_deadline_ms = now_ms + 3000
			else:
				_jump_declare_delay_until_ms = now_ms
				_jump_deadline_ms = -1
	else:
		_jump_key = ""
		_jump_declare_delay_until_ms = -1
		_jump_deadline_ms = -1

	var forced_needed := (
		game.call_rank != 0
		and game.call_by == game.current_player
		and game.can_pick_up(game.current_player)
		and not game.has_legal_move(game.current_player)
	)
	if forced_needed:
		var fk := "%d:%d" % [game.current_player, game.call_round]
		if fk != _forced_pickup_key:
			_forced_pickup_key = fk
			_forced_pickup_deadline_ms = now_ms + 1000
	else:
		_forced_pickup_key = ""
		_forced_pickup_deadline_ms = -1


static func _rot(idx: int, viewer: int, n: int) -> int:
	return (idx - viewer + n) % n


static func _rot_opt(idx: int, viewer: int, n: int) -> int:
	if idx == -1:
		return -1
	return (idx - viewer + n) % n
