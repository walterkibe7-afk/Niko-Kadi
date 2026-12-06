class_name Table
extends Node2D

signal match_finished(player_won: bool)
signal rematch_requested
signal change_setup_requested
signal exit_to_dashboard_requested

# 720x1280 portrait viewport with enlarged tactile HUD & compass seats
const SCREEN_SIZE := Vector2(720.0, 1280.0)
const MARGIN := 36.0
const TOP_SAFE_Y := 78.0
const SIDE_MARGIN := 24.0
const SIDE_PANEL_SIZE := Vector2(150.0, 84.0)
const OPP_PFP_SIZE := Vector2(70.0, 70.0)
const OPP_JUMP_DECLARED_NOTICE := "Opponent declared Niko Kadi! Counter with a J/K, or you're skipped"

# Card sizes (250:350 = 1:1.4 aspect ratio)
const PLAYER_CARD_SIZE := Vector2(142.0, 199.0)
const PILE_CARD_SIZE := Vector2(132.0, 185.0)

# 5-slot last moves strip tucked safely below the Quit bar
const HISTORY_SLOT_SIZE := Vector2(72.0, 92.0)
const HISTORY_SLOT_GAP := 10.0
const HISTORY_CENTER_Y := 204.0
const MAX_RECENT_MOVES := 5

# Fan clamping
const MAX_FAN_HALF_ANGLE := 14.0

# Table coordinates (720x1280)
const DRAW_POS := Vector2(268.0, 560.0)
const DISCARD_POS := Vector2(452.0, 560.0)
const MY_HAND_POS := Vector2(360.0, 924.0)

const CARD_VIEW_SCENE := preload("res://scenes/card_view.tscn")
const SIMPLE_BOT := preload("res://scripts/bot/simple_bot.gd")
const SMART_BOT := preload("res://scripts/bot/smart_bot.gd")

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
var _my_declare_until_msec: int = 0
var _pulse_time: float = 0.0
var _clock_update_timer: float = 0.0
var _last_tick_second: int = -1

var input_enabled: bool = true
var my_hand_views: Array[CardView] = []
var draw_pile_view: CardView = null
var staged_chain: Array[Card] = []
var _chain_tick_button: Button = null

var _arena_theme: ArenaThemeData = null
var _deck_skin: DeckSkinData = null
var _frame_data: Dictionary = {}
var _effect_data: Dictionary = {}

const LanMatchHost := preload("res://scripts/net/LanMatchHost.gd")
enum Seat { BOTTOM, TOP, LEFT, RIGHT }
enum TableMode { SOLO_BOTS, LAN_HOST, LAN_GUEST }
var _table_mode: TableMode = TableMode.SOLO_BOTS
var _lan_host: LanMatchHost = null
var _guest_clock_ms: Array[int] = [0, 0]
var _guest_clock_running: int = -1
var _guest_clock_synced_at_ms: int = 0
var _guest_host_left: bool = false
var _guest_opponent_left_msg: String = ""

var _seat_of_player: Array[int] = []
var _opp_ui: Array[Dictionary] = []
var _bot_loop_running: bool = false

var _end_modal: PanelContainer = null
var _end_rematch_btn: Button = null
var _end_setup_btn: Button = null
var _end_lobby_btn: Button = null


func _net() -> Node:
	return get_node_or_null("/root/Net")


func _rotate_setup_for_local_guest(local_uid: String) -> void:
	var my_idx := setup.user_ids.find(local_uid)
	assert(my_idx != -1, "Local guest user_id missing from MatchSetup")
	if my_idx == 0:
		return
	var n := setup.player_count
	var ids: Array[String] = []
	var names: Array[String] = []
	var bots: Array[bool] = []
	for offset in n:
		var src := (my_idx + offset) % n
		ids.append(setup.user_ids[src])
		names.append(setup.display_names[src])
		bots.append(setup.is_bot[src])
	setup.user_ids = ids
	setup.display_names = names
	setup.is_bot = bots


func _ready() -> void:
	setup = RoomSession.setup
	assert(setup != null, "RoomSession.setup must be set before the table opens")
	RoomSession.remember_setup(setup)
	RoomSession.setup = null  # consumed, so a stale setup can never be reused

	var net := _net()
	if net != null and net.is_network_active():
		assert(setup.player_count == 2, "Only 2-player LAN matches are supported in this phase")
		for p in setup.player_count:
			assert(not setup.is_bot[p], "2-human LAN match cannot contain bots")
		if net.is_host():
			_table_mode = TableMode.LAN_HOST
		elif net.is_client():
			_table_mode = TableMode.LAN_GUEST
			_rotate_setup_for_local_guest(net.local_network_user_id)
		else:
			assert(false, "Network is active but neither host nor client")
	else:
		for p in range(1, setup.player_count):
			assert(setup.is_bot[p], "Offline match requires bots in seats 1..N-1")
		_table_mode = TableMode.SOLO_BOTS

	var prog := get_node("/root/Progression")
	_arena_theme = CosmeticsCatalog.get_arena(str(prog.selected_arena_id))
	_deck_skin = CosmeticsCatalog.get_deck(str(prog.selected_deck_id))
	_frame_data = CosmeticsCatalog.get_frame(str(prog.selected_frame_id))
	_effect_data = CosmeticsCatalog.get_table_effect(str(prog.selected_effect_id))
	_apply_arena_theme(_arena_theme)

	_apply_cream_layout()
	_build_move_history_strip()
	_build_call_picker()
	_build_direction_label()
	_build_chain_tick_button()

	var mode := ModeCatalog.create(setup.mode_id, setup.player_count)
	_seat_of_player = _seats_for(setup.player_count)

	if _table_mode == TableMode.LAN_HOST:
		var guest_peer_id: int = net.peer_id_for_user(setup.user_ids[1])
		_lan_host = LanMatchHost.new(mode, setup.player_count, {1: 0, guest_peer_id: 1}, Time.get_ticks_msec())
		game = _lan_host.game
		clock = _lan_host.clock
		net.match_action_received.connect(_on_match_action_received)
		net.peer_left_match.connect(_on_peer_left_match)
	elif _table_mode == TableMode.LAN_GUEST:
		game = GameState.new(mode, setup.player_count)
		clock = null
		_guest_clock_ms = [mode.rules.clock_ms, mode.rules.clock_ms]
		_guest_clock_running = -1
		_guest_clock_synced_at_ms = Time.get_ticks_msec()
		net.match_snapshot_received.connect(_on_match_snapshot_received)
		net.opponent_left.connect(_on_guest_opponent_left)
		net.network_error.connect(_on_guest_network_error)
	else:
		game = GameState.new(mode, setup.player_count)
		clock = ChessClock.new(setup.player_count, mode.rules.clock_ms)
		game.start_game()

	game.player_eliminated.connect(_on_player_eliminated)
	_build_opponent_ui()

	_update_player_names()
	_update_avatars()

	if _table_mode == TableMode.LAN_GUEST:
		_update_hand_count_labels()
		_update_niko_kadi_button_style()
		_update_suit_picker_niko_style()
		_update_move_history_ui()
		_update_suit_indicator()
		_update_ui_state()
	else:
		var initial_top: Card = game.top_card()
		if initial_top != null:
			_record_move_card(initial_top)
			_last_recorded_top_card = initial_top
		_update_hand_count_labels()
		_update_niko_kadi_button_style()
		_update_suit_picker_niko_style()
		_update_move_history_ui()
		_show_deal()
		_play_sfx("card_shuffle")
		_update_suit_indicator()
		_update_ui_state()
		if _table_mode == TableMode.SOLO_BOTS:
			_start_turn_clock(0)
			_maybe_start_bot()
		else:
			_broadcast_lan_snapshots()
			net.ping_peers()


