class_name Table
extends Node2D

signal match_finished(player_won: bool)
signal exit_to_dashboard_requested
signal rematch_requested
signal new_opponent_requested

# 720x1280 portrait layout. Taller screens spread and enlarge it, see _compute_layout().
const SCREEN_SIZE := Vector2(720.0, 1280.0)
const MARGIN := 14.0
const TOP_BAR_HEIGHT := 60.0
const SEAT_SIZE := Vector2(156.0, 192.0)
const AVATAR_SIZE := Vector2(88.0, 88.0)
const OPP_JUMP_DECLARED_NOTICE := "Opponent declared Niko Kadi! Counter with a J/K, or you're skipped"
# Table size on the shortest supported screen; it grows with the viewport
const BOARD_RECT := Rect2(12.0, 136.0, 696.0, 914.0)

# Card sizes (250:350 = 1:1.4 aspect ratio)
const PLAYER_CARD_SIZE := Vector2(186.0, 260.0)
const PILE_CARD_SIZE := Vector2(170.0, 238.0)

const HISTORY_SLOT_SIZE := Vector2(56.0, 76.0)
const HISTORY_SLOT_GAP := 8.0
const MAX_RECENT_MOVES := 5

# Fan clamping
const MAX_FAN_HALF_ANGLE := 11.0

const DOCK_HEIGHT := 200.0
const DOCK_MARGIN := 16.0

const CARD_VIEW_SCENE := preload("res://scenes/card_view.tscn")
const SIMPLE_BOT := preload("res://scripts/bot/simple_bot.gd")
const SEARCH_BOT := preload("res://scripts/bot/search_bot.gd")
const LanMatchHost := preload("res://scripts/net/LanMatchHost.gd")
const TableSurface := preload("res://scripts/ui/components/table_surface.gd")
const SeatFan := preload("res://scripts/ui/components/seat_fan.gd")
const CoachCard := preload("res://scripts/ui/components/coach_card.gd")
const QUIT_CONFIRM_MS := 3000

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
var _suit_cancel_button: Button = null
var _call_cancel_button: Button = null
# Aces still in my hand while I choose a suit or card for them. They are only played
# once I confirm, so cancelling needs no undo and nobody else sees them.
var _held_aces: Array[Card] = []
var _held_declare: bool = false
# Online the choice can only follow the Aces, so it waits for the table to accept them
var _queued_ace_choice: Dictionary = {}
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
var _top_view: CardView = null
var staged_chain: Array[Card] = []

var _deck_skin: DeckSkinData = null
var _arena_theme: ArenaThemeData = null

enum Seat { ME, LEFT, TOP, RIGHT }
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

# Layout, worked out once per match from the screen size
var _extra_height: float = 0.0
var _top_y: float = 40.0
var _dock_y: float = 0.0
var _hand_y: float = 0.0
var _history_y: float = 0.0
var _pile_center := Vector2.ZERO
var _pile_size := PILE_CARD_SIZE
var _ring_radius: float = 0.0

# What the last deal showed, so cards can travel from where they were
var _dealt_once: bool = false
var _shown_player: int = -1
var _shown_top_key: int = -1
var _shown_counts: Array[int] = []
var _dock_status_is_message: bool = false

var _bg_fill: ColorRect = null
var _arena_board: TableSurface = null
var _turn_ring: CenterTurnRing = null
var _top_info_label: Label = null
var _dock_draw_btn: Button = null
var _chain_commit_button: Button = null
var _dock_status_label: Label = null

var _end_modal: PanelContainer = null
var _end_home_btn: Button = null
var _end_rematch_btn: Button = null
var _end_coins_label: Label = null
var _end_xp_label: Label = null
var _end_player_won: bool = false
var _end_new_opponent_btn: Button = null
var _end_progress_box: VBoxContainer = null
var _end_keep_connection: bool = false
var _no_rematch_reason: String = ""  # set as soon as the others are known to be gone

## Why the match ended early, shown on the screen the player lands on.
var exit_notice: String = ""
var _seat_names: Array[String] = []  # player 0 is always the person holding this phone
var _quit_confirm_until_ms: int = 0

var _coach: CoachCard = null
var _coach_told_this_turn: bool = false
var _coach_match_tips: Dictionary = {}  # tips already given in this match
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

# One stray tap must not throw away a match, so leaving takes a second tap.
func request_quit() -> void:
	if _end_modal != null:
		_leave_from_end_card()
		return
	if _is_over():
		return  # the end card is about to appear and the result still has to be saved
	var now := Time.get_ticks_msec()
	if now < _quit_confirm_until_ms:
		_request_exit_to_dashboard()
		return
	_quit_confirm_until_ms = now + QUIT_CONFIRM_MS
	lobby_button.text = "Leave?"
	_show_action_feedback("Tap again to leave the match.")
	get_tree().create_timer(QUIT_CONFIRM_MS / 1000.0).timeout.connect(func() -> void:
		if is_instance_valid(self) and not _game_over_shown:
			lobby_button.text = "Quit"
	)


func _leave_from_end_card() -> void:
	_request_exit_to_dashboard(_end_keep_connection)


func _is_wifi_match() -> bool:
	return setup.network_mode == "lan_host"


func _on_new_opponent_pressed() -> void:
	if _exit_requested:
		return
	_exit_requested = true
	if _remote_mode:
		_detach_remote_signals()
		_net().disconnect_all()
	new_opponent_requested.emit()


# The other player is gone: keep the result on screen, but point to the next match.
func _mark_rematch_unavailable(reason: String) -> void:
	_no_rematch_reason = reason
	if _end_rematch_btn != null:
		_end_rematch_btn.disabled = true
		_end_rematch_btn.text = reason
		UrbanTheme.apply_button_variant(_end_rematch_btn, "ghost", 26)
	if _end_new_opponent_btn != null:
		UrbanTheme.apply_button_variant(_end_new_opponent_btn, "gold", 26)


func _on_rematch_pressed() -> void:
	if _end_rematch_btn != null:
		_end_rematch_btn.disabled = true
		_end_rematch_btn.text = "Waiting for the others..." if _remote_mode else "Dealing..."
	if _remote_mode:
		_net().request_rematch()
	else:
		rematch_requested.emit()

func _on_remote_rematch_waiting(_message: String) -> void:
	if _end_rematch_btn != null:
		_end_rematch_btn.disabled = true
		_end_rematch_btn.text = "Waiting for the others..."


func _on_remote_match_result_received(result: Dictionary) -> void:
	_ranked_result = result.duplicate(true)
	if str(result.get("reason", "")) == "forfeit":
		_mark_rematch_unavailable("They left the table")
	var rp_override := int(_ranked_result["new_rp"]) if _ranked_result.has("new_rp") else -1
	_refresh_top_info(rp_override)
	_update_ranked_result_label()
	_refresh_end_reward_labels()
	_refresh_end_progress.call_deferred()  # after the main scene has banked the result


func _refresh_top_info(rp_override: int = -1) -> void:
	if _top_info_label == null:
		return
	var prog := get_node_or_null("/root/Progression")
	var coins := int(prog.coins) if prog != null else 0
	var rp := rp_override if rp_override >= 0 else (int(prog.rank_points) if prog != null else 0)
	_top_info_label.text = "%d coins, %d points" % [coins, rp] if setup.is_ranked else "%d coins" % coins


