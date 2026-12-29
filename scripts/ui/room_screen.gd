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
var _back_from_match: bool = false
var _copy_button: Button
var _footer: Control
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
		_status_message = "Same table, same friends. Ready for another?"
		if _net().is_host() and _transport == "lan":
			# Anyone who dropped out during the match no longer has a seat
			for seat in _room.seats:
				if seat.kind == Seat.Kind.JOINED and not _net().has_peer_for_user(seat.user_id):
					seat.clear()
			_net().sync_room_to_peers(_room)
		elif _net().opponent_left_room_open:
			_status_message = "The others left. Your table is still open."
			for seat in _room.seats:
				if seat.kind == Seat.Kind.JOINED and seat.user_id != str(_net().local_network_user_id):
					seat.clear()
		elif _transport == "lan":
			# The host may be back already, or its next sync will ask (see _on_room_synced)
			_back_from_match = true
			_guest_ready = true
			_net().send_guest_ready(true)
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
	if not _net().peer_left_match.is_connected(_on_peer_left):
		_net().peer_left_match.connect(_on_peer_left)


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
	if _net().peer_left_match.is_connected(_on_peer_left):
		_net().peer_left_match.disconnect(_on_peer_left)


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "room_screen")

	var hdr := UrbanTheme.make_sub_header(
		"With friends",
		"Play",
		"",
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

	_tab_lan_btn = UrbanTheme.make_button("Same Wi-Fi", "secondary", 68, 25, 22)
	_tab_lan_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_lan_btn.pressed.connect(func() -> void: _activate_mode("lan", _role))
	t_row.add_child(_tab_lan_btn)

	_tab_online_btn = UrbanTheme.make_button("Online, with a code", "secondary", 68, 25, 22)
	_tab_online_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_online_btn.pressed.connect(func() -> void: _activate_mode("online", _role))
	t_row.add_child(_tab_online_btn)

	var r_row := HBoxContainer.new()
	r_row.add_theme_constant_override("separation", 10)
	sbox.add_child(r_row)
	sbox.add_child(t_row)

	_tab_host_btn = UrbanTheme.make_button("Start a table", "secondary", 76, 28, 22)
	_tab_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_host_btn.pressed.connect(func() -> void: _activate_mode(_transport, "host"))
	r_row.add_child(_tab_host_btn)

	_tab_join_btn = UrbanTheme.make_button("Join a table", "secondary", 76, 28, 22)
	_tab_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_join_btn.pressed.connect(func() -> void: _activate_mode(_transport, "join"))
	r_row.add_child(_tab_join_btn)

	_status_banner = UrbanTheme.make_label("", 23, UrbanTheme.INK_UMBER, "body")
	_status_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sbox.add_child(_status_banner)

	# 2. Host Info Card (Shows Local IP/Port for LAN OR 6-char Room Code for Online)
	var hcard := UrbanTheme.make_glass_card("dark", 22, 24)
	_host_info_card = hcard["panel"]
	body.add_child(_host_info_card)
	var hbox: VBoxContainer = hcard["vbox"]
	hbox.add_theme_constant_override("separation", 8)

	_host_code_lbl = UrbanTheme.make_label("", 64, UrbanTheme.GOLD_BRIGHT, "display")
	_host_code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hbox.add_child(_host_code_lbl)

	_host_addr_lbl = UrbanTheme.make_label("", 23, UrbanTheme.IVORY_MUTED, "body")
	_host_addr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_copy_button = UrbanTheme.make_button("Copy invite", "gold", 72, 27, 24)
	_copy_button.pressed.connect(_on_copy_invite_pressed)

	_host_tip_lbl = UrbanTheme.make_label("", 24, UrbanTheme.SURFACE_IVORY, "body")
	_host_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hbox.add_child(_host_tip_lbl)
	hbox.add_child(_copy_button)
	hbox.add_child(_host_addr_lbl)

	# 3. Mode & Table Size Card (Host only)
	var config_card := UrbanTheme.make_glass_card("base", 18, 22)
	_config_card = config_card["panel"]
	body.add_child(_config_card)
	var cbox: VBoxContainer = config_card["vbox"]
	cbox.add_child(UrbanTheme.make_label("Players", 27, UrbanTheme.INK_ESPRESSO, "ui"))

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
	_mode_picker.visible = _mode_picker.item_count > 1  # nothing to choose with one mode
	pickers.add_child(_mode_picker)

	_count_picker = OptionButton.new()
	_count_picker.focus_mode = Control.FOCUS_NONE
	_count_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_picker.custom_minimum_size = Vector2(0, 72)
	_count_picker.add_theme_font_override("font", UrbanTheme.font_ui())
	_count_picker.add_theme_font_size_override("font_size", 26)
	_count_picker.get_popup().add_theme_font_size_override("font_size", 28)
	_count_picker.get_popup().add_theme_constant_override("v_separation", 22)
	UrbanTheme.apply_button_variant(_count_picker, "secondary", 20)
	_count_picker.item_selected.connect(_on_config_changed)
	pickers.add_child(_count_picker)

	# 4. Join Panel (LAN Discovery + Manual IP OR Online Code)
	var jcard := UrbanTheme.make_glass_card("elevated", 22, 24)
	_join_card = jcard["panel"]
	body.add_child(_join_card)
	var jbox: VBoxContainer = jcard["vbox"]

	# 4a. LAN Join sub-container
	_lan_join_box = VBoxContainer.new()
	_lan_join_box.add_theme_constant_override("separation", 12)
	jbox.add_child(_lan_join_box)

	_lan_join_box.add_child(UrbanTheme.make_label("Tables near you", 27, UrbanTheme.INK_ESPRESSO, "ui"))
	var lan_well := UrbanTheme.make_inset_well(14, 16)
	_lan_join_box.add_child(lan_well["panel"])
	_lan_list_box = lan_well["vbox"]
	_lan_list_box.add_theme_constant_override("separation", 10)

	_lan_join_box.add_child(UrbanTheme.make_label("Not showing up? Type the host's address", 24, UrbanTheme.INK_UMBER, "body"))
	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 10)
	_lan_join_box.add_child(ip_row)

	_ip_input = LineEdit.new()
	_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip_input.custom_minimum_size = Vector2(0, 72)
	_ip_input.placeholder_text = "192.168.43.1"
	UrbanTheme.style_line_edit(_ip_input)
	_ip_input.add_theme_font_size_override("font_size", 26)
	ip_row.add_child(_ip_input)

	_port_input = LineEdit.new()
	_port_input.custom_minimum_size = Vector2(130, 72)
	_port_input.text = "7350"
	UrbanTheme.style_line_edit(_port_input)
	_port_input.add_theme_font_size_override("font_size", 26)
	ip_row.add_child(_port_input)

	var connect_ip_btn := UrbanTheme.make_button("Join this address", "secondary", 72, 26, 24)
	connect_ip_btn.pressed.connect(_on_connect_lan_ip_pressed)
	_lan_join_box.add_child(connect_ip_btn)

	# 4b. Online Join sub-container
	_online_join_box = VBoxContainer.new()
	_online_join_box.add_theme_constant_override("separation", 12)
	jbox.add_child(_online_join_box)

	_online_join_box.add_child(UrbanTheme.make_label("Type the code your friend sent", 27, UrbanTheme.INK_ESPRESSO, "ui"))
	_code_input = LineEdit.new()
	_code_input.custom_minimum_size = Vector2(0, 92)
	_code_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_input.max_length = 8
	_code_input.placeholder_text = "KAD492"
	UrbanTheme.style_line_edit(_code_input)
	_code_input.add_theme_font_override("font", UrbanTheme.font_display())
	_code_input.add_theme_font_size_override("font_size", 46)
	_online_join_box.add_child(_code_input)

	var join_code_btn := UrbanTheme.make_button("Join table", "terracotta", 80, 29, 26)
	join_code_btn.pressed.connect(_on_join_online_code_pressed)
	_online_join_box.add_child(join_code_btn)

	# 5. Seats Roster Card
	_seats_header_lbl = UrbanTheme.make_label("At the table", 30, UrbanTheme.INK_ESPRESSO, "display")
	body.add_child(_seats_header_lbl)
	var seat_card := UrbanTheme.make_glass_card("elevated", 18, 22)
	_seat_panel = seat_card["panel"]
	_seat_list = seat_card["vbox"]
	_seat_list.add_theme_constant_override("separation", 12)
	body.add_child(_seat_panel)

	# 6. Sticky Footer
	var fcol := UrbanTheme.make_footer(main_vbox)
	_footer = fcol.get_parent().get_parent()

	_blocker_label = Label.new()
	_blocker_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blocker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blocker_label.add_theme_font_override("font", UrbanTheme.font_ui())
	_blocker_label.add_theme_font_size_override("font_size", 24)
	_blocker_label.add_theme_color_override("font_color", UrbanTheme.AMBER_TEXT)
	fcol.add_child(_blocker_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	fcol.add_child(buttons)

	_bots_button = UrbanTheme.make_button("Fill with bots", "secondary", 84, 26, 24)
	_bots_button.pressed.connect(_on_fill_bots_pressed)
	buttons.add_child(_bots_button)

	_ready_button = UrbanTheme.make_button("I'm ready", "gold", 84, 30, 26)
	_ready_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ready_button.pressed.connect(_on_toggle_guest_ready)
	buttons.add_child(_ready_button)

	_start_button = UrbanTheme.make_button("Start match", "gold", 84, 30, 26)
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
		_status_message = "Connecting..."

	if _role == "host":
		if _transport == "lan":
			_net().host_lan_room(_room)
			if _net().is_host():
				_status_message = "Your table is open."
		else:
			_status_message = "Getting a code..."
			_net().host_online_room(_room.mode_id, _room.player_count())
	else:
		if _transport == "lan":
			_net().start_lan_discovery_listen()
			_status_message = "Both phones must be on the same Wi-Fi or hotspot."
		else:
			_status_message = ""

	_refresh()


func _on_room_changed() -> void:
	if _role == "host" and _transport == "lan" and _net().is_host() and _room != null:
		_net().sync_room_to_peers(_room)
	_refresh()


func _on_net_status(status_text: String, _is_connected: bool) -> void:
	_status_is_error = false
	# The network layer reports addresses; the player only needs to know it is working
	if status_text.begins_with("Connecting"):
		_status_message = "Connecting..."
	elif not status_text.begins_with("Connected to ws"):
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
	_status_message = OnlineWaitScreen.friendly_error(message)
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
			if _back_from_match and not _guest_ready and _transport == "lan":
				# Coming back to the lobby already says "again", so no second tap is needed
				_back_from_match = false
				_guest_ready = true
				_net().send_guest_ready(true)
		_status_is_error = false
		_status_message = "You're in. Tap \"I'm ready\"."
	else:
		_status_is_error = false
		if _transport == "online":
			_status_message = "Your table is open."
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

	UrbanTheme.apply_button_variant(_tab_lan_btn, "primary" if _transport == "lan" else "secondary", 22)
	UrbanTheme.apply_button_variant(_tab_online_btn, "primary" if _transport == "online" else "secondary", 22)
	UrbanTheme.apply_button_variant(_tab_host_btn, "terracotta" if _role == "host" else "secondary", 22)
	UrbanTheme.apply_button_variant(_tab_join_btn, "terracotta" if _role == "join" else "secondary", 22)

	_status_banner.text = _status_message
	_status_banner.visible = not _status_message.is_empty()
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
		var has_code := not _room.room_code.is_empty()
		_host_code_lbl.text = _room.room_code if has_code else "- - -"
		_copy_button.disabled = not has_code
		_host_addr_lbl.visible = _transport == "lan"
		if _transport == "lan":
			_host_addr_lbl.text = "Address, if they need it: %s" % _host_address()
			_host_tip_lbl.text = "Friends on the same Wi-Fi or hotspot tap Join a table and pick this code."
		else:
			_host_tip_lbl.text = "Send this code to your friends. They join from any network."

	_refresh_pickers()
	_refresh_lan_list()
	_refresh_seats()

	var seated := _room.seats.filter(func(s: Seat) -> bool: return s.kind != Seat.Kind.EMPTY).size()
	_header_right_lbl.text = "%d of %d here" % [seated, _room.player_count()] if show_roster else ""
	_footer.visible = show_roster

	# One empty seat already has its own "Add bot" button
	_bots_button.visible = is_host and _transport != "online" and _room.player_count() - seated > 1
	_start_button.visible = is_host
	_ready_button.visible = _joined_as_guest

	if is_host:
		var blocker := _room.start_blocker()
		_start_button.disabled = blocker != ""
		_blocker_label.visible = blocker != ""
		_blocker_label.text = "Waiting for friends to join" if _transport == "online" and _room.has_empty_seat() else blocker
		_bots_button.disabled = not _room.has_empty_seat()
	elif _joined_as_guest:
		_blocker_label.visible = true
		_blocker_label.text = ("%s starts the match when everyone is ready" % _room.seats[0].display_name) if not _room.seats.is_empty() else "Waiting for the host"
		_ready_button.text = "Ready. Tap to undo" if _guest_ready else "I'm ready"
		UrbanTheme.apply_button_variant(_ready_button, "secondary" if _guest_ready else "gold", 26)
	else:
		_blocker_label.visible = false


func _host_address() -> String:
	if not _room.host_address.is_empty():
		return _room.host_address
	return "%s:%d" % [_net().get_lan_ip(), _net().active_port]


func _on_copy_invite_pressed() -> void:
	var how := "open Kadi, tap With friends, then Join a table"
	var text := "Join my Kadi table! Code %s. " % _room.room_code
	if _transport == "lan":
		text += "Get on the same Wi-Fi, %s and pick this code." % how
	else:
		text += "To join: %s, choose Online and type the code." % how
	DisplayServer.clipboard_set(text)
	_copy_button.text = "Copied. Paste it in your chat"
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		if is_instance_valid(_copy_button):
			_copy_button.text = "Copy invite"
	)


