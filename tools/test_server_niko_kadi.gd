extends SceneTree

# Plays real matches through a running server (PLAYER_COUNT=2) and checks when it lets you
# announce Niko Kadi: right after getting down to one card, and never once the others have moved.
# SERVER_URL picks the server, otherwise ws://localhost:8080.

const NetScript := preload("res://scripts/net/Net.gd")
const DEFAULT_URL := "ws://localhost:8080"
const MAX_MATCHES := 15
const TIME_LIMIT_MS := 90000

var _clients: Array[Dictionary] = []
var _url := DEFAULT_URL
var _started_ms := 0
var _too_late_checked := false
var _announced_checked := false


func _init() -> void:
	var env_url := OS.get_environment("SERVER_URL")
	if not env_url.is_empty():
		_url = env_url
	_started_ms = Time.get_ticks_msec()
	for i in MAX_MATCHES:
		if not _play_match(i):
			_close()
			quit(1)
			return
		_close()
		if _too_late_checked and _announced_checked:
			print("PASS: Niko Kadi timing on the server")
			quit(0)
			return
	printerr("FAIL: no match reached both situations")
	quit(1)


func _connect_client(uid: String) -> Dictionary:
	var net := NetScript.new()
	net.server_url = _url
	net.init(uid, uid)
	var c := {"net": net, "snaps": [], "errors": []}
	net.match_snapshot_received.connect(func(snap: Dictionary) -> void: c["snaps"].append(snap))
	net.network_error.connect(func(msg: String) -> void: c["errors"].append(msg))
	_clients.append(c)
	net.connect_online()
	return c


func _close() -> void:
	for c in _clients:
		c["net"].disconnect_all()
		c["net"].free()
	_clients.clear()
	OS.delay_msec(300)


func _wait(done: Callable) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 5000:
		for c in _clients:
			c["net"]._process(0.005)
		if done.call():
			return true
		OS.delay_msec(4)
	return false


# Sends one action and returns the server's error, or "" once both players have the new state.
func _send(c: Dictionary, action: String, payload: Dictionary) -> String:
	var counts := [_clients[0]["snaps"].size(), _clients[1]["snaps"].size()]
	var errors: int = c["errors"].size()
	c["net"].send_match_action(action, payload)
	var answered := _wait(func() -> bool:
		return c["errors"].size() > errors or (
			_clients[0]["snaps"].size() > counts[0] and _clients[1]["snaps"].size() > counts[1])
	)
	if not answered:
		return "no answer"
	if c["errors"].size() == errors:
		return ""
	var message := str(c["errors"].back())
	# A refused player is sent the current state again. Wait for it, so it is not mistaken for a move.
	var mine := _clients.find(c)
	_wait(func() -> bool: return c["snaps"].size() > counts[mine])
	return message


func _mirror(c: Dictionary) -> GameState:
	var game := GameState.new(ModeCatalog.create(ModeCatalog.CLASSIC, 2), 2)
	LanMatchHost.apply_snapshot_to_mirror(game, c["snaps"].back())
	return game


func _take_turn(c: Dictionary, game: GameState) -> String:
	if game.awaiting_suit_choice:
		return _send(c, "choose_suit", {"suit": game.hands[0][0].suit if not game.hands[0].is_empty() else 0, "declare": false})
	if game.awaiting_call:
		return _send(c, "choose_call", {"rank": 5, "suit": 0, "declare": false})
	for card in game.hands[0]:
		if game.can_play(card):
			return _send(c, "play_cards", {"cards": [{"rank": card.rank, "suit": card.suit}], "declare": false})
	if game.pending_jump_rank != 0:
		return _send(c, "accept_jump", {})
	return _send(c, "pick_up", {})


func _fail(message: String) -> bool:
	printerr("FAIL: " + message)
	return false


func _play_match(index: int) -> bool:
	_connect_client("timing_a%d" % index)
	_wait(func() -> bool: return _clients[0]["net"].is_client())
	_connect_client("timing_b%d" % index)
	if not _wait(func() -> bool: return not _clients[0]["snaps"].is_empty() and not _clients[1]["snaps"].is_empty()):
		return _fail("match did not start: %s %s" % [_clients[0]["errors"], _clients[1]["errors"]])

	for turn in 400:
		if Time.get_ticks_msec() - _started_ms > TIME_LIMIT_MS:
			return _fail("ran out of time")
		var states: Array[GameState] = [_mirror(_clients[0]), _mirror(_clients[1])]
		if states[0].winner != 0:
			return true
		for i in 2:
			if states[i].can_declare_late(0) and _too_late_checked and not _announced_checked:
				var error := _send(_clients[i], "declare_late", {})
				if not error.is_empty():
					return _fail("announcing right after playing was refused: " + error)
				if not _mirror(_clients[1 - i]).declared[1]:
					return _fail("the opponent was not told")
				print("PASS: announcing right after playing is accepted and the opponent is told")
				_announced_checked = true
				return true
		var mover := 0 if states[0].current_player == 0 else 1
		var game := states[mover]
		# One plain card, own turn, never announced: the opponent has moved, so it is too late.
		if (not _too_late_checked and game.hands[0].size() == 1 and game.hands[0][0].is_plain()
				and not game.declared[0] and not game.kadi_blocked[0] and not game.awaiting_answer):
			for action in ["declare_late", "declare_now"]:
				var error := _send(_clients[mover], action, {})
				if error.is_empty():
					return _fail("%s was accepted on the turn the last card is played" % action)
				print("PASS: %s on the last card's turn is refused (%s)" % [action, error])
			_too_late_checked = true
		var play_error := _take_turn(_clients[mover], _mirror(_clients[mover]))
		if not play_error.is_empty():
			return _fail("a legal move was refused: " + play_error)
	return true