func _exit_tree() -> void:
	var net := _net()
	if net == null:
		return
	if net.match_action_received.is_connected(_on_match_action_received):
		net.match_action_received.disconnect(_on_match_action_received)
	if net.peer_left_match.is_connected(_on_peer_left_match):
		net.peer_left_match.disconnect(_on_peer_left_match)
	if net.match_snapshot_received.is_connected(_on_match_snapshot_received):
		net.match_snapshot_received.disconnect(_on_match_snapshot_received)
	if net.opponent_left.is_connected(_on_guest_opponent_left):
		net.opponent_left.disconnect(_on_guest_opponent_left)
	if net.network_error.is_connected(_on_guest_network_error):
		net.network_error.disconnect(_on_guest_network_error)


func _play_sfx(cue_id: String) -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.play_sfx(cue_id)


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
	opp_area.position = Vector2.ZERO
	center_area.position = Vector2.ZERO
	my_area.position = Vector2.ZERO
	bottom_controls.position = Vector2.ZERO

	# Top Bar: Enlarged Quit Button tucked safely below notch
	lobby_button.position = Vector2(MARGIN, TOP_SAFE_Y)
	lobby_button.size = Vector2(162.0, 62.0)
	lobby_button.text = "‹ Quit"
	lobby_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_button.add_theme_font_override("font", UrbanTheme.font_ui())
	lobby_button.add_theme_font_size_override("font_size", 24)
	UrbanTheme.apply_button_variant(lobby_button, "secondary", 22)

	# Circular Suit Badge (larger for at-a-glance readability)
	suit_indicator_panel.position = Vector2(325.0, 668.0)
	suit_indicator_panel.size = Vector2(70.0, 70.0)
	_style_panel(suit_indicator_panel, UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 2, 35)
	suit_indicator_label.position = Vector2.ZERO
	suit_indicator_label.size = suit_indicator_panel.size
	suit_indicator_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	suit_indicator_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	suit_indicator_label.add_theme_font_size_override("font_size", 38)

	# Restyle Draw & Discard Slot Outlines in Warm Espresso Ink
	if draw_pile_slot != null:
		_style_panel(draw_pile_slot, Color(UrbanTheme.BG_INSET, 0.55), Color(UrbanTheme.INK_ESPRESSO, 0.35), 2, 14)
	if discard_slot != null:
		_style_panel(discard_slot, Color(UrbanTheme.BG_INSET, 0.55), Color(UrbanTheme.INK_ESPRESSO, 0.35), 2, 14)

	# Bottom Dock (y: 1144..1228) - enlarged player capsule + NIKO KADI button
	my_panel.position = Vector2(MARGIN, 1144.0)
	my_panel.size = Vector2(276.0, 84.0)
	_style_panel(my_panel, UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 2, 18)

	var frame_border: Color = _frame_data.get("border_color", UrbanTheme.INK_ESPRESSO)
	var frame_bg: Color = _frame_data.get("bg_color", UrbanTheme.BG_INSET)
	my_avatar.position = Vector2(12.0, 16.0)
	my_avatar.size = Vector2(52.0, 52.0)
	_style_panel(my_avatar, frame_bg, frame_border, 3, 26)
	my_avatar_label.position = Vector2.ZERO
	my_avatar_label.size = my_avatar.size
	my_avatar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	my_avatar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_avatar_label.add_theme_font_size_override("font_size", 24)
	my_avatar_label.add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD)

	my_name_label.position = Vector2(74.0, 10.0)
	my_name_label.size = Vector2(190.0, 30.0)
	my_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	my_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_name_label.clip_text = true
	my_name_label.add_theme_font_override("font", UrbanTheme.font_ui())
	my_name_label.add_theme_font_size_override("font_size", 22)
	my_name_label.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)

	my_count_label.position = Vector2(74.0, 44.0)
	my_count_label.size = Vector2(76.0, 28.0)
	my_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	my_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_count_label.add_theme_font_override("font", UrbanTheme.font_condensed())
	my_count_label.add_theme_font_size_override("font_size", 21)

	_add_capsule_divider(my_panel, Vector2(154.0, 48.0), 20.0, Color(UrbanTheme.INK_ESPRESSO, 0.22))

	my_clock_label.position = Vector2(166.0, 44.0)
	my_clock_label.size = Vector2(102.0, 28.0)
	my_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	my_clock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_clock_label.add_theme_font_override("font", UrbanTheme.font_condensed())
	my_clock_label.add_theme_font_size_override("font_size", 22)

	var effect_tint: Color = _effect_data.get("tint", UrbanTheme.ACCENT_OXBLOOD)
	my_turn_indicator.position = Vector2.ZERO
	my_turn_indicator.size = my_panel.size
	my_turn_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(my_turn_indicator, Color(0, 0, 0, 0), effect_tint if effect_tint != UrbanTheme.INK_ESPRESSO else UrbanTheme.ACCENT_OXBLOOD, 4, 18)

	my_penalty_badge.position = Vector2(150.0, -30.0)
	my_penalty_badge.size = Vector2(126.0, 26.0)
	my_penalty_badge.add_theme_font_size_override("font_size", 20)

	# Tactile Enlarged NIKO KADI CTA
	niko_kadi_button.position = Vector2(444.0, 1144.0)
	niko_kadi_button.size = Vector2(240.0, 84.0)
	niko_kadi_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	niko_kadi_button.add_theme_font_override("font", UrbanTheme.font_ui())
	niko_kadi_button.add_theme_font_size_override("font_size", 25)

	# Restyle Declaration Banners in Cream / Oxblood / Terracotta
	for banner in [opponent_banner, player_banner]:
		if banner != null:
			banner.position = Vector2(220.0, TOP_SAFE_Y + 4.0)
			banner.size = Vector2(464.0, 54.0)
			var is_opp: bool = banner == opponent_banner
			_style_panel(banner, UrbanTheme.ACCENT_OXBLOOD_BRIGHT if is_opp else UrbanTheme.ACCENT_TERRACOTTA, UrbanTheme.INK_ESPRESSO, 2, 18)
			var blbl := banner.get_node_or_null("Label") as Label
			if blbl != null:
				blbl.position = Vector2.ZERO
				blbl.size = banner.size
				blbl.text = "OPPONENT CALLED NIKO KADI!" if is_opp else "NIKO KADI DECLARED!"
				blbl.add_theme_font_override("font", UrbanTheme.font_ui())
				blbl.add_theme_font_size_override("font_size", 22)
				blbl.add_theme_color_override("font_color", UrbanTheme.SURFACE_IVORY)

	_style_suit_picker_cream()

	_fit_fullscreen_layers()
	if not get_viewport().size_changed.is_connected(_fit_fullscreen_layers):
		get_viewport().size_changed.connect(_fit_fullscreen_layers)


