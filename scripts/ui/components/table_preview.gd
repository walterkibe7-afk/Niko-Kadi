extends Control

## Small drawing of the player's own table with the seats that will be taken.

var arena: ArenaThemeData = null
var player_name: String = "Player"
var bot_count: int = 1:
	set(value):
		bot_count = value
		queue_redraw()


func _draw() -> void:
	var font := UrbanTheme.font_ui()
	var table := Rect2(size.x * 0.5 - 200.0, size.y * 0.5 - 120.0, 400.0, 240.0)
	var rail := StyleBoxFlat.new()
	rail.bg_color = arena.board_bg_color
	rail.border_color = arena.frame_border_color
	rail.set_border_width_all(16)
	rail.set_corner_radius_all(110)
	rail.shadow_size = 14
	rail.shadow_color = Color(0, 0, 0, 0.22)
	draw_style_box(rail, table)
	for i in 2:
		var card := StyleBoxFlat.new()
		card.bg_color = UrbanTheme.SURFACE_IVORY if i == 1 else UrbanTheme.ACCENT_OXBLOOD
		card.border_color = UrbanTheme.SURFACE_IVORY
		card.set_border_width_all(4)
		card.set_corner_radius_all(8)
		draw_style_box(card, Rect2(size * 0.5 + Vector2(-56.0 + 60.0 * i, -36.0), Vector2(52.0, 72.0)))

	var center := size * 0.5
	var seats := [Vector2(0, -120), Vector2(-200, 0), Vector2(200, 0)]
	var taken: Array = [[0], [1, 2], [1, 0, 2]][bot_count - 1]
	for i in taken.size():
		_draw_seat(center + seats[taken[i]], "Bot %d" % (i + 1), UrbanTheme.PANEL_DARK, UrbanTheme.GOLD_BRIGHT, font)
	_draw_seat(center + Vector2(0, 120), "You", UrbanTheme.ACCENT_TERRACOTTA, UrbanTheme.SURFACE_IVORY, font)


func _draw_seat(at: Vector2, text: String, fill: Color, ink: Color, font: Font) -> void:
	draw_circle(at, 44.0, UrbanTheme.GOLD, true, -1.0, true)
	draw_circle(at, 40.0, fill, true, -1.0, true)
	draw_string(font, at + Vector2(-44.0, 8.0), text, HORIZONTAL_ALIGNMENT_CENTER, 88.0, 23, ink)
