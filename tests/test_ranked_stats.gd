extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fresh := PlayerProgress.new()
	assert(fresh.rank_points == 0, "New player starts at 0 ranked points")
	fresh.free()

	var prog := root.get_node("Progression")
	var saved := {
		"current_win_streak": prog.current_win_streak,
		"best_win_streak": prog.best_win_streak,
		"ranked_matches": prog.ranked_matches,
		"ranked_wins": prog.ranked_wins,
		"rank_points": prog.rank_points,
		"matches_played": prog.matches_played,
		"matches_won": prog.matches_won,
		"coins": prog.coins,
		"season_xp": prog.season_xp,
		"season_level": prog.season_level,
	}
	prog.current_win_streak = 3
	prog.best_win_streak = 7
	prog.ranked_matches = 9
	prog.ranked_wins = 5
	prog.rank_points = 1234
	prog.matches_played = 10
	prog.matches_won = 4
	prog.coins = 100
	prog.season_xp = 0
	prog.season_level = 1

	prog.record_match_result(true)

	assert(prog.current_win_streak == 3, "Casual win must not change ranked current streak")
	assert(prog.best_win_streak == 7, "Casual win must not change ranked best streak")
	assert(prog.ranked_matches == 9, "Casual win must not change ranked match count")
	assert(prog.ranked_wins == 5, "Casual win must not change ranked win count")
	assert(prog.rank_points == 1234, "Casual win must not change ranked points")
	assert(prog.matches_played == 11, "Casual win updates general matches played")
	assert(prog.matches_won == 5, "Casual win updates general matches won")
	assert(prog.coins == 150, "Casual win awards general coin reward")
	assert(prog.season_xp == 45, "Casual win awards general XP reward")

	for key in saved:
		prog.set(key, saved[key])
	prog.save_progress()
	print("PASS: casual win leaves ranked streak and counters unchanged")
	quit(0)