func _style_suit_picker_cream() -> void:
	if suit_picker_overlay != null:
		suit_picker_overlay.color = Color(0.102, 0.086, 0.071, 0.64)
	if suit_picker_bg != null:
		suit_picker_bg.position = Vector2(80.0, 380.0)
		suit_picker_bg.size = Vector2(560.0, 460.0)
		_style_panel(suit_picker_bg, UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 2, 24)
		if suit_picker_bg.get_node_or_null("CreamTitle") == null:
			var t := UrbanTheme.make_label("CHOOSE NEXT SUIT", 30, UrbanTheme.INK_ESPRESSO, "display")
			t.name = "CreamTitle"
			t.position = Vector2(0.0, 20.0)
			t.size = Vector2(560.0, 48.0)
			t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			suit_picker_bg.add_child(t)

	var positions := [
		Vector2(126.0, 464.0),
		Vector2(374.0, 464.0),
		Vector2(126.0, 594.0),
		Vector2(374.0, 594.0),
	]
	for s in range(mini(suit_buttons.size(), 4)):
		var b := suit_buttons[s]
		b.text = SUIT_SYMBOLS[s]
		b.position = positions[s]
		b.size = Vector2(220.0, 112.0)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", UrbanTheme.font_ui())
		b.add_theme_font_size_override("font_size", 56)
		UrbanTheme.apply_button_variant(b, "secondary", 22)
		var is_red := s == 0 or s == 1
		var col := UrbanTheme.ACCENT_OXBLOOD if is_red else UrbanTheme.INK_ESPRESSO
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_hover_color", col)
		b.add_theme_color_override("font_pressed_color", col)

	if suit_picker_niko_button != null:
		suit_picker_niko_button.position = Vector2(126.0, 730.0)
		suit_picker_niko_button.size = Vector2(468.0, 68.0)
		suit_picker_niko_button.focus_mode = Control.FOCUS_NONE
		suit_picker_niko_button.add_theme_font_override("font", UrbanTheme.font_ui())
		suit_picker_niko_button.add_theme_font_size_override("font_size", 24)


func _fit_fullscreen_layers() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var vp_size := vp.get_visible_rect().size
	var full_size := Vector2(maxf(SCREEN_SIZE.x, vp_size.x), maxf(SCREEN_SIZE.y, vp_size.y))
	for layer in [background, felt_texture, vignette, suit_picker_overlay, call_picker_overlay]:
		if layer != null:
			layer.position = Vector2.ZERO
			layer.size = full_size

	if game_over_label != null:
		game_over_label.visible = false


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
		rank_lbl.add_theme_font_override("font", UrbanTheme.font_condensed())
		rank_lbl.add_theme_font_size_override("font_size", 28)
		rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(rank_lbl)

		var suit_lbl := Label.new()
		suit_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		suit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		suit_lbl.add_theme_font_size_override("font_size", 28)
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
			_style_panel(panel, UrbanTheme.BG_INSET, Color(UrbanTheme.INK_ESPRESSO, 0.16), 1, 12)
			rank_lbl.text = ""
			suit_lbl.text = ""
			continue

		var move: Dictionary = _recent_moves[i]
		var is_latest: bool = (i == count - 1)
		panel.modulate = Color(1.0, 1.0, 1.0, 1.0 if is_latest else (0.62 + float(i) * 0.09))
		_style_panel(panel, UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO if is_latest else Color(UrbanTheme.INK_ESPRESSO, 0.28), 2 if is_latest else 1, 12)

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


func _apply_arena_theme(theme: ArenaThemeData) -> void:
	if not theme:
		return
	var cream_bg := UrbanTheme.BG_DIRTY_CREAM
	if background != null:
		background.modulate = cream_bg if theme.id == "emerald_lounge" else theme.primary_tint
	if felt_texture != null:
		felt_texture.modulate = cream_bg if theme.id == "emerald_lounge" else theme.primary_tint
	if vignette != null:
		vignette.color = Color(0.102, 0.086, 0.071, 0.14) if theme.id == "emerald_lounge" else theme.vignette_color


func _update_player_names() -> void:
	my_name_label.text = setup.display_names[0]
	for p in range(1, setup.player_count):
		_opp_ui[p]["name"].text = setup.display_names[p]


func _update_avatars() -> void:
	var prog := get_node_or_null("/root/Progression")
	my_avatar_label.text = UrbanTheme.get_avatar_glyph(str(prog.avatar_id)) if prog != null else "♥"


func _update_hand_count_labels() -> void:
	var limit: int = game.mode.rules.max_hand
	var warning := UrbanTheme.ACCENT_OXBLOOD
	var normal := UrbanTheme.INK_UMBER
	for p in game.player_count:
		var label: Label = my_count_label if p == 0 else _opp_ui[p]["count"]
		if not game.active[p]:
			label.text = "OUT"
			continue
		var n: int = game.hands[p].size()
		label.text = "%d/%d" % [n, limit]
		label.add_theme_color_override("font_color", warning if n >= limit - 1 else normal)


func _update_niko_kadi_button_style() -> void:
	var standby := not _can_show_niko_kadi() and not _late_declare_open
	niko_kadi_button.visible = not _is_over()
	niko_kadi_button.disabled = standby

	if is_niko_kadi_declared or _late_declare_open:
		niko_kadi_button.text = "NIKO KADI!"
		UrbanTheme.apply_button_variant(niko_kadi_button, "oxblood", 24)
	elif not standby:
		niko_kadi_button.text = "NIKO KADI"
		UrbanTheme.apply_button_variant(niko_kadi_button, "terracotta", 24)
	else:
		niko_kadi_button.text = "NIKO KADI"
		UrbanTheme.apply_button_variant(niko_kadi_button, "ghost", 24)


func _update_suit_picker_niko_style() -> void:
	if suit_picker_niko_button == null:
		return
	suit_picker_niko_button.text = "Niko Kadi: ON" if is_suit_picker_niko else "Niko Kadi: OFF"
	UrbanTheme.apply_button_variant(suit_picker_niko_button, "oxblood" if is_suit_picker_niko else "secondary", 20)


func _process(delta: float) -> void:
	if _table_mode == TableMode.LAN_HOST and not _is_over():
		if _lan_host.tick(Time.get_ticks_msec()):
			_on_host_state_changed()

	var opp_declared := _any_opponent_declared()
	if opp_declared and not _opp_declare_seen:
		_opp_declare_seen = true
		_opp_declare_until_msec = Time.get_ticks_msec() + 2500
		_play_sfx("niko_kadi")
	elif not opp_declared:
		_opp_declare_seen = false

	var my_declared := game.has_declared(0)
	if my_declared and not _my_declare_seen:
		_my_declare_seen = true
		_my_declare_until_msec = Time.get_ticks_msec() + 2500
	elif not my_declared:
		_my_declare_seen = false

	_update_declaration_banner()
	if _table_mode == TableMode.SOLO_BOTS:
		_check_jump_state()
		_check_clock_flag()
	_update_clock_display()
	_update_turn_indicators()
	_update_penalty_badges()

	_pulse_time += delta
	var wave := 0.5 + 0.5 * sin(_pulse_time * 8.0)
	for banner in [opponent_banner, player_banner]:
		if banner != null and banner.visible:
			banner.modulate = Color(1, 1, 1, 0.82 + 0.18 * wave)

	_clock_update_timer += delta
	if _clock_update_timer >= 2.0:
		_clock_update_timer = 0.0
		_send_ping()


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
		if _chain_tick_button != null:
			_chain_tick_button.visible = false
		_update_declaration_banner()
		return

	if _late_declare_open:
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
	_update_chain_tick_button()


