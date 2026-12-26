class_name MatchSetup
extends RefCounted

var mode_id: String
var player_count: int
var user_ids: Array[String] = []
var display_names: Array[String] = []
var is_bot: Array[bool] = []
var bot_difficulty: String = "hard"
var origin_mode: String = "solo"
var is_ranked: bool = false
var network_mode: String = ""
var room_code: String = ""
var host_address: String = ""


func _init(
	p_mode_id: String,
	p_user_ids: Array[String],
	p_display_names: Array[String],
	p_is_bot: Array[bool],
	p_bot_difficulty: String = "hard",
	p_origin_mode: String = "solo",
	p_is_ranked: bool = false
) -> void:
	assert(p_user_ids.size() == p_display_names.size() and p_user_ids.size() == p_is_bot.size(), "MatchSetup arrays must be the same length")
	assert(p_user_ids.size() >= 2, "A match needs at least 2 players")
	assert(not p_is_bot[0], "Player 0 must be the local human")
	mode_id = p_mode_id
	player_count = p_user_ids.size()
	user_ids = p_user_ids
	display_names = p_display_names
	is_bot = p_is_bot
	bot_difficulty = p_bot_difficulty
	origin_mode = p_origin_mode
	is_ranked = p_is_ranked or p_origin_mode == "ranked"


func is_network_host() -> bool:
	return network_mode == "lan_host" or network_mode == "online_host"


func duplicate_copy() -> MatchSetup:
	var ids: Array[String] = []
	var names: Array[String] = []
	var bots: Array[bool] = []
	ids.assign(user_ids)
	names.assign(display_names)
	bots.assign(is_bot)
	var copy = MatchSetup.new(mode_id, ids, names, bots, bot_difficulty, origin_mode, is_ranked)
	copy.network_mode = network_mode
	copy.room_code = room_code
	copy.host_address = host_address
	return copy
