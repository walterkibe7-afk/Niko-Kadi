class_name ClassicOnlineScreen
extends Control

signal back_requested
signal play_requested(use_smart_bot: bool, player_count: int, is_ranked: bool)

var _room_code: String = "NK-4829"
var _is_host_mode: bool = true
var _seats: Array[Dictionary] = []

var _seat_count_lbl: Label
var _room_lbl: Label
var _join_input: LineEdit
var _host_box: Control
var _join_box: Control
var _roster_vbox: VBoxContainer
var _start_btn: Button


func _ready() -> void:
	var prog := get_node_or_null("/root/Progression")
	var host_name := "Player" if prog == null else str(prog.player_name)
	_seats = [
		{"idx": 0, "type": "host", "name": host_name, "ready": true},
		{"idx": 1, "type": "bot", "name": "SmartBot_1", "ready": true},
		{"idx": 2, "type": "empty", "name": "Open Seat", "ready": false},
		{"idx": 3, "type": "empty", "name": "Open Seat", "ready": false},
	]
	_build_ui()
	_refresh_roster()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "classic_online", 58)
	var hdr := UrbanTheme.make_header_panel("ONLINE LOBBY", "Back", "2/4 SEATS", func() -> void: back_requested.emit())
	_seat_count_lbl = hdr["right_label"]
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)

	var net_node := get_node_or_null("/root/Network")
	var net_card := UrbanTheme.make_glass_card("slate", 18, 20)
	body.add_child(net_card["panel"])
	var net_lbl := UrbanTheme.make_label(
		"NetworkManager (/root/Network): %s" % ("Connected" if net_node != null else "Ready for /root/Network autoload — bot backfill active"),
		16,
		UrbanTheme.INK_UMBER,
		"body"
	)
	net_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	net_card["vbox"].add_child(net_lbl)

	# Host / Join Switcher
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	body.add_child(mode_row)
	var host_btn := UrbanTheme.make_button("HOST ROOM", "primary", 56, 18, 24)
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var join_btn := UrbanTheme.make_button("JOIN BY CODE", "secondary", 56, 18, 24)
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.pressed.connect(func() -> void:
		_is_host_mode = true
		UrbanTheme.apply_button_variant(host_btn, "primary", 24)
		UrbanTheme.apply_button_variant(join_btn, "secondary", 24)
		_host_box.visible = true
		_join_box.visible = false
	)
	join_btn.pressed.connect(func() -> void:
		_is_host_mode = false
		UrbanTheme.apply_button_variant(host_btn, "secondary", 24)
		UrbanTheme.apply_button_variant(join_btn, "primary", 24)
		_host_box.visible = false
		_join_box.visible = true
	)
	mode_row.add_child(host_btn)
	mode_row.add_child(join_btn)

	# Host Card
	var hcard := UrbanTheme.make_glass_card("base", 18, 20)
	_host_box = hcard["panel"]
	body.add_child(_host_box)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hcard["vbox"].add_child(hrow)
	var rcol := VBoxContainer.new()
	rcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(rcol)
	rcol.add_child(UrbanTheme.make_label("ROOM ID", 15, UrbanTheme.INK_MUTED, "ui"))
	_room_lbl = UrbanTheme.make_label(_room_code, 32, UrbanTheme.INK_ESPRESSO, "condensed")
	rcol.add_child(_room_lbl)
	var invite_btn := UrbanTheme.make_button("Copy Invite", "secondary", 52, 17, 22)
	invite_btn.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_room_code)
		invite_btn.text = "Copied!"
	)
	hrow.add_child(invite_btn)
	var new_code_btn := UrbanTheme.make_button("New", "ghost", 52, 17, 22)
	new_code_btn.pressed.connect(func() -> void:
		_room_code = "NK-%d" % randi_range(1000, 9999)
		_room_lbl.text = _room_code
		invite_btn.text = "Copy Invite"
	)
	hrow.add_child(new_code_btn)

	# Join Input
	var jcard := UrbanTheme.make_glass_card("base", 18, 20)
	_join_box = jcard["panel"]
	_join_box.visible = false
	body.add_child(_join_box)
	var jrow := HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 10)
	jcard["vbox"].add_child(jrow)
	_join_input = LineEdit.new()
	_join_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_input.placeholder_text = "Enter Room ID (NK-4829)"
	_join_input.add_theme_stylebox_override("normal", UrbanTheme.make_panel_style(UrbanTheme.SURFACE_IVORY, UrbanTheme.BORDER_INK, 14, 2, 0.0))
	_join_input.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)
	jrow.add_child(_join_input)
	var enter_code_btn := UrbanTheme.make_button("JOIN", "primary", 56, 18, 24)
	enter_code_btn.pressed.connect(func() -> void:
		if not _join_input.text.strip_edges().is_empty():
			_room_code = _join_input.text.strip_edges().to_upper()
			_room_lbl.text = _room_code
		_host_box.visible = true
		_join_box.visible = false
	)
	jrow.add_child(enter_code_btn)

	body.add_child(UrbanTheme.make_label("TABLE ROSTER (2–4 PARTICIPANTS)", 16, UrbanTheme.INK_UMBER, "ui"))
	_roster_vbox = VBoxContainer.new()
	_roster_vbox.add_theme_constant_override("separation", 10)
	body.add_child(_roster_vbox)

	# Bottom Start
	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(UrbanTheme.BG_WARM_CREAM, 0.92), Color(UrbanTheme.INK_ESPRESSO, 0.14), 0, 1, 0.0))
	main_vbox.add_child(footer)
	var fm := MarginContainer.new()
	fm.add_theme_constant_override("margin_left", 20)
	fm.add_theme_constant_override("margin_right", 20)
	fm.add_theme_constant_override("margin_top", 14)
	fm.add_theme_constant_override("margin_bottom", 24)
	footer.add_child(fm)

	_start_btn = UrbanTheme.make_button("▶  START MATCH (2 SEATS)", "primary", 70, 21, 28)
	_start_btn.pressed.connect(func() -> void:
		var filled := _filled_seat_count()
		play_requested.emit(true, filled, false)
	)
	fm.add_child(_start_btn)


