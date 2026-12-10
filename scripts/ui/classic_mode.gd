class_name ClassicModeScreen
extends Control

signal back_requested
signal quick_play_requested
signal solo_setup_requested
signal friends_requested
signal online_requested
signal navigate_requested(screen_id: String)

func _ready() -> void:
	assert(RoomSession.is_installed(), "RoomSession.install must run before Classic Mode opens")
	_build_ui()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "classic_mode", 56)
	var hdr := UrbanTheme.make_sub_header("CLASSIC MODE", "Hub", "4 MODES", func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)

	# 1. Quick Play Category Card
	var qp_wrap := UrbanTheme.make_badged_card("MATCHMAKING", "oxblood", "elevated", 22, 24)
	body.add_child(qp_wrap["root"])
	var qp_box: VBoxContainer = qp_wrap["vbox"]
	qp_box.add_child(UrbanTheme.make_label("QUICK PLAY", 34, UrbanTheme.INK_ESPRESSO, "display"))
	var qp_desc := UrbanTheme.make_label(
		"Casual matchmaking. Searches for players and auto-fills empty seats with bots after 20s.",
		20,
		UrbanTheme.INK_UMBER,
		"body"
	)
	qp_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	qp_box.add_child(qp_desc)

	var qp_row := HBoxContainer.new()
	qp_row.add_theme_constant_override("separation", 12)
	qp_box.add_child(qp_row)

	var qp_count_picker := OptionButton.new()
	qp_count_picker.focus_mode = Control.FOCUS_NONE
	qp_count_picker.custom_minimum_size = Vector2(156, 66)
	qp_count_picker.add_theme_font_override("font", UrbanTheme.font_ui())
	qp_count_picker.add_theme_font_size_override("font_size", 21)
	UrbanTheme.apply_button_variant(qp_count_picker, "secondary", 22)
	qp_count_picker.add_item("2 Players")
	qp_count_picker.add_item("3 Players")
	qp_count_picker.add_item("4 Players")
	qp_count_picker.selected = 0
	qp_row.add_child(qp_count_picker)

	var qp_btn := UrbanTheme.make_button("Open Quick Play", "terracotta", 66, 23, 24)
	qp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qp_btn.pressed.connect(func() -> void: _on_quick_play_pressed(qp_count_picker.selected + 2))
	qp_row.add_child(qp_btn)

	# 2. Solo vs Bots Category Card
	var solo_wrap := UrbanTheme.make_badged_card("OFFLINE PRACTICE", "espresso", "elevated", 22, 24)
	body.add_child(solo_wrap["root"])
	var solo_box: VBoxContainer = solo_wrap["vbox"]
	solo_box.add_child(UrbanTheme.make_label("SOLO VS BOTS", 34, UrbanTheme.INK_ESPRESSO, "display"))
	var solo_desc := UrbanTheme.make_label(
		"Choose Easy or Hard AI intelligence and configure 1 to 3 bots across compass seats.",
		20,
		UrbanTheme.INK_UMBER,
		"body"
	)
	solo_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	solo_box.add_child(solo_desc)
	var solo_btn := UrbanTheme.make_button("Configure Solo Match", "primary", 66, 23, 24)
	solo_btn.pressed.connect(func() -> void: solo_setup_requested.emit())
	solo_box.add_child(solo_btn)

	# 3. Play with Friends Category Card
	var friends_wrap := UrbanTheme.make_badged_card("PRIVATE LOBBY", "slate", "elevated", 22, 24)
	body.add_child(friends_wrap["root"])
	var friends_box: VBoxContainer = friends_wrap["vbox"]
	friends_box.add_child(UrbanTheme.make_label("PLAY WITH FRIENDS", 34, UrbanTheme.INK_ESPRESSO, "display"))
	var friends_desc := UrbanTheme.make_label(
		"Host a 2–4 player room, invite friends from your roster, or fill empty seats with bots.",
		20,
		UrbanTheme.INK_UMBER,
		"body"
	)
	friends_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	friends_box.add_child(friends_desc)
	var friends_btn := UrbanTheme.make_button("Open Friends Lobby", "secondary", 66, 23, 24)
	friends_btn.pressed.connect(func() -> void: friends_requested.emit())
	friends_box.add_child(friends_btn)

	# 4. Dedicated Server Matchmaking
	var online_wrap := UrbanTheme.make_badged_card("DEDICATED SERVER", "terracotta", "elevated", 22, 24)
	body.add_child(online_wrap["root"])
	var online_box: VBoxContainer = online_wrap["vbox"]
	online_box.add_child(UrbanTheme.make_label("PLAY ONLINE", 34, UrbanTheme.INK_ESPRESSO, "display"))
	var online_desc := UrbanTheme.make_label(
		"Connect to the dedicated server and wait for an opponent.",
		20,
		UrbanTheme.INK_UMBER,
		"body"
	)
	online_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	online_box.add_child(online_desc)
	var online_btn := UrbanTheme.make_button("Find Online Match", "terracotta", 66, 23, 24)
	online_btn.pressed.connect(func() -> void: online_requested.emit())
	online_box.add_child(online_btn)

	main_vbox.add_child(UrbanTheme.make_bottom_nav("dashboard", func(id: String) -> void: navigate_requested.emit(id)))


func _on_quick_play_pressed(player_count: int) -> void:
	Dashboard.start_quick_play(ModeCatalog.CLASSIC, player_count)
	quick_play_requested.emit()
