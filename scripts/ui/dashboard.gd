class_name Dashboard
extends Control

## The hub. Every way to play is one tap from here; everything else lives in the tabs.

signal navigate_requested(screen_id: String)

const NEW_PLAYER_MATCHES := 3
const HERO_CARDS := [[1, 13], [2, 11], [3, 14]]  # suit, rank

var _top_bar: Control
var _online_card: Control
var _today_card: Control
var _bottom_dock: Control
var _avatar_btn: Button
var _name_lbl: Label
var _lvl_lbl: Label
var _xp_bar: ProgressBar
var _coins_lbl: Label
var _rank_btn: Button
var _today_box: VBoxContainer


static func set_match_setup(p_setup: MatchSetup) -> void:
	RoomSession.setup = p_setup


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
	var main_vbox := UrbanTheme.make_root_shell(self, "dashboard")
	var prog := get_node("/root/Progression")
	_build_header(main_vbox)

	var body := UrbanTheme.make_scroll_body(main_vbox)
	(body.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_online_card(body, CosmeticsCatalog.get_deck(str(prog.selected_deck_id)))

	# New players get the lesson first, before the other ways to play
	if int(prog.matches_played) < NEW_PLAYER_MATCHES:
		body.add_child(UrbanTheme.make_link_card("bulb", "New to Kadi?", "Learn by playing one easy match", func() -> void: _emit_nav("guided_match")))

	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 14)
	body.add_child(pair)
	pair.add_child(_make_mode_tile("people", "With friends", "Same Wi-Fi or a code", "friends"))
	pair.add_child(_make_mode_tile("bot", "Against bots", "Works without internet", "classic_solo"))

	_rank_btn = UrbanTheme.make_link_card("trophy", "Ranked", " ", func() -> void: _emit_nav("ranked"))
	body.add_child(_rank_btn)

	var today := UrbanTheme.make_glass_card("elevated", 20, 24)
	_today_card = today["panel"]
	_today_box = today["vbox"]
	_today_box.add_theme_constant_override("separation", 10)
	body.add_child(_today_card)

	_bottom_dock = UrbanTheme.make_bottom_nav("dashboard", _emit_nav)
	main_vbox.add_child(_bottom_dock)


func _build_header(main_vbox: VBoxContainer) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UrbanTheme.make_bar_style(true))
	main_vbox.add_child(panel)
	_top_bar = panel
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	margin.add_child(row)

	_avatar_btn = UrbanTheme.make_button("A", "primary", 76, 34, 38)
	_avatar_btn.custom_minimum_size = Vector2(76, 76)
	_avatar_btn.pressed.connect(func() -> void: _emit_nav("profile"))
	row.add_child(_avatar_btn)

	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	identity.add_theme_constant_override("separation", 0)
	row.add_child(identity)
	_name_lbl = UrbanTheme.make_label("Player", 30, UrbanTheme.SURFACE_IVORY, "ui")
	_name_lbl.clip_text = true
	identity.add_child(_name_lbl)
	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 10)
	identity.add_child(level_row)
	_lvl_lbl = UrbanTheme.make_label("Level 1", 22, UrbanTheme.AMBER_TEXT, "ui")
	level_row.add_child(_lvl_lbl)
	_xp_bar = UrbanTheme.make_progress_bar(0.0, UrbanTheme.GOLD_BRIGHT, 12)
	_xp_bar.add_theme_stylebox_override("background", UrbanTheme.make_panel_style(Color(1, 1, 1, 0.16), Color.TRANSPARENT, 7, 0, 0.0))
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	level_row.add_child(_xp_bar)

	var coins := HBoxContainer.new()
	coins.add_theme_constant_override("separation", 6)
	row.add_child(coins)
	coins.add_child(UrbanTheme.make_icon("coin", 32, UrbanTheme.GOLD_BRIGHT))
	_coins_lbl = UrbanTheme.make_label("0", 28, UrbanTheme.SURFACE_IVORY, "condensed")
	_coins_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coins.add_child(_coins_lbl)

	var gear_btn := Button.new()
	gear_btn.flat = true
	gear_btn.focus_mode = Control.FOCUS_NONE
	gear_btn.custom_minimum_size = Vector2(68, 68)
	gear_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var gear := UrbanTheme.make_icon("gear", 40, UrbanTheme.IVORY_MUTED)
	gear.position = Vector2(14, 14)
	gear_btn.add_child(gear)
	gear_btn.pressed.connect(func() -> void:
		UrbanTheme.play_ui_sfx(gear_btn)
		_emit_nav("settings")
	)
	row.add_child(gear_btn)


func _build_online_card(body: VBoxContainer, deck: DeckSkinData) -> void:
	var card := UrbanTheme.make_glass_card("dark", 24, 28)
	_online_card = card["panel"]
	_online_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_online_card)
	var box: VBoxContainer = card["vbox"]
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 20)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	box.add_child(top)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 4)
	top.add_child(copy)
	copy.add_child(UrbanTheme.make_label("Play online", 54, UrbanTheme.SURFACE_IVORY, "display"))
	var desc := UrbanTheme.make_label("One real opponent. First to finish their cards wins.", 25, UrbanTheme.IVORY_MUTED, "body")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(desc)

	var fan := Control.new()
	fan.custom_minimum_size = Vector2(300, 236)
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(fan)
	for i in HERO_CARDS.size():
		var thumb := UrbanTheme.make_deck_svg_thumb(deck, false, HERO_CARDS[i][0], HERO_CARDS[i][1], Vector2(142, 199), -14.0 + 14.0 * i)
		thumb.position = Vector2(10.0 + 68.0 * i, 18.0 if i != 1 else 6.0)
		thumb.size = Vector2(142, 199)
		fan.add_child(thumb)

	var btn := UrbanTheme.make_button("Find an opponent", "gold", 92, 34, 28)
	btn.pressed.connect(func() -> void: _emit_nav("play_online"))
	box.add_child(btn)


