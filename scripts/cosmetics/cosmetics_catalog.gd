class_name CosmeticsCatalog
extends RefCounted

const DEFAULT_DECK_ID := "niko_kadi_classic"

# Saves written before the original artwork decks existed point at the old
# procedural skins. Map them onto the deck that replaces each one so existing
# selections and unlocks survive the transition.
const LEGACY_DECK_ID_MAP := {
	"royal_emerald": "niko_kadi_classic",
	"obsidian_gold": "obsidian_chrome",
	"crimson_velvet": "crimson_filigree",
	"sapphire_mirage": "silver_tribal",
}


# Adding a new deck = drop its folder under assets/cards/skins/ and append
# one entry here. Nothing else needs to know about it.
static func _deck_definitions() -> Array[Dictionary]:
	return [
		{
			"id": "niko_kadi_classic",
			"display_name": "Niko Kadi Classic",
			"description": "The signature Kadi deck: ivory faces, bold suit pips and deep emerald backs.",
			"face_bg_color": Color(0.97, 0.95, 0.89, 1.0),
			"face_accent_color": Color(0.85, 0.70, 0.35, 1.0),
			"back_primary_color": Color(0.03, 0.18, 0.11, 1.0),
			"unlock_cost": 0,
		},
		{
			"id": "art_deco_gold",
			"display_name": "Art Deco Gold",
			"description": "Gilded geometric frames and sunburst tracery in champagne gold.",
			"face_bg_color": Color(0.98, 0.95, 0.86, 1.0),
			"face_accent_color": Color(0.85, 0.66, 0.24, 1.0),
			"back_primary_color": Color(0.10, 0.07, 0.02, 1.0),
			"unlock_cost": 100,
		},
		{
			"id": "crimson_filigree",
			"display_name": "Crimson Filigree",
			"description": "Deep crimson lace-work with ornate hairline scroll borders.",
			"face_bg_color": Color(0.98, 0.94, 0.92, 1.0),
			"face_accent_color": Color(0.72, 0.16, 0.22, 1.0),
			"back_primary_color": Color(0.30, 0.03, 0.07, 1.0),
			"unlock_cost": 150,
		},
		{
			"id": "noir_minimalist",
			"display_name": "Noir Minimalist",
			"description": "High-contrast monochrome faces drawn with a single-weight line.",
			"face_bg_color": Color(0.95, 0.95, 0.95, 1.0),
			"face_accent_color": Color(0.12, 0.12, 0.13, 1.0),
			"back_primary_color": Color(0.05, 0.05, 0.06, 1.0),
			"unlock_cost": 200,
		},
		{
			"id": "geometric_quilt",
			"display_name": "Geometric Quilt",
			"description": "Pieced colour-block panels with stitched seam borders.",
			"face_bg_color": Color(0.97, 0.96, 0.92, 1.0),
			"face_accent_color": Color(0.30, 0.45, 0.62, 1.0),
			"back_primary_color": Color(0.14, 0.24, 0.34, 1.0),
			"unlock_cost": 250,
		},
		{
			"id": "silver_tribal",
			"display_name": "Silver Tribal",
			"description": "Engraved silver talismans and angular tribal ornament.",
			"face_bg_color": Color(0.94, 0.95, 0.96, 1.0),
			"face_accent_color": Color(0.55, 0.58, 0.62, 1.0),
			"back_primary_color": Color(0.10, 0.11, 0.13, 1.0),
			"unlock_cost": 300,
		},
		{
			"id": "woodcut_crest",
			"display_name": "Woodcut Crest",
			"description": "Hand-cut relief printing with heraldic crest motifs.",
			"face_bg_color": Color(0.95, 0.91, 0.82, 1.0),
			"face_accent_color": Color(0.35, 0.24, 0.13, 1.0),
			"back_primary_color": Color(0.22, 0.15, 0.08, 1.0),
			"unlock_cost": 400,
		},
		{
			"id": "frontier_sheriff",
			"display_name": "Frontier Sheriff",
			"description": "Weathered badge woodcut and wanted-poster ink.",
			"face_bg_color": Color(0.96, 0.92, 0.80, 1.0),
			"face_accent_color": Color(0.45, 0.30, 0.12, 1.0),
			"back_primary_color": Color(0.28, 0.20, 0.10, 1.0),
			"unlock_cost": 500,
		},
		{
			"id": "modernist_folio",
			"display_name": "Modernist Folio",
			"description": "Swiss-grid editorial faces with generous white space.",
			"face_bg_color": Color(0.98, 0.98, 0.97, 1.0),
			"face_accent_color": Color(0.20, 0.35, 0.60, 1.0),
			"back_primary_color": Color(0.90, 0.90, 0.88, 1.0),
			"unlock_cost": 600,
		},
		{
			"id": "obsidian_chrome",
			"display_name": "Obsidian Chrome",
			"description": "Black glass faces edged in polished chrome highlights.",
			"face_bg_color": Color(0.93, 0.93, 0.94, 1.0),
			"face_accent_color": Color(0.70, 0.73, 0.78, 1.0),
			"back_primary_color": Color(0.04, 0.04, 0.05, 1.0),
			"unlock_cost": 750,
		},
		{
			"id": "outlaw_hat",
			"display_name": "Outlaw Hat",
			"description": "Wild West silhouettes, hat brims and dusty sepia ink.",
			"face_bg_color": Color(0.95, 0.90, 0.78, 1.0),
			"face_accent_color": Color(0.40, 0.26, 0.14, 1.0),
			"back_primary_color": Color(0.24, 0.16, 0.09, 1.0),
			"unlock_cost": 900,
		},
		{
			"id": "feline_pips",
			"display_name": "Feline Pips",
			"description": "Suit pips redrawn as cats, whiskers and all, on warm parchment.",
			"face_bg_color": Color(0.98, 0.95, 0.88, 1.0),
			"face_accent_color": Color(0.70, 0.45, 0.25, 1.0),
			"back_primary_color": Color(0.20, 0.13, 0.20, 1.0),
			"unlock_cost": 1100,
		},
		{
			"id": "zipper_cut",
			"display_name": "Zipper Cut",
			"description": "Interlocking zipper teeth and split-panel geometry.",
			"face_bg_color": Color(0.95, 0.95, 0.96, 1.0),
			"face_accent_color": Color(0.35, 0.36, 0.40, 1.0),
			"back_primary_color": Color(0.10, 0.11, 0.13, 1.0),
			"unlock_cost": 1400,
		},
	]


