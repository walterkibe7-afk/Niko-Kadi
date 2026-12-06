class_name CardArt
extends RefCounted

# The only place card-art filenames are handled.
#
# Original artwork decks: one directory per deck under the skins root, with
# the same stem convention but SVG:
#   res://assets/cards/skins/<deck_id>/card_<suit>_<rank>.svg
#   res://assets/cards/skins/<deck_id>/card_back.svg
#
# Card backs are resolved straight from the deck directory. Card faces are
# resolved through DeckSkinData.face_art_mapping. Decks without their own art
# fall back to the default deck's SVG artwork.
const DEFAULT_ART_DIR := "res://assets/cards/skins/niko_kadi_classic"
const SKINS_DIR := "res://assets/cards/skins"
const BACK_FILENAME := "card_back.svg"
const SUIT_NAMES := ["hearts", "diamonds", "clubs", "spades"]
const MIN_RANK := 2
const MAX_RANK := 14

# Existence checks are repeated for every card view refresh, so memoise them.
static var _exists_cache: Dictionary = {}


# rank: 2-10 -> "02"-"10", 11 -> "J", 12 -> "Q", 13 -> "K", 14 -> "A"
static func _rank_name(rank: int) -> String:
	match rank:
		11: return "J"
		12: return "Q"
		13: return "K"
		14: return "A"
		_: return str(rank).pad_zeros(2)

# Returns the default deck's face path (rank 2-14, suit 0-3 = hearts, diamonds, clubs, spades).
static func card_path(card: Card) -> String:
	return "%s/card_%s_%s.svg" % [
		DEFAULT_ART_DIR,
		SUIT_NAMES[card.suit],
		_rank_name(card.rank),
	]

# Returns the default deck's card back path.
static func back_path() -> String:
	return "%s/%s" % [DEFAULT_ART_DIR, BACK_FILENAME]


# --- Deck skin artwork -------------------------------------------------------

static func has_deck_art(skin: DeckSkinData) -> bool:
	return skin != null and skin.asset_dir != ""


# Memoised FileAccess.file_exists(); "" never exists.
static func file_exists(path: String) -> bool:
	if path == "":
		return false
	var cached = _exists_cache.get(path)
	if cached != null:
		return bool(cached)
	var exists := FileAccess.file_exists(path)
	_exists_cache[path] = exists
	return exists


# Mapping key for a card: "hearts_A", "spades_10", "clubs_J", ...
static func face_key(suit: int, rank: int) -> String:
	return "%s_%s" % [SUIT_NAMES[suit], _rank_name(rank)]


static func face_key_for_card(card: Card) -> String:
	return face_key(card.suit, card.rank)


# Card back shipped by the deck, or "" when the deck has no artwork directory
# or no card_back.svg inside it.
static func deck_back_path(skin: DeckSkinData) -> String:
	if not has_deck_art(skin):
		return ""
	var path := skin.asset_dir.path_join(BACK_FILENAME)
	# On Android, SVGs are imported to .ctex; load() resolves them.
	var tex := load(path)
	return path if tex != null else ""


# Card back used for rendering: the deck's own back when it has one, else the
# default deck's back. Never returns "".
static func back_path_for(skin: DeckSkinData) -> String:
	var deck_path := deck_back_path(skin)
	return deck_path if deck_path != "" else back_path()


# Face artwork of the deck for a suit/rank pair, or "" when the deck has no
# artwork, no mapping for that card, or the mapped file is missing.
static func face_path_for_skin(skin: DeckSkinData, suit: int, rank: int) -> String:
	if not has_deck_art(skin) or skin.face_art_mapping.is_empty():
		return ""
	if suit < 0 or suit >= SUIT_NAMES.size() or rank < MIN_RANK or rank > MAX_RANK:
		return ""
	var key := face_key(suit, rank)
	if not skin.face_art_mapping.has(key):
		return ""
	var entry := str(skin.face_art_mapping[key]).strip_edges()
	if entry.is_empty():
		return ""
	var path := entry if entry.begins_with("res://") else skin.asset_dir.path_join(entry)
	# On Android, SVGs are imported to .ctex; load() resolves them.
	var tex := load(path)
	return path if tex != null else ""


# Face used for rendering: the deck's mapped artwork when available, else the
# default deck's face. Never returns "".
static func card_path_for(card: Card, skin: DeckSkinData) -> String:
	var deck_path := face_path_for_skin(skin, card.suit, card.rank)
	return deck_path if deck_path != "" else card_path(card)


# --- Helpers for UI previews -------------------------------------------------

# -1 when the symbol is not a known suit.
static func suit_index_from_symbol(symbol: String) -> int:
	match symbol.strip_edges():
		"♥", "♡": return 0
		"♦", "♢": return 1
		"♣", "♧": return 2
		"♠", "♤": return 3
	return -1


# -1 when the text is not a known rank.
static func rank_from_text(text: String) -> int:
	var value := text.strip_edges().to_upper()
	match value:
		"J": return 11
		"Q": return 12
		"K": return 13
		"A": return 14
	if value.is_valid_int():
		var rank := int(value)
		if rank >= MIN_RANK and rank <= 10:
			return rank
	return -1
