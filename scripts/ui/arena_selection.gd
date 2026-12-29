class_name ArenaSelectionScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)

var _focused_id: String = "emerald_lounge"
var _coins_lbl: Label
var _stage_box: PanelContainer
var _stage_title: Label
var _stage_desc: Label
var _action_btn: Button
var _grid: GridContainer


func _ready() -> void:
	_focused_id = str(get_node("/root/Progression").selected_arena_id)
	_build_ui()
	_refresh()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "arenas")
	var hdr := UrbanTheme.make_header_panel("Collection", "Play", "", func() -> void: back_requested.emit())
	_coins_lbl = hdr["right_label"]
	main_vbox.add_child(hdr["panel"])

	main_vbox.add_child(CollectionScreen.make_tab_bar("arenas", func(tab_id: String) -> void: navigate_requested.emit(CollectionScreen.route_for_tab(tab_id))))
	var body := UrbanTheme.make_scroll_body(main_vbox)
	var prog := get_node("/root/Progression")
	var deck := CosmeticsCatalog.get_deck(str(prog.selected_deck_id))

	var preview_card := UrbanTheme.make_glass_card("elevated", 20, 24)
	body.add_child(preview_card["panel"])

	_stage_box = PanelContainer.new()
	_stage_box.custom_minimum_size = Vector2(0, 210)
	preview_card["vbox"].add_child(_stage_box)

	var center_cards := HBoxContainer.new()
	center_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	center_cards.add_theme_constant_override("separation", 14)
	_stage_box.add_child(center_cards)
	center_cards.add_child(UrbanTheme.make_deck_svg_thumb(deck, true, 3, 14, Vector2(76, 106), -6.0))
	center_cards.add_child(UrbanTheme.make_deck_svg_thumb(deck, false, 3, 14, Vector2(76, 106), 6.0))

	_stage_title = UrbanTheme.make_label("", 36, UrbanTheme.INK_ESPRESSO, "display")
	preview_card["vbox"].add_child(_stage_title)
	_stage_desc = UrbanTheme.make_label("", 24, UrbanTheme.INK_UMBER, "body")
	_stage_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_card["vbox"].add_child(_stage_desc)

	_action_btn = UrbanTheme.make_button("", "primary", 76, 27, 24)
	_action_btn.pressed.connect(_on_action_pressed)
	preview_card["vbox"].add_child(_action_btn)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	body.add_child(_grid)

	main_vbox.add_child(UrbanTheme.make_bottom_nav("collection", func(id: String) -> void: navigate_requested.emit(id)))


func _on_action_pressed() -> void:
	var prog := get_node("/root/Progression")
	var arena := CosmeticsCatalog.get_arena(_focused_id)
	if prog.unlock_and_select_arena(arena):
		_refresh()


func _refresh() -> void:
	var prog := get_node("/root/Progression")
	var coins := int(prog.coins)
	var selected_id := str(prog.selected_arena_id)
	_coins_lbl.text = "%d coins" % coins

	var focused := CosmeticsCatalog.get_arena(_focused_id)
	_stage_box.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(focused.board_bg_color, focused.frame_border_color, 18, 2, 0.0))
	_stage_title.text = focused.display_name
	_stage_desc.text = focused.description

	var owned := bool(prog.is_arena_unlocked(focused.id))
	var equipped := focused.id == selected_id
	_action_btn.disabled = equipped or (not owned and coins < focused.unlock_cost)
	_action_btn.text = "In use" if equipped else ("Use this table" if owned else ("Unlock for %d coins" % focused.unlock_cost if coins >= focused.unlock_cost else "%d more coins needed" % (focused.unlock_cost - coins)))
	UrbanTheme.apply_button_variant(_action_btn, "ghost" if equipped else ("primary" if owned else "terracotta"), 24)

	for c in _grid.get_children():
		c.queue_free()

	for arena in CosmeticsCatalog.get_arenas():
		var is_focus := arena.id == _focused_id
		var is_owned := bool(prog.is_arena_unlocked(arena.id))
		var card := UrbanTheme.make_glass_card("elevated" if is_focus else "base", 14, 20)
		_grid.add_child(card["panel"])

		var sw := Panel.new()
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.custom_minimum_size = Vector2(0, 68)
		sw.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(arena.board_bg_color, arena.frame_border_color, 8, 2, 0.0))
		card["vbox"].add_child(sw)
		card["vbox"].add_child(UrbanTheme.make_label(arena.display_name, 24, UrbanTheme.INK_ESPRESSO, "ui"))
		card["vbox"].add_child(UrbanTheme.make_label("In use" if arena.id == selected_id else ("Owned" if is_owned else "%d coins" % arena.unlock_cost), 23, UrbanTheme.ACCENT_OXBLOOD if arena.id == selected_id else UrbanTheme.INK_MUTED, "condensed"))

		var pick := Button.new()
		pick.flat = true
		pick.focus_mode = Control.FOCUS_NONE
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var aid: String = arena.id
		pick.pressed.connect(func() -> void:
			UrbanTheme.play_ui_sfx(pick, "ui_click")
			_focused_id = aid
			_refresh()
		)
		card["panel"].add_child(pick)
