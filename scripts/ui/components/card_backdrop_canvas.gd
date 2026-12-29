class_name CardBackdropCanvas
extends Control

## Reusable card-design-driven background composer for every screen.
## Draws Dirty Cream base, subtle diamond card-back lattice, suit silhouettes,
## layered real SVG deck artwork via SvgTextureCache, and a readability scrim.

@export_enum(
	"welcome",
	"dashboard",
	"classic_mode",
	"quick_play",
	"classic_solo",
	"classic_online",
	"room_screen",
	"ranked",
	"profile",
	"game_pass",
	"arenas",
	"collection",
	"settings",
	"rules"
) var preset_id: String = "dashboard" : set = set_preset_id

@export var use_equipped_deck: bool = true
@export var svg_raster_size: Vector2i = Vector2i(320, 448)

var _tint_rect: ColorRect
var _lattice_layer: Control
var _suits_layer: Control
var _cards_layer: Control
var _scrim_rect: ColorRect
var _card_motion: Array[Dictionary] = []
var _cards_to_add: Array = []  # one per frame, so opening a screen does not stall a phone
var _motion_time: float = 0.0


func _process(delta: float) -> void:
	if not _cards_to_add.is_empty():
		_add_card_art(_cards_to_add.pop_front())
	_motion_time += delta
	var amp_x := size.x * 0.018
	var amp_y := size.y * 0.010
	for entry in _card_motion:
		var card: TextureRect = entry["node"]
		if not is_instance_valid(card):
			continue
		var t := _motion_time
		var phase: float = entry["phase"]
		var speed: float = entry["speed"]
		var offset := Vector2(
			sin(t * speed + phase) * amp_x,
			cos(t * speed * 0.8 + phase * 1.3) * amp_y
		)
		card.position = entry["base_position"] + offset
		card.rotation_degrees = float(entry["base_rotation"]) + sin(t * speed * 0.65 + phase * 0.7) * 3.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ensure_layers()
	rebuild_composition()
	resized.connect(rebuild_composition)


func set_preset_id(value: String) -> void:
	preset_id = value
	if is_inside_tree():
		rebuild_composition()


func _ensure_layers() -> void:
	if _tint_rect != null:
		return
	_tint_rect = ColorRect.new()
	_tint_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tint_rect)

	_lattice_layer = _DiamondLattice.new()
	_lattice_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lattice_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lattice_layer)

	_suits_layer = Control.new()
	_suits_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_suits_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_suits_layer)

	_cards_layer = Control.new()
	_cards_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cards_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cards_layer)

	_scrim_rect = ColorRect.new()
	_scrim_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim_rect)


func rebuild_composition() -> void:
	if not is_inside_tree() or size.x <= 0.0:
		return
	_card_motion.clear()
	for c in _suits_layer.get_children():
		c.queue_free()
	for c in _cards_layer.get_children():
		c.queue_free()

	var cfg := _preset_config(preset_id)
	_tint_rect.color = cfg["base_color"]
	# Strong enough that the artwork stays a texture and never competes with the text
	_scrim_rect.color = Color(cfg["scrim_color"], 0.80)
	_lattice_layer.queue_redraw()

	for s in cfg["suits"]:
		_add_suit_silhouette(s)
	_cards_to_add = (cfg["cards"] as Array).duplicate()


func _add_suit_silhouette(cfg: Dictionary) -> void:
	var lbl := Label.new()
	lbl.text = str(cfg["glyph"])
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", int(size.x * float(cfg["scale"])))
	lbl.add_theme_color_override("font_color", cfg["color"])
	lbl.rotation_degrees = float(cfg["rot"])
	lbl.position = Vector2(size.x * float(cfg["nx"]), size.y * float(cfg["ny"]))
	_suits_layer.add_child(lbl)


