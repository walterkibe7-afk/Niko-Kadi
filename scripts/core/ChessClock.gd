class_name ChessClock
extends RefCounted

var remaining_ms: Array[int] = []
var retired: Array[bool] = []
var running_player := -1
var _started_at_ms := 0
var _paused := false


func _init(player_count: int, start_ms: int) -> void:
	assert(player_count >= 2 and player_count <= 4, "2 to 4 players supported")
	assert(start_ms > 0, "start_ms must be positive")
	for i in player_count:
		remaining_ms.append(start_ms)
		retired.append(false)


func retire(player: int) -> void:
	retired[player] = true


func start(player: int, now_ms: int) -> void:
	assert(running_player == -1, "clock is already running")
	assert(player >= 0 and player < remaining_ms.size(), "bad player index")
	assert(not retired[player], "a retired player cannot be on the clock")
	running_player = player
	_started_at_ms = now_ms
	_paused = false


# lag_credit_ms is the measured RTT of the player who just moved.
func stop(now_ms: int, lag_credit_ms: int) -> void:
	assert(running_player != -1, "clock is not running")
	assert(lag_credit_ms >= 0, "negative lag credit")

	if not _paused:
		var spent := now_ms - _started_at_ms - lag_credit_ms
		remaining_ms[running_player] -= maxi(spent, 0)

	running_player = -1
	_paused = false


func time_left(player: int, now_ms: int) -> int:
	if player == running_player and not _paused:
		return remaining_ms[player] - (now_ms - _started_at_ms)

	return remaining_ms[player]


func flagged_player(now_ms: int) -> int:
	for p in remaining_ms.size():
		if not retired[p] and time_left(p, now_ms) <= 0:
			return p
	return -1


func pause(now_ms: int) -> void:
	if running_player == -1 or _paused:
		return

	remaining_ms[running_player] -= maxi(now_ms - _started_at_ms, 0)
	_paused = true


func resume(now_ms: int) -> void:
	if running_player == -1 or not _paused:
		return

	_started_at_ms = now_ms
	_paused = false
