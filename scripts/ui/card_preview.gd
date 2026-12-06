class_name CardPreview
extends Control

@export var rank_text: String = "A" : set = set_rank_text
@export var suit_symbol: String = "♠" : set = set_suit_symbol
@export var is_red_suit: bool = false : set = set_is_red_suit
@export var show_back: bool = false : set = set_show_back
@export var show_rank_overlays: bool = true : set = set_show_rank_overlays
@export var skin_data: DeckSkinData : set = set_skin_data

@onready var _face_panel: PanelContainer = $AspectRatioContainer/CardRoot/FacePanel
@onready var _back_panel: PanelContainer = $AspectRatioContainer/CardRoot/BackPanel
@onready var _top_rank: Label = $AspectRatioContainer/CardRoot/FacePanel/TopRank
@onready var _center_suit: Label = $AspectRatioContainer/CardRoot/FacePanel/MarginContainer/VBoxContainer/CenterSuit
@onready var _bottom_rank: Label = $AspectRatioContainer/CardRoot/FacePanel/BottomRank
@onready var _face_texture: TextureRect = $AspectRatioContainer/CardRoot/FacePanel/FaceTexture
@onready var _back_texture: TextureRect = $AspectRatioContainer/CardRoot/BackPanel/BackTexture
@onready var _back_emblem: Label = $AspectRatioContainer/CardRoot/BackPanel/BackEmblem


func _ready() -> void:
	resized.connect(_update_pivot)
	_update_pivot()
	_refresh_visuals()


func set_rank_text(value: String) -> void:
	rank_text = value
	if is_node_ready():
		_refresh_visuals()


func set_suit_symbol(value: String) -> void:
	suit_symbol = value
	if is_node_ready():
		_refresh_visuals()


func set_is_red_suit(value: bool) -> void:
	is_red_suit = value
	if is_node_ready():
		_refresh_visuals()


func set_show_back(value: bool) -> void:
	show_back = value
	if is_node_ready():
		_refresh_visuals()


func set_show_rank_overlays(value: bool) -> void:
	show_rank_overlays = value
	if is_node_ready():
		_refresh_visuals()


func set_skin_data(value: DeckSkinData) -> void:
	skin_data = value
	if is_node_ready():
		_refresh_visuals()


func flip_to(face_down: bool, duration: float = 0.28) -> void:
	var half := duration * 0.5
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "scale:x", 0.04, half)
	await tween.finished
	show_back = face_down
	var tween_out := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween_out.tween_property(self, "scale:x", 1.0, half)


func _update_pivot() -> void:
	pivot_offset = size * 0.5


func _refresh_visuals() -> void:
	if _face_panel == null or _back_panel == null:
		return

	_face_panel.visible = not show_back
	_back_panel.visible = show_back

	var suit_color := Color(0.78, 0.12, 0.14, 1.0) if is_red_suit else Color(0.11, 0.13, 0.14, 1.0)
	_top_rank.text = "%s\n%s" % [rank_text, suit_symbol]
	_bottom_rank.text = "%s\n%s" % [suit_symbol, rank_text]
	_center_suit.text = suit_symbol
	_top_rank.add_theme_color_override("font_color", suit_color)
	_center_suit.add_theme_color_override("font_color", suit_color)
	_bottom_rank.add_theme_color_override("font_color", suit_color)

	if skin_data != null:
		var face_style := _face_panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		if face_style != null:
			face_style.bg_color = skin_data.face_bg_color
			face_style.border_color = skin_data.face_accent_color
			_face_panel.add_theme_stylebox_override("panel", face_style)

		var back_style := _back_panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		if back_style != null:
			back_style.bg_color = skin_data.back_primary_color
			back_style.border_color = skin_data.face_accent_color
			_back_panel.add_theme_stylebox_override("panel", back_style)

		_back_emblem.add_theme_color_override("font_color", skin_data.face_accent_color)

	_apply_deck_artwork()


# Shows the deck's own artwork when it ships any: the card back always comes
# from the deck directory, the face only once face_art_mapping is approved.
# Everything else keeps the procedural labels and coloured panels.
# Corner rank/suit labels are always visible and positioned as overlays,
# scaled proportionally to the card size.
func _apply_deck_artwork() -> void:
	var back_tex: Texture2D = null
	if skin_data != null:
		back_tex = _load_texture(CardArt.deck_back_path(skin_data))
		if back_tex == null:
			back_tex = skin_data.card_back_texture

	if back_tex != null:
		_back_texture.texture = back_tex
		_back_texture.visible = true
		_back_emblem.visible = false
	else:
		_back_texture.texture = null
		_back_texture.visible = false
		_back_emblem.visible = true

	var face_tex: Texture2D = null
	if skin_data != null:
		var face_path := CardArt.face_path_for_skin(
			skin_data,
			CardArt.suit_index_from_symbol(suit_symbol),
			CardArt.rank_from_text(rank_text),
		)
		face_tex = _load_texture(face_path)

	if _face_texture != null:
		_face_texture.texture = face_tex
		_face_texture.visible = face_tex != null

	var show_center := face_tex == null

	# Corner rank/suit labels are always visible, overlaid on the artwork.
	# Center suit label is hidden when deck artwork is present (the art shows
	# the suit in the center).
	_top_rank.visible = show_rank_overlays
	_center_suit.visible = show_rank_overlays and show_center
	_bottom_rank.visible = show_rank_overlays

	# Position and scale the corner labels proportionally.
	var panel_size := _face_panel.size
	if panel_size.x > 0 and panel_size.y > 0:
		var font_size: int = max(16, int(panel_size.y * 0.14))
		var margin := Vector2(10, 8)

		_top_rank.add_theme_font_size_override("font_size", font_size)
		_bottom_rank.add_theme_font_size_override("font_size", font_size)

		# Top-left corner.
		_top_rank.position = Vector2(margin.x, margin.y)

		# Bottom-right corner (rotated 180°).
		var bottom_right_size := _bottom_rank.get_size()
		_bottom_rank.position = Vector2(
			panel_size.x - margin.x - bottom_right_size.x,
			panel_size.y - margin.y - bottom_right_size.y,
		)


static func _load_texture(path: String) -> Texture2D:
	if not CardArt.file_exists(path):
		return null
	return load(path) as Texture2D
