class_name CollectionScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)

var _tab: String = "decks"
var initial_tab: String = ""
var _coins_lbl: Label
var _tab_holder: MarginContainer
var _deck_list: GridContainer
var _other_vbox: VBoxContainer
var _preview_modal: PanelContainer


func _ready() -> void:
	if initial_tab in ["decks", "avatars", "frames"]:
		_tab = initial_tab
	_build_ui()
	_rebuild_list()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "collection")
	var hdr := UrbanTheme.make_header_panel("Collection", "Play", "", func() -> void: back_requested.emit())
	_coins_lbl = hdr["right_label"]
	main_vbox.add_child(hdr["panel"])

	_tab_holder = MarginContainer.new()
	main_vbox.add_child(_tab_holder)

	var body := UrbanTheme.make_scroll_body(main_vbox)
	_deck_list = GridContainer.new()
	_deck_list.name = "DeckList"
	_deck_list.columns = 2
	_deck_list.add_theme_constant_override("h_separation", 14)
	_deck_list.add_theme_constant_override("v_separation", 14)
	body.add_child(_deck_list)

	_other_vbox = VBoxContainer.new()
	_other_vbox.add_theme_constant_override("separation", 14)
	body.add_child(_other_vbox)

	main_vbox.add_child(UrbanTheme.make_bottom_nav("collection", func(id: String) -> void: navigate_requested.emit(id)))

	_preview_modal = PanelContainer.new()
	_preview_modal.visible = false
	_preview_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_preview_modal.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(UrbanTheme.BG_DIRTY_CREAM, 0.96), Color(0, 0, 0, 0), 0, 0, 0.0))
	add_child(_preview_modal)


# Decks, tables, avatars and frames share one row of tabs. Tables are their own screen
# because they need a large preview.
static func make_tab_bar(active: String, on_pick: Callable) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)
	for t in [["decks", "Decks"], ["arenas", "Tables"], ["avatars", "Avatars"], ["frames", "Extras"]]:
		var tab_id := str(t[0])
		var btn := UrbanTheme.make_button(str(t[1]), "primary" if tab_id == active else "secondary", 66, 24, 20)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void: on_pick.call(tab_id))
		row.add_child(btn)
	return margin


static func route_for_tab(tab_id: String) -> String:
	match tab_id:
		"arenas":
			return "arenas"
		"avatars":
			return "collection_avatars"
		"frames":
			return "collection_frames"
		_:
			return "collection"


func _rebuild_tabs() -> void:
	UrbanTheme.clear_old_children(_tab_holder)
	_tab_holder.add_child(make_tab_bar(_tab, func(tab_id: String) -> void:
		if tab_id == "arenas":
			navigate_requested.emit("arenas")
			return
		_tab = tab_id
		_rebuild_list()
	))


func _rebuild_list() -> void:
	_rebuild_tabs()
	for c in _deck_list.get_children():
		c.queue_free()
	for c in _other_vbox.get_children():
		c.queue_free()

	var prog := get_node("/root/Progression")
	var coins := int(prog.coins)
	var selected_id := str(prog.selected_deck_id)
	_coins_lbl.text = "%d coins" % coins

	_deck_list.visible = _tab == "decks"
	_other_vbox.visible = not _deck_list.visible

	if _tab == "decks":
		for deck in CosmeticsCatalog.get_decks():
			_deck_list.add_child(_build_deck_card(deck, prog, selected_id, coins))
	elif _tab == "avatars":
		var av_id := str(prog.avatar_id)
		for opt in UrbanTheme.AVATAR_OPTIONS:
			var is_cur := str(opt["id"]) == av_id
			var card := UrbanTheme.make_glass_card("elevated" if is_cur else "base", 18, 22)
			_other_vbox.add_child(card["panel"])
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 14)
			card["vbox"].add_child(row)
			var g := UrbanTheme.make_button(str(opt["glyph"]), "primary", 76, 36, 38, "")
			g.custom_minimum_size = Vector2(76, 76)
			g.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(g)
			var lbl := UrbanTheme.make_label(str(opt["label"]), 28, UrbanTheme.INK_ESPRESSO, "ui")
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)
			var sel := UrbanTheme.make_button("In use" if is_cur else "Use", "secondary" if not is_cur else "ghost", 66, 24, 20)
			sel.custom_minimum_size.x = 138
			sel.disabled = is_cur
			var chosen_av := str(opt["id"])
			sel.pressed.connect(func() -> void:
				prog.set_avatar_id(chosen_av)
				_rebuild_list()
			)
			row.add_child(sel)
	else:
		_build_frames_and_effects_tab(prog, coins)