func _add_card_art(cfg: Dictionary) -> void:
	var skin := _resolve_deck_skin(str(cfg["deck_id"]))
	var path := ""
	if bool(cfg.get("back", false)):
		path = CardArt.back_path_for(skin)
	else:
		var suit := int(cfg["suit"])
		var rank := int(cfg["rank"])
		path = CardArt.face_path_for_skin(skin, suit, rank)
		if path == "" and CardArt.has_deck_art(skin):
			var rank_str: String = str({11: "J", 12: "Q", 13: "K", 14: "A"}.get(rank, str(rank).pad_zeros(2)))
			var direct_svg := skin.asset_dir.path_join("card_%s_%s.svg" % [CardArt.SUIT_NAMES[suit], rank_str])
			if CardArt.file_exists(direct_svg):
				path = direct_svg
		if path == "":
			path = CardArt.back_path_for(skin)

	var tex: Texture2D = SvgTextureCache.get_texture(path, svg_raster_size) if path.ends_with(".svg") else load(path) as Texture2D
	if tex == null:
		return

	var w := size.x * float(cfg["width_ratio"])
	var h := w * 1.4
	var card_rect := TextureRect.new()
	card_rect.texture = tex
	card_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	card_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_rect.size = Vector2(w, h)
	card_rect.pivot_offset = card_rect.size * 0.5
	card_rect.position = Vector2(size.x * float(cfg["nx"]), size.y * float(cfg["ny"]))
	card_rect.rotation_degrees = float(cfg["rot"])
	card_rect.modulate = Color(1, 1, 1, float(cfg["alpha"]))
	_cards_layer.add_child(card_rect)
	var card_index := _card_motion.size()
	_card_motion.append({
		"node": card_rect,
		"base_position": card_rect.position,
		"base_rotation": card_rect.rotation_degrees,
		"phase": float(card_index) * 1.7,
		"speed": 0.55 + 0.12 * float(card_index % 4),
	})


func _resolve_deck_skin(deck_id: String) -> DeckSkinData:
	if deck_id == "active" and use_equipped_deck:
		var prog := get_node_or_null("/root/Progression")
		if prog != null:
			return CosmeticsCatalog.get_deck(str(prog.selected_deck_id))
	return CosmeticsCatalog.get_deck(deck_id)