static func _standard_face_mapping() -> Dictionary:
	var mapping := {}
	var suit_names := CardArt.SUIT_NAMES
	var rank_names := ["02", "03", "04", "05", "06", "07", "08", "09", "10", "J", "Q", "K", "A"]
	for suit in suit_names:
		for rank_name in rank_names:
			var key := "%s_%s" % [suit, rank_name]
			mapping[key] = "card_%s_%s.svg" % [suit, rank_name]
	return mapping


static func get_decks() -> Array[DeckSkinData]:
	var decks: Array[DeckSkinData] = []
	for def in _deck_definitions():
		var deck := DeckSkinData.new()
		deck.id = str(def["id"])
		deck.display_name = str(def["display_name"])
		deck.description = str(def["description"])
		deck.asset_dir = CardArt.SKINS_DIR.path_join(deck.id)
		deck.face_bg_color = def["face_bg_color"]
		deck.face_accent_color = def["face_accent_color"]
		deck.back_primary_color = def["back_primary_color"]
		deck.unlock_cost = int(def["unlock_cost"])
		if def.has("face_art_mapping"):
			deck.face_art_mapping = def["face_art_mapping"]
		elif deck.asset_dir != "":
			deck.face_art_mapping = _standard_face_mapping()
		decks.append(deck)
	return decks


static func get_deck(deck_id: String) -> DeckSkinData:
	var list := get_decks()
	for d in list:
		if d.id == deck_id:
			return d
	return list[0]


static func normalize_deck_id(deck_id: String) -> String:
	var id := str(LEGACY_DECK_ID_MAP.get(deck_id, deck_id))
	for def in _deck_definitions():
		if str(def["id"]) == id:
			return id
	return DEFAULT_DECK_ID


static func is_known_deck(deck_id: String) -> bool:
	return normalize_deck_id(deck_id) == deck_id


