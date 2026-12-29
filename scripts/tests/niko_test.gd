extends SceneTree

var table: Table

func _initialize() -> void:
	await _run()

func _run() -> void:
	var scene := load("res://scenes/table.tscn") as PackedScene
	RoomSession.setup = MatchSetup.new(ModeCatalog.CLASSIC,
		["me", "bot"] as Array[String], ["Me", "Bot"] as Array[String], [false, true] as Array[bool])
	table = scene.instantiate() as Table
	root.add_child(table)
	await process_frame

	# One plain card on my own turn: the button must be live and one tap must declare
	table.input_enabled = true
	table.game.current_player = 0
	table.game.hands[0] = [Card.new(5, Card.Suit.CLUBS)]
	table._update_niko_kadi_button_style()
	var offered := not table.niko_kadi_button.disabled
	table._on_niko_kadi_toggled()
	var declared := table.game.has_declared(0)
	print("PASS: button offered" if offered else "FAIL: button not offered")
	print("PASS: tap declares" if declared else "FAIL: tap did not declare")

	table._update_niko_kadi_button_style()
	print("_update_niko_kadi_button_style did not crash")

	quit(0 if offered and declared else 1)
