extends Control

signal back_requested
signal match_requested(setup: MatchSetup)

var _service: RoomService
var _room: Room
var _transport: String = "lan"  # "lan" | "online"
var _role: String = "host"      # "host" | "join"
var _joined_as_guest: bool = false
var _guest_ready: bool = false
var _discovered_rooms: Array = []
var _status_message: String = ""
var _status_is_error: bool = false

var _header_right_lbl: Label
var _tab_lan_btn: Button
var _tab_online_btn: Button
var _tab_host_btn: Button
var _tab_join_btn: Button

var _host_info_card: Control
var _host_code_lbl: Label
var _host_addr_lbl: Label
var _host_tip_lbl: Label
var _config_card: Control
var _mode_picker: OptionButton
var _count_picker: OptionButton

var _join_card: Control
var _lan_join_box: VBoxContainer
var _lan_list_box: VBoxContainer
var _ip_input: LineEdit
var _port_input: LineEdit
var _online_join_box: VBoxContainer
var _code_input: LineEdit

var _seats_header_lbl: Label
var _seat_panel: Control
var _seat_list: VBoxContainer
var _status_banner: Label
var _blocker_label: Label
var _bots_button: Button
var _start_button: Button
var _ready_button: Button


func _net() -> Node:
	return get_node_or_null("/root/Net")


func _ready() -> void:
	assert(RoomSession.is_installed(), "RoomSession.install must run before the room screen opens")
	_service = RoomSession.service
	_transport = RoomSession.preferred_lobby_transport
	_role = RoomSession.preferred_lobby_role

	var prog := get_node_or_null("/root/Progression")
	var pname := str(prog.player_name) if prog != null else "Player"
	var net: Node = _net()
	if net.local_network_user_id.is_empty():
		var uid := "player_%d_%d" % [Time.get_ticks_usec(), randi() % 10000]
		net.init(uid, pname)
	if _service is LocalRoomService:
		_service.set_local_identity(net.local_network_user_id, pname)

	_connect_network_signals()

	# If returning from a multiplayer match back to open lobby, keep existing room if active
	var resumed := false
	if _service.room != null and _net().is_network_active():
		resumed = true
		_room = _service.room
		if _net().is_client():
			_joined_as_guest = true
			_role = "join"
		_transport = "online" if (_room.network_mode.begins_with("online")) else "lan"
		if not _room.changed.is_connected(_on_room_changed):
			_room.changed.connect(_on_room_changed)
	else:
		_ensure_local_room()

	_build_ui()
	if resumed:
		_status_message = "Back in the lobby."
		_refresh()
	else:
		_activate_mode(_transport, _role)


func _exit_tree() -> void:
	_disconnect_network_signals()


func _process(_delta: float) -> void:
	_service.tick(Time.get_ticks_msec())


func _ensure_local_room() -> void:
	if _service.room == null:
		_service.create_room(ModeCatalog.CLASSIC, 2)
	_room = _service.room
	if not _room.changed.is_connected(_on_room_changed):
		_room.changed.connect(_on_room_changed)


func _connect_network_signals() -> void:
	if not _net().connection_status_changed.is_connected(_on_net_status):
		_net().connection_status_changed.connect(_on_net_status)
	if not _net().lan_rooms_updated.is_connected(_on_lan_rooms_updated):
		_net().lan_rooms_updated.connect(_on_lan_rooms_updated)
	if not _net().room_synced.is_connected(_on_room_synced):
		_net().room_synced.connect(_on_room_synced)
	if not _net().match_start_received.is_connected(_on_match_start_received):
		_net().match_start_received.connect(_on_match_start_received)
	if not _net().waiting_for_opponent.is_connected(_on_waiting_for_opponent):
		_net().waiting_for_opponent.connect(_on_waiting_for_opponent)
	if not _net().opponent_left.is_connected(_on_opponent_left):
		_net().opponent_left.connect(_on_opponent_left)
	if not _net().network_error.is_connected(_on_network_error):
		_net().network_error.connect(_on_network_error)


