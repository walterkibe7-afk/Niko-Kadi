extends Panel

## Card table seen from above: wooden edge, padded rail, beadwork inlay and lit cloth.
## Everything is drawn once and cached by the renderer, so it costs nothing per frame.

const WOOD_WIDTH := 7.0
const RAIL_WIDTH := 24.0
const BEAD_WIDTH := 18.0
const FELT_INSET := WOOD_WIDTH + RAIL_WIDTH + BEAD_WIDTH + 4.0
const CORNER_RADIUS := 180.0
const CORNER_STEPS := 24
const FELT_RINGS := 10
const NOISE_SIZE := 128

static var _noise_texture: ImageTexture = null

var _cloth := Color("#C8AA7E")
var _rail := Color("#3B291C")
var _trim := Color("#C89B5A")
var _light := true


func set_palette(cloth: Color, rail: Color, trim: Color, light: bool) -> void:
	_cloth = cloth
	_rail = rail
	_trim = Color(trim, 1.0)
	_light = light
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	queue_redraw()


func _draw() -> void:
	# Wooden outer edge
	_fill_lit(_outline(0.0), _shine(_rail, 1.25))
	# Padded rail: a rounded highlight running along the middle of the cushion
	var steps := 12
	for i in steps:
		var t := float(i) / float(steps - 1)
		var bulge := sin(t * PI)
		_fill_lit(_outline(WOOD_WIDTH + RAIL_WIDTH * t), _shine(_rail, lerpf(0.55, 1.75, bulge)))

	# Beadwork band between two metal lines
	var bead_start := WOOD_WIDTH + RAIL_WIDTH
	draw_colored_polygon(_outline(bead_start), _rail.darkened(0.55))
	_draw_beads(bead_start + 3.0, BEAD_WIDTH - 4.0)
	var metal := _trim.lerp(Color("#E2B665"), 0.55)
	_stroke(_outline(bead_start), metal, 2.5)

	_draw_felt()
	_stroke(_outline(FELT_INSET - 1.0), metal, 3.0)
	_stroke(_outline(FELT_INSET + 3.0), Color(0, 0, 0, 0.28), 5.0)
	_stroke(_outline(FELT_INSET + 15.0), Color(_trim, 0.38), 1.5)
	_stroke(_outline(0.0), _rail.darkened(0.6), 2.0)


# Closed rounded-rectangle outline, clockwise, pulled in from the panel's edge.
func _outline(inset: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var radius := CORNER_RADIUS - inset
	var low := Vector2(CORNER_RADIUS, CORNER_RADIUS)
	var high := size - low
	var centers := [low, Vector2(high.x, low.y), high, Vector2(low.x, high.y)]
	for corner in 4:
		for i in CORNER_STEPS + 1:
			var angle := PI + (float(corner) + float(i) / CORNER_STEPS) * PI * 0.5
			points.append(centers[corner] + Vector2(cos(angle), sin(angle)) * radius)
	return points


# Brightens or darkens without washing the colour out towards grey.
func _shine(color: Color, amount: float) -> Color:
	return Color(minf(color.r * amount, 1.0), minf(color.g * amount, 1.0), minf(color.b * amount, 1.0), color.a)


# Flat fill with the light falling from the top of the table.
func _fill_lit(points: PackedVector2Array, color: Color) -> void:
	var colors := PackedColorArray()
	for p in points:
		var t := clampf(p.y / size.y, 0.0, 1.0)
		colors.append(_shine(color, lerpf(1.15, 0.80, t)))
	draw_polygon(points, colors)


func _stroke(points: PackedVector2Array, color: Color, width: float) -> void:
	var closed := points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, color, width, true)


func _draw_felt() -> void:
	var edge := _outline(FELT_INSET)
	var count := edge.size()
	var middle := size * 0.5
	var bright := _shine(_cloth, 1.14 if _light else 1.55)
	var dark := _shine(_cloth, 0.72 if _light else 0.62)
	var points := PackedVector2Array([middle])
	var colors := PackedColorArray([bright])
	var indices := PackedInt32Array()
	for ring in range(1, FELT_RINGS + 1):
		var t := float(ring) / FELT_RINGS
		var color := bright.lerp(dark, smoothstep(0.15, 1.05, t))
		for i in count:
			points.append(middle.lerp(edge[i], t))
			colors.append(color)
			var next := (i + 1) % count
			var outer := 1 + (ring - 1) * count
			if ring == 1:
				indices.append_array([0, outer + i, outer + next])
			else:
				var inner := outer - count
				indices.append_array([inner + i, outer + i, outer + next, inner + i, outer + next, inner + next])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors)

	# Woven grain; it also hides colour banding in the light falloff
	var uvs := PackedVector2Array()
	for p in edge:
		uvs.append(p / float(NOISE_SIZE))
	draw_polygon(edge, PackedColorArray([Color.WHITE]), uvs, _get_noise())


# Zigzag of beads all the way round, in the style of Kenyan beadwork.
func _draw_beads(inset: float, width: float) -> void:
	var palette: Array[Color] = [Color("#B3392F"), Color("#F1E6D0"), Color("#D9902F"), Color("#F1E6D0"), Color("#2F6F78"), Color("#F1E6D0")]
	var outer := _resample(_outline(inset), 20.0)
	var inner := _resample_like(_outline(inset + width), outer.size())
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var count := outer.size()
	for i in count:
		var next := (i + 1) % count
		var color := palette[i % palette.size()].darkened(0.12 if _light else 0.24)
		var back := palette[(i + 2) % palette.size()].darkened(0.45)
		var tip := (inner[i] + inner[next]) * 0.5
		var tip_next := (inner[next] + inner[(next + 1) % count]) * 0.5
		var gap := 0.08
		for triangle in [[outer[i], outer[next], tip, color], [tip, outer[next], tip_next, back]]:
			var center: Vector2 = (triangle[0] + triangle[1] + triangle[2]) / 3.0
			for k in 3:
				indices.append(points.size())
				points.append((triangle[k] as Vector2).lerp(center, gap))
				colors.append(triangle[3])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors)


# Evenly spaced points; the count is a multiple of 6 so the bead colours meet cleanly.
func _resample(points: PackedVector2Array, spacing: float) -> PackedVector2Array:
	var length := 0.0
	for i in points.size():
		length += points[i].distance_to(points[(i + 1) % points.size()])
	return _resample_like(points, maxi(int(round(length / spacing / 6.0)) * 6, 6))


func _resample_like(points: PackedVector2Array, count: int) -> PackedVector2Array:
	var curve := Curve2D.new()
	for p in points:
		curve.add_point(p)
	curve.add_point(points[0])
	var length := curve.get_baked_length()
	var result := PackedVector2Array()
	for i in count:
		result.append(curve.sample_baked(length * float(i) / float(count)))
	return result


static func _get_noise() -> ImageTexture:
	if _noise_texture == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var data := PackedByteArray()
		data.resize(NOISE_SIZE * NOISE_SIZE * 4)
		for i in NOISE_SIZE * NOISE_SIZE:
			var shade := 255 if rng.randf() > 0.5 else 0
			data[i * 4] = shade
			data[i * 4 + 1] = shade
			data[i * 4 + 2] = shade
			data[i * 4 + 3] = rng.randi_range(0, 16)
		_noise_texture = ImageTexture.create_from_image(Image.create_from_data(NOISE_SIZE, NOISE_SIZE, false, Image.FORMAT_RGBA8, data))
	return _noise_texture
