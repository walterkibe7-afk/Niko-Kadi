class_name RuleSet
extends RefCounted

enum PenaltyMode { ADDITIVE, TOP_CARD_ONLY }
enum CallScope { NEXT_PLAYER, ALL_PLAYERS }

var max_hand: int = 10
var clock_ms: int = 600_000
var penalty_mode: PenaltyMode = PenaltyMode.ADDITIVE
var call_scope: CallScope = CallScope.NEXT_PLAYER
var k_reverses_min_players: int = 3   # K reverses direction only if the game STARTED with at least this many players
var caller_pass_penalty: int = 2      # double-Ace caller picks up this many at the end of call round 1
var caller_failed_penalty: int = 4    # double-Ace caller picks up this many at the end of call round 2 if they cannot play the called card
