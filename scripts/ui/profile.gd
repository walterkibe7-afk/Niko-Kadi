class_name ProfileScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)

var _avatar_btn: Button
var _name_lbl: Label
var _rank_badge_lbl: Label
var _stat_labels: Array[Label] = []
var _achievements_lbl: Label
var _next_achievement_box: VBoxContainer
var _name_modal: PanelContainer
var _name_input: LineEdit


func _ready() -> void:
	_build_ui()
	_refresh()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "profile")
	var hdr := UrbanTheme.make_header_panel("Profile", "Play", "", func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)

	var id_wrap := UrbanTheme.make_glass_card("dark", 24, 26)
	body.add_child(id_wrap["panel"])
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 16)
	id_wrap["vbox"].add_child(id_row)

	var avatar_col := VBoxContainer.new()
	avatar_col.alignment = BoxContainer.ALIGNMENT_CENTER
	avatar_col.add_theme_constant_override("separation", 6)
	id_row.add_child(avatar_col)

	_avatar_btn = UrbanTheme.make_button("A", "primary", 116, 50, 58)
	_avatar_btn.custom_minimum_size = Vector2(116, 116)
	_avatar_btn.pressed.connect(func() -> void: navigate_requested.emit("collection_avatars"))
	avatar_col.add_child(_avatar_btn)

	var avatar_hint := UrbanTheme.make_label("Change", 22, UrbanTheme.AMBER_TEXT, "ui")
	avatar_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar_col.add_child(avatar_hint)

	var id_col := VBoxContainer.new()
	id_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_col.alignment = BoxContainer.ALIGNMENT_CENTER
	id_col.add_theme_constant_override("separation", 10)
	id_row.add_child(id_col)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	id_col.add_child(name_row)

	_name_lbl = UrbanTheme.make_label("Player", 38, UrbanTheme.SURFACE_IVORY, "ui")
	_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_lbl.clip_text = true
	name_row.add_child(_name_lbl)

	var edit_btn := UrbanTheme.make_button("Rename", "secondary", 60, 23, 20)
	edit_btn.pressed.connect(_open_name_modal)
	name_row.add_child(edit_btn)

	_rank_badge_lbl = UrbanTheme.make_label("LVL 1 · BRONZE", 27, UrbanTheme.AMBER_TEXT, "condensed")
	id_col.add_child(_rank_badge_lbl)

	var stat_well := UrbanTheme.make_inset_well(16, 20)
	body.add_child(stat_well["panel"])
	var stat_grid := GridContainer.new()
	stat_grid.columns = 4
	stat_grid.add_theme_constant_override("h_separation", 12)
	stat_grid.add_theme_constant_override("v_separation", 16)
	stat_well["vbox"].add_child(stat_grid)
	_stat_labels.clear()
	for title in ["Matches", "Wins", "Losses", "Win rate"]:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		stat_grid.add_child(box)
		var kl := UrbanTheme.make_label(title, 16, UrbanTheme.INK_MUTED, "ui")
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(kl)
		var val := UrbanTheme.make_label("0", 42, UrbanTheme.INK_ESPRESSO, "condensed")
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_stat_labels.append(val)
		box.add_child(val)

	body.add_child(UrbanTheme.make_label("Achievements", 30, UrbanTheme.INK_ESPRESSO, "display"))
	_next_achievement_box = VBoxContainer.new()
	body.add_child(_next_achievement_box)
	var ach_card := UrbanTheme.make_glass_card("elevated", 20, 22)
	body.add_child(ach_card["panel"])
	var ach_row := HBoxContainer.new()
	ach_row.add_theme_constant_override("separation", 12)
	ach_card["vbox"].add_child(ach_row)
	_achievements_lbl = UrbanTheme.make_label("0 / 5 UNLOCKED", 27, UrbanTheme.INK_ESPRESSO, "condensed")
	_achievements_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_achievements_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ach_row.add_child(_achievements_lbl)
	var view_all_btn := UrbanTheme.make_button("View all", "secondary", 64, 24, 20)
	view_all_btn.pressed.connect(func() -> void: navigate_requested.emit("achievements"))
	ach_row.add_child(view_all_btn)

	body.add_child(UrbanTheme.make_label("More", 30, UrbanTheme.INK_ESPRESSO, "display"))
	for link in [
		["trophy", "Ranked record", "Your rank and ranked results", "ranked"],
		["book", "Rules", "What every card does", "rules"],
		["gear", "Settings", "Sound, tips and tutorials", "settings"],
	]:
		var target := str(link[3])
		body.add_child(UrbanTheme.make_link_card(link[0], link[1], link[2], func() -> void: navigate_requested.emit(target)))

	main_vbox.add_child(UrbanTheme.make_bottom_nav("profile", func(id: String) -> void: navigate_requested.emit(id)))

	_name_modal = PanelContainer.new()
	_name_modal.visible = false
	_name_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_name_modal.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(UrbanTheme.BG_DIRTY_CREAM, 0.96), Color(0, 0, 0, 0), 0, 0, 0.0))
	add_child(_name_modal)