func _disconnect_network_signals() -> void:
	if _net().connection_status_changed.is_connected(_on_net_status):
		_net().connection_status_changed.disconnect(_on_net_status)
	if _net().lan_rooms_updated.is_connected(_on_lan_rooms_updated):
		_net().lan_rooms_updated.disconnect(_on_lan_rooms_updated)
	if _net().room_synced.is_connected(_on_room_synced):
		_net().room_synced.disconnect(_on_room_synced)
	if _net().match_start_received.is_connected(_on_match_start_received):
		_net().match_start_received.disconnect(_on_match_start_received)
	if _net().waiting_for_opponent.is_connected(_on_waiting_for_opponent):
		_net().waiting_for_opponent.disconnect(_on_waiting_for_opponent)
	if _net().opponent_left.is_connected(_on_opponent_left):
		_net().opponent_left.disconnect(_on_opponent_left)
	if _net().network_error.is_connected(_on_network_error):
		_net().network_error.disconnect(_on_network_error)


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "room_screen", 56)

	var hdr := UrbanTheme.make_sub_header(
		"MULTIPLAYER LOBBY",
		"Back",
		"2 SEATS",
		_on_back_pressed
	)
	_header_right_lbl = hdr["right_label"]
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)

	# 1. Transport Switch (Offline Wi-Fi/Hotspot LAN vs Online Room Code) + Role Switch (Host vs Join)
	var switch_card := UrbanTheme.make_glass_card("elevated", 16, 22)
	body.add_child(switch_card["panel"])
	var sbox: VBoxContainer = switch_card["vbox"]
	sbox.add_theme_constant_override("separation", 10)

	var t_row := HBoxContainer.new()
	t_row.add_theme_constant_override("separation", 10)
	sbox.add_child(t_row)

	_tab_lan_btn = UrbanTheme.make_button("Offline LAN (Wi-Fi)", "terracotta", 56, 20, 20)
	_tab_lan_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_lan_btn.pressed.connect(func() -> void: _activate_mode("lan", _role))
	t_row.add_child(_tab_lan_btn)

	_tab_online_btn = UrbanTheme.make_button("Online Room", "secondary", 56, 20, 20)
	_tab_online_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_online_btn.pressed.connect(func() -> void: _activate_mode("online", _role))
	t_row.add_child(_tab_online_btn)

	var r_row := HBoxContainer.new()
	r_row.add_theme_constant_override("separation", 10)
	sbox.add_child(r_row)

	_tab_host_btn = UrbanTheme.make_button("Host a Table", "primary", 54, 20, 20)
	_tab_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_host_btn.pressed.connect(func() -> void: _activate_mode(_transport, "host"))
	r_row.add_child(_tab_host_btn)

	_tab_join_btn = UrbanTheme.make_button("Join a Table", "secondary", 54, 20, 20)
	_tab_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_join_btn.pressed.connect(func() -> void: _activate_mode(_transport, "join"))
	r_row.add_child(_tab_join_btn)

	_status_banner = UrbanTheme.make_label("", 19, UrbanTheme.INK_UMBER, "ui")
	_status_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sbox.add_child(_status_banner)

	# 2. Host Info Card (Shows Local IP/Port for LAN OR 6-char Room Code for Online)
	var hcard := UrbanTheme.make_badged_card("HOST TABLE INFO", "terracotta", "elevated", 20, 22)
	_host_info_card = hcard["root"]
	body.add_child(_host_info_card)
	var hbox: VBoxContainer = hcard["vbox"]
	hbox.add_theme_constant_override("separation", 8)

	_host_code_lbl = UrbanTheme.make_label("ROOM CODE: ------", 34, UrbanTheme.INK_ESPRESSO, "display")
	_host_code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hbox.add_child(_host_code_lbl)

	_host_addr_lbl = UrbanTheme.make_label("Wi-Fi / Hotspot IP: 192.168.0.1 : 7350", 22, UrbanTheme.ACCENT_OXBLOOD, "condensed")
	_host_addr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hbox.add_child(_host_addr_lbl)

	_host_tip_lbl = UrbanTheme.make_label("", 18, UrbanTheme.INK_UMBER, "body")
	_host_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hbox.add_child(_host_tip_lbl)

	# 3. Mode & Table Size Card (Host only)
	var config_card := UrbanTheme.make_glass_card("base", 18, 22)
	_config_card = config_card["panel"]
	body.add_child(_config_card)
	var cbox: VBoxContainer = config_card["vbox"]
	cbox.add_child(UrbanTheme.make_label("MODE & TABLE SIZE", 20, UrbanTheme.INK_UMBER, "ui"))

	var pickers := HBoxContainer.new()
	pickers.add_theme_constant_override("separation", 12)
	cbox.add_child(pickers)

	_mode_picker = OptionButton.new()
	_mode_picker.focus_mode = Control.FOCUS_NONE
	_mode_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_picker.custom_minimum_size = Vector2(0, 62)
	_mode_picker.add_theme_font_override("font", UrbanTheme.font_ui())
	_mode_picker.add_theme_font_size_override("font_size", 22)
	UrbanTheme.apply_button_variant(_mode_picker, "secondary", 20)
	for id in ModeCatalog.ids():
		_mode_picker.add_item(ModeCatalog.display_name(id))
		_mode_picker.set_item_metadata(_mode_picker.item_count - 1, id)
	_mode_picker.item_selected.connect(_on_config_changed)
	pickers.add_child(_mode_picker)

	_count_picker = OptionButton.new()
	_count_picker.focus_mode = Control.FOCUS_NONE
	_count_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_picker.custom_minimum_size = Vector2(0, 62)
	_count_picker.add_theme_font_override("font", UrbanTheme.font_ui())
	_count_picker.add_theme_font_size_override("font_size", 22)
	UrbanTheme.apply_button_variant(_count_picker, "secondary", 20)
	_count_picker.item_selected.connect(_on_config_changed)
	pickers.add_child(_count_picker)

	# 4. Join Panel (LAN Discovery + Manual IP OR Online Code)
	var jcard := UrbanTheme.make_badged_card("FIND & JOIN A TABLE", "slate", "elevated", 20, 22)
	_join_card = jcard["root"]
	body.add_child(_join_card)
	var jbox: VBoxContainer = jcard["vbox"]

	# 4a. LAN Join sub-container
	_lan_join_box = VBoxContainer.new()
	_lan_join_box.add_theme_constant_override("separation", 12)
	jbox.add_child(_lan_join_box)

	_lan_join_box.add_child(UrbanTheme.make_label("NEARBY WI-FI / HOTSPOT TABLES (AUTO)", 20, UrbanTheme.INK_ESPRESSO, "ui"))
	var lan_well := UrbanTheme.make_inset_well(14, 16)
	_lan_join_box.add_child(lan_well["panel"])
	_lan_list_box = lan_well["vbox"]
	_lan_list_box.add_theme_constant_override("separation", 10)

	_lan_join_box.add_child(UrbanTheme.make_label("OR CONNECT MANUALLY BY IP", 19, UrbanTheme.INK_UMBER, "ui"))
	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 10)
	_lan_join_box.add_child(ip_row)

	_ip_input = LineEdit.new()
	_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip_input.custom_minimum_size = Vector2(0, 58)
	_ip_input.placeholder_text = "Host IP (e.g. 192.168.43.1)"
	_ip_input.add_theme_font_override("font", UrbanTheme.font_ui())
	_ip_input.add_theme_font_size_override("font_size", 21)
	ip_row.add_child(_ip_input)

	_port_input = LineEdit.new()
	_port_input.custom_minimum_size = Vector2(110, 58)
	_port_input.text = "7350"
	_port_input.add_theme_font_override("font", UrbanTheme.font_ui())
	_port_input.add_theme_font_size_override("font_size", 21)
	ip_row.add_child(_port_input)

	var connect_ip_btn := UrbanTheme.make_button("Connect to Host IP", "terracotta", 62, 22, 22)
	connect_ip_btn.pressed.connect(_on_connect_lan_ip_pressed)
	_lan_join_box.add_child(connect_ip_btn)

	# 4b. Online Join sub-container
	_online_join_box = VBoxContainer.new()
	_online_join_box.add_theme_constant_override("separation", 12)
	jbox.add_child(_online_join_box)

	_online_join_box.add_child(UrbanTheme.make_label("ENTER 6-CHARACTER ONLINE ROOM CODE", 20, UrbanTheme.INK_ESPRESSO, "ui"))
	_code_input = LineEdit.new()
	_code_input.custom_minimum_size = Vector2(0, 62)
	_code_input.max_length = 8
	_code_input.placeholder_text = "e.g. KAD492"
	_code_input.add_theme_font_override("font", UrbanTheme.font_display())
	_code_input.add_theme_font_size_override("font_size", 28)
	_online_join_box.add_child(_code_input)

	var join_code_btn := UrbanTheme.make_button("Join Online Room", "primary", 64, 23, 22)
	join_code_btn.pressed.connect(_on_join_online_code_pressed)
	_online_join_box.add_child(join_code_btn)

	# 5. Seats Roster Card
	_seats_header_lbl = UrbanTheme.make_label("TABLE SEATS", 22, UrbanTheme.INK_ESPRESSO, "ui")
	body.add_child(_seats_header_lbl)
	var seat_card := UrbanTheme.make_glass_card("elevated", 18, 22)
	_seat_panel = seat_card["panel"]
	_seat_list = seat_card["vbox"]
	_seat_list.add_theme_constant_override("separation", 12)
	body.add_child(_seat_panel)

	# 6. Sticky Footer
	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(UrbanTheme.BG_WARM_CREAM, 0.96), Color(UrbanTheme.INK_ESPRESSO, 0.22), 0, 2, 0.0))
	main_vbox.add_child(footer)

	var fm := MarginContainer.new()
	fm.add_theme_constant_override("margin_left", 20)
	fm.add_theme_constant_override("margin_right", 20)
	fm.add_theme_constant_override("margin_top", 14)
	fm.add_theme_constant_override("margin_bottom", 20)
	footer.add_child(fm)

	var fcol := VBoxContainer.new()
	fcol.add_theme_constant_override("separation", 10)
	fm.add_child(fcol)

	_blocker_label = Label.new()
	_blocker_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blocker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blocker_label.add_theme_font_override("font", UrbanTheme.font_ui())
	_blocker_label.add_theme_font_size_override("font_size", 20)
	_blocker_label.add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD)
	fcol.add_child(_blocker_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	fcol.add_child(buttons)

	var back_button := UrbanTheme.make_button("‹ Back", "secondary", 66, 22, 22, "ui_back")
	back_button.custom_minimum_size = Vector2(132, 66)
	back_button.pressed.connect(_on_back_pressed)
	buttons.add_child(back_button)

	_bots_button = UrbanTheme.make_button("Fill Bots", "ghost", 66, 22, 22)
	_bots_button.custom_minimum_size = Vector2(150, 66)
	_bots_button.pressed.connect(_on_fill_bots_pressed)
	buttons.add_child(_bots_button)

	_ready_button = UrbanTheme.make_button("Ready Up", "terracotta", 66, 24, 24)
	_ready_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ready_button.pressed.connect(_on_toggle_guest_ready)
	buttons.add_child(_ready_button)

	_start_button = UrbanTheme.make_button("▶ Start Match", "terracotta", 66, 24, 24)
	_start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_button.pressed.connect(_on_start_pressed)
	buttons.add_child(_start_button)


func _activate_mode(new_transport: String, new_role: String) -> void:
	_transport = new_transport
	_role = new_role
	RoomSession.preferred_lobby_transport = new_transport
	RoomSession.preferred_lobby_role = new_role
	_joined_as_guest = false
	_guest_ready = false
	_status_is_error = false
	_discovered_rooms.clear()

	# Clean reset of previous peer/socket before switching role/transport
	_net().disconnect_all()
	if _service.room != null and _service.room.state == Room.State.OPEN:
		_service.leave_room()
	_ensure_local_room()
	if _transport == "online":
		_room.network_mode = "online_server"
		_room.room_code = ""
		_status_message = "Connecting to online server..."

	if _role == "host":
		if _transport == "lan":
			_net().host_lan_room(_room)
			if _net().is_host():
				_status_message = "LAN Host active · Same Wi-Fi or Hotspot players can join!"
		else:
			_status_message = "Connecting to Online Relay to create a room..."
			_net().host_online_room(_room.mode_id, _room.player_count())
	else:
		if _transport == "lan":
			_net().start_lan_discovery_listen()
			_status_message = "Scanning nearby Wi-Fi / Hotspot tables..."
		else:
			_status_message = "Enter a friend's 6-character Room Code to join online."

	_refresh()


func _on_room_changed() -> void:
	if _role == "host" and _transport == "lan" and _net().is_host() and _room != null:
		_net().sync_room_to_peers(_room)
	_refresh()


func _on_net_status(status_text: String, _is_connected: bool) -> void:
	_status_is_error = false
	_status_message = status_text
	_refresh()


func _on_waiting_for_opponent(message: String) -> void:
	_status_is_error = false
	_status_message = message
	_refresh()


func _on_opponent_left(message: String) -> void:
	_status_is_error = true
	_status_message = message
	_refresh()


func _on_network_error(message: String) -> void:
	_status_is_error = true
	_status_message = message
	_joined_as_guest = false
	_refresh()


func _on_lan_rooms_updated(rooms: Array) -> void:
	_discovered_rooms = rooms
	_refresh_lan_list()


func _on_room_synced(room_dict: Dictionary) -> void:
	if _room == null:
		_ensure_local_room()
	_room.apply_dict(room_dict)
	if _service is LocalRoomService:
		_service.set_local_identity(_net().local_network_user_id, _net().local_display_name)
	if _role == "join":
		_joined_as_guest = true
		var my_idx := _room.seat_of(_net().local_network_user_id)
		if my_idx != -1:
			_guest_ready = _room.seats[my_idx].ready
		_status_is_error = false
		_status_message = "Seated in Room %s — tap Ready Up!" % _room.room_code
	else:
		_status_is_error = false
		if _transport == "online":
			_status_message = "Online Room %s active — share this code with friends!" % _room.room_code
	_refresh()


func _on_match_start_received(setup: MatchSetup) -> void:
	if _room != null:
		_room.state = Room.State.IN_GAME
		if not setup.room_code.is_empty():
			_room.room_code = setup.room_code
	setup.origin_mode = "friends"
	match_requested.emit(setup)


func _refresh() -> void:
	if _room == null:
		return

	UrbanTheme.apply_button_variant(_tab_lan_btn, "terracotta" if _transport == "lan" else "secondary", 20)
	UrbanTheme.apply_button_variant(_tab_online_btn, "primary" if _transport == "online" else "secondary", 20)
	UrbanTheme.apply_button_variant(_tab_host_btn, "primary" if _role == "host" else "secondary", 20)
	UrbanTheme.apply_button_variant(_tab_join_btn, "terracotta" if _role == "join" else "secondary", 20)

	_status_banner.text = _status_message
	_status_banner.add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD if _status_is_error else UrbanTheme.INK_UMBER)

	var is_host := (_role == "host")
	var show_roster := is_host or _joined_as_guest

	_host_info_card.visible = is_host
	_config_card.visible = is_host
	_join_card.visible = (not is_host and not _joined_as_guest)
	_lan_join_box.visible = (_transport == "lan")
	_online_join_box.visible = (_transport == "online")

	_seats_header_lbl.visible = show_roster
	_seat_panel.visible = show_roster

	if is_host:
		_host_code_lbl.text = "CODE: %s" % _room.room_code
		if _transport == "lan":
			var ip_port := _room.host_address if not _room.host_address.is_empty() else ("%s:%d" % [_net().get_lan_ip(), _net().active_port])
			_host_addr_lbl.text = "HOST IP: %s" % ip_port
			_host_tip_lbl.text = "Connect players to the same Wi-Fi or your Mobile Hotspot. Their device will see this table under Join LAN Table."
		else:
			_host_addr_lbl.text = "RELAY: %s" % _net().get_relay_url()
			_host_tip_lbl.text = "Share the 6-character code above with friends anywhere online."

	_refresh_pickers()
	_refresh_lan_list()
	_refresh_seats()

	_header_right_lbl.text = "%d SEATS" % _room.player_count()

	_bots_button.visible = is_host and _transport != "online"
	_start_button.visible = is_host
	_ready_button.visible = _joined_as_guest

	if is_host:
		var blocker := _room.start_blocker()
		_start_button.disabled = blocker != ""
		_blocker_label.visible = blocker != ""
		_blocker_label.text = blocker
		_bots_button.disabled = not _room.has_empty_seat()
	elif _joined_as_guest:
		_blocker_label.visible = true
		_blocker_label.text = "Waiting for Host (%s) to start the match..." % _room.seats[0].display_name if not _room.seats.is_empty() else "Waiting for Host..."
		_ready_button.text = "✓ Ready! (Tap to Cancel)" if _guest_ready else "Ready Up"
		UrbanTheme.apply_button_variant(_ready_button, "primary" if _guest_ready else "terracotta", 24)
	else:
		_blocker_label.visible = false


