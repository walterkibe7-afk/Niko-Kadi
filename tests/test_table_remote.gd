extends SceneTree

const LanMatchHost := preload("res://scripts/net/LanMatchHost.gd")
const TableScene := preload("res://scenes/table.tscn")


func _initialize() -> void:
	await _run()


func _run() -> void:
	var mode := ModeCatalog.create(ModeCatalog.CLASSIC, 2)
	var host := LanMatchHost.new(mode, 2, {1: 0, 42: 1}, Time.get_ticks_msec())
	var initial_snapshot: Dictionary = host.build_snapshot_for(0, Time.get_ticks_msec())
	var setup := MatchSetup.new("classic", ["local", "remote"], ["You", "Opponent"], [false, false])
	setup.network_mode = "lan_host"
	setup.origin_mode = "friends"
	setup.bot_difficulty = "easy"

	var prog := root.get_node("Progression")
	var saved_arena_id: String = prog.selected_arena_id
	prog.selected_arena_id = "imperial_jade"

	var net := root.get_node("Net")
	net.latest_snapshot.clear()
	RoomSession.setup = setup
	var table := TableScene.instantiate() as Table
	root.add_child(table)
	await process_frame

	if not table._remote_mode:
		push_error("LAN friends-room setup did not initialize a remote table")
		quit(1)
		return

	var selected_arena := CosmeticsCatalog.get_arena(str(prog.selected_arena_id))
	assert(table._bg_fill.color == selected_arena.outer_bg_color, "Remote table applies the selected arena backdrop")
	var board_style := table._arena_board.get_theme_stylebox("panel") as StyleBoxFlat
	assert(board_style.bg_color == selected_arena.board_bg_color, "Remote board applies the selected arena surface")
	assert(table._remote_mode, "Online setup selects remote table mode")
	assert(not table._remote_snapshot_applied and table.game.draw_pile == null, "Remote table waits without starting a local game")
	assert(table.my_avatar_label.text == UrbanTheme.get_avatar_glyph(str(prog.avatar_id)), "Equipped avatar is shown")
	var equipped_frame := CosmeticsCatalog.get_frame(str(prog.selected_frame_id))
	var avatar_style := table.my_avatar.get_theme_stylebox("panel") as StyleBoxFlat
	assert(avatar_style.bg_color == equipped_frame["bg_color"], "Equipped avatar frame is applied")
	var easy_bot: SimpleBot = table._create_bot()
	assert(easy_bot is SimpleBot and not (easy_bot is SmartBot) and easy_bot.mistake_rate == 0.25, "Easy bot difficulty selects the forgiving bot")
	setup.bot_difficulty = "hard"
	assert(table._create_bot() is SmartBot, "Hard bot difficulty selects the strategic bot")
	var rematch_setup: Array = [null]
	var rematch_handler := func(received_setup: MatchSetup) -> void:
		rematch_setup[0] = received_setup
	net.rematch_started.connect(rematch_handler)
	net.latest_snapshot = {"stale": true}
	net._handle_ws_message({
		"type": "rematch_started",
		"seat": 1,
		"user_id": "remote",
		"setup": net._match_setup_to_dict(setup),
	})
	assert(rematch_setup[0] is MatchSetup, "Rematch setup is forwarded to the session")
	assert(net.latest_snapshot.is_empty(), "A rematch discards the previous snapshot")
	net.rematch_started.disconnect(rematch_handler)
	net.rpc_receive_match_snapshot(initial_snapshot)
	assert(table._remote_snapshot_applied, "First network snapshot is applied")
	assert(table.game.hands[0].size() == initial_snapshot["hand"].size(), "Initial local hand comes from snapshot")
	assert(table.my_hand_views.size() == initial_snapshot["hand"].size(), "Initial snapshot creates local hand card views")
	assert(table.draw_pile_view != null, "Initial snapshot creates a draw-pile card view")
	assert(table.draw_pile_view.deck_skin.id == str(prog.selected_deck_id), "Remote draw pile uses the equipped deck")
	assert(table._recent_moves.size() == initial_snapshot["last_discards"].size(), "Initial history is seeded from last_discards")

	var exit_requests := [0]
	table.exit_to_dashboard_requested.connect(func() -> void: exit_requests[0] += 1)
	table._awaiting_server = true
	table._on_remote_network_error("not your turn")
	assert(exit_requests[0] == 0, "A server rule error does not exit to the dashboard")
	assert(not table._awaiting_server, "A rejected remote action unlocks the table")
	assert(table._no_rematch_reason.is_empty(), "A rejected move does not rule out a rematch")
	table._on_remote_player_left("Someone")
	assert(not table._no_rematch_reason.is_empty(), "Someone leaving mid-match rules out a rematch")
	table._on_remote_connection_status_changed("Connected", true)
	assert(exit_requests[0] == 0, "A connected status does not exit to the dashboard")
	table._on_remote_connection_status_changed("Disconnected", false)
	table._on_remote_opponent_left("Opponent left")
	assert(exit_requests[0] == 1, "A disconnect exits to the dashboard once, even when opponent-left follows")
	assert(net.latest_snapshot.is_empty(), "Remote exits disconnect Net and clear cached state")

	var moves_before_repeat := table._recent_moves.size()
	table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
	assert(table._recent_moves.size() == moves_before_repeat, "Repeated snapshot with new Card objects adds no move")

	assert(not table._commit_cards([Card.new(14, Card.Suit.SPADES)]), "Remote play rejects cards not held in the local hand")
	assert(not table._awaiting_server, "Invalid remote play does not wait for a server response")

	table.game.mode = ModeCatalog.create(ModeCatalog.CLASSIC, 3)
	table.game.current_player = 0
	table.game.hands[0] = [Card.new(5, Card.Suit.HEARTS)]
	table.game.call_rank = 5
	table.game.call_suit = Card.Suit.HEARTS
	table.game.call_by = 1
	table.game.call_round = 1
	table._on_draw_pile_clicked()
	assert(not table._awaiting_server, "Draw blocked by a called-card rule is not sent to the server")
	assert(table._dock_status_label.text == "Play the called card before drawing.", "Blocked draw explains the called-card rule")
	table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
	table.game.active[0] = false
	assert(not table._is_over(), "An eliminated player remains in an ongoing multiplayer match")
	table.game.active[0] = true

	var top: Card = host.game.top_card()
	host.game.discard_pile.append(Card.new(top.rank, top.suit))
	table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
	assert(table._recent_moves.size() == moves_before_repeat, "Same rank and suit does not count as a new move")

	host.game.discard_pile.append(Card.new(7 if top.rank != 7 else 9, Card.Suit.SPADES))
	table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
	assert(table._recent_moves.size() == moves_before_repeat + 1, "Changed top-card rank or suit records one move")

	table._awaiting_server = true
	var hand_size := table.game.hands[0].size()
	table._on_draw_pile_clicked()
	assert(table.game.hands[0].size() == hand_size, "Draw tap is ignored while awaiting a snapshot")
	table._on_call_confirmed()
	assert(table._awaiting_server, "Picker confirmation does not clear the in-flight lock")

	table.staged_chain.assign([table.game.hands[0][0]])
	host.game.current_player = 1
	table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
	assert(table.staged_chain.is_empty(), "Staged cards clear when snapshot moves turn to opponent")
	assert(not table.suit_picker_overlay.visible and not table.call_picker_overlay.visible, "Pickers hide when snapshot moves turn to opponent")

	net.latest_snapshot = host.build_snapshot_for(0, Time.get_ticks_msec())
	RoomSession.setup = setup
	var cached_table := TableScene.instantiate() as Table
	root.add_child(cached_table)
	await process_frame
	assert(cached_table._remote_snapshot_applied, "Cached snapshot is applied during table ready")

	table.queue_free()
	cached_table.queue_free()
	await process_frame

	var saved_is_host: bool = net._is_host
	var saved_user_id: String = net.local_network_user_id
	var saved_peer_user_ids: Dictionary = net._peer_user_ids.duplicate()
	net._is_host = true
	net.local_network_user_id = "local"
	net._peer_user_ids[42] = "remote"
	var lan_setup := MatchSetup.new("classic", ["local", "remote"], ["You", "Opponent"], [false, false])
	lan_setup.network_mode = "lan_host"
	lan_setup.origin_mode = "friends"
	RoomSession.setup = lan_setup
	var saved_viewport_size: Vector2i = root.size
	root.size = Vector2i(720, 1612)
	var lan_table := TableScene.instantiate() as Table
	root.add_child(lan_table)
	await process_frame
	assert(lan_table._lan_match_host != null, "LAN friends-room host creates an authoritative match")
	assert(lan_table.my_hand_views.size() == lan_table.game.hands[0].size(), "LAN host renders its dealt cards")
	assert(lan_table._arena_board.size.y > Table.BOARD_RECT.size.y, "Table board grows on a taller viewport")
	assert(lan_table.niko_kadi_button.position.y > 1164.0, "Bottom dock moves down on a taller viewport")
	assert(lan_table.my_hand_views[0].card_size == Table.PLAYER_CARD_SIZE, "Tall viewport preserves card size")
	var local_hand_size: int = lan_table.game.hands[0].size()
	lan_table._on_lan_match_action_received(1, "pick_up", {})
	assert(lan_table.game.hands[0].size() == local_hand_size + 1, "LAN host accepts and applies a local action")
	lan_table.queue_free()
	await process_frame
	root.size = saved_viewport_size
	net._is_host = saved_is_host
	net.local_network_user_id = saved_user_id
	net._peer_user_ids = saved_peer_user_ids
	RoomSession.setup = null
	prog.selected_arena_id = saved_arena_id
	print("PASS: remote snapshots, LAN host authority, move history, and in-flight input lock")
	quit()



# The host's table holds the real game. Its Niko Kadi tap right after playing used to be refused.
func _check_host_late_declaration(table: Table) -> void:
	var g: GameState = table.game
	g.hands[0] = [Card.new(7, Card.Suit.SPADES)] as Array[Card]
	g.current_player = 1
	g.declared[0] = false
	g.kadi_blocked[0] = false
	g.late_declare_player = 0
	table._update_niko_kadi_button_style()
	assert(table._late_declare_open, "The host can announce right after playing")
	table._take_late_declaration()
	assert(g.declared[0] and not g.unlocked[0], "The host's announcement counts, and the guest still gets a turn")
	g.declared[0] = false
	g.current_player = 0
	assert(not table._can_show_niko_kadi(), "No announcing on the turn the last card is played")