func _make_mode_tile(icon_name: String, title: String, subtitle: String, target: String) -> Button:
	var btn := UrbanTheme.make_button("", "secondary", 158, 24, 24)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(func() -> void: _emit_nav(target))
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	btn.add_child(col)
	col.add_child(UrbanTheme.make_icon(icon_name, 52, UrbanTheme.ACCENT_TERRACOTTA))
	for part in [[title, 28, UrbanTheme.INK_ESPRESSO, "ui"], [subtitle, 22, UrbanTheme.INK_MUTED, "body"]]:
		var lbl := UrbanTheme.make_label(part[0], part[1], part[2], part[3])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(lbl)
	return btn


func _refresh_today(prog: Node) -> void:
	UrbanTheme.clear_old_children(_today_box)
	_today_box.add_child(UrbanTheme.make_label("Today", 30, UrbanTheme.INK_ESPRESSO, "display"))

	var gift_ready := bool(prog.can_claim_daily_reward())
	var day := (int(prog.daily_streak_day) % 7) + 1 if gift_ready else maxi(1, int(prog.daily_streak_day))
	_add_today_row(
		"flame",
		"Daily gift, day %d of 7" % day,
		"" if gift_ready else "Next one tomorrow",
		int(prog.next_daily_reward_coins()),
		gift_ready,
		not gift_ready,
		func() -> void: prog.claim_daily_reward()
	)
	for goal in prog.daily_goals():
		var goal_id := str(goal["id"])
		_add_today_row(
			"check" if bool(goal["claimed"]) or bool(goal["claimable"]) else "cards",
			str(goal["title"]),
			"%d of %d" % [int(goal["done"]), int(goal["target"])],
			int(goal["coins"]),
			bool(goal["claimable"]),
			bool(goal["claimed"]),
			func() -> void: prog.claim_daily_goal(goal_id)
		)


func _add_today_row(icon_name: String, title: String, detail: String, coins: int, ready: bool, finished: bool, on_claim: Callable) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 62
	row.add_theme_constant_override("separation", 14)
	_today_box.add_child(row)
	row.add_child(UrbanTheme.make_icon(icon_name, 34, UrbanTheme.INK_MUTED if finished else UrbanTheme.ACCENT_TERRACOTTA))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", -4)
	row.add_child(col)
	var title_lbl := UrbanTheme.make_label(title, 25, UrbanTheme.INK_MUTED if finished else UrbanTheme.INK_ESPRESSO, "ui")
	title_lbl.clip_text = true
	col.add_child(title_lbl)
	if not detail.is_empty() and not ready:
		col.add_child(UrbanTheme.make_label("Done" if finished and icon_name == "check" else detail, 21, UrbanTheme.INK_MUTED, "body"))
	if ready:
		var claim := UrbanTheme.make_button("Collect %d" % coins, "terracotta", 60, 24, 20)
		claim.custom_minimum_size.x = 168
		claim.pressed.connect(on_claim)
		row.add_child(claim)
	elif not finished:
		var amount := UrbanTheme.make_label("+%d" % coins, 26, UrbanTheme.ACCENT_TERRACOTTA, "condensed")
		row.add_child(amount)
		row.add_child(UrbanTheme.make_icon("coin", 26, UrbanTheme.ACCENT_TERRACOTTA))


func _emit_nav(screen_id: String) -> void:
	navigate_requested.emit(screen_id)


func refresh_from_progress() -> void:
	var prog := get_node("/root/Progression")
	var frame := CosmeticsCatalog.get_frame(str(prog.selected_frame_id))
	_avatar_btn.text = UrbanTheme.get_avatar_glyph(str(prog.avatar_id))
	for state in ["normal", "hover", "pressed"]:
		_avatar_btn.add_theme_stylebox_override(state, UrbanTheme.make_panel_style(frame["bg_color"], frame["border_color"], 38, 4, 0.0))
	for color_name in ["font_color", "font_hover_color", "font_pressed_color"]:
		_avatar_btn.add_theme_color_override(color_name, frame["border_color"])

	_name_lbl.text = str(prog.player_name)
	_lvl_lbl.text = "Level %d" % int(prog.season_level)
	_xp_bar.value = float(int(prog.season_xp) % 100)
	_coins_lbl.text = str(int(prog.coins))

	var rp := int(prog.rank_points)
	var tier := UrbanTheme.get_tier_for_rp(rp)
	var rank_lbl := _rank_btn.find_child("Subtitle", true, false) as Label
	rank_lbl.text = "%s, %d points. %d to the next rank" % [str(tier["name"]), rp, maxi(0, int(tier["max_rp"]) + 1 - rp)]
	_refresh_today(prog)


func get_tutorial_targets() -> Dictionary:
	return {
		"online": _online_card,
		"today": _today_card,
		"tabs": _bottom_dock,
	}


func _connect_progress_signals() -> void:
	var prog := get_node("/root/Progression")
	for progress_signal in [prog.profile_changed, prog.cosmetics_changed, prog.pass_changed]:
		if not progress_signal.is_connected(refresh_from_progress):
			progress_signal.connect(refresh_from_progress)
	prog.coins_changed.connect(_on_coins_changed)


func _on_coins_changed(_balance: int) -> void:
	refresh_from_progress()
