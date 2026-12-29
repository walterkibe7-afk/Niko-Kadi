class_name PlayerProgress
extends Node

signal profile_changed
signal coins_changed(new_balance: int)
signal onboarding_changed(completed: bool)
signal cosmetics_changed
signal pass_changed

const SAVE_PATH := "user://kadi_player_progress.cfg"
const XP_PER_TIER := 100
const WIN_COINS_REWARD := 50
const LOSS_COINS_REWARD := 15
const WIN_XP_REWARD := 45
const LOSS_XP_REWARD := 20
# Three small goals that start again every day. One of them needs a real opponent.
const DAILY_GOALS := [
	{"id": "play", "title": "Play 2 matches", "target": 2, "coins": 40},
	{"id": "people", "title": "Play 1 match against people", "target": 1, "coins": 75},
	{"id": "win", "title": "Win a match", "target": 1, "coins": 50},
]

var player_name: String = "Player"
var avatar_id: String = "ace"
var onboarding_completed: bool = false
var tutorial_completed: bool = false
var coins: int = 250
var season_xp: int = 0
var season_level: int = 1
var claimed_pass_tiers: PackedInt32Array = PackedInt32Array()
var premium_pass_active: bool = false

var matches_played: int = 0
var matches_won: int = 0
var rank_points: int = 0
var ranked_matches: int = 0
var ranked_wins: int = 0
var current_win_streak: int = 0
var best_win_streak: int = 0

var selected_deck_id: String = "niko_kadi_classic"
var selected_arena_id: String = "emerald_lounge"
var selected_frame_id: String = "classic_ink"
var selected_effect_id: String = "parchment_glow"
var unlocked_deck_ids: PackedStringArray = PackedStringArray(["niko_kadi_classic"])
var unlocked_arena_ids: PackedStringArray = PackedStringArray(["emerald_lounge"])
var unlocked_frame_ids: PackedStringArray = PackedStringArray(["classic_ink"])
var unlocked_effect_ids: PackedStringArray = PackedStringArray(["parchment_glow"])

var daily_streak_day: int = 0
var last_daily_claim_date: String = ""
var goals_date: String = ""
var goal_counts: Dictionary = {}
var goals_claimed: PackedStringArray = PackedStringArray()

var music_volume: int = 70
var sfx_volume: int = 85
var graphics_quality: String = "High"
var language_name: String = "English"
var tap_to_play: bool = true
var highlight_kadi_reminder: bool = true
var match_tips: bool = true
var seen_tips: PackedStringArray = PackedStringArray()


func _ready() -> void:
	load_progress()
	var audio := get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("apply_volumes"):
		audio.apply_volumes(music_volume, sfx_volume)