func _update_ranked_result_label() -> void:
	if _ranked_result_label == null:
		return
	if _ranked_result.is_empty():
		_ranked_result_label.text = "Ranked: waiting for the result..."
		return
	var delta := int(_ranked_result.get("rp_delta", 0))
	var new_rp := int(_ranked_result.get("new_rp", 0))
	var delta_text := ("+%d" % delta) if delta >= 0 else str(delta)
	_ranked_result_label.text = "Ranked: %s points. You now have %d." % [delta_text, new_rp]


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
	_seat_names = _names_from_my_seat()
	_compute_layout()
	if not _remote_mode:
		for p in range(1, setup.player_count):
			assert(setup.is_bot[p], "Online players are not supported yet")

	var prog := get_node("/root/Progression")
	_deck_skin = CosmeticsCatalog.get_deck(str(prog.selected_deck_id))
	_arena_theme = CosmeticsCatalog.get_arena(str(prog.selected_arena_id))

	CardView.hint_color = CosmeticsCatalog.get_table_effect(str(prog.selected_effect_id))["glow"]

	_build_framed_arena()
	_apply_table_palette()
	_apply_cream_layout()
	_build_move_history_strip()
	_build_call_picker()
	_build_direction_label()
	_coach = CoachCard.new()
	add_child(_coach)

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
			if not net.peer_left_match.is_connected(_on_lan_peer_left):
				net.peer_left_match.connect(_on_lan_peer_left)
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
	if net.peer_left_match.is_connected(_on_lan_peer_left):
		net.peer_left_match.disconnect(_on_lan_peer_left)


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


# Without this the host waited for a phone that had left until its ten minutes ran out.
func _on_lan_peer_left(peer_id: int, user_id: String) -> void:
	if _lan_match_host == null or not _lan_peer_to_player.has(peer_id):
		return
	var seat := setup.user_ids.find(user_id)
	_on_remote_player_left(setup.display_names[seat] if seat != -1 else "A player")
	if _lan_match_host.handle_disconnect(peer_id, Time.get_ticks_msec()):
		_lan_peer_to_player.erase(peer_id)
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
	_close_stale_pickers()
	_update_niko_kadi_button_style()
	_update_hand_count_labels()
	_update_move_history_ui()
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()
	_open_needed_picker()  # the host needs it after an Ace just like everyone else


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
	_close_stale_pickers()

	_update_niko_kadi_button_style()
	_update_hand_count_labels()
	_update_move_history_ui()
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()
	_open_needed_picker()


func _close_stale_pickers() -> void:
	if game.current_player != 0 or _is_over():
		suit_picker_overlay.visible = false
		call_picker_overlay.visible = false
		is_call_picker_niko = false
		_held_aces.clear()
		_queued_ace_choice = {}


func _open_needed_picker() -> void:
	if game.current_player != 0 or _is_over():
		return
	if not _queued_ace_choice.is_empty() and (game.awaiting_suit_choice or game.awaiting_call):
		var choice := _queued_ace_choice
		_queued_ace_choice = {}
		_send_remote_action(choice["action"], choice["payload"])
		return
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
	if not _remote_mode or is_connected:
		return
	if _game_over_shown:
		_end_keep_connection = false
		_mark_rematch_unavailable("Disconnected")
		return
	exit_notice = "The connection was lost, so the match ended."
	_request_exit_to_dashboard()


func _on_remote_opponent_left(_message: String) -> void:
	if not _remote_mode:
		return
	if _game_over_shown:
		_end_keep_connection = _net().opponent_left_room_open
		_mark_rematch_unavailable("They left the table")
		return
	exit_notice = "The other player left, so the match ended."
	if _net().opponent_left_room_open:
		# Keep the connection so the host returns to the still-open room lobby.
		_request_exit_to_dashboard(true)
		return
	_request_exit_to_dashboard()


func _on_remote_player_left(player_name: String) -> void:
	# A rematch needs everybody, whether they left during the match or after it
	_mark_rematch_unavailable("They left the table")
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
	if _end_rematch_btn != null and _end_rematch_btn.disabled:
		_mark_rematch_unavailable("They left the table")
	_show_action_feedback(message)
	print("Online match error: %s" % message)


func _show_action_feedback(message: String) -> void:
	_action_feedback_text = message
	_action_feedback_until_ms = Time.get_ticks_msec() + 3000
	_set_dock_status(message, true)


# The dock shows one line: a short message when there is one, otherwise the clock.
func _set_dock_status(text: String, is_message: bool) -> void:
	if _dock_status_label == null:
		return
	_dock_status_label.text = text
	if is_message != _dock_status_is_message:
		_dock_status_is_message = is_message
		_dock_status_label.add_theme_font_size_override("font_size", 23 if is_message else 44)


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

func _compute_layout() -> void:
	var screen := get_viewport_rect().size
	_extra_height = maxf(screen.y - SCREEN_SIZE.y, 0.0)
	_top_y = _top_inset(screen)
	_dock_y = SCREEN_SIZE.y + _extra_height - DOCK_MARGIN - DOCK_HEIGHT
	_hand_y = _dock_y - 176.0 - _extra_height * 0.05
	_history_y = _top_y + SEAT_SIZE.y + 48.0 + _extra_height * 0.10

	# Three or fewer players leave the sides of the table free, so the piles can grow
	if setup.player_count < 4:
		_pile_size = PILE_CARD_SIZE * (1.0 + minf(_extra_height / 320.0, 1.0) * 0.18)
	_ring_radius = 216.0 if setup.player_count == 4 else 216.0 + minf(_extra_height / 320.0, 1.0) * 44.0

	# Centre the piles between the last plays and the suit chip above the hand
	var above := _history_y + HISTORY_SLOT_SIZE.y * 0.5
	var below := _hand_y - PLAYER_CARD_SIZE.y * 0.5 - 122.0
	_pile_center = Vector2(SCREEN_SIZE.x * 0.5, (above + below) * 0.5)


# Room to leave for a front camera or status bar, in layout units.
func _top_inset(screen: Vector2) -> float:
	if not OS.has_feature("mobile"):
		return 40.0
	var window_height := float(DisplayServer.window_get_size().y)
	if window_height <= 0.0:
		return 88.0
	var safe_top := float(DisplayServer.get_display_safe_area().position.y)
	return clampf(safe_top * screen.y / window_height + 12.0, 40.0, 100.0)


