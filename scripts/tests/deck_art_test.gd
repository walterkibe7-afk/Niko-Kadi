extends SceneTree

# Headless checks for the original deck artwork integration:
#   * all 13 decks register through CosmeticsCatalog with their own directory
#   * deck card backs resolve and load as textures
#   * card faces resolve through each deck's approved SVG mapping
#   * the selected deck survives a save/load round trip (legacy ids migrate)
#   * the dashboard and the gameplay table render the selected deck's back
# The developer's own save file is backed up and restored around the run.

const ScriptErrorCounter := preload("res://tests/script_error_counter.gd")
const TIMEOUT_MS := 120_000
const SAVE_PATH := "user://kadi_player_progress.cfg"
const DECK_COUNT := 13
const SVG_COUNT_PER_DECK := 53

var passed := true
var _errors := ScriptErrorCounter.new()
var _save_backup: PackedByteArray = PackedByteArray()
var _had_save := false


func _initialize() -> void:
	OS.add_logger(_errors)
	_backup_save()
	await _run()


# A script error can stop _run() before quit(), so end the run from here
func _process(_delta: float) -> bool:
	if _errors.count > 0 or Time.get_ticks_msec() > TIMEOUT_MS:
		print("FAIL: %s" % ("script error" if _errors.count > 0 else "timed out"))
		_restore_save()
		quit(1)
	return false


func _ok(condition: bool, label: String) -> void:
	if condition:
		print("PASS: %s" % label)
	else:
		passed = false
		print("FAIL: %s" % label)


func _run() -> void:
	await _test_catalog()
	await _test_card_art()
	await _test_card_view()
	await _test_card_preview()
	await _test_collection()
	await _test_dashboard_and_table()
	await _test_save_and_migration()
	_restore_save()
	passed = passed and _errors.count == 0
	print("\nDECK ART TESTS %s" % ("PASSED" if passed else "FAILED"))
	quit(0 if passed else 1)


func _test_catalog() -> void:
	var decks := CosmeticsCatalog.get_decks()
	_ok(decks.size() == DECK_COUNT, "catalog lists %d decks (got %d)" % [DECK_COUNT, decks.size()])

	var seen := {}
	for deck in decks:
		_ok(not seen.has(deck.id), "deck id '%s' is unique" % deck.id)
		seen[deck.id] = true
		_ok(not deck.display_name.is_empty(), "deck '%s' has a display name" % deck.id)
		_ok(deck.asset_dir == CardArt.SKINS_DIR.path_join(deck.id),
			"deck '%s' points at its own asset directory" % deck.id)

		var dir := DirAccess.open(deck.asset_dir)
		_ok(dir != null, "deck asset directory exists: %s" % deck.asset_dir)
		if dir == null:
			continue

		var svg_count := 0
		for file_name in dir.get_files():
			if file_name.ends_with(".svg"):
				svg_count += 1
		_ok(svg_count == SVG_COUNT_PER_DECK,
			"deck '%s' ships %d SVGs (got %d)" % [deck.id, SVG_COUNT_PER_DECK, svg_count])
		_ok(FileAccess.file_exists(deck.asset_dir.path_join("card_back.svg")),
			"deck '%s' ships card_back.svg" % deck.id)

	_ok(CosmeticsCatalog.normalize_deck_id("royal_emerald") == CosmeticsCatalog.DEFAULT_DECK_ID,
		"legacy deck id resolves to the default deck")
	_ok(CosmeticsCatalog.get_deck("no_such_deck").id == CosmeticsCatalog.DEFAULT_DECK_ID,
		"unknown deck id falls back to the default deck")


