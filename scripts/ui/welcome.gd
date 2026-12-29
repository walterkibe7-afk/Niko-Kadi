class_name WelcomeScreen
extends Control

## First launch: a name, then straight into a match that explains itself.

signal welcome_completed(player_name: String, wants_guided_match: bool)

const HERO_CARDS := [[0, 13], [1, 12], [2, 11], [3, 14]]  # suit, rank

var _name_input: LineEdit
var _name_hint: Label
var _name_card: Control
var _scroll: ScrollContainer
var _safe: MarginContainer
var _open_window_height := 0  # window height while the keyboard is closed
var _keyboard_height := func() -> int: return DisplayServer.virtual_keyboard_get_height()


func _ready() -> void:
	_build_ui()


# Android draws the keyboard over the game, so the page is shortened to end where it starts.
func _process(_delta: float) -> void:
	var window_height := get_window().size.y
	var covered: int = _keyboard_height.call()
	if covered <= 0:
		_open_window_height = window_height
	else:  # a phone that already shrank the window has made that much room itself
		covered -= maxi(_open_window_height - window_height, 0)
	var margin := ceili(maxi(covered, 0) * get_viewport_rect().size.y / maxf(window_height, 1.0))
	if margin != _safe.get_theme_constant("margin_bottom"):
		_safe.add_theme_constant_override("margin_bottom", margin)


func _keep_name_visible() -> void:
	if _safe.get_theme_constant("margin_bottom") > 0:
		_scroll.ensure_control_visible(_name_card)
		_scroll.ensure_control_visible(_name_input)


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "welcome")
	_safe = main_vbox.get_parent()
	_build_header(main_vbox)
	var body := UrbanTheme.make_scroll_body(main_vbox)
	(body.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll = body.get_parent().get_parent()
	_scroll.get_v_scroll_bar().changed.connect(_keep_name_visible, CONNECT_DEFERRED)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 22)

	var prog := get_node_or_null("/root/Progression")
	_build_hero(body, CosmeticsCatalog.get_deck(CosmeticsCatalog.DEFAULT_DECK_ID if prog == null else str(prog.selected_deck_id)))

	var card_box := UrbanTheme.make_glass_card("elevated", 24, 24)
	_name_card = card_box["panel"]
	body.add_child(_name_card)
	card_box["vbox"].add_child(UrbanTheme.make_label("Your name at the table", 26, UrbanTheme.INK_ESPRESSO, "ui"))
	_name_input = LineEdit.new()
	_name_input.max_length = 18
	_name_input.custom_minimum_size = Vector2(0, 80)
	_name_input.placeholder_text = "Name or nickname"
	UrbanTheme.style_line_edit(_name_input)
	_name_input.add_theme_font_size_override("font_size", 32)
	if prog != null and str(prog.player_name) != "Player":
		_name_input.text = str(prog.player_name)
	card_box["vbox"].add_child(_name_input)
	_name_hint = UrbanTheme.make_label("Type a name first, so other players know who you are.", 24, UrbanTheme.ACCENT_OXBLOOD, "body")
	_name_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_hint.visible = false
	card_box["vbox"].add_child(_name_hint)
	_name_input.text_changed.connect(func(_text: String) -> void: _name_hint.visible = false)

	var footer := UrbanTheme.make_footer(main_vbox)
	var learn_btn := UrbanTheme.make_button("Teach me while I play", "gold", 88, 32, 26)
	learn_btn.pressed.connect(func() -> void: _submit_welcome(true))
	footer.add_child(learn_btn)
	var known_btn := UrbanTheme.make_button("I already know Kadi", "secondary", 78, 27, 26)
	known_btn.pressed.connect(func() -> void: _submit_welcome(false))
	footer.add_child(known_btn)


# Same dark bar as the other screens, without a back button: there is nowhere to go back to.
func _build_header(main_vbox: VBoxContainer) -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UrbanTheme.make_bar_style(true))
	main_vbox.add_child(bar)
	var title := UrbanTheme.make_label("Welcome", 34, UrbanTheme.SURFACE_IVORY, "display")
	title.custom_minimum_size = Vector2(0, 86)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(title)


# Dark brass-edged card, like "Play online" on the main screen.
func _build_hero(body: VBoxContainer, deck: DeckSkinData) -> void:
	var hero := UrbanTheme.make_glass_card("dark", 28, 26)
	body.add_child(hero["panel"])
	var fan_center := CenterContainer.new()
	hero["vbox"].add_child(fan_center)
	var fan := Control.new()
	fan.custom_minimum_size = Vector2(430, 290)
	fan_center.add_child(fan)
	for i in HERO_CARDS.size():
		var angle := -18.0 + 12.0 * i
		var card := UrbanTheme.make_deck_svg_thumb(deck, false, HERO_CARDS[i][0], HERO_CARDS[i][1], Vector2(168, 235), angle)
		card.position = Vector2(12.0 + 80.0 * i, 24.0 + absf(angle) * 1.2)
		card.size = Vector2(168, 235)
		fan.add_child(card)

	hero["vbox"].add_child(_centered("Niko Kadi", 72, UrbanTheme.SURFACE_IVORY, "display"))
	hero["vbox"].add_child(_centered("The Kenyan card game. Match the suit or number, stack the pick-ups, and announce your last card.", 26, UrbanTheme.IVORY_MUTED, "body"))


func _centered(text: String, font_px: int, color: Color, kind: String) -> Label:
	var lbl := UrbanTheme.make_label(text, font_px, color, kind)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl


func _submit_welcome(wants_guided_match: bool) -> void:
	var chosen := _name_input.text.strip_edges()
	if not PlayerProgress.is_real_name(chosen):
		_name_hint.visible = true
		_name_input.grab_focus()
		return
	welcome_completed.emit(chosen, wants_guided_match)
