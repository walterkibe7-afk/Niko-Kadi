extends SceneTree

var table: Table

func _ready() -> void:
	await _run()

func _run() -> void:
	var scene := load("res://scenes/table.tscn") as PackedScene
	table = scene.instantiate() as Table
	root.add_child(table)
	await process_frame

	print("Calling _on_niko_kadi_toggled()...")
	table._on_niko_kadi_toggled()
	print("NIKO KADI toggle did not crash")

	table._update_niko_kadi_button_style()
	print("_update_niko_kadi_button_style did not crash")

	quit(0)