func _format_ms(ms: int) -> String:
	if ms < 0:
		ms = 0
	var total_seconds: int = ms / 1000
	var minutes: int = total_seconds / 60
	var seconds: int = total_seconds % 60
	return "%02d:%02d" % [minutes, seconds]


func _update_clock_display() -> void:
	var now: int = Time.get_ticks_msec()
	var running: int = -1
	if _table_mode == TableMode.LAN_GUEST:
		running = _guest_clock_running
	elif clock != null:
		running = clock.running_player
	else:
		return

	for p in game.player_count:
		var label: Label = my_clock_label if p == 0 else _opp_ui[p]["clock"]
		var left_ms: int = 0
		if _table_mode == TableMode.LAN_GUEST:
			left_ms = _guest_clock_ms[p]
			if p == running and not _is_over():
				left_ms -= (now - _guest_clock_synced_at_ms)
		else:
			left_ms = clock.time_left(p, now)
		label.text = _format_ms(left_ms)
		label.add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD if p == running else UrbanTheme.INK_ESPRESSO)
		if p == 0 and p == running and not _is_over() and left_ms > 0 and left_ms <= 15000:
			var sec_bucket: int = int(left_ms / 1000)
			if sec_bucket != _last_tick_second:
				_last_tick_second = sec_bucket
				_play_sfx("clock_tick")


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
	if not clock or _is_over():
		return
	var flagged: int = clock.flagged_player(Time.get_ticks_msec())
	if flagged == -1:
		return
	_stop_turn_clock(flagged)
	staged_chain.clear()
	_update_chain_tick_button()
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
	if _table_mode == TableMode.LAN_HOST and not _is_over():
		var net := _net()
		net.ping_peers()
		_broadcast_lan_snapshots()


func _start_turn_clock(player: int) -> void:
	if clock and clock.running_player == -1:
		clock.start(player, Time.get_ticks_msec())


func _stop_turn_clock(_player: int) -> void:
	if clock and clock.running_player != -1:
		clock.stop(Time.get_ticks_msec(), 0)


func _check_jump_state() -> void:
	if _table_mode != TableMode.SOLO_BOTS:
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
	if _table_mode == TableMode.LAN_HOST:
		_lan_host.handle_action(1, "accept_jump", {}, Time.get_ticks_msec(), 0)
		_play_sfx("ui_click")
		_on_host_state_changed()
		return
	if _table_mode == TableMode.LAN_GUEST:
		_net().send_match_action("accept_jump", {})
		_play_sfx("ui_click")
		return
	_stop_turn_clock(0)
	if not game.accept_jump(0):
		return
	_play_sfx("ui_click")
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()
	_maybe_start_bot()


func _on_niko_kadi_toggled() -> void:
	if not input_enabled or not _can_show_niko_kadi():
		return
	if game.hands[0].size() == 1:
		if _table_mode == TableMode.LAN_HOST:
			_lan_host.handle_action(1, "declare_now", {}, Time.get_ticks_msec(), 0)
			_play_sfx("niko_kadi")
			_on_host_state_changed()
			return
		if _table_mode == TableMode.LAN_GUEST:
			_net().send_match_action("declare_now", {})
			_play_sfx("niko_kadi")
			return
		game.declare_now(0)
		_play_sfx("niko_kadi")
		_update_ui_state()
		return
	is_niko_kadi_declared = not is_niko_kadi_declared
	_play_sfx("niko_kadi" if is_niko_kadi_declared else "ui_click")
	_update_niko_kadi_button_style()


func _on_suit_picker_niko_toggled() -> void:
	if not input_enabled or game.current_player != 0 or game.hands[0].size() != 1:
		return
	is_suit_picker_niko = not is_suit_picker_niko
	_play_sfx("niko_kadi" if is_suit_picker_niko else "ui_click")
	_update_suit_picker_niko_style()


func _update_suit_indicator() -> void:
	var s: int = clampi(game.current_suit, 0, 3)
	if game.call_rank != 0:
		assert(game.call_suit == game.current_suit, "Active call suit must match the suit in play")
		suit_indicator_label.text = game.rank_str(game.call_rank) + SUIT_SYMBOLS[s]
		suit_indicator_label.add_theme_font_size_override("font_size", 26)
	else:
		suit_indicator_label.text = SUIT_SYMBOLS[s]
		suit_indicator_label.add_theme_font_size_override("font_size", 38)
	suit_indicator_label.add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD if (s == 0 or s == 1) else UrbanTheme.INK_ESPRESSO)
	_direction_label.visible = game.player_count > 2
	_direction_label.text = "CW" if game.direction == 1 else "CCW"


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
	var declare: bool = is_suit_picker_niko
	if declare:
		assert(game.hands[0].size() == 1, "Suit-picker declaration requires exactly one card")
	if _table_mode == TableMode.LAN_HOST:
		_lan_host.handle_action(1, "choose_suit", {"suit": suit, "declare": declare}, Time.get_ticks_msec(), 0)
	elif _table_mode == TableMode.LAN_GUEST:
		_net().send_match_action("choose_suit", {"suit": suit, "declare": declare})
	else:
		_stop_turn_clock(0)
		if not game.choose_suit(0, suit, declare):
			return
	_play_sfx("niko_kadi" if declare else "suit_pick")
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

	if _table_mode == TableMode.LAN_HOST:
		_on_host_state_changed()
		return
	if _table_mode == TableMode.LAN_GUEST:
		return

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
	call_picker_overlay.size = SCREEN_SIZE
	call_picker_overlay.color = Color(0.102, 0.086, 0.071, 0.64)
	call_picker_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	call_picker_overlay.z_index = 100
	call_picker_overlay.visible = false
	add_child(call_picker_overlay)

	var panel := Panel.new()
	panel.name = "CallPickerBG"
	panel.position = Vector2(44.0, 320.0)
	panel.size = Vector2(632.0, 620.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(panel, UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 2, 24)
	call_picker_overlay.add_child(panel)

	var title := Label.new()
	title.text = "CALL AN EXACT CARD"
	title.position = Vector2(0.0, 20.0)
	title.size = Vector2(632.0, 48.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UrbanTheme.font_display())
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(title)

	for rank in range(2, 14):
		var idx := rank - 2
		var col := idx % 4
		var row := floori(idx / 4.0)
		var btn := _make_call_button(_rank_to_text(rank), Vector2(128.0, 68.0))
		btn.position = Vector2(36.0 + col * 144.0, 84.0 + row * 82.0)
		panel.add_child(btn)
		_call_rank_buttons.append(btn)

	for s in 4:
		var btn := _make_call_button(SUIT_SYMBOLS[s], Vector2(128.0, 76.0))
		btn.position = Vector2(36.0 + s * 144.0, 340.0)
		btn.add_theme_font_size_override("font_size", 40)
		panel.add_child(btn)
		_call_suit_buttons.append(btn)

	_call_niko_button = _make_call_button("Niko Kadi: OFF", Vector2(560.0, 64.0))
	_call_niko_button.position = Vector2(36.0, 438.0)
	panel.add_child(_call_niko_button)

	_call_confirm_button = _make_call_button("CALL IT", Vector2(560.0, 68.0))
	_call_confirm_button.position = Vector2(36.0, 520.0)
	panel.add_child(_call_confirm_button)


func _make_call_button(text: String, btn_size: Vector2) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size = btn_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_theme_font_override("font", UrbanTheme.font_ui())
	btn.add_theme_font_size_override("font_size", 28)
	return btn


func _build_direction_label() -> void:
	assert(_direction_label == null, "Direction label already built")
	_direction_label = Label.new()
	_direction_label.position = Vector2(404.0, 675.0)
	_direction_label.size = Vector2(84.0, 56.0)
	_direction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_direction_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_direction_label.add_theme_font_override("font", UrbanTheme.font_condensed())
	_direction_label.add_theme_font_size_override("font_size", 25)
	_direction_label.add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD)
	_direction_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_area.add_child(_direction_label)


