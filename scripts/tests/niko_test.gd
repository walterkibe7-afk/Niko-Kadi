extends SceneTree

# Smoke test: pressing Niko Kadi on a freshly dealt table does not error.

const ScriptErrorCounter := preload("res://tests/script_error_counter.gd")
const TIMEOUT_MS := 30_000

var _errors := ScriptErrorCounter.new()
var table: Table


func _initialize() -> void:
	OS.add_logger(_errors)
	await _run()


# A script error can stop _run() before quit(), so end the run from here
func _process(_delta: float) -> bool:
	if _errors.count > 0 or Time.get_ticks_msec() > TIMEOUT_MS:
		print("FAIL: %s" % ("script error" if _errors.count > 0 else "timed out"))
		quit(1)
	return false


func _run() -> void:
	RoomSession.setup = MatchSetup.new("classic", ["local", "bot"], ["You", "Opponent"], [false, true])
	table = (load("res://scenes/table.tscn") as PackedScene).instantiate() as Table
	table._bot_loop_running = true  # no live bot
	root.add_child(table)
	await process_frame

	print("Calling _on_niko_kadi_toggled()...")
	table._on_niko_kadi_toggled()
	table._update_niko_kadi_button_style()

	if _errors.count == 0:
		print("PASS: Niko Kadi toggle and button style run without errors")
	quit(0 if _errors.count == 0 else 1)
