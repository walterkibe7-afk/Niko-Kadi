class_name GamePassScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)

var _coins_lbl: Label
var _level_lbl: Label
var _xp_bar: ProgressBar
var _xp_lbl: Label
var _tier_list: VBoxContainer


func _ready() -> void:
	_build_ui()
	_refresh()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "game_pass", 56)
	var hdr := UrbanTheme.make_header_panel("GAME PASS", "Hub", "250 C", func() -> void: back_requested.emit())
	_coins_lbl = hdr["right_label"]
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)

	var hero := UrbanTheme.make_badged_card("SEASON 01 PASS", "oxblood", "oxblood", 20, 24)
	body.add_child(hero["root"])
	var htop := HBoxContainer.new()
	hero["vbox"].add_child(htop)
	var hcol := VBoxContainer.new()
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	htop.add_child(hcol)
	_level_lbl = UrbanTheme.make_label("PASS LEVEL 1", 36, UrbanTheme.INK_ESPRESSO, "display")
	hcol.add_child(_level_lbl)

	var preview_xp_btn := UrbanTheme.make_button("+100 XP", "terracotta", 56, 20, 20)
	preview_xp_btn.pressed.connect(func() -> void:
		get_node("/root/Progression").add_season_xp(100)
		_refresh()
	)
	htop.add_child(preview_xp_btn)

	_xp_bar = UrbanTheme.make_progress_bar(10.0, UrbanTheme.ACCENT_OXBLOOD, 14)
	hero["vbox"].add_child(_xp_bar)
	_xp_lbl = UrbanTheme.make_label("0/100 XP TO NEXT TIER", 19, UrbanTheme.INK_UMBER, "condensed")
	hero["vbox"].add_child(_xp_lbl)

	_tier_list = VBoxContainer.new()
	_tier_list.add_theme_constant_override("separation", 14)
	body.add_child(_tier_list)

	main_vbox.add_child(UrbanTheme.make_bottom_nav("game_pass", func(id: String) -> void: navigate_requested.emit(id)))


func _refresh() -> void:
	var prog := get_node("/root/Progression")
	var level := int(prog.season_level)
	var xp := int(prog.season_xp)
	_coins_lbl.text = "%d C" % int(prog.coins)

	var xp_in := xp % 100
	_level_lbl.text = "PASS LEVEL %d" % level
	_xp_bar.value = float(max(10, xp_in))
	_xp_lbl.text = "%d/100 XP TO TIER %d" % [xp_in, level + 1]

	for c in _tier_list.get_children():
		c.queue_free()

	for tier_info in CosmeticsCatalog.get_pass_tiers():
		var t_num := int(tier_info["tier"])
		var reward := int(tier_info["amount"])
		var claimed := bool(prog.is_tier_claimed(t_num))
		var can_claim := bool(prog.can_claim_tier(t_num))
		var unlocked := level >= t_num

		var card := UrbanTheme.make_glass_card("elevated" if unlocked else "base", 18, 22)
		_tier_list.add_child(card["panel"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card["vbox"].add_child(row)

		var badge := UrbanTheme.make_button(str(t_num), "primary" if unlocked else "ghost", 54, 22, 27, "")
		badge.custom_minimum_size = Vector2(54, 54)
		badge.disabled = true
		row.add_child(badge)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UrbanTheme.make_label(str(tier_info["title"]), 23, UrbanTheme.INK_ESPRESSO, "ui"))
		info.add_child(UrbanTheme.make_label("FREE: %s  ·  PREMIUM READY" % str(tier_info["label"]), 18, UrbanTheme.INK_UMBER, "body"))

		var btn := UrbanTheme.make_button("Claimed" if claimed else ("Claim" if can_claim else ("Claim" if unlocked else "Locked")), "terracotta" if can_claim else "ghost", 56, 20, 20)
		btn.custom_minimum_size = Vector2(132, 56)
		btn.disabled = claimed or not can_claim
		btn.pressed.connect(func() -> void:
			if prog.claim_pass_tier(t_num, reward):
				_refresh()
		)
		row.add_child(btn)
