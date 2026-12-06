class_name ProfileScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)

var _coins_lbl: Label
var _avatar_btn: Button
var _avatar_picker: GridContainer
var _name_input: LineEdit
var _rank_sub_lbl: Label
var _xp_bar: ProgressBar
var _xp_lbl: Label
var _stat_labels: Array[Label] = []
var _fav_arena_lbl: Label
var _fav_deck_lbl: Label
var _achievements_vbox: VBoxContainer


func _ready() -> void:
	_build_ui()
	_refresh()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "profile", 56)
	var hdr := UrbanTheme.make_header_panel("PLAYER PROFILE", "Hub", "250 C", func() -> void: back_requested.emit())
	_coins_lbl = hdr["right_label"]
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)

	var id_wrap := UrbanTheme.make_badged_card("CALLSIGN", "espresso", "elevated", 20, 24)
	body.add_child(id_wrap["root"])
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 16)
	id_wrap["vbox"].add_child(id_row)

	_avatar_btn = UrbanTheme.make_button("A", "primary", 86, 36, 43)
	_avatar_btn.custom_minimum_size = Vector2(86, 86)
	_avatar_btn.pressed.connect(func() -> void: _avatar_picker.visible = not _avatar_picker.visible)
	id_row.add_child(_avatar_btn)

	var id_col := VBoxContainer.new()
	id_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_col.add_theme_constant_override("separation", 8)
	id_row.add_child(id_col)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	id_col.add_child(name_row)

	_name_input = LineEdit.new()
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.max_length = 18
	_name_input.custom_minimum_size = Vector2(0, 56)
	_name_input.add_theme_font_override("font", UrbanTheme.font_ui())
	_name_input.add_theme_font_size_override("font_size", 22)
	_name_input.add_theme_stylebox_override("normal", UrbanTheme.make_panel_style(UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 16, 2, 0.0))
	_name_input.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)
	_name_input.text_submitted.connect(func(_t: String) -> void: _on_save_name())
	name_row.add_child(_name_input)

	var save_btn := UrbanTheme.make_button("Save", "oxblood", 56, 21, 20)
	save_btn.custom_minimum_size = Vector2(104, 56)
	save_btn.pressed.connect(_on_save_name)
	name_row.add_child(save_btn)

	_rank_sub_lbl = UrbanTheme.make_label("LVL 1 · BRONZE · 1180 RP", 20, UrbanTheme.ACCENT_OXBLOOD, "condensed")
	id_col.add_child(_rank_sub_lbl)
	_xp_bar = UrbanTheme.make_progress_bar(10.0, UrbanTheme.INK_ESPRESSO, 12)
	id_col.add_child(_xp_bar)
	_xp_lbl = UrbanTheme.make_label("0 / 100 XP TO LEVEL 2", 18, UrbanTheme.INK_MUTED, "condensed")
	id_col.add_child(_xp_lbl)

	_avatar_picker = GridContainer.new()
	_avatar_picker.columns = 2
	_avatar_picker.visible = false
	_avatar_picker.add_theme_constant_override("h_separation", 10)
	_avatar_picker.add_theme_constant_override("v_separation", 10)
	id_wrap["vbox"].add_child(_avatar_picker)
	for opt in UrbanTheme.AVATAR_OPTIONS:
		var ab := UrbanTheme.make_button("%s  %s" % [str(opt["glyph"]), str(opt["label"])], "secondary", 62, 20, 18)
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var av_id: String = str(opt["id"])
		ab.pressed.connect(func() -> void:
			get_node("/root/Progression").set_avatar_id(av_id)
			_avatar_picker.visible = false
			_refresh()
		)
		_avatar_picker.add_child(ab)

	var stat_well := UrbanTheme.make_inset_well(16, 20)
	body.add_child(stat_well["panel"])
	var stat_grid := GridContainer.new()
	stat_grid.columns = 3
	stat_grid.add_theme_constant_override("h_separation", 12)
	stat_grid.add_theme_constant_override("v_separation", 16)
	stat_well["vbox"].add_child(stat_grid)
	_stat_labels.clear()
	for title in ["MATCHES", "WINS", "LOSSES", "WIN RATE", "BEST STREAK", "RANKED RP"]:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		stat_grid.add_child(box)
		var kl := UrbanTheme.make_label(title, 16, UrbanTheme.INK_MUTED, "ui")
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(kl)
		var val := UrbanTheme.make_label("0", 32, UrbanTheme.INK_ESPRESSO, "condensed")
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_stat_labels.append(val)
		box.add_child(val)

	var fav_grid := GridContainer.new()
	fav_grid.columns = 2
	fav_grid.add_theme_constant_override("h_separation", 12)
	body.add_child(fav_grid)
	var fa := UrbanTheme.make_glass_card("base", 16, 20)
	fav_grid.add_child(fa["panel"])
	fa["vbox"].add_child(UrbanTheme.make_label("FAVORITE ARENA", 16, UrbanTheme.INK_MUTED, "ui"))
	_fav_arena_lbl = UrbanTheme.make_label("Parlor Cream", 22, UrbanTheme.INK_ESPRESSO, "ui")
	fa["vbox"].add_child(_fav_arena_lbl)

	var fd := UrbanTheme.make_glass_card("base", 16, 20)
	fav_grid.add_child(fd["panel"])
	fd["vbox"].add_child(UrbanTheme.make_label("FAVORITE DECK", 16, UrbanTheme.INK_MUTED, "ui"))
	_fav_deck_lbl = UrbanTheme.make_label("Niko Kadi Classic", 22, UrbanTheme.INK_ESPRESSO, "ui")
	fd["vbox"].add_child(_fav_deck_lbl)

	body.add_child(UrbanTheme.make_label("ACHIEVEMENTS", 20, UrbanTheme.INK_UMBER, "ui"))
	_achievements_vbox = VBoxContainer.new()
	_achievements_vbox.add_theme_constant_override("separation", 12)
	body.add_child(_achievements_vbox)

	main_vbox.add_child(UrbanTheme.make_bottom_nav("profile", func(id: String) -> void: navigate_requested.emit(id)))


