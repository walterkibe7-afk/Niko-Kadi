class_name WelcomeScreen
extends Control

signal welcome_completed(player_name: String)

const SLIDES := [
	{
		"badge": "WELCOME",
		"title": "Welcome to Niko Kadi",
		"body": "Master tactical card chains, Aces suit control, and penalty stacks across solo AI tables and ranked circuits.",
	},
	{
		"badge": "PLAY WITH FRIENDS",
		"title": "Tabletop Rooms",
		"body": "Invite friends into 2–4 player rooms or fill empty seats with bots whenever you want a quick round.",
	},
	{
		"badge": "COMPETE & WIN",
		"title": "Climb the Circuit",
		"body": "Protect the 10-card limit, beat the 10:00 clock, and unlock archival deck artwork as you level up.",
	},
]

var _slide_idx: int = 0
var _slide_title: Label
var _slide_body: Label
var _slide_badge_lbl: Label
var _dots_row: HBoxContainer
var _name_input: LineEdit
var _cta_btn: Button
var _main_card: Control


func _ready() -> void:
	_build_ui()
	_refresh_slide()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "welcome", 64)
	var body_margin := MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 24)
	body_margin.add_theme_constant_override("margin_right", 24)
	body_margin.add_theme_constant_override("margin_top", 12)
	body_margin.add_theme_constant_override("margin_bottom", 34)
	main_vbox.add_child(body_margin)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 20)
	body_margin.add_child(col)

	var top_strip := HBoxContainer.new()
	col.add_child(top_strip)
	var spacer_l := Control.new()
	spacer_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_strip.add_child(spacer_l)
	var skip_btn := UrbanTheme.make_button("Skip", "ghost", 52, 20, 20, "ui_back")
	skip_btn.custom_minimum_size = Vector2(108, 52)
	skip_btn.pressed.connect(func() -> void: _submit_welcome())
	top_strip.add_child(skip_btn)

	var spacer_top := Control.new()
	spacer_top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer_top)

	var badged := UrbanTheme.make_badged_card("WELCOME", "espresso", "elevated", 24, 26)
	_main_card = badged["root"]
	var badge_pill: PanelContainer = badged["badge"]
	_slide_badge_lbl = badge_pill.get_child(0) as Label
	var card_box: VBoxContainer = badged["vbox"]
	card_box.add_theme_constant_override("separation", 16)
	col.add_child(_main_card)

	var crest := PanelContainer.new()
	crest.custom_minimum_size = Vector2(132, 132)
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	crest.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.BG_INSET, UrbanTheme.INK_ESPRESSO, 66, 2, 0.06))
	card_box.add_child(crest)

	var prog := get_node_or_null("/root/Progression")
	var deck := CosmeticsCatalog.get_deck(CosmeticsCatalog.DEFAULT_DECK_ID if prog == null else str(prog.selected_deck_id))
	var thumb_center := CenterContainer.new()
	crest.add_child(thumb_center)
	thumb_center.add_child(UrbanTheme.make_deck_svg_thumb(deck, false, 3, 14, Vector2(66, 92), 0.0))

	_slide_title = UrbanTheme.make_label("Welcome to Niko Kadi", 36, UrbanTheme.INK_ESPRESSO, "display")
	_slide_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_box.add_child(_slide_title)

	_slide_body = UrbanTheme.make_label("", 22, UrbanTheme.INK_UMBER, "body")
	_slide_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slide_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_box.add_child(_slide_body)

	var well := UrbanTheme.make_inset_well(14, 18)
	card_box.add_child(well["panel"])
	well["vbox"].add_child(UrbanTheme.make_label("PLAYER CALLSIGN", 18, UrbanTheme.INK_MUTED, "ui"))
	_name_input = LineEdit.new()
	_name_input.max_length = 18
	_name_input.custom_minimum_size = Vector2(0, 60)
	_name_input.add_theme_font_override("font", UrbanTheme.font_ui())
	_name_input.add_theme_font_size_override("font_size", 23)
	_name_input.placeholder_text = "Enter callsign (e.g. KadiAce)"
	if prog != null and str(prog.player_name) != "Player":
		_name_input.text = str(prog.player_name)
	_name_input.add_theme_stylebox_override("normal", UrbanTheme.make_panel_style(UrbanTheme.SURFACE_IVORY, UrbanTheme.INK_ESPRESSO, 14, 2, 0.0))
	_name_input.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)
	_name_input.add_theme_color_override("font_placeholder_color", UrbanTheme.INK_MUTED)
	_name_input.text_submitted.connect(func(_t: String) -> void: _submit_welcome())
	well["vbox"].add_child(_name_input)

	_dots_row = HBoxContainer.new()
	_dots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_dots_row.add_theme_constant_override("separation", 10)
	col.add_child(_dots_row)

	var spacer_bottom := Control.new()
	spacer_bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer_bottom)

	_cta_btn = UrbanTheme.make_button("CONTINUE", "terracotta", 72, 25, 28)
	_cta_btn.pressed.connect(_on_cta_pressed)
	col.add_child(_cta_btn)


func _refresh_slide() -> void:
	var s: Dictionary = SLIDES[_slide_idx]
	_slide_badge_lbl.text = str(s["badge"])
	_slide_title.text = str(s["title"])
	_slide_body.text = str(s["body"])
	_cta_btn.text = "GET STARTED" if _slide_idx == SLIDES.size() - 1 else "CONTINUE"

	for c in _dots_row.get_children():
		c.queue_free()
	for i in range(SLIDES.size()):
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(36 if i == _slide_idx else 14, 14)
		dot.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(
			UrbanTheme.ACCENT_TERRACOTTA if i == _slide_idx else UrbanTheme.SURFACE_IVORY,
			UrbanTheme.INK_ESPRESSO,
			7, 2, 0.0
		))
		_dots_row.add_child(dot)


func _on_cta_pressed() -> void:
	if _slide_idx < SLIDES.size() - 1:
		_slide_idx += 1
		_refresh_slide()
		return
	_submit_welcome()


func _submit_welcome() -> void:
	var chosen := _name_input.text.strip_edges()
	if chosen.is_empty():
		chosen = "Player"
	_cta_btn.disabled = true
	welcome_completed.emit(chosen)