func _seat_center(seat: int) -> Vector2:
	match seat:
		Seat.TOP:
			return Vector2(SCREEN_SIZE.x * 0.5, _top_y + SEAT_SIZE.y * 0.5)
		Seat.LEFT, Seat.RIGHT:
			var x := MARGIN + SEAT_SIZE.x * 0.5
			var y := _pile_center.y - 40.0 if setup.player_count == 4 else _top_y + TOP_BAR_HEIGHT + 14.0 + SEAT_SIZE.y * 0.5
			return Vector2(x if seat == Seat.LEFT else SCREEN_SIZE.x - x, y)
	return Vector2(SCREEN_SIZE.x * 0.5, _hand_y)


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
	my_area.z_index = 37  # sits on the dock
	bottom_controls.position = Vector2.ZERO
	bottom_controls.z_index = 36

	lobby_button.position = Vector2(MARGIN + 4.0, _top_y)
	lobby_button.size = Vector2(136.0, TOP_BAR_HEIGHT)
	lobby_button.text = "Quit"
	lobby_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_button.add_theme_font_override("font", UrbanTheme.font_ui())
	lobby_button.add_theme_font_size_override("font_size", UrbanTheme.ui_px(25))
	UrbanTheme.apply_button_variant(lobby_button, "secondary", 28)

	# Suit in play, right under the piles
	suit_indicator_panel.size = Vector2(212.0, 68.0)
	suit_indicator_panel.position = Vector2(
		(SCREEN_SIZE.x - suit_indicator_panel.size.x) * 0.5,
		_pile_center.y + _ring_radius - 15.0 - suit_indicator_panel.size.y
	)
	suit_indicator_panel.z_index = 5
	_style_panel(suit_indicator_panel, UrbanTheme.SURFACE_IVORY, Color("#D9A441"), 3, 34)
	var suit_caption := _make_panel_label(suit_indicator_panel, Vector2(24.0, 0.0), Vector2(90.0, 68.0), 20)
	suit_caption.text = "IN PLAY"
	suit_caption.add_theme_color_override("font_color", UrbanTheme.INK_MUTED)
	suit_indicator_label.position = Vector2(110.0, 0.0)
	suit_indicator_label.size = Vector2(90.0, 66.0)
	suit_indicator_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	suit_indicator_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	suit_indicator_label.add_theme_font_override("font", UrbanTheme.font_ui())

	# Local player: top row of the dock
	my_panel.position = Vector2(DOCK_MARGIN, _dock_y)
	my_panel.size = Vector2(SCREEN_SIZE.x - DOCK_MARGIN * 2.0, DOCK_HEIGHT)
	my_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	my_avatar.position = Vector2(18.0, 14.0)
	my_avatar.size = Vector2(72.0, 72.0)
	my_avatar_label.position = Vector2.ZERO
	my_avatar_label.size = my_avatar.size
	my_avatar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	my_avatar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_avatar_label.add_theme_font_size_override("font_size", 34)

	my_name_label.position = Vector2(104.0, 14.0)
	my_name_label.size = Vector2(214.0, 38.0)
	my_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	my_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_name_label.clip_text = true
	my_name_label.add_theme_font_override("font", UrbanTheme.font_ui())
	my_name_label.add_theme_font_size_override("font_size", UrbanTheme.ui_px(28))

	my_count_label.position = Vector2(104.0, 52.0)
	my_count_label.size = Vector2(84.0, 32.0)
	my_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	my_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_count_label.add_theme_font_override("font", UrbanTheme.font_ui())
	my_count_label.add_theme_font_size_override("font_size", UrbanTheme.ui_px(24))

	# The dock already shows the local clock in large digits
	my_clock_label.visible = false

	# The whole dock lights up on the local player's turn
	my_turn_indicator.position = Vector2(-3.0, -3.0)
	my_turn_indicator.size = my_panel.size + Vector2(6.0, 6.0)
	my_turn_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var turn_glow := UrbanTheme.make_panel_style(Color(0, 0, 0, 0), CardView.hint_color, 34, 4, 0.0)
	turn_glow.draw_center = false
	turn_glow.shadow_size = 16
	turn_glow.shadow_color = Color(CardView.hint_color, 0.30)
	my_turn_indicator.add_theme_stylebox_override("panel", turn_glow)

	my_penalty_badge.position = Vector2(196.0, 52.0)
	my_penalty_badge.size = Vector2(64.0, 34.0)
	my_penalty_badge.add_theme_font_override("font", UrbanTheme.font_ui())
	my_penalty_badge.add_theme_font_size_override("font_size", UrbanTheme.ui_px(22))

	niko_kadi_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	niko_kadi_button.add_theme_font_override("font", UrbanTheme.font_ui())
	niko_kadi_button.add_theme_font_size_override("font_size", UrbanTheme.ui_px(28))

	for banner in [opponent_banner, player_banner]:
		if banner != null:
			banner.size = Vector2(400.0, 60.0)
			var banner_label := banner.get_node("Label") as Label
			banner_label.size = banner.size
			banner_label.add_theme_font_override("font", UrbanTheme.font_ui())
			banner_label.add_theme_font_size_override("font_size", 32)
	if opponent_banner != null:
		opponent_banner.position = Vector2(160.0, _history_y + 46.0)
	if player_banner != null:
		player_banner.position = Vector2(160.0, _hand_y - PLAYER_CARD_SIZE.y * 0.5 - 70.0)

	_apply_suit_picker_layout()

	if game_over_label != null:
		game_over_label.visible = false
	suit_picker_overlay.size = get_viewport_rect().size

func _apply_suit_picker_layout() -> void:
	var panel_size := Vector2(620.0, 760.0)
	var origin := Vector2((SCREEN_SIZE.x - panel_size.x) * 0.5, (SCREEN_SIZE.y + _extra_height - panel_size.y) * 0.5)
	suit_picker_bg.position = origin
	suit_picker_bg.size = panel_size
	suit_picker_bg.pivot_offset = panel_size * 0.5
	_style_panel(suit_picker_bg, Color("#1A140F"), Color("#D9A441"), 3, 32)
	var title := _make_panel_label(suit_picker_bg, Vector2(0.0, 22.0), Vector2(panel_size.x, 50.0), 34)
	title.text = "Choose a suit"
	title.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)
	for i in 4:
		suit_buttons[i].position = origin + Vector2(30.0 + (i % 2) * 290.0, 92.0 + floori(i / 2.0) * 220.0)
		suit_buttons[i].size = Vector2(270.0, 200.0)
		suit_buttons[i].add_theme_font_size_override("font_size", 110)
	suit_picker_niko_button.position = origin + Vector2(30.0, 546.0)
	suit_picker_niko_button.size = Vector2(560.0, 84.0)
	suit_picker_niko_button.add_theme_font_size_override("font_size", 28)
	_suit_cancel_button = _make_call_button("Cancel", Vector2(560.0, 84.0))
	_suit_cancel_button.position = origin + Vector2(30.0, 646.0)
	UrbanTheme.apply_button_variant(_suit_cancel_button, "secondary", 16)
	suit_picker_overlay.add_child(_suit_cancel_button)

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
	top_info.position = Vector2(SCREEN_SIZE.x - MARGIN - 230.0, _top_y)
	top_info.size = Vector2(226.0, TOP_BAR_HEIGHT)
	top_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(top_info, Color("#1A140F"), Color(UrbanTheme.SURFACE_IVORY, 0.25), 2, 26)
	top_bar.add_child(top_info)
	var prog := get_node("/root/Progression")
	_top_info_label = _make_panel_label(top_info, Vector2.ZERO, top_info.size, 21)
	_top_info_label.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)
	_refresh_top_info(int(prog.rank_points))

	# The table fills the screen down to the dock; the hand lies over its near edge
	_arena_board = TableSurface.new()
	_arena_board.name = "FramedArenaBoard"
	_arena_board.position = Vector2(BOARD_RECT.position.x, _top_y + 96.0)
	_arena_board.size = Vector2(BOARD_RECT.size.x, _dock_y - 14.0 - _arena_board.position.y)
	_arena_board.z_index = 1
	_arena_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_arena_board)

	# Ring around the piles that points at whoever is playing
	_turn_ring = CenterTurnRing.new()
	_turn_ring.name = "CenterTurnRing"
	_turn_ring.radius = _ring_radius
	_turn_ring.size = Vector2.ONE * (_ring_radius * 2.0 + 60.0)
	_turn_ring.position = _pile_center - _arena_board.position - _turn_ring.size * 0.5
	_turn_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arena_board.add_child(_turn_ring)

	# Bottom dock: player and clock on top, large action buttons underneath
	var dock_bg := Panel.new()
	dock_bg.position = Vector2(DOCK_MARGIN, _dock_y)
	dock_bg.size = Vector2(SCREEN_SIZE.x - DOCK_MARGIN * 2.0, DOCK_HEIGHT)
	dock_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(dock_bg, Color("#1A140F"), Color(UrbanTheme.SURFACE_IVORY, 0.20), 2, 32)
	bottom_controls.add_child(dock_bg)
	bottom_controls.move_child(dock_bg, 0)

	_dock_status_label = _make_panel_label(dock_bg, Vector2(320.0, 12.0), Vector2(346.0, 76.0), 44)
	_dock_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dock_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dock_status_label.clip_text = true
	_dock_status_label.add_theme_constant_override("line_spacing", 0)
	_dock_status_label.add_theme_color_override("font_color", Color("#F2B65A"))

	_dock_draw_btn = Button.new()
	_dock_draw_btn.text = "DRAW"
	_dock_draw_btn.focus_mode = Control.FOCUS_NONE
	_dock_draw_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock_draw_btn.add_theme_font_override("font", UrbanTheme.font_ui())
	_dock_draw_btn.add_theme_font_size_override("font_size", UrbanTheme.ui_px(28))
	bottom_controls.add_child(_dock_draw_btn)

	_chain_commit_button = Button.new()
	_chain_commit_button.name = "ChainCommitButton"
	_chain_commit_button.text = "Play chain"
	_chain_commit_button.visible = false
	_chain_commit_button.focus_mode = Control.FOCUS_NONE
	_chain_commit_button.add_theme_font_override("font", UrbanTheme.font_ui())
	_chain_commit_button.add_theme_font_size_override("font_size", UrbanTheme.ui_px(26))
	UrbanTheme.apply_button_variant(_chain_commit_button, "terracotta", 24)
	_chain_commit_button.pressed.connect(_commit_staged_chain)
	bottom_controls.add_child(_chain_commit_button)
	_layout_dock_buttons()

