class_name CardView
extends Node2D

@export var card = null
@export var face_up: bool = false
@export var card_size: Vector2 = Vector2(136, 190)

var fan_angle: float = 0.0
var base_pos: Vector2 = Vector2.ZERO
var is_staged: bool = false
var is_hovered: bool = false
var deck_skin: DeckSkinData = null

enum PlayHint { NONE, PLAYABLE, BLOCKED }
var play_hint: PlayHint = PlayHint.NONE
# Set by the table from the player's equipped glow
static var hint_color := Color("#FFC24A")
var _glide: Tween = null
var _rest := Transform2D.IDENTITY
var _rest_z: int = 0

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _shadow: Sprite2D = $Shadow

var _rim_panel: Panel = null


func _ready() -> void:
	_ensure_rim_panel()
	refresh()


func apply_deck_skin(skin: DeckSkinData) -> void:
	deck_skin = skin
	if is_inside_tree() and _sprite != null:
		refresh()


func set_card(p_card, p_face_up: bool) -> void:
	card = p_card
	face_up = p_face_up
	if is_inside_tree() and _sprite != null:
		refresh()


func _fallback_face_tint() -> Color:
	return deck_skin.face_bg_color if deck_skin != null else Color.WHITE


func _fallback_back_tint() -> Color:
	if deck_skin == null:
		return Color.WHITE
	return deck_skin.back_primary_color.lerp(Color.WHITE, 0.45)


func _ensure_rim_panel() -> void:
	if _rim_panel != null:
		return
	_rim_panel = Panel.new()
	_rim_panel.name = "DarkCardRim"
	_rim_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rim_panel.z_index = -1
	add_child(_rim_panel)


func _dark_rim_color() -> Color:
	if deck_skin == null:
		return Color(0.85, 0.88, 0.93, 0.48)
	var id_str := ""
	if "id" in deck_skin:
		id_str = str(deck_skin.get("id")).to_lower()
	elif "deck_id" in deck_skin:
		id_str = str(deck_skin.get("deck_id")).to_lower()
	if "deco" in id_str or "gold" in id_str:
		return Color(0.89, 0.71, 0.35, 0.58)
	if "noir" in id_str:
		return Color(0.95, 0.94, 0.89, 0.45)
	return Color(0.85, 0.89, 0.94, 0.50)


func _is_dark_surface() -> bool:
	if deck_skin == null:
		return false
	if face_up:
		return deck_skin.face_bg_color.get_luminance() < 0.25
	return deck_skin.back_primary_color.get_luminance() < 0.25


func _update_rim_panel() -> void:
	_ensure_rim_panel()
	var is_dark := _is_dark_surface()
	var pad := 1.5 if is_dark else 0.0
	_rim_panel.position = -card_size * 0.5 - Vector2(pad, pad)
	_rim_panel.size = card_size + Vector2(pad * 2.0, pad * 2.0)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	var radius := int(round(card_size.x * 0.064))
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius

	if is_dark:
		sb.border_color = _dark_rim_color()
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 2
		sb.shadow_size = 10
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.78)
	else:
		sb.border_width_left = 0
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
		sb.shadow_size = 6
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)

	if play_hint == PlayHint.PLAYABLE:
		sb.set_border_width_all(4)
		sb.border_color = hint_color
		sb.shadow_size = 14
		sb.shadow_color = Color(hint_color, 0.55)
		sb.set_expand_margin_all(3.0)

	_rim_panel.add_theme_stylebox_override("panel", sb)


