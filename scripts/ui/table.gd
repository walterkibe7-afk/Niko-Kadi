class_name Table
extends Node2D

signal match_finished(player_won: bool)
signal exit_to_dashboard_requested
signal rematch_requested

# 720x1280 portrait viewport with framed tabletop arena, 4-corner medallions, and bottom dock
const SCREEN_SIZE := Vector2(720.0, 1280.0)
const MARGIN := 48.0
const TOP_SAFE_Y := 88.0
const CORNER_RIBBON_SIZE := Vector2(170.0, 58.0)
const OPP_PFP_SIZE := Vector2(60.0, 60.0)
const OPP_JUMP_DECLARED_NOTICE := "Opponent declared Niko Kadi! Counter with a J/K, or you're skipped"
const BOARD_RECT := Rect2(36.0, 182.0, 648.0, 594.0)
const EXTRA_BOARD_HEIGHT_RATIO := 0.8
const EXTRA_HAND_Y_RATIO := 0.95
const EXTRA_DOCK_Y_RATIO := 0.95

# Card sizes (250:350 = 1:1.4 aspect ratio)
const PLAYER_CARD_SIZE := Vector2(130.0, 182.0)
const PILE_CARD_SIZE := Vector2(120.0, 168.0)

# 5-slot last moves strip tucked safely inside top of framed board between corner seats
const HISTORY_SLOT_SIZE := Vector2(50.0, 64.0)
const HISTORY_SLOT_GAP := 7.0
const HISTORY_CENTER_Y := 246.0
const MAX_RECENT_MOVES := 5

# Fan clamping
const MAX_FAN_HALF_ANGLE := 14.0

# Table coordinates (720x1280)
const DRAW_POS := Vector2(288.0, 456.0)
const DISCARD_POS := Vector2(432.0, 456.0)
const MY_HAND_POS := Vector2(360.0, 944.0)

const CARD_VIEW_SCENE := preload("res://scenes/card_view.tscn")
const SIMPLE_BOT := preload("res://scripts/bot/simple_bot.gd")
const SMART_BOT := preload("res://scripts/bot/smart_bot.gd")
const LanMatchHost := preload("res://scripts/net/LanMatchHost.gd")

const SUIT_SYMBOLS := ["♥", "♦", "♣", "♠"]

var setup: MatchSetup
var game: GameState
var clock: ChessClock = null

@onready var background: TextureRect = get_node_or_null("Background")
@onready var felt_texture: TextureRect = get_node_or_null("BackgroundLayer/FeltTexture")
@onready var vignette: ColorRect = get_node_or_null("BackgroundLayer/Vignette")
@onready var draw_pile_slot: Panel = get_node_or_null("BackgroundLayer/DrawPileSlotBG")
@onready var discard_slot: Panel = get_node_or_null("BackgroundLayer/DiscardSlotBG")

@onready var top_bar: Node2D = $TopBar
@onready var lobby_button: Button = $TopBar/LobbyButton
@onready var bot_button: Button = get_node_or_null("TopBar/BotButton")
@onready var log_toggle_button: Button = get_node_or_null("TopBar/LogToggleButton")
@onready var settings_button: Button = get_node_or_null("TopBar/SettingsButton")

@onready var opp_area: Node2D = $OpponentArea
@onready var opp_panel: Panel = $OpponentArea/OppPanel
@onready var opponent_banner: Panel = get_node_or_null("OpponentBanner")
@onready var player_banner: Panel = get_node_or_null("PlayerBanner")

@onready var center_area: Node2D = $CenterArea
@onready var notice_banner: Label = get_node_or_null("CenterArea/NoticeBanner")
@onready var turn_label: Label = get_node_or_null("CenterArea/TurnLabel")
@onready var suit_indicator_panel: Panel = $CenterArea/SuitChip
@onready var suit_indicator_label: Label = $CenterArea/SuitChip/SuitLabel
@onready var game_over_label: Label = $CenterArea/GameOverLabel
@onready var jump_notice_panel: Panel = get_node_or_null("CenterArea/JumpNoticePanel")
@onready var accept_skip_button: Button = get_node_or_null("CenterArea/AcceptSkipButton")

@onready var my_area: Node2D = $MyArea
@onready var my_panel: Panel = $MyArea/MyPanel
@onready var my_avatar: Panel = $MyArea/MyPanel/MyAvatar
@onready var my_avatar_label: Label = $MyArea/MyPanel/MyAvatar/MyAvatarLabel
@onready var my_name_label: Label = $MyArea/MyPanel/MyNameLabel
@onready var my_count_label: Label = $MyArea/MyPanel/MyCountLabel
@onready var my_clock_label: Label = $MyArea/MyPanel/MyClockLabel
@onready var my_turn_indicator: Panel = $MyArea/MyPanel/MyTurnIndicator
@onready var my_penalty_badge: Label = $MyArea/MyPanel/MyPenaltyBadge

@onready var bottom_controls: Node2D = $BottomControls
@onready var niko_kadi_button: Button = $BottomControls/NikoButton
@onready var niko_kadi_hint: Label = get_node_or_null("BottomControls/NikoHint")
@onready var locked_hint: Label = get_node_or_null("BottomControls/LockedHint")

@onready var suit_picker_overlay: ColorRect = $SuitPicker
@onready var suit_picker_bg: Panel = $SuitPicker/SuitPickerBG
@onready var suit_buttons: Array[Button] = [
	$SuitPicker/BtnHearts,
	$SuitPicker/BtnDiamonds,
	$SuitPicker/BtnClubs,
	$SuitPicker/BtnSpades,
]
@onready var suit_picker_niko_button: Button = $SuitPicker/NikoToggle
@onready var sys_log_panel: Panel = get_node_or_null("SysLogPanel")

var _history_row: HBoxContainer = null
var _history_slots: Array[Dictionary] = []
var _recent_moves: Array[Dictionary] = []
var _last_recorded_top_card: Card = null
var _last_recorded_top_signature: Dictionary = {}

var is_niko_kadi_declared: bool = false
var is_suit_picker_niko: bool = false
var call_picker_overlay: ColorRect = null
var _call_rank_buttons: Array[Button] = []
var _call_suit_buttons: Array[Button] = []
var _call_niko_button: Button = null
var _call_confirm_button: Button = null
var _call_selected_rank: int = 0
var _call_selected_suit: int = -1
var is_call_picker_niko: bool = false
var _direction_label: Label = null
var _late_declare_open: bool = false
var _answer_timer_token: int = 0
var _forced_pickup_active: bool = false
var _forced_pickup_token: int = 0

var _game_over_shown: bool = false
var _jump_state_active: bool = false
var _jump_flow_token: int = 0
var _jump_waiting_for_input: bool = false
var _opp_declare_seen: bool = false
var _my_declare_seen: bool = false
var _opp_declare_until_msec: int = 0
const LOW_CLOCK_WARNING_MS := 60_000
var _hand_warning_shown: bool = false
var _clock_warning_shown: bool = false
var _my_declare_until_msec: int = 0
var _pulse_time: float = 0.0
var _clock_update_timer: float = 0.0
var _last_tick_second: int = -1

var input_enabled: bool = true
var my_hand_views: Array[CardView] = []
var draw_pile_view: CardView = null
var staged_chain: Array[Card] = []

var _deck_skin: DeckSkinData = null
var _arena_theme: ArenaThemeData = null

enum Seat { BOTTOM_LEFT, TOP_LEFT, TOP_RIGHT, BOTTOM_RIGHT }
var _seat_of_player: Array[int] = []
var _opp_ui: Array[Dictionary] = []
var _bot_loop_running: bool = false
var _remote_mode: bool = false
var _remote_snapshot_applied: bool = false
var _awaiting_server: bool = false
var _action_feedback_text := ""
var _action_feedback_until_ms := 0
var _lan_match_host: LanMatchHost = null
var _lan_peer_to_player: Dictionary = {}
var _lan_discard_count: int = 0
var _extra_layout_height: float = 0.0

var _bg_fill: ColorRect = null
var _arena_board: Panel = null
var _inner_trim: Panel = null
var _turn_ring: CenterTurnRing = null
var _top_info_label: Label = null
var _dock_draw_btn: Button = null
var _chain_commit_button: Button = null
var _dock_status_label: Label = null
var _hand_pill_label: Label = null

var _end_modal: PanelContainer = null
var _end_home_btn: Button = null
var _end_rematch_btn: Button = null
var _end_coins_label: Label = null
var _end_xp_label: Label = null
var _end_player_won: bool = false
var _ranked_result: Dictionary = {}
var _ranked_result_label: Label = null


func _net() -> Node:
	return get_node_or_null("/root/Net")


func _play_sfx(cue_id: String, pitch_variance: float = 0.04) -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.play_sfx(cue_id, pitch_variance)


var _exit_requested := false

func _request_exit_to_dashboard(keep_connection: bool = false) -> void:
	if _exit_requested:
		return
	_exit_requested = true
	if _remote_mode:
		_detach_remote_signals()
		if not keep_connection:
			_net().disconnect_all()
	exit_to_dashboard_requested.emit()

func _on_rematch_pressed() -> void:
	if _end_rematch_btn != null:
		_end_rematch_btn.disabled = true
		_end_rematch_btn.text = "WAITING FOR OPPONENT" if _remote_mode else "STARTING REMATCH"
	if _remote_mode:
		_net().request_rematch()
	else:
		rematch_requested.emit()

func _on_remote_rematch_waiting(_message: String) -> void:
	if _end_rematch_btn != null:
		_end_rematch_btn.disabled = true
		_end_rematch_btn.text = "WAITING FOR OPPONENT"


func _on_remote_match_result_received(result: Dictionary) -> void:
	_ranked_result = result.duplicate(true)
	var rp_override := int(_ranked_result["new_rp"]) if _ranked_result.has("new_rp") else -1
	_refresh_top_info(rp_override)
	_update_ranked_result_label()
	_refresh_end_reward_labels()


func _refresh_top_info(rp_override: int = -1) -> void:
	if _top_info_label == null:
		return
	var prog := get_node_or_null("/root/Progression")
	var coins := int(prog.coins) if prog != null else 0
	var rp := rp_override if rp_override >= 0 else (int(prog.rank_points) if prog != null else 0)
	_top_info_label.text = "%d COINS · %d RP" % [coins, rp]


func _update_ranked_result_label() -> void:
	if _ranked_result_label == null:
		return
	if _ranked_result.is_empty():
		_ranked_result_label.text = "RANKED  ·  waiting for result..."
		return
	var delta := int(_ranked_result.get("rp_delta", 0))
	var new_rp := int(_ranked_result.get("new_rp", 0))
	var delta_text := ("+%d" % delta) if delta >= 0 else str(delta)
	_ranked_result_label.text = "RANKED  ·  RP %s  ·  NOW %d RP" % [delta_text, new_rp]


func _result_reward_amount(result: Dictionary, keys: Array, fallback: int) -> int:
	for key in keys:
		if result.has(key):
			return int(result[key])
	return fallback


func _format_reward_amount(amount: int) -> String:
	return ("+%d" % amount) if amount >= 0 else str(amount)


func _refresh_end_reward_labels() -> void:
	if _end_coins_label == null or _end_xp_label == null:
		return
	var fallback_coins := 50 if _end_player_won else 15
	var fallback_xp := 45 if _end_player_won else 20
	var coins_amount := _result_reward_amount(_ranked_result, ["coins", "coins_reward", "coin_reward", "coins_earned"], fallback_coins)
	var xp_amount := _result_reward_amount(_ranked_result, ["xp", "xp_reward", "xp_earned"], fallback_xp)
	_end_coins_label.text = _format_reward_amount(coins_amount)
	_end_xp_label.text = _format_reward_amount(xp_amount)


