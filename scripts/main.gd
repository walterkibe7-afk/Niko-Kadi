class_name MainController
extends Node

const WELCOME_SCENE := preload("res://scenes/onboarding/welcome.tscn")
const TUTORIAL_SCENE := preload("res://scenes/onboarding/dashboard_tutorial.tscn")
const DASHBOARD_SCENE := preload("res://scenes/menu/dashboard.tscn")
const CLASSIC_SOLO_SCENE := preload("res://scenes/menu/classic_solo.tscn")
const ROOM_SCREEN_SCENE := preload("res://scenes/room_screen.tscn")
const ARENA_SELECTION_SCENE := preload("res://scenes/menu/arena_selection.tscn")
const COLLECTION_SCENE := preload("res://scenes/menu/collection.tscn")
const PROFILE_SCENE := preload("res://scenes/menu/profile.tscn")
const GAME_PASS_SCENE := preload("res://scenes/menu/game_pass.tscn")
const TABLE_SCENE := preload("res://scenes/table.tscn")

var _active_scene: Node = null
var _active_overlay: Node = null
var _in_friends_room_match: bool = false


# Pictures and lettering the first screen needs, in small pieces. The loading screen runs one
# per frame, so it keeps moving instead of freezing when the game takes over.
static func warm_up_steps(prog: PlayerProgress) -> Array[Callable]:
	var steps: Array[Callable] = []
	for font: Callable in [UrbanTheme.font_display, UrbanTheme.font_ui, UrbanTheme.font_body, UrbanTheme.font_condensed]:
		steps.append(func() -> void: (font.call() as Font).get_string_size("Niko Kadi"))
	steps.append(func() -> void: UrbanTheme.font_body().get_string_size("\u2660\u2665\u2666\u2663"))
	var deck := CosmeticsCatalog.get_deck(str(prog.selected_deck_id))
	var cards: Array = WelcomeScreen.HERO_CARDS if prog.needs_welcome() else Dashboard.HERO_CARDS
	for card: Array in cards:
		steps.append(func() -> void: UrbanTheme.make_deck_svg_thumb(deck, false, card[0], card[1], Vector2(168, 235)).free())
	return steps