func _on_save_name() -> void:
	get_node("/root/Progression").set_player_name(_name_input.text)
	_refresh()


func _refresh() -> void:
	var prog := get_node("/root/Progression")
	_coins_lbl.text = "%d C" % int(prog.coins)
	_avatar_btn.text = UrbanTheme.get_avatar_glyph(str(prog.avatar_id))

	var frame := CosmeticsCatalog.get_frame(str(prog.selected_frame_id))
	var frame_sb := UrbanTheme.make_panel_style(frame["bg_color"], frame["border_color"], 43, 4, 0.10)
	_avatar_btn.add_theme_stylebox_override("normal", frame_sb)
	_avatar_btn.add_theme_color_override("font_color", frame["border_color"])

	_name_input.text = str(prog.player_name)
	var rp := int(prog.rank_points)
	var tier := UrbanTheme.get_tier_for_rp(rp)
	var lvl := int(prog.season_level)
	_rank_sub_lbl.text = "LVL %d  ·  %s  ·  %d RP" % [lvl, str(tier["name"]).to_upper(), rp]
	var xp_in := int(prog.season_xp) % 100
	_xp_bar.value = float(max(8, xp_in))
	_xp_lbl.text = "%d / 100 XP TO LEVEL %d" % [xp_in, lvl + 1]

	var played := int(prog.matches_played)
	var won := int(prog.matches_won)
	var losses := maxi(0, played - won)
	var rate := int(round(float(won) * 100.0 / float(played))) if played > 0 else 0
	var vals := [str(played), str(won), str(losses), "%d%%" % rate, str(int(prog.best_win_streak)), str(rp)]
	for i in range(vals.size()):
		_stat_labels[i].text = vals[i]

	_fav_arena_lbl.text = CosmeticsCatalog.get_arena(str(prog.selected_arena_id)).display_name
	_fav_deck_lbl.text = CosmeticsCatalog.get_deck(str(prog.selected_deck_id)).display_name

	for c in _achievements_vbox.get_children():
		c.queue_free()
	for item in CosmeticsCatalog.get_achievements(played, won, prog.unlocked_deck_ids.size(), prog.unlocked_arena_ids.size()):
		var unlocked := bool(item["unlocked"])
		var card := UrbanTheme.make_glass_card("elevated" if unlocked else "base", 16, 20)
		_achievements_vbox.add_child(card["panel"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card["vbox"].add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UrbanTheme.make_label(str(item["title"]), 22, UrbanTheme.INK_ESPRESSO if unlocked else UrbanTheme.INK_MUTED, "ui"))
		info.add_child(UrbanTheme.make_label(str(item["description"]), 18, UrbanTheme.INK_UMBER, "body"))
		row.add_child(UrbanTheme.make_label("UNLOCKED" if unlocked else "LOCKED", 18, UrbanTheme.ACCENT_TERRACOTTA if unlocked else UrbanTheme.INK_MUTED, "condensed"))
