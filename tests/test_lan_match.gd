extends SceneTree

const NetScript := preload("res://scripts/net/Net.gd")
const LanMatchHost := preload("res://scripts/net/LanMatchHost.gd")
const TableScript := preload("res://scripts/ui/table.gd")


func run_test(test_name: String, test_fn: Callable) -> void:
	print("Running: " + test_name)
	test_fn.call()
	print("  PASS")


func _card_list_to_dicts(cards: Array) -> Array:
	var out: Array = []
	for c in cards:
		out.append({"rank": c.rank, "suit": c.suit})
	return out


func _same_cards(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i].rank != b[i].rank or a[i].suit != b[i].suit:
			return false
	return true


func test_01_snapshots_isolate_hands_and_rotate_fields() -> void:
	var mode := ModeCatalog.create(ModeCatalog.CLASSIC, 2)
	var host := LanMatchHost.new(mode, 2, {1: 0, 42: 1}, 1_000)

	var guest_snap := host.build_snapshot_for(1, 1_100)
	assert(not guest_snap.has("log_entries"), "Snapshot must not include log_entries")
	assert(guest_snap.has("question_suit") and guest_snap.has("unlocked"), "Snapshot includes question_suit and unlocked")
	assert(guest_snap.has("pending_jump_by") and guest_snap.has("call_round"), "Snapshot includes pending_jump_by and call_round")
	assert(guest_snap.has("over_limit_player") and guest_snap.has("timed_out_player"), "Snapshot includes over_limit_player and timed_out_player")
	assert(guest_snap.has("last_discards"), "Snapshot includes last_discards")

	var guest_mirror := GameState.new(mode, 2)
	var discards := LanMatchHost.apply_snapshot_to_mirror(guest_mirror, guest_snap)

	# Guest's own hand (index 0 in mirror) must equal host's player 1 hand
	assert(_same_cards(guest_mirror.hands[0], host.game.hands[1]), "Guest mirror hand[0] matches host hand[1]")
	# Guest's opponent hand (index 1 in mirror) must only have placeholder cards of matching size, never host's real cards
	assert(guest_mirror.hands[1].size() == host.game.hands[0].size(), "Guest mirror opponent hand size matches host hand[0] size")
	var host_has_non_placeholder := false
	for c in host.game.hands[0]:
		if not (c.suit == Card.Suit.SPADES and c.rank == 2):
			host_has_non_placeholder = true
			break
	if host_has_non_placeholder:
		assert(not _same_cards(guest_mirror.hands[1], host.game.hands[0]), "Guest must never receive host's real hand cards")

	# Rotated turn: host starts at current_player == 0, so guest sees current_player == 1
	assert(host.game.current_player == 0, "Host starts at player 0")
	assert(guest_mirror.current_player == 1, "Guest mirror sees host turn as player 1")
	assert(discards.size() >= 1, "Initial discard card included in last_discards")


func test_02_actions_lag_credit_and_winner_rotation() -> void:
	var mode := ModeCatalog.create(ModeCatalog.CLASSIC, 2)
	var host := LanMatchHost.new(mode, 2, {1: 0, 42: 1}, 10_000)

	# Host (peer 1) picks up to pass turn cleanly to guest (player 1)
	host.handle_action(1, "pick_up", {}, 11_000, 0)
	assert(host.game.current_player == 1, "Turn passed to guest (player 1)")
	assert(host.clock.running_player == 1, "Clock running for player 1")
	assert(host.clock.remaining_ms[0] == mode.rules.clock_ms - 1_000, "Host clock deducted 1000ms")

	var guest_snap := host.build_snapshot_for(1, 11_000)
	var guest_mirror := GameState.new(mode, 2)
	LanMatchHost.apply_snapshot_to_mirror(guest_mirror, guest_snap)
	assert(guest_mirror.current_player == 0, "Guest mirror sees its own turn as player 0")

	# Guest (peer 42) picks up after 500ms with 80ms RTT lag credit
	host.handle_action(42, "pick_up", {}, 11_500, 80)
	assert(host.game.current_player == 0, "Turn passed back to host")
	assert(host.clock.remaining_ms[1] == mode.rules.clock_ms - 420, "Guest clock credited 80ms RTT (500 - 80 = 420ms)")

	# Simulate guest winning via host state and check winner rotation
	host.game.winner = 2  # 1-based: player 1 (guest) won
	var host_end_snap := host.build_snapshot_for(0, 11_500)
	var guest_end_snap := host.build_snapshot_for(1, 11_500)
	assert(int(host_end_snap["winner"]) == 2, "Host sees guest win as winner == 2")
	assert(int(guest_end_snap["winner"]) == 1, "Guest sees its own win rotated to winner == 1")


