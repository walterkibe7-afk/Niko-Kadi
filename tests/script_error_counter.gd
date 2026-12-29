extends Logger

# Counts script errors, failed asserts included. Godot only prints them and
# carries on, so a test must count them itself to fail.
var count := 0


func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
		_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_SCRIPT:
		count += 1
