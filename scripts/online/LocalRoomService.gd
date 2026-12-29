class_name LocalRoomService
extends RoomService

enum Behavior { ACCEPT, DECLINE, IGNORE }

const RESPONSE_DELAY_MSEC := 1_500
const READY_DELAY_MSEC := 1_000

var _user_id := "local_host"
var _display_name: String
var _friends: Array[Friend] = []
var _behavior: Dictionary = {}  # friend user_id -> Behavior


func _init(p_display_name: String) -> void:
	assert(not p_display_name.is_empty(), "Local player needs a display name")
	_display_name = p_display_name
	_add_friend("amani", "Amani", Friend.Presence.ONLINE, Behavior.ACCEPT)
	_add_friend("baraka", "Baraka", Friend.Presence.ONLINE, Behavior.DECLINE)
	_add_friend("zawadi", "Zawadi", Friend.Presence.ONLINE, Behavior.IGNORE)
	_add_friend("juma", "Juma", Friend.Presence.OFFLINE, Behavior.IGNORE)


func _add_friend(id: String, friend_name: String, presence: Friend.Presence, behavior: Behavior) -> void:
	_friends.append(Friend.new(id, friend_name, presence))
	_behavior[id] = behavior


func local_user_id() -> String:
	return _user_id


func set_local_identity(p_user_id: String, p_display_name: String) -> void:
	_user_id = p_user_id
	_display_name = p_display_name


func friends() -> Array[Friend]:
	return _friends


func create_room(mode_id: String, player_count: int) -> Room:
	assert(search == null, "Cancel the quick play search first")
	assert(room == null, "Leave the current room first")
	room = Room.new(_user_id, _display_name, mode_id, player_count)
	return room


# Solo: a private room with bots in every other seat, started immediately.
func create_solo(mode_id: String, player_count: int) -> MatchSetup:
	var solo := Room.new(_user_id, _display_name, mode_id, player_count)
	solo.fill_empty_with_bots(_user_id)
	return solo.start(_user_id)


func quick_play(mode_id: String, now_msec: int, p_player_count: int = -1) -> QuickPlaySearch:
	assert(room == null and search == null, "Leave the current room or search first")
	var qp_room := Room.quick_play(_user_id, _display_name, mode_id, p_player_count)
	search = QuickPlaySearch.new(qp_room, now_msec)
	return search


func invite(target: Room, friend_id: String, now_msec: int) -> void:
	assert(target == room, "Not the active room")
	for f in _friends:
		if f.user_id == friend_id:
			target.invite(_user_id, f, now_msec)
			return
	assert(false, "Unknown friend id: %s" % friend_id)


# Called every frame by the lobby or search screen.
func tick(now_msec: int) -> void:
	if search != null and search.state == QuickPlaySearch.State.SEARCHING:
		search.tick(now_msec)
	if room == null or room.state != Room.State.OPEN:
		return
	room.expire_invites(now_msec)
	for seat in room.seats:
		if seat.kind == Seat.Kind.INVITED and now_msec - seat.invited_at_msec >= RESPONSE_DELAY_MSEC:
			match _behavior[seat.user_id]:
				Behavior.ACCEPT:
					room.respond_to_invite(seat.user_id, true, now_msec)
				Behavior.DECLINE:
					room.respond_to_invite(seat.user_id, false, now_msec)
				Behavior.IGNORE:
					pass  # never answers; the invite expires on its own
		elif room.network_mode.is_empty() and seat.kind == Seat.Kind.JOINED and not seat.ready and now_msec - seat.joined_at_msec >= READY_DELAY_MSEC:
			room.set_ready(seat.user_id, true)
