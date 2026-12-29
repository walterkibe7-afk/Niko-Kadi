extends SceneTree

# The phone keyboard must not cover the name box or the buttons on the welcome page.

var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _ok(condition: bool, label: String) -> void:
	print(("PASS: " if condition else "FAIL: ") + label)
	_passed = _passed and condition


func _settle() -> void:
	for i in 6:
		await process_frame


func _shot(label: String) -> void:
	var folder := OS.get_environment("KADI_SHOTS")
	if folder != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join(label + ".png"))


func _buttons_bottom(welcome: Control) -> float:
	var bottom := 0.0
	for button in welcome.find_children("*", "Button", true, false):
		bottom = maxf(bottom, (button as Control).get_global_rect().end.y)
	return bottom


func _run() -> void:
	var welcome := (load("res://scenes/onboarding/welcome.tscn") as PackedScene).instantiate() as WelcomeScreen
	var keyboard := [0]
	welcome._keyboard_height = func() -> int: return keyboard[0]
	root.add_child(welcome)
	await _settle()
	var page_height := welcome.get_viewport_rect().size.y
	var closed_bottom := _buttons_bottom(welcome)
	await _shot("closed")

	for share in [0.35, 0.45]:
		keyboard[0] = int(root.size.y * share)
		await _settle()
		var limit: float = page_height * (1.0 - share) + 2.0
		var area: Rect2 = welcome._scroll.get_global_rect().grow(1.0)
		_ok(_buttons_bottom(welcome) <= limit, "keyboard over %d%%: the buttons stay above it" % int(share * 100))
		_ok(area.end.y <= limit and area.encloses(welcome._name_input.get_global_rect()), "and the name box is in view")
		await _shot("open_%d" % int(share * 100))

	welcome._submit_welcome(false)
	await _settle()
	var view: Rect2 = welcome._scroll.get_global_rect().grow(1.0)
	_ok(view.encloses(welcome._name_input.get_global_rect()) and view.encloses(welcome._name_hint.get_global_rect()), "the missing-name message is in view too")
	await _shot("hint")

	keyboard[0] = 0
	await _settle()
	_ok(is_equal_approx(_buttons_bottom(welcome), closed_bottom), "closing the keyboard restores the page")
	quit(0 if _passed else 1)