# Buttons share the dock's width; the chain button takes a slot only while it is needed.
func _layout_dock_buttons() -> void:
	var y := _dock_y + 100.0
	var height := 84.0
	var staged := _chain_commit_button.visible
	var draw_width := 170.0 if staged else 250.0
	var niko_width := 226.0 if staged else 390.0
	_dock_draw_btn.position = Vector2(DOCK_MARGIN + 18.0, y)
	_dock_draw_btn.size = Vector2(draw_width, height)
	_chain_commit_button.position = Vector2(DOCK_MARGIN + 18.0 + draw_width + 12.0, y)
	_chain_commit_button.size = Vector2(232.0, height)
	niko_kadi_button.position = Vector2(SCREEN_SIZE.x - DOCK_MARGIN - 18.0 - niko_width, y)
	niko_kadi_button.size = Vector2(niko_width, height)

func _build_move_history_strip() -> void:
	if _history_row != null:
		return

	var total_w: float = MAX_RECENT_MOVES * HISTORY_SLOT_SIZE.x + (MAX_RECENT_MOVES - 1) * HISTORY_SLOT_GAP
	_history_row = HBoxContainer.new()
	_history_row.name = "MoveHistoryRow"
	_history_row.position = Vector2((SCREEN_SIZE.x - total_w) * 0.5, _history_y - HISTORY_SLOT_SIZE.y * 0.5)
	_history_row.size = Vector2(total_w, HISTORY_SLOT_SIZE.y)
	_history_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_history_row.add_theme_constant_override("separation", int(HISTORY_SLOT_GAP))
	_history_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_area.add_child(_history_row)

	if _extra_height >= 140.0:
		var caption := _make_panel_label(center_area, _history_row.position - Vector2(0.0, 32.0), Vector2(total_w, 28.0), 19)
		caption.text = "LAST PLAYS"
		caption.add_theme_color_override("font_color", Color(UrbanTheme.INK_ESPRESSO, 0.75) if _is_light_arena() else Color(UrbanTheme.SURFACE_IVORY, 0.70))

	for i in MAX_RECENT_MOVES:
		var slot := Panel.new()
		slot.name = "HistorySlot_%d" % i
		slot.custom_minimum_size = HISTORY_SLOT_SIZE
		slot.size = HISTORY_SLOT_SIZE
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var vbox := VBoxContainer.new()
		vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", -8)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(vbox)

		var rank_lbl := Label.new()
		rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rank_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rank_lbl.add_theme_font_size_override("font_size", 28)
		rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(rank_lbl)

		var suit_lbl := Label.new()
		suit_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		suit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		suit_lbl.add_theme_font_size_override("font_size", 26)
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
			panel.modulate = Color(1, 1, 1, 0.30)
			_style_panel(panel, Color(0, 0, 0, 0.18), UrbanTheme.INK_ESPRESSO if _is_light_arena() else UrbanTheme.SURFACE_IVORY, 1, 9)
			rank_lbl.text = ""
			suit_lbl.text = ""
			continue

		var move: Dictionary = _recent_moves[i]
		var is_latest: bool = (i == count - 1)
		# Older plays look dimmer, but stay solid so they read on any cloth
		var shade := 1.0 if is_latest else 0.70 + float(i) * 0.05
		panel.modulate = Color(shade, shade, shade)
		_style_panel(panel, UrbanTheme.SURFACE_IVORY, Color("#E8A93C") if is_latest else Color(UrbanTheme.INK_ESPRESSO, 0.35), 4 if is_latest else 1, 9)

		var suit_idx: int = int(move["suit"])
		var text_col := UrbanTheme.ACCENT_OXBLOOD if (suit_idx == 0 or suit_idx == 1) else UrbanTheme.INK_ESPRESSO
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
		var table_style := UrbanTheme.make_panel_style(theme.board_bg_color, theme.frame_border_color, int(TableSurface.CORNER_RADIUS), 4, 0.0)
		table_style.shadow_size = 26
		table_style.shadow_offset = Vector2(0.0, 12.0)
		table_style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
		_arena_board.add_theme_stylebox_override("panel", table_style)
		_arena_board.set_palette(theme.board_bg_color, theme.frame_border_color, theme.inner_trim_color, theme.is_light_board)

func _is_light_arena() -> bool:
	return _arena_theme == null or _arena_theme.is_light_board

# The setup lists names in the host's order. Everyone else has to turn that list round
# to their own seat, the way snapshots already do, or they see the host's name as theirs.
func _names_from_my_seat() -> Array[String]:
	var my_seat := 0
	if _remote_mode:
		# The server says which seat this is. Its user ids can be blank, so they come second.
		my_seat = _net().local_seat_index if setup.network_mode.begins_with("online") else -1
		if my_seat == -1:
			my_seat = setup.user_ids.find(str(_net().local_network_user_id))
		my_seat = maxi(my_seat, 0)
	var names: Array[String] = []
	for offset in setup.player_count:
		names.append(setup.display_names[(my_seat + offset) % setup.player_count])
	return names


func _update_player_names() -> void:
	my_name_label.text = _seat_names[0]
	for p in range(1, setup.player_count):
		_opp_ui[p]["name"].text = _seat_names[p]

func _update_avatars() -> void:
	var prog := get_node("/root/Progression")
	var avatar_id := str(prog.avatar_id)
	var frame := CosmeticsCatalog.get_frame(str(prog.selected_frame_id))
	my_avatar_label.text = UrbanTheme.get_avatar_glyph(avatar_id)
	my_avatar.add_theme_stylebox_override(
		"panel",
		UrbanTheme.make_panel_style(frame["bg_color"], frame["border_color"], 36, 4, 0.0)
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
		_turn_ring.set_turn_state(
			active_seat,
			(_seat_center(active_seat) - _pile_center).angle() if active_seat != -1 else 0.0,
			game.direction if setup.player_count > 2 else 0,
			delta,
			_is_light_arena()
		)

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
	if now < _action_feedback_until_ms:
		_set_dock_status(_action_feedback_text, true)
	else:
		_action_feedback_text = ""
		_action_feedback_until_ms = 0
		_set_dock_status(_format_ms(clock.time_left(0, now)), false)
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
	var my_turn: bool = game.current_player == 0 and active
	my_turn_indicator.visible = my_turn
	my_name_label.text = "Your turn" if my_turn else _seat_names[0]
	my_name_label.add_theme_color_override("font_color", Color("#FFC24A") if my_turn else UrbanTheme.SURFACE_IVORY)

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
	_close_stale_pickers()
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()
	_hand_over_turn_clock()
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

# Bots play back to back in one loop, so the clock has to follow the turn from
# one to the next; otherwise the first bot is charged for all of them.
func _hand_over_turn_clock() -> void:
	if not _is_over() and clock.running_player == game.current_player:
		return
	_stop_turn_clock(clock.running_player)
	if not _is_over():
		_start_turn_clock(game.current_player)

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
	if is_niko_kadi_declared:
		return  # one-way: a declaration can't be undone by extra presses
	is_niko_kadi_declared = true
	_play_sfx("niko_kadi", 0.02)
	_update_niko_kadi_button_style()

func _on_suit_picker_niko_toggled() -> void:
	if not input_enabled or _awaiting_server or (_remote_mode and not _remote_snapshot_applied) or game.current_player != 0 or not _picker_can_declare():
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
		suit_indicator_label.add_theme_font_size_override("font_size", 38)
	else:
		suit_indicator_label.text = SUIT_SYMBOLS[s]
		suit_indicator_label.add_theme_font_size_override("font_size", 50)
	suit_indicator_label.add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD if (s == 0 or s == 1) else UrbanTheme.INK_ESPRESSO)
	if _direction_label != null:
		_direction_label.visible = false

