class_name Dashboard
extends Control

signal classic_mode_requested
signal navigate_requested(screen_id: String)
signal replay_tutorial_requested

var _top_bar: Control
var _classic_card: Control
var _game_pass_tile: Control
var _bottom_dock: Control
var _notif_popover: PanelContainer
var _daily_modal: PanelContainer
var _avatar_btn: Button
var _name_lbl: Label
var _lvl_lbl: Label
var _xp_bar: ProgressBar
var _xp_lbl: Label
var _coins_lbl: Label
var _rank_div_lbl: Label
var _rank_rp_lbl: Label
var _rank_bar: ProgressBar
var _rank_badge_lbl: Label
var _rank_next_lbl: Label
var _deck_name_lbl: Label
var _pass_tier_lbl: Label
var _daily_streak_lbl: Label
var _daily_reward_lbl: Label
var _daily_claim_btn: Button
var _daily_grid: GridContainer


static func set_match_setup(p_setup: MatchSetup) -> void:
	RoomSession.setup = p_setup


static func start_quick_play(mode_id: String, p_player_count: int = -1) -> void:
	RoomSession.service.quick_play(mode_id, Time.get_ticks_msec(), p_player_count)


func _ready() -> void:
	if not RoomSession.is_installed():
		var prog: Node = get_node("/root/Progression")
		RoomSession.install(LocalRoomService.new(prog.player_name))
	_build_ui()
	_connect_progress_signals()
	refresh_from_progress()
	modulate.a = 0.0
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 1.0, 0.28)


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "dashboard", 56)

	# 1. Top Player Header (enlarged for comfortable mobile touch & clarity)
	var hdr_panel := PanelContainer.new()
	hdr_panel.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(UrbanTheme.BG_WARM_CREAM, 0.96), UrbanTheme.INK_ESPRESSO, 0, 2, 0.0))
	main_vbox.add_child(hdr_panel)
	_top_bar = hdr_panel

	var hdr_m := MarginContainer.new()
	hdr_m.add_theme_constant_override("margin_left", 18)
	hdr_m.add_theme_constant_override("margin_right", 18)
	hdr_m.add_theme_constant_override("margin_top", 12)
	hdr_m.add_theme_constant_override("margin_bottom", 12)
	hdr_panel.add_child(hdr_m)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 10)
	hdr_m.add_child(hdr_row)

	_avatar_btn = UrbanTheme.make_button("A", "primary", 60, 26, 30)
	_avatar_btn.custom_minimum_size = Vector2(60, 60)
	_avatar_btn.pressed.connect(func() -> void: _emit_nav("profile"))
	hdr_row.add_child(_avatar_btn)

	var identity_col := VBoxContainer.new()
	identity_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity_col.add_theme_constant_override("separation", 4)
	hdr_row.add_child(identity_col)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	identity_col.add_child(name_row)

	_name_lbl = UrbanTheme.make_label("Player", 24, UrbanTheme.INK_ESPRESSO, "ui")
	_name_lbl.clip_text = true
	name_row.add_child(_name_lbl)
	_lvl_lbl = UrbanTheme.make_label("LVL 1", 19, UrbanTheme.INK_MUTED, "condensed")
	name_row.add_child(_lvl_lbl)

	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 8)
	identity_col.add_child(xp_row)
	_xp_bar = UrbanTheme.make_progress_bar(10.0, UrbanTheme.INK_ESPRESSO, 10)
	_xp_bar.custom_minimum_size = Vector2(120, 10)
	xp_row.add_child(_xp_bar)
	_xp_lbl = UrbanTheme.make_label("0/100 XP", 18, UrbanTheme.INK_MUTED, "condensed")
	xp_row.add_child(_xp_lbl)

	var coins_box := PanelContainer.new()
	coins_box.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 18, 2, 0.0))
	hdr_row.add_child(coins_box)
	var cm := MarginContainer.new()
	cm.add_theme_constant_override("margin_left", 14)
	cm.add_theme_constant_override("margin_right", 14)
	cm.add_theme_constant_override("margin_top", 10)
	cm.add_theme_constant_override("margin_bottom", 10)
	coins_box.add_child(cm)
	_coins_lbl = UrbanTheme.make_label("250 C", 21, UrbanTheme.INK_ESPRESSO, "condensed")
	cm.add_child(_coins_lbl)

	var streak_btn := UrbanTheme.make_button("★", "terracotta", 52, 22, 26)
	streak_btn.custom_minimum_size = Vector2(52, 52)
	streak_btn.pressed.connect(_open_daily_modal)
	hdr_row.add_child(streak_btn)

	var bell_btn := UrbanTheme.make_button("◉", "secondary", 52, 22, 26)
	bell_btn.custom_minimum_size = Vector2(52, 52)
	bell_btn.pressed.connect(_toggle_notifications)
	hdr_row.add_child(bell_btn)

	var gear_btn := UrbanTheme.make_button("⚙", "secondary", 52, 22, 26)
	gear_btn.custom_minimum_size = Vector2(52, 52)
	gear_btn.pressed.connect(func() -> void: _emit_nav("settings"))
	hdr_row.add_child(gear_btn)

	# 2. Scrollable Body
	var body := UrbanTheme.make_scroll_body(main_vbox)
	var prog := get_node("/root/Progression")
	var deck := CosmeticsCatalog.get_deck(str(prog.selected_deck_id))

	# --- CLASSIC MODE HERO CARD ---
	var classic_wrap := UrbanTheme.make_badged_card("CLASSIC MODE", "espresso", "elevated", 22, 24)
	_classic_card = classic_wrap["panel"]
	var classic_box: VBoxContainer = classic_wrap["vbox"]
	body.add_child(classic_wrap["root"])

	var classic_top := HBoxContainer.new()
	classic_top.add_theme_constant_override("separation", 14)
	classic_box.add_child(classic_top)

	var classic_copy := VBoxContainer.new()
	classic_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	classic_copy.add_theme_constant_override("separation", 6)
	classic_top.add_child(classic_copy)

	classic_copy.add_child(UrbanTheme.make_label("10-CARD LIMIT · 10:00 CLOCK", 18, UrbanTheme.INK_MUTED, "ui"))
	classic_copy.add_child(UrbanTheme.make_label("CLASSIC MODE", 38, UrbanTheme.INK_ESPRESSO, "display"))
	var classic_desc := UrbanTheme.make_label(
		"Choose Quick Play matchmaking, Solo bot tables, or Play with Friends rooms.",
		20,
		UrbanTheme.INK_UMBER,
		"body"
	)
	classic_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	classic_copy.add_child(classic_desc)
	classic_top.add_child(UrbanTheme.make_deck_svg_thumb(deck, true, 3, 14, Vector2(72, 100), -6.0))

	var classic_well := UrbanTheme.make_inset_well(12, 16)
	classic_box.add_child(classic_well["panel"])
	var classic_summary := UrbanTheme.make_label("QUICK PLAY  ·  SOLO VS BOTS  ·  FRIENDS", 18, UrbanTheme.INK_UMBER, "ui")
	classic_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	classic_well["vbox"].add_child(classic_summary)

	var open_classic_btn := UrbanTheme.make_button("▶  OPEN CLASSIC MODE", "terracotta", 68, 24, 24)
	open_classic_btn.pressed.connect(func() -> void: classic_mode_requested.emit())
	classic_box.add_child(open_classic_btn)

	# --- RANKED MODE HERO CARD ---
	var ranked_wrap := UrbanTheme.make_badged_card("RANKED CIRCUIT", "oxblood", "oxblood", 22, 24)
	var ranked_box: VBoxContainer = ranked_wrap["vbox"]
	body.add_child(ranked_wrap["root"])

	var ranked_top := HBoxContainer.new()
	ranked_top.add_theme_constant_override("separation", 14)
	ranked_box.add_child(ranked_top)

	var ranked_copy := VBoxContainer.new()
	ranked_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ranked_copy.add_theme_constant_override("separation", 4)
	ranked_top.add_child(ranked_copy)
	ranked_copy.add_child(UrbanTheme.make_label("COMPETITIVE LADDER · SEASON 01", 18, UrbanTheme.ACCENT_OXBLOOD, "ui"))
	ranked_copy.add_child(UrbanTheme.make_label("RANKED MODE", 38, UrbanTheme.INK_ESPRESSO, "display"))

	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(70, 70)
	badge.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color("#F3E2E0"), UrbanTheme.ACCENT_OXBLOOD, 35, 2, 0.0))
	ranked_top.add_child(badge)
	_rank_badge_lbl = UrbanTheme.make_label("♛\nI", 21, UrbanTheme.ACCENT_OXBLOOD, "condensed")
	_rank_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rank_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(_rank_badge_lbl)

	var div_row := HBoxContainer.new()
	ranked_box.add_child(div_row)
	_rank_div_lbl = UrbanTheme.make_label("GOLD DIVISION", 22, UrbanTheme.INK_ESPRESSO, "ui")
	_rank_div_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div_row.add_child(_rank_div_lbl)
	_rank_rp_lbl = UrbanTheme.make_label("0 RP", 28, UrbanTheme.ACCENT_OXBLOOD, "condensed")
	div_row.add_child(_rank_rp_lbl)

	_rank_bar = UrbanTheme.make_progress_bar(40.0, UrbanTheme.ACCENT_OXBLOOD, 14)
	ranked_box.add_child(_rank_bar)

	_rank_next_lbl = UrbanTheme.make_label("1000 RP  ·  NEXT TIER 1500 RP", 19, UrbanTheme.INK_MUTED, "condensed")
	ranked_box.add_child(_rank_next_lbl)

	var find_ranked_btn := UrbanTheme.make_button("⚔  FIND RANKED MATCH", "oxblood", 68, 24, 24)
	find_ranked_btn.pressed.connect(func() -> void: _emit_nav("ranked"))
	ranked_box.add_child(find_ranked_btn)

	# --- 2-COLUMN QUICK ROW: EQUIPPED DECK + GAME PASS ---
	var quick_grid := GridContainer.new()
	quick_grid.columns = 2
	quick_grid.add_theme_constant_override("h_separation", 12)
	body.add_child(quick_grid)

	var deck_tile := UrbanTheme.make_button("", "secondary", 104, 20, 22)
	deck_tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck_tile.pressed.connect(func() -> void: _emit_nav("collection"))
	quick_grid.add_child(deck_tile)

	var dm := MarginContainer.new()
	dm.set_anchors_preset(Control.PRESET_FULL_RECT)
	dm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dm.add_theme_constant_override("margin_left", 14)
	dm.add_theme_constant_override("margin_right", 14)
	dm.add_theme_constant_override("margin_top", 12)
	dm.add_theme_constant_override("margin_bottom", 12)
	deck_tile.add_child(dm)
	var drow := HBoxContainer.new()
	drow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drow.add_theme_constant_override("separation", 12)
	dm.add_child(drow)
	var thumb := UrbanTheme.make_deck_svg_thumb(deck, false, 3, 14, Vector2(52, 74), 0.0)
	thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER  # keep card proportions in a taller tile
	drow.add_child(thumb)
	var dcol := VBoxContainer.new()
	dcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dcol.alignment = BoxContainer.ALIGNMENT_CENTER
	drow.add_child(dcol)
	dcol.add_child(UrbanTheme.make_label("EQUIPPED DECK", 16, UrbanTheme.INK_MUTED, "ui"))
	_deck_name_lbl = UrbanTheme.make_label(deck.display_name, 21, UrbanTheme.INK_ESPRESSO, "ui")
	_deck_name_lbl.clip_text = true
	dcol.add_child(_deck_name_lbl)

	var pass_tile := UrbanTheme.make_button("", "secondary", 104, 20, 22)
	pass_tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass_tile.pressed.connect(func() -> void: _emit_nav("game_pass"))
	quick_grid.add_child(pass_tile)
	_game_pass_tile = pass_tile

	var pm := MarginContainer.new()
	pm.set_anchors_preset(Control.PRESET_FULL_RECT)
	pm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pm.add_theme_constant_override("margin_left", 16)
	pm.add_theme_constant_override("margin_right", 16)
	pm.add_theme_constant_override("margin_top", 12)
	pm.add_theme_constant_override("margin_bottom", 12)
	pass_tile.add_child(pm)
	var pcol := VBoxContainer.new()
	pcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pcol.alignment = BoxContainer.ALIGNMENT_CENTER
	pm.add_child(pcol)
	pcol.add_child(UrbanTheme.make_label("GAME PASS", 16, UrbanTheme.INK_MUTED, "ui"))
	_pass_tier_lbl = UrbanTheme.make_label("TIER 1 · 0/5", 26, UrbanTheme.INK_ESPRESSO, "condensed")
	pcol.add_child(_pass_tier_lbl)

	# --- 3-COLUMN UTILITY ROW ---
	var util_grid := GridContainer.new()
	util_grid.columns = 3
	util_grid.add_theme_constant_override("h_separation", 10)
	body.add_child(util_grid)

	for item in [
		{"id": "arenas", "title": "ARENAS", "sub": "4 TABLES"},
		{"id": "rules", "title": "RULES", "sub": "HOW TO PLAY"},
		{"id": "settings", "title": "SETTINGS", "sub": "AUDIO · MIX"},
	]:
		var ubtn := UrbanTheme.make_button("", "secondary", 86, 19, 20)
		ubtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var target_id: String = str(item["id"])
		ubtn.pressed.connect(func() -> void: _emit_nav(target_id))
		util_grid.add_child(ubtn)

		var um := MarginContainer.new()
		um.set_anchors_preset(Control.PRESET_FULL_RECT)
		um.mouse_filter = Control.MOUSE_FILTER_IGNORE
		um.add_theme_constant_override("margin_left", 10)
		um.add_theme_constant_override("margin_right", 10)
		um.add_theme_constant_override("margin_top", 12)
		um.add_theme_constant_override("margin_bottom", 12)
		ubtn.add_child(um)
		var ucol := VBoxContainer.new()
		ucol.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ucol.alignment = BoxContainer.ALIGNMENT_CENTER
		um.add_child(ucol)
		ucol.add_child(UrbanTheme.make_label(str(item["title"]), 20, UrbanTheme.INK_ESPRESSO, "ui"))
		ucol.add_child(UrbanTheme.make_label(str(item["sub"]), 17, UrbanTheme.INK_MUTED, "condensed"))

	# Tall screens: share the spare height between the rows instead of leaving a gap above the dock
	(body.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	for grid in [quick_grid, util_grid]:
		(grid as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
		for tile in grid.get_children():
			(tile as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	for wrap in [classic_wrap, ranked_wrap]:
		(wrap["root"] as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
		(wrap["panel"] as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
		(wrap["vbox"] as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	# Weighted by each row's natural height so they all grow by about the same proportion.
	# (Not measured: wrapped text reports an inflated minimum before the first layout.)
	(classic_wrap["root"] as Control).size_flags_stretch_ratio = 340.0
	(ranked_wrap["root"] as Control).size_flags_stretch_ratio = 334.0
	quick_grid.size_flags_stretch_ratio = 104.0
	util_grid.size_flags_stretch_ratio = 86.0

	# 3. Bottom Navigation Bar
	_bottom_dock = UrbanTheme.make_bottom_nav("dashboard", _emit_nav)
	main_vbox.add_child(_bottom_dock)

	# 4. Notifications Popover
	_notif_popover = PanelContainer.new()
	_notif_popover.visible = false
	_notif_popover.position = Vector2(260, 140)
	_notif_popover.size = Vector2(436, 260)
	_notif_popover.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 20, 2, 0.22))
	add_child(_notif_popover)
	var nm := MarginContainer.new()
	nm.add_theme_constant_override("margin_left", 18)
	nm.add_theme_constant_override("margin_right", 18)
	nm.add_theme_constant_override("margin_top", 16)
	nm.add_theme_constant_override("margin_bottom", 16)
	_notif_popover.add_child(nm)
	var ncol := VBoxContainer.new()
	ncol.add_theme_constant_override("separation", 10)
	nm.add_child(ncol)
	ncol.add_child(UrbanTheme.make_label("CIRCUIT NOTICES", 21, UrbanTheme.INK_ESPRESSO, "ui"))
	var n1 := UrbanTheme.make_label("• Season 01 Pass active — earn XP in Solo, Quick Play, or Friends rooms.", 19, UrbanTheme.INK_UMBER, "body")
	n1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ncol.add_child(n1)
	var rules_btn := UrbanTheme.make_button("Open How to Play / Rules", "primary", 52, 20, 18)
	rules_btn.pressed.connect(func() -> void:
		_notif_popover.visible = false
		_emit_nav("rules")
	)
	ncol.add_child(rules_btn)
	var tour_btn := UrbanTheme.make_button("Replay Dashboard Tutorial", "secondary", 52, 20, 18)
	tour_btn.pressed.connect(func() -> void:
		_notif_popover.visible = false
		replay_tutorial_requested.emit()
	)
	ncol.add_child(tour_btn)

	# 5. Daily Streak Modal
	_build_daily_modal()


func _build_daily_modal() -> void:
	_daily_modal = PanelContainer.new()
	_daily_modal.visible = false
	_daily_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_daily_modal.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(0.102, 0.086, 0.071, 0.64), Color(0, 0, 0, 0), 0, 0, 0.0))
	add_child(_daily_modal)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_daily_modal.add_child(center)

	var box := Control.new()
	box.custom_minimum_size = Vector2(580, 520)
	center.add_child(box)

	var badged := UrbanTheme.make_badged_card("DAILY LOGIN", "terracotta", "elevated", 26, 26)
	badged["root"].set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_child(badged["root"])

	var vbox: VBoxContainer = badged["vbox"]
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	_daily_streak_lbl = UrbanTheme.make_label("DAILY STREAK · DAY 1", 26, UrbanTheme.INK_ESPRESSO, "ui")
	_daily_streak_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_daily_streak_lbl)

	_daily_reward_lbl = UrbanTheme.make_label("+100 COINS", 42, UrbanTheme.ACCENT_TERRACOTTA, "display")
	_daily_reward_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_daily_reward_lbl)

	_daily_grid = GridContainer.new()
	_daily_grid.columns = 7
	_daily_grid.add_theme_constant_override("h_separation", 8)
	vbox.add_child(_daily_grid)

	_daily_claim_btn = UrbanTheme.make_button("CLAIM REWARD", "terracotta", 66, 23, 24)
	_daily_claim_btn.pressed.connect(func() -> void:
		var prog := get_node("/root/Progression")
		if prog.claim_daily_reward():
			_refresh_daily_modal()
			refresh_from_progress()
	)
	vbox.add_child(_daily_claim_btn)

	var close_btn := UrbanTheme.make_button("CLOSE", "ghost", 56, 20, 20, "ui_back")
	close_btn.pressed.connect(func() -> void: _daily_modal.visible = false)
	vbox.add_child(close_btn)