func _refresh_lan_list() -> void:
	_clear_children(_lan_list_box)
	if _discovered_rooms.is_empty():
		var empty_lbl := UrbanTheme.make_label(
			"Searching for nearby hosts on Wi-Fi / Hotspot...\nOr type the Host IP below.",
			19,
			UrbanTheme.INK_MUTED,
			"body"
		)
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lan_list_box.add_child(empty_lbl)
		return

	for info in _discovered_rooms:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_lan_list_box.add_child(row)

		var ip := str(info.get("host_ip", info.get("ip", "")))
		var port := int(info.get("port", 7350))
		var hname := str(info.get("host_name", "Host"))
		var code := str(info.get("room_code", "LAN"))
		var cur := int(info.get("current_players", info.get("players", 1)))
		var mx := int(info.get("player_count", info.get("max_players", 2)))

		var lbl := UrbanTheme.make_label("%s · %s (%d/%d)\n%s:%d" % [hname, code, cur, mx, ip, port], 19, UrbanTheme.INK_ESPRESSO, "ui")
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var join_btn := _row_button("Join", func() -> void:
			_status_is_error = false
			_status_message = "Connecting to %s:%d..." % [ip, port]
			_net().join_lan_room(ip, port)
			_refresh()
		, "terracotta")
		row.add_child(join_btn)


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _refresh_pickers() -> void:
	for i in _mode_picker.item_count:
		if _mode_picker.get_item_metadata(i) == _room.mode_id:
			_mode_picker.select(i)
	_count_picker.clear()
	var low := ModeCatalog.min_players(_room.mode_id)
	var high := ModeCatalog.max_players(_room.mode_id)
	for n in range(low, high + 1):
		_count_picker.add_item("%d Players" % n)
		var idx := _count_picker.item_count - 1
		_count_picker.set_item_metadata(idx, n)
		_count_picker.set_item_disabled(idx, not _can_shrink_to(n))
		if n == _room.player_count():
			_count_picker.select(idx)


