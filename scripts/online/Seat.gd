class_name Seat
extends RefCounted

enum Kind { EMPTY, HOST, INVITED, JOINED, BOT }

var kind: Kind = Kind.EMPTY
var user_id: String = ""
var display_name: String = ""
var ready: bool = false
var invited_at_msec: int = 0
var joined_at_msec: int = 0


func is_human() -> bool:
	return kind == Kind.HOST or kind == Kind.JOINED


func clear() -> void:
	kind = Kind.EMPTY
	user_id = ""
	display_name = ""
	ready = false
	invited_at_msec = 0
	joined_at_msec = 0
