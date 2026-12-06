class_name RoomService
extends RefCounted

const ONLINE_PLAY_AVAILABLE := false

var room: Room = null
var search: QuickPlaySearch = null


func local_user_id() -> String:
	assert(false, "local_user_id not implemented")
	return ""


func friends() -> Array[Friend]:
	assert(false, "friends not implemented")
	var none: Array[Friend] = []
	return none


func set_local_identity(_user_id: String, _display_name: String) -> void:
	pass


func create_room(_mode_id: String, _player_count: int) -> Room:
	assert(false, "create_room not implemented")
	return null


func create_solo(_mode_id: String, _player_count: int) -> MatchSetup:
	assert(false, "create_solo not implemented")
	return null


func quick_play(_mode_id: String, _now_msec: int, _p_player_count: int = -1) -> QuickPlaySearch:
	assert(false, "quick_play not implemented")
	return null


# The search is READY: start the match and drop the search.
func complete_quick_play() -> MatchSetup:
	assert(search != null, "No quick play search is running")
	var setup := search.start()
	search = null
	return setup


func cancel_quick_play() -> void:
	assert(search != null, "No quick play search is running")
	search.cancel()
	search = null


func invite(_target: Room, _friend_id: String, _now_msec: int) -> void:
	assert(false, "invite not implemented")


func tick(_now_msec: int) -> void:
	assert(false, "tick not implemented")


func leave_room() -> void:
	assert(room != null, "No active room")
	if room.state == Room.State.OPEN and room.seat_of(local_user_id()) != -1:
		room.leave(local_user_id())
	room = null