func _can_shrink_to(count: int) -> bool:
	for i in range(count, _room.seats.size()):
		if _room.seats[i].kind != Seat.Kind.EMPTY:
			return false
	return true


func _refresh_seats() -> void:
	_clear_children(_seat_list)
	var is_host := (_role == "host")
	for i in _room.seats.size():
		var seat := _room.seats[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.text = "%d. %s" % [i + 1, _seat_text(seat)]
		label.add_theme_font_override("font", UrbanTheme.font_ui())
		label.add_theme_font_size_override("font_size", 22)
		label.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO if seat.kind != Seat.Kind.EMPTY else UrbanTheme.INK_MUTED)
		row.add_child(label)

		match seat.kind:
			Seat.Kind.EMPTY:
				if is_host and _transport != "online":
					row.add_child(_row_button("+ Add Bot", _on_add_bot_pressed.bind(i), "secondary"))
			Seat.Kind.INVITED:
				if is_host:
					row.add_child(_row_button("Cancel", _on_remove_guest_pressed.bind(seat.user_id), "ghost"))
			Seat.Kind.JOINED:
				if is_host and _transport != "online":
					row.add_child(_row_button("Kick", _on_remove_guest_pressed.bind(seat.user_id), "oxblood"))
				elif not is_host:
					var tag := UrbanTheme.make_label("READY" if seat.ready else "WAIT", 19, UrbanTheme.ACCENT_TERRACOTTA if seat.ready else UrbanTheme.INK_MUTED, "condensed")
					row.add_child(tag)
			Seat.Kind.BOT:
				if is_host:
					row.add_child(_row_button("Remove Bot", _on_remove_bot_pressed.bind(i), "ghost"))
			Seat.Kind.HOST:
				var host_tag := UrbanTheme.make_label("HOST", 19, UrbanTheme.ACCENT_OXBLOOD, "condensed")
				host_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				row.add_child(host_tag)
		_seat_list.add_child(row)


