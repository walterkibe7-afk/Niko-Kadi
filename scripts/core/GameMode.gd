class_name GameMode
extends RefCounted

var rules := RuleSet.new()

func on_player_finished(_state: GameState, _player: int) -> void:
	assert(false, "on_player_finished not implemented")

func on_player_eliminated(_state: GameState, _player: int, _reason: int) -> void:
	assert(false, "on_player_eliminated not implemented")
