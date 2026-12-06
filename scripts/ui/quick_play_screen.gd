extends Control

signal cancelled
signal match_requested(setup: MatchSetup)

var _service: RoomService
var _search: QuickPlaySearch
var _mode_label: Label
var _players_label: Label
var _countdown_label: Label
var _handed_off: bool = false


func _ready() -> void:
	assert(RoomSession.is_installed(), "RoomSession.install must run before quick play opens")
	_service = RoomSession.service
	assert(_service.search != null, "QuickPlaySearch must be active before quick_play_screen opens")
	_search = _service.search
	_build_ui()
	_search.room.changed.connect(_refresh)
	_refresh()


func _process(_delta: float) -> void:
	if _handed_off:
		return
	var now := Time.get_ticks_msec()
	_service.tick(now)
	_update_countdown(now)
	if _search.state == QuickPlaySearch.State.READY:
		_handed_off = true
		match_requested.emit(_service.complete_quick_play())


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "quick_play", 56)
	var hdr := UrbanTheme.make_sub_header("QUICK PLAY", "Back", "MATCHMAKING", _on_cancel_pressed)
	main_vbox.add_child(hdr["panel"])

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(center)

	var frame := Control.new()
	frame.custom_minimum_size = Vector2(600, 480)
	center.add_child(frame)

	var card := UrbanTheme.make_badged_card("FINDING PLAYERS", "terracotta", "elevated", 28, 26)
	card["root"].set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(card["root"])

	var box: VBoxContainer = card["vbox"]
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)

	var title := UrbanTheme.make_label("SEARCHING TABLE...", 38, UrbanTheme.INK_ESPRESSO, "display")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var well := UrbanTheme.make_inset_well(20, 18)
	box.add_child(well["panel"])
	var wbox: VBoxContainer = well["vbox"]
	wbox.add_theme_constant_override("separation", 12)

	_mode_label = UrbanTheme.make_label("Mode: Classic", 25, UrbanTheme.INK_UMBER, "ui")
	_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wbox.add_child(_mode_label)

	_players_label = UrbanTheme.make_label("Players found: 1 / 2", 30, UrbanTheme.ACCENT_OXBLOOD, "condensed")
	_players_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wbox.add_child(_players_label)

	_countdown_label = UrbanTheme.make_label("Bots join in 20s", 23, UrbanTheme.INK_MUTED, "body")
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wbox.add_child(_countdown_label)

	var cancel_btn := UrbanTheme.make_button("‹ Cancel Matchmaking", "secondary", 68, 24, 24, "ui_back")
	cancel_btn.pressed.connect(_on_cancel_pressed)
	box.add_child(cancel_btn)


func _refresh() -> void:
	var found := 0
	for s in _search.room.seats:
		if s.kind != Seat.Kind.EMPTY:
			found += 1
	_mode_label.text = "Mode: %s" % ModeCatalog.display_name(_search.room.mode_id)
	_players_label.text = "Players Found: %d / %d" % [found, _search.room.player_count()]
	_update_countdown(Time.get_ticks_msec())


func _update_countdown(now_msec: int) -> void:
	_countdown_label.text = "Bots auto-fill empty seats in %ds" % _search.seconds_until_bots(now_msec)


func _on_cancel_pressed() -> void:
	if _handed_off:
		return
	_handed_off = true
	_service.cancel_quick_play()
	cancelled.emit()