func _filled_seat_count() -> int:
	var n := 0
	for s in _seats:
		if str(s["type"]) != "empty":
			n += 1
	return n


func _refresh_roster() -> void:
	for c in _roster_vbox.get_children():
		c.queue_free()

	var filled := 0
	var all_ready := true
	for i in range(_seats.size()):
		var seat := _seats[i]
		var stype := str(seat["type"])
		if stype != "empty":
			filled += 1
			if not bool(seat["ready"]):
				all_ready = false

		var card := UrbanTheme.make_glass_card("elevated" if stype != "empty" else "base", 16, 18)
		_roster_vbox.add_child(card["panel"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card["vbox"].add_child(row)

		var idx_badge := UrbanTheme.make_button("S%d" % (i + 1), "ghost", 52, 18, 22)
		idx_badge.custom_minimum_size = Vector2(56, 52)
		idx_badge.disabled = true
		row.add_child(idx_badge)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UrbanTheme.make_label(str(seat["name"]), 22, UrbanTheme.INK_ESPRESSO, "ui"))
		info.add_child(UrbanTheme.make_label("OPEN SEAT" if stype == "empty" else ("READY" if bool(seat["ready"]) else "STANDBY"), 15, UrbanTheme.INK_MUTED, "condensed"))

		if stype == "empty":
			var add_bot := UrbanTheme.make_button("+ Add Bot", "secondary", 52, 17, 22)
			var seat_idx := i
			add_bot.pressed.connect(func() -> void:
				_seats[seat_idx] = {"idx": seat_idx, "type": "bot", "name": "SmartBot_%d" % seat_idx, "ready": true}
				_refresh_roster()
			)
			row.add_child(add_bot)
		else:
			var rdy_btn := UrbanTheme.make_button("Ready" if bool(seat["ready"]) else "Standby", "primary" if bool(seat["ready"]) else "ghost", 52, 15, 22)
			var seat_idx := i
			rdy_btn.pressed.connect(func() -> void:
				_seats[seat_idx]["ready"] = not bool(_seats[seat_idx]["ready"])
				_refresh_roster()
			)
			row.add_child(rdy_btn)
			if i != 0:
				var rm_btn := UrbanTheme.make_button("✕", "ghost", 52, 17, 22)
				rm_btn.pressed.connect(func() -> void:
					_seats[seat_idx] = {"idx": seat_idx, "type": "empty", "name": "Open Seat", "ready": false}
					_refresh_roster()
				)
				row.add_child(rm_btn)

	_seat_count_lbl.text = "%d/4 SEATS" % filled
	_start_btn.text = "▶  START MATCH (%d SEATS)" % filled
	_start_btn.disabled = filled < 2 or not all_ready
