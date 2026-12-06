extends Control
class_name DashboardTutorial

signal tutorial_completed
signal tutorial_skipped

const STEPS := [
	{"key": "top_bar", "title": "Profile & Coins", "body": "View your player profile, XP level, coins, daily streak, and circuit notices."},
	{"key": "game_pass", "title": "Seasonal Game Pass", "body": "Earn XP from every match to unlock tiers and claim bonus coins."},
	{"key": "bottom_dock", "title": "Full Navigation Hub", "body": "Switch between Hub, Ranked, Pass, Arenas, Decks, and Profile."},
	{"key": "play_button", "title": "Solo & Friends Tables", "body": "Launch Solo (2/3/4 players) directly or invite friends inside the lobby."},
]

var _targets: Dictionary = {}
var _step_index: int = 0

@onready var _scrim_top: ColorRect = $ScrimTop
@onready var _scrim_bottom: ColorRect = $ScrimBottom
@onready var _scrim_left: ColorRect = $ScrimLeft
@onready var _scrim_right: ColorRect = $ScrimRight
@onready var _highlight_frame: Panel = $HighlightFrame
@onready var _tooltip_card: PanelContainer = $TooltipCard
@onready var _step_label: Label = $TooltipCard/MarginContainer/VBoxContainer/StepLabel
@onready var _title_label: Label = $TooltipCard/MarginContainer/VBoxContainer/TitleLabel
@onready var _body_label: Label = $TooltipCard/MarginContainer/VBoxContainer/BodyLabel
@onready var _skip_button: Button = $TooltipCard/MarginContainer/VBoxContainer/ButtonRow/SkipButton
@onready var _next_button: Button = $TooltipCard/MarginContainer/VBoxContainer/ButtonRow/NextButton


func _ready() -> void:
	_apply_cream_style()
	_next_button.pressed.connect(_on_next_pressed)
	_skip_button.pressed.connect(_on_skip_pressed)
	resized.connect(_layout_current_step)
	call_deferred("_layout_current_step")


func _apply_cream_style() -> void:
	for scrim in [_scrim_top, _scrim_bottom, _scrim_left, _scrim_right]:
		if scrim != null:
			scrim.color = Color(0.102, 0.086, 0.071, 0.56)
	_highlight_frame.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(0, 0, 0, 0), UrbanTheme.ACCENT_OXBLOOD, 18, 3, 0.0))
	_tooltip_card.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.GLASS_ELEVATED, UrbanTheme.INK_ESPRESSO, 24, 2, 0.16))

	_step_label.add_theme_font_override("font", UrbanTheme.font_condensed())
	_step_label.add_theme_font_size_override("font_size", 19)
	_step_label.add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD)

	_title_label.add_theme_font_override("font", UrbanTheme.font_display())
	_title_label.add_theme_font_size_override("font_size", 28)
	_title_label.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)

	_body_label.add_theme_font_override("font", UrbanTheme.font_body())
	_body_label.add_theme_font_size_override("font_size", 21)
	_body_label.add_theme_color_override("font_color", UrbanTheme.INK_UMBER)

	_skip_button.custom_minimum_size = Vector2(0, 58)
	_skip_button.add_theme_font_override("font", UrbanTheme.font_ui())
	_skip_button.add_theme_font_size_override("font_size", 21)
	UrbanTheme.apply_button_variant(_skip_button, "secondary", 20)

	_next_button.custom_minimum_size = Vector2(0, 58)
	_next_button.add_theme_font_override("font", UrbanTheme.font_ui())
	_next_button.add_theme_font_size_override("font_size", 21)
	UrbanTheme.apply_button_variant(_next_button, "terracotta", 20)


func start_with_targets(targets: Dictionary) -> void:
	_targets = targets
	_step_index = 0
	if is_node_ready():
		call_deferred("_layout_current_step")


func _on_next_pressed() -> void:
	UrbanTheme.play_ui_sfx(_next_button, "ui_click")
	if _step_index + 1 >= STEPS.size():
		tutorial_completed.emit()
		return
	_step_index += 1
	_layout_current_step()


func _on_skip_pressed() -> void:
	UrbanTheme.play_ui_sfx(_skip_button, "ui_back")
	tutorial_skipped.emit()


func _layout_current_step() -> void:
	var step: Dictionary = STEPS[_step_index]
	_step_label.text = "STEP %d OF %d" % [_step_index + 1, STEPS.size()]
	_title_label.text = str(step["title"])
	_body_label.text = str(step["body"])
	_next_button.text = "Got It" if _step_index == STEPS.size() - 1 else "Next"

	var vp_size := get_viewport_rect().size
	var target_rect := Rect2(vp_size * 0.25, Vector2(vp_size.x * 0.5, 110.0))
	var key: String = str(step["key"])
	if _targets.has(key):
		var ctrl := _targets[key] as Control
		if is_instance_valid(ctrl):
			target_rect = ctrl.get_global_rect().grow(8.0)

	target_rect.position.x = clampf(target_rect.position.x, 8.0, vp_size.x - 16.0)
	target_rect.position.y = clampf(target_rect.position.y, 8.0, vp_size.y - 16.0)
	target_rect.end.x = clampf(target_rect.end.x, target_rect.position.x + 24.0, vp_size.x - 8.0)
	target_rect.end.y = clampf(target_rect.end.y, target_rect.position.y + 24.0, vp_size.y - 8.0)

	_apply_scrim_cutout(target_rect, vp_size)
	_position_tooltip(target_rect, vp_size)


func _apply_scrim_cutout(r: Rect2, vp: Vector2) -> void:
	_scrim_top.position = Vector2.ZERO
	_scrim_top.size = Vector2(vp.x, r.position.y)
	_scrim_bottom.position = Vector2(0.0, r.end.y)
	_scrim_bottom.size = Vector2(vp.x, maxf(0.0, vp.y - r.end.y))
	_scrim_left.position = Vector2(0.0, r.position.y)
	_scrim_left.size = Vector2(r.position.x, r.size.y)
	_scrim_right.position = Vector2(r.end.x, r.position.y)
	_scrim_right.size = Vector2(maxf(0.0, vp.x - r.end.x), r.size.y)
	_highlight_frame.position = r.position
	_highlight_frame.size = r.size


func _position_tooltip(r: Rect2, vp: Vector2) -> void:
	_tooltip_card.size.x = minf(vp.x - 40.0, 600.0)
	_tooltip_card.reset_size()
	var card_size := _tooltip_card.size
	var x := (vp.x - card_size.x) * 0.5
	var space_below := vp.y - r.end.y
	var y := r.end.y + 18.0 if space_below >= card_size.y + 36.0 else maxf(24.0, r.position.y - card_size.y - 18.0)
	_tooltip_card.position = Vector2(x, y)
