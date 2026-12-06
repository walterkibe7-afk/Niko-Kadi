class_name ModeCatalog
extends RefCounted

const CLASSIC := "classic"


static func ids() -> Array[String]:
	var result: Array[String] = [CLASSIC]
	return result


static func display_name(mode_id: String) -> String:
	match mode_id:
		CLASSIC:
			return "Classic"
		_:
			assert(false, "Unknown mode id: %s" % mode_id)
			return ""


static func min_players(mode_id: String) -> int:
	assert(mode_id == CLASSIC, "Unknown mode id: %s" % mode_id)
	return 2


static func max_players(mode_id: String) -> int:
	assert(mode_id == CLASSIC, "Unknown mode id: %s" % mode_id)
	return 4


# How many seats a quick-play room has. Each mode decides.
static func quick_play_players(mode_id: String) -> int:
	assert(mode_id == CLASSIC, "Unknown mode id: %s" % mode_id)
	return 2


static func create(mode_id: String, player_count: int) -> GameMode:
	assert(player_count >= min_players(mode_id) and player_count <= max_players(mode_id), "Player count out of range for mode")
	match mode_id:
		CLASSIC:
			var mode := ClassicMode.new()
			if player_count >= 3:
				mode.rules.call_scope = RuleSet.CallScope.ALL_PLAYERS
			return mode
		_:
			assert(false, "Unknown mode id: %s" % mode_id)
			return null