func _preset_config(id: String) -> Dictionary:
	match id:
		"welcome":
			return {
				"base_color": Color("#DDD3C1"),
				"scrim_color": Color(0.918, 0.886, 0.824, 0.36),
				"suits": [
					{"glyph": "♠", "nx": -0.10, "ny": 0.06, "scale": 0.52, "rot": -12.0, "color": Color(0.102, 0.086, 0.071, 0.065)},
					{"glyph": "♥", "nx": 0.65, "ny": 0.64, "scale": 0.44, "rot": 12.0, "color": Color(0.557, 0.122, 0.153, 0.08)},
				],
				"cards": [
					{"deck_id": "modernist_folio", "suit": 3, "rank": 14, "nx": -0.08, "ny": -0.04, "width_ratio": 0.42, "rot": -19.0, "alpha": 0.62},
					{"deck_id": "frontier_sheriff", "back": true, "nx": 0.66, "ny": 0.08, "width_ratio": 0.40, "rot": 17.0, "alpha": 0.58},
					{"deck_id": "woodcut_crest", "suit": 1, "rank": 13, "nx": 0.28, "ny": 0.28, "width_ratio": 0.48, "rot": -4.0, "alpha": 0.36},
					{"deck_id": "crimson_filigree", "suit": 0, "rank": 12, "nx": -0.06, "ny": 0.72, "width_ratio": 0.36, "rot": 12.0, "alpha": 0.42},
				],
			}
		"classic_mode":
			return {
				"base_color": Color("#DDD3C1"),
				"scrim_color": Color(0.922, 0.890, 0.831, 0.38),
				"suits": [
					{"glyph": "♠", "nx": -0.08, "ny": 0.14, "scale": 0.50, "rot": -10.0, "color": Color(0.102, 0.086, 0.071, 0.06)},
					{"glyph": "♥", "nx": 0.64, "ny": 0.66, "scale": 0.44, "rot": 12.0, "color": Color(0.557, 0.122, 0.153, 0.07)},
				],
				"cards": [
					{"deck_id": "active", "suit": 3, "rank": 14, "nx": 0.64, "ny": 0.10, "width_ratio": 0.40, "rot": 14.0, "alpha": 0.56},
					{"deck_id": "modernist_folio", "back": true, "nx": -0.08, "ny": 0.62, "width_ratio": 0.40, "rot": -14.0, "alpha": 0.48},
				],
			}
		"quick_play":
			return {
				"base_color": Color("#DDD3C1"),
				"scrim_color": Color(0.922, 0.890, 0.831, 0.40),
				"suits": [
					{"glyph": "♠", "nx": 0.24, "ny": 0.14, "scale": 0.56, "rot": -6.0, "color": Color(0.102, 0.086, 0.071, 0.06)},
					{"glyph": "♦", "nx": 0.62, "ny": 0.68, "scale": 0.44, "rot": 12.0, "color": Color(0.557, 0.122, 0.153, 0.07)},
				],
				"cards": [
					{"deck_id": "modernist_folio", "suit": 3, "rank": 14, "nx": -0.08, "ny": 0.10, "width_ratio": 0.40, "rot": -15.0, "alpha": 0.50},
					{"deck_id": "frontier_sheriff", "back": true, "nx": 0.66, "ny": 0.12, "width_ratio": 0.40, "rot": 15.0, "alpha": 0.50},
				],
			}
		"classic_solo":
			return {
				"base_color": Color("#DBD0BE"),
				"scrim_color": Color(0.918, 0.882, 0.824, 0.38),
				"suits": [
					{"glyph": "♣", "nx": -0.08, "ny": 0.14, "scale": 0.52, "rot": 6.0, "color": Color(0.102, 0.086, 0.071, 0.06)},
					{"glyph": "♠", "nx": 0.66, "ny": 0.68, "scale": 0.44, "rot": -12.0, "color": Color(0.176, 0.227, 0.294, 0.07)},
				],
				"cards": [
					{"deck_id": "woodcut_crest", "suit": 2, "rank": 11, "nx": -0.08, "ny": 0.10, "width_ratio": 0.42, "rot": -14.0, "alpha": 0.56},
					{"deck_id": "frontier_sheriff", "suit": 3, "rank": 13, "nx": 0.66, "ny": 0.62, "width_ratio": 0.42, "rot": 16.0, "alpha": 0.52},
					{"deck_id": "geometric_quilt", "suit": 0, "rank": 2, "nx": 0.58, "ny": 0.14, "width_ratio": 0.32, "rot": 8.0, "alpha": 0.42},
				],
			}
		"classic_online", "room_screen":
			return {
				"base_color": Color("#DDD3C2"),
				"scrim_color": Color(0.922, 0.890, 0.831, 0.40),
				"suits": [
					{"glyph": "♦", "nx": 0.26, "ny": 0.18, "scale": 0.58, "rot": 0.0, "color": Color(0.557, 0.122, 0.153, 0.065)},
				],
				"cards": [
					{"deck_id": "geometric_quilt", "suit": 1, "rank": 12, "nx": -0.08, "ny": 0.08, "width_ratio": 0.38, "rot": -16.0, "alpha": 0.46},
					{"deck_id": "zipper_cut", "suit": 3, "rank": 14, "nx": 0.68, "ny": 0.10, "width_ratio": 0.38, "rot": 15.0, "alpha": 0.46},
					{"deck_id": "geometric_quilt", "back": true, "nx": -0.06, "ny": 0.70, "width_ratio": 0.36, "rot": 11.0, "alpha": 0.42},
					{"deck_id": "zipper_cut", "back": true, "nx": 0.68, "ny": 0.72, "width_ratio": 0.36, "rot": -12.0, "alpha": 0.42},
				],
			}
		"ranked":
			return {
				"base_color": Color("#DDD1BF"),
				"scrim_color": Color(0.910, 0.875, 0.812, 0.40),
				"suits": [
					{"glyph": "♠", "nx": 0.22, "ny": 0.08, "scale": 0.60, "rot": 0.0, "color": Color(0.557, 0.122, 0.153, 0.075)},
				],
				"cards": [
					{"deck_id": "crimson_filigree", "suit": 0, "rank": 13, "nx": -0.06, "ny": 0.12, "width_ratio": 0.44, "rot": -14.0, "alpha": 0.54},
					{"deck_id": "noir_minimalist", "suit": 3, "rank": 14, "nx": 0.64, "ny": 0.14, "width_ratio": 0.44, "rot": 15.0, "alpha": 0.52},
					{"deck_id": "silver_tribal", "suit": 3, "rank": 13, "nx": 0.27, "ny": 0.68, "width_ratio": 0.46, "rot": 3.0, "alpha": 0.42},
				],
			}
		"profile":
			return {
				"base_color": Color("#DDD3C2"),
				"scrim_color": Color(0.922, 0.890, 0.835, 0.38),
				"suits": [
					{"glyph": "♥", "nx": 0.64, "ny": 0.22, "scale": 0.52, "rot": 12.0, "color": Color(0.557, 0.122, 0.153, 0.065)},
				],
				"cards": [
					{"deck_id": "modernist_folio", "suit": 3, "rank": 12, "nx": 0.64, "ny": 0.12, "width_ratio": 0.46, "rot": 11.0, "alpha": 0.58},
					{"deck_id": "woodcut_crest", "suit": 0, "rank": 13, "nx": -0.08, "ny": 0.66, "width_ratio": 0.42, "rot": -14.0, "alpha": 0.50},
				],
			}
		"game_pass":
			return {
				"base_color": Color("#DCD0BE"),
				"scrim_color": Color(0.918, 0.882, 0.824, 0.38),
				"suits": [
					{"glyph": "♦", "nx": -0.08, "ny": 0.16, "scale": 0.54, "rot": -12.0, "color": Color(0.557, 0.122, 0.153, 0.075)},
				],
				"cards": [
					{"deck_id": "crimson_filigree", "suit": 1, "rank": 14, "nx": 0.64, "ny": 0.10, "width_ratio": 0.44, "rot": 14.0, "alpha": 0.54},
					{"deck_id": "frontier_sheriff", "back": true, "nx": -0.08, "ny": 0.66, "width_ratio": 0.42, "rot": -16.0, "alpha": 0.52},
					{"deck_id": "geometric_quilt", "suit": 2, "rank": 8, "nx": 0.62, "ny": 0.64, "width_ratio": 0.34, "rot": -8.0, "alpha": 0.44},
				],
			}
		"arenas":
			return {
				"base_color": Color("#DDD2C1"),
				"scrim_color": Color(0.922, 0.886, 0.831, 0.38),
				"suits": [
					{"glyph": "♣", "nx": 0.60, "ny": 0.64, "scale": 0.56, "rot": -12.0, "color": Color(0.102, 0.086, 0.071, 0.06)},
				],
				"cards": [
					{"deck_id": "modernist_folio", "suit": 1, "rank": 14, "nx": -0.08, "ny": 0.14, "width_ratio": 0.42, "rot": -18.0, "alpha": 0.52},
					{"deck_id": "frontier_sheriff", "back": true, "nx": 0.66, "ny": 0.12, "width_ratio": 0.42, "rot": 16.0, "alpha": 0.56},
					{"deck_id": "woodcut_crest", "suit": 3, "rank": 12, "nx": 0.32, "ny": 0.70, "width_ratio": 0.38, "rot": 8.0, "alpha": 0.42},
				],
			}
		"collection":
			return {
				"base_color": Color("#DDD3C1"),
				"scrim_color": Color(0.925, 0.894, 0.839, 0.38),
				"suits": [
					{"glyph": "♠", "nx": -0.06, "ny": 0.10, "scale": 0.48, "rot": -6.0, "color": Color(0.102, 0.086, 0.071, 0.06)},
					{"glyph": "♥", "nx": 0.64, "ny": 0.66, "scale": 0.48, "rot": 12.0, "color": Color(0.557, 0.122, 0.153, 0.07)},
				],
				"cards": [
					{"deck_id": "zipper_cut", "suit": 0, "rank": 14, "nx": -0.06, "ny": 0.20, "width_ratio": 0.38, "rot": -16.0, "alpha": 0.48},
					{"deck_id": "geometric_quilt", "suit": 2, "rank": 14, "nx": 0.66, "ny": 0.16, "width_ratio": 0.40, "rot": 14.0, "alpha": 0.52},
					{"deck_id": "woodcut_crest", "back": true, "nx": 0.64, "ny": 0.68, "width_ratio": 0.38, "rot": -10.0, "alpha": 0.46},
				],
			}
		"settings", "rules":
			return {
				"base_color": Color("#DBD0BE"),
				"scrim_color": Color(0.918, 0.886, 0.824, 0.38),
				"suits": [
					{"glyph": "♦", "nx": 0.62, "ny": 0.12, "scale": 0.52, "rot": 12.0, "color": Color(0.102, 0.086, 0.071, 0.055)},
				],
				"cards": [
					{"deck_id": "frontier_sheriff", "back": true, "nx": -0.08, "ny": 0.66, "width_ratio": 0.42, "rot": 15.0, "alpha": 0.50},
					{"deck_id": "modernist_folio", "suit": 3, "rank": 14, "nx": 0.66, "ny": 0.14, "width_ratio": 0.40, "rot": -14.0, "alpha": 0.50},
				],
			}
		_:
			return {
				"base_color": Color("#DDD3C1"),
				"scrim_color": Color(0.925, 0.894, 0.839, 0.36),
				"suits": [
					{"glyph": "♠", "nx": 0.58, "ny": 0.10, "scale": 0.58, "rot": 14.0, "color": Color(0.102, 0.086, 0.071, 0.06)},
					{"glyph": "♣", "nx": -0.10, "ny": 0.68, "scale": 0.45, "rot": -12.0, "color": Color(0.176, 0.227, 0.294, 0.065)},
				],
				"cards": [
					{"deck_id": "active", "suit": 3, "rank": 14, "nx": 0.62, "ny": 0.10, "width_ratio": 0.44, "rot": 14.0, "alpha": 0.68},
					{"deck_id": "active", "back": true, "nx": 0.48, "ny": 0.20, "width_ratio": 0.38, "rot": -8.0, "alpha": 0.52},
					{"deck_id": "modernist_folio", "suit": 0, "rank": 13, "nx": -0.08, "ny": 0.62, "width_ratio": 0.40, "rot": -16.0, "alpha": 0.48},
				],
			}


class _DiamondLattice extends Control:
	func _draw() -> void:
		var step := 64.0
		var stroke := Color(0.478, 0.427, 0.361, 0.13)
		var cols := int(ceil(size.x / step)) + 1
		var rows := int(ceil(size.y / step)) + 1
		for iy in range(rows):
			for ix in range(cols):
				var ox := float(ix) * step
				var oy := float(iy) * step
				var pts := PackedVector2Array([
					Vector2(ox + step * 0.5, oy + 4.0),
					Vector2(ox + step - 4.0, oy + step * 0.5),
					Vector2(ox + step * 0.5, oy + step - 4.0),
					Vector2(ox + 4.0, oy + step * 0.5),
					Vector2(ox + step * 0.5, oy + 4.0),
				])
				draw_polyline(pts, stroke, 1.0, true)
