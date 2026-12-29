extends SceneTree

# First launch: the loading screen has to reach sign-up, sign-up cannot be finished without a
# name, and players who slipped past it earlier are asked once more with their progress kept.

var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _ok(condition: bool, label: String) -> void:
	print(("PASS: " if condition else "FAIL: ") + label)
	_passed = _passed and condition


func _open_game() -> MainController:
	change_scene_to_file("res://scenes/boot/loading.tscn")
	for i in 3000:
		await process_frame
		if current_scene is MainController:
			return current_scene
	return null


func _run() -> void:
	var prog := root.get_node("Progression") as PlayerProgress
	prog.onboarding_completed = false
	prog.player_name = "Player"
	var main := await _open_game()
	_ok(main != null and main._active_scene is WelcomeScreen, "a new phone opens on sign-up")
	if main == null:
		quit(1)
		return

	var welcome := main._active_scene as WelcomeScreen
	for typed in ["", "   ", "Player"]:
		welcome._name_input.text = typed
		welcome._submit_welcome(false)
	_ok(main._active_scene == welcome and not prog.onboarding_completed, "sign-up needs a name")
	_ok(welcome._name_hint.visible, "and says so")
	welcome._name_input.text = " Asha "
	welcome._submit_welcome(false)
	_ok(main._active_scene is Dashboard and prog.player_name == "Asha", "a name opens the main screen")

	main = await _open_game_again()
	_ok(main._active_scene is Dashboard, "a signed-up player goes straight to the main screen")

	prog.player_name = "Player"
	prog.coins = 345
	main = await _open_game_again()
	_ok(main._active_scene is WelcomeScreen, "a player without a name is asked for one")
	(main._active_scene as WelcomeScreen)._name_input.text = "Juma"
	(main._active_scene as WelcomeScreen)._submit_welcome(false)
	_ok(prog.player_name == "Juma" and prog.coins == 345, "and keeps their coins")
	quit(0 if _passed else 1)


func _open_game_again() -> MainController:
	current_scene.free()
	return await _open_game()