func test_03_host_timers_and_disconnect_resolution() -> void:
	var mode := ModeCatalog.create(ModeCatalog.CLASSIC, 2)
	var host := LanMatchHost.new(mode, 2, {1: 0, 42: 1}, 1_000)

	# Guest disconnects mid-match -> treated as timeout/loss for guest
	var changed := host.handle_disconnect(42, 2_000)
	assert(changed, "handle_disconnect reports state change")
	assert(host.game.is_game_over() != 0, "Match ends on guest disconnect")
	assert(host.game.winner == 1, "Host wins when guest disconnects")

	var guest_snap := host.build_snapshot_for(1, 2_000)
	assert(int(guest_snap["winner"]) == 2, "Guest snapshot rotates host win to winner == 2")


func test_04_get_local_ip_not_loopback() -> void:
	var net := NetScript.new()
	var ip: String = net._get_local_ip()
	assert(not ip.is_empty() and not ip.begins_with("127."), "Local LAN IP must not be empty or loopback: %s" % ip)
	print("  Detected LAN IP: " + ip)
	net.free()


func test_05_identical_snapshots_keep_signature_unchanged() -> void:
	var mode := ModeCatalog.create(ModeCatalog.CLASSIC, 2)
	var host := LanMatchHost.new(mode, 2, {1: 0, 42: 1}, 1_000)
	var guest_mirror := GameState.new(mode, 2)

	var snap1 := host.build_snapshot_for(1, 1_000)
	LanMatchHost.apply_snapshot_to_mirror(guest_mirror, snap1)
	var sig1: Dictionary = TableScript.visible_state_signature(guest_mirror)

	# Two seconds later, periodic ping sends a new snapshot with updated clock_remaining_ms only
	var snap2 := host.build_snapshot_for(1, 3_000)
	LanMatchHost.apply_snapshot_to_mirror(guest_mirror, snap2)
	var sig2: Dictionary = TableScript.visible_state_signature(guest_mirror)

	assert(sig1 == sig2, "Two identical game-state snapshots (with only clock ticking) must produce an unchanged signature")


func test_06_two_card_declaration_eligibility() -> void:
	var mode := ModeCatalog.create(ModeCatalog.CLASSIC, 2)
	var g := GameState.new(mode, 2)
	g.start_game()
	g.current_player = 0
	g.current_suit = Card.Suit.HEARTS
	g.discard_pile = [Card.new(5, Card.Suit.HEARTS)]
	g.pending_penalty = 0
	g.pending_jump_rank = 0
	g.awaiting_answer = false
	g.awaiting_suit_choice = false
	g.awaiting_call = false
	g.call_rank = 0

	var tbl: Node2D = TableScript.new()
	tbl.game = g

	# [A♠, 8♥] with only A♠ playable -> remaining 8♥ is special -> cannot declare
	g.hands[0] = [Card.new(14, Card.Suit.SPADES), Card.new(8, Card.Suit.HEARTS)]
	assert(not tbl._has_declaration_play(), "[A♠, 8♥] must disable NIKO KADI")

	# [A♠, 7♣] with A♠ playable -> remaining 7♣ is plain -> can declare
	g.hands[0] = [Card.new(14, Card.Suit.SPADES), Card.new(7, Card.Suit.CLUBS)]
	assert(tbl._has_declaration_play(), "[A♠, 7♣] must enable NIKO KADI")

	# [7♣, 8♥] with 7♣ playable -> remaining 8♥ is special -> cannot declare
	g.discard_pile = [Card.new(5, Card.Suit.CLUBS)]
	g.current_suit = Card.Suit.CLUBS
	g.hands[0] = [Card.new(7, Card.Suit.CLUBS), Card.new(8, Card.Suit.HEARTS)]
	assert(not tbl._has_declaration_play(), "[7♣, 8♥] must disable NIKO KADI")

	tbl.free()


func test_07_apply_snapshot_reuses_card_objects() -> void:
	var mode := ModeCatalog.create(ModeCatalog.CLASSIC, 2)
	var host := LanMatchHost.new(mode, 2, {1: 0, 42: 1}, 1_000)
	var mirror := GameState.new(mode, 2)

	var snap := host.build_snapshot_for(1, 1_000)
	LanMatchHost.apply_snapshot_to_mirror(mirror, snap)
	var first_refs: Array[Card] = mirror.hands[0].duplicate()

	var snap2 := host.build_snapshot_for(1, 3_000)
	LanMatchHost.apply_snapshot_to_mirror(mirror, snap2)

	assert(mirror.hands[0].size() == first_refs.size(), "Hand size unchanged")
	for i in first_refs.size():
		assert(is_same(mirror.hands[0][i], first_refs[i]), "Card %d must be the identical object across snapshots" % i)


