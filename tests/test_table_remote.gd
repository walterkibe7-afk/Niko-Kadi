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
	setup.network_mode = "online_host"

	var prog := root.get_node("Progression")
	var saved_arena_id: String = prog.selected_arena_id
	prog.selected_arena_id = "imperial_jade"

	var net := root.get_node("Net")
	net.latest_snapshot.clear()
	RoomSession.setup = setup
	var table := TableScene.instantiate() as Table
	root.add_child(table)
	await process_frame

	assert(table._bg_fill.color == UrbanTheme.BG_DIRTY_CREAM, "Remote table keeps the cream palette for every selected arena")
	var board_style := table._arena_board.get_theme_stylebox("panel") as StyleBoxFlat
	assert(board_style.bg_color == Color("#F3EBDD"), "Remote board uses the shared solo table surface")
	assert(table._remote_mode, "Online setup selects remote table mode")
	assert(not table._remote_snapshot_applied and table.game.draw_pile == null, "Remote table waits without starting a local game")
	net.rpc_receive_match_snapshot(initial_snapshot)
	assert(table._remote_snapshot_applied, "First network snapshot is applied")
	assert(table.game.hands[0].size() == initial_snapshot["hand"].size(), "Initial local hand comes from snapshot")
	assert(table._recent_moves.size() == initial_snapshot["last_discards"].size(), "Initial history is seeded from last_discards")

	var exit_requests := [0]
	table.exit_to_dashboard_requested.connect(func() -> void: exit_requests[0] += 1)
	table._on_remote_network_error("not your turn")
	assert(exit_requests[0] == 0, "A server rule error does not exit to the dashboard")
	table._on_remote_connection_status_changed("Connected", true)
	assert(exit_requests[0] == 0, "A connected status does not exit to the dashboard")
	table._on_remote_connection_status_changed("Disconnected", false)
	table._on_remote_opponent_left("Opponent left")
	assert(exit_requests[0] == 2, "Disconnect and opponent-left events exit to the dashboard")
	assert(net.latest_snapshot.is_empty(), "Remote exits disconnect Net and clear cached state")

	var moves_before_repeat := table._recent_moves.size()
	table._apply_remote_snapshot(host.build_snapshot_for(0, Time.get_ticks_msec()))
	assert(table._recent_moves.size() == moves_before_repeat, "Repeated snapshot with new Card objects adds no move")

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
	RoomSession.setup = null
	prog.selected_arena_id = saved_arena_id
	print("PASS: remote table snapshots, move history, and in-flight input lock")
	quit()
