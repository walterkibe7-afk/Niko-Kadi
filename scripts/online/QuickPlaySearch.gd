class_name QuickPlaySearch
extends RefCounted

enum State { SEARCHING, READY, CANCELLED }

const BOT_FILL_AFTER_MSEC := 20_000

var room: Room
var started_at_msec: int
var state: State = State.SEARCHING


func _init(p_room: Room, p_started_at_msec: int) -> void:
	assert(p_room.is_quick_play, "QuickPlaySearch needs a quick-play room")
	room = p_room
	started_at_msec = p_started_at_msec


func seconds_until_bots(now_msec: int) -> int:
	var left := BOT_FILL_AFTER_MSEC - (now_msec - started_at_msec)
	return maxi(0, ceili(left / 1000.0))


# Called every frame while SEARCHING. READY once the room is full, either with strangers
# or with bots after the wait.
func tick(now_msec: int) -> void:
	assert(state == State.SEARCHING, "Search is no longer running")
	if room.has_empty_seat() and now_msec - started_at_msec >= BOT_FILL_AFTER_MSEC:
		room.fill_empty_with_bots(room.host_id)
	if not room.has_empty_seat():
		state = State.READY


func start() -> MatchSetup:
	assert(state == State.READY, "Search is not ready")
	return room.start(room.host_id)


func cancel() -> void:
	assert(state == State.SEARCHING, "Search is no longer running")
	room.leave(room.host_id)
	state = State.CANCELLED
