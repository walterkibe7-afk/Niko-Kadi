class_name SubScreenHeader
extends HBoxContainer

signal back_pressed

@export var title_text: String = "Menu" : set = set_title_text

@onready var _back_button: Button = $BackButton
@onready var _title_label: Label = $TitleLabel
@onready var _coins_label: Label = $CoinsPanel/CoinsMargin/CoinsLabel


func _ready() -> void:
	_back_button.pressed.connect(func() -> void: back_pressed.emit())
	_title_label.text = title_text
	_apply_cream_style()
	_sync_coins()
	var prog := get_node_or_null("/root/Progression")
	if prog != null and not prog.coins_changed.is_connected(_on_coins_changed):
		prog.coins_changed.connect(_on_coins_changed)


func _apply_cream_style() -> void:
	UrbanTheme.apply_button_variant(_back_button, "secondary", 12)
	_title_label.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)
	var coins_panel := _coins_label.get_parent().get_parent() as Control
	if coins_panel != null:
		coins_panel.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.GLASS_ELEVATED, UrbanTheme.BORDER_INK, 12))
	_coins_label.add_theme_color_override("font_color", UrbanTheme.INK_ESPRESSO)


func set_title_text(value: String) -> void:
	title_text = value
	if is_node_ready() and _title_label != null:
		_title_label.text = value


func _on_coins_changed(new_balance: int) -> void:
	if _coins_label != null:
		_coins_label.text = "%d Coins" % new_balance


func _sync_coins() -> void:
	var prog := get_node_or_null("/root/Progression")
	if prog == null:
		_coins_label.text = "250 Coins"
	else:
		_coins_label.text = "%d Coins" % int(prog.coins)
