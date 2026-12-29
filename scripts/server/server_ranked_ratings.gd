class_name ServerRankedRatings
extends RefCounted

const DEFAULT_PATH := "user://ranked_ratings.json"
const DEFAULT_RP := 0
const WIN_DELTA := 28
const LOSS_DELTA := -14
const EXTRA_WIN_PER_PLAYER := 14

var path: String = DEFAULT_PATH
var _ratings: Dictionary = {}  # device_id -> rp
var _applied_matches: Dictionary = {}  # match_id -> applied result record


func _init(p_path: String = DEFAULT_PATH) -> void:
	path = p_path
	load_ratings()


func load_ratings() -> void:
	_ratings.clear()
	_applied_matches.clear()
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var ratings_data = parsed.get("ratings", {})
	if ratings_data is Dictionary:
		for key in ratings_data:
			var device_id := str(key)
			if device_id.is_empty():
				continue
			_ratings[device_id] = maxi(0, int(ratings_data[key]))
	var applied_data = parsed.get("applied_matches", {})
	if applied_data is Dictionary:
		_applied_matches = applied_data.duplicate(true)
	if not bool(parsed.get("zero_default_applied", false)):
		_ratings.clear()
		_applied_matches.clear()
		_save_ratings()


func get_rp(device_id: String) -> int:
	return int(_ratings.get(device_id, DEFAULT_RP))


func has_applied(match_id: String) -> bool:
	return _applied_matches.has(match_id)


# Beating more people pays more: +28 with 2 players, +42 with 3, +56 with 4.
static func win_delta(player_count: int) -> int:
	return WIN_DELTA + EXTRA_WIN_PER_PLAYER * (player_count - 2)


func apply_result(match_id: String, winner_device_id: String, loser_device_id: String) -> Dictionary:
	return apply_table_result(match_id, winner_device_id, [loser_device_id] as Array[String])


# One winner, everyone else at the table loses. Points never go below zero.
func apply_table_result(match_id: String, winner_device_id: String, loser_device_ids: Array[String]) -> Dictionary:
	if match_id.is_empty() or winner_device_id.is_empty() or loser_device_ids.is_empty() or loser_device_ids.has(""):
		return {"applied": false, "duplicate": false, "changes": {}, "error": "invalid_argument"}
	if _applied_matches.has(match_id):
		var applied: Dictionary = _applied_matches[match_id]
		var stored_changes: Dictionary = applied.get("changes", {})
		return {
			"applied": false,
			"duplicate": true,
			"changes": stored_changes.duplicate(true)
		}

	# Summed per device first: two seats can belong to the same phone
	var deltas: Dictionary = {winner_device_id: win_delta(loser_device_ids.size() + 1)}
	for device_id in loser_device_ids:
		deltas[device_id] = int(deltas.get(device_id, 0)) + LOSS_DELTA

	var changes: Dictionary = {}
	for device_id in deltas:
		var before := get_rp(device_id)
		var after := maxi(0, before + int(deltas[device_id]))
		_ratings[device_id] = after
		changes[device_id] = {"rp_delta": after - before, "new_rp": after}

	_applied_matches[match_id] = {
		"winner_device_id": winner_device_id,
		"loser_device_ids": loser_device_ids.duplicate(),
		"changes": changes
	}
	_save_ratings()
	return {"applied": true, "duplicate": false, "changes": changes}


func _save_ratings() -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Failed to save ranked ratings to %s" % path)
		return false
	file.store_string(JSON.stringify({
		"ratings": _ratings,
		"applied_matches": _applied_matches,
		"zero_default_applied": true
	}, "\t"))
	file.close()
	return true