static func get_arenas() -> Array[ArenaThemeData]:
	var arenas: Array[ArenaThemeData] = []
	var definitions: Array[Dictionary] = [
		{
			"id": "emerald_lounge",
			"display_name": "Atelier Parchment",
			"description": "Warm parchment cloth with crisp espresso ink borders.",
			"unlock_cost": 0,
			"outer_bg_color": Color("#33241A"),
			"board_bg_color": Color("#D3A673"),
			"frame_border_color": Color("#5A331D"),
			"inner_trim_color": Color(0.541, 0.353, 0.212, 0.38),
			"is_light_board": true,
		},
		{
			"id": "midnight_parlor",
			"display_name": "Slate Parlor",
			"description": "Deep ink-slate felt for late-night high-stakes Kadi.",
			"unlock_cost": 200,
			"outer_bg_color": Color("#171A21"),
			"board_bg_color": Color("#242830"),
			"frame_border_color": Color("#2B2118"),
			"inner_trim_color": Color(0.937, 0.910, 0.855, 0.24),
			"is_light_board": false,
		},
		{
			"id": "crimson_club",
			"display_name": "Oxblood Salon",
			"description": "Rich oxblood cloth with archival ivory accents.",
			"unlock_cost": 350,
			"outer_bg_color": Color("#2B0B0E"),
			"board_bg_color": Color("#4B151B"),
			"frame_border_color": Color("#33170F"),
			"inner_trim_color": Color(0.957, 0.878, 0.776, 0.26),
			"is_light_board": false,
		},
		{
			"id": "imperial_jade",
			"display_name": "Espresso Vault",
			"description": "A dark espresso table with burnished bronze trim.",
			"unlock_cost": 500,
			"outer_bg_color": Color("#16110E"),
			"board_bg_color": Color("#261E19"),
			"frame_border_color": Color("#4E3320"),
			"inner_trim_color": Color(0.867, 0.827, 0.761, 0.28),
			"is_light_board": false,
		},
		{
			"id": "sunlit_sandstone",
			"display_name": "Sandstone Courtyard",
			"description": "Sunlit sandstone and warm woven tournament linen.",
			"unlock_cost": 650,
			"outer_bg_color": Color("#5E3820"),
			"board_bg_color": Color("#DDB27A"),
			"frame_border_color": Color("#4D2B16"),
			"inner_trim_color": Color(0.549, 0.290, 0.133, 0.36),
			"is_light_board": true,
		},
		{
			"id": "cobalt_observatory",
			"display_name": "Cobalt Observatory",
			"description": "Midnight-blue felt with celestial brass detailing.",
			"unlock_cost": 800,
			"outer_bg_color": Color("#0D1A2B"),
			"board_bg_color": Color("#18304D"),
			"frame_border_color": Color("#4B3A21"),
			"inner_trim_color": Color(0.863, 0.729, 0.471, 0.34),
			"is_light_board": false,
		},
		{
			"id": "botanical_veranda",
			"display_name": "Botanical Veranda",
			"description": "Garden-green felt framed by soft ivory details.",
			"unlock_cost": 950,
			"outer_bg_color": Color("#13241B"),
			"board_bg_color": Color("#223F31"),
			"frame_border_color": Color("#3D2919"),
			"inner_trim_color": Color(0.894, 0.878, 0.808, 0.28),
			"is_light_board": false,
		},
		{
			"id": "amethyst_velvet",
			"display_name": "Amethyst Velvet",
			"description": "Regal amethyst felt with velvet-warm highlights.",
			"unlock_cost": 1150,
			"outer_bg_color": Color("#1A0D23"),
			"board_bg_color": Color("#331B45"),
			"frame_border_color": Color("#2E161E"),
			"inner_trim_color": Color(0.949, 0.878, 0.831, 0.30),
			"is_light_board": false,
		},
		{
			"id": "obsidian_atelier",
			"display_name": "Obsidian Brass",
			"description": "Polished obsidian felt edged with antique brass.",
			"unlock_cost": 1400,
			"outer_bg_color": Color("#100F0E"),
			"board_bg_color": Color("#201D1A"),
			"frame_border_color": Color("#543E1E"),
			"inner_trim_color": Color(0.855, 0.678, 0.369, 0.40),
			"is_light_board": false,
		},
	]
	for definition in definitions:
		var arena := ArenaThemeData.new()
		arena.id = str(definition["id"])
		arena.display_name = str(definition["display_name"])
		arena.description = str(definition["description"])
		arena.unlock_cost = int(definition["unlock_cost"])
		arena.outer_bg_color = definition["outer_bg_color"]
		arena.board_bg_color = definition["board_bg_color"]
		arena.frame_border_color = definition["frame_border_color"]
		arena.inner_trim_color = definition["inner_trim_color"]
		arena.is_light_board = bool(definition["is_light_board"])
		arenas.append(arena)

	return arenas


static func get_arena(arena_id: String) -> ArenaThemeData:
	var list := get_arenas()
	for a in list:
		if a.id == arena_id:
			return a
	return list[0]