func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	player_name = str(cfg.get_value("profile", "player_name", "Player"))
	avatar_id = str(cfg.get_value("profile", "avatar_id", "ace"))
	onboarding_completed = bool(cfg.get_value("onboarding", "welcome_completed", false))
	tutorial_completed = bool(cfg.get_value("onboarding", "tutorial_completed", false))
	coins = int(cfg.get_value("economy", "coins", 250))
	daily_streak_day = int(cfg.get_value("economy", "daily_streak_day", 0))
	last_daily_claim_date = str(cfg.get_value("economy", "last_daily_claim_date", ""))
	goals_date = str(cfg.get_value("goals", "date", ""))
	goal_counts = cfg.get_value("goals", "counts", {})
	goals_claimed = cfg.get_value("goals", "claimed", PackedStringArray())
	season_xp = int(cfg.get_value("pass", "season_xp", 0))
	season_level = int(cfg.get_value("pass", "season_level", 1))
	claimed_pass_tiers = cfg.get_value("pass", "claimed_tiers", PackedInt32Array())
	premium_pass_active = bool(cfg.get_value("pass", "premium_active", false))

	matches_played = int(cfg.get_value("stats", "matches_played", 0))
	matches_won = int(cfg.get_value("stats", "matches_won", 0))
	rank_points = int(cfg.get_value("ranked", "rank_points", 0))
	ranked_matches = int(cfg.get_value("ranked", "ranked_matches", 0))
	ranked_wins = int(cfg.get_value("ranked", "ranked_wins", 0))
	current_win_streak = int(cfg.get_value("ranked", "current_streak", 0))
	best_win_streak = int(cfg.get_value("ranked", "best_streak", 0))

	selected_deck_id = CosmeticsCatalog.normalize_deck_id(str(cfg.get_value("cosmetics", "selected_deck_id", "niko_kadi_classic")))
	selected_arena_id = str(cfg.get_value("cosmetics", "selected_arena_id", "emerald_lounge"))
	selected_frame_id = str(cfg.get_value("cosmetics", "selected_frame_id", "classic_ink"))
	selected_effect_id = str(cfg.get_value("cosmetics", "selected_effect_id", "parchment_glow"))
	unlocked_deck_ids = _migrate_unlocked_decks(cfg.get_value("cosmetics", "unlocked_deck_ids", PackedStringArray(["niko_kadi_classic"])))
	unlocked_arena_ids = cfg.get_value("cosmetics", "unlocked_arena_ids", PackedStringArray(["emerald_lounge"]))
	unlocked_frame_ids = _ensure_default(cfg.get_value("cosmetics", "unlocked_frame_ids", PackedStringArray(["classic_ink"])), "classic_ink")
	unlocked_effect_ids = _ensure_default(cfg.get_value("cosmetics", "unlocked_effect_ids", PackedStringArray(["parchment_glow"])), "parchment_glow")

	music_volume = int(cfg.get_value("settings", "music_volume", 70))
	sfx_volume = int(cfg.get_value("settings", "sfx_volume", 85))
	graphics_quality = str(cfg.get_value("settings", "graphics_quality", "High"))
	language_name = str(cfg.get_value("settings", "language_name", "English"))
	tap_to_play = bool(cfg.get_value("settings", "tap_to_play", true))
	highlight_kadi_reminder = bool(cfg.get_value("settings", "highlight_kadi_reminder", true))
	match_tips = bool(cfg.get_value("settings", "match_tips", true))
	seen_tips = cfg.get_value("onboarding", "seen_tips", PackedStringArray())
	if not bool(cfg.get_value("meta", "ranked_zero_default_applied", false)):
		rank_points = 0
		ranked_matches = 0
		ranked_wins = 0
		current_win_streak = 0
		best_win_streak = 0
		save_progress()


