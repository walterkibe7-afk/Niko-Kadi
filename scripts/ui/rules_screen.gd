class_name RulesScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)

var _tab: String = "core"
var _tab_row: HBoxContainer
var _content_vbox: VBoxContainer


func _ready() -> void:
	_build_ui()
	_rebuild_content()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "rules", 58)
	var hdr := UrbanTheme.make_sub_header("HOW TO PLAY", "Back", "OFFICIAL RULES", func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])

	var tab_margin := MarginContainer.new()
	tab_margin.add_theme_constant_override("margin_left", 20)
	tab_margin.add_theme_constant_override("margin_right", 20)
	tab_margin.add_theme_constant_override("margin_top", 12)
	tab_margin.add_theme_constant_override("margin_bottom", 8)
	main_vbox.add_child(tab_margin)

	_tab_row = HBoxContainer.new()
	_tab_row.add_theme_constant_override("separation", 12)
	tab_margin.add_child(_tab_row)

	var body := UrbanTheme.make_scroll_body(main_vbox)
	_content_vbox = VBoxContainer.new()
	_content_vbox.add_theme_constant_override("separation", 20)
	body.add_child(_content_vbox)

	main_vbox.add_child(UrbanTheme.make_bottom_nav("dashboard", func(id: String) -> void: navigate_requested.emit(id)))


func _rebuild_tabs() -> void:
	UrbanTheme.clear_old_children(_tab_row)
	for t in [
		["core", "Core Flow"],
		["specials", "Action Cards"],
		["kadi", "Niko Kadi & Win"],
	]:
		var tid := str(t[0])
		var active := _tab == tid
		var btn := UrbanTheme.make_button(str(t[1]), "primary" if active else "secondary", 66, 24, 24)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			_tab = tid
			_rebuild_content()
		)
		_tab_row.add_child(btn)


func _rebuild_content() -> void:
	_rebuild_tabs()
	UrbanTheme.clear_old_children(_content_vbox)

	match _tab:
		"core":
			_add_rule_card(
				"DEAL & SETUP",
				"espresso",
				"4 Cards Each · 10-Card Ceiling",
				"Every player is dealt 4 cards from a standard 52-card deck with 1 starter card face up. Stay under the 10-card limit—holding 10 or more cards eliminates you immediately."
			)
			_add_rule_card(
				"MATCHING & CHAINS",
				"terracotta",
				"Match Suit or Rank",
				"Play any card matching the active suit or rank. Hold multiple cards of the same rank? Tap them to stage a multi-card chain, then tap the green checkmark to drop them together."
			)
			_add_rule_card(
				"CHESS CLOCK",
				"slate",
				"10:00 Active Turn Timer",
				"Your 10-minute match clock only ticks while it is your turn. If your clock flags to 00:00, your opponent wins the table."
			)
		"specials":
			_add_rule_card(
				"2 AND 3 · PENALTIES",
				"oxblood",
				"Stackable Pickups (+2 / +3)",
				"Forces the next player to pick up 2 or 3 cards. They may stack another 2 or 3 on top to pass the combined penalty forward—or block the entire stack with an Ace."
			)
			_add_rule_card(
				"ACE (A) · SUIT & BLOCK",
				"espresso",
				"Control Suit or Clear Penalties",
				"Play a single Ace to cancel an incoming 2/3 stack or choose a new active suit. Play two Aces together to call an exact rank and suit."
			)
			_add_rule_card(
				"J & K · SKIP & REVERSE",
				"terracotta",
				"Turn Control & Chaining",
				"Jack skips the next seat; King reverses table direction (acts as a skip in 2-player games). Opponents may counter with a matching J or K—whoever plays last claims the next turn."
			)
			_add_rule_card(
				"Q & 8 · QUESTIONS",
				"slate",
				"Must Be Answered Same Turn",
				"Queen and 8 are Question cards. Pair them with a matching-suit card right away. If left unanswered, you must pick 1 card and pass the turn."
			)
		"kadi":
			_add_rule_card(
				"DECLARING NIKO KADI",
				"oxblood",
				"Tap Before Leaving 1 Card",
				"When a play leaves you with 1 final plain card (4, 5, 6, 7, 9, or 10), toggle NIKO KADI! Your last card stays locked until your declaration survives one opponent turn."
			)
			_add_rule_card(
				"WINNING THE HAND",
				"terracotta",
				"Finish With a Plain Card",
				"You win only by shedding a plain card (4–10) after declaring Niko Kadi. Finishing on an Action Card (2, 3, 8, Q, J, K, A) never wins the match."
			)

	var play_btn := UrbanTheme.make_button("▶  PLAY CLASSIC MATCH", "terracotta", 74, 26, 28)
	play_btn.pressed.connect(func() -> void: navigate_requested.emit("classic_mode"))
	_content_vbox.add_child(play_btn)


func _add_rule_card(badge: String, tone: String, title: String, body_txt: String) -> void:
	var rule_card := UrbanTheme.make_badged_card(badge, tone, "elevated", 24, 26)
	_content_vbox.add_child(rule_card["root"])
	var box: VBoxContainer = rule_card["vbox"]
	box.add_child(UrbanTheme.make_label(title, 34, UrbanTheme.INK_ESPRESSO, "display"))
	var desc := UrbanTheme.make_label(body_txt, 24, UrbanTheme.INK_UMBER, "body")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(desc)
