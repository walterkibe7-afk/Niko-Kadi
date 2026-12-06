class_name ClassicSoloScreen
extends Control

signal back_requested
signal solo_table_requested

var _difficulty: String = "hard"
var _bot_count: int = 1
var _easy_btn: Button
var _hard_btn: Button
var _count_buttons: Array[Button] = []
var _north_lbl: Label
var _west_lbl: Label
var _east_lbl: Label
var _seats_header_lbl: Label
var _start_btn: Button


func _ready() -> void:
	assert(RoomSession.is_installed(), "RoomSession.install must run before Solo setup opens")
	_build_ui()
	_refresh()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "classic_solo", 56)
	var hdr := UrbanTheme.make_sub_header("SOLO VS BOTS", "Classic", "OFFLINE", func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)
	body.add_child(UrbanTheme.make_label("BOT INTELLIGENCE", 20, UrbanTheme.INK_UMBER, "ui"))

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 12)
	body.add_child(diff_row)

	_easy_btn = UrbanTheme.make_button("Easy · SimpleBot", "secondary", 68, 22, 22)
	_easy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_easy_btn.pressed.connect(func() -> void:
		_difficulty = "easy"
		_refresh()
	)
	diff_row.add_child(_easy_btn)

	_hard_btn = UrbanTheme.make_button("Hard · SmartBot", "primary", 68, 22, 22)
	_hard_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hard_btn.pressed.connect(func() -> void:
		_difficulty = "hard"
		_refresh()
	)
	diff_row.add_child(_hard_btn)

	_seats_header_lbl = UrbanTheme.make_label("OPPONENTS · 2-PLAYER TABLE", 20, UrbanTheme.INK_UMBER, "ui")
	body.add_child(_seats_header_lbl)

	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 12)
	body.add_child(count_row)
	_count_buttons.clear()
	for cnt in [1, 2, 3]:
		var btn := UrbanTheme.make_button("%d Bot%s (%dP)" % [cnt, "s" if cnt > 1 else "", cnt + 1], "secondary", 68, 21, 22)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bot_n: int = cnt
		btn.pressed.connect(func() -> void:
			_bot_count = bot_n
			_refresh()
		)
		count_row.add_child(btn)
		_count_buttons.append(btn)

	var preview := UrbanTheme.make_badged_card("SEAT PREVIEW", "slate", "elevated", 22, 24)
	body.add_child(preview["root"])
	var pbox: VBoxContainer = preview["vbox"]

	var well := UrbanTheme.make_inset_well(20, 18)
	pbox.add_child(well["panel"])
	var wbox: VBoxContainer = well["vbox"]
	wbox.add_theme_constant_override("separation", 22)

	_north_lbl = UrbanTheme.make_label("Bot 1 · North", 22, UrbanTheme.INK_ESPRESSO, "ui")
	_north_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wbox.add_child(_north_lbl)

	var mid_row := HBoxContainer.new()
	mid_row.add_theme_constant_override("separation", 12)
	wbox.add_child(mid_row)
	_west_lbl = UrbanTheme.make_label("Open", 21, UrbanTheme.INK_MUTED, "ui")
	_west_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_row.add_child(_west_lbl)
	var center_lbl := UrbanTheme.make_label("DECK", 21, UrbanTheme.ACCENT_OXBLOOD, "condensed")
	center_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid_row.add_child(center_lbl)
	_east_lbl = UrbanTheme.make_label("Open", 21, UrbanTheme.INK_MUTED, "ui")
	_east_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_east_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mid_row.add_child(_east_lbl)

	var prog := get_node("/root/Progression")
	var south_lbl := UrbanTheme.make_label("%s · South" % str(prog.player_name), 22, UrbanTheme.ACCENT_OXBLOOD, "ui")
	south_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wbox.add_child(south_lbl)

	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(UrbanTheme.BG_WARM_CREAM, 0.96), Color(UrbanTheme.INK_ESPRESSO, 0.22), 0, 2, 0.0))
	main_vbox.add_child(footer)
	var fm := MarginContainer.new()
	fm.add_theme_constant_override("margin_left", 20)
	fm.add_theme_constant_override("margin_right", 20)
	fm.add_theme_constant_override("margin_top", 14)
	fm.add_theme_constant_override("margin_bottom", 22)
	footer.add_child(fm)

	_start_btn = UrbanTheme.make_button("▶  Start Solo Match (2 Players)", "terracotta", 70, 24, 26)
	_start_btn.pressed.connect(_on_start_pressed)
	fm.add_child(_start_btn)


func _refresh() -> void:
	UrbanTheme.apply_button_variant(_easy_btn, "primary" if _difficulty == "easy" else "secondary", 22)
	UrbanTheme.apply_button_variant(_hard_btn, "oxblood" if _difficulty == "hard" else "secondary", 22)

	for i in range(_count_buttons.size()):
		var is_sel := (i + 1) == _bot_count
		UrbanTheme.apply_button_variant(_count_buttons[i], "primary" if is_sel else "secondary", 22)

	var total := _bot_count + 1
	_seats_header_lbl.text = "OPPONENTS · %d-PLAYER TABLE" % total
	_start_btn.text = "▶  Start Solo Match (%d Players)" % total

	match _bot_count:
		1:
			_north_lbl.text = "Bot 1 · North"
			_west_lbl.text = "Open"
			_east_lbl.text = "Open"
		2:
			_north_lbl.text = "Open"
			_west_lbl.text = "Bot 1 (W)"
			_east_lbl.text = "Bot 2 (E)"
		3:
			_north_lbl.text = "Bot 2 · North"
			_west_lbl.text = "Bot 1 (W)"
			_east_lbl.text = "Bot 3 (E)"


func _on_start_pressed() -> void:
	_start_btn.disabled = true
	var setup := RoomSession.service.create_solo(ModeCatalog.CLASSIC, _bot_count + 1)
	setup.bot_difficulty = _difficulty
	setup.origin_mode = "solo"
	Dashboard.set_match_setup(setup)
	solo_table_requested.emit()