func _ensure_default(raw_ids, default_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	if typeof(raw_ids) == TYPE_PACKED_STRING_ARRAY or typeof(raw_ids) == TYPE_ARRAY:
		for item in raw_ids:
			var s := str(item)
			if not (s in out):
				out.append(s)
	if not (default_id in out):
		out.append(default_id)
	return out


func _migrate_unlocked_decks(raw_ids) -> PackedStringArray:
	var migrated := PackedStringArray()
	var raw_type := typeof(raw_ids)
	if raw_type == TYPE_PACKED_STRING_ARRAY or raw_type == TYPE_ARRAY:
		for saved_id in raw_ids:
			var deck_id := CosmeticsCatalog.normalize_deck_id(str(saved_id))
			if not (deck_id in migrated):
				migrated.append(deck_id)
	if not (CosmeticsCatalog.DEFAULT_DECK_ID in migrated):
		migrated.append(CosmeticsCatalog.DEFAULT_DECK_ID)
	return migrated


func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "player_name", player_name)
	cfg.set_value("profile", "avatar_id", avatar_id)
	cfg.set_value("onboarding", "welcome_completed", onboarding_completed)
	cfg.set_value("onboarding", "tutorial_completed", tutorial_completed)
	cfg.set_value("economy", "coins", coins)
	cfg.set_value("economy", "daily_streak_day", daily_streak_day)
	cfg.set_value("economy", "last_daily_claim_date", last_daily_claim_date)
	cfg.set_value("goals", "date", goals_date)
	cfg.set_value("goals", "counts", goal_counts)
	cfg.set_value("goals", "claimed", goals_claimed)
	cfg.set_value("pass", "season_xp", season_xp)
	cfg.set_value("pass", "season_level", season_level)
	cfg.set_value("pass", "claimed_tiers", claimed_pass_tiers)
	cfg.set_value("pass", "premium_active", premium_pass_active)
	cfg.set_value("stats", "matches_played", matches_played)
	cfg.set_value("stats", "matches_won", matches_won)
	cfg.set_value("ranked", "rank_points", rank_points)
	cfg.set_value("ranked", "ranked_matches", ranked_matches)
	cfg.set_value("ranked", "ranked_wins", ranked_wins)
	cfg.set_value("ranked", "current_streak", current_win_streak)
	cfg.set_value("ranked", "best_streak", best_win_streak)
	cfg.set_value("meta", "ranked_zero_default_applied", true)
	cfg.set_value("cosmetics", "selected_deck_id", selected_deck_id)
	cfg.set_value("cosmetics", "selected_arena_id", selected_arena_id)
	cfg.set_value("cosmetics", "selected_frame_id", selected_frame_id)
	cfg.set_value("cosmetics", "selected_effect_id", selected_effect_id)
	cfg.set_value("cosmetics", "unlocked_deck_ids", unlocked_deck_ids)
	cfg.set_value("cosmetics", "unlocked_arena_ids", unlocked_arena_ids)
	cfg.set_value("cosmetics", "unlocked_frame_ids", unlocked_frame_ids)
	cfg.set_value("cosmetics", "unlocked_effect_ids", unlocked_effect_ids)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "sfx_volume", sfx_volume)
	cfg.set_value("settings", "graphics_quality", graphics_quality)
	cfg.set_value("settings", "language_name", language_name)
	cfg.set_value("settings", "tap_to_play", tap_to_play)
	cfg.set_value("settings", "highlight_kadi_reminder", highlight_kadi_reminder)
	cfg.set_value("settings", "match_tips", match_tips)
	cfg.set_value("onboarding", "seen_tips", seen_tips)
	cfg.save(SAVE_PATH)


func set_player_name(new_name: String) -> void:
	var trimmed := new_name.strip_edges()
	if trimmed.is_empty():
		return
	player_name = trimmed
	save_progress()
	profile_changed.emit()


func set_avatar_id(new_id: String) -> void:
	avatar_id = new_id
	save_progress()
	profile_changed.emit()


# A stray tap used to finish sign-up without a name. Those players are asked once more; their
# progress stays.
func needs_welcome() -> bool:
	return not onboarding_completed or not is_real_name(player_name)


static func is_real_name(text: String) -> bool:
	var trimmed := text.strip_edges()
	return not trimmed.is_empty() and trimmed.to_lower() != "player"


func complete_welcome(chosen_name: String) -> void:
	var trimmed := chosen_name.strip_edges()
	if not trimmed.is_empty():
		player_name = trimmed
	onboarding_completed = true
	save_progress()
	onboarding_changed.emit(true)
	profile_changed.emit()


func add_coins(amount: int) -> void:
	if amount == 0:
		return
	coins = maxi(0, coins + amount)
	save_progress()
	coins_changed.emit(coins)


func can_claim_daily_reward() -> bool:
	var today := Time.get_date_string_from_system()
	return last_daily_claim_date != today


func next_daily_reward_coins() -> int:
	var day := (daily_streak_day % 7) + 1
	return 75 + day * 25


func claim_daily_reward() -> bool:
	if not can_claim_daily_reward():
		return false
	var reward := next_daily_reward_coins()
	daily_streak_day = (daily_streak_day % 7) + 1
	last_daily_claim_date = Time.get_date_string_from_system()
	coins += reward
	save_progress()
	coins_changed.emit(coins)
	profile_changed.emit()
	return true


