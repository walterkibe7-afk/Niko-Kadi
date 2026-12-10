class_name Room
extends RefCounted

signal changed

enum State { OPEN, IN_GAME, CLOSED }

const INVITE_TTL_MSEC := 60_000

var mode_id: String
var host_id: String
var state: State = State.OPEN
var seats: Array[Seat] = []
var is_quick_play: bool = false
var room_code: String = ""
var host_address: String = ""
var network_mode: String = ""


func _init(p_host_id: String, p_host_name: String, p_mode_id: String, p_player_count: int) -> void:
	assert(p_player_count >= ModeCatalog.min_players(p_mode_id) and p_player_count <= ModeCatalog.max_players(p_mode_id), "Player count out of range for mode")
	mode_id = p_mode_id
	host_id = p_host_id
	for i in p_player_count:
		seats.append(Seat.new())
	seats[0].kind = Seat.Kind.HOST
	seats[0].user_id = p_host_id
	seats[0].display_name = p_host_name
	seats[0].ready = true


static func quick_play(p_host_id: String, p_host_name: String, p_mode_id: String, p_player_count: int = -1) -> Room:
	var quick_player_count := p_player_count if p_player_count > 0 else ModeCatalog.quick_play_players(p_mode_id)
	var r := Room.new(p_host_id, p_host_name, p_mode_id, quick_player_count)
	r.is_quick_play = true
	return r


# A stranger found by matchmaking takes the first empty seat, already ready.
func join_quick(user_id: String, display_name: String, now_msec: int) -> void:
	assert(is_quick_play, "Only quick-play rooms take strangers")
	assert(state == State.OPEN, "Room is not open")
	assert(seat_of(user_id) == -1, "Already in this room")
	var index := _first_empty_seat()
	assert(index != -1, "Room is full")
	var seat := seats[index]
	seat.kind = Seat.Kind.JOINED
	seat.user_id = user_id
	seat.display_name = display_name
	seat.ready = true
	seat.joined_at_msec = now_msec
	changed.emit()


# --- queries ---

func player_count() -> int:
	return seats.size()


func seat_of(user_id: String) -> int:
	for i in seats.size():
		if seats[i].kind != Seat.Kind.EMPTY and seats[i].user_id == user_id:
			return i
	return -1


func human_count() -> int:
	var n := 0
	for s in seats:
		if s.is_human():
			n += 1
	return n


func has_empty_seat() -> bool:
	return _first_empty_seat() != -1


# "" means the room can start. Otherwise the reason it cannot.
func start_blocker() -> String:
	if state != State.OPEN:
		return "Room is not open"
	for s in seats:
		if s.kind == Seat.Kind.INVITED:
			return "Waiting for invited players to answer"
	for s in seats:
		if s.kind == Seat.Kind.EMPTY:
			return "Empty seats: invite a friend or add a bot"
	for s in seats:
		if not s.ready:
			return "Waiting for players to ready up"
	if human_count() > 1 and network_mode.is_empty() and not RoomService.ONLINE_PLAY_AVAILABLE:
		return "Online play is not available yet"
	return ""


# --- host actions ---

func configure(by: String, new_mode_id: String, new_count: int) -> void:
	assert(not is_quick_play, "Quick-play rooms have no host controls")
	_assert_host_edit(by)
	assert(new_count >= ModeCatalog.min_players(new_mode_id) and new_count <= ModeCatalog.max_players(new_mode_id), "Player count out of range for mode")
	for i in range(new_count, seats.size()):
		assert(seats[i].kind == Seat.Kind.EMPTY, "Seats being removed must be empty")
	while seats.size() > new_count:
		seats.pop_back()
	while seats.size() < new_count:
		seats.append(Seat.new())
	mode_id = new_mode_id
	_reset_guest_ready()  # the rules changed, so guests must confirm again
	changed.emit()


func invite(by: String, friend: Friend, now_msec: int) -> void:
	assert(not is_quick_play, "Quick-play rooms have no host controls")
	_assert_host_edit(by)
	assert(friend.presence == Friend.Presence.ONLINE, "Only online friends can be invited")
	assert(seat_of(friend.user_id) == -1, "Friend is already in this room or invited")
	var index := _first_empty_seat()
	assert(index != -1, "No empty seat to invite into")
	var seat := seats[index]
	seat.kind = Seat.Kind.INVITED
	seat.user_id = friend.user_id
	seat.display_name = friend.display_name
	seat.ready = false
	seat.invited_at_msec = now_msec
	changed.emit()


# Host cancels an invite or removes a joined guest.
func remove_guest(by: String, user_id: String) -> void:
	_assert_host_edit(by)
	var index := seat_of(user_id)
	assert(index != -1, "Not in this room")
	assert(seats[index].kind == Seat.Kind.INVITED or seats[index].kind == Seat.Kind.JOINED, "Not a guest of this room")
	seats[index].clear()
	changed.emit()


func add_bot(by: String, index: int) -> void:
	assert(not is_quick_play, "Quick-play rooms have no host controls")
	_assert_host_edit(by)
	_make_bot(index)
	changed.emit()


