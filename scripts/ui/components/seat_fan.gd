extends Control

## The face-down cards an opponent is holding, fanned out behind their avatar.

const CARD_SIZE := Vector2(52.0, 73.0)
const REACH := 56.0
const MAX_SPREAD := 62.0

var _count: int = 0
var _texture: Texture2D = null
var _tint := Color.WHITE


func set_cards(count: int, texture: Texture2D, tint: Color) -> void:
	if count == _count and texture == _texture and tint == _tint:
		return
	_count = count
	_texture = texture
	_tint = tint
	queue_redraw()


func _draw() -> void:
	if _texture == null:
		return
	var half := float(_count - 1) * 0.5
	var step := minf(17.0, MAX_SPREAD / maxf(half, 1.0))
	for i in _count:
		var angle := deg_to_rad((float(i) - half) * step)
		draw_set_transform(size * 0.5, angle)
		var rect := Rect2(Vector2(-CARD_SIZE.x * 0.5, -REACH - CARD_SIZE.y * 0.5), CARD_SIZE)
		draw_rect(rect.grow(1.5), Color(0, 0, 0, 0.45))
		draw_texture_rect(_texture, rect, false, _tint)
	draw_set_transform(Vector2.ZERO)