func _build_frames_and_effects_tab(prog: Node, coins: int) -> void:
	_other_vbox.add_child(UrbanTheme.make_label("Avatar frames", 30, UrbanTheme.INK_ESPRESSO, "display"))
	var cur_frame := str(prog.selected_frame_id)
	for frame in CosmeticsCatalog.get_frames():
		var fid := str(frame["id"])
		var cost := int(frame["unlock_cost"])
		var owned := bool(prog.is_frame_unlocked(fid))
		var equipped := fid == cur_frame

		var card := UrbanTheme.make_glass_card("elevated" if equipped else "base", 18, 22)
		_other_vbox.add_child(card["panel"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card["vbox"].add_child(row)

		var swatch := PanelContainer.new()
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.custom_minimum_size = Vector2(62, 62)
		swatch.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(frame["bg_color"], frame["border_color"], 31, 4, 0.0))
		row.add_child(swatch)
		var glyph := UrbanTheme.make_label(UrbanTheme.get_avatar_glyph(str(prog.avatar_id)), 26, frame["border_color"], "ui")
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		swatch.add_child(glyph)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)
		info.add_child(UrbanTheme.make_label(str(frame["display_name"]), 26, UrbanTheme.INK_ESPRESSO, "ui"))
		var fdesc := UrbanTheme.make_label(str(frame["description"]), 22, UrbanTheme.INK_UMBER, "body")
		fdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(fdesc)

		var act := UrbanTheme.make_button("In use" if equipped else ("Use" if owned else "%d coins" % cost), "ghost" if equipped else ("secondary" if owned else "terracotta"), 66, 24, 20)
		act.custom_minimum_size.x = 148
		act.disabled = equipped or (not owned and coins < cost)
		var picked_frame: Dictionary = frame
		act.pressed.connect(func() -> void:
			if prog.unlock_and_select_frame(picked_frame):
				_rebuild_list()
		)
		row.add_child(act)

	_other_vbox.add_child(UrbanTheme.make_label("Glow at the table", 30, UrbanTheme.INK_ESPRESSO, "display"))
	var cur_effect := str(prog.selected_effect_id)
	for eff in CosmeticsCatalog.get_table_effects():
		var eid := str(eff["id"])
		var cost := int(eff["unlock_cost"])
		var owned := bool(prog.is_effect_unlocked(eid))
		var equipped := eid == cur_effect

		var card := UrbanTheme.make_glass_card("elevated" if equipped else "base", 18, 22)
		_other_vbox.add_child(card["panel"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card["vbox"].add_child(row)

		var ring := PanelContainer.new()
		ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ring.custom_minimum_size = Vector2(62, 62)
		ring.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.SURFACE_IVORY, eff["glow"], 18, 6, 0.0))
		row.add_child(ring)
		var icon := UrbanTheme.make_icon("cards", 34, eff["tint"])
		ring.add_child(icon)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)
		info.add_child(UrbanTheme.make_label(str(eff["display_name"]), 26, UrbanTheme.INK_ESPRESSO, "ui"))
		var edesc := UrbanTheme.make_label(str(eff["description"]), 22, UrbanTheme.INK_UMBER, "body")
		edesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(edesc)

		var act := UrbanTheme.make_button("In use" if equipped else ("Use" if owned else "%d coins" % cost), "ghost" if equipped else ("secondary" if owned else "terracotta"), 66, 24, 20)
		act.custom_minimum_size.x = 148
		act.disabled = equipped or (not owned and coins < cost)
		var picked_eff: Dictionary = eff
		act.pressed.connect(func() -> void:
			if prog.unlock_and_select_effect(picked_eff):
				_rebuild_list()
		)
		row.add_child(act)


