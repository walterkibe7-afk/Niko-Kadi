extends Control

## Line icons drawn in code, on a 24x24 grid. Text symbols such as a gear or a crown
## come from whichever fallback font a phone has, so they changed size, turned into
## colour emoji or went missing.

var icon: String = "":
	set(value):
		icon = value
		queue_redraw()
var tint: Color = Color.WHITE:
	set(value):
		tint = value
		queue_redraw()

var _unit: float = 1.0
var _origin := Vector2.ZERO


func _init(p_icon: String = "", p_px: float = 32.0, p_tint: Color = Color.WHITE) -> void:
	icon = p_icon
	tint = p_tint
	custom_minimum_size = Vector2(p_px, p_px)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	_unit = minf(size.x, size.y) / 24.0
	_origin = (size - Vector2(24.0, 24.0) * _unit) * 0.5
	match icon:
		"play":
			_fill([7, 4, 20, 12, 7, 20])
		"cards":
			_line([5, 7, 13, 4, 14, 6])
			_line([5, 7, 9, 19])
			_box(10, 7, 10, 14)
			_fill([15, 11, 17.5, 14, 15, 17, 12.5, 14])
		"trophy":
			_line([7, 3, 17, 3, 17, 8, 15.5, 12, 12, 14, 8.5, 12, 7, 8], true)
			_line([7, 5, 3.5, 5, 4, 9, 8, 10.5])
			_line([17, 5, 20.5, 5, 20, 9, 16, 10.5])
			_line([12, 14, 12, 19])
			_line([7, 20.5, 17, 20.5])
		"gift":
			_box(4, 11, 16, 10)
			_box(3, 7, 18, 4)
			_line([12, 7, 12, 21])
			_line([12, 7, 8, 2.5, 6, 5, 12, 7, 16, 2.5, 18, 5, 12, 7])
		"person":
			_ring(12, 8, 4)
			_line([4, 21, 5, 17, 8.5, 15, 15.5, 15, 19, 17, 20, 21])
		"people":
			_ring(8.5, 8.5, 3.5)
			_line([2, 20, 3, 16, 6, 14.5, 11, 14.5, 14, 16, 15, 20])
			_ring(17, 9.5, 2.7)
			_line([17, 15, 20.5, 16, 22, 20])
		"bot":
			_box(4, 8, 16, 11)
			_dot(9, 13, 1.6)
			_dot(15, 13, 1.6)
			_line([12, 8, 12, 4])
			_dot(12, 3.5, 1.6)
			_line([1.5, 12, 1.5, 16])
			_line([22.5, 12, 22.5, 16])
		"globe":
			_ring(12, 12, 9)
			_line([3, 12, 21, 12])
			_line([12, 3, 8, 7, 7.5, 12, 8, 17, 12, 21, 16, 17, 16.5, 12, 16, 7], true)
		"book":
			_line([12, 6, 8.5, 4.5, 3, 4.5, 3, 18.5, 8.5, 18.5, 12, 20, 15.5, 18.5, 21, 18.5, 21, 4.5, 15.5, 4.5], true)
			_line([12, 6, 12, 20])
		"gear":
			_ring(12, 12, 3.2)
			_ring(12, 12, 7)
			for i in 8:
				var a := TAU * i / 8.0
				var d := Vector2.from_angle(a)
				_line([12 + d.x * 7.0, 12 + d.y * 7.0, 12 + d.x * 10.3, 12 + d.y * 10.3], false, 3.2)
		"coin":
			_ring(12, 12, 9)
			_fill([12, 7, 15.5, 12, 12, 17, 8.5, 12])
		"flame":
			_line([12, 2.5, 17.5, 9, 18.5, 14.5, 16, 19.5, 12, 21.5, 8, 19.5, 5.5, 14.5, 7, 10, 9.5, 11.5, 10, 6.5], true)
		"check":
			_line([4, 12.5, 9.5, 18, 20, 6.5], false, 3.0)
		"lock":
			_box(5, 11, 14, 10)
			_line([8, 11, 8, 6.5, 10, 4, 14, 4, 16, 6.5, 16, 11])
		"back":
			_line([15, 4.5, 7.5, 12, 15, 19.5], false, 2.8)
		"next":
			_line([9, 4.5, 16.5, 12, 9, 19.5], false, 2.8)
		"wifi":
			for r in [5.0, 9.5, 14.0]:
				draw_arc(_at(12, 19), r * _unit, -PI * 0.76, -PI * 0.24, 24, tint, 2.2 * _unit, true)
			_dot(12, 19, 1.8)
		"bulb":
			_ring(12, 9.5, 6.5)
			_line([9.5, 16, 9.5, 19, 14.5, 19, 14.5, 16])
			_line([10.5, 21.8, 13.5, 21.8])
		"alert":
			_line([12, 3, 22, 20.5, 2, 20.5], true)
			_line([12, 9.5, 12, 14])
			_dot(12, 17.2, 1.4)


func _at(x: float, y: float) -> Vector2:
	return _origin + Vector2(x, y) * _unit


func _points(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		out.append(_at(flat[i], flat[i + 1]))
	return out


func _line(flat: Array, closed: bool = false, width: float = 2.2) -> void:
	var pts := _points(flat)
	if closed:
		pts.append(pts[0])
	draw_polyline(pts, tint, width * _unit, true)
	for p in pts:
		draw_circle(p, width * 0.5 * _unit, tint)


func _box(x: float, y: float, w: float, h: float) -> void:
	_line([x, y, x + w, y, x + w, y + h, x, y + h], true)


func _fill(flat: Array) -> void:
	draw_colored_polygon(_points(flat), tint)


func _ring(x: float, y: float, r: float) -> void:
	draw_arc(_at(x, y), r * _unit, 0.0, TAU, 40, tint, 2.2 * _unit, true)


func _dot(x: float, y: float, r: float) -> void:
	draw_circle(_at(x, y), r * _unit, tint)
