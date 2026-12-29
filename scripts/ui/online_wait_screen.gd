class_name OnlineWaitScreen
extends Control

## Finding a real opponent. Waiting never turns into a dead end: after a short while,
## or when the server cannot be reached, there is always another match to go to.

signal cancelled
signal match_requested(setup: MatchSetup)
signal bot_match_requested
signal friends_requested

const ServerConfig := preload("res://scripts/net/ServerConfig.gd")
const OFFER_BOT_AFTER_S := 15.0
const TIP_SECONDS := 6.0
const TIPS := [
	"An Ace cancels a pick-up. It can also change the suit.",
	"Holding two cards with the same number? Tap both to play them together.",
	"Keep a 4, 5, 6, 7, 9 or 10 for the end. You can't win on a special card.",
	"Got a 2 or 3 played on you? Add a matching 2 or 3 and the next player takes the total.",
	"Announce Niko Kadi before your last card, or it won't count as a win.",
	"More than 10 cards in hand and you are out.",
]

var _net: Node
var _title_label: Label
var _status_label: Label
var _back_button: Button
var _elapsed_label: Label
var _tip_label: Label
var _options: VBoxContainer
var _options_label: Label
var _retry_button: Button
var _fan: Control
var _waited: float = 0.0
var _searching: bool = true


func _ready() -> void:
	_net = get_node("/root/Net")
	_net.server_url = ServerConfig.SERVER_URL
	_build_ui()
	_net.connection_status_changed.connect(_on_connection_status_changed)
	_net.waiting_for_opponent.connect(_on_waiting_for_opponent)
	_net.match_start_received.connect(_on_match_start_received)
	_net.network_error.connect(_on_network_error)
	_net.connect_online()


func _exit_tree() -> void:
	_net.connection_status_changed.disconnect(_on_connection_status_changed)
	_net.waiting_for_opponent.disconnect(_on_waiting_for_opponent)
	_net.match_start_received.disconnect(_on_match_start_received)
	_net.network_error.disconnect(_on_network_error)