func _ready() -> void:
	setup = RoomSession.setup
	assert(setup != null, "RoomSession.setup must be set before the table opens")
	RoomSession.remember_setup(setup)
	RoomSession.setup = null  # consumed, so a stale setup can never be reused
	_remote_mode = setup.network_mode.begins_with("online") or setup.network_mode == "lan_host" or setup.origin_mode == "server"
	_extra_layout_height = maxf(get_viewport_rect().size.y - SCREEN_SIZE.y, 0.0)
	if not _remote_mode:
		for p in range(1, setup.player_count):
			assert(setup.is_bot[p], "Online players are not supported yet")

	var prog := get_node("/root/Progression")
	_deck_skin = CosmeticsCatalog.get_deck(str(prog.selected_deck_id))
	_arena_theme = CosmeticsCatalog.get_arena(str(prog.selected_arena_id))

	_build_framed_arena()
	_apply_table_palette()
	_apply_cream_layout()
	_build_move_history_strip()
	_build_call_picker()
	_build_direction_label()

	var mode := ModeCatalog.create(setup.mode_id, setup.player_count)
	game = GameState.new(mode, setup.player_count)
	clock = ChessClock.new(setup.player_count, mode.rules.clock_ms)
	_seat_of_player = _seats_for(setup.player_count)
	_build_opponent_ui()

	if _remote_mode:
		var net := _net()
		assert(net != null, "Net autoload must exist for online matches")
		if not net.match_snapshot_received.is_connected(_on_remote_snapshot_received):
			net.match_snapshot_received.connect(_on_remote_snapshot_received)
		if not net.connection_status_changed.is_connected(_on_remote_connection_status_changed):
			net.connection_status_changed.connect(_on_remote_connection_status_changed)
		if not net.opponent_left.is_connected(_on_remote_opponent_left):
			net.opponent_left.connect(_on_remote_opponent_left)
		if not net.player_left.is_connected(_on_remote_player_left):
			net.player_left.connect(_on_remote_player_left)
		if not net.network_error.is_connected(_on_remote_network_error):
			net.network_error.connect(_on_remote_network_error)
		if not net.rematch_waiting.is_connected(_on_remote_rematch_waiting):
			net.rematch_waiting.connect(_on_remote_rematch_waiting)
		if not net.match_result_received.is_connected(_on_remote_match_result_received):
			net.match_result_received.connect(_on_remote_match_result_received)
		if setup.network_mode == "lan_host" and net.is_host():
			if not net.match_action_received.is_connected(_on_lan_match_action_received):
				net.match_action_received.connect(_on_lan_match_action_received)
			_start_lan_host(mode)
			return

		_update_player_names()
		_update_avatars()
		if not net.latest_snapshot.is_empty():
			_apply_remote_snapshot(net.latest_snapshot)
		return

	game.player_eliminated.connect(_on_player_eliminated)
	var starting_player := 0
	for player in range(1, setup.player_count):
		if setup.is_bot[player]:
			starting_player = randi_range(0, setup.player_count - 1)
			break
	game.start_game(starting_player)
	var initial_top: Card = game.top_card()
	if initial_top != null:
		_record_move_card(initial_top)
		_last_recorded_top_card = initial_top

	_update_hand_count_labels()
	_update_niko_kadi_button_style()
	_update_suit_picker_niko_style()
	_update_player_names()
	_update_avatars()
	_update_move_history_ui()

	_show_deal()
	_play_sfx("card_shuffle", 0.02)
	_update_suit_indicator()
	_update_ui_state()
	if game.current_player == 0:
		_start_turn_clock(0)
	_maybe_start_bot()


func _exit_tree() -> void:
	_detach_remote_signals()


func _detach_remote_signals() -> void:
	if not _remote_mode:
		return
	var net := _net()
	if net == null:
		return
	if net.match_snapshot_received.is_connected(_on_remote_snapshot_received):
		net.match_snapshot_received.disconnect(_on_remote_snapshot_received)
	if net.connection_status_changed.is_connected(_on_remote_connection_status_changed):
		net.connection_status_changed.disconnect(_on_remote_connection_status_changed)
	if net.opponent_left.is_connected(_on_remote_opponent_left):
		net.opponent_left.disconnect(_on_remote_opponent_left)
	if net.player_left.is_connected(_on_remote_player_left):
		net.player_left.disconnect(_on_remote_player_left)
	if net.network_error.is_connected(_on_remote_network_error):
		net.network_error.disconnect(_on_remote_network_error)
	if net.rematch_waiting.is_connected(_on_remote_rematch_waiting):
		net.rematch_waiting.disconnect(_on_remote_rematch_waiting)
	if net.match_result_received.is_connected(_on_remote_match_result_received):
		net.match_result_received.disconnect(_on_remote_match_result_received)
	if net.match_action_received.is_connected(_on_lan_match_action_received):
		net.match_action_received.disconnect(_on_lan_match_action_received)


func _start_lan_host(mode: GameMode) -> void:
	var net := _net()
	var local_peer_id := multiplayer.get_unique_id()
	var local_player := setup.user_ids.find(str(net.local_network_user_id))
	assert(local_player == 0, "LAN host must occupy player zero")
	for player in setup.player_count:
		var user_id := setup.user_ids[player]
		if user_id == net.local_network_user_id:
			_lan_peer_to_player[local_peer_id] = player
		else:
			_lan_peer_to_player[net.peer_id_for_user(user_id)] = player
	_lan_match_host = LanMatchHost.new(mode, setup.player_count, _lan_peer_to_player, Time.get_ticks_msec())
	game = _lan_match_host.game
	clock = _lan_match_host.clock
	_remote_snapshot_applied = true
	game.player_eliminated.connect(_on_player_eliminated)
	_update_player_names()
	_update_avatars()
	var initial_top := game.top_card()
	if initial_top != null:
		_record_move_card(initial_top)
		_last_recorded_top_card = initial_top
	_lan_discard_count = game.discard_pile.size()
	_refresh_lan_host_table()
	_broadcast_lan_match_snapshots()


func _on_lan_match_action_received(sender_peer_id: int, action: String, payload: Dictionary) -> void:
	if _lan_match_host == null:
		return
	var validation_error := _lan_match_host.validate_action(sender_peer_id, action, payload)
	if not validation_error.is_empty():
		push_warning("Rejected LAN match action from peer %d: %s" % [sender_peer_id, validation_error])
		if sender_peer_id == multiplayer.get_unique_id():
			_show_action_feedback(validation_error)
		else:
			_net().send_match_action_error(sender_peer_id, validation_error)
		_broadcast_lan_match_snapshots()
		return
	_lan_match_host.handle_action(sender_peer_id, action, payload, Time.get_ticks_msec(), 0)
	_refresh_lan_host_table()
	_broadcast_lan_match_snapshots()


func _refresh_lan_host_table() -> void:
	while _lan_discard_count < game.discard_pile.size():
		_record_move_card(game.discard_pile[_lan_discard_count])
		_lan_discard_count += 1
	if game.discard_pile.size() < _lan_discard_count:
		_lan_discard_count = game.discard_pile.size()
	_update_niko_kadi_button_style()
	_update_hand_count_labels()
	_update_move_history_ui()
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()


func _broadcast_lan_match_snapshots() -> void:
	if _lan_match_host == null:
		return
	var net := _net()
	if not net.is_network_active():
		return
	var now_ms := Time.get_ticks_msec()
	for peer_id in _lan_peer_to_player:
		var id := int(peer_id)
		if id == multiplayer.get_unique_id():
			continue
		net.send_match_snapshot(id, _lan_match_host.build_snapshot_for(int(_lan_peer_to_player[peer_id]), now_ms))


func _on_remote_snapshot_received(snapshot: Dictionary) -> void:
	if _remote_mode:
		_apply_remote_snapshot(snapshot)


func _apply_remote_snapshot(snapshot: Dictionary) -> void:
	var first_snapshot := not _remote_snapshot_applied
	var discards := LanMatchHost.apply_snapshot_to_mirror(game, snapshot)
	var top := game.top_card()
	if first_snapshot:
		for discarded in discards:
			_record_move_card(discarded)
		_remote_snapshot_applied = true
		_play_sfx("card_shuffle", 0.02)
	elif top != null:
		var top_signature := {"rank": top.rank, "suit": top.suit}
		if top_signature != _last_recorded_top_signature:
			_record_move_card(top)
			if not _awaiting_server:
				_play_sfx("card_play", 0.05)

	if top != null:
		_last_recorded_top_signature = {"rank": top.rank, "suit": top.suit}
		_last_recorded_top_card = top

	_awaiting_server = false
	_update_remote_clock(snapshot)
	if game.current_player != 0 or _is_over():
		staged_chain.clear()
		suit_picker_overlay.visible = false
		call_picker_overlay.visible = false
		is_call_picker_niko = false

	_update_niko_kadi_button_style()
	_update_hand_count_labels()
	_update_move_history_ui()
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()

	if game.current_player == 0 and not _is_over():
		if game.awaiting_suit_choice:
			_show_suit_picker()
		elif game.awaiting_call:
			_show_call_picker()


func _update_remote_clock(snapshot: Dictionary) -> void:
	var remaining: Array = snapshot.get("clock_remaining_ms", [])
	assert(remaining.size() == game.player_count, "Snapshot clock_remaining_ms mismatch")
	clock.remaining_ms.clear()
	for value in remaining:
		clock.remaining_ms.append(int(value))
	for p in game.player_count:
		clock.retired[p] = not game.active[p]
	clock.running_player = -1
	var running_player := int(snapshot.get("clock_running_player", -1))
	if running_player != -1:
		clock.start(running_player, Time.get_ticks_msec())
	_update_clock_display()


func _on_remote_connection_status_changed(_status_text: String, is_connected: bool) -> void:
	if _remote_mode and not is_connected:
		_request_exit_to_dashboard()


func _on_remote_opponent_left(_message: String) -> void:
	if not _remote_mode:
		return
	if _net().opponent_left_room_open:
		# Keep the connection so the host returns to the still-open room lobby.
		_request_exit_to_dashboard(true)
		return
	_request_exit_to_dashboard()


func _on_remote_player_left(player_name: String) -> void:
	var popup := Panel.new()
	popup.z_index = 200
	popup.size = Vector2(520.0, 90.0)
	popup.position = Vector2((get_viewport_rect().size.x - popup.size.x) / 2.0, 120.0)
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(popup, UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 2, 18)
	var lbl := Label.new()
	lbl.text = "%s left the game" % player_name
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 26)
	lbl.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.add_child(lbl)
	add_child(popup)
	get_tree().create_timer(3.5).timeout.connect(popup.queue_free)


func _on_remote_network_error(message: String) -> void:
	if not _remote_mode:
		return
	if _awaiting_server:
		_awaiting_server = false
		_update_niko_kadi_button_style()
		_update_ui_state()
	_show_action_feedback(message)
	print("Online match error: %s" % message)


func _show_action_feedback(message: String) -> void:
	_action_feedback_text = message
	_action_feedback_until_ms = Time.get_ticks_msec() + 3000
	if _dock_status_label != null:
		_dock_status_label.text = message


func _send_remote_action(action: String, payload: Dictionary = {}) -> void:
	assert(_remote_mode, "Remote action used outside online mode")
	assert(_remote_snapshot_applied or action == "declare_late", "Cannot send an online action before the first snapshot")
	assert(not _awaiting_server, "Cannot send an online action while waiting for a snapshot")
	if _lan_match_host != null:
		_on_lan_match_action_received(multiplayer.get_unique_id(), action, payload)
		return
	_net().send_match_action(action, payload)
	if action != "declare_late":
		_awaiting_server = true
		_update_niko_kadi_button_style()
		if call_picker_overlay.visible:
			_refresh_call_picker()