# A friend who drops out must free their seat, or the next match starts without them.
func _on_peer_left(_peer_id: int, user_id: String) -> void:
	if _role != "host" or _room == null or _room.state != Room.State.OPEN:
		return
	var index := _room.seat_of(user_id)
	if index != -1 and _room.seats[index].kind == Seat.Kind.JOINED:
		_status_message = "%s left the table." % _room.seats[index].display_name
		_room.remove_guest(_room.host_id, user_id)


func _refresh_lan_list() -> void:
	_clear_children(_lan_list_box)
	if _discovered_rooms.is_empty():
		var empty_lbl := UrbanTheme.make_label(
			"Looking for tables... Ask your friend to tap Start a table.",
			24,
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

		var lbl := UrbanTheme.make_label("%s's table\n%s, %d of %d players" % [hname, code, cur, mx], 24, UrbanTheme.INK_ESPRESSO, "ui")
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var join_btn := _row_button("Join", func() -> void:
			_status_is_error = false
			_status_message = "Joining %s's table..." % hname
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
		label.text = _seat_text(seat)
		label.clip_text = true
		row.custom_minimum_size.y = 64
		row.add_child(UrbanTheme.make_icon("bot" if seat.kind == Seat.Kind.BOT else "person", 36, UrbanTheme.LIP_NEUTRAL if seat.kind == Seat.Kind.EMPTY else UrbanTheme.ACCENT_TERRACOTTA))
		label.add_theme_font_override("font", UrbanTheme.font_ui())
		label.add_theme_font_size_override("font_size", 27)
		label.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO if seat.kind != Seat.Kind.EMPTY else UrbanTheme.INK_MUTED)
		row.add_child(label)

		match seat.kind:
			Seat.Kind.EMPTY:
				if is_host and _transport != "online":
					row.add_child(_row_button("Add bot", _on_add_bot_pressed.bind(i), "secondary"))
			Seat.Kind.INVITED:
				if is_host:
					row.add_child(_row_button("Cancel", _on_remove_guest_pressed.bind(seat.user_id), "ghost"))
			Seat.Kind.JOINED:
				if is_host and _transport != "online":
					row.add_child(_row_button("Remove", _on_remove_guest_pressed.bind(seat.user_id), "ghost"))
				elif not is_host:
					var tag := UrbanTheme.make_label("Ready" if seat.ready else "Not ready", 23, UrbanTheme.ACCENT_TERRACOTTA if seat.ready else UrbanTheme.INK_MUTED, "condensed")
					row.add_child(tag)
			Seat.Kind.BOT:
				if is_host:
					row.add_child(_row_button("Remove", _on_remove_bot_pressed.bind(i), "ghost"))
			Seat.Kind.HOST:
				var host_tag := UrbanTheme.make_label("Host", 23, UrbanTheme.ACCENT_OXBLOOD, "condensed")
				host_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				row.add_child(host_tag)
		_seat_list.add_child(row)


func _seat_text(seat: Seat) -> String:
	match seat.kind:
		Seat.Kind.EMPTY:
			return "Open seat"
		Seat.Kind.HOST:
			return "%s" % seat.display_name
		Seat.Kind.INVITED:
			return "%s (invited)" % seat.display_name
		Seat.Kind.JOINED:
			return "%s (%s)" % [seat.display_name, "ready" if seat.ready else "not ready"]
		Seat.Kind.BOT:
			return seat.display_name
		_:
			return ""


func _row_button(text: String, callback: Callable, variant: String = "secondary") -> Button:
	var button := UrbanTheme.make_button(text, variant, 60, 23, 18)
	button.custom_minimum_size = Vector2(142, 60)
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
	_status_message = "Connecting..."
	_net().join_lan_room(_ip_input.text.strip_edges(), port)
	_refresh()


func _on_join_online_code_pressed() -> void:
	_status_is_error = false
	_status_message = "Joining table %s..." % _code_input.text.strip_edges().to_upper()
	_net().join_online_room(_code_input.text)
	_refresh()


func _on_toggle_guest_ready() -> void:
	_back_from_match = false  # from here on it is the player's own choice
	if _transport == "online" and not _net().is_network_active():
		_status_is_error = true
		_status_message = "The connection was lost. Join the table again."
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
			_status_message = "The connection was lost. Start the table again."
			_refresh()
			return
		_status_is_error = false
		_status_message = "Dealing..."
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
