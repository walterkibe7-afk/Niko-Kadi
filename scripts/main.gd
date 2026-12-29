class_name MainController
extends Node

const WELCOME_SCENE := preload("res://scenes/onboarding/welcome.tscn")
const TUTORIAL_SCENE := preload("res://scenes/onboarding/dashboard_tutorial.tscn")
const DASHBOARD_SCENE := preload("res://scenes/menu/dashboard.tscn")
const CLASSIC_MODE_SCENE := preload("res://scenes/menu/classic_mode.tscn")
const CLASSIC_SOLO_SCENE := preload("res://scenes/menu/classic_solo.tscn")
const ROOM_SCREEN_SCENE := preload("res://scenes/room_screen.tscn")
const QUICK_PLAY_SCREEN_SCENE := preload("res://scenes/quick_play_screen.tscn")
const ARENA_SELECTION_SCENE := preload("res://scenes/menu/arena_selection.tscn")
const COLLECTION_SCENE := preload("res://scenes/menu/collection.tscn")
const PROFILE_SCENE := preload("res://scenes/menu/profile.tscn")
const GAME_PASS_SCENE := preload("res://scenes/menu/game_pass.tscn")
const TABLE_SCENE := preload("res://scenes/table.tscn")

var _active_scene: Node = null
var _active_overlay: Node = null
var _in_friends_room_match: bool = false


func _ready() -> void:
	# Leave immersive mode so the game ends above Android's navigation bar
	# instead of running underneath it.
	if OS.has_feature("android"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var net := get_node("/root/Net")
	if not net.rematch_started.is_connected(_on_server_rematch_started):
		net.rematch_started.connect(_on_server_rematch_started)
	if not net.match_result_received.is_connected(_on_match_result_received):
		net.match_result_received.connect(_on_match_result_received)
	var prog := get_node("/root/Progression")
	_play_music("lobby")
	if prog.onboarding_completed:
		if not RoomSession.is_installed():
			RoomSession.install(LocalRoomService.new(prog.player_name))
		_show_dashboard(not prog.tutorial_completed)
	else:
		_show_welcome()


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


func _on_welcome_completed(chosen_name: String) -> void:
	var prog := get_node("/root/Progression")
	prog.complete_welcome(chosen_name)
	_show_dashboard(not prog.tutorial_completed)


func _show_dashboard(show_tutorial: bool) -> void:
	_play_music("lobby")
	_in_friends_room_match = false
	_clear_active()
	var dash := DASHBOARD_SCENE.instantiate() as Dashboard
	dash.navigate_requested.connect(_navigate_to)
	dash.classic_mode_requested.connect(_open_classic_mode)
	dash.replay_tutorial_requested.connect(func() -> void: _open_tutorial(dash))
	add_child(dash)
	_active_scene = dash

	if show_tutorial:
		_open_tutorial(dash)


func _open_classic_mode() -> void:
	_play_music("lobby")
	_clear_active()
	var classic := CLASSIC_MODE_SCENE.instantiate() as ClassicModeScreen
	classic.back_requested.connect(func() -> void: _show_dashboard(false))
	classic.quick_play_requested.connect(_open_quick_play_screen)
	classic.solo_setup_requested.connect(_open_classic_solo)
	classic.friends_requested.connect(_open_room_screen)
	classic.online_requested.connect(_open_online_wait)
	classic.navigate_requested.connect(_navigate_to)
	add_child(classic)
	_active_scene = classic


func _open_classic_solo() -> void:
	_play_music("lobby")
	_clear_active()
	var solo := CLASSIC_SOLO_SCENE.instantiate() as ClassicSoloScreen
	solo.back_requested.connect(_open_classic_mode)
	solo.solo_table_requested.connect(func() -> void: _open_table(false, false))
	add_child(solo)
	_active_scene = solo


func _open_room_screen() -> void:
	_play_music("lobby")
	_clear_active()
	var room_screen := ROOM_SCREEN_SCENE.instantiate()
	room_screen.back_requested.connect(_open_classic_mode)
	room_screen.match_requested.connect(_on_room_match_requested)
	add_child(room_screen)
	_active_scene = room_screen


func _open_quick_play_screen() -> void:
	_play_music("lobby")
	_clear_active()
	var qp_screen := QUICK_PLAY_SCREEN_SCENE.instantiate()
	qp_screen.cancelled.connect(_open_classic_mode)
	qp_screen.match_requested.connect(_on_quick_play_match_requested)
	add_child(qp_screen)
	_active_scene = qp_screen


func _open_online_wait() -> void:
	_play_music("lobby")
	_clear_active()
	var online_wait := OnlineWaitScreen.new()
	online_wait.cancelled.connect(_open_classic_mode)
	online_wait.match_requested.connect(_on_online_match_requested)
	add_child(online_wait)
	_active_scene = online_wait


func _on_room_match_requested(setup: MatchSetup) -> void:
	setup.origin_mode = "friends"
	Dashboard.set_match_setup(setup)
	_open_table(true, false)


func _on_quick_play_match_requested(setup: MatchSetup) -> void:
	setup.origin_mode = "quick_play"
	Dashboard.set_match_setup(setup)
	_open_table(false, false)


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
	_open_table(false, setup.is_ranked)


func _on_table_exit_requested() -> void:
	if _in_friends_room_match:
		_finish_active_friends_room()
		_open_room_screen()
		return
	if RoomSession.origin_mode == "server":
		_open_classic_mode()
		return
	if RoomSession.origin_mode == "ranked":
		_open_code_screen(RankedScreen.new())
		return
	if RoomSession.origin_mode == "solo" or RoomSession.origin_mode == "quick_play":
		_open_classic_mode()
		return
	_show_dashboard(false)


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
		return
	prog.record_match_result(player_won)


func _on_match_result_received(result: Dictionary) -> void:
	var net := get_node("/root/Net")
	var prog := get_node("/root/Progression")
	var player_won := int(net.local_seat_index) == int(result.get("winner", -1))
	prog.apply_server_ranked_result(result, player_won)


func _navigate_to(screen_id: String) -> void:
	match screen_id:
		"welcome":
			_show_welcome()
		"dashboard":
			_show_dashboard(false)
		"classic_mode":
			_open_classic_mode()
		"classic_solo":
			_open_classic_solo()
		"classic_online", "room_screen":
			_open_room_screen()
		"ranked":
			_play_music("lobby")
			_open_code_screen(RankedScreen.new())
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