func _seat_text(seat: Seat) -> String:
	match seat.kind:
		Seat.Kind.EMPTY:
			return "Open Seat"
		Seat.Kind.HOST:
			return "%s" % seat.display_name
		Seat.Kind.INVITED:
			return "%s (Invited...)" % seat.display_name
		Seat.Kind.JOINED:
			return "%s (%s)" % [seat.display_name, "Ready" if seat.ready else "Not Ready"]
		Seat.Kind.BOT:
			return "%s (Bot)" % seat.display_name
		_:
			return ""


func _row_button(text: String, callback: Callable, variant: String = "secondary") -> Button:
	var button := UrbanTheme.make_button(text, variant, 54, 20, 18)
	button.custom_minimum_size = Vector2(142, 54)
	button.pressed.connect(callback)
	return button


func _on_config_changed(_index: int) -> void:
	if _role != "host":
		return
	var mode_id: String = _mode_picker.get_item_metadata(_mode_picker.selected)
	var count: int = _count_picker.get_item_metadata(_count_picker.selected)
	_room.configure(_room.host_id, mode_id, count)
	if _transport == "online":
		_net().configure_online_room(mode_id, count)


func _on_remove_guest_pressed(user_id: String) -> void:
	_room.remove_guest(_room.host_id, user_id)


