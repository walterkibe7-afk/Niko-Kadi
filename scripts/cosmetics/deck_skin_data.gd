class_name DeckSkinData
extends Resource

@export var id: String = "niko_kadi_classic"
@export var display_name: String = "Niko Kadi Classic"
@export var description: String = "The signature Kadi deck: ivory faces, bold suit pips and deep emerald backs."

# Directory holding this deck's original SVG artwork, e.g.
#   res://assets/cards/skins/niko_kadi_classic
# Empty for decks that ship no artwork: they fall back to the default deck art.
@export var asset_dir: String = ""

# Rank/suit -> artwork filename for this deck, e.g. "hearts_A" -> "card_hearts_A.svg".
# Empty when the deck ships no face art; keys are built by CardArt.face_key().
@export var face_art_mapping: Dictionary = {}

@export var card_back_texture: Texture2D
@export var face_bg_color: Color = Color(0.97, 0.95, 0.89, 1.0)
@export var face_accent_color: Color = Color(0.85, 0.70, 0.35, 1.0)
@export var back_primary_color: Color = Color(0.03, 0.18, 0.11, 1.0)
@export var unlock_cost: int = 0


func has_deck_art() -> bool:
	return asset_dir != ""
