class_name CollectionScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)

var _tab: String = "decks"
var initial_tab: String = ""
var _coins_lbl: Label
var _tab_row: HBoxContainer
var _deck_list: GridContainer
var _other_vbox: VBoxContainer
var _preview_modal: PanelContainer


func _ready() -> void:
	if initial_tab in ["decks", "backs", "avatars", "frames"]:
		_tab = initial_tab
	_build_ui()
	_rebuild_list()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "collection", 58)
	var hdr := UrbanTheme.make_header_panel("COLLECTION", "Hub", "250 C", func() -> void: back_requested.emit())
	_coins_lbl = hdr["right_label"]
	main_vbox.add_child(hdr["panel"])

	var tab_scroll := ScrollContainer.new()
	tab_scroll.custom_minimum_size = Vector2(0, 76)
	tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_scroll.scroll_deadzone = 12
	main_vbox.add_child(tab_scroll)
	var tm := MarginContainer.new()
	tm.add_theme_constant_override("margin_left", 18)
	tm.add_theme_constant_override("margin_right", 18)
	tm.add_theme_constant_override("margin_top", 10)
	tm.add_theme_constant_override("margin_bottom", 10)
	tab_scroll.add_child(tm)
	_tab_row = HBoxContainer.new()
	_tab_row.add_theme_constant_override("separation", 10)
	tm.add_child(_tab_row)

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


func _rebuild_tabs() -> void:
	for c in _tab_row.get_children():
		c.queue_free()
	for t in [
		["decks", "Card Decks"],
		["backs", "Card Backs"],
		["avatars", "Avatars"],
		["frames", "Frames & Effects"],
	]:
		var active: bool = _tab == str(t[0])
		var btn := UrbanTheme.make_button(str(t[1]), "primary" if active else "secondary", 56, 21, 20)
		var tid: String = t[0]
		btn.pressed.connect(func() -> void:
			_tab = tid
			_rebuild_list()
		)
		_tab_row.add_child(btn)


func _rebuild_list() -> void:
	_rebuild_tabs()
	for c in _deck_list.get_children():
		c.queue_free()
	for c in _other_vbox.get_children():
		c.queue_free()

	var prog := get_node("/root/Progression")
	var coins := int(prog.coins)
	var selected_id := str(prog.selected_deck_id)
	_coins_lbl.text = "%d C" % coins

	_deck_list.visible = _tab == "decks" or _tab == "backs"
	_other_vbox.visible = not _deck_list.visible

	if _tab == "decks":
		for deck in CosmeticsCatalog.get_decks():
			_deck_list.add_child(_build_deck_card(deck, prog, selected_id, coins))
	elif _tab == "backs":
		for deck in CosmeticsCatalog.get_decks():
			_deck_list.add_child(_build_back_card(deck, prog, selected_id, coins))
	elif _tab == "avatars":
		var av_id := str(prog.avatar_id)
		for opt in UrbanTheme.AVATAR_OPTIONS:
			var is_cur := str(opt["id"]) == av_id
			var card := UrbanTheme.make_glass_card("elevated" if is_cur else "base", 18, 22)
			_other_vbox.add_child(card["panel"])
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 14)
			card["vbox"].add_child(row)
			var g := UrbanTheme.make_button(str(opt["glyph"]), "primary", 62, 28, 31, "")
			g.custom_minimum_size = Vector2(62, 62)
			g.disabled = true
			row.add_child(g)
			var lbl := UrbanTheme.make_label(str(opt["label"]), 24, UrbanTheme.INK_ESPRESSO, "ui")
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)
			var sel := UrbanTheme.make_button("Equipped" if is_cur else "Equip", "terracotta" if not is_cur else "ghost", 56, 20, 20)
			sel.custom_minimum_size = Vector2(138, 56)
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
	_other_vbox.add_child(UrbanTheme.make_label("PROFILE FRAMES", 21, UrbanTheme.INK_UMBER, "ui"))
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
		info.add_child(UrbanTheme.make_label(str(frame["display_name"]), 23, UrbanTheme.INK_ESPRESSO, "ui"))
		var fdesc := UrbanTheme.make_label(str(frame["description"]), 19, UrbanTheme.INK_UMBER, "body")
		fdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(fdesc)

		var act := UrbanTheme.make_button("Equipped" if equipped else ("Equip" if owned else "%d C" % cost), "ghost" if equipped else ("primary" if owned else "terracotta"), 56, 20, 20)
		act.custom_minimum_size = Vector2(138, 56)
		act.disabled = equipped or (not owned and coins < cost)
		var picked_frame: Dictionary = frame
		act.pressed.connect(func() -> void:
			if prog.unlock_and_select_frame(picked_frame):
				_rebuild_list()
		)
		row.add_child(act)

	_other_vbox.add_child(UrbanTheme.make_label("TABLE EFFECTS", 21, UrbanTheme.INK_UMBER, "ui"))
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
		ring.custom_minimum_size = Vector2(62, 62)
		ring.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.SURFACE_IVORY, eff["tint"], 18, 4, 0.0))
		row.add_child(ring)
		var icon := UrbanTheme.make_label("✦", 28, eff["tint"], "ui")
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ring.add_child(icon)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)
		info.add_child(UrbanTheme.make_label(str(eff["display_name"]), 23, UrbanTheme.INK_ESPRESSO, "ui"))
		var edesc := UrbanTheme.make_label(str(eff["description"]), 19, UrbanTheme.INK_UMBER, "body")
		edesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(edesc)

		var act := UrbanTheme.make_button("Equipped" if equipped else ("Equip" if owned else "%d C" % cost), "ghost" if equipped else ("primary" if owned else "terracotta"), 56, 20, 20)
		act.custom_minimum_size = Vector2(138, 56)
		act.disabled = equipped or (not owned and coins < cost)
		var picked_eff: Dictionary = eff
		act.pressed.connect(func() -> void:
			if prog.unlock_and_select_effect(picked_eff):
				_rebuild_list()
		)
		row.add_child(act)


