class_name GamePassScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)

var _coins_lbl: Label
var _level_lbl: Label
var _xp_bar: ProgressBar
var _xp_lbl: Label
var _tier_list: VBoxContainer
var _preview_xp_btn: Button = null


func _ready() -> void:
	_build_ui()
	var prog := get_node_or_null("/root/Progression")
	if prog != null and not prog.pass_changed.is_connected(_refresh):
		prog.pass_changed.connect(_refresh)
	_refresh()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "game_pass")
	var hdr := UrbanTheme.make_header_panel("Rewards", "Play", "", func() -> void: back_requested.emit())
	_coins_lbl = hdr["right_label"]
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)

	var hero := UrbanTheme.make_glass_card("dark", 24, 26)
	body.add_child(hero["panel"])
	var htop := HBoxContainer.new()
	hero["vbox"].add_child(htop)
	var hcol := VBoxContainer.new()
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	htop.add_child(hcol)
	_level_lbl = UrbanTheme.make_label("Level 1", 46, UrbanTheme.SURFACE_IVORY, "display")
	hcol.add_child(_level_lbl)

	if OS.is_debug_build():
		_preview_xp_btn = UrbanTheme.make_button("+100 XP", "terracotta", 56, 20, 20)
		_preview_xp_btn.pressed.connect(func() -> void:
			var prog := get_node_or_null("/root/Progression")
			if prog == null or _is_pass_maxed():
				return
			prog.add_season_xp(100)
		)
		htop.add_child(_preview_xp_btn)

	_xp_bar = UrbanTheme.make_progress_bar(10.0, UrbanTheme.GOLD_BRIGHT, 18)
	_xp_bar.add_theme_stylebox_override("background", UrbanTheme.make_panel_style(Color(1, 1, 1, 0.16), Color.TRANSPARENT, 9, 0, 0.0))
	hero["vbox"].add_child(_xp_bar)
	_xp_lbl = UrbanTheme.make_label("", 25, UrbanTheme.IVORY_MUTED, "body")
	_xp_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero["vbox"].add_child(_xp_lbl)

	_tier_list = VBoxContainer.new()
	_tier_list.add_theme_constant_override("separation", 14)
	body.add_child(_tier_list)

	main_vbox.add_child(UrbanTheme.make_bottom_nav("game_pass", func(id: String) -> void: navigate_requested.emit(id)))


func _refresh() -> void:
	var prog := get_node_or_null("/root/Progression")
	if prog == null:
		return
	var max_tier := _max_pass_tier()
	var level := clampi(int(prog.season_level), 1, max_tier)
	var xp := int(prog.season_xp)
	_coins_lbl.text = "%d coins" % int(prog.coins)

	_level_lbl.text = "Level %d" % int(prog.season_level)
	if level >= max_tier:
		_xp_bar.value = 100.0
		_xp_lbl.text = "You have reached every reward here. Daily goals still pay out every day."
	else:
		var xp_in := clampi(xp % 100, 0, 100)
		_xp_bar.value = float(xp_in)
		_xp_lbl.text = "%d XP to level %d. A win gives %d XP, a loss %d." % [100 - xp_in, level + 1, prog.WIN_XP_REWARD, prog.LOSS_XP_REWARD]

	if _preview_xp_btn != null:
		_preview_xp_btn.disabled = level >= max_tier

	UrbanTheme.clear_old_children(_tier_list)

	for tier_info in CosmeticsCatalog.get_pass_tiers():
		var t_num := int(tier_info["tier"])
		var reward := int(tier_info["amount"])
		var claimed := bool(prog.is_tier_claimed(t_num))
		var can_claim := bool(prog.can_claim_tier(t_num))
		var unlocked := level >= t_num

		var card := UrbanTheme.make_glass_card("elevated" if unlocked else "base", 20, 22)
		_tier_list.add_child(card["panel"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card["vbox"].add_child(row)

		row.add_child(UrbanTheme.make_icon("check" if claimed else ("gift" if unlocked else "lock"), 44, UrbanTheme.ACCENT_TERRACOTTA if can_claim else UrbanTheme.INK_MUTED))

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UrbanTheme.make_label(str(tier_info["title"]), 27, UrbanTheme.INK_ESPRESSO, "ui"))
		info.add_child(UrbanTheme.make_label("Level %d: %s" % [t_num, str(tier_info["label"]).to_lower()], 23, UrbanTheme.INK_UMBER, "body"))

		var btn := UrbanTheme.make_button("Collected" if claimed else ("Collect" if can_claim else "Locked"), "terracotta" if can_claim else "ghost", 66, 24, 20)
		btn.custom_minimum_size.x = 148
		btn.disabled = claimed or not can_claim
		btn.pressed.connect(func() -> void:
			prog.claim_pass_tier(t_num, reward)
		)
		row.add_child(btn)


func _max_pass_tier() -> int:
	var max_tier := 1
	for tier_info in CosmeticsCatalog.get_pass_tiers():
		max_tier = maxi(max_tier, int(tier_info["tier"]))
	return max_tier


func _is_pass_maxed() -> bool:
	var prog := get_node_or_null("/root/Progression")
	if prog == null:
		return true
	return int(prog.season_level) >= _max_pass_tier()