func _seats_for(count: int) -> Array[int]:
	var seats: Array[int] = []
	match count:
		2:
			seats.assign([Seat.BOTTOM, Seat.TOP])
		3:
			seats.assign([Seat.BOTTOM, Seat.LEFT, Seat.RIGHT])
		4:
			seats.assign([Seat.BOTTOM, Seat.LEFT, Seat.TOP, Seat.RIGHT])
		_:
			assert(false, "unsupported player count")
	return seats


func _build_opponent_ui() -> void:
	_opp_ui.clear()
	_opp_ui.append({})
	opp_panel.visible = false
	for p in range(1, game.player_count):
		match _seat_of_player[p]:
			Seat.TOP:
				var nx: float = (SCREEN_SIZE.x - SIDE_PANEL_SIZE.x) * 0.5
				_opp_ui.append(_make_seat_tile(Vector2(nx, 258.0)))
			Seat.LEFT:
				_opp_ui.append(_make_seat_tile(Vector2(SIDE_MARGIN, 492.0)))
			Seat.RIGHT:
				var rx: float = SCREEN_SIZE.x - SIDE_MARGIN - SIDE_PANEL_SIZE.x
				_opp_ui.append(_make_seat_tile(Vector2(rx, 492.0)))
			_:
				assert(false, "bad seat")


func _make_panel_label(parent: Control, pos: Vector2, label_size: Vector2, font_size: int, font_res: Font = null) -> Label:
	var lbl := Label.new()
	lbl.position = pos
	lbl.size = label_size
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.add_theme_font_override("font", font_res if font_res != null else UrbanTheme.font_ui())
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl


func _make_seat_tile(pos: Vector2) -> Dictionary:
	var holder := Control.new()
	holder.position = pos
	holder.size = Vector2(SIDE_PANEL_SIZE.x, SIDE_PANEL_SIZE.y + 84.0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	opp_area.add_child(holder)

	var pfp := Panel.new()
	pfp.position = Vector2((SIDE_PANEL_SIZE.x - OPP_PFP_SIZE.x) * 0.5, 0.0)
	pfp.size = OPP_PFP_SIZE
	pfp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(pfp, UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 2, 18)
	holder.add_child(pfp)

	var pfp_glyph := _make_panel_label(pfp, Vector2.ZERO, OPP_PFP_SIZE, 28)
	pfp_glyph.text = "♠"
	pfp_glyph.add_theme_color_override("font_color", UrbanTheme.INK_MUTED)

	var panel := Panel.new()
	panel.position = Vector2(0.0, OPP_PFP_SIZE.y + 8.0)
	panel.size = SIDE_PANEL_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(panel, UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 2, 16)
	holder.add_child(panel)

	var name_lbl := _make_panel_label(panel, Vector2(4.0, 4.0), Vector2(SIDE_PANEL_SIZE.x - 8.0, 26.0), 19)
	var count_lbl := _make_panel_label(panel, Vector2(0.0, 30.0), Vector2(SIDE_PANEL_SIZE.x, 24.0), 19, UrbanTheme.font_condensed())
	var clock_lbl := _make_panel_label(panel, Vector2(0.0, 54.0), Vector2(SIDE_PANEL_SIZE.x, 26.0), 21, UrbanTheme.font_condensed())

	var effect_tint: Color = _effect_data.get("tint", UrbanTheme.ACCENT_OXBLOOD)
	var turn := Panel.new()
	turn.size = SIDE_PANEL_SIZE
	turn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_panel(turn, Color(0, 0, 0, 0), effect_tint if effect_tint != UrbanTheme.INK_ESPRESSO else UrbanTheme.ACCENT_OXBLOOD, 4, 16)
	panel.add_child(turn)

	var badge := _make_panel_label(panel, Vector2(0.0, SIDE_PANEL_SIZE.y + 4.0), Vector2(SIDE_PANEL_SIZE.x, 24.0), 20, UrbanTheme.font_condensed())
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

	var ready := _call_selected_rank != 0 and _call_selected_suit != -1
	_call_confirm_button.disabled = not ready
	UrbanTheme.apply_button_variant(_call_confirm_button, "terracotta" if ready else "ghost", 22)


func _handle_call_picker_click(click_pos: Vector2) -> void:
	for i in _call_rank_buttons.size():
		if _call_rank_buttons[i].get_global_rect().has_point(click_pos):
			_call_selected_rank = i + 2
			_play_sfx("ui_click")
			_refresh_call_picker()
			return
	for s in 4:
		if _call_suit_buttons[s].get_global_rect().has_point(click_pos):
			_call_selected_suit = s
			_play_sfx("ui_click")
			_refresh_call_picker()
			return
	if _call_niko_button.visible and _call_niko_button.get_global_rect().has_point(click_pos):
		is_call_picker_niko = not is_call_picker_niko
		_play_sfx("niko_kadi" if is_call_picker_niko else "ui_click")
		_refresh_call_picker()
		return
	if not _call_confirm_button.disabled and _call_confirm_button.get_global_rect().has_point(click_pos):
		_on_call_confirmed()


func _on_call_confirmed() -> void:
	assert(_call_selected_rank >= 2 and _call_selected_rank <= 13, "No rank selected")
	assert(_call_selected_suit >= 0 and _call_selected_suit <= 3, "No suit selected")
	var declare_flag := is_call_picker_niko
	if _table_mode == TableMode.LAN_HOST:
		_lan_host.handle_action(1, "choose_call", {"rank": _call_selected_rank, "suit": _call_selected_suit, "declare": declare_flag}, Time.get_ticks_msec(), 0)
		_play_sfx("niko_kadi" if declare_flag else "suit_pick")
		call_picker_overlay.visible = false
		is_call_picker_niko = false
		_on_host_state_changed()
		return
	if _table_mode == TableMode.LAN_GUEST:
		_net().send_match_action("choose_call", {"rank": _call_selected_rank, "suit": _call_selected_suit, "declare": declare_flag})
		_play_sfx("niko_kadi" if declare_flag else "suit_pick")
		call_picker_overlay.visible = false
		is_call_picker_niko = false
		return
	var ok := game.choose_call(0, _call_selected_rank, _call_selected_suit, declare_flag)
	assert(ok, "choose_call was rejected")
	_play_sfx("niko_kadi" if declare_flag else "suit_pick")
	_stop_turn_clock(0)
	call_picker_overlay.visible = false
	is_call_picker_niko = false
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()
	_maybe_start_bot()


func _check_forced_pickup() -> void:
	if _table_mode != TableMode.SOLO_BOTS:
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
		if input_enabled and game != null and game.current_player == 0 and not my_hand_views.is_empty():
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

	if _end_modal != null and _end_modal.visible:
		return

	var click_pos: Vector2 = get_canvas_transform().affine_inverse() * event.position

	if lobby_button != null and lobby_button.get_global_rect().has_point(click_pos):
		_play_sfx("ui_back")
		get_viewport().set_input_as_handled()
		exit_to_dashboard_requested.emit()
		return

	if _late_declare_open and niko_kadi_button.get_global_rect().has_point(click_pos):
		_take_late_declaration()
		return

	if not input_enabled or game.current_player != 0 or _is_over():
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

	if _chain_tick_button != null and _chain_tick_button.visible and _chain_tick_button.get_global_rect().has_point(click_pos):
		_commit_staged_chain()
		return

	for i in range(my_hand_views.size() - 1, -1, -1):
		var cv := my_hand_views[i]
		if cv.contains_global_point(click_pos):
			_on_card_clicked(cv.card)
			return

	if draw_pile_view != null and draw_pile_view.contains_global_point(click_pos):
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
		draw_pile_slot.position = DRAW_POS - PILE_CARD_SIZE * 0.5
		draw_pile_slot.size = PILE_CARD_SIZE
	if discard_slot != null:
		discard_slot.position = DISCARD_POS - PILE_CARD_SIZE * 0.5
		discard_slot.size = PILE_CARD_SIZE

	var deck_size: int = game.draw_pile.cards.size()
	var stack_depth: int = mini(deck_size, 3)
	for s in range(stack_depth - 1, 0, -1):
		var offset := Vector2(-s * 2.5, -s * 2.5)
		var stack_cv := _add_card_view(null, false, DRAW_POS + offset, PILE_CARD_SIZE)
		stack_cv.rotation_degrees = -4.0
		stack_cv.modulate = Color(0.84, 0.84, 0.84, 0.95)

	draw_pile_view = _add_card_view(null, false, DRAW_POS, PILE_CARD_SIZE)
	draw_pile_view.rotation_degrees = -4.0

	if game.top_card() != null:
		var top_cv := _add_card_view(game.top_card(), true, DISCARD_POS, PILE_CARD_SIZE)
		top_cv.rotation_degrees = 5.0

	_place_my_hand(game.hands[0], MY_HAND_POS.y)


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

	var base_step := 62.0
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
		cv.z_index = i
		if card in staged_chain:
			cv.set_staged(true)
		my_hand_views.append(cv)


func _offer_late_declaration() -> void:
	var eligible: bool = game.hands[0].size() == 1 and game.hands[0][0].is_plain() and not game.declared[0]
	if not eligible:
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
	if _table_mode == TableMode.LAN_HOST:
		_lan_host.handle_action(1, "declare_late", {}, Time.get_ticks_msec(), 0)
		_play_sfx("niko_kadi")
		_late_declare_open = false
		_on_host_state_changed()
		return
	if _table_mode == TableMode.LAN_GUEST:
		_net().send_match_action("declare_late", {})
		_play_sfx("niko_kadi")
		_late_declare_open = false
		return
	game.declare_late(0)
	_play_sfx("niko_kadi")
	_late_declare_open = false


func _maybe_start_bot() -> void:
	if _bot_loop_running:
		return
	if game.current_player == 0 or not input_enabled or _is_over():
		return
	_bot_loop_running = true
	var use_easy: bool = (setup != null and setup.bot_difficulty == "easy")
	while game.current_player != 0 and input_enabled and not _is_over():
		_start_turn_clock(game.current_player)
		await _offer_late_declaration()
		if use_easy:
			var bot := SIMPLE_BOT.new()
			bot.mistake_rate = 0.25
			await bot.take_turn(game, get_tree(), _on_bot_step)
		else:
			var bot := SMART_BOT.new()
			await bot.take_turn(game, get_tree(), _on_bot_step)
		_stop_turn_clock(0)
		_on_bot_step()
	_bot_loop_running = false
	if input_enabled and not _is_over() and game.current_player == 0:
		_start_turn_clock(0)
		_check_jump_state()
		_check_forced_pickup()


func _on_bot_step() -> void:
	var current_top: Card = game.top_card()
	if current_top != null and current_top != _last_recorded_top_card:
		_play_sfx("card_play")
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
		_play_sfx("card_draw")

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
			_play_sfx("card_draw")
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
		_play_sfx("card_draw")
		is_niko_kadi_declared = false
		_update_niko_kadi_button_style()
		_show_deal()
		_update_suit_indicator()
		_update_ui_state()
		_check_game_over()
		_stop_turn_clock(0)
		_maybe_start_bot()


func _on_card_clicked(card: Card) -> bool:
	if not input_enabled or game.current_player != 0 or _is_over() or game.awaiting_suit_choice or game.awaiting_call:
		return false

	if card in staged_chain:
		if card == staged_chain[0] and staged_chain.size() > 1:
			staged_chain.clear()
		else:
			staged_chain.erase(card)
		_play_sfx("ui_click")
		_refresh_staged_visuals()
		_update_chain_tick_button()
		_update_ui_state()
		return true

	if not staged_chain.is_empty():
		if _can_extend_chain(card):
			staged_chain.append(card)
			if not _can_still_extend_chain():
				_commit_staged_chain()
				return true
			_play_sfx("ui_click")
			_refresh_staged_visuals()
			_update_chain_tick_button()
			_update_ui_state()
			return true
		elif (staged_chain[0].rank == 12 or staged_chain[0].rank == 8) and card.suit == staged_chain.back().suit:
			var question_cards := staged_chain.duplicate()
			staged_chain.clear()
			_update_chain_tick_button()
			if _commit_cards(question_cards):
				return _on_card_clicked(card)
			return false
		else:
			_shake_card(card)
			return false

	if _can_extend_chain(card):
		_cancel_jump_flow()
		_answer_timer_token += 1
		staged_chain.append(card)
		_play_sfx("ui_click")
		_refresh_staged_visuals()
		_update_chain_tick_button()
		_update_ui_state()
		return true

	return _commit_cards([card])


func _commit_cards(cards: Array[Card]) -> bool:
	var typed_cards: Array[Card] = []
	typed_cards.assign(cards)

	var declare_flag := is_niko_kadi_declared and game.can_declare_on_play(0, typed_cards)
	if _table_mode != TableMode.SOLO_BOTS:
		if not game.can_play(typed_cards[0]):
			_show_deal()
			_shake_card(cards[0])
			return false
		var raw_cards: Array = []
		for c in typed_cards:
			raw_cards.append({"rank": c.rank, "suit": c.suit})
		is_niko_kadi_declared = false
		_play_sfx("niko_kadi" if declare_flag else "card_play")
		if _table_mode == TableMode.LAN_HOST:
			_lan_host.handle_action(1, "play_cards", {"cards": raw_cards, "declare": declare_flag}, Time.get_ticks_msec(), 0)
			_on_host_state_changed()
			if game.awaiting_call and game.current_player == 0:
				_show_call_picker()
			elif game.awaiting_suit_choice and game.current_player == 0:
				_show_suit_picker()
		else:
			_net().send_match_action("play_cards", {"cards": raw_cards, "declare": declare_flag})
		return true

	if game.play_cards(0, typed_cards, declare_flag):
		_cancel_jump_flow()
		_answer_timer_token += 1
		is_niko_kadi_declared = false
		_play_sfx("niko_kadi" if declare_flag else "card_play")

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
	if not input_enabled or game.current_player != 0 or _is_over() or game.awaiting_suit_choice or game.awaiting_call or game.pending_jump_rank != 0:
		return
	staged_chain.clear()
	_update_chain_tick_button()
	_answer_timer_token += 1
	is_niko_kadi_declared = false
	if _table_mode == TableMode.LAN_HOST:
		_lan_host.handle_action(1, "pick_up", {}, Time.get_ticks_msec(), 0)
		_play_sfx("card_draw")
		_on_host_state_changed()
		return
	if _table_mode == TableMode.LAN_GUEST:
		_net().send_match_action("pick_up", {})
		_play_sfx("card_draw")
		return
	_stop_turn_clock(0)
	game.pick_up(0)
	_play_sfx("card_draw")
	_update_niko_kadi_button_style()
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()
	_maybe_start_bot()


func _shake_card(card: Card) -> void:
	_play_sfx("card_invalid")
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
	if not game.active[0]:
		return 2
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

	await get_tree().create_timer(1.0).timeout
	_show_tactile_end_card(result == 1)
	if lobby_button != null:
		lobby_button.visible = false
	match_finished.emit(result == 1)
	_update_declaration_banner()


func _show_tactile_end_card(player_won: bool) -> void:
	_play_sfx("victory" if player_won else "defeat")

	_end_modal = PanelContainer.new()
	_end_modal.z_index = 120
	_end_modal.position = Vector2.ZERO
	_end_modal.size = SCREEN_SIZE
	_end_modal.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(0.102, 0.086, 0.071, 0.68), Color(0, 0, 0, 0), 0, 0, 0.0))
	add_child(_end_modal)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_modal.add_child(center)

	var frame := Control.new()
	frame.custom_minimum_size = Vector2(580, 680)
	center.add_child(frame)

	var left_title := "OPPONENT LEFT" if not _guest_opponent_left_msg.is_empty() else "HOST LEFT"
	var badged := UrbanTheme.make_badged_card(
		left_title if _guest_host_left else ("MATCH VICTORY" if player_won else "MATCH DEFEAT"),
		"oxblood" if _guest_host_left else ("terracotta" if player_won else "oxblood"),
		"elevated",
		28,
		28
	)
	badged["root"].set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(badged["root"])

	var vbox: VBoxContainer = badged["vbox"]
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)

	var seal := PanelContainer.new()
	seal.custom_minimum_size = Vector2(88, 88)
	seal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	seal.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.ACCENT_TERRACOTTA if player_won else UrbanTheme.ACCENT_OXBLOOD_BRIGHT, UrbanTheme.INK_ESPRESSO, 44, 2, 0.0))
	vbox.add_child(seal)
	var seal_lbl := UrbanTheme.make_label("★" if player_won else "✕", 38, UrbanTheme.SURFACE_IVORY, "ui")
	seal_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal.add_child(seal_lbl)

	var title_txt := left_title if _guest_host_left else ("VICTORY!" if player_won else "DEFEAT")
	var title := UrbanTheme.make_label(title_txt, 46, UrbanTheme.INK_ESPRESSO if player_won else UrbanTheme.ACCENT_OXBLOOD, "display")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var left_sub := _guest_opponent_left_msg if not _guest_opponent_left_msg.is_empty() else "The host disconnected from the match."
	var sub_txt := left_sub if _guest_host_left else ("Clean finish — ready to run it back?" if player_won else "Tough table — want an immediate rematch?")
	var sub := UrbanTheme.make_label(sub_txt, 21, UrbanTheme.INK_UMBER, "body")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub)

	var well := UrbanTheme.make_inset_well(16, 18)
	vbox.add_child(well["panel"])
	var grid := GridContainer.new()
	grid.columns = 3
	well["vbox"].add_child(grid)
	for st in [
		["WINS", "1" if player_won else "0"],
		["COINS", "+50" if player_won else "+15"],
		["XP", "+45" if player_won else "+20"],
	]:
		var b := VBoxContainer.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = BoxContainer.ALIGNMENT_CENTER
		grid.add_child(b)
		var vl := UrbanTheme.make_label(st[1], 32, UrbanTheme.INK_ESPRESSO, "condensed")
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(vl)
		var kl := UrbanTheme.make_label(st[0], 17, UrbanTheme.INK_MUTED, "ui")
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(kl)

	_end_rematch_btn = UrbanTheme.make_button("↻  REMATCH (PLAY AGAIN)", "terracotta" if player_won else "oxblood", 68, 24, 24)
	_end_rematch_btn.pressed.connect(func() -> void:
		_end_rematch_btn.disabled = true
		rematch_requested.emit()
	)
	vbox.add_child(_end_rematch_btn)

	_end_setup_btn = UrbanTheme.make_button("⚙  CHANGE SETUP", "primary", 62, 22, 22)
	_end_setup_btn.pressed.connect(func() -> void:
		_end_setup_btn.disabled = true
		change_setup_requested.emit()
	)
	vbox.add_child(_end_setup_btn)

	_end_lobby_btn = UrbanTheme.make_button("‹  BACK TO LOBBY", "secondary", 60, 22, 22)
	_end_lobby_btn.pressed.connect(func() -> void:
		_end_lobby_btn.disabled = true
		exit_to_dashboard_requested.emit()
	)
	vbox.add_child(_end_lobby_btn)

	if _table_mode != TableMode.SOLO_BOTS:
		_end_rematch_btn.visible = false
		_end_setup_btn.visible = false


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