func _open_daily_modal() -> void:
	_refresh_daily_modal()
	_daily_modal.visible = true


func _refresh_daily_modal() -> void:
	var prog := get_node("/root/Progression")
	var can_claim := bool(prog.can_claim_daily_reward())
	var current_day := int(prog.daily_streak_day)
	var next_day := (current_day % 7) + 1
	var next_coins := int(prog.next_daily_reward_coins())
	_daily_streak_lbl.text = "DAILY STREAK · DAY %d / 7" % (next_day if can_claim else maxi(1, current_day))
	_daily_reward_lbl.text = "+%d COINS" % next_coins if can_claim else "CLAIMED TODAY"

	for c in _daily_grid.get_children():
		c.queue_free()
	for d in range(1, 8):
		var done := d <= current_day
		var is_today := can_claim and d == next_day
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.custom_minimum_size = Vector2(0, 74)
		tile.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(
			UrbanTheme.ACCENT_TERRACOTTA if is_today else (UrbanTheme.SURFACE_IVORY if done else UrbanTheme.BG_INSET),
			UrbanTheme.INK_ESPRESSO,
			14, 2, 0.0
		))
		_daily_grid.add_child(tile)
		var tc := VBoxContainer.new()
		tc.alignment = BoxContainer.ALIGNMENT_CENTER
		tile.add_child(tc)
		var dl := UrbanTheme.make_label("D%d" % d, 18, UrbanTheme.SURFACE_IVORY if is_today else UrbanTheme.INK_ESPRESSO, "ui")
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tc.add_child(dl)
		var cl := UrbanTheme.make_label("%d" % (75 + d * 25), 17, UrbanTheme.SURFACE_IVORY if is_today else UrbanTheme.INK_MUTED, "condensed")
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tc.add_child(cl)

	_daily_claim_btn.disabled = not can_claim
	_daily_claim_btn.text = "CLAIM +%d COINS" % next_coins if can_claim else "COME BACK TOMORROW"
	UrbanTheme.apply_button_variant(_daily_claim_btn, "terracotta" if can_claim else "ghost", 24)


