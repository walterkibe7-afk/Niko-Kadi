class_name ClassicMode
extends GameMode

# first plain-card finish wins; last player standing wins
func on_player_finished(state: GameState, player: int) -> void:
	state.winner = player + 1

func on_player_eliminated(state: GameState, _player: int, _reason: int) -> void:
	if state.active_count() == 1:
		state.winner = state.active_players()[0] + 1
