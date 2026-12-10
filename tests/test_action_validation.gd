extends SceneTree

const LanMatchHost := preload("res://scripts/net/LanMatchHost.gd")


func _new_host() -> LanMatchHost:
	return LanMatchHost.new(ModeCatalog.create(ModeCatalog.CLASSIC, 2), 2, {1: 0, 42: 1}, 1_000)


func _prepare_play_state(host: LanMatchHost) -> void:
	host.game.current_player = 0
	host.game.hands[0] = [Card.new(6, Card.Suit.HEARTS), Card.new(9, Card.Suit.CLUBS)]
	host.game.discard_pile = [Card.new(5, Card.Suit.HEARTS)]
	host.game.current_suit = Card.Suit.HEARTS
	host.game.pending_penalty = 0
	host.game.pending_jump_rank = 0
	host.game.awaiting_answer = false
	host.game.awaiting_suit_choice = false
	host.game.awaiting_call = false
	host.game.call_rank = 0


func _assert_rejected_unchanged(host: LanMatchHost, peer_id: int, action: String, payload: Dictionary) -> void:
	var before: Dictionary = host.build_snapshot_for(0, 1_000)
	assert(not host.validate_action(peer_id, action, payload).is_empty(), "%s should be rejected" % action)
	var after: Dictionary = host.build_snapshot_for(0, 1_000)
	assert(before == after, "%s validation must not change game state" % action)


func _initialize() -> void:
	var host := _new_host()
	_prepare_play_state(host)
	_assert_rejected_unchanged(host, 1, "unknown_action", {})
	_assert_rejected_unchanged(host, 1, "play_cards", {"declare": false})
	_assert_rejected_unchanged(host, 1, "play_cards", {
		"cards": [{"rank": 7, "suit": Card.Suit.HEARTS}],
		"declare": false
	})
	_assert_rejected_unchanged(host, 1, "play_cards", {
		"cards": [{"rank": 9, "suit": Card.Suit.CLUBS}],
		"declare": false
	})
	_assert_rejected_unchanged(host, 42, "pick_up", {})

	host.game.awaiting_suit_choice = true
	_assert_rejected_unchanged(host, 1, "choose_suit", {"suit": 4, "declare": false})

	host.game.awaiting_suit_choice = false
	assert(host.validate_action(1, "pick_up", {}) == "", "Legal pick_up should be accepted")
	assert(host.validate_action(1, "play_cards", {
		"cards": [{"rank": 6, "suit": Card.Suit.HEARTS}],
		"declare": false
	}) == "", "Legal play_cards should be accepted")

	print("PASS: LAN action validation")
	quit()
