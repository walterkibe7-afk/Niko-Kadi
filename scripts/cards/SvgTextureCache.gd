class_name SvgTextureCache
extends RefCounted

# Stores rasterized textures by SVG path and target dimensions.
static var _cache: Dictionary = {}


static func get_texture(
	svg_path: String,
	target_size: Vector2i
) -> Texture2D:

	if DisplayServer.get_name() == "headless":
		return null

	var cache_key := "%s_%dx%d" % [
		svg_path,
		target_size.x,
		target_size.y
	]

	# Reuse an existing texture.
	if _cache.has(cache_key):
		return _cache[cache_key]

	# Load the imported SVG texture (works on Android where SVGs are .ctex).
	var tex := load(svg_path) as Texture2D
	if tex == null:
		push_error("SVG texture not found: " + svg_path)
		return null

	var image := tex.get_image()

	# Rasterize at the requested display dimensions.
	image.resize(
		target_size.x,
		target_size.y,
		Image.INTERPOLATE_LANCZOS
	)

	var texture := ImageTexture.create_from_image(image)

	_cache[cache_key] = texture

	return texture


static func clear_cache() -> void:
	_cache.clear()
