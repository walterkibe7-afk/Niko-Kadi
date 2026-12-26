class_name AchievementsScreen
extends Control

signal back_requested


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var prog := get_node("/root/Progression")
	var played := int(prog.matches_played)
	var won := int(prog.matches_won)
	var items := CosmeticsCatalog.get_achievements(played, won, prog.unlocked_deck_ids.size(), prog.unlocked_arena_ids.size())
	var unlocked_count := 0
	for item in items:
		if bool(item["unlocked"]):
			unlocked_count += 1

	var main_vbox := UrbanTheme.make_root_shell(self, "profile", 56)
	var hdr := UrbanTheme.make_sub_header("ACHIEVEMENTS", "Profile", "%d / %d" % [unlocked_count, items.size()], func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)
	body.add_child(UrbanTheme.make_label("%d OF %d ACHIEVEMENTS UNLOCKED" % [unlocked_count, items.size()], 20, UrbanTheme.INK_UMBER, "ui"))

	for item in items:
		var unlocked := bool(item["unlocked"])
		var card := UrbanTheme.make_glass_card("elevated" if unlocked else "base", 16, 20)
		body.add_child(card["panel"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card["vbox"].add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UrbanTheme.make_label(str(item["title"]), 22, UrbanTheme.INK_ESPRESSO if unlocked else UrbanTheme.INK_MUTED, "ui"))
		info.add_child(UrbanTheme.make_label(str(item["description"]), 18, UrbanTheme.INK_UMBER, "body"))
		var status_lbl := UrbanTheme.make_label("UNLOCKED" if unlocked else "LOCKED", 18, UrbanTheme.ACCENT_TERRACOTTA if unlocked else UrbanTheme.INK_MUTED, "condensed")
		status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(status_lbl)