func _can_still_extend_chain() -> bool:
	if staged_chain.is_empty():
		return false
	if staged_chain.size() + 1 >= game.hands[0].size():
		return false
	var rank: int = staged_chain[0].rank
	for c in game.hands[0]:
		if not (c in staged_chain) and c.rank == rank:
			return true
	return false


func _build_chain_tick_button() -> void:
	_chain_tick_button = Button.new()
	_chain_tick_button.name = "ChainTickButton"
	_chain_tick_button.text = "✓"
	_chain_tick_button.position = Vector2(325.0, 760.0)
	_chain_tick_button.size = Vector2(70.0, 70.0)
	_chain_tick_button.focus_mode = Control.FOCUS_NONE
	_chain_tick_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chain_tick_button.visible = false
	_chain_tick_button.add_theme_font_override("font", UrbanTheme.font_ui())
	_chain_tick_button.add_theme_font_size_override("font_size", 34)
	UrbanTheme.apply_button_variant(_chain_tick_button, "terracotta", 35)
	bottom_controls.add_child(_chain_tick_button)


func _update_chain_tick_button() -> void:
	if _chain_tick_button == null:
		return
	_chain_tick_button.visible = (
		not staged_chain.is_empty()
		and input_enabled
		and game != null
		and game.current_player == 0
		and not _is_over()
	)