func refresh() -> void:
	if not is_inside_tree() or _sprite == null:
		return

	if face_up:
		assert(card != null, "face_up CardView has no card")
		var face_path := CardArt.face_path_for_skin(deck_skin, card.suit, card.rank)
		var from_deck := face_path != ""
		if face_path == "":
			face_path = CardArt.card_path(card)
		var tex := load(face_path) as Texture2D
		assert(tex != null, "Failed to load card texture: %s" % face_path)
		_sprite.texture = tex
		_sprite.modulate = Color.WHITE if from_deck else _fallback_face_tint()
	else:
		var back_tex: Texture2D = null
		var from_deck := false
		var deck_back := CardArt.deck_back_path(deck_skin)
		if deck_back != "":
			back_tex = load(deck_back) as Texture2D
			from_deck = back_tex != null
		if back_tex == null and deck_skin != null and deck_skin.card_back_texture != null:
			back_tex = deck_skin.card_back_texture
		if back_tex == null:
			back_tex = load(CardArt.back_path()) as Texture2D
		assert(back_tex != null, "Failed to load card back texture")
		_sprite.texture = back_tex
		_sprite.modulate = Color.WHITE if from_deck else _fallback_back_tint()

	var texture_size := Vector2(_sprite.texture.get_width(), _sprite.texture.get_height())
	_sprite.scale = card_size / texture_size
	_sprite.visible = true

	_update_rim_panel()

	if _shadow != null:
		_shadow.texture = _sprite.texture
		_shadow.scale = _sprite.scale
		_shadow.visible = true
		_shadow.z_index = -2
		_update_shadow_state()


func _update_shadow_state() -> void:
	if _shadow == null:
		return
	var is_dark := _is_dark_surface()
	if is_staged:
		_shadow.offset = Vector2(8, 16)
		_shadow.modulate = Color(0, 0, 0, 0.55 if is_dark else 0.35)
		_shadow.scale = _sprite.scale * 1.04
	elif is_hovered:
		_shadow.offset = Vector2(6, 12)
		_shadow.modulate = Color(0, 0, 0, 0.48 if is_dark else 0.30)
		_shadow.scale = _sprite.scale * 1.02
	else:
		_shadow.offset = Vector2(3, 6)
		_shadow.modulate = Color(0, 0, 0, 0.42 if is_dark else 0.24)
		_shadow.scale = _sprite.scale


# Marks whether this card can be played right now.
func set_play_hint(hint: PlayHint) -> void:
	if hint == play_hint:
		return
	play_hint = hint
	modulate = Color(0.80, 0.78, 0.75) if hint == PlayHint.BLOCKED else Color.WHITE
	_update_rim_panel()


# Travels from an earlier spot to where the card now sits.
func glide_from(from_pos: Vector2, from_rotation: float, from_scale: float, duration: float, delay: float = 0.0) -> void:
	settle()
	_rest = Transform2D(rotation, scale, 0.0, position)
	_rest_z = z_index
	position = from_pos
	rotation = from_rotation
	scale = Vector2.ONE * from_scale
	z_index = maxi(z_index, 32)
	_glide = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_glide.tween_property(self, "position", _rest.origin, duration).set_delay(delay)
	_glide.tween_property(self, "rotation", _rest.get_rotation(), duration).set_delay(delay)
	_glide.tween_property(self, "scale", _rest.get_scale(), duration).set_delay(delay)
	_glide.chain().tween_callback(settle)


# Ends any travel at once, leaving the card at its final spot.
func settle() -> void:
	if _glide == null:
		return
	_glide.kill()
	_glide = null
	position = _rest.origin
	rotation = _rest.get_rotation()
	scale = _rest.get_scale()
	z_index = _rest_z


func _move_to_lift() -> void:
	settle()
	var lift := card_size.y * (0.17 if is_staged else (0.055 if is_hovered else 0.0))
	var target := base_pos - Vector2(0.0, lift)
	if position.distance_to(target) > 1.0:
		var from := position
		position = target
		glide_from(from, rotation, 1.0, 0.12)
	_update_shadow_state()


func set_staged(staged: bool) -> void:
	is_staged = staged
	_move_to_lift()


func set_hovered(hovered: bool) -> void:
	is_hovered = hovered
	_move_to_lift()


func contains_global_point(global_pt: Vector2) -> bool:
	var local_pt := to_local(global_pt)
	var half := card_size * 0.5
	return absf(local_pt.x) <= half.x and absf(local_pt.y) <= half.y