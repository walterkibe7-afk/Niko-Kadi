class_name RulesScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)

var _tab: String = "core"
var _tab_row: HBoxContainer
var _content_vbox: VBoxContainer
var _deck: DeckSkinData


func _ready() -> void:
	_deck = CosmeticsCatalog.get_deck(str(get_node("/root/Progression").selected_deck_id))
	_build_ui()
	_rebuild_content()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "rules")
	var hdr := UrbanTheme.make_sub_header("Rules", "Play", "", func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])

	var tab_margin := MarginContainer.new()
	tab_margin.add_theme_constant_override("margin_left", 20)
	tab_margin.add_theme_constant_override("margin_right", 20)
	tab_margin.add_theme_constant_override("margin_top", 16)
	main_vbox.add_child(tab_margin)
	_tab_row = HBoxContainer.new()
	_tab_row.add_theme_constant_override("separation", 10)
	tab_margin.add_child(_tab_row)

	var body := UrbanTheme.make_scroll_body(main_vbox)
	_content_vbox = VBoxContainer.new()
	_content_vbox.add_theme_constant_override("separation", 18)
	body.add_child(_content_vbox)

	var play_btn := UrbanTheme.make_button("Practise in a guided match", "gold", 84, 29, 26)
	play_btn.pressed.connect(func() -> void: navigate_requested.emit("guided_match"))
	UrbanTheme.make_footer(main_vbox).add_child(play_btn)


func _rebuild_content() -> void:
	UrbanTheme.clear_old_children(_tab_row)
	for t in [["core", "Basics"], ["specials", "Special cards"], ["kadi", "Winning"]]:
		var tid := str(t[0])
		var btn := UrbanTheme.make_button(str(t[1]), "primary" if _tab == tid else "secondary", 70, 26, 22)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			_tab = tid
			_rebuild_content()
		)
		_tab_row.add_child(btn)

	UrbanTheme.clear_old_children(_content_vbox)
	# Suits: 0 hearts, 1 diamonds, 2 clubs, 3 spades
	match _tab:
		"core":
			_add_rule([[0, 7], [0, 10]], "Match the suit or the number", "Everyone starts with 4 cards. On your turn, play a card with the same suit or number as the one in the middle.")
			_add_rule([], "Nothing to play? Draw one", "Take a card from the pile and your turn ends.")
			_add_rule([[0, 6], [3, 6]], "Play a pair together", "Cards with the same number can go down in one turn. Tap each one, then tap Play chain.")
			_add_rule([], "Never hold more than 10 cards", "With 11 cards in hand you are out of the match.")
			_add_rule([], "Watch your clock", "You have 10 minutes for the whole match. It only runs on your turn, and you are out if it reaches zero.")
		"specials":
			_add_rule([[3, 2], [0, 3]], "2 and 3: pick up", "The next player picks up 2 or 3 cards. They can add a 2 or 3 of the same suit or number and pass the total on, or cancel it with an Ace.")
			_add_rule([[3, 14]], "Ace: cancel or change suit", "Cancels a pick-up. Otherwise you choose the suit in play. Two Aces let you name the exact card.")
			_add_rule([[2, 11]], "Jack: skip", "The next player misses their turn, unless they answer with a Jack.")
			_add_rule([[1, 13]], "King: turn around", "Play goes the other way. With two players it skips, like a Jack. A King answers a King.")
			_add_rule([[0, 12], [2, 8]], "Queen and 8: questions", "Answer your own question straight away with a card of the same suit, but not a Jack or King. No answer? Draw one.")
		"kadi":
			_add_rule([[1, 5]], "Announce your last card", "When a play leaves you with one plain card, tap Niko Kadi. You can win once the turn has come back to you.")
			_add_rule([[3, 4], [2, 9]], "Finish on a plain card", "Your last card must be a 4, 5, 6, 7, 9 or 10. A special card can empty your hand, but it does not win.")
			_add_rule([], "Drawing cancels it", "If you pick up cards after announcing, you have to announce again.")
			_add_rule([[2, 11]], "No announcing after a skip", "With two players left, you can't announce on a Jack or King that skips the other player.")


func _add_rule(cards: Array, title: String, body_txt: String) -> void:
	var card := UrbanTheme.make_glass_card("elevated", 22, 24)
	_content_vbox.add_child(card["panel"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	card["vbox"].add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	row.add_child(col)
	var title_lbl := UrbanTheme.make_label(title, 31, UrbanTheme.INK_ESPRESSO, "display")
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title_lbl)
	var desc := UrbanTheme.make_label(body_txt, 25, UrbanTheme.INK_UMBER, "body")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(desc)
	for pair in cards:
		var thumb := UrbanTheme.make_deck_svg_thumb(_deck, false, pair[0], pair[1], Vector2(84, 118), 0.0)
		thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(thumb)