# Keep the Aces in hand and ask what they are for
func _hold_aces(aces: Array[Card], declare: bool) -> void:
	_held_aces = aces
	_held_declare = declare
	_answer_timer_token += 1
	if game.aces_left_to_choose(aces.size()) == 1:
		_show_suit_picker()
	else:
		_show_call_picker()

func _cancel_held_aces() -> void:
	if _held_aces.is_empty():
		return
	_held_aces.clear()
	is_suit_picker_niko = false
	is_call_picker_niko = false
	suit_picker_overlay.visible = false
	call_picker_overlay.visible = false
	_play_sfx("ui_back", 0.02)
	_update_ui_state()
	if game.awaiting_answer:
		_start_answer_countdown()

func _play_held_aces() -> void:
	if _held_aces.is_empty():
		return
	var aces := _held_aces
	_held_aces = []
	var ok := game.play_cards(0, aces, _held_declare)
	assert(ok, "Held Aces were rejected")
	_after_own_play(aces)

func _send_ace_choice(action: String, payload: Dictionary) -> void:
	if _held_aces.is_empty():
		_send_remote_action(action, payload)
		return
	var aces := _held_aces
	_held_aces = []
	_queued_ace_choice = {"action": action, "payload": payload}
	_send_remote_play(aces, _held_declare)

# Will the hand be down to one plain card that has not been declared yet?
func _picker_can_declare() -> bool:
	var held: Array = _held_aces.map(_card_key)
	var left: Array = game.hands[0].filter(func(c: Card) -> bool: return not _card_key(c) in held)
	var declared: bool = game.declared[0] if held.is_empty() else _held_declare
	return left.size() == 1 and left[0].is_plain() and not declared

func _show_suit_picker() -> void:
	is_suit_picker_niko = false
	_update_suit_picker_niko_style()
	suit_picker_niko_button.visible = _picker_can_declare()
	_suit_cancel_button.visible = not _held_aces.is_empty()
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
		assert(_picker_can_declare(), "Suit-picker declaration requires exactly one card")
	if _remote_mode:
		_play_sfx("suit_pick", 0.03)
		is_suit_picker_niko = false
		suit_picker_overlay.visible = false
		_send_ace_choice("choose_suit", {"suit": suit, "declare": declare})
		return
	_stop_turn_clock(0)
	_play_held_aces()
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
	panel.position = Vector2(60.0, (SCREEN_SIZE.y + _extra_height - 652.0) * 0.5)
	panel.size = Vector2(600.0, 652.0)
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
	title.add_theme_font_size_override("font_size", 32)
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
		btn.add_theme_font_size_override("font_size", 44)
		panel.add_child(btn)
		_call_suit_buttons.append(btn)

	_call_niko_button = _make_call_button("Niko Kadi: OFF", Vector2(528.0, 56.0))
	_call_niko_button.position = Vector2(36.0, 428.0)
	panel.add_child(_call_niko_button)

	_call_confirm_button = _make_call_button("Call it", Vector2(528.0, 60.0))
	_call_confirm_button.position = Vector2(36.0, 500.0)
	panel.add_child(_call_confirm_button)

	_call_cancel_button = _make_call_button("Cancel", Vector2(528.0, 60.0))
	_call_cancel_button.position = Vector2(36.0, 572.0)
	UrbanTheme.apply_button_variant(_call_cancel_button, "secondary", 22)
	panel.add_child(_call_cancel_button)

func _make_call_button(text: String, btn_size: Vector2) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size = btn_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_theme_font_override("font", UrbanTheme.font_ui())
	btn.add_theme_font_size_override("font_size", UrbanTheme.ui_px(28))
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
			seats.assign([Seat.ME, Seat.TOP])
		3:
			seats.assign([Seat.ME, Seat.LEFT, Seat.RIGHT])
		4:
			seats.assign([Seat.ME, Seat.LEFT, Seat.TOP, Seat.RIGHT])
		_:
			assert(false, "unsupported player count")
	return seats

func _build_opponent_ui() -> void:
	_opp_ui.clear()
	_opp_ui.append({})
	opp_panel.visible = false
	for p in range(1, game.player_count):
		var seat := _seat_of_player[p]
		assert(CenterTurnRing.SEAT_COLORS.has(seat) and seat != Seat.ME, "bad seat")
		_opp_ui.append(_make_seat_tile(_seat_center(seat) - SEAT_SIZE * 0.5, CenterTurnRing.SEAT_COLORS[seat], _seat_names[p]))

func _make_panel_label(parent: Node, pos: Vector2, label_size: Vector2, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.position = pos
	lbl.size = label_size
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UrbanTheme.font_ui())
	lbl.add_theme_font_size_override("font_size", UrbanTheme.ui_px(font_size))
	lbl.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl

func _make_seat_tile(pos: Vector2, seat_color: Color, player_name: String) -> Dictionary:
	var holder := Control.new()
	holder.position = pos
	holder.size = SEAT_SIZE
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	opp_area.add_child(holder)

	var avatar_pos := Vector2((SEAT_SIZE.x - AVATAR_SIZE.x) * 0.5, 40.0)
	var fan := SeatFan.new()
	fan.position = avatar_pos
	fan.size = AVATAR_SIZE
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(fan)

	var pfp := Panel.new()
	pfp.position = avatar_pos
	pfp.size = AVATAR_SIZE
	pfp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(pfp, seat_color.darkened(0.25), UrbanTheme.SURFACE_IVORY, 4, 44)
	holder.add_child(pfp)
	var initial := _make_panel_label(pfp, Vector2.ZERO, AVATAR_SIZE, 42)
	initial.text = player_name.strip_edges().left(1).to_upper()
	initial.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)

	var panel := Panel.new()
	panel.position = Vector2(0.0, 120.0)
	panel.size = Vector2(SEAT_SIZE.x, 72.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(panel, Color("#1A140F"), seat_color, 3, 18)
	holder.add_child(panel)

	var name_lbl := _make_panel_label(panel, Vector2(8.0, 5.0), Vector2(SEAT_SIZE.x - 16.0, 30.0), 21)
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)

	var count_lbl := _make_panel_label(panel, Vector2(12.0, 35.0), Vector2(58.0, 30.0), 20)
	count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	count_lbl.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)

	var clock_lbl := _make_panel_label(panel, Vector2(66.0, 35.0), Vector2(78.0, 30.0), 24)
	clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_lbl.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)

	var turn := Panel.new()
	turn.position = Vector2(-3.0, -3.0)
	turn.size = panel.size + Vector2(6.0, 6.0)
	turn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glow := UrbanTheme.make_panel_style(Color(0, 0, 0, 0), Color("#FFC24A"), 20, 4, 0.0)
	glow.draw_center = false
	glow.shadow_size = 12
	glow.shadow_color = Color(1.0, 0.70, 0.22, 0.45)
	turn.add_theme_stylebox_override("panel", glow)
	panel.add_child(turn)

	var badge := _make_panel_label(panel, Vector2(SEAT_SIZE.x - 62.0, -46.0), Vector2(64.0, 38.0), 24)
	badge.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)
	badge.add_theme_stylebox_override("normal", UrbanTheme.make_panel_style(UrbanTheme.ACCENT_OXBLOOD_BRIGHT, Color("#F2C14E"), 19, 2, 0.2))
	return {"panel": panel, "name": name_lbl, "count": count_lbl, "clock": clock_lbl, "turn": turn, "badge": badge, "fan": fan}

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

	_call_niko_button.visible = _picker_can_declare()
	_call_cancel_button.visible = not _held_aces.is_empty()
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
		return
	if _call_cancel_button.visible and _call_cancel_button.get_global_rect().has_point(click_pos):
		_cancel_held_aces()