func _build_back_card(deck: DeckSkinData, prog: Node, selected_id: String, coins: int) -> PanelContainer:
	var is_selected := deck.id == selected_id
	var owned := bool(prog.is_deck_unlocked(deck.id))
	var card := UrbanTheme.make_glass_card("elevated" if is_selected else "base", 14, 20)
	var box: VBoxContainer = card["vbox"]

	var stage := PanelContainer.new()
	stage.custom_minimum_size = Vector2(0, 178)
	stage.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.BG_INSET, Color(0, 0, 0, 0), 14, 0, 0.0))
	box.add_child(stage)
	var center := CenterContainer.new()
	stage.add_child(center)
	center.add_child(UrbanTheme.make_deck_svg_thumb(deck, true, 3, 14, Vector2(114, 160), 0.0))

	var title := UrbanTheme.make_label(deck.display_name, 21, UrbanTheme.INK_ESPRESSO, "ui")
	title.clip_text = true
	box.add_child(title)
	box.add_child(UrbanTheme.make_label("OWNED BACK" if owned else "%d COINS" % deck.unlock_cost, 18, UrbanTheme.INK_MUTED, "condensed"))

	var act := UrbanTheme.make_button("Equipped" if is_selected else ("Equip" if owned else "Unlock"), "ghost" if is_selected else ("primary" if owned else "terracotta"), 54, 20, 20)
	act.disabled = is_selected or (not owned and coins < deck.unlock_cost)
	act.pressed.connect(func() -> void: _on_deck_action(deck))
	box.add_child(act)
	return card["panel"]


func _build_deck_card(deck: DeckSkinData, prog: Node, selected_id: String, coins: int) -> PanelContainer:
	var is_selected := deck.id == selected_id
	var owned := bool(prog.is_deck_unlocked(deck.id))
	var card := UrbanTheme.make_glass_card("elevated" if is_selected else "base", 14, 20)
	var box: VBoxContainer = card["vbox"]

	var stage := PanelContainer.new()
	stage.custom_minimum_size = Vector2(0, 134)
	stage.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.BG_INSET, Color(0, 0, 0, 0), 14, 0, 0.0))
	box.add_child(stage)

	var fan := HBoxContainer.new()
	fan.alignment = BoxContainer.ALIGNMENT_CENTER
	fan.add_theme_constant_override("separation", 8)
	stage.add_child(fan)
	fan.add_child(UrbanTheme.make_deck_svg_thumb(deck, true, 3, 14, Vector2(72, 100), -6.0))
	fan.add_child(UrbanTheme.make_deck_svg_thumb(deck, false, 3, 14, Vector2(72, 100), 6.0))

	var title := UrbanTheme.make_label(deck.display_name, 21, UrbanTheme.INK_ESPRESSO, "ui")
	title.clip_text = true
	box.add_child(title)
	box.add_child(UrbanTheme.make_label("OWNED · 53 SVGS" if owned else "%d COINS" % deck.unlock_cost, 18, UrbanTheme.INK_MUTED, "condensed"))

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	box.add_child(btn_row)

	var act := UrbanTheme.make_button("Equipped" if is_selected else ("Equip" if owned else "Unlock"), "ghost" if is_selected else ("primary" if owned else "terracotta"), 54, 20, 20)
	act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act.disabled = is_selected or (not owned and coins < deck.unlock_cost)
	act.pressed.connect(func() -> void: _on_deck_action(deck))
	btn_row.add_child(act)

	var inspect := UrbanTheme.make_button("View", "secondary", 54, 19, 20)
	inspect.custom_minimum_size = Vector2(76, 54)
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
	var t_lbl := UrbanTheme.make_label(deck.display_name.to_upper(), 32, UrbanTheme.INK_ESPRESSO, "display")
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t_lbl)
	var close_btn := UrbanTheme.make_button("✕", "secondary", 54, 24, 27, "ui_back")
	close_btn.custom_minimum_size = Vector2(54, 54)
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

	var equip_btn := UrbanTheme.make_button("EQUIP THIS DECK", "terracotta", 68, 24, 26)
	equip_btn.pressed.connect(func() -> void:
		_on_deck_action(deck)
		_preview_modal.visible = false
	)
	col.add_child(equip_btn)
	_preview_modal.visible = true


func _on_deck_action(deck: DeckSkinData) -> void:
	if get_node("/root/Progression").unlock_and_select_deck(deck):
		_rebuild_list()
