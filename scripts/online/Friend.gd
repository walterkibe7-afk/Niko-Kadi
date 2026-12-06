class_name Friend
extends RefCounted

enum Presence { OFFLINE, ONLINE, IN_ROOM, IN_GAME }

var user_id: String
var display_name: String
var presence: Presence


func _init(p_user_id: String, p_display_name: String, p_presence: Presence) -> void:
	assert(not p_user_id.is_empty(), "Friend needs a user id")
	assert(not p_display_name.is_empty(), "Friend needs a display name")
	user_id = p_user_id
	display_name = p_display_name
	presence = p_presence