func _start_goal_day() -> void:
	var today := Time.get_date_string_from_system()
	if goals_date == today:
		return
	goals_date = today
	goal_counts = {}
	goals_claimed = PackedStringArray()


func daily_goals() -> Array[Dictionary]:
	_start_goal_day()
	var out: Array[Dictionary] = []
	for goal in DAILY_GOALS:
		var id := str(goal["id"])
		var row: Dictionary = goal.duplicate()
		row["done"] = mini(int(goal_counts.get(id, 0)), int(goal["target"]))
		row["claimed"] = id in goals_claimed
		row["claimable"] = int(row["done"]) >= int(goal["target"]) and not bool(row["claimed"])
		out.append(row)
	return out


func record_goal_match(player_won: bool, against_people: bool) -> void:
	_start_goal_day()
	goal_counts["play"] = int(goal_counts.get("play", 0)) + 1
	if against_people:
		goal_counts["people"] = int(goal_counts.get("people", 0)) + 1
	if player_won:
		goal_counts["win"] = int(goal_counts.get("win", 0)) + 1
	save_progress()
	profile_changed.emit()


func claim_daily_goal(goal_id: String) -> bool:
	for goal in daily_goals():
		if str(goal["id"]) == goal_id and bool(goal["claimable"]):
			goals_claimed.append(goal_id)
			add_coins(int(goal["coins"]))
			return true
	return false


func mark_tip_seen(tip_id: String) -> void:
	if tip_id in seen_tips:
		return
	seen_tips.append(tip_id)
	save_progress()


func add_season_xp(amount: int) -> void:
	if amount <= 0:
		return
	season_xp += amount
	season_level = 1 + int(season_xp / XP_PER_TIER)
	save_progress()
	pass_changed.emit()
	profile_changed.emit()


func _record_general_match(player_won: bool, coins_reward: int, xp_reward: int) -> void:
	matches_played += 1
	if player_won:
		matches_won += 1
	coins += coins_reward
	season_xp += xp_reward
	season_level = 1 + int(season_xp / XP_PER_TIER)


func _update_ranked_streak(player_won: bool) -> void:
	if player_won:
		current_win_streak += 1
		best_win_streak = maxi(best_win_streak, current_win_streak)
	else:
		current_win_streak = 0


func _reward_amount(result: Dictionary, keys: Array, explicit_amount: int, fallback: int) -> int:
	if explicit_amount >= 0:
		return explicit_amount
	for key in keys:
		if result.has(key):
			return int(result[key])
	return fallback


func _save_progress_signals() -> void:
	save_progress()
	coins_changed.emit(coins)
	pass_changed.emit()
	profile_changed.emit()


func record_match_result(player_won: bool, coins_reward: int = -1, xp_reward: int = -1) -> Dictionary:
	var coins_amount := coins_reward if coins_reward >= 0 else (WIN_COINS_REWARD if player_won else LOSS_COINS_REWARD)
	var xp_amount := xp_reward if xp_reward >= 0 else (WIN_XP_REWARD if player_won else LOSS_XP_REWARD)
	_record_general_match(player_won, coins_amount, xp_amount)
	_save_progress_signals()
	return {"coins": coins_amount, "xp": xp_amount}


func record_ranked_result(player_won: bool, coins_reward: int = -1, xp_reward: int = -1) -> void:
	ranked_matches += 1
	if player_won:
		ranked_wins += 1
		rank_points += 28
	else:
		rank_points = maxi(0, rank_points - 14)
	_update_ranked_streak(player_won)
	record_match_result(player_won, coins_reward, xp_reward)