func _on_add_bot_pressed(index: int) -> void:
	_room.add_bot(_room.host_id, index)


func _on_remove_bot_pressed(index: int) -> void:
	_room.remove_bot(_room.host_id, index)


func _on_fill_bots_pressed() -> void:
	_room.fill_empty_with_bots(_room.host_id)


func _on_connect_lan_ip_pressed() -> void:
	var port := int(_port_input.text.strip_edges()) if _port_input.text.strip_edges().is_valid_int() else 7350
	_status_is_error = false
	_status_message = "Connecting to %s:%d..." % [_ip_input.text.strip_edges(), port]
	_net().join_lan_room(_ip_input.text.strip_edges(), port)
	_refresh()


func _on_join_online_code_pressed() -> void:
	_status_is_error = false
	_status_message = "Joining online room %s..." % _code_input.text.strip_edges().to_upper()
	_net().join_online_room(_code_input.text)
	_refresh()


func _on_toggle_guest_ready() -> void:
	if _transport == "online" and not _net().is_network_active():
		_status_is_error = true
		_status_message = "Not connected to the online server. Rejoin the room."
		_refresh()
		return
	_guest_ready = not _guest_ready
	_net().send_guest_ready(_guest_ready)
	_refresh()


func _on_start_pressed() -> void:
	var blocker := _room.start_blocker()
	if blocker != "":
		_status_is_error = true
		_status_message = blocker
		_refresh()
		return

	if _transport == "online":
		if not _net().is_network_active():
			_status_is_error = true
			_status_message = "Not connected to the online server. Re-host the room."
			_refresh()
			return
		_status_is_error = false
		_status_message = "Starting online match..."
		_net().request_online_start()
		_refresh()
		return

	var setup := _room.start(_room.host_id)
	setup.network_mode = "lan_host"
	setup.room_code = _room.room_code
	setup.host_address = _room.host_address
	setup.origin_mode = "friends"
	if setup.is_network_host():
		_net().broadcast_start_match(setup)
	match_requested.emit(setup)


func _on_back_pressed() -> void:
	_net().disconnect_all()
	if _service.room != null:
		_service.leave_room()
	back_requested.emit()