func _build_deck_card(deck: DeckSkinData, prog: Node, selected_id: String, coins: int) -> PanelContainer:
	var is_selected := deck.id == selected_id
	var owned := bool(prog.is_deck_unlocked(deck.id))
	var card := UrbanTheme.make_glass_card("elevated" if is_selected else "base", 14, 20)
	var box: VBoxContainer = card["vbox"]

	var stage := PanelContainer.new()
	stage.custom_minimum_size = Vector2(0, 170)
	stage.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.BG_INSET, Color(0, 0, 0, 0), 14, 0, 0.0))
	box.add_child(stage)

	var fan := HBoxContainer.new()
	fan.alignment = BoxContainer.ALIGNMENT_CENTER
	fan.add_theme_constant_override("separation", 8)
	stage.add_child(fan)
	for side in ["top", "bottom"]:
		stage.get_theme_stylebox("panel").set("content_margin_" + side, 16.0)
	fan.add_child(UrbanTheme.make_deck_svg_thumb(deck, true, 3, 14, Vector2(98, 137), -6.0))
	fan.add_child(UrbanTheme.make_deck_svg_thumb(deck, false, 3, 14, Vector2(98, 137), 6.0))

	var title := UrbanTheme.make_label(deck.display_name, 25, UrbanTheme.INK_ESPRESSO, "ui")
	title.clip_text = true
	box.add_child(title)
	box.add_child(UrbanTheme.make_label("In use" if is_selected else ("Owned" if owned else "%d coins" % deck.unlock_cost), 23, UrbanTheme.INK_MUTED, "condensed"))

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	box.add_child(btn_row)

	var act := UrbanTheme.make_button("In use" if is_selected else ("Use" if owned else "Unlock"), "ghost" if is_selected else ("primary" if owned else "terracotta"), 64, 23, 20)
	act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act.disabled = is_selected or (not owned and coins < deck.unlock_cost)
	act.pressed.connect(func() -> void: _on_deck_action(deck))
	btn_row.add_child(act)

	var inspect := UrbanTheme.make_button("View", "secondary", 64, 23, 20)
	inspect.pressed.connect(func() -> void: _open_inspect(deck))
	btn_row.add_child(inspect)

	return card["panel"]


func _open_inspect(deck: DeckSkinData) -> void:
	for c in _preview_modal.get_children():
		c.queue_free()
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 24)
	m.add_theme_constant_override("margin_right", 24)
	m.add_theme_constant_override("margin_top", 68)
	m.add_theme_constant_override("margin_bottom", 32)
	_preview_modal.add_child(m)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	m.add_child(col)

	var top := HBoxContainer.new()
	col.add_child(top)
	var t_lbl := UrbanTheme.make_label(deck.display_name, 38, UrbanTheme.INK_ESPRESSO, "display")
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t_lbl)
	var close_btn := UrbanTheme.make_button("Close", "secondary", 66, 24, 22, "ui_back")
	close_btn.pressed.connect(func() -> void: _preview_modal.visible = false)
	top.add_child(close_btn)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	col.add_child(grid)

	grid.add_child(UrbanTheme.make_deck_svg_thumb(deck, true, 3, 14, Vector2(180, 252), 0.0))
	for pair in [[3, 14], [0, 13], [1, 12], [2, 11], [0, 2], [3, 8], [1, 14], [2, 13]]:
		grid.add_child(UrbanTheme.make_deck_svg_thumb(deck, false, pair[0], pair[1], Vector2(180, 252), 0.0))

	var prog := get_node("/root/Progression")
	var owned := bool(prog.is_deck_unlocked(deck.id))
	var in_use := deck.id == str(prog.selected_deck_id)
	var short_by := deck.unlock_cost - int(prog.coins)
	var action := "Use this deck" if owned else ("Unlock for %d coins" % deck.unlock_cost if short_by <= 0 else "%d more coins needed" % short_by)
	var equip_btn := UrbanTheme.make_button("In use" if in_use else action, "terracotta", 80, 28, 26)
	equip_btn.disabled = in_use or (not owned and short_by > 0)
	equip_btn.pressed.connect(func() -> void:
		_on_deck_action(deck)
		_preview_modal.visible = false
	)
	col.add_child(equip_btn)
	_preview_modal.visible = true


func _on_deck_action(deck: DeckSkinData) -> void:
	if get_node("/root/Progression").unlock_and_select_deck(deck):
		_rebuild_list()