func _open_name_modal() -> void:
	UrbanTheme.clear_old_children(_name_modal)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 68)
	margin.add_theme_constant_override("margin_bottom", 32)
	_name_modal.add_child(margin)

	var center := CenterContainer.new()
	margin.add_child(center)

	var card := UrbanTheme.make_glass_card("elevated", 22, 24)
	card["panel"].custom_minimum_size = Vector2(540, 0)
	center.add_child(card["panel"])
	card["vbox"].add_child(UrbanTheme.make_label("Your name", 34, UrbanTheme.INK_ESPRESSO, "display"))

	_name_input = LineEdit.new()
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.max_length = 18
	_name_input.custom_minimum_size = Vector2(0, 76)
	_name_input.add_theme_font_override("font", UrbanTheme.font_ui())
	_name_input.add_theme_font_size_override("font_size", 30)
	UrbanTheme.style_line_edit(_name_input)
	_name_input.text = str(get_node("/root/Progression").player_name)
	_name_input.text_submitted.connect(func(_t: String) -> void: _on_save_name())
	card["vbox"].add_child(_name_input)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	card["vbox"].add_child(btn_row)
	var cancel_btn := UrbanTheme.make_button("Cancel", "secondary", 72, 26, 22)
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.pressed.connect(func() -> void: _name_modal.visible = false)
	btn_row.add_child(cancel_btn)
	var save_btn := UrbanTheme.make_button("Save", "terracotta", 72, 26, 22)
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.pressed.connect(_on_save_name)
	btn_row.add_child(save_btn)

	_name_modal.visible = true


func _on_save_name() -> void:
	if _name_input != null:
		get_node("/root/Progression").set_player_name(_name_input.text)
	_name_modal.visible = false
	_refresh()


func _refresh() -> void:
	var prog := get_node("/root/Progression")
	_avatar_btn.text = UrbanTheme.get_avatar_glyph(str(prog.avatar_id))

	var frame := CosmeticsCatalog.get_frame(str(prog.selected_frame_id))
	var frame_sb := UrbanTheme.make_panel_style(frame["bg_color"], frame["border_color"], 58, 6, 0.10)
	for state in ["normal", "hover", "pressed"]:
		_avatar_btn.add_theme_stylebox_override(state, frame_sb)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color"]:
		_avatar_btn.add_theme_color_override(color_name, frame["border_color"])

	_name_lbl.text = str(prog.player_name)
	var rp := int(prog.rank_points)
	var tier := UrbanTheme.get_tier_for_rp(rp)
	var lvl := int(prog.season_level)
	_rank_badge_lbl.text = "LVL %d  ·  %s" % [lvl, str(tier["name"]).to_upper()]

	var played := int(prog.matches_played)
	var won := int(prog.matches_won)
	var losses := maxi(0, played - won)
	var rate := int(round(float(won) * 100.0 / float(played))) if played > 0 else 0
	var vals := [str(played), str(won), str(losses), "%d%%" % rate]
	for i in range(vals.size()):
		_stat_labels[i].text = vals[i]

	var achievements := CosmeticsCatalog.get_achievements(played, won, prog.unlocked_deck_ids.size(), prog.unlocked_arena_ids.size())
	var unlocked_count := 0
	for item in achievements:
		if bool(item["unlocked"]):
			unlocked_count += 1
	_achievements_lbl.text = "%d / %d UNLOCKED" % [unlocked_count, achievements.size()]

	UrbanTheme.clear_old_children(_next_achievement_box)
	for item in achievements:
		if not bool(item["unlocked"]):
			_next_achievement_box.add_child(AchievementsScreen.make_row(item))
			break