func _notification(what: int) -> void:
	match what:
		Node.NOTIFICATION_APPLICATION_PAUSED:
			if clock and clock.running_player != -1:
				clock.pause(Time.get_ticks_msec())
		Node.NOTIFICATION_APPLICATION_RESUMED:
			if clock and clock.running_player != -1:
				clock.resume(Time.get_ticks_msec())

func _apply_cream_layout() -> void:
	for legacy in [
		bot_button,
		log_toggle_button,
		settings_button,
		notice_banner,
		turn_label,
		jump_notice_panel,
		accept_skip_button,
		niko_kadi_hint,
		locked_hint,
		sys_log_panel,
	]:
		if legacy != null:
			legacy.visible = false
			if legacy is Control:
				legacy.mouse_filter = Control.MOUSE_FILTER_IGNORE

	for optional_path in [
		"OpponentArea/OppPanel/OppTurnLabel",
		"MyArea/MyPanel/MyTurnLabel",
		"SuitPicker/Title",
	]:
		var n := get_node_or_null(optional_path)
		if n != null:
			n.visible = false

	top_bar.position = Vector2.ZERO
	top_bar.z_index = 36
	opp_area.position = Vector2.ZERO
	opp_area.z_index = 15
	center_area.position = Vector2.ZERO
	center_area.z_index = 6
	my_area.position = Vector2.ZERO
	my_area.z_index = 15
	bottom_controls.position = Vector2.ZERO
	bottom_controls.z_index = 36

	# Top Bar: Tactile Quit Pill tucked cleanly below front camera / notch
	lobby_button.position = Vector2(36.0, TOP_SAFE_Y)
	lobby_button.size = Vector2(116.0, 52.0)
	lobby_button.text = "Quit"
	lobby_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_button.add_theme_font_override("font", UrbanTheme.font_ui())
	lobby_button.add_theme_font_size_override("font_size", 18)
	UrbanTheme.apply_button_variant(lobby_button, "secondary", 26)

	# Active Suit & Direction Pill tucked neatly below center piles
	suit_indicator_panel.position = Vector2(270.0, 558.0)
	suit_indicator_panel.position.y += _extra_layout_height * EXTRA_BOARD_HEIGHT_RATIO * 0.5
	suit_indicator_panel.size = Vector2(180.0, 42.0)
	suit_indicator_panel.z_index = 5
	_style_panel(suit_indicator_panel, UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 2, 21)
	suit_indicator_label.position = Vector2.ZERO
	suit_indicator_label.size = suit_indicator_panel.size
	suit_indicator_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	suit_indicator_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	suit_indicator_label.add_theme_font_override("font", UrbanTheme.font_ui())
	suit_indicator_label.add_theme_font_size_override("font_size", 18)

	# Bottom-Left Corner Seat (Local Player anchored onto framed board corner, zero avatar/text overlap)
	my_panel.position = Vector2(20.0, 746.0 + _extra_layout_height * EXTRA_BOARD_HEIGHT_RATIO)
	my_panel.size = CORNER_RIBBON_SIZE
	_style_panel(my_panel, Color("#B84C10"), Color("#5C2204"), 2, 12)

	my_avatar.position = Vector2((CORNER_RIBBON_SIZE.x - OPP_PFP_SIZE.x) * 0.5, -54.0)
	my_avatar.size = OPP_PFP_SIZE
	my_avatar.z_index = 2
	_style_panel(my_avatar, Color("#2B2118"), UrbanTheme.SURFACE_IVORY, 3, 30)
	my_avatar_label.position = Vector2.ZERO
	my_avatar_label.size = my_avatar.size
	my_avatar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	my_avatar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_avatar_label.add_theme_font_size_override("font_size", 22)
	my_avatar_label.add_theme_color_override("font_color", Color("#E88542"))

	my_name_label.position = Vector2(8.0, 10.0)
	my_name_label.size = Vector2(154.0, 22.0)
	my_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	my_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_name_label.clip_text = true
	my_name_label.add_theme_font_size_override("font_size", 15)
	my_name_label.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)

	my_count_label.position = Vector2(10.0, 33.0)
	my_count_label.size = Vector2(66.0, 20.0)
	my_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	my_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_count_label.add_theme_font_size_override("font_size", 13)

	my_clock_label.position = Vector2(80.0, 33.0)
	my_clock_label.size = Vector2(80.0, 20.0)
	my_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	my_clock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_clock_label.add_theme_font_size_override("font_size", 13)
	my_clock_label.visible = false

	my_turn_indicator.position = Vector2.ZERO
	my_turn_indicator.size = my_panel.size
	my_turn_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(my_turn_indicator, Color(0, 0, 0, 0), Color("#FFE3A3"), 3, 12)

	my_penalty_badge.position = Vector2(118.0, -48.0)
	my_penalty_badge.size = Vector2(56.0, 24.0)

	# Grounded Bottom Dock CTA (leaves x: 324..462 open for additional button)
	niko_kadi_button.position = Vector2(472.0, 1164.0)
	niko_kadi_button.position.y += _extra_layout_height * EXTRA_DOCK_Y_RATIO
	niko_kadi_button.size = Vector2(204.0, 60.0)
	niko_kadi_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	niko_kadi_button.add_theme_font_override("font", UrbanTheme.font_ui())
	niko_kadi_button.add_theme_font_size_override("font_size", 18)

	for banner in [opponent_banner, player_banner]:
		if banner != null:
			banner.position = Vector2(180.0, TOP_SAFE_Y + 58.0)
			banner.size = Vector2(360.0, 32.0)

	if game_over_label != null:
		game_over_label.visible = false
	suit_picker_overlay.size = get_viewport_rect().size

func _build_framed_arena() -> void:
	if _arena_board != null:
		return

	# Full-viewport solid arena backdrop replacing legacy green felt textures
	_bg_fill = ColorRect.new()
	_bg_fill.name = "ArenaCreamBackdrop"
	_bg_fill.position = Vector2.ZERO
	_bg_fill.size = get_viewport_rect().size
	_bg_fill.z_index = 0
	_bg_fill.color = UrbanTheme.BG_DIRTY_CREAM
	_bg_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_fill)
	move_child(_bg_fill, 0)
	get_viewport().size_changed.connect(_update_arena_backdrop_size)

	# Top-right compact Coins / RP capsule
	var top_info := Panel.new()
	top_info.name = "TopInfoCapsule"
	top_info.position = Vector2(464.0, TOP_SAFE_Y)
	top_info.size = Vector2(220.0, 52.0)
	top_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(top_info, Color("#1A140F"), Color(UrbanTheme.SURFACE_IVORY, 0.25), 2, 26)
	top_bar.add_child(top_info)
	var prog := get_node("/root/Progression")
	_top_info_label = _make_panel_label(top_info, Vector2.ZERO, top_info.size, 14)
	_top_info_label.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)
	_refresh_top_info(int(prog.rank_points))

	# Central Framed Tabletop Board
	_arena_board = Panel.new()
	_arena_board.name = "FramedArenaBoard"
	_arena_board.position = BOARD_RECT.position
	_arena_board.size = Vector2(BOARD_RECT.size.x, BOARD_RECT.size.y + _extra_layout_height * EXTRA_BOARD_HEIGHT_RATIO)
	_arena_board.z_index = 1
	_arena_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(_arena_board, Color("#F3EBDD"), Color("#3B291C"), 8, 28)
	add_child(_arena_board)

	_inner_trim = Panel.new()
	_inner_trim.position = Vector2(12.0, 12.0)
	_inner_trim.size = _arena_board.size - Vector2(24.0, 24.0)
	_inner_trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(_inner_trim, Color(0, 0, 0, 0), Color(Color("#8A5A36"), 0.35), 2, 20)
	_arena_board.add_child(_inner_trim)

	# 4-Segment Glowing Center Turn Circle (quadrants align with 4 table corners)
	_turn_ring = CenterTurnRing.new()
	_turn_ring.name = "CenterTurnRing"
	_turn_ring.position = Vector2(114.0, 64.0 + _extra_layout_height * EXTRA_BOARD_HEIGHT_RATIO * 0.5)
	_turn_ring.size = Vector2(420.0, 420.0)
	_turn_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arena_board.add_child(_turn_ring)

	# Top Scroll Banner overlapping board header
	var scroll := Panel.new()
	scroll.position = Vector2((BOARD_RECT.size.x - 216.0) * 0.5, -17.0)
	scroll.size = Vector2(216.0, 34.0)
	scroll.z_index = 3
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(scroll, Color("#F6EBD4"), Color("#3B291C"), 2, 17)
	_arena_board.add_child(scroll)
	var scroll_lbl := _make_panel_label(scroll, Vector2.ZERO, scroll.size, 13)
	scroll_lbl.text = "LAST 5 PLAYS"
	scroll_lbl.add_theme_color_override("font_color", Color("#3B291C"))

	# Floating Hand Count Pill below player hand fan (effective z_index = 15 + 18 = 33)
	var hand_pill := Panel.new()
	hand_pill.position = Vector2(272.0, 1072.0 + _extra_layout_height * EXTRA_HAND_Y_RATIO)
	hand_pill.size = Vector2(176.0, 36.0)
	hand_pill.z_index = 18
	hand_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(hand_pill, Color("#D98E32"), Color("#3B291C"), 2, 18)
	my_area.add_child(hand_pill)
	_hand_pill_label = _make_panel_label(hand_pill, Vector2.ZERO, hand_pill.size, 14)
	_hand_pill_label.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)

	# Grounded Dark Espresso Bottom Dock Bar
	var dock_bg := Panel.new()
	dock_bg.position = Vector2(24.0, 1144.0 + _extra_layout_height * EXTRA_DOCK_Y_RATIO)
	dock_bg.size = Vector2(672.0, 100.0)
	dock_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(dock_bg, Color("#1A140F"), Color(UrbanTheme.SURFACE_IVORY, 0.16), 2, 26)
	bottom_controls.add_child(dock_bg)
	bottom_controls.move_child(dock_bg, 0)

	_dock_draw_btn = Button.new()
	_dock_draw_btn.position = Vector2(44.0, 1164.0 + _extra_layout_height * EXTRA_DOCK_Y_RATIO)
	_dock_draw_btn.size = Vector2(60.0, 60.0)
	_dock_draw_btn.text = "+1"
	_dock_draw_btn.focus_mode = Control.FOCUS_NONE
	_dock_draw_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock_draw_btn.add_theme_font_override("font", UrbanTheme.font_ui())
	_dock_draw_btn.add_theme_font_size_override("font_size", 20)
	UrbanTheme.apply_button_variant(_dock_draw_btn, "secondary", 30)
	bottom_controls.add_child(_dock_draw_btn)

	var status_pill := Panel.new()
	status_pill.position = Vector2(116.0, 1166.0 + _extra_layout_height * EXTRA_DOCK_Y_RATIO)
	status_pill.size = Vector2(198.0, 56.0)
	status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(status_pill, Color("#2B2118"), Color(UrbanTheme.SURFACE_IVORY, 0.18), 1, 28)
	bottom_controls.add_child(status_pill)
	_dock_status_label = _make_panel_label(status_pill, Vector2(10.0, 0.0), status_pill.size - Vector2(20.0, 0.0), 24)
	_dock_status_label.clip_text = true
	_dock_status_label.add_theme_color_override("font_color", Color("#E8A54B"))

	_chain_commit_button = Button.new()
	_chain_commit_button.name = "ChainCommitButton"
	_chain_commit_button.position = Vector2(320.0, 1164.0 + _extra_layout_height * EXTRA_DOCK_Y_RATIO)
	_chain_commit_button.size = Vector2(148.0, 60.0)
	_chain_commit_button.text = "PLAY CHAIN"
	_chain_commit_button.visible = false
	_chain_commit_button.focus_mode = Control.FOCUS_NONE
	_chain_commit_button.add_theme_font_override("font", UrbanTheme.font_ui())
	_chain_commit_button.add_theme_font_size_override("font_size", 15)
	UrbanTheme.apply_button_variant(_chain_commit_button, "terracotta", 15)
	_chain_commit_button.pressed.connect(_commit_staged_chain)
	bottom_controls.add_child(_chain_commit_button)