func _test_card_art() -> void:
	for deck in CosmeticsCatalog.get_decks():
		var back := CardArt.back_path_for(deck)
		_ok(back == deck.asset_dir.path_join("card_back.svg"),
			"deck '%s' back resolves to its own artwork" % deck.id)
		var tex := load(back) as Texture2D
		_ok(tex != null and tex.get_width() == 250 and tex.get_height() == 350,
			"deck '%s' back texture loads at 250x350" % deck.id)

	var ace := Card.new(14, Card.Suit.HEARTS)
	var skin := CosmeticsCatalog.get_deck(CosmeticsCatalog.DEFAULT_DECK_ID)
	var default_face := skin.asset_dir.path_join("card_hearts_A.svg")
	_ok(not skin.face_art_mapping.is_empty(), "default deck ships an approved face mapping")
	_ok(CardArt.card_path(ace) == default_face,
		"fallback face comes from the default deck's artwork")
	_ok(CardArt.back_path() == skin.asset_dir.path_join("card_back.svg"),
		"fallback back comes from the default deck's artwork")
	_ok(CardArt.card_path_for(ace, skin) == default_face,
		"deck face resolves to its own artwork")
	var face_tex := load(default_face) as Texture2D
	_ok(face_tex != null, "deck face texture loads")
	_ok(CardArt.face_path_for_skin(skin, 0, 14) == default_face,
		"deck face art resolves through the mapping")

	# The lookup mechanism itself, with a probe mapping that is not approved.
	var probe := DeckSkinData.new()
	probe.asset_dir = skin.asset_dir
	probe.face_art_mapping = {"hearts_A": "card_hearts_A.svg", "spades_K": "missing.svg"}
	_ok(CardArt.face_path_for_skin(probe, 0, 14) == probe.asset_dir.path_join("card_hearts_A.svg"),
		"an approved mapping resolves the face artwork")
	_ok(CardArt.face_path_for_skin(probe, 3, 13) == "",
		"a mapped file that does not exist resolves to no path")
	_ok(CardArt.face_path_for_skin(probe, 0, 13) == "",
		"an unmapped card resolves to no path")
	_ok(CardArt.card_path_for(ace, probe) == probe.asset_dir.path_join("card_hearts_A.svg"),
		"card_path_for follows the mapping when one exists")


func _test_card_view() -> void:
	var scene := load("res://scenes/card_view.tscn") as PackedScene
	var view := scene.instantiate() as CardView
	view.apply_deck_skin(CosmeticsCatalog.get_deck("art_deco_gold"))
	view.set_card(Card.new(9, Card.Suit.SPADES), false)
	root.add_child(view)
	await process_frame

	var sprite := view.get_node("Sprite2D") as Sprite2D
	_ok(sprite.texture != null and sprite.texture.get_width() == 250,
		"gameplay card back uses the deck's SVG artwork")
	_ok(sprite.modulate == Color.WHITE, "deck artwork renders untinted")

	view.set_card(Card.new(9, Card.Suit.SPADES), true)
	await process_frame
	var face_path := CardArt.face_path_for_skin(
		CosmeticsCatalog.get_deck("art_deco_gold"), 3, 9)
	var face_tex := load(face_path) as Texture2D
	_ok(face_tex != null and sprite.texture == face_tex,
		"gameplay face uses the deck's SVG artwork")
	view.queue_free()
	await process_frame


func _test_card_preview() -> void:
	var preview := (load("res://scenes/ui/card_preview.tscn") as PackedScene).instantiate() as CardPreview
	preview.show_back = true
	preview.skin_data = CosmeticsCatalog.get_deck("crimson_filigree")
	root.add_child(preview)
	await process_frame

	var back_rect := preview.get_node("AspectRatioContainer/CardRoot/BackPanel/BackTexture") as TextureRect
	var emblem := preview.get_node("AspectRatioContainer/CardRoot/BackPanel/BackEmblem") as Label
	_ok(back_rect.visible and back_rect.texture != null,
		"preview shows the deck's card back artwork")
	_ok(back_rect.texture != null and back_rect.texture.get_width() == 250,
		"preview back is the deck's SVG")
	_ok(not emblem.visible, "procedural back emblem hides when artwork exists")

	preview.show_back = false
	await process_frame
	var face_tex := preview.get_node("AspectRatioContainer/CardRoot/FacePanel/FaceTexture") as TextureRect
	var top_rank := preview.get_node("AspectRatioContainer/CardRoot/FacePanel/TopRank") as Label
	var center_suit := preview.get_node("AspectRatioContainer/CardRoot/FacePanel/MarginContainer/VBoxContainer/CenterSuit") as Label
	_ok(face_tex.visible and face_tex.texture != null,
		"preview shows the deck's face artwork")
	_ok(top_rank.visible, "corner rank overlay stays visible over the artwork")
	_ok(not center_suit.visible, "center suit label hides when artwork exists")
	preview.queue_free()
	await process_frame


