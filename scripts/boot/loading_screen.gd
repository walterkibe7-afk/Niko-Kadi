extends Control

## First scene of the game. Picks up exactly where the engine's boot image ends (same
## colour, same mark, same place) and loads the real main scene piece by piece.
##
## Keep this script free of game classes such as UrbanTheme: anything it refers to has to
## load before the first frame, which is the wait this screen is here to cover.

const MAIN_SCENE := "res://scenes/main/main.tscn"

# Everything the main scene needs, loaded one piece per frame. This is deliberately not one
# background load (load_threaded_request): on a phone, that load once hung for good at 90%.
# A piece missing from this list still loads with the main scene, only in a bigger step.
const PIECES: Array[String] = [
	"res://assets/table/felt.png",
	"res://scripts/ui/components/urban_theme.gd",
	"res://scenes/ui/card_preview.tscn",
	"res://scenes/ui/sub_screen_header.tscn",
	"res://scenes/card_view.tscn",
	"res://scenes/onboarding/welcome.tscn",
	"res://scenes/onboarding/dashboard_tutorial.tscn",
	"res://scenes/menu/dashboard.tscn",
	"res://scenes/menu/classic_solo.tscn",
	"res://scenes/room_screen.tscn",
	"res://scenes/menu/arena_selection.tscn",
	"res://scenes/menu/collection.tscn",
	"res://scenes/menu/profile.tscn",
	"res://scenes/menu/game_pass.tscn",
	"res://scenes/table.tscn",
	MAIN_SCENE,
]

const MARK := preload("res://assets/branding/mark.svg")
const FONT_TITLE := preload("res://assets/fonts/Anton-Regular.ttf")
const FONT_BODY := preload("res://assets/fonts/PlusJakartaSans-Variable.ttf")

const BACKGROUND := Color("#1F1711")  # Same as boot_splash/bg_color in project.godot
const BAR_TRACK := Color("#4A3524")
const BAR_FILL := Color("#F0AE3C")
const IVORY := Color("#FAF6EE")
const MUTED := Color("#CDBFA9")

# Mark size and position match assets/branding/boot_splash.png (720x1280 layout).
const MARK_SIZE := 420.0
const MARK_CENTER_OFFSET := -70.0
const MIN_SECONDS := 1.0  # Shorter than this reads as a flicker
const FILL_SECONDS := 0.2
const FADE_SECONDS := 0.25  # Title, bar and status arriving; loading starts after it

var _bar: ProgressBar
var _status: Label
var _elapsed := 0.0
var _finished := false
var _main: PackedScene
var _loaded: Array[Resource] = []  # Keeps each piece in memory until the main scene has it
var _warm_up: Array[Callable] = []


func _ready() -> void:
	# Same window mode as the game itself, so nothing shifts when the main scene arrives.
	if OS.has_feature("android"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	_build_ui()


func _process(delta: float) -> void:
	if _finished:
		return
	_elapsed += delta
	if _main != null:
		_prepare_first_screen()
		return
	if _elapsed >= FADE_SECONDS:
		_load_next_piece()


func _load_next_piece() -> void:
	var path := PIECES[_loaded.size()]
	var piece := load(path)
	if piece == null:
		_fail(path)
		return
	_loaded.append(piece)
	_bar.value = 0.9 * _loaded.size() / PIECES.size()
	if path == MAIN_SCENE:
		_main = piece as PackedScene
		# Loaded by path, now that the game's classes are in memory (see the note at the top)
		_warm_up = load("res://scripts/main.gd").warm_up_steps(get_node("/root/Progression"))


# One small piece per frame, so the screen never stands still.
func _prepare_first_screen() -> void:
	if not _warm_up.is_empty():
		(_warm_up.pop_front() as Callable).call()
	elif _elapsed >= MIN_SECONDS - FILL_SECONDS:
		_finished = true
		var fill := create_tween()
		fill.tween_property(_bar, "value", 1.0, FILL_SECONDS)
		fill.tween_callback(_open_main)


func _open_main() -> void:
	if get_tree().change_scene_to_packed(_main) != OK:
		_fail(MAIN_SCENE)


func _fail(path: String) -> void:
	_finished = true
	push_error("Could not load " + path)
	_bar.hide()
	_status.text = "The game could not load. Please close it and open it again."


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var mark := TextureRect.new()
	mark.texture = MARK
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_place(mark, MARK_CENTER_OFFSET, Vector2(MARK_SIZE, MARK_SIZE))

	var title := _label("NIKO KADI", FONT_TITLE, 96, IVORY)
	_place(title, 200.0, Vector2(640, 130))

	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.add_theme_stylebox_override("background", _bar_style(BAR_TRACK))
	_bar.add_theme_stylebox_override("fill", _bar_style(BAR_FILL))
	_place(_bar, 320.0, Vector2(320, 12))

	_status = _label("Shuffling the deck...", FONT_BODY, 26, MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_status, 385.0, Vector2(560, 80))

	# The mark is already on screen from the boot image; only the rest fades in.
	for node: Control in [title, _bar, _status]:
		node.modulate.a = 0.0
		create_tween().tween_property(node, "modulate:a", 1.0, FADE_SECONDS)


func _place(node: Control, center_y: float, node_size: Vector2) -> void:
	add_child(node)
	node.set_anchors_preset(Control.PRESET_CENTER)
	node.offset_left = -node_size.x / 2.0
	node.offset_right = node_size.x / 2.0
	node.offset_top = center_y - node_size.y / 2.0
	node.offset_bottom = center_y + node_size.y / 2.0


func _label(text: String, font: Font, font_px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_px)
	label.add_theme_color_override("font_color", color)
	return label


func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(6)
	return style