func _add_capsule_divider(parent: Control, pos: Vector2, height: float, col: Color) -> void:
	if parent.get_node_or_null("StatsDivider") != null:
		return
	var div := ColorRect.new()
	div.name = "StatsDivider"
	div.position = pos
	div.size = Vector2(2.0, height)
	div.color = col
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(div)

func _build_move_history_strip() -> void:
	if _history_row != null:
		return

	var total_w: float = MAX_RECENT_MOVES * HISTORY_SLOT_SIZE.x + (MAX_RECENT_MOVES - 1) * HISTORY_SLOT_GAP
	_history_row = HBoxContainer.new()
	_history_row.name = "MoveHistoryRow"
	_history_row.position = Vector2((SCREEN_SIZE.x - total_w) * 0.5, HISTORY_CENTER_Y - HISTORY_SLOT_SIZE.y * 0.5)
	_history_row.size = Vector2(total_w, HISTORY_SLOT_SIZE.y)
	_history_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_history_row.add_theme_constant_override("separation", int(HISTORY_SLOT_GAP))
	_history_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_area.add_child(_history_row)

	for i in MAX_RECENT_MOVES:
		var slot := Panel.new()
		slot.name = "HistorySlot_%d" % i
		slot.custom_minimum_size = HISTORY_SLOT_SIZE
		slot.size = HISTORY_SLOT_SIZE
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var vbox := VBoxContainer.new()
		vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 2)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(vbox)

		var rank_lbl := Label.new()
		rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rank_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rank_lbl.add_theme_font_size_override("font_size", 20)
		rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(rank_lbl)

		var suit_lbl := Label.new()
		suit_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		suit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		suit_lbl.add_theme_font_size_override("font_size", 20)
		suit_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(suit_lbl)

		_history_row.add_child(slot)
		_history_slots.append({"panel": slot, "rank": rank_lbl, "suit": suit_lbl})

func _record_move_card(card: Card) -> void:
	if card == null:
		return
	_recent_moves.append({"rank": card.rank, "suit": card.suit})
	while _recent_moves.size() > MAX_RECENT_MOVES:
		_recent_moves.pop_front()

func _rank_to_text(rank_val: int) -> String:
	match rank_val:
		1, 14:
			return "A"
		11:
			return "J"
		12:
			return "Q"
		13:
			return "K"
		_:
			return str(rank_val)

func _update_move_history_ui() -> void:
	if _history_slots.is_empty():
		return
	var count: int = _recent_moves.size()
	for i in MAX_RECENT_MOVES:
		var slot_data := _history_slots[i]
		var panel: Panel = slot_data["panel"]
		var rank_lbl: Label = slot_data["rank"]
		var suit_lbl: Label = slot_data["suit"]

		if i >= count:
			panel.modulate = Color(1, 1, 1, 0.35)
			var empty_bg := UrbanTheme.SURFACE_IVORY if _is_light_arena() else _arena_theme.board_bg_color.darkened(0.38)
			var empty_border := Color(UrbanTheme.INK_ESPRESSO, 0.16) if _is_light_arena() else Color(_arena_theme.frame_border_color, 0.5)
			_style_panel(panel, empty_bg, empty_border, 1, 12)
			rank_lbl.text = ""
			suit_lbl.text = ""
			continue

		var move: Dictionary = _recent_moves[i]
		var is_latest: bool = (i == count - 1)
		panel.modulate = Color(1.0, 1.0, 1.0, 1.0 if is_latest else (0.58 + float(i) * 0.10))
		var light_board := _is_light_arena()
		var chip_bg := UrbanTheme.SURFACE_IVORY if light_board else _arena_theme.board_bg_color.darkened(0.38)
		var chip_border := UrbanTheme.INK_ESPRESSO if light_board else _arena_theme.frame_border_color
		_style_panel(panel, chip_bg, chip_border if is_latest else Color(chip_border, 0.28), 2 if is_latest else 1, 12)

		var suit_idx: int = int(move["suit"])
		var red_suit_color := UrbanTheme.ACCENT_OXBLOOD if light_board else Color("#E47773")
		var dark_suit_color := UrbanTheme.INK_ESPRESSO if light_board else Color("#F3EBDD")
		var text_col := red_suit_color if (suit_idx == 0 or suit_idx == 1) else dark_suit_color
		rank_lbl.text = _rank_to_text(int(move["rank"]))
		rank_lbl.add_theme_color_override("font_color", text_col)
		suit_lbl.text = SUIT_SYMBOLS[clampi(suit_idx, 0, 3)]
		suit_lbl.add_theme_color_override("font_color", text_col)

func _style_panel(ctrl: Control, bg: Color, border: Color, border_w: int, radius: int) -> void:
	var sb := UrbanTheme.make_panel_style(bg, border, radius, border_w, 0.12)
	if ctrl is Button:
		ctrl.add_theme_stylebox_override("normal", sb)
		var hover := sb.duplicate() as StyleBoxFlat
		hover.bg_color = bg.lightened(0.06)
		ctrl.add_theme_stylebox_override("hover", hover)
		ctrl.add_theme_stylebox_override("pressed", sb)
		ctrl.add_theme_stylebox_override("disabled", sb)
	else:
		ctrl.add_theme_stylebox_override("panel", sb)

func _apply_table_palette() -> void:
	for legacy_bg in [background, felt_texture, draw_pile_slot, discard_slot]:
		if legacy_bg != null:
			legacy_bg.visible = false
	if vignette != null:
		vignette.visible = false

	_apply_arena_theme(_arena_theme)

func _update_arena_backdrop_size() -> void:
	if _bg_fill != null:
		_bg_fill.size = get_viewport_rect().size

func _apply_arena_theme(theme: ArenaThemeData) -> void:
	_arena_theme = theme
	if theme == null:
		return
	if _bg_fill != null:
		_bg_fill.color = theme.outer_bg_color
	if _arena_board != null:
		_style_panel(_arena_board, theme.board_bg_color, theme.frame_border_color, 8, 28)
	if _inner_trim != null:
		_style_panel(_inner_trim, Color(0, 0, 0, 0), theme.inner_trim_color, 2, 20)

func _is_light_arena() -> bool:
	return _arena_theme == null or _arena_theme.is_light_board

func _update_player_names() -> void:
	my_name_label.text = setup.display_names[0]
	for p in range(1, setup.player_count):
		_opp_ui[p]["name"].text = setup.display_names[p]

func _update_avatars() -> void:
	var prog := get_node("/root/Progression")
	var avatar_id := str(prog.avatar_id)
	var frame := CosmeticsCatalog.get_frame(str(prog.selected_frame_id))
	my_avatar_label.text = UrbanTheme.get_avatar_glyph(avatar_id)
	my_avatar.add_theme_stylebox_override(
		"panel",
		UrbanTheme.make_panel_style(frame["bg_color"], frame["border_color"], 30, 3, 0.0)
	)
	my_avatar_label.add_theme_color_override("font_color", frame["border_color"])

func _update_hand_count_labels() -> void:
	var limit: int = game.mode.rules.max_hand
	var warning := Color("#FFD79A")
	var normal := UrbanTheme.SURFACE_IVORY
	for p in game.player_count:
		var label: Label = my_count_label if p == 0 else _opp_ui[p]["count"]
		if not game.active[p]:
			label.text = "OUT"
			continue
		var n: int = game.hands[p].size()
		label.text = "%d/%d" % [n, limit]
		label.add_theme_color_override("font_color", warning if n >= limit - 1 else normal)
	if _hand_pill_label != null:
		_hand_pill_label.text = "HAND · %d/%d" % [game.hands[0].size(), limit]

func _update_niko_kadi_button_style() -> void:
	# Online and LAN: the window stays open until the snapshot shows the next player acted
	if _remote_mode:
		_late_declare_open = _remote_snapshot_applied and game.can_declare_late(0)
	var standby := not _can_show_niko_kadi() and not _late_declare_open
	niko_kadi_button.visible = not _is_over()
	niko_kadi_button.disabled = standby or (_remote_mode and _awaiting_server)

	if is_niko_kadi_declared or _late_declare_open:
		niko_kadi_button.text = "NIKO KADI!"
		UrbanTheme.apply_button_variant(niko_kadi_button, "oxblood", 24)
	elif not standby:
		niko_kadi_button.text = "NIKO KADI"
		UrbanTheme.apply_button_variant(niko_kadi_button, "terracotta", 24)
	else:
		niko_kadi_button.text = "NIKO KADI"
		UrbanTheme.apply_button_variant(niko_kadi_button, "ghost", 24)
		_style_panel(niko_kadi_button, Color("#3A2E24"), Color("#5B4A3C"), 2, 24)
		niko_kadi_button.add_theme_color_override("font_disabled_color", Color("#9C8F80"))

func _update_suit_picker_niko_style() -> void:
	if suit_picker_niko_button == null:
		return
	suit_picker_niko_button.text = "Niko Kadi: ON" if is_suit_picker_niko else "Niko Kadi: OFF"
	UrbanTheme.apply_button_variant(suit_picker_niko_button, "oxblood" if is_suit_picker_niko else "secondary", 16)

func _process(delta: float) -> void:
	var opp_declared := _any_opponent_declared()
	if opp_declared and not _opp_declare_seen:
		_opp_declare_seen = true
		_opp_declare_until_msec = Time.get_ticks_msec() + 2500
		_play_sfx("niko_kadi", 0.02)
		_show_action_feedback("Opponent declared NIKO KADI!")
	elif not opp_declared:
		_opp_declare_seen = false

	_update_limit_warnings()

	var my_declared := game.has_declared(0)
	if my_declared and not _my_declare_seen:
		_my_declare_seen = true
		_my_declare_until_msec = Time.get_ticks_msec() + 2500
	elif not my_declared:
		_my_declare_seen = false

	_update_declaration_banner()
	_check_jump_state()
	_update_clock_display()
	_check_clock_flag()
	_update_turn_indicators()
	_update_penalty_badges()
	if _lan_match_host != null and _lan_match_host.tick(Time.get_ticks_msec()):
		_refresh_lan_host_table()
		_broadcast_lan_match_snapshots()

	_pulse_time += delta
	if _turn_ring != null:
		var active_seat: int = _seat_of_player[game.current_player] if (not _is_over() and game.current_player < _seat_of_player.size()) else -1
		_turn_ring.set_turn_state(active_seat, _pulse_time, _is_light_arena())

	var wave := 0.5 + 0.5 * sin(_pulse_time * 8.0)
	for banner in [opponent_banner, player_banner]:
		if banner != null and banner.visible:
			banner.modulate = Color(1, 1, 1, 0.78 + 0.22 * wave)

	_clock_update_timer += delta
	if _clock_update_timer >= 2.0:
		_clock_update_timer = 0.0
		_send_ping()

func _update_limit_warnings() -> void:
	if _is_over() or not game.active[0]:
		return
	var limit: int = game.mode.rules.max_hand
	var hand_size: int = game.hands[0].size()
	var near_limit := hand_size >= limit - 1
	if near_limit and not _hand_warning_shown:
		_hand_warning_shown = true
		_show_action_feedback("Careful: %d/%d cards. Over %d and you lose!" % [hand_size, limit, limit])
	elif not near_limit:
		_hand_warning_shown = false
	if clock and not _remote_mode:
		var low := clock.time_left(0, Time.get_ticks_msec()) <= LOW_CLOCK_WARNING_MS
		if low and not _clock_warning_shown:
			_clock_warning_shown = true
			_show_action_feedback("Your clock is running low!")
		elif not low:
			_clock_warning_shown = false