func test_08_lone_playable_card_not_chain_extendable_after_second_snapshot() -> void:
	var mode := ModeCatalog.create(ModeCatalog.CLASSIC, 2)
	var host := LanMatchHost.new(mode, 2, {1: 0, 42: 1}, 1_000)
	host.game.current_player = 1
	host.game.current_suit = Card.Suit.HEARTS
	host.game.discard_pile = [Card.new(5, Card.Suit.HEARTS)]
	host.game.pending_penalty = 0
	host.game.pending_jump_rank = 0
	host.game.awaiting_answer = false
	host.game.awaiting_suit_choice = false
	host.game.awaiting_call = false
	host.game.call_rank = 0
	# Hand with no duplicate ranks: 6♥ (playable), 9♠, 10♦
	host.game.hands[1] = [Card.new(6, Card.Suit.HEARTS), Card.new(9, Card.Suit.SPADES), Card.new(10, Card.Suit.DIAMONDS)]

	var mirror := GameState.new(mode, 2)
	var tbl: Node2D = TableScript.new()
	tbl.game = mirror

	var snap1 := host.build_snapshot_for(1, 1_000)
	LanMatchHost.apply_snapshot_to_mirror(mirror, snap1)
	var lone_card: Card = mirror.hands[0][0]

	var snap2 := host.build_snapshot_for(1, 3_000)
	LanMatchHost.apply_snapshot_to_mirror(mirror, snap2)

	assert(not tbl._can_extend_chain(lone_card), "Lone playable card with no duplicate rank must NOT be chain-extendable after second snapshot")
	tbl.free()


func test_09_staged_chain_preserves_identity_on_identical_snapshot() -> void:
	var mode := ModeCatalog.create(ModeCatalog.CLASSIC, 2)
	var host := LanMatchHost.new(mode, 2, {1: 0, 42: 1}, 1_000)
	host.game.current_player = 1
	host.game.current_suit = Card.Suit.HEARTS
	host.game.discard_pile = [Card.new(5, Card.Suit.HEARTS)]
	host.game.pending_penalty = 0
	host.game.pending_jump_rank = 0
	host.game.awaiting_answer = false
	host.game.awaiting_suit_choice = false
	host.game.awaiting_call = false
	host.game.call_rank = 0
	host.game.hands[1] = [Card.new(6, Card.Suit.HEARTS), Card.new(6, Card.Suit.CLUBS), Card.new(9, Card.Suit.SPADES)]

	var mirror := GameState.new(mode, 2)
	var tbl: Node2D = TableScript.new()
	tbl.game = mirror

	var snap1 := host.build_snapshot_for(1, 1_000)
	LanMatchHost.apply_snapshot_to_mirror(mirror, snap1)
	tbl.staged_chain.assign([mirror.hands[0][0], mirror.hands[0][1]])

	var snap2 := host.build_snapshot_for(1, 3_000)
	var sig_before := TableScript.visible_state_signature(mirror)
	LanMatchHost.apply_snapshot_to_mirror(mirror, snap2)
	assert(TableScript.visible_state_signature(mirror) == sig_before, "Signature unchanged on identical snapshot")

	assert(tbl.staged_chain.size() == 2, "Both staged cards remain staged")
	for sc in tbl.staged_chain:
		assert(mirror.hands[0].has(sc), "Staged card must be in game.hands[0] by object identity")
	tbl.free()


func _init() -> void:
	run_test("01. Snapshots isolate hands and rotate fields", test_01_snapshots_isolate_hands_and_rotate_fields)
	run_test("02. Actions, lag_credit_ms, and winner rotation", test_02_actions_lag_credit_and_winner_rotation)
	run_test("03. Host disconnect resolution", test_03_host_timers_and_disconnect_resolution)
	run_test("04. Net._get_local_ip returns real LAN IP", test_04_get_local_ip_not_loopback)
	run_test("05. Identical snapshots keep visible signature unchanged", test_05_identical_snapshots_keep_signature_unchanged)
	run_test("06. Two-card declaration eligibility matches can_declare_on_play", test_06_two_card_declaration_eligibility)
	run_test("07. apply_snapshot_to_mirror reuses Card objects", test_07_apply_snapshot_reuses_card_objects)
	run_test("08. Lone playable card not chain-extendable after second snapshot", test_08_lone_playable_card_not_chain_extendable_after_second_snapshot)
	run_test("09. Staged chain preserves identity on identical snapshot", test_09_staged_chain_preserves_identity_on_identical_snapshot)
	print("\n=== ALL LAN MATCH TESTS PASSED ===")
	quit()