func _on_call_confirmed() -> void:
	if not input_enabled or _awaiting_server or (_remote_mode and not _remote_snapshot_applied):
		return
	assert(_call_selected_rank >= 2 and _call_selected_rank <= 13, "No rank selected")
	assert(_call_selected_suit >= 0 and _call_selected_suit <= 3, "No suit selected")
	if _remote_mode:
		_play_sfx("suit_pick", 0.03)
		var payload := {
			"rank": _call_selected_rank,
			"suit": _call_selected_suit,
			"declare": is_call_picker_niko,
		}
		call_picker_overlay.visible = false
		is_call_picker_niko = false
		_send_ace_choice("choose_call", payload)
		return
	_play_held_aces()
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
		return  # its buttons handle their own taps

	if _coach.blocks(click_pos):
		return

	if lobby_button != null and lobby_button.get_global_rect().has_point(click_pos):
		_play_sfx("ui_back", 0.02)
		request_quit()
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
		if _suit_cancel_button.visible and _suit_cancel_button.get_global_rect().has_point(click_pos):
			_cancel_held_aces()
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
	# Remember where everything was, so it can travel to its new place
	var old_hand: Dictionary = {}
	for cv in my_hand_views:
		old_hand[_card_key(cv.card)] = cv.transform
	var old_top := _top_view.transform if _top_view != null else Transform2D.IDENTITY

	_clear_table()
	_update_hand_count_labels()
	_update_move_history_ui()

	if draw_pile_slot != null:
		draw_pile_slot.visible = false
	if discard_slot != null:
		discard_slot.visible = false

	var spread := _pile_size.x * 0.5 + 10.0
	var draw_pos := _pile_center - Vector2(spread, 0.0)
	var discard_pos := _pile_center + Vector2(spread, 0.0)

	var stack_depth: int = mini(game.draw_pile.cards.size(), 4)
	for s in range(stack_depth - 1, 0, -1):
		var stack_cv := _add_card_view(null, false, draw_pos + Vector2(-s, s) * 3.0, _pile_size)
		stack_cv.rotation_degrees = -3.0
		stack_cv.z_index = 7
		stack_cv.modulate = Color(0.78, 0.78, 0.78)

	draw_pile_view = _add_card_view(null, false, draw_pos, _pile_size)
	draw_pile_view.rotation_degrees = -3.0
	draw_pile_view.z_index = 8

	# Earlier discards stay visible under the top card, loosely stacked
	var discards: Array = game.discard_pile
	for back in range(mini(discards.size() - 1, 3), 0, -1):
		var under: Card = discards[discards.size() - 1 - back]
		var under_cv := _add_card_view(under, true, discard_pos, _pile_size)
		under_cv.rotation_degrees = _discard_tilt(under)
		under_cv.z_index = 8
		under_cv.modulate = Color(0.84, 0.82, 0.80)

	var top := game.top_card()
	if top != null:
		_top_view = _add_card_view(top, true, discard_pos, _pile_size)
		_top_view.rotation_degrees = 3.0
		_top_view.z_index = 9
		_glide_top_card(old_hand, old_top)

	_place_my_hand(game.hands[0], _hand_y)
	_glide_hand(old_hand, draw_pos)
	_update_seat_fans(draw_pos)
	_refresh_play_hints()

	_dealt_once = true
	_shown_player = game.current_player
	_shown_top_key = _card_key(top)


func _card_key(card: Card) -> int:
	return -1 if card == null else card.rank * 4 + card.suit


# A steady, card-specific angle, so the pile does not jiggle when it is redrawn.
func _discard_tilt(card: Card) -> float:
	return float((_card_key(card) * 37) % 27) - 13.0


func _glide_top_card(old_hand: Dictionary, old_top: Transform2D) -> void:
	if not _dealt_once:
		return
	var key := _card_key(_top_view.card)
	if key == _shown_top_key:
		if old_top.origin.distance_to(_top_view.position) > 1.0:
			_top_view.glide_from(old_top.origin, old_top.get_rotation(), old_top.get_scale().x, 0.18)
	elif old_hand.has(key):
		var from: Transform2D = old_hand[key]
		_top_view.glide_from(from.origin, from.get_rotation(), PLAYER_CARD_SIZE.x / _pile_size.x, 0.26)
	elif _shown_player > 0:
		_top_view.glide_from(_seat_center(_seat_of_player[_shown_player]), -0.5, 0.35, 0.32)


func _glide_hand(old_hand: Dictionary, draw_pos: Vector2) -> void:
	var dealt := 0
	for cv in my_hand_views:
		var key := _card_key(cv.card)
		if old_hand.has(key):
			var from: Transform2D = old_hand[key]
			if from.origin.distance_to(cv.position) > 1.0:
				cv.glide_from(from.origin, from.get_rotation(), 1.0, 0.18)
		else:
			cv.glide_from(draw_pos, 0.0, _pile_size.x / PLAYER_CARD_SIZE.x, 0.32, dealt * (0.06 if _dealt_once else 0.11))
			dealt += 1


func _update_seat_fans(draw_pos: Vector2) -> void:
	var back := draw_pile_view.get_node("Sprite2D") as Sprite2D
	_shown_counts.resize(game.player_count)
	for p in range(1, game.player_count):
		var count: int = game.hands[p].size() if game.active[p] else 0
		(_opp_ui[p]["fan"] as SeatFan).set_cards(count, back.texture, back.modulate)
		# A face-down card slides over to an opponent who just drew
		if _dealt_once:
			for i in clampi(count - _shown_counts[p], 0, 3):
				var cv := _add_card_view(null, false, _seat_center(_seat_of_player[p]), _pile_size)
				cv.scale = Vector2.ONE * 0.3
				cv.glide_from(draw_pos, 0.0, 1.0, 0.30, i * 0.07)
				get_tree().create_timer(0.30 + i * 0.07).timeout.connect(cv.queue_free)
		_shown_counts[p] = count


# On the local player's turn, playable cards glow and the rest step back.
func _refresh_play_hints() -> void:
	var my_turn: bool = (
		game.current_player == 0
		and not _is_over()
		and not game.awaiting_suit_choice
		and not game.awaiting_call
		and game.top_card() != null
	)
	var any_playable := false
	for cv in my_hand_views:
		var playable: bool = my_turn and (
			game.can_play(cv.card) if staged_chain.is_empty()
			else cv.card in staged_chain or _can_extend_chain(cv.card)
		)
		any_playable = any_playable or playable
		if not my_turn:
			cv.set_play_hint(CardView.PlayHint.NONE)
		else:
			cv.set_play_hint(CardView.PlayHint.PLAYABLE if playable else CardView.PlayHint.BLOCKED)

	var must_draw := my_turn and not any_playable
	if draw_pile_view != null:
		draw_pile_view.set_play_hint(CardView.PlayHint.PLAYABLE if must_draw else CardView.PlayHint.NONE)
	if _dock_draw_btn != null:
		if my_turn and game.pending_jump_rank != 0:
			_dock_draw_btn.text = "SKIP"
		elif my_turn and game.pending_penalty > 0:
			_dock_draw_btn.text = "DRAW %d" % game.pending_penalty
		else:
			_dock_draw_btn.text = "DRAW"
		UrbanTheme.apply_button_variant(_dock_draw_btn, "terracotta" if must_draw else "secondary", 24)
	_update_coach(my_turn, must_draw)


func _is_guided() -> bool:
	return setup.origin_mode == "guided"


# Explains a rule the first time it matters. A guided match explains everything again;
# other matches only what this player has never been told. Ranked stays quiet.
func _update_coach(my_turn: bool, must_draw: bool) -> void:
	if _coach == null or setup.is_ranked:
		return
	var prog := get_node("/root/Progression")
	if not my_turn or not input_enabled:
		_coach_told_this_turn = false
		_coach.dismiss()
		return
	if not _is_guided() and not prog.match_tips:
		return
	var tip := _pick_tip(must_draw, prog)
	if tip.is_empty() or tip["id"] == _coach.tip_id:
		return
	_coach_match_tips[tip["id"]] = true
	_coach_told_this_turn = true
	prog.mark_tip_seen(tip["id"])
	var top := _top_y + TOP_BAR_HEIGHT + 12.0
	_coach.show_tip(tip["id"], tip["title"], tip["body"], Rect2(MARGIN, top, SCREEN_SIZE.x - MARGIN * 2.0, 136.0))