func _update_declaration_banner() -> void:
	if opponent_banner == null or player_banner == null:
		return
	if _end_modal != null and _end_modal.visible:
		opponent_banner.visible = false
		player_banner.visible = false
		return

	var in_final_reveal := _game_over_shown and (_end_modal == null or not _end_modal.visible)
	var now := Time.get_ticks_msec()
	opponent_banner.visible = _any_opponent_declared() or (in_final_reveal and now < _opp_declare_until_msec)
	player_banner.visible = game.has_declared(0) or (in_final_reveal and now < _my_declare_until_msec)

func _update_ui_state() -> void:
	if _is_over():
		niko_kadi_button.visible = false
		_update_declaration_banner()
		return

	if _late_declare_open and not _remote_mode:
		_update_niko_kadi_button_style()
		_update_declaration_banner()
		_check_jump_state()
		return

	if not _can_show_niko_kadi() and is_niko_kadi_declared:
		is_niko_kadi_declared = false

	_update_niko_kadi_button_style()
	_update_declaration_banner()
	_check_jump_state()
	_check_forced_pickup()

func _format_ms(ms: int) -> String:
	if ms < 0:
		ms = 0
	var total_seconds: int = floori(float(ms) / 1000.0)
	var minutes: int = floori(float(total_seconds) / 60.0)
	var seconds: int = total_seconds % 60
	return "%02d:%02d" % [minutes, seconds]

func _update_clock_display() -> void:
	if not clock:
		_last_tick_second = -1
		return
	var now: int = Time.get_ticks_msec()
	var running: int = clock.running_player
	for p in range(1, game.player_count):
		var label: Label = _opp_ui[p]["clock"]
		label.text = _format_ms(clock.time_left(p, now))
		label.add_theme_color_override("font_color", Color("#FFE3A3") if p == running else UrbanTheme.SURFACE_IVORY)
	if _dock_status_label != null:
		if now < _action_feedback_until_ms:
			_dock_status_label.text = _action_feedback_text
		else:
			_action_feedback_text = ""
			_action_feedback_until_ms = 0
			_dock_status_label.text = _format_ms(clock.time_left(0, now))
	if not _is_over() and game.current_player == 0:
		var ms_left := clock.time_left(0, now)
		var sec_left := ceili(float(ms_left) / 1000.0)
		if sec_left > 0 and sec_left <= 10 and sec_left != _last_tick_second:
			_last_tick_second = sec_left
			_play_sfx("clock_tick", 0.0)
		elif sec_left > 10:
			_last_tick_second = -1
	else:
		_last_tick_second = -1

func _update_turn_indicators() -> void:
	var active := not _is_over()
	my_turn_indicator.visible = game.current_player == 0 and active

	var wave := 0.5 + 0.5 * sin(_pulse_time * 5.5)
	for p in game.player_count:
		var panel: Control = my_panel if p == 0 else _opp_ui[p]["panel"]
		var turn: Control = my_turn_indicator if p == 0 else _opp_ui[p]["turn"]
		var is_turn: bool = active and game.active[p] and game.current_player == p
		turn.visible = is_turn
		if not game.active[p]:
			panel.modulate = Color(0.65, 0.62, 0.58, 0.6)
		elif is_turn:
			panel.modulate = Color.WHITE
			turn.modulate = Color(1, 1, 1, 0.82 + 0.18 * wave)
		else:
			panel.modulate = Color(0.95, 0.94, 0.92, 0.92)

func _update_penalty_badges() -> void:
	var has_penalty := game.pending_penalty > 0
	var wave := 0.5 + 0.5 * sin(_pulse_time * 10.0)
	var badge_mod := Color(1.0, 0.95, 0.90, 0.85 + 0.15 * wave)

	for p in game.player_count:
		var badge: Label = my_penalty_badge if p == 0 else _opp_ui[p]["badge"]
		var badge_on: bool = has_penalty and game.current_player == p
		badge.visible = badge_on
		if badge_on:
			badge.text = "+%d" % game.pending_penalty
			badge.modulate = badge_mod

func _check_clock_flag() -> void:
	if _remote_mode or not clock or _is_over():
		return
	var flagged: int = clock.flagged_player(Time.get_ticks_msec())
	if flagged == -1:
		return
	_stop_turn_clock(flagged)
	staged_chain.clear()
	_refresh_staged_visuals()
	_answer_timer_token += 1
	_cancel_jump_flow()
	game.resolve_timeout(flagged)
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()
	if not _is_over():
		if game.current_player == 0:
			_start_turn_clock(0)
		else:
			_maybe_start_bot()

func _send_ping() -> void:
	if _remote_mode:
		var net := _net()
		if net != null and net.is_network_active():
			if net.transport == Net.Transport.ONLINE:
				net.send_online_ping()
			elif net.is_host():
				net.ping_peers()

func _start_turn_clock(player: int) -> void:
	if clock and clock.running_player == -1:
		clock.start(player, Time.get_ticks_msec())

func _stop_turn_clock(_player: int) -> void:
	if clock and clock.running_player != -1:
		clock.stop(Time.get_ticks_msec(), 0)

func _check_jump_state() -> void:
	if _remote_mode:
		_jump_state_active = false
		_jump_waiting_for_input = false
		return
	var active := game.current_player == 0 and game.pending_jump_rank != 0 and not _is_over()
	if not active:
		_jump_state_active = false
		_jump_flow_token += 1
		_jump_waiting_for_input = false
		return
	if _jump_state_active:
		return
	_jump_state_active = true
	_start_jump_flow()

func _start_jump_flow() -> void:
	_jump_flow_token += 1
	var token := _jump_flow_token

	if _any_opponent_declared():
		await get_tree().create_timer(1.4).timeout
		if token != _jump_flow_token:
			return

	if game.current_player != 0 or game.pending_jump_rank == 0 or _is_over():
		_cancel_jump_flow()
		return

	if game.has_legal_move(0):
		_jump_waiting_for_input = true
		await get_tree().create_timer(3.0).timeout
		if token != _jump_flow_token:
			return
		if _jump_waiting_for_input and game.current_player == 0 and game.pending_jump_rank != 0 and not _is_over():
			_do_accept_skip()
	else:
		_do_accept_skip()

func _cancel_jump_flow() -> void:
	_jump_flow_token += 1
	_jump_waiting_for_input = false

func _do_accept_skip() -> void:
	_cancel_jump_flow()
	if game.current_player != 0 or game.pending_jump_rank == 0 or _is_over():
		return
	if _remote_mode:
		if not _awaiting_server:
			_send_remote_action("accept_jump")
		return
	_stop_turn_clock(0)
	if not game.accept_jump(0):
		return
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()
	_maybe_start_bot()

func _on_niko_kadi_toggled() -> void:
	if not input_enabled or _awaiting_server or (_remote_mode and not _remote_snapshot_applied) or not _can_show_niko_kadi():
		return
	if game.hands[0].size() == 1:
		if _remote_mode:
			_play_sfx("niko_kadi", 0.02)
			_send_remote_action("declare_now")
			return
		game.declare_now(0)
		_play_sfx("niko_kadi", 0.02)
		_update_ui_state()
		return
	if is_niko_kadi_declared:
		return  # one-way: a declaration can't be undone by extra presses
	is_niko_kadi_declared = true
	_play_sfx("niko_kadi", 0.02)
	_update_niko_kadi_button_style()

func _on_suit_picker_niko_toggled() -> void:
	if not input_enabled or _awaiting_server or (_remote_mode and not _remote_snapshot_applied) or game.current_player != 0 or game.hands[0].size() != 1:
		return
	if is_suit_picker_niko:
		return
	is_suit_picker_niko = true
	_update_suit_picker_niko_style()

func _update_suit_indicator() -> void:
	var s: int = clampi(game.current_suit, 0, 3)
	if game.call_rank != 0:
		assert(game.call_suit == game.current_suit, "Active call suit must match the suit in play")
		suit_indicator_label.text = game.rank_str(game.call_rank) + SUIT_SYMBOLS[s]
		suit_indicator_label.add_theme_font_size_override("font_size", 18)
	else:
		suit_indicator_label.text = SUIT_SYMBOLS[s]
		suit_indicator_label.add_theme_font_size_override("font_size", 20)
	suit_indicator_label.add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD if (s == 0 or s == 1) else UrbanTheme.INK_ESPRESSO)
	if _direction_label != null:
		_direction_label.visible = false