func _process(delta: float) -> void:
	if not _searching:
		return
	_waited += delta
	_elapsed_label.text = "%d:%02d" % [int(_waited) / 60, int(_waited) % 60]
	_tip_label.text = TIPS[int(_waited / TIP_SECONDS) % TIPS.size()]
	for i in _fan.get_child_count():
		(_fan.get_child(i) as Control).rotation_degrees = -14.0 + 14.0 * i + sin(_waited * 2.0 + i * 0.7) * 4.0
	if _waited >= OFFER_BOT_AFTER_S and not _options.visible:
		_options_label.text = "Nobody else is waiting right now. Keep waiting, or play now:"
		_retry_button.visible = false
		_options.visible = true


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "quick_play")
	var header := UrbanTheme.make_sub_header("Play online", "Cancel", "", _on_cancel_pressed)
	main_vbox.add_child(header["panel"])
	_back_button = header["back_button"]

	var body := UrbanTheme.make_scroll_body(main_vbox)
	(body.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.alignment = BoxContainer.ALIGNMENT_CENTER

	var card := UrbanTheme.make_glass_card("dark", 28, 28)
	body.add_child(card["panel"])
	var box: VBoxContainer = card["vbox"]
	box.add_theme_constant_override("separation", 14)

	var fan_center := CenterContainer.new()
	box.add_child(fan_center)
	_fan = Control.new()
	_fan.custom_minimum_size = Vector2(300, 220)
	fan_center.add_child(_fan)
	var prog := get_node_or_null("/root/Progression")
	var deck := CosmeticsCatalog.get_deck(CosmeticsCatalog.DEFAULT_DECK_ID if prog == null else str(prog.selected_deck_id))
	for i in 3:
		var back := UrbanTheme.make_deck_svg_thumb(deck, true, 3, 14, Vector2(130, 182), -14.0 + 14.0 * i)
		back.position = Vector2(15.0 + 70.0 * i, 20.0 if i != 1 else 8.0)
		back.size = Vector2(130, 182)
		_fan.add_child(back)

	_title_label = _centered("Finding an opponent", 44, UrbanTheme.SURFACE_IVORY, "display")
	box.add_child(_title_label)
	_status_label = _centered("Connecting...", 26, UrbanTheme.IVORY_MUTED, "body")
	box.add_child(_status_label)
	_elapsed_label = _centered("0:00", 40, UrbanTheme.GOLD_BRIGHT, "condensed")
	box.add_child(_elapsed_label)

	_options = VBoxContainer.new()
	_options.visible = false
	_options.add_theme_constant_override("separation", 14)
	body.add_child(_options)
	_options_label = _centered("", 25, UrbanTheme.INK_UMBER, "body")
	_options.add_child(_options_label)
	_retry_button = UrbanTheme.make_button("Try again", "terracotta", 84, 30, 26)
	_retry_button.pressed.connect(_on_retry_pressed)
	_options.add_child(_retry_button)
	_options.add_child(UrbanTheme.make_link_card("bot", "Play a bot now", "A quick two-player match", func() -> void: _leave_for(bot_match_requested)))
	_options.add_child(UrbanTheme.make_link_card("wifi", "Play someone near you", "Same Wi-Fi or hotspot, no internet", func() -> void: _leave_for(friends_requested)))

	var tip_card := UrbanTheme.make_glass_card("base", 20, 24)
	body.add_child(tip_card["panel"])
	var tip_row := HBoxContainer.new()
	tip_row.add_theme_constant_override("separation", 16)
	tip_card["vbox"].add_child(tip_row)
	tip_row.add_child(UrbanTheme.make_icon("bulb", 42, UrbanTheme.ACCENT_TERRACOTTA))
	_tip_label = UrbanTheme.make_label(TIPS[0], 25, UrbanTheme.INK_UMBER, "body")
	_tip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.custom_minimum_size.y = 72
	_tip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tip_row.add_child(_tip_label)


func _centered(text: String, font_px: int, color: Color, kind: String) -> Label:
	var lbl := UrbanTheme.make_label(text, font_px, color, kind)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl


func _leave_for(target: Signal) -> void:
	_searching = false
	_net.disconnect_all()
	target.emit()


func _on_retry_pressed() -> void:
	_searching = true
	_waited = 0.0
	_options.visible = false
	_title_label.text = "Finding an opponent"
	_status_label.text = "Connecting..."
	_elapsed_label.visible = true
	_back_button.text = "‹ Cancel"
	_net.connect_online()


func _on_connection_status_changed(status_text: String, connected: bool) -> void:
	if connected or status_text.begins_with("Connecting"):
		return
	_show_error(status_text)


func _on_waiting_for_opponent(message: String) -> void:
	_status_label.text = message


func _on_match_start_received(setup: MatchSetup) -> void:
	_searching = false
	match_requested.emit(setup)


func _on_network_error(message: String) -> void:
	_show_error(friendly_error(message))


# The network layer reports addresses and error codes, which mean nothing to a player.
static func friendly_error(message: String) -> String:
	if message.begins_with("Could not connect") or message.begins_with("Failed to initiate"):
		return "Check your internet connection. The game server may also be offline."
	if message.begins_with("Failed to start LAN host"):
		return "This phone can't open a table right now. Close other copies of the game and try again."
	if message.begins_with("Lost connection"):
		return "The connection to the game server dropped."
	return message


func _on_cancel_pressed() -> void:
	_net.disconnect_all()
	cancelled.emit()


func _show_error(message: String) -> void:
	_searching = false
	_title_label.text = "Can't get online"
	_status_label.text = message
	_elapsed_label.visible = false
	_back_button.text = "‹ Back"
	_options_label.text = "You can still play:"
	_retry_button.visible = true
	_options.visible = true