func _wants_tip(id: String, prog: Node) -> bool:
	if _coach_match_tips.has(id):
		return false
	return _is_guided() or not (id in prog.seen_tips)


func _pick_tip(must_draw: bool, prog: Node) -> Dictionary:
	# What the player has to deal with right now
	var urgent: Array = []
	if game.pending_jump_rank != 0:
		var rank_name := "Jack" if game.pending_jump_rank == 11 else "King"
		urgent.append(["skip", "You are being skipped", "Answer with a %s to stay in, or tap Skip." % rank_name])
	elif game.pending_penalty > 0:
		urgent.append(["penalty", "Pick up %d" % game.pending_penalty, "Pass it on with a matching 2 or 3, cancel it with an Ace, or draw the cards."])
	elif game.call_rank != 0:
		urgent.append(["call", "An exact card was called", "Play the %s, or cancel the call with an Ace. Otherwise draw." % (game.rank_str(game.call_rank) + SUIT_SYMBOLS[game.call_suit])])
	elif game.awaiting_answer:
		urgent.append(["question", "Now answer your question", "Play a card of the same suit, but not a Jack or King. No answer? Draw one."])
	if _can_show_niko_kadi():
		urgent.append(["kadi", "Announce your last card", "Tap Niko Kadi first, then play. Without it your last card cannot win."])
	elif game.hands[0].size() == 1 and game.hands[0][0].is_plain() and not game.declared[0]:
		urgent.append(["not_announced", "Niko Kadi was not announced", "This card cannot win now. Draw, then announce when you are down to one card again."])
	for tip in urgent:
		if _wants_tip(tip[0], prog):
			return {"id": tip[0], "title": tip[1], "body": tip[2]}
	if not urgent.is_empty() or _coach_told_this_turn:
		return {}

	# One new thing per turn, starting with how to play a card at all
	var calm: Array = []
	if must_draw:
		calm.append(["draw", "Nothing fits", "No card matches the suit or number, so tap Draw. Your turn then ends."])
	else:
		calm.append(["match", "Your turn", "Tap a glowing card. It matches the suit or number of the card in the middle."])
		var playable: Array[Card] = []
		for card in game.hands[0]:
			if game.can_play(card):
				playable.append(card)
		for card in playable:
			var twins: Array = game.hands[0].filter(func(other: Card) -> bool: return other.rank == card.rank)
			if twins.size() > 1:
				calm.append(["chain", "You have a pair", "Tap both cards, then Play chain, to get rid of them in one turn."])
				break
		for card in playable:
			match card.rank:
				2, 3:
					calm.append(["pickup_card", "Your %d is a weapon" % card.rank, "Play it and the next player picks up %d cards." % card.rank])
				8, 12:
					calm.append(["question_card", "Queens and 8s are questions", "You must answer straight away with the same suit. Play one only if you can."])
				11:
					calm.append(["jack_card", "Your Jack skips", "The next player misses their turn, unless they answer with a Jack."])
				13:
					calm.append(["king_card", "Your King turns play around", "With two players it skips the other player, like a Jack."])
				14:
					calm.append(["ace_card", "Your Ace fits on anything", "It lets you choose the suit. Keep it if you can: it also cancels a pick-up."])
	for tip in calm:
		if _wants_tip(tip[0], prog):
			return {"id": tip[0], "title": tip[1], "body": tip[2]}
	return {}


func _clear_table() -> void:
	for child in get_children():
		if child is CardView:
			child.queue_free()
	my_hand_views.clear()
	draw_pile_view = null
	_top_view = null

func _place_my_hand(hand: Array, y_center: float) -> void:
	var count: int = hand.size()
	if count == 0:
		return

	var half_count: float = float(count - 1) * 0.5
	var max_deg: float = minf(half_count * 6.0, MAX_FAN_HALF_ANGLE) if count > 1 else 0.0
	var deg_per_card: float = (max_deg / half_count) if half_count > 0.0 else 0.0
	var max_rad: float = deg_to_rad(max_deg)

	var base_step := 112.0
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
		var pos := Vector2(SCREEN_SIZE.x * 0.5 + offset * step, y_center + absf(offset) * arch_step) + pivot_shift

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
		# On the hosting phone this is the real game, which still has to check the declaration
		if _lan_match_host == null:
			game.late_declare_player = -1  # no double send; the next snapshot is authoritative
		_send_remote_action("declare_late")
		_late_declare_open = false
		return
	game.declare_late(0)
	_play_sfx("niko_kadi", 0.02)
	_late_declare_open = false

func _maybe_start_bot() -> void:
	if _remote_mode:
		return
	if _bot_loop_running:
		# After a bot times out, the player can move before the loop wakes up
		_hand_over_turn_clock()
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
	return SEARCH_BOT.new()

func _on_bot_step() -> void:
	_hand_over_turn_clock()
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
	_queued_ace_choice = {}
	# The host only gives 3 seconds to answer a question, so there the Ace is played at once
	var can_hold := not (_remote_mode and game.awaiting_answer)
	if can_hold and _is_valid_play(typed_cards) and typed_cards[0].rank == 14 \
			and game.aces_left_to_choose(typed_cards.size()) > 0:
		_hold_aces(typed_cards, declare_flag)
		return true
	if _remote_mode:
		if not _is_valid_play(typed_cards):
			_show_action_feedback("That card play is not legal.")
			if not typed_cards.is_empty():
				_shake_card(typed_cards[0])
			return false
		_send_remote_play(typed_cards, declare_flag)
		return true

	if game.play_cards(0, typed_cards, declare_flag):
		_after_own_play(typed_cards)
		_update_suit_indicator()
		_update_ui_state()
		_check_game_over()

		if game.awaiting_answer and game.current_player == 0:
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

func _send_remote_play(cards: Array[Card], declare: bool) -> void:
	var remote_cards: Array[Dictionary] = []
	for card in cards:
		remote_cards.append({"rank": card.rank, "suit": card.suit})
	_cancel_jump_flow()
	_answer_timer_token += 1
	is_niko_kadi_declared = false
	staged_chain.clear()
	_refresh_staged_visuals()
	_play_sfx("card_play", 0.05)
	_send_remote_action("play_cards", {"cards": remote_cards, "declare": declare})

func _after_own_play(cards: Array[Card]) -> void:
	_play_sfx("card_play", 0.05)
	_cancel_jump_flow()
	_answer_timer_token += 1
	is_niko_kadi_declared = false
	for c in cards:
		_record_move_card(c)
	_last_recorded_top_card = game.top_card()
	_update_niko_kadi_button_style()
	_show_deal()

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
		if child is CardView and not child.is_queued_for_deletion() and child.card == card and child.face_up:
			var cv := child as CardView
			cv.settle()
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
		lobby_button.text = "Leave"
	match_finished.emit(result == 1)
	_refresh_end_progress()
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

	var card := UrbanTheme.make_glass_card("dark", 28, 30)
	card["panel"].custom_minimum_size = Vector2(640, 0)
	center.add_child(card["panel"])
	var vbox: VBoxContainer = card["vbox"]
	vbox.add_theme_constant_override("separation", 16)

	vbox.add_child(UrbanTheme.make_icon("trophy" if player_won else "cards", 96, UrbanTheme.GOLD_BRIGHT if player_won else UrbanTheme.IVORY_MUTED))
	var title := UrbanTheme.make_label("You won!" if player_won else "So close", 64, UrbanTheme.SURFACE_IVORY, "display")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var subtitle := UrbanTheme.make_label(_end_subtitle(player_won), 26, UrbanTheme.IVORY_MUTED, "body")
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(subtitle)

	if setup.is_ranked:
		_ranked_result_label = UrbanTheme.make_label("", 27, UrbanTheme.AMBER_TEXT, "ui")
		_ranked_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(_ranked_result_label)
		_update_ranked_result_label()

	var rewards := HBoxContainer.new()
	rewards.alignment = BoxContainer.ALIGNMENT_CENTER
	rewards.add_theme_constant_override("separation", 14)
	vbox.add_child(rewards)
	rewards.add_child(UrbanTheme.make_icon("coin", 40, UrbanTheme.GOLD_BRIGHT))
	_end_coins_label = UrbanTheme.make_label("", 40, UrbanTheme.SURFACE_IVORY, "condensed")
	rewards.add_child(_end_coins_label)
	var gap := Control.new()
	gap.custom_minimum_size.x = 26
	rewards.add_child(gap)
	rewards.add_child(UrbanTheme.make_label("XP", 30, UrbanTheme.GOLD_BRIGHT, "condensed"))
	_end_xp_label = UrbanTheme.make_label("", 40, UrbanTheme.SURFACE_IVORY, "condensed")
	rewards.add_child(_end_xp_label)
	_refresh_end_reward_labels()

	_end_progress_box = VBoxContainer.new()
	_end_progress_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_end_progress_box)

	_build_end_buttons(vbox)