func _show_suit_picker() -> void:
	is_suit_picker_niko = false
	_update_suit_picker_niko_style()
	suit_picker_niko_button.visible = (
		game.hands[0].size() == 1
		and game.hands[0][0].is_plain()
		and not game.declared[0]
	)
	suit_picker_overlay.visible = true

	var tween := create_tween()
	suit_picker_bg.scale = Vector2(0.85, 0.85)
	suit_picker_bg.modulate = Color(1, 1, 1, 0)
	tween.tween_property(suit_picker_bg, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(suit_picker_bg, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_suit_chosen(suit: int) -> void:
	if not input_enabled or _awaiting_server or (_remote_mode and not _remote_snapshot_applied):
		return
	var declare: bool = is_suit_picker_niko
	if declare:
		assert(game.hands[0].size() == 1, "Suit-picker declaration requires exactly one card")
	if _remote_mode:
		_play_sfx("suit_pick", 0.03)
		_send_remote_action("choose_suit", {"suit": suit, "declare": declare})
		is_suit_picker_niko = false
		suit_picker_overlay.visible = false
		return
	_stop_turn_clock(0)
	if not game.choose_suit(0, suit, declare):
		return
	_play_sfx("suit_pick", 0.03)
	is_suit_picker_niko = false
	_update_suit_picker_niko_style()

	var tween := create_tween()
	tween.tween_property(suit_picker_bg, "scale", Vector2(0.85, 0.85), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(suit_picker_bg, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_hide_suit_picker)

func _hide_suit_picker() -> void:
	suit_picker_overlay.visible = false
	suit_picker_bg.scale = Vector2.ONE
	suit_picker_bg.modulate = Color.WHITE

	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()
	_maybe_start_bot()

func _build_call_picker() -> void:
	assert(call_picker_overlay == null, "Call picker already built")
	call_picker_overlay = ColorRect.new()
	call_picker_overlay.name = "CallPicker"
	call_picker_overlay.position = Vector2.ZERO
	call_picker_overlay.size = get_viewport_rect().size
	call_picker_overlay.color = Color(0.102, 0.086, 0.071, 0.62)
	call_picker_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	call_picker_overlay.z_index = 100
	call_picker_overlay.visible = false
	add_child(call_picker_overlay)

	var panel := Panel.new()
	panel.name = "CallPickerBG"
	panel.position = Vector2(60.0, 350.0)
	panel.size = Vector2(600.0, 580.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(panel, UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 2, 22)
	call_picker_overlay.add_child(panel)

	var title := Label.new()
	title.text = "Call an exact card"
	title.position = Vector2(0.0, 20.0)
	title.size = Vector2(600.0, 48.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UrbanTheme.font_display())
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(title)

	for rank in range(2, 14):
		var idx := rank - 2
		var col := idx % 4
		var row := floori(idx / 4.0)
		var btn := _make_call_button(_rank_to_text(rank), Vector2(120.0, 64.0))
		btn.position = Vector2(36.0 + col * 136.0, 84.0 + row * 80.0)
		panel.add_child(btn)
		_call_rank_buttons.append(btn)

	for s in 4:
		var btn := _make_call_button(SUIT_SYMBOLS[s], Vector2(120.0, 72.0))
		btn.position = Vector2(36.0 + s * 136.0, 332.0)
		btn.add_theme_font_size_override("font_size", 34)
		panel.add_child(btn)
		_call_suit_buttons.append(btn)

	_call_niko_button = _make_call_button("Niko Kadi: OFF", Vector2(528.0, 56.0))
	_call_niko_button.position = Vector2(36.0, 428.0)
	panel.add_child(_call_niko_button)

	_call_confirm_button = _make_call_button("Call it", Vector2(528.0, 60.0))
	_call_confirm_button.position = Vector2(36.0, 500.0)
	panel.add_child(_call_confirm_button)

func _make_call_button(text: String, btn_size: Vector2) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size = btn_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_theme_font_override("font", UrbanTheme.font_ui())
	btn.add_theme_font_size_override("font_size", 24)
	return btn

func _build_direction_label() -> void:
	assert(_direction_label == null, "Direction label already built")
	_direction_label = Label.new()
	_direction_label.visible = false
	_direction_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_area.add_child(_direction_label)

func _seats_for(count: int) -> Array[int]:
	var seats: Array[int] = []
	match count:
		2:
			seats.assign([Seat.BOTTOM_LEFT, Seat.TOP_RIGHT])
		3:
			seats.assign([Seat.BOTTOM_LEFT, Seat.TOP_LEFT, Seat.TOP_RIGHT])
		4:
			seats.assign([Seat.BOTTOM_LEFT, Seat.TOP_LEFT, Seat.TOP_RIGHT, Seat.BOTTOM_RIGHT])
		_:
			assert(false, "unsupported player count")
	return seats

func _build_opponent_ui() -> void:
	_opp_ui.clear()
	_opp_ui.append({})
	opp_panel.visible = false
	for p in range(1, game.player_count):
		match _seat_of_player[p]:
			Seat.TOP_LEFT:
				_opp_ui.append(_make_seat_tile(Vector2(20.0, 150.0), Color("#263B52"), Color("#101C29")))
			Seat.TOP_RIGHT:
				_opp_ui.append(_make_seat_tile(Vector2(530.0, 150.0), Color("#8E1F27"), Color("#470B10")))
			Seat.BOTTOM_RIGHT:
				_opp_ui.append(_make_seat_tile(Vector2(530.0, 692.0 + _extra_layout_height * EXTRA_BOARD_HEIGHT_RATIO), Color("#6D4931"), Color("#362112")))
			_:
				assert(false, "bad seat")

func _make_panel_label(parent: Control, pos: Vector2, label_size: Vector2, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.position = pos
	lbl.size = label_size
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UrbanTheme.font_ui())
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl

func _make_seat_tile(pos: Vector2, ribbon_bg: Color, ribbon_border: Color) -> Dictionary:
	var holder := Control.new()
	holder.position = pos
	holder.size = Vector2(CORNER_RIBBON_SIZE.x, OPP_PFP_SIZE.y + CORNER_RIBBON_SIZE.y)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	opp_area.add_child(holder)

	var pfp := Panel.new()
	pfp.position = Vector2((CORNER_RIBBON_SIZE.x - OPP_PFP_SIZE.x) * 0.5, 0.0)
	pfp.size = OPP_PFP_SIZE
	pfp.z_index = 2
	pfp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(pfp, Color("#2B2118"), UrbanTheme.SURFACE_IVORY, 3, 30)
	holder.add_child(pfp)

	var pfp_glyph := _make_panel_label(pfp, Vector2.ZERO, OPP_PFP_SIZE, 22)
	pfp_glyph.text = "♠"
	pfp_glyph.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)

	var panel := Panel.new()
	panel.position = Vector2(0.0, OPP_PFP_SIZE.y - 6.0)
	panel.size = CORNER_RIBBON_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(panel, ribbon_bg, ribbon_border, 2, 12)
	holder.add_child(panel)

	var name_lbl := _make_panel_label(panel, Vector2(8.0, 10.0), Vector2(154.0, 22.0), 15)
	name_lbl.clip_text = true
	name_lbl.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)

	var count_lbl := _make_panel_label(panel, Vector2(10.0, 33.0), Vector2(66.0, 20.0), 13)
	count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	count_lbl.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)

	var clock_lbl := _make_panel_label(panel, Vector2(80.0, 30.0), Vector2(80.0, 26.0), 18)
	clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_lbl.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)

	var turn := Panel.new()
	turn.size = CORNER_RIBBON_SIZE
	turn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(turn, Color(0, 0, 0, 0), Color("#FFE3A3"), 3, 12)
	panel.add_child(turn)

	var badge := _make_panel_label(panel, Vector2(108.0, -48.0), Vector2(56.0, 24.0), 15)
	badge.add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD)
	return {"panel": panel, "name": name_lbl, "count": count_lbl, "clock": clock_lbl, "turn": turn, "badge": badge}

func _on_player_eliminated(player: int, _reason: int) -> void:
	clock.retire(player)

func _show_call_picker() -> void:
	_call_selected_rank = 0
	_call_selected_suit = -1
	is_call_picker_niko = false
	call_picker_overlay.visible = true
	_refresh_call_picker()

func _refresh_call_picker() -> void:
	for i in _call_rank_buttons.size():
		var selected := _call_selected_rank == i + 2
		UrbanTheme.apply_button_variant(_call_rank_buttons[i], "terracotta" if selected else "secondary", 16)

	for s in 4:
		var selected := _call_selected_suit == s
		UrbanTheme.apply_button_variant(_call_suit_buttons[s], "primary" if selected else "secondary", 16)
		var red := s == 0 or s == 1
		_call_suit_buttons[s].add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD if (red and not selected) else (UrbanTheme.SURFACE_IVORY if selected else UrbanTheme.INK_ESPRESSO))

	_call_niko_button.visible = (
		game.hands[0].size() == 1
		and game.hands[0][0].is_plain()
		and not game.declared[0]
	)
	_call_niko_button.text = "Niko Kadi: ON" if is_call_picker_niko else "Niko Kadi: OFF"
	UrbanTheme.apply_button_variant(_call_niko_button, "oxblood" if is_call_picker_niko else "secondary", 18)

	var call_selection_ready := _call_selected_rank != 0 and _call_selected_suit != -1
	_call_confirm_button.disabled = not call_selection_ready or _awaiting_server
	UrbanTheme.apply_button_variant(_call_confirm_button, "terracotta" if call_selection_ready else "ghost", 22)

func _handle_call_picker_click(click_pos: Vector2) -> void:
	if _awaiting_server:
		return
	for i in _call_rank_buttons.size():
		if _call_rank_buttons[i].get_global_rect().has_point(click_pos):
			_play_sfx("ui_click", 0.05)
			_call_selected_rank = i + 2
			_refresh_call_picker()
			return
	for s in 4:
		if _call_suit_buttons[s].get_global_rect().has_point(click_pos):
			_play_sfx("ui_click", 0.05)
			_call_selected_suit = s
			_refresh_call_picker()
			return
	if _call_niko_button.visible and _call_niko_button.get_global_rect().has_point(click_pos):
		_play_sfx("ui_click", 0.05)
		is_call_picker_niko = not is_call_picker_niko
		_refresh_call_picker()
		return
	if not _call_confirm_button.disabled and _call_confirm_button.get_global_rect().has_point(click_pos):
		_on_call_confirmed()

func _on_call_confirmed() -> void:
	if not input_enabled or _awaiting_server or (_remote_mode and not _remote_snapshot_applied):
		return
	assert(_call_selected_rank >= 2 and _call_selected_rank <= 13, "No rank selected")
	assert(_call_selected_suit >= 0 and _call_selected_suit <= 3, "No suit selected")
	if _remote_mode:
		_play_sfx("suit_pick", 0.03)
		_send_remote_action("choose_call", {
			"rank": _call_selected_rank,
			"suit": _call_selected_suit,
			"declare": is_call_picker_niko,
		})
		call_picker_overlay.visible = false
		is_call_picker_niko = false
		return
	var ok := game.choose_call(0, _call_selected_rank, _call_selected_suit, is_call_picker_niko)
	assert(ok, "choose_call was rejected")
	_play_sfx("suit_pick", 0.03)
	_stop_turn_clock(0)
	call_picker_overlay.visible = false
	is_call_picker_niko = false
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()
	_maybe_start_bot()

func _check_forced_pickup() -> void:
	if _remote_mode:
		return
	var needed: bool = (
		not _is_over()
		and game.current_player == 0
		and game.call_rank != 0
		and game.call_by == 0
		and game.can_pick_up(0)
		and not game.has_legal_move(0)
	)
	if not needed:
		_forced_pickup_active = false
		_forced_pickup_token += 1
		return
	if _forced_pickup_active:
		return
	_forced_pickup_active = true
	_forced_pickup_token += 1
	var token := _forced_pickup_token
	await get_tree().create_timer(1.0).timeout
	if token != _forced_pickup_token:
		return
	_forced_pickup_active = false
	_on_draw_pile_clicked()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion_pos: Vector2 = get_canvas_transform().affine_inverse() * event.position
		if input_enabled and not _awaiting_server and game != null and game.current_player == 0 and not my_hand_views.is_empty():
			var hit_found := false
			for i in range(my_hand_views.size() - 1, -1, -1):
				var cv := my_hand_views[i]
				var hovered := (not hit_found) and cv.contains_global_point(motion_pos)
				if hovered:
					hit_found = true
				if hovered != cv.is_hovered:
					cv.set_hovered(hovered)
		return

	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return

	var click_pos: Vector2 = get_canvas_transform().affine_inverse() * event.position

	if _end_modal != null and _end_modal.visible:
		if _end_home_btn != null and _end_home_btn.get_global_rect().has_point(click_pos):
			_request_exit_to_dashboard()
		return

	if lobby_button != null and lobby_button.get_global_rect().has_point(click_pos):
		_play_sfx("ui_back", 0.02)
		_request_exit_to_dashboard()
		return

	if _late_declare_open and niko_kadi_button.get_global_rect().has_point(click_pos):
		_take_late_declaration()
		return

	if not input_enabled or _awaiting_server or (_remote_mode and not _remote_snapshot_applied) or game.current_player != 0 or _is_over():
		return

	if suit_picker_overlay.visible:
		if suit_picker_niko_button.visible and suit_picker_niko_button.get_global_rect().has_point(click_pos):
			_on_suit_picker_niko_toggled()
			return
		for s in 4:
			if suit_buttons[s].get_global_rect().has_point(click_pos):
				_on_suit_chosen(s)
				return
		return

	if call_picker_overlay.visible:
		_handle_call_picker_click(click_pos)
		return

	if niko_kadi_button.visible and not niko_kadi_button.disabled and niko_kadi_button.get_global_rect().has_point(click_pos):
		_on_niko_kadi_toggled()
		return

	for i in range(my_hand_views.size() - 1, -1, -1):
		var cv := my_hand_views[i]
		if cv.contains_global_point(click_pos):
			_on_card_clicked(cv.card)
			return

	if (_dock_draw_btn != null and _dock_draw_btn.get_global_rect().has_point(click_pos)) or (draw_pile_view != null and draw_pile_view.contains_global_point(click_pos)):
		if game.pending_jump_rank != 0:
			_do_accept_skip()
		else:
			_on_draw_pile_clicked()
		return

