class_name ServerRankedRatings
extends RefCounted

const DEFAULT_PATH := "user://ranked_ratings.json"
const DEFAULT_RP := 0
const WIN_DELTA := 28
const LOSS_DELTA := -14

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


func apply_result(match_id: String, winner_device_id: String, loser_device_id: String) -> Dictionary:
	if match_id.is_empty() or winner_device_id.is_empty() or loser_device_id.is_empty():
		return {"applied": false, "duplicate": false, "changes": {}, "error": "invalid_argument"}
	if _applied_matches.has(match_id):
		var applied: Dictionary = _applied_matches[match_id]
		var stored_changes: Dictionary = applied.get("changes", {})
		return {
			"applied": false,
			"duplicate": true,
			"changes": stored_changes.duplicate(true)
		}

	var winner_before := get_rp(winner_device_id)
	var changes: Dictionary = {}
	if winner_device_id == loser_device_id:
		var combined_after := maxi(0, winner_before + WIN_DELTA + LOSS_DELTA)
		_ratings[winner_device_id] = combined_after
		changes[winner_device_id] = {
			"rp_delta": combined_after - winner_before,
			"new_rp": combined_after
		}
	else:
		var loser_before := get_rp(loser_device_id)
		var winner_after := winner_before + WIN_DELTA
		var loser_after := maxi(0, loser_before + LOSS_DELTA)
		_ratings[winner_device_id] = winner_after
		_ratings[loser_device_id] = loser_after
		changes[winner_device_id] = {
			"rp_delta": winner_after - winner_before,
			"new_rp": winner_after
		}
		changes[loser_device_id] = {
			"rp_delta": loser_after - loser_before,
			"new_rp": loser_after
		}

	_applied_matches[match_id] = {
		"winner_device_id": winner_device_id,
		"loser_device_id": loser_device_id,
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