func _test_collection() -> void:
	var collection := (load("res://scenes/menu/collection.tscn") as PackedScene).instantiate() as CollectionScreen
	root.add_child(collection)
	await process_frame

	var list := collection.find_child("DeckList", true, false)
	_ok(list.get_child_count() == DECK_COUNT,
		"collection screen lists all %d decks (got %d)" % [DECK_COUNT, list.get_child_count()])

	var prog = root.get_node_or_null("/root/Progression")
	if prog == null:
		prog = PlayerProgress.new()
		prog.name = "Progression"
		root.add_child(prog)
		await process_frame
	prog.coins = 99999

	# The pre-existing equip flow, driving one of the new decks.
	collection._on_deck_action(CosmeticsCatalog.get_deck("zipper_cut"))
	_ok(str(prog.selected_deck_id) == "zipper_cut",
		"equipping a new deck works through the existing selection system")

	collection.queue_free()
	await process_frame


func _test_dashboard_and_table() -> void:
	var prog = root.get_node_or_null("/root/Progression")
	if prog == null:
		prog = PlayerProgress.new()
		prog.name = "Progression"
		root.add_child(prog)
		await process_frame
	prog.selected_deck_id = "obsidian_chrome"

	var dashboard := (load("res://scenes/menu/dashboard.tscn") as PackedScene).instantiate() as Dashboard
	root.add_child(dashboard)
	await process_frame

	# SvgTextureCache returns no texture headless, so the dashboard thumbnails
	# are blank here; check that it picked up the selected deck by name
	_ok(dashboard._deck_name_lbl.text == CosmeticsCatalog.get_deck("obsidian_chrome").display_name,
		"dashboard shows the selected deck")
	dashboard.queue_free()
	await process_frame

	RoomSession.setup = MatchSetup.new("classic", ["local", "bot"], ["You", "Opponent"], [false, true])
	var table := (load("res://scenes/table.tscn") as PackedScene).instantiate() as Table
	table._bot_loop_running = true  # no live bot
	root.add_child(table)
	await process_frame
	_ok(table._deck_skin != null and table._deck_skin.id == "obsidian_chrome",
		"table reads the selected deck from progression")
	_ok(table.draw_pile_view != null, "table created the draw pile view")
	if table.draw_pile_view != null:
		var pile_sprite := table.draw_pile_view.get_node("Sprite2D") as Sprite2D
		_ok(pile_sprite.texture != null and pile_sprite.texture.get_width() == 250,
			"gameplay card back uses the selected deck's artwork")
	table.queue_free()
	await process_frame


func _test_save_and_migration() -> void:
	var first := PlayerProgress.new()
	root.add_child(first)
	await process_frame
	first.selected_deck_id = "zipper_cut"
	first.unlocked_deck_ids = PackedStringArray(["zipper_cut", "niko_kadi_classic"])
	first.coins = 1234
	first.save_progress()

	var second := PlayerProgress.new()
	root.add_child(second)
	await process_frame
	_ok(second.selected_deck_id == "zipper_cut", "selected deck restored after restart")
	_ok(second.is_deck_unlocked("zipper_cut"), "unlocked decks restored after restart")
	_ok(second.coins == 1234, "coin balance restored after restart")
	first.queue_free()
	second.queue_free()
	await process_frame

	# Saves written before the artwork decks existed keep working.
	var cfg := ConfigFile.new()
	cfg.set_value("cosmetics", "selected_deck_id", "obsidian_gold")
	cfg.set_value("cosmetics", "unlocked_deck_ids", PackedStringArray(["royal_emerald", "obsidian_gold"]))
	cfg.save(SAVE_PATH)

	var legacy := PlayerProgress.new()
	root.add_child(legacy)
	await process_frame
	_ok(legacy.selected_deck_id == "obsidian_chrome",
		"legacy selected deck migrates to its replacement")
	_ok(legacy.is_deck_unlocked("obsidian_chrome"),
		"legacy unlocks migrate to the replacement deck")
	_ok(legacy.is_deck_unlocked("niko_kadi_classic"), "default deck stays unlocked")
	legacy.queue_free()
	await process_frame


func _backup_save() -> void:
	_had_save = FileAccess.file_exists(SAVE_PATH)
	if not _had_save:
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		_had_save = false
		return
	_save_backup = file.get_buffer(file.get_length())
	file.close()


func _restore_save() -> void:
	if _had_save:
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if file != null:
			file.store_buffer(_save_backup)
			file.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
