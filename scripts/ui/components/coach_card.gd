extends PanelContainer

## One tip at a time during a match. It never stops play: it can be closed, and it
## goes away by itself when the situation it explains is over.

const UiIcon := preload("res://scripts/ui/components/ui_icon.gd")

var tip_id: String = ""

var _title: Label
var _body: Label


func _init() -> void:
	visible = false
	z_index = 60
	add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(UrbanTheme.SURFACE_IVORY, UrbanTheme.GOLD, 24, 3, 0.34))
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	margin.add_child(row)
	row.add_child(UiIcon.new("bulb", 46.0, UrbanTheme.ACCENT_TERRACOTTA))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	_title = UrbanTheme.make_label("", 27, UrbanTheme.INK_ESPRESSO, "ui")
	col.add_child(_title)
	_body = UrbanTheme.make_label("", 23, UrbanTheme.INK_UMBER, "body")
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_body)
	var close := UrbanTheme.make_button("OK", "primary", 64, 23, 20)
	close.custom_minimum_size.x = 92.0
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(dismiss)
	row.add_child(close)
	# Wrapped text asks for too much height until it knows its width. Shrink back after,
	# or the card would cover the hand and swallow its taps.
	minimum_size_changed.connect(func() -> void: reset_size.call_deferred())


func show_tip(id: String, title: String, body: String, rect: Rect2) -> void:
	tip_id = id
	_title.text = title
	_body.text = body
	custom_minimum_size = rect.size
	position = rect.position
	visible = true
	reset_size()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)


func dismiss() -> void:
	visible = false
	tip_id = ""


## The table reads raw taps, so it has to ask before treating one as a card tap.
func blocks(point: Vector2) -> bool:
	return visible and get_global_rect().has_point(point)