func apply_server_ranked_result(result_or_new_rp, player_won: bool, coins_reward: int = -1, xp_reward: int = -1) -> void:
	var result: Dictionary = {}
	var new_rp := rank_points
	if typeof(result_or_new_rp) == TYPE_DICTIONARY:
		result = result_or_new_rp
		new_rp = int(result.get("new_rp", rank_points))
	else:
		new_rp = int(result_or_new_rp)
	var coins_amount := _reward_amount(
		result,
		["coins", "coins_reward", "coin_reward", "coins_earned"],
		coins_reward,
		WIN_COINS_REWARD if player_won else LOSS_COINS_REWARD
	)
	var xp_amount := _reward_amount(
		result,
		["xp", "xp_reward", "xp_earned"],
		xp_reward,
		WIN_XP_REWARD if player_won else LOSS_XP_REWARD
	)
	rank_points = maxi(0, new_rp)
	ranked_matches += 1
	if player_won:
		ranked_wins += 1
	_update_ranked_streak(player_won)
	_record_general_match(player_won, coins_amount, xp_amount)
	_save_progress_signals()


func is_deck_unlocked(deck_id: String) -> bool:
	return deck_id in unlocked_deck_ids


func is_arena_unlocked(arena_id: String) -> bool:
	return arena_id in unlocked_arena_ids


func is_frame_unlocked(frame_id: String) -> bool:
	return frame_id in unlocked_frame_ids


func is_effect_unlocked(effect_id: String) -> bool:
	return effect_id in unlocked_effect_ids


func unlock_and_select_deck(deck: DeckSkinData) -> bool:
	if is_deck_unlocked(deck.id):
		selected_deck_id = deck.id
		save_progress()
		cosmetics_changed.emit()
		profile_changed.emit()
		return true
	if coins < deck.unlock_cost:
		return false
	coins -= deck.unlock_cost
	unlocked_deck_ids.append(deck.id)
	selected_deck_id = deck.id
	save_progress()
	coins_changed.emit(coins)
	cosmetics_changed.emit()
	profile_changed.emit()
	return true


func unlock_and_select_arena(arena: ArenaThemeData) -> bool:
	if is_arena_unlocked(arena.id):
		selected_arena_id = arena.id
		save_progress()
		cosmetics_changed.emit()
		profile_changed.emit()
		return true
	if coins < arena.unlock_cost:
		return false
	coins -= arena.unlock_cost
	unlocked_arena_ids.append(arena.id)
	selected_arena_id = arena.id
	save_progress()
	coins_changed.emit(coins)
	cosmetics_changed.emit()
	profile_changed.emit()
	return true


func unlock_and_select_frame(frame: Dictionary) -> bool:
	var fid := str(frame["id"])
	var cost := int(frame["unlock_cost"])
	if is_frame_unlocked(fid):
		selected_frame_id = fid
		save_progress()
		cosmetics_changed.emit()
		profile_changed.emit()
		return true
	if coins < cost:
		return false
	coins -= cost
	unlocked_frame_ids.append(fid)
	selected_frame_id = fid
	save_progress()
	coins_changed.emit(coins)
	cosmetics_changed.emit()
	profile_changed.emit()
	return true


func unlock_and_select_effect(effect: Dictionary) -> bool:
	var eid := str(effect["id"])
	var cost := int(effect["unlock_cost"])
	if is_effect_unlocked(eid):
		selected_effect_id = eid
		save_progress()
		cosmetics_changed.emit()
		profile_changed.emit()
		return true
	if coins < cost:
		return false
	coins -= cost
	unlocked_effect_ids.append(eid)
	selected_effect_id = eid
	save_progress()
	coins_changed.emit(coins)
	cosmetics_changed.emit()
	profile_changed.emit()
	return true


func is_tier_claimed(tier: int) -> bool:
	return tier in claimed_pass_tiers


func can_claim_tier(tier: int) -> bool:
	return season_level >= tier and not is_tier_claimed(tier)


func claim_pass_tier(tier: int, reward_coins: int) -> bool:
	if not can_claim_tier(tier):
		return false
	claimed_pass_tiers.append(tier)
	coins += reward_coins
	save_progress()
	coins_changed.emit(coins)
	pass_changed.emit()
	return true


func reset_session() -> void:
	onboarding_completed = false
	tutorial_completed = false
	save_progress()
	onboarding_changed.emit(false)
