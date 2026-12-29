class_name AchievementsScreen
extends Control

signal back_requested


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var prog := get_node("/root/Progression")
	var items := CosmeticsCatalog.get_achievements(int(prog.matches_played), int(prog.matches_won), prog.unlocked_deck_ids.size(), prog.unlocked_arena_ids.size())
	var unlocked_count := 0
	for item in items:
		if bool(item["unlocked"]):
			unlocked_count += 1

	var main_vbox := UrbanTheme.make_root_shell(self, "profile")
	var hdr := UrbanTheme.make_sub_header("Achievements", "Profile", "", func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)
	body.add_child(UrbanTheme.make_label("%d OF %d ACHIEVEMENTS UNLOCKED" % [unlocked_count, items.size()], 25, UrbanTheme.INK_UMBER, "ui"))
	for item in items:
		body.add_child(make_row(item))


# Also used by the profile, which shows the next one to reach.
static func make_row(item: Dictionary) -> PanelContainer:
	var unlocked := bool(item["unlocked"])
	var card := UrbanTheme.make_glass_card("elevated" if unlocked else "base", 20, 22)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card["vbox"].add_child(row)
	row.add_child(UrbanTheme.make_icon("trophy" if unlocked else "lock", 44, UrbanTheme.ACCENT_TERRACOTTA if unlocked else UrbanTheme.INK_MUTED))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	info.add_child(UrbanTheme.make_label(str(item["title"]), 27, UrbanTheme.INK_ESPRESSO, "ui"))
	info.add_child(UrbanTheme.make_label(str(item["description"]), 23, UrbanTheme.INK_UMBER, "body"))
	if not unlocked:
		var pct := 100.0 * float(item["done"]) / float(item["target"])
		info.add_child(UrbanTheme.make_progress_bar(pct, UrbanTheme.ACCENT_TERRACOTTA, 12))
	var status := VBoxContainer.new()
	status.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(status)
	status.add_child(UrbanTheme.make_label("UNLOCKED" if unlocked else "LOCKED", 22, UrbanTheme.ACCENT_TERRACOTTA if unlocked else UrbanTheme.INK_MUTED, "condensed"))
	if not unlocked:
		var count := UrbanTheme.make_label("%d of %d" % [int(item["done"]), int(item["target"])], 22, UrbanTheme.INK_MUTED, "body")
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		status.add_child(count)
	return card["panel"]
