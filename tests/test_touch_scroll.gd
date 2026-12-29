extends SceneTree

# Drags a finger over the cards and buttons of real screens: the page has to follow it, and
# the button under the finger must not count as tapped.

var _passed := true
var _taps := 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(condition: bool, label: String) -> void:
	print(("PASS: " if condition else "FAIL: ") + label)
	_passed = _passed and condition


func _touch(at: Vector2, pressed: bool) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	press.pressed = pressed
	press.position = at
	press.global_position = at
	Input.parse_input_event(press)
	await process_frame


func _drag_up(from: Vector2) -> void:
	await _touch(from, true)
	for i in 10:
		var move := InputEventMouseMotion.new()
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		move.relative = Vector2(0, -20)
		move.position = from - Vector2(0, 20 * (i + 1))
		move.global_position = move.position
		Input.parse_input_event(move)
		await process_frame
	await _touch(from - Vector2(0, 200), false)


func _check_screen(screen: Control, label: String) -> void:
	root.add_child(screen)
	for i in 3:
		await process_frame
	var scroll := screen.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	var body := scroll.get_child(0).get_child(0) as VBoxContainer
	var button := UrbanTheme.make_button("Added later", "secondary", 200)
	button.pressed.connect(func() -> void: _taps += 1)
	body.add_child(button)
	body.move_child(button, 0)
	var filler := Control.new()
	filler.custom_minimum_size.y = 3000
	body.add_child(filler)
	for i in 3:
		await process_frame

	_taps = 0
	await _drag_up(button.get_global_rect().get_center())
	_ok(scroll.scroll_vertical > 100, "%s: dragging on a button scrolls (%d)" % [label, scroll.scroll_vertical])
	_ok(_taps == 0, "%s: that drag does not press the button" % label)

	for panel in body.find_children("*", "PanelContainer", true, false):
		scroll.scroll_vertical = 0
		await create_timer(0.1).timeout
		var middle: Vector2 = panel.get_global_rect().get_center()
		if panel.is_visible_in_tree() and scroll.get_global_rect().has_point(middle):
			await _drag_up(middle)
			_ok(scroll.scroll_vertical > 100, "%s: dragging on a card scrolls (%d)" % [label, scroll.scroll_vertical])
			break

	scroll.scroll_vertical = 0
	await create_timer(0.1).timeout
	var spot := button.get_global_rect().get_center()
	await _touch(spot, true)
	await _touch(spot, false)
	_ok(_taps == 1, "%s: a plain tap still presses the button" % label)
	screen.queue_free()
	await process_frame


func _run() -> void:
	Input.emulate_touch_from_mouse = true
	root.size = Vector2i(720, 1280)
	await _check_screen((load("res://scenes/menu/dashboard.tscn") as PackedScene).instantiate(), "Main screen")
	await _check_screen(RulesScreen.new(), "Rules")
	await _check_screen(SettingsScreen.new(), "Settings")
	quit(0 if _passed else 1)
