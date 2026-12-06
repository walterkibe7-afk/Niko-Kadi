class_name RoomSession
extends RefCounted

static var service: RoomService = null
static var setup: MatchSetup = null  # set right before the table scene opens, consumed by table.gd
static var last_setup: MatchSetup = null  # retained for instant Rematch / Play Again
static var bot_difficulty: String = "hard"
static var origin_mode: String = "solo"
static var preferred_lobby_transport: String = "lan"
static var preferred_lobby_role: String = "host"


static func install(p_service: RoomService) -> void:
	assert(service == null, "RoomSession is already installed")
	service = p_service


static func is_installed() -> bool:
	return service != null


static func remember_setup(p_setup: MatchSetup) -> void:
	if p_setup == null:
		return
	last_setup = p_setup.duplicate_copy()
	bot_difficulty = p_setup.bot_difficulty
	origin_mode = p_setup.origin_mode


static func clone_last_setup() -> MatchSetup:
	if last_setup == null:
		return null
	return last_setup.duplicate_copy()