func _end_subtitle(player_won: bool) -> String:
	if _is_guided():
		return "That's the whole game. Now try it against a real person." if player_won else "Everyone loses a few at first. The tips will be there again."
	if not game.active[0]:
		if game.out_reason[0] == GameState.OutReason.TIMEOUT:
			return "Your clock ran out."
		return "You went over %d cards." % game.mode.rules.max_hand
	if player_won:
		return "First to finish. Nicely played." if game.active.count(false) == 0 else "You outlasted the table."
	for player in range(1, setup.player_count):
		if game.winner == player + 1:
			return "%s finished first." % _seat_names[player]
	return "Another player finished first."


# The strongest button always leads to another match.
func _build_end_buttons(vbox: VBoxContainer) -> void:
	var is_friends := setup.origin_mode == "friends"
	if _is_wifi_match():
		# The lobby keeps its seats, so the same friends can start again at once
		_end_keep_connection = true
		_end_home_btn = _add_end_button(vbox, "Play again together", "gold", _leave_from_end_card)
		return
	if _is_guided():
		_end_new_opponent_btn = _add_end_button(vbox, "Play online", "gold", _on_new_opponent_pressed)
		_end_rematch_btn = _add_end_button(vbox, "Practise again", "secondary", _on_rematch_pressed)
	else:
		_end_rematch_btn = _add_end_button(vbox, "Rematch" if _remote_mode else "Play again", "gold", _on_rematch_pressed)
		if _remote_mode and not is_friends:
			_end_new_opponent_btn = _add_end_button(vbox, "New opponent", "secondary", _on_new_opponent_pressed)
	_end_home_btn = _add_end_button(vbox, "Leave table" if is_friends else "Done", "secondary", _leave_from_end_card)
	if not _no_rematch_reason.is_empty():
		_mark_rematch_unavailable(_no_rematch_reason)


func _add_end_button(vbox: VBoxContainer, text: String, variant: String, on_press: Callable) -> Button:
	var btn := UrbanTheme.make_button(text, variant, 84 if variant == "gold" else 72, 31 if variant == "gold" else 27, 26)
	btn.pressed.connect(on_press)
	vbox.add_child(btn)
	return btn


# Level and today's goals, read after the result has been banked.
func _refresh_end_progress() -> void:
	if _end_progress_box == null:
		return
	UrbanTheme.clear_old_children(_end_progress_box)
	var prog := get_node("/root/Progression")
	var xp_in := int(prog.season_xp) % int(prog.XP_PER_TIER)
	var level_lbl := UrbanTheme.make_label("Level %d. %d XP to the next" % [int(prog.season_level), int(prog.XP_PER_TIER) - xp_in], 24, UrbanTheme.IVORY_MUTED, "body")
	_end_progress_box.add_child(level_lbl)
	var bar := UrbanTheme.make_progress_bar(100.0 * xp_in / float(prog.XP_PER_TIER), UrbanTheme.GOLD_BRIGHT, 16)
	bar.add_theme_stylebox_override("background", UrbanTheme.make_panel_style(Color(1, 1, 1, 0.16), Color.TRANSPARENT, 8, 0, 0.0))
	_end_progress_box.add_child(bar)
	for goal in prog.daily_goals():
		if bool(goal["claimed"]):
			continue
		var ready := bool(goal["claimable"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_end_progress_box.add_child(row)
		row.add_child(UrbanTheme.make_icon("check" if ready else "cards", 28, UrbanTheme.GOLD_BRIGHT if ready else UrbanTheme.IVORY_MUTED))
		var lbl := UrbanTheme.make_label(str(goal["title"]), 24, UrbanTheme.SURFACE_IVORY if ready else UrbanTheme.IVORY_MUTED, "body")
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		row.add_child(UrbanTheme.make_label("+%d to collect" % int(goal["coins"]) if ready else "%d of %d" % [int(goal["done"]), int(goal["target"])], 24, UrbanTheme.AMBER_TEXT, "ui"))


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


func _is_valid_play(cards: Array[Card]) -> bool:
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
		_layout_dock_buttons()
	_refresh_play_hints()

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
	# Keys match Table.Seat
	const SEAT_COLORS := {
		0: Color("#E88542"),
		1: Color("#4F86BD"),
		2: Color("#CF4A54"),
		3: Color("#4E9A6B"),
	}

	var radius: float = 216.0
	var active_seat: int = -1
	var is_light_board: bool = true
	var _angle: float = PI * 0.5
	var _target_angle: float = PI * 0.5
	var _direction: int = 0
	var _phase: float = 0.0

	func set_turn_state(p_seat: int, p_angle: float, p_direction: int, delta: float, p_light: bool) -> void:
		if p_seat != -1:
			_target_angle = p_angle
		active_seat = p_seat
		_direction = p_direction
		_phase += delta
		is_light_board = p_light
		# Sweep round to the next player instead of jumping
		_angle = lerp_angle(_angle, _target_angle, 1.0 - exp(-delta * 9.0))
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var line := Color(0.17, 0.11, 0.06, 0.42) if is_light_board else Color(0.98, 0.92, 0.80, 0.26)

		draw_circle(center, radius, Color(0, 0, 0, 0.07 if is_light_board else 0.13))
		draw_arc(center, radius, 0.0, TAU, 96, line, 3.0, true)
		draw_arc(center, radius - 11.0, 0.0, TAU, 96, Color(line, line.a * 0.6), 1.5, true)

		# Arrows drift round the ring in the direction of play
		if _direction != 0:
			for i in 12:
				var a := TAU * i / 12.0 + _phase * 0.16 * _direction
				var tip := center + Vector2.from_angle(a) * (radius - 27.0)
				var forward := Vector2.from_angle(a + PI * 0.5 * _direction)
				var side := Vector2.from_angle(a)
				draw_polyline(PackedVector2Array([tip - forward * 9.0 + side * 8.0, tip, tip - forward * 9.0 - side * 8.0]), line, 3.0, true)

		if active_seat == -1:
			return
		var color: Color = SEAT_COLORS[active_seat]
		var pulse := 0.5 + 0.5 * sin(_phase * 4.5)
		var half := 0.62
		draw_arc(center, radius, _angle - half, _angle + half, 40, Color(color, 0.16 + 0.12 * pulse), 30.0, true)
		draw_arc(center, radius, _angle - half, _angle + half, 40, color.lightened(0.12), 9.0, true)
		# Pointer aimed at the player whose turn it is
		var out := Vector2.from_angle(_angle)
		var across := out.orthogonal()
		var base := center + out * (radius + 4.0)
		draw_colored_polygon(PackedVector2Array([base + across * 17.0, base + out * (17.0 + 3.0 * pulse), base - across * 17.0]), color.lightened(0.12))