func remove_bot(by: String, index: int) -> void:
	assert(not is_quick_play, "Quick-play rooms have no host controls")
	_assert_host_edit(by)
	assert(index >= 0 and index < seats.size() and seats[index].kind == Seat.Kind.BOT, "Not a bot seat")
	seats[index].clear()
	changed.emit()


func fill_empty_with_bots(by: String) -> void:
	_assert_host_edit(by)
	for i in seats.size():
		if seats[i].kind == Seat.Kind.EMPTY:
			_make_bot(i)
	changed.emit()


# Host starts the match. The host is rotated to game player index 0 and the turn order is kept.
func start(by: String) -> MatchSetup:
	_assert_host_edit(by)
	var blocker := start_blocker()
	assert(blocker == "", "Room cannot start: %s" % blocker)
	state = State.IN_GAME
	var host_index := seat_of(host_id)
	var ids: Array[String] = []
	var names: Array[String] = []
	var bots: Array[bool] = []
	for i in seats.size():
		var seat := seats[(host_index + i) % seats.size()]
		ids.append(seat.user_id)
		names.append(seat.display_name)
		bots.append(seat.kind == Seat.Kind.BOT)
	changed.emit()
	return MatchSetup.new(mode_id, ids, names, bots)


# Back to the lobby after a match (rematch). Guests must ready up again.
func finish_match() -> void:
	assert(state == State.IN_GAME, "No match in progress")
	state = State.OPEN
	_reset_guest_ready()
	changed.emit()


# --- guest actions ---

func respond_to_invite(user_id: String, accept: bool, now_msec: int) -> void:
	assert(state == State.OPEN, "Room is not open")
	var index := seat_of(user_id)
	assert(index != -1 and seats[index].kind == Seat.Kind.INVITED, "No pending invite for this user")
	var seat := seats[index]
	if accept:
		seat.kind = Seat.Kind.JOINED
		seat.ready = false
		seat.joined_at_msec = now_msec
	else:
		seat.clear()
	changed.emit()


func set_ready(user_id: String, value: bool) -> void:
	assert(state == State.OPEN, "Room is not open")
	var index := seat_of(user_id)
	assert(index != -1 and seats[index].kind == Seat.Kind.JOINED, "Only joined guests can ready up")
	seats[index].ready = value
	changed.emit()


# Anyone in the room can leave. If the host leaves, the next joined player becomes host,
# or the room closes if nobody is left.
func leave(user_id: String) -> void:
	assert(state == State.OPEN, "Only an open room can be left")
	var index := seat_of(user_id)
	assert(index != -1, "User is not in this room")
	var was_host := user_id == host_id
	seats[index].clear()
	if was_host:
		_transfer_host_or_close()
	changed.emit()


func expire_invites(now_msec: int) -> void:
	var any := false
	for s in seats:
		if s.kind == Seat.Kind.INVITED and now_msec - s.invited_at_msec >= INVITE_TTL_MSEC:
			s.clear()
			any = true
	if any:
		changed.emit()


# --- internals ---

func _first_empty_seat() -> int:
	for i in seats.size():
		if seats[i].kind == Seat.Kind.EMPTY:
			return i
	return -1


func _assert_host_edit(by: String) -> void:
	assert(state == State.OPEN, "Room is not open")
	assert(by == host_id, "Only the host can do this")


func _reset_guest_ready() -> void:
	for s in seats:
		if s.kind == Seat.Kind.JOINED:
			s.ready = false


func _make_bot(index: int) -> void:
	assert(index >= 0 and index < seats.size() and seats[index].kind == Seat.Kind.EMPTY, "A bot needs an empty seat")
	var seat := seats[index]
	seat.kind = Seat.Kind.BOT
	seat.user_id = "bot_%d" % index
	seat.display_name = "Bot %d" % index
	seat.ready = true


func _transfer_host_or_close() -> void:
	for s in seats:
		if s.kind == Seat.Kind.JOINED:
			s.kind = Seat.Kind.HOST
			s.ready = true
			host_id = s.user_id
			for other in seats:
				if other.kind == Seat.Kind.INVITED:
					other.clear()  # those invites were sent by the old host
			return
	state = State.CLOSED


func apply_dict(d: Dictionary) -> void:
	mode_id = d.get("mode_id", mode_id)
	host_id = d.get("host_id", host_id)
	state = d.get("state", state)
	is_quick_play = d.get("is_quick_play", is_quick_play)
	room_code = d.get("room_code", room_code)
	host_address = d.get("host_address", host_address)
	network_mode = d.get("network_mode", network_mode)
	
	var new_seats: Array = d.get("seats", [])
	if new_seats.size() > 0:
		seats.clear()
		for s_dict in new_seats:
			var s = Seat.new()
			s.kind = s_dict.get("kind", Seat.Kind.EMPTY)
			s.user_id = s_dict.get("user_id", "")
			s.display_name = s_dict.get("display_name", "")
			s.ready = s_dict.get("ready", false)
			s.joined_at_msec = s_dict.get("joined_at_msec", 0)
			s.invited_at_msec = s_dict.get("invited_at_msec", 0)
			seats.append(s)
	changed.emit()
