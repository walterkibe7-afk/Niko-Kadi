extends Control
class_name DashboardTutorial

signal tutorial_completed
signal tutorial_skipped

const CARD_WIDTH := 640.0
const STEPS := [
	{"key": "online", "title": "Play someone real", "body": "One tap finds you an opponent. Friends, bots and ranked are right below."},
	{"key": "today", "title": "Come back for coins", "body": "A daily gift and three small goals. Collect them here."},
	{"key": "tabs", "title": "Spend what you win", "body": "Rewards for levelling up, new decks and tables, and your own record."},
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
	z_index = 60  # above everything on the screen being explained
	_apply_cream_style()
	_next_button.pressed.connect(_on_next_pressed)
	_skip_button.pressed.connect(_on_skip_pressed)
	resized.connect(_layout_current_step)
	call_deferred("_layout_current_step")


func _apply_cream_style() -> void:
	for scrim in [_scrim_top, _scrim_bottom, _scrim_left, _scrim_right]:
		if scrim != null:
			scrim.color = Color(0.07, 0.05, 0.035, 0.74)
	_highlight_frame.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(0, 0, 0, 0), UrbanTheme.GOLD_BRIGHT, 26, 5, 0.0))
	_tooltip_card.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.SURFACE_IVORY, UrbanTheme.GOLD, 26, 3, 0.35))

	_step_label.add_theme_font_override("font", UrbanTheme.font_condensed())
	_step_label.add_theme_font_size_override("font_size", 23)
	_step_label.add_theme_color_override("font_color", UrbanTheme.ACCENT_OXBLOOD)

	_title_label.add_theme_font_override("font", UrbanTheme.font_display())
	_title_label.add_theme_font_size_override("font_size", 38)
	_title_label.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)

	_body_label.add_theme_font_override("font", UrbanTheme.font_body())
	_body_label.add_theme_font_size_override("font_size", 27)
	_body_label.add_theme_color_override("font_color", UrbanTheme.INK_UMBER)

	_skip_button.custom_minimum_size = Vector2(150, 76)
	_skip_button.add_theme_font_override("font", UrbanTheme.font_ui())
	_skip_button.add_theme_font_size_override("font_size", UrbanTheme.ui_px(26))
	UrbanTheme.apply_button_variant(_skip_button, "secondary", 20)

	_next_button.custom_minimum_size = Vector2(200, 76)
	_next_button.add_theme_font_override("font", UrbanTheme.font_ui())
	_next_button.add_theme_font_size_override("font_size", UrbanTheme.ui_px(28))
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
	_step_label.text = "%d of %d" % [_step_index + 1, STEPS.size()]
	_title_label.text = str(step["title"])
	_body_label.text = str(step["body"])
	_skip_button.text = "Skip"
	_skip_button.visible = _step_index < STEPS.size() - 1
	_next_button.text = "Got it" if _step_index == STEPS.size() - 1 else "Next"

	var vp_size := get_viewport_rect().size
	var target_rect := Rect2(vp_size * 0.25, Vector2(vp_size.x * 0.5, 110.0))
	var key: String = str(step["key"])
	if _targets.has(key):
		var ctrl := _targets[key] as Control
		if is_instance_valid(ctrl):
			await _scroll_into_view(ctrl)
			if not is_inside_tree() or not is_instance_valid(ctrl):
				return
			target_rect = ctrl.get_global_rect().grow(8.0)

	target_rect.position.x = clampf(target_rect.position.x, 8.0, vp_size.x - 16.0)
	target_rect.position.y = clampf(target_rect.position.y, 8.0, vp_size.y - 16.0)
	target_rect.end.x = clampf(target_rect.end.x, target_rect.position.x + 24.0, vp_size.x - 8.0)
	target_rect.end.y = clampf(target_rect.end.y, target_rect.position.y + 24.0, vp_size.y - 8.0)

	_apply_scrim_cutout(target_rect, vp_size)
	_position_tooltip(target_rect, vp_size)


# On short screens the thing being explained can be below the fold.
func _scroll_into_view(ctrl: Control) -> void:
	var parent := ctrl.get_parent()
	while parent != null and not (parent is ScrollContainer):
		parent = parent.get_parent()
	await get_tree().process_frame
	if parent is ScrollContainer and is_instance_valid(ctrl):
		(parent as ScrollContainer).ensure_control_visible(ctrl)
		await get_tree().process_frame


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
	# The width has to be a minimum: wrapped text otherwise shrinks to a narrow column
	_tooltip_card.custom_minimum_size.x = minf(vp.x - 40.0, CARD_WIDTH)
	_tooltip_card.reset_size()
	# Wrapped text only knows its height once it has been laid out at this width
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_tooltip_card.reset_size()
	var card_size := _tooltip_card.size
	var x := (vp.x - card_size.x) * 0.5
	var space_below := vp.y - r.end.y
	var y := r.end.y + 18.0 if space_below >= card_size.y + 36.0 else maxf(24.0, r.position.y - card_size.y - 18.0)
	_tooltip_card.position = Vector2(x, y)