func _ready() -> void:
	# Leave immersive mode so the game ends above Android's navigation bar
	# instead of running underneath it.
	if OS.has_feature("android"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	# The back key steps back through the screens instead of closing the game
	get_tree().quit_on_go_back = false
	var net := get_node("/root/Net")
	if not net.rematch_started.is_connected(_on_server_rematch_started):
		net.rematch_started.connect(_on_server_rematch_started)
	if not net.match_result_received.is_connected(_on_match_result_received):
		net.match_result_received.connect(_on_match_result_received)
	var prog := get_node("/root/Progression")
	_play_music("lobby")
	if not prog.needs_welcome():
		if not RoomSession.is_installed():
			RoomSession.install(LocalRoomService.new(prog.player_name))
		_show_dashboard(not prog.tutorial_completed)
	else:
		_show_welcome()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _go_back() -> void:
	if _active_overlay != null:
		_finish_tutorial()
	elif _active_scene is Table:
		(_active_scene as Table).request_quit()
	elif _active_scene is OnlineWaitScreen:
		(_active_scene as OnlineWaitScreen)._on_cancel_pressed()
	elif _active_scene != null and _active_scene.has_method("_on_back_pressed"):
		_active_scene.call("_on_back_pressed")
	elif _active_scene != null and _active_scene.has_signal("back_requested"):
		_active_scene.emit_signal("back_requested")
	else:
		get_tree().quit()


func _play_music(track_id: String) -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("play_music"):
		audio.play_music(track_id)


func _show_welcome() -> void:
	_play_music("lobby")
	_clear_active()
	var welcome := WELCOME_SCENE.instantiate() as WelcomeScreen
	welcome.welcome_completed.connect(_on_welcome_completed)
	add_child(welcome)
	_active_scene = welcome


func _on_welcome_completed(chosen_name: String, wants_guided_match: bool) -> void:
	var prog := get_node("/root/Progression")
	prog.complete_welcome(chosen_name)
	if not RoomSession.is_installed():
		RoomSession.install(LocalRoomService.new(prog.player_name))
	if wants_guided_match:
		_open_bot_match("easy", "guided")
	else:
		_show_dashboard(not prog.tutorial_completed)


func _show_dashboard(show_tutorial: bool) -> void:
	_play_music("lobby")
	_in_friends_room_match = false
	_clear_active()
	var dash := DASHBOARD_SCENE.instantiate() as Dashboard
	dash.navigate_requested.connect(_navigate_to)
	add_child(dash)
	_active_scene = dash

	if show_tutorial:
		_open_tutorial(dash)


func _open_classic_solo() -> void:
	_play_music("lobby")
	_clear_active()
	var solo := CLASSIC_SOLO_SCENE.instantiate() as ClassicSoloScreen
	solo.back_requested.connect(func() -> void: _show_dashboard(false))
	solo.solo_table_requested.connect(func() -> void: _open_table(false, false))
	add_child(solo)
	_active_scene = solo


# One tap to a two-player table against a bot.
func _open_bot_match(difficulty: String, origin: String) -> void:
	Dashboard.set_match_setup(ClassicSoloScreen.make_bot_setup(1, difficulty, origin))
	_open_table(false, false)


# Opponents see this name. It used to be sent only after visiting the friends lobby.
func _share_player_name() -> void:
	get_node("/root/Net").local_display_name = str(get_node("/root/Progression").player_name)


func _open_room_screen() -> void:
	_play_music("lobby")
	_share_player_name()
	_clear_active()
	var room_screen := ROOM_SCREEN_SCENE.instantiate()
	room_screen.back_requested.connect(func() -> void: _show_dashboard(false))
	room_screen.match_requested.connect(_on_room_match_requested)
	add_child(room_screen)
	_active_scene = room_screen


func _open_online_wait() -> void:
	_play_music("lobby")
	_share_player_name()
	_clear_active()
	var online_wait := OnlineWaitScreen.new()
	online_wait.cancelled.connect(func() -> void: _show_dashboard(false))
	online_wait.friends_requested.connect(_open_room_screen)
	online_wait.bot_match_requested.connect(func() -> void:
		var played := int(get_node("/root/Progression").matches_played)
		_open_bot_match("easy" if played < Dashboard.NEW_PLAYER_MATCHES else "hard", "solo")
	)
	online_wait.match_requested.connect(_on_online_match_requested)
	add_child(online_wait)
	_active_scene = online_wait


func _on_room_match_requested(setup: MatchSetup) -> void:
	setup.origin_mode = "friends"
	Dashboard.set_match_setup(setup)
	_open_table(true, false)


func _on_online_match_requested(setup: MatchSetup) -> void:
	Dashboard.set_match_setup(setup)
	_open_table(false, false)


func _open_table(from_friends_room: bool, _is_ranked: bool) -> void:
	assert(RoomSession.setup != null, "RoomSession.setup must be set before opening table.tscn")
	RoomSession.remember_setup(RoomSession.setup)
	_play_music("table")
	_clear_active()
	_in_friends_room_match = from_friends_room
	var table := TABLE_SCENE.instantiate() as Table
	table.match_finished.connect(_on_match_finished)
	table.exit_to_dashboard_requested.connect(_on_table_exit_requested)
	table.rematch_requested.connect(_on_table_rematch_requested)
	table.new_opponent_requested.connect(_on_new_opponent_requested)
	add_child(table)
	_active_scene = table


func _on_table_rematch_requested() -> void:
	var setup := RoomSession.clone_last_setup()
	assert(setup != null, "A previous match setup is required for rematch")
	Dashboard.set_match_setup(setup)
	_open_table(false, setup.is_ranked)


func _on_server_rematch_started(setup: MatchSetup) -> void:
	if not (_active_scene is Table):
		return
	Dashboard.set_match_setup(setup)
	_open_table(setup.origin_mode == "friends", setup.is_ranked)


func _on_new_opponent_requested() -> void:
	if RoomSession.origin_mode == "ranked":
		_open_ranked(true)
	else:
		_open_online_wait()


func _open_ranked(auto_queue: bool) -> void:
	_play_music("lobby")
	_share_player_name()
	var ranked := RankedScreen.new()
	ranked.auto_queue = auto_queue
	_open_code_screen(ranked)


func _on_table_exit_requested() -> void:
	var notice := str((_active_scene as Table).exit_notice) if _active_scene is Table else ""
	if _in_friends_room_match:
		_finish_active_friends_room()
		_open_room_screen()
	elif RoomSession.origin_mode == "ranked":
		_open_ranked(false)
	else:
		_show_dashboard(not bool(get_node("/root/Progression").tutorial_completed))
	if not notice.is_empty():
		UrbanTheme.show_toast(_active_scene, notice)


func _finish_active_friends_room() -> void:
	_in_friends_room_match = false
	if RoomSession.service != null:
		var room := RoomSession.service.room
		if room != null and room.state == Room.State.IN_GAME:
			room.finish_match()


func _on_match_finished(player_won: bool) -> void:
	var prog := get_node("/root/Progression")
	var setup := RoomSession.last_setup
	if setup != null and setup.is_ranked:
		if setup.network_mode.begins_with("online"):
			return
		prog.record_ranked_result(player_won)
	else:
		prog.record_match_result(player_won)
	prog.record_goal_match(player_won, setup != null and setup.is_bot.count(false) > 1)


func _on_match_result_received(result: Dictionary) -> void:
	var net := get_node("/root/Net")
	var prog := get_node("/root/Progression")
	var player_won := int(net.local_seat_index) == int(result.get("winner", -1))
	prog.apply_server_ranked_result(result, player_won)
	prog.record_goal_match(player_won, true)


func _navigate_to(screen_id: String) -> void:
	match screen_id:
		"welcome":
			_show_welcome()
		"dashboard":
			_show_dashboard(false)
		"play_online":
			_open_online_wait()
		"guided_match":
			_open_bot_match("easy", "guided")
		"classic_solo":
			_open_classic_solo()
		"friends":
			_open_room_screen()
		"ranked":
			_open_ranked(false)
		"settings":
			_play_music("lobby")
			_open_code_screen(SettingsScreen.new())
		"rules":
			_play_music("lobby")
			_open_code_screen(RulesScreen.new())
		"arenas":
			_play_music("lobby")
			_open_sub_screen(ARENA_SELECTION_SCENE)
		"collection":
			_play_music("lobby")
			_open_collection("decks")
		"collection_frames":
			_play_music("lobby")
			_open_collection("frames")
		"collection_avatars":
			_play_music("lobby")
			_open_collection("avatars")
		"profile":
			_play_music("lobby")
			_open_sub_screen(PROFILE_SCENE)
		"achievements":
			_play_music("lobby")
			_open_code_screen(AchievementsScreen.new())
		"game_pass":
			_play_music("lobby")
			_open_sub_screen(GAME_PASS_SCENE)
		_:
			_show_dashboard(false)


func _open_tutorial(dash: Dashboard) -> void:
	if _active_overlay != null:
		return
	var tut: DashboardTutorial = TUTORIAL_SCENE.instantiate() as DashboardTutorial
	add_child(tut)
	_active_overlay = tut
	tut.start_with_targets(dash.get_tutorial_targets())
	tut.tutorial_completed.connect(_finish_tutorial)
	tut.tutorial_skipped.connect(_finish_tutorial)


func _finish_tutorial() -> void:
	var prog := get_node("/root/Progression")
	prog.tutorial_completed = true
	prog.save_progress()
	if _active_overlay != null:
		_active_overlay.queue_free()
		_active_overlay = null


func _open_sub_screen(packed: PackedScene) -> void:
	_clear_active()
	var screen := packed.instantiate()
	_wire_screen_signals(screen)
	add_child(screen)
	_active_scene = screen


func _open_collection(tab_id: String) -> void:
	_clear_active()
	var screen := COLLECTION_SCENE.instantiate() as CollectionScreen
	screen.initial_tab = tab_id
	_wire_screen_signals(screen)
	add_child(screen)
	_active_scene = screen


func _open_code_screen(screen: Control) -> void:
	_clear_active()
	_wire_screen_signals(screen)
	add_child(screen)
	_active_scene = screen


func _wire_screen_signals(screen: Node) -> void:
	if screen.has_signal("back_requested"):
		if screen is AchievementsScreen:
			screen.back_requested.connect(func() -> void: _navigate_to("profile"))
		else:
			screen.back_requested.connect(func() -> void: _show_dashboard(false))
	if screen.has_signal("navigate_requested"):
		screen.navigate_requested.connect(_navigate_to)
	if screen.has_signal("solo_table_requested"):
		screen.solo_table_requested.connect(func() -> void: _open_table(false, screen is RankedScreen))
	if screen.has_signal("replay_tutorial_requested"):
		screen.replay_tutorial_requested.connect(func() -> void: _show_dashboard(true))


func _clear_active() -> void:
	if _active_overlay != null:
		_active_overlay.queue_free()
		_active_overlay = null
	if _active_scene != null:
		_active_scene.queue_free()
		_active_scene = null
