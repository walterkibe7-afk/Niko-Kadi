class_name ClassicSoloScreen
extends Control

signal back_requested
signal solo_table_requested

const TablePreview := preload("res://scripts/ui/components/table_preview.gd")

# Kept while the app runs, so the next match starts with the same choices
static var _difficulty: String = ""
static var _bot_count: int = 1

var _difficulty_buttons: Dictionary = {}
var _count_buttons: Array[Button] = []
var _difficulty_hint: Label
var _preview: TablePreview
var _start_btn: Button


func _ready() -> void:
	assert(RoomSession.is_installed(), "RoomSession.install must run before Solo setup opens")
	if _difficulty.is_empty():
		var played := int(get_node("/root/Progression").matches_played)
		_difficulty = "easy" if played < Dashboard.NEW_PLAYER_MATCHES else "hard"
	_build_ui()
	_refresh()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "classic_solo")
	var hdr := UrbanTheme.make_sub_header("Against bots", "Play", "", func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])
	var body := UrbanTheme.make_scroll_body(main_vbox)
	(body.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL

	body.add_child(UrbanTheme.make_label("How many bots?", 30, UrbanTheme.INK_ESPRESSO, "display"))
	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 12)
	body.add_child(count_row)
	for count in [1, 2, 3]:
		var btn := UrbanTheme.make_button(str(count), "secondary", 88, 36, 24)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			_bot_count = count
			_refresh()
		)
		count_row.add_child(btn)
		_count_buttons.append(btn)

	body.add_child(UrbanTheme.make_label("How good are they?", 30, UrbanTheme.INK_ESPRESSO, "display"))
	var difficulty_row := HBoxContainer.new()
	difficulty_row.add_theme_constant_override("separation", 12)
	body.add_child(difficulty_row)
	for option in [["easy", "Easy"], ["hard", "Hard"]]:
		var id := str(option[0])
		var btn := UrbanTheme.make_button(str(option[1]), "secondary", 88, 30, 24)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			_difficulty = id
			_refresh()
		)
		difficulty_row.add_child(btn)
		_difficulty_buttons[id] = btn
	_difficulty_hint = UrbanTheme.make_label("", 24, UrbanTheme.INK_UMBER, "body")
	body.add_child(_difficulty_hint)

	var prog := get_node("/root/Progression")
	_preview = TablePreview.new()
	_preview.custom_minimum_size = Vector2(0, 380)
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.arena = CosmeticsCatalog.get_arena(str(prog.selected_arena_id))
	_preview.player_name = str(prog.player_name)
	body.add_child(_preview)

	_start_btn = UrbanTheme.make_button("Start match", "gold", 88, 32, 26)
	_start_btn.pressed.connect(_on_start_pressed)
	UrbanTheme.make_footer(main_vbox).add_child(_start_btn)


func _refresh() -> void:
	for id in _difficulty_buttons:
		UrbanTheme.apply_button_variant(_difficulty_buttons[id], "primary" if id == _difficulty else "secondary", 24)
	for i in _count_buttons.size():
		UrbanTheme.apply_button_variant(_count_buttons[i], "primary" if i + 1 == _bot_count else "secondary", 24)
	_difficulty_hint.text = "Makes mistakes. Good for learning." if _difficulty == "easy" else "Counts cards and plays to win."
	_preview.bot_count = _bot_count


func _on_start_pressed() -> void:
	_start_btn.disabled = true
	Dashboard.set_match_setup(make_bot_setup(_bot_count, _difficulty, "solo"))
	solo_table_requested.emit()


static func make_bot_setup(bots: int, difficulty: String, origin: String) -> MatchSetup:
	var setup := RoomSession.service.create_solo(ModeCatalog.CLASSIC, bots + 1)
	setup.bot_difficulty = difficulty
	setup.origin_mode = origin
	return setup