func _commit_staged_chain() -> void:
	if staged_chain.is_empty():
		return
	var cards_to_play: Array[Card] = []
	cards_to_play.assign(staged_chain)
	staged_chain.clear()
	_update_chain_tick_button()
	_commit_cards(cards_to_play)


func _has_declaration_play() -> bool:
	var hand: Array = game.hands[0]
	if hand.size() < 2:
		return false
	if hand.size() == 2:
		for card in hand:
			var one: Array[Card] = [card]
			if game.can_declare_on_play(0, one):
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
		return game.hands[0][0].is_plain() and not game.declared[0] and not game.awaiting_answer and not game.awaiting_call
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


func _add_card_view(p_card, p_face_up: bool, p_position: Vector2, p_card_size: Vector2 = PLAYER_CARD_SIZE) -> CardView:
	var cv := CARD_VIEW_SCENE.instantiate() as CardView
	cv.position = p_position
	cv.card_size = p_card_size
	add_child(cv)
	if _deck_skin != null:
		cv.apply_deck_skin(_deck_skin)
	cv.set_card(p_card, p_face_up)
	return cv


func _broadcast_lan_snapshots() -> void:
	assert(_table_mode == TableMode.LAN_HOST, "_broadcast_lan_snapshots is host-only")
	var net := _net()
	var now_ms := Time.get_ticks_msec()
	var guest_peer_id := _lan_host.peer_for_player(1)
	if guest_peer_id in multiplayer.get_peers():
		net.send_match_snapshot(guest_peer_id, _lan_host.build_snapshot_for(1, now_ms))


func _sync_host_move_history() -> void:
	_recent_moves.clear()
	var dp_start := maxi(game.discard_pile.size() - MAX_RECENT_MOVES, 0)
	for idx in range(dp_start, game.discard_pile.size()):
		_record_move_card(game.discard_pile[idx])
	_last_recorded_top_card = game.top_card()
	_update_move_history_ui()


func _on_host_state_changed() -> void:
	assert(_table_mode == TableMode.LAN_HOST, "_on_host_state_changed is host-only")
	_sync_host_move_history()
	_update_niko_kadi_button_style()
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_broadcast_lan_snapshots()
	_check_game_over()


func _on_match_action_received(sender_peer_id: int, action: String, payload: Dictionary) -> void:
	assert(_table_mode == TableMode.LAN_HOST, "_on_match_action_received is host-only")
	var lag_ms: int = _net().get_peer_rtt_ms(sender_peer_id)
	_lan_host.handle_action(sender_peer_id, action, payload, Time.get_ticks_msec(), lag_ms)
	_on_host_state_changed()


func _on_peer_left_match(peer_id: int, _user_id: String) -> void:
	assert(_table_mode == TableMode.LAN_HOST, "_on_peer_left_match is host-only")
	if _lan_host.handle_disconnect(peer_id, Time.get_ticks_msec()):
		_on_host_state_changed()


static func visible_state_signature(g: GameState) -> Dictionary:
	var own_hand: Array = []
	for c in g.hands[0]:
		own_hand.append([c.rank, c.suit])
	var hand_sizes: Array = []
	for h in g.hands:
		hand_sizes.append(h.size())
	var top := g.top_card()
	var top_pair: Array = [top.rank, top.suit] if top != null else []
	var draw_size: int = 0 if g.draw_pile == null else g.draw_pile.cards.size()
	return {
		"own_hand": own_hand,
		"top_card": top_pair,
		"current_player": g.current_player,
		"current_suit": g.current_suit,
		"hand_sizes": hand_sizes,
		"draw_pile_size": draw_size,
		"winner": g.winner,
		"active": g.active.duplicate(),
		"declared": g.declared.duplicate(),
		"pending_penalty": g.pending_penalty,
		"pending_jump_rank": g.pending_jump_rank,
		"awaiting_answer": g.awaiting_answer,
		"awaiting_suit_choice": g.awaiting_suit_choice,
		"awaiting_call": g.awaiting_call,
		"call_rank": g.call_rank,
		"call_suit": g.call_suit,
	}


func _remap_staged_chain_to_hand() -> void:
	if game.current_player != 0:
		staged_chain.clear()
		return
	var remapped: Array[Card] = []
	var used_indices: Array[int] = []
	for old_card in staged_chain:
		for idx in game.hands[0].size():
			if idx in used_indices:
				continue
			var candidate: Card = game.hands[0][idx]
			if candidate.rank == old_card.rank and candidate.suit == old_card.suit:
				remapped.append(candidate)
				used_indices.append(idx)
				break
	staged_chain = remapped


func _on_match_snapshot_received(snap: Dictionary) -> void:
	assert(_table_mode == TableMode.LAN_GUEST, "_on_match_snapshot_received is guest-only")
	var before_sig := visible_state_signature(game)
	var discards := LanMatchHost.apply_snapshot_to_mirror(game, snap)
	var clk: Array = snap["clock_remaining_ms"]
	_guest_clock_ms = [int(clk[0]), int(clk[1])]
	_guest_clock_running = int(snap["clock_running_player"])
	_guest_clock_synced_at_ms = Time.get_ticks_msec()

	if visible_state_signature(game) == before_sig:
		return

	_remap_staged_chain_to_hand()

	_recent_moves.clear()
	for dc in discards:
		_record_move_card(dc)
	_last_recorded_top_card = game.top_card()
	_update_move_history_ui()

	_update_chain_tick_button()
	_show_deal()
	_update_suit_indicator()
	_update_ui_state()
	_check_game_over()

	if not _is_over() and game.current_player == 0:
		if game.awaiting_call and not call_picker_overlay.visible:
			_show_call_picker()
		elif game.awaiting_suit_choice and not suit_picker_overlay.visible:
			_show_suit_picker()


func _on_guest_opponent_left(message: String) -> void:
	assert(_table_mode == TableMode.LAN_GUEST, "_on_guest_opponent_left is guest-only")
	if _game_over_shown:
		return
	_guest_opponent_left_msg = message
	_guest_host_left = true
	_game_over_shown = true
	input_enabled = false
	suit_picker_overlay.visible = false
	call_picker_overlay.visible = false
	if lobby_button != null:
		lobby_button.visible = false
	_show_tactile_end_card(false)
	match_finished.emit(false)


func _on_guest_network_error(_message: String) -> void:
	assert(_table_mode == TableMode.LAN_GUEST, "_on_guest_network_error is guest-only")
	if _game_over_shown:
		return
	_guest_host_left = true
	_game_over_shown = true
	input_enabled = false
	suit_picker_overlay.visible = false
	call_picker_overlay.visible = false
	if lobby_button != null:
		lobby_button.visible = false
	_show_tactile_end_card(false)
	match_finished.emit(false)