func _show_deal() -> void:
	_clear_table()
	_update_hand_count_labels()
	_update_move_history_ui()

	if draw_pile_slot != null:
		draw_pile_slot.visible = false
	if discard_slot != null:
		discard_slot.visible = false

	var deck_size: int = game.draw_pile.cards.size()
	var stack_depth: int = mini(deck_size, 3)
	var center_offset := Vector2(0.0, _extra_layout_height * EXTRA_BOARD_HEIGHT_RATIO * 0.5)
	for s in range(stack_depth - 1, 0, -1):
		var offset := Vector2(-s * 2.5, -s * 2.5)
		var stack_cv := _add_card_view(null, false, DRAW_POS + center_offset + offset, PILE_CARD_SIZE)
		stack_cv.rotation_degrees = -4.0
		stack_cv.z_index = 7
		stack_cv.modulate = Color(0.84, 0.84, 0.84, 0.95)

	draw_pile_view = _add_card_view(null, false, DRAW_POS + center_offset, PILE_CARD_SIZE)
	draw_pile_view.rotation_degrees = -4.0
	draw_pile_view.z_index = 8

	if game.top_card() != null:
		var top_cv := _add_card_view(game.top_card(), true, DISCARD_POS + center_offset, PILE_CARD_SIZE)
		top_cv.rotation_degrees = 5.0
		top_cv.z_index = 9

	_place_my_hand(game.hands[0], MY_HAND_POS.y + _extra_layout_height * EXTRA_HAND_Y_RATIO)

func _clear_table() -> void:
	for child in get_children():
		if child is CardView:
			child.queue_free()
	my_hand_views.clear()
	draw_pile_view = null

func _place_my_hand(hand: Array, y_center: float) -> void:
	var count: int = hand.size()
	if count == 0:
		return

	var half_count: float = float(count - 1) * 0.5
	var max_deg: float = minf(half_count * 6.0, MAX_FAN_HALF_ANGLE) if count > 1 else 0.0
	var deg_per_card: float = (max_deg / half_count) if half_count > 0.0 else 0.0
	var max_rad: float = deg_to_rad(max_deg)

	var base_step := 60.0
	var step := base_step
	if count > 1:
		var half_usable: float = (SCREEN_SIZE.x * 0.5) - MARGIN
		var rotated_corner_reach: float = (PLAYER_CARD_SIZE.x * 0.5) * cos(max_rad) + PLAYER_CARD_SIZE.y * sin(max_rad)
		var max_center_offset: float = maxf(half_usable - rotated_corner_reach, 0.0)
		step = clampf(minf(max_center_offset / half_count, base_step), 18.0, base_step)

	var arch_step: float = minf(8.0, 24.0 / maxf(half_count, 1.0))

	for i in count:
		var card: Card = hand[i]
		var offset := float(i) - half_count
		var rot := offset * deg_per_card
		var rad := deg_to_rad(rot)

		var pivot_shift := Vector2(sin(rad), 1.0 - cos(rad)) * (PLAYER_CARD_SIZE.y * 0.5)
		var pos := Vector2(MY_HAND_POS.x + offset * step, y_center + absf(offset) * arch_step) + pivot_shift

		var cv := _add_card_view(card, true, pos, PLAYER_CARD_SIZE)
		cv.fan_angle = rot
		cv.base_pos = pos
		cv.rotation_degrees = rot
		cv.z_index = 20 + i
		if card in staged_chain:
			cv.set_staged(true)
		my_hand_views.append(cv)

func _offer_late_declaration() -> void:
	if not game.can_declare_late(0):
		return
	_late_declare_open = true
	is_niko_kadi_declared = false
	_update_niko_kadi_button_style()
	var deadline := Time.get_ticks_msec() + 2500
	while _late_declare_open and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_late_declare_open = false
	_update_niko_kadi_button_style()

func _take_late_declaration() -> void:
	if _remote_mode:
		_play_sfx("niko_kadi", 0.02)
		game.late_declare_player = -1  # no double send; the next snapshot is authoritative
		_send_remote_action("declare_late")
		_late_declare_open = false
		return
	game.declare_late(0)
	_play_sfx("niko_kadi", 0.02)
	_late_declare_open = false

func _maybe_start_bot() -> void:
	if _remote_mode or _bot_loop_running:
		return
	if game.current_player == 0 or not input_enabled or _is_over():
		return
	_bot_loop_running = true
	while game.current_player != 0 and input_enabled and not _is_over():
		_start_turn_clock(game.current_player)
		await _offer_late_declaration()
		var bot := _create_bot()
		await bot.take_turn(game, get_tree(), _on_bot_step)
		_stop_turn_clock(0)
		_on_bot_step()
	_bot_loop_running = false
	if input_enabled and not _is_over() and game.current_player == 0:
		_start_turn_clock(0)
		_check_jump_state()
		_check_forced_pickup()

func _create_bot() -> SimpleBot:
	if setup.bot_difficulty == "easy":
		var easy_bot: SimpleBot = SIMPLE_BOT.new()
		easy_bot.mistake_rate = 0.25
		return easy_bot
	return SMART_BOT.new()

func _on_bot_step() -> void:
	var current_top: Card = game.top_card()
	if current_top != null and current_top != _last_recorded_top_card:
		_play_sfx("card_play", 0.05)
		var dp: Array = game.discard_pile
		if dp.size() > 1:
			var start_idx := 0
			for idx in range(dp.size() - 1, -1, -1):
				if dp[idx] == _last_recorded_top_card:
					start_idx = idx + 1
					break
			if start_idx == 0 and dp.size() > MAX_RECENT_MOVES:
				start_idx = dp.size() - 1
			for idx in range(start_idx, dp.size()):
				_record_move_card(dp[idx])
		else:
			_record_move_card(current_top)
		_last_recorded_top_card = current_top
	else:
		_play_sfx("card_draw", 0.05)

	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()

func _start_answer_countdown() -> void:
	_answer_timer_token += 1
	var token := _answer_timer_token

	if not game.has_legal_move(0):
		await get_tree().create_timer(1.0).timeout
		if _answer_timer_token != token:
			return
		if game.awaiting_answer and game.current_player == 0 and not _is_over():
			game.pick_up(0)
			_play_sfx("card_draw", 0.05)
			is_niko_kadi_declared = false
			_update_niko_kadi_button_style()
			_show_deal()
			_update_suit_indicator()
			_update_ui_state()
			_check_game_over()
			_stop_turn_clock(0)
			_maybe_start_bot()
		return

	await get_tree().create_timer(3.0).timeout
	if _answer_timer_token != token:
		return

	if game.awaiting_answer and game.current_player == 0 and not _is_over():
		game.pick_up(0)
		_play_sfx("card_draw", 0.05)
		is_niko_kadi_declared = false
		_update_niko_kadi_button_style()
		_show_deal()
		_update_suit_indicator()
		_update_ui_state()
		_check_game_over()
		_stop_turn_clock(0)
		_maybe_start_bot()

func _on_card_clicked(card: Card) -> bool:
	if not input_enabled or _awaiting_server or (_remote_mode and not _remote_snapshot_applied) or game.current_player != 0 or _is_over() or game.awaiting_suit_choice or game.awaiting_call:
		return false

	if card in staged_chain:
		if card == staged_chain[0] and staged_chain.size() > 1:
			staged_chain.clear()
		else:
			staged_chain.erase(card)
		_play_sfx("ui_click", 0.06)
		_refresh_staged_visuals()
		_update_ui_state()
		return true

	if not staged_chain.is_empty():
		if _can_extend_chain(card):
			staged_chain.append(card)
			_play_sfx("ui_click", 0.06)
			_refresh_staged_visuals()
			_update_ui_state()
			return true
		else:
			_shake_card(card)
			return false

	if _can_extend_chain(card):
		_cancel_jump_flow()
		_answer_timer_token += 1
		staged_chain.append(card)
		_play_sfx("ui_click", 0.06)
		_refresh_staged_visuals()
		_update_ui_state()
		return true

	return _commit_cards([card])

func _commit_staged_chain() -> void:
	if staged_chain.is_empty() or not input_enabled or _awaiting_server or game.current_player != 0 or _is_over():
		return
	var cards_to_play: Array[Card] = []
	cards_to_play.assign(staged_chain)
	staged_chain.clear()
	_refresh_staged_visuals()
	_commit_cards(cards_to_play)

func _commit_cards(cards: Array[Card]) -> bool:
	if not input_enabled or _awaiting_server or (_remote_mode and not _remote_snapshot_applied):
		return false
	var typed_cards: Array[Card] = []
	typed_cards.assign(cards)

	var declare_flag := is_niko_kadi_declared and game.can_declare_on_play(0, typed_cards)
	if _remote_mode:
		if not _is_valid_remote_play(typed_cards):
			_show_action_feedback("That card play is not legal.")
			if not typed_cards.is_empty():
				_shake_card(typed_cards[0])
			return false
		var remote_cards: Array[Dictionary] = []
		for card in typed_cards:
			remote_cards.append({"rank": card.rank, "suit": card.suit})
		_cancel_jump_flow()
		_answer_timer_token += 1
		is_niko_kadi_declared = false
		staged_chain.clear()
		_refresh_staged_visuals()
		_play_sfx("card_play", 0.05)
		_send_remote_action("play_cards", {"cards": remote_cards, "declare": declare_flag})
		return true

	if game.play_cards(0, typed_cards, declare_flag):
		_play_sfx("card_play", 0.05)
		_cancel_jump_flow()
		_answer_timer_token += 1
		is_niko_kadi_declared = false

		for c in typed_cards:
			_record_move_card(c)
		_last_recorded_top_card = game.top_card()

		_update_niko_kadi_button_style()
		_show_deal()
		_update_suit_indicator()
		_update_ui_state()
		_check_game_over()

		var lead_card := typed_cards[0]
		if game.awaiting_call and game.current_player == 0:
			_show_call_picker()
		elif lead_card.rank == 14 and not game.awaiting_suit_choice:
			if game.current_player != 0:
				_stop_turn_clock(0)
				_maybe_start_bot()
		elif game.awaiting_suit_choice and game.current_player == 0:
			_show_suit_picker()
		elif game.awaiting_answer and game.current_player == 0:
			_start_answer_countdown()
		elif game.current_player != 0:
			_stop_turn_clock(0)
			_maybe_start_bot()
		elif game.current_player == 0 and game.pending_jump_rank != 0:
			_check_jump_state()
		return true
	else:
		_show_deal()
		_shake_card(cards[0])
		return false

func _on_draw_pile_clicked() -> void:
	if not input_enabled or _awaiting_server or (_remote_mode and not _remote_snapshot_applied) or game.current_player != 0 or _is_over() or game.awaiting_suit_choice or game.awaiting_call or game.pending_jump_rank != 0:
		return
	if _remote_mode and not game.can_pick_up(0):
		_show_action_feedback("Play the called card before drawing.")
		return
	staged_chain.clear()
	_refresh_staged_visuals()
	_answer_timer_token += 1
	if _remote_mode:
		_play_sfx("card_draw", 0.05)
		_send_remote_action("pick_up")
		return
	_stop_turn_clock(0)
	game.pick_up(0)
	_play_sfx("card_draw", 0.05)
	is_niko_kadi_declared = false
	_update_niko_kadi_button_style()
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()
	_maybe_start_bot()

func _shake_card(card: Card) -> void:
	_play_sfx("card_invalid", 0.03)
	for child in get_children():
		if child is CardView and child.card == card and child.face_up:
			var cv := child as CardView
			var orig_x: float = cv.position.x
			var tween := create_tween()
			tween.tween_property(cv, "position:x", orig_x + 8.0, 0.04)
			tween.tween_property(cv, "position:x", orig_x - 8.0, 0.04)
			tween.tween_property(cv, "position:x", orig_x + 8.0, 0.04)
			tween.tween_property(cv, "position:x", orig_x - 8.0, 0.04)
			tween.tween_property(cv, "position:x", orig_x, 0.04)
			break

func _result() -> int:
	if game.winner != 0:
		return 1 if game.winner == 1 else 2
	return 0

func _is_over() -> bool:
	return _result() != 0