static func get_frames() -> Array[Dictionary]:
	return [
		{
			"id": "classic_ink",
			"display_name": "Espresso Ink Border",
			"description": "Crisp 2px espresso ink frame around your player crest.",
			"border_color": Color("#1A1612"),
			"bg_color": Color("#FAF6EE"),
			"unlock_cost": 0,
		},
		{
			"id": "oxblood_seal",
			"display_name": "Oxblood Wax Seal",
			"description": "Deep crimson seal ring reserved for bold Niko Kadi callers.",
			"border_color": Color("#8E1F27"),
			"bg_color": Color("#F6E9E7"),
			"unlock_cost": 120,
		},
		{
			"id": "terracotta_crest",
			"display_name": "Terracotta Circuit",
			"description": "Burnt terracotta accent trim for competitive seasonal grinders.",
			"border_color": Color("#C85A17"),
			"bg_color": Color("#FAF0E4"),
			"unlock_cost": 220,
		},
		{
			"id": "slate_archivist",
			"display_name": "Slate Archivist",
			"description": "Cool slate steel rim matching classic folio card backs.",
			"border_color": Color("#2D3A4B"),
			"bg_color": Color("#EAECEF"),
			"unlock_cost": 320,
		},
	]


static func get_frame(frame_id: String) -> Dictionary:
	for f in get_frames():
		if str(f["id"]) == frame_id:
			return f
	return get_frames()[0]


static func get_table_effects() -> Array[Dictionary]:
	return [
		{
			"id": "parchment_glow",
			"display_name": "Clean Tactile Snap",
			"description": "Gold glow on your turn and on cards you can play.",
			"tint": Color("#B07A1E"),
			"glow": Color("#FFC24A"),
			"unlock_cost": 0,
		},
		{
			"id": "crimson_burst",
			"display_name": "Oxblood Kadi Pulse",
			"description": "Red glow on your turn and on cards you can play.",
			"tint": Color("#8E1F27"),
			"glow": Color("#FF5D52"),
			"unlock_cost": 180,
		},
		{
			"id": "terracotta_trail",
			"display_name": "Terracotta Warmth",
			"description": "Orange glow on your turn and on cards you can play.",
			"tint": Color("#C85A17"),
			"glow": Color("#FF8A3C"),
			"unlock_cost": 280,
		},
	]


static func get_table_effect(effect_id: String) -> Dictionary:
	for e in get_table_effects():
		if str(e["id"]) == effect_id:
			return e
	return get_table_effects()[0]


static func get_pass_tiers() -> Array[Dictionary]:
	return [
		{"tier": 1, "title": "Starter Pouch", "reward_type": "coins", "amount": 50, "label": "+50 Coins"},
		{"tier": 2, "title": "Parlor Reserve", "reward_type": "coins", "amount": 75, "label": "+75 Coins"},
		{"tier": 3, "title": "Dealer's Cut", "reward_type": "coins", "amount": 100, "label": "+100 Coins"},
		{"tier": 4, "title": "Niko Kadi Bonus", "reward_type": "coins", "amount": 150, "label": "+150 Coins"},
		{"tier": 5, "title": "Grand Lounge Jackpot", "reward_type": "coins", "amount": 250, "label": "+250 Coins"},
	]


static func get_achievements(matches_played: int, matches_won: int, unlocked_decks: int, unlocked_arenas: int) -> Array[Dictionary]:
	return [
		{
			"id": "first_deal",
			"title": "First Deal",
			"description": "Finish your first match.",
			"done": matches_played, "target": 1,
			"unlocked": matches_played >= 1,
		},
		{
			"id": "first_victory",
			"title": "Table Victor",
			"description": "Win your first match.",
			"done": matches_won, "target": 1,
			"unlocked": matches_won >= 1,
		},
		{
			"id": "five_wins",
			"title": "Card Shark",
			"description": "Win 5 matches.",
			"done": matches_won, "target": 5,
			"unlocked": matches_won >= 5,
		},
		{
			"id": "collector",
			"title": "Deck Collector",
			"description": "Own 2 card decks.",
			"done": unlocked_decks, "target": 2,
			"unlocked": unlocked_decks >= 2,
		},
		{
			"id": "high_roller",
			"title": "Venue Regular",
			"description": "Own 2 tables.",
			"done": unlocked_arenas, "target": 2,
			"unlocked": unlocked_arenas >= 2,
		},
	]