func _toggle_notifications() -> void:
	_notif_popover.visible = not _notif_popover.visible


func _emit_nav(screen_id: String) -> void:
	navigate_requested.emit(screen_id)


func refresh_from_progress() -> void:
	var prog := get_node("/root/Progression")
	var xp_in_lvl := int(prog.season_xp) % 100
	var frame := CosmeticsCatalog.get_frame(str(prog.selected_frame_id))
	_avatar_btn.text = UrbanTheme.get_avatar_glyph(str(prog.avatar_id))
	var av_sb := UrbanTheme.make_panel_style(frame["bg_color"], frame["border_color"], 30, 3, 0.08)
	_avatar_btn.add_theme_stylebox_override("normal", av_sb)
	_avatar_btn.add_theme_color_override("font_color", frame["border_color"])

	_name_lbl.text = str(prog.player_name)
	_lvl_lbl.text = "LVL %d" % int(prog.season_level)
	_xp_bar.value = float(max(8, xp_in_lvl))
	_xp_lbl.text = "%d/100 XP" % xp_in_lvl
	_coins_lbl.text = "%d C" % int(prog.coins)
	_pass_tier_lbl.text = "TIER %d · %d/5" % [int(prog.season_level), prog.claimed_pass_tiers.size()]
	_deck_name_lbl.text = CosmeticsCatalog.get_deck(str(prog.selected_deck_id)).display_name

	var rp := int(prog.rank_points)
	var tier := UrbanTheme.get_tier_for_rp(rp)
	var span := float(maxi(1, int(tier["max_rp"]) - int(tier["min_rp"])))
	_rank_div_lbl.text = "%s DIVISION" % str(tier["name"]).to_upper()
	_rank_rp_lbl.text = "%d RP" % rp
	_rank_badge_lbl.text = "♛\n%s" % str(tier["code"])
	_rank_bar.value = clampf(float(rp - int(tier["min_rp"])) * 100.0 / span, 6.0, 100.0)
	_rank_next_lbl.text = "%d RP  ·  NEXT TIER %d RP" % [int(tier["min_rp"]), int(tier["max_rp"]) + 1]


func get_tutorial_targets() -> Dictionary:
	return {
		"top_bar": _top_bar,
		"game_pass": _game_pass_tile,
		"bottom_dock": _bottom_dock,
		"play_button": _classic_card,
	}


func _connect_progress_signals() -> void:
	var prog := get_node("/root/Progression")
	if not prog.profile_changed.is_connected(refresh_from_progress):
		prog.profile_changed.connect(refresh_from_progress)
	if not prog.cosmetics_changed.is_connected(refresh_from_progress):
		prog.cosmetics_changed.connect(refresh_from_progress)
	if not prog.pass_changed.is_connected(refresh_from_progress):
		prog.pass_changed.connect(refresh_from_progress)
	prog.coins_changed.connect(func(_bal: int) -> void: refresh_from_progress())