func _check_game_over() -> void:
	if _game_over_shown:
		return
	var result := _result()
	if result == 0:
		return
	if clock and clock.running_player != -1:
		clock.stop(Time.get_ticks_msec(), 0)
	_game_over_shown = true
	input_enabled = false
	suit_picker_overlay.visible = false
	call_picker_overlay.visible = false
	_cancel_jump_flow()
	_show_deal()
	_update_ui_state()
	_update_declaration_banner()

	await get_tree().create_timer(1.2).timeout
	_show_tactile_end_card(result == 1)
	if lobby_button != null:
		lobby_button.text = "Continue"
	match_finished.emit(result == 1)
	_update_declaration_banner()

func _show_tactile_end_card(player_won: bool) -> void:
	_play_sfx("victory" if player_won else "defeat", 0.0)
	_end_player_won = player_won
	_end_coins_label = null
	_end_xp_label = null
	_end_modal = PanelContainer.new()
	_end_modal.z_index = 120
	_end_modal.position = Vector2.ZERO
	_end_modal.size = get_viewport_rect().size
	_end_modal.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(0.102, 0.086, 0.071, 0.65), Color(0, 0, 0, 0), 0, 0, 0.0))
	add_child(_end_modal)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_modal.add_child(center)

	var frame := Control.new()
	frame.custom_minimum_size = Vector2(540, 600)
	center.add_child(frame)

	var badged := UrbanTheme.make_badged_card(
		"VICTORY" if player_won else "DEFEAT",
		"terracotta" if player_won else "oxblood",
		"elevated",
		28,
		26
	)
	badged["root"].set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(badged["root"])

	var vbox: VBoxContainer = badged["vbox"]
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)

	var seal := PanelContainer.new()
	seal.custom_minimum_size = Vector2(76, 76)
	seal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	seal.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.ACCENT_TERRACOTTA if player_won else UrbanTheme.ACCENT_OXBLOOD_BRIGHT, UrbanTheme.INK_ESPRESSO, 38, 2, 0.0))
	vbox.add_child(seal)
	var seal_lbl := UrbanTheme.make_label("★" if player_won else "✕", 30, UrbanTheme.SURFACE_IVORY, "ui")
	seal_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal.add_child(seal_lbl)

	var title := UrbanTheme.make_label("VICTORY" if player_won else "DEFEAT", 38, UrbanTheme.INK_ESPRESSO if player_won else UrbanTheme.ACCENT_OXBLOOD, "display")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	if setup.is_ranked:
		_ranked_result_label = UrbanTheme.make_label("", 22, UrbanTheme.INK_ESPRESSO, "condensed")
		_ranked_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(_ranked_result_label)
		_update_ranked_result_label()

	var well := UrbanTheme.make_inset_well(16, 18)
	vbox.add_child(well["panel"])
	var grid := GridContainer.new()
	grid.columns = 3
	well["vbox"].add_child(grid)
	for st in [
		["WINS", "1" if player_won else "0"],
		["COINS", ""],
		["XP", ""],
	]:
		var b := VBoxContainer.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = BoxContainer.ALIGNMENT_CENTER
		grid.add_child(b)
		var vl := UrbanTheme.make_label(st[1], 28, UrbanTheme.INK_ESPRESSO, "condensed")
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(vl)
		if str(st[0]) == "COINS":
			_end_coins_label = vl
		elif str(st[0]) == "XP":
			_end_xp_label = vl
		var kl := UrbanTheme.make_label(st[0], 13, UrbanTheme.INK_MUTED, "ui")
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(kl)
	_refresh_end_reward_labels()

	if setup.origin_mode != "friends":
		_end_rematch_btn = UrbanTheme.make_button("PLAY AGAIN", "oxblood", 54, 17, 24)
		_end_rematch_btn.pressed.connect(_on_rematch_pressed)
		vbox.add_child(_end_rematch_btn)

	_end_home_btn = UrbanTheme.make_button("CONTINUE", "terracotta" if player_won else "primary", 54, 17, 24)
	_end_home_btn.pressed.connect(_request_exit_to_dashboard)
	vbox.add_child(_end_home_btn)

func _can_extend_chain(card: Card) -> bool:
	if card in staged_chain:
		return false
	if staged_chain.size() + 1 >= game.hands[0].size():
		return false
	if staged_chain.is_empty():
		if not game.can_play(card):
			return false
		if game.hands[0].size() <= 2:
			return false
		for other in game.hands[0]:
			if other != card and other.rank == card.rank:
				return true
		return false
	else:
		return card.rank == staged_chain[0].rank


func _is_valid_remote_play(cards: Array[Card]) -> bool:
	if cards.is_empty() or game.current_player != 0 or game.awaiting_suit_choice or game.awaiting_call:
		return false
	var first_card := cards[0]
	if first_card == null or not game.can_play(first_card):
		return false
	if cards.size() > 1 and cards.size() >= game.hands[0].size():
		return false
	for card in cards:
		if card == null or card.rank != first_card.rank or cards.count(card) != 1 or not game.hands[0].has(card):
			return false
	return true

func _has_declaration_play() -> bool:
	var hand: Array = game.hands[0]
	if hand.size() < 2:
		return false
	if hand.size() == 2:
		for card in hand:
			var single_card: Array[Card] = [card]
			if game.can_declare_on_play(0, single_card):
				return true
		return false
	var needed := hand.size() - 1
	var subsets := _combinations(hand, needed)
	for subset in subsets:
		var rank: int = subset[0].rank
		var same_rank := true
		for card in subset:
			if card.rank != rank:
				same_rank = false
				break
		if same_rank and _subset_can_declare(subset):
			return true
	return false

func _subset_can_declare(subset: Array) -> bool:
	for offset in subset.size():
		var ordered: Array[Card] = []
		for i in subset.size():
			ordered.append(subset[(offset + i) % subset.size()])
		if game.can_declare_on_play(0, ordered):
			return true
	return false

func _combinations(cards: Array, take: int) -> Array:
	var result: Array = []
	if take <= 0 or take > cards.size():
		return result
	var current: Array = []
	_collect_combinations(cards, 0, take, current, result)
	return result

func _collect_combinations(cards: Array, start: int, take: int, current: Array, result: Array) -> void:
	if current.size() == take:
		result.append(current.duplicate())
		return
	for i in range(start, cards.size()):
		current.append(cards[i])
		_collect_combinations(cards, i + 1, take, current, result)
		current.pop_back()

func _can_show_niko_kadi() -> bool:
	if game.current_player != 0 or game.awaiting_suit_choice or game.awaiting_call or _is_over():
		return false
	if game.hands[0].size() == 1:
		return game.hands[0][0].is_plain() and not game.declared[0] and not game.kadi_blocked[0] and not game.awaiting_answer and not game.awaiting_call
	if staged_chain.is_empty():
		return _has_declaration_play()
	var hand: Array = game.hands[0]
	if game.can_declare_on_play(0, staged_chain):
		return true
	var remaining: Array = []
	for c in hand:
		if not (c in staged_chain):
			remaining.append(c)
	var rank: int = staged_chain[0].rank
	var pool: Array = []
	for c in remaining:
		if c.rank == rank:
			pool.append(c)
	var needed_extra := hand.size() - 1 - staged_chain.size()
	if needed_extra <= 0:
		return false
	var subsets := _combinations(pool, needed_extra)
	for subset in subsets:
		var candidate: Array[Card] = []
		candidate.assign(staged_chain + subset)
		if _subset_can_declare(candidate):
			return true
	return false

func _any_opponent_declared() -> bool:
	for p in game.opponents_of(0):
		if game.has_declared(p):
			return true
	return false

func _refresh_staged_visuals() -> void:
	for cv in my_hand_views:
		cv.set_staged(cv.card in staged_chain)
	if _chain_commit_button != null:
		_chain_commit_button.visible = not staged_chain.is_empty()

func _add_card_view(p_card, p_face_up: bool, p_position: Vector2, p_card_size: Vector2 = PLAYER_CARD_SIZE) -> CardView:
	var cv := CARD_VIEW_SCENE.instantiate() as CardView
	cv.position = p_position
	cv.card_size = p_card_size
	add_child(cv)
	if _deck_skin != null:
		cv.apply_deck_skin(_deck_skin)
	cv.set_card(p_card, p_face_up)
	return cv

class CenterTurnRing extends Control:
	var active_seat: int = -1
	var pulse_phase: float = 0.0
	var is_light_board: bool = true

	func set_turn_state(p_seat: int, p_phase: float, p_light: bool) -> void:
		active_seat = p_seat
		pulse_phase = p_phase
		is_light_board = p_light
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var radius := 158.0
		var pulse := 0.5 + 0.5 * sin(pulse_phase * 4.5)
		var steps := 28

		var inactive_fill := Color(0.98, 0.96, 0.92, 0.44) if is_light_board else Color(0.10, 0.08, 0.07, 0.34)
		var divider_col := Color(0.23, 0.16, 0.11, 0.28) if is_light_board else Color(0.98, 0.96, 0.92, 0.24)
		var hub_fill := Color("#EFE8DA") if is_light_board else Color("#2B2118")

		# Quad order matches Table.Seat enum: BOTTOM_LEFT, TOP_LEFT, TOP_RIGHT, BOTTOM_RIGHT
		var quads := [
			{"seat": 0, "a0": 0.5 * PI, "a1": PI, "col": Color("#E88542")},
			{"seat": 1, "a0": PI, "a1": 1.5 * PI, "col": Color("#4C739C")},
			{"seat": 2, "a0": -0.5 * PI, "a1": 0.0, "col": Color("#C9444E")},
			{"seat": 3, "a0": 0.0, "a1": 0.5 * PI, "col": Color("#B4805B")},
		]

		var active_col := divider_col
		for q in quads:
			var seat_id: int = int(q["seat"])
			var a0: float = float(q["a0"])
			var a1: float = float(q["a1"])
			var col: Color = q["col"]
			var is_active: bool = (seat_id == active_seat)
			if is_active:
				active_col = col

			var poly := PackedVector2Array()
			poly.append(center)
			for i in range(steps + 1):
				var t := float(i) / float(steps)
				var ang := lerpf(a0, a1, t)
				poly.append(center + Vector2(cos(ang), sin(ang)) * radius)
			draw_colored_polygon(poly, Color(col, 0.16 + 0.10 * pulse) if is_active else inactive_fill)

			if is_active:
				var inner_poly := PackedVector2Array()
				inner_poly.append(center)
				for i in range(steps + 1):
					var t := float(i) / float(steps)
					var ang := lerpf(a0, a1, t)
					inner_poly.append(center + Vector2(cos(ang), sin(ang)) * (radius * 0.72))
				draw_colored_polygon(inner_poly, Color(col.lightened(0.25), 0.10 + 0.08 * pulse))
				draw_arc(center, radius + 4.0, a0, a1, steps, Color(col, 0.14 + 0.10 * pulse), 18.0, true)
				draw_arc(center, radius + 1.0, a0, a1, steps, Color(col, 0.34 + 0.16 * pulse), 10.0, true)
				draw_arc(center, radius, a0, a1, steps, col.lightened(0.26), 4.5, true)
			else:
				draw_arc(center, radius, a0, a1, steps, divider_col, 2.0, true)

		# Crisp + crosshairs separating the 4 player quadrants
		draw_line(center + Vector2(0.0, -radius), center + Vector2(0.0, radius), divider_col, 2.5, true)
		draw_line(center + Vector2(-radius, 0.0), center + Vector2(radius, 0.0), divider_col, 2.5, true)

		# Center hub medallion ringed in the active player's color
		draw_circle(center, 14.0, hub_fill)
		draw_arc(center, 14.0, 0.0, TAU, 32, active_col, 3.0, true)
